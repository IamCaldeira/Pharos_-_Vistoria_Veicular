import 'dart:io';

import 'package:app/dados/repositorio.dart';
import 'package:app/rede/exportador.dart';
import 'package:app/rede/sincronizador.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'celular.dart';
import 'servidor.dart';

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

  Exportador exportador() => Exportador(celular.repo, celular.fila);

  test(
    'o computador importa o arquivo; depois a rede reconhece como entregue',
    () async {
      await celular.vistoriar(
        'ABC1D23',
      ); // fotos ainda sem hash: o exportador calcula antes
      await celular.vistoriar('XYZ9A88');
      final arquivo = await exportador().exportar(celular.pasta);
      expect(arquivo.path, matches(RegExp(r'Pharos_\d{8}_\d{4}\.pharos$')));
      expect(
        celular.pasta.listSync().where((f) => f.path.endsWith('.parte')),
        isEmpty,
      );

      final r = await celular.api.pedir(
        'POST',
        '/api/app/importar',
        arquivo: arquivo,
      );
      expect(r['aplicadas'], 2);
      expect(r['erros'], isEmpty);

      final pendentes = await celular.repo.pendentesDeEnvio();
      expect(
        pendentes.length,
        2,
      ); // sem confirmação por arquivo, continuam no celular
      expect(pendentes.every((v) => v.tentada), isTrue);

      final fim = await celular.sincronizador.enviarTudo().toList();
      expect([for (final p in fim) p.resultado].whereType<ResultadoEnvio>(), [
        ResultadoEnvio.aplicada,
        ResultadoEnvio.aplicada,
      ]);
      expect(await celular.repo.pendentesDeEnvio(), isEmpty);
    },
  );

  test('sem vistorias concluídas não cria arquivo', () async {
    await expectLater(
      exportador().exportar(celular.pasta),
      throwsA(isA<RegraVioladaErro>()),
    );
    expect(
      celular.pasta.listSync().whereType<File>().where(
        (f) => f.path.contains('Pharos_'),
      ),
      isEmpty,
    );
  });
}
