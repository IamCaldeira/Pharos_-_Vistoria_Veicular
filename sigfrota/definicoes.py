"""Listas fixas do sistema (o app as recebe em /api/app/dados)."""

ETAPAS = [
    {"id": "frente", "titulo": "Frente do veículo"},
    {"id": "traseira", "titulo": "Traseira do veículo"},
    {"id": "lateral_esquerda", "titulo": "Lateral esquerda"},
    {"id": "lateral_direita", "titulo": "Lateral direita"},
    {"id": "placa_patrimonio", "titulo": "Placa e/ou plaqueta de patrimônio"},
    {"id": "chassi_serie", "titulo": "Chassi ou plaqueta de série", "dica": "Quando estiver acessível."},
    {"id": "painel", "titulo": "Painel (hodômetro/horímetro)"},
    {"id": "interior", "titulo": "Interior (bancos/cabine)"},
    {"id": "pneus", "titulo": "Pneus", "multi": True,
     "dica": "Recomendado: 2 fotos (lado esquerdo e lado direito). "
             "Máquinas e caminhões: quantas forem necessárias. Legenda opcional."},
    {"id": "avarias", "titulo": "Avarias visíveis", "multi": True, "avarias": True,
     "dica": "Uma foto por avaria, com legenda opcional (ex.: lanterna traseira "
             "quebrada). Se não houver, toque em “Sem avarias visíveis”."},
    {"id": "motor", "titulo": "Compartimento do motor (visão geral)"},
]
SITUACOES = ["Em uso", "Parado", "Em oficina", "Inservível / sucata", "Não localizado"]
TIPOS = ["Automóvel", "Caminhonete / Utilitário", "Van / Micro-ônibus", "Ônibus", "Ambulância",
         "Caminhão", "Motocicleta", "Trator", "Retroescavadeira", "Motoniveladora",
         "Pá-carregadeira", "Escavadeira", "Rolo compactador", "Implemento / Reboque", "Outro"]
CAD = ["patrimonio", "placa", "tipo", "marca_modelo", "carroceria", "ano", "chassi", "motor",
       "renavam", "secretaria", "posse", "cedente", "cessionario", "manutencao_cessionario",
       "local_cadastro", "responsavel", "situacao_cadastro"]
TIPOS_VISTORIA = [("periodica", "Periódica"), ("entrega", "Entrega a motorista"),
                  ("devolucao", "Devolução"), ("cessao", "Cessão a terceiros"), ("sinistro", "Sinistro")]
VIST = ["tipo_vistoria", "motorista_matricula", "tipo_detalhe", "situacao", "odometro", "local_visto",
        "uso_local", "motorista", "plotado", "placa_legivel", "parabrisa_quebrado",
        "farois_funcionando", "farois_problema", "categoria", "placa_patrimonial",
        "placa_patrimonial_nova", "obs", "pendencia_grave", "pendencia_grave_motivo"]
ITENS = [("estepe", "Estepe"), ("triangulo", "Triângulo"), ("macaco", "Macaco"),
         ("chave_roda", "Chave de roda")]
PLOTAGEM = ["Não", "Sim (Prefeitura)", "Sim (Convênio)"]
GPS_RUIM = 50  # metros

# colunas que fazem parte da vistoria (as de cadastro não contam para a versão)
COLUNAS_VISTORIA = [
    "status", "tipo_vistoria", "motorista_matricula", "tipo_detalhe", "situacao", "odometro",
    "local_visto", "uso_local", "motorista", "plotado", "placa_legivel", "parabrisa_quebrado",
    "farois_funcionando", "farois_problema", "categoria", "placa_patrimonial",
    "placa_patrimonial_nova", "placa_patrimonial_anterior", "obs", "itens", "roteiro", "puladas",
    "sem_avarias", "inicio", "fim", "lat", "lon", "acc", "pendencia_grave", "pendencia_grave_motivo",
]

ORGANIZACAO = {
    "nome": "Prefeitura Municipal de Caldeira de Minas",
    "departamento": "Departamento de Patrimônio",
    "brasao_url": "/web/brasao.png",
}

ROTULO_FLAGS = {
    "pendencia_grave": "Pendência grave (não pode rodar)",
    "nao_localizado": "Não localizado",
    "campo": "Cadastrado em campo",
    "sem_gps": "Sem GPS",
    "gps_impreciso": "GPS impreciso",
    "puladas": "Fotos puladas",
    "avarias": "Com avarias",
    "itens_faltando": "Itens de segurança ausentes",
    "placa_ilegivel": "Placa ilegível",
    "parabrisa_quebrado": "Para-brisa quebrado",
    "farois_defeito": "Faróis/lanternas com defeito",
    "sem_placa_patr": "Sem placa patrimonial",
    "hodometro": "Hodômetro suspeito",
    "devolvida": "Vistoria devolvida",
}

ALIASES = {
    "patrimonio": ["patrimonio", "npatrimonio", "numpatrimonio", "numeropatrimonio", "nrpatrimonio",
                   "nopatrimonio", "tombo", "plaqueta", "codigo", "codigopatrimonio", "patrimonionumero"],
    "placa": ["placa", "placas"],
    "tipo": ["tipo", "especie", "categoria", "tipodoveiculo", "tipoveiculo"],
    "marca_modelo": ["marcamodelo", "marcaemodelo", "veiculo", "descricao", "modeloveiculo", "descricaodobem"],
    "_marca": ["marca", "fabricante"],
    "_modelo": ["modelo"],
    "carroceria": ["carroceria", "implementocarroceria"],
    "ano": ["ano", "anofabricacao", "anomodelo", "anofab", "fabricacao", "anomodfab"],
    "chassi": ["chassi", "chassis", "chassiserie", "chassinserie", "chassiouserie", "nserie",
               "numerodeserie", "numeroserie", "serie", "nroserie", "nodeserie", "chassinumeroserie",
               "numerochassi", "nchassi"],
    "motor": ["motor", "nmotor", "numeromotor", "numerodomotor"],
    "renavam": ["renavam"],
    "secretaria": ["secretaria", "orgao", "lotacao", "setor", "departamento", "unidade",
                   "secretariadestino", "secretariaresponsavel"],
    "posse": ["posse", "situacaodeposse", "propriedade"],
    "cedente": ["cedente", "quemcede", "cedidopor"],
    "cessionario": ["cessionario", "cedidoa", "cedidopara"],
    "manutencao_cessionario": ["manutencaocessionario", "cessionariopagamanutencao"],
    "local_cadastro": ["local", "localizacao", "garagem", "endereco", "localatual"],
    "responsavel": ["responsavel", "motorista", "operador", "condutor", "detentor"],
    "situacao_cadastro": ["situacao", "situacaocadastro", "status", "condicao", "estado", "situacaoatual"],
}
CONTEM = [("chassi", "chassi"), ("serie", "chassi"), ("renavam", "renavam"), ("patrimonio", "patrimonio"),
          ("placa", "placa"), ("secretaria", "secretaria"), ("responsavel", "responsavel"),
          ("motorista", "responsavel")]
