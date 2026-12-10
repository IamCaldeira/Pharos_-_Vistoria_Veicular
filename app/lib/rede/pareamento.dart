/// Conexão com o computador a partir do QR Code do painel.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'api.dart';

/// 'pharos' é o nome atual; 'sigfrota' é o que o servidor Pharos ainda mostra no QR,
/// para não desconectar os celulares com o aplicativo antigo.
const _idsAceitos = {'pharos', 'sigfrota'};

class QrInvalido implements Exception {
  @override
  String toString() =>
      'Este QR Code não é o do Pharos. Abra "Conectar celular" no computador.';
}

/// O único certificado do texto, em DER. Qualquer outra quantidade é recusada.
List<int> _derUnico(String texto) {
  final inicios = '-----BEGIN'.allMatches(texto).length;
  final blocos = RegExp(
    '-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----',
    dotAll: true,
  ).allMatches(texto).toList();
  if (inicios != 1 || blocos.length != 1) throw CertificadoNaoConfere();
  try {
    return base64.decode(blocos.single.group(1)!.replaceAll(RegExp(r'\s'), ''));
  } on FormatException {
    throw CertificadoNaoConfere();
  }
}

/// PEM refeito a partir do DER: nada do que veio de fora, além dele, é aproveitado.
String _pemDe(List<int> der) {
  final corpo = base64.encode(der);
  return [
    '-----BEGIN CERTIFICATE-----',
    for (var i = 0; i < corpo.length; i += 64)
      corpo.substring(i, i + 64 > corpo.length ? corpo.length : i + 64),
    '-----END CERTIFICATE-----',
    '',
  ].join('\n');
}

class Pareamento {
  Pareamento({
    required this.enderecos,
    required this.http,
    required this.digital,
    this.pem = '',
  });

  factory Pareamento.lerQr(String texto) {
    try {
      final j = jsonDecode(texto) as Map;
      if (!_idsAceitos.contains(j['app']) || j['v'] != 1) throw QrInvalido();
      final p = Pareamento(
        enderecos: [for (final e in j['enderecos'] as List) '$e'],
        http: [for (final e in j['http'] as List) '$e'],
        digital: (j['ca_sha256'] as String).toLowerCase(),
      );
      if (p.enderecos.isEmpty ||
          p.enderecos.any((e) => !e.startsWith('https://'))) {
        throw QrInvalido();
      }
      return p;
    } on QrInvalido {
      rethrow;
    } catch (_) {
      throw QrInvalido();
    }
  }

  /// Confere de novo o que está salvo antes de confiar.
  factory Pareamento.fromJson(Map<String, Object?> j) {
    final digital = j['digital'] as String;
    final der = _derUnico(j['pem'] as String);
    if (sha256.convert(der).toString() != digital) {
      throw CertificadoNaoConfere();
    }
    return Pareamento(
      enderecos: [for (final e in j['enderecos'] as List) '$e'],
      http: [for (final e in j['http'] as List) '$e'],
      digital: digital,
      pem: _pemDe(der),
    );
  }

  /// Impressão digital (SHA-256 do certificado em DER).
  static String digitalDe(String pem) =>
      sha256.convert(_derUnico(pem)).toString();

  final List<String> enderecos, http;
  final String digital, pem;

  Map<String, Object?> toJson() => {
    'enderecos': enderecos,
    'http': http,
    'digital': digital,
    'pem': pem,
  };

  /// Baixa o certificado do computador e só o aceita se for o do QR Code.
  Future<Pareamento> confirmar() async {
    final cliente = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5);
    try {
      for (final endereco in http) {
        String texto;
        try {
          final pedido = await cliente.getUrl(
            Uri.parse('$endereco/app-ca.crt'),
          );
          final resposta = await pedido.close().timeout(
            const Duration(seconds: 10),
          );
          if (resposta.statusCode != 200) continue;
          texto = await resposta
              .transform(utf8.decoder)
              .join()
              .timeout(const Duration(seconds: 10));
        } on SocketException {
          continue;
        } on TimeoutException {
          continue;
        } on HttpException {
          continue;
        }
        final der = _derUnico(texto);
        if (sha256.convert(der).toString() != digital) {
          throw CertificadoNaoConfere();
        }
        return Pareamento(
          enderecos: enderecos,
          http: http,
          digital: digital,
          pem: _pemDe(der),
        );
      }
      throw SemConexao();
    } finally {
      cliente.close(force: true);
    }
  }
}
