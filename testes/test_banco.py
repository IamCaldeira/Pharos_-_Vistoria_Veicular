import unittest

from sigfrota.db import base_id
from testes.apoio import limpar, novo_app


class TesteBanco(unittest.TestCase):
    def setUp(self):
        self.app, self.pasta = novo_app()

    def tearDown(self):
        limpar(self.app, self.pasta)

    def test_ident_e_versao_mudam(self):
        b = self.app.banco
        vid = b.inserir("veiculos", {"chave": "ABC1D23", "placa": "ABC1D23"})
        v = b.um("SELECT * FROM veiculos WHERE id=?", vid)
        self.assertEqual(len(v["ident"]), 32)
        b.atualizar("veiculos", {"situacao": "Em uso"}, vid)
        v2 = b.um("SELECT * FROM veiculos WHERE id=?", vid)
        self.assertTrue(v2["versao"] and v2["versao"] != v["versao"])
        # cadastro não muda a versão
        b.atualizar("veiculos", {"ano": "2020"}, vid)
        self.assertEqual(b.um("SELECT versao FROM veiculos WHERE id=?", vid)["versao"], v2["versao"])
        self.assertEqual(len(base_id(b)), 32)

    def test_tx_desfaz(self):
        b = self.app.banco
        with self.assertRaises(RuntimeError):
            with b.tx():
                b.inserir("veiculos", {"chave": "X1"})
                raise RuntimeError()
        self.assertIsNone(b.um("SELECT 1 FROM veiculos WHERE chave='X1'"))


if __name__ == "__main__":
    unittest.main()
