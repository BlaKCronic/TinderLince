import 'package:flutter_test/flutter_test.dart';
import 'package:tinder_lince/services/cloudinary_upload_service.dart';

void main() {
  group('CloudinaryUploadService.validateVideoSize', () {
    test('allows a video at the direct-upload limit', () {
      expect(
        () => CloudinaryUploadService.validateVideoSize(
          CloudinaryUploadService.maxDirectUploadBytes,
        ),
        returnsNormally,
      );
    });

    test('rejects a video above the direct-upload limit', () {
      expect(
        () => CloudinaryUploadService.validateVideoSize(
          CloudinaryUploadService.maxDirectUploadBytes + 1,
        ),
        throwsArgumentError,
      );
    });
  });
}
