import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/services/audio_service.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../../minigames/widgets/game_custom_icon.dart';
import '../../../minigames/widgets/p2p_game_shell.dart';
import '../../domain/park_pet.dart';

class Park2v2LobbySlot {
  final int slot;
  final String petId;
  final String petName;
  final String userId;
  final String userName;
  final bool isMe;

  const Park2v2LobbySlot({
    required this.slot,
    required this.petId,
    required this.petName,
    required this.userId,
    required this.userName,
    required this.isMe,
  });

  factory Park2v2LobbySlot.fromMap(Map<String, dynamic> map) {
    return Park2v2LobbySlot(
      slot: (map['slot'] as num?)?.toInt() ?? 0,
      petId: (map['petId'] as String?) ?? '',
      petName: (map['petName'] as String?) ?? 'Garabu',
      userId: (map['userId'] as String?) ?? '',
      userName: (map['userName'] as String?) ?? '',
      isMe: map['isMe'] == true,
    );
  }
}

class Park2v2PendingSlotInvite {
  final String inviteId;
  final String targetPetId;
  final String targetName;

  const Park2v2PendingSlotInvite({
    required this.inviteId,
    required this.targetPetId,
    required this.targetName,
  });

  factory Park2v2PendingSlotInvite.fromMap(Map<String, dynamic> map) {
    return Park2v2PendingSlotInvite(
      inviteId: (map['inviteId'] as String?) ?? '',
      targetPetId: (map['targetPetId'] as String?) ?? '',
      targetName: (map['targetName'] as String?) ?? 'Vecino',
    );
  }
}

class Park2v2LobbyState {
  final String lobbyId;
  final String gameKey;
  final int mySlot;
  final bool isHost;
  final int filledCount;
  final bool canStart;
  final List<Park2v2LobbySlot?> slots;
  final Map<int, Park2v2PendingSlotInvite> pendingBySlot;

  const Park2v2LobbyState({
    required this.lobbyId,
    required this.gameKey,
    required this.mySlot,
    required this.isHost,
    required this.filledCount,
    required this.canStart,
    required this.slots,
    required this.pendingBySlot,
  });

  factory Park2v2LobbyState.fromServerMap(Map<String, dynamic> map) {
    final rawSlots = (map['slots'] as List<dynamic>?) ?? const [null, null, null, null];
    final parsedSlots = List<Park2v2LobbySlot?>.generate(4, (i) {
      final item = i < rawSlots.length ? rawSlots[i] : null;
      if (item is Map) {
        return Park2v2LobbySlot.fromMap(Map<String, dynamic>.from(item));
      }
      return null;
    });

    final pendingMap = <int, Park2v2PendingSlotInvite>{};
    final rawPending = map['pendingBySlot'];
    if (rawPending is Map) {
      rawPending.forEach((k, v) {
        final idx = int.tryParse(k.toString());
        if (idx != null && v is Map) {
          pendingMap[idx] = Park2v2PendingSlotInvite.fromMap(Map<String, dynamic>.from(v));
        }
      });
    }

    return Park2v2LobbyState(
      lobbyId: (map['lobbyId'] as String?) ?? '',
      gameKey: (map['gameKey'] as String?) ?? 'p2p_2v2_hockey',
      mySlot: (map['mySlot'] as num?)?.toInt() ?? 0,
      isHost: map['isHost'] == true,
      filledCount: (map['filledCount'] as num?)?.toInt() ??
          parsedSlots.where((s) => s != null).length,
      canStart: map['canStart'] == true,
      slots: parsedSlots,
      pendingBySlot: pendingMap,
    );
  }

  bool canInviteSlot(int slotIndex) {
    if (slotIndex < 1 || slotIndex > 3) return false;
    if (slots[slotIndex] != null) return false;
    if (isHost) return true;
    final sameTeam = (mySlot < 2 && slotIndex < 2) || (mySlot >= 2 && slotIndex >= 2);
    return sameTeam;
  }
}

class IncomingLobby2v2Invite {
  final String inviteId;
  final String lobbyId;
  final String gameKey;
  final int slotIndex;
  final String team;
  final String fromPetId;
  final String fromName;

  const IncomingLobby2v2Invite({
    required this.inviteId,
    required this.lobbyId,
    required this.gameKey,
    required this.slotIndex,
    required this.team,
    required this.fromPetId,
    required this.fromName,
  });
}

/// Overlay de sala previa para juegos 2 vs 2 (estrictamente 4 jugadores reales, sin bots).
/// Permite invitar a vecinos conectados en el mismo parquecito para rellenar espacios vacíos.
class Park2v2LobbyOverlay extends ConsumerWidget {
  final Park2v2LobbyState lobby;
  final List<ParkPet> roomPets;
  final void Function(int slotIndex, ParkPet target) onInviteNeighbor;
  final void Function(String inviteId) onCancelSlotInvite;
  final VoidCallback onStartMatch;
  final VoidCallback onLeaveLobby;

  const Park2v2LobbyOverlay({
    super.key,
    required this.lobby,
    required this.roomPets,
    required this.onInviteNeighbor,
    required this.onCancelSlotInvite,
    required this.onStartMatch,
    required this.onLeaveLobby,
  });

  List<ParkPet> _invitableNeighbors() {
    // Contamos cuántos jugadores de cada mascota ya están sentados en la sala
    final seatedCountByPet = <String, int>{};
    for (final s in lobby.slots) {
      if (s != null) {
        seatedCountByPet[s.petId] = (seatedCountByPet[s.petId] ?? 0) + 1;
      }
    }
    final pendingPetIds = lobby.pendingBySlot.values.map((e) => e.targetPetId).toSet();

    return roomPets.where((p) {
      if (pendingPetIds.contains(p.id)) return false;
      final alreadySeated = seatedCountByPet[p.id] ?? 0;
      return alreadySeated < (p.onlineOwners < 1 ? 1 : p.onlineOwners);
    }).toList();
  }

  void _openNeighborPicker(BuildContext context, WidgetRef ref, int slotIndex, AppStrings s) {
    ref.read(audioServiceProvider).playTap();
    final candidates = _invitableNeighbors();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        decoration: const BoxDecoration(
          color: Color(0xFFFDF8EE),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: GarabuTheme.warmSand,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.person_add_alt_1_rounded,
                      size: 20, color: GarabuTheme.primaryBrown),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.tr(
                        'Invitar del parquecito (${slotIndex < 2 ? "Equipo A" : "Equipo B"})',
                        'Invite from park (${slotIndex < 2 ? "Team A" : "Team B"})',
                      ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (candidates.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  child: Center(
                    child: Text(
                      s.tr(
                        'No hay más personas disponibles en este parquecito ahora.',
                        'No other players available in this park right now.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.42),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: candidates.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final neighbor = candidates[i];
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: GarabuTheme.warmSand),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFDF8EE),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: GarabuTheme.warmSand),
                              ),
                              child: neighbor.spriteBytes != null
                                  ? Image.memory(
                                      neighbor.spriteBytes!,
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                    )
                                  : const Icon(Icons.pets_rounded,
                                      size: 20, color: GarabuTheme.primaryBrown),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    neighbor.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: GarabuTheme.deepEspresso,
                                    ),
                                  ),
                                  if (neighbor.owners.isNotEmpty)
                                    Text(
                                      neighbor.owners,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: GarabuTheme.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            ElevatedButton(
                              onPressed: () {
                                ref.read(audioServiceProvider).playTap();
                                Navigator.of(ctx).pop();
                                onInviteNeighbor(slotIndex, neighbor);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: GarabuTheme.primaryBrown,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                minimumSize: const Size(0, 32),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                s.tr('Invitar', 'Invite'),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    final missing = (4 - lobby.filledCount).clamp(0, 4);

    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: Center(
          child: SingleChildScrollView(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF8EE),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: GarabuTheme.primaryBrown, width: 2.0),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header
                  Row(
                    children: [
                      GameCustomIcon(gameId: lobby.gameKey, size: 42),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p2pGameDisplayTitle(lobby.gameKey, isEn: s.isEn),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: GarabuTheme.deepEspresso,
                              ),
                            ),
                            Text(
                              s.tr('Sala 2 vs 2 · Sin bots', '2 vs 2 Room · No bots'),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: GarabuTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: lobby.canStart
                              ? const Color(0xFFE8F5E9)
                              : const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: lobby.canStart
                                ? const Color(0xFF43A047)
                                : const Color(0xFFFFB74D),
                          ),
                        ),
                        child: Text(
                          '${lobby.filledCount}/4',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: lobby.canStart
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFFE65100),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Equipo A
                  _buildTeamSection(
                    context: context,
                    ref: ref,
                    s: s,
                    title: s.tr('Equipo A', 'Team A'),
                    accentColor: GarabuTheme.primaryBrown,
                    slotIndices: const [0, 1],
                  ),
                  const SizedBox(height: 10),
                  // Equipo B
                  _buildTeamSection(
                    context: context,
                    ref: ref,
                    s: s,
                    title: s.tr('Equipo B', 'Team B'),
                    accentColor: const Color(0xFFD81B60),
                    slotIndices: const [2, 3],
                  ),

                  const SizedBox(height: 16),

                  // Botones de acción
                  if (lobby.isHost)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: onLeaveLobby,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: GarabuTheme.textSecondary,
                              side: const BorderSide(color: GarabuTheme.warmSand, width: 1.5),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              s.tr('Cerrar sala', 'Close room'),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: lobby.canStart ? onStartMatch : null,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2E7D32),
                              disabledBackgroundColor: GarabuTheme.warmSand,
                              foregroundColor: Colors.white,
                              disabledForegroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              lobby.canStart
                                  ? s.tr('Iniciar partida', 'Start match')
                                  : s.tr(
                                      missing == 1
                                          ? 'Falta 1 jugador'
                                          : 'Faltan $missing jugadores',
                                      missing == 1
                                          ? 'Need 1 more player'
                                          : 'Need $missing more players',
                                    ),
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Column(
                      children: [
                        Text(
                          lobby.canStart
                              ? s.tr(
                                  '¡4/4 listos! Esperando que el anfitrión inicie...',
                                  '4/4 ready! Waiting for host to start...',
                                )
                              : s.tr(
                                  'Esperando jugadores (${lobby.filledCount}/4)...',
                                  'Waiting for players (${lobby.filledCount}/4)...',
                                ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: GarabuTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: onLeaveLobby,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFD32F2F),
                              side: const BorderSide(color: Color(0xFFEF9A9A), width: 1.4),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              s.tr('Salir de la sala', 'Leave room'),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTeamSection({
    required BuildContext context,
    required WidgetRef ref,
    required AppStrings s,
    required String title,
    required Color accentColor,
    required List<int> slotIndices,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withValues(alpha: 0.35), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  color: accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < slotIndices.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _buildSlotRow(context, ref, s, slotIndices[i], accentColor),
          ],
        ],
      ),
    );
  }

  Widget _buildSlotRow(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
    int slotIndex,
    Color accentColor,
  ) {
    final seated = lobby.slots[slotIndex];
    final pending = lobby.pendingBySlot[slotIndex];

    if (seated != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: seated.isMe ? accentColor.withValues(alpha: 0.08) : const Color(0xFFFAF6EE),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: seated.isMe ? accentColor.withValues(alpha: 0.5) : GarabuTheme.warmSand,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.check_circle_rounded, size: 18, color: accentColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                seated.userName.isNotEmpty && seated.userName != seated.petName
                    ? '${seated.petName} (${seated.userName})'
                    : seated.petName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
            ),
            if (slotIndex == 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFFD54F)),
                ),
                child: Text(
                  s.tr('Anfitrión', 'Host'),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFE65100),
                  ),
                ),
              )
            else if (seated.isMe)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  s.tr('Tú', 'You'),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (pending != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFFD54F)),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFFE65100),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.tr(
                  'Invitado: ${pending.targetName}...',
                  'Invited: ${pending.targetName}...',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
            ),
            if (lobby.canInviteSlot(slotIndex))
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onCancelSlotInvite(pending.inviteId),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 16, color: GarabuTheme.textSecondary),
                ),
              ),
          ],
        ),
      );
    }

    final canInvite = lobby.canInviteSlot(slotIndex);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF6EE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GarabuTheme.warmSand, style: BorderStyle.solid),
      ),
      child: Row(
        children: [
          const Icon(Icons.person_outline_rounded, size: 17, color: GarabuTheme.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s.tr('Espacio vacío', 'Empty slot'),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: GarabuTheme.textSecondary,
              ),
            ),
          ),
          if (canInvite)
            TextButton.icon(
              onPressed: () => _openNeighborPicker(context, ref, slotIndex, s),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
              label: Text(
                s.tr('Invitar del parque', 'Invite from park'),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
              style: TextButton.styleFrom(
                foregroundColor: accentColor,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
        ],
      ),
    );
  }
}
