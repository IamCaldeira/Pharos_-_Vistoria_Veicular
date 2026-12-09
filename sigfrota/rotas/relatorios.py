"""Relatórios consolidados em PDF, lista dos já emitidos e verificação pública (sem QR Code)."""
from .. import sync
from ..permissoes import relatorio_visivel, visivel
from ..regras import resumo_geral
from ..relatorio import controle, relatorio_consolidado
from ..util import txt

TIPOS = {"/api/relatorio_geral": "geral", "/api/relatorio_secretaria": "secretaria",
         "/api/relatorio_pendencias": "pendencias"}


def _consolidado(tipo):
    def faz(p, _):
        u = p.exigir_modulo("relatorios")
        alvo = txt(p.corpo_json().get("secretaria")) if p.corpo else ""
        resumo, vs = resumo_geral(p.app, lambda v: visivel(u, v))
        p.json({"ok": True, **relatorio_consolidado(p.app, tipo, u, alvo, vs, resumo)})
    return faz


def listar(p, _):
    u = p.exigir_modulo("relatorios")
    lista = []
    for r in sync.relatorios_disponiveis(p.app):
        linha = p.app.banco.um("SELECT tipo, referencia FROM relatorios WHERE numero=?", r["numero"])
        if relatorio_visivel(p.app, u, linha):
            lista.append(r)
    p.json({"ok": True, "relatorios": lista})


def verificar(p, _):
    pagina = controle.pagina_verificacao(p.app, p.q("n"), p.q("c"))
    p.enviar(pagina.encode("utf-8"), "text/html; charset=utf-8", 200, {"Cache-Control": "no-store"})


PUBLICAS = [("GET", "/verificar", verificar)]
PROTEGIDAS = [("POST", caminho, _consolidado(tipo)) for caminho, tipo in TIPOS.items()] + [
    ("GET", "/api/relatorios", listar)]
