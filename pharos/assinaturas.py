"""Assinaturas desenhadas na tela do celular e o código de integridade do que foi assinado."""
import base64
import binascii
import hashlib
import json
import shutil
from pathlib import Path

from .arquivos import original_da_pasta, tipo_imagem
from .definicoes import VIST
from .erros import RotaErro
from .util import txt

SUBPASTA = "assinaturas"
LIMITE = 400 * 1024


def sha256(dados):
    return hashlib.sha256(dados).hexdigest()


def _imagem(b64):
    try:
        dados = base64.b64decode(b64 if isinstance(b64, str) else "", validate=False)
    except (binascii.Error, ValueError):
        dados = b""
    if not dados or len(dados) > LIMITE or tipo_imagem(dados) != "png":
        raise RotaErro("Assinatura inválida.")
    return dados


def ler_assinaturas(m):
    """Confere o que veio no envio. None: aplicativo antigo, que não assina."""
    a = m.get("assinaturas")
    if not isinstance(a, dict):
        return None
    vistoriador = _imagem(a.get("vistoriador"))
    motivo = txt(a.get("sem_responsavel"))[:300]
    r = a.get("responsavel")
    if not isinstance(r, dict):
        if not motivo:
            raise RotaErro("Informe o responsável que assinou ou por que não houve.")
        return {"vistoriador": vistoriador, "responsavel": None, "sem_responsavel": motivo}
    nome = txt(r.get("nome"))[:120]
    if not nome:
        raise RotaErro("Informe o nome do responsável que assinou.")
    responsavel = {"nome": nome, "matricula": txt(r.get("matricula"))[:40], "imagem": _imagem(r.get("imagem"))}
    return {"vistoriador": vistoriador, "responsavel": responsavel, "sem_responsavel": ""}


def integridade(v, fotos, pasta):
    """Hash do que a vistoria diz e das fotos: muda se qualquer um mudar."""
    campos = [*[k for k in VIST if k != "placa_patrimonial_nova" or v.get(k)],
              "itens", "puladas", "sem_avarias", "inicio", "fim"]
    if v.get("roteiro"):
        campos.append("roteiro")
    if v.get("placa_patrimonial_nova"):
        campos.append("placa_patrimonial_anterior")
    dados = [[k, txt(v.get(k))] for k in campos]
    imagens = []
    for f in fotos:
        try:
            conteudo = sha256(original_da_pasta(pasta, Path(f["arquivo"]).name).read_bytes())
        except OSError:
            conteudo = ""  # foto que sumiu do disco também é alteração
        imagens.append("|".join([f["etapa"], str(f["seq"]), txt(f.get("legenda")), conteudo]))
    imagens.sort()
    quem = [txt(v.get("ident")), txt(v.get("vistoriador_nome")), txt(v.get("vistoriador_matricula"))]
    return sha256(json.dumps([quem, dados, imagens], separators=(",", ":"), ensure_ascii=False).encode("utf-8"))


def _arquivo_de(papel, uuid):
    return f"{papel}_{uuid[:8]}.png"


def registro_de_assinaturas(lidas, uuid, quando, codigo):
    """O que fica na coluna do veículo."""
    r = lidas["responsavel"]
    return json.dumps({
        "vistoriador": _arquivo_de("vistoriador", uuid),
        "responsavel": r and {"nome": r["nome"], "matricula": r["matricula"],
                              "arquivo": _arquivo_de("responsavel", uuid)},
        "sem_responsavel": lidas["sem_responsavel"], "em": quando, "integridade": codigo}, ensure_ascii=False)


def gravar_imagens(pasta, uuid, lidas):
    """Chamar depois do commit: troca as imagens guardadas pelas desta vistoria."""
    destino = Path(pasta) / SUBPASTA
    shutil.rmtree(destino, ignore_errors=True)
    if not lidas:
        return
    destino.mkdir(parents=True, exist_ok=True)
    (destino / _arquivo_de("vistoriador", uuid)).write_bytes(lidas["vistoriador"])
    if lidas["responsavel"]:
        (destino / _arquivo_de("responsavel", uuid)).write_bytes(lidas["responsavel"]["imagem"])


def apagar_imagens(pasta):
    shutil.rmtree(Path(pasta) / SUBPASTA, ignore_errors=True)


def assinaturas_de(v, fotos, pasta):
    """Para o relatório: nomes, caminhos das imagens e se nada mudou desde a assinatura."""
    if not v.get("assinaturas"):
        return None
    a = json.loads(v["assinaturas"])
    caminho = lambda arquivo: Path(pasta) / SUBPASTA / arquivo  # noqa: E731
    r = a.get("responsavel")
    return {**a, "vistoriador": caminho(a["vistoriador"]),
            "responsavel": r and {**r, "arquivo": caminho(r["arquivo"])},
            "intacta": integridade(v, fotos, pasta) == a["integridade"]}
