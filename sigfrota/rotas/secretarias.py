"""Cadastro de secretarias e transferência de veículos (com o termo assinado)."""
import re
import secrets
from datetime import datetime

from ..erros import RotaErro
from ..permissoes import mesma_secretaria
from ..regras import achar
from ..secretarias import levar_nome, por_nome, sincronizar
from ..util import agora, carimbo, norm, txt


def _pasta(app):
    return app.dados / "transferencias"


def listar(p, _):
    u = p.exigir()
    banco = p.app.banco
    with banco.tx():
        sincronizar(banco)
    veiculos = {}
    for r in banco.todos("SELECT secretaria FROM veiculos"):
        veiculos[norm(r["secretaria"])] = veiculos.get(norm(r["secretaria"]), 0) + 1
    gestores = banco.todos("SELECT nome, secretaria FROM usuarios WHERE perfil='gestor_secretaria' AND ativo=1")
    lista = []
    for s in por_nome(banco):
        item = {"id": s["id"], "sigla": s["sigla"], "nome": s["nome"]}
        if u["perfil"] == "admin":  # totais e gestores só para o administrador
            item["veiculos"] = veiculos.get(s["chave"], 0)
            item["gestores"] = [g["nome"] for g in gestores if norm(g["secretaria"]) == s["chave"]]
        lista.append(item)
    p.json({"ok": True, "secretarias": lista})


def _buscar(banco, id_, mensagem="Secretaria não encontrada."):
    s = banco.um("SELECT * FROM secretarias WHERE id=?", int(id_ or 0)) if str(id_ or "").isdigit() else None
    if not s:
        raise RotaErro(mensagem)
    return s


def _conferir(banco, dados, id_=0):
    nome = re.sub(r"\s+", " ", txt(dados.get("nome")))
    chave = norm(nome)
    if not chave or nome.startswith("("):
        raise RotaErro("Informe o nome da secretaria.")
    outra = banco.um("SELECT nome FROM secretarias WHERE chave=? AND id<>?", chave, id_)
    if outra:
        raise RotaErro(f"Já existe a secretaria {outra['nome']}." + (" Use Juntar." if id_ else ""))
    return {"sigla": txt(dados.get("sigla")).upper()[:12], "nome": nome[:120], "chave": chave}


def criar(p, _):
    p.exigir_admin()
    banco = p.app.banco
    with banco.tx():
        sincronizar(banco)
        nova = _conferir(banco, p.corpo_json())
        p.auditoria["alvo"] = nova["nome"]
        banco.inserir("secretarias", nova)
    p.json({"ok": True})


def editar(p, m):
    p.exigir_admin()
    banco = p.app.banco
    with banco.tx():
        sincronizar(banco)
        atual = _buscar(banco, m[1])
        nova = _conferir(banco, p.corpo_json(), atual["id"])
        banco.atualizar("secretarias", nova, atual["id"])
        levar_nome(banco, atual["nome"], nova["nome"])
    p.json({"ok": True})


def juntar(p, m):
    p.exigir_admin()
    banco = p.app.banco
    with banco.tx():
        origem = _buscar(banco, m[1])
        destino = _buscar(banco, p.corpo_json().get("destino"), "Escolha a secretaria de destino.")
        if origem["id"] == destino["id"]:
            raise RotaErro("Escolha outra secretaria para juntar.")
        levar_nome(banco, origem["nome"], destino["nome"])
        banco.rodar("DELETE FROM secretarias WHERE id=?", origem["id"])
    p.json({"ok": True})


def _extensao_documento(dados):
    if dados[:5] == b"%PDF-":
        return "pdf"
    if dados[:2] == b"\xff\xd8":
        return "jpg"
    if dados[:8] == b"\x89PNG\r\n\x1a\n":
        return "png"
    raise RotaErro("Envie um arquivo PDF, JPG ou PNG.")


def _destino_valido(banco, v, id_destino, mensagem):
    destino = _buscar(banco, id_destino, mensagem)
    if norm(destino["nome"]) == norm(v.get("secretaria")):
        raise RotaErro("O destino precisa ser diferente da secretaria atual.")
    return destino


def transferir(p, _):
    u = p.exigir_admin()
    banco = p.app.banco
    if p.q("tipo") != "veiculo":
        raise RotaErro("Tipo de transferência inválido.")
    v = achar(p.app, int(p.q("id") or 0))
    destino = _destino_valido(banco, v, p.q("destino"), "Escolha a secretaria de destino.")
    data = txt(p.q("data"))
    try:
        datetime.strptime(data, "%Y-%m-%d")
    except ValueError:
        raise RotaErro("Informe a data do lançamento.")
    if data > agora()[:10]:
        raise RotaErro("A data do lançamento não pode ser futura.")
    if not p.corpo:
        raise RotaErro("Anexe o Termo de Transferência digitalizado.")
    ext = _extensao_documento(p.corpo)
    p.auditoria["alvo"] = v["chave"]
    p.auditoria["detalhe"] = f"{txt(v.get('secretaria')) or 'sem secretaria'} → {destino['nome']}, lançamento de {data}"
    arquivo = f"termo_{carimbo()}_{secrets.token_hex(4)}.{ext}"
    _pasta(p.app).mkdir(parents=True, exist_ok=True)
    (_pasta(p.app) / arquivo).write_bytes(p.corpo)
    with banco.tx():
        banco.inserir("transferencias", {
            "tipo": "veiculo", "alvo_id": v["id"], "alvo_nome": v["chave"], "origem": txt(v.get("secretaria")),
            "destino": destino["nome"], "data": data, "motivo": txt(p.q("motivo"))[:500], "arquivo": arquivo,
            "nome_original": txt(p.q("nome"))[:120] or arquivo, "registrado_em": agora(),
            "registrado_por": u["nome"]})
        banco.atualizar("veiculos", {"secretaria": destino["nome"]}, v["id"])
    p.json({"ok": True})


def corrigir(p, _):
    """Cadastro que veio errado (planilha, digitação): sem termo, com motivo."""
    u = p.exigir_admin()
    banco = p.app.banco
    d = p.corpo_json()
    if d.get("tipo") != "veiculo":
        raise RotaErro("Tipo de correção inválido.")
    v = achar(p.app, int(d.get("id") or 0))
    destino = _destino_valido(banco, v, d.get("destino"), "Escolha a secretaria correta.")
    motivo = txt(d.get("motivo"))[:500]
    if not motivo:
        raise RotaErro("Informe o motivo da correção.")
    p.auditoria["alvo"] = v["chave"]
    p.auditoria["detalhe"] = f"{txt(v.get('secretaria'))} → {destino['nome']}. Motivo: {motivo}"
    with banco.tx():
        banco.inserir("transferencias", {
            "tipo": "veiculo", "alvo_id": v["id"], "alvo_nome": v["chave"], "origem": txt(v.get("secretaria")),
            "destino": destino["nome"], "data": agora()[:10], "motivo": motivo, "arquivo": "",
            "nome_original": "", "registrado_em": agora(), "registrado_por": u["nome"], "correcao": 1})
        banco.atualizar("veiculos", {"secretaria": destino["nome"]}, v["id"])
    p.json({"ok": True})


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


def baixar(p, m):
    u = p.exigir()
    t = p.app.banco.um("SELECT * FROM transferencias WHERE id=?", int(m[1]))
    if not t or not _pode_baixar(u, t):
        raise RotaErro("Seu usuário não tem acesso a este termo.", 403)
    if not t["arquivo"]:
        raise RotaErro("Correção de cadastro não tem termo.", 404)
    ext = t["arquivo"].rsplit(".", 1)[-1]
    p.arquivo(_pasta(p.app) / t["arquivo"], download=f"Termo-{t['tipo']}-{t['data']}-{t['id']}.{ext}",
              extra={"X-Content-Type-Options": "nosniff", "Cache-Control": "private, no-store"})


PUBLICAS = []
PROTEGIDAS = [
    ("GET", "/api/secretarias", listar),
    ("POST", "/api/secretarias", criar),
    ("POST", re.compile(r"/api/secretarias/(\d+)"), editar),
    ("POST", re.compile(r"/api/secretarias/(\d+)/juntar"), juntar),
    ("POST", "/api/transferencias", transferir),
    ("POST", "/api/correcoes", corrigir),
    ("GET", re.compile(r"/api/transferencias/(\d+)/termo"), baixar),
]
