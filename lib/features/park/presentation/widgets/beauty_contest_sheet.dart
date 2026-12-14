import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/services/audio_service.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../../canvas/presentation/widgets/eye_widget.dart';
import '../../../minigames/widgets/garabu_minigame_widgets.dart';
import '../../../pet/data/pet_repository.dart';
import '../../../pet/domain/pet_model.dart';
import '../../data/beauty_contest_repository.dart';

class BeautyContestSheet extends ConsumerStatefulWidget {
  final PetModel pet;
  final String ownersLabel;
  final String voterUid;
  final String capturedSpriteBase64;

  const BeautyContestSheet({
    super.key,
    required this.pet,
    required this.ownersLabel,
    required this.voterUid,
    required this.capturedSpriteBase64,
  });

  static void show({
    required BuildContext context,
    required PetModel pet,
    required String ownersLabel,
    required String voterUid,
    required String capturedSpriteBase64,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BeautyContestSheet(
        pet: pet,
        ownersLabel: ownersLabel,
        voterUid: voterUid,
        capturedSpriteBase64: capturedSpriteBase64,
      ),
    );
  }

  @override
  ConsumerState<BeautyContestSheet> createState() => _BeautyContestSheetState();
}

class _BeautyContestSheetState extends ConsumerState<BeautyContestSheet> {
  int _tab = 0; // 0 = Votar, 1 = Participar
  bool _loading = true;
  bool _submitting = false;
  bool _alreadySubmitted = false;
  bool _claimingPrize = false;

  late final String _weekId;
  late final String _prevWeekId;
  late final WeeklyContestTheme _theme;

  List<ContestEntry> _voteQueue = [];
  ContestEntry? _prevWinner;

  @override
  void initState() {
    super.initState();
    _weekId = BeautyContestRepository.weekIdFor();
    _prevWeekId = BeautyContestRepository.previousWeekIdFor();
    _theme = BeautyContestRepository.themeForWeek();
    _loadContest();
  }

  Future<void> _loadContest() async {
    setState(() => _loading = true);
    final repo = ref.read(beautyContestRepositoryProvider);
    final results = await Future.wait([
      repo.getEntries(_weekId),
      repo.getMyVotedPetIds(_weekId, widget.voterUid),
      repo.getPreviousWeekWinner(),
    ]);

    final allEntries = results[0] as List<ContestEntry>;
    final votedIds = results[1] as Set<String>;
    final prevWinner = results[2] as ContestEntry?;

    final mine = allEntries.any((e) => e.petId == widget.pet.id);
    final queue = allEntries
        .where((e) => e.petId != widget.pet.id && !votedIds.contains(e.petId))
        .toList()
      ..shuffle();

    if (!mounted) return;
    setState(() {
      _alreadySubmitted = mine;
      _voteQueue = queue;
      _prevWinner = prevWinner;
      _loading = false;
    });
  }

  Uint8List? _decodeBase64(String raw) {
    if (raw.isEmpty) return null;
    try {
      final clean = raw.contains('base64,') ? raw.split('base64,').last : raw;
      return base64Decode(clean.trim());
    } catch (_) {
      return null;
    }
  }

  Future<void> _onVote(ContestEntry entry, bool isLike) async {
    ref.read(audioServiceProvider).playTap();
    setState(() {
      _voteQueue.removeWhere((e) => e.petId == entry.petId);
    });
    await ref.read(beautyContestRepositoryProvider).castVote(
          weekId: _weekId,
          entryPetId: entry.petId,
          voterUid: widget.voterUid,
          isLike: isLike,
        );
  }

  Future<void> _onSubmitPet() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    ref.read(audioServiceProvider).playWin();
    try {
      await ref.read(beautyContestRepositoryProvider).submitEntry(
            weekId: _weekId,
            petId: widget.pet.id,
            petName: widget.pet.name,
            owners: widget.ownersLabel,
            spriteBase64: widget.capturedSpriteBase64,
          );
      if (mounted) {
        setState(() => _alreadySubmitted = true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _claimWinnerPrize() async {
    if (_claimingPrize || _prevWinner == null) return;
    setState(() => _claimingPrize = true);
    final claimed = await ref
        .read(beautyContestRepositoryProvider)
        .markPrizeClaimed(_prevWeekId, widget.pet.id);
    if (claimed) {
      await ref.read(petRepositoryProvider).applyMinigameOutcome(
            petId: widget.pet.id,
            coinsDelta: kWeeklyContestPrizeCoins,
            expDelta: 80,
          );
      ref.read(audioServiceProvider).playWin();
    }
    if (mounted) {
      setState(() {
        _claimingPrize = false;
        if (_prevWinner != null) {
          _prevWinner = ContestEntry(
            petId: _prevWinner!.petId,
            petName: _prevWinner!.petName,
            owners: _prevWinner!.owners,
            spriteBase64: _prevWinner!.spriteBase64,
            likes: _prevWinner!.likes,
            dislikes: _prevWinner!.dislikes,
            prizeClaimed: true,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final themeTitle = s.isEn ? _theme.titleEn : _theme.titleEs;
    final iWonLastWeek = _prevWinner != null &&
        _prevWinner!.petId == widget.pet.id &&
        !_prevWinner!.prizeClaimed;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.84),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
      decoration: const BoxDecoration(
        color: Color(0xFFFDF8EE),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: GarabuTheme.warmSand,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 12),

          // Encabezado + Temática de la semana
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _theme.accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(_theme.icon, size: 22, color: _theme.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.fashionContest,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            themeTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: _theme.accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.monetization_on_rounded,
                            size: 13, color: Color(0xFFFFA000)),
                        const SizedBox(width: 2),
                        const Text(
                          '+$kWeeklyContestPrizeCoins',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFE65100),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),

          // Ganador semana anterior (si existe)
          if (_prevWinner != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFFD54F)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.emoji_events_rounded, size: 19, color: Color(0xFFFFA000)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.tr(
                        'Último ganador: ${_prevWinner!.petName}',
                        'Last winner: ${_prevWinner!.petName}',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ),
                  if (iWonLastWeek)
                    ElevatedButton(
                      onPressed: _claimingPrize ? null : _claimWinnerPrize,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFA000),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: const Size(0, 30),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        s.tr('Reclamar', 'Claim'),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Pestañas minimalistas: Votar / Participar
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: GarabuTheme.warmSand.withValues(alpha: 0.32),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _tab = 0),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _tab == 0 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        s.tr('Votar', 'Vote'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: _tab == 0
                              ? GarabuTheme.deepEspresso
                              : GarabuTheme.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _tab = 1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _tab == 1 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        s.tr('Participar', 'Enter'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: _tab == 1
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

          const SizedBox(height: 16),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 42),
              child: CircularProgressIndicator(color: GarabuTheme.primaryBrown),
            )
          else if (_tab == 0)
            _buildVoteTab(s)
          else
            _buildEnterTab(s),
        ],
      ),
    );
  }

  Widget _buildVoteTab(AppStrings s) {
    if (_voteQueue.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 34),
        child: Column(
          children: [
            const Icon(Icons.check_circle_outline_rounded,
                size: 46, color: GarabuTheme.primaryBrown),
            const SizedBox(height: 10),
            Text(
              s.tr('¡Ya votaste por todos!', 'All caught up!'),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: GarabuTheme.deepEspresso,
              ),
            ),
          ],
        ),
      );
    }

    final current = _voteQueue.first;
    final imgBytes = _decodeBase64(current.spriteBase64);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 190,
          height: 190,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: GarabuTheme.warmSand, width: 1.8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: imgBytes != null
              ? Image.memory(imgBytes, fit: BoxFit.contain, gaplessPlayback: true)
              : const Icon(Icons.pets_rounded, size: 72, color: GarabuTheme.primaryBrown),
        ),
        const SizedBox(height: 10),
        Text(
          current.petName,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: GarabuTheme.deepEspresso,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Dislike
            InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: () => _onVote(current, false),
              child: Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE53935), width: 2),
                ),
                child: const Icon(
                  Icons.thumb_down_rounded,
                  color: Color(0xFFD32F2F),
                  size: 28,
                ),
              ),
            ),
            const SizedBox(width: 34),
            // Like
            InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: () => _onVote(current, true),
              child: Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF43A047), width: 2),
                ),
                child: const Icon(
                  Icons.thumb_up_rounded,
                  color: Color(0xFF2E7D32),
                  size: 28,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _buildEnterTab(AppStrings s) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 174,
          height: 174,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: _theme.accent.withValues(alpha: 0.55), width: 1.8),
          ),
          child: GarabuPetAvatar(
            pet: widget.pet,
            size: 148,
            emotion: PetEmotion.happy,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          widget.pet.name,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: GarabuTheme.deepEspresso,
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _submitting ? null : _onSubmitPet,
            icon: Icon(
              _alreadySubmitted ? Icons.check_circle_rounded : Icons.auto_awesome_rounded,
              size: 19,
            ),
            label: Text(
              _alreadySubmitted
                  ? s.tr('Actualizar look', 'Update look')
                  : s.tr('Postular a ${widget.pet.name}', 'Enter ${widget.pet.name}'),
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _theme.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
      ],
    );
  }
}
