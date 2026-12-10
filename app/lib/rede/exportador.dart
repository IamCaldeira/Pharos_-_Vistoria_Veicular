/// Arquivo .pharos: reserva para quando o Wi-Fi falha.
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import '../dados/repositorio.dart';
import '../dominio/modelos.dart';
import '../dominio/regras.dart';
import '../servicos/fotos.dart';

class Exportador {
  Exportador(this._repo, this._fila);

  final Repositorio _repo;
  final FilaDeFotos _fila;

  /// Todas as concluídas ainda não confirmadas, escritas direto no disco (podem ser vários GB).
  Future<File> exportar(Directory destino) async {
    await _fila.processarPendentes();
    final vistorias = <Vistoria>[];
    for (final p in await _repo.pendentesDeEnvio()) {
      if (!p.fotos.every((f) => _repo.arquivoDe(f).existsSync())) continue;
      // reservada agora: o que entrar no arquivo é exatamente o que ficou marcado como tentado
      final v = await _repo.reservarParaEnvio(p.uuid);
      if (v != null) vistorias.add(v);
    }
    if (vistorias.isEmpty) {
      throw RegraVioladaErro('Não há vistorias concluídas para exportar.');
    }

    await destino.create(recursive: true);
    final agora = dataHora(
      DateTime.now(),
    ).replaceAll(RegExp('[-:]'), '').replaceAll(' ', '_');
    final nome = 'Pharos_${agora.substring(0, 13)}.pharos';
    final parte = File('${destino.path}/$nome.parte');
    final zip = ZipFileEncoder()..create(parte.path);
    try {
      zip.addArchiveFile(
        ArchiveFile.string(
          'pacote.json',
          jsonEncode({
            'formato': 'pharos',
            'v': 1,
            'vistorias': [for (final v in vistorias) v.uuid],
          }),
        ),
      );
      for (final v in vistorias) {
        zip.addArchiveFile(
          ArchiveFile.string(
            'vistorias/${v.uuid}/manifesto.json',
            jsonEncode(manifesto(v)),
          ),
        );
        for (final f in v.fotos) {
          // sem compressão: JPEG não diminui e o celular trabalha menos
          await zip.addFile(
            _repo.arquivoDe(f),
            'vistorias/${v.uuid}/${f.uuid}.jpg',
            0,
          );
        }
      }
      await zip.close();
    } catch (_) {
      await zip.close();
      if (parte.existsSync()) parte.deleteSync();
      rethrow;
    }
    return parte.rename('${destino.path}/$nome');
  }
}
