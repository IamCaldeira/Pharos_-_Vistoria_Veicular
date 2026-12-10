import 'package:app/dados/repositorio.dart';
import 'package:app/dominio/modelos.dart';
import 'package:app/main.dart';
import 'package:app/rede/api.dart';
import 'package:app/sessao/autenticacao.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'apoio.dart';
import 'autenticacao_test.dart' show CofreNaMemoria;
import 'telas_apoio.dart';

Map<String, Object?> consulta = {
  'nome': 'Rafael Consulta',
  'matricula': '2',
  'perfil': 'consulta',
  'modulos': ['relatorios'],
  'secretaria': '',
};

void main() {
  sqfliteFfiInit();

  test('sem a lista de módulos, vale o que o perfil sempre pôde', () {
    Usuario de(String perfil) =>
        Usuario.fromJson({'nome': 'A', 'matricula': '1', 'perfil': perfil});
    expect(de('vistoriador').pode('vistoria'), isTrue);
    expect(de('vistoriador').pode('relatorios'), isTrue);
    expect(de('admin').pode('vistoria'), isTrue);
    expect(de('consulta').pode('vistoria'), isFalse);
    final m = Usuario.fromJson(consulta);
    expect([m.pode('relatorios'), m.pode('vistoria')], [true, false]);
  });

  test(
    'os módulos valem sem conexão e mudam quando o computador avisa',
    () async {
      final cofre = CofreNaMemoria();
      Object? falha;
      Autenticacao criar() => Autenticacao(cofre, (m, s) async {
        if (falha != null) throw falha;
        return Sessao('t', Usuario.fromJson(consulta));
      }, iteracoes: 10);

      await criar().entrar('2', 'x');
      falha = SemConexao();
      final auth = criar();
      final u = await auth.entrar('2', 'x');
      expect([u.pode('relatorios'), u.pode('vistoria')], [true, false]);

      await auth.atualizarAcesso({
        ...consulta,
        'perfil': 'vistoriador',
        'modulos': ['vistoria'],
      });
      expect(auth.atual!.pode('vistoria'), isTrue);
      expect(await auth.token(auth.atual!), 't'); // a sessão continua
      final depois = criar();
      await depois.carregar();
      expect(depois.atual!.pode('vistoria'), isTrue);

      // aviso sobre outra pessoa não mexe em quem está logado
      await auth.atualizarAcesso({...consulta, 'matricula': '999'});
      expect(auth.atual!.pode('vistoria'), isTrue);
    },
  );

  testWidgets('quem não faz vistoria não vê a vistoria', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(() => a.estado.auth.atualizarAcesso(consulta));
    await tester.pumpWidget(AppPharos(a.estado));
    await assentar(tester);

    expect(find.text('Veículo fora da lista'), findsNothing);
    expect(find.text('ABC1D23'), findsNothing);
    expect(find.text('Atualizar meu acesso'), findsOneWidget);

    await tocar(tester, find.byTooltip('Abrir menu'));
    for (final item in [
      'Vistoria da frota',
      'Progresso',
      'Enviar vistorias',
      'Oficina',
    ]) {
      expect(find.widgetWithText(ListTile, item), findsNothing, reason: item);
    }
    for (final item in ['Início', 'Relatórios', 'Ajustes', 'Sair']) {
      expect(find.widgetWithText(ListTile, item), findsOneWidget, reason: item);
    }
  });

  testWidgets('quem vistoria continua entrando na lista', (tester) async {
    final a = await Ambiente.criar(tester);
    await tester.pumpWidget(AppPharos(a.estado));
    await assentar(tester);
    expect(find.text('ABC1D23'), findsOneWidget);
    expect(find.text('Veículo fora da lista'), findsOneWidget);
  });

  testWidgets(
    'a carroceria vem do computador, é buscada e pode ser corrigida',
    (tester) async {
      final a = await Ambiente.criar(tester);
      final Repositorio repo = a.repo;
      await tester.runAsync(() async {
        await repo.salvarDownload(
          dadosDoServidor(
            veiculos: [
              {...veiculoDoServidor(), 'carroceria': 'Odontomóvel'},
              veiculoDoServidor(id: 13, chave: 'XYZ9A88', ident: 'bb'),
            ],
          ),
        );
        final achados = await repo.listar(busca: 'odonto');
        expect(achados.map((i) => i.chave), ['ABC1D23']);
        expect(achados.single.marcaModelo, 'VW Gol · Odontomóvel');
        expect((await repo.veiculo(12))!.cadastro['carroceria'], 'Odontomóvel');
      });
    },
  );
}
