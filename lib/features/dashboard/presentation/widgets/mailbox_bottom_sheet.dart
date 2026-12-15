import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../../../core/widgets/garabu_image.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../canvas/presentation/widget_note_canvas_screen.dart';
import '../../../lobby/data/lobby_repository.dart';
import '../../../lobby/domain/couple_model.dart';
import '../../../mailbox/data/mailbox_repository.dart';
import '../../../pet/domain/pet_model.dart';

class MailboxBottomSheet extends ConsumerWidget {
  final CoupleModel couple;
  final PetModel? pet;

  const MailboxBottomSheet({
    super.key,
    required this.couple,
    this.pet,
  });

  static void show(BuildContext context, CoupleModel couple, {PetModel? pet}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MailboxBottomSheet(couple: couple, pet: pet),
    );
  }

  void _openWriteLetterDialog(BuildContext context, WidgetRef ref) {
    final s = ref.read(appStringsProvider);
    final currentUser = ref.read(currentUserProvider);
    final textController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.mark_email_unread_outlined, color: GarabuTheme.primaryBrown),
            const SizedBox(width: 8),
            Text(
              s.tr('Escribir Carta', 'Write a Letter'),
              style: const TextStyle(
                color: GarabuTheme.deepEspresso,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              couple.isSoloMode
                  ? s.tr(
                      'Escribe una nota o recuerdo personal para tu buzón:',
                      'Write a personal note or memory for your mailbox:',
                    )
                  : s.tr(
                      'Escríbele una nota especial a tu pareja:',
                      'Write a special note to your partner:',
                    ),
              style: const TextStyle(color: GarabuTheme.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: GarabuTheme.paperWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: GarabuTheme.warmSand),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: TextField(
                controller: textController,
                maxLines: 5,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: s.tr('Querido amor...', 'Dear love...'),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel, style: const TextStyle(color: GarabuTheme.textSecondary)),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.send_rounded, size: 16),
            label: Text(s.tr('Enviar carta', 'Send letter')),
            onPressed: () async {
              final content = textController.text.trim();
              if (content.isEmpty) return;

              final mailboxRepo = ref.read(mailboxRepositoryProvider);
              await mailboxRepo.sendLetter(
                coupleId: couple.id,
                senderId: currentUser?.id ?? 'user',
                senderName: currentUser?.name ?? s.tr('Tu pareja', 'Your partner'),
                content: content,
              );

              if (context.mounted) {
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(s.tr('¡Carta depositada en el buzón!', 'Letter dropped in mailbox!')),
                    backgroundColor: GarabuTheme.primaryBrown,
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    final liveCouple = ref.watch(currentCoupleProvider(couple.id)).value ?? couple;
    final lettersAsync = ref.watch(lettersProvider(couple.id));
    final currentUser = ref.watch(currentUserProvider);
    final noteMap = liveCouple.receivedWidgetNoteFor(currentUser?.id ?? liveCouple.user1Id);
    final noteImageUrl = noteMap?['imageDataUrl'] as String?;
    final noteAuthor = (noteMap?['senderName'] as String?) ?? '';
    final noteCaption = (noteMap?['caption'] as String?) ?? '';

    return Container(
      decoration: const BoxDecoration(
        color: GarabuTheme.cardSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Agarre
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: GarabuTheme.warmSand,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Título y Botones de Notita (Widget) y Carta
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Buzón y Notitas', 'Mailbox & Notes'),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      liveCouple.isSoloMode
                          ? s.tr('Cartas y notitas para tu widget', 'Letters & widget notes')
                          : s.tr('Cartas y notitas dibujadas al widget', 'Letters & drawn widget notes'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: GarabuTheme.deepEspresso,
                  backgroundColor: const Color(0xFFFFF8E1),
                  side: const BorderSide(color: GarabuTheme.primaryBrown, width: 1.2),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                icon: const Icon(Icons.brush_rounded, size: 16),
                label: Text(
                  s.tr('Notita', 'Note'),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => WidgetNoteCanvasScreen(
                        couple: liveCouple,
                        pet: pet,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 6),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                icon: const Icon(Icons.edit_note_rounded, size: 17),
                label: Text(s.tr('Carta', 'Letter'), style: const TextStyle(fontSize: 12.5)),
                onPressed: () => _openWriteLetterDialog(context, ref),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Tarjeta de la última Notita Dibujada del Widget
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => WidgetNoteCanvasScreen(
                    couple: liveCouple,
                    pet: pet,
                  ),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBF2),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: GarabuTheme.warmSand, width: 1.3),
              ),
              child: Row(
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: GarabuTheme.warmSand),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: (noteImageUrl != null && noteImageUrl.isNotEmpty)
                        ? GarabuImage(imageUrl: noteImageUrl, fit: BoxFit.cover)
                        : const Icon(
                            Icons.draw_rounded,
                            color: GarabuTheme.primaryBrown,
                            size: 28,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (noteImageUrl != null && noteImageUrl.isNotEmpty)
                              ? s.tr('Notita actual en Widget · $noteAuthor', 'Current Widget Note · $noteAuthor')
                              : s.tr('Dibuja una notita para el Widget', 'Draw a note for the Widget'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          noteCaption.isNotEmpty
                              ? noteCaption
                              : s.tr(
                                  'Toca para dibujar y actualizar su pantalla de inicio',
                                  'Tap to draw and update their home screen',
                                ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: GarabuTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: GarabuTheme.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Lista de Cartas
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: lettersAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: GarabuTheme.primaryBrown),
              ),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (letters) {
                if (letters.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: GarabuTheme.paperWhite,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: GarabuTheme.warmSand),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.mail_outline_rounded, size: 40, color: GarabuTheme.primaryBrown),
                        const SizedBox(height: 12),
                        Text(
                          s.tr('El buzón está vacío', 'Mailbox is empty'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          s.tr(
                            '¡Sé la primera persona en dejarle una carta!',
                            'Be the first to leave a sweet letter!',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: GarabuTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  itemCount: letters.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final letter = letters[index];
                    final isMyLetter = letter.senderId == currentUser?.id;

                    return InkWell(
                      onTap: () {
                        if (!letter.isRead && !isMyLetter) {
                          ref.read(mailboxRepositoryProvider).markAsRead(
                                coupleId: couple.id,
                                letterId: letter.id,
                              );
                        }
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: (!letter.isRead && !isMyLetter)
                              ? const Color(0xFFFFF8E1)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: (!letter.isRead && !isMyLetter)
                                ? const Color(0xFFFFD54F)
                                : GarabuTheme.warmSand,
                            width: (!letter.isRead && !isMyLetter) ? 1.5 : 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.02),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      isMyLetter ? Icons.outgoing_mail : Icons.mail_outline_rounded,
                                      size: 16,
                                      color: GarabuTheme.primaryBrown,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isMyLetter
                                          ? s.tr('De ti', 'From you')
                                          : s.tr('De ${letter.senderName}', 'From ${letter.senderName}'),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: GarabuTheme.deepEspresso,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '${letter.createdAt.day}/${letter.createdAt.month} ${letter.createdAt.hour.toString().padLeft(2, '0')}:${letter.createdAt.minute.toString().padLeft(2, '0')}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: GarabuTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              letter.content,
                              style: const TextStyle(
                                fontSize: 14,
                                color: GarabuTheme.textPrimary,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
