import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/cloudinary_upload_service.dart';
import '../services/social_activity_service.dart';
import '../widgets/network_video_player.dart';

class StoriesStrip extends StatefulWidget {
  const StoriesStrip({super.key});

  @override
  State<StoriesStrip> createState() => _StoriesStripState();
}

class _StoriesStripState extends State<StoriesStrip> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stories;

  @override
  void initState() {
    super.initState();
    _stories = FirebaseFirestore.instance
        .collection('historias')
        .where('expiraEn', isGreaterThan: Timestamp.fromDate(DateTime.now()))
        .orderBy('expiraEn', descending: true)
        .limit(100)
        .snapshots();
  }

  Future<void> _openComposer() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _StoryComposer(),
    );
  }

  void _openStories(List<QueryDocumentSnapshot<Map<String, dynamic>>> stories) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StoryViewerScreen(stories: stories)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = FirebaseAuth.instance.currentUser?.uid ?? '';
    return SizedBox(
      height: 112,
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _stories,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('No se pudieron cargar historias.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final grouped =
              <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
          for (final story in snapshot.data!.docs) {
            final authorId = story.data()['autorId'] as String? ?? '';
            if (authorId.isNotEmpty) {
              grouped.putIfAbsent(authorId, () => []).add(story);
            }
          }
          for (final items in grouped.values) {
            items.sort((a, b) {
              final first = a.data()['creadoEn'] as Timestamp?;
              final second = b.data()['creadoEn'] as Timestamp?;
              if (first == null || second == null) return 0;
              return second.compareTo(first);
            });
          }

          final ownStories = grouped.remove(userId) ?? [];
          final people = grouped.entries.toList();
          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            scrollDirection: Axis.horizontal,
            children: [
              _StoryAvatar(
                userId: userId,
                label: ownStories.isEmpty ? 'Tu historia' : 'Tu historia',
                hasStory: ownStories.isNotEmpty,
                onTap: ownStories.isEmpty
                    ? _openComposer
                    : () => _openStories(ownStories),
                onAdd: _openComposer,
              ),
              ...people.map(
                (entry) => _StoryAvatar(
                  userId: entry.key,
                  label: '',
                  hasStory: true,
                  onTap: () => _openStories(entry.value),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StoryAvatar extends StatelessWidget {
  final String userId;
  final String label;
  final bool hasStory;
  final VoidCallback onTap;
  final VoidCallback? onAdd;

  const _StoryAvatar({
    required this.userId,
    required this.label,
    required this.hasStory,
    required this.onTap,
    this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance
          .collection('usuario')
          .doc(userId)
          .get(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        final username = data?['username'] as String? ?? 'Usuario';
        final photo = data?['foto_perfil'] as String?;
        return GestureDetector(
          onTap: onTap,
          child: SizedBox(
            width: 76,
            child: Column(
              children: [
                Stack(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: hasStory
                            ? LinearGradient(
                                colors: [
                                  Theme.of(context).colorScheme.primary,
                                  Theme.of(context).colorScheme.secondary,
                                ],
                              )
                            : null,
                        border: hasStory
                            ? null
                            : Border.all(
                                color: Theme.of(context).colorScheme.outline,
                              ),
                      ),
                      child: CircleAvatar(
                        radius: 27,
                        backgroundImage: photo != null && photo.isNotEmpty
                            ? NetworkImage(photo)
                            : null,
                        child: photo == null || photo.isEmpty
                            ? const Icon(Icons.person_outline_rounded)
                            : null,
                      ),
                    ),
                    if (onAdd != null)
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: onAdd,
                          child: CircleAvatar(
                            radius: 11,
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary,
                            child: const Icon(
                              Icons.add,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  label.isNotEmpty ? label : '@$username',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class StoryViewerScreen extends StatefulWidget {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> stories;

  const StoryViewerScreen({super.key, required this.stories});

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen> {
  int _currentPage = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Historias'),
      ),
      body: PageView.builder(
        itemCount: widget.stories.length,
        onPageChanged: (index) => setState(() => _currentPage = index),
        itemBuilder: (context, index) => _StoryPage(
          key: ValueKey(widget.stories[index].id),
          story: widget.stories[index],
          autoPlay: index == _currentPage,
        ),
      ),
    );
  }
}

class _StoryPage extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> story;
  final bool autoPlay;

  const _StoryPage({super.key, required this.story, required this.autoPlay});

  Future<void> _toggleReaction(BuildContext context, bool alreadyLiked) async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;
    final data = story.data();
    final ownerId = data['autorId'] as String? ?? '';
    final reactionRef = story.reference.collection('reacciones').doc(userId);

    try {
      if (alreadyLiked) {
        await reactionRef.delete();
        return;
      }

      final batch = FirebaseFirestore.instance.batch();
      batch.set(reactionRef, {
        'uid': userId,
        'creadoEn': FieldValue.serverTimestamp(),
      });
      SocialActivityService.addNotification(
        batch,
        to: ownerId,
        from: userId,
        type: 'reaccion_historia',
        storyId: story.id,
      );
      await batch.commit();
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo reaccionar: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = story.data();
    final imageUrl = data['imagenUrl'] as String? ?? '';
    final videoUrl = data['videoUrl'] as String? ?? '';
    final text = data['texto'] as String? ?? '';
    final ownerId = data['autorId'] as String? ?? '';
    final userId = FirebaseAuth.instance.currentUser?.uid ?? '';
    final reactions = story.reference.collection('reacciones');
    return Stack(
      fit: StackFit.expand,
      children: [
        if (videoUrl.isNotEmpty)
          NetworkVideoPlayer(
            url: videoUrl,
            autoPlay: autoPlay,
            fit: BoxFit.contain,
          )
        else
          Image.network(
            imageUrl,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Center(
              child: Icon(Icons.broken_image_outlined, color: Colors.white),
            ),
          ),
        Positioned(
          top: 16,
          left: 16,
          right: 16,
          child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            future: FirebaseFirestore.instance
                .collection('usuario')
                .doc(ownerId)
                .get(),
            builder: (context, snapshot) {
              final author = snapshot.data?.data();
              final username = author?['username'] as String? ?? 'Usuario';
              final photo = author?['foto_perfil'] as String?;
              return Row(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundImage: photo != null && photo.isNotEmpty
                        ? NetworkImage(photo)
                        : null,
                    child: photo == null || photo.isEmpty
                        ? const Icon(Icons.person_outline)
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '@$username',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      shadows: [Shadow(blurRadius: 8, color: Colors.black)],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        if (text.isNotEmpty)
          Positioned(
            left: 20,
            right: 20,
            bottom: 90,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                shadows: [Shadow(blurRadius: 10, color: Colors.black)],
              ),
            ),
          ),
        Positioned(
          right: 20,
          bottom: 28,
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: reactions.snapshots(),
            builder: (context, snapshot) {
              final liked =
                  snapshot.data?.docs.any((doc) => doc.id == userId) ?? false;
              final count = snapshot.data?.docs.length ?? 0;
              return Column(
                children: [
                  IconButton(
                    tooltip: 'Dar corazón',
                    onPressed: ownerId == userId
                        ? null
                        : () => _toggleReaction(context, liked),
                    icon: Icon(
                      liked ? Icons.favorite_rounded : Icons.favorite_border,
                      color: liked ? Colors.pinkAccent : Colors.white,
                      size: 32,
                    ),
                  ),
                  Text('$count', style: const TextStyle(color: Colors.white)),
                ],
              );
            },
          ),
        ),
        Positioned(
          bottom: 12,
          left: 16,
          child: Text(
            'Desaparece en 24 horas',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.75)),
          ),
        ),
      ],
    );
  }
}

class _StoryComposer extends StatefulWidget {
  const _StoryComposer();

  @override
  State<_StoryComposer> createState() => _StoryComposerState();
}

class _StoryComposerState extends State<_StoryComposer> {
  final _textController = TextEditingController();
  File? _image;
  File? _video;
  bool _isVideo = false;
  bool _isPublishing = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('El video debe pesar como máximo 100 MB.'),
          ),
        );
        return;
      }
      setState(() {
        _video = video;
        _image = null;
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo abrir la galería: $error')),
        );
      }
    }
  }

  Future<void> _publish() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;
    if (_isVideo && _video == null || !_isVideo && _image == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isVideo
                ? 'Agrega un video a tu historia.'
                : 'Agrega una foto a tu historia.',
          ),
        ),
      );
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
      final now = DateTime.now();
      await FirebaseFirestore.instance.collection('historias').add({
        'autorId': userId,
        'imagenUrl': imageUrl,
        'videoUrl': videoUrl,
        'tipo': _isVideo ? 'video' : 'imagen',
        'texto': _textController.text.trim(),
        'creadoEn': FieldValue.serverTimestamp(),
        'expiraEn': Timestamp.fromDate(now.add(const Duration(hours: 24))),
      });
      if (mounted) Navigator.pop(context);
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo publicar la historia: $error')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo publicar la historia: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.all(20),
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
                      'Crear historia',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _isPublishing
                        ? null
                        : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.photo_outlined),
                    label: Text('Foto'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.videocam_outlined),
                    label: Text('Video'),
                  ),
                ],
                selected: {_isVideo},
                onSelectionChanged: _isPublishing
                    ? null
                    : (selection) {
                        setState(() {
                          _isVideo = selection.first;
                          _image = null;
                          _video = null;
                        });
                      },
              ),
              const SizedBox(height: 12),
              if (_isVideo)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Videos de hasta 100 MB.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (_image == null && _video == null)
                OutlinedButton.icon(
                  onPressed: _isPublishing
                      ? null
                      : (_isVideo ? _pickVideo : _pickImage),
                  icon: Icon(
                    _isVideo
                        ? Icons.video_library_outlined
                        : Icons.photo_outlined,
                  ),
                  label: Text(_isVideo ? 'Elegir video' : 'Elegir foto'),
                )
              else if (_image != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.file(_image!, height: 220, fit: BoxFit.cover),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    height: 130,
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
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
              TextField(
                controller: _textController,
                maxLength: 200,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Agrega un texto (opcional)',
                ),
              ),
              FilledButton(
                onPressed: _isPublishing ? null : _publish,
                child: _isPublishing
                    ? const CircularProgressIndicator()
                    : const Text('Compartir por 24 h'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
