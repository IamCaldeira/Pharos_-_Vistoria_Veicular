/// Regras da vistoria: as mesmas do servidor.
library;

import 'implemento.dart';
import 'modelos.dart';

String _limpar(String s) {
  final limpo = s.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  return limpo.length > 20 ? limpo.substring(0, 20) : limpo;
}

/// Matrícula só com letras e números: '22.222-2' e '222222' são a mesma.
String chaveMatricula(String matricula) =>
    matricula.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

String calcularChave(String placa, String patrimonio) {
  var p = _limpar(placa);
  if (const {'', 'SEMPLACA', 'SP', 'NA', 'NAO', 'NT', 'SPLACA'}.contains(p)) {
    p = '';
  }
  if (p.isNotEmpty) return p;
  final pat = _limpar(patrimonio);
  return pat.isEmpty ? '' : 'PAT$pat';
}

/// '48.250 km' vira '48250'; vazio continua vazio; o que não é número, nulo.
String? normalizarHodometro(String valor) {
  var s = valor
      .trim()
      .replaceFirst(RegExp(r'\s*(km|hs?|horas)\.?$', caseSensitive: false), '')
      .trim();
  if (s.isEmpty) return '';
  if (RegExp(r'^\d{1,3}(\.\d{3})+(,\d+)?$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  if (!RegExp(r'^\d+([.,]\d+)?$').hasMatch(s)) return null;
  return s.replaceFirst('.', ',').replaceFirst(RegExp(r'^0+(?=\d)'), '');
}

double? _leitura(String valor) {
  final n = normalizarHodometro(valor);
  return n == null || n.isEmpty ? null : double.parse(n.replaceFirst(',', '.'));
}

/// Aviso (não impede) sobre a leitura nova, com os limites do computador.
String? avisoHodometro({
  required String anterior,
  required String anteriorEm,
  required String atual,
  required String categoria,
  required DateTime agora,
}) {
  final antes = _leitura(anterior);
  final n = _leitura(atual);
  if (antes == null || n == null) return null;
  if (n < antes) {
    return 'Menor que o anterior (${normalizarHodometro(anterior)}). Confira o painel.';
  }
  final quando = DateTime.tryParse(anteriorEm);
  final dias = quando == null
      ? 0
      : (agora.difference(quando).inMinutes / 1440).ceil().clamp(0, 100000);
  final maquina = categoria == 'Máquina';
  final limite = maquina ? 100 + 24 * dias : 1000 + 500 * dias;
  if (n - antes <= limite) return null;
  return 'Aumento muito grande: ${(n - antes).round()} ${maquina ? 'h' : 'km'} '
      'desde a vistoria anterior. Confira o painel.';
}

/// O que o tipo de vistoria ainda pede, ou nulo.
String? faltaNoTipo(Map<String, String> d) {
  bool vazio(String campo) => (d[campo] ?? '').trim().isEmpty;
  return switch (d['tipo_vistoria']) {
    'entrega' || 'devolucao'
        when vazio('motorista') || vazio('motorista_matricula') =>
      'Informe o nome e a matrícula do motorista.',
    'cessao' when vazio('tipo_detalhe') =>
      'Informe a quem o veículo está sendo cedido.',
    'sinistro' when vazio('tipo_detalhe') => 'Descreva o sinistro.',
    _ => null,
  };
}

/// "mantida": fica como está no computador (só se refaz o que foi devolvido).
enum StatusEtapa { ok, semAvarias, pulada, pendente, mantida }

class EtapaStatus {
  const EtapaStatus(this.etapa, this.status, this.fotos);
  final Etapa etapa;
  final StatusEtapa status;
  final List<Foto> fotos;
}

List<EtapaStatus> statusEtapas(Config cfg, Vistoria v) => [
  for (final e in cfg.etapasDe(v))
    _statusDe(e, v, v.fotos.where((f) => f.etapa == e.id).toList()),
];

EtapaStatus _statusDe(Etapa e, Vistoria v, List<Foto> fotos) {
  final status = v.complemento.isNotEmpty && !v.complemento.contains(e.id)
      ? StatusEtapa.mantida
      : fotos.isNotEmpty
      ? StatusEtapa.ok
      : (e.avarias && v.semAvarias)
      ? StatusEtapa.semAvarias
      : v.puladas.contains(e.id)
      ? StatusEtapa.pulada
      : StatusEtapa.pendente;
  return EtapaStatus(e, status, fotos);
}

/// Null quando a vistoria pode ser concluída.
String? erroParaConcluir(Config cfg, Vistoria v) {
  if (v.situacao.isEmpty) {
    return 'Informe a situação aparente antes de concluir.';
  }
  if (v.dados['farois_funcionando'] == 'Não' &&
      (v.dados['farois_problema'] ?? '').trim().isEmpty) {
    return 'Descreva o problema dos faróis/lanternas.';
  }
  if (v.dados['pendencia_grave'] == 'Sim' &&
      (v.dados['pendencia_grave_motivo'] ?? '').trim().isEmpty) {
    return 'Descreva a pendência grave.';
  }
  final tipo = faltaNoTipo(v.dados);
  if (tipo != null) return tipo;
  if (v.situacao != 'Não localizado') {
    final roteiro = v.roteiro;
    if (roteiro != null) {
      final falta = faltaNoRoteiro(cfg.implemento!, roteiro);
      if (falta != null) return falta;
    }
    final faltam = [
      for (final e in statusEtapas(cfg, v))
        if (e.status == StatusEtapa.pendente) e.etapa.titulo,
    ];
    if (faltam.isNotEmpty) return 'Faltam etapas: ${faltam.join('; ')}';
  }
  return null;
}

/// Só o que o vistoriador mudou, para não desfazer edições feitas no painel.
Map<String, String> cadastroAlterado(
  Map<String, String> original,
  Map<String, String> atual,
) => {
  for (final e in atual.entries)
    if (e.value.trim() != (original[e.key] ?? '').trim()) e.key: e.value.trim(),
};

/// A vistoria no formato que o computador espera.
Map<String, Object?> manifesto(Vistoria v) {
  final dados = {for (final c in camposVistoria) c: v.dados[c] ?? ''};
  if (dados['farois_funcionando'] != 'Não') dados['farois_problema'] = '';
  if (dados['pendencia_grave'] != 'Sim') dados['pendencia_grave_motivo'] = '';
  // a pergunta vale para máquinas e implementos
  if (dados['categoria'] != 'Máquina' && v.roteiro == null) {
    dados['placa_patrimonial'] = '';
  }
  if (dados['placa_patrimonial'] != 'Não') {
    dados['placa_patrimonial_nova'] = '';
  }
  final tipo = dados['tipo_vistoria'];
  if (tipo != 'entrega' && tipo != 'devolucao') {
    dados['motorista_matricula'] = '';
  }
  if (tipo != 'cessao' && tipo != 'sinistro') dados['tipo_detalhe'] = '';
  final deCampo = v.veiculoId == null;
  return {
    'uuid': v.uuid,
    'base_id': v.baseId,
    'anterior': v.anterior,
    'veiculo': {
      'id': v.veiculoId,
      'ident': v.ident,
      'chave': v.chave,
      'base_versao': v.baseVersao,
    },
    'cadastro': v.cadastroOriginal,
    'novo': deCampo
        ? {
            for (final e in v.cadastro.entries)
              if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
          }
        : null,
    'cadastro_alterado': deCampo
        ? <String, String>{}
        : cadastroAlterado(v.cadastroOriginal, v.cadastro),
    'dados': dados,
    'itens': v.itens,
    if (v.roteiro != null) 'roteiro': v.roteiro,
    'puladas': v.puladas.toList(),
    'sem_avarias': v.semAvarias,
    if (v.complemento.isNotEmpty) 'complemento': v.complemento,
    if (v.assinaturas != null) 'assinaturas': v.assinaturas,
    'vistoriador': {
      'nome': v.vistoriadorNome,
      'matricula': v.vistoriadorMatricula,
    },
    'inicio': v.inicio,
    'fim': v.fim,
    'gps': v.lat == null ? null : {'lat': v.lat, 'lon': v.lon, 'acc': v.acc},
    'fotos': [
      for (final f in v.fotos)
        {
          'uuid': f.uuid,
          'etapa': f.etapa,
          'seq': f.seq,
          'legenda': f.legenda,
          'quando': f.quando,
          'lat': f.lat,
          'lon': f.lon,
          'acc': f.acc,
          'sha256': f.sha256,
          'tamanho': f.tamanho,
        },
    ],
  };
}

/// Alertas mostrados na lista (os mesmos do painel).
List<String> alertasDe(Config cfg, Vistoria v) {
  final naoLocalizado = v.situacao == 'Não localizado';
  final itens = v.itens;
  return [
    if (v.dados['pendencia_grave'] == 'Sim') 'pendencia_grave',
    if (naoLocalizado) 'nao_localizado',
    if (v.veiculoId == null) 'campo',
    if (!naoLocalizado && v.situacao.isNotEmpty && v.lat == null) 'sem_gps',
    if ((v.acc ?? 0) > cfg.gpsRuim) 'gps_impreciso',
    if (v.puladas.isNotEmpty) 'puladas',
    if (v.fotos.any((f) => f.etapa == 'avarias')) 'avarias',
    if (v.dados['placa_legivel'] == 'Não') 'placa_ilegivel',
    if (v.dados['parabrisa_quebrado'] == 'Sim') 'parabrisa_quebrado',
    if (v.dados['farois_funcionando'] == 'Não') 'farois_defeito',
    if (v.dados['placa_patrimonial'] == 'Não') 'sem_placa_patr',
    if (itens != null &&
        !naoLocalizado &&
        itens['na'] != true &&
        !cfg.itens.every((i) => itens[i.id] == true))
      'itens_faltando',
  ];
}
