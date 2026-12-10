// Casos encontrados na revisão final: senha exposta, edição perdida e foto perdida.
import 'dart:convert';
import 'dart:io';

import 'package:app/rede/api.dart';
import 'package:app/rede/pareamento.dart';
import 'package:app/ui/telas/ajustes.dart';
import 'package:app/ui/telas/vistoria.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'celular.dart';
import 'servidor.dart';
import 'telas_apoio.dart';

/// Faz algo no celular enquanto a primeira foto está sendo enviada.
class ApiComIntromissao extends Api {
  ApiComIntromissao(super.pareamento, this.intromissao, {super.token});
  Future<void> Function()? intromissao;

  @override
  Future<void> enviarFoto(String vistoria, String foto, File arquivo) async {
    final agora = intromissao;
    intromissao = null;
    await agora?.call();
    return super.enviarFoto(vistoria, foto, arquivo);
  }
}

void main() {
  sqfliteFfiInit();

  group('pareamento', () {
    setUp(
      () => HttpOverrides.global = null,
    ); // rede de verdade, não a simulada dos testes de tela
    Future<Pareamento> pareamentoCom(String resposta) async {
      final http = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => http.close(force: true));
      http.listen((p) {
        p.response.write(resposta);
        p.response.close();
      });
      final digital = Pareamento.digitalDe(certificadoDeTeste);
      return Pareamento(
        enderecos: ['https://127.0.0.1:1'],
        http: ['http://127.0.0.1:${http.port}'],
        digital: digital,
      );
    }

    const intruso =
        '-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----\n';

    test('recusa resposta com um certificado a mais', () async {
      for (final resposta in [
        certificadoDeTeste + intruso,
        intruso + certificadoDeTeste,
        'x$certificadoDeTeste$intruso',
      ]) {
        final p = await pareamentoCom(resposta);
        await expectLater(
          p.confirmar(),
          throwsA(isA<CertificadoNaoConfere>()),
          reason: resposta.substring(0, 20),
        );
      }
    });

    test(
      'guarda apenas o certificado conferido, nada mais do que veio na resposta',
      () async {
        final p = await (await pareamentoCom(
          'lixo antes\n$certificadoDeTeste\nlixo depois',
        )).confirmar();
        expect(p.pem, isNot(contains('lixo')));
        expect('BEGIN CERTIFICATE'.allMatches(p.pem).length, 1);
        expect(Pareamento.digitalDe(p.pem), p.digital);
      },
    );

    test('pareamento salvo com certificado que não confere é rejeitado', () {
      final salvo = {
        'enderecos': ['https://127.0.0.1:1'],
        'http': ['http://127.0.0.1:1'],
        'digital': Pareamento.digitalDe(certificadoDeTeste),
        'pem': certificadoDeTeste + intruso,
      };
      expect(
        () => Pareamento.fromJson(salvo),
        throwsA(isA<CertificadoNaoConfere>()),
      );
    });
  });

  group('envio', () {
    late ServidorDeTeste servidor;
    late Celular celular;

    setUp(() async {
      HttpOverrides.global = null;
      servidor = await ServidorDeTeste.iniciar();
      celular = await Celular.conectar(servidor);
    });
    tearDown(() async {
      await celular.desligar();
      await servidor.parar();
    });

    Future<Map> noServidor(String chave) async {
      final lista =
          (await celular.api.pedir(
                'GET',
                '/api/veiculos?completo=1',
              ))['veiculos']
              as List;
      return lista.firstWhere((v) => v['chave'] == chave) as Map;
    }

    Future<void> enviarCom(Future<void> Function() intromissao) async {
      final api = ApiComIntromissao(
        celular.api.pareamento,
        intromissao,
        token: celular.api.token,
      );
      await celular.sincronizadorCom(api).enviarTudo().toList();
      api.fechar();
    }

    test('correção feita durante o envio chega ao computador', () async {
      await celular.vistoriar('ABC1D23');
      final segunda = await celular.vistoriar('XYZ9A88');
      await enviarCom(
        () => celular.repo.salvarFormulario(segunda, dados: {'obs': 'EDITADA'}),
      );
      await celular.sincronizador
          .enviarTudo()
          .toList(); // se ficou pendente, vai agora
      expect((await noServidor('XYZ9A88'))['obs'], 'EDITADA');
      expect(await celular.repo.pendentesDeEnvio(), isEmpty);
    });

    test(
      'vistoria reaberta durante o envio não é enviada pela metade',
      () async {
        await celular.vistoriar('ABC1D23');
        final segunda = await celular.vistoriar('XYZ9A88');
        await enviarCom(() => celular.repo.refazerEtapa(segunda, 'frente'));
        expect((await noServidor('XYZ9A88'))['status'], 'pendente');
        final aberta = (await celular.repo.listar(
          busca: 'XYZ9A88',
        )).single.vistoria;
        expect(aberta, isNotNull);
        expect(aberta!.fotos.map((f) => f.etapa), ['traseira']);
      },
    );

    test(
      'avisa quando o computador não é o mesmo de onde veio a lista',
      () async {
        await celular.vistoriar('ABC1D23');
        expect(await celular.sincronizador.deOutroBanco(), 0);
        final outro = await ServidorDeTeste.iniciar();
        addTearDown(outro.parar);
        final api = Api(await Pareamento.lerQr(outro.pareamento).confirmar());
        addTearDown(api.fechar);
        await api.login(outro.matricula, outro.senha);
        expect(await celular.sincronizadorCom(api).deOutroBanco(), 1);
      },
    );
  });

  testWidgets('ler outro QR Code com envios pendentes pede confirmação', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    await tester.runAsync(() async {
      final v = await a.repo.iniciarOuAbrir(12, vitor);
      await a.repo.salvarFormulario(
        v.uuid,
        dados: {'situacao': 'Não localizado'},
      );
      await a.repo.concluir(v.uuid);
      await a.estado.atualizar();
    });
    await tester.pumpWidget(a.envolver(TelaAjustes(a.estado)));
    await assentar(tester);
    await tocar(tester, find.text('Ler outro QR Code'));
    expect(find.textContaining('ainda não enviada'), findsOneWidget);
    await tocar(tester, find.text('Cancelar'));
    expect(find.text('Ajustes'), findsOneWidget);
  });

  testWidgets(
    'miniaturas continuam apontando para o arquivo depois do preparo',
    (tester) async {
      final a = await Ambiente.criar(tester);
      await tester.runAsync(() async {
        var v = await a.repo.iniciarOuAbrir(12, vitor);
        await a.repo.salvarFormulario(v.uuid, dados: {'situacao': 'Em uso'});
        final foto = File('${a.pasta.path}/c.jpg')
          ..writeAsBytesSync(img.encodeJpg(img.Image(width: 64, height: 48)));
        await a.estado.fila.receber(foto, vistoria: v.uuid, etapa: 'frente');
      });
      await tester.pumpWidget(
        a.envolver(TelaVistoria(a.estado, 12, naRevisao: true)),
      );
      await assentar(tester);
      await tester.runAsync(() => a.estado.processarFotos());
      await assentar(tester);
      final arquivos = [
        for (final i in tester.widgetList<Image>(find.byType(Image)))
          if (i.image is ResizeImage)
            ((i.image as ResizeImage).imageProvider as FileImage).file,
      ];
      expect(arquivos, isNotEmpty);
      expect(arquivos.every((f) => f.existsSync()), isTrue);
    },
  );

  testWidgets('foto que não pôde ser guardada não some: tenta de novo e avisa', (
    tester,
  ) async {
    final a = await Ambiente.criar(tester);
    final uuid = (await tester.runAsync(
      () => a.repo.iniciarOuAbrir(12, vitor),
    ))!.uuid;
    await tester.runAsync(() async {
      await a.estado.cofre.gravar(
        'camera',
        jsonEncode({'vistoria': uuid, 'etapa': 'motor'}),
      );
      a.aparelho.perdida = File('${a.pasta.path}/perdida.jpg')
        ..writeAsBytesSync([1, 2, 3]);
      // um arquivo no lugar da pasta de fotos faz a gravação falhar, como disco cheio
      a.repo.pastaFotos.deleteSync(recursive: true);
      File(a.repo.pastaFotos.path).writeAsStringSync('x');
      await a.estado.recuperarFotoPerdida();
      expect(await a.estado.cofre.ler('camera'), isNotNull);
      expect(a.estado.avisoFoto, isNotNull);

      File(a.repo.pastaFotos.path).deleteSync();
      a.repo.pastaFotos.createSync();
      await a.estado
          .recuperarFotoPerdida(); // o sistema já não devolve a foto: vale o caminho salvo
      expect((await a.repo.vistoria(uuid))!.fotos.single.etapa, 'motor');
      expect(await a.estado.cofre.ler('camera'), isNull);
    });
  });
}
