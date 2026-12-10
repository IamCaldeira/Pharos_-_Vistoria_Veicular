/// Uma vistoria: dados → fotos → revisão → conclusão (o mesmo fluxo da tela /m).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_estado.dart';
import '../../dominio/modelos.dart';
import '../../dominio/regras.dart';
import '../componentes.dart';
import 'assinatura.dart';
import 'foto.dart';
import 'revisao.dart';
import 'veiculo.dart';

enum Passo { dados, foto, revisao, assinatura, fim }

class TelaVistoria extends StatefulWidget {
  const TelaVistoria(
    this.estado,
    this.idLocal, {
    super.key,
    this.naRevisao = false,
  });
  final AppEstado estado;
  final int idLocal;
  final bool naRevisao;

  @override
  State<TelaVistoria> createState() => _TelaVistoriaState();
}

class _TelaVistoriaState extends State<TelaVistoria> {
  Passo _passo = Passo.dados;
  int _etapa = 0;
  Veiculo? _veiculo;
  Vistoria? _vistoria;
  bool _carregado = false;
  Timer? _relogio;
  String _gps = 'GPS buscando...';

  AppEstado get estado => widget.estado;

  @override
  void initState() {
    super.initState();
    if (widget.naRevisao) _passo = Passo.revisao;
    estado.aparelho.iniciarGps();
    _atualizarGps();
    _relogio = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _atualizarGps(),
    );
    _carregar();
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  void _atualizarGps() {
    final p = estado.aparelho.posicao;
    final texto = p == null ? 'GPS buscando...' : 'GPS ±${p.acc.round()} m';
    if (mounted && texto != _gps) setState(() => _gps = texto);
  }

  Future<void> _carregar() async {
    final vistoria = await estado.repo.aberta(widget.idLocal);
    final veiculo = widget.idLocal > 0
        ? await estado.repo.veiculo(widget.idLocal)
        : null;
    if (!mounted) return;
    setState(() {
      _vistoria = vistoria;
      _veiculo = veiculo;
      _carregado = true;
    });
  }

  void _sairDepoisDeDescartar() {
    setState(() => _vistoria = null);
    // veículo de campo deixa de existir: volta para a lista
    Navigator.of(context).maybePop();
  }

  void _atualizar(Vistoria v) {
    setState(() => _vistoria = v);
  }

  void _irPara(Passo passo, [int etapa = 0]) => setState(() {
    _passo = passo;
    _etapa = etapa;
  });

  /// Primeira etapa pendente, ou a revisão.
  void _proximaPendente() {
    final etapas = statusEtapas(estado.config!, _vistoria!);
    final i = etapas.indexWhere((e) => e.status == StatusEtapa.pendente);
    _vistoria!.situacao == 'Não localizado' || i < 0
        ? _irPara(Passo.revisao)
        : _irPara(Passo.foto, i);
  }

  void _avancar() {
    final etapas = statusEtapas(estado.config!, _vistoria!);
    final i = etapas.indexWhere(
      (e) => e.status != StatusEtapa.mantida,
      _etapa + 1,
    );
    i < 0 ? _irPara(Passo.revisao) : _irPara(Passo.foto, i);
  }

  @override
  Widget build(BuildContext context) {
    final chave = _vistoria?.chave ?? _veiculo?.chave ?? '';
    Widget corpo = const SizedBox.shrink();
    if (_carregado && estado.config != null) {
      corpo = switch (_passo) {
        Passo.dados => PassoDados(
          estado: estado,
          idLocal: widget.idLocal,
          veiculo: _veiculo,
          vistoria: _vistoria,
          aoSalvar: (v) {
            _atualizar(v);
            _proximaPendente();
          },
          aoRevisar: () => _irPara(Passo.revisao),
          aoRefazer: _atualizar,
          aoDescartar: _sairDepoisDeDescartar,
        ),
        Passo.foto => PassoFoto(
          key: ValueKey(_etapa),
          estado: estado,
          vistoria: _vistoria!,
          indice: _etapa,
          aoMudar: _atualizar,
          aoAvancar: _avancar,
          aoPausar: () => _irPara(Passo.dados),
        ),
        Passo.revisao => PassoRevisao(
          estado: estado,
          vistoria: _vistoria!,
          aoMudar: _atualizar,
          aoIr: (i) => _irPara(Passo.foto, i),
          // já concluída (revisitada): as assinaturas continuam valendo
          aoConcluir: () => _irPara(
            _vistoria!.estado == EstadoVistoria.concluida
                ? Passo.fim
                : Passo.assinatura,
          ),
        ),
        Passo.assinatura => PassoAssinatura(
          estado: estado,
          vistoria: _vistoria!,
          aoMudar: _atualizar,
          aoVoltar: () => _irPara(Passo.revisao),
          aoConcluir: () => _irPara(Passo.fim),
        ),
        Passo.fim => PassoFim(
          chave: chave,
          aoProximo: () => Navigator.of(context).maybePop(),
        ),
      };
    }
    return PopScope(
      // o botão voltar do Android sai das fotos para os dados antes de sair para a lista
      canPop: _passo == Passo.dados || _passo == Passo.fim,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) {
          _irPara(_passo == Passo.assinatura ? Passo.revisao : Passo.dados);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            chave,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(_gps, style: const TextStyle(fontSize: 13)),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Entrada(key: ValueKey('$_passo$_etapa'), child: corpo),
        ),
      ),
    );
  }
}

/// Pergunta antes de ações que apagam ou pulam.
Future<bool> confirmar(
  BuildContext context,
  String pergunta,
  String acao,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(pergunta),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(acao),
          ),
        ],
      ),
    ) ??
    false;
