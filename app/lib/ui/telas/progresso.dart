/// Painel simples do andamento, com o que este celular sabe.
library;

import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../../dados/repositorio.dart';
import '../componentes.dart';
import '../tema.dart';

class TelaProgresso extends StatefulWidget {
  const TelaProgresso(this.estado, {super.key});
  final AppEstado estado;

  @override
  State<TelaProgresso> createState() => _TelaProgressoState();
}

class _TelaProgressoState extends State<TelaProgresso> {
  Resumo? _resumo;

  @override
  void initState() {
    super.initState();
    widget.estado.repo.resumo(DateTime.now()).then((r) {
      if (mounted) setState(() => _resumo = r);
    });
  }

  Widget _numero(String rotulo, int valor, IconData icone, Color cor) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: cor, size: 20),
          const SizedBox(height: 4),
          Text(
            '$valor',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
          Text(
            rotulo,
            style: const TextStyle(color: corTextoSuave, fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget _barra(double valor, {double altura = 8}) => ClipRRect(
    borderRadius: BorderRadius.circular(altura),
    child: LinearProgressIndicator(
      value: valor,
      minHeight: altura,
      color: const Color(0xFF047857),
      backgroundColor: corBorda,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = _resumo;
    return Scaffold(
      appBar: AppBar(title: const Text('Progresso')),
      body: SafeArea(
        child: r == null
            ? const SizedBox.shrink()
            : Rolagem(
                children: [
                  Entrada(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '${r.total == 0 ? 0 : (r.concluidos * 100 / r.total).floor()}%',
                              style: const TextStyle(
                                fontSize: 40,
                                fontWeight: FontWeight.w800,
                                color: corMarca,
                              ),
                            ),
                            Text(
                              '${r.concluidos} de ${r.total} veículos vistoriados',
                            ),
                            const SizedBox(height: 12),
                            _barra(
                              r.total == 0 ? 0 : r.concluidos / r.total,
                              altura: 12,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Entrada(
                    ordem: 1,
                    child: GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: 2,
                      childAspectRatio: 1.6,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      children: [
                        _numero(
                          'Feitas hoje neste celular',
                          r.feitasHoje,
                          Icons.today,
                          corMarca,
                        ),
                        _numero(
                          'Aguardando envio',
                          r.aguardandoEnvio,
                          Icons.schedule_send,
                          corDestaque,
                        ),
                        _numero(
                          'Em andamento',
                          r.emAndamento,
                          Icons.timelapse,
                          const Color(0xFF1D4ED8),
                        ),
                        _numero(
                          'Pendência grave',
                          r.graves,
                          Icons.block,
                          const Color(0xFFB91C1C),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Por secretaria',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: corMarca,
                    ),
                  ),
                  for (final (i, s) in r.porSecretaria.indexed)
                    Entrada(
                      ordem: i + 2,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    s.nome,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${s.feitos}/${s.total}',
                                  style: const TextStyle(color: corTextoSuave),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            _barra(s.total == 0 ? 0 : s.feitos / s.total),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'Os números do computador valem desde a última atualização da lista.',
                    style: TextStyle(color: corTextoSuave, fontSize: 12),
                  ),
                ],
              ),
      ),
    );
  }
}
