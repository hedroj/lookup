import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:web/web.dart' as web;

/// HTML `<img>` that can change `src` after the first frame and receive clicks.
///
/// Flutter's `Image.network(webHtmlElementStrategy: prefer)` keeps the first
/// platform-view URL, so tapping a thumbnail never updates the hero photo.
class NetworkPhoto extends StatefulWidget {
  const NetworkPhoto({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.onTap,
    this.error,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final VoidCallback? onTap;
  final Widget? error;

  @override
  State<NetworkPhoto> createState() => _NetworkPhotoState();
}

class _NetworkPhotoState extends State<NetworkPhoto> {
  web.HTMLImageElement? _img;
  bool _failed = false;
  VoidCallback? _onTap;

  @override
  void initState() {
    super.initState();
    _onTap = widget.onTap;
  }

  @override
  void didUpdateWidget(NetworkPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    _onTap = widget.onTap;
    if (oldWidget.url != widget.url) {
      _failed = false;
    }
    _sync();
  }

  String get _objectFit {
    switch (widget.fit) {
      case BoxFit.contain:
        return 'contain';
      case BoxFit.fill:
        return 'fill';
      case BoxFit.fitWidth:
        return 'contain';
      case BoxFit.fitHeight:
        return 'contain';
      case BoxFit.none:
        return 'none';
      case BoxFit.scaleDown:
        return 'scale-down';
      case BoxFit.cover:
        return 'cover';
    }
  }

  void _sync() {
    final img = _img;
    if (img == null) return;
    img.src = widget.url;
    img.draggable = false;
    img.style
      ..setProperty('width', '100%')
      ..setProperty('height', '100%')
      ..setProperty('object-fit', _objectFit)
      ..setProperty('border', 'none')
      ..setProperty('margin', '0')
      ..setProperty('padding', '0')
      ..setProperty('display', 'block')
      ..setProperty('cursor', _onTap != null ? 'pointer' : 'default')
      ..setProperty('pointer-events', _onTap != null ? 'auto' : 'none');
  }

  void _onElementCreated(Object element) {
    final img = element as web.HTMLImageElement;
    _img = img;
    img.addEventListener(
      'click',
      (web.Event _) {
        _onTap?.call();
      }.toJS,
    );
    img.addEventListener(
      'error',
      (web.Event _) {
        if (mounted) setState(() => _failed = true);
      }.toJS,
    );
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed && widget.error != null) {
      return widget.error!;
    }
    final view = HtmlElementView.fromTagName(
      key: ValueKey(widget.url),
      tagName: 'img',
      onElementCreated: _onElementCreated,
      hitTestBehavior: widget.onTap == null
          ? PlatformViewHitTestBehavior.transparent
          : PlatformViewHitTestBehavior.opaque,
    );
    if (widget.width != null || widget.height != null) {
      return SizedBox(width: widget.width, height: widget.height, child: view);
    }
    return SizedBox.expand(child: view);
  }
}
