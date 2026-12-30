import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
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
  int _tab = 0; // 0 = Votar, 1 = Participar, 2 = Historial
  bool _loading = true;
  bool _submitting = false;
  bool _alreadySubmitted = false;
  bool _claimingPrize = false;

  Timer? _countdownTimer;
  ContestAdminConfig _adminConfig = const ContestAdminConfig();
  late ContestScheduleStatus _schedule;
  late String _weekId;
  late String _prevWeekId;
  late WeeklyContestTheme _theme;

  List<ContestEntry> _allCurrentEntries = [];
  List<ContestEntry> _prevEntries = [];
  List<ContestEntry> _voteQueue = [];
  List<ContestEntry> _prevWinners = const [];

  @override
  void initState() {
    super.initState();
    _weekId = BeautyContestRepository.weekIdFor();
    _prevWeekId = BeautyContestRepository.previousWeekIdFor();
    _theme = BeautyContestRepository.themeForWeek();
    _schedule = BeautyContestRepository.computeScheduleStatus();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _schedule = BeautyContestRepository.computeScheduleStatus(config: _adminConfig);
      });
    });
    _loadContest();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadContest() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final repo = ref.read(beautyContestRepositoryProvider);
    final config = await repo.getAdminConfig();
    final activeWeek = (config.overrideContestId != null && config.overrideContestId!.isNotEmpty)
        ? config.overrideContestId!
        : BeautyContestRepository.weekIdFor();
    final prevWeek = BeautyContestRepository.previousWeekIdFor();

    final results = await Future.wait([
      repo.getEntries(activeWeek),
      repo.getMyVotedPetIds(activeWeek, widget.voterUid),
      repo.getEntries(prevWeek),
    ]);

    final allEntries = results[0] as List<ContestEntry>;
    final votedIds = results[1] as Set<String>;
    final prevEntries = results[2] as List<ContestEntry>;

    final prevWinners = BeautyContestRepository.computeWinners(prevEntries);

    final mine = allEntries.any((e) => e.petId == widget.pet.id);
    final queue = allEntries
        .where((e) => e.petId != widget.pet.id && !votedIds.contains(e.petId))
        .toList()
      ..shuffle();

    if (!mounted) return;
    setState(() {
      _adminConfig = config;
      _weekId = activeWeek;
      _prevWeekId = prevWeek;
      _theme = BeautyContestRepository.themeForWeek(null, config.overrideThemeId);
      _schedule = BeautyContestRepository.computeScheduleStatus(config: config);
      _alreadySubmitted = mine;
      _allCurrentEntries = allEntries;
      _prevEntries = prevEntries;
      _voteQueue = queue;
      _prevWinners = prevWinners;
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
    if (!_schedule.isOpen) return;
    ref.read(audioServiceProvider).playTap();
    setState(() {
      _voteQueue.removeWhere((e) => e.petId == entry.petId);
    });
    try {
      await ref.read(beautyContestRepositoryProvider).castVote(
            weekId: _weekId,
            entryPetId: entry.petId,
            voterUid: widget.voterUid,
            isLike: isLike,
          );
    } catch (_) {
      if (mounted) {
        setState(() {
          if (!_voteQueue.any((e) => e.petId == entry.petId)) {
            _voteQueue.insert(0, entry);
          }
        });
        final s = ref.read(appStringsProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr('No se pudo registrar el voto. Revisa tu conexión.', 'Could not save vote. Check your connection.'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _onReportEntry(ContestEntry entry) async {
    ref.read(audioServiceProvider).playTap();
    setState(() {
      _voteQueue.removeWhere((e) => e.petId == entry.petId);
    });
    try {
      if (Firebase.apps.isNotEmpty) {
        await FirebaseFirestore.instance.collection('ugc_reports').add({
          'reporterId': widget.voterUid,
          'targetPetId': entry.petId,
          'targetPetName': entry.petName,
          'targetOwners': entry.owners,
          'weekId': _weekId,
          'source': 'beauty_contest',
          'reason': 'inappropriate_drawing',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
      }
    } catch (_) {}
    if (mounted) {
      final s = ref.read(appStringsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr('Reporte enviado. Gracias por mantener Garabu seguro.', 'Report sent. Thanks for keeping Garabu safe.'),
          ),
        ),
      );
    }
  }

  Future<void> _onSubmitPet() async {
    if (_submitting || !_schedule.isOpen) return;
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
      await _loadContest();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _claimWinnerPrize() async {
    final myWinIndex = _prevWinners.indexWhere((e) => e.petId == widget.pet.id);
    if (_claimingPrize || myWinIndex == -1) return;
    setState(() => _claimingPrize = true);
    final prize = _adminConfig.prizeCoins;
    final claimed = await ref
        .read(beautyContestRepositoryProvider)
        .markPrizeClaimed(_prevWeekId, widget.pet.id);
    if (claimed) {
      await ref.read(petRepositoryProvider).awardPrizeCoins(
            petId: widget.pet.id,
            coinsDelta: prize,
            expDelta: 120,
          );
      ref.read(audioServiceProvider).playWin();
    }
    if (mounted) {
      setState(() {
        _claimingPrize = false;
        _prevWinners = [
          for (final w in _prevWinners)
            if (w.petId == widget.pet.id)
              ContestEntry(
                petId: w.petId,
                petName: w.petName,
                owners: w.owners,
                spriteBase64: w.spriteBase64,
                likes: w.likes,
                dislikes: w.dislikes,
                prizeClaimed: true,
              )
            else
              w,
        ];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final themeTitle = (_adminConfig.customThemeTitle != null &&
            _adminConfig.customThemeTitle!.trim().isNotEmpty)
        ? _adminConfig.customThemeTitle!.trim()
        : (s.isEn ? _theme.titleEn : _theme.titleEs);
    final prize = _adminConfig.prizeCoins;
    final iWonLastWeek = _prevWinners.any(
      (w) => w.petId == widget.pet.id && !w.prizeClaimed,
    );
    final isTieWin = _prevWinners.length > 1;
    final winnerNames = _prevWinners.map((w) => w.petName).join(', ');
    final countdownText = BeautyContestRepository.formatCountdown(_schedule.remaining);

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.86),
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

          // Encabezado + Temática + Premio 5000 + Cuenta regresiva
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
                        Text(
                          '+$prize',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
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
          const SizedBox(height: 8),

          // Cuenta regresiva semanal (Dom 7 PM cierra -> Lun 7 AM abre)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: _schedule.isOpen ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _schedule.isOpen ? const Color(0xFF81C784) : const Color(0xFFFFB74D),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.timer_outlined,
                  size: 15,
                  color: _schedule.isOpen ? const Color(0xFF2E7D32) : const Color(0xFFE65100),
                ),
                const SizedBox(width: 6),
                Text(
                  _schedule.isOpen
                      ? s.tr('Cierra en $countdownText', 'Ends in $countdownText')
                      : s.tr('Próximo concurso en $countdownText', 'Opens in $countdownText'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _schedule.isOpen ? const Color(0xFF1B5E20) : const Color(0xFFBF360C),
                  ),
                ),
              ],
            ),
          ),

          if (_prevWinners.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFFD54F)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.emoji_events_rounded, size: 18, color: Color(0xFFFFA000)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isTieWin
                          ? s.tr(
                              '¡Empate! Ganadores: $winnerNames',
                              'Tie! Co-winners: $winnerNames',
                            )
                          : s.tr(
                              'Último ganador: $winnerNames',
                              'Last winner: $winnerNames',
                            ),
                      maxLines: 2,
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
                        s.tr('Reclamar +$prize', 'Claim +$prize'),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 10),

          // 3 Pestañas limpias: Votar / Participar / Historial
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: GarabuTheme.warmSand.withValues(alpha: 0.32),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                _buildTabBtn(0, s.tr('Votar', 'Vote')),
                _buildTabBtn(1, s.tr('Participar', 'Enter')),
                _buildTabBtn(2, s.tr('Historial', 'History')),
              ],
            ),
          ),

          const SizedBox(height: 14),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 42),
              child: CircularProgressIndicator(color: GarabuTheme.primaryBrown),
            )
          else if (_tab == 0)
            _buildVoteTab(s)
          else if (_tab == 1)
            _buildEnterTab(s)
          else
            Flexible(child: _buildHistoryTab(s)),
        ],
      ),
    );
  }

  Widget _buildTabBtn(int index, String label) {
    final active = _tab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: active ? GarabuTheme.deepEspresso : GarabuTheme.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVoteTab(AppStrings s) {
    if (!_schedule.isOpen) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 34),
        child: Column(
          children: [
            const Icon(Icons.lock_clock_rounded, size: 44, color: GarabuTheme.primaryBrown),
            const SizedBox(height: 10),
            Text(
              s.tr('Votaciones cerradas por hoy', 'Voting is currently closed'),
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
          width: 186,
          height: 186,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: GarabuTheme.warmSand, width: 1.8),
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
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: () => _onVote(current, false),
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE53935), width: 2),
                ),
                child: const Icon(Icons.thumb_down_rounded, color: Color(0xFFD32F2F), size: 26),
              ),
            ),
            const SizedBox(width: 34),
            InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: () => _onVote(current, true),
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF43A047), width: 2),
                ),
                child: const Icon(Icons.thumb_up_rounded, color: Color(0xFF2E7D32), size: 26),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () => _onReportEntry(current),
          icon: const Icon(Icons.flag_outlined, size: 15, color: GarabuTheme.textSecondary),
          label: Text(
            s.tr('Reportar diseño', 'Report design'),
            style: const TextStyle(fontSize: 11.5, color: GarabuTheme.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _buildEnterTab(AppStrings s) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 170,
          height: 170,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: _theme.accent.withValues(alpha: 0.55), width: 1.8),
          ),
          child: GarabuPetAvatar(
            pet: widget.pet,
            size: 144,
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
            onPressed: (_submitting || !_schedule.isOpen) ? null : _onSubmitPet,
            icon: Icon(
              _alreadySubmitted ? Icons.check_circle_rounded : Icons.auto_awesome_rounded,
              size: 19,
            ),
            label: Text(
              !_schedule.isOpen
                  ? s.tr('Abre el lunes 7:00 AM', 'Opens Monday 7:00 AM')
                  : (_alreadySubmitted
                      ? s.tr('Actualizar look', 'Update look')
                      : s.tr('Postular a ${widget.pet.name}', 'Enter ${widget.pet.name}')),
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

  /// Galería de looks postulados (semana actual SIN votos para proteger la votación a ciegas + semana anterior).
  Widget _buildHistoryTab(AppStrings s) {
    if (_allCurrentEntries.isEmpty && _prevEntries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 34),
        child: Text(
          s.tr('Aún no hay looks publicados', 'No looks submitted yet'),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: GarabuTheme.textSecondary,
          ),
        ),
      );
    }

    Widget buildGrid(List<ContestEntry> list, {required bool showLikes}) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: list.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.80,
        ),
        itemBuilder: (_, i) {
          final e = list[i];
          final bytes = _decodeBase64(e.spriteBase64);
          return Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: GarabuTheme.warmSand),
            ),
            child: Column(
              children: [
                Expanded(
                  child: bytes != null
                      ? Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true)
                      : const Icon(Icons.pets_rounded, color: GarabuTheme.primaryBrown),
                ),
                const SizedBox(height: 4),
                Text(
                  e.petName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                if (showLikes)
                  Text(
                    '♥ ${e.likes}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFE91E63),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_allCurrentEntries.isNotEmpty) ...[
            Text(
              s.tr('Looks de esta semana (${_allCurrentEntries.length})',
                  'This week\'s looks (${_allCurrentEntries.length})'),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: GarabuTheme.deepEspresso,
              ),
            ),
            const SizedBox(height: 8),
            buildGrid(_allCurrentEntries, showLikes: !_schedule.isOpen),
          ],
          if (_prevEntries.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              s.tr('Semana pasada (${_prevEntries.length})',
                  'Last week (${_prevEntries.length})'),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: GarabuTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            buildGrid(_prevEntries, showLikes: true),
          ],
        ],
      ),
    );
  }
}
