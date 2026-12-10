/// Relatórios gerados pelo computador. O celular não gera: só mostra, quando conectado.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../../app_estado.dart';
import '../../rede/api.dart';
import '../componentes.dart';
import '../tema.dart';

class TelaRelatorios extends StatefulWidget {
  const TelaRelatorios(
    this.estado, {
    super.key,
    this.listar,
    this.baixar,
    this.abrir,
  });

  final AppEstado estado;
  // trocados nos testes
  final Future<List<RelatorioDisponivel>> Function()? listar;
  final Future<Uint8List> Function(String url)? baixar;
  final Future<void> Function(
    BuildContext context,
    String titulo,
    Uint8List pdf,
  )?
  abrir;

  @override
  State<TelaRelatorios> createState() => _TelaRelatoriosState();
}

class _TelaRelatoriosState extends State<TelaRelatorios> {
  List<RelatorioDisponivel>? _lista;
  String? _erro;
  String _busca = '';
  String? _baixando;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<T> _comOComputador<T>(Future<T> Function(Api api) acao) async {
    final api = await widget.estado.apiDoUsuario();
    try {
      return await acao(api);
    } finally {
      api.fechar();
    }
  }

  String _mensagem(Object erro) => erro is ErroServidor && erro.codigo == 404
      ? 'O computador está com uma versão antiga. Reinicie o sistema nele e tente de novo.'
      : '$erro';

  Future<void> _carregar() async {
    setState(() {
      _erro = null;
      _lista = null;
    });
    try {
      final lista =
          await (widget.listar ??
              () => _comOComputador((api) => api.relatorios()))();
      if (mounted) setState(() => _lista = lista);
    } catch (e) {
      if (mounted) setState(() => _erro = _mensagem(e));
    }
  }

  Future<void> _abrir(RelatorioDisponivel r) async {
    if (_baixando != null) return;
    setState(() {
      _baixando = r.url;
      _erro = null;
    });
    try {
      final pdf =
          await (widget.baixar ??
              (String url) => _comOComputador(
                (api) async => Uint8List.fromList(await api.baixar(url)),
              ))(r.url);
      if (!mounted) return;
      await (widget.abrir ?? _abrirNoApp)(context, r.titulo, pdf);
    } catch (e) {
      if (mounted) setState(() => _erro = _mensagem(e));
    } finally {
      if (mounted) setState(() => _baixando = null);
    }
  }

  static Future<void> _abrirNoApp(
    BuildContext context,
    String titulo,
    Uint8List pdf,
  ) => Navigator.of(context).push(rota(context, _VisorPdf(titulo, pdf)));

  @override
  Widget build(BuildContext context) {
    final busca = _busca.trim().toLowerCase();
    final itens = [
      for (final r in _lista ?? const <RelatorioDisponivel>[])
        if (busca.isEmpty ||
            '${r.titulo} ${r.marcaModelo} ${r.secretaria} ${r.tipo} ${r.numero}'
                .toLowerCase()
                .contains(busca))
          r,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Relatórios')),
      body: SafeArea(
        child: Rolagem(
          children: [
            if (_erro != null) ...[
              Aviso(_erro!, tom: Tom.erro),
              OutlinedButton.icon(
                onPressed: _carregar,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
            if (_lista == null && _erro == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_lista != null) ...[
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Placa, modelo, secretaria...',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
                onChanged: (t) => setState(() => _busca = t),
              ),
              const SizedBox(height: 8),
              if (itens.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Nenhum relatório encontrado.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: corTextoSuave),
                  ),
                ),
              for (final r in itens)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.picture_as_pdf,
                        color: Color(0xFFB91C1C),
                      ),
                      title: Text(
                        r.titulo,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        [
                          if (r.marcaModelo.isNotEmpty)
                            r.marcaModelo
                          else
                            r.tipo,
                          if (r.secretaria.isNotEmpty) r.secretaria,
                          'Nº ${r.numero} · ${r.emitidoEm}',
                        ].join('\n'),
                      ),
                      trailing: _baixando == r.url
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: () => _abrir(r),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A única cópia do PDF no celular enquanto ele está aberto: o leitor do sistema
/// precisa de um arquivo. É apagada ao fechar; sobras caem na próxima abertura.
class PdfTemporario {
  PdfTemporario._(this.arquivo);
  final File arquivo;

  static Future<PdfTemporario> criar(Uint8List pdf, {Directory? base}) async {
    final pasta = Directory(
      '${(base ?? Directory.systemTemp).path}/relatorio_aberto',
    );
    if (await pasta.exists()) await pasta.delete(recursive: true);
    await pasta.create(recursive: true);
    final arquivo = File(
      '${pasta.path}/${DateTime.now().microsecondsSinceEpoch}.pdf',
    );
    await arquivo.writeAsBytes(pdf, flush: true);
    return PdfTemporario._(arquivo);
  }

  Future<void> apagar() async {
    if (await arquivo.exists()) await arquivo.delete();
  }
}

/// Mostra as páginas do PDF, com zoom por pinça.
class _VisorPdf extends StatefulWidget {
  const _VisorPdf(this.titulo, this.pdf);
  final String titulo;
  final Uint8List pdf;

  @override
  State<_VisorPdf> createState() => _VisorPdfState();
}

class _VisorPdfState extends State<_VisorPdf> {
  late final Future<PdfTemporario> _copia = PdfTemporario.criar(widget.pdf);
  late final PdfControllerPinch _controle = PdfControllerPinch(
    document: _copia.then((c) => PdfDocument.openFile(c.arquivo.path)),
  );

  @override
  void dispose() {
    _controle.dispose();
    _copia.then((c) => c.apagar());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.titulo)),
    body: SafeArea(
      child: PdfViewPinch(
        controller: _controle,
        builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
          options: const DefaultBuilderOptions(),
          errorBuilder: (context, erro) => const Padding(
            padding: EdgeInsets.all(24),
            child: Aviso('Não foi possível abrir o PDF.', tom: Tom.erro),
          ),
        ),
      ),
    ),
  );
}
