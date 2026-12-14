import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguage { es, en }

const _kLangPrefKey = 'garabu_app_language_v1';

class AppLanguageNotifier extends StateNotifier<AppLanguage> {
  AppLanguageNotifier() : super(AppLanguage.es) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kLangPrefKey);
      if (saved == 'en') {
        state = AppLanguage.en;
      } else if (saved == 'es') {
        state = AppLanguage.es;
      }
    } catch (_) {}
  }

  Future<void> setLanguage(AppLanguage lang) async {
    if (state == lang) return;
    state = lang;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLangPrefKey, lang.name);
    } catch (_) {}
  }
}

final appLanguageProvider =
    StateNotifierProvider<AppLanguageNotifier, AppLanguage>((ref) {
  return AppLanguageNotifier();
});

final appStringsProvider = Provider<AppStrings>((ref) {
  return AppStrings(ref.watch(appLanguageProvider));
});

/// Traducciones idiomáticas naturales ES ↔ EN (cambio inmediato sin reiniciar la app).
class AppStrings {
  final AppLanguage lang;
  const AppStrings(this.lang);

  bool get isEn => lang == AppLanguage.en;
  Locale get locale => isEn ? const Locale('en') : const Locale('es');

  /// Traductor directo para cualquier texto puntual de la interfaz.
  String tr(String es, String en) => isEn ? en : es;

  // --- Generales ---
  String get back => tr('Volver', 'Back');
  String get cancel => tr('Cancelar', 'Cancel');
  String get save => tr('Guardar', 'Save');
  String get close => tr('Cerrar', 'Close');
  String get accept => tr('Aceptar', 'Accept');
  String get reject => tr('Rechazar', 'Decline');
  String get comingSoon => tr('Muy pronto', 'Coming soon');

  // --- Auth ---
  String get slogan => tr('Crear, cuidar y crecer', 'Create, care & grow');
  String get signIn => tr('Iniciar sesión', 'Sign in');
  String get createAccount => tr('Crear cuenta', 'Create account');
  String get nameLabel => tr('Nombre', 'Name');
  String get nameHint => tr('¿Cómo te llamas?', 'What should we call you?');
  String get ageLabel => tr('Edad', 'Age');
  String get ageHint => tr('Tu edad', 'Your age');
  String get emailLabel => tr('Correo electrónico', 'Email');
  String get passwordLabel => tr('Contraseña', 'Password');
  String get startStory => tr('Empezar nuestra historia', 'Start our story');
  String get privacyLink => tr('Privacidad y eliminación de datos', 'Privacy & data deletion');
  String get orAlso => tr('o también', 'or');
  String get continueWithGoogle => tr('Continuar con Google', 'Continue with Google');

  // --- Dashboard ---
  String get food => tr('Comida', 'Food');
  String get shop => tr('Tienda', 'Shop');
  String get closet => tr('Clóset', 'Wardrobe');
  String get mailbox => tr('Buzón', 'Mailbox');
  String get background => tr('Fondo', 'Backdrop');
  String get games => tr('Juegos', 'Games');
  String get park => tr('Parque', 'Park');
  String get hunger => tr('Hambre', 'Hunger');
  String get thirst => tr('Sed', 'Thirst');
  String get energy => tr('Energía', 'Energy');
  String get mood => tr('Ánimo', 'Mood');
  String get levelShort => tr('Nvl.', 'Lv.');

  // --- Ajustes ---
  String get settings => tr('Ajustes', 'Settings');
  String get language => tr('Idioma', 'Language');
  String get volumeAndSound => tr('Volumen y Sonido', 'Volume & Sound');
  String get backgroundMusic => tr('Música de fondo', 'Background music');
  String get soundEffects => tr('Efectos de sonido', 'Sound effects');
  String get subtleVibration => tr('Vibración sutil', 'Subtle haptics');
  String get notifications => tr('Notificaciones', 'Notifications');
  String get sleep => tr('Sueño', 'Sleep');
  String get boredomAffection => tr('Aburrimiento / Cariño', 'Boredom / Affection');
  String get mailboxLetters => tr('Cartas del buzón', 'Mailbox letters');
  String get coupleGames => tr('Juegos en pareja', 'Couple games');
  String get partnerActivity => tr('Actividad de tu pareja', 'Partner activity');
  String get communalPark => tr('Parquecito Comunal', 'Communal Park');
  String get chatBubbleColor => tr('Color de tu burbuja de chat', 'Your chat bubble color');
  String get homeWidget => tr('Widget de inicio', 'Home widget');
  String get addHomeWidget => tr('Agregar widget a la pantalla', 'Add widget to home screen');
  String get accountAndSecurity => tr('Cuenta y Seguridad', 'Account & Security');
  String get signOut => tr('Cerrar Sesión', 'Sign Out');
  String get deleteAccount => tr('Eliminar Cuenta', 'Delete Account');

  // --- Parque, Retos, Concurso de Moda y Amigos ---
  String get fashionContest => tr('Concurso de moda', 'Fashion Contest');
  String get together => tr('Juntos', 'Together');
  String get saySomethingPark => tr('Di algo en el parque...', 'Say something in the park...');
  String get editQuickPhrases => tr('Mensajes rápidos', 'Quick messages');
  String get challenge => tr('Retar', 'Challenge');
  String get respondChallenge => tr('Responder reto', 'Respond to duel');
  String get challengingYou => tr('Te está retando', 'Challenging you');
  String get returnToPark => tr('Volver al parquecito', 'Back to Park');
  String get returningToPark => tr('Volviendo al parquecito...', 'Returning to Park...');
  String get spectatorMode => tr('Modo espectador', 'Spectator mode');
  String get friends => tr('Amigos', 'Friends');
  String get addFriend => tr('Agregar amigo', 'Add friend');
  String get friendRequestSent => tr('Solicitud enviada', 'Request sent');
  String get alreadyFriends => tr('Son amigos', 'Friends');
  String get removeFriend => tr('Eliminar amigo', 'Remove friend');
  String get remove => tr('Eliminar', 'Remove');
  String get joinParkRoom => tr('Unirse', 'Join');
  String get inParkNow => tr('En el parque', 'In the park');
  String get offlineLabel => tr('Desconectado', 'Offline');

  // --- Tienda / Monedas ---
  String get getCoins => tr('Conseguir monedas', 'Get coins');
  String get coinsComingSoon => tr(
        'La compra de monedas estará disponible muy pronto en Google Play.',
        'Coin packs will be available very soon on Google Play.',
      );
}
