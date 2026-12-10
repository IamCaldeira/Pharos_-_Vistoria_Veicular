/// Dados do Pharos no celular.
library;

import 'dart:convert';

import 'implemento.dart';

/// Campos do cadastro patrimonial (mesma ordem do servidor).
const camposCadastro = [
  'patrimonio',
  'placa',
  'tipo',
  'marca_modelo',
  'carroceria',
  'ano',
  'chassi',
  'motor',
  'renavam',
  'secretaria',
  'posse',
  'cedente',
  'cessionario',
  'manutencao_cessionario',
  'local_cadastro',
  'responsavel',
  'situacao_cadastro',
];

/// Situações de posse (os mesmos textos do servidor).
const posseCedido = 'Cedido por terceiros';
const posseEmprestado = 'Próprio cedido a terceiros';
const opcoesPosse = [
  ('', 'Não informado'),
  ('Próprio', 'Próprio do município'),
  (posseCedido, 'Cedido por terceiros ao município'),
  (posseEmprestado, 'Próprio cedido a terceiros'),
];

/// O que falta informar sobre a cessão, ou nulo.
String? faltaNaPosse(Map<String, String> c) {
  bool vazio(String campo) => (c[campo] ?? '').trim().isEmpty;
  if (c['posse'] == posseCedido && vazio('cedente')) {
    return 'Informe quem está cedendo o veículo.';
  }
  if (c['posse'] == posseEmprestado && vazio('cessionario')) {
    return 'Informe a quem o veículo está cedido.';
  }
  return null;
}

/// Cada campo da cessão só vale na sua situação.
void limparPosse(Map<String, String> c) {
  if (!c.containsKey('posse')) return;
  if (c['posse'] != posseCedido) c['cedente'] = '';
  if (c['posse'] != posseEmprestado) {
    c['cessionario'] = '';
    c['manutencao_cessionario'] = '';
  }
}

/// Tipos de vistoria (vazio = periódica), como no servidor.
const tiposVistoria = [
  ('', 'Periódica'),
  ('entrega', 'Entrega a motorista'),
  ('devolucao', 'Devolução'),
  ('cessao', 'Cessão a terceiros'),
  ('sinistro', 'Sinistro'),
];

String nomeTipoVistoria(String id) => tiposVistoria
    .firstWhere((t) => t.$1 == id, orElse: () => tiposVistoria.first)
    .$2;

/// Campos preenchidos na vistoria.
const camposVistoria = [
  'tipo_vistoria',
  'motorista_matricula',
  'tipo_detalhe',
  'situacao',
  'odometro',
  'local_visto',
  'uso_local',
  'motorista',
  'plotado',
  'placa_legivel',
  'parabrisa_quebrado',
  'farois_funcionando',
  'farois_problema',
  'categoria',
  'placa_patrimonial',
  'placa_patrimonial_nova',
  'obs',
  'pendencia_grave',
  'pendencia_grave_motivo',
];

String _texto(Object? v) => v == null ? '' : '$v';

Map<String, String> _mapaDeTexto(Object? m) => {
  for (final e in ((m as Map?) ?? const {}).entries)
    '${e.key}': _texto(e.value),
};

class Etapa {
  const Etapa({
    required this.id,
    required this.titulo,
    this.dica = '',
    this.multi = false,
    this.avarias = false,
  });
  final String id, titulo, dica;
  final bool multi, avarias;
}

class ItemSeguranca {
  const ItemSeguranca(this.id, this.titulo);
  final String id, titulo;
}

/// Opções que vêm do computador: nunca fixas no app.
class Config {
  Config({
    required this.baseId,
    required this.etapas,
    required this.situacoes,
    required this.tipos,
    required this.itens,
    required this.gpsRuim,
    required this.organizacao,
    required this.departamento,
    this.implemento,
    this.etapasImplemento = const [],
  });

  static List<Etapa> _etapas(Object? lista) => [
    for (final e in (lista as List?) ?? const [])
      Etapa(
        id: e['id'] as String,
        titulo: e['titulo'] as String,
        dica: _texto(e['dica']),
        multi: e['multi'] == true,
        avarias: e['avarias'] == true,
      ),
  ];

  factory Config.fromServidor(Map<String, Object?> j) {
    final imp = j['implemento'] as Map?; // computador antigo não manda
    final org = (j['organizacao'] as Map?) ?? const {};
    return Config(
      baseId: _texto(j['base_id']),
      etapas: _etapas(j['etapas']),
      implemento: imp == null ? null : Implemento.fromServidor(imp),
      etapasImplemento: _etapas(imp?['etapas']),
      situacoes: [for (final s in j['situacoes'] as List) '$s'],
      tipos: [for (final t in j['tipos'] as List) '$t'],
      itens: [
        for (final i in j['itens'] as List)
          ItemSeguranca(i['id'] as String, i['titulo'] as String),
      ],
      gpsRuim: (j['gps_ruim'] as num?)?.toDouble() ?? 50,
      organizacao: _texto(org['nome']),
      departamento: _texto(org['departamento']),
    );
  }

  final String baseId, organizacao, departamento;
  final List<Etapa> etapas;
  final List<String> situacoes, tipos;
  final List<ItemSeguranca> itens;
  final double gpsRuim;
  final Implemento? implemento;
  final List<Etapa> etapasImplemento;

  /// A vistoria com roteiro de implemento tem as próprias etapas.
  List<Etapa> etapasDe(Vistoria v) =>
      v.roteiro == null ? etapas : etapasImplemento;
}

/// Veículo como veio do computador.
class Veiculo {
  Veiculo(this.dados);
  final Map<String, Object?> dados;

  int get id => dados['id'] as int;
  String get chave => _texto(dados['chave']);
  String? get ident => dados['ident'] as String?;
  String? get versao => dados['versao'] as String?;
  String get status =>
      _texto(dados['status']).isEmpty ? 'pendente' : _texto(dados['status']);
  String campo(String nome) => _texto(dados[nome]);

  /// Etapas que a conferência mandou refazer (vazio: nada a refazer).
  List<String> get devolvidas {
    if (campo('conferencia') != 'devolvida') return const [];
    final texto = campo('conferencia_etapas');
    return texto.isEmpty
        ? const []
        : [for (final e in jsonDecode(texto) as List) '$e'];
  }

  Map<String, String> get cadastro => {
    for (final c in camposCadastro) c: campo(c),
  };
}

class Usuario {
  const Usuario({
    required this.nome,
    required this.matricula,
    required this.perfil,
    this.modulos,
  });

  factory Usuario.fromJson(Map<Object?, Object?> j) => Usuario(
    nome: _texto(j['nome']),
    matricula: _texto(j['matricula']),
    perfil: _texto(j['perfil']),
    modulos: (j['modulos'] as List?)?.map((m) => '$m').toList(),
  );

  final String nome, matricula, perfil;

  /// Liberados no cadastro. Null: login antigo ou computador que ainda não informa.
  final List<String>? modulos;

  /// Quem decide é o computador; aqui só não mostramos o que ele vai recusar.
  bool pode(String modulo) {
    if (perfil == 'admin') return true;
    return modulos?.contains(modulo) ??
        (perfil == 'vistoriador' &&
            (modulo == 'vistoria' || modulo == 'relatorios'));
  }
}

class Foto {
  Foto({
    required this.uuid,
    required this.etapa,
    required this.seq,
    required this.quando,
    required this.arquivo,
    this.legenda = '',
    this.lat,
    this.lon,
    this.acc,
    this.pronta = false,
    this.sha256 = '',
    this.tamanho = 0,
  });

  factory Foto.fromJson(Map<String, Object?> j) => Foto(
    uuid: j['uuid'] as String,
    etapa: j['etapa'] as String,
    seq: j['seq'] as int,
    quando: j['quando'] as String,
    arquivo: j['arquivo'] as String,
    legenda: _texto(j['legenda']),
    lat: (j['lat'] as num?)?.toDouble(),
    lon: (j['lon'] as num?)?.toDouble(),
    acc: (j['acc'] as num?)?.toDouble(),
    pronta: j['marcada'] == true,
    sha256: _texto(j['sha256']),
    tamanho: (j['tamanho'] as int?) ?? 0,
  );

  final String uuid, etapa, quando;
  final int seq;
  String arquivo, legenda, sha256;
  final double? lat, lon, acc;
  bool pronta; // hash e tamanho já calculados
  int tamanho;

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'etapa': etapa,
    'seq': seq,
    'quando': quando,
    'arquivo': arquivo,
    'legenda': legenda,
    'lat': lat,
    'lon': lon,
    'acc': acc,
    'marcada': pronta,
    'sha256': sha256,
    'tamanho': tamanho,
  };
}

enum EstadoVistoria { andamento, concluida, entregue }

class Vistoria {
  Vistoria({
    required this.uuid,
    required this.idLocal,
    required this.chave,
    required this.baseId,
    required this.cadastroOriginal,
    required Map<String, String> cadastro,
    required this.vistoriadorNome,
    required this.vistoriadorMatricula,
    this.veiculoId,
    this.ident,
    this.baseVersao,
    this.anterior,
  }) : cadastro = Map.of(cadastro);

  factory Vistoria.fromJson(Map<String, Object?> j) {
    final v =
        Vistoria(
            uuid: j['uuid'] as String,
            idLocal: j['id_local'] as int,
            veiculoId: j['veiculo_id'] as int?,
            ident: j['ident'] as String?,
            chave: j['chave'] as String,
            baseId: j['base_id'] as String,
            baseVersao: j['base_versao'] as String?,
            anterior: j['anterior'] as String?,
            cadastroOriginal: _mapaDeTexto(j['cadastro_original']),
            cadastro: _mapaDeTexto(j['cadastro']),
            vistoriadorNome: j['vistoriador_nome'] as String,
            vistoriadorMatricula: j['vistoriador_matricula'] as String,
          )
          ..dados.addAll(_mapaDeTexto(j['dados']))
          ..puladas.addAll([for (final p in j['puladas'] as List) '$p'])
          ..complemento.addAll([
            for (final e in (j['complemento'] as List?) ?? const []) '$e',
          ])
          ..semAvarias = j['sem_avarias'] == true
          ..assinaturas = (j['assinaturas'] as Map?)?.cast<String, Object?>()
          ..roteiro = (j['roteiro'] as Map?)?.cast<String, Object?>()
          ..inicio = j['inicio'] as String?
          ..fim = j['fim'] as String?
          ..lat = (j['lat'] as num?)?.toDouble()
          ..lon = (j['lon'] as num?)?.toDouble()
          ..acc = (j['acc'] as num?)?.toDouble()
          ..estado = EstadoVistoria.values.byName(j['estado'] as String)
          ..tentada = j['tentada'] == true
          ..erro = j['erro'] as String?
          ..resultado = j['resultado'] as String?
          ..entregueEm = j['entregue_em'] as String?;
    final itens = j['itens'] as Map?;
    if (itens != null) {
      v.itens = {for (final e in itens.entries) '${e.key}': e.value == true};
    }
    v.fotos.addAll([
      for (final f in j['fotos'] as List)
        Foto.fromJson((f as Map).cast<String, Object?>()),
    ]);
    return v;
  }

  /// Uuid, vínculo com o veículo e "base" são fixados quando a vistoria começa.
  String uuid;
  final int idLocal; // id do veículo na lista (negativo: cadastrado em campo)
  final int? veiculoId;
  final String? ident;
  String chave;
  final String baseId;
  final String? baseVersao;
  String? anterior;
  final Map<String, String> cadastroOriginal;
  final Map<String, String> cadastro;
  final String vistoriadorNome, vistoriadorMatricula;

  final Map<String, String> dados = {};
  Map<String, bool>? itens;

  /// Respostas do implemento agrícola. Null: veículo ou máquina.
  Map<String, Object?>? roteiro;
  final Set<String> puladas = {};

  /// Preenchido quando só estas etapas estão sendo refeitas.
  final List<String> complemento = [];

  /// Preenchido ao concluir: imagens (base64) e quem acompanhou.
  Map<String, Object?>? assinaturas;
  bool semAvarias = false;
  String? inicio, fim;
  double? lat, lon, acc;
  final List<Foto> fotos = [];

  EstadoVistoria estado = EstadoVistoria.andamento;
  bool tentada = false; // já houve tentativa de envio
  String? erro; // último motivo de recusa do computador
  String? resultado; // aplicada | revisao
  String? entregueEm;

  String get situacao => dados['situacao'] ?? '';

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'id_local': idLocal,
    'veiculo_id': veiculoId,
    'ident': ident,
    'chave': chave,
    'base_id': baseId,
    'base_versao': baseVersao,
    'anterior': anterior,
    'cadastro_original': cadastroOriginal,
    'cadastro': cadastro,
    'vistoriador_nome': vistoriadorNome,
    'vistoriador_matricula': vistoriadorMatricula,
    'dados': dados,
    'itens': itens,
    'roteiro': roteiro,
    'puladas': puladas.toList(),
    'complemento': complemento,
    'assinaturas': assinaturas,
    'sem_avarias': semAvarias,
    'inicio': inicio,
    'fim': fim,
    'lat': lat,
    'lon': lon,
    'acc': acc,
    'fotos': [for (final f in fotos) f.toJson()],
    'estado': estado.name,
    'tentada': tentada,
    'erro': erro,
    'resultado': resultado,
    'entregue_em': entregueEm,
  };
}
