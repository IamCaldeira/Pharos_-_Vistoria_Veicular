import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'telas_apoio.dart';

void main() {
  testWidgets(
    'as perguntas são botões à vista: um toque marca e outro desmarca',
    (tester) async {
      final a = await Ambiente.criar(tester);
      await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
      await assentar(tester);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      for (final chave in [
        'situacao:Em uso',
        'situacao:Não localizado',
        'categoria:Veículo',
        'categoria:Máquina',
        'plotado:Sim (Convênio)',
        'placa_legivel:Sim',
        'parabrisa_quebrado:Não',
        'farois_funcionando:Não',
      ]) {
        expect(find.byKey(Key(chave)), findsOneWidget, reason: chave);
      }
      bool marcado(String chave) => tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: find.byKey(Key(chave)),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .properties
          .selected!;

      expect(marcado('categoria:Máquina'), isFalse);
      expect(find.byKey(const Key('placa_patrimonial:Sim')), findsNothing);
      await tocar(tester, find.byKey(const Key('categoria:Máquina')));
      expect(marcado('categoria:Máquina'), isTrue);
      expect(find.byKey(const Key('placa_patrimonial:Sim')), findsOneWidget);
      await tocar(tester, find.byKey(const Key('categoria:Veículo')));
      expect(marcado('categoria:Máquina'), isFalse);
      expect(marcado('categoria:Veículo'), isTrue);
      await tocar(tester, find.byKey(const Key('categoria:Veículo')));
      expect(marcado('categoria:Veículo'), isFalse);
    },
  );
}
