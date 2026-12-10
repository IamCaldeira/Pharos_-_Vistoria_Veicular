/// Posse do veículo no cadastro: próprio, cedido por terceiros ou próprio cedido a terceiros.
library;

import 'package:flutter/material.dart';

import '../dominio/modelos.dart';

class CamposPosse extends StatelessWidget {
  const CamposPosse({super.key, required this.dados, required this.aoMudar});

  final Map<String, String> dados; // alterado aqui mesmo
  final VoidCallback aoMudar;

  Widget _texto(String campo, String rotulo) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      key: Key(campo),
      initialValue: dados[campo] ?? '',
      decoration: InputDecoration(labelText: rotulo),
      onChanged: (t) => dados[campo] = t,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final posse = dados['posse'] ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            key: const Key('posse'),
            initialValue: posse,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Posse do veículo'),
            items: [
              for (final (valor, rotulo) in opcoesPosse)
                DropdownMenuItem(value: valor, child: Text(rotulo)),
            ],
            onChanged: (t) {
              dados['posse'] = t ?? '';
              aoMudar();
            },
          ),
        ),
        if (posse == posseCedido)
          _texto('cedente', 'Cedido por (quem está cedendo)'),
        if (posse == posseEmprestado) ...[
          _texto('cessionario', 'Cedido para (quem recebe)'),
          CheckboxListTile(
            key: const Key('manutencao_cessionario'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'Todas as manutenções são por conta do cessionário',
            ),
            value: dados['manutencao_cessionario'] == 'Sim',
            onChanged: (m) {
              dados['manutencao_cessionario'] = m == true ? 'Sim' : '';
              aoMudar();
            },
          ),
        ],
      ],
    );
  }
}
