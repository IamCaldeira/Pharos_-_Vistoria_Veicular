import unittest

from testes.apoio import Ambiente


class TesteAcesso(unittest.TestCase):
    def setUp(self):
        self.amb = Ambiente()

    def tearDown(self):
        self.amb.fechar()

    def test_primeiro_admin_e_login(self):
        c = self.amb.cliente()
        self.assertTrue(c.json("GET", "/api/login_info")[1]["precisa_admin"])
        self.assertEqual(c.json("GET", "/api/eu")[0], 401)
        st, r = c.json("POST", "/api/setup", {"nome": "Ana Admin", "matricula": "100", "senha": "abcd"})
        self.assertEqual(st, 200)
        self.assertEqual(r["usuario"]["perfil"], "admin")
        self.assertEqual(c.json("GET", "/api/eu")[1]["usuario"]["nome"], "Ana Admin")
        outro = self.amb.cliente()
        self.assertEqual(outro.json("POST", "/api/setup", {"nome": "Beto", "matricula": "2", "senha": "1234"})[0], 403)

    def test_usuarios_e_perfis(self):
        adm = self.amb.admin()
        self.amb.usuario(adm, "Vera Vistoriadora", "22.222-2")
        self.amb.usuario(adm, "Gil Gestor", "33", "gestor_secretaria", secretaria="SAÚDE")
        st, r = adm.json("POST", "/api/usuarios", {"nome": "Sem Sec", "matricula": "44", "perfil": "gestor_secretaria",
                                                    "senha": "1234"})
        self.assertEqual(st, 400)  # secretaria obrigatória
        v = self.amb.cliente()
        st, r = v.json("POST", "/api/login", {"matricula": "222222", "senha": "1234"})
        self.assertEqual(st, 200)
        self.assertIn("vistoria", r["usuario"]["modulos"])
        self.assertEqual(v.json("GET", "/api/usuarios")[0], 403)
        st, r = self.amb.cliente().json("POST", "/api/login", {"matricula": "222222", "senha": "errada"})
        self.assertEqual(st, 400)

    def test_login_app_devolve_token(self):
        adm = self.amb.admin()
        self.amb.usuario(adm, "Vera", "22")
        app = self.amb.cliente()
        st, r = app.json("POST", "/api/app/login", {"matricula": "22", "senha": "1234"})
        self.assertEqual(st, 200)
        app.token = r["token"]
        self.assertEqual(app.json("GET", "/api/eu")[1]["usuario"]["matricula"], "22")

    def test_bloqueio_apos_erros(self):
        adm = self.amb.admin()
        c = self.amb.cliente()
        for _ in range(5):
            c.json("POST", "/api/login", {"matricula": "1", "senha": "x"})
        self.assertEqual(c.json("POST", "/api/login", {"matricula": "1", "senha": "1234"})[0], 429)

    def test_nao_remove_ultimo_admin(self):
        adm = self.amb.admin()
        self.amb.usuario(adm, "Outro Adm", "9", "admin")
        uid = [u for u in adm.json("GET", "/api/usuarios")[1]["usuarios"] if u["matricula"] == "9"][0]["id"]
        self.assertEqual(adm.json("POST", f"/api/usuarios/{uid}/ativo", {"ativo": False})[0], 200)
        meu = [u for u in adm.json("GET", "/api/usuarios")[1]["usuarios"] if u["matricula"] == "1"][0]["id"]
        self.assertEqual(adm.json("POST", f"/api/usuarios/{meu}/ativo", {"ativo": False})[0], 400)

    def test_auditoria_registra_login(self):
        import time
        self.amb.admin()
        for _ in range(50):  # a auditoria é gravada logo depois da resposta
            regs = self.amb.app.banco.todos("SELECT acao FROM auditoria")
            if regs:
                break
            time.sleep(0.05)
        self.assertTrue(any(r["acao"] == "Criou o primeiro administrador" for r in regs))


if __name__ == "__main__":
    unittest.main()
