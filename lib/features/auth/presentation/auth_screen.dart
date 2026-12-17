import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../../core/widgets/privacy_screen.dart';
import '../data/auth_repository.dart';

/// Validadores centralizados de registro e inicio de sesión (testeables unitariamente).
class AuthValidators {
  static final RegExp emailRegex =
      RegExp(r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$');
  static final RegExp nameAllowedRegex = RegExp(r"^[a-zA-ZÀ-ÿñÑ0-9 '\-_]+$");
  static final RegExp letterRegex = RegExp(r'[a-zA-ZÀ-ÿñÑ]');
  static final RegExp digitRegex = RegExp(r'[0-9]');
  static final RegExp urlHintRegex =
      RegExp(r'(https?:|www\.|\.com\b|\.net\b|\.org\b)', caseSensitive: false);

  static String? validateName(String? value, AppStrings s) {
    final clean = (value ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) {
      return s.tr('Ingresa tu nombre', 'Enter your name');
    }
    if (clean.length < 2 || clean.length > 24) {
      return s.tr('Entre 2 y 24 caracteres', 'Between 2 and 24 characters');
    }
    if (!nameAllowedRegex.hasMatch(clean) || urlHintRegex.hasMatch(clean)) {
      return s.tr(
        'Usa solo letras, números o espacios',
        'Use only letters, numbers, or spaces',
      );
    }
    if (letterRegex.allMatches(clean).length < 2) {
      return s.tr(
        'Incluye al menos 2 letras en tu nombre',
        'Include at least 2 letters in your name',
      );
    }
    return null;
  }

  static String? validateAge(String? value, AppStrings s) {
    final clean = (value ?? '').trim();
    if (clean.isEmpty) {
      return s.tr('Ingresa tu edad', 'Enter your age');
    }
    final num = int.tryParse(clean);
    if (num == null || num < 13 || num > 110) {
      return s.tr('Edad entre 13 y 110 años', 'Age must be between 13 and 110');
    }
    return null;
  }

  static String? validateEmail(String? value, AppStrings s) {
    final clean = (value ?? '').trim().toLowerCase();
    if (clean.isEmpty) {
      return s.tr('Ingresa tu correo', 'Enter your email');
    }
    if (clean.length > 80 ||
        clean.contains('..') ||
        clean.startsWith('.') ||
        !emailRegex.hasMatch(clean)) {
      return s.tr('Formato de correo no válido', 'Invalid email format');
    }
    return null;
  }

  static String? validatePassword(String? value, AppStrings s, {required bool isRegister}) {
    final raw = value ?? '';
    if (raw.isEmpty) {
      return s.tr('Ingresa tu contraseña', 'Enter your password');
    }
    if (raw.trim() != raw) {
      return s.tr(
        'Sin espacios al inicio ni al final',
        'No leading or trailing spaces',
      );
    }
    if (raw.length < 6 || raw.length > 40) {
      return s.tr('Entre 6 y 40 caracteres', 'Between 6 and 40 characters');
    }
    if (isRegister && (!letterRegex.hasMatch(raw) || !digitRegex.hasMatch(raw))) {
      return s.tr(
        'Incluye al menos una letra y un número',
        'Include at least one letter and one number',
      );
    }
    return null;
  }

  static String? validateConfirmPassword(
    String? value,
    String password,
    AppStrings s,
  ) {
    if ((value ?? '') != password) {
      return s.tr('Las contraseñas no coinciden', 'Passwords do not match');
    }
    return null;
  }
}

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();

  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _nameController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  String _parseAuthError(Object error, AppStrings s) {
    final str = error.toString().toLowerCase();
    if (str.contains('invalid-credential') ||
        str.contains('wrong-password') ||
        str.contains('user-not-found')) {
      return s.tr(
        'El correo o la contraseña no coinciden. Verifica tus datos.',
        'Email or password is incorrect. Please check your credentials.',
      );
    }
    if (str.contains('email-already-in-use')) {
      return s.tr(
        'Este correo ya tiene una cuenta creada. Intenta iniciar sesión.',
        'This email is already registered. Try signing in instead.',
      );
    }
    if (str.contains('account-exists-with-different-credential')) {
      return s.tr(
        'Este correo ya está vinculado con otro método de acceso.',
        'This email is already linked with another sign-in method.',
      );
    }
    if (str.contains('invalid-email')) {
      return s.tr(
        'El formato del correo electrónico no es válido.',
        'Please enter a valid email address.',
      );
    }
    if (str.contains('weak-password')) {
      return s.tr(
        'La contraseña debe tener al menos 6 caracteres con letras y números.',
        'Password must be at least 6 characters with letters and numbers.',
      );
    }
    if (str.contains('too-many-requests')) {
      return s.tr(
        'Demasiados intentos seguidos. Espera un momento e intenta de nuevo.',
        'Too many attempts. Please wait a moment and try again.',
      );
    }
    if (str.contains('user-disabled')) {
      return s.tr(
        'Esta cuenta se encuentra deshabilitada.',
        'This account has been disabled.',
      );
    }
    if (str.contains('unauthorized-domain')) {
      return s.tr(
        'Dominio no autorizado para Google en Firebase.',
        'This domain is not authorized for Google Sign-In in Firebase.',
      );
    }
    if (str.contains('operation-not-allowed')) {
      return s.tr(
        'El acceso con Google no está habilitado en el servidor.',
        'Google Sign-In is not enabled on the server.',
      );
    }
    if (str.contains('network') || str.contains('socket') || str.contains('timeout')) {
      return s.tr(
        'No se pudo conectar. Comprueba tu conexión a internet.',
        'Could not connect. Please check your internet connection.',
      );
    }
    if (str.contains('popup-closed-by-user') ||
        str.contains('canceled') ||
        str.contains('cancelled')) {
      return s.tr('Inicio con Google cancelado.', 'Google sign-in cancelled.');
    }
    if (str.contains('sign_in_failed') || str.contains('apiexception: 10')) {
      return s.tr(
        'No se pudo validar el acceso con Google en este dispositivo.',
        'Could not verify Google Sign-In on this device.',
      );
    }
    return s.tr(
      'Hubo un detalle con tus datos. Revisa e intenta de nuevo.',
      'Something went wrong with your details. Please try again.',
    );
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;
    final s = ref.read(appStringsProvider);

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authRepo = ref.read(authRepositoryProvider);
      if (_isRegister) {
        final age = int.tryParse(_ageController.text.trim()) ?? 18;
        await authRepo.registerWithEmail(
          email: _emailController.text.trim().toLowerCase(),
          password: _passwordController.text,
          name: _nameController.text.trim().replaceAll(RegExp(r'\s+'), ' '),
          age: age,
        );
      } else {
        await authRepo.signIn(
          email: _emailController.text.trim().toLowerCase(),
          password: _passwordController.text,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = _parseAuthError(e, s);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _signInGoogle() async {
    if (_isLoading) return;
    final s = ref.read(appStringsProvider);
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authRepo = ref.read(authRepositoryProvider);
      await authRepo.signInWithGoogle();
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = _parseAuthError(e, s);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28.0, vertical: 20.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Selector rápido de idioma ES / EN en la esquina superior
                    Align(
                      alignment: Alignment.centerRight,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => ref.read(appLanguageProvider.notifier).setLanguage(
                              s.isEn ? AppLanguage.es : AppLanguage.en,
                            ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: GarabuTheme.warmSand),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.language_rounded,
                                  size: 15, color: GarabuTheme.primaryBrown),
                              const SizedBox(width: 5),
                              Text(
                                s.isEn ? 'EN' : 'ES',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: GarabuTheme.deepEspresso,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),

                    const Text(
                      'Garabu',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w700,
                        color: GarabuTheme.deepEspresso,
                        letterSpacing: -1.0,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.slogan,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w400,
                        fontStyle: FontStyle.italic,
                        color: GarabuTheme.primaryBrown,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 22),

                    // Pestañas claras: Iniciar sesión / Crear cuenta
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: GarabuTheme.warmSand.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: _isLoading
                                  ? null
                                  : () => setState(() {
                                        _isRegister = false;
                                        _errorMessage = null;
                                      }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: !_isRegister ? Colors.white : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: !_isRegister
                                      ? [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.06),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Text(
                                  s.signIn,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: !_isRegister
                                        ? GarabuTheme.deepEspresso
                                        : GarabuTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: _isLoading
                                  ? null
                                  : () => setState(() {
                                        _isRegister = true;
                                        _errorMessage = null;
                                      }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: _isRegister ? Colors.white : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: _isRegister
                                      ? [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.06),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Text(
                                  s.createAccount,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: _isRegister
                                        ? GarabuTheme.deepEspresso
                                        : GarabuTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFFFD54F)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline_rounded,
                                size: 20, color: Color(0xFFE65100)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: Color(0xFFBF360C),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (_isRegister) ...[
                      TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        maxLength: 24,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(24),
                        ],
                        decoration: InputDecoration(
                          labelText: s.nameLabel,
                          hintText: s.nameHint,
                          counterText: '',
                          prefixIcon: const Icon(Icons.person_outline,
                              color: GarabuTheme.primaryBrown),
                        ),
                        validator: (v) => AuthValidators.validateName(v, s),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _ageController,
                        keyboardType: TextInputType.number,
                        maxLength: 3,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        decoration: InputDecoration(
                          labelText: s.ageLabel,
                          hintText: s.ageHint,
                          counterText: '',
                          prefixIcon:
                              const Icon(Icons.cake_outlined, color: GarabuTheme.primaryBrown),
                        ),
                        validator: (v) => AuthValidators.validateAge(v, s),
                      ),
                      const SizedBox(height: 14),
                    ],

                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      maxLength: 80,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(80),
                        FilteringTextInputFormatter.deny(RegExp(r'\s')),
                      ],
                      decoration: InputDecoration(
                        labelText: s.emailLabel,
                        hintText: s.tr('tu@correo.com', 'you@email.com'),
                        counterText: '',
                        prefixIcon:
                            const Icon(Icons.mail_outline, color: GarabuTheme.primaryBrown),
                      ),
                      validator: (v) => AuthValidators.validateEmail(v, s),
                    ),
                    const SizedBox(height: 14),

                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      maxLength: 40,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(40),
                      ],
                      decoration: InputDecoration(
                        labelText: s.passwordLabel,
                        hintText: '••••••••',
                        counterText: '',
                        prefixIcon:
                            const Icon(Icons.lock_outline, color: GarabuTheme.primaryBrown),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: GarabuTheme.textSecondary,
                            size: 20,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      validator: (v) =>
                          AuthValidators.validatePassword(v, s, isRegister: _isRegister),
                    ),
                    if (_isRegister) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _obscurePassword,
                        maxLength: 40,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(40),
                        ],
                        decoration: InputDecoration(
                          labelText: s.tr('Confirmar contraseña', 'Confirm password'),
                          hintText: '••••••••',
                          counterText: '',
                          prefixIcon: const Icon(
                            Icons.lock_reset_outlined,
                            color: GarabuTheme.primaryBrown,
                          ),
                        ),
                        validator: (v) => AuthValidators.validateConfirmPassword(
                          v,
                          _passwordController.text,
                          s,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),

                    ElevatedButton(
                      onPressed: _isLoading ? null : _submit,
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(_isRegister ? s.startStory : s.signIn),
                    ),
                    const SizedBox(height: 14),

                    Row(
                      children: [
                        const Expanded(child: Divider(color: GarabuTheme.warmSand)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            s.orAlso,
                            style: const TextStyle(
                              color: GarabuTheme.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const Expanded(child: Divider(color: GarabuTheme.warmSand)),
                      ],
                    ),
                    const SizedBox(height: 14),

                    OutlinedButton(
                      onPressed: _isLoading ? null : _signInGoogle,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: GarabuTheme.warmSand, width: 1.5),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF4285F4),
                            ),
                            child: const Center(
                              child: Text(
                                'G',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            s.continueWithGoogle,
                            style: const TextStyle(
                              color: GarabuTheme.deepEspresso,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
                      ),
                      child: Text(
                        s.privacyLink,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
