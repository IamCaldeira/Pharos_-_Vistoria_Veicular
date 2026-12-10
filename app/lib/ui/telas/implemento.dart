/// Perguntas do implemento agrícola, no lugar das de veículo.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../dominio/implemento.dart';
import '../escolha.dart';

class FormularioImplemento extends StatelessWidget {
  const FormularioImplemento({
    super.key,
    required this.implemento,
    required this.respostas,
    required this.aoMudar,
  });

  final Implemento implemento;

  /// O mapa do roteiro: alterado aqui mesmo.
  final Map<String, Object?> respostas;
  final VoidCallback aoMudar;

  Map<String, Object?> _sub(Map<String, Object?> de, String chave) =>
      (de[chave] ??= <String, Object?>{}) as Map<String, Object?>;

  Widget _campo(String chave, String rotulo, List<String> opcoes) => Escolha(
    campo: chave,
    rotulo: rotulo,
    opcoes: opcoes,
    valor: '${respostas[chave] ?? ''}',
    aoMudar: (v) {
      respostas[chave] = v;
      aoMudar();
    },
  );

  Widget _quantidade(ItemImplemento i, String qual, String rotulo) {
    final contagem = _sub(_sub(respostas, 'contagens'), i.id);
    return Expanded(
      child: TextFormField(
        key: Key('${i.id}:$qual'),
        initialValue: '${contagem[qual] ?? ''}',
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: InputDecoration(labelText: rotulo),
        onChanged: (v) => contagem[qual] = v,
      ),
    );
  }

  List<Widget> _item(ItemImplemento i) {
    final itens = _sub(respostas, 'itens');
    return [
      Escolha(
        campo: i.id,
        rotulo: i.titulo,
        opcoes: [for (final (_, titulo) in implemento.respostas) titulo],
        valor: implemento.nomeResposta(itens[i.id]),
        aoMudar: (titulo) {
          itens[i.id] = [
            for (final (id, t) in implemento.respostas)
              if (t == titulo) id,
          ].join();
          aoMudar();
        },
      ),
      if (i.conta && itens[i.id] != 'na')
        Padding(
          key: ValueKey('contagem:${i.id}'),
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              _quantidade(i, 'total', 'Quantidade total'),
              const SizedBox(width: 12),
              _quantidade(i, 'faltando', 'Faltando ou quebrados'),
            ],
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _campo('tipo', 'Tipo de implemento *', implemento.tipos),
      _campo('acoplamento', 'Acoplamento', implemento.acoplamentos),
      _campo('acionamento', 'Acionamento', implemento.acionamentos),
      _campo('conservacao', 'Estado de conservação *', implemento.conservacao),
      for (final i in implemento.itensDe(respostas['tipo'])) ..._item(i),
    ],
  );
}
