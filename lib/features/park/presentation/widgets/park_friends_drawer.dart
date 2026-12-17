import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/services/audio_service.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../data/park_friends_repository.dart';

class ParkFriendOnlineInfo {
  final int roomNumber;
  final String name;
  final int onlineOwners;

  const ParkFriendOnlineInfo({
    required this.roomNumber,
    required this.name,
    this.onlineOwners = 1,
  });
}

class ParkFriendsDrawer extends ConsumerWidget {
  final String myPetId;
  final int currentRoomNumber;
  final List<ParkFriendship> friendships;
  final Map<String, ParkFriendOnlineInfo> onlineMap;
  final bool loading;
  final VoidCallback onRefresh;
  final void Function(int roomNumber) onJoinRoom;
  final Future<void> Function(ParkFriendship req) onAcceptRequest;
  final Future<void> Function(ParkFriendship req) onRemoveFriendship;

  const ParkFriendsDrawer({
    super.key,
    required this.myPetId,
    required this.currentRoomNumber,
    required this.friendships,
    required this.onlineMap,
    required this.loading,
    required this.onRefresh,
    required this.onJoinRoom,
    required this.onAcceptRequest,
    required this.onRemoveFriendship,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    final incoming = friendships.where((f) => f.isIncomingFor(myPetId)).toList();
    final outgoing = friendships.where((f) => f.isOutgoingFor(myPetId)).toList();
    final accepted = friendships.where((f) => f.isAccepted).toList()
      ..sort((a, b) {
        final aOn = onlineMap.containsKey(a.otherPetId(myPetId)) ? 0 : 1;
        final bOn = onlineMap.containsKey(b.otherPetId(myPetId)) ? 0 : 1;
        return aOn.compareTo(bOn);
      });

    return Drawer(
      width: 286,
      backgroundColor: const Color(0xFFFDF8EE),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(26)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: GarabuTheme.warmSand.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.people_alt_rounded,
                      size: 20,
                      color: GarabuTheme.primaryBrown,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.friends,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.refresh_rounded,
                        size: 20, color: GarabuTheme.primaryBrown),
                    onPressed: onRefresh,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(color: GarabuTheme.warmSand, height: 1),
              const SizedBox(height: 10),

              if (loading)
                const Expanded(
                  child: Center(
                    child: CircularProgressIndicator(color: GarabuTheme.primaryBrown),
                  ),
                )
              else
                Expanded(
                  child: ListView(
                    children: [
                      if (incoming.isNotEmpty) ...[
                        Text(
                          s.tr('Solicitudes', 'Requests'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: GarabuTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final req in incoming) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: GarabuTheme.primaryBrown, width: 1.3),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    req.otherPetName(myPetId),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: GarabuTheme.deepEspresso,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close_rounded,
                                      size: 18, color: GarabuTheme.textSecondary),
                                  onPressed: () {
                                    ref.read(audioServiceProvider).playTap();
                                    onRemoveFriendship(req);
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.check_circle_rounded,
                                      size: 22, color: Color(0xFF2E7D32)),
                                  onPressed: () {
                                    ref.read(audioServiceProvider).playWin();
                                    onAcceptRequest(req);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                      ],

                      if (outgoing.isNotEmpty) ...[
                        Text(
                          s.tr('Enviadas', 'Sent'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: GarabuTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final req in outgoing)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: GarabuTheme.warmSand),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.schedule_rounded,
                                    size: 16, color: GarabuTheme.textSecondary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    req.otherPetName(myPetId),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: GarabuTheme.deepEspresso,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: s.cancel,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close_rounded,
                                      size: 18, color: Color(0xFFD32F2F)),
                                  onPressed: () {
                                    ref.read(audioServiceProvider).playTap();
                                    onRemoveFriendship(req);
                                  },
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 10),
                      ],

                      if (accepted.isEmpty && incoming.isEmpty && outgoing.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          child: Column(
                            children: [
                              Icon(Icons.park_outlined,
                                  size: 40, color: GarabuTheme.warmSand.withValues(alpha: 0.9)),
                              const SizedBox(height: 8),
                              Text(
                                s.tr('Aún no tienes amigos', 'No friends yet'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: GarabuTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final f in accepted) _buildFriendTile(context, ref, f, s),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFriendTile(
    BuildContext context,
    WidgetRef ref,
    ParkFriendship f,
    AppStrings s,
  ) {
    final otherId = f.otherPetId(myPetId);
    final otherName = f.otherPetName(myPetId);
    final online = onlineMap[otherId];
    final isInMyRoom = online != null && online.roomNumber == currentRoomNumber;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: online != null ? const Color(0xFF81C784) : GarabuTheme.warmSand,
          width: online != null ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: online != null ? const Color(0xFF2E7D32) : const Color(0xFFBDBDBD),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  otherName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                Text(
                  online != null
                      ? (isInMyRoom ? s.tr('Contigo ahora', 'With you now') : s.inParkNow)
                      : s.offlineLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: online != null ? const Color(0xFF2E7D32) : GarabuTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (online != null && !isInMyRoom)
            ElevatedButton(
              onPressed: () {
                ref.read(audioServiceProvider).playTap();
                Navigator.of(context).pop();
                onJoinRoom(online.roomNumber);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E7D32),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: const Size(0, 30),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(
                s.joinParkRoom,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
              ),
            ),
          IconButton(
            tooltip: s.removeFriend,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: const Icon(
              Icons.person_remove_outlined,
              size: 18,
              color: Color(0xFFD32F2F),
            ),
            onPressed: () => _confirmRemoveFriend(context, ref, f, otherName, s),
          ),
        ],
      ),
    );
  }

  void _confirmRemoveFriend(
    BuildContext context,
    WidgetRef ref,
    ParkFriendship friendship,
    String friendName,
    AppStrings s,
  ) {
    ref.read(audioServiceProvider).playTap();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          s.removeFriend,
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.bold,
            color: GarabuTheme.deepEspresso,
          ),
        ),
        content: Text(
          s.tr(
            '¿Quieres eliminar a $friendName de tu lista de amigos?',
            'Do you want to remove $friendName from your friends list?',
          ),
          style: const TextStyle(fontSize: 13.5, color: GarabuTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel, style: const TextStyle(color: GarabuTheme.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(audioServiceProvider).playTap();
              onRemoveFriendship(friendship);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD32F2F),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(s.remove),
          ),
        ],
      ),
    );
  }
}
