import 'dart:io';

import 'package:app/dominio/modelos.dart';
import 'package:app/rede/api.dart';
import 'package:app/rede/sincronizador.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'celular.dart';
import 'servidor.dart';

/// Falha ao enviar a terceira foto, como um Wi-Fi que cai.
class ApiQueCai extends Api {
  ApiQueCai(super.pareamento, {super.token});
  int fotos = 0;
  @override
  Future<void> enviarFoto(String vistoria, String foto, File arquivo) {
    if (++fotos == 3) throw SemConexao();
    return super.enviarFoto(vistoria, foto, arquivo);
  }
}

class ApiQueConta extends Api {
  ApiQueConta(super.pareamento, {super.token});
  int fotos = 0;
  @override
  Future<void> enviarFoto(String vistoria, String foto, File arquivo) {
    fotos++;
    return super.enviarFoto(vistoria, foto, arquivo);
  }
}

void main() {
  sqfliteFfiInit();
  late ServidorDeTeste servidor;
  late Celular celular;

  setUp(() async {
    servidor = await ServidorDeTeste.iniciar();
    celular = await Celular.conectar(servidor);
  });

  tearDown(() async {
    await celular.desligar();
    await servidor.parar();
  });

  Future<List<Progresso>> enviar([Celular? c]) async {
    c ??= celular;
    return (await c.sincronizador.enviarTudo().toList())
        .where((p) => p.resultado != null)
        .toList();
  }

  Future<Map> veiculoNoServidor(String chave) async {
    final lista =
        (await celular.api.pedir('GET', '/api/veiculos?completo=1'))['veiculos']
            as List;
    return lista.firstWhere((v) => v['chave'] == chave) as Map;
  }

  test(
    'duas vistorias chegam com as fotos idênticas e PDF; reenviar não duplica',
    () async {
      final a = await celular.vistoriar('ABC1D23', situacao: 'Em uso');
      await celular.vistoriar('XYZ9A88', situacao: 'Parado');
      await celular.fila.processarPendentes(); // calcula o hash das fotos
      final hashes = {
        for (final f in (await celular.repo.vistoria(a))!.fotos)
          f.etapa: f.sha256,
      };

      final resultados = await enviar();
      expect(
        [for (final p in resultados) p.resultado],
        [ResultadoEnvio.aplicada, ResultadoEnvio.aplicada],
      );
      expect(await celular.repo.pendentesDeEnvio(), isEmpty);

      final v = await veiculoNoServidor('ABC1D23');
      expect(
        (v['status'], v['n_fotos'], v['vistoriador_nome']),
        ('concluido', hashes.length, 'Ana Admin'),
      );
      for (final f in v['fotos'] as List) {
        final bytes = File(
          '${servidor.dados.path}/fotos/ABC1D23/originais/${f['arquivo']}',
        ).readAsBytesSync();
        expect(sha256.convert(bytes).toString(), hashes[f['etapa']]);
      }
      expect(
        File(
          '${servidor.dados.path}/relatorios/ABC1D23_relatorio.pdf',
        ).existsSync(),
        isTrue,
      );

      expect(await enviar(), isEmpty);
      expect((await veiculoNoServidor('ABC1D23'))['n_fotos'], hashes.length);
    },
  );

  test(
    'implemento: o roteiro respondido no celular chega ao computador',
    () async {
      final v = await celular.repo.novoVeiculo({
        'patrimonio': 'PAT10',
        'tipo': 'Implemento / Reboque',
      }, celular.sessao.usuario);
      final cfg = (await celular.repo.config())!;
      final itens = cfg.implemento!.itensDe('Grade');
      await celular.repo.salvarFormulario(
        v.uuid,
        dados: {'situacao': 'Em uso'},
        roteiro: {
          'tipo': 'Grade',
          'conservacao': 'Bom',
          'itens': <String, Object?>{for (final i in itens) i.id: 'ok'},
          'contagens': <String, Object?>{
            'discos': {'total': '24', 'faltando': '2'},
          },
        },
      );
      for (final e in cfg.etapasImplemento) {
        await celular.repo.pularEtapa(v.uuid, e.id);
      }
      await celular.repo.concluir(v.uuid);

      final resultados = await enviar();
      expect(resultados.single.resultado, ResultadoEnvio.aplicada);
      final salvo = await veiculoNoServidor(v.chave);
      expect(salvo['roteiro_obj']['contagens']['discos'], {
        'total': 24,
        'faltando': 2,
      });
      expect(salvo['etapas_total'], cfg.etapasImplemento.length);
    },
  );

  test('queda no meio: retoma e envia só o que falta', () async {
    await celular.vistoriar(
      'ABC1D23',
      etapas: ['frente', 'traseira', 'painel', 'motor'],
    );
    final cai = ApiQueCai(celular.api.pareamento, token: celular.api.token);
    await expectLater(
      celular.sincronizadorCom(cai).enviarTudo().toList(),
      throwsA(isA<SemConexao>()),
    );
    final pendente = (await celular.repo.pendentesDeEnvio()).single;
    expect((pendente.tentada, pendente.erro), (true, null));

    final conta = ApiQueConta(celular.api.pareamento, token: celular.api.token);
    final fim = await celular.sincronizadorCom(conta).enviarTudo().toList();
    expect(fim.last.resultado, ResultadoEnvio.aplicada);
    expect(conta.fotos, 2);
    expect((await veiculoNoServidor('ABC1D23'))['n_fotos'], 4);
  });

  test(
    'conflito entre dois celulares vai para revisão e conta como entregue',
    () async {
      final outro = await Celular.conectar(servidor);
      addTearDown(outro.desligar);
      await celular.vistoriar('ABC1D23', situacao: 'Em uso');
      await outro.vistoriar('ABC1D23', situacao: 'Parado');
      expect((await enviar()).single.resultado, ResultadoEnvio.aplicada);
      expect((await enviar(outro)).single.resultado, ResultadoEnvio.emRevisao);
      expect(await outro.repo.pendentesDeEnvio(), isEmpty);
      expect((await veiculoNoServidor('ABC1D23'))['situacao'], 'Em uso');
    },
  );

  test('vistoria recusada não impede as outras e guarda o motivo', () async {
    await celular.vistoriar('ABC1D23', situacao: 'Voando');
    await celular.vistoriar('XYZ9A88');
    final r = await enviar();
    expect(
      [for (final p in r) (p.chave, p.resultado)],
      [
        ('ABC1D23', ResultadoEnvio.falhou),
        ('XYZ9A88', ResultadoEnvio.aplicada),
      ],
    );
    final recusada = (await celular.repo.pendentesDeEnvio()).single;
    expect(recusada.erro, contains('situação'));
    expect(recusada.estado, EstadoVistoria.concluida);
  });

  test(
    'veículo de campo passa a ter o id do computador; refazer depois não gera conflito',
    () async {
      await celular.vistoriarNovo({
        'placa': 'NEW1A11',
        'marca_modelo': 'Trator',
      });
      expect((await enviar()).single.resultado, ResultadoEnvio.aplicada);
      final item = (await celular.repo.listar(busca: 'NEW1A11')).single;
      expect(item.idLocal, greaterThan(0));
      expect(item.status, 'concluido');

      await celular.vistoriar('NEW1A11', situacao: 'Parado');
      expect((await enviar()).single.resultado, ResultadoEnvio.aplicada);
    },
  );
}
