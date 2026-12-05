import 'package:flutter/material.dart';

import '../models/employee.dart';
import '../models/user_profile.dart';
import '../services/hospital_directory_repository.dart';
import '../services/user_profile_repository.dart';

const _accessBackground = Color(0xFF0B0F14);
const _accessPanel = Color(0xFF141920);
const _accessBorder = Color(0xFF252D38);
const _accessMuted = Color(0xFF8A95A5);
const _accessBlue = Color(0xFF589CFF);
const _accessGreen = Color(0xFF34C77B);
const _accessAmber = Color(0xFFD9A63B);
const _accessRed = Color(0xFFE5484D);

/// Tela "Hospitais e Acessos" exclusiva do ADM.
///
/// Regra de permissão do ADM nesta aba:
/// - Pode APENAS:
///   1) Cadastrar novos hospitais no catálogo do aplicativo;
///   2) Denominar (ou substituir) a conta RH responsável por aquele devido hospital.
/// - Também exibe, somente para consulta (leitura), todos os perfis sincronizados
///   do Firebase para facilitar a conferência antes de denominar o RH.
/// - Não pode criar outros ADMs, editar/desativar contas de empregados ou remover contas.
class ProfileAccessPage extends StatefulWidget {
  const ProfileAccessPage({
    super.key,
    required this.repository,
    required this.employees,
    required this.currentUid,
    this.onProfilesUpdated,
  });

  final UserProfileRepository repository;
  final List<Employee> employees;
  final String? currentUid;
  final VoidCallback? onProfilesUpdated;

  @override
  State<ProfileAccessPage> createState() => _ProfileAccessPageState();
}

class _ProfileAccessPageState extends State<ProfileAccessPage> {
  List<HospitalAccount> _hospitals = [];
  List<UserProfile> _profiles = [];
  int _remoteUsuariosCount = 0;
  int _remoteFuncionariosCount = 0;
  String? _remoteSyncError;
  String _filter = 'Todos';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData({bool forceServer = true}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final syncResult = await widget.repository.syncFromFirebase(
        forceServer: forceServer,
      );
      final hospitals = await widget.repository.hospitalDirectory.loadAll(
        onlyActive: false,
      );
      if (!mounted) return;
      setState(() {
        _profiles = syncResult.profiles;
        _remoteUsuariosCount = syncResult.remoteUsuariosCount;
        _remoteFuncionariosCount = syncResult.remoteFuncionariosCount;
        _remoteSyncError = syncResult.remoteError;
        _hospitals = hospitals;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Não foi possível carregar os hospitais e perfis: $error';
        _loading = false;
      });
    }
  }

  /// Contas elegíveis para serem denominadas como RH de um hospital
  /// (exclui o próprio ADM, contas ADM e contas desativadas).
  List<UserProfile> get _eligibleRhCandidates => _profiles
      .where(
        (profile) =>
            !profile.isAdmin &&
            !profile.isDisabled &&
            profile.uid != widget.currentUid,
      )
      .toList()
    ..sort((a, b) => a.email.toLowerCase().compareTo(b.email.toLowerCase()));

  List<HospitalAccount> get _visibleHospitals {
    switch (_filter) {
      case 'Com RH':
        return _hospitals.where((h) => h.hasRh).toList();
      case 'Sem RH':
        return _hospitals.where((h) => !h.hasRh).toList();
      default:
        return _hospitals;
    }
  }

  String _roleLabel(UserProfile profile) {
    if (profile.isAdmin) return 'ADM';
    if (profile.isRh) return 'RH • HOSPITAL';
    return 'CONTA PESSOAL';
  }

  Color _roleColor(UserProfile profile) {
    if (profile.isAdmin) return _accessAmber;
    if (profile.isRh) return _accessBlue;
    return _accessMuted;
  }

  String _candidateSubtitle(
    UserProfile candidate,
    HospitalAccount currentHospital,
  ) {
    for (final other in _hospitals) {
      if (other.effectiveRhUid == candidate.uid) {
        if (other.id == currentHospital.id) {
          return 'RH atual deste hospital';
        }
        return 'Atualmente RH de ${other.name}';
      }
    }
    return candidate.name.trim().isNotEmpty
        ? '${candidate.name.trim()} • Conta pessoal'
        : 'Conta pessoal';
  }

  Future<void> _openRegisterHospitalDialog() async {
    final hospitalName = await showDialog<String>(
      context: context,
      builder: (_) => _RegisterHospitalDialog(
        existingNames: _hospitals
            .map((h) => h.name.trim().toLowerCase())
            .toSet(),
      ),
    );
    if (hospitalName == null) return;

    try {
      final created = await widget.repository.registerHospital(
        name: hospitalName,
      );
      await _loadData(forceServer: false);
      widget.onProfilesUpdated?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Hospital "${created.name}" cadastrado! Agora você pode denominar o RH dele.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível cadastrar o hospital: $error')),
      );
    }
  }

  Future<void> _openDesignateRhDialog(HospitalAccount hospital) async {
    final candidates = _eligibleRhCandidates;
    String? selectedUid = hospital.effectiveRhUid;
    if (selectedUid != null &&
        !candidates.any((profile) => profile.uid == selectedUid)) {
      selectedUid = null;
    }
    String? dialogError;

    final chosen = await showDialog<UserProfile>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: _accessPanel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: _accessBorder),
          ),
          title: Text(
            hospital.hasRh
                ? 'Alterar RH do hospital'
                : 'Denominar RH do hospital',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _accessBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _accessBlue.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.local_hospital_outlined,
                        color: _accessBlue,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hospital.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (candidates.isEmpty)
                  const Text(
                    'Nenhuma conta cadastrada disponível para ser RH. Peça ao responsável pelo RH para criar uma conta no aplicativo (ou clique em "Atualizar do Firebase") e volte aqui para denominá-lo.',
                    style: TextStyle(color: _accessMuted, fontSize: 11),
                  )
                else ...[
                  const Text(
                    'Selecione a conta cadastrada que será o RH deste hospital:',
                    style: TextStyle(color: _accessMuted, fontSize: 11),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedUid,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Conta de RH *',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    items: candidates.map((candidate) {
                      final label = candidate.email.isNotEmpty
                          ? candidate.email
                          : (candidate.name.isNotEmpty
                                ? candidate.name
                                : candidate.uid);
                      return DropdownMenuItem<String>(
                        value: candidate.uid,
                        child: Text(
                          '$label (${_candidateSubtitle(candidate, hospital)})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setDialogState(() {
                        selectedUid = value;
                        dialogError = null;
                      });
                    },
                  ),
                  if (hospital.hasRh &&
                      selectedUid != null &&
                      selectedUid != hospital.effectiveRhUid) ...[
                    const SizedBox(height: 10),
                    Text(
                      'A conta anterior (${hospital.email.isNotEmpty ? hospital.email : hospital.effectiveRhUid}) deixará de ser RH deste hospital.',
                      style: const TextStyle(color: _accessAmber, fontSize: 10),
                    ),
                  ],
                ],
                if (dialogError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    dialogError!,
                    style: const TextStyle(color: _accessRed, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            if (candidates.isNotEmpty)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _accessBlue,
                  foregroundColor: _accessBackground,
                ),
                onPressed: () {
                  if (selectedUid == null || selectedUid!.isEmpty) {
                    setDialogState(() {
                      dialogError =
                          'Selecione uma conta para denominar como RH.';
                    });
                    return;
                  }
                  final target = candidates.firstWhere(
                    (item) => item.uid == selectedUid,
                  );
                  Navigator.pop(dialogContext, target);
                },
                child: const Text('Denominar RH'),
              ),
          ],
        ),
      ),
    );
    if (chosen == null) return;

    try {
      final result = await widget.repository.assignHospitalRh(
        hospital: hospital,
        targetProfile: chosen,
      );
      await _loadData(forceServer: false);
      widget.onProfilesUpdated?.call();
      if (!mounted) return;
      final label =
          'RH de "${result.hospital.name}" definido para ${chosen.email.isNotEmpty ? chosen.email : chosen.name}!';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.syncedToCloud
                ? label
                : '$label (salvo localmente neste aparelho)',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível denominar o RH: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _accessMuted),
          ),
        ),
      );
    }

    final withRhCount = _hospitals.where((h) => h.hasRh).length;
    final visible = _visibleHospitals;

    return RefreshIndicator(
      onRefresh: () => _loadData(forceServer: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ADMINISTRAÇÃO GERAL',
                      style: TextStyle(
                        color: _accessMuted,
                        fontSize: 10,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Hospitais e Acessos',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _loadData(forceServer: true),
                icon: const Icon(Icons.cloud_sync_outlined, size: 16),
                label: const Text('Firebase'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _accessBlue,
                  side: BorderSide(color: _accessBlue.withValues(alpha: 0.45)),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _kpi('HOSPITAIS', '${_hospitals.length}', _accessBlue),
              ),
              const SizedBox(width: 8),
              Expanded(child: _kpi('COM RH', '$withRhCount', _accessGreen)),
              const SizedBox(width: 8),
              Expanded(
                child: _kpi(
                  'PERFIS FIREBASE',
                  '${_profiles.length}',
                  Colors.white,
                ),
              ),
            ],
          ),
          if (_remoteSyncError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _accessRed.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _accessRed.withValues(alpha: 0.45)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.cloud_off_outlined,
                    size: 16,
                    color: _accessRed,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'O Firebase recusou a leitura remota ($_remoteSyncError). Publique o arquivo firestore.rules atualizado no Firebase Console para liberar a listagem de perfis para o ADM.',
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_remoteUsuariosCount > 0 ||
              _remoteFuncionariosCount > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _accessGreen.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _accessGreen.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.cloud_done_outlined,
                    size: 15,
                    color: _accessGreen,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Firebase sincronizado: $_remoteUsuariosCount em usuarios • $_remoteFuncionariosCount em funcionarios.',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _accessBackground,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _accessBorder),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.admin_panel_settings_outlined,
                  size: 16,
                  color: _accessAmber,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Escopo do ADM nesta aba: você pode apenas cadastrar hospitais e denominar a conta de RH responsável por cada hospital cadastrado.',
                    style: TextStyle(color: _accessMuted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _openRegisterHospitalDialog,
            icon: const Icon(Icons.add_business_outlined, size: 18),
            label: const Text('CADASTRAR HOSPITAL'),
            style: FilledButton.styleFrom(
              backgroundColor: _accessBlue,
              foregroundColor: _accessBackground,
              minimumSize: const Size.fromHeight(46),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: ['Todos', 'Com RH', 'Sem RH'].map((filter) {
              final selected = _filter == filter;
              return ChoiceChip(
                label: Text(filter),
                selected: selected,
                onSelected: (_) => setState(() => _filter = filter),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          if (visible.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _accessPanel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _accessBorder),
              ),
              child: Text(
                _hospitals.isEmpty
                    ? 'Nenhum hospital cadastrado ainda. Toque em "Cadastrar hospital" acima para começar.'
                    : 'Nenhum hospital encontrado neste filtro.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _accessMuted, fontSize: 12),
              ),
            ),
          for (final hospital in visible)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _accessPanel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hospital.hasRh
                      ? _accessBlue.withValues(alpha: 0.4)
                      : _accessAmber.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFF15253A),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (hospital.hasRh ? _accessBlue : _accessAmber)
                                .withValues(alpha: 0.45),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.local_hospital_outlined,
                          color: hospital.hasRh ? _accessBlue : _accessAmber,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hospital.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                _pill(
                                  hospital.hasRh
                                      ? 'RH DEFINIDO'
                                      : 'AGUARDANDO RH',
                                  hospital.hasRh ? _accessGreen : _accessAmber,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _accessBackground,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _accessBorder),
                    ),
                    child: hospital.hasRh
                        ? Row(
                            children: [
                              const Icon(
                                Icons.badge_outlined,
                                size: 15,
                                color: _accessGreen,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  hospital.rhName != null &&
                                          hospital.rhName!.trim().isNotEmpty
                                      ? 'RH responsável: ${hospital.rhName} (${hospital.email})'
                                      : 'RH responsável: ${hospital.email.isNotEmpty ? hospital.email : hospital.effectiveRhUid}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : const Row(
                            children: [
                              Icon(
                                Icons.person_search_outlined,
                                size: 15,
                                color: _accessAmber,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Nenhum RH denominado para este hospital.',
                                  style: TextStyle(
                                    color: _accessMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: () => _openDesignateRhDialog(hospital),
                      icon: const Icon(Icons.assignment_ind_outlined, size: 16),
                      label: Text(
                        hospital.hasRh ? 'Alterar RH' : 'Denominar RH',
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _accessBlue,
                        side: BorderSide(
                          color: _accessBlue.withValues(alpha: 0.5),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'PERFIS CADASTRADOS NO FIREBASE',
                style: TextStyle(
                  color: _accessMuted,
                  fontSize: 10,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${_profiles.length} perfil(is) • somente leitura',
                style: const TextStyle(color: _accessMuted, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_profiles.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _accessPanel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _accessBorder),
              ),
              child: const Text(
                'Nenhum perfil encontrado no Firebase ainda.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _accessMuted, fontSize: 11),
              ),
            )
          else
            for (final profile in _profiles)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _accessPanel,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _accessBorder),
                ),
                child: Row(
                  children: [
                    Icon(
                      profile.isAdmin
                          ? Icons.admin_panel_settings_outlined
                          : profile.isRh
                          ? Icons.local_hospital_outlined
                          : Icons.person_outline,
                      size: 18,
                      color: _roleColor(profile),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.name.isNotEmpty
                                ? profile.name
                                : (profile.email.isNotEmpty
                                      ? profile.email
                                      : profile.uid),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (profile.email.isNotEmpty)
                            Text(
                              profile.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _accessMuted,
                                fontSize: 10.5,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _pill(_roleLabel(profile), _roleColor(profile)),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _kpi(String label, String value, Color valueColor) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: _accessPanel,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _accessBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: _accessMuted,
                fontSize: 8.5,
                letterSpacing: 0.7,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: valueColor,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );

  Widget _pill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
          ),
        ),
      );
}

class _RegisterHospitalDialog extends StatefulWidget {
  const _RegisterHospitalDialog({required this.existingNames});

  final Set<String> existingNames;

  @override
  State<_RegisterHospitalDialog> createState() =>
      _RegisterHospitalDialogState();
}

class _RegisterHospitalDialogState extends State<_RegisterHospitalDialog> {
  final _nameController = TextEditingController();
  String? _dialogError;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final typed = _nameController.text.trim();
    if (typed.length < 2) {
      setState(() {
        _dialogError = 'Informe o Nome do Hospital (mínimo de 2 caracteres).';
      });
      return;
    }
    if (widget.existingNames.contains(typed.toLowerCase())) {
      setState(() {
        _dialogError = 'Já existe um hospital cadastrado com esse nome.';
      });
      return;
    }
    Navigator.pop(context, typed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _accessPanel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _accessBorder),
      ),
      title: const Text(
        'Cadastrar hospital',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Informe o nome oficial do hospital. Depois do cadastro, você poderá denominar a conta de RH responsável por ele.',
              style: TextStyle(color: _accessMuted, fontSize: 11),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameController,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Nome do Hospital *',
                prefixIcon: Icon(Icons.local_hospital_outlined),
                hintText: 'Ex.: Hospital São Lucas',
              ),
            ),
            if (_dialogError != null) ...[
              const SizedBox(height: 10),
              Text(
                _dialogError!,
                style: const TextStyle(color: _accessRed, fontSize: 11),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _accessBlue,
            foregroundColor: _accessBackground,
          ),
          onPressed: _submit,
          child: const Text('Cadastrar'),
        ),
      ],
    );
  }
}
