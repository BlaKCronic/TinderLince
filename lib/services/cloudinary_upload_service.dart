import 'dart:io';

import 'package:cloudinary_public/cloudinary_public.dart';

class CloudinaryUploadService {
  static const _cloudName = 'dl8rz3aqk';
  static const _uploadPreset = 'perfiles_preset';
  static const maxDirectUploadBytes = 100 * 1000 * 1000;

  static void validateVideoSize(int sizeBytes) {
    if (sizeBytes > maxDirectUploadBytes) {
      throw ArgumentError(
        'El video supera el límite de carga directa de 100 MB.',
      );
    }
  }

  static Future<String> uploadImage(File image) async {
    final cloudinary = CloudinaryPublic(
      _cloudName,
      _uploadPreset,
      cache: false,
    );
    final response = await cloudinary.uploadFile(
      CloudinaryFile.fromFile(
        image.path,
        resourceType: CloudinaryResourceType.Image,
      ),
    );
    return response.secureUrl;
  }

  static Future<String> uploadVideo(File video) async {
    final size = await video.length();
    validateVideoSize(size);

    final cloudinary = CloudinaryPublic(
      _cloudName,
      _uploadPreset,
      cache: false,
    );
    final response = await cloudinary.uploadFile(
      CloudinaryFile.fromFile(
        video.path,
        resourceType: CloudinaryResourceType.Video,
      ),
    );
    return response.secureUrl;
  }
}
