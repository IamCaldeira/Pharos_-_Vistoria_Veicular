"""Apoio dos testes: contexto temporário e servidor HTTP local."""
import http.client
import json
import shutil
import tempfile
from pathlib import Path

from sigfrota.contexto import Contexto
from sigfrota.pedido import iniciar_http


def novo_app():
    pasta = Path(tempfile.mkdtemp(prefix="frota_teste_"))
    app = Contexto(dados=pasta / "dados", web=Path(__file__).resolve().parent.parent / "web")
    app.ips_fixos = ["192.168.0.10"]
    app.log = lambda *a, **k: None
    return app, pasta


def limpar(app, pasta):
    app.fechar()
    shutil.rmtree(pasta, ignore_errors=True)


class Cliente:
    """Cliente HTTP mínimo: guarda o cookie de sessão e/ou o token do aplicativo."""

    def __init__(self, porta):
        self.porta = porta
        self.cookie = ""
        self.token = ""

    def pedir(self, metodo, caminho, corpo=None, json_=None, cabecalhos=None):
        c = http.client.HTTPConnection("127.0.0.1", self.porta, timeout=30)
        cab = dict(cabecalhos or {})
        if self.cookie:
            cab["Cookie"] = self.cookie
        if self.token:
            cab["Authorization"] = f"Bearer {self.token}"
        if json_ is not None:
            corpo = json.dumps(json_).encode("utf-8")
            cab["Content-Type"] = "application/json"
        c.request(metodo, caminho, body=corpo, headers=cab)
        r = c.getresponse()
        dados = r.read()
        set_cookie = r.getheader("Set-Cookie")
        if set_cookie:
            self.cookie = set_cookie.split(";")[0]
        c.close()
        return r.status, dados, dict(r.getheaders())

    def json(self, metodo, caminho, json_=None, corpo=None):
        status, dados, _ = self.pedir(metodo, caminho, corpo=corpo, json_=json_)
        try:
            return status, json.loads(dados.decode("utf-8"))
        except ValueError:
            return status, dados


class Ambiente:
    """App + servidor HTTP em porta livre."""

    def __init__(self):
        self.app, self.pasta = novo_app()
        self.servidor = iniciar_http(self.app, 0, "127.0.0.1")
        self.porta = self.servidor.server_address[1]

    def cliente(self):
        return Cliente(self.porta)

    def admin(self):
        c = self.cliente()
        st, r = c.json("POST", "/api/setup", {"nome": "Admin Teste", "matricula": "1", "senha": "1234"})
        assert st == 200, r
        return c

    def usuario(self, admin, nome, matricula, perfil="vistoriador", senha="1234", **extra):
        st, r = admin.json("POST", "/api/usuarios", {"nome": nome, "matricula": matricula, "perfil": perfil,
                                                      "senha": senha, **extra})
        assert st == 200, r

    def fechar(self):
        self.servidor.shutdown()
        self.servidor.server_close()
        limpar(self.app, self.pasta)
