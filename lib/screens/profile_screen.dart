import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'login_screen.dart';
import 'edit_profile_screen.dart';
import 'feed_screen.dart';
import '../data/profile_interests.dart';
import '../widgets/profile_publications_tabs.dart';

// Importamos LinceThemes para usar las constantes de marca (como el rosa)
import '../main.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _userData;
  // Mapa de docId → nombre del interés (para mostrar nombres legibles)
  Map<String, String> _catalogoIntereses = {};
  bool _isLoading = true;
  bool _isLoggingOut = false;
  String? _errorMessage;

  // ── Paleta ─────────────────────────────────────────────────────────────────
  //static const _bg = Color(0xFF121212);
  //static const _surface = Color(0xFF1E1E1E);
  //static const _card = Color(0xFF252525);

  //static const _textPrimary = Colors.white;
  //static const _textSecondary = Color(0xFFAAAAAA);

  static const _generoLabels = {
    'hombre': '👨 Hombre',
    'mujer': '👩 Mujer',
    'no_binario': '🧑 No binario',
    'prefiero_no_decir': '🤐 No especificado',
  };

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _redirectToLogin();
        return;
      }

      // Carga en paralelo: perfil del usuario + catálogo de intereses
      final results = await Future.wait([
        FirebaseFirestore.instance.collection('usuario').doc(user.uid).get(),
        FirebaseFirestore.instance.collection('intereses').get(),
      ]);

      if (!mounted) return;

      final userDoc = results[0] as DocumentSnapshot;
      final interesesSnap = results[1] as QuerySnapshot;

      // Construimos el mapa id → nombre
      final mapa = <String, String>{};
      for (final doc in interesesSnap.docs) {
        final data = doc.data() as Map<String, dynamic>;
        mapa[doc.id] = data['nombre'] as String? ?? doc.id;
      }

      if (userDoc.exists) {
        setState(() {
          _userData = userDoc.data() as Map<String, dynamic>;
          _catalogoIntereses = mapa;
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Perfil no encontrado.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error al cargar el perfil.';
      });
    }
  }

  Future<void> _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Cerrar sesión',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          '¿Estás seguro?',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancelar',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Salir',
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isLoggingOut = true);
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    _redirectToLogin();
  }

  Future<void> _navigateToEditProfile() async {
    final bool? ok = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          userData: {
            ..._userData!,
            'intereses': profileInterestsFrom(
              _userData!,
              legacyInterestNames: _catalogoIntereses,
            ),
          },
        ),
      ),
    );
    if (ok == true) {
      _loadUserProfile();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('¡Perfil actualizado!'),
          backgroundColor: Theme.of(context).colorScheme.tertiary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  Future<void> _createPublication() async {
    await showPublicationComposer(context);
  }

  void _redirectToLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        pageBuilder: (_, a, b) => const LoginScreen(),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
      (route) => false,
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  String get _nombreCompleto {
    final n = _userData?['nombre'] ?? '';
    final a = _userData?['apellido'] ?? '';
    return '$n $a'.trim().isEmpty ? 'Sin nombre' : '$n $a'.trim();
  }

  String get _carrera => _userData?['carrera'] ?? '';

  String get _bio {
    final b = (_userData?['biografia'] as String?)?.trim() ?? '';
    return b.isEmpty ? 'Sin biografía aún' : b;
  }

  String? get _fotoPerfil => _userData?['foto_perfil'];
  List<String> get _fotos => List<String>.from(_userData?['fotos'] ?? []);

  List<String> get _interesesNombres => profileInterestsFrom(
    _userData ?? const {},
    legacyInterestNames: _catalogoIntereses,
  );

  String get _edadDisplay {
    final e = _userData?['edad'];
    if (e == null) return '';
    final str = e.toString().trim();
    return str.isEmpty ? '' : '$str años';
  }

  String get _generoDisplay {
    final g = _userData?['genero'];
    if (g == null) return '';
    final str = g is String
        ? g
        : (g is List && g.isNotEmpty ? g.first.toString() : '');
    return _generoLabels[str] ?? '';
  }

  // ──────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: _isLoading
          ? _buildLoading()
          : _errorMessage != null
          ? _buildError()
          : _buildContent(),
    );
  }

  Widget _buildLoading() {
    return Center(
      child: CircularProgressIndicator(
        valueColor: AlwaysStoppedAnimation(
          Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: Theme.of(context).colorScheme.primary,
              size: 56,
            ),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyMedium?.color,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 24),
            _gradientButton('Reintentar', _loadUserProfile, context),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _loadUserProfile,
          color: colors.primary,
          backgroundColor: colors.surface,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              _buildSliverAppBar(),
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    // ── Chips de info rápida (edad / género) ──────────────
                    _buildInfoChips(),
                    const SizedBox(height: 12),
                    _buildBioCard(),
                    const SizedBox(height: 12),
                    if (_interesesNombres.isNotEmpty) _buildIntereses(),
                    const SizedBox(height: 12),
                    ProfilePublicationsTabs(
                      userId: FirebaseAuth.instance.currentUser!.uid,
                      displayName: _nombreCompleto,
                      profileImageUrl: _fotoPerfil,
                      legacyPhotos: _fotos,
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_isLoggingOut)
          Container(
            color: Colors.black54,
            child: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation(
                  Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
      ],
    );
  }

  SliverAppBar _buildSliverAppBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    return SliverAppBar(
      expandedHeight: 300,
      pinned: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      elevation: 0,

      // --- BOTÓN DE TEMA (ESQUINA SUPERIOR IZQUIERDA) ---
      leading: Center(
        child: Container(
          width: 38,
          height: 38,
          margin: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              color: colors.primary,
              size: 20,
            ),
            onPressed: () {
              // Llamamos a la función global en MyApp
              MainApp.of(
                context,
              ).changeTheme(isDark ? ThemeMode.light : ThemeMode.dark);
            },
          ),
        ),
      ),

      actions: [
        _appBarIcon(Icons.add_box_outlined, _createPublication),
        _appBarIcon(Icons.edit_outlined, _navigateToEditProfile),
        _appBarIcon(Icons.logout_rounded, _isLoggingOut ? null : _handleLogout),
        const SizedBox(width: 4),
      ],
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: _buildHeader(),
      ),
    );
  }

  Widget _appBarIcon(IconData icon, VoidCallback? onTap) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: colors.onSurfaceVariant, size: 20),
      ),
    );
  }

  Widget _buildHeader() {
    //final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colors.primary.withValues(alpha: 0.15),
            Theme.of(context).scaffoldBackgroundColor,
          ],
        ),
      ),
      child: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 32),
            _buildAvatar(),
            const SizedBox(height: 16),
            Text(
              _nombreCompleto,
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyLarge?.color,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            if ((_userData?['username'] as String?)?.isNotEmpty ?? false)
              Text(
                '@${_userData!['username']}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            if (_carrera.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colors.primary, colors.secondary],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _carrera,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 110,
      height: 110,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [colors.primary, colors.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.5),
            blurRadius: 24,
            spreadRadius: 2,
          ),
        ],
      ),
      padding: const EdgeInsets.all(3),
      child: ClipOval(
        child: _fotoPerfil != null && _fotoPerfil!.isNotEmpty
            ? Image.network(
                _fotoPerfil!,
                fit: BoxFit.cover,
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : Container(
                        color: Theme.of(context).inputDecorationTheme.fillColor,
                        child: Center(
                          child: CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation(colors.primary),
                            strokeWidth: 2,
                          ),
                        ),
                      ),
                errorBuilder: (_, _, _) => _defaultAvatar(),
              )
            : _defaultAvatar(),
      ),
    );
  }

  Widget _defaultAvatar() {
    return Container(
      color: Theme.of(context).inputDecorationTheme.fillColor,
      child: const Icon(
        Icons.person_rounded,
        color: Color(0xFF444444),
        size: 52,
      ),
    );
  }

  // ── Chips de edad y género ─────────────────────────────────────────────────
  Widget _buildInfoChips() {
    final chips = <Widget>[];

    if (_edadDisplay.isNotEmpty) {
      chips.add(_infoChip(Icons.cake_outlined, _edadDisplay));
    }
    if (_generoDisplay.isNotEmpty) {
      chips.add(_infoChip(null, _generoDisplay));
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: chips.expand((c) => [c, const SizedBox(width: 10)]).toList()
          ..removeLast(),
      ),
    );
  }

  Widget _infoChip(IconData? icon, String label) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: colors.primary, size: 14),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBioCard() {
    final colors = Theme.of(context).colorScheme;
    //final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: colors.outline.withValues(alpha: 0.05),
          ), //originalmente era Colors.white.withOpacity(0.05)
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShaderMask(
              shaderCallback: (b) => LinearGradient(
                colors: [colors.primary, colors.secondary],
              ).createShader(b),
              child: const Text(
                'BIOGRAFÍA',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _bio,
              style: TextStyle(
                color: _bio == 'Sin biografía aún'
                    ? Theme.of(context).textTheme.bodyMedium?.color
                    : Theme.of(context).textTheme.bodyLarge?.color,
                fontSize: 14,
                height: 1.6,
                fontStyle: _bio == 'Sin biografía aún'
                    ? FontStyle.italic
                    : FontStyle.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIntereses() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Intereses y pasatiempos',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _interesesNombres
                    .map(
                      (interest) => Chip(
                        avatar: Icon(
                          Icons.favorite_outline,
                          size: 16,
                          color: colors.primary,
                        ),
                        label: Text(interest),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gradientButton(
    String label,
    VoidCallback onTap,
    BuildContext context,
  ) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [colors.primary, colors.secondary]),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: colors.primary.withValues(alpha: 0.3),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: Theme.of(context).textTheme.bodyLarge?.color,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
    );
  }
}
