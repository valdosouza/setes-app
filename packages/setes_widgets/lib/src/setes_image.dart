import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Encapsula [Image] (decisão 11): imagem do pacote ([SetesImage.asset]) ou
/// em bytes ([SetesImage.memory], ex.: a logomarca vinda da API).
class SetesImage extends StatelessWidget {
  const SetesImage.asset(
    String this.assetName, {
    this.height,
    this.width,
    this.fit,
    super.key,
  })  : bytes = null,
        gaplessPlayback = false;

  const SetesImage.memory(
    Uint8List this.bytes, {
    this.height,
    this.width,
    this.fit,
    this.gaplessPlayback = false,
    super.key,
  }) : assetName = null;

  final String? assetName;
  final Uint8List? bytes;
  final double? height;
  final double? width;
  final BoxFit? fit;

  /// Mantém a imagem anterior enquanto a nova carrega (sem piscar).
  final bool gaplessPlayback;

  @override
  Widget build(BuildContext context) => bytes != null
      ? Image.memory(
          bytes!,
          height: height,
          width: width,
          fit: fit,
          gaplessPlayback: gaplessPlayback,
        )
      : Image.asset(assetName!, height: height, width: width, fit: fit);
}
