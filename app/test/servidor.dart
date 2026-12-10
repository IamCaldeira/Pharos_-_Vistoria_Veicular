import 'dart:convert';
import 'dart:io';

/// Servidor Pharos real, em pasta temporária.
class ServidorDeTeste {
  ServidorDeTeste._(this._processo, this.info);

  final Process _processo;
  final Map<String, Object?> info;

  String get pareamento => info['pareamento'] as String;
  String get matricula => info['matricula'] as String;
  String get senha => info['senha'] as String;
  Directory get dados => Directory(info['dados'] as String);

  static Future<ServidorDeTeste> iniciar() async {
    // o servidor Pharos (Python), na raiz do projeto
    final processo = await Process.start('python', [
      '-m',
      'testes.servidor_para_app',
    ], workingDirectory: '..');
    final erros = StringBuffer();
    processo.stderr.transform(utf8.decoder).listen(erros.write);
    final linhas = processo.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    try {
      final primeira = await linhas.first.timeout(const Duration(seconds: 60));
      return ServidorDeTeste._(
        processo,
        (jsonDecode(primeira) as Map).cast<String, Object?>(),
      );
    } catch (e) {
      processo.kill();
      throw StateError('Servidor de teste não iniciou: $e\n$erros');
    }
  }

  Future<void> parar() async {
    await _processo.stdin.close();
    await _processo.exitCode.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        _processo.kill();
        return -1;
      },
    );
  }
}
