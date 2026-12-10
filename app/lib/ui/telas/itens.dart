/// Itens de segurança: cada um precisa de uma resposta.
library;

import 'package:flutter/material.dart';

import '../../dominio/modelos.dart';
import '../tema.dart';

const _verde = Color(0xFF047857), _verdeFundo = Color(0xFFD1FAE5);
const _vermelho = Color(0xFFB91C1C), _vermelhoFundo = Color(0xFFFEE2E2);

/// `respostas` guarda só o que já foi respondido; `na` vale para o conjunto.
class ItensSeguranca extends StatelessWidget {
  const ItensSeguranca({
    super.key,
    required this.itens,
    required this.respostas,
    required this.naoSeAplica,
    required this.aoResponder,
    required this.aoMarcarNaoSeAplica,
  });

  final List<ItemSeguranca> itens;
  final Map<String, bool> respostas;
  final bool naoSeAplica;
  final void Function(String item, bool possui) aoResponder;
  final void Function(bool) aoMarcarNaoSeAplica;

  @override
  Widget build(BuildContext context) {
    final respondidos = itens.where((i) => respostas.containsKey(i.id)).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Itens de segurança *',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: corMarca,
                    ),
                  ),
                ),
                if (!naoSeAplica)
                  Text(
                    '$respondidos de ${itens.length}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: respondidos == itens.length
                          ? _verde
                          : corTextoSuave,
                    ),
                  ),
              ],
            ),
            SwitchListTile(
              key: const Key('item-na'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Não se aplica'),
              subtitle: const Text('moto, máquina, implemento...'),
              value: naoSeAplica,
              onChanged: aoMarcarNaoSeAplica,
            ),
            if (!naoSeAplica)
              for (final item in itens) ...[
                const Divider(height: 1, color: corBorda),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.titulo,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      _Opcao(
                        chave: 'item-${item.id}-sim',
                        texto: 'Possui',
                        marcada: respostas[item.id] == true,
                        cor: _verde,
                        fundo: _verdeFundo,
                        aoTocar: () => aoResponder(item.id, true),
                      ),
                      const SizedBox(width: 6),
                      _Opcao(
                        chave: 'item-${item.id}-nao',
                        texto: 'Não possui',
                        marcada: respostas[item.id] == false,
                        cor: _vermelho,
                        fundo: _vermelhoFundo,
                        aoTocar: () => aoResponder(item.id, false),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _Opcao extends StatelessWidget {
  const _Opcao({
    required this.chave,
    required this.texto,
    required this.marcada,
    required this.cor,
    required this.fundo,
    required this.aoTocar,
  });

  final String chave, texto;
  final bool marcada;
  final Color cor, fundo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: marcada,
    button: true,
    child: InkWell(
      key: Key(chave),
      onTap: aoTocar,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: marcada ? fundo : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: marcada ? cor : corBorda,
            width: marcada ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (marcada) ...[
              Icon(Icons.check, size: 16, color: cor),
              const SizedBox(width: 4),
            ],
            Text(
              texto,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: marcada ? cor : corTextoSuave,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
