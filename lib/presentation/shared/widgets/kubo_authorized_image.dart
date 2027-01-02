import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/authenticated_media_service.dart';
import '../../../core/theme/app_colors.dart';

/// Authenticated, DPR-scaled image widget supporting:
/// - Protected backend media endpoints (`/api/v1/media/...`), fetching via
///   [AuthenticatedMediaService] (R2 presigned JSON or local image bytes)
/// - External `http(s)://` URLs rendered directly via [Image.network]
/// - Local Flutter `assets/...` paths via [Image.asset]
///
/// Always passes DPR-scaled `cacheWidth` / `cacheHeight` to prevent full-res
/// multi-megabyte bitmap decoding in lists and avatars.
class KuboAuthorizedImage extends ConsumerStatefulWidget {
  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? cacheWidth;
  final int? cacheHeight;
  final WidgetBuilder? placeholder;
  final WidgetBuilder? errorBuilder;

  const KuboAuthorizedImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.cacheHeight,
    this.placeholder,
    this.errorBuilder,
  });

  @override
  ConsumerState<KuboAuthorizedImage> createState() =>
      _KuboAuthorizedImageState();
}

class _KuboAuthorizedImageState extends ConsumerState<KuboAuthorizedImage> {
  Future<ResolvedMediaSource>? _resolveFuture;
  String? _resolvedForUrl;

  @override
  void initState() {
    super.initState();
    _maybeResolve();
  }

  @override
  void didUpdateWidget(covariant KuboAuthorizedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _maybeResolve();
    }
  }

  void _maybeResolve() {
    final url = widget.url?.trim() ?? '';
    if (url.isEmpty || url.startsWith('assets/')) {
      _resolveFuture = null;
      _resolvedForUrl = url;
      return;
    }
    final apiClient = ref.read(apiClientProvider);
    if (apiClient.isProtectedMediaUrl(url)) {
      _resolvedForUrl = url;
      _resolveFuture = ref.read(authenticatedMediaServiceProvider).resolve(url);
    } else {
      _resolveFuture = null;
      _resolvedForUrl = url;
    }
  }

  (int?, int?) _computeCacheDimensions(BuildContext context) {
    if (widget.cacheWidth != null || widget.cacheHeight != null) {
      return (widget.cacheWidth, widget.cacheHeight);
    }
    final mq = MediaQuery.maybeOf(context);
    final dpr = mq?.devicePixelRatio ?? 2.0;

    int? cw;
    int? ch;
    if (widget.width != null && widget.width!.isFinite && widget.width! > 0) {
      cw = (widget.width! * dpr).round().clamp(1, 2048);
    }
    if (widget.height != null &&
        widget.height!.isFinite &&
        widget.height! > 0) {
      ch = (widget.height! * dpr).round().clamp(1, 2048);
    }
    if (cw == null && ch == null) {
      final viewportWidth = mq?.size.width ?? 400.0;
      cw = (viewportWidth * dpr).round().clamp(1, 1440);
    }
    return (cw, ch);
  }

  Widget _buildError(BuildContext context) {
    if (widget.errorBuilder != null) {
      return widget.errorBuilder!(context);
    }
    return Container(
      width: widget.width,
      height: widget.height,
      color: AppColors.surfaceVariant,
      child: const Center(
        child: Icon(Icons.image_outlined, color: AppColors.primary),
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    if (widget.placeholder != null) {
      return widget.placeholder!(context);
    }
    return Container(
      width: widget.width,
      height: widget.height,
      color: AppColors.surfaceVariant,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rawUrl = widget.url?.trim() ?? '';
    if (rawUrl.isEmpty) {
      return _buildError(context);
    }

    final (cw, ch) = _computeCacheDimensions(context);

    if (rawUrl.startsWith('assets/')) {
      return Image.asset(
        rawUrl,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        cacheWidth: cw,
        cacheHeight: ch,
        errorBuilder: (_, __, ___) => _buildError(context),
      );
    }

    if (_resolveFuture != null && _resolvedForUrl == rawUrl) {
      return FutureBuilder<ResolvedMediaSource>(
        future: _resolveFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return _buildPlaceholder(context);
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return _buildError(context);
          }
          final source = snapshot.data!;
          if (source.isBytes) {
            return Image.memory(
              source.bytes!,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
              cacheWidth: cw,
              cacheHeight: ch,
              errorBuilder: (_, __, ___) => _buildError(context),
            );
          }
          if (source.isNetwork) {
            return Image.network(
              source.networkUrl!,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
              cacheWidth: cw,
              cacheHeight: ch,
              errorBuilder: (_, __, ___) => _buildError(context),
            );
          }
          return _buildError(context);
        },
      );
    }

    if (rawUrl.startsWith('http://') || rawUrl.startsWith('https://')) {
      return Image.network(
        rawUrl,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        cacheWidth: cw,
        cacheHeight: ch,
        errorBuilder: (_, __, ___) => _buildError(context),
      );
    }

    return _buildError(context);
  }
}

/// Circular avatar backed by [KuboAuthorizedImage] with DPR-scaled decoding
/// and graceful fallback to initials when no image is available or loading fails.
class KuboAuthorizedAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String fallbackText;
  final double radius;
  final Color backgroundColor;
  final TextStyle? textStyle;

  const KuboAuthorizedAvatar({
    super.key,
    required this.avatarUrl,
    required this.fallbackText,
    this.radius = 20,
    this.backgroundColor = AppColors.primaryLight,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = avatarUrl?.trim() ?? '';
    final diameter = radius * 2;
    final fallback = Center(
      child: Text(
        fallbackText,
        style: textStyle ??
            const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
            ),
      ),
    );

    final hasImage = trimmed.isNotEmpty &&
        (trimmed.startsWith('http://') ||
            trimmed.startsWith('https://') ||
            trimmed.startsWith('/api/v1/media/') ||
            trimmed.startsWith('/media/') ||
            trimmed.startsWith('assets/'));

    return SizedBox(
      width: diameter,
      height: diameter,
      child: ClipOval(
        child: Container(
          color: backgroundColor,
          child: hasImage
              ? KuboAuthorizedImage(
                  url: trimmed,
                  width: diameter,
                  height: diameter,
                  fit: BoxFit.cover,
                  placeholder: (_) => fallback,
                  errorBuilder: (_) => fallback,
                )
              : fallback,
        ),
      ),
    );
  }
}
