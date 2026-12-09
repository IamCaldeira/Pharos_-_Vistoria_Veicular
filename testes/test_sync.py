"""Fluxo completo do aplicativo: dados, envio da vistoria com fotos, conflito e conferência."""
import base64
import hashlib
import io
import unittest
import uuid

from PIL import Image

from sigfrota.definicoes import ETAPAS
from testes.apoio import Ambiente

CSV = ("Patrimonio;Placa;Tipo;Marca/Modelo;Secretaria\n"
       "100;ABC1D23;Automóvel;Fiat Uno;Saúde\n"
       "101;;Implemento / Reboque;Grade 14 discos;Agricultura\n").encode("utf-8")


def jpeg(cor):
    buf = io.BytesIO()
    Image.new("RGB", (640, 480), cor).save(buf, "JPEG")
    return buf.getvalue()


def png_b64():
    buf = io.BytesIO()
    Image.new("RGB", (30, 10), (0, 0, 0)).save(buf, "PNG")
    return base64.b64encode(buf.getvalue()).decode()


class TesteSync(unittest.TestCase):
    def setUp(self):
        self.amb = Ambiente()
        self.adm = self.amb.admin()
        self.adm.json("POST", "/api/importar?nome=a.csv", corpo=CSV)
        self.amb.usuario(self.adm, "Vera Vistoriadora", "22")
        self.app = self.amb.cliente()
        st, r = self.app.json("POST", "/api/app/login", {"matricula": "22", "senha": "1234"})
        self.app.token = r["token"]

    def tearDown(self):
        self.amb.fechar()

    def manifesto(self, dados_app, chave, etapas, **extra):
        v = next(x for x in dados_app["veiculos"] if x["chave"] == chave)
        fotos, blobs = [], {}
        for i, e in enumerate(etapas):
            corpo = jpeg((i * 20 % 255, 100, 150))
            fid = str(uuid.uuid4())
            blobs[fid] = corpo
            fotos.append({"uuid": fid, "etapa": e, "seq": 1, "legenda": "", "quando": "2026-12-01 09:00:00",
                          "lat": -19.49, "lon": -43.00, "acc": 8.0, "sha256": hashlib.sha256(corpo).hexdigest(),
                          "tamanho": len(corpo)})
        m = {"uuid": str(uuid.uuid4()), "base_id": dados_app["base_id"], "anterior": None,
             "veiculo": {"id": v["id"], "ident": v["ident"], "chave": v["chave"], "base_versao": v["versao"]},
             "cadastro": {}, "novo": None, "cadastro_alterado": {},
             "dados": {"situacao": "Em uso", "odometro": "48.250 km", "categoria": "Veículo",
                       "farois_funcionando": "Sim", "plotado": "Não", "tipo_vistoria": "periodica"},
             "itens": {"estepe": True, "triangulo": True, "macaco": True, "chave_roda": True},
             "puladas": [], "sem_avarias": True,
             "assinaturas": {"vistoriador": png_b64(), "sem_responsavel": "Ninguém no local"},
             "vistoriador": {"nome": "Vera Vistoriadora", "matricula": "22"},
             "inicio": "2026-12-01 09:00:00", "fim": "2026-12-01 09:10:00",
             "gps": {"lat": -19.49, "lon": -43.00, "acc": 8.0}, "fotos": fotos, **extra}
        return m, blobs

    def enviar(self, m, blobs):
        st, r = self.app.json("POST", "/api/app/vistorias", m)
        self.assertEqual(st, 200, r)
        for fid in r["faltam"]:
            st, r2 = self.app.json("POST", f"/api/app/vistorias/{m['uuid']}/fotos/{fid}", corpo=blobs[fid])
            self.assertEqual(st, 200, r2)
        return self.app.json("POST", f"/api/app/vistorias/{m['uuid']}/finalizar")

    def test_fluxo_completo(self):
        dados = self.app.json("GET", "/api/app/dados")[1]
        self.assertEqual(len(dados["veiculos"]), 2)
        self.assertIn("implemento", dados)
        etapas = [e["id"] for e in ETAPAS if e["id"] != "avarias"]
        m, blobs = self.manifesto(dados, "ABC1D23", etapas)
        st, r = self.enviar(m, blobs)
        self.assertEqual((st, r["estado"]), (200, "aplicada"), r)
        # reenviar é inofensivo
        st, r = self.app.json("POST", f"/api/app/vistorias/{m['uuid']}/finalizar")
        self.assertEqual(r["estado"], "aplicada")

        ficha = self.adm.json("GET", f"/api/veiculos/{r['veiculo_id']}")[1]
        v = ficha["veiculo"]
        self.assertEqual((v["status"], v["odometro"], v["conferencia"]), ("concluido", "48250", "aguardando"))
        self.assertEqual(len(v["fotos"]), len(etapas))
        self.assertTrue(v["assinaturas"])
        # a foto salva existe, com marca d'água, e o original fica ao lado
        pasta = self.amb.app.fotos_dir / "ABC1D23"
        self.assertTrue((pasta / v["fotos"][0]["arquivo"]).exists())
        self.assertTrue(any((pasta / "originais").iterdir()))
        self.assertTrue(any((pasta / "assinaturas").iterdir()))

        # conferência: devolver pede etapas; aprovar fecha
        vid = v["id"]
        self.assertEqual(self.adm.json("POST", f"/api/veiculos/{vid}/conferencia", {"decisao": "devolver"})[0], 400)
        st, r = self.adm.json("POST", f"/api/veiculos/{vid}/conferencia",
                              {"decisao": "devolver", "motivo": "Foto escura", "etapas": ["frente"]})
        self.assertEqual((st, r["veiculo"]["conferencia"]), (200, "devolvida"))
        self.assertIn("devolvida", r["veiculo"]["alertas"])

        # complemento só com a etapa devolvida
        dados2 = self.app.json("GET", "/api/app/dados")[1]
        m2, b2 = self.manifesto(dados2, "ABC1D23", ["frente"], complemento=["frente"], anterior=m["uuid"])
        m2["sem_avarias"] = False
        st, r = self.enviar(m2, b2)
        self.assertEqual((st, r["estado"]), (200, "aplicada"), r)
        v = self.adm.json("GET", f"/api/veiculos/{vid}")[1]["veiculo"]
        self.assertEqual(len(v["fotos"]), len(etapas))
        self.assertEqual(v["conferencia"], "aguardando")
        # a vistoria anterior foi guardada no histórico
        hist = self.adm.json("GET", f"/api/veiculos/{vid}/historico")[1]["vistorias"]
        self.assertEqual(len(hist), 1)
        det = self.adm.json("GET", f"/api/historico/{hist[0]['id']}")[1]
        self.assertEqual(len(det["vistoria"]["fotos"]), len(etapas))

    def test_conflito_vai_para_revisao_e_decisao(self):
        dados = self.app.json("GET", "/api/app/dados")[1]
        etapas = [e["id"] for e in ETAPAS if e["id"] != "avarias"]
        m1, b1 = self.manifesto(dados, "ABC1D23", etapas)
        self.assertEqual(self.enviar(m1, b1)[1]["estado"], "aplicada")
        # outra vistoria feita sobre os dados antigos (versão desatualizada)
        m2, b2 = self.manifesto(dados, "ABC1D23", etapas)
        st, r = self.enviar(m2, b2)
        self.assertEqual((r["estado"], r["motivo"]), ("revisao", "vistoria_mais_recente"))
        rev = self.adm.json("GET", "/api/app/revisoes")[1]["revisoes"]
        self.assertEqual(len(rev), 1)
        self.assertIsNotNone(rev[0]["atual"])
        st, r = self.adm.json("POST", f"/api/app/revisoes/{m2['uuid']}", {"decisao": "usar"})
        self.assertEqual((st, r["estado"]), (200, "aplicada"), r)
        self.assertEqual(self.adm.json("GET", "/api/app/revisoes")[1]["revisoes"], [])

    def test_banco_zerado_e_validacoes(self):
        dados = self.app.json("GET", "/api/app/dados")[1]
        etapas = [e["id"] for e in ETAPAS if e["id"] != "avarias"]
        m, b = self.manifesto(dados, "ABC1D23", etapas)
        m["base_id"] = "outra"
        self.assertEqual(self.enviar(m, b)[1]["motivo"], "banco_zerado")
        # faltam etapas
        m, b = self.manifesto(dados, "ABC1D23", ["frente"])
        st, r = self.enviar(m, b)
        self.assertEqual(st, 400)
        self.assertIn("Faltam etapas", r["erro"])
        # foto adulterada
        m, b = self.manifesto(dados, "ABC1D23", etapas)
        st, r = self.app.json("POST", "/api/app/vistorias", m)
        fid = r["faltam"][0]
        st, r = self.app.json("POST", f"/api/app/vistorias/{m['uuid']}/fotos/{fid}", corpo=b"outra coisa")
        self.assertEqual(st, 400)
        # sem login não acessa
        self.assertEqual(self.amb.cliente().json("GET", "/api/app/dados")[0], 401)

    def test_implemento(self):
        dados = self.app.json("GET", "/api/app/dados")[1]
        roteiro = {"tipo": "Grade", "acoplamento": "Arrasto", "acionamento": "Hidráulico", "conservacao": "Regular",
                   "itens": {"estrutura": "ok", "engate": "ok", "pintura": "defeito", "plaqueta": "ok",
                             "protecoes": "na", "hidraulico": "na", "discos": "falta", "mancais": "ok"},
                   "contagens": {"discos": {"total": "14", "faltando": "2"}}}
        etapas = ["frente", "traseira", "lateral_esquerda", "lateral_direita", "placa_patrimonio", "pecas", "pneus"]
        m, b = self.manifesto(dados, "PAT101", etapas, roteiro=roteiro)
        m["dados"]["categoria"] = ""
        st, r = self.enviar(m, b)
        self.assertEqual((st, r["estado"]), (200, "aplicada"), r)
        v = self.adm.json("GET", f"/api/veiculos/{r['veiculo_id']}")[1]["veiculo"]
        self.assertEqual(v["roteiro_obj"]["contagens"]["discos"], {"total": 14, "faltando": 2})
        self.assertEqual(v["etapas_total"], 8)
        # roteiro incompleto é recusado
        m, b = self.manifesto(dados, "PAT101", etapas, roteiro={"tipo": "Grade", "conservacao": "Bom", "itens": {}})
        st, r = self.enviar(m, b)
        self.assertEqual(st, 400)

    def test_providencia_de_pendencia_grave(self):
        dados = self.app.json("GET", "/api/app/dados")[1]
        etapas = [e["id"] for e in ETAPAS if e["id"] != "avarias"]
        m, b = self.manifesto(dados, "ABC1D23", etapas)
        m["dados"].update({"pendencia_grave": "Sim", "pendencia_grave_motivo": "Freio sem pressão"})
        st, r = self.enviar(m, b)
        self.assertEqual(r["estado"], "aplicada")
        ficha = self.adm.json("GET", f"/api/veiculos/{r['veiculo_id']}")[1]
        self.assertEqual(len(ficha["providencias"]), 1)
        pid = ficha["providencias"][0]["id"]
        self.assertEqual(self.adm.json("POST", f"/api/providencias/{pid}/baixar", {})[0], 400)
        self.assertEqual(self.adm.json("POST", f"/api/providencias/{pid}/baixar", {"texto": "Consertado"})[0], 200)
        self.assertEqual(self.adm.json("POST", f"/api/providencias/{pid}/baixar", {"texto": "x"})[0], 400)
        # o vistoriador não dá baixa
        self.assertEqual(self.app.json("POST", f"/api/providencias/{pid}/baixar", {"texto": "x"})[0], 403)


if __name__ == "__main__":
    unittest.main()
