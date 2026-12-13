import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/like_service.dart';
import 'user_profile_screen.dart';

class NotificationsButton extends StatelessWidget {
  final VoidCallback onPressed;

  const NotificationsButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return IconButton(
        tooltip: 'Notificaciones',
        onPressed: onPressed,
        icon: const Icon(Icons.notifications_none_rounded),
      );
    }

    final firestore = FirebaseFirestore.instance;
    final likes = firestore
        .collection('likes')
        .where('to', isEqualTo: userId)
        .snapshots();
    final activities = firestore
        .collection('notificaciones')
        .where('to', isEqualTo: userId)
        .snapshots();
    final user = firestore.collection('usuario').doc(userId).snapshots();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: activities,
      builder: (context, activitySnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: likes,
          builder: (context, likesSnapshot) {
            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: user,
              builder: (context, userSnapshot) {
                final lastSeen =
                    userSnapshot.data?.data()?['lastLikesSeen'] as Timestamp?;
                final unreadActivities =
                    activitySnapshot.data?.docs
                        .where((doc) => doc.data()['leido'] != true)
                        .length ??
                    0;
                final unreadLikes =
                    likesSnapshot.data?.docs.where((doc) {
                      final timestamp = doc.data()['timestamp'] as Timestamp?;
                      return timestamp != null &&
                          (lastSeen == null ||
                              timestamp.compareTo(lastSeen) > 0);
                    }).length ??
                    0;
                final count = unreadActivities + unreadLikes;

                return IconButton(
                  tooltip: 'Notificaciones',
                  onPressed: onPressed,
                  icon: Badge(
                    isLabelVisible: count > 0,
                    label: Text(count > 99 ? '99+' : '$count'),
                    child: const Icon(Icons.notifications_none_rounded),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markAsRead());
  }

  Future<void> _markAsRead() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    try {
      final firestore = FirebaseFirestore.instance;
      final unread = await firestore
          .collection('notificaciones')
          .where('to', isEqualTo: userId)
          .limit(400)
          .get();
      final unreadDocs = unread.docs
          .where((notification) => notification.data()['leido'] != true)
          .toList();
      if (unreadDocs.isNotEmpty) {
        final batch = firestore.batch();
        for (final notification in unreadDocs) {
          batch.update(notification.reference, {'leido': true});
        }
        await batch.commit();
      }
      await firestore.collection('usuario').doc(userId).set({
        'lastLikesSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudieron actualizar avisos: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = FirebaseAuth.instance.currentUser?.uid ?? '';
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Notificaciones'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Me gusta'),
              Tab(text: 'Actividad'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _ProfileLikesTab(userId: userId),
            _ActivityTab(userId: userId),
          ],
        ),
      ),
    );
  }
}

class _ProfileLikesTab extends StatelessWidget {
  final String userId;

  const _ProfileLikesTab({required this.userId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('likes')
          .where('to', isEqualTo: userId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _NotificationEmpty(
            icon: Icons.cloud_off_outlined,
            message: 'No se pudieron cargar los likes.',
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = [...snapshot.data!.docs]
          ..sort((a, b) {
            final first = a.data()['timestamp'] as Timestamp?;
            final second = b.data()['timestamp'] as Timestamp?;
            if (first == null || second == null) return 0;
            return second.compareTo(first);
          });
        if (docs.isEmpty) {
          return const _NotificationEmpty(
            icon: Icons.favorite_border_rounded,
            message: 'Cuando alguien le dé like a tu perfil, aparecerá aquí.',
          );
        }
        return ListView.separated(
          itemCount: docs.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            return _ProfileLikeTile(
              userId: userId,
              actorId: data['from'] as String? ?? '',
              timestamp: data['timestamp'] as Timestamp?,
              isSuperLike: data['tipo'] == 'superlike',
            );
          },
        );
      },
    );
  }
}

class _ProfileLikeTile extends StatefulWidget {
  final String userId;
  final String actorId;
  final Timestamp? timestamp;
  final bool isSuperLike;

  const _ProfileLikeTile({
    required this.userId,
    required this.actorId,
    required this.timestamp,
    required this.isSuperLike,
  });

  @override
  State<_ProfileLikeTile> createState() => _ProfileLikeTileState();
}

class _ProfileLikeTileState extends State<_ProfileLikeTile> {
  bool _sending = false;

  Future<void> _likeBack() async {
    if (_sending || widget.userId.isEmpty || widget.actorId.isEmpty) return;
    setState(() => _sending = true);
    try {
      final matchId = await sendLikeAndMaybeMatch(
        fromUserId: widget.userId,
        toUserId: widget.actorId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              matchId == null ? 'Like enviado.' : '¡Tienen un nuevo match!',
            ),
          ),
        );
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo enviar el like: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final outgoingLike = FirebaseFirestore.instance
        .collection('likes')
        .doc('${widget.userId}_${widget.actorId}')
        .snapshots();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: outgoingLike,
      builder: (context, outgoingSnapshot) {
        final alreadyLiked = outgoingSnapshot.data?.exists ?? false;
        return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          future: FirebaseFirestore.instance
              .collection('usuario')
              .doc(widget.actorId)
              .get(),
          builder: (context, userSnapshot) {
            final data = userSnapshot.data?.data();
            final username = data?['username'] as String?;
            final name = [
              data?['nombre'] as String? ?? '',
              data?['apellido'] as String? ?? '',
            ].where((part) => part.isNotEmpty).join(' ');
            final photo = data?['foto_perfil'] as String?;
            return ListTile(
              leading: CircleAvatar(
                backgroundImage: photo != null && photo.isNotEmpty
                    ? NetworkImage(photo)
                    : null,
                child: photo == null || photo.isEmpty
                    ? Icon(
                        widget.isSuperLike
                            ? Icons.star_rounded
                            : Icons.favorite_rounded,
                        color: widget.isSuperLike
                            ? Colors.lightBlueAccent
                            : Theme.of(context).colorScheme.primary,
                      )
                    : null,
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      name.isEmpty
                          ? 'Le dio like a tu perfil'
                          : '@${username ?? name}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (widget.isSuperLike)
                    const Icon(
                      Icons.star_rounded,
                      color: Colors.lightBlueAccent,
                      size: 20,
                    ),
                ],
              ),
              subtitle: Text(
                '${widget.isSuperLike ? 'Te dio un Super Like' : 'Le dio like a tu perfil'} · ${_relativeTime(widget.timestamp)}',
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => UserProfileScreen(userId: widget.actorId),
                ),
              ),
              trailing: IconButton(
                tooltip: alreadyLiked ? 'Like enviado' : 'Devolver like',
                onPressed: alreadyLiked || _sending ? null : _likeBack,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        alreadyLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ActivityTab extends StatelessWidget {
  final String userId;

  const _ActivityTab({required this.userId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('notificaciones')
          .where('to', isEqualTo: userId)
          .orderBy('creadoEn', descending: true)
          .limit(200)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _NotificationEmpty(
            icon: Icons.cloud_off_outlined,
            message: 'No se pudo cargar tu actividad.',
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = [...snapshot.data!.docs]
          ..sort((a, b) {
            final first = a.data()['creadoEn'] as Timestamp?;
            final second = b.data()['creadoEn'] as Timestamp?;
            if (first == null || second == null) return 0;
            return second.compareTo(first);
          });
        if (docs.isEmpty) {
          return const _NotificationEmpty(
            icon: Icons.notifications_none_rounded,
            message: 'Tus respuestas, etiquetas y reacciones aparecerán aquí.',
          );
        }
        return ListView.separated(
          itemCount: docs.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final type = data['tipo'] as String? ?? '';
            final title = switch (type) {
              'like_publicacion' => 'Le dio corazón a tu publicación',
              'respuesta_publicacion' => 'Respondió a tu hilo',
              'reaccion_historia' => 'Reaccionó a tu historia',
              'etiqueta_publicacion' => 'Te etiquetó en una publicación',
              _ => 'Tienes una nueva notificación',
            };
            final icon = switch (type) {
              'like_publicacion' ||
              'reaccion_historia' => Icons.favorite_rounded,
              'respuesta_publicacion' => Icons.chat_bubble_outline_rounded,
              'etiqueta_publicacion' => Icons.alternate_email_rounded,
              _ => Icons.notifications_none_rounded,
            };
            return _ActorNotificationTile(
              actorId: data['from'] as String? ?? '',
              title: title,
              subtitle: _relativeTime(data['creadoEn'] as Timestamp?),
              icon: icon,
            );
          },
        );
      },
    );
  }
}

class _ActorNotificationTile extends StatelessWidget {
  final String actorId;
  final String title;
  final String subtitle;
  final IconData icon;

  const _ActorNotificationTile({
    required this.actorId,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance
          .collection('usuario')
          .doc(actorId)
          .get(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        final username = data?['username'] as String?;
        final name = [
          data?['nombre'] as String? ?? '',
          data?['apellido'] as String? ?? '',
        ].where((part) => part.isNotEmpty).join(' ');
        final photo = data?['foto_perfil'] as String?;

        return ListTile(
          leading: CircleAvatar(
            backgroundImage: photo != null && photo.isNotEmpty
                ? NetworkImage(photo)
                : null,
            child: photo == null || photo.isEmpty
                ? Icon(icon, color: Theme.of(context).colorScheme.primary)
                : null,
          ),
          title: Text(
            name.isEmpty ? title : '@${username ?? name} $title',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(subtitle),
          onTap: actorId.isEmpty
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => UserProfileScreen(userId: actorId),
                  ),
                ),
        );
      },
    );
  }
}

class _NotificationEmpty extends StatelessWidget {
  final IconData icon;
  final String message;

  const _NotificationEmpty({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

String _relativeTime(Timestamp? timestamp) {
  if (timestamp == null) return 'Ahora';
  final difference = DateTime.now().difference(timestamp.toDate());
  if (difference.inMinutes < 1) return 'Ahora';
  if (difference.inHours < 1) return 'Hace ${difference.inMinutes} min';
  if (difference.inDays < 1) return 'Hace ${difference.inHours} h';
  if (difference.inDays == 1) return 'Ayer';
  return '${timestamp.toDate().day}/${timestamp.toDate().month}/${timestamp.toDate().year}';
}
