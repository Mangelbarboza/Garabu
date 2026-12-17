import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_strings.dart';

const garabuPrivacyText = '''Garabu — Política de privacidad
Tropic Code · Actualizada el 16 de diciembre de 2026
Contacto: Angelbarbozareyes29@gmail.com

Garabu es un juego de mascota virtual para personas de 13 años en adelante (16 años en regiones donde la ley exija mayor edad de consentimiento digital). Es gratuito y no muestra anuncios de terceros.

Datos y finalidad
Para crear y mantener tu cuenta usamos tu nombre o alias, correo electrónico, edad e identificador de usuario. Firebase Authentication gestiona las credenciales. Si eliges Google, recibimos los datos básicos de cuenta que autorices (nombre y correo).
Guardamos en Cloud Firestore la sala compartida o individual, códigos de invitación, dibujos de mascota, prendas, frutas y fondos, nombres, frases, cartas, notitas de widget, respuestas de minijuegos, puntuaciones, inventario, rachas y actividad. Estos datos permiten sincronizar la experiencia entre dispositivos y con tu pareja o visita temporal. Evita escribir datos personales sensibles en cartas, dibujos, chat o respuestas.

Servicios en tiempo real y terceros
• Google Firebase (Authentication y Cloud Firestore): almacenamiento y sincronización cifrados en tránsito.
• Servidor del Parquecito Comunal (Render, WebSocket TLS): retransmite en memoria tu posición, mensajes de chat temporales y duelos en vivo mientras estás dentro del parque; estos mensajes de chat no se guardan de forma permanente.
• Conexiones P2P (WebRTC / STUN-TURN): se usan para minijuegos en vivo de baja latencia entre jugadores.
No vendemos tus datos ni los usamos para publicidad. La aplicación no solicita acceso a ubicación, contactos, cámara ni micrófono.

Conservación y eliminación
Los datos permanecen mientras la cuenta esté activa. Desde Ajustes > Eliminar Cuenta puedes eliminar tu perfil y credenciales en cualquier momento (una sesión antigua puede pedir iniciar sesión de nuevo). Los contenidos compartidos en una sala pueden seguir visibles para la otra persona.
También puedes solicitar la eliminación de tu cuenta y datos escribiendo desde tu correo registrado a Angelbarbozareyes29@gmail.com con el asunto «Eliminar cuenta Garabu».

Tus opciones
Puedes editar los contenidos de tu mascota, cerrar sesión, desactivar notificaciones locales y solicitar acceso, corrección o eliminación escribiendo al correo de contacto. Garabu no está dirigida a menores de 13 años.
''';

const garabuPrivacyTextEn = '''Garabu — Privacy Policy
Tropic Code · Updated December 16, 2026
Contact: Angelbarbozareyes29@gmail.com

Garabu is a virtual pet app for users aged 13 and older (16+ where required by local digital consent laws). It is free to play and contains no third-party ads.

Data & Purpose
To create and maintain your account we collect your display name/alias, email address, age, and user ID via Firebase Authentication. If you sign in with Google, we receive the basic profile details you authorize (name and email).
We store your solo or couple room, invite codes, pet/garment/fruit/background drawings, phrases, letters, widget notes, minigame answers, scores, inventory, streaks, and activity timestamps in Cloud Firestore so your pet stays synced across devices. Avoid sharing sensitive personal information in drawings, letters, or chat.

Real-Time & Third-Party Services
• Google Firebase (Authentication & Cloud Firestore): encrypted-in-transit auth and database storage.
• Communal Park Server (Render, TLS WebSocket): relays in-memory pet movement, temporary chat bubbles, and live duels while you are inside the park; park chat is ephemeral and not stored permanently.
• Peer-to-Peer Connections (WebRTC / STUN-TURN): used for low-latency live minigames.
We never sell your data or use it for advertising. Garabu does not request access to your location, contacts, camera, or microphone.

Retention & Account Deletion
Your data remains stored while your account is active. You can delete your account anytime inside Settings > Delete Account (older sessions may require signing in again). Shared room items may remain accessible to your linked partner.
You may also request account and data deletion by emailing Angelbarbozareyes29@gmail.com from your registered address with the subject "Delete Garabu Account".

Your Choices
You can edit pet content, disable local notifications, sign out, or request data access/deletion via our contact email. Garabu is not directed to children under 13.
''';

class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.tr('Privacidad y datos', 'Privacy & Data'),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: SelectableText(
          s.isEn ? garabuPrivacyTextEn : garabuPrivacyText,
          style: const TextStyle(fontSize: 15, height: 1.5),
        ),
      ),
    );
  }
}
