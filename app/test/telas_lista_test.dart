import 'package:app/main.dart';
import 'package:app/ui/telas/lista.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'telas_apoio.dart';

void main() {
  testWidgets('filtro e busca mostram os veículos certos', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaLista(a.estado)));
    await assentar(tester);
    expect(find.text('ABC1D23'), findsOneWidget); // começa em Pendentes
    expect(find.text('XYZ9A88'), findsNothing);

    await tocar(tester, find.text('Feitos'));
    expect(find.text('XYZ9A88'), findsOneWidget);
    expect(find.text('ABC1D23'), findsNothing);

    await tocar(tester, find.text('Todos'));
    await tester.enterText(find.byType(TextField), 'toro');
    await assentar(tester);
    expect(find.text('XYZ9A88'), findsOneWidget);
    expect(find.text('ABC1D23'), findsNothing);
  });

  testWidgets('mostra quantas vistorias faltam enviar', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(() async {
      for (final id in [12, 13]) {
        final v = await a.repo.iniciarOuAbrir(id, vitor);
        await a.repo.salvarFormulario(
          v.uuid,
          dados: {'situacao': 'Não localizado'},
        );
        await a.repo.concluir(v.uuid);
      }
    });
    await tester.pumpWidget(a.envolver(TelaLista(a.estado)));
    await assentar(tester);
    expect(find.text('2 vistorias para enviar'), findsOneWidget);
  });

  testWidgets('sem pareamento abre a tela de conexão', (tester) async {
    final a = await Ambiente.criar(
      tester,
      pareado: false,
      logado: false,
      baixado: false,
    );
    await tester.pumpWidget(a.envolver(Inicio(a.estado)));
    await assentar(tester);
    expect(find.text('Conectar ao computador'), findsOneWidget);
  });

  testWidgets('pareado e sem usuário pede o login; entrando, abre a lista', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester, logado: false);
    await tester.pumpWidget(a.envolver(Inicio(a.estado)));
    await assentar(tester);
    expect(find.text('Prefeitura Municipal de Caldeira de Minas'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Matrícula'), '2');
    await tester.enterText(find.widgetWithText(TextField, 'Senha'), 'x');
    await tocar(tester, find.text('Entrar'));
    expect(find.text('Veículo fora da lista'), findsOneWidget);
  });

  testWidgets('com animações desativadas nada fica animando', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaLista(a.estado)));
    await assentar(tester);
    expect(tester.binding.transientCallbackCount, 0);
  });
}
