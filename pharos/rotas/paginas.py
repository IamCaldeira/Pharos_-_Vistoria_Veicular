"""Páginas, arquivos estáticos, fotos, relatórios em PDF, certificado e pareamento do aplicativo."""
import io
import json
import re

from ..certificados import digital_da_autoridade_app
from ..erros import RotaErro
from ..permissoes import exigir_visivel, recorte

try:
    import segno
except ImportError:  # pragma: no cover
    segno = None
try:
    from PIL import Image as PILImage, ImageOps
except ImportError:  # pragma: no cover
    PILImage = None


# Identificador que o aplicativo Android confere no QR de pareamento (pareamento.dart).
# Só pode mudar junto com uma nova versão do aplicativo.
ID_PAREAMENTO = "sigfrota"


def texto_pareamento(app):
    """Conteúdo do QR Code "Conectar celular": endereços e impressão digital do certificado."""
    if not app.app_ativo or not (app.cert_dir / "app-ca.pem").exists():
        raise RotaErro("O certificado não foi preparado. Rode instalar.bat e abra o sistema de novo.")
    ips = app.ips_locais()
    return json.dumps({"app": ID_PAREAMENTO, "v": 1,
                       "enderecos": [f"https://{ip}:{app.porta_app}" for ip in ips],
                       "http": [f"http://{ip}:{app.porta_http}" for ip in ips],
                       "ca_sha256": digital_da_autoridade_app(app)}, separators=(",", ":"))


def painel(p, _):
    p.arquivo(p.app.web / "painel.html")


def estatico(p, m):
    alvo = (p.app.web / m[1]).resolve()
    if p.app.web.resolve() not in alvo.parents:
        raise RotaErro("Não permitido", 403)
    p.arquivo(alvo)


def certificado(p, _):
    p.arquivo(p.app.web / "certificado.html")


def ca_crt(p, _):
    p.arquivo(p.app.cert_dir / "ca.pem", download="Frota-CaldeiraDeMinas-CA.crt", tipo="application/x-x509-ca-cert")


def app_ca_crt(p, _):
    """Certificado da autoridade do aplicativo: o celular confere a impressão digital do QR antes de confiar."""
    p.arquivo(p.app.cert_dir / "app-ca.pem", tipo="application/x-x509-ca-cert")


def qr(p, _):
    if segno is None:
        raise RotaErro("QR Code indisponível (instale: pip install segno)", 501)
    buf = io.BytesIO()
    segno.make(p.q("url") or p.q("texto"), error="m").save(buf, kind="svg", scale=6, border=2)
    p.enviar(buf.getvalue(), "image/svg+xml")


def pareamento(p, _):
    p.exigir_admin()
    p.json({"ok": True, "texto": texto_pareamento(p.app)})


def foto(p, m):
    chave, arq = m[1], m[2]
    if not re.fullmatch(r"[A-Z0-9]+", chave) or not re.fullmatch(r"[\w.\-]+", arq):
        raise RotaErro("Não permitido", 403)
    if recorte(p.usuario) is not None:
        exigir_visivel(p.usuario, p.app.banco.um("SELECT * FROM veiculos WHERE chave=?", chave))
    origem = p.app.fotos_dir / chave / arq
    try:
        w = int(p.q("w") or 0)
    except ValueError:
        w = 0
    if w and PILImage is not None and origem.is_file():
        mini = p.app.mini_dir / f"{chave}__{w}__{arq}.jpg"
        if not mini.exists():
            try:
                with PILImage.open(origem) as im:
                    im = ImageOps.exif_transpose(im).convert("RGB")
                im.thumbnail((w, w))
                im.save(mini, "JPEG", quality=80)
            except Exception:  # noqa: BLE001
                return p.arquivo(origem)
        return p.arquivo(mini)
    p.arquivo(origem)


def relatorio_pdf(p, m):
    nome = m[1]
    if not re.fullmatch(r"[\w.\-]+\.pdf", nome):
        raise RotaErro("Não permitido", 403)
    r = p.app.banco.um("SELECT * FROM relatorios WHERE arquivo=? ORDER BY id DESC", nome)
    from ..permissoes import relatorio_visivel
    if r and not relatorio_visivel(p.app, p.usuario, r):
        raise RotaErro("Seu usuário não tem acesso a este relatório.", 403)
    p.arquivo(p.app.rel_dir / nome, inline=nome)


PUBLICAS = [
    ("GET", "/", painel),
    ("GET", "/certificado", certificado),
    ("GET", "/ca.crt", ca_crt),
    ("GET", "/app-ca.crt", app_ca_crt),
    ("GET", re.compile(r"/web/(.+)"), estatico),
]
PROTEGIDAS = [
    ("GET", "/qr.svg", qr),
    ("GET", "/api/app/pareamento", pareamento),
    ("GET", re.compile(r"/fotos/([A-Z0-9]+)/([^/]+)"), foto),
    ("GET", re.compile(r"/relatorios/([^/]+)"), relatorio_pdf),
]
