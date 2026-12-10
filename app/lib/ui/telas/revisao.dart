/// Revisão antes de concluir, e a tela final.
library;

import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../../dominio/implemento.dart';
import '../../dominio/modelos.dart';
import '../../dominio/regras.dart';
import '../componentes.dart';
import '../tema.dart';
import 'foto.dart';

class PassoRevisao extends StatefulWidget {
  const PassoRevisao({
    super.key,
    required this.estado,
    required this.vistoria,
    required this.aoMudar,
    required this.aoIr,
    required this.aoConcluir,
  });

  final AppEstado estado;
  final Vistoria vistoria;
  final void Function(Vistoria) aoMudar;
  final void Function(int indice) aoIr;
  final VoidCallback aoConcluir;

  @override
  State<PassoRevisao> createState() => _PassoRevisaoState();
}

class _PassoRevisaoState extends State<PassoRevisao> {
  String? _erro;

  Future<void> _ir(int indice, EtapaStatus e) async {
    try {
      if (e.status != StatusEtapa.pendente) {
        widget.aoMudar(
          await widget.estado.repo.refazerEtapa(
            widget.vistoria.uuid,
            e.etapa.id,
          ),
        );
      }
      widget.aoIr(indice);
    } catch (erro) {
      if (mounted) setState(() => _erro = '$erro');
    }
  }

  Widget _linha(String rotulo, String valor) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(rotulo, style: const TextStyle(color: corTextoSuave)),
        ),
        Expanded(
          child: Text(
            valor.isEmpty ? '—' : valor,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cfg = widget.estado.config!;
    final v = widget.vistoria;
    final naoLocalizado = v.situacao == 'Não localizado';
    final etapas = statusEtapas(cfg, v);
    final roteiro = v.roteiro;
    final problemas = roteiro == null
        ? const <String>[]
        : problemasDoRoteiro(cfg.implemento!, roteiro);
    final faltam = etapas.where((e) => e.status == StatusEtapa.pendente).length;
    final itens = v.itens;
    final textoItens = itens == null
        ? '—'
        : itens['na'] == true
        ? 'Não se aplica'
        : [
            for (final i in cfg.itens)
              '${i.titulo}: ${itens[i.id] == true ? 'sim' : 'não'}',
          ].join(' · ');

    return Rolagem(
      children: [
        Text(
          'Revisão · ${v.chave}',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                _linha(
                  'Tipo de vistoria',
                  nomeTipoVistoria(v.dados['tipo_vistoria'] ?? ''),
                ),
                _linha('Situação', v.situacao),
                if (roteiro != null) ...[
                  _linha('Implemento', '${roteiro['tipo'] ?? ''}'),
                  _linha('Conservação', '${roteiro['conservacao'] ?? ''}'),
                  _linha(
                    'Problemas',
                    problemas.isEmpty ? 'Nenhum' : problemas.join(' · '),
                  ),
                ] else ...[
                  _linha('Plotado', v.dados['plotado'] ?? ''),
                  _linha('Placa legível', v.dados['placa_legivel'] ?? ''),
                  _linha(
                    'Para-brisa quebrado',
                    v.dados['parabrisa_quebrado'] ?? '',
                  ),
                  _linha('Categoria', v.dados['categoria'] ?? ''),
                  _linha(
                    'Faróis/lanternas',
                    v.dados['farois_funcionando'] == 'Não'
                        ? 'Com defeito: ${v.dados['farois_problema'] ?? ''}'
                        : v.dados['farois_funcionando'] ?? '',
                  ),
                  _linha('Hodômetro', v.dados['odometro'] ?? ''),
                  _linha('Itens', textoItens),
                ],
                _linha(
                  'GPS',
                  v.lat == null
                      ? 'não registrado'
                      : '±${(v.acc ?? 0).round()} m',
                ),
              ],
            ),
          ),
        ),
        if (v.dados['pendencia_grave'] == 'Sim')
          Aviso(
            'Pendência grave: ${v.dados['pendencia_grave_motivo'] ?? ''}',
            tom: Tom.erro,
            icone: Icons.block,
          ),
        if (naoLocalizado)
          const Aviso(
            'Veículo marcado como não localizado. Não é necessário tirar fotos.',
          )
        else
          for (final (i, e) in etapas.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        switch (e.status) {
                          StatusEtapa.ok ||
                          StatusEtapa.semAvarias => Icons.check_circle,
                          StatusEtapa.pulada => Icons.skip_next,
                          StatusEtapa.pendente => Icons.error,
                          StatusEtapa.mantida => Icons.lock_outline,
                        },
                        color: switch (e.status) {
                          StatusEtapa.ok ||
                          StatusEtapa.semAvarias => const Color(0xFF047857),
                          StatusEtapa.pulada => const Color(0xFFB45309),
                          StatusEtapa.pendente => const Color(0xFFB91C1C),
                          StatusEtapa.mantida => corTextoSuave,
                        },
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.etapa.titulo,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (e.status != StatusEtapa.ok)
                              Text(
                                e.status == StatusEtapa.semAvarias
                                    ? 'Sem avarias visíveis'
                                    : e.status == StatusEtapa.pulada
                                    ? 'Pulada'
                                    : e.status == StatusEtapa.mantida
                                    ? 'Mantida da vistoria anterior'
                                    : 'Falta',
                                style: const TextStyle(
                                  color: corTextoSuave,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (e.status != StatusEtapa.mantida)
                        TextButton(
                          onPressed: () => _ir(i, e),
                          child: Text(
                            e.status == StatusEtapa.pendente
                                ? 'Fazer'
                                : 'Refazer',
                          ),
                        ),
                    ],
                  ),
                  Miniaturas(widget.estado, e.fotos),
                ],
              ),
            ),
        if (_erro != null) Aviso(_erro!, tom: Tom.erro),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: !naoLocalizado && faltam > 0 ? null : widget.aoConcluir,
          icon: const Icon(Icons.task_alt),
          label: Text(
            !naoLocalizado && faltam > 0
                ? 'Faltam $faltam etapa(s)'
                : 'Concluir vistoria',
          ),
        ),
      ],
    );
  }
}

class PassoFim extends StatelessWidget {
  const PassoFim({super.key, required this.chave, required this.aoProximo});
  final String chave;
  final VoidCallback aoProximo;

  @override
  Widget build(BuildContext context) => Rolagem(
    margem: 24,
    children: [
      const SizedBox(height: 40),
      const Icon(Icons.check_circle, size: 88, color: Color(0xFF047857)),
      const SizedBox(height: 12),
      const Text(
        'Vistoria concluída!',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
      ),
      Text(
        chave,
        textAlign: TextAlign.center,
        style: const TextStyle(color: corTextoSuave),
      ),
      const SizedBox(height: 16),
      const Aviso(
        'Salva no celular. Envie ao computador no fim do expediente.',
        tom: Tom.info,
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: aoProximo,
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Próximo veículo'),
      ),
    ],
  );
}
