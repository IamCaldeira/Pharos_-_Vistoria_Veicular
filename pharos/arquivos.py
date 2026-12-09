"""Arquivos de fotos e PDFs."""
import shutil
from pathlib import Path


def tipo_imagem(d):
    if d[:2] == b"\xff\xd8":
        return "jpg"
    if d[:8] == b"\x89PNG\r\n\x1a\n":
        return "png"
    if d[4:12] in (b"ftypheic", b"ftypheix", b"ftypmif1", b"ftypheim", b"ftypheis", b"ftyphevc"):
        return "heic"
    if d[:4] == b"RIFF" and d[8:12] == b"WEBP":
        return "webp"
    return "jpg"


def pasta_fotos(app, chave):
    return app.fotos_dir / chave


def pdf_path(app, chave):
    return app.rel_dir / f"{chave}_relatorio.pdf"


def _com_nome(pasta, nome):
    pasta = Path(pasta)
    return sorted(p for p in pasta.iterdir() if p.name.startswith(nome + ".")) if pasta.is_dir() else []


def original_da_pasta(pasta, arquivo):
    """Caminho da foto numa pasta qualquer, preferindo a sem marca d'água."""
    pasta = Path(pasta)
    achado = _com_nome(pasta / "originais", Path(arquivo).stem)
    return achado[0] if achado else pasta / arquivo


def caminho_original(app, chave, arquivo):
    achado = _com_nome(pasta_fotos(app, chave) / "originais", Path(arquivo).stem)
    return achado[0] if achado else None


def guardar_foto_marcada(app, chave, nome_base, dados, marcada, extensao):
    """Grava a foto com marca e, ao lado, o original. Devolve o nome do arquivo salvo."""
    pasta = pasta_fotos(app, chave)
    originais = pasta / "originais"
    originais.mkdir(parents=True, exist_ok=True)
    for antigo in _com_nome(originais, nome_base):
        antigo.unlink(missing_ok=True)
    (originais / f"{nome_base}.{tipo_imagem(dados)}").write_bytes(dados)
    nome = f"{nome_base}.{extensao}"
    (pasta / nome).write_bytes(marcada)
    return nome


def apagar_arquivo_foto(app, chave, arquivo):
    original = caminho_original(app, chave, arquivo)
    if original:
        original.unlink(missing_ok=True)
    (pasta_fotos(app, chave) / arquivo).unlink(missing_ok=True)
    for m in app.mini_dir.glob(f"{chave}__*__{arquivo}.jpg"):
        m.unlink(missing_ok=True)


def mover_para(origem, destino):
    shutil.move(str(origem), str(destino))
