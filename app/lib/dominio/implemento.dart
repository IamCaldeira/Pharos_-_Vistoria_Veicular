/// Roteiro dos implementos agrícolas, como o computador o define.
/// A resposta fica num mapa: tipo, acoplamento, acionamento, conservacao,
/// itens {id: resposta} e contagens {id: {total, faltando}} (texto digitado).
library;

class ItemImplemento {
  const ItemImplemento(this.id, this.titulo, {this.conta = false});
  final String id, titulo;
  final bool conta; // pede quantidade total e faltando
}

class Implemento {
  Implemento.fromServidor(Map<Object?, Object?> j)
    : tipoCadastro = '${j['tipo_cadastro']}',
      tipos = _lista(j['tipos']),
      acoplamentos = _lista(j['acoplamentos']),
      acionamentos = _lista(j['acionamentos']),
      conservacao = _lista(j['conservacao']),
      respostas = [
        for (final r in j['respostas'] as List)
          ('${r['id']}', '${r['titulo']}'),
      ],
      _comuns = _itens(j['itens']),
      _porTipo = {
        for (final e in (j['por_tipo'] as Map).entries)
          '${e.key}': _itens(e.value),
      };

  final String tipoCadastro;
  final List<String> tipos, acoplamentos, acionamentos, conservacao;
  final List<(String, String)> respostas;
  final List<ItemImplemento> _comuns;
  final Map<String, List<ItemImplemento>> _porTipo;

  static List<String> _lista(Object? l) => [for (final x in l as List) '$x'];

  static List<ItemImplemento> _itens(Object? l) => [
    for (final i in l as List)
      ItemImplemento('${i['id']}', '${i['titulo']}', conta: i['conta'] == true),
  ];

  List<ItemImplemento> itensDe(Object? tipo) => [
    ..._comuns,
    ...?_porTipo[tipo],
  ];

  String nomeResposta(Object? id) => [
    for (final (i, t) in respostas)
      if (i == id) t,
  ].join();
}

String _de(Object? mapa, String chave) =>
    mapa is Map ? '${mapa[chave] ?? ''}' : '';

/// Null quando o roteiro está respondido.
String? faltaNoRoteiro(Implemento imp, Map<String, Object?> r) {
  if (_de(r, 'tipo').isEmpty) return 'Informe o tipo de implemento.';
  if (_de(r, 'conservacao').isEmpty) return 'Informe o estado de conservação.';
  final itens = imp.itensDe(r['tipo']);
  final sem = [
    for (final i in itens)
      if (_de(r['itens'], i.id).isEmpty) i.titulo,
  ];
  if (sem.isNotEmpty) return 'Responda os itens: ${sem.join('; ')}';
  for (final i in itens.where((i) => i.conta)) {
    final c = (r['contagens'] as Map?)?[i.id];
    final total = int.tryParse(_de(c, 'total'));
    final faltando = int.tryParse(_de(c, 'faltando'));
    if (faltando != null && faltando > (total ?? 0)) {
      return '${i.titulo}: há mais faltando do que o total.';
    }
  }
  return null;
}

/// "Discos: faltando (2 de 24)" para cada item que não está em ordem.
List<String> problemasDoRoteiro(Implemento imp, Map<String, Object?> r) => [
  for (final i in imp.itensDe(r['tipo']))
    if (const {'defeito', 'falta'}.contains(_de(r['itens'], i.id)) ||
        (int.tryParse(_de((r['contagens'] as Map?)?[i.id], 'faltando')) ?? 0) >
            0)
      '${i.titulo}: ${_resumo(imp, r, i)}',
];

String _resumo(Implemento imp, Map<String, Object?> r, ItemImplemento i) {
  final c = (r['contagens'] as Map?)?[i.id];
  final faltando = int.tryParse(_de(c, 'faltando')) ?? 0;
  final resposta = _de(r['itens'], i.id);
  return [
    if (resposta != 'ok') imp.nomeResposta(resposta).toLowerCase(),
    if (faltando > 0) '$faltando de ${_de(c, 'total')} faltando',
  ].join(', ');
}
