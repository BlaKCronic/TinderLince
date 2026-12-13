import 'package:cloud_firestore/cloud_firestore.dart';

class SocialActivityService {
  static void addNotification(
    WriteBatch batch, {
    required String to,
    required String from,
    required String type,
    String? publicationId,
    String? storyId,
    String? replyId,
  }) {
    if (to == from) return;

    final notification = FirebaseFirestore.instance
        .collection('notificaciones')
        .doc();
    batch.set(notification, {
      'to': to,
      'from': from,
      'tipo': type,
      'publicacionId': ?publicationId,
      'historiaId': ?storyId,
      'respuestaId': ?replyId,
      'creadoEn': FieldValue.serverTimestamp(),
      'leido': false,
    });
  }
}
