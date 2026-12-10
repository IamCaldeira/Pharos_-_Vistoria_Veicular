"""Servidor real e temporário para os testes de integração do aplicativo (app/test/servidor.dart).

Imprime uma linha JSON com os dados de conexão e encerra quando a entrada padrão fecha.
Uso: python -m testes.servidor_para_app [endereço]   (ex.: 10.0.2.2 para o emulador Android)
"""
import json
import shutil
import sys
import tempfile
from pathlib import Path

from pharos.certificados import preparar_certificado_app
from pharos.contexto import Contexto
from pharos.pedido import iniciar_http, iniciar_https
from pharos.rotas.paginas import texto_pareamento
from pharos.senha import hash_senha
from pharos.util import agora, chave_mat

SENHA = "senha123"


def main():
    endereco = sys.argv[1] if len(sys.argv) > 1 else "127.0.0.1"
    pasta = Path(tempfile.mkdtemp(prefix="pharos-app-"))
    app = Contexto(dados=pasta / "dados", web=Path(__file__).resolve().parent.parent / "web")
    app.ips_fixos = [endereco]
    app.log = lambda *a, **k: print(*a, file=sys.stderr)  # só a linha JSON vai para a saída padrão

    certificado = preparar_certificado_app(app)
    http = iniciar_http(app, 0, "127.0.0.1")
    app.porta_http = http.server_address[1]
    https = iniciar_https(app, 0, certificado[0], certificado[1], "127.0.0.1")
    app.porta_app = https.server_address[1]
    app.app_ativo = True

    h, salt = hash_senha(SENHA)
    with app.banco.tx():
        app.banco.inserir("usuarios", {"nome": "Ana Admin", "matricula": "1", "matricula_chave": chave_mat("1"),
                                       "senha_hash": h, "salt": salt, "perfil": "admin", "ativo": 1})
        for placa, modelo in [("ABC1D23", "VW Gol"), ("XYZ9A88", "Fiat Toro")]:
            app.banco.inserir("veiculos", {"chave": placa, "placa": placa, "marca_modelo": modelo,
                                           "origem": "importado", "criado_em": agora()})

    print(json.dumps({"pareamento": texto_pareamento(app), "matricula": "1", "senha": SENHA,
                      "dados": str(app.dados)}), flush=True)
    sys.stdin.read()  # espera a entrada fechar
    for s in (http, https):
        s.shutdown()
        s.server_close()
    app.fechar()
    shutil.rmtree(pasta, ignore_errors=True)


if __name__ == "__main__":
    main()
