"""Secretarias, transferência com termo, correção e auditoria."""
import time
import unittest

from testes.apoio import Ambiente

CSV = ("Patrimonio;Placa;Tipo;Marca/Modelo;Secretaria\n"
       "100;ABC1D23;Automóvel;Fiat Uno;Saúde\n"
       "101;;Trator;MF 4275;Agricultura\n").encode("utf-8")
PDF = b"%PDF-1.4\n%termo de teste\n"


class TesteSecretarias(unittest.TestCase):
    def setUp(self):
        self.amb = Ambiente()
        self.adm = self.amb.admin()
        self.adm.json("POST", "/api/importar?nome=a.csv", corpo=CSV)

    def tearDown(self):
        self.amb.fechar()

    def ids(self):
        return {s["nome"]: s["id"] for s in self.adm.json("GET", "/api/secretarias")[1]["secretarias"]}

    def vid(self, q):
        return self.adm.json("GET", f"/api/veiculos?q={q}")[1]["veiculos"][0]["id"]

    def test_lista_vem_dos_dados_e_crud(self):
        ids = self.ids()
        self.assertEqual(set(ids), {"Saúde", "Agricultura"})
        self.assertEqual(self.adm.json("POST", "/api/secretarias", {"nome": "saude"})[0], 400)  # duplicada
        self.assertEqual(self.adm.json("POST", "/api/secretarias", {"nome": "Obras", "sigla": "sec"})[0], 200)
        st, _ = self.adm.json("POST", f"/api/secretarias/{ids['Saúde']}", {"nome": "Saúde Pública"})
        self.assertEqual(st, 200)
        v = self.adm.json("GET", f"/api/veiculos/{self.vid('uno')}")[1]["veiculo"]
        self.assertEqual(v["secretaria"], "Saúde Pública")  # o nome acompanha os cadastros
        st, _ = self.adm.json("POST", f"/api/secretarias/{ids['Agricultura']}/juntar",
                              {"destino": self.ids()["Saúde Pública"]})
        self.assertEqual(st, 200)
        self.assertEqual(self.adm.json("GET", f"/api/veiculos/{self.vid('mf')}")[1]["veiculo"]["secretaria"],
                         "Saúde Pública")

    def test_transferir_exige_termo_e_grava_historico(self):
        ids = self.ids()
        vid = self.vid("uno")
        base = f"/api/transferencias?tipo=veiculo&id={vid}&destino={ids['Agricultura']}&data=2026-12-01&motivo=Mudou"
        self.assertEqual(self.adm.json("POST", base, corpo=b"")[0], 400)  # sem termo
        self.assertEqual(self.adm.json("POST", base, corpo=b"texto qualquer")[0], 400)  # não é PDF/JPG/PNG
        self.assertEqual(self.adm.json("POST", base.replace("2026-12-01", "2999-01-01"), corpo=PDF)[0], 400)
        st, r = self.adm.json("POST", base, corpo=PDF)
        self.assertEqual(st, 200, r)
        ficha = self.adm.json("GET", f"/api/veiculos/{vid}")[1]
        self.assertEqual(ficha["veiculo"]["secretaria"], "Agricultura")
        t = ficha["transferencias"][0]
        self.assertEqual((t["origem"], t["destino"], t["correcao"]), ("Saúde", "Agricultura", False))
        st, corpo, _ = self.adm.pedir("GET", t["url"])
        self.assertEqual((st, corpo), (200, PDF))
        # mesma secretaria de destino não vale
        self.assertEqual(self.adm.json("POST", base, corpo=PDF)[0], 400)

    def test_correcao_sem_termo_exige_motivo(self):
        ids, vid = self.ids(), self.vid("uno")
        pedido = {"tipo": "veiculo", "id": vid, "destino": ids["Agricultura"]}
        self.assertEqual(self.adm.json("POST", "/api/correcoes", pedido)[0], 400)
        self.assertEqual(self.adm.json("POST", "/api/correcoes", {**pedido, "motivo": "Planilha errada"})[0], 200)
        t = self.adm.json("GET", f"/api/veiculos/{vid}")[1]["transferencias"][0]
        self.assertTrue(t["correcao"])
        self.assertIsNone(t["url"])

    def test_so_admin_mexe_e_gestor_ve_so_nome(self):
        self.amb.usuario(self.adm, "Gestora", "40", perfil="gestor_secretaria", secretaria="Saúde")
        g = self.amb.cliente()
        g.json("POST", "/api/login", {"matricula": "40", "senha": "1234"})
        self.assertEqual(g.json("POST", "/api/secretarias", {"nome": "X"})[0], 403)
        lista = g.json("GET", "/api/secretarias")[1]["secretarias"]
        self.assertNotIn("veiculos", lista[0])

    def test_auditoria(self):
        self.adm.json("POST", "/api/secretarias", {"nome": "Obras"})
        for _ in range(20):  # a gravação acontece depois da resposta
            st, r = self.adm.json("GET", "/api/auditoria?q=Cadastrou+secretaria")
            if r.get("total"):
                break
            time.sleep(0.1)
        self.assertEqual(st, 200)
        self.assertGreaterEqual(r["total"], 1)
        self.assertEqual(r["registros"][0]["modulo"], "Secretarias")
        st, corpo, cab = self.adm.pedir("GET", "/api/auditoria.csv")
        self.assertEqual(st, 200)
        self.assertIn("Data e hora", corpo.decode("utf-8-sig"))
        self.amb.usuario(self.adm, "Comum", "50", perfil="consulta")
        c = self.amb.cliente()
        c.json("POST", "/api/login", {"matricula": "50", "senha": "1234"})
        self.assertEqual(c.json("GET", "/api/auditoria")[0], 403)


if __name__ == "__main__":
    unittest.main()
