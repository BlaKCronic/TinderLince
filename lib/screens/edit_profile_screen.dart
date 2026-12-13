import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';

import '../data/career_options.dart';
import '../data/profile_interests.dart';
import '../data/username.dart';
import 'main_nav_screen.dart';
import '../services/cloudinary_upload_service.dart';

class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  final bool isNewUser;

  const EditProfileScreen({
    super.key,
    required this.userData,
    this.isNewUser = false,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _customInterestController = TextEditingController();

  late TextEditingController _nombreController;
  late TextEditingController _apellidoController;
  late TextEditingController _usernameController;
  late TextEditingController _bioController;
  late TextEditingController _carreraController;
  late TextEditingController _edadController;

  File? _imageFile;
  bool _isSaving = false;
  String? _currentImageUrl;
  String? _generoSeleccionado;
  String _selectedCareer = '';

  Set<String> _selectedInterests = {};

  static const _generos = [
    {'valor': 'hombre', 'label': 'Hombre', 'emoji': '👨'},
    {'valor': 'mujer', 'label': 'Mujer', 'emoji': '👩'},
    {'valor': 'no_binario', 'label': 'No binario', 'emoji': '🧑'},
    {'valor': 'prefiero_no_decir', 'label': 'No especificar', 'emoji': '🤐'},
  ];

  @override
  void initState() {
    super.initState();
    _nombreController = TextEditingController(
      text: widget.userData['nombre'] ?? '',
    );
    _apellidoController = TextEditingController(
      text: widget.userData['apellido'] ?? '',
    );
    _usernameController = TextEditingController(
      text: widget.userData['username'] ?? '',
    );
    _bioController = TextEditingController(
      text: widget.userData['biografia'] ?? '',
    );
    final existingCareer = normalizeCampusCareer(
      widget.userData['carrera']?.toString(),
    );
    _carreraController = TextEditingController(text: existingCareer);
    _selectedCareer = existingCareer;
    _edadController = TextEditingController(
      text: widget.userData['edad']?.toString() ?? '',
    );
    _currentImageUrl = widget.userData['foto_perfil'];

    // Género — puede ser String o List (legacy)
    final generoRaw = widget.userData['genero'];
    if (generoRaw is String && generoRaw.isNotEmpty) {
      _generoSeleccionado = generoRaw;
    } else if (generoRaw is List && generoRaw.isNotEmpty) {
      _generoSeleccionado = generoRaw.first.toString();
    }

    _selectedInterests = profileInterestsFrom(widget.userData).toSet();
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _apellidoController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    _carreraController.dispose();
    _edadController.dispose();
    _customInterestController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
    );
    if (picked != null) setState(() => _imageFile = File(picked.path));
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedInterests.length > maxProfileInterests) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reduce tus intereses y pasatiempos a un máximo de 8.'),
        ),
      );
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inicia sesión para guardar tu perfil.')),
      );
      return;
    }
    setState(() => _isSaving = true);

    try {
      String? finalUrl = _currentImageUrl;

      if (_imageFile != null) {
        finalUrl = await CloudinaryUploadService.uploadImage(_imageFile!);
      }

      final edadStr = _edadController.text.trim();
      final edadInt = edadStr.isNotEmpty ? int.tryParse(edadStr) : null;
      final username = normalizeUsername(_usernameController.text);
      final firestore = FirebaseFirestore.instance;
      final profileRef = firestore.collection('usuario').doc(user.uid);
      final usernameRef = firestore.collection('usernames').doc(username);

      await firestore.runTransaction((transaction) async {
        final profileSnapshot = await transaction.get(profileRef);
        if (!profileSnapshot.exists) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'not-found',
            message: 'No se encontró el perfil para actualizar.',
          );
        }
        final oldUsername = normalizeUsername(
          profileSnapshot.data()?['username'] as String? ?? '',
        );
        final claimedUsername = await transaction.get(usernameRef);
        if (claimedUsername.exists &&
            claimedUsername.data()?['uid'] != user.uid) {
          throw StateError('Ese @usuario ya está en uso.');
        }

        DocumentSnapshot<Map<String, dynamic>>? oldUsernameSnapshot;
        if (oldUsername.isNotEmpty && oldUsername != username) {
          oldUsernameSnapshot = await transaction.get(
            firestore.collection('usernames').doc(oldUsername),
          );
        }

        if (oldUsernameSnapshot?.data()?['uid'] == user.uid) {
          transaction.delete(
            firestore.collection('usernames').doc(oldUsername),
          );
        }
        transaction.set(usernameRef, {'uid': user.uid, 'username': username});
        transaction.update(profileRef, {
          'username': username,
          'nombre': _nombreController.text.trim(),
          'apellido': _apellidoController.text.trim(),
          'biografia': _bioController.text.trim(),
          'carrera': _carreraController.text.trim(),
          'edad': edadInt ?? edadStr,
          'genero': _generoSeleccionado ?? '',
          'foto_perfil': finalUrl,
          'intereses': _selectedInterests.toList(),
          'pasatiempos': FieldValue.delete(),
          'ultima_actualizacion': FieldValue.serverTimestamp(),
        });
      });

      if (!mounted) return;

      if (widget.isNewUser) {
        Navigator.of(context).pushAndRemoveUntil(
          PageRouteBuilder(
            pageBuilder: (_, a, b) => const MainNavScreen(),
            transitionsBuilder: (_, anim, _, child) =>
                FadeTransition(opacity: anim, child: child),
            transitionDuration: const Duration(milliseconds: 400),
          ),
          (route) => false,
        );
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar: $e'),
            backgroundColor: Theme.of(context).colorScheme.primary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  double get _profileCompletion {
    final age = int.tryParse(_edadController.text.trim());
    final completed = [
      _nombreController.text.trim().isNotEmpty &&
          _apellidoController.text.trim().isNotEmpty,
      age != null && age >= 18 && age <= 99,
      _currentImageUrl?.isNotEmpty == true || _imageFile != null,
      _carreraController.text.trim().isNotEmpty,
      _bioController.text.trim().isNotEmpty,
      _generoSeleccionado != null,
      _selectedInterests.isNotEmpty,
    ];
    return completed.where((value) => value).length / completed.length;
  }

  String? _matchingInterest(String interest) {
    final normalized = normalizeProfileInterest(interest);
    for (final selected in _selectedInterests) {
      if (normalizeProfileInterest(selected) == normalized) return selected;
    }
    return null;
  }

  void _toggleInterest(String interest, bool selected) {
    final existing = _matchingInterest(interest);
    if (selected && existing != null) return;
    if (selected && _selectedInterests.length >= maxProfileInterests) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Puedes elegir hasta 8 intereses y pasatiempos.'),
        ),
      );
      return;
    }
    setState(() {
      if (selected) {
        _selectedInterests.add(interest);
      } else if (existing != null) {
        _selectedInterests.remove(existing);
      }
    });
  }

  void _addCustomInterest() {
    final interest = _customInterestController.text.trim();
    if (interest.isEmpty) return;
    if (interest.length > 30) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cada interés puede tener hasta 30 caracteres.'),
        ),
      );
      return;
    }
    if (_matchingInterest(interest) != null) {
      _customInterestController.clear();
      return;
    }
    if (_selectedInterests.length >= maxProfileInterests) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Puedes elegir hasta 8 intereses y pasatiempos.'),
        ),
      );
      return;
    }
    setState(() {
      _selectedInterests.add(interest);
      _customInterestController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(),
      body: Stack(
        children: [
          Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                if (widget.isNewUser) _buildWelcomeBanner(),
                _buildProfileProgress(),
                _buildSectionHeading(
                  'Lo básico',
                  'Estos datos ayudan a que tu perfil sea reconocible.',
                ),
                _buildImageEdit(),
                const SizedBox(height: 32),
                _buildTextField(
                  'Nombre',
                  _nombreController,
                  Icons.person_outline_rounded,
                ),
                _buildTextField(
                  'Apellido',
                  _apellidoController,
                  Icons.person_outline_rounded,
                ),
                _buildUsernameField(),
                _buildCareerField(),
                // ── Edad ──────────────────────────────────────────────────
                _buildEdadField(),
                // ── Género ────────────────────────────────────────────────
                _buildGeneroSection(),
                _buildSectionHeading(
                  'Sobre ti',
                  'Cuéntanos qué disfrutas y qué te gustaría encontrar.',
                ),
                const SizedBox(height: 18),
                _buildTextField(
                  'Biografía',
                  _bioController,
                  Icons.article_outlined,
                  maxLines: 3,
                  required: false,
                ),
                const SizedBox(height: 8),
                _buildInterestsSection(),
                const SizedBox(height: 16),
                _buildSaveButton(),
              ],
            ),
          ),
          if (_isSaving) _buildLoadingOverlay(),
        ],
      ),
    );
  }

  Widget _buildSectionHeading(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyLarge?.color,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileProgress() {
    final percent = (_profileCompletion * 100).round();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tu perfil está $percent% completo',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Icon(
                  percent >= 75
                      ? Icons.verified_rounded
                      : Icons.auto_awesome_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: _profileCompletion,
              minHeight: 7,
              borderRadius: BorderRadius.circular(8),
              backgroundColor: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest,
            ),
            const SizedBox(height: 8),
            Text(
              'Agregar intereses y una foto ayuda a mejorar tus recomendaciones.',
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyMedium?.color,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────────
  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      elevation: 0,
      automaticallyImplyLeading: false,
      leading: widget.isNewUser
          ? null
          : IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
      title: Text(
        widget.isNewUser ? 'COMPLETA TU PERFIL' : 'EDITAR PERFIL',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 2,
        ),
      ),
      centerTitle: true,
    );
  }

  // ── Banner de bienvenida ───────────────────────────────────────────────────
  Widget _buildWelcomeBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
            Theme.of(context).colorScheme.secondary.withValues(alpha: 0.10),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          const Text('👋', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '¡Bienvenido a Lince!',
                  style: TextStyle(
                    color: Theme.of(context).textTheme.bodyLarge?.color,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Cuéntanos un poco sobre ti para encontrar tu mejor match.',
                  style: TextStyle(
                    color: Theme.of(context).textTheme.bodyMedium?.color,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Avatar ─────────────────────────────────────────────────────────────────
  Widget _buildImageEdit() {
    return Center(
      child: Stack(
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.secondary,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.4),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            padding: const EdgeInsets.all(3),
            child: ClipOval(
              child: _imageFile != null
                  ? Image.file(_imageFile!, fit: BoxFit.cover)
                  : (_currentImageUrl != null && _currentImageUrl!.isNotEmpty
                        ? Image.network(_currentImageUrl!, fit: BoxFit.cover)
                        : Container(
                            color: Theme.of(
                              context,
                            ).inputDecorationTheme.fillColor,
                            child: const Icon(
                              Icons.person_rounded,
                              size: 60,
                              color: Color(0xFF444444),
                            ),
                          )),
            ),
          ),
          Positioned(
            bottom: 0,
            right: 0,
            child: GestureDetector(
              onTap: _pickImage,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.primary,
                      Theme.of(context).colorScheme.secondary,
                    ],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Campo de texto genérico ────────────────────────────────────────────────
  Widget _buildTextField(
    String label,
    TextEditingController controller,
    IconData icon, {
    int maxLines = 1,
    bool required = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: controller,
            maxLines: maxLines,
            onChanged: (_) => setState(() {}),
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyLarge?.color,
              fontSize: 15,
            ),
            decoration: InputDecoration(
              prefixIcon: Icon(
                icon,
                color: Theme.of(context).textTheme.bodyMedium?.color,
                size: 20,
              ),
              filled: true,
              fillColor: Theme.of(context).inputDecorationTheme.fillColor,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFF2E2E2E)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 1.5,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 1.5,
                ),
              ),
              errorStyle: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontSize: 12,
              ),
            ),
            validator: (v) => required && (v == null || v.trim().isEmpty)
                ? 'Campo obligatorio'
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildCareerField() {
    final legacyCareer =
        _selectedCareer.isNotEmpty &&
            !campusCareerOptions.contains(_selectedCareer)
        ? _selectedCareer
        : null;
    final options = [
      const DropdownMenuItem<String>(
        value: '',
        child: Text('Prefiero no especificar'),
      ),
      ...campusCareerOptions.map(
        (career) =>
            DropdownMenuItem<String>(value: career, child: Text(career)),
      ),
      if (legacyCareer != null)
        DropdownMenuItem<String>(
          value: legacyCareer,
          child: Text(legacyCareer),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Carrera o área de estudio',
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _selectedCareer,
            isExpanded: true,
            decoration: InputDecoration(
              prefixIcon: Icon(
                Icons.school_outlined,
                color: Theme.of(context).textTheme.bodyMedium?.color,
                size: 20,
              ),
              filled: true,
              fillColor: Theme.of(context).inputDecorationTheme.fillColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFF2E2E2E)),
              ),
            ),
            items: options,
            onChanged: (career) {
              if (career == null) return;
              setState(() {
                _selectedCareer = career;
                _carreraController.text = career;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildUsernameField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nombre de usuario',
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _usernameController,
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyLarge?.color,
              fontSize: 15,
            ),
            decoration: InputDecoration(
              prefixText: '@',
              prefixIcon: Icon(
                Icons.alternate_email_rounded,
                color: Theme.of(context).textTheme.bodyMedium?.color,
                size: 20,
              ),
              hintText: 'tu_usuario',
              helperText: '3–20 letras, números o guion bajo.',
              filled: true,
              fillColor: Theme.of(context).inputDecorationTheme.fillColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFF2E2E2E)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 1.5,
                ),
              ),
            ),
            validator: (value) => isValidUsername(value ?? '')
                ? null
                : 'Usa de 3 a 20 letras, números o guiones bajos.',
          ),
        ],
      ),
    );
  }

  // ── Campo edad ─────────────────────────────────────────────────────────────
  Widget _buildEdadField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Edad',
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _edadController,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyLarge?.color,
              fontSize: 15,
            ),
            decoration: InputDecoration(
              prefixIcon: Icon(
                Icons.cake_outlined,
                color: Theme.of(context).textTheme.bodyMedium?.color,
                size: 20,
              ),
              hintText: 'Ej. 21',
              hintStyle: const TextStyle(
                color: Color(0xFF555555),
                fontSize: 15,
              ),
              filled: true,
              fillColor: Theme.of(context).inputDecorationTheme.fillColor,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: Color(0xFF2E2E2E)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 1.5,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 1.5,
                ),
              ),
              errorStyle: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontSize: 12,
              ),
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Campo obligatorio';
              final age = int.tryParse(v);
              if (age == null || age < 18 || age > 99) {
                return 'Ingresa una edad válida (18-99)';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }

  // ── Selector de género ─────────────────────────────────────────────────────
  Widget _buildGeneroSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ShaderMask(
              shaderCallback: (b) => LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.secondary,
                ],
              ).createShader(b),
              child: Text(
                'GÉNERO',
                style: TextStyle(
                  color: Theme.of(context).textTheme.bodyLarge?.color,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Opcional. Puedes dejarlo sin especificar.',
          style: TextStyle(
            color: Theme.of(context).textTheme.bodyMedium?.color,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: _generos.map((g) {
            final seleccionado = _generoSeleccionado == g['valor'];
            return GestureDetector(
              onTap: () =>
                  setState(() => _generoSeleccionado = g['valor'] as String),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: seleccionado
                      ? LinearGradient(
                          colors: [
                            Theme.of(context).colorScheme.primary,
                            Theme.of(context).colorScheme.secondary,
                          ],
                        )
                      : null,
                  color: seleccionado
                      ? null
                      : Theme.of(context).inputDecorationTheme.fillColor,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: seleccionado
                        ? Colors.transparent
                        : const Color(0xFF3A3A3A),
                  ),
                  boxShadow: seleccionado
                      ? [
                          BoxShadow(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(g['emoji']!, style: const TextStyle(fontSize: 16)),
                    const SizedBox(width: 6),
                    Text(
                      g['label']!,
                      style: TextStyle(
                        color: seleccionado
                            ? Colors.white
                            : Theme.of(context).textTheme.bodyMedium?.color,
                        fontSize: 13,
                        fontWeight: seleccionado
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    if (seleccionado) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                    ],
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildInterestsSection() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.interests_outlined, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              'INTERESES Y PASATIEMPOS',
              style: TextStyle(
                color: theme.textTheme.bodyLarge?.color,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.8,
              ),
            ),
            const Spacer(),
            Text(
              '${_selectedInterests.length}/$maxProfileInterests',
              style: TextStyle(color: theme.textTheme.bodyMedium?.color),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Elige hasta $maxProfileInterests cosas que disfrutas; también puedes agregar una propia.',
          style: TextStyle(
            color: theme.textTheme.bodyMedium?.color,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: profileInterestOptions.map((interest) {
            final selected = _matchingInterest(interest) != null;
            return FilterChip(
              label: Text(interest),
              selected: selected,
              onSelected: (value) => _toggleInterest(interest, value),
              avatar: selected ? const Icon(Icons.check, size: 16) : null,
            );
          }).toList(),
        ),
        if (_selectedInterests.any(
          (interest) => !profileInterestOptions.any(
            (option) =>
                normalizeProfileInterest(option) ==
                normalizeProfileInterest(interest),
          ),
        )) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _selectedInterests
                .where(
                  (interest) => !profileInterestOptions.any(
                    (option) =>
                        normalizeProfileInterest(option) ==
                        normalizeProfileInterest(interest),
                  ),
                )
                .map(
                  (interest) => InputChip(
                    label: Text(interest),
                    onDeleted: () => _toggleInterest(interest, false),
                  ),
                )
                .toList(),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customInterestController,
                maxLength: 30,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Agregar otro interés o pasatiempo',
                  counterText: '',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _addCustomInterest(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Agregar interés o pasatiempo',
              onPressed: _addCustomInterest,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      ],
    );
  }

  // ── Botón guardar ──────────────────────────────────────────────────────────
  Widget _buildSaveButton() {
    return Container(
      width: double.infinity,
      height: 54,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).colorScheme.primary,
            Theme.of(context).colorScheme.secondary,
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(
              context,
            ).colorScheme.primary.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: _isSaving ? null : _saveChanges,
          borderRadius: BorderRadius.circular(16),
          child: Center(
            child: Text(
              widget.isNewUser ? 'Comenzar →' : 'Guardar cambios',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Overlay de carga ───────────────────────────────────────────────────────
  Widget _buildLoadingOverlay() {
    return Container(
      color: Colors.black.withValues(alpha: 0.85),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation(
                  Theme.of(context).colorScheme.primary,
                ),
              ),
              SizedBox(height: 18),
              Text(
                'Guardando cambios...',
                style: TextStyle(
                  color: Theme.of(context).textTheme.bodyMedium?.color,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
