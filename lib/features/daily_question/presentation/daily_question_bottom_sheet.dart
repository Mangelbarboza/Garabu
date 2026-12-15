import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../auth/data/auth_repository.dart';
import '../../lobby/data/lobby_repository.dart';
import '../../lobby/domain/couple_model.dart';
import '../../pet/data/pet_repository.dart';
import '../../pet/domain/pet_model.dart';
import '../domain/daily_question_bank.dart';

/// Hoja modal minimalista de la Pregunta Diaria:
/// - 1 pregunta nueva al día sin repeticiones (180 preguntas).
/// - Respuesta escrita libre: la de tu pareja permanece oculta/borrosa
///   hasta que tú también envíes la tuya.
class DailyQuestionBottomSheet extends ConsumerStatefulWidget {
  final CoupleModel couple;
  final PetModel pet;

  const DailyQuestionBottomSheet({
    super.key,
    required this.couple,
    required this.pet,
  });

  static void show({
    required BuildContext context,
    required CoupleModel couple,
    required PetModel pet,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DailyQuestionBottomSheet(couple: couple, pet: pet),
    );
  }

  @override
  ConsumerState<DailyQuestionBottomSheet> createState() =>
      _DailyQuestionBottomSheetState();
}

class _DailyQuestionBottomSheetState
    extends ConsumerState<DailyQuestionBottomSheet> {
  final TextEditingController _answerController = TextEditingController();
  bool _isSending = false;
  bool _showHistory = false;

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  Future<void> _submitAnswer({
    required CoupleModel liveCouple,
    required String dateKey,
    required int questionIndex,
  }) async {
    final text = _answerController.text.trim();
    if (text.isEmpty || _isSending) return;
    setState(() => _isSending = true);

    try {
      final user = ref.read(currentUserProvider);
      final uid = user?.id ?? liveCouple.user1Id;
      final uname = user?.name ??
          (uid == liveCouple.user1Id
              ? liveCouple.user1Name
              : (liveCouple.user2Name ?? 'Pareja'));

      final justRevealed =
          await ref.read(lobbyRepositoryProvider).submitDailyQuestionAnswer(
                coupleId: liveCouple.id,
                dateKey: dateKey,
                questionIndex: questionIndex,
                userId: uid,
                userName: uname,
                answerText: text,
              );

      if (justRevealed) {
        final petRepo = ref.read(petRepositoryProvider);
        await petRepo.addCoins(petId: widget.pet.id, amount: 20);
        await petRepo.addExperience(petId: widget.pet.id, expDelta: 25);
        await petRepo.petAnimal(petId: widget.pet.id);
        ref.read(audioServiceProvider).playWin();
      } else {
        ref.read(audioServiceProvider).playTap();
      }

      _answerController.clear();
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final isEn = s.locale.languageCode == 'en';
    final liveCouple =
        ref.watch(currentCoupleProvider(widget.couple.id)).value ?? widget.couple;
    final myUid = ref.watch(currentUserProvider)?.id ?? liveCouple.user1Id;
    final isUser1 = myUid == liveCouple.user1Id;
    final partnerUid = isUser1 ? liveCouple.user2Id : liveCouple.user1Id;
    final myName = isUser1
        ? liveCouple.user1Name
        : (liveCouple.user2Name ?? s.tr('Tú', 'You'));
    final partnerName = isUser1
        ? (liveCouple.user2Name ?? s.tr('Tu pareja', 'Your partner'))
        : liveCouple.user1Name;

    final dateKey = dailyQuestionDateKey();
    final dq = liveCouple.dailyQuestion;
    final isTodayRecord = dq != null && dq['date'] == dateKey;
    final questionIndex = isTodayRecord
        ? ((dq['questionIndex'] as num?)?.toInt() ??
            dailyQuestionIndexFor(liveCouple.id, dateKey))
        : dailyQuestionIndexFor(liveCouple.id, dateKey);
    final entry = getDailyQuestionByIndex(questionIndex);

    final answersMap = (isTodayRecord && dq['answers'] is Map)
        ? Map<String, dynamic>.from(dq['answers'] as Map)
        : <String, dynamic>{};

    final myEntry = answersMap[myUid] is Map
        ? Map<String, dynamic>.from(answersMap[myUid] as Map)
        : null;
    final partnerEntry = (partnerUid != null && answersMap[partnerUid] is Map)
        ? Map<String, dynamic>.from(answersMap[partnerUid] as Map)
        : null;

    final iAnswered = myEntry != null;
    final partnerAnswered = partnerEntry != null;
    final bothRevealed = liveCouple.isSoloMode ? iAnswered : (iAnswered && partnerAnswered);

    return Container(
      decoration: const BoxDecoration(
        color: GarabuTheme.cardSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 22,
      ),
      child: SingleChildScrollView(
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
            const SizedBox(height: 14),

            // Cabecera compacta
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: const Icon(
                    Icons.forum_rounded,
                    color: GarabuTheme.primaryBrown,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('Pregunta de hoy', 'Today\'s Question'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                      Text(
                        entry.category(isEn),
                        style: const TextStyle(
                          fontSize: 12,
                          color: GarabuTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (liveCouple.dailyQuestionHistory.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => setState(() => _showHistory = !_showHistory),
                    icon: Icon(
                      _showHistory
                          ? Icons.today_rounded
                          : Icons.history_rounded,
                      size: 16,
                    ),
                    label: Text(
                      _showHistory
                          ? s.tr('Hoy', 'Today')
                          : s.tr('Historial', 'History'),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: GarabuTheme.primaryBrown,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),

            if (_showHistory)
              _buildHistoryList(liveCouple, isEn, s)
            else ...[
              // Tarjeta principal de la pregunta
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: GarabuTheme.paperWhite,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: GarabuTheme.warmSand, width: 1.4),
                ),
                child: Text(
                  entry.question(isEn),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: GarabuTheme.deepEspresso,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Estado A / B: Aún no respondo
              if (!iAnswered) ...[
                if (partnerAnswered && !liveCouple.isSoloMode) ...[
                  _buildBlurredPartnerCard(partnerName, s),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _answerController,
                  maxLines: 3,
                  maxLength: 240,
                  decoration: InputDecoration(
                    hintText: s.tr('Escribe tu respuesta aquí...', 'Write your answer here...'),
                    hintStyle: const TextStyle(color: GarabuTheme.textSecondary, fontSize: 13.5),
                    filled: true,
                    fillColor: GarabuTheme.paperWhite,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: GarabuTheme.warmSand),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: GarabuTheme.warmSand),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: GarabuTheme.primaryBrown, width: 1.6),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _isSending
                        ? null
                        : () => _submitAnswer(
                              liveCouple: liveCouple,
                              dateKey: dateKey,
                              questionIndex: questionIndex,
                            ),
                    icon: _isSending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 17),
                    label: Text(
                      partnerAnswered && !liveCouple.isSoloMode
                          ? s.tr('Enviar y destapar', 'Send & Reveal')
                          : s.tr('Enviar respuesta', 'Send Answer'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: GarabuTheme.primaryBrown,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ] else if (!bothRevealed) ...[
                // Estado C: Yo ya respondí, esperando a la pareja
                _buildRevealedAnswerCard(
                  author: myName,
                  text: (myEntry['text'] as String?) ?? '',
                  isMine: true,
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.hourglass_top_rounded,
                        color: GarabuTheme.primaryBrown,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.tr(
                            'En espera de $partnerName. Cuando responda se destaparán ambas respuestas.',
                            'Waiting for $partnerName. Both answers unlock as soon as they reply.',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: GarabuTheme.deepEspresso,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                // Estado D: ¡Ambos respondieron — revelación completa!
                _buildRevealedAnswerCard(
                  author: myName,
                  text: (myEntry['text'] as String?) ?? '',
                  isMine: true,
                ),
                if (!liveCouple.isSoloMode && partnerEntry != null) ...[
                  const SizedBox(height: 10),
                  _buildRevealedAnswerCard(
                    author: partnerName,
                    text: (partnerEntry['text'] as String?) ?? '',
                    isMine: false,
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFA5D6A7)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: Color(0xFF2E7D32),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        s.tr(
                          'Completada hoy · +20 monedas y +25 EXP',
                          'Completed today · +20 coins & +25 EXP',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBlurredPartnerCard(String partnerName, AppStrings s) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GarabuTheme.primaryBrown.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_rounded, color: GarabuTheme.primaryBrown, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.tr(
                    '$partnerName ya respondió',
                    '$partnerName already answered',
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 5.5, sigmaY: 5.5),
                    child: Text(
                      s.tr(
                        'Responde primero para descubrir esta respuesta secreta',
                        'Answer first to reveal this secret reply',
                      ),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRevealedAnswerCard({
    required String author,
    required String text,
    required bool isMine,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isMine ? GarabuTheme.paperWhite : const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMine
              ? GarabuTheme.warmSand
              : GarabuTheme.primaryBrown.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            author,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: GarabuTheme.primaryBrown,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            text,
            style: const TextStyle(
              fontSize: 14,
              color: GarabuTheme.deepEspresso,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryList(CoupleModel couple, bool isEn, AppStrings s) {
    final items = couple.dailyQuestionHistory;
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            s.tr('Aún no hay preguntas guardadas.', 'No saved questions yet.'),
            style: const TextStyle(color: GarabuTheme.textSecondary),
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, idx) {
          final item = items[idx];
          final qIdx = (item['questionIndex'] as num?)?.toInt() ?? 0;
          final q = getDailyQuestionByIndex(qIdx);
          final date = (item['date'] as String?) ?? '';
          final answers = item['answers'] is Map
              ? Map<String, dynamic>.from(item['answers'] as Map)
              : <String, dynamic>{};

          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: GarabuTheme.paperWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: GarabuTheme.warmSand),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  date,
                  style: const TextStyle(
                    fontSize: 11,
                    color: GarabuTheme.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  q.question(isEn),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                const SizedBox(height: 8),
                for (final ans in answers.values.whereType<Map>())
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: GarabuTheme.deepEspresso,
                        ),
                        children: [
                          TextSpan(
                            text: '${ans['name'] ?? ''}: ',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: GarabuTheme.primaryBrown,
                            ),
                          ),
                          TextSpan(text: '${ans['text'] ?? ''}'),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
