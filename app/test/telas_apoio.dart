import 'dart:io';

import 'package:app/app_estado.dart';
import 'package:app/dados/repositorio.dart';
import 'package:app/dominio/modelos.dart';
import 'package:app/rede/api.dart';
import 'package:app/rede/pareamento.dart';
import 'package:app/servicos/aparelho.dart';
import 'package:app/servicos/fotos.dart';
import 'package:app/sessao/autenticacao.dart';
import 'package:app/ui/tema.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'apoio.dart';
import 'autenticacao_test.dart' show CofreNaMemoria;

/// Só o certificado público, para o cliente HTTPS existir nos testes de tela.
const certificadoDeTeste = '''
-----BEGIN CERTIFICATE-----
MIICzzCCAbegAwIBAgIBATANBgkqhkiG9w0BAQsFADAfMR0wGwYDVQQDDBRDZXJ0
aWZpY2FkbyBkZSB0ZXN0ZTAeFw0yNjAxMDEwMDAwMDBaFw00NTEyMjcwMDAwMDBa
MB8xHTAbBgNVBAMMFENlcnRpZmljYWRvIGRlIHRlc3RlMIIBIjANBgkqhkiG9w0B
AQEFAAOCAQ8AMIIBCgKCAQEA0/rbJhezTOyixxQOlg5ZYHQwGIRa7kW6gTnSPzZX
yuDlEaLfWDjtoFM2UWwkuGMo2YENxFwfGZ6Uk8fh8e/A61THXF3ikGMGxcXvZdq6
2Wq6Ar+2THKIu4OO3r5mGXI5BLoRLVAh0IsrFHz8mDsVk8+BNXLEH1AtNucdLd0x
LnBQFfEAZAgqovUGylfcV5WjpxsyYn3ZQDY3zsXvXk1SCGKv8ahccnHF8IRCKpAB
n8RR/TPGlJp9CLxGP6O8UNiYttHbZP5uclMrl2dSupHWhZVxF3yT9Lf6zxvxUzcy
qPINzB3Ihvj3vJeznON+pfbaHRcdJlLakXoFYCcork+rtwIDAQABoxYwFDASBgNV
HRMBAf8ECDAGAQH/AgEAMA0GCSqGSIb3DQEBCwUAA4IBAQDS71HwpIGh+rBOuw3S
iLyfUfwQ2hnMg8bcL9Ppj93Cb6zc3y9f6J+5YAyQ6DwamEGjgvtN+oY7O9kAEzwT
ipEJxsxBvU+HTktYUdSz5SgU0XDMW9hX6+BMOP4/+R7a/11VRGZMOkAzX2tV+3DK
L+klX0mGfmk1iC6vXJr47Kf44jMwGDDfZINXlTXn3nQBsRuQPOixZq7WLnSPf4k2
lTP9Zu7x82Uw9GzUpEFAeObN6gMJG2+rwYY+o32m0sgETzZdFDYfvHAkbI0IGW5k
VkqObvEKc1HSCvaNAxZIrVHZWyxAJgPLnGuQOWhJgVETSqCtIZBTG5h6+F4Yoatz
pyPr
-----END CERTIFICATE-----
''';

const vitor = Usuario(
  nome: 'Vitor Vistoria',
  matricula: '2',
  perfil: 'vistoriador',
);

/// Aparelho falso: câmera, GPS e espaço livre são fronteiras do sistema.
class AparelhoFalso implements Aparelho {
  AparelhoFalso(this.pasta);

  final Directory pasta;
  int? livres = 50 * 1024 * 1024 * 1024;
  Posicao? posicaoAtual = const Posicao(-19.50, -43.00, 8);
  File? perdida;
  int fotosTiradas = 0;

  @override
  bool cameraComGuia = false;

  @override
  Future<File?> tirarFoto() async =>
      File('${pasta.path}/camera${fotosTiradas++}.jpg')
        ..writeAsBytesSync([0xFF, 0xD8, fotosTiradas]);

  @override
  Future<File?> recuperarFoto() async {
    final f = perdida;
    perdida = null;
    return f;
  }

  @override
  Posicao? get posicao => posicaoAtual;

  @override
  Future<void> iniciarGps() async {}

  @override
  Future<int?> bytesLivres() async => livres;
}

class Ambiente {
  Ambiente(this.estado, this.aparelho, this.pasta);

  final AppEstado estado;
  final AparelhoFalso aparelho;
  final Directory pasta;

  Repositorio get repo => estado.repo;

  /// Banco e arquivos reais em pasta temporária; só o aparelho e a rede são falsos.
  static Future<Ambiente> criar(
    WidgetTester tester, {
    bool pareado = true,
    bool logado = true,
    bool baixado = true,
  }) async {
    sqfliteFfiInit();
    return (await tester.runAsync(() async {
      final pasta = await Directory.systemTemp.createTemp('tela');
      final repo = await Repositorio.abrir(
        databaseFactoryFfiNoIsolate,
        '${pasta.path}/s.db',
        Directory('${pasta.path}/fotos'),
      );
      final cofre = CofreNaMemoria();
      final auth = Autenticacao(
        cofre,
        (m, s) async => Sessao('t', vitor),
        iteracoes: 10,
      );
      final aparelho = AparelhoFalso(pasta);
      final estado = AppEstado(
        repo: repo,
        fila: FilaDeFotos(repo),
        cofre: cofre,
        aparelho: aparelho,
        autenticacao: auth,
      );
      if (pareado) {
        await estado.salvarPareamento(
          Pareamento(
            enderecos: ['https://127.0.0.1:1'],
            http: ['http://127.0.0.1:1'],
            digital: Pareamento.digitalDe(certificadoDeTeste),
            pem: certificadoDeTeste,
          ),
        );
      }
      if (baixado) {
        await repo.salvarDownload(
          dadosDoServidor(
            veiculos: [
              veiculoDoServidor(),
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
      }
      if (logado) await auth.entrar('2', 'x');
      await estado.carregar();
      addTearDown(
        () => tester.runAsync(() async {
          await repo.fechar();
          if (pasta.existsSync()) pasta.deleteSync(recursive: true);
        }),
      );
      return Ambiente(estado, aparelho, pasta);
    }))!;
  }

  Widget envolver(Widget tela, {bool animacoes = false}) => MaterialApp(
    theme: temaPharos(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: !animacoes),
      child: child!,
    ),
    home: tela,
  );
}

/// Da revisão até o fim: assina como vistoriador e informa que ninguém acompanhou.
Future<void> assinarEConcluir(WidgetTester tester) async {
  await tocar(tester, find.text('Concluir vistoria'));
  final quadro = find.descendant(
    of: find.byKey(const Key('assinatura:vistoriador')),
    matching: find.byType(CustomPaint),
  );
  await tester.ensureVisible(quadro.last);
  await tester.pump();
  await tester.drag(quadro.last, const Offset(80, 20));
  await tocar(tester, find.byKey(const Key('sem_responsavel')));
  await tester.enterText(
    find.byKey(const Key('motivo_sem_responsavel')),
    'Setor fechado',
  );
  await tocar(tester, find.text('Assinar e concluir'));
  await assentar(tester);
}

/// Deixa o banco (que usa tempo real) responder e redesenha.
Future<void> assentar(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tocar(WidgetTester tester, Finder alvo) async {
  // um campo com foco rola a tela de volta para si depois do ensureVisible
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await tester.ensureVisible(alvo);
  await tester.pump();
  await tester.tap(alvo);
  await assentar(tester);
}
