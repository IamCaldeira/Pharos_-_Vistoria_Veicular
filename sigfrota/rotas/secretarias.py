"""Cadastro de secretarias e transferência de veículos (com o termo assinado)."""
from ..permissoes import mesma_secretaria


def _pode_baixar(u, t):
    return u["perfil"] == "admin" or (u["perfil"] == "gestor_secretaria" and
                                      any(s and mesma_secretaria(u, s) for s in (t["origem"], t["destino"])))


def historico_de(app, u, tipo, id_):
    """Histórico de lotação para a ficha."""
    return {"pode_transferir": u["perfil"] == "admin",
            "transferencias": [{"origem": t["origem"], "destino": t["destino"], "data": t["data"],
                                "motivo": t["motivo"], "registrado_por": t["registrado_por"],
                                "registrado_em": t["registrado_em"], "correcao": bool(t["correcao"]),
                                "url": f"/api/transferencias/{t['id']}/termo" if t["arquivo"] and _pode_baixar(u, t) else None}
                               for t in app.banco.todos(
                "SELECT * FROM transferencias WHERE tipo=? AND alvo_id=? ORDER BY id DESC", tipo, id_)]}


def descartar_transferencias(app, id_=None):
    """Veículos que saem do cadastro (sem id: todos): o número seria reaproveitado por outro."""
    onde, args = ("tipo='veiculo'", []) if id_ is None else ("tipo='veiculo' AND alvo_id=?", [id_])
    pasta = app.dados / "transferencias"
    for t in app.banco.todos(f"SELECT arquivo FROM transferencias WHERE {onde}", *args):
        if t["arquivo"] and (pasta / t["arquivo"]).exists():
            (pasta / t["arquivo"]).replace(app.excl_dir / t["arquivo"])
    app.banco.rodar(f"DELETE FROM transferencias WHERE {onde}", *args)


PUBLICAS = []
PROTEGIDAS = []
