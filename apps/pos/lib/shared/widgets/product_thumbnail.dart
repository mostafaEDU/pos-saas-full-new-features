import 'dart:io';

import 'package:flutter/material.dart';

import '../../shared/theme/app_theme.dart';

/// Compact product image for cards and list tiles.
class ProductThumbnail extends StatelessWidget {
  final String? imageLocalPath;
  final String? imageUrl;
  final String? name;
  final double size;

  const ProductThumbnail({
    super.key,
    this.imageLocalPath,
    this.imageUrl,
    this.name,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    final local = imageLocalPath;
    if (local != null && local.isNotEmpty && File(local).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          File(local),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _placeholder(),
        ),
      );
    }

    final remote = imageUrl;
    if (remote != null && remote.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          remote,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _placeholder(),
        ),
      );
    }

    return _placeholder();
  }

  Widget _placeholder() {
    final letter = (name != null && name!.isNotEmpty) ? name![0].toUpperCase() : '?';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.primary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.border),
      ),
      child: Center(
        child: Text(
          letter,
          style: TextStyle(
            color: AppTheme.primary,
            fontWeight: FontWeight.w700,
            fontSize: size * 0.38,
          ),
        ),
      ),
    );
  }
}
