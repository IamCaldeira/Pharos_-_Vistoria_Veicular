import 'dart:convert';
import 'dart:io';

import 'package:app/dominio/modelos.dart';
import 'package:app/ui/telas/novo_veiculo.dart';
import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'telas_apoio.dart';

Future<void> escolher(WidgetTester tester, String chave, String valor) async {
  await tocar(tester, find.byKey(Key('$chave:$valor')));
}

Future<Vistoria?> aberta(WidgetTester tester, Ambiente a, int id) =>
    tester.runAsync<Vistoria?>(() => a.repo.aberta(id));

void main() {
  testWidgets('vistoria completa até "Vistoria concluída!"', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);

    await escolher(tester, 'situacao', 'Em uso');
    await tocar(tester, find.byKey(const Key('item-na')));
    await tocar(tester, find.text('Iniciar fotos'));
    expect(find.textContaining('Etapa 1 de 11'), findsOneWidget);

    await tocar(tester, find.text('Tirar foto')); // frente: avança sozinha
    expect(find.textContaining('Etapa 2 de 11'), findsOneWidget);
    var v = (await aberta(tester, a, 12))!;
    expect(
      (v.fotos.single.etapa, v.fotos.single.lat, v.lat),
      ('frente', -19.50, -19.50),
    );

    for (var etapa = 2; etapa <= 11; etapa++) {
      if (find.text('Sem avarias visíveis').evaluate().isNotEmpty) {
        await tocar(tester, find.text('Sem avarias visíveis'));
        continue;
      }
      await tocar(tester, find.text('Não se aplica / pular'));
      await tocar(tester, find.text('Pular'));
    }
    expect(find.text('Revisão · ABC1D23'), findsOneWidget);
    await assinarEConcluir(tester);
    expect(find.text('Vistoria concluída!'), findsOneWidget);
    v = (await aberta(tester, a, 12))!;
    expect(
      (v.estado, v.semAvarias, v.puladas.length),
      (EstadoVistoria.concluida, true, 9),
    );
  });

  testWidgets('"Não localizado" vai direto à revisão e conclui sem fotos', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    await escolher(tester, 'situacao', 'Não localizado');
    await tocar(tester, find.text('Iniciar fotos'));
    expect(find.textContaining('Não é necessário tirar fotos'), findsOneWidget);
    await assinarEConcluir(tester);
    expect(find.text('Vistoria concluída!'), findsOneWidget);
  });

  testWidgets('exige situação e descrição dos faróis', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    await tocar(tester, find.text('Iniciar fotos'));
    expect(find.text('Escolha a situação aparente.'), findsOneWidget);
    await escolher(tester, 'situacao', 'Parado');
    await escolher(tester, 'farois_funcionando', 'Não');
    await tocar(tester, find.text('Iniciar fotos'));
    expect(
      find.text('Descreva o problema dos faróis/lanternas.'),
      findsOneWidget,
    );
    expect(await aberta(tester, a, 12), isNull);
  });

  testWidgets('com etapas faltando não deixa concluir', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(() async {
      final v = await a.repo.iniciarOuAbrir(12, vitor);
      await a.repo.salvarFormulario(
        v.uuid,
        dados: {'situacao': 'Em uso'},
        itens: {'na': true},
      );
    });
    await tester.pumpWidget(
      a.envolver(TelaVistoria(a.estado, 12, naRevisao: true)),
    );
    await assentar(tester);
    final botao = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Faltam 11 etapa(s)'),
    );
    expect(botao.onPressed, isNull);
  });

  testWidgets('foto de avaria pede legenda e pode ser descartada', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(() async {
      var v = await a.repo.iniciarOuAbrir(12, vitor);
      v = await a.repo.salvarFormulario(
        v.uuid,
        dados: {'situacao': 'Em uso'},
        itens: {'na': true},
      );
      for (final e in a.estado.config!.etapas) {
        if (e.id != 'avarias') await a.repo.pularEtapa(v.uuid, e.id);
      }
    });
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    await tocar(tester, find.text('Salvar e continuar fotos'));
    await tocar(tester, find.text('Tirar foto da avaria'));
    await tocar(tester, find.text('Descartar foto'));
    expect((await aberta(tester, a, 12))!.fotos, isEmpty);
    await tocar(tester, find.text('Tirar foto da avaria'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Legenda / observação (opcional)'),
      'lanterna quebrada',
    );
    await tocar(tester, find.text('Salvar e concluir etapa'));
    expect(
      (await aberta(tester, a, 12))!.fotos.single.legenda,
      'lanterna quebrada',
    );
    expect(
      find.textContaining('Etapa 11 de 11'),
      findsOneWidget,
    ); // segue para a próxima etapa, como na tela /m
  });

  testWidgets(
    'foto tirada quando o app foi encerrado volta para a etapa certa',
    (tester) async {
      final a = await Ambiente.criar(tester);
      final uuid = (await tester.runAsync(
        () => a.repo.iniciarOuAbrir(12, vitor),
      ))!.uuid;
      await tester.runAsync(() async {
        await a.estado.cofre.gravar(
          'camera',
          jsonEncode({'vistoria': uuid, 'etapa': 'motor'}),
        );
        a.aparelho.perdida = File('${a.pasta.path}/perdida.jpg')
          ..writeAsBytesSync([1, 2, 3]);
        await a.estado.recuperarFotoPerdida();
        expect(await a.estado.cofre.ler('camera'), isNull);
        expect((await a.repo.vistoria(uuid))!.fotos.single.etapa, 'motor');
      });
    },
  );

  testWidgets('veículo fora da lista: cadastra e segue para a vistoria', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaNovo(a.estado)));
    await assentar(tester);
    await tocar(tester, find.text('Cadastrar e vistoriar'));
    expect(find.text('Informe a placa ou o nº de patrimônio.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Placa'), 'new1a11');
    await tocar(tester, find.text('Cadastrar e vistoriar'));
    expect(find.text('NEW1A11'), findsOneWidget);
    expect(find.text('Iniciar fotos'), findsNothing);
    expect(find.text('Salvar e continuar fotos'), findsOneWidget);
  });
}
