import base64
import io
import unittest
from pathlib import Path

from PIL import Image

from sigfrota import assinaturas
from sigfrota.erros import RotaErro


def png_b64(cor=(0, 0, 0)):
    buf = io.BytesIO()
    Image.new("RGB", (20, 10), cor).save(buf, "PNG")
    return base64.b64encode(buf.getvalue()).decode()


class TesteAssinaturas(unittest.TestCase):
    def test_leitura(self):
        self.assertIsNone(assinaturas.ler_assinaturas({}))
        with self.assertRaises(RotaErro):
            assinaturas.ler_assinaturas({"assinaturas": {"vistoriador": "xxx"}})
        with self.assertRaises(RotaErro):  # sem responsável e sem motivo
            assinaturas.ler_assinaturas({"assinaturas": {"vistoriador": png_b64()}})
        r = assinaturas.ler_assinaturas({"assinaturas": {"vistoriador": png_b64(), "sem_responsavel": "Ausente"}})
        self.assertIsNone(r["responsavel"])
        with self.assertRaises(RotaErro):  # responsável sem nome
            assinaturas.ler_assinaturas({"assinaturas": {"vistoriador": png_b64(),
                                                         "responsavel": {"imagem": png_b64()}}})
        r = assinaturas.ler_assinaturas({"assinaturas": {"vistoriador": png_b64(),
                                                         "responsavel": {"nome": "Zé", "imagem": png_b64()}}})
        self.assertEqual(r["responsavel"]["nome"], "Zé")

    def test_integridade_muda(self):
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            pasta = Path(d)
            (pasta / "a.jpg").write_bytes(b"foto-1")
            v = {"ident": "i", "vistoriador_nome": "V", "situacao": "Em uso", "puladas": "[]", "fim": "2026-01-01 10:00:00"}
            fotos = [{"etapa": "frente", "seq": 1, "legenda": "", "arquivo": "a.jpg"}]
            c1 = assinaturas.integridade(v, fotos, pasta)
            self.assertEqual(c1, assinaturas.integridade(v, fotos, pasta))
            (pasta / "a.jpg").write_bytes(b"foto-2")
            self.assertNotEqual(c1, assinaturas.integridade(v, fotos, pasta))
            (pasta / "a.jpg").write_bytes(b"foto-1")
            v["odometro"] = "10"
            self.assertNotEqual(c1, assinaturas.integridade(v, fotos, pasta))

    def test_gravar_e_ler(self):
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            lidas = assinaturas.ler_assinaturas({"assinaturas": {"vistoriador": png_b64(),
                                                                 "sem_responsavel": "Ninguém"}})
            assinaturas.gravar_imagens(d, "12345678-aaaa", lidas)
            v = {"assinaturas": assinaturas.registro_de_assinaturas(lidas, "12345678-aaaa", "2026-01-01 10:00:00", "x")}
            a = assinaturas.assinaturas_de(v, [], d)
            self.assertTrue(a["vistoriador"].exists())
            self.assertFalse(a["intacta"])


if __name__ == "__main__":
    unittest.main()
