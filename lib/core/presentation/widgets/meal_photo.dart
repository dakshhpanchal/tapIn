import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';

/// A food's picture, chosen the same way on every screen: the user's own photo
/// first, then the product's picture, then [fallback].
class MealPhoto extends StatelessWidget {
  final String? localImagePath;
  final String? imageUrl;
  final double? width;
  final double? height;
  final Widget fallback;

  const MealPhoto({
    super.key,
    this.localImagePath,
    this.imageUrl,
    this.width,
    this.height,
    required this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    final local = localImagePath;
    if (local == null) return _remote(context);
    return FutureBuilder<String>(
      initialData: UserImageStorage.knownPath(local),
      future: UserImageStorage.absolutePath(local),
      builder: (context, snapshot) => snapshot.hasData
          ? Image.file(
              File(snapshot.data!),
              cacheWidth: _pixels(context),
              width: width,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (context, _, _) => _remote(context),
            )
          : fallback,
    );
  }

  /// The width to decode a picture to: enough for where it is shown, twice
  /// over for one much wider than tall, instead of all it has.
  int? _pixels(BuildContext context) {
    final width = this.width;
    if (width == null || !width.isFinite || width > 160) return null;
    return (width * MediaQuery.devicePixelRatioOf(context) * 2).round();
  }

  Widget _remote(BuildContext context) {
    final url = imageUrl;
    if (url == null || url.isEmpty) return fallback;
    return CachedNetworkImage(
      cacheManager: locator<CacheManager>(),
      imageUrl: url,
      memCacheWidth: _pixels(context),
      width: width,
      height: height,
      fit: BoxFit.cover,
      placeholder: (_, _) => fallback,
      errorWidget: (_, _, _) => fallback,
    );
  }
}
