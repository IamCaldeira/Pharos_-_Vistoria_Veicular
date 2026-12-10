import 'dart:io';

import 'package:app/dados/repositorio.dart';
import 'package:app/dominio/modelos.dart';
import 'package:app/servicos/fotos.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'apoio.dart';

void main() {
  sqfliteFfiInit();
  late Directory pasta;
  late Repositorio repo;
  late Vistoria v;

  Future<Repositorio> abrir() => Repositorio.abrir(
    databaseFactoryFfi,
    '${pasta.path}/s.db',
    Directory('${pasta.path}/fotos'),
  );

  setUp(() async {
    pasta = await Directory.systemTemp.createTemp('pharos');
    repo = await abrir();
    await repo.salvarDownload(dadosDoServidor());
    v = await repo.iniciarOuAbrir(
      12,
      const Usuario(nome: 'V', matricula: '2', perfil: 'vistoriador'),
    );
  });

  tearDown(() async {
    await repo.fechar();
    await pasta.delete(recursive: true);
  });

  const bytes = [0xFF, 0xD8, 1, 2, 3, 4, 5];
  File daCamera() => File('${pasta.path}/camera.jpg')..writeAsBytesSync(bytes);

  test(
    'a foto fica exatamente como a câmera gerou, sem marca no celular',
    () async {
      final fila = FilaDeFotos(repo);
      await fila.receber(daCamera(), vistoria: v.uuid, etapa: 'frente');
      await fila.processarPendentes();
      final f = (await repo.vistoria(v.uuid))!.fotos.single;
      expect(repo.arquivoDe(f).readAsBytesSync(), bytes);
      expect(
        (f.pronta, f.tamanho, f.sha256),
        (true, bytes.length, sha256.convert(bytes).toString()),
      );
    },
  );

  test(
    'foto guardada antes de o app fechar é preparada na próxima abertura',
    () async {
      await FilaDeFotos(
        repo,
      ).receber(daCamera(), vistoria: v.uuid, etapa: 'frente');
      await repo.fechar(); // fechado antes de calcular a conferência
      repo = await abrir();
      expect((await repo.fotosPorPreparar()).length, 1);
      await FilaDeFotos(repo).processarPendentes();
      expect(await repo.fotosPorPreparar(), isEmpty);
      expect((await repo.vistoria(v.uuid))!.fotos.single.sha256.length, 64);
    },
  );
}
