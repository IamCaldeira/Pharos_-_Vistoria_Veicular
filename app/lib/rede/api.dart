/// Cliente do servidor Pharos. Confia somente no certificado do pareamento.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../dominio/modelos.dart';
import 'pareamento.dart';

class SemConexao implements Exception {
  @override
  String toString() =>
      'Sem conexão com o computador. Confira se o celular está na mesma rede.';
}

class SessaoExpirada implements Exception {
  @override
  String toString() => 'Sua sessão no computador expirou. Entre novamente.';
}

class CertificadoNaoConfere implements Exception {
  @override
  String toString() =>
      'O certificado não é o do computador pareado. Leia o QR Code novamente.';
}

class ErroServidor implements Exception {
  ErroServidor(this.codigo, this.mensagem);
  final int codigo;
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Um relatório que o computador já gerou.
class RelatorioDisponivel {
  RelatorioDisponivel({
    required this.tipo,
    required this.referencia,
    required this.numero,
    required this.geradoEm,
    required this.url,
    this.marcaModelo = '',
    this.secretaria = '',
  });

  factory RelatorioDisponivel.fromJson(Map<Object?, Object?> j) =>
      RelatorioDisponivel(
        tipo: '${j['tipo'] ?? ''}',
        referencia: '${j['referencia'] ?? ''}',
        numero: '${j['numero'] ?? ''}',
        geradoEm: '${j['gerado_em'] ?? ''}',
        url: '${j['url']}',
        marcaModelo: '${j['marca_modelo'] ?? ''}',
        secretaria: '${j['secretaria'] ?? ''}',
      );

  final String tipo, referencia, numero, geradoEm, url, marcaModelo, secretaria;

  /// A placa, no relatório de um veículo; senão, o assunto.
  String get titulo =>
      referencia == 'geral' ? 'Relatório geral da frota' : referencia;

  String get emitidoEm {
    final d = DateTime.tryParse(geradoEm.replaceFirst(' ', 'T'));
    if (d == null) return geradoEm;
    String n(int v) => v.toString().padLeft(2, '0');
    return '${n(d.day)}/${n(d.month)}/${d.year} ${n(d.hour)}:${n(d.minute)}';
  }
}

class Sessao {
  Sessao(this.token, this.usuario);
  final String token;
  final Usuario usuario;
}

class Api {
  Api(this.pareamento, {this.token});

  final Pareamento pareamento;
  String? token;
  String? _enderecoBom;
  HttpClient? _cliente;

  HttpClient get cliente => _cliente ??= HttpClient(
    context: SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificatesBytes(utf8.encode(pareamento.pem)),
  )..connectionTimeout = const Duration(seconds: 5);

  void fechar() => _cliente?.close(force: true);

  Future<Map<String, Object?>> pedir(
    String metodo,
    String rota, {
    Object? json,
    File? arquivo,
    Duration prazo = const Duration(seconds: 30),
  }) async {
    final enderecos = {?_enderecoBom, ...pareamento.enderecos};
    for (final endereco in enderecos) {
      try {
        final resposta = await _enviar(
          metodo,
          Uri.parse('$endereco$rota'),
          json,
          arquivo,
        ).timeout(prazo);
        _enderecoBom = endereco;
        return resposta;
      } on HandshakeException {
        throw CertificadoNaoConfere();
      } on TlsException {
        throw CertificadoNaoConfere();
      } on SocketException {
        continue; // tenta o próximo endereço; todas as operações podem ser repetidas
      } on TimeoutException {
        continue;
      } on HttpException {
        continue;
      }
    }
    _enderecoBom = null;
    throw SemConexao();
  }

  Future<Map<String, Object?>> _enviar(
    String metodo,
    Uri url,
    Object? json,
    File? arquivo,
  ) async {
    final pedido = await cliente.openUrl(metodo, url);
    if (token != null) {
      pedido.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (json != null) {
      final corpo = utf8.encode(jsonEncode(json));
      pedido.headers.contentType = ContentType.json;
      pedido.contentLength = corpo.length;
      pedido.add(corpo);
    } else if (arquivo != null) {
      pedido.headers.contentType = ContentType('image', 'jpeg');
      pedido.contentLength = await arquivo.length();
      await pedido.addStream(arquivo.openRead());
    } else if (metodo == 'POST') {
      pedido.contentLength = 0;
    }
    final resposta = await pedido.close();
    final texto = await resposta.transform(utf8.decoder).join();
    Map<String, Object?> j;
    try {
      j = (jsonDecode(texto) as Map).cast<String, Object?>();
    } catch (_) {
      throw ErroServidor(
        resposta.statusCode,
        'Resposta inválida do computador.',
      );
    }
    final mensagem =
        '${j['erro'] ?? 'Erro no computador (${resposta.statusCode}).'}';
    if (resposta.statusCode == 401) throw SessaoExpirada();
    if (resposta.statusCode >= 400 || j['ok'] == false) {
      throw ErroServidor(resposta.statusCode, mensagem);
    }
    return j;
  }

  /// Arquivo do computador (o brasão, por exemplo).
  Future<List<int>> baixar(String rota) async {
    final enderecos = {?_enderecoBom, ...pareamento.enderecos};
    for (final endereco in enderecos) {
      try {
        final pedido = await cliente.getUrl(Uri.parse('$endereco$rota'));
        if (token != null) {
          pedido.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        }
        final resposta = await pedido.close().timeout(
          const Duration(seconds: 30),
        );
        if (resposta.statusCode == 401) throw SessaoExpirada();
        if (resposta.statusCode != 200) {
          throw ErroServidor(
            resposta.statusCode,
            'Arquivo não encontrado no computador.',
          );
        }
        final bytes = [
          await for (final bloco in resposta.timeout(
            const Duration(minutes: 2),
          ))
            ...bloco,
        ];
        _enderecoBom = endereco;
        return bytes;
      } on HandshakeException {
        throw CertificadoNaoConfere();
      } on TlsException {
        throw CertificadoNaoConfere();
      } on SocketException {
        continue;
      } on TimeoutException {
        continue;
      } on HttpException {
        continue;
      }
    }
    _enderecoBom = null;
    throw SemConexao();
  }

  Future<Sessao> login(String matricula, String senha) async {
    token = null;
    final j = await pedir(
      'POST',
      '/api/app/login',
      json: {
        'matricula': matricula,
        'senha': senha,
        'aparelho': Platform.operatingSystem,
      },
    );
    final u = j['usuario'] as Map;
    token = j['token'] as String;
    return Sessao(token!, Usuario.fromJson(u));
  }

  Future<Map<String, Object?>> dados() =>
      pedir('GET', '/api/app/dados', prazo: const Duration(minutes: 2));

  Future<Map<String, Object?>> registrar(Map<String, Object?> manifesto) =>
      pedir(
        'POST',
        '/api/app/vistorias',
        json: manifesto,
        prazo: const Duration(minutes: 2),
      );

  Future<void> enviarFoto(String vistoria, String foto, File arquivo) => pedir(
    'POST',
    '/api/app/vistorias/$vistoria/fotos/$foto',
    arquivo: arquivo,
    prazo: const Duration(minutes: 3),
  );

  /// Inclui a geração do PDF no computador.
  Future<Map<String, Object?>> finalizar(String vistoria) => pedir(
    'POST',
    '/api/app/vistorias/$vistoria/finalizar',
    prazo: const Duration(minutes: 5),
  );

  Future<List<RelatorioDisponivel>> relatorios() async {
    final j = await pedir('GET', '/api/app/relatorios');
    return [
      for (final r in j['relatorios'] as List)
        RelatorioDisponivel.fromJson(r as Map),
    ];
  }

  Future<void> trocarSenha(String atual, String nova) =>
      pedir('POST', '/api/minha_senha', json: {'atual': atual, 'nova': nova});
}
