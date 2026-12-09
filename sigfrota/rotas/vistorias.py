"""Vistorias anteriores (histórico), comparativo e baixa das providências."""
import re

from ..conferencia import pode_conferir
from ..erros import RotaErro
from ..historico import abrir, do_veiculo, resumo
from ..permissoes import exigir_visivel, recorte
from ..regras import achar, gravar_cadastro, veiculo_dict_de
from ..util import agora, txt


def _exigir_historico(p, id_):
    h = abrir(p.app, id_)
    atual = h and p.app.banco.um("SELECT * FROM veiculos WHERE ident=?", h["veiculo_ident"])
    if not h or (not atual and recorte(p.usuario) is not None):
        raise RotaErro("Vistoria não encontrada", 404)
    if atual:
        exigir_visivel(p.usuario, atual)
    return h


def listar(p, m):
    v = achar(p.app, int(m[1]))
    exigir_visivel(p.usuario, v)
    p.json({"ok": True, "vistorias": [resumo(h) for h in do_veiculo(p.app, v["ident"])]})


def detalhe(p, m):
    h = _exigir_historico(p, m[1])
    vistoria = veiculo_dict_de(h["veiculo"], h["fotos"])
    vistoria["fotos"] = [{**f, "url": f"/api/historico/{h['id']}/foto/{f['arquivo']}"} for f in h["fotos"]]
    p.json({"ok": True, **resumo(h), "vistoria": vistoria})


def foto(p, m):
    h = _exigir_historico(p, m[1])
    arquivo = m[2]
    if not any(f["arquivo"] == arquivo for f in h["fotos"]):
        raise RotaErro("Arquivo não encontrado", 404)
    p.arquivo(h["pasta_fotos"] / arquivo)


def pdf(p, m):
    from ..relatorio import gerar_pdf_historico
    u = p.exigir_modulo("relatorios")
    h = _exigir_historico(p, m[1])
    p.json({"ok": True, **gerar_pdf_historico(p.app, h, u)})


def comparativo(p, m):
    """Compara a vistoria :id (a anterior) com outra guardada ou com a atual."""
    from ..relatorio import relatorio_comparativo
    u = p.exigir_modulo("relatorios")
    anterior = _exigir_historico(p, m[1])
    pedido = p.corpo_json().get("atual") if p.corpo else None
    atual = _exigir_historico(p, pedido) if pedido else None
    if atual and (atual["id"] == anterior["id"] or atual["veiculo_ident"] != anterior["veiculo_ident"]):
        raise RotaErro("Escolha duas vistorias diferentes.")
    v = p.app.banco.um("SELECT * FROM veiculos WHERE ident=?", anterior["veiculo_ident"])
    if not v:
        raise RotaErro("Este veículo foi excluído.", 404)
    p.auditoria["alvo"] = v["chave"]
    p.json({"ok": True, **relatorio_comparativo(p.app, anterior, atual, v, u)})


def _trocar_patrimonio(app, v, numero):
    dono = app.banco.um("SELECT chave FROM veiculos WHERE UPPER(TRIM(patrimonio))=UPPER(?) AND id<>?",
                        numero, v["id"])
    if dono:
        raise RotaErro(f"O patrimônio {numero} já está no cadastro de {dono['chave']}.")
    gravar_cadastro(app, v, {"patrimonio": numero})


def baixar(p, m):
    u = p.exigir()
    if not pode_conferir(u):
        raise RotaErro("Seu usuário não dá baixa em providências.", 403)
    corpo = p.corpo_json()
    texto = txt(corpo.get("texto"))[:500]
    banco = p.app.banco
    refazer = None
    with banco.tx():
        linha = banco.um("SELECT * FROM providencias WHERE id=?", int(m[1]))
        v = linha and banco.um("SELECT * FROM veiculos WHERE ident=?", linha["veiculo_ident"])
        if not v:
            raise RotaErro("Providência não encontrada", 404)
        exigir_visivel(u, v)
        if linha["estado"] != "aberta":
            raise RotaErro("Esta providência já teve baixa.")
        if not texto:
            raise RotaErro("Descreva o que foi feito.")
        if linha["tipo"] == "placa":
            p.exigir_admin()  # mexe no cadastro
            if corpo.get("atualizar"):
                _trocar_patrimonio(p.app, v, linha["placa_nova"])
            if v["status"] == "concluido":
                refazer = v["id"]  # o relatório passa a dizer que a troca foi feita
        banco.atualizar("providencias", {"estado": "baixada", "baixada_por": u["nome"], "baixada_em": agora(),
                                         "baixa_texto": texto}, linha["id"])
        p.auditoria["alvo"] = v["chave"]
        p.auditoria["detalhe"] = texto
    if refazer and p.app.gerar_pdf_veiculo:
        try:
            p.app.gerar_pdf_veiculo(refazer, u)
        except Exception as e:  # noqa: BLE001
            p.app.log(f"  [!] PDF não gerado: {e}")
    p.json({"ok": True})


PUBLICAS = []
PROTEGIDAS = [
    ("POST", re.compile(r"/api/historico/(\d+)/comparativo"), comparativo),
    ("GET", re.compile(r"/api/veiculos/(\d+)/historico"), listar),
    ("GET", re.compile(r"/api/historico/(\d+)"), detalhe),
    ("GET", re.compile(r"/api/historico/(\d+)/foto/([^/]+)"), foto),
    ("POST", re.compile(r"/api/historico/(\d+)/pdf"), pdf),
    ("POST", re.compile(r"/api/providencias/(\d+)/baixar"), baixar),
]
