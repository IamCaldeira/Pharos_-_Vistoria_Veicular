/// Uma etapa do roteiro de fotos.
library;

import 'dart:io';

import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../../dominio/modelos.dart';
import '../../dominio/regras.dart';
import '../componentes.dart';
import '../guia.dart';
import '../tema.dart';
import 'camera.dart';
import 'vistoria.dart';

class Miniaturas extends StatelessWidget {
  const Miniaturas(this.estado, this.fotos, {super.key, this.aoApagar});
  final AppEstado estado;
  final List<Foto> fotos;
  final void Function(Foto)? aoApagar;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final f in fotos)
        SizedBox(
          width: 108,
          child: Column(
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      estado.repo.arquivoDe(f),
                      width: 108,
                      height: 81,
                      cacheWidth: 324,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => Container(
                        width: 108,
                        height: 81,
                        color: corBorda,
                        child: const Icon(Icons.image_outlined),
                      ),
                    ),
                  ),
                  if (aoApagar != null)
                    Positioned(
                      right: 0,
                      child: IconButton.filled(
                        iconSize: 16,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        tooltip: 'Apagar foto',
                        onPressed: () => aoApagar!(f),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                ],
              ),
              if (f.legenda.isNotEmpty)
                Text(
                  f.legenda,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
            ],
          ),
        ),
    ],
  );
}

class PassoFoto extends StatefulWidget {
  const PassoFoto({
    super.key,
    required this.estado,
    required this.vistoria,
    required this.indice,
    required this.aoMudar,
    required this.aoAvancar,
    required this.aoPausar,
  });

  final AppEstado estado;
  final Vistoria vistoria;
  final int indice;
  final void Function(Vistoria) aoMudar;
  final VoidCallback aoAvancar, aoPausar;

  @override
  State<PassoFoto> createState() => _PassoFotoState();
}

class _PassoFotoState extends State<PassoFoto> {
  String? _erro;
  bool _ocupado = false;
  int?
  _nova; // seq da foto recém-tirada, aguardando legenda (etapas com várias fotos)
  String _legenda = '';

  AppEstado get estado => widget.estado;
  Etapa get etapa => estado.config!.etapasDe(widget.vistoria)[widget.indice];

  Future<void> _fazer(Future<void> Function() acao) async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await acao();
    } catch (e) {
      if (mounted) {
        setState(
          () => _erro = e is Exception
              ? e.toString().replaceFirst('FileSystemException: ', '')
              : '$e',
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// Câmera com o contorno da etapa; quem preferir (ou se falhar) usa a do celular.
  Future<File?> _comGuia() async {
    final resposta = await Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (_) => TelaCamera(
          etapa.id,
          titulo: etapa.titulo,
          implemento: widget.vistoria.roteiro != null,
        ),
      ),
    );
    if (resposta == cameraDoCelular) return estado.aparelho.tirarFoto();
    return resposta as File?;
  }

  Future<void> _tirar() => _fazer(() async {
    final guiada = estado.aparelho.cameraComGuia && guias.containsKey(etapa.id);
    final v = await estado.tirarFoto(
      widget.vistoria.uuid,
      etapa.id,
      camera: guiada ? _comGuia : null,
    );
    if (v == null || !mounted) return;
    widget.aoMudar(v);
    if (!etapa.multi) {
      widget.aoAvancar();
      return;
    }
    setState(() {
      _nova = v.fotos
          .where((f) => f.etapa == etapa.id)
          .map((f) => f.seq)
          .reduce((a, b) => a > b ? a : b);
      _legenda = '';
    });
  });

  Future<void> _guardarLegenda({required bool concluir}) => _fazer(() async {
    if (_legenda.trim().isNotEmpty) {
      widget.aoMudar(
        await estado.repo.legendar(
          widget.vistoria.uuid,
          etapa: etapa.id,
          seq: _nova!,
          legenda: _legenda.trim(),
        ),
      );
    }
    if (!mounted) return;
    if (concluir) {
      widget.aoAvancar();
    } else {
      setState(() => _nova = null);
    }
  });

  Future<void> _apagar(int seq) => _fazer(() async {
    widget.aoMudar(
      await estado.repo.apagarFoto(
        widget.vistoria.uuid,
        etapa: etapa.id,
        seq: seq,
      ),
    );
    if (mounted) setState(() => _nova = null);
  });

  @override
  Widget build(BuildContext context) {
    final fotos = widget.vistoria.fotos
        .where((f) => f.etapa == etapa.id)
        .toList();
    final total = estado.config!.etapasDe(widget.vistoria).length;
    final nova = fotos.where((f) => f.seq == _nova).firstOrNull;

    if (nova != null) {
      return Rolagem(
        children: [
          Text(
            etapa.titulo,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              estado.repo.arquivoDe(nova),
              height: 260,
              fit: BoxFit.cover,
              cacheWidth: 1080,
              errorBuilder: (_, _, _) =>
                  Container(height: 120, color: corBorda),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: InputDecoration(
              labelText: 'Legenda / observação (opcional)',
              hintText: etapa.avarias
                  ? 'ex.: lanterna traseira quebrada'
                  : 'ex.: pneu dianteiro direito gasto',
            ),
            onChanged: (t) => _legenda = t,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _ocupado ? null : () => _guardarLegenda(concluir: false),
            icon: const Icon(Icons.add),
            label: const Text('Salvar e adicionar outra'),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _ocupado ? null : () => _guardarLegenda(concluir: true),
            icon: const Icon(Icons.check),
            label: const Text('Salvar e concluir etapa'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _ocupado ? null : () => _apagar(nova.seq),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Descartar foto'),
          ),
          if (_erro != null) Aviso(_erro!, tom: Tom.erro),
        ],
      );
    }

    final temFoto = fotos.isNotEmpty;
    Widget principal(String texto, IconData icone) => FilledButton.icon(
      onPressed: _ocupado ? null : _tirar,
      icon: Icon(icone),
      label: Text(texto),
    );
    Widget outro(String texto, IconData icone, VoidCallback acao) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: OutlinedButton.icon(
        onPressed: _ocupado ? null : acao,
        icon: Icon(icone),
        label: Text(texto),
      ),
    );
    final pular = outro('Não se aplica / pular', Icons.skip_next, () async {
      if (!await confirmar(context, 'Pular: ${etapa.titulo}?', 'Pular')) return;
      await _fazer(() async {
        widget.aoMudar(
          await estado.repo.pularEtapa(widget.vistoria.uuid, etapa.id),
        );
        if (mounted) widget.aoAvancar();
      });
    });

    return Rolagem(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.aoPausar,
            icon: const Icon(Icons.arrow_back),
            label: const Text('Pausar vistoria'),
          ),
        ),
        LinearProgressIndicator(
          value: widget.indice / total,
          color: corDestaque,
          backgroundColor: corBorda,
        ),
        const SizedBox(height: 8),
        Text(
          '${widget.vistoria.chave} · Etapa ${widget.indice + 1} de $total',
          style: const TextStyle(color: corTextoSuave),
        ),
        Text(
          etapa.titulo,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        if (etapa.dica.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(etapa.dica),
          ),
        const SizedBox(height: 20),
        if (etapa.multi) ...[
          principal(
            temFoto
                ? 'Adicionar outra foto'
                : (etapa.avarias ? 'Tirar foto da avaria' : 'Tirar foto'),
            Icons.photo_camera,
          ),
          if (temFoto)
            outro('Concluir etapa', Icons.check, widget.aoAvancar)
          else if (etapa.avarias)
            outro(
              'Sem avarias visíveis',
              Icons.check_circle_outline,
              () => _fazer(() async {
                widget.aoMudar(
                  await estado.repo.semAvarias(widget.vistoria.uuid),
                );
                if (mounted) widget.aoAvancar();
              }),
            )
          else
            pular,
        ] else if (temFoto) ...[
          principal('Tirar novamente', Icons.photo_camera),
          outro('Manter e continuar', Icons.check, widget.aoAvancar),
        ] else ...[
          principal('Tirar foto', Icons.photo_camera),
          pular,
        ],
        if (_erro != null) Aviso(_erro!, tom: Tom.erro),
        const SizedBox(height: 16),
        Miniaturas(
          estado,
          fotos,
          aoApagar: (f) async {
            if (await confirmar(context, 'Apagar esta foto?', 'Apagar')) {
              await _apagar(f.seq);
            }
          },
        ),
        if (statusEtapas(
              estado.config!,
              widget.vistoria,
            )[widget.indice].status ==
            StatusEtapa.pulada)
          const Aviso('Etapa pulada.'),
      ],
    );
  }
}
