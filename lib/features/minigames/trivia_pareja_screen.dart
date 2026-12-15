import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/garabu_image.dart';
import '../../core/widgets/notebook_background.dart';
import '../auth/data/auth_repository.dart';
import '../lobby/data/lobby_repository.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/data/pet_repository.dart';
import '../pet/domain/pet_model.dart';
import 'data/trivia_question_bank.dart';

class TriviaParejaScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const TriviaParejaScreen({
    super.key,
    required this.pet,
    this.couple,
  });

  @override
  ConsumerState<TriviaParejaScreen> createState() => _TriviaParejaScreenState();
}

class _TriviaParejaScreenState extends ConsumerState<TriviaParejaScreen>
    with TickerProviderStateMixin {
  final Random _random = Random();

  late AnimationController _bounceController;

  int _currentIndex = 0;
  int? _selectedOptionIndex;
  final List<int> _myAnswers = [];
  Map<String, dynamic>? _localFallbackRound;
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
  }

  @override
  void dispose() {
    _bounceController.dispose();
    _music.dispose();
    super.dispose();
  }

  String _getCurrentUserId() {
    final authUser = ref.read(currentUserProvider);
    return authUser?.id ?? widget.couple?.user1Id ?? 'user_1';
  }

  String _getPartnerUserId() {
    final currentId = _getCurrentUserId();
    if (widget.couple == null) return 'user_2';
    return widget.couple!.user1Id == currentId
        ? (widget.couple!.user2Id ?? 'user_2')
        : widget.couple!.user1Id;
  }

  Map<String, dynamic> _getOrCreateTriviaRound(CoupleModel couple) {
    if (couple.activeTrivia != null &&
        couple.activeTrivia!['questionIndices'] is List &&
        (couple.activeTrivia!['questionIndices'] as List).length == 5) {
      return Map<String, dynamic>.from(couple.activeTrivia!);
    }

    if (_localFallbackRound != null) {
      return Map<String, dynamic>.from(_localFallbackRound!);
    }

    // Selecciona 5 preguntas NO repetidas de nuestro banco de 156 preguntas
    final selectedIndices = pickUnseenTriviaIndices(
      usedIds: couple.usedTriviaIds,
      count: 5,
      random: _random,
    );

    _localFallbackRound = {
      'roundId': 'trivia_${DateTime.now().millisecondsSinceEpoch}',
      'questionIndices': selectedIndices,
      'answers': <String, dynamic>{},
      'status': 'active',
      'createdAt': DateTime.now().toIso8601String(),
    };
    return Map<String, dynamic>.from(_localFallbackRound!);
  }

  Future<void> _submitAnswers(
    CoupleModel currentCouple,
    Map<String, dynamic> activeTrivia,
  ) async {
    final currentUserId = _getCurrentUserId();
    final partnerUserId = _getPartnerUserId();

    final answersMap = Map<String, dynamic>.from(activeTrivia['answers'] ?? {});
    answersMap[currentUserId] = List<int>.from(_myAnswers);
    activeTrivia['answers'] = answersMap;

    final partnerAnswers = answersMap[partnerUserId] as List<dynamic>?;
    final bothCompleted = partnerAnswers != null && partnerAnswers.length == 5;

    if (bothCompleted) {
      activeTrivia['status'] = 'completed';
      int matches = 0;
      for (int i = 0; i < 5; i++) {
        if (_myAnswers[i] == partnerAnswers[i]) {
          matches++;
        }
      }
      activeTrivia['matches'] = matches;

      final earnedCoins = 15 + (matches * 5);
      final petRepo = ref.read(petRepositoryProvider);
      await petRepo.addCoins(petId: widget.pet.id, amount: earnedCoins);
      await petRepo.petAnimal(petId: widget.pet.id);
      await petRepo.addExperience(petId: widget.pet.id, expDelta: 50);

      await ref.read(lobbyRepositoryProvider).recordGameScore(
            coupleId: currentCouple.id,
            gameKey: 'trivia_pareja',
            userId: currentUserId,
            score: matches * 20,
          );
    }

    final usedNow = (activeTrivia['questionIndices'] as List<dynamic>)
        .map((e) => (e as num).toInt())
        .toList();

    final lobbyRepo = ref.read(lobbyRepositoryProvider);
    await lobbyRepo.updateActiveTrivia(
      coupleId: currentCouple.id,
      triviaData: activeTrivia,
    );
    await lobbyRepo.recordUsedTriviaIds(
      coupleId: currentCouple.id,
      newIds: usedNow,
      totalBankSize: kTriviaQuestionBank.length,
    );
  }

  Future<void> _startNewRound(CoupleModel currentCouple) async {
    final selectedIndices = pickUnseenTriviaIndices(
      usedIds: currentCouple.usedTriviaIds,
      count: 5,
      random: _random,
    );

    final newTrivia = {
      'roundId': 'trivia_${DateTime.now().millisecondsSinceEpoch}',
      'questionIndices': selectedIndices,
      'answers': <String, dynamic>{},
      'status': 'active',
      'createdAt': DateTime.now().toIso8601String(),
    };

    setState(() {
      _localFallbackRound = newTrivia;
      _currentIndex = 0;
      _selectedOptionIndex = null;
      _myAnswers.clear();
    });

    await ref.read(lobbyRepositoryProvider).updateActiveTrivia(
          coupleId: currentCouple.id,
          triviaData: newTrivia,
        );
  }

  void _onOptionChosen(
    CoupleModel currentCouple,
    int optionIdx,
    Map<String, dynamic> activeTrivia,
  ) {
    if (_selectedOptionIndex != null) return;

    setState(() {
      _selectedOptionIndex = optionIdx;
      _myAnswers.add(optionIdx);
    });

    _bounceController.forward(from: 0.0);

    Future.delayed(const Duration(milliseconds: 550), () async {
      if (!mounted) return;
      if (_currentIndex + 1 < 5) {
        setState(() {
          _currentIndex++;
          _selectedOptionIndex = null;
        });
      } else {
        await _submitAnswers(currentCouple, activeTrivia);
        if (mounted) setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final isEn = s.locale.languageCode == 'en';
    final coupleAsync = widget.couple != null
        ? ref.watch(currentCoupleProvider(widget.couple!.id))
        : null;
    final currentCouple = coupleAsync?.value ?? widget.couple;

    if (currentCouple == null) {
      return Scaffold(
        body: Center(child: Text(s.tr('Cargando trivia...', 'Loading trivia...'))),
      );
    }

    final u1 = currentCouple.user1Name;
    final u2 = currentCouple.user2Name ?? s.tr('Pareja', 'Partner');
    final currentUserId = _getCurrentUserId();
    final partnerUserId = _getPartnerUserId();
    final partnerName = currentUserId == currentCouple.user1Id ? u2 : u1;

    final activeTrivia = _getOrCreateTriviaRound(currentCouple);
    final answersMap = (activeTrivia['answers'] as Map<dynamic, dynamic>?) ?? {};
    final mySubmittedAnswers = answersMap[currentUserId] as List<dynamic>?;
    final partnerSubmittedAnswers = answersMap[partnerUserId] as List<dynamic>?;

    final iHaveFinished = mySubmittedAnswers != null && mySubmittedAnswers.length == 5;
    final partnerHasFinished =
        partnerSubmittedAnswers != null && partnerSubmittedAnswers.length == 5;

    final recU1 =
        currentCouple.gameRecords['trivia_pareja_${currentCouple.user1Id}'] ?? 0;
    final recU2 =
        currentCouple.gameRecords['trivia_pareja_${currentCouple.user2Id}'] ?? 0;

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Barra superior limpia sin emojis
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: GarabuTheme.deepEspresso,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr('Trivia de Pareja', 'Couple Trivia'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                          Text(
                            s.tr(
                              'Respondan por separado y descubran sus coincidencias',
                              'Answer separately and discover your matches',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              color: GarabuTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: GarabuTheme.paperWhite,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: GarabuTheme.warmSand),
                      ),
                      child: Text(
                        '${s.tr("Récords", "Best")}: $recU1 | $recU2',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: () {
                  if (iHaveFinished && partnerHasFinished) {
                    return _buildMatchResultsView(
                      currentCouple,
                      activeTrivia,
                      mySubmittedAnswers,
                      partnerSubmittedAnswers,
                      u1,
                      u2,
                      isEn,
                      s,
                    );
                  } else if (iHaveFinished && !partnerHasFinished) {
                    return _buildWaitingPartnerView(partnerName, s);
                  } else {
                    return _buildAnsweringView(
                      currentCouple,
                      activeTrivia,
                      u1,
                      u2,
                      isEn,
                      s,
                    );
                  }
                }(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Vista 1: Respondiendo las preguntas
  Widget _buildAnsweringView(
    CoupleModel currentCouple,
    Map<String, dynamic> activeTrivia,
    String u1,
    String u2,
    bool isEn,
    AppStrings s,
  ) {
    final questionIndices =
        (activeTrivia['questionIndices'] as List<dynamic>).map((e) => (e as num).toInt()).toList();
    final qIndex = questionIndices[_currentIndex];
    final currentQ = kTriviaQuestionBank[qIndex % kTriviaQuestionBank.length];
    final options = currentQ.optionsBuilder(u1, u2, isEn);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.tr('Pregunta ${_currentIndex + 1} de 5', 'Question ${_currentIndex + 1} of 5'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
              Text(
                currentQ.category(isEn),
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: GarabuTheme.primaryBrown,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (_currentIndex + 1) / 5.0,
              backgroundColor: GarabuTheme.warmSand.withValues(alpha: 0.35),
              valueColor: const AlwaysStoppedAnimation<Color>(GarabuTheme.primaryBrown),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 16),

          AnimatedBuilder(
            animation: _bounceController,
            builder: (context, child) {
              final val = _bounceController.value;
              final jump = sin(val * pi) * -12.0;
              return Transform.translate(offset: Offset(0, jump), child: child);
            },
            child: SizedBox(
              width: 100,
              height: 100,
              child: GarabuImage(
                imageUrl: widget.pet.bodyImageUrl,
                fit: BoxFit.contain,
              ),
            ),
          ),
          const SizedBox(height: 14),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: GarabuTheme.paperWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: GarabuTheme.warmSand, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Text(
              currentQ.question(isEn),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: GarabuTheme.deepEspresso,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 16),

          Column(
            children: List.generate(options.length, (idx) {
              final isSelected = _selectedOptionIndex == idx;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                  width: double.infinity,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? GarabuTheme.primaryBrown.withValues(alpha: 0.1)
                          : GarabuTheme.paperWhite,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected
                            ? GarabuTheme.primaryBrown
                            : GarabuTheme.warmSand.withValues(alpha: 0.8),
                        width: isSelected ? 2.0 : 1.2,
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _onOptionChosen(currentCouple, idx, activeTrivia),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          child: Row(
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isSelected
                                      ? GarabuTheme.primaryBrown
                                      : GarabuTheme.warmSand.withValues(alpha: 0.3),
                                ),
                                child: Center(
                                  child: Text(
                                    String.fromCharCode(65 + idx),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected
                                          ? Colors.white
                                          : GarabuTheme.deepEspresso,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  options[idx],
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight:
                                        isSelected ? FontWeight.bold : FontWeight.w500,
                                    color: isSelected
                                        ? GarabuTheme.primaryBrown
                                        : GarabuTheme.deepEspresso,
                                  ),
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
            }),
          ),
        ],
      ),
    );
  }

  // Vista 2: En espera de que la pareja responda
  Widget _buildWaitingPartnerView(String partnerName, AppStrings s) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: GarabuTheme.paperWhite,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: GarabuTheme.warmSand, width: 1.8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 110,
                height: 110,
                child: GarabuImage(
                  imageUrl: widget.pet.bodyImageUrl,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                s.tr('Tus respuestas han sido guardadas', 'Your answers are saved'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: GarabuTheme.warmSand.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  s.tr(
                    'En espera de que $partnerName responda...',
                    'Waiting for $partnerName to reply...',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: GarabuTheme.primaryBrown,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                s.tr(
                  'En cuanto ambos respondan esta ronda, podrán entrar aquí para ver en cuántas coincidieron.',
                  'As soon as both of you finish this round, come back here to see how many matched.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: GarabuTheme.textSecondary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GarabuTheme.primaryBrown,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: Text(
                    s.tr('Volver a Casa', 'Back Home'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Vista 3: Resultados de Match entre ambos
  Widget _buildMatchResultsView(
    CoupleModel couple,
    Map<String, dynamic> activeTrivia,
    List<dynamic> myAnswers,
    List<dynamic> partnerAnswers,
    String u1,
    String u2,
    bool isEn,
    AppStrings s,
  ) {
    final questionIndices =
        (activeTrivia['questionIndices'] as List<dynamic>).map((e) => (e as num).toInt()).toList();
    final currentUserId = _getCurrentUserId();
    final user1Answers = currentUserId == couple.user1Id ? myAnswers : partnerAnswers;
    final user2Answers = currentUserId == couple.user1Id ? partnerAnswers : myAnswers;

    int matchCount = 0;
    for (int i = 0; i < 5; i++) {
      if (user1Answers[i] == user2Answers[i]) {
        matchCount++;
      }
    }
    final matchPercent = (matchCount / 5.0 * 100).round();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: GarabuTheme.paperWhite,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  s.tr('Resultados de Coincidencia', 'Match Results'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.tr(
                    '$matchCount de 5 respuestas coincidieron ($matchPercent% Match)',
                    '$matchCount of 5 answers matched ($matchPercent% Match)',
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.primaryBrown,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFFD54F)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Text(
                        '+${15 + (matchCount * 5)} ${s.tr("Monedas", "Coins")}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: Color(0xFFE65100),
                        ),
                      ),
                      const Text(
                        '+50 EXP',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: Color(0xFF2E7D32),
                        ),
                      ),
                      Text(
                        s.tr('Ánimo +', 'Mood +'),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: Color(0xFFC2185B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          ...List.generate(5, (idx) {
            final qIndex = questionIndices[idx];
            final q = kTriviaQuestionBank[qIndex % kTriviaQuestionBank.length];
            final options = q.optionsBuilder(u1, u2, isEn);
            final ans1 = (user1Answers[idx] as num).toInt().clamp(0, options.length - 1);
            final ans2 = (user2Answers[idx] as num).toInt().clamp(0, options.length - 1);
            final isMatch = ans1 == ans2;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isMatch ? const Color(0xFFE8F5E9) : GarabuTheme.paperWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isMatch
                      ? const Color(0xFF81C784)
                      : GarabuTheme.warmSand.withValues(alpha: 0.8),
                  width: isMatch ? 1.8 : 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isMatch
                              ? const Color(0xFF2E7D32)
                              : GarabuTheme.textSecondary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isMatch
                              ? s.tr('COINCIDENCIA', 'MATCH')
                              : s.tr('DIFERENTES', 'DIFFERENT'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        s.tr('Pregunta ${idx + 1}', 'Question ${idx + 1}'),
                        style: const TextStyle(
                          fontSize: 11,
                          color: GarabuTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    q.question(isEn),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (isMatch)
                    Text(
                      '${s.tr("Ambos eligieron", "Both chose")}: ${options[ans1]}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF2E7D32),
                      ),
                    )
                  else ...[
                    Text(
                      '$u1: ${options[ans1]}',
                      style: const TextStyle(fontSize: 12, color: GarabuTheme.deepEspresso),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$u2: ${options[ans2]}',
                      style: const TextStyle(fontSize: 12, color: GarabuTheme.deepEspresso),
                    ),
                  ],
                ],
              ),
            );
          }),

          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => _startNewRound(couple),
              style: ElevatedButton.styleFrom(
                backgroundColor: GarabuTheme.primaryBrown,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              child: Text(
                s.tr('Iniciar Nueva Ronda de Trivia', 'Start New Trivia Round'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              s.tr('Volver a Casa', 'Back Home'),
              style: const TextStyle(color: GarabuTheme.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
