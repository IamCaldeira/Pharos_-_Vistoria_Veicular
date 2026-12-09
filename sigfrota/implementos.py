"""Roteiro dos implementos agrícolas: etapas, itens por tipo e o que fica gravado na vistoria.
Quem decide o roteiro de uma vistoria é a coluna "roteiro": preenchida, vale este."""
import json
import re

from .definicoes import ETAPAS
from .erros import RotaErro
from .util import txt

AVARIAS = next(e for e in ETAPAS if e.get("avarias"))

ETAPAS_IMPLEMENTO = [
    {"id": "frente", "titulo": "Frente (engate)"},
    {"id": "traseira", "titulo": "Traseira"},
    {"id": "lateral_esquerda", "titulo": "Lateral esquerda"},
    {"id": "lateral_direita", "titulo": "Lateral direita"},
    {"id": "placa_patrimonio", "titulo": "Plaqueta de patrimônio e de série"},
    {"id": "pecas", "titulo": "Peças de trabalho", "multi": True,
     "dica": "Discos, facas, bicos, barras: o que o implemento tiver."},
    {"id": "pneus", "titulo": "Pneus", "multi": True, "dica": "Se não tiver pneus, pule."},
    AVARIAS,
]
# para conferir identificadores que chegam, seja qual for o roteiro
TODAS_ETAPAS = [*ETAPAS, next(e for e in ETAPAS_IMPLEMENTO if e["id"] == "pecas")]


def item(id_, titulo, conta=False):
    return {"id": id_, "titulo": titulo, "conta": conta}


IMPLEMENTO = {
    "tipo_cadastro": "Implemento / Reboque",
    "tipos": ["Grade", "Arado", "Roçadeira", "Carreta / reboque", "Plantadeira", "Pulverizador",
              "Distribuidor de calcário/adubo", "Outro"],
    "acoplamentos": ["Arrasto", "Três pontos", "Não se aplica"],
    "acionamentos": ["Cardan", "Hidráulico", "Cardan e hidráulico", "Nenhum"],
    "conservacao": ["Bom", "Regular", "Ruim", "Inservível"],
    "respostas": [{"id": "ok", "titulo": "OK"}, {"id": "defeito", "titulo": "Com defeito"},
                  {"id": "falta", "titulo": "Faltando"}, {"id": "na", "titulo": "Não se aplica"}],
    "itens": [item("estrutura", "Estrutura (trincas, soldas, empeno)"), item("engate", "Engate e pinos"),
              item("pintura", "Pintura e ferrugem"), item("plaqueta", "Plaqueta de identificação"),
              item("protecoes", "Proteções de segurança"), item("hidraulico", "Mangueiras e cilindros")],
    "por_tipo": {
        "Grade": [item("discos", "Discos", True), item("mancais", "Mancais")],
        "Arado": [item("discos", "Discos ou aivecas", True), item("mancais", "Mancais")],
        "Roçadeira": [item("facas", "Facas", True), item("transmissao", "Caixa de transmissão"),
                      item("cardan", "Cardan com capa")],
        "Carreta / reboque": [item("pneus", "Pneus", True), item("assoalho", "Assoalho"),
                              item("laterais", "Laterais"), item("sinalizacao", "Sinalização")],
        "Plantadeira": [item("linhas", "Linhas de plantio", True), item("discos", "Discos", True),
                        item("caixas", "Caixas e condutores")],
        "Pulverizador": [item("tanque", "Tanque"), item("bomba", "Bomba"), item("barras", "Barras"),
                         item("bicos", "Bicos", True)],
        "Distribuidor de calcário/adubo": [item("cacamba", "Caçamba"), item("disco", "Disco distribuidor"),
                                          item("palhetas", "Palhetas", True)],
        "Outro": [],
    },
}


def roteiro_de(v):
    return json.loads(v["roteiro"]) if v.get("roteiro") else None


def etapas_de(v):
    return ETAPAS_IMPLEMENTO if v.get("roteiro") else ETAPAS


def itens_do_roteiro(r):
    return [*IMPLEMENTO["itens"], *IMPLEMENTO["por_tipo"].get((r or {}).get("tipo"), [])]


def nome_resposta(id_):
    return next((x["titulo"] for x in IMPLEMENTO["respostas"] if x["id"] == id_), "")


def _da_lista(lista, valor):
    return valor if valor in lista else ""


def _inteiro(x):
    return int(txt(x)) if re.fullmatch(r"\d{1,4}", txt(x)) else None


def ler_roteiro(d):
    """Limpa o que veio da tela ou do celular. None: vistoria de veículo ou máquina."""
    if not isinstance(d, dict):
        return None
    r = {"tipo": _da_lista(IMPLEMENTO["tipos"], d.get("tipo")),
         "acoplamento": _da_lista(IMPLEMENTO["acoplamentos"], d.get("acoplamento")),
         "acionamento": _da_lista(IMPLEMENTO["acionamentos"], d.get("acionamento")),
         "conservacao": _da_lista(IMPLEMENTO["conservacao"], d.get("conservacao")),
         "itens": {}, "contagens": {}}
    respostas = [x["id"] for x in IMPLEMENTO["respostas"]]
    itens_d = d.get("itens") if isinstance(d.get("itens"), dict) else {}
    cont_d = d.get("contagens") if isinstance(d.get("contagens"), dict) else {}
    for i in itens_do_roteiro(r):
        resposta = _da_lista(respostas, itens_d.get(i["id"]))
        if resposta:
            r["itens"][i["id"]] = resposta
        if not i["conta"] or resposta == "na":
            continue
        c = cont_d.get(i["id"]) if isinstance(cont_d.get(i["id"]), dict) else {}
        total = _inteiro(c.get("total"))
        if total is None:
            continue
        faltando = _inteiro(c.get("faltando"))
        faltando = 0 if faltando is None else faltando
        if faltando > total:
            raise RotaErro(f"{i['titulo']}: há mais faltando do que o total.")
        r["contagens"][i["id"]] = {"total": total, "faltando": faltando}
    return r


def exigir_roteiro(r, situacao):
    """Para concluir a vistoria (menos quando o implemento não foi localizado)."""
    if not r or situacao == "Não localizado":
        return
    if not r["tipo"]:
        raise RotaErro("Informe o tipo de implemento.")
    if not r["conservacao"]:
        raise RotaErro("Informe o estado de conservação.")
    sem = [i for i in itens_do_roteiro(r) if not r["itens"].get(i["id"])]
    if sem:
        raise RotaErro("Responda os itens do implemento: " + "; ".join(i["titulo"] for i in sem))


def problemas_do_roteiro(r):
    """O que há de errado, como (item, detalhe): vai para as pendências do relatório."""
    if not r:
        return []
    saida = []
    for i in itens_do_roteiro(r):
        c = r["contagens"].get(i["id"])
        faltando = c["faltando"] if c else 0
        resposta = r["itens"].get(i["id"])
        if resposta not in ("defeito", "falta") and not faltando:
            continue
        detalhe = f"{faltando} de {c['total']} faltando ou quebrado(s)" if faltando else ""
        rotulo = "incompleto" if resposta == "ok" else nome_resposta(resposta).lower()
        saida.append((f"{i['titulo']}: {rotulo}", detalhe))
    return saida


def texto_do_item(r, id_):
    c = (r or {}).get("contagens", {}).get(id_)
    contagem = "" if not c else (f"({c['faltando']} de {c['total']})" if c["faltando"] else f"({c['total']})")
    return " ".join(x for x in [nome_resposta(((r or {}).get("itens") or {}).get(id_)), contagem] if x)
