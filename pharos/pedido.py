"""Despacho das requisições: Pedido (o que a rota enxerga), roteamento e servidores HTTP/HTTPS."""
import json
import mimetypes
import re
import ssl
import threading
import traceback
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlparse

from . import arquivo_celular, auditoria
from .erros import RotaErro
from .permissoes import exigir_modulo, publico
from .util import txt

TIPOS = {".woff2": "font/woff2", ".css": "text/css; charset=utf-8", ".js": "application/javascript; charset=utf-8",
         ".html": "text/html; charset=utf-8", ".svg": "image/svg+xml", ".png": "image/png",
         ".jpg": "image/jpeg", ".pdf": "application/pdf", ".webmanifest": "application/manifest+json"}


class Pedido:
    def __init__(self, app, h, metodo):
        self.app, self.h, self.metodo = app, h, metodo
        url = urlparse(h.path)
        self.caminho = unquote(url.path)
        self.parametros = {k: v[0] for k, v in parse_qs(url.query).items()}
        self.corpo = b""
        self.usuario = None
        self.auditoria = {}
        self.status = 200

    # ---- entrada
    def q(self, nome, padrao=""):
        return self.parametros.get(nome, padrao)

    def ler_corpo(self, limite=None):
        n = int(self.h.headers.get("Content-Length") or 0)
        if n > (limite or self.app.limite_upload):
            raise RotaErro("Arquivo grande demais.", 413)
        self.corpo = self.h.rfile.read(n) if n else b""

    def corpo_json(self):
        if not self.corpo:
            return {}
        try:
            d = json.loads(self.corpo.decode("utf-8"))
        except ValueError:
            raise RotaErro("Dados inválidos.")
        if not isinstance(d, dict):
            raise RotaErro("Dados inválidos.")
        return d

    # ---- sessão e permissões
    def cookie_sid(self):
        ck = SimpleCookie(self.h.headers.get("Cookie", ""))
        return ck["sid"].value if "sid" in ck else ""

    def ler_sessao(self):
        auth = self.h.headers.get("Authorization", "")
        token = auth[7:].strip() if auth.startswith("Bearer ") else self.cookie_sid()
        if not token:
            return None
        s = self.app.banco.um(
            "SELECT u.nome, u.matricula, u.perfil, u.modulos, u.secretaria FROM sessoes s "
            "JOIN usuarios u ON u.matricula=s.matricula WHERE s.token=? AND u.ativo=1", token)
        return publico(s) if s else None

    def exigir(self):
        if not self.usuario:
            raise RotaErro("Faça login para continuar.", 401)
        return self.usuario

    def exigir_modulo(self, modulo):
        u = self.exigir()
        exigir_modulo(u, modulo)
        return u

    def exigir_admin(self):
        u = self.exigir()
        if u["perfil"] != "admin":
            raise RotaErro("Apenas o administrador pode fazer isso.", 403)
        return u

    # ---- saída
    def enviar(self, corpo, tipo, codigo=200, extra=None):
        self.status = codigo
        h = self.h
        h.send_response(codigo)
        h.send_header("Content-Type", tipo)
        h.send_header("Content-Length", str(len(corpo)))
        for k, v in (extra or {}).items():
            h.send_header(k, v)
        h.end_headers()
        if self.metodo != "HEAD":
            h.wfile.write(corpo)

    def json(self, dados, codigo=200, extra=None):
        self.enviar(json.dumps(dados, ensure_ascii=False).encode("utf-8"), "application/json; charset=utf-8",
                    codigo, extra)

    def arquivo(self, caminho, download=None, inline=None, extra=None, tipo=None):
        caminho = Path(caminho)
        if not caminho.is_file():
            raise RotaErro("Arquivo não encontrado", 404)
        ext = caminho.suffix.lower()
        tipo = tipo or TIPOS.get(ext) or mimetypes.guess_type(str(caminho))[0] or "application/octet-stream"
        cab = {"Cache-Control": "no-cache" if ext in (".html", ".js", ".css") else "max-age=600"}
        cab.update(extra or {})
        if download:
            cab["Content-Disposition"] = f'attachment; filename="{download}"'
        elif inline:
            cab["Content-Disposition"] = f'inline; filename="{inline}"'
        self.enviar(caminho.read_bytes(), tipo, 200, cab)


def procurar(lista, metodo, caminho):
    for m, rota, faz in lista:
        if m != metodo:
            continue
        if isinstance(rota, str):
            if rota == caminho:
                return faz, (caminho,)
        else:
            achou = rota.fullmatch(caminho)
            if achou:
                return faz, (caminho, *achou.groups())
    return None


def rotas_do_sistema():
    from .rotas import acesso, app as r_app, auditoria as r_aud, fotos, paginas, relatorios, secretarias, veiculos, vistorias
    publicas = [*acesso.PUBLICAS, *veiculos.PUBLICAS, *paginas.PUBLICAS, *relatorios.PUBLICAS]
    protegidas = [*acesso.PROTEGIDAS, *veiculos.PROTEGIDAS, *fotos.PROTEGIDAS, *r_app.PROTEGIDAS,
                  *paginas.PROTEGIDAS, *relatorios.PROTEGIDAS, *secretarias.PROTEGIDAS, *r_aud.PROTEGIDAS,
                  *vistorias.PROTEGIDAS]
    return publicas, protegidas


_ROTAS = []


def rotas():
    if not _ROTAS:
        _ROTAS.append(rotas_do_sistema())
    return _ROTAS[0]


def atender(app, h, metodo):
    p = Pedido(app, h, metodo)
    erro = ""
    previa = None
    try:
        previa = auditoria.descrever(app, p)  # o item é lido antes, para valer também quando a ação o apaga
        publicas, protegidas = rotas()
        if metodo not in ("GET", "POST"):
            raise RotaErro("Método não suportado.", 501)
        if metodo == "POST":
            if p.caminho == arquivo_celular.ROTA:
                # o arquivo do celular é lido em blocos pela própria rota; se ela recusar antes, a conexão fecha
                h.close_connection = True
            else:
                p.ler_corpo()
        p.usuario = p.ler_sessao()
        alvo = procurar(publicas, metodo, p.caminho)
        if not alvo:
            p.exigir()
            alvo = procurar(protegidas, metodo, p.caminho)
            if not alvo:
                raise RotaErro("Rota não encontrada", 404)
        alvo[0](p, alvo[1])
    except RotaErro as e:
        erro = str(e)
        _responder_erro(p, {"ok": False, "erro": erro}, e.codigo)
    except (BrokenPipeError, ConnectionResetError, ssl.SSLError, TimeoutError):
        return
    except Exception as e:  # noqa: BLE001
        traceback.print_exc()
        erro = str(e)
        _responder_erro(p, {"ok": False, "erro": f"Erro interno: {e}"}, 500)
    finally:
        try:
            auditoria.registrar(app, p, previa, erro)
        finally:
            app.banco.fechar_thread()


def _responder_erro(p, dados, codigo):
    try:
        p.json(dados, codigo)
    except (BrokenPipeError, ConnectionResetError, ssl.SSLError):
        pass


def criar_handler(app, ctx_tls=None):
    class Atendente(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def setup(self):
            if ctx_tls is not None:  # handshake TLS na thread da conexão
                self.request = ctx_tls.wrap_socket(self.request, server_side=True)
            super().setup()

        def log_message(self, *a):
            pass

        def do_GET(self):
            atender(app, self, "GET")

        def do_POST(self):
            atender(app, self, "POST")

        def do_HEAD(self):
            atender(app, self, "HEAD")

    return Atendente


class Servidor(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 64

    def handle_error(self, request, client_address):
        pass  # handshakes TLS recusados (aviso de certificado) são normais


def iniciar_http(app, porta, endereco="0.0.0.0"):
    s = Servidor((endereco, porta), criar_handler(app))
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return s


def iniciar_https(app, porta, cert, chave, endereco="0.0.0.0"):
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(str(cert), str(chave))
    s = Servidor((endereco, porta), criar_handler(app, ctx))
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return s
