import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/cloudinary_upload_service.dart';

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
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PublicationComposer(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Publicaciones'), centerTitle: false),
      floatingActionButton: FloatingActionButton(
        onPressed: _openComposer,
        tooltip: 'Crear publicación',
        child: const Icon(Icons.add),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _publications,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _FeedMessage(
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
            return _FeedMessage(
              icon: Icons.forum_outlined,
              title: 'Aún no hay publicaciones',
              message: 'Comparte algo para iniciar la conversación.',
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            itemCount: posts.length,
            itemBuilder: (context, index) => _PublicationCard(
              key: ValueKey(posts[index].id),
              publication: posts[index],
            ),
          );
        },
      ),
    );
  }
}

class _PublicationCard extends StatefulWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> publication;

  const _PublicationCard({super.key, required this.publication});

  @override
  State<_PublicationCard> createState() => _PublicationCardState();
}

class _PublicationCardState extends State<_PublicationCard> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _author;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    final authorId = widget.publication.data()['autorId'] as String;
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
    final data = widget.publication.data();
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final isAuthor = data['autorId'] == currentUserId;
    final imageUrl = data['imagenUrl'] as String?;
    final text = data['texto'] as String? ?? '';
    final createdAt = data['creadoEn'] as Timestamp?;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _author,
      builder: (context, snapshot) {
        final author = snapshot.data?.data();
        final photo = author?['foto_perfil'] as String?;
        final name = [
          author?['nombre'] as String? ?? '',
          author?['apellido'] as String? ?? '',
        ].where((part) => part.isNotEmpty).join(' ');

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
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            _relativeTime(createdAt),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (isAuthor)
                      IconButton(
                        tooltip: 'Eliminar publicación',
                        onPressed: _isDeleting ? null : _deletePublication,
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
              if (imageUrl != null && imageUrl.isNotEmpty)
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
                  errorBuilder: (context, error, stackTrace) => const SizedBox(
                    height: 180,
                    child: Center(child: Icon(Icons.broken_image_outlined)),
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}

class _PublicationComposer extends StatefulWidget {
  const _PublicationComposer();

  @override
  State<_PublicationComposer> createState() => _PublicationComposerState();
}

class _PublicationComposerState extends State<_PublicationComposer> {
  final _textController = TextEditingController();
  File? _image;
  bool _isPublishing = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final selected = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
      );
      if (selected != null && mounted) {
        setState(() => _image = File(selected.path));
      }
    } catch (_) {
      if (mounted) _showMessage('No se pudo abrir la galería.');
    }
  }

  Future<void> _publish() async {
    final user = FirebaseAuth.instance.currentUser;
    final text = _textController.text.trim();
    if (user == null) {
      _showMessage('Inicia sesión para publicar.');
      return;
    }
    if (text.isEmpty && _image == null) {
      _showMessage('Agrega texto o una imagen.');
      return;
    }

    setState(() => _isPublishing = true);
    try {
      final imageUrl = _image == null
          ? null
          : await CloudinaryUploadService.uploadImage(_image!);
      await FirebaseFirestore.instance.collection('publicaciones').add({
        'autorId': user.uid,
        'texto': text,
        'imagenUrl': imageUrl,
        'creadoEn': FieldValue.serverTimestamp(),
      });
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
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _isPublishing ? null : _pickImage,
                    icon: const Icon(Icons.photo_outlined),
                    label: const Text('Foto'),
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
