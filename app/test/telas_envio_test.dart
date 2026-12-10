import 'dart:io';

import 'package:app/rede/sincronizador.dart';
import 'package:app/ui/telas/ajustes.dart';
import 'package:app/ui/telas/envio.dart';
import 'package:app/ui/telas/lista.dart';
import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'telas_apoio.dart';

const gb = 1024 * 1024 * 1024;

Future<void> concluirUma(WidgetTester tester, Ambiente a) =>
    tester.runAsync(() async {
      final v = await a.repo.iniciarOuAbrir(12, vitor);
      await a.repo.salvarFormulario(
        v.uuid,
        dados: {'situacao': 'Não localizado'},
      );
      await a.repo.concluir(v.uuid);
    });

void main() {
  testWidgets('mostra o resultado de cada vistoria enviada', (tester) async {
    final a = await Ambiente.criar(tester);
    await concluirUma(tester, a);
    Stream<Progresso> falso() async* {
      yield Progresso(1, 3, 'ABC1D23', resultado: ResultadoEnvio.aplicada);
      yield Progresso(2, 3, 'XYZ9A88', resultado: ResultadoEnvio.emRevisao);
      yield Progresso(
        3,
        3,
        'NEW1A11',
        resultado: ResultadoEnvio.falhou,
        mensagem: 'Faltam etapas',
      );
    }

    await tester.pumpWidget(a.envolver(TelaEnvio(a.estado, enviar: falso)));
    await assentar(tester);
    expect(find.textContaining('desinstalar'), findsOneWidget);
    await tocar(tester, find.text('Enviar ao computador'));
    expect(find.text('Recebida pelo computador'), findsOneWidget);
    expect(
      find.text('Recebida: aguarda revisão no computador'),
      findsOneWidget,
    );
    expect(find.text('Não enviada: Faltam etapas'), findsOneWidget);
  });

  testWidgets('sem computador por perto, avisa e nada se perde', (
    tester,
  ) async {
    HttpOverrides.global =
        null; // o teste de widget simula a rede; aqui queremos a conexão de verdade
    final a = await Ambiente.criar(tester);
    await concluirUma(tester, a);
    await tester.pumpWidget(a.envolver(TelaEnvio(a.estado)));
    await assentar(tester);
    await tocar(tester, find.text('Enviar ao computador'));
    // no Windows uma porta fechada leva alguns segundos para recusar
    for (
      var i = 0;
      i < 20 && find.textContaining('Sem conexão').evaluate().isEmpty;
      i++
    ) {
      await assentar(tester);
    }
    expect(find.textContaining('Sem conexão com o computador'), findsOneWidget);
    expect((await tester.runAsync(() => a.repo.totalPendentes())), 1);
  });

  testWidgets(
    'avisa quando há pouco espaço e bloqueia a câmera quando quase não há',
    (tester) async {
      final a = await Ambiente.criar(tester);
      a.aparelho.livres = gb;
      await tester.pumpWidget(a.envolver(TelaLista(a.estado)));
      await assentar(tester);
      expect(find.textContaining('Pouco espaço'), findsOneWidget);

      a.aparelho.livres = 100 * 1024 * 1024;
      await tester.runAsync(() async {
        final v = await a.repo.iniciarOuAbrir(12, vitor);
        await a.repo.salvarFormulario(
          v.uuid,
          dados: {'situacao': 'Em uso'},
          itens: {'na': true},
        );
      });
      await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
      await assentar(tester);
      await tocar(tester, find.text('Salvar e continuar fotos'));
      await tocar(tester, find.text('Tirar foto'));
      expect(find.textContaining('Pouco espaço no celular'), findsOneWidget);
      expect(a.aparelho.fotosTiradas, 0);
    },
  );

  testWidgets('sair com envios pendentes pede confirmação e não apaga nada', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await concluirUma(tester, a);
    await tester.runAsync(() => a.estado.atualizar());
    await tester.pumpWidget(a.envolver(TelaAjustes(a.estado)));
    await assentar(tester);
    await tocar(tester, find.text('Sair'));
    expect(find.textContaining('1 vistoria(s) para enviar'), findsOneWidget);
    await tocar(tester, find.text('Cancelar'));
    expect(a.estado.usuario, isNotNull);
    await tocar(tester, find.text('Sair'));
    await tocar(tester, find.widgetWithText(TextButton, 'Sair'));
    expect(a.estado.usuario, isNull);
    expect((await tester.runAsync(() => a.repo.totalPendentes())), 1);
  });
}
