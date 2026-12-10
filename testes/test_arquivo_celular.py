"""Arquivo de reserva do celular (.pharos): importado pelo painel quando o Wi-Fi falha."""
import io
import json
import unittest
import zipfile

from pharos.definicoes import ETAPAS
from testes import test_sync


def pacote(vistorias, formato="pharos", trocar=None):
    """ZIP como o aplicativo grava: pacote.json + vistorias/<uuid>/manifesto.json e <foto>.jpg."""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        z.writestr("pacote.json", json.dumps({"formato": formato, "v": 1, "vistorias": [m["uuid"] for m, _ in vistorias]}))
        for m, blobs in vistorias:
            z.writestr(f"vistorias/{m['uuid']}/manifesto.json", json.dumps(m))
            for fid, corpo in blobs.items():
                z.writestr(f"vistorias/{m['uuid']}/{fid}.jpg", (trocar or {}).get(fid, corpo))
    return buf.getvalue()


class TesteArquivoCelular(unittest.TestCase):
    # o mesmo ambiente e os mesmos manifestos dos testes de envio pela rede
    base = test_sync.TesteSync
    setUp, tearDown, manifesto, enviar = base.setUp, base.tearDown, base.manifesto, base.enviar

    def importar(self, corpo, cliente=None):
        return (cliente or self.adm).json("POST", "/api/app/importar", corpo=corpo)

    def test_importa_aplica_e_repetir_nao_duplica(self):
        dados = self.app.json("GET", "/api/app/dados")[1]
        etapas = [e["id"] for e in ETAPAS if e["id"] != "avarias"]
        um = self.manifesto(dados, "ABC1D23", etapas)
        st, r = self.importar(pacote([um]))
        self.assertEqual(st, 200, r)
        self.assertEqual((r["aplicadas"], r["revisao"], r["ja_recebidas"], r["erros"]), (1, 0, 0, []))
        envio = self.adm.json("GET", "/api/app/envios")[1]["envios"][0]
        self.assertEqual((envio["estado"], envio["origem"]), ("aplicada", "arquivo"))
        # o mesmo arquivo de novo, ou depois pela rede: nada é aplicado duas vezes
        st, r = self.importar(pacote([um]))
        self.assertEqual((r["aplicadas"], r["ja_recebidas"]), (0, 1))
        st, r = self.enviar(*um)
        self.assertEqual(r["estado"], "aplicada")

    def test_uma_com_erro_nao_impede_as_outras(self):
        dados = self.app.json("GET", "/api/app/dados")[1]
        etapas = [e["id"] for e in ETAPAS if e["id"] != "avarias"]
        boa = self.manifesto(dados, "ABC1D23", etapas)
        ruim = self.manifesto(dados, "ABC1D23", etapas)
        fid = next(iter(ruim[1]))
        st, r = self.importar(pacote([ruim, boa], formato="sigfrota", trocar={fid: b"foto alterada"}))
        self.assertEqual(st, 200, r)
        self.assertEqual(r["aplicadas"], 1)
        self.assertEqual(len(r["erros"]), 1)
        self.assertIn("incompleta ou alterada", r["erros"][0])

    def test_recusa_o_que_nao_e_arquivo_do_pharos_e_quem_nao_e_admin(self):
        st, r = self.importar(b"isto nao e um zip")
        self.assertEqual(st, 400)
        self.assertIn("não é um arquivo de vistorias do Pharos", r["erro"])
        st, r = self.importar(pacote([], formato="outro"))
        self.assertEqual(st, 400)
        st, r = self.importar(pacote([]), cliente=self.app)  # vistoriador
        self.assertEqual(st, 403)


if __name__ == "__main__":
    unittest.main()
