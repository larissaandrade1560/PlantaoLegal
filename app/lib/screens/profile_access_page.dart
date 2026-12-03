import 'package:flutter/material.dart';

import '../models/employee.dart';
import '../models/user_profile.dart';
import '../services/user_profile_repository.dart';

const _accessBackground = Color(0xFF0B0F14);
const _accessPanel = Color(0xFF141920);
const _accessBorder = Color(0xFF252D38);
const _accessMuted = Color(0xFF8A95A5);
const _accessBlue = Color(0xFF589CFF);
const _accessGreen = Color(0xFF34C77B);
const _accessAmber = Color(0xFFD9A63B);
const _accessRed = Color(0xFFE5484D);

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
  List<UserProfile> _profiles = [];
  String _filter = 'Todos';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profiles = await widget.repository.loadAll();
      if (!mounted) return;
      setState(() {
        _profiles = profiles;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Não foi possível carregar as contas: $error';
        _loading = false;
      });
    }
  }

  String _roleLabel(UserProfile profile) {
    if (profile.isAdmin) return 'ADM';
    if (profile.isRh) return 'RH • HOSPITAL';
    return 'EMPREGADO';
  }

  Color _roleColor(UserProfile profile) {
    if (profile.isAdmin) return _accessAmber;
    if (profile.isRh) return _accessBlue;
    return _accessMuted;
  }

  String _statusLabel(UserProfile profile) {
    if (profile.status == 'disabled') return 'DESATIVADO';
    if (profile.isReady) return 'ATIVO';
    return 'PENDENTE';
  }

  Color _statusColor(UserProfile profile) {
    if (profile.status == 'disabled') return _accessRed;
    if (profile.isReady) return _accessGreen;
    return _accessMuted;
  }

  Future<void> _editProfile(UserProfile profile) async {
    var role = profile.isAdmin ? 'adm' : profile.role;
    var status = profile.status == 'disabled' ? 'disabled' : 'active';
    var employeeId = profile.employeeId ?? '';
    final nameController = TextEditingController(text: profile.name);
    String? dialogError;

    final access =
        await showDialog<
          ({String role, String status, String? employeeId, String name})
        >(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              backgroundColor: _accessPanel,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: _accessBorder),
              ),
              title: Text(
                'Gerenciar conta',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (profile.email.isNotEmpty) ...[
                      Text(
                        profile.email,
                        style: const TextStyle(
                          color: _accessMuted,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    DropdownButtonFormField<String>(
                      initialValue: role,
                      decoration: const InputDecoration(
                        labelText: 'Tipo de conta',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'pessoal',
                          child: Text('Empregado'),
                        ),
                        DropdownMenuItem(
                          value: 'rh',
                          child: Text('RH (Hospital / Instituição)'),
                        ),
                        DropdownMenuItem(
                          value: 'adm',
                          child: Text('ADM (Administrador Geral)'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          role = value;
                          dialogError = null;
                          if (role == 'rh' || role == 'adm') {
                            status = 'active';
                            employeeId = '';
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: role == 'rh'
                            ? 'Nome do Hospital *'
                            : 'Nome do usuário',
                        prefixIcon: Icon(
                          role == 'rh'
                              ? Icons.local_hospital_outlined
                              : Icons.person_outline,
                        ),
                        helperText: role == 'rh'
                            ? 'Aparecerá na lista de hospitais para os empregados.'
                            : null,
                        helperMaxLines: 2,
                      ),
                    ),
                    if (role == 'pessoal') ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: status,
                        decoration: const InputDecoration(labelText: 'Estado'),
                        items: const [
                          DropdownMenuItem(
                            value: 'active',
                            child: Text('Ativo'),
                          ),
                          DropdownMenuItem(
                            value: 'disabled',
                            child: Text('Desativado'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setDialogState(() => status = value);
                        },
                      ),
                    ],
                    if (dialogError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        dialogError!,
                        style: const TextStyle(color: _accessRed, fontSize: 11),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Divider(height: 1, color: _accessBorder),
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: () => Navigator.pop(context, (
                        role: '__remove__',
                        status: status,
                        employeeId: null,
                        name: '',
                      )),
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 16,
                        color: _accessRed,
                      ),
                      label: const Text(
                        'Remover conta da lista do app',
                        style: TextStyle(color: _accessRed, fontSize: 11),
                      ),
                    ),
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
                  onPressed: () {
                    final typedName = nameController.text.trim();
                    if (role == 'rh' && typedName.length < 2) {
                      setDialogState(() {
                        dialogError =
                            'Informe o Nome do Hospital para liberar como RH.';
                      });
                      return;
                    }
                    Navigator.pop(context, (
                      role: role,
                      status: status,
                      employeeId: employeeId.isEmpty ? null : employeeId,
                      name: typedName,
                    ));
                  },
                  child: const Text('Salvar'),
                ),
              ],
            ),
          ),
        );
    nameController.dispose();
    if (access == null) return;

    if (access.role == '__remove__') {
      if (!mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: _accessPanel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: _accessBorder),
          ),
          title: const Text(
            'Remover conta da lista?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: Text(
            'A conta "${profile.name.isEmpty ? profile.email : profile.name}" será removida das listas do app e do catálogo de hospitais.\n\nObs.: para liberar o mesmo e-mail novamente no Firebase Authentication, a exclusão final do login precisa ser feita no Firebase Console.',
            style: const TextStyle(color: _accessMuted, fontSize: 12),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _accessRed,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remover'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
      await widget.repository.removeProfileFromApp(profile.uid);
      await _loadProfiles();
      widget.onProfilesUpdated?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Conta removida da lista do app.')),
      );
      return;
    }

    try {
      final synced = await widget.repository.updateAccess(
        uid: profile.uid,
        role: access.role,
        status: access.status,
        employeeId: access.employeeId,
        name: access.name,
        email: profile.email,
      );
      await _loadProfiles();
      widget.onProfilesUpdated?.call();
      if (!mounted) return;
      final label = access.role == 'rh'
          ? 'Hospital "${access.name}" liberado como RH!'
          : 'Conta atualizada.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            synced
                ? label
                : '$label (salvo localmente neste aparelho)',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível atualizar a conta: $error')),
      );
    }
  }

  List<UserProfile> get _visibleProfiles {
    switch (_filter) {
      case 'Hospitais (RH)':
        return _profiles.where((p) => p.isRh).toList();
      case 'Empregados':
        return _profiles.where((p) => !p.isRh && !p.isAdmin).toList();
      default:
        return _profiles;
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

    final rhCount = _profiles.where((p) => p.isRh).length;
    final empCount = _profiles.where((p) => !p.isRh && !p.isAdmin).length;
    final visible = _visibleProfiles;

    return RefreshIndicator(
      onRefresh: _loadProfiles,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          const Text(
            'ADMINISTRAÇÃO GERAL',
            style: TextStyle(
              color: _accessMuted,
              fontSize: 10,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Hospitais e Acessos',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _kpi('HOSPITAIS (RH)', '$rhCount', _accessBlue)),
              const SizedBox(width: 8),
              Expanded(child: _kpi('EMPREGADOS', '$empCount', _accessGreen)),
              const SizedBox(width: 8),
              Expanded(
                child: _kpi('TOTAL', '${_profiles.length}', Colors.white),
              ),
            ],
          ),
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
                    'Somente o ADM vê todas as contas. Ao liberar uma conta como RH, defina o Nome do Hospital — ele passará a aparecer na lista de hospitais para os empregados escolherem.',
                    style: TextStyle(color: _accessMuted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: ['Todos', 'Hospitais (RH)', 'Empregados'].map((filter) {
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
              child: const Text(
                'Nenhuma conta encontrada neste filtro.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _accessMuted, fontSize: 12),
              ),
            ),
          for (final profile in visible)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _accessPanel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: profile.isRh
                      ? _accessBlue.withValues(alpha: 0.4)
                      : _accessBorder,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: profile.isAdmin
                          ? _accessAmber.withValues(alpha: 0.16)
                          : const Color(0xFF15253A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _roleColor(profile).withValues(alpha: 0.45),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      profile.isAdmin
                          ? Icons.admin_panel_settings_outlined
                          : profile.isRh
                          ? Icons.local_hospital_outlined
                          : Icons.person_outline,
                      color: _roleColor(profile),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.name.isEmpty ? profile.email : profile.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (profile.email.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            profile.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _accessMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _pill(_roleLabel(profile), _roleColor(profile)),
                            _pill(
                              _statusLabel(profile),
                              _statusColor(profile),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (profile.uid == widget.currentUid)
                    const Tooltip(
                      message: 'Sua conta ADM atual',
                      child: Icon(
                        Icons.verified_user_outlined,
                        color: _accessAmber,
                        size: 20,
                      ),
                    )
                  else
                    IconButton(
                      tooltip: 'Gerenciar conta',
                      onPressed: () => _editProfile(profile),
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: _accessBlue,
                        size: 20,
                      ),
                    ),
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
