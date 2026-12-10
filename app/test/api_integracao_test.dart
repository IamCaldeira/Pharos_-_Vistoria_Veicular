import 'dart:convert';

import 'package:app/rede/api.dart';
import 'package:app/rede/pareamento.dart';
import 'package:flutter_test/flutter_test.dart';

import 'servidor.dart';

void main() {
  late ServidorDeTeste servidor;

  setUpAll(() async => servidor = await ServidorDeTeste.iniciar());
  tearDownAll(() => servidor.parar());

  test(
    'pareia, entra e baixa a lista pelo certificado do computador',
    () async {
      final par = await Pareamento.lerQr(servidor.pareamento).confirmar();
      final api = Api(Pareamento.fromJson(par.toJson()));
      final sessao = await api.login(servidor.matricula, servidor.senha);
      expect(
        (sessao.usuario.nome, sessao.usuario.perfil),
        ('Ana Admin', 'admin'),
      );
      final dados = await api.dados();
      expect((dados['veiculos'] as List).length, 2);
    },
  );

  test('senha errada devolve a mensagem do computador', () async {
    final api = Api(await Pareamento.lerQr(servidor.pareamento).confirmar());
    await expectLater(
      api.login(servidor.matricula, 'errada'),
      throwsA(
        isA<ErroServidor>().having(
          (e) => e.mensagem,
          'mensagem',
          contains('incorretos'),
        ),
      ),
    );
    await expectLater(api.dados(), throwsA(isA<SessaoExpirada>()));
  });

  test(
    'QR com outra impressão digital é recusado antes de qualquer senha',
    () async {
      final qr = (jsonDecode(servidor.pareamento) as Map)
        ..['ca_sha256'] = '0' * 64;
      await expectLater(
        Pareamento.lerQr(jsonEncode(qr)).confirmar(),
        throwsA(isA<CertificadoNaoConfere>()),
      );
    },
  );

  test('certificado trocado depois do pareamento é recusado', () async {
    final par = await Pareamento.lerQr(servidor.pareamento).confirmar();
    final outro = await ServidorDeTeste.iniciar();
    addTearDown(outro.parar);
    final enderecoDoOutro = Pareamento.lerQr(outro.pareamento).enderecos;
    final api = Api(
      Pareamento(
        enderecos: enderecoDoOutro,
        http: par.http,
        digital: par.digital,
        pem: par.pem,
      ),
    );
    await expectLater(
      api.login(servidor.matricula, servidor.senha),
      throwsA(isA<CertificadoNaoConfere>()),
    );
  });

  test('QR do Pharos com o nome novo ou o antigo', () {
    final texto = jsonDecode(servidor.pareamento) as Map;
    for (final nome in ['pharos', 'sigfrota']) {
      final p = Pareamento.lerQr(jsonEncode({...texto, 'app': nome}));
      expect(p.digital, texto['ca_sha256']);
    }
  });

  test('QR que não é do Pharos', () {
    expect(
      () => Pareamento.lerQr('https://exemplo.com'),
      throwsA(isA<QrInvalido>()),
    );
    expect(
      () => Pareamento.lerQr('{"app":"outro"}'),
      throwsA(isA<QrInvalido>()),
    );
  });

  test('computador desligado: sem conexão', () async {
    final par = await Pareamento.lerQr(servidor.pareamento).confirmar();
    final api = Api(
      Pareamento(
        enderecos: ['https://127.0.0.1:1'],
        http: par.http,
        digital: par.digital,
        pem: par.pem,
      ),
    );
    await expectLater(api.dados(), throwsA(isA<SemConexao>()));
  });
}
