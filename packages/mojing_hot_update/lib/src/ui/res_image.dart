import 'package:flutter/material.dart';

import '../res_loader.dart';

/// Image from hot resources with automatic fallback to the built-in asset when
/// the hot file is missing or fails to decode.
class ResImage extends StatelessWidget {
  final String path;
  final double? width;
  final double? height;
  final BoxFit? fit;

  const ResImage(this.path, {super.key, this.width, this.height, this.fit});

  @override
  Widget build(BuildContext context) {
    final loader = ResLoader.instance;
    return ValueListenableBuilder<int>(
      valueListenable: loader.generation,
      builder: (context, _, __) => Image(
        image: loader.image(path),
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (context, error, stack) => Image(
          image: loader.builtInImage(path),
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (context, e, s) => SizedBox(width: width, height: height),
        ),
      ),
    );
  }
}
