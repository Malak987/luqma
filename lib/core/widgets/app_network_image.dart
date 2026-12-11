import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../cache/public_image_cache.dart';

ImageProvider<Object> appMemoryArtwork(
    Uint8List bytes, double width, double devicePixelRatio) {
  final decodeWidth = width.isFinite && width > 0
      ? (width * devicePixelRatio).round().clamp(1, 1024).toInt()
      : 1024;
  return ResizeImage.resizeIfNeeded(decodeWidth, null, MemoryImage(bytes));
}

class AppNetworkImage extends StatefulWidget {
  const AppNetworkImage({
    required this.url,
    required this.placeholder,
    this.fit = BoxFit.cover,
    this.freshness = const Duration(days: 7),
    this.allowRelative = false,
    super.key,
  });

  final String? url;
  final Widget placeholder;
  final BoxFit fit;
  final Duration freshness;
  final bool allowRelative;

  @override
  State<AppNetworkImage> createState() => _AppNetworkImageState();
}

class _AppNetworkImageState extends State<AppNetworkImage> {
  Uri? _uri;
  Stream<Uint8List>? _bytes;

  @override
  void initState() {
    super.initState();
    _updateImage();
  }

  @override
  void didUpdateWidget(AppNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.url != oldWidget.url ||
        widget.allowRelative != oldWidget.allowRelative ||
        widget.freshness != oldWidget.freshness) {
      _updateImage();
    }
  }

  void _updateImage() {
    final uri = publicImageUri(widget.url, allowRelative: widget.allowRelative);
    _uri = uri;
    _bytes = uri == null || kIsWeb
        ? null
        : publicImages.watch(uri, widget.freshness);
  }

  Widget _fallback() => KeyedSubtree(
        key: const ValueKey<String>('app_network_image_error'),
        child: widget.placeholder,
      );

  @override
  Widget build(BuildContext context) {
    final uri = _uri;
    if (uri == null) return widget.placeholder;
    if (kIsWeb) {
      return Image.network(
        uri.toString(),
        fit: widget.fit,
        excludeFromSemantics: true,
        frameBuilder: (_, child, frame, synchronous) =>
            synchronous || frame != null ? child : widget.placeholder,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }
    return StreamBuilder<Uint8List>(
      key: ValueKey(uri),
      stream: _bytes,
      initialData: publicImages.preparedBytes(uri),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) {
          return snapshot.connectionState == ConnectionState.done
              ? _fallback()
              : widget.placeholder;
        }
        return LayoutBuilder(builder: (context, constraints) {
          return Image(
            image: appMemoryArtwork(bytes, constraints.maxWidth,
                MediaQuery.devicePixelRatioOf(context)),
            fit: widget.fit,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, __, ___) {
              publicImages.invalidate(uri);
              return _fallback();
            },
          );
        });
      },
    );
  }
}
