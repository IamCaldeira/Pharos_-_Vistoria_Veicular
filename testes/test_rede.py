import io
import json
import unittest

from PIL import Image

from pharos import certificados, marca
from pharos.rotas import paginas
from testes.apoio import Ambiente


class TesteRede(unittest.TestCase):
    def setUp(self):
        self.amb = Ambiente()

    def tearDown(self):
        self.amb.fechar()

    def test_certificados_e_pareamento(self):
        app = self.amb.app
        self.assertIsNotNone(certificados.preparar_certificado(app))
        self.assertIsNotNone(certificados.preparar_certificado_app(app))
        app.app_ativo = True
        t = json.loads(paginas.texto_pareamento(app))
        self.assertEqual(t["app"], paginas.ID_PAREAMENTO)
        self.assertEqual(t["enderecos"], [f"https://192.168.0.10:{app.porta_app}"])
        self.assertEqual(len(t["ca_sha256"]), 64)
        # o aplicativo baixa a autoridade sem login e confere a impressão digital do QR
        st, pem, _ = self.amb.cliente().pedir("GET", "/app-ca.crt")
        self.assertEqual(st, 200)
        self.assertEqual(pem.count(b"-----BEGIN CERTIFICATE-----"), 1)
        adm = self.amb.admin()
        st, r = adm.json("GET", "/api/app/pareamento")
        self.assertEqual(st, 200)
        self.assertEqual(json.loads(r["texto"])["v"], 1)
        st, dados, _ = adm.pedir("GET", "/qr.svg?url=" + r["texto"].replace('"', "%22").replace("{", "%7B").replace("}", "%7D"))
        self.assertEqual(st, 200)
        self.assertIn(b"<svg", dados)

    def test_marca_dagua(self):
        buf = io.BytesIO()
        Image.new("RGB", (800, 600), (120, 130, 140)).save(buf, "JPEG")
        saida, ext = marca.aplicar_marca(buf.getvalue(), "2026-12-09 10:30:00", lambda *a: None)
        self.assertEqual(ext, "jpg")
        im = Image.open(io.BytesIO(saida))
        self.assertEqual(im.size, (800, 600))
        # o canto inferior direito recebeu o selo (azul escuro)
        r, g, b = im.getpixel((780 - 10, 590 - 30))
        self.assertNotEqual((r, g, b), (120, 130, 140))
        # arquivo que não é imagem volta como veio
        dados, _ = marca.aplicar_marca(b"lixo", "2026-12-09 10:30:00", lambda *a: None)
        self.assertEqual(dados, b"lixo")

    def test_estatico_nao_sai_da_pasta(self):
        c = self.amb.cliente()
        self.assertEqual(c.pedir("GET", "/web/../servidor.py")[0] in (403, 404), True)


if __name__ == "__main__":
    unittest.main()
