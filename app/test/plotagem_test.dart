import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'telas_apoio.dart';
import 'telas_vistoria_test.dart' show escolher;

void main() {
  testWidgets('plotagem oferece Não, Sim (Prefeitura) e Sim (Convênio)', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    for (final opcao in ['Não', 'Sim (Prefeitura)', 'Sim (Convênio)']) {
      expect(find.byKey(Key('plotado:$opcao')), findsOneWidget);
    }
    expect(find.byKey(const Key('plotado:Sim')), findsNothing);
    await escolher(tester, 'plotado', 'Sim (Convênio)');
    await escolher(tester, 'situacao', 'Em uso');
    await tocar(tester, find.byKey(const Key('item-na')));
    await tocar(tester, find.text('Iniciar fotos'));
    final v = await tester.runAsync(() => a.repo.aberta(12));
    expect(v!.dados['plotado'], 'Sim (Convênio)');
  });

  testWidgets('resposta antiga "Sim" não é apagada ao salvar', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(() async {
      final v = await a.repo.iniciarOuAbrir(12, vitor);
      await a.repo.salvarFormulario(
        v.uuid,
        dados: {'situacao': 'Em uso', 'plotado': 'Sim'},
        itens: {'na': true},
      );
    });
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    await tocar(tester, find.text('Salvar e continuar fotos'));
    final v = await tester.runAsync(() => a.repo.aberta(12));
    expect(v!.dados['plotado'], 'Sim');
  });
}
