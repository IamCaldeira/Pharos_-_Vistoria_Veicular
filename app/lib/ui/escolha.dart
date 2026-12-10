/// Pergunta com as opções à vista: um toque marca, outro toque desmarca.
library;

import 'package:flutter/material.dart';

import 'tema.dart';

/// Duas opções viram um seletor lado a lado; mais que isso, botões que quebram a linha.
/// Cada opção tem a chave `campo:opção`.
class Escolha extends StatelessWidget {
  const Escolha({
    super.key,
    required this.campo,
    required this.rotulo,
    required this.opcoes,
    required this.valor,
    required this.aoMudar,
  });

  final String campo, rotulo, valor;
  final List<String> opcoes;
  final void Function(String) aoMudar; // '' quando desmarca

  Widget _botao(BuildContext context, String opcao, {required bool dupla}) {
    final marcada = valor == opcao;
    final raio = BorderRadius.circular(dupla ? 9 : 24);
    return Semantics(
      selected: marcada,
      button: true,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        key: Key('$campo:$opcao'),
        borderRadius: raio,
        onTap: () {
          FocusManager.instance.primaryFocus?.unfocus();
          aoMudar(marcada ? '' : opcao);
        },
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 150),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: dupla
                ? (marcada ? Colors.white : Colors.transparent)
                : (marcada ? corMarca : Colors.white),
            borderRadius: raio,
            border: dupla
                ? null
                : Border.all(color: marcada ? corMarca : corBorda),
            boxShadow: dupla && marcada
                ? const [
                    BoxShadow(
                      color: Color(0x240F172A),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: dupla ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (marcada && !dupla) ...[
                const Icon(Icons.check, size: 18, color: Colors.white),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  opcao,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: marcada ? FontWeight.w800 : FontWeight.w500,
                    color: dupla
                        ? (marcada ? corMarca : const Color(0xFF1E293B))
                        : (marcada ? Colors.white : const Color(0xFF0F172A)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          rotulo,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: corTextoSuave,
          ),
        ),
        const SizedBox(height: 8),
        if (opcoes.length == 2)
          Material(
            color: const Color(0xFFE2E8F0),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  for (final o in opcoes)
                    Expanded(child: _botao(context, o, dupla: true)),
                ],
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final o in opcoes) _botao(context, o, dupla: false),
            ],
          ),
      ],
    ),
  );
}
