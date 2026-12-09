"""Inicialização: ícones, certificados, servidores HTTP, HTTPS do navegador e HTTPS do aplicativo."""
import os
import sys
import threading
import time
import urllib.request
import webbrowser

from . import abertura
from .certificados import preparar_certificado, preparar_certificado_app
from .contexto import Contexto
from .pedido import iniciar_http, iniciar_https
from .providencias import iniciar_providencias
from .secretarias import sincronizar

FA_VERSAO = "6.5.1"
FA_BASE = f"https://cdnjs.cloudflare.com/ajax/libs/font-awesome/{FA_VERSAO}"
FA_ARQUIVOS = ["css/all.min.css", "webfonts/fa-solid-900.woff2", "webfonts/fa-regular-400.woff2",
               "webfonts/fa-brands-400.woff2"]


def garantir_fontawesome(app):
    """Baixa o Font Awesome Free uma única vez (precisa de internet nessa hora)."""
    destino = app.web / "fa"
    if all((destino / a).exists() for a in FA_ARQUIVOS):
        return True
    try:
        for a in FA_ARQUIVOS:
            alvo = destino / a
            alvo.parent.mkdir(parents=True, exist_ok=True)
            with urllib.request.urlopen(f"{FA_BASE}/{a}", timeout=15) as r:
                alvo.write_bytes(r.read())
        return True
    except Exception as e:  # noqa: BLE001
        app.log(f"  [!] Não foi possível baixar os ícones (Font Awesome): {e}")
        app.log("      Conecte o notebook à internet e rode:  python servidor.py --preparar")
        return False


def _tls(app, porta, certificado, rotulo):
    """Sobe um servidor HTTPS; devolve True se subiu."""
    if not certificado:
        return False
    try:
        iniciar_https(app, porta, certificado[0], certificado[1])
        return True
    except OSError as e:
        app.log(f"  [!] {rotulo} não iniciou (porta {porta} ocupada?): {e}")
        return False


def principal(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    app = Contexto()
    with app.banco.tx():
        sincronizar(app.banco)
    iniciar_providencias(app)
    abertura.mostrar()
    print("  Levantamento da Frota Municipal - Prefeitura de Caldeira de Minas")
    print("  " + "-" * 60)
    fa_ok = garantir_fontawesome(app)
    cert = preparar_certificado(app)
    cert_app = preparar_certificado_app(app)
    if "--preparar" in argv:
        print("Preparação concluída." if fa_ok and cert and cert_app else "Preparação concluída com avisos (veja acima).")
        return
    try:
        import reportlab  # noqa: F401
    except ImportError:
        print("  [!] PDF desativado: instale reportlab e pillow (rode instalar.bat, precisa de internet).")
    try:
        import segno  # noqa: F401
    except ImportError:
        print("  [!] QR Code desativado (instale: pip install segno).")

    iniciar_http(app, app.porta_http)
    app.https_ativo = _tls(app, app.porta_https, cert, "HTTPS do painel")
    app.app_ativo = _tls(app, app.porta_app, cert_app, "HTTPS do aplicativo")
    if not app.app_ativo:
        print("  [!] Conexão do aplicativo desativada: instale 'cryptography' (rode instalar.bat).")

    ip = app.ips_locais()[0]
    print(f"\n  Painel (neste PC):    http://localhost:{app.porta_http}")
    if app.https_ativo:
        print(f"  Painel (HTTPS):       https://{ip}:{app.porta_https}   (instale o certificado: http://{ip}:{app.porta_http}/certificado)")
    if app.app_ativo:
        print(f"  Aplicativo (celular): https://{ip}:{app.porta_app}   (leia o QR Code do painel no aplicativo)")
    print(f"  Dados salvos em:      {app.dados}")
    if not app.banco.um("SELECT 1 FROM usuarios WHERE perfil='admin' AND ativo=1"):
        print("\n  >> PRIMEIRO USO: no painel, crie o usuário ADMINISTRADOR (nome, matrícula e senha).")
    print("\n  Deixe esta janela aberta durante o levantamento. Ctrl+C para encerrar.\n")
    if not os.environ.get("PHAROS_SEM_NAVEGADOR"):
        threading.Timer(1.0, lambda: webbrowser.open(f"http://localhost:{app.porta_http}")).start()
    try:
        while True:
            time.sleep(3600)
    except KeyboardInterrupt:
        print("\nEncerrado.")
        app.fechar()
