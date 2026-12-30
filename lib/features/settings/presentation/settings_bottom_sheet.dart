import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/home_widget_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../../core/widgets/privacy_screen.dart';
import '../../../main.dart';
import '../../auth/data/auth_repository.dart';
import '../../lobby/data/lobby_repository.dart';
import '../../lobby/domain/couple_model.dart';
import '../../pet/domain/pet_model.dart';
import '../data/audio_settings_provider.dart';
import '../data/notification_settings_provider.dart';
import '../data/park_chat_color_provider.dart';

class SettingsBottomSheet extends ConsumerWidget {
  final CoupleModel? couple;
  final PetModel? pet;

  const SettingsBottomSheet({
    super.key,
    this.couple,
    this.pet,
  });

  static void show({
    required BuildContext context,
    CoupleModel? couple,
    PetModel? pet,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SettingsBottomSheet(couple: couple, pet: pet),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audioSettings = ref.watch(audioSettingsProvider);
    final audioNotifier = ref.read(audioSettingsProvider.notifier);
    final notifSettings = ref.watch(notificationSettingsProvider);
    final notifNotifier = ref.read(notificationSettingsProvider.notifier);
    final currentUser = ref.watch(currentUserProvider);
    final s = ref.watch(appStringsProvider);
    final currentLang = ref.watch(appLanguageProvider);
    final liveCouple = couple != null
        ? (ref.watch(currentCoupleProvider(couple!.id)).value ?? couple!)
        : null;

    void resyncVitalNotifications(NotificationSettings updated) {
      if (pet != null) {
        ref.read(notificationServiceProvider).syncPetVitalNotifications(
              pet: pet!,
              settings: updated,
            );
      }
    }

    final myUid = currentUser?.id;
    final isGuest = liveCouple != null && liveCouple.isGuestVisitor(myUid);
    final savedBubbleColor = ref.watch(parkChatColorProvider);
    final amUser1 = liveCouple == null || myUid == null || myUid == liveCouple.user1Id;
    final activeBubbleColor = resolveParkBubbleColor(
      savedColor: savedBubbleColor,
      isUser1: amUser1,
    );

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: GarabuTheme.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 12,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: GarabuTheme.warmSand,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Encabezado
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: GarabuTheme.warmSand.withValues(alpha: 0.35),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.settings_rounded,
                    color: GarabuTheme.primaryBrown,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.settings,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: GarabuTheme.deepEspresso,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ==========================================
            // SECCIÓN 0: IDIOMA (CAMBIO INSTANTÁNEO)
            // ==========================================
            _buildSectionHeader(
              icon: Icons.language_rounded,
              title: s.language,
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: GarabuTheme.paperWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: GarabuTheme.warmSand),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => ref
                          .read(appLanguageProvider.notifier)
                          .setLanguage(AppLanguage.es),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: currentLang == AppLanguage.es
                              ? GarabuTheme.primaryBrown
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Text(
                          'Español',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: currentLang == AppLanguage.es
                                ? Colors.white
                                : GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => ref
                          .read(appLanguageProvider.notifier)
                          .setLanguage(AppLanguage.en),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: currentLang == AppLanguage.en
                              ? GarabuTheme.primaryBrown
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Text(
                          'English',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: currentLang == AppLanguage.en
                                ? Colors.white
                                : GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ==========================================
            // SECCIÓN 1: VOLUMEN DE MÚSICA Y SONIDO
            // ==========================================
            _buildSectionHeader(
              icon: Icons.volume_up_rounded,
              title: s.volumeAndSound,
            ),
            const SizedBox(height: 8),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: GarabuTheme.paperWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: GarabuTheme.warmSand.withValues(alpha: 0.8)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _buildVolumeRow(
                    label: s.backgroundMusic,
                    mutedLabel: s.tr('Silenciado', 'Muted'),
                    icon: audioSettings.isMusicMuted || audioSettings.effectiveMusicVolume == 0
                        ? Icons.music_off_rounded
                        : Icons.music_note_rounded,
                    volume: audioSettings.effectiveMusicVolume,
                    isMuted: audioSettings.isMusicMuted,
                    onToggleMute: () => audioNotifier.toggleMusicMute(),
                    onChanged: (val) => audioNotifier.setMusicVolume(val),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(color: GarabuTheme.warmSand, height: 1),
                  ),
                  _buildVolumeRow(
                    label: s.soundEffects,
                    mutedLabel: s.tr('Silenciado', 'Muted'),
                    icon: audioSettings.isSoundMuted || audioSettings.effectiveSoundVolume == 0
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    volume: audioSettings.effectiveSoundVolume,
                    isMuted: audioSettings.isSoundMuted,
                    onToggleMute: () => audioNotifier.toggleSoundMute(),
                    onChanged: (val) => audioNotifier.setSoundVolume(val),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(color: GarabuTheme.warmSand, height: 1),
                  ),
                  // Control de Vibración Sutil
                  _buildNotificationToggleRow(
                    icon: Icons.vibration_rounded,
                    label: s.subtleVibration,
                    value: audioSettings.hapticsEnabled,
                    onChanged: audioNotifier.setHapticsEnabled,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ==========================================
            // SECCIÓN 1B: NOTIFICACIONES
            // ==========================================
            _buildSectionHeader(
              icon: Icons.notifications_active_outlined,
              title: s.notifications,
            ),
            const SizedBox(height: 8),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: GarabuTheme.paperWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: GarabuTheme.warmSand),
              ),
              child: Column(
                children: [
                  _buildNotificationToggleRow(
                    icon: Icons.restaurant_rounded,
                    label: s.hunger,
                    value: notifSettings.hungerEnabled,
                    onChanged: (v) {
                      notifNotifier.setHunger(v);
                      resyncVitalNotifications(notifSettings.copyWith(hungerEnabled: v));
                    },
                  ),
                  const Divider(color: GarabuTheme.warmSand, height: 1),
                  _buildNotificationToggleRow(
                    icon: Icons.water_drop_rounded,
                    label: s.thirst,
                    value: notifSettings.thirstEnabled,
                    onChanged: (v) {
                      notifNotifier.setThirst(v);
                      resyncVitalNotifications(notifSettings.copyWith(thirstEnabled: v));
                    },
                  ),
                  const Divider(color: GarabuTheme.warmSand, height: 1),
                  _buildNotificationToggleRow(
                    icon: Icons.bedtime_rounded,
                    label: s.sleep,
                    value: notifSettings.sleepEnabled,
                    onChanged: (v) {
                      notifNotifier.setSleep(v);
                      resyncVitalNotifications(notifSettings.copyWith(sleepEnabled: v));
                    },
                  ),
                  const Divider(color: GarabuTheme.warmSand, height: 1),
                  _buildNotificationToggleRow(
                    icon: Icons.favorite_outline_rounded,
                    label: s.boredomAffection,
                    value: notifSettings.boredomEnabled,
                    onChanged: (v) {
                      notifNotifier.setBoredom(v);
                      resyncVitalNotifications(notifSettings.copyWith(boredomEnabled: v));
                    },
                  ),
                  const Divider(color: GarabuTheme.warmSand, height: 1),
                  _buildNotificationToggleRow(
                    icon: Icons.mail_outline_rounded,
                    label: s.mailboxLetters,
                    value: notifSettings.lettersEnabled,
                    onChanged: notifNotifier.setLetters,
                  ),
                  const Divider(color: GarabuTheme.warmSand, height: 1),
                  _buildNotificationToggleRow(
                    icon: Icons.sports_esports_outlined,
                    label: s.coupleGames,
                    value: notifSettings.coupleGamesEnabled,
                    onChanged: notifNotifier.setCoupleGames,
                  ),
                  const Divider(color: GarabuTheme.warmSand, height: 1),
                  _buildNotificationToggleRow(
                    icon: Icons.people_outline_rounded,
                    label: s.partnerActivity,
                    value: notifSettings.partnerActivityEnabled,
                    onChanged: notifNotifier.setPartnerActivity,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ==========================================
            // SECCIÓN 1C: PARQUECITO COMUNAL
            // ==========================================
            _buildSectionHeader(
              icon: Icons.park_outlined,
              title: s.communalPark,
            ),
            const SizedBox(height: 8),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: GarabuTheme.paperWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: GarabuTheme.warmSand),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.chatBubbleColor,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Color(activeBubbleColor),
                            width: 1.8,
                          ),
                        ),
                        child: Text(
                          s.tr('¡Hola!', 'Hi!'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: kParkBubbleColorOptions.map((opt) {
                      final isSelected = activeBubbleColor == opt.value;
                      return Tooltip(
                        message: opt.name,
                        child: GestureDetector(
                          onTap: () => ref.read(parkChatColorProvider.notifier).setColor(opt.value),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: opt.color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected ? GarabuTheme.deepEspresso : Colors.white,
                                width: isSelected ? 2.6 : 2.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: opt.color.withValues(alpha: 0.3),
                                  blurRadius: isSelected ? 6 : 2,
                                ),
                              ],
                            ),
                            child: isSelected
                                ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                                : null,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),

            if (HomeWidgetService.isSupported) ...[
              const SizedBox(height: 20),
              _buildSectionHeader(
                icon: Icons.widgets_outlined,
                title: s.homeWidget,
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final pinned = await HomeWidgetService.requestPinWidget(
                      pet: pet,
                      couple: liveCouple,
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          pinned
                              ? s.tr(
                                  '¡Listo! Confirma en la ventana para agregar el widget de Garabu.',
                                  'Done! Confirm the prompt to pin the Garabu widget.',
                                )
                              : s.tr(
                                  'Puedes agregar el widget manteniendo presionada tu pantalla de inicio → Widgets → Garabu.',
                                  'Long-press your home screen → Widgets → Garabu to add it.',
                                ),
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_to_home_screen_rounded, size: 19),
                  label: Text(
                    s.addHomeWidget,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: GarabuTheme.deepEspresso,
                    backgroundColor: GarabuTheme.paperWhite,
                    side: const BorderSide(color: GarabuTheme.warmSand, width: 1.4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),

            // ==========================================
            // SECCIÓN 2: GESTIÓN DE PAREJA, VISITAS 24H Y CUSTODIA
            // ==========================================
            if (liveCouple != null) ...[
              _buildSectionHeader(
                icon: Icons.favorite_border_rounded,
                title: isGuest
                    ? s.tr('Visita Temporal', 'Temporary Visit')
                    : (liveCouple.isSoloMode
                        ? s.tr('Vínculo y Visitas', 'Partner & Visits')
                        : s.tr('Gestión de Pareja y Custodia', 'Partner & Custody')),
              ),
              const SizedBox(height: 8),
              if (isGuest)
                _buildGuestVisitorCard(context, ref, liveCouple, myUid!)
              else if (liveCouple.isSoloMode)
                _buildSoloLinkAndVisitCards(context, ref, liveCouple)
              else if (liveCouple.isSoloOrigin)
                _buildSoloOriginLinkedCard(context, ref, liveCouple, myUid)
              else
                _buildCoupleCustodyCard(context, ref, liveCouple, myUid),
              const SizedBox(height: 20),
            ],

            // ==========================================
            // SECCIÓN 3: CUENTA Y SEGURIDAD
            // ==========================================
            _buildSectionHeader(
              icon: Icons.shield_outlined,
              title: s.accountAndSecurity,
            ),
            const SizedBox(height: 8),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: GarabuTheme.paperWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: GarabuTheme.warmSand.withValues(alpha: 0.8)),
              ),
              child: Column(
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
                    ),
                    icon: const Icon(Icons.privacy_tip_outlined),
                    label: Text(s.privacyLink),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _showSignOutConfirmDialog(context, ref),
                      icon: const Icon(Icons.logout_rounded, size: 19),
                      label: Text(
                        s.signOut,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: GarabuTheme.primaryBrown,
                        side: const BorderSide(color: GarabuTheme.primaryBrown, width: 1.4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                  ),
                  if (!isGuest) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _showDeleteAccountConfirmDialog(context, ref),
                        icon: const Icon(Icons.delete_forever_rounded, size: 19),
                        label: Text(
                          s.deleteAccount,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD32F2F),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // TARJETAS DE PAREJA, MODO SOLTERO, PASE DE VISITA 24H Y CUSTODIA
  // =========================================================================

  String _formatRemainingDuration(Duration? d, AppStrings s) {
    if (d == null || d <= Duration.zero) return s.tr('expirado', 'expired');
    final hours = d.inHours;
    final mins = d.inMinutes % 60;
    if (hours > 0) return '${hours}h ${mins}m';
    return '${mins}m';
  }

  Widget _buildGuestVisitorCard(
    BuildContext context,
    WidgetRef ref,
    CoupleModel couple,
    String myUid,
  ) {
    final s = ref.watch(appStringsProvider);
    final petName = pet?.name ?? 'Garabu';
    final remaining = _formatRemainingDuration(couple.guestVisitRemaining(), s);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GarabuTheme.paperWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF81D4FA), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1F5FE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.card_membership_rounded, color: Color(0xFF0288D1), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Estás de visita con $petName', 'Visiting $petName'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                    Text(
                      s.tr(
                        'Anfitrión: ${couple.user1Name} · Tiempo restante: $remaining',
                        'Host: ${couple.user1Name} · Time left: $remaining',
                      ),
                      style: const TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            s.tr(
              'Puedes alimentar, acariciar, enviar cartas y jugar en vivo durante 24 horas. Al finalizar volverás automáticamente al inicio.',
              'You can feed, pet, send letters, and play live for 24 hours. When it ends, you return to the start screen automatically.',
            ),
            style: const TextStyle(fontSize: 12, color: GarabuTheme.textSecondary, height: 1.35),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                final confirmed = await _confirmDoubleAction(
                  context,
                  s: s,
                  title: s.tr('Salir de la visita', 'Leave visit'),
                  message: s.tr(
                    '¿Deseas terminar tu visita con $petName ahora y volver al inicio?',
                    'End your visit with $petName now and return to the start screen?',
                  ),
                  confirmLabel: s.tr('Salir de la visita', 'Leave visit'),
                );
                if (!confirmed) return;
                await ref.read(lobbyRepositoryProvider).revokeGuestVisit(couple.id);
                await ref.read(authRepositoryProvider).clearUserCoupleId(myUid);
                if (context.mounted) {
                  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const AppRouter()),
                    (_) => false,
                  );
                }
              },
              icon: const Icon(Icons.exit_to_app_rounded, size: 18),
              label: Text(
                s.tr('Salir de la visita', 'Leave visit'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0277BD),
                side: const BorderSide(color: Color(0xFF81D4FA), width: 1.4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSoloLinkAndVisitCards(
    BuildContext context,
    WidgetRef ref,
    CoupleModel couple,
  ) {
    final s = ref.watch(appStringsProvider);
    final petName = pet?.name ?? 'Garabu';
    final hasGuest = couple.hasActiveGuestVisit();
    final hasPassCode = couple.hasValidGuestPassCode();
    final remaining = _formatRemainingDuration(couple.guestVisitRemaining(), s);

    return Column(
      children: [
        // 1. Enlazar pareja permanente
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: GarabuTheme.paperWhite,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GarabuTheme.primaryBrown.withValues(alpha: 0.45), width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: GarabuTheme.primaryBrown.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.person_add_alt_1_rounded, color: GarabuTheme.primaryBrown, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.tr('Enlazar una pareja', 'Link a partner'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                        Text(
                          s.tr(
                            'Comparte a $petName permanentemente. La titularidad siempre seguirá siendo tuya.',
                            'Share $petName permanently. Ownership always stays with you.',
                          ),
                          style: const TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: GarabuTheme.warmSand),
                ),
                child: Row(
                  children: [
                    Text(
                      s.tr('Código:', 'Code:'),
                      style: const TextStyle(fontSize: 12.5, color: GarabuTheme.textSecondary),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        couple.inviteCode,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: s.tr('Copiar código', 'Copy code'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.copy_rounded, size: 18, color: GarabuTheme.primaryBrown),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: couple.inviteCode));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(s.tr('Código de pareja copiado', 'Partner code copied')),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: s.tr('Generar código nuevo', 'Generate new code'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.refresh_rounded, size: 19, color: GarabuTheme.textSecondary),
                      onPressed: () async {
                        await ref.read(lobbyRepositoryProvider).generatePartnerLinkCode(couple.id);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Pase de visita 24 horas
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: GarabuTheme.paperWhite,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF81D4FA), width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE1F5FE),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.schedule_rounded, color: Color(0xFF0288D1), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.tr('Pase de visita (24 horas)', '24-hour guest pass'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                        Text(
                          s.tr(
                            'Invita a alguien a cuidar y jugar con $petName por 1 día automáticamente.',
                            'Invite someone to care for and play with $petName for 1 day.',
                          ),
                          style: const TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (hasGuest) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE1F5FE),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.person_pin_circle_rounded, color: Color(0xFF0277BD), size: 19),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tr(
                            '${couple.guestVisitUserName ?? "Invitado"} está de visita · quedan $remaining',
                            '${couple.guestVisitUserName ?? "Guest"} is visiting · $remaining left',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF01579B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await ref.read(lobbyRepositoryProvider).revokeGuestVisit(couple.id);
                    },
                    icon: const Icon(Icons.close_rounded, size: 17),
                    label: Text(
                      s.tr('Finalizar visita ahora', 'End visit now'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0277BD),
                      side: const BorderSide(color: Color(0xFF81D4FA)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ] else if (hasPassCode) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF81D4FA)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              couple.guestVisitCode!,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 3,
                                color: Color(0xFF0277BD),
                              ),
                            ),
                            Text(
                              s.tr('Expira en $remaining', 'Expires in $remaining'),
                              style: const TextStyle(fontSize: 11, color: GarabuTheme.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: s.tr('Copiar pase', 'Copy pass'),
                        icon: const Icon(Icons.copy_rounded, size: 18, color: Color(0xFF0288D1)),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: couple.guestVisitCode!));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(s.tr('Código de visita 24h copiado', '24h visit code copied')),
                            ),
                          );
                        },
                      ),
                      IconButton(
                        tooltip: s.tr('Cancelar pase', 'Cancel pass'),
                        icon: const Icon(Icons.delete_outline_rounded, size: 19, color: GarabuTheme.textSecondary),
                        onPressed: () async {
                          await ref.read(lobbyRepositoryProvider).revokeGuestVisit(couple.id);
                        },
                      ),
                    ],
                  ),
                ),
              ] else ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final pass = await ref.read(lobbyRepositoryProvider).createGuestVisitPass(couple.id);
                      if (context.mounted) {
                        Clipboard.setData(ClipboardData(text: pass.code));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(s.tr(
                              'Pase 24h creado y copiado: ${pass.code}',
                              '24h pass created & copied: ${pass.code}',
                            )),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.confirmation_number_outlined, size: 18),
                    label: Text(
                      s.tr('Generar pase de visita (24 h)', 'Generate 24h guest pass'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0288D1),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 3. Guardería en Pausa: permitir a un usuario soltero unirse al Garabu de otra persona sin perder el suyo
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: GarabuTheme.paperWhite,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF43A047).withValues(alpha: 0.45), width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF43A047).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.vpn_key_rounded, color: Color(0xFF2E7D32), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.tr('Unirme con un código', 'Join with a code'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                        Text(
                          s.tr(
                            'Tu $petName queda a salvo en la Guardería en Pausa y podrás recuperarlo intacto.',
                            'Your $petName stays safe in Pause Daycare so you can restore it intact anytime.',
                          ),
                          style: const TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _showSoloJoinOtherCodeDialog(context, ref, couple, s),
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: Text(
                    s.tr('Ingresar código de pareja o visita', 'Enter partner or visit code'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF2E7D32),
                    side: const BorderSide(color: Color(0xFF43A047), width: 1.4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showSoloJoinOtherCodeDialog(
    BuildContext context,
    WidgetRef ref,
    CoupleModel currentSoloCouple,
    AppStrings s,
  ) {
    final codeCtrl = TextEditingController();
    final petName = pet?.name ?? 'Garabu';
    final petLevel = pet?.level ?? 1;
    bool busy = false;
    String? err;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(
            s.tr('Unirme a otro Garabu', 'Join another Garabu'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: GarabuTheme.deepEspresso),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFFD54F)),
                ),
                child: Text(
                  s.tr(
                    'Guardería en Pausa: $petName (Nivel $petLevel) quedará guardado y congelado sin perder dibujos, frutas ni vitales. Si alguna vez regresas a modo soltero, lo recuperarás intacto.',
                    'Pause Daycare: $petName (Level $petLevel) will be safely paused with all drawings, fruits & stats frozen. If you ever return to solo mode, you get it back intact.',
                  ),
                  style: const TextStyle(fontSize: 12, color: GarabuTheme.deepEspresso, height: 1.35),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: codeCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 4),
                decoration: InputDecoration(
                  hintText: '000000',
                  counterText: '',
                  filled: true,
                  fillColor: GarabuTheme.paperWhite,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!, style: const TextStyle(fontSize: 12, color: Color(0xFFD32F2F))),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(ctx).pop(),
              child: Text(s.cancel, style: const TextStyle(color: GarabuTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: busy
                  ? null
                  : () async {
                      final code = codeCtrl.text.trim();
                      if (code.length < 6) {
                        setLocal(() => err = s.tr('Ingresa un código de 6 dígitos.', 'Enter a 6-digit code.'));
                        return;
                      }
                      final user = ref.read(currentUserProvider);
                      if (user == null) return;
                      setLocal(() {
                        busy = true;
                        err = null;
                      });
                      try {
                        final joined = await ref.read(lobbyRepositoryProvider).joinWithCode(
                              code: code,
                              user2Id: user.id,
                              user2Name: user.name,
                            );
                        await ref.read(authRepositoryProvider).archiveSoloAndSwitchToCouple(
                              userId: user.id,
                              soloCoupleId: currentSoloCouple.id,
                              soloPetId: pet?.id ?? currentSoloCouple.resolvedActivePetId,
                              soloPetName: pet?.name,
                              newCoupleId: joined.id,
                            );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (context.mounted) {
                          Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const AppRouter()),
                            (_) => false,
                          );
                        }
                      } catch (e) {
                        setLocal(() {
                          busy = false;
                          err = e.toString().replaceAll('Exception:', '').trim();
                        });
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E7D32),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(
                busy ? '...' : s.tr('Pausar mío y unirme', 'Pause mine & join'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSoloOriginLinkedCard(
    BuildContext context,
    WidgetRef ref,
    CoupleModel couple,
    String? myUid,
  ) {
    final s = ref.watch(appStringsProvider);
    final petName = pet?.name ?? 'Garabu';
    final amCreator = myUid == couple.resolvedCreatorUserId;
    final partnerName = _resolvePartnerName(myUid, couple, s);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GarabuTheme.paperWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFFB74D), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.verified_user_outlined, color: Color(0xFFF57C00), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      amCreator
                          ? s.tr('Mascota de origen personal', 'Personal origin pet')
                          : s.tr('Mascota de $partnerName', "$partnerName's pet"),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                    Text(
                      amCreator
                          ? s.tr(
                              'Como creaste a $petName en modo personal, siempre conservas su custodia.',
                              'Since you created $petName in solo mode, you always keep custody.',
                            )
                          : s.tr(
                              '$partnerName creó a $petName originalmente en modo personal.',
                              '$partnerName originally created $petName in solo mode.',
                            ),
                      style: const TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                final confirmed = await _confirmDoubleAction(
                  context,
                  s: s,
                  title: amCreator
                      ? s.tr('¿Desvincular a $partnerName?', 'Unlink $partnerName?')
                      : s.tr('¿Salir de esta mascota?', 'Leave this pet?'),
                  message: amCreator
                      ? s.tr(
                          '$partnerName dejará de tener acceso a $petName (sin copia) y tú seguirás cuidándolo en modo personal.',
                          '$partnerName will lose access to $petName (no copy) and you will keep caring for it in solo mode.',
                        )
                      : s.tr(
                          'Dejarás de compartir a $petName con $partnerName y volverás al inicio para crear o unirte a otra mascota.',
                          'You will stop sharing $petName with $partnerName and return to the start screen.',
                        ),
                  confirmLabel: amCreator
                      ? s.tr('Desvincular', 'Unlink')
                      : s.tr('Salir ahora', 'Leave now'),
                  destructive: true,
                );
                if (!confirmed) return;
                await ref.read(lobbyRepositoryProvider).unlinkSoloOriginPartner(couple.id);
                if (!amCreator && myUid != null) {
                  await ref.read(authRepositoryProvider).clearUserCoupleId(myUid);
                  if (context.mounted) {
                    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const AppRouter()),
                      (_) => false,
                    );
                  }
                } else if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(s.tr(
                        'Se desvinculó a $partnerName. $petName sigue contigo.',
                        '$partnerName was unlinked. $petName stays with you.',
                      )),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.link_off_rounded, size: 18),
              label: Text(
                amCreator
                    ? s.tr('Desvincular a $partnerName', 'Unlink $partnerName')
                    : s.tr('Salir de esta mascota', 'Leave this pet'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFE65100),
                side: const BorderSide(color: Color(0xFFFFB74D), width: 1.5),
                backgroundColor: const Color(0xFFFFF8E1).withValues(alpha: 0.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoupleCustodyCard(
    BuildContext context,
    WidgetRef ref,
    CoupleModel couple,
    String? myUid,
  ) {
    final s = ref.watch(appStringsProvider);
    final petName = pet?.name ?? 'Garabu';
    final partnerName = _resolvePartnerName(myUid, couple, s);
    final partnerId = myUid == couple.user1Id ? couple.user2Id : couple.user1Id;
    final myName = myUid == couple.user1Id
        ? couple.user1Name
        : (couple.user2Name ?? s.tr('Tú', 'You'));
    final req = couple.activeCustodyRequest;
    final reqStatus = req?['status'] as String?;
    final requesterId = req?['requesterId'] as String?;
    final requesterName = (req?['requesterName'] as String?) ?? partnerName;
    final iAmRequester = requesterId != null && requesterId == myUid;
    final frozenU1 = (req?['frozenUser1Score'] as num?)?.toInt() ?? couple.user1CareScore;
    final frozenU2 = (req?['frozenUser2Score'] as num?)?.toInt() ?? couple.user2CareScore;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GarabuTheme.paperWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: req != null ? const Color(0xFFD32F2F) : const Color(0xFFFFB74D),
          width: req != null ? 1.8 : 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF9800).withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.handshake_rounded, color: Color(0xFFF57C00), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Custodia de $partnerName', 'Custody with $partnerName'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      req == null
                          ? s.tr(
                              'Solo existe un $petName único (sin copias) en caso de separación.',
                              'Only one unique $petName exists (no copies) if you split up.',
                            )
                          : (reqStatus == 'disputed'
                              ? s.tr(
                                  'Solicitud en disputa · ambos quieren conservar a $petName',
                                  'Disputed request · both want to keep $petName',
                                )
                              : s.tr('Solicitud de custodia abierta', 'Open custody request')),
                      style: const TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Caso A: Sin solicitud abierta
          if (req == null) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: myUid == null
                    ? null
                    : () async {
                        final confirmed = await _confirmDoubleAction(
                          context,
                          s: s,
                          title: s.tr('¿Abrir solicitud de custodia?', 'Open custody request?'),
                          message: s.tr(
                            '¿De verdad quieres solicitar la custodia de $petName?\n\n'
                            'Se notificará a $partnerName para que acepte cederlo o rechace si también desea conservarlo. '
                            'El historial de cuidado actual se congelará para que sea justo.',
                            'Are you sure you want to request custody of $petName?\n\n'
                            '$partnerName will be notified to accept or decline if they also want to keep it. '
                            'Current care scores will be frozen to keep it fair.',
                          ),
                          confirmLabel: s.tr('Sí, solicitar custodia', 'Yes, request custody'),
                        );
                        if (!confirmed) return;
                        await ref.read(lobbyRepositoryProvider).requestCustody(
                              coupleId: couple.id,
                              requesterId: myUid,
                              requesterName: myName,
                            );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(s.tr(
                                'Solicitud enviada a $partnerName.',
                                'Request sent to $partnerName.',
                              )),
                            ),
                          );
                        }
                      },
                icon: const Icon(Icons.gavel_rounded, size: 18),
                label: Text(
                  s.tr('Solicitar custodia de $petName', 'Request custody of $petName'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD32F2F),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: (partnerId == null || myUid == null)
                    ? null
                    : () async {
                        final confirmed = await _confirmDoubleAction(
                          context,
                          s: s,
                          title: s.tr('¿Ceder a $petName?', 'Give $petName away?'),
                          message: s.tr(
                            'Si cedes a $petName, $partnerName se quedará con la mascota única (sin copias) y tú volverás al inicio.',
                            'If you transfer $petName, $partnerName will keep the unique pet (no copies) and you will return to the start screen.',
                          ),
                          confirmLabel: s.tr('Sí, ceder a $partnerName', 'Yes, transfer to $partnerName'),
                          destructive: true,
                        );
                        if (!confirmed) return;
                        await ref.read(lobbyRepositoryProvider).transferCustodyToWinner(
                              coupleId: couple.id,
                              winnerUserId: partnerId,
                            );
                        await ref.read(authRepositoryProvider).clearUserCoupleId(myUid);
                        if (context.mounted) {
                          Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const AppRouter()),
                            (_) => false,
                          );
                        }
                      },
                icon: const Icon(Icons.volunteer_activism_outlined, size: 18),
                label: Text(
                  s.tr('Ceder a $petName a $partnerName', 'Transfer $petName to $partnerName'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: GarabuTheme.deepEspresso,
                  side: const BorderSide(color: GarabuTheme.warmSand, width: 1.4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ),
          ]

          // Caso B: Solicitud pendiente y YO la envié
          else if (reqStatus == 'pending' && iAmRequester) ...[
            _buildCareScoreBanner(
              couple.user1Name,
              frozenU1,
              couple.user2Name ?? s.tr('Pareja', 'Partner'),
              frozenU2,
              s,
            ),
            const SizedBox(height: 10),
            Text(
              s.tr(
                'Esperando respuesta de $partnerName. Si no responde en 72 horas, la custodia pasará automáticamente a ti.',
                'Waiting for $partnerName to reply. If no reply within 72 hours, custody transfers to you automatically.',
              ),
              style: const TextStyle(fontSize: 12, color: GarabuTheme.textSecondary, height: 1.35),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () async {
                  await ref.read(lobbyRepositoryProvider).cancelCustodyRequest(couple.id);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: GarabuTheme.deepEspresso,
                  side: const BorderSide(color: GarabuTheme.warmSand),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  s.tr('Cancelar mi solicitud', 'Cancel my request'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ]

          // Caso C: Solicitud pendiente y ME TOCA RESPONDER
          else if (reqStatus == 'pending' && !iAmRequester) ...[
            Text(
              s.tr(
                '$requesterName solicitó quedarse con la custodia de $petName. Elige con claridad qué deseas hacer:',
                '$requesterName requested custody of $petName. Choose what you want to do:',
              ),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: GarabuTheme.deepEspresso, height: 1.35),
            ),
            const SizedBox(height: 10),
            _buildCareScoreBanner(
              couple.user1Name,
              frozenU1,
              couple.user2Name ?? s.tr('Pareja', 'Partner'),
              frozenU2,
              s,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: (requesterId == null || myUid == null)
                    ? null
                    : () async {
                        final confirmed = await _confirmDoubleAction(
                          context,
                          s: s,
                          title: s.tr('Aceptar y ceder a $petName', 'Accept & transfer $petName'),
                          message: s.tr(
                            '$requesterName se quedará con $petName y tu cuenta volverá limpia al inicio (sin copia). ¿Confirmas?',
                            '$requesterName will keep $petName and your account will return cleanly to the start screen (no copy). Confirm?',
                          ),
                          confirmLabel: s.tr('Aceptar y ceder', 'Accept & transfer'),
                          destructive: true,
                        );
                        if (!confirmed) return;
                        await ref.read(lobbyRepositoryProvider).transferCustodyToWinner(
                              coupleId: couple.id,
                              winnerUserId: requesterId,
                            );
                        await ref.read(authRepositoryProvider).clearUserCoupleId(myUid);
                        if (context.mounted) {
                          Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const AppRouter()),
                            (_) => false,
                          );
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: GarabuTheme.primaryBrown,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
                ),
                child: Column(
                  children: [
                    Text(
                      s.tr(
                        'Aceptar — Ceder a $petName a $requesterName',
                        'Accept — Transfer $petName to $requesterName',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    Text(
                      s.tr('Tú volverás al inicio sin copia', 'You return to start with no copy'),
                      style: const TextStyle(fontSize: 10.5, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: myUid == null
                    ? null
                    : () async {
                        final confirmed = await _confirmDoubleAction(
                          context,
                          s: s,
                          title: s.tr(
                            'Rechazar — Yo también quiero a $petName',
                            'Decline — I also want $petName',
                          ),
                          message: s.tr(
                            'Al rechazar se abrirá un plazo de 48 horas para que se pongan de acuerdo por mensaje privado fuera de la app. '
                            'Si no hay acuerdo, Garabu decidirá automáticamente según quién acumuló más cuidados.',
                            'Declining opens a 48-hour window to reach an agreement privately outside the app. '
                            'If no agreement is reached, Garabu decides automatically based on care scores.',
                          ),
                          confirmLabel: s.tr('Confirmar rechazo', 'Confirm decline'),
                        );
                        if (!confirmed) return;
                        await ref.read(lobbyRepositoryProvider).rejectCustodyRequest(
                              coupleId: couple.id,
                              rejecterId: myUid,
                            );
                      },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD32F2F),
                  side: const BorderSide(color: Color(0xFFD32F2F), width: 1.4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
                ),
                child: Column(
                  children: [
                    Text(
                      s.tr(
                        'Rechazar — Yo también quiero a $petName',
                        'Decline — I also want $petName',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    Text(
                      s.tr(
                        'Abre 48 h para acordar o decisión automática',
                        'Opens 48h to agree or let app decide',
                      ),
                      style: const TextStyle(fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ),
          ]

          // Caso D: En disputa (48h de acuerdo o decisión automática por cuidado)
          else ...[
            Builder(builder: (context) {
              final rawEnd = req['disputeEndsAt'] as String?;
              final endAt = rawEnd != null ? DateTime.tryParse(rawEnd) : null;
              final rem = endAt != null
                  ? _formatRemainingDuration(endAt.difference(DateTime.now().toUtc()), s)
                  : '48h';
              return Text(
                s.tr(
                  'Ambos desean quedarse con $petName. Pueden ponerse de acuerdo por mensaje privado fuera de la app (quedan $rem) o dejar que la app decida automáticamente según el historial de cuidado:',
                  'Both want to keep $petName. You can agree privately outside the app ($rem left) or let the app decide automatically by care history:',
                ),
                style: const TextStyle(fontSize: 12, color: GarabuTheme.deepEspresso, height: 1.35),
              );
            }),
            const SizedBox(height: 10),
            _buildCareScoreBanner(
              couple.user1Name,
              frozenU1,
              couple.user2Name ?? s.tr('Pareja', 'Partner'),
              frozenU2,
              s,
            ),
            const SizedBox(height: 12),
            Builder(builder: (_) {
              final rawEnd = req['disputeEndsAt'] as String?;
              final endAt = rawEnd != null ? DateTime.tryParse(rawEnd) : null;
              final disputeReady = endAt != null && !DateTime.now().toUtc().isBefore(endAt.toUtc());
              final rem = endAt != null
                  ? _formatRemainingDuration(endAt.toUtc().difference(DateTime.now().toUtc()), s)
                  : '48h';
              return SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: (myUid == null || !disputeReady)
                      ? null
                      : () async {
                          final confirmed = await _confirmDoubleAction(
                            context,
                            s: s,
                            title: s.tr('Decisión automática de Garabu', 'Automatic Garabu decision'),
                            message: s.tr(
                              'La app entregará la custodia única de $petName a quien registró mayor puntuación de cuidado congelada. '
                              'La otra persona volverá al inicio sin copia. ¿Proceder?',
                              'The app will award unique custody of $petName to whoever has the higher frozen care score. '
                              'The other person returns to the start screen with no copy. Proceed?',
                            ),
                            confirmLabel: s.tr('Que la app decida ahora', 'Let the app decide now'),
                          );
                          if (!confirmed) return;
                          final winnerId = await ref
                              .read(lobbyRepositoryProvider)
                              .resolveCustodyAutomatically(couple.id);
                          if (winnerId != null && winnerId != myUid) {
                            await ref.read(authRepositoryProvider).clearUserCoupleId(myUid);
                            if (context.mounted) {
                              Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                                MaterialPageRoute(builder: (_) => const AppRouter()),
                                (_) => false,
                              );
                            }
                          } else if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(s.tr(
                                  'Resuelto: $petName se queda contigo.',
                                  'Resolved: $petName stays with you.',
                                )),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.balance_rounded, size: 18),
                  label: Text(
                    disputeReady
                        ? s.tr('Que la app decida ahora', 'Let the app decide now')
                        : s.tr('Decisión automática en $rem', 'Auto-decision in $rem'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD32F2F),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: (partnerId == null || myUid == null)
                    ? null
                    : () async {
                        final confirmed = await _confirmDoubleAction(
                          context,
                          s: s,
                          title: s.tr('Ceder a $petName', 'Transfer $petName'),
                          message: s.tr(
                            '¿Deseas ceder la custodia de $petName a $partnerName y volver al inicio?',
                            'Transfer custody of $petName to $partnerName and return to the start screen?',
                          ),
                          confirmLabel: s.tr('Ceder a $partnerName', 'Transfer to $partnerName'),
                          destructive: true,
                        );
                        if (!confirmed) return;
                        await ref.read(lobbyRepositoryProvider).transferCustodyToWinner(
                              coupleId: couple.id,
                              winnerUserId: partnerId,
                            );
                        await ref.read(authRepositoryProvider).clearUserCoupleId(myUid);
                        if (context.mounted) {
                          Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const AppRouter()),
                            (_) => false,
                          );
                        }
                      },
                style: OutlinedButton.styleFrom(
                  foregroundColor: GarabuTheme.deepEspresso,
                  side: const BorderSide(color: GarabuTheme.warmSand),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  s.tr('Ceder a $petName a $partnerName', 'Transfer $petName to $partnerName'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCareScoreBanner(String u1, int s1, String u2, int s2, AppStrings s) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GarabuTheme.warmSand),
      ),
      child: Row(
        children: [
          const Icon(Icons.favorite_rounded, size: 16, color: Color(0xFFE91E63)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s.tr(
                'Cuidados registrados: $u1 ($s1) · $u2 ($s2)',
                'Recorded care score: $u1 ($s1) · $u2 ($s2)',
              ),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: GarabuTheme.deepEspresso,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmDoubleAction(
    BuildContext context, {
    required AppStrings s,
    required String title,
    required String message,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: destructive ? const Color(0xFFC62828) : GarabuTheme.deepEspresso,
          ),
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 13.5, color: GarabuTheme.deepEspresso, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel, style: const TextStyle(color: GarabuTheme.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: destructive ? const Color(0xFFD32F2F) : GarabuTheme.primaryBrown,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(confirmLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    return result == true;
  }

  // --- HELPERS VISUALES ---

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: GarabuTheme.primaryBrown),
        const SizedBox(width: 6),
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: GarabuTheme.deepEspresso,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }

  Widget _buildVolumeRow({
    required String label,
    required String mutedLabel,
    required IconData icon,
    required double volume,
    required bool isMuted,
    required VoidCallback onToggleMute,
    required ValueChanged<double> onChanged,
  }) {
    final percentage = (volume * 100).round();

    return Column(
      children: [
        Row(
          children: [
            InkWell(
              onTap: onToggleMute,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(4.0),
                child: Icon(
                  icon,
                  size: 20,
                  color: isMuted ? GarabuTheme.textSecondary : GarabuTheme.primaryBrown,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: GarabuTheme.deepEspresso,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: isMuted
                    ? GarabuTheme.warmSand.withValues(alpha: 0.4)
                    : GarabuTheme.primaryBrown.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                isMuted ? mutedLabel : '$percentage%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isMuted ? GarabuTheme.textSecondary : GarabuTheme.primaryBrown,
                ),
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: GarabuTheme.primaryBrown,
            inactiveTrackColor: GarabuTheme.warmSand.withValues(alpha: 0.5),
            thumbColor: GarabuTheme.primaryBrown,
            overlayColor: GarabuTheme.primaryBrown.withValues(alpha: 0.15),
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
          ),
          child: Slider(
            value: volume,
            min: 0.0,
            max: 1.0,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  String _resolvePartnerName(String? currentUserId, CoupleModel? couple, AppStrings s) {
    final fallback = s.tr('la pareja', 'your partner');
    if (couple == null) return fallback;
    if (currentUserId != null && currentUserId == couple.user1Id) {
      return (couple.user2Name != null && couple.user2Name!.isNotEmpty)
          ? couple.user2Name!
          : fallback;
    } else {
      return couple.user1Name.isNotEmpty ? couple.user1Name : fallback;
    }
  }

  void _showSignOutConfirmDialog(BuildContext context, WidgetRef ref) {
    final s = ref.read(appStringsProvider);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.logout_rounded, color: GarabuTheme.primaryBrown, size: 24),
            const SizedBox(width: 8),
            Text(
              s.tr('¿Cerrar Sesión?', 'Sign Out?'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: GarabuTheme.deepEspresso),
            ),
          ],
        ),
        content: Text(
          s.tr(
            '¿Estás seguro de que deseas cerrar tu sesión? '
            'Tendrás que volver a iniciar sesión con tu cuenta para cuidar de Garabu.',
            'Are you sure you want to sign out? You will need to sign back in to care for Garabu.',
          ),
          style: const TextStyle(fontSize: 13.5, color: GarabuTheme.deepEspresso, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel, style: const TextStyle(color: GarabuTheme.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref.read(authRepositoryProvider).signOut();
              if (context.mounted) {
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const AppRouter()),
                  (_) => false,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: GarabuTheme.primaryBrown,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(s.signOut, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showDeleteAccountConfirmDialog(BuildContext context, WidgetRef ref) {
    final s = ref.read(appStringsProvider);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Color(0xFFD32F2F), size: 26),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.tr('¿Eliminar Cuenta?', 'Delete Account?'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFFD32F2F)),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.tr(
                'Esta acción es irreversible. Se eliminarán tu perfil y tus credenciales de acceso. Los contenidos compartidos pueden permanecer disponibles para la otra persona.',
                'This action cannot be undone. Your profile and login credentials will be deleted. Shared content may remain available for the other person.',
              ),
              style: const TextStyle(fontSize: 13.5, color: GarabuTheme.deepEspresso, height: 1.4),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFCDD2)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Color(0xFFD32F2F), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.tr(
                        'Para solicitar también la eliminación de contenido compartido, consulta Privacidad y eliminación de datos.',
                        'To also request deletion of shared content, see Privacy & data deletion.',
                      ),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFC62828)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel, style: const TextStyle(color: GarabuTheme.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await ref.read(authRepositoryProvider).deleteAccount();
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) {
                  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const AppRouter()),
                    (_) => false,
                  );
                }
              } catch (error) {
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                if (!context.mounted) return;
                final message = error.toString().contains('requires-recent-login')
                    ? s.tr(
                        'Por seguridad, cierra sesión y vuelve a entrar antes de eliminar tu cuenta.',
                        'For security, sign out and sign back in before deleting your account.',
                      )
                    : s.tr(
                        'No pudimos completar la eliminación. Inténtalo de nuevo o escribe al contacto de privacidad.',
                        'Could not complete deletion. Please try again or contact privacy support.',
                      );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(message)),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD32F2F),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(
              s.tr('Eliminar Mi Cuenta', 'Delete My Account'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationToggleRow({
    required IconData icon,
    required String label,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 19, color: GarabuTheme.primaryBrown),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: GarabuTheme.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeTrackColor: GarabuTheme.primaryBrown,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
