import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../network/image_auth_headers.dart';
import '../utils/app_image_cache_helper.dart';

/// Network photo that keeps its proportions.
///
/// It always uses [BoxFit.cover] by default and caps the decoded size using
/// ONE side only (the longest side of the box). Never fix `memCacheWidth` and
/// `memCacheHeight` together: the photo is decoded to those exact dimensions
/// ignoring its aspect ratio (like [BoxFit.fill]) and the picture looks
/// stretched, and a later `BoxFit.cover` cannot undo it.
///
/// [placeholder] shows while the photo loads. [error] shows when it fails and
/// also when [url] is null or empty.
///
/// Personal photos of our backend need the access token: [authHeaders]
/// resolves it, and only for those URLs (see [ImageAuthHeaders]).
class AppNetworkImage extends StatefulWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.error,
    this.authHeaders,
  }) : _circular = false;

  /// Round photo of [size] x [size] (avatars). No fade, so [placeholder]
  /// (e.g. the initials) is replaced as soon as the photo is ready.
  const AppNetworkImage.circle({
    super.key,
    required this.url,
    required double size,
    this.placeholder,
    this.error,
    this.authHeaders,
  }) : width = size,
       height = size,
       fit = BoxFit.cover,
       _circular = true;

  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? error;
  final ImageAuthHeaders? authHeaders;
  final bool _circular;

  @override
  State<AppNetworkImage> createState() => _AppNetworkImageState();
}

class _AppNetworkImageState extends State<AppNetworkImage> {
  Future<Map<String, String>>? _headers;

  // Same fades CachedNetworkImage uses by default.
  static const Duration _fadeIn = Duration(milliseconds: 500);
  static const Duration _fadeOut = Duration(milliseconds: 1000);

  ImageAuthHeaders get _auth => widget.authHeaders ?? ImageAuthHeaders.shared;

  bool get _hasUrl => widget.url != null && widget.url!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _resolveHeaders();
  }

  @override
  void didUpdateWidget(AppNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.authHeaders != widget.authHeaders) {
      _resolveHeaders();
    }
  }

  /// Only protected photos wait for a token; any other URL loads right away.
  void _resolveHeaders() {
    _headers = _hasUrl && _auth.appliesTo(widget.url!)
        ? _auth.headersFor(widget.url!)
        : null;
  }

  static bool _isFinite(double? value) =>
      value != null && value.isFinite && value > 0;

  @override
  Widget build(BuildContext context) {
    final fallback = widget.error ?? const SizedBox.shrink();
    if (!_hasUrl) return _frame(fallback);

    final width = widget.width;
    final height = widget.height;
    // Fixed boxes need no LayoutBuilder (it does not support intrinsic sizes,
    // which matters inside IntrinsicHeight).
    if (_isFinite(width) && _isFinite(height)) {
      return _frame(_image(context, width!, height!, fallback));
    }
    return _frame(
      LayoutBuilder(
        builder: (context, constraints) {
          final w = _isFinite(width) ? width! : constraints.maxWidth;
          final h = _isFinite(height) ? height! : constraints.maxHeight;
          return _image(context, w, h, fallback);
        },
      ),
    );
  }

  Widget _image(
    BuildContext context,
    double logicalWidth,
    double logicalHeight,
    Widget fallback,
  ) {
    final useWidth =
        _isFinite(logicalWidth) &&
        (!_isFinite(logicalHeight) || logicalWidth >= logicalHeight);
    final side = useWidth ? logicalWidth : logicalHeight;
    final cache = AppImageCacheHelper.cacheSize(
      context,
      _isFinite(side) ? side : null,
    );

    Widget network(Map<String, String>? headers) {
      final circular = widget._circular;
      return CachedNetworkImage(
        imageUrl: widget.url!,
        // Never includes the token; keeps `?v=` so a new photo is refetched.
        cacheKey: _auth.cacheKeyFor(widget.url!),
        httpHeaders: headers,
        fit: widget.fit,
        // Only ONE side: the photo keeps its aspect ratio.
        memCacheWidth: useWidth ? cache : null,
        memCacheHeight: useWidth ? null : cache,
        fadeInDuration: circular ? Duration.zero : _fadeIn,
        fadeOutDuration: circular ? Duration.zero : _fadeOut,
        placeholder: widget.placeholder == null
            ? null
            : (_, _) => widget.placeholder!,
        errorWidget: (_, _, _) => fallback,
      );
    }

    final pending = _headers;
    if (pending == null) return network(null);
    return FutureBuilder<Map<String, String>>(
      future: pending,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return widget.placeholder ?? const SizedBox.shrink();
        }
        // Without a session the protected photo cannot load: show the error.
        final headers = snapshot.data;
        if (headers == null || headers.isEmpty) return fallback;
        return network(headers);
      },
    );
  }

  Widget _frame(Widget child) {
    var framed = child;
    if (widget.width != null || widget.height != null) {
      framed = SizedBox(
        width: widget.width,
        height: widget.height,
        child: framed,
      );
    }
    return widget._circular ? ClipOval(child: framed) : framed;
  }
}
