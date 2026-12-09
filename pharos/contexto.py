"""Contexto da aplicação: pastas, portas e banco. Cada função recebe o contexto (app)."""
import socket
import threading
from pathlib import Path

from .db import Banco

RAIZ = Path(__file__).resolve().parent.parent


class Contexto:
    def __init__(self, dados=None, web=None, porta_http=8000, porta_https=8443, porta_app=8444):
        self.raiz = RAIZ
        self.web = Path(web) if web else RAIZ / "web"
        self.dados = Path(dados) if dados else RAIZ / "dados"
        self.fotos_dir = self.dados / "fotos"
        self.rel_dir = self.dados / "relatorios"
        self.mini_dir = self.dados / "miniaturas"
        self.excl_dir = self.dados / "excluidos"
        self.cert_dir = self.dados / "certificado"
        self.arquivo_dir = self.dados / "arquivo"
        self.recebidos_dir = self.dados / "recebidos"
        self.assin_dir = self.dados / "assinaturas"
        for d in (self.dados, self.fotos_dir, self.rel_dir, self.mini_dir, self.excl_dir, self.cert_dir,
                  self.arquivo_dir, self.recebidos_dir):
            d.mkdir(parents=True, exist_ok=True)
        self.banco = Banco(self.dados / "frota.db")
        self.porta_http, self.porta_https, self.porta_app = porta_http, porta_https, porta_app
        self.https_ativo = False
        self.app_ativo = False
        self.limite_upload = 60 * 1024 * 1024
        self.limite_arquivo = 20 * 1024 ** 3
        self.tentativas = {}
        self.ips_fixos = None  # os testes fixam os endereços
        self.log = print
        self.gerar_pdf_veiculo = None  # definido pelo módulo de relatórios
        self.lock = threading.RLock()
        from .relatorio import instalar
        instalar(self)

    def ips_locais(self):
        if self.ips_fixos is not None:
            return self.ips_fixos
        ips = set()
        try:
            for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
                ips.add(info[4][0])
        except OSError:
            pass
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            s.connect(("10.255.255.255", 1))
            ips.add(s.getsockname()[0])
            s.close()
        except OSError:
            pass
        ips = [i for i in ips if not i.startswith("127.") and not i.startswith("169.254.")]
        ips.sort(key=lambda i: (0 if i.startswith("192.168.137.") else 1 if i.startswith("192.168.") else 2, i))
        return ips or ["192.168.137.1"]

    def fechar(self):
        self.banco.fechar()
