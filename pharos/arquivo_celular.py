"""Importa o arquivo de reserva (.pharos, ZIP) copiado do celular quando o Wi-Fi falha.

Cada vistoria passa pelo mesmo caminho do envio pela rede (registrar, fotos, finalizar):
uma com erro não impede as outras. Nada é extraído do ZIP por nome vindo de fora.
"""
import json
import secrets
import zipfile

from . import sync
from .erros import RotaErro

ROTA = "/api/app/importar"
LIMITE_ARQUIVO = 20 * 1024 ** 3  # o arquivo leva as fotos de muitas vistorias
LIMITE_MANIFESTO = 5 * 1024 * 1024
FORMATOS = {"pharos", "sigfrota"}  # "sigfrota": arquivo gerado pelo aplicativo antigo
RUIM = "Este não é um arquivo de vistorias do Pharos, ou ele está incompleto."
BLOCO = 1024 * 1024


def _ler(zipado, nome, limite=sync.LIMITE_FOTO):
    try:
        info = zipado.getinfo(nome)
    except KeyError:
        raise RotaErro(f"Falta no arquivo: {nome.rsplit('/', 1)[-1]}")
    if info.file_size > limite:
        raise RotaErro("Arquivo interno grande demais.")
    with zipado.open(info) as f:
        dados = f.read(limite + 1)
    if len(dados) > limite:
        raise RotaErro("Arquivo interno grande demais.")
    return dados


def _importar_uma(app, zipado, vuuid, usuario):
    sync.conferir_uuid(vuuid)
    try:
        m = json.loads(_ler(zipado, f"vistorias/{vuuid}/manifesto.json", LIMITE_MANIFESTO).decode("utf-8"))
    except ValueError:
        raise RotaErro("Vistoria inválida.")
    if not isinstance(m, dict) or m.get("uuid") != vuuid:
        raise RotaErro("Vistoria inválida.")
    r = sync.registrar(app, m, usuario, "arquivo")
    if r["estado"] != "recebendo":
        return "ja_recebidas"
    for fid in r["faltam"]:
        sync.guardar_foto(app, vuuid, fid, _ler(zipado, f"vistorias/{vuuid}/{sync.conferir_uuid(fid)}.jpg"))
    return "aplicadas" if sync.finalizar(app, vuuid, usuario)["estado"] == "aplicada" else "revisao"


def importar_arquivo(app, caminho, usuario):
    try:
        zipado = zipfile.ZipFile(caminho)
    except (zipfile.BadZipFile, OSError):
        raise RotaErro(RUIM)
    with zipado:
        try:
            indice = json.loads(_ler(zipado, "pacote.json", LIMITE_MANIFESTO).decode("utf-8"))
            lista = indice["vistorias"]
            if indice.get("formato") not in FORMATOS or indice.get("v") != 1 or not isinstance(lista, list):
                raise ValueError
        except (RotaErro, ValueError, KeyError, TypeError, AttributeError):
            raise RotaErro(RUIM)
        r = {"aplicadas": 0, "revisao": 0, "ja_recebidas": 0, "erros": []}
        for vuuid in lista:
            try:
                r[_importar_uma(app, zipado, str(vuuid), usuario)] += 1
            except RotaErro as e:
                r["erros"].append(f"{str(vuuid)[:8]}: {e}")
        return r


def receber(p):
    """O arquivo pode ter vários GB: vai direto para o disco, em blocos, e só depois é lido."""
    u = p.exigir_admin()
    n = int(p.h.headers.get("Content-Length") or 0)
    if n > LIMITE_ARQUIVO:
        raise RotaErro("Arquivo grande demais.", 413)
    temporario = _pasta_temp(p.app) / f"importacao_{secrets.token_hex(8)}.pharos"
    try:
        with open(temporario, "wb") as saida:
            falta = n
            while falta:
                bloco = p.h.rfile.read(min(BLOCO, falta))
                if not bloco:
                    raise RotaErro("O arquivo chegou incompleto. Envie novamente.")
                saida.write(bloco)
                falta -= len(bloco)
        p.json({"ok": True, **importar_arquivo(p.app, temporario, u)})
    finally:
        temporario.unlink(missing_ok=True)


def _pasta_temp(app):
    pasta = app.dados / "temp"
    pasta.mkdir(parents=True, exist_ok=True)
    return pasta
