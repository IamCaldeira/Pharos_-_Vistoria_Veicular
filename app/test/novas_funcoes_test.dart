import 'package:app/dominio/modelos.dart';
import 'package:app/dominio/regras.dart';
import 'package:app/ui/telas/progresso.dart';
import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';
import 'telas_apoio.dart';
import 'telas_vistoria_test.dart' show escolher;

const aviso = 'Responda os itens de segurança';

void main() {
  final cfg = configDeTeste();

  group('regras', () {
    test('motor faz parte do cadastro e pendência grave do que é enviado', () {
      expect(camposCadastro, contains('motor'));
      final v = vistoria()
        ..dados.addAll({
          'pendencia_grave': 'Sim',
          'pendencia_grave_motivo': 'sem freio',
        });
      expect(
        (manifesto(v)['dados'] as Map)['pendencia_grave_motivo'],
        'sem freio',
      );
      v.dados['pendencia_grave'] = '';
      expect((manifesto(v)['dados'] as Map)['pendencia_grave_motivo'], '');
    });

    test('pendência grave exige descrição e é o primeiro alerta', () {
      final v = vistoria()..dados['pendencia_grave'] = 'Sim';
      expect(erroParaConcluir(cfg, v), contains('pendência grave'));
      v.dados['pendencia_grave_motivo'] = 'sem freio';
      expect(erroParaConcluir(cfg, v), isNull);
      expect(alertasDe(cfg, v).first, 'pendencia_grave');
    });
  });

  group('armazenamento', () {
    testWidgets(
      'descartar apaga a vistoria e as fotos; o veículo volta a pendente',
      (tester) async {
        final a = await Ambiente.criar(tester);
        await tester.runAsync(() async {
          var v = await a.repo.iniciarOuAbrir(12, vitor);
          a.repo
              .arquivoDe(
                Foto(
                  uuid: 'x',
                  etapa: 'frente',
                  seq: 1,
                  quando: '',
                  arquivo: 'f.jpg',
                ),
              )
              .writeAsBytesSync([1]);
          v = await a.repo.adicionarFoto(
            v.uuid,
            etapa: 'frente',
            arquivo: 'f.jpg',
          );
          final arquivo = a.repo.arquivoDe(v.fotos.single);
          await a.repo.descartar(v.uuid);
          expect(await a.repo.vistoria(v.uuid), isNull);
          expect(arquivo.existsSync(), isFalse);
          expect(
            (await a.repo.listar(busca: 'ABC1D23')).single.status,
            'pendente',
          );

          final campo = await a.repo.novoVeiculo({'placa': 'ERR0000'}, vitor);
          await a.repo.descartar(campo.uuid);
          expect(await a.repo.listar(busca: 'ERR0000'), isEmpty);
        });
      },
    );

    testWidgets(
      'descartar depois de uma tentativa de envio preserva o vínculo com o computador',
      (tester) async {
        final a = await Ambiente.criar(tester);
        await tester.runAsync(() async {
          final v = await a.repo.iniciarOuAbrir(12, vitor);
          await a.repo.salvarFormulario(
            v.uuid,
            dados: {'situacao': 'Não localizado'},
          );
          await a.repo.concluir(v.uuid);
          await a.repo.marcarTentativa(v.uuid);
          await a.repo.descartar(v.uuid);
          expect(await a.repo.pendentesDeEnvio(), isEmpty);
          expect((await a.repo.iniciarOuAbrir(12, vitor)).anterior, v.uuid);
        });
      },
    );

    testWidgets('resumo do progresso', (tester) async {
      final a = await Ambiente.criar(tester);
      await tester.runAsync(() async {
        final v = await a.repo.iniciarOuAbrir(12, vitor);
        await a.repo.salvarFormulario(
          v.uuid,
          dados: {
            'situacao': 'Não localizado',
            'pendencia_grave': 'Sim',
            'pendencia_grave_motivo': 'x',
          },
        );
        await a.repo.concluir(v.uuid);
        final r = await a.repo.resumo(DateTime.now());
        expect(
          (
            r.total,
            r.concluidos,
            r.pendentes,
            r.aguardandoEnvio,
            r.feitasHoje,
            r.graves,
          ),
          (2, 2, 0, 1, 1, 1),
        );
        expect(r.porSecretaria.single.nome, 'Saúde');
        expect(
          (r.porSecretaria.single.feitos, r.porSecretaria.single.total),
          (2, 2),
        );
      });
    });
  });

  Future<Ambiente> abrirFormulario(WidgetTester tester) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    await escolher(tester, 'situacao', 'Em uso');
    return a;
  }

  testWidgets('cada item de segurança precisa de uma resposta', (tester) async {
    final a = await abrirFormulario(tester);
    await tocar(tester, find.text('Iniciar fotos'));
    expect(find.textContaining(aviso), findsOneWidget);
    for (final item in ['estepe', 'triangulo', 'macaco']) {
      await tocar(tester, find.byKey(Key('item-$item-sim')));
    }
    await tocar(tester, find.text('Iniciar fotos'));
    expect(find.textContaining(aviso), findsOneWidget); // falta a chave de roda
    expect(await tester.runAsync(() => a.repo.aberta(12)), isNull);
    await tocar(tester, find.byKey(const Key('item-chave_roda-nao')));
    await tocar(tester, find.text('Iniciar fotos'));
    final v = (await tester.runAsync(() => a.repo.aberta(12)))!;
    expect(v.itens, {
      'estepe': true,
      'triangulo': true,
      'macaco': true,
      'chave_roda': false,
      'na': false,
    });
  });

  testWidgets('"Não se aplica" dispensa os itens', (tester) async {
    final a = await abrirFormulario(tester);
    await tocar(tester, find.byKey(const Key('item-na')));
    await tocar(tester, find.text('Iniciar fotos'));
    expect(
      (await tester.runAsync(() => a.repo.aberta(12)))!.itens!['na'],
      isTrue,
    );
  });

  testWidgets('pendência grave pede a descrição', (tester) async {
    final a = await abrirFormulario(tester);
    await tocar(tester, find.byKey(const Key('item-na')));
    await tocar(tester, find.byKey(const Key('pendencia_grave')));
    await tocar(tester, find.text('Iniciar fotos'));
    expect(find.text('Descreva a pendência grave.'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Qual a pendência grave? *'),
      'sem freio',
    );
    await tocar(tester, find.text('Iniciar fotos'));
    final v = (await tester.runAsync(() => a.repo.aberta(12)))!;
    expect(
      (v.dados['pendencia_grave'], v.dados['pendencia_grave_motivo']),
      ('Sim', 'sem freio'),
    );
  });

  testWidgets('descartar vistoria pede confirmação', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(() => a.repo.iniciarOuAbrir(12, vitor));
    await tester.pumpWidget(a.envolver(TelaVistoria(a.estado, 12)));
    await assentar(tester);
    await tocar(tester, find.text('Descartar vistoria'));
    await tocar(tester, find.text('Cancelar'));
    expect(await tester.runAsync(() => a.repo.aberta(12)), isNotNull);
    await tocar(tester, find.text('Descartar vistoria'));
    await tocar(tester, find.text('Descartar'));
    expect(await tester.runAsync(() => a.repo.aberta(12)), isNull);
  });

  testWidgets('tela de progresso mostra o andamento', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(a.envolver(TelaProgresso(a.estado)));
    await assentar(tester);
    expect(
      find.text('50%'),
      findsOneWidget,
    ); // 1 de 2 já concluído no computador
    expect(find.text('1 de 2 veículos vistoriados'), findsOneWidget);
    expect(find.text('Saúde'), findsOneWidget);
  });
}
