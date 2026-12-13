import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/username.dart';
import '../services/cloudinary_upload_service.dart';
import '../services/social_activity_service.dart';
import '../widgets/network_video_player.dart';
import 'notifications_screen.dart';
import 'stories_screen.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _publications;

  @override
  void initState() {
    super.initState();
    _publications = FirebaseFirestore.instance
        .collection('publicaciones')
        .orderBy('creadoEn', descending: true)
        .limit(30)
        .snapshots();
  }

  Future<void> _openComposer() async {
    await showPublicationComposer(context);
  }

  void _openNotifications() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }

  void _openSaved() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SavedPublicationsScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Feed'),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: 'Publicaciones guardadas',
            onPressed: _openSaved,
            icon: const Icon(Icons.bookmark_border_rounded),
          ),
          NotificationsButton(onPressed: _openNotifications),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openComposer,
        tooltip: 'Crear publicación',
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          const StoriesStrip(),
          Divider(
            height: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _publications,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const _FeedMessage(
                    icon: Icons.cloud_off_outlined,
                    title: 'No se pudo cargar el feed',
                    message: 'Revisa tu conexión e inténtalo de nuevo.',
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final posts = snapshot.data!.docs;
                if (posts.isEmpty) {
                  return const _FeedMessage(
                    icon: Icons.forum_outlined,
                    title: 'Aún no hay publicaciones',
                    message: 'Comparte algo para iniciar la conversación.',
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                  itemCount: posts.length,
                  itemBuilder: (context, index) => PublicationCard(
                    key: ValueKey(posts[index].id),
                    publication: posts[index],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool?> showPublicationComposer(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _PublicationComposer(),
  );
}

class PublicationCard extends StatefulWidget {
  final DocumentSnapshot<Map<String, dynamic>> publication;
  final bool showThreadButton;

  const PublicationCard({
    super.key,
    required this.publication,
    this.showThreadButton = true,
  });

  @override
  State<PublicationCard> createState() => _PublicationCardState();
}

class _PublicationCardState extends State<PublicationCard> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _author;
  bool _isDeleting = false;
  bool _isUpdatingLike = false;
  bool _isUpdatingBookmark = false;

  @override
  void initState() {
    super.initState();
    final authorId = widget.publication.data()?['autorId'] as String? ?? '';
    _author = FirebaseFirestore.instance
        .collection('usuario')
        .doc(authorId)
        .snapshots();
  }

  Future<void> _deletePublication() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar publicación'),
        content: const Text('Esta acción no se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isDeleting = true);
    try {
      await widget.publication.reference.delete();
    } on FirebaseException {
      if (mounted) {
        _showMessage('No se pudo eliminar la publicación.');
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  Future<void> _toggleLike(bool alreadyLiked) async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null || _isUpdatingLike) return;
    setState(() => _isUpdatingLike = true);
    final publicationData = widget.publication.data() ?? {};
    final authorId = publicationData['autorId'] as String? ?? '';
    final likeRef = widget.publication.reference
        .collection('likes')
        .doc(userId);

    try {
      if (alreadyLiked) {
        await likeRef.delete();
      } else {
        final batch = FirebaseFirestore.instance.batch();
        batch.set(likeRef, {
          'uid': userId,
          'creadoEn': FieldValue.serverTimestamp(),
        });
        SocialActivityService.addNotification(
          batch,
          to: authorId,
          from: userId,
          type: 'like_publicacion',
          publicationId: widget.publication.id,
        );
        await batch.commit();
      }
    } on FirebaseException catch (error) {
      if (mounted) _showMessage('No se pudo dar corazón: $error');
    } finally {
      if (mounted) setState(() => _isUpdatingLike = false);
    }
  }

  Future<void> _toggleBookmark(bool isSaved) async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null || _isUpdatingBookmark) return;
    setState(() => _isUpdatingBookmark = true);
    final savedRef = FirebaseFirestore.instance
        .collection('usuario')
        .doc(userId)
        .collection('guardados')
        .doc(widget.publication.id);
    try {
      if (isSaved) {
        await savedRef.delete();
      } else {
        await savedRef.set({
          'publicacionId': widget.publication.id,
          'guardadoEn': FieldValue.serverTimestamp(),
        });
      }
    } on FirebaseException catch (error) {
      if (mounted) _showMessage('No se pudo guardar la publicación: $error');
    } finally {
      if (mounted) setState(() => _isUpdatingBookmark = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _relativeTime(Timestamp? timestamp) {
    if (timestamp == null) return 'Ahora';
    final date = timestamp.toDate().toLocal();
    final difference = DateTime.now().difference(date);
    if (difference.inMinutes < 1) return 'Ahora';
    if (difference.inHours < 1) return 'Hace ${difference.inMinutes} min';
    if (difference.inDays < 1) return 'Hace ${difference.inHours} h';
    if (difference.inDays == 1) return 'Ayer';
    return '${date.day}/${date.month}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.publication.data() ?? {};
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final isAuthor = data['autorId'] == currentUserId;
    final imageUrl = data['imagenUrl'] as String?;
    final videoUrl = data['videoUrl'] as String?;
    final text = data['texto'] as String? ?? '';
    final createdAt = data['creadoEn'] as Timestamp?;
    final likesStream = widget.publication.reference
        .collection('likes')
        .snapshots();
    final savedReference = currentUserId == null
        ? null
        : FirebaseFirestore.instance
              .collection('usuario')
              .doc(currentUserId)
              .collection('guardados')
              .doc(widget.publication.id);

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _author,
      builder: (context, snapshot) {
        final author = snapshot.data?.data();
        final photo = author?['foto_perfil'] as String?;
        final username = author?['username'] as String?;
        final name = [
          author?['nombre'] as String? ?? '',
          author?['apellido'] as String? ?? '',
        ].where((part) => part.isNotEmpty).join(' ');

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: likesStream,
          builder: (context, likesSnapshot) {
            final likes = likesSnapshot.data?.docs ?? [];
            final isLiked =
                currentUserId != null &&
                likes.any((like) => like.id == currentUserId);
            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: savedReference?.snapshots(),
              builder: (context, savedSnapshot) {
                final isSaved = savedSnapshot.data?.exists ?? false;
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 21,
                              backgroundImage: photo != null && photo.isNotEmpty
                                  ? NetworkImage(photo)
                                  : null,
                              child: photo == null || photo.isEmpty
                                  ? const Icon(Icons.person_outline)
                                  : null,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name.isEmpty ? 'Usuario' : name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (username != null && username.isNotEmpty)
                                    Text(
                                      '@$username',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  Text(
                                    _relativeTime(createdAt),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (isAuthor)
                              IconButton(
                                tooltip: 'Eliminar publicación',
                                onPressed: _isDeleting
                                    ? null
                                    : _deletePublication,
                                icon: _isDeleting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.delete_outline),
                              ),
                          ],
                        ),
                      ),
                      if (text.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Text(text),
                        ),
                      if (videoUrl != null && videoUrl.isNotEmpty)
                        SizedBox(
                          height: 360,
                          child: ColoredBox(
                            color: Colors.black,
                            child: NetworkVideoPlayer(
                              url: videoUrl,
                              looping: true,
                              fit: BoxFit.contain,
                            ),
                          ),
                        )
                      else if (imageUrl != null && imageUrl.isNotEmpty)
                        Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, progress) {
                            if (progress == null) return child;
                            return const SizedBox(
                              height: 220,
                              child: Center(child: CircularProgressIndicator()),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) =>
                              const SizedBox(
                                height: 180,
                                child: Center(
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              ),
                        ),
                      if (data['etiquetados'] is List &&
                          (data['etiquetados'] as List).isNotEmpty)
                        _PublicationTags(
                          userIds: List<String>.from(data['etiquetados']),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: isLiked
                                  ? 'Quitar corazón'
                                  : 'Dar corazón',
                              onPressed:
                                  currentUserId == null || _isUpdatingLike
                                  ? null
                                  : () => _toggleLike(isLiked),
                              icon: Icon(
                                isLiked
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: isLiked
                                    ? Colors.redAccent
                                    : Theme.of(context).iconTheme.color,
                              ),
                            ),
                            Text('${likes.length}'),
                            if (widget.showThreadButton) ...[
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: 'Responder en el hilo',
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => PublicationThreadScreen(
                                      publication: widget.publication,
                                    ),
                                  ),
                                ),
                                icon: const Icon(Icons.mode_comment_outlined),
                              ),
                              Text(
                                'Hilo',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                            const Spacer(),
                            IconButton(
                              tooltip: isSaved
                                  ? 'Quitar de guardados'
                                  : 'Guardar publicación',
                              onPressed:
                                  currentUserId == null || _isUpdatingBookmark
                                  ? null
                                  : () => _toggleBookmark(isSaved),
                              icon: Icon(
                                isSaved
                                    ? Icons.bookmark_rounded
                                    : Icons.bookmark_border_rounded,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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

class _PublicationTags extends StatelessWidget {
  final List<String> userIds;

  const _PublicationTags({required this.userIds});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Wrap(
        spacing: 6,
        children: userIds.take(10).map((userId) {
          return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            future: FirebaseFirestore.instance
                .collection('usuario')
                .doc(userId)
                .get(),
            builder: (context, snapshot) {
              final username =
                  snapshot.data?.data()?['username'] as String? ?? 'usuario';
              return Text(
                '@$username',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              );
            },
          );
        }).toList(),
      ),
    );
  }
}

class PublicationThreadScreen extends StatefulWidget {
  final DocumentSnapshot<Map<String, dynamic>> publication;

  const PublicationThreadScreen({super.key, required this.publication});

  @override
  State<PublicationThreadScreen> createState() =>
      _PublicationThreadScreenState();
}

class _PublicationThreadScreenState extends State<PublicationThreadScreen> {
  final _replyController = TextEditingController();
  bool _isSending = false;

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _sendReply() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    final text = _replyController.text.trim();
    if (userId == null || text.isEmpty || _isSending) return;
    setState(() => _isSending = true);

    final firestore = FirebaseFirestore.instance;
    final reply = widget.publication.reference.collection('respuestas').doc();
    final batch = firestore.batch();
    batch.set(reply, {
      'autorId': userId,
      'texto': text,
      'creadoEn': FieldValue.serverTimestamp(),
    });
    final authorId = widget.publication.data()?['autorId'] as String? ?? '';
    SocialActivityService.addNotification(
      batch,
      to: authorId,
      from: userId,
      type: 'respuesta_publicacion',
      publicationId: widget.publication.id,
      replyId: reply.id,
    );

    try {
      await batch.commit();
      _replyController.clear();
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo responder: $error')));
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final replies = widget.publication.reference
        .collection('respuestas')
        .orderBy('creadoEn')
        .snapshots();
    return Scaffold(
      appBar: AppBar(title: const Text('Hilo')),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: replies,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('No se pudieron cargar las respuestas.'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;
                return ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    PublicationCard(
                      publication: widget.publication,
                      showThreadButton: false,
                    ),
                    if (docs.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'Todavía no hay respuestas. Inicia el hilo.',
                          ),
                        ),
                      ),
                    ...docs.map((reply) => _ThreadReply(reply: reply)),
                  ],
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _replyController,
                      maxLength: 500,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'Escribe una respuesta…',
                        counterText: '',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _isSending ? null : _sendReply,
                    tooltip: 'Responder',
                    icon: _isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThreadReply extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> reply;

  const _ThreadReply({required this.reply});

  @override
  Widget build(BuildContext context) {
    final data = reply.data();
    final authorId = data['autorId'] as String? ?? '';
    final text = data['texto'] as String? ?? '';
    return Padding(
      padding: const EdgeInsets.only(left: 20, bottom: 10),
      child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: FirebaseFirestore.instance
            .collection('usuario')
            .doc(authorId)
            .get(),
        builder: (context, snapshot) {
          final author = snapshot.data?.data();
          final username = author?['username'] as String? ?? 'usuario';
          final photo = author?['foto_perfil'] as String?;
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundImage: photo != null && photo.isNotEmpty
                    ? NetworkImage(photo)
                    : null,
                child: photo == null || photo.isEmpty
                    ? const Icon(Icons.person_outline)
                    : null,
              ),
              title: Text('@$username'),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(text),
              ),
            ),
          );
        },
      ),
    );
  }
}

class SavedPublicationsScreen extends StatelessWidget {
  const SavedPublicationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = FirebaseAuth.instance.currentUser?.uid ?? '';
    final saved = FirebaseFirestore.instance
        .collection('usuario')
        .doc(userId)
        .collection('guardados')
        .orderBy('guardadoEn', descending: true)
        .limit(100)
        .snapshots();

    return Scaffold(
      appBar: AppBar(title: const Text('Guardados')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: saved,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _FeedMessage(
              icon: Icons.cloud_off_outlined,
              title: 'No se pudieron cargar tus guardados',
              message: 'Inténtalo de nuevo cuando tengas conexión.',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const _FeedMessage(
              icon: Icons.bookmark_border_rounded,
              title: 'Aún no guardas publicaciones',
              message: 'Toca el marcador de una publicación para conservarla.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final publicationId =
                  docs[index].data()['publicacionId'] as String? ?? '';
              return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('publicaciones')
                    .doc(publicationId)
                    .snapshots(),
                builder: (context, publicationSnapshot) {
                  if (publicationSnapshot.hasError ||
                      publicationSnapshot.data?.exists == false) {
                    return const SizedBox.shrink();
                  }
                  final publication = publicationSnapshot.data;
                  if (publication == null) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return PublicationCard(publication: publication);
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _TagUser {
  final String id;
  final String username;
  final String? photoUrl;

  const _TagUser({required this.id, required this.username, this.photoUrl});
}

class _PublicationComposer extends StatefulWidget {
  const _PublicationComposer();

  @override
  State<_PublicationComposer> createState() => _PublicationComposerState();
}

class _PublicationComposerState extends State<_PublicationComposer> {
  final _textController = TextEditingController();
  final _tagSearchController = TextEditingController();
  Timer? _tagSearchTimer;
  File? _image;
  File? _video;
  bool _isReel = false;
  bool _isPublishing = false;
  bool _isLoadingMatches = true;
  bool _isSearchingTags = false;
  String _tagQuery = '';
  List<_TagUser> _matches = [];
  List<_TagUser> _tagSearchResults = [];
  final List<_TagUser> _taggedUsers = [];

  @override
  void initState() {
    super.initState();
    _loadMatches();
  }

  @override
  void dispose() {
    _textController.dispose();
    _tagSearchController.dispose();
    _tagSearchTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadMatches() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      if (mounted) setState(() => _isLoadingMatches = false);
      return;
    }

    try {
      final matches = await FirebaseFirestore.instance
          .collection('matches')
          .where('users', arrayContains: userId)
          .get();
      final otherIds = <String>{};
      for (final match in matches.docs) {
        final users = List<String>.from(match.data()['users'] ?? []);
        otherIds.addAll(users.where((id) => id != userId));
      }

      final profiles = await Future.wait(
        otherIds.map(
          (id) =>
              FirebaseFirestore.instance.collection('usuario').doc(id).get(),
        ),
      );
      final people =
          profiles
              .where((profile) => profile.exists)
              .map((profile) {
                final data = profile.data() ?? {};
                final username = data['username'] as String? ?? '';
                if (username.isEmpty) return null;
                return _TagUser(
                  id: profile.id,
                  username: username,
                  photoUrl: data['foto_perfil'] as String?,
                );
              })
              .whereType<_TagUser>()
              .toList()
            ..sort((a, b) => a.username.compareTo(b.username));
      if (mounted) setState(() => _matches = people);
    } on FirebaseException catch (error) {
      if (mounted) _showMessage('No se pudieron cargar tus matches: $error');
    } finally {
      if (mounted) setState(() => _isLoadingMatches = false);
    }
  }

  void _onTagSearchChanged(String value) {
    _tagSearchTimer?.cancel();
    final query = normalizeUsername(value);
    setState(() {
      _tagQuery = query;
      _tagSearchResults = [];
      _isSearchingTags = query.isNotEmpty;
    });
    if (query.isEmpty) {
      setState(() => _isSearchingTags = false);
      return;
    }
    _tagSearchTimer = Timer(
      const Duration(milliseconds: 300),
      () => _searchUsers(query),
    );
  }

  Future<void> _searchUsers(String query) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('usernames')
          .orderBy('username')
          .startAt([query])
          .endAt(['$query\uf8ff'])
          .limit(20)
          .get();
      final currentUserId = FirebaseAuth.instance.currentUser?.uid;
      final matchIds = _matches.map((person) => person.id).toSet();
      final results =
          snapshot.docs
              .map((doc) {
                final data = doc.data();
                return _TagUser(
                  id: data['uid'] as String? ?? '',
                  username: data['username'] as String? ?? doc.id,
                );
              })
              .where(
                (person) => person.id.isNotEmpty && person.id != currentUserId,
              )
              .toList()
            ..sort((a, b) {
              final aMatch = matchIds.contains(a.id);
              final bMatch = matchIds.contains(b.id);
              if (aMatch != bMatch) return aMatch ? -1 : 1;
              return a.username.compareTo(b.username);
            });
      if (mounted && _tagQuery == query) {
        setState(() {
          _tagSearchResults = results;
          _isSearchingTags = false;
        });
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() => _isSearchingTags = false);
        _showMessage('No se pudieron buscar usuarios: $error');
      }
    }
  }

  void _addTaggedUser(_TagUser user) {
    if (_taggedUsers.any((item) => item.id == user.id)) return;
    if (_taggedUsers.length >= 10) {
      _showMessage('Puedes etiquetar hasta 10 personas.');
      return;
    }
    setState(() {
      _taggedUsers.add(user);
      _tagSearchController.clear();
      _tagQuery = '';
      _tagSearchResults = [];
    });
  }

  void _removeTaggedUser(String userId) {
    setState(() => _taggedUsers.removeWhere((user) => user.id == userId));
  }

  Future<void> _pickImage() async {
    try {
      final selected = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
      );
      if (selected != null && mounted) {
        setState(() {
          _image = File(selected.path);
          _video = null;
        });
      }
    } catch (error) {
      if (mounted) _showMessage('No se pudo abrir la galería: $error');
    }
  }

  Future<void> _pickVideo() async {
    try {
      final selected = await ImagePicker().pickVideo(
        source: ImageSource.gallery,
      );
      if (selected == null || !mounted) return;
      final video = File(selected.path);
      final size = await video.length();
      if (!mounted) return;
      try {
        CloudinaryUploadService.validateVideoSize(size);
      } on ArgumentError {
        _showMessage('El video debe pesar como máximo 100 MB.');
        return;
      }
      setState(() {
        _video = video;
        _image = null;
      });
    } catch (error) {
      if (mounted) _showMessage('No se pudo abrir la galería: $error');
    }
  }

  Future<void> _publish() async {
    final user = FirebaseAuth.instance.currentUser;
    final text = _textController.text.trim();
    if (user == null) {
      _showMessage('Inicia sesión para publicar.');
      return;
    }
    if (_isReel && _video == null) {
      _showMessage('Selecciona el video para tu reel.');
      return;
    }
    if (!_isReel && text.isEmpty && _image == null) {
      _showMessage('Agrega texto o una foto.');
      return;
    }

    setState(() => _isPublishing = true);
    try {
      final imageUrl = _image == null
          ? null
          : await CloudinaryUploadService.uploadImage(_image!);
      final videoUrl = _video == null
          ? null
          : await CloudinaryUploadService.uploadVideo(_video!);
      final firestore = FirebaseFirestore.instance;
      final publication = firestore.collection('publicaciones').doc();
      final batch = firestore.batch();
      batch.set(publication, {
        'autorId': user.uid,
        'texto': text,
        'imagenUrl': imageUrl,
        'videoUrl': videoUrl,
        'tipo': _isReel ? 'reel' : 'publicacion',
        'creadoEn': FieldValue.serverTimestamp(),
        'etiquetados': _taggedUsers.map((person) => person.id).toList(),
      });
      for (final tagged in _taggedUsers) {
        SocialActivityService.addNotification(
          batch,
          to: tagged.id,
          from: user.uid,
          type: 'etiqueta_publicacion',
          publicationId: publication.id,
        );
      }
      await batch.commit();
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        _showMessage('No se pudo publicar. Inténtalo de nuevo. ($error)');
      }
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Crear publicación',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: _isPublishing
                        ? null
                        : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              TextField(
                controller: _textController,
                minLines: 3,
                maxLines: 5,
                maxLength: 500,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: '¿Qué quieres compartir?',
                  border: OutlineInputBorder(),
                ),
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.article_outlined),
                    label: Text('Publicación'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.movie_outlined),
                    label: Text('Reel'),
                  ),
                ],
                selected: {_isReel},
                onSelectionChanged: _isPublishing
                    ? null
                    : (selection) {
                        setState(() {
                          _isReel = selection.first;
                          _image = null;
                          _video = null;
                        });
                      },
              ),
              const SizedBox(height: 12),
              if (_isReel)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Videos de hasta 100 MB.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (_image != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Stack(
                    alignment: Alignment.topRight,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          _image!,
                          height: 180,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      IconButton.filled(
                        tooltip: 'Quitar imagen',
                        onPressed: _isPublishing
                            ? null
                            : () => setState(() => _image = null),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
              if (_video != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    height: 120,
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Icon(Icons.play_circle_outline, size: 44),
                        Positioned(
                          top: 0,
                          right: 0,
                          child: IconButton(
                            tooltip: 'Quitar video',
                            onPressed: _isPublishing
                                ? null
                                : () => setState(() => _video = null),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                        Positioned(
                          bottom: 8,
                          child: Text(
                            '${(_video!.lengthSync() / 1000000).toStringAsFixed(1)} MB',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              _buildTagPicker(),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _isPublishing
                        ? null
                        : (_isReel ? _pickVideo : _pickImage),
                    icon: Icon(
                      _isReel
                          ? Icons.video_library_outlined
                          : Icons.photo_outlined,
                    ),
                    label: Text(_isReel ? 'Elegir video' : 'Elegir foto'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _isPublishing ? null : _publish,
                      child: _isPublishing
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Publicar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTagPicker() {
    final suggestions = _tagQuery.isEmpty ? _matches : _tagSearchResults;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Etiquetar personas',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          if (_taggedUsers.isNotEmpty)
            Wrap(
              spacing: 6,
              children: _taggedUsers
                  .map(
                    (person) => InputChip(
                      avatar:
                          person.photoUrl == null || person.photoUrl!.isEmpty
                          ? null
                          : CircleAvatar(
                              backgroundImage: NetworkImage(person.photoUrl!),
                            ),
                      label: Text('@${person.username}'),
                      onDeleted: () => _removeTaggedUser(person.id),
                    ),
                  )
                  .toList(),
            ),
          TextField(
            controller: _tagSearchController,
            onChanged: _onTagSearchChanged,
            textCapitalization: TextCapitalization.none,
            decoration: const InputDecoration(
              prefixText: '@',
              hintText: 'Busca tus matches o cualquier usuario',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          if (_isSearchingTags)
            const LinearProgressIndicator(minHeight: 2)
          else if (suggestions.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: suggestions
                    .where(
                      (person) =>
                          !_taggedUsers.any((tagged) => tagged.id == person.id),
                    )
                    .take(6)
                    .length,
                itemBuilder: (context, index) {
                  final available = suggestions
                      .where(
                        (person) => !_taggedUsers.any(
                          (tagged) => tagged.id == person.id,
                        ),
                      )
                      .take(6)
                      .toList();
                  final person = available[index];
                  return ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 16,
                      backgroundImage:
                          person.photoUrl == null || person.photoUrl!.isEmpty
                          ? null
                          : NetworkImage(person.photoUrl!),
                      child: person.photoUrl == null || person.photoUrl!.isEmpty
                          ? const Icon(Icons.person_outline, size: 16)
                          : null,
                    ),
                    title: Text('@${person.username}'),
                    subtitle: _tagQuery.isEmpty ? const Text('Match') : null,
                    onTap: () => _addTaggedUser(person),
                  );
                },
              ),
            )
          else if (_tagQuery.isEmpty && _isLoadingMatches)
            const LinearProgressIndicator(minHeight: 2)
          else if (_tagQuery.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'No encontramos @$_tagQuery',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _FeedMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _FeedMessage({
    required this.icon,
    required this.title,
    required this.message,
  });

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
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
