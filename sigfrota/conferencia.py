"""Conferência da vistoria concluída: um responsável aprova ou devolve pedindo para refazer etapas."""
import json

from .erros import RotaErro
from .implementos import etapas_de
from .util import agora, txt


def pode_conferir(usuario):
    return usuario["perfil"] in ("admin", "gestor_secretaria")


_SEM_DECISAO = {"conferencia_por": "", "conferencia_em": "", "conferencia_motivo": "", "conferencia_etapas": ""}
AGUARDANDO = {"conferencia": "aguardando", **_SEM_DECISAO}
SEM_CONFERENCIA = {"conferencia": "", **_SEM_DECISAO}


def nomes_das_etapas(v, ids):
    return [e["titulo"] for e in etapas_de(v) if e["id"] in ids]


def etapas_devolvidas(v):
    return json.loads(v.get("conferencia_etapas") or "[]")


def conferir(app, v, d, u):
    """Grava a decisão. A vistoria continua concluída: devolver só pede um complemento."""
    if v["status"] != "concluido":
        raise RotaErro("Só uma vistoria concluída pode ser conferida.")
    decisao = d.get("decisao")
    if decisao not in ("aprovar", "devolver"):
        raise RotaErro("Decisão inválida.")
    sets = {**_SEM_DECISAO, "conferencia": "aprovada" if decisao == "aprovar" else "devolvida",
            "conferencia_por": u["nome"], "conferencia_em": agora()}
    if decisao == "devolver":
        motivo = txt(d.get("motivo"))[:500]
        if not motivo:
            raise RotaErro("Explique o que precisa ser refeito.")
        pedidas = d.get("etapas") if isinstance(d.get("etapas"), list) else []
        etapas = [e["id"] for e in etapas_de(v) if e["id"] in pedidas]
        if not etapas:
            raise RotaErro("Escolha as etapas a refazer.")
        sets["conferencia_motivo"] = motivo
        sets["conferencia_etapas"] = json.dumps(etapas)
    app.banco.atualizar("veiculos", sets, v["id"])
