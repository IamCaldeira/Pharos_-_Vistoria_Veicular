import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../../dados/repositorio.dart';
import '../componentes.dart';
import '../menu.dart';
import '../tema.dart';
import 'ajustes.dart';
import 'envio.dart';
import 'novo_veiculo.dart';
import 'vistoria.dart';

const _filtros = [
  ('pendente', 'Pendentes'),
  ('em_andamento', 'Em and.'),
  ('concluido', 'Feitos'),
  ('todos', 'Todos'),
];

class TelaLista extends StatefulWidget {
  const TelaLista(this.estado, {super.key});
  final AppEstado estado;

  @override
  State<TelaLista> createState() => _TelaListaState();
}

class _TelaListaState extends State<TelaLista> {
  String _filtro = 'pendente', _busca = '';
  List<ItemLista>? _itens;
  int _pedido = 0;
  bool _poucoEspaco = false;

  AppEstado get estado => widget.estado;

  @override
  void initState() {
    super.initState();
    estado.addListener(_carregar);
    _carregar();
    estado.atualizar(); // contagem de envios em dia ao abrir
    _verEspaco();
  }

  @override
  void dispose() {
    estado.removeListener(_carregar);
    super.dispose();
  }

  Future<void> _verEspaco() async {
    final livres = await estado.aparelho.bytesLivres();
    if (mounted) {
      setState(() => _poucoEspaco = livres != null && livres < espacoDeAviso);
    }
  }

  Future<void> _carregar() async {
    final pedido = ++_pedido;
    final itens = await estado.repo.listar(filtro: _filtro, busca: _busca);
    if (mounted && pedido == _pedido) setState(() => _itens = itens);
  }

  Future<void> _abrir(Widget tela) async {
    await Navigator.of(context).push(rota(context, tela));
    if (!mounted) return;
    await _verEspaco();
    await estado.atualizar();
  }

  void _abrirVeiculo(ItemLista item) =>
      _abrir(TelaVistoria(estado, item.idLocal));
  void _abrirNovo() => _abrir(TelaNovo(estado));
  Future<void> _sair() async {
    final n = estado.pendentes;
    final pergunta = n == 0
        ? 'Sair?'
        : 'Há $n vistoria(s) para enviar. Elas continuam salvas no celular. Sair?';
    if (await confirmar(context, pergunta, 'Sair')) await estado.sair();
  }

  void _abrirEnvio() => _abrir(TelaEnvio(estado));
  void _abrirAjustes() => _abrir(TelaAjustes(estado));

  @override
  Widget build(BuildContext context) {
    final itens = _itens;
    return Scaffold(
      drawer: MenuLateral(
        estado: estado,
        aoAbrir: _abrir,
        aoEnviar: _abrirEnvio,
        aoAjustar: _abrirAjustes,
        aoSair: _sair,
      ),
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            tooltip: 'Abrir menu',
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Vistoria da Frota',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            Text(
              '${estado.usuario?.nome ?? ''} · Mat. ${estado.usuario?.matricula ?? ''}',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _abrirEnvio,
            icon: const Icon(Icons.cloud_upload_outlined),
            tooltip: 'Enviar',
          ),
        ],
      ),
      body: Column(
        children: [
          if (estado.pendentes > 0)
            Material(
              color: corDestaque,
              child: InkWell(
                onTap: _abrirEnvio,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.schedule_send,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          estado.pendentes == 1
                              ? '1 vistoria para enviar'
                              : '${estado.pendentes} vistorias para enviar',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),
          if (estado.avisoFoto != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Aviso(estado.avisoFoto!, tom: Tom.erro),
            ),
          if (_poucoEspaco)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Aviso(
                'Pouco espaço livre no celular. Envie as vistorias ou libere espaço.',
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Placa (finais), patrimônio, modelo...',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (t) {
                _busca = t;
                _carregar();
              },
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final (valor, rotulo) in _filtros)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(rotulo),
                      selected: _filtro == valor,
                      showCheckmark: false,
                      selectedColor: corMarcaSuave,
                      onSelected: (_) {
                        setState(() => _filtro = valor);
                        _carregar();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: itens == null
                ? const SizedBox.shrink()
                : itens.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        estado.config == null
                            ? 'Nenhum veículo salvo no celular ainda. Conecte ao computador para baixar a lista.'
                            : 'Nenhum veículo encontrado.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: corTextoSuave),
                      ),
                    ),
                  )
                : ListView.separated(
                    key: ValueKey(_filtro),
                    padding: const EdgeInsets.all(16),
                    itemCount: itens.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) =>
                        Entrada(ordem: i, child: _cartao(itens[i])),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: OutlinedButton.icon(
            onPressed: estado.config == null ? null : _abrirNovo,
            icon: const Icon(Icons.add_circle_outline),
            label: const Text('Veículo fora da lista'),
          ),
        ),
      ),
    );
  }

  Widget _cartao(ItemLista item) {
    final local = [
      item.secretaria,
      item.localCadastro,
    ].where((t) => t.isNotEmpty).join(' · ');
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _abrirVeiculo(item),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.chave,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  Selo(item.status),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                item.marcaModelo.isEmpty ? 'sem descrição' : item.marcaModelo,
              ),
              if (local.isNotEmpty)
                Text(
                  local,
                  style: const TextStyle(color: corTextoSuave, fontSize: 13),
                ),
              if (item.alertas.contains('pendencia_grave'))
                const Aviso(
                  'Pendência grave: não pode rodar',
                  tom: Tom.erro,
                  icone: Icons.block,
                ),
              if (item.vistoria?.erro != null)
                Aviso(
                  'O computador recusou: ${item.vistoria!.erro}',
                  tom: Tom.erro,
                ),
              if (item.alertas.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final a in item.alertas)
                        if (iconesAlerta[a] case (final icone, final rotulo))
                          Tooltip(
                            message: rotulo,
                            child: Icon(
                              icone,
                              size: 18,
                              color: const Color(0xFFB45309),
                            ),
                          ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
