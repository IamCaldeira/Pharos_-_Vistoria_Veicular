/// Conferência dos dados e formulário da vistoria.
library;

import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../../dominio/implemento.dart';
import '../../dominio/modelos.dart';
import '../../dominio/regras.dart';
import '../componentes.dart';
import '../escolha.dart';
import '../posse.dart';
import '../tema.dart';
import 'implemento.dart';
import 'itens.dart';
import 'vistoria.dart';

const _camposEditaveis = [
  ('patrimonio', 'Nº de patrimônio'),
  ('placa', 'Placa'),
  ('tipo', 'Tipo'),
  ('marca_modelo', 'Marca / Modelo'),
  ('carroceria', 'Carroceria'),
  ('ano', 'Ano'),
  ('chassi', 'Chassi / Nº de série'),
  ('motor', 'Nº do motor'),
  ('renavam', 'Renavam'),
  ('secretaria', 'Secretaria'),
  ('responsavel', 'Responsável / Motorista'),
];

const _plotagem = ['Não', 'Sim (Prefeitura)', 'Sim (Convênio)'];

class PassoDados extends StatefulWidget {
  const PassoDados({
    super.key,
    required this.estado,
    required this.idLocal,
    required this.veiculo,
    required this.vistoria,
    required this.aoSalvar,
    required this.aoRevisar,
    required this.aoRefazer,
    required this.aoDescartar,
  });

  final AppEstado estado;
  final int idLocal;
  final Veiculo? veiculo;
  final Vistoria? vistoria;
  final void Function(Vistoria) aoSalvar, aoRefazer;
  final VoidCallback aoRevisar, aoDescartar;

  @override
  State<PassoDados> createState() => _PassoDadosState();
}

class _PassoDadosState extends State<PassoDados> {
  final _dados = <String, String>{};
  final _cadastro = <String, String>{};
  final _itens = <String, bool>{}; // só o que foi respondido
  final _roteiro = <String, Object?>{}; // implemento agrícola
  bool _naoSeAplica = false;
  String? _erro;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    final v = widget.vistoria;
    final base = v?.cadastro ?? widget.veiculo?.cadastro ?? const {};
    _cadastro.addAll(base);
    _dados.addAll({for (final c in camposVistoria) c: v?.dados[c] ?? ''});
    if ((_dados['local_visto'] ?? '').isEmpty) {
      _dados['local_visto'] = base['local_cadastro'] ?? '';
    }
    _roteiro.addAll(_copiaDoRoteiro(v));
    final anteriores = v?.itens;
    if (anteriores != null) {
      _naoSeAplica = anteriores['na'] == true;
      if (!_naoSeAplica) {
        _itens.addAll({
          for (final e in anteriores.entries)
            if (e.key != 'na') e.key: e.value,
        });
      }
    }
  }

  /// O da vistoria aberta; senão, o que não muda da anterior (tipo e quantidades).
  Map<String, Object?> _copiaDoRoteiro(Vistoria? v) {
    final atual = v?.roteiro;
    final antigo = widget.veiculo?.dados['roteiro_obj'] as Map?;
    final origem = atual ?? antigo;
    if (origem == null) return {};
    return {
      for (final c in const ['tipo', 'acoplamento', 'acionamento'])
        c: origem[c],
      if (atual != null) 'conservacao': atual['conservacao'],
      if (atual != null)
        'itens': {...?(atual['itens'] as Map?)?.cast<String, Object?>()},
      'contagens': <String, Object?>{
        for (final e in ((origem['contagens'] as Map?) ?? const {}).entries)
          '${e.key}': <String, Object?>{
            'total': '${e.value['total'] ?? ''}',
            if (atual != null) 'faltando': '${e.value['faltando'] ?? ''}',
          },
      },
    };
  }

  /// Se o formulário é o de implemento.
  bool get _implemento {
    final imp = widget.estado.config!.implemento;
    final v = widget.vistoria;
    // refazendo só parte, o roteiro é o que a vistoria já tinha
    if (v != null && v.complemento.isNotEmpty) return v.roteiro != null;
    return imp != null && (_cadastro['tipo'] ?? '').trim() == imp.tipoCadastro;
  }

  Future<void> _salvar() async {
    final implemento = _implemento;
    if (implemento) {
      for (final c in const [
        'categoria',
        'plotado',
        'placa_legivel',
        'parabrisa_quebrado',
        'farois_funcionando',
        'farois_problema',
        'odometro',
      ]) {
        _dados[c] = '';
      }
    }
    if ((_dados['situacao'] ?? '').isEmpty) {
      setState(() => _erro = 'Escolha a situação aparente.');
      return;
    }
    if (_dados['farois_funcionando'] == 'Não' &&
        (_dados['farois_problema'] ?? '').trim().isEmpty) {
      setState(() => _erro = 'Descreva o problema dos faróis/lanternas.');
      return;
    }
    final tipo = faltaNoTipo(_dados);
    if (tipo != null) {
      setState(() => _erro = tipo);
      return;
    }
    final leitura = _dados['odometro'] ?? '';
    final numero = normalizarHodometro(leitura);
    // o valor antigo, não numérico, não trava quem não mexeu nele
    if (!implemento &&
        numero == null &&
        leitura != widget.vistoria?.dados['odometro']) {
      setState(() => _erro = 'Hodômetro/horímetro: digite apenas números.');
      return;
    }
    if (numero != null) _dados['odometro'] = numero;
    final cfg = widget.estado.config!;
    final localizado = _dados['situacao'] != 'Não localizado';
    if (localizado && implemento) {
      final falta = faltaNoRoteiro(cfg.implemento!, _roteiro);
      if (falta != null) {
        setState(() => _erro = falta);
        return;
      }
    }
    if (localizado &&
        !implemento &&
        !_naoSeAplica &&
        cfg.itens.any((i) => !_itens.containsKey(i.id))) {
      setState(
        () => _erro =
            'Responda os itens de segurança: Possui, Não possui ou Não se aplica.',
      );
      return;
    }
    if (_dados['pendencia_grave'] == 'Sim' &&
        (_dados['pendencia_grave_motivo'] ?? '').trim().isEmpty) {
      setState(() => _erro = 'Descreva a pendência grave.');
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    final estado = widget.estado;
    try {
      final atual =
          widget.vistoria ??
          await estado.repo.iniciarOuAbrir(widget.idLocal, estado.usuario!);
      final gps = estado.aparelho.posicao;
      final v = await estado.repo.salvarFormulario(
        atual.uuid,
        dados: Map.of(_dados),
        // sem localizar o veículo não há o que responder
        itens: !localizado
            ? null
            : {
                for (final i in cfg.itens)
                  i.id: !implemento && !_naoSeAplica && _itens[i.id] == true,
                'na': implemento || _naoSeAplica,
              },
        roteiro: implemento ? _roteiro : null,
        cadastro: {
          for (final (c, _) in _camposEditaveis) c: (_cadastro[c] ?? '').trim(),
          for (final c in const [
            'posse',
            'cedente',
            'cessionario',
            'manutencao_cessionario',
          ])
            c: (_cadastro[c] ?? '').trim(),
        },
        lat: gps?.lat,
        lon: gps?.lon,
        acc: gps?.acc,
      );
      widget.aoSalvar(v);
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _refazer() async {
    if (!await confirmar(
      context,
      'Refazer a vistoria deste veículo? As fotos atuais deste celular serão apagadas.',
      'Refazer',
    )) {
      return;
    }
    final estado = widget.estado;
    try {
      final v = widget.vistoria;
      widget.aoRefazer(
        v == null
            ? await estado.repo.iniciarOuAbrir(widget.idLocal, estado.usuario!)
            : await estado.repo.refazerTudo(v.uuid),
      );
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    }
  }

  Future<void> _complementar() async {
    final estado = widget.estado;
    try {
      final v = await estado.repo.iniciarOuAbrir(
        widget.idLocal,
        estado.usuario!,
        complemento: true,
      );
      final gps = estado.aparelho.posicao;
      widget.aoSalvar(
        await estado.repo.salvarFormulario(
          v.uuid,
          lat: gps?.lat,
          lon: gps?.lon,
          acc: gps?.acc,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    }
  }

  String _titulos(Iterable<String> ids) {
    final cfg = widget.estado.config!;
    final doImplemento =
        widget.vistoria?.roteiro != null ||
        widget.veiculo?.dados['roteiro_obj'] != null;
    return [
      for (final e in doImplemento ? cfg.etapasImplemento : cfg.etapas)
        if (ids.contains(e.id)) e.titulo,
    ].join('; ');
  }

  Future<void> _descartar() async {
    final v = widget.vistoria!;
    final aviso = v.tentada
        ? ' O computador pode já ter recebido esta vistoria; lá ela não é apagada.'
        : '';
    if (!await confirmar(
      context,
      'Descartar esta vistoria? Os dados e as fotos dela serão apagados deste celular.$aviso',
      'Descartar',
    )) {
      return;
    }
    try {
      await widget.estado.repo.descartar(v.uuid);
      await widget.estado.atualizar();
      widget.aoDescartar();
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    }
  }

  Widget _escolha(String campo, String rotulo, List<String> opcoes) => Escolha(
    campo: campo,
    rotulo: rotulo,
    opcoes: opcoes,
    valor: _dados[campo] ?? '',
    aoMudar: (v) => setState(() => _dados[campo] = v),
  );

  Widget _texto(
    Map<String, String> destino,
    String campo,
    String rotulo, {
    String? dica,
    String? aviso, // fica visível embaixo do campo
    int linhas = 1,
    TextInputType? teclado,
    VoidCallback? aoMudar,
  }) => Padding(
    key: ValueKey(campo),
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      initialValue: destino[campo] ?? '',
      maxLines: linhas,
      keyboardType: teclado,
      decoration: InputDecoration(
        labelText: rotulo,
        hintText: dica,
        helperText: aviso,
        helperMaxLines: 2,
      ),
      onChanged: (v) {
        destino[campo] = v;
        aoMudar?.call();
      },
    ),
  );

  /// Máquinas e implementos: sem placa colada, dá para registrar a substituta.
  List<Widget> _placaPatrimonial() => [
    _escolha('placa_patrimonial', 'Existe placa patrimonial colada?', const [
      'Sim',
      'Não',
    ]),
    if (_dados['placa_patrimonial'] == 'Não')
      _texto(
        _dados,
        'placa_patrimonial_nova',
        'Nova placa patrimonial (substituição, opcional)',
        aviso: 'A placa deste item precisa ser trocada no sistema patrimonial.',
      ),
  ];

  /// Compara com a última vistoria que veio do computador.
  String? get _avisoHodometro {
    final anterior = widget.veiculo;
    if (anterior == null || anterior.status != 'concluido') return null;
    return avisoHodometro(
      anterior: anterior.campo('odometro'),
      anteriorEm: anterior.campo('fim'),
      atual: _dados['odometro'] ?? '',
      categoria: _dados['categoria'] ?? '',
      agora: DateTime.now(),
    );
  }

  Widget _linha(String rotulo, String? valor) => (valor ?? '').isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 130,
                child: Text(
                  rotulo,
                  style: const TextStyle(color: corTextoSuave),
                ),
              ),
              Expanded(
                child: Text(
                  valor!,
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
    final concluidaAqui = v?.estado == EstadoVistoria.concluida;
    final concluidaNoComputador =
        v == null && widget.veiculo?.status == 'concluido';
    final c =
        v?.cadastro ?? widget.veiculo?.cadastro ?? const <String, String>{};

    return Rolagem(
      children: [
        Text(
          c['marca_modelo'] ?? '',
          style: const TextStyle(color: corTextoSuave),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                _linha('Patrimônio', c['patrimonio']),
                _linha('Placa', c['placa']),
                _linha('Tipo', c['tipo']),
                _linha('Ano', c['ano']),
                _linha('Chassi', c['chassi']),
                _linha('Renavam', c['renavam']),
                _linha('Secretaria', c['secretaria']),
                _linha('Posse', c['posse']),
                _linha('Cedido por', c['cedente']),
                _linha('Cedido para', c['cessionario']),
                if (c['manutencao_cessionario'] == 'Sim')
                  _linha('Manutenções', 'Por conta do cessionário'),
                _linha('Local cadastrado', c['local_cadastro']),
                _linha('Responsável', c['responsavel']),
              ],
            ),
          ),
        ),
        if (concluidaAqui || concluidaNoComputador) ...[
          Aviso(
            concluidaAqui
                ? 'Vistoria concluída por ${v!.vistoriadorNome}. Aguardando envio ao computador.'
                : 'Este veículo já tem vistoria concluída no computador.',
            tom: Tom.ok,
          ),
          if (concluidaAqui) ...[
            OutlinedButton.icon(
              onPressed: widget.aoRevisar,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Ver revisão das fotos'),
            ),
            const SizedBox(height: 8),
          ],
          if (concluidaNoComputador &&
              widget.veiculo!.devolvidas.isNotEmpty) ...[
            Aviso(
              'Devolvida na conferência: ${widget.veiculo!.campo('conferencia_motivo')}\n'
              'Refazer: ${_titulos(widget.veiculo!.devolvidas)}',
            ),
            FilledButton.icon(
              onPressed: _complementar,
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Refazer o que foi pedido'),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            onPressed: _refazer,
            icon: const Icon(Icons.restart_alt),
            label: const Text('Refazer vistoria inteira'),
          ),
          if (_erro != null) Aviso(_erro!, tom: Tom.erro),
        ] else ...[
          if (v != null && v.complemento.isNotEmpty)
            Aviso('Refazendo só: ${_titulos(v.complemento)}'),
          if (v != null && v.fotos.isNotEmpty)
            Aviso('Vistoria em andamento (${v.fotos.length} foto(s)).'),
          const SizedBox(height: 12),
          Escolha(
            campo: 'tipo_vistoria',
            rotulo: 'Tipo de vistoria',
            opcoes: [for (final (_, titulo) in tiposVistoria) titulo],
            valor: nomeTipoVistoria(_dados['tipo_vistoria'] ?? ''),
            aoMudar: (titulo) => setState(
              () => _dados['tipo_vistoria'] = tiposVistoria
                  .firstWhere(
                    (t) => t.$2 == titulo,
                    orElse: () => tiposVistoria.first,
                  )
                  .$1,
            ),
          ),
          if (const {'entrega', 'devolucao'}.contains(_dados['tipo_vistoria']))
            _texto(
              _dados,
              'motorista_matricula',
              'Matrícula do motorista *',
              dica: 'o nome vai no campo do motorista, abaixo',
            ),
          if (_dados['tipo_vistoria'] == 'cessao')
            _texto(
              _dados,
              'tipo_detalhe',
              'A quem o veículo está sendo cedido *',
            ),
          if (_dados['tipo_vistoria'] == 'sinistro')
            _texto(
              _dados,
              'tipo_detalhe',
              'O que aconteceu no sinistro *',
              linhas: 2,
            ),
          _escolha('situacao', 'Situação aparente *', cfg.situacoes),
          if (_implemento) ...[
            ..._placaPatrimonial(),
            FormularioImplemento(
              implemento: cfg.implemento!,
              respostas: _roteiro,
              aoMudar: () => setState(() {}),
            ),
          ] else ...[
            _escolha('categoria', 'Categoria', const ['Veículo', 'Máquina']),
            if (_dados['categoria'] == 'Máquina') ..._placaPatrimonial(),
            _escolha('plotado', 'Veículo plotado (adesivado)?', [
              ..._plotagem,
              // resposta antiga ("Sim") continua na lista para não ser apagada ao salvar
              if ((_dados['plotado'] ?? '').isNotEmpty &&
                  !_plotagem.contains(_dados['plotado']))
                _dados['plotado']!,
            ]),
            _escolha('placa_legivel', 'Placa legível?', const ['Sim', 'Não']),
            _escolha('parabrisa_quebrado', 'Para-brisa quebrado?', const [
              'Sim',
              'Não',
            ]),
            _escolha(
              'farois_funcionando',
              'Faróis e lanternas funcionando?',
              const ['Sim', 'Não'],
            ),
            if (_dados['farois_funcionando'] == 'Não')
              _texto(
                _dados,
                'farois_problema',
                'Qual o problema nos faróis/lanternas? *',
                dica: 'ex.: lanterna traseira esquerda queimada',
              ),
            _texto(
              _dados,
              'odometro',
              'Hodômetro / Horímetro',
              dica: 'só números',
              teclado: const TextInputType.numberWithOptions(decimal: true),
              aoMudar: () => setState(() {}),
            ),
            if (_avisoHodometro != null) Aviso(_avisoHodometro!),
          ],
          _texto(_dados, 'local_visto', 'Local onde está agora'),
          _texto(
            _dados,
            'uso_local',
            _implemento ? 'Onde é utilizado' : 'Onde o veículo é utilizado',
            dica: _implemento
                ? 'ex.: associação de produtores'
                : 'ex.: transporte de pacientes',
          ),
          _texto(
            _dados,
            'motorista',
            _implemento ? 'Quem está usando' : 'Nome do motorista / operador',
          ),
          if (!_implemento)
            ItensSeguranca(
              itens: cfg.itens,
              respostas: _itens,
              naoSeAplica: _naoSeAplica,
              aoResponder: (item, possui) =>
                  setState(() => _itens[item] = possui),
              aoMarcarNaoSeAplica: (marcado) => setState(() {
                _naoSeAplica = marcado;
                _itens.clear();
              }),
            ),
          const SizedBox(height: 12),
          _texto(_dados, 'obs', 'Observações', linhas: 2),
          Card(
            color: _dados['pendencia_grave'] == 'Sim'
                ? const Color(0xFFFEE2E2)
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                children: [
                  SwitchListTile(
                    key: const Key('pendencia_grave'),
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: const Color(0xFFB91C1C),
                    title: const Text(
                      'Pendência grave',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: const Text('o veículo não pode rodar'),
                    value: _dados['pendencia_grave'] == 'Sim',
                    onChanged: (m) => setState(
                      () => _dados['pendencia_grave'] = m ? 'Sim' : '',
                    ),
                  ),
                  if (_dados['pendencia_grave'] == 'Sim')
                    _texto(
                      _dados,
                      'pendencia_grave_motivo',
                      'Qual a pendência grave? *',
                      dica: 'ex.: sem freio',
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            maintainState: true,
            title: const Text('Corrigir dados do cadastro'),
            // o rótulo do primeiro campo fica acima da borda: sem esta folga ele é cortado
            childrenPadding: const EdgeInsets.only(top: 10),
            children: [
              for (final (campo, rotulo) in _camposEditaveis)
                _texto(
                  _cadastro,
                  campo,
                  rotulo,
                  // o tipo decide quais perguntas aparecem
                  aoMudar: campo == 'tipo' ? () => setState(() {}) : null,
                ),
              CamposPosse(dados: _cadastro, aoMudar: () => setState(() {})),
            ],
          ),
          if (_erro != null) Aviso(_erro!, tom: Tom.erro),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _ocupado ? null : _salvar,
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(
              v == null ? 'Iniciar fotos' : 'Salvar e continuar fotos',
            ),
          ),
        ],
        if (v != null) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _descartar,
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFB91C1C),
            ),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Descartar vistoria'),
          ),
        ],
      ],
    );
  }
}
