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
    if (local == null) return _remote();
    return FutureBuilder<String>(
      future: UserImageStorage.absolutePath(local),
      builder: (context, snapshot) => snapshot.hasData
          ? Image.file(
              File(snapshot.data!),
              width: width,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _remote(),
            )
          : fallback,
    );
  }

  Widget _remote() {
    final url = imageUrl;
    if (url == null || url.isEmpty) return fallback;
    return CachedNetworkImage(
      cacheManager: locator<CacheManager>(),
      imageUrl: url,
      width: width,
      height: height,
      fit: BoxFit.cover,
      placeholder: (_, _) => fallback,
      errorWidget: (_, _, _) => fallback,
    );
  }
}
