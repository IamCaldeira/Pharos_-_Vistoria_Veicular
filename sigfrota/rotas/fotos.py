"""Fotos da vistoria no painel: legenda e exclusão."""
import re

from ..arquivos import apagar_arquivo_foto
from ..erros import RotaErro
from ..historico import preservar
from ..permissoes import exigir_visivel
from ..regras import achar, veiculo_dict
from ..util import txt


def acao_foto(p, m):
    p.exigir_modulo("vistoria")
    app = p.app
    acao = m[2]
    d = p.corpo_json() if p.corpo else {}
    with app.banco.tx():
        f = app.banco.um("SELECT * FROM fotos WHERE id=?", int(m[1]))
        if not f:
            raise RotaErro("Foto não encontrada", 404)
        v = achar(app, f["veiculo_id"])
        exigir_visivel(p.usuario, v)
        if acao == "apagar":
            preservar(app, v, "Foto apagada", p.usuario["nome"])
            apagar_arquivo_foto(app, v["chave"], f["arquivo"])
            app.banco.rodar("DELETE FROM fotos WHERE id=?", f["id"])
        else:
            app.banco.atualizar("fotos", {"legenda": txt(d.get("legenda"))}, f["id"])
        vid = v["id"]
    p.json({"ok": True, "veiculo": veiculo_dict(app, achar(app, vid), True)})


PUBLICAS = []
PROTEGIDAS = [("POST", re.compile(r"/api/foto/(\d+)/(apagar|legenda)"), acao_foto)]
