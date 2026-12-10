/// Câmera dentro do app, com o contorno da etapa por cima.
library;

import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../guia.dart';

/// Resposta da tela quando a foto deve ser feita pela câmera do celular.
const cameraDoCelular = 'celular';

/// Fecha devolvendo um [File], [cameraDoCelular] ou null (desistiu).
class TelaCamera extends StatefulWidget {
  const TelaCamera(
    this.etapa, {
    super.key,
    required this.titulo,
    this.implemento = false,
  });
  final String etapa, titulo;
  final bool implemento;

  @override
  State<TelaCamera> createState() => _TelaCameraState();
}

class _TelaCameraState extends State<TelaCamera> with WidgetsBindingObserver {
  CameraController? _camera;
  FlashMode _flash = FlashMode.auto;
  bool _tirando = false;
  bool _saiu = false;
  bool _abrindo = false;

  // aparelho sem acelerômetro: o nível só não aparece
  late final Stream<(double, double, double)> _gravidade =
      accelerometerEventStream(
        samplingPeriod: SensorInterval.uiInterval,
      ).map((e) => (e.x, e.y, e.z)).handleError((_) {}).asBroadcastStream();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _abrir();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  // o Android tira a câmera de quem sai da frente
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.inactive) {
      final antiga = _camera;
      if (antiga == null) return;
      setState(() => _camera = null);
      antiga.dispose();
    } else if (estado == AppLifecycleState.resumed && _camera == null) {
      _abrir();
    }
  }

  void _fechar([Object? resposta]) {
    if (_saiu || !mounted) return;
    _saiu = true;
    Navigator.of(context).pop(resposta);
  }

  Future<void> _abrir() async {
    // o pedido de permissão pausa e retoma o app no meio da abertura
    if (_abrindo) return;
    _abrindo = true;
    CameraController? nova;
    try {
      final cameras = await availableCameras();
      final traseira = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      // resolução máxima, como a câmera do celular
      nova = CameraController(
        traseira,
        ResolutionPreset.max,
        enableAudio: false,
      );
      await nova.initialize();
      if (!mounted || _saiu) return nova.dispose();
      setState(() => _camera = nova);
    } catch (_) {
      await nova?.dispose();
      _fechar(cameraDoCelular);
    } finally {
      _abrindo = false;
    }
  }

  Future<void> _tirar() async {
    final camera = _camera;
    if (camera == null || _tirando) return;
    setState(() => _tirando = true);
    try {
      _fechar(File((await camera.takePicture()).path));
    } catch (_) {
      _fechar(cameraDoCelular);
    }
  }

  Future<void> _trocarFlash() async {
    final proximo = switch (_flash) {
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      _ => FlashMode.auto,
    };
    try {
      await _camera?.setFlashMode(proximo);
      if (mounted) setState(() => _flash = proximo);
    } catch (_) {
      // aparelho sem flash
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    // deitado, o botão vai para o lado e não cobre o contorno
    final deitado = MediaQuery.orientationOf(context) == Orientation.landscape;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            if (camera != null)
              Center(
                child: CameraPreview(
                  camera,
                  child: GuiaEtapa(widget.etapa, gravidade: _gravidade),
                ),
              )
            else
              const Center(child: CircularProgressIndicator()),
            Positioned(
              left: 8,
              right: 8,
              top: 8,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Fechar',
                    onPressed: _fechar,
                    icon: const Icon(Icons.close),
                  ),
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      padding: const EdgeInsets.all(8),
                      color: const Color(0x99000000),
                      child: Text(
                        '${widget.titulo}${deitado ? ' · ' : '\n'}'
                        '${instrucaoDe(widget.etapa, implemento: widget.implemento)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Flash',
                    onPressed: _trocarFlash,
                    icon: Icon(switch (_flash) {
                      FlashMode.always => Icons.flash_on,
                      FlashMode.off => Icons.flash_off,
                      _ => Icons.flash_auto,
                    }),
                  ),
                ],
              ),
            ),
            Positioned(
              left: deitado ? null : 0,
              right: deitado ? 12 : 0,
              top: deitado ? 0 : null,
              bottom: deitado ? 0 : 12,
              child: Column(
                mainAxisSize: deitado ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FloatingActionButton.large(
                    tooltip: 'Fotografar',
                    onPressed: camera == null || _tirando ? null : _tirar,
                    child: const Icon(Icons.photo_camera),
                  ),
                  TextButton(
                    onPressed: () => _fechar(cameraDoCelular),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: const Color(0x99000000),
                    ),
                    child: const Text('Usar a câmera do celular'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
