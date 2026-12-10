"""Rotas usadas pelo aplicativo (APK) e pela tela de envios."""
import re

from .. import arquivo_celular, sync
from ..permissoes import relatorio_visivel


def _lista_admin(nome, buscar):
    def rota(p, _):
        p.exigir_admin()
        p.json({"ok": True, nome: buscar(p.app)})
    return rota


def foto_recebida(p, m):
    p.exigir_admin()
    p.arquivo(sync.caminho_recebido(p.app, m[1], m[2]))


def relatorios(p, _):
    u = p.exigir_modulo("relatorios")
    p.json({"ok": True, "relatorios": [r for r in sync.relatorios_disponiveis(p.app)
                                       if _visivel(p.app, u, r)]})


def _visivel(app, u, r):
    linha = app.banco.um("SELECT tipo, referencia FROM relatorios WHERE numero=?", r["numero"])
    return relatorio_visivel(app, u, linha)


def dados(p, _):
    p.json({"ok": True, **sync.dados_app(p.app, p.usuario)})


def registrar(p, _):
    u = p.exigir_modulo("vistoria")
    p.json({"ok": True, **sync.registrar(p.app, p.corpo_json(), u)})


def guardar_foto(p, m):
    p.exigir_modulo("vistoria")
    sync.guardar_foto(p.app, m[1], m[2], p.corpo)
    p.json({"ok": True})


def finalizar(p, m):
    u = p.exigir_modulo("vistoria")
    p.json({"ok": True, **sync.finalizar(p.app, m[1], u)})


def importar(p, _):
    arquivo_celular.receber(p)


def decidir(p, m):
    p.exigir_admin()
    p.json({"ok": True, **sync.decidir(p.app, m[1], p.corpo_json().get("decisao"), p.usuario)})


PUBLICAS = []
PROTEGIDAS = [
    ("GET", "/api/app/envios", _lista_admin("envios", sync.envios)),
    ("GET", "/api/app/revisoes", _lista_admin("revisoes", sync.revisoes)),
    ("GET", re.compile(r"/api/app/vistorias/([^/]+)/fotos/([^/]+)"), foto_recebida),
    ("GET", "/api/app/relatorios", relatorios),
    ("GET", "/api/app/dados", dados),
    ("POST", "/api/app/vistorias", registrar),
    ("POST", re.compile(r"/api/app/vistorias/([^/]+)/fotos/([^/]+)"), guardar_foto),
    ("POST", re.compile(r"/api/app/vistorias/([^/]+)/finalizar"), finalizar),
    ("POST", re.compile(r"/api/app/revisoes/([^/]+)"), decidir),
    ("POST", arquivo_celular.ROTA, importar),
]
