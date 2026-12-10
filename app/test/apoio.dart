import 'package:app/dominio/modelos.dart';

/// Resposta de /api/app/dados, como o servidor envia.
Map<String, Object?> dadosDoServidor({
  String baseId = 'base1',
  List<Map<String, Object?>>? veiculos,
}) => {
  'ok': true,
  'base_id': baseId,
  'gerado_em': '2026-11-27 07:00:00',
  'organizacao': {
    'nome': 'Prefeitura Municipal de Caldeira de Minas',
    'departamento': 'Departamento de Patrimônio',
    'brasao_url': '/web/brasao.png',
  },
  'etapas': [
    for (final id in const [
      'frente',
      'traseira',
      'lateral_esquerda',
      'lateral_direita',
      'placa_patrimonio',
      'chassi_serie',
      'painel',
      'interior',
    ])
      {'id': id, 'titulo': 'Etapa $id'},
    {'id': 'pneus', 'titulo': 'Pneus', 'multi': true, 'dica': '2 fotos'},
    {
      'id': 'avarias',
      'titulo': 'Avarias visíveis',
      'multi': true,
      'avarias': true,
    },
    {'id': 'motor', 'titulo': 'Compartimento do motor'},
  ],
  'situacoes': [
    'Em uso',
    'Parado',
    'Em oficina',
    'Inservível / sucata',
    'Não localizado',
  ],
  'tipos': ['Automóvel', 'Trator'],
  'itens': [
    {'id': 'estepe', 'titulo': 'Estepe'},
    {'id': 'triangulo', 'titulo': 'Triângulo'},
    {'id': 'macaco', 'titulo': 'Macaco'},
    {'id': 'chave_roda', 'titulo': 'Chave de roda'},
  ],
  'gps_ruim': 50,
  'veiculos': veiculos ?? [veiculoDoServidor()],
};

Map<String, Object?> veiculoDoServidor({
  int id = 12,
  String chave = 'ABC1D23',
  String ident = 'aa',
  String? versao,
  String status = 'pendente',
  String marcaModelo = 'VW Gol',
  String secretaria = 'Saúde',
}) => {
  'id': id,
  'chave': chave,
  'ident': ident,
  'versao': versao,
  'status': status,
  'placa': chave,
  'patrimonio': null,
  'tipo': 'Automóvel',
  'marca_modelo': marcaModelo,
  'ano': '2020',
  'chassi': null,
  'renavam': null,
  'secretaria': secretaria,
  'local_cadastro': 'Garagem',
  'responsavel': null,
  'situacao_cadastro': null,
  'origem': 'importado',
  'alertas': <String>[],
};

Config configDeTeste() => Config.fromServidor(dadosDoServidor());

Foto fotoDe(String etapa, {int seq = 1, String? uuid}) => Foto(
  uuid:
      uuid ??
      '00000000-0000-0000-0000-${etapa.hashCode.abs().toString().padLeft(12, '0').substring(0, 12)}',
  etapa: etapa,
  seq: seq,
  quando: '2026-11-27 08:05:00',
  arquivo: '$etapa.jpg',
  pronta: true,
  sha256: 'a' * 64,
  tamanho: 10,
);

/// Vistoria pronta para concluir, salvo o que for sobrescrito.
Vistoria vistoria({
  String situacao = 'Em uso',
  String farois = '',
  String problema = '',
  String categoria = '',
  String placaPatrimonial = '',
  List<String>? fotos,
  int? veiculoId = 12,
  Map<String, String>? cadastro,
}) {
  final original = {'placa': 'ABC1D23', 'secretaria': 'Saúde'};
  return Vistoria(
      uuid: '11111111-1111-1111-1111-111111111111',
      veiculoId: veiculoId,
      idLocal: veiculoId ?? -1,
      ident: veiculoId == null ? null : 'aa',
      chave: 'ABC1D23',
      baseId: 'base1',
      cadastroOriginal: veiculoId == null ? {} : original,
      cadastro: cadastro ?? original,
      vistoriadorNome: 'Vitor',
      vistoriadorMatricula: '2',
    )
    ..dados.addAll({
      'situacao': situacao,
      'farois_funcionando': farois,
      'farois_problema': problema,
      'categoria': categoria,
      'placa_patrimonial': placaPatrimonial,
    })
    ..fotos.addAll([
      for (final e in fotos ?? configDeTeste().etapas.map((e) => e.id))
        fotoDe(e),
    ]);
}
