/// Enviar o dia de trabalho ao computador.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_estado.dart';
import '../../rede/api.dart';
import '../../rede/exportador.dart';
import '../../rede/sincronizador.dart';
import '../componentes.dart';
import '../tema.dart';
import 'vistoria.dart';

class TelaEnvio extends StatefulWidget {
  const TelaEnvio(this.estado, {super.key, this.enviar});
  final AppEstado estado;
  final Stream<Progresso> Function()? enviar;

  @override
  State<TelaEnvio> createState() => _TelaEnvioState();
}

class _TelaEnvioState extends State<TelaEnvio> {
  final _resultados = <Progresso>[];
  Progresso? _atual;
  String? _erro, _arquivo;
  bool _ocupado = false;

  AppEstado get estado => widget.estado;

  @override
  void initState() {
    super.initState();
    estado.atualizar();
  }

  Stream<Progresso> _doComputador() async* {
    final api = await estado.apiDoUsuario();
    try {
      final sincronizador = Sincronizador(
        estado.repo,
        estado.fila,
        api,
        aoBaixar: (dados) => estado.auth.atualizarAcesso(dados['usuario']),
      );
      final outras = await sincronizador.deOutroBanco();
      if (outras > 0) {
        if (!mounted) return;
        final seguir = await confirmar(
          context,
          '$outras vistoria(s) foram feitas com a lista de outro computador, ou o banco foi zerado. '
              'Se enviar, ficarão aguardando revisão neste computador. Enviar mesmo assim?',
          'Enviar',
        );
        if (!seguir) return;
      }
      yield* sincronizador.enviarTudo();
    } finally {
      api.fechar();
    }
  }

  Future<void> _executar(Future<void> Function() acao) async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await acao();
    } on SessaoExpirada {
      final u = estado.usuario;
      if (u != null) await estado.auth.sessaoRecusada(u);
      if (mounted) {
        Navigator.of(context).popUntil((r) => r.isFirst);
        await estado.atualizar();
      }
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    } finally {
      await estado.atualizar();
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _enviar() => _executar(() async {
    setState(_resultados.clear);
    await for (final p in (widget.enviar ?? _doComputador)()) {
      if (!mounted) return;
      setState(() {
        _atual = p;
        if (p.resultado != null) _resultados.add(p);
      });
    }
    if (mounted) setState(() => _atual = null);
  });

  Future<void> _exportar() => _executar(() async {
    // pasta do app visível quando o celular é ligado por cabo
    final base =
        await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    final arquivo = await Exportador(
      estado.repo,
      estado.fila,
    ).exportar(Directory('${base.path}/envios'));
    if (mounted) setState(() => _arquivo = arquivo.path);
  });

  String _descricao(Progresso p) => switch (p.resultado) {
    ResultadoEnvio.aplicada => 'Recebida pelo computador',
    ResultadoEnvio.emRevisao => 'Recebida: aguarda revisão no computador',
    _ => 'Não enviada: ${p.mensagem}',
  };

  @override
  Widget build(BuildContext context) {
    final pendentes = estado.pendentes;
    final atual = _atual;
    return Scaffold(
      appBar: AppBar(title: const Text('Enviar vistorias')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: estado,
          builder: (context, _) => Rolagem(
            children: [
              Text(
                estado.pendentes == 0
                    ? 'Nada pendente para enviar.'
                    : '${estado.pendentes} vistoria(s) concluída(s) aguardando envio.',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              const Aviso(
                'O que ainda não foi enviado só existe neste celular: desinstalar o aplicativo ou '
                'limpar os dados dele apaga essas vistorias.',
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _ocupado ? null : _enviar,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Enviar ao computador'),
              ),
              if (_ocupado && atual != null) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: atual.total == 0
                      ? null
                      : (atual.atual - 1) / atual.total,
                  color: corDestaque,
                ),
                Text(
                  'Enviando ${atual.atual} de ${atual.total}: ${atual.chave}. Mantenha o aplicativo aberto.',
                ),
              ],
              if (_erro != null) Aviso(_erro!, tom: Tom.erro),
              for (final p in _resultados)
                Card(
                  child: ListTile(
                    leading: Icon(
                      p.resultado == ResultadoEnvio.falhou
                          ? Icons.error
                          : Icons.check_circle,
                      color: p.resultado == ResultadoEnvio.falhou
                          ? const Color(0xFFB91C1C)
                          : p.resultado == ResultadoEnvio.emRevisao
                          ? const Color(0xFFB45309)
                          : const Color(0xFF047857),
                    ),
                    title: Text(
                      p.chave,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(_descricao(p)),
                  ),
                ),
              const SizedBox(height: 20),
              const Text(
                'Sem Wi-Fi? Gere um arquivo e copie para o computador pelo cabo.',
                style: TextStyle(color: corTextoSuave),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _ocupado || pendentes == 0 ? null : _exportar,
                icon: const Icon(Icons.save_alt),
                label: const Text('Exportar arquivo'),
              ),
              if (_arquivo != null) ...[
                Aviso(
                  'Arquivo gerado:\n$_arquivo\nNo computador, abra "Envios do app" e use "Importar".',
                  tom: Tom.ok,
                ),
                OutlinedButton.icon(
                  onPressed: () => SharePlus.instance.share(
                    ShareParams(files: [XFile(_arquivo!)]),
                  ),
                  icon: const Icon(Icons.share),
                  label: const Text('Compartilhar'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
