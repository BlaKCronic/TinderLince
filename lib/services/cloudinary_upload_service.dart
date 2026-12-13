import 'dart:io';

import 'package:cloudinary_public/cloudinary_public.dart';

class CloudinaryUploadService {
  static const _cloudName = 'dl8rz3aqk';
  static const _uploadPreset = 'perfiles_preset';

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
}
