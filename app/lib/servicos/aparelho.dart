/// O que o app pede ao aparelho: câmera, localização e espaço livre.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

class Posicao {
  const Posicao(this.lat, this.lon, this.acc);
  final double lat, lon, acc;
}

abstract class Aparelho {
  /// Foto na resolução original da câmera; null se o usuário cancelar.
  Future<File?> tirarFoto();

  /// Foto tirada quando o Android encerrou o app por falta de memória.
  Future<File?> recuperarFoto();

  /// Se há câmera dentro do app, com o contorno de cada etapa.
  bool get cameraComGuia;

  Future<void> iniciarGps();

  /// Última leitura, se tiver menos de 2 minutos.
  Posicao? get posicao;

  /// Espaço livre; null se o aparelho não souber informar.
  Future<int?> bytesLivres();
}

class AparelhoReal implements Aparelho {
  static const _canal = MethodChannel('pharos/espaco');
  final _camera = ImagePicker();
  StreamSubscription<Position>? _gps;
  Position? _ultima;

  @override
  bool get cameraComGuia => Platform.isAndroid;

  @override
  Future<File?> tirarFoto() async {
    if (!(await Permission.camera.request()).isGranted) {
      throw const FileSystemException(
        'Permita o uso da câmera nas configurações do celular.',
      );
    }
    // sem maxWidth, maxHeight ou imageQuality: a foto fica na resolução original
    final foto = await _camera.pickImage(
      source: ImageSource.camera,
      requestFullMetadata: false,
    );
    return foto == null ? null : File(foto.path);
  }

  @override
  Future<File?> recuperarFoto() async {
    if (!Platform.isAndroid) return null;
    final resposta = await _camera.retrieveLostData();
    final foto = resposta.file;
    return foto == null ? null : File(foto.path);
  }

  @override
  Future<void> iniciarGps() async {
    if (_gps != null) return;
    try {
      var permissao = await Geolocator.checkPermission();
      if (permissao == LocationPermission.denied) {
        permissao = await Geolocator.requestPermission();
      }
      if (permissao == LocationPermission.denied ||
          permissao == LocationPermission.deniedForever) {
        return;
      }
      _gps =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.best,
            ),
          ).listen(
            (p) => _ultima = p,
            onError: (_) {
              _gps?.cancel();
              _gps = null;
            },
          );
    } catch (_) {
      // sem GPS a vistoria continua normalmente
    }
  }

  @override
  Posicao? get posicao {
    final p = _ultima;
    if (p == null || DateTime.now().difference(p.timestamp).inMinutes >= 2) {
      return null;
    }
    return Posicao(p.latitude, p.longitude, p.accuracy);
  }

  @override
  Future<int?> bytesLivres() async {
    try {
      return await _canal.invokeMethod<int>('livres');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
