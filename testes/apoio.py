"""Apoio dos testes: contexto temporário e servidor HTTP local."""
import json
import shutil
import tempfile
import threading
import urllib.request
from pathlib import Path

from sigfrota.contexto import Contexto


def novo_app():
    pasta = Path(tempfile.mkdtemp(prefix="frota_teste_"))
    app = Contexto(dados=pasta / "dados", web=Path(__file__).resolve().parent.parent / "web")
    app.ips_fixos = ["192.168.0.10"]
    app.log = lambda *a, **k: None
    return app, pasta


def limpar(app, pasta):
    app.fechar()
    shutil.rmtree(pasta, ignore_errors=True)
