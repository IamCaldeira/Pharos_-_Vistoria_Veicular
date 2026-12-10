import 'dart:io';

import 'package:app/dados/repositorio.dart';
import 'package:app/dominio/modelos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'apoio.dart';

const vitor = Usuario(nome: 'Vitor', matricula: '2', perfil: 'vistoriador');

void main() {
  sqfliteFfiInit();
  late Directory pasta;
  late Repositorio repo;
  var agora = DateTime(2026, 11, 27, 8);

  Future<Repositorio> abrir() => Repositorio.abrir(
    databaseFactoryFfi,
    '${pasta.path}/pharos.db',
    Directory('${pasta.path}/fotos'),
    agora: () => agora,
  );

  setUp(() async {
    agora = DateTime(2026, 11, 27, 8);
    pasta = await Directory.systemTemp.createTemp('pharos');
    repo = await abrir();
    await repo.salvarDownload(
      dadosDoServidor(
        veiculos: [
          veiculoDoServidor(versao: 'v1'),
          veiculoDoServidor(
            id: 13,
            chave: 'XYZ9A88',
            ident: 'bb',
            marcaModelo: 'Fiat Toro',
            status: 'concluido',
          ),
        ],
      ),
    );
  });

  tearDown(() async {
    await repo.fechar();
    await pasta.delete(recursive: true);
  });

  Future<Vistoria> comFoto(Vistoria v, String etapa) async {
    final nome = '${v.uuid}_${etapa}_${v.fotos.length}.jpg';
    File('${repo.pastaFotos.path}/$nome').writeAsBytesSync([1, 2, 3]);
    return repo.adicionarFoto(v.uuid, etapa: etapa, arquivo: nome);
  }

  Future<Vistoria> concluida() async {
    var v = await repo.iniciarOuAbrir(12, vitor);
    v = await repo.salvarFormulario(
      v.uuid,
      dados: {'situacao': 'Não localizado'},
    );
    v = await comFoto(v, 'frente');
    return repo.concluir(v.uuid);
  }

  test(
    'começa com a base do veículo e retoma depois de reabrir o banco',
    () async {
      var v = await repo.iniciarOuAbrir(12, vitor);
      expect(
        (v.baseId, v.baseVersao, v.ident, v.chave),
        ('base1', 'v1', 'aa', 'ABC1D23'),
      );
      expect(v.inicio, '2026-11-27 08:00:00');
      await repo.salvarFormulario(
        v.uuid,
        dados: {'situacao': 'Parado'},
        cadastro: {...v.cadastro, 'ano': '2021'},
      );
      await repo.fechar();
      repo = await abrir();
      final outra = await repo.iniciarOuAbrir(12, vitor);
      expect(
        (outra.uuid, outra.situacao, outra.cadastro['ano']),
        (v.uuid, 'Parado', '2021'),
      );
    },
  );

  test('a vistoria local aparece na lista', () async {
    await repo.iniciarOuAbrir(12, vitor);
    final andamento = await repo.listar(filtro: 'em_andamento');
    expect([for (final i in andamento) i.chave], ['ABC1D23']);
    expect([
      for (final i in await repo.listar(filtro: 'pendente')) i.chave,
    ], isEmpty);
    expect(
      [
        for (final i in await repo.listar(filtro: 'todos', busca: 'toro'))
          i.chave,
      ],
      ['XYZ9A88'],
    );
  });

  test(
    'foto de etapa única substitui; de pneus acumula; arquivo antigo é apagado',
    () async {
      var v = await repo.iniciarOuAbrir(12, vitor);
      v = await comFoto(v, 'frente');
      final primeira = repo.arquivoDe(v.fotos.single);
      v = await repo.adicionarFoto(
        v.uuid,
        etapa: 'frente',
        arquivo: 'nova.jpg',
      );
      expect(v.fotos.length, 1);
      expect(primeira.existsSync(), isFalse);
      v = await comFoto(v, 'pneus');
      v = await comFoto(v, 'pneus');
      expect(
        [for (final f in v.fotos.where((f) => f.etapa == 'pneus')) f.seq],
        [1, 2],
      );
    },
  );

  test('só concluídas aparecem para envio', () async {
    await repo.iniciarOuAbrir(13, vitor);
    final v = await concluida();
    expect([for (final p in await repo.pendentesDeEnvio()) p.uuid], [v.uuid]);
    expect(v.fim, '2026-11-27 08:00:00');
  });

  test('concluir confere as regras', () async {
    final v = await repo.iniciarOuAbrir(12, vitor);
    await expectLater(repo.concluir(v.uuid), throwsA(isA<RegraVioladaErro>()));
  });

  test(
    'editar depois de tentativa de envio gera uuid novo e anterior',
    () async {
      final v = await concluida();
      await repo.marcarTentativa(v.uuid);
      final nova = await repo.salvarFormulario(
        v.uuid,
        dados: {'obs': 'corrigido'},
      );
      expect(nova.uuid, isNot(v.uuid));
      expect(
        (nova.anterior, nova.tentada, nova.baseVersao),
        (v.uuid, false, 'v1'),
      );
      expect(nova.fotos.single.uuid, isNot(v.fotos.single.uuid));
      expect(repo.arquivoDe(nova.fotos.single).existsSync(), isTrue);
      expect(
        [for (final p in await repo.pendentesDeEnvio()) p.uuid],
        [nova.uuid],
      );
    },
  );

  test(
    'corrigir o formulário mantém concluída só se continuar completa',
    () async {
      final v = await concluida();
      final ok = await repo.salvarFormulario(v.uuid, dados: {'obs': 'x'});
      expect(ok.estado, EstadoVistoria.concluida);
      final incompleta = await repo.salvarFormulario(
        v.uuid,
        dados: {'situacao': 'Em uso'},
      );
      expect(incompleta.estado, EstadoVistoria.andamento);
    },
  );

  test(
    'baixar a lista nova não altera a vistoria pendente nem sua base',
    () async {
      var v = await repo.iniciarOuAbrir(12, vitor);
      v = await comFoto(v, 'frente');
      await repo.salvarDownload(
        dadosDoServidor(
          baseId: 'base2',
          veiculos: [veiculoDoServidor(versao: 'v9')],
        ),
      );
      final depois = await repo.iniciarOuAbrir(12, vitor);
      expect(
        (depois.uuid, depois.baseId, depois.baseVersao, depois.fotos.length),
        (v.uuid, 'base1', 'v1', 1),
      );
    },
  );

  test(
    'entregue atualiza o veículo e a próxima vistoria aponta para a anterior',
    () async {
      final v = await concluida();
      await repo.marcarTentativa(v.uuid);
      await repo.marcarEntregue(
        v.uuid,
        estado: 'aplicada',
        veiculoId: 12,
        versao: 'v2',
      );
      expect(await repo.pendentesDeEnvio(), isEmpty);
      expect(
        (await repo.listar(filtro: 'concluido')).map((i) => i.chave),
        contains('ABC1D23'),
      );
      final nova = await repo.iniciarOuAbrir(12, vitor);
      expect((nova.baseVersao, nova.anterior), ('v2', v.uuid));
    },
  );

  test('veículo de campo: entra na lista, recusa duplicado', () async {
    final v = await repo.novoVeiculo({'placa': 'new-1a11'}, vitor);
    expect((v.veiculoId, v.chave, v.idLocal < 0), (null, 'NEW1A11', true));
    expect(
      (await repo.listar(filtro: 'todos')).map((i) => i.chave),
      contains('NEW1A11'),
    );
    await expectLater(
      repo.novoVeiculo({'placa': 'NEW1A11'}, vitor),
      throwsA(isA<RegraVioladaErro>()),
    );
    await expectLater(
      repo.novoVeiculo({'placa': 'abc1d23'}, vitor),
      throwsA(isA<RegraVioladaErro>()),
    );
    await expectLater(
      repo.novoVeiculo({}, vitor),
      throwsA(isA<RegraVioladaErro>()),
    );
  });

  test('limpeza apaga só fotos de entregues há mais de 7 dias', () async {
    final v = await concluida();
    final arquivo = repo.arquivoDe(v.fotos.single);
    expect(
      await repo.limparFotosAntigas(agora.add(const Duration(days: 30))),
      0,
    ); // não entregue
    await repo.marcarEntregue(v.uuid, estado: 'revisao');
    expect(
      await repo.limparFotosAntigas(agora.add(const Duration(days: 6))),
      0,
    );
    expect(arquivo.existsSync(), isTrue);
    expect(
      await repo.limparFotosAntigas(agora.add(const Duration(days: 8))),
      1,
    );
    expect(arquivo.existsSync(), isFalse);
  });

  test(
    'o preparo de uma foto não é desfeito por salvar o formulário',
    () async {
      var v = await repo.iniciarOuAbrir(12, vitor);
      v = await comFoto(v, 'frente');
      expect((await repo.fotosPorPreparar()).single.uuid, v.fotos.single.uuid);
      await repo.atualizarFoto(v.fotos.single.uuid, (f) {
        f.pronta = true;
        f.sha256 = 'abc';
      });
      final depois = await repo.salvarFormulario(v.uuid, dados: {'obs': 'x'});
      expect(
        (depois.fotos.single.pronta, depois.fotos.single.sha256),
        (true, 'abc'),
      );
      expect(await repo.fotosPorPreparar(), isEmpty);
    },
  );

  test('refazer tudo apaga as fotos e os dados', () async {
    var v = await concluida();
    final arquivo = repo.arquivoDe(v.fotos.single);
    v = await repo.refazerTudo(v.uuid);
    expect(v.fotos, isEmpty);
    expect((v.situacao, v.estado), ('', EstadoVistoria.andamento));
    expect(arquivo.existsSync(), isFalse);
  });
}
