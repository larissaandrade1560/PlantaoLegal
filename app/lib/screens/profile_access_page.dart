import 'package:flutter/material.dart';

import '../models/employee.dart';
import '../models/user_profile.dart';
import '../services/user_profile_repository.dart';

class ProfileAccessPage extends StatefulWidget {
  const ProfileAccessPage({
    super.key,
    required this.repository,
    required this.employees,
    required this.currentUid,
  });

  final UserProfileRepository repository;
  final List<Employee> employees;
  final String? currentUid;

  @override
  State<ProfileAccessPage> createState() => _ProfileAccessPageState();
}

class _ProfileAccessPageState extends State<ProfileAccessPage> {
  List<UserProfile> _profiles = [];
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

  Future<void> _editProfile(UserProfile profile) async {
    var role = profile.role;
    var status = profile.status;
    var employeeId = profile.employeeId ?? '';

    final access =
        await showDialog<({String role, String status, String? employeeId})>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Acesso da conta'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: role,
                    decoration: const InputDecoration(labelText: 'Perfil'),
                    items: const [
                      DropdownMenuItem(
                        value: 'pessoal',
                        child: Text('Pessoal'),
                      ),
                      DropdownMenuItem(value: 'rh', child: Text('RH')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setDialogState(() {
                        role = value;
                        status = value == 'rh' ? 'active' : 'pending';
                        employeeId = '';
                      });
                    },
                  ),
                  if (role == 'pessoal')
                    DropdownButtonFormField<String>(
                      initialValue: status,
                      decoration: const InputDecoration(labelText: 'Estado'),
                      items: const [
                        DropdownMenuItem(
                          value: 'pending',
                          child: Text('Pendente'),
                        ),
                        DropdownMenuItem(value: 'active', child: Text('Ativo')),
                        DropdownMenuItem(
                          value: 'disabled',
                          child: Text('Desativado'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          status = value;
                          if (status != 'active') employeeId = '';
                        });
                      },
                    ),
                  if (role == 'pessoal' && status == 'active')
                    DropdownButtonFormField<String>(
                      initialValue: employeeId.isEmpty ? null : employeeId,
                      decoration: const InputDecoration(
                        labelText: 'Funcionário vinculado',
                      ),
                      items: widget.employees
                          .where((employee) => employee.active)
                          .map(
                            (employee) => DropdownMenuItem(
                              value: employee.id,
                              child: Text(employee.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setDialogState(() => employeeId = value ?? ''),
                    ),
                  if (role == 'pessoal' &&
                      status == 'active' &&
                      widget.employees
                          .where((employee) => employee.active)
                          .isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Cadastre um funcionário ativo na Equipe antes de liberar esta conta.',
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed:
                      role == 'pessoal' &&
                          status == 'active' &&
                          employeeId.isEmpty
                      ? null
                      : () {
                          Navigator.pop(context, (
                            role: role,
                            status: status,
                            employeeId: employeeId.isEmpty ? null : employeeId,
                          ));
                        },
                  child: const Text('Salvar'),
                ),
              ],
            ),
          ),
        );
    if (access == null) return;

    try {
      await widget.repository.updateAccess(
        uid: profile.uid,
        role: access.role,
        status: access.status,
        employeeId: access.employeeId,
      );
      await _loadProfiles();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível atualizar o acesso: $error')),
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
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    if (_profiles.isEmpty) {
      return const Center(child: Text('Nenhuma conta cadastrada.'));
    }

    return RefreshIndicator(
      onRefresh: _loadProfiles,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final profile in _profiles)
            Card(
              child: ListTile(
                title: Text(
                  profile.name.isEmpty ? profile.email : profile.name,
                ),
                subtitle: Text(
                  '${profile.email}\n${profile.role.toUpperCase()} • ${profile.status}',
                ),
                isThreeLine: true,
                trailing: profile.uid == widget.currentUid
                    ? const Icon(Icons.verified_user_outlined)
                    : IconButton(
                        tooltip: 'Editar acesso',
                        onPressed: () => _editProfile(profile),
                        icon: const Icon(Icons.edit_outlined),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
