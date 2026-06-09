import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/local_database.dart';
import '../../../core/network/network_service.dart';

/// Saves product images locally and optionally uploads to Cloudinary via the API.
class ProductImageService {
  ProductImageService._();
  static final ProductImageService instance = ProductImageService._();

  final _db  = LocalDatabase.instance;
  final _net = NetworkService.instance;
  final _picker = ImagePicker();

  Future<String> _imagesDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir  = Directory(p.join(docs.path, 'POS_SaaS', 'product_images'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir.path;
  }

  /// Pick an image from gallery / file picker and attach it to a product.
  Future<void> pickAndAttach(String productId) async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    await attachBytes(productId, bytes, extension: p.extension(picked.path));
  }

  Future<void> attachBytes(
    String productId,
    List<int> bytes, {
    String extension = '.jpg',
  }) async {
    final dir      = await _imagesDir();
    final filename = '$productId$extension';
    final file     = File(p.join(dir, filename));
    await file.writeAsBytes(bytes, flush: true);

    String? imageUrl;
    if (await _net.isOnline()) {
      imageUrl = await _uploadToCloud(productId, file);
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.update('products', {
      'image_local_path': file.path,
      if (imageUrl != null) 'image_url': imageUrl,
      'updated_at': now,
      'sync_status': 'pending',
    }, where: 'id = ?', whereArgs: [productId]);
  }

  Future<String?> _uploadToCloud(String productId, File file) async {
    try {
      final form = FormData.fromMap({
        'productId': productId,
        'file': await MultipartFile.fromFile(file.path, filename: '$productId.jpg'),
      });
      final response = await _net.dio.post('/app/upload/product-image', data: form);
      final url = response.data['data']['imageUrl'] as String?;
      return url;
    } catch (e) {
      debugPrint('[ProductImage] Cloud upload failed (local copy kept): $e');
      return null;
    }
  }

  Future<void> downloadCloudImage(String productId, String imageUrl) async {
    try {
      final response = await _net.dio.get<List<int>>(
        imageUrl,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null) return;

      final dir  = await _imagesDir();
      final file = File(p.join(dir, '$productId.jpg'));
      await file.writeAsBytes(bytes, flush: true);

      await _db.update('products', {
        'image_local_path': file.path,
        'image_url':        imageUrl,
      }, where: 'id = ?', whereArgs: [productId]);
    } catch (e) {
      debugPrint('[ProductImage] Download failed for $productId: $e');
    }
  }
}
