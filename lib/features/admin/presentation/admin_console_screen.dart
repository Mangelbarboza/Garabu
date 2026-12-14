import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../auth/domain/user_model.dart';
import '../../park/data/beauty_contest_repository.dart';

const Set<String> kGarabuAdminEmails = {
  'angelbarbozareyes29@gmail.com',
};

bool isGarabuAdminEmail(String? email) {
  if (email == null) return false;
  return kGarabuAdminEmails.contains(email.trim().toLowerCase());
}

/// Consola interna sencilla de administración para gestionar Concursos de Moda y Usuarios.
class AdminConsoleScreen extends ConsumerStatefulWidget {
  const AdminConsoleScreen({super.key});

  @override
  ConsumerState<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends ConsumerState<AdminConsoleScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  final TextEditingController _customThemeCtrl = TextEditingController();
  final TextEditingController _prizeCtrl =
      TextEditingController(text: '$kWeeklyContestPrizeCoins');
  final TextEditingController _userSearchCtrl = TextEditingController();

  ContestAdminConfig _config = const ContestAdminConfig();
  String _selectedThemeId = kWeeklyContestThemes.first.id;
  bool _savingContest = false;
  int _activeEntriesCount = 0;

  List<UserModel> _users = [];
  bool _loadingUsers = false;
  String? _usersError;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _loadContestState();
    _loadUsers();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _customThemeCtrl.dispose();
    _prizeCtrl.dispose();
    _userSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadContestState() async {
    final repo = ref.read(beautyContestRepositoryProvider);
    final cfg = await repo.getAdminConfig();
    final weekId = (cfg.overrideContestId != null && cfg.overrideContestId!.isNotEmpty)
        ? cfg.overrideContestId!
        : BeautyContestRepository.weekIdFor();
    final entries = await repo.getEntries(weekId);
    if (!mounted) return;
    setState(() {
      _config = cfg;
      _selectedThemeId = cfg.overrideThemeId ?? BeautyContestRepository.themeForWeek().id;
      _customThemeCtrl.text = cfg.customThemeTitle ?? '';
      _prizeCtrl.text = '${cfg.prizeCoins}';
      _activeEntriesCount = entries.length;
    });
  }

  Future<void> _saveContest(ContestAdminConfig next, String feedback) async {
    setState(() => _savingContest = true);
    try {
      await ref.read(beautyContestRepositoryProvider).saveAdminConfig(next);
      await _loadContestState();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(feedback)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error guardando configuración: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingContest = false);
    }
  }

  Future<void> _loadUsers() async {
    if (Firebase.apps.isEmpty) return;
    setState(() {
      _loadingUsers = true;
      _usersError = null;
    });
    try {
      final snap = await FirebaseFirestore.instance.collection('users').limit(250).get();
      final list = snap.docs.map((d) => UserModel.fromMap(d.data(), d.id)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!mounted) return;
      setState(() {
        _users = list;
        _loadingUsers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _usersError = 'Sin permisos de administrador en Firestore ($e)';
        _loadingUsers = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final schedule = BeautyContestRepository.computeScheduleStatus(config: _config);
    final query = _userSearchCtrl.text.trim().toLowerCase();
    final filteredUsers = query.isEmpty
        ? _users
        : _users
            .where((u) =>
                u.name.toLowerCase().contains(query) ||
                u.email.toLowerCase().contains(query))
            .toList();

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      appBar: AppBar(
        backgroundColor: GarabuTheme.background,
        elevation: 0,
        title: const Text(
          'Consola Admin',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: GarabuTheme.deepEspresso,
          ),
        ),
        bottom: TabBar(
          controller: _tabs,
          labelColor: GarabuTheme.primaryBrown,
          unselectedLabelColor: GarabuTheme.textSecondary,
          indicatorColor: GarabuTheme.primaryBrown,
          tabs: const [
            Tab(icon: Icon(Icons.auto_awesome_rounded), text: 'Concursos'),
            Tab(icon: Icon(Icons.people_alt_rounded), text: 'Usuarios'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          // PESTAÑA 1: ADMINISTRAR CONCURSOS
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: schedule.isOpen
                                  ? const Color(0xFF2E7D32)
                                  : const Color(0xFFD32F2F),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            schedule.isOpen ? 'Concurso ABIERTO' : 'Concurso CERRADO',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Modo: ${_config.mode}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: GarabuTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Participantes actuales: $_activeEntriesCount · Premio: ${_config.prizeCoins} monedas',
                        style: const TextStyle(fontSize: 13, color: GarabuTheme.textSecondary),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _savingContest
                                ? null
                                : () {
                                    final prize = int.tryParse(_prizeCtrl.text.trim()) ??
                                        kWeeklyContestPrizeCoins;
                                    _saveContest(
                                      ContestAdminConfig(
                                        mode: 'force_open',
                                        overrideContestId: BeautyContestRepository.weekIdFor(),
                                        overrideThemeId: _selectedThemeId,
                                        customThemeTitle: _customThemeCtrl.text.trim().isEmpty
                                            ? null
                                            : _customThemeCtrl.text.trim(),
                                        prizeCoins: prize,
                                      ),
                                      'Concurso iniciado ahora',
                                    );
                                  },
                            icon: const Icon(Icons.play_arrow_rounded, size: 18),
                            label: const Text('Iniciar ahora'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2E7D32),
                              foregroundColor: Colors.white,
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: _savingContest
                                ? null
                                : () => _saveContest(
                                      ContestAdminConfig(
                                        mode: 'force_closed',
                                        overrideContestId: _config.overrideContestId,
                                        overrideThemeId: _selectedThemeId,
                                        customThemeTitle: _customThemeCtrl.text.trim().isEmpty
                                            ? null
                                            : _customThemeCtrl.text.trim(),
                                        prizeCoins: int.tryParse(_prizeCtrl.text.trim()) ??
                                            kWeeklyContestPrizeCoins,
                                      ),
                                      'Concurso terminado',
                                    ),
                            icon: const Icon(Icons.stop_rounded, size: 18),
                            label: const Text('Terminar ahora'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFD32F2F),
                              foregroundColor: Colors.white,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _savingContest
                                ? null
                                : () => _saveContest(
                                      ContestAdminConfig(
                                        mode: 'auto',
                                        overrideThemeId: _selectedThemeId,
                                        customThemeTitle: _customThemeCtrl.text.trim().isEmpty
                                            ? null
                                            : _customThemeCtrl.text.trim(),
                                        prizeCoins: int.tryParse(_prizeCtrl.text.trim()) ??
                                            kWeeklyContestPrizeCoins,
                                      ),
                                      'Horario automático activado (Lun 7am - Dom 7pm)',
                                    ),
                            icon: const Icon(Icons.schedule_rounded, size: 17),
                            label: const Text('Automático'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: GarabuTheme.warmSand),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Temática y Premio',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: kWeeklyContestThemes.map((t) {
                          final sel = _selectedThemeId == t.id;
                          return ChoiceChip(
                            label: Text(t.titleEs),
                            selected: sel,
                            onSelected: (_) => setState(() => _selectedThemeId = t.id),
                            selectedColor: t.accent.withValues(alpha: 0.22),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _customThemeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Título personalizado (opcional)',
                          hintText: 'Ej: Noche de Terror',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _prizeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Premio en monedas',
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _savingContest
                              ? null
                              : () => _saveContest(
                                    ContestAdminConfig(
                                      mode: _config.mode,
                                      overrideContestId: _config.overrideContestId,
                                      overrideThemeId: _selectedThemeId,
                                      customThemeTitle: _customThemeCtrl.text.trim().isEmpty
                                          ? null
                                          : _customThemeCtrl.text.trim(),
                                      prizeCoins: int.tryParse(_prizeCtrl.text.trim()) ??
                                          kWeeklyContestPrizeCoins,
                                    ),
                                    'Temática y premio actualizados',
                                  ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: GarabuTheme.primaryBrown,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Guardar cambios del concurso'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // PESTAÑA 2: USUARIOS Y CORREOS VINCULADOS
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _userSearchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Buscar por nombre o correo...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: GarabuTheme.warmSand),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: _loadUsers,
                      icon: const Icon(Icons.refresh_rounded, color: GarabuTheme.primaryBrown),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Total registrados: ${_users.length}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_loadingUsers)
                  const Expanded(
                    child: Center(
                      child: CircularProgressIndicator(color: GarabuTheme.primaryBrown),
                    ),
                  )
                else if (_usersError != null)
                  Expanded(
                    child: Center(
                      child: Text(
                        _usersError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFD32F2F)),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.separated(
                      itemCount: filteredUsers.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final u = filteredUsers[i];
                        final dateStr =
                            '${u.createdAt.day.toString().padLeft(2, '0')}/${u.createdAt.month.toString().padLeft(2, '0')}/${u.createdAt.year}';
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: GarabuTheme.warmSand),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: GarabuTheme.warmSand.withValues(alpha: 0.4),
                                child: Text(
                                  u.name.isNotEmpty ? u.name[0].toUpperCase() : '?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: GarabuTheme.deepEspresso,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${u.name} (${u.age})',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: GarabuTheme.deepEspresso,
                                      ),
                                    ),
                                    Text(
                                      u.email,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: GarabuTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    dateStr,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: GarabuTheme.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: u.coupleId != null
                                          ? const Color(0xFFE8F5E9)
                                          : const Color(0xFFF5F5F5),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      u.coupleId != null ? 'Con sala' : 'Sin sala',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: u.coupleId != null
                                            ? const Color(0xFF2E7D32)
                                            : GarabuTheme.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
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
        ],
      ),
    );
  }
}
