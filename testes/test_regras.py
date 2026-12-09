import json
import unittest

from sigfrota import coleta, implementos, posse, regras
from sigfrota.erros import RotaErro
from testes.apoio import limpar, novo_app


class TesteColeta(unittest.TestCase):
    def test_hodometro(self):
        n = coleta.normalizar_hodometro
        self.assertEqual(n("48.250 km"), "48250")
        self.assertEqual(n("0012"), "12")
        self.assertEqual(n("120,5 h"), "120,5")
        self.assertIsNone(n("abc"))
        self.assertEqual(n(""), "")

    def test_tipo_entrega_exige_motorista(self):
        with self.assertRaises(RotaErro):
            coleta.conferir_tipo(None, {"tipo_vistoria": "entrega"})
        coleta.conferir_tipo(None, {"tipo_vistoria": "entrega", "motorista_matricula": "123", "motorista": "João"})
        sets = {"tipo_vistoria": "periodica", "motorista_matricula": "1", "tipo_detalhe": "x"}
        coleta.conferir_tipo(None, sets)
        self.assertEqual((sets["tipo_vistoria"], sets["motorista_matricula"], sets["tipo_detalhe"]), ("", "", ""))

    def test_alerta_hodometro(self):
        app, pasta = novo_app()
        try:
            reg = {"veiculo": {"odometro": "1000"}}
            app.banco.inserir("historico", {"veiculo_ident": "i1", "pasta": "p", "em": "2026-01-01 10:00:00",
                                            "fim": "2026-01-01 10:00:00", "vistoria_uuid": "a",
                                            "registro": json.dumps(reg)})
            v = {"ident": "i1", "odometro": "900", "fim": "2026-01-02 10:00:00", "vistoria_uuid": "b"}
            self.assertIn("Menor", coleta.alerta_hodometro(app, v))
            v["odometro"] = "1100"
            self.assertEqual(coleta.alerta_hodometro(app, v), "")
            v["odometro"] = "9000"
            self.assertIn("Aumento muito grande", coleta.alerta_hodometro(app, v))
        finally:
            limpar(app, pasta)


class TesteRoteiro(unittest.TestCase):
    def test_roteiro(self):
        r = implementos.ler_roteiro({"tipo": "Grade", "conservacao": "Bom", "itens": {"discos": "ok"},
                                     "contagens": {"discos": {"total": "12", "faltando": "2"}}})
        self.assertEqual(r["contagens"]["discos"], {"total": 12, "faltando": 2})
        with self.assertRaises(RotaErro):
            implementos.exigir_roteiro(r, "Em uso")
        with self.assertRaises(RotaErro):
            implementos.ler_roteiro({"tipo": "Grade", "contagens": {"discos": {"total": "1", "faltando": "2"}}})
        self.assertIsNone(implementos.ler_roteiro(None))
        self.assertTrue(any("Discos" in p[0] for p in implementos.problemas_do_roteiro(r)))


class TestePosse(unittest.TestCase):
    def test_planilha(self):
        campos = {"posse": "cedido", "cedente": "Estado"}
        self.assertEqual(posse.posse_da_planilha(campos, {}), "")
        self.assertEqual(campos["posse"], posse.CEDIDO)
        campos = {"posse": "cedido a terceiros"}
        self.assertIn("não gravada", posse.posse_da_planilha(campos, {}))


class TesteRegras(unittest.TestCase):
    def test_flags_e_defeitos(self):
        with self.assertRaises(RotaErro):
            regras.validar_defeitos({"farois_funcionando": "Não"}, {})
        v = {"status": "concluido", "situacao": "Em uso", "lat": None, "puladas": "[]",
             "placa_legivel": "Não", "alerta_hodometro": "x", "conferencia": "devolvida"}
        f = regras.calcular_flags(v, 2)
        for esperado in ("sem_gps", "avarias", "placa_ilegivel", "hodometro", "devolvida"):
            self.assertIn(esperado, f)


if __name__ == "__main__":
    unittest.main()
