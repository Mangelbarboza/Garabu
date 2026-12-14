import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../../core/widgets/privacy_screen.dart';
import '../data/auth_repository.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();

  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _nameAllowedRegex = RegExp(r"^[a-zA-ZÀ-ÿñÑ0-9 '\-_]+$");
  static final RegExp _hasLetterRegex = RegExp(r'[a-zA-ZÀ-ÿñÑ]');
  static final RegExp _hasDigitRegex = RegExp(r'[0-9]');

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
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
    if (str.contains('network') || str.contains('socket') || str.contains('timeout')) {
      return s.tr(
        'No se pudo conectar. Comprueba tu conexión a internet.',
        'Could not connect. Please check your internet connection.',
      );
    }
    if (str.contains('popup-closed-by-user')) {
      return s.tr('Inicio con Google cancelado.', 'Google sign-in cancelled.');
    }
    return s.tr(
      'Hubo un detalle con tus datos. Revisa e intenta de nuevo.',
      'Something went wrong with your details. Please try again.',
    );
  }

  Future<void> _submit() async {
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
          email: _emailController.text.trim(),
          password: _passwordController.text,
          name: _nameController.text.trim(),
          age: age,
        );
      } else {
        await authRepo.signIn(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      }
    } catch (e) {
      setState(() {
        _errorMessage = _parseAuthError(e, s);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _signInGoogle() async {
    final s = ref.read(appStringsProvider);
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authRepo = ref.read(authRepositoryProvider);
      await authRepo.signInWithGoogle();
    } catch (e) {
      setState(() {
        _errorMessage = _parseAuthError(e, s);
      });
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
                              onTap: () => setState(() {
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
                              onTap: () => setState(() {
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
                        validator: (v) {
                          final clean = (v ?? '').trim();
                          if (clean.isEmpty) {
                            return s.tr('Ingresa tu nombre', 'Enter your name');
                          }
                          if (clean.length < 2) {
                            return s.tr('Mínimo 2 caracteres', 'At least 2 characters');
                          }
                          if (!_nameAllowedRegex.hasMatch(clean)) {
                            return s.tr(
                              'Usa solo letras, números o espacios',
                              'Use only letters, numbers, or spaces',
                            );
                          }
                          return null;
                        },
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
                        validator: (v) {
                          final clean = (v ?? '').trim();
                          if (clean.isEmpty) {
                            return s.tr('Ingresa tu edad', 'Enter your age');
                          }
                          final num = int.tryParse(clean);
                          if (num == null || num < 8 || num > 110) {
                            return s.tr('Edad entre 8 y 110 años', 'Age must be between 8 and 110');
                          }
                          return null;
                        },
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
                        hintText: 'tu@correo.com',
                        counterText: '',
                        prefixIcon:
                            const Icon(Icons.mail_outline, color: GarabuTheme.primaryBrown),
                      ),
                      validator: (v) {
                        final clean = (v ?? '').trim();
                        if (clean.isEmpty) {
                          return s.tr('Ingresa tu correo', 'Enter your email');
                        }
                        if (!_emailRegex.hasMatch(clean)) {
                          return s.tr('Formato de correo no válido', 'Invalid email format');
                        }
                        return null;
                      },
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
                      validator: (v) {
                        final raw = v ?? '';
                        if (raw.isEmpty) {
                          return s.tr('Ingresa tu contraseña', 'Enter your password');
                        }
                        if (raw.length < 6) {
                          return s.tr('Mínimo 6 caracteres', 'At least 6 characters');
                        }
                        if (_isRegister &&
                            (!_hasLetterRegex.hasMatch(raw) || !_hasDigitRegex.hasMatch(raw))) {
                          return s.tr(
                            'Incluye al menos una letra y un número',
                            'Include at least one letter and one number',
                          );
                        }
                        return null;
                      },
                    ),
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
