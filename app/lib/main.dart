import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'app_estado.dart';
import 'dados/repositorio.dart';
import 'servicos/aparelho.dart';
import 'servicos/fotos.dart';
import 'sessao/autenticacao.dart';
import 'ui/tema.dart';
import 'ui/telas/inicio.dart';
import 'ui/telas/lista.dart';
import 'ui/telas/login_tela.dart';
import 'ui/telas/pareamento_tela.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final pasta = await getApplicationDocumentsDirectory();
  final repo = await Repositorio.abrir(
    databaseFactory,
    '${pasta.path}/pharos.db',
    Directory('${pasta.path}/fotos'),
  );
  final estado = AppEstado(
    repo: repo,
    fila: FilaDeFotos(repo),
    cofre: const CofreSeguro(),
    aparelho: AparelhoReal(),
  );
  await estado.carregar();
  await estado.recuperarFotoPerdida();
  estado.processarFotos(); // fotos que ficaram por preparar na última vez
  runApp(AppPharos(estado));
}

class AppPharos extends StatelessWidget {
  const AppPharos(this.estado, {super.key});
  final AppEstado estado;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Pharos',
    debugShowCheckedModeBanner: false,
    theme: temaPharos(),
    home: Inicio(estado),
  );
}

/// Escolhe a tela conforme o que falta: conectar, entrar ou vistoriar.
class Inicio extends StatelessWidget {
  const Inicio(this.estado, {super.key});
  final AppEstado estado;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: estado,
    builder: (context, _) {
      if (estado.pareamento == null) return TelaPareamento(estado);
      if (estado.usuario == null) return TelaLogin(estado);
      final u = estado.usuario!;
      if (u.pode('vistoria')) return TelaLista(estado);
      return TelaInicio(estado);
    },
  );
}
