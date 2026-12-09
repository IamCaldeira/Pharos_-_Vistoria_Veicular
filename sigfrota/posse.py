"""Posse do veículo: próprio, cedido por terceiros ao município ou próprio cedido a terceiros."""
from .erros import RotaErro
from .util import norm, txt

PROPRIO = "Próprio"
CEDIDO = "Cedido por terceiros"
EMPRESTADO = "Próprio cedido a terceiros"

PARTES = [
    {"posse": CEDIDO, "campo": "cedente", "falta": "Informe quem está cedendo o veículo.", "curto": "quem cede"},
    {"posse": EMPRESTADO, "campo": "cessionario", "falta": "Informe a quem o veículo está cedido.",
     "curto": "a quem"},
]
ESCRITAS = {
    "proprio": PROPRIO, "propria": PROPRIO, "cedido": CEDIDO, "cedida": CEDIDO,
    "cedidoporterceiros": CEDIDO, "cedidoaomunicipio": CEDIDO, "terceiro": CEDIDO, "terceiros": CEDIDO,
    "cedidoaterceiros": EMPRESTADO, "propriocedido": EMPRESTADO, "propriocedidoaterceiros": EMPRESTADO,
}
MANUTENCAO = "manutencao_cessionario"
CAMPOS = ["posse", *[p["campo"] for p in PARTES], MANUTENCAO]


def _mexe(dados):
    return any(c in dados for c in CAMPOS)


def limpar_partes(novos, atual=None):
    """Cada campo de "outra parte" só vale na sua situação. Ajusta "novos"."""
    atual = atual or {}
    if not _mexe(novos):
        return
    posse = txt(novos["posse"] if "posse" in novos else atual.get("posse"))
    for p in PARTES:
        if p["posse"] != posse:
            novos[p["campo"]] = ""
    if posse != EMPRESTADO:
        novos[MANUTENCAO] = ""


def conferir_posse(dados, atual=None):
    atual = atual or {}
    if not _mexe(dados):
        return
    posse = txt(dados["posse"] if "posse" in dados else atual.get("posse"))
    if posse not in (PROPRIO, CEDIDO, EMPRESTADO, ""):
        raise RotaErro("Situação de posse inválida.")
    if txt(dados.get(MANUTENCAO)) not in ("Sim", ""):
        raise RotaErro("Marque ou desmarque a manutenção.")
    parte = next((p for p in PARTES if p["posse"] == posse), None)
    if parte and not txt(dados.get(parte["campo"]) or atual.get(parte["campo"])):
        raise RotaErro(parte["falta"])


def posse_da_planilha(campos, atual=None):
    """Posse de uma linha da planilha. Ajusta "campos" e devolve o aviso quando ela não pode ser gravada."""
    aviso_manut = _manutencao_da_planilha(campos)
    aviso_posse = _aviso_da_posse(campos, atual)
    return aviso_posse or aviso_manut


def _manutencao_da_planilha(campos):
    escrito = txt(campos.get(MANUTENCAO))
    if not escrito:
        return ""
    lido = {"sim": "Sim", "nao": ""}.get(norm(escrito))
    if lido is None:
        campos.pop(MANUTENCAO, None)
        return f'manutenção "{escrito}" não reconhecida (use Sim ou Não).'
    campos[MANUTENCAO] = lido
    return ""


def _aviso_da_posse(campos, atual):
    atual = atual or {}
    escrito = txt(campos.get("posse"))
    if escrito:
        posse = ESCRITAS.get(norm(escrito))
    else:
        posse = next((p["posse"] for p in PARTES if campos.get(p["campo"])), None)
    if norm(escrito) == "cedido" and campos.get("cessionario") and not campos.get("cedente"):
        posse = EMPRESTADO
    parte = next((p for p in PARTES if p["posse"] == posse), None)
    aviso = ""
    if escrito and not posse:
        aviso = f'posse "{escrito}" não reconhecida'
    elif parte and not campos.get(parte["campo"]) and not atual.get(parte["campo"]):
        aviso = f"cedido sem informar {parte['curto']}"
    if aviso:
        for c in CAMPOS:
            campos.pop(c, None)
        return f"{aviso}; posse não gravada."
    if posse:
        campos["posse"] = posse
        limpar_partes(campos)
    elif campos.get(MANUTENCAO) and atual.get("posse") != EMPRESTADO:
        campos.pop(MANUTENCAO, None)
    return ""
