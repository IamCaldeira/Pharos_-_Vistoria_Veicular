import json
import unittest

from testes.apoio import Ambiente

CSV = ("Patrimonio;Placa;Tipo;Marca/Modelo;Secretaria\n"
       "100;ABC1D23;Automóvel;Fiat Uno;Saúde\n"
       "101;;Trator;MF 4275;Agricultura\n").encode("utf-8")


class TesteVeiculos(unittest.TestCase):
    def setUp(self):
        self.amb = Ambiente()
        self.adm = self.amb.admin()

    def tearDown(self):
        self.amb.fechar()

    def importar(self):
        st, r = self.adm.json("POST", "/api/importar?nome=a.csv", corpo=CSV)
        self.assertEqual(st, 200, r)
        return r

    def test_importar_e_listar(self):
        r = self.importar()
        self.assertEqual((r["inseridos"], r["atualizados"]), (2, 0))
        self.assertEqual(self.importar()["atualizados"], 2)
        vs = self.adm.json("GET", "/api/veiculos")[1]["veiculos"]
        self.assertEqual({v["chave"] for v in vs}, {"ABC1D23", "PAT101"})
        self.assertEqual(self.adm.json("GET", "/api/veiculos?q=uno")[1]["veiculos"][0]["chave"], "ABC1D23")
        self.assertEqual(self.adm.json("GET", "/api/resumo")[1]["total"], 2)

    def test_ficha_salvar_e_excluir(self):
        self.importar()
        vid = self.adm.json("GET", "/api/veiculos?q=uno")[1]["veiculos"][0]["id"]
        st, r = self.adm.json("POST", f"/api/veiculos/{vid}/salvar", {"ano": "2021", "odometro": "48.250 km"})
        self.assertEqual(st, 200, r)
        self.assertEqual(r["veiculo"]["ano"], "2021")
        self.assertEqual(r["veiculo"]["odometro"], "48250")
        st, r = self.adm.json("POST", f"/api/veiculos/{vid}/salvar", {"odometro": "abc"})
        self.assertEqual(st, 400)
        st, r = self.adm.json("POST", f"/api/veiculos/{vid}/salvar", {"secretaria": "Outra"})
        self.assertEqual(st, 400)  # só por transferência
        ficha = self.adm.json("GET", f"/api/veiculos/{vid}")[1]
        self.assertIn("providencias", ficha)
        self.assertEqual(self.adm.json("POST", f"/api/veiculos/{vid}/excluir")[0], 200)
        self.assertEqual(self.adm.json("GET", f"/api/veiculos/{vid}")[0], 404)

    def test_recorte_por_secretaria(self):
        self.importar()
        self.amb.usuario(self.adm, "Gil", "33", "gestor_secretaria", secretaria="Saúde")
        g = self.amb.cliente()
        g.json("POST", "/api/login", {"matricula": "33", "senha": "1234"})
        vs = g.json("GET", "/api/veiculos")[1]["veiculos"]
        self.assertEqual([v["chave"] for v in vs], ["ABC1D23"])
        outro = self.adm.json("GET", "/api/veiculos?q=MF")[1]["veiculos"][0]["id"]
        self.assertEqual(g.json("GET", f"/api/veiculos/{outro}")[0], 404)

    def test_exportar_e_modelo(self):
        self.importar()
        st, dados, _ = self.adm.pedir("GET", "/api/exportar.csv")
        self.assertEqual(st, 200)
        self.assertIn(b"ABC1D23", dados)
        st, dados, _ = self.adm.pedir("GET", "/api/modelo.csv")
        self.assertIn(b"PREENCHA ABAIXO", dados)

    def test_zerar_banco(self):
        self.importar()
        self.assertEqual(self.adm.json("POST", "/api/zerar_banco", {"confirmacao": "x"})[0], 400)
        st, r = self.adm.json("POST", "/api/zerar_banco", {"confirmacao": "ZERAR"})
        self.assertEqual((st, r["apagados"]), (200, 2))
        self.assertEqual(self.adm.json("GET", "/api/resumo")[1]["total"], 0)


if __name__ == "__main__":
    unittest.main()
