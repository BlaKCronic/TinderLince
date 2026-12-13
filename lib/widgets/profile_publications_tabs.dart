import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../screens/feed_screen.dart';

class ProfilePublicationsTabs extends StatefulWidget {
  final String userId;
  final String displayName;
  final String? profileImageUrl;
  final List<String> legacyPhotos;

  const ProfilePublicationsTabs({
    super.key,
    required this.userId,
    required this.displayName,
    this.profileImageUrl,
    this.legacyPhotos = const [],
  });

  @override
  State<ProfilePublicationsTabs> createState() =>
      _ProfilePublicationsTabsState();
}

class _ProfilePublicationsTabsState extends State<ProfilePublicationsTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _userPublications;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _taggedPublications;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_handleTabChange);
    _createStreams();
  }

  @override
  void didUpdateWidget(covariant ProfilePublicationsTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) _createStreams();
  }

  void _createStreams() {
    final publications = FirebaseFirestore.instance.collection('publicaciones');
    _userPublications = publications
        .where('autorId', isEqualTo: widget.userId)
        .orderBy('creadoEn', descending: true)
        .limit(60)
        .snapshots();
    _taggedPublications = publications
        .where('etiquetados', arrayContains: widget.userId)
        .orderBy('creadoEn', descending: true)
        .limit(60)
        .snapshots();
  }

  void _handleTabChange() {
    if (_selectedTab == _tabController.index) return;
    setState(() => _selectedTab = _tabController.index);
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showingTagged = _selectedTab == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Publicaciones'),
            Tab(text: 'Etiquetado'),
          ],
        ),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: showingTagged ? _taggedPublications : _userPublications,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _message(
                context,
                icon: Icons.cloud_off_outlined,
                text: 'No se pudieron cargar las publicaciones.',
              );
            }
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final posts = snapshot.data!.docs;
            final legacyPhotoCount = showingTagged
                ? 0
                : widget.legacyPhotos.length;
            if (posts.isEmpty && legacyPhotoCount == 0) {
              return _message(
                context,
                icon: showingTagged
                    ? Icons.person_pin_circle_outlined
                    : Icons.forum_outlined,
                text: showingTagged
                    ? 'Aún no hay publicaciones etiquetadas para este perfil.'
                    : 'Aún no hay publicaciones.',
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: posts.length + legacyPhotoCount,
              itemBuilder: (context, index) {
                if (index >= posts.length) {
                  return _LegacyPhotoPost(
                    url: widget.legacyPhotos[index - posts.length],
                    displayName: widget.displayName,
                    profileImageUrl: widget.profileImageUrl,
                  );
                }
                final publication = posts[index];
                return PublicationCard(
                  key: ValueKey(publication.id),
                  publication: publication,
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _message(
    BuildContext context, {
    required IconData icon,
    required String text,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
      child: Column(
        children: [
          Icon(
            icon,
            size: 40,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _LegacyPhotoPost extends StatelessWidget {
  final String url;
  final String displayName;
  final String? profileImageUrl;

  const _LegacyPhotoPost({
    required this.url,
    required this.displayName,
    required this.profileImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final hasProfileImage = profileImageUrl?.isNotEmpty ?? false;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: CircleAvatar(
              backgroundImage: hasProfileImage
                  ? NetworkImage(profileImageUrl!)
                  : null,
              child: hasProfileImage ? null : const Icon(Icons.person_outline),
            ),
            title: Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('Foto'),
          ),
          Image.network(
            url,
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
        ],
      ),
    );
  }
}
