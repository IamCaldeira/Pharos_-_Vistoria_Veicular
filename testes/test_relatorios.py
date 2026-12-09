"""PDFs: relatório do veículo, histórico, comparativo, consolidados e verificação (sem QR Code)."""
import re
import unittest

from sigfrota.definicoes import ETAPAS
from testes.test_sync import TesteSync


def texto_pdf(caminho):
    from pypdf import PdfReader  # só se estiver instalado
    return "\n".join(p.extract_text() or "" for p in PdfReader(str(caminho)).pages)


class TesteRelatorios(TesteSync):
    def concluir(self):
        dados = self.app.json("GET", "/api/app/dados")[1]
        etapas = [e["id"] for e in ETAPAS if e["id"] != "avarias"]
        m, blobs = self.manifesto(dados, "ABC1D23", etapas)
        st, r = self.enviar(m, blobs)
        self.assertEqual(r["estado"], "aplicada", r)
        self.assertTrue(r.get("pdf"), r)  # a finalização já gera o PDF
        return r["veiculo_id"], m, etapas

    def test_pdf_do_veiculo_e_verificacao(self):
        vid, m, _ = self.concluir()
        rel = self.amb.app.rel_dir / "ABC1D23_relatorio.pdf"
        self.assertTrue(rel.exists())
        dados = rel.read_bytes()
        self.assertTrue(dados.startswith(b"%PDF"))
        # sem QR Code: nenhuma imagem de código embutida e o texto manda verificar por número e código
        reg = self.amb.app.banco.um("SELECT * FROM relatorios WHERE arquivo='ABC1D23_relatorio.pdf'")
        self.assertRegex(reg["numero"], r"^\d{4}/\d{5}$")
        publico = self.amb.cliente()
        st, html, _ = publico.pedir("GET", f"/verificar?n={reg['numero']}&c={reg['codigo']}")
        self.assertIn("Relatório autêntico", html.decode())
        st, html, _ = publico.pedir("GET", f"/verificar?n={reg['numero']}&c=XXXXX-XXXXX")
        self.assertIn("não encontrado", html.decode())

    def test_conteudo_do_pdf(self):
        try:
            import pypdf  # noqa: F401
        except ImportError:
            self.skipTest("pypdf não instalado")
        self.concluir()
        t = texto_pdf(self.amb.app.rel_dir / "ABC1D23_relatorio.pdf")
        for esperado in ("Periódica", "Hodômetro", "ASSINATURAS", "Código de integridade", "intacta",
                         "Controle nº", "Ninguém no local"):
            self.assertIn(esperado, t)
        self.assertNotIn("QR", t)

    def test_historico_e_comparativo(self):
        vid, m, etapas = self.concluir()
        adm = self.adm
        adm.json("POST", f"/api/veiculos/{vid}/conferencia", {"decisao": "devolver", "motivo": "x", "etapas": ["frente"]})
        dados2 = self.app.json("GET", "/api/app/dados")[1]
        m2, b2 = self.manifesto(dados2, "ABC1D23", ["frente"], complemento=["frente"], anterior=m["uuid"])
        m2["dados"]["odometro"] = "100"  # diminuiu: vira destaque
        st, r = self.enviar(m2, b2)
        self.assertEqual(r["estado"], "aplicada", r)
        h = adm.json("GET", f"/api/veiculos/{vid}/historico")[1]["vistorias"][0]
        st, r = adm.json("POST", f"/api/historico/{h['id']}/pdf")
        self.assertEqual(st, 200, r)
        self.assertTrue((self.amb.app.rel_dir / r["url"].rsplit("/", 1)[1]).read_bytes().startswith(b"%PDF"))
        st, r = adm.json("POST", f"/api/historico/{h['id']}/comparativo", {})
        self.assertEqual(st, 200, r)
        arq = self.amb.app.rel_dir / r["url"].rsplit("/", 1)[1]
        self.assertTrue(arq.read_bytes().startswith(b"%PDF"))
        # o PDF é servido a quem tem acesso
        st, corpo, cab = adm.pedir("GET", r["url"])
        self.assertEqual((st, corpo[:4]), (200, b"%PDF"))

    def test_comparar_destaca_pioras(self):
        from sigfrota.relatorio.comparativo import comparar
        a = {"v": {"odometro": "1000", "categoria": "Veículo", "itens_obj": {"estepe": True}, "tipo_vistoria": "entrega",
                   "pendencia_grave": "Não"}, "fotos": []}
        d = {"v": {"odometro": "900", "categoria": "Veículo", "itens_obj": {"estepe": False}, "tipo_vistoria": "devolucao",
                   "pendencia_grave": "Sim", "pendencia_grave_motivo": "Freio"},
             "fotos": [{"etapa": "avarias", "arquivo": "x.jpg", "legenda": "Amassado"}]}
        _, destaques, _ = comparar(a, d)
        texto = " | ".join(destaques)
        for esperado in ("hodômetro diminuiu", "Item que sumiu: Estepe", "Pendência grave nova: Freio", "Avaria nova: Amassado"):
            self.assertIn(esperado, texto)

    def test_painel_e_assinatura_na_ficha(self):
        vid, m, _ = self.concluir()
        st, corpo, _ = self.adm.pedir("GET", "/")
        self.assertIn(b"painel-extra.js", corpo)
        self.assertNotIn(b"/m\"", corpo)  # o celular.html foi substituído pelo aplicativo
        st, js, _ = self.adm.pedir("GET", "/web/painel-extra.js")
        self.assertEqual(st, 200)
        ficha = self.adm.json("GET", f"/api/veiculos/{vid}")[1]
        a = ficha["assinatura"]
        self.assertTrue(a["intacta"])
        self.assertEqual(a["sem_responsavel"], "Ninguém no local")
        st, img, cab = self.adm.pedir("GET", a["vistoriador"])
        self.assertEqual((st, img[1:4]), (200, b"PNG"))
        self.assertEqual(self.adm.pedir("GET", f"/api/veiculos/{vid}/assinatura/responsavel")[0], 404)

    def test_consolidados_e_permissao(self):
        self.concluir()
        for caminho, corpo in (("/api/relatorio_geral", {}), ("/api/relatorio_secretaria", {"secretaria": "Saúde"}),
                               ("/api/relatorio_pendencias", {})):
            st, r = self.adm.json("POST", caminho, corpo)
            self.assertEqual(st, 200, (caminho, r))
            self.assertTrue((self.amb.app.rel_dir / r["url"].rsplit("/", 1)[1]).read_bytes().startswith(b"%PDF"))
        st, r = self.adm.json("POST", "/api/relatorio_secretaria", {"secretaria": "Inexistente"})
        self.assertEqual(st, 400)
        st, r = self.adm.json("GET", "/api/relatorios")
        self.assertGreaterEqual(len(r["relatorios"]), 4)
        # gestor de outra secretaria não vê o relatório da Saúde
        self.amb.usuario(self.adm, "Gestor Agri", "33", perfil="gestor_secretaria", secretaria="Agricultura")
        g = self.amb.cliente()
        g.json("POST", "/api/login", {"matricula": "33", "senha": "1234"})
        st, r = g.json("GET", "/relatorios/ABC1D23_relatorio.pdf")
        self.assertIn(st, (403, 404))


del TesteSync  # evita rodar de novo os testes herdados
if __name__ == "__main__":
    unittest.main()
