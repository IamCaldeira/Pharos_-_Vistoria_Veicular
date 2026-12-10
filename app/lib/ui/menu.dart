/// Menu lateral. Um módulo novo é só mais uma linha em [modulos].
library;

import 'package:flutter/material.dart';

import '../app_estado.dart';
import 'tema.dart';
import 'telas/progresso.dart';
import 'telas/relatorios.dart';

class Modulo {
  const Modulo(this.titulo, this.icone, this.exige, [this.tela]);
  final String titulo;
  final IconData icone;
  final String exige; // módulo que precisa estar liberado no cadastro
  final Widget Function(AppEstado estado)? tela; // null: é a tela inicial
}

final modulos = <Modulo>[
  const Modulo('Vistoria da frota', Icons.fact_check_outlined, 'vistoria'),
  Modulo(
    'Relatórios',
    Icons.picture_as_pdf_outlined,
    'relatorios',
    TelaRelatorios.new,
  ),
  Modulo('Progresso', Icons.bar_chart, 'vistoria', TelaProgresso.new),
];

class MenuLateral extends StatelessWidget {
  const MenuLateral({
    super.key,
    required this.estado,
    required this.aoAbrir,
    required this.aoEnviar,
    required this.aoAjustar,
    required this.aoSair,
  });

  final AppEstado estado;
  final void Function(Widget tela) aoAbrir;
  final VoidCallback aoEnviar, aoAjustar, aoSair;

  bool _pode(String modulo) => estado.usuario?.pode(modulo) ?? false;

  /// A tela em que o menu foi aberto: a vistoria.
  bool _atual(Modulo m) => m.tela == null;

  Widget _item(
    BuildContext context,
    String titulo,
    IconData icone,
    VoidCallback aoTocar, {
    bool atual = false,
    int selo = 0,
    Color? cor,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    child: ListTile(
      selected: atual,
      selectedTileColor: corMarcaSuave,
      selectedColor: corMarca,
      iconColor: cor,
      textColor: cor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      leading: Icon(icone),
      title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: selo == 0
          ? null
          : Badge(label: Text('$selo'), backgroundColor: corDestaque),
      onTap: () {
        Navigator.of(context).pop(); // fecha o menu
        aoTocar();
      },
    ),
  );

  Widget _grupo(String nome) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 6),
    child: Text(
      nome,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1,
        color: corTextoSuave,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Drawer(
    backgroundColor: Colors.white,
    child: Column(
      children: [
        Container(
          width: double.infinity,
          color: corMarca,
          padding: EdgeInsets.fromLTRB(
            20,
            MediaQuery.paddingOf(context).top + 20,
            20,
            16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Image.asset(
                'assets/logo_clara.png',
                height: 46,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 14),
              Text(
                estado.config?.organizacao ?? '',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${estado.usuario?.nome ?? ''} · Mat. ${estado.usuario?.matricula ?? ''}',
                style: const TextStyle(color: Color(0xFFBFD0EA), fontSize: 12),
              ),
            ],
          ),
        ),
        Container(height: 4, color: corDestaque),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _grupo('MÓDULOS'),
              if (!_pode('vistoria'))
                _item(
                  context,
                  'Início',
                  Icons.home_outlined,
                  () {},
                  atual: true,
                ),
              for (final m in modulos.where((m) => _pode(m.exige)))
                _item(context, m.titulo, m.icone, () {
                  if (!_atual(m) && m.tela != null) aoAbrir(m.tela!(estado));
                }, atual: _atual(m)),
              _grupo('SISTEMA'),
              if (_pode('vistoria'))
                _item(
                  context,
                  'Enviar vistorias',
                  Icons.cloud_upload_outlined,
                  aoEnviar,
                  selo: estado.pendentes,
                ),
              _item(context, 'Ajustes', Icons.settings_outlined, aoAjustar),
            ],
          ),
        ),
        const Divider(height: 1, color: corBorda),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _item(
              context,
              'Sair',
              Icons.logout,
              aoSair,
              cor: const Color(0xFFB91C1C),
            ),
          ),
        ),
      ],
    ),
  );
}
