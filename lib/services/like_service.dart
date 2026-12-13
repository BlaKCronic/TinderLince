import 'package:cloud_firestore/cloud_firestore.dart';

class SuperLikeCooldownException implements Exception {
  final Duration remaining;

  const SuperLikeCooldownException(this.remaining);

  String get message {
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes.remainder(60);
    if (hours > 0) {
      return 'El próximo Super Like estará disponible en $hours h $minutes min.';
    }
    return 'El próximo Super Like estará disponible en ${remaining.inMinutes} min.';
  }

  @override
  String toString() => message;
}

Future<String?> sendLikeAndMaybeMatch({
  required String fromUserId,
  required String toUserId,
}) async {
  if (fromUserId.isEmpty || toUserId.isEmpty || fromUserId == toUserId) {
    throw ArgumentError('Los usuarios del like no son válidos.');
  }
  final firestore = FirebaseFirestore.instance;
  await firestore.collection('likes').doc('${fromUserId}_$toUserId').set({
    'from': fromUserId,
    'to': toUserId,
    'timestamp': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  final reverseLike = await firestore
      .collection('likes')
      .doc('${toUserId}_$fromUserId')
      .get();
  if (!reverseLike.exists) return null;

  final ids = [fromUserId, toUserId]..sort();
  final matchId = '${ids[0]}_${ids[1]}';
  await firestore.collection('matches').doc(matchId).set({
    'users': ids,
    'timestamp': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));
  return matchId;
}

Future<String?> sendSuperLikeAndMaybeMatch({
  required String fromUserId,
  required String toUserId,
}) async {
  if (fromUserId.isEmpty || toUserId.isEmpty || fromUserId == toUserId) {
    throw ArgumentError('Los usuarios del Super Like no son válidos.');
  }

  final firestore = FirebaseFirestore.instance;
  final quotaRef = firestore.collection('superlikes').doc(fromUserId);
  final likeRef = firestore.collection('likes').doc('${fromUserId}_$toUserId');
  final reverseLikeRef = firestore
      .collection('likes')
      .doc('${toUserId}_$fromUserId');
  final ids = [fromUserId, toUserId]..sort();
  final matchId = '${ids[0]}_${ids[1]}';
  final matchRef = firestore.collection('matches').doc(matchId);

  return firestore.runTransaction<String?>((transaction) async {
    final quota = await transaction.get(quotaRef);
    final existingLike = await transaction.get(likeRef);
    final reverseLike = await transaction.get(reverseLikeRef);

    if (existingLike.exists) {
      throw StateError('Ya le diste like a este perfil.');
    }

    final lastUsed = quota.data()?['timestamp'] as Timestamp?;
    if (lastUsed != null) {
      final availableAt = lastUsed.toDate().add(const Duration(hours: 24));
      final remaining = availableAt.difference(DateTime.now());
      if (!remaining.isNegative) {
        throw SuperLikeCooldownException(remaining);
      }
    }

    transaction.set(quotaRef, {
      'uid': fromUserId,
      'to': toUserId,
      'timestamp': FieldValue.serverTimestamp(),
    });
    transaction.set(likeRef, {
      'from': fromUserId,
      'to': toUserId,
      'timestamp': FieldValue.serverTimestamp(),
      'tipo': 'superlike',
    });

    if (reverseLike.exists) {
      transaction.set(matchRef, {
        'users': ids,
        'timestamp': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return matchId;
    }
    return null;
  });
}
