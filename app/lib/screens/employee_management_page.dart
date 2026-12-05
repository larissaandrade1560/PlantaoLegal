import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/employee.dart';
import '../models/jornada.dart';
import '../models/plantao.dart';
import '../models/user_profile.dart';
import '../models/work_contract.dart';
import '../services/battery_service.dart';
import '../services/contract_repository.dart';
import '../services/employee_repository.dart';
import '../services/schedule_validation_service.dart';
import '../services/user_profile_repository.dart';

const _pageBackground = Color(0xFF0C0F14);
const _cardBackground = Color(0xFF151A20);
const _borderColor = Color(0xFF29313A);
const _mutedText = Color(0xFF8994A1);
const _accentColor = Color(0xFF4F9FFF);
const _successColor = Color(0xFF29A35A);
const _warningColor = Color(0xFFF08A3C);

const hospitalRolesByArea = <String, List<String>>{
  'Equipe médica': [
    'Médico clínico geral',
    'Médico especialista (cardiologista, neurologista, ortopedista, pediatra, ginecologista, etc.)',
    'Médico plantonista',
    'Médico residente',
    'Diretor clínico',
    'Diretor técnico',
  ],
  'Equipe de enfermagem': [
    'Enfermeiro',
    'Enfermeiro chefe / coordenador de enfermagem',
    'Enfermeiro assistencial',
    'Enfermeiro obstetra',
    'Técnico de enfermagem',
    'Auxiliar de enfermagem',
  ],
  'Multiprofissionais da saúde': [
    'Fisioterapeuta',
    'Nutricionista',
    'Psicólogo',
    'Assistente social',
    'Fonoaudiólogo',
    'Terapeuta ocupacional',
    'Farmacêutico',
    'Biomédico',
    'Bioquímico',
    'Dentista / cirurgião-dentista bucomaxilofacial',
    'Educador físico',
  ],
  'Diagnóstico e apoio terapêutico': [
    'Técnico em radiologia',
    'Técnico em laboratório / análises clínicas',
    'Técnico em hemoterapia',
    'Técnico em nutrição e dietética',
    'Técnico em farmácia',
    'Técnico em gesso (ortopédico)',
    'Instrumentador cirúrgico',
    'Perfusionista',
  ],
  'Atendimento e urgência': [
    'Socorrista / condutor de ambulância',
    'Maqueiro',
    'Recepcionista',
    'Atendente de pronto-socorro',
  ],
  'Administrativo': [
    'Diretor geral / superintendente',
    'Gerente administrativo',
    'Analista de recursos humanos',
    'Auxiliar administrativo',
    'Faturista / auditor de contas médicas',
    'Secretário(a) / telefonista',
    'Analista de TI / técnico de informática',
    'Contador / auxiliar financeiro',
    'Arquivista (SAME – Serviço de Arquivo Médico e Estatística)',
  ],
  'Serviços gerais e apoio': [
    'Auxiliar de limpeza / higienização',
    'Auxiliar de lavanderia',
    'Cozinheiro / copeiro',
    'Auxiliar de manutenção',
    'Eletricista / técnico de engenharia clínica',
    'Porteiro / vigilante',
    'Motorista',
  ],
};

const _rolesByArea = hospitalRolesByArea;

const hospitalWorkScales = <String>[
  '12x36',
  '5x2',
  '6x1',
  '4x2',
  'Personalizada',
];

class EmployeeManagementPage extends StatefulWidget {
  const EmployeeManagementPage({
    super.key,
    this.firestore,
    this.auth,
    this.onEmployeesChanged,
    this.onSaveContract,
    this.profileRepository,
    this.records = const [],
    this.contracts = const [],
    this.onOpenEmployeeContracts,
    this.hospitalId,
    this.hospitalName,
    this.initialEmployees,
    this.excludedEmployeeIds = const {},
  });

  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final ValueChanged<List<Employee>>? onEmployeesChanged;
  final Future<void> Function(WorkContract contract)? onSaveContract;
  final UserProfileRepository? profileRepository;
  final List<Plantao> records;
  final List<WorkContract> contracts;
  final ValueChanged<Employee>? onOpenEmployeeContracts;
  final String? hospitalId;
  final String? hospitalName;
  final List<Employee>? initialEmployees;
  final Set<String> excludedEmployeeIds;

  @override
  State<EmployeeManagementPage> createState() => _EmployeeManagementPageState();
}

class _EmployeeManagementPageState extends State<EmployeeManagementPage> {
  late final EmployeeRepository _repository = EmployeeRepository(
    firestore: widget.firestore,
    auth: widget.auth,
  );
  late final UserProfileRepository _profileRepository =
      widget.profileRepository ?? UserProfileRepository(widget.firestore);
  late final ContractRepository _contractRepository = ContractRepository(
    firestore: widget.firestore,
    auth: widget.auth,
  );
  final TextEditingController _searchController = TextEditingController();

  List<Employee> _employees = [];
  String _department = '';
  String _status = 'Todos';
  bool _loading = true;
  String? _loadError;

  bool get _isHospitalScoped =>
      (widget.hospitalId != null && widget.hospitalId!.trim().isNotEmpty) ||
      (widget.hospitalName != null && widget.hospitalName!.trim().isNotEmpty);

  String get _resolvedHospitalName =>
      (widget.hospitalName != null && widget.hospitalName!.trim().isNotEmpty)
      ? widget.hospitalName!.trim()
      : 'Seu Hospital';

  @override
  void initState() {
    super.initState();
    if (widget.initialEmployees != null) {
      _employees = List<Employee>.from(widget.initialEmployees!);
      _loading = false;
    } else {
      _loadEmployees();
    }
  }

  @override
  void didUpdateWidget(covariant EmployeeManagementPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialEmployees != null &&
        widget.initialEmployees != oldWidget.initialEmployees) {
      _employees = List<Employee>.from(widget.initialEmployees!);
      _loading = false;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final employees = await _repository.load();
      if (!mounted) return;
      setState(() {
        _employees = employees;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Não foi possível carregar os funcionários: $error';
        _loading = false;
      });
    }
  }

  Future<void> _saveEmployees(
    List<Employee> employees, {
    required String successMessage,
  }) async {
    try {
      await _repository.save(employees);
      if (!mounted) return;
      setState(() {
        _employees = employees;
        if (_department.isNotEmpty &&
            !employees.any((employee) => employee.department == _department)) {
          _department = '';
        }
      });
      widget.onEmployeesChanged?.call(employees);
      _showMessage(successMessage);
    } catch (error) {
      if (!mounted) return;
      _showMessage('Não foi possível salvar as alterações: $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openAddEmployeeByEmail() async {
    final result =
        await showDialog<
          ({UserProfile profile, String area, String role, double weeklyHours})
        >(
          context: context,
          builder: (_) => _AddEmployeeByEmailDialog(
            profileRepository: _profileRepository,
            hospitalName: _isHospitalScoped ? _resolvedHospitalName : null,
          ),
        );
    if (result == null || !mounted) return;

    final found = result.profile;
    final employeeId = found.effectiveEmployeeId;
    final normalizedEmail = found.email.trim().toLowerCase();
    final resolvedName = found.name.trim().isNotEmpty
        ? found.name.trim()
        : (normalizedEmail.contains('@')
              ? normalizedEmail.split('@').first
              : 'Funcionário');
    final typedRole = result.role.trim();
    final weeklyHours = result.weeklyHours;
    final existing = _employees.cast<Employee?>().firstWhere(
      (item) =>
          item != null &&
          (item.id == employeeId ||
              (normalizedEmail.isNotEmpty &&
                  item.email.trim().toLowerCase() == normalizedEmail)),
      orElse: () => null,
    );
    final dailyHours =
        existing?.jornada.dailyHours ??
        (weeklyHours >= 12 ? 12.0 : weeklyHours);
    final institution = _isHospitalScoped
        ? _resolvedHospitalName
        : (result.area.trim().isNotEmpty
              ? result.area.trim()
              : (existing != null && existing.department.trim().isNotEmpty
                    ? existing.department
                    : hospitalRolesByArea.keys.first));

    final savedEmployee = Employee(
      id: existing?.id ?? employeeId,
      name: resolvedName,
      email: normalizedEmail,
      phone: existing?.phone ?? '',
      role: typedRole,
      department: institution,
      hireDate: existing?.hireDate ?? DateTime.now(),
      active: true,
      salary: existing?.salary,
      jornada: Jornada(
        scale: existing?.jornada.scale ?? 'Personalizada',
        dailyHours: dailyHours,
        weeklyHours: weeklyHours,
      ),
      changedAt: existing != null ? DateTime.now() : null,
    );

    final existingContract = widget.contracts.cast<WorkContract?>().firstWhere(
      (contract) =>
          contract != null &&
          contract.employeeId == savedEmployee.id &&
          (_isHospitalScoped ? _contractMatchesHospital(contract) : true),
      orElse: () => null,
    );
    final contractId =
        existingContract?.id ??
        (_isHospitalScoped && (widget.hospitalId?.trim().isNotEmpty ?? false)
            ? 'hosp-${widget.hospitalId!.trim()}-${savedEmployee.id}'
            : 'default-${savedEmployee.id}');
    final contract = WorkContract(
      id: contractId,
      employeeId: savedEmployee.id,
      institution: institution,
      hospitalId: _isHospitalScoped
          ? widget.hospitalId
          : existingContract?.hospitalId,
      role: typedRole,
      dailyHours: dailyHours,
      weeklyLimitHours: weeklyHours,
      remuneration: existingContract?.remuneration,
      active: true,
    );

    try {
      await _repository.upsertLocal(savedEmployee);
      if (widget.onSaveContract != null) {
        await widget.onSaveContract!(contract);
      } else {
        await _contractRepository.upsert(contract);
      }

      final updated = [..._employees];
      final index = updated.indexWhere((item) => item.id == savedEmployee.id);
      if (index == -1) {
        updated.insert(0, savedEmployee);
      } else {
        updated[index] = savedEmployee;
      }
      if (!mounted) return;
      setState(() {
        _employees = updated;
        _loadError = null;
      });
      widget.onEmployeesChanged?.call(updated);
      _showMessage(
        '${savedEmployee.name} adicionado como $typedRole (${formatCompactHours(weeklyHours)}/sem).',
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage('Não foi possível adicionar o funcionário: $error');
    }
  }

  Future<void> _openForm({Employee? employee}) async {
    final result = await showModalBottomSheet<Employee>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _cardBackground,
      builder: (_) => EmployeeFormSheet(employee: employee),
    );
    if (result == null || !mounted) return;

    final email = result.email.toLowerCase();
    final emailInUse = _employees.any(
      (item) => item.email.toLowerCase() == email && item.id != result.id,
    );
    if (emailInUse) {
      _showMessage('Este e-mail já está cadastrado.');
      return;
    }

    final previous = employee;
    final employeeDetailsChanged =
        previous != null &&
        (previous.role != result.role ||
            previous.department != result.department ||
            previous.jornada != result.jornada);
    final savedEmployee = Employee(
      id: result.id,
      name: result.name,
      email: email,
      phone: result.phone,
      role: result.role,
      department: result.department,
      hireDate: result.hireDate,
      active: result.active,
      salary: result.salary,
      jornada: result.jornada,
      changedAt: employeeDetailsChanged ? DateTime.now() : previous?.changedAt,
      archivedAt: result.active ? null : previous?.archivedAt ?? DateTime.now(),
    );

    final updated = [..._employees];
    final index = updated.indexWhere((item) => item.id == savedEmployee.id);
    if (index == -1) {
      updated.insert(0, savedEmployee);
    } else {
      updated[index] = savedEmployee;
    }
    await _saveEmployees(
      updated,
      successMessage: previous == null
          ? 'Funcionário cadastrado.'
          : 'Cadastro atualizado.',
    );
  }

  Future<void> _archive(Employee employee) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Arquivar funcionário?'),
        content: Text(
          '${employee.name} será marcado como desligado. '
          'O cadastro continuará disponível no histórico.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Arquivar'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final updated = _employees
        .map(
          (item) => item.id == employee.id
              ? Employee(
                  id: item.id,
                  name: item.name,
                  email: item.email,
                  phone: item.phone,
                  role: item.role,
                  department: item.department,
                  hireDate: item.hireDate,
                  active: false,
                  salary: item.salary,
                  jornada: item.jornada,
                  changedAt: item.changedAt,
                  archivedAt: DateTime.now(),
                )
              : item,
        )
        .toList();
    await _saveEmployees(updated, successMessage: 'Funcionário arquivado.');
  }

  bool _contractMatchesHospital(WorkContract contract) {
    if (!_isHospitalScoped) return true;
    return contract.matchesHospital(
      hospitalId: widget.hospitalId ?? '',
      hospitalName: widget.hospitalName ?? '',
    );
  }

  bool _shiftMatchesHospital(Plantao shift) {
    if (!_isHospitalScoped) return true;
    if (shift.contractId != null && shift.contractId!.isNotEmpty) {
      for (final contract in widget.contracts) {
        if (contract.id == shift.contractId) {
          return _contractMatchesHospital(contract);
        }
      }
    }
    final normalizedHospital = (widget.hospitalName ?? '').trim().toLowerCase();
    if (normalizedHospital.isEmpty) return false;
    return (shift.contractName ?? '').trim().toLowerCase() ==
        normalizedHospital;
  }

  bool _employeeMatchesHospital(Employee employee) {
    if (!_isHospitalScoped) return true;
    final hasContractHere = widget.contracts.any(
      (contract) =>
          contract.employeeId == employee.id &&
          _contractMatchesHospital(contract),
    );
    if (hasContractHere) return true;
    final hasShiftHere = widget.records.any(
      (shift) =>
          shift.deletedAt == null &&
          shift.employeeId == employee.id &&
          _shiftMatchesHospital(shift),
    );
    if (hasShiftHere) return true;
    final normalizedHospital = (widget.hospitalName ?? '').trim().toLowerCase();
    return normalizedHospital.isNotEmpty &&
        employee.department.trim().toLowerCase() == normalizedHospital;
  }

  bool _isExcludedAccount(Employee employee) {
    if (isDefaultAdminEmail(employee.email)) return true;
    final currentHospitalId = widget.hospitalId?.trim();
    if (currentHospitalId != null &&
        currentHospitalId.isNotEmpty &&
        employee.id == currentHospitalId) {
      return true;
    }
    return widget.excludedEmployeeIds.contains(employee.id);
  }

  List<Employee> get _scopedEmployees {
    final eligible = _employees
        .where((employee) => !_isExcludedAccount(employee))
        .toList();
    return _isHospitalScoped
        ? eligible.where(_employeeMatchesHospital).toList()
        : eligible;
  }

  double _localWeeklyHoursFor(String employeeId) {
    final weekStart = weekStartForDate(DateTime.now());
    final weekEnd = weekStart.add(const Duration(days: 7));
    return widget.records
        .where((shift) {
          if (shift.deletedAt != null || shift.employeeId != employeeId) {
            return false;
          }
          if (!_shiftMatchesHospital(shift)) return false;
          final day = DateTime(
            shift.date.year,
            shift.date.month,
            shift.date.day,
          );
          return !day.isBefore(weekStart) && day.isBefore(weekEnd);
        })
        .fold(0.0, (total, item) => total + item.effectiveHours);
  }

  void _openProfile(Employee employee) {
    final battery = calculateEmployeeWeeklyBattery(
      employeeId: employee.id,
      records: widget.records,
    );
    final allEmployeeContracts = widget.contracts
        .where((contract) => contract.employeeId == employee.id)
        .toList();
    final visibleContracts = _isHospitalScoped
        ? allEmployeeContracts.where(_contractMatchesHospital).toList()
        : allEmployeeContracts;
    final visibleContractIds = visibleContracts.map((c) => c.id).toSet();
    final rawRiskAlerts = evaluateScheduleRisks(
      employeeId: employee.id,
      records: widget.records,
      contracts: _isHospitalScoped ? visibleContracts : widget.contracts,
    );
    final riskAlerts = _isHospitalScoped
        ? rawRiskAlerts
              .where(
                (alert) =>
                    !alert.code.startsWith('contract_limit_exceeded_') ||
                    visibleContractIds.any(
                      (id) => alert.code == 'contract_limit_exceeded_$id',
                    ),
              )
              .toList()
        : rawRiskAlerts;
    final localHours = _isHospitalScoped
        ? _localWeeklyHoursFor(employee.id)
        : null;
    final externalHours = _isHospitalScoped && localHours != null
        ? (battery.weeklyHours - localHours).clamp(0.0, double.infinity)
        : null;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _cardBackground,
      builder: (_) => EmployeeProfileSheet(
        employee: employee,
        battery: battery,
        contracts: visibleContracts,
        riskAlerts: riskAlerts,
        hospitalScopeName: _isHospitalScoped ? _resolvedHospitalName : null,
        localHospitalHours: localHours,
        externalHours: externalHours,
        onManageContracts:
            _isHospitalScoped || widget.onOpenEmployeeContracts == null
            ? null
            : () {
                Navigator.pop(context);
                widget.onOpenEmployeeContracts!(employee);
              },
      ),
    );
  }

  List<Employee> get _filteredEmployees {
    final query = _searchController.text.trim().toLowerCase();
    return _scopedEmployees.where((employee) {
      final matchesQuery =
          query.isEmpty ||
          '${employee.name} ${employee.email} ${employee.role}'
              .toLowerCase()
              .contains(query);
      final matchesDepartment =
          _isHospitalScoped ||
          _department.isEmpty ||
          employee.department == _department;
      final matchesStatus =
          _status == 'Todos' ||
          (_status == 'Ativos' && employee.active) ||
          (_status == 'Arquivados' && !employee.active);
      return matchesQuery && matchesDepartment && matchesStatus;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final scoped = _scopedEmployees;
    final activeCount = scoped.where((employee) => employee.active).length;
    final departments = {
      ..._rolesByArea.keys,
      ...scoped.map((employee) => employee.department),
    }.toList()..sort();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _pageHeader(),
        const SizedBox(height: 18),
        _statistics(activeCount, scoped),
        const SizedBox(height: 20),
        _employeeListHeader(departments),
        const SizedBox(height: 12),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(36),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadError != null)
          _loadFailure()
        else
          ..._employeeCards(),
      ],
    );
  }

  Widget _pageHeader() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _isHospitalScoped
            ? 'MONITORAMENTO • ${_resolvedHospitalName.toUpperCase()}'
            : 'MONITORAMENTO DA EQUIPE',
        style: const TextStyle(
          color: _mutedText,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
      const SizedBox(height: 4),
      const Text(
        'Funcionários',
        style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      Text(
        _isHospitalScoped
            ? 'Mostrando apenas a equipe de $_resolvedHospitalName. A Bateria Humana consolida horas externas sem revelar outros hospitais.'
            : 'Acompanhe a carga horária, múltiplos vínculos e risco de fadiga da equipe.',
        style: const TextStyle(color: _mutedText, fontSize: 12),
      ),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _openAddEmployeeByEmail,
          icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
          label: const Text('Adicionar Funcionários'),
          style: FilledButton.styleFrom(
            backgroundColor: _accentColor,
            foregroundColor: _pageBackground,
            minimumSize: const Size.fromHeight(44),
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _statistics(int activeCount, List<Employee> scoped) {
    final archivedCount = scoped.length - activeCount;
    final overloadedCount = scoped
        .where(
          (employee) =>
              employee.active &&
              calculateEmployeeWeeklyBattery(
                employeeId: employee.id,
                records: widget.records,
              ).isOverloaded,
        )
        .length;
    final stats = [
      _StatData(
        'Em alerta (>60h)',
        '$overloadedCount',
        Icons.warning_amber_rounded,
        color: overloadedCount > 0 ? batteryRedColor : _successColor,
      ),
      _StatData(
        'Funcionários ativos',
        '$activeCount',
        Icons.person_outline,
        color: _successColor,
      ),
      _StatData(
        'Total monitorado',
        '${scoped.length}',
        Icons.people_alt_outlined,
      ),
      _StatData(
        'Arquivados',
        '$archivedCount',
        Icons.archive_outlined,
        color: _warningColor,
      ),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.85,
      children: stats.map((stat) {
        return _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(stat.icon, size: 18, color: stat.color ?? _accentColor),
              Text(
                stat.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _mutedText, fontSize: 11),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  stat.value,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _employeeListHeader(List<String> departments) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Cadastro de funcionários',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _searchController,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'Buscar por nome, e-mail ou cargo',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Limpar busca',
                  onPressed: () {
                    _searchController.clear();
                    setState(() {});
                  },
                  icon: const Icon(Icons.close),
                ),
          filled: true,
          fillColor: _cardBackground,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _borderColor),
          ),
        ),
      ),
      if (!_isHospitalScoped) ...[
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _department.isEmpty || departments.contains(_department)
              ? _department
              : '',
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Área Hospitalar',
            filled: true,
            fillColor: _cardBackground,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _borderColor),
            ),
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('Todas as áreas')),
            ...departments.map(
              (value) => DropdownMenuItem(value: value, child: Text(value)),
            ),
          ],
          onChanged: (value) => setState(() => _department = value ?? ''),
        ),
      ],
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        children: ['Todos', 'Ativos', 'Arquivados'].map((status) {
          return ChoiceChip(
            label: Text(status),
            selected: _status == status,
            onSelected: (_) => setState(() => _status = status),
          );
        }).toList(),
      ),
      const SizedBox(height: 8),
      Text(
        '${_filteredEmployees.length} '
        '${_filteredEmployees.length == 1 ? 'funcionário encontrado' : 'funcionários encontrados'}',
        style: const TextStyle(color: _mutedText, fontSize: 12),
      ),
    ],
  );

  List<Widget> _employeeCards() {
    final employees = _filteredEmployees;
    if (employees.isEmpty) {
      return [
        _Panel(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Column(
              children: [
                const Icon(
                  Icons.person_search_outlined,
                  size: 34,
                  color: _mutedText,
                ),
                const SizedBox(height: 8),
                Text(
                  _employees.isEmpty
                      ? 'Nenhum funcionário cadastrado.'
                      : 'Nenhum funcionário encontrado.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _mutedText),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    return employees.map(_employeeCard).toList();
  }

  Widget _employeeCard(Employee employee) {
    final battery = calculateEmployeeWeeklyBattery(
      employeeId: employee.id,
      records: widget.records,
    );
    final allActiveContracts = widget.contracts
        .where(
          (contract) => contract.employeeId == employee.id && contract.active,
        )
        .toList();
    final hospitalContracts = _isHospitalScoped
        ? allActiveContracts.where(_contractMatchesHospital).toList()
        : allActiveContracts;
    final displayRole = hospitalContracts.isNotEmpty
        ? hospitalContracts.first.role
        : employee.role;
    final localWeeklyHours = _isHospitalScoped
        ? _localWeeklyHoursFor(employee.id)
        : battery.weeklyHours;
    final externalWeeklyHours = _isHospitalScoped
        ? (battery.weeklyHours - localWeeklyHours).clamp(0.0, double.infinity)
        : 0.0;
    final riskAlerts = evaluateScheduleRisks(
      employeeId: employee.id,
      records: widget.records,
      contracts: _isHospitalScoped ? hospitalContracts : widget.contracts,
    );
    final hasIllegalRisk = riskAlerts.any(
      (alert) => alert.severity == ScheduleRiskSeverity.illegal,
    );
    final hasUnsafeRisk = riskAlerts.any(
      (alert) => alert.severity == ScheduleRiskSeverity.unsafe,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openProfile(employee),
        child: _Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0xFF293C5D),
                    foregroundColor: _accentColor,
                    child: Text(
                      employee.name.trim().isEmpty
                          ? '?'
                          : employee.name.trim()[0].toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Text(
                              employee.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            if (employee.isNewHire)
                              const _Tag(label: 'Novo', color: _successColor),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          employee.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _mutedText,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  EmployeeBatteryBadge(snapshot: battery),
                  PopupMenuButton<String>(
                    tooltip: 'Ações do funcionário',
                    onSelected: (action) {
                      if (action == 'profile') _openProfile(employee);
                      if (action == 'contracts' &&
                          widget.onOpenEmployeeContracts != null) {
                        widget.onOpenEmployeeContracts!(employee);
                      }
                      if (action == 'edit') _openForm(employee: employee);
                      if (action == 'archive') _archive(employee);
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'profile',
                        child: Text('Ver monitoramento'),
                      ),
                      if (!_isHospitalScoped &&
                          widget.onOpenEmployeeContracts != null)
                        const PopupMenuItem(
                          value: 'contracts',
                          child: Text('Ver contratos e trabalhos'),
                        ),
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Ajustar parâmetros'),
                      ),
                      if (employee.active)
                        const PopupMenuItem(
                          value: 'archive',
                          child: Text('Arquivar'),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(displayRole, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 3),
              Text(
                '${employee.jornada.scale} • '
                '${_EmployeeFormSheetState._formatNumber(employee.jornada.weeklyHours)}h/sem • '
                '${_EmployeeFormSheetState._formatNumber(employee.jornada.dailyHours)}h/dia',
                style: const TextStyle(color: _mutedText, fontSize: 10),
              ),
              if (_isHospitalScoped && externalWeeklyHours > 0.01) ...[
                const SizedBox(height: 5),
                Text(
                  '${formatCompactHours(localWeeklyHours)} neste hospital • '
                  '+${formatCompactHours(externalWeeklyHours)} externas (privado)',
                  style: const TextStyle(
                    color: _accentColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  if (!_isHospitalScoped)
                    _Tag(label: employee.department, color: _accentColor),
                  _Tag(
                    label: employee.active ? 'Ativo' : 'Arquivado',
                    color: employee.active ? _successColor : _warningColor,
                  ),
                  _Tag(label: battery.label, color: battery.color),
                  if (hasIllegalRisk)
                    const _Tag(
                      label: 'Jornada irregular',
                      color: batteryRedColor,
                    )
                  else if (hasUnsafeRisk)
                    const _Tag(label: 'Jornada insegura', color: _warningColor),
                  if (!_isHospitalScoped && allActiveContracts.length > 1)
                    _Tag(
                      label: '${allActiveContracts.length} trabalhos',
                      color: _accentColor,
                    ),
                  if (employee.changedAt != null)
                    const _Tag(label: 'Atualizado', color: _warningColor),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Admissão: ${DateFormat('dd/MM/yyyy').format(employee.hireDate)}',
                style: const TextStyle(color: _mutedText, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loadFailure() => _Panel(
    child: Column(
      children: [
        Text(_loadError!, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _loadEmployees,
          icon: const Icon(Icons.refresh),
          label: const Text('Tentar novamente'),
        ),
      ],
    ),
  );
}

class EmployeeFormSheet extends StatefulWidget {
  const EmployeeFormSheet({super.key, this.employee});

  final Employee? employee;

  @override
  State<EmployeeFormSheet> createState() => _EmployeeFormSheetState();
}

class _EmployeeFormSheetState extends State<EmployeeFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _dailyHours;
  late final TextEditingController _weeklyHours;
  late final TextEditingController _defaultBreakMinutes;
  late final TextEditingController _overtimePercent;
  late final TextEditingController _nightAdditionalPercent;
  late final TextEditingController _nightHourMinutes;
  String _role = '';
  String _scale = '5x2';
  TimeOfDay _nightStart = const TimeOfDay(hour: 22, minute: 0);
  TimeOfDay _nightEnd = const TimeOfDay(hour: 5, minute: 0);
  late DateTime _hireDate;
  late bool _active;
  String _department = '';

  @override
  void initState() {
    super.initState();
    final employee = widget.employee;
    _name = TextEditingController(text: employee?.name ?? '');
    _email = TextEditingController(text: employee?.email ?? '');
    _phone = TextEditingController(text: employee?.phone ?? '');
    final existingDepartment = employee?.department ?? '';
    _department = hospitalRolesByArea.containsKey(existingDepartment)
        ? existingDepartment
        : hospitalRolesByArea.keys.first;
    final areaRoles = hospitalRolesByArea[_department] ?? const <String>[];
    final existingRole = employee?.role ?? '';
    _role = employee != null && areaRoles.contains(existingRole)
        ? existingRole
        : (areaRoles.isEmpty ? '' : areaRoles.first);
    final jornada = employee?.jornada ?? const Jornada();
    _scale = jornada.scale;
    _dailyHours = TextEditingController(
      text: _formatNumber(jornada.dailyHours),
    );
    _weeklyHours = TextEditingController(
      text: _formatNumber(jornada.weeklyHours),
    );
    _defaultBreakMinutes = TextEditingController(
      text: jornada.defaultBreakMinutes.toString(),
    );
    _overtimePercent = TextEditingController(
      text: _formatNumber(jornada.overtimePercent),
    );
    _nightAdditionalPercent = TextEditingController(
      text: _formatNumber(jornada.nightAdditionalPercent),
    );
    _nightHourMinutes = TextEditingController(
      text: _formatNumber(jornada.nightHourMinutes),
    );
    _nightStart = TimeOfDay(
      hour: jornada.nightStartMinutes ~/ 60,
      minute: jornada.nightStartMinutes % 60,
    );
    _nightEnd = TimeOfDay(
      hour: jornada.nightEndMinutes ~/ 60,
      minute: jornada.nightEndMinutes % 60,
    );
    _hireDate = employee?.hireDate ?? DateTime.now();
    _active = employee?.active ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _dailyHours.dispose();
    _weeklyHours.dispose();
    _defaultBreakMinutes.dispose();
    _overtimePercent.dispose();
    _nightAdditionalPercent.dispose();
    _nightHourMinutes.dispose();
    super.dispose();
  }

  static String _formatNumber(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  static double _parseNumber(TextEditingController controller) =>
      double.parse(controller.text.trim().replaceAll(',', '.'));

  static int _timeInMinutes(TimeOfDay time) => time.hour * 60 + time.minute;

  static String _timeLabel(TimeOfDay time) =>
      DateFormat('HH:mm').format(DateTime(2000, 1, 1, time.hour, time.minute));

  String? _validateNumber(
    String? value, {
    required bool allowZero,
    bool integer = false,
  }) {
    final normalized = value?.trim().replaceAll(',', '.') ?? '';
    if (integer) {
      final number = int.tryParse(normalized);
      if (number == null || (allowZero ? number < 0 : number <= 0)) {
        return 'Informe um número inteiro válido.';
      }
      return null;
    }
    final number = double.tryParse(normalized);
    if (number == null ||
        !number.isFinite ||
        (allowZero ? number < 0 : number <= 0)) {
      return 'Informe um valor válido.';
    }
    return null;
  }

  Future<void> _pickNightTime(bool isStart) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: isStart ? _nightStart : _nightEnd,
    );
    if (selected == null) return;
    setState(() {
      if (isStart) {
        _nightStart = selected;
      } else {
        _nightEnd = selected;
      }
    });
  }

  Future<void> _pickHireDate() async {
    final today = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _hireDate.isAfter(today) ? today : _hireDate,
      firstDate: DateTime(1970),
      lastDate: today,
    );
    if (date != null) setState(() => _hireDate = date);
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final jornada = Jornada(
      scale: _scale,
      dailyHours: _parseNumber(_dailyHours),
      weeklyHours: _parseNumber(_weeklyHours),
      defaultBreakMinutes: int.parse(_defaultBreakMinutes.text.trim()),
      overtimePercent: _parseNumber(_overtimePercent),
      nightAdditionalPercent: _parseNumber(_nightAdditionalPercent),
      nightStartMinutes: _timeInMinutes(_nightStart),
      nightEndMinutes: _timeInMinutes(_nightEnd),
      nightHourMinutes: _parseNumber(_nightHourMinutes),
    );

    Navigator.pop(
      context,
      Employee(
        id:
            widget.employee?.id ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        name: _name.text.trim(),
        email: _email.text.trim().toLowerCase(),
        phone: _phone.text.trim(),
        role: _role,
        department: _department,
        hireDate: _hireDate,
        active: _active,
        salary: widget.employee?.salary,
        jornada: jornada,
        changedAt: widget.employee?.changedAt,
        archivedAt: widget.employee?.archivedAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final departments = _rolesByArea.keys.toList();
    final roles = [...?_rolesByArea[_department]];

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _mutedText.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                widget.employee == null
                    ? 'Adicionar funcionário'
                    : 'Editar funcionário',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 18),
              _input(
                controller: _name,
                label: 'Nome completo *',
                icon: Icons.person_outline,
                validator: (value) => value == null || value.trim().length < 3
                    ? 'Informe o nome completo.'
                    : null,
              ),
              const SizedBox(height: 12),
              _input(
                controller: _email,
                label: 'E-mail *',
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  final email = value?.trim() ?? '';
                  if (email.isEmpty) return 'Informe o e-mail.';
                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                    return 'Informe um e-mail válido.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              _input(
                controller: _phone,
                label: 'Telefone',
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _department.isEmpty ? null : _department,
                decoration: _decoration(
                  'Área Hospitalar *',
                  Icons.business_outlined,
                ),
                items: departments
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                validator: (value) =>
                    value == null ? 'Selecione uma área.' : null,
                onChanged: (value) => setState(() {
                  _department = value ?? '';
                  final areaRoles = _rolesByArea[_department] ?? const [];
                  if (!areaRoles.contains(_role)) {
                    _role = areaRoles.isEmpty ? '' : areaRoles.first;
                  }
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey(_department),
                initialValue: _role.isEmpty ? null : _role,
                decoration: _decoration('Cargo *', Icons.badge_outlined),
                items: roles
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                validator: (value) =>
                    value == null ? 'Selecione um cargo.' : null,
                onChanged: (value) => setState(() => _role = value ?? ''),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickHireDate,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: _decoration(
                    'Data de admissão *',
                    Icons.calendar_today,
                  ),
                  child: Text(DateFormat('dd/MM/yyyy').format(_hireDate)),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<bool>(
                isExpanded: true,
                initialValue: _active,
                decoration: _decoration('Status', Icons.toggle_on_outlined),
                items: const [
                  DropdownMenuItem(value: true, child: Text('Ativo')),
                  DropdownMenuItem(value: false, child: Text('Desligado')),
                ],
                onChanged: (value) =>
                    setState(() => _active = value ?? _active),
              ),
              const SizedBox(height: 8),
              ExpansionTile(
                initiallyExpanded: true,
                tilePadding: EdgeInsets.zero,
                title: const Text(
                  'Jornada e parâmetros contratuais',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '$_scale • ${_weeklyHours.text}h semanais',
                  style: const TextStyle(color: _mutedText, fontSize: 12),
                ),
                childrenPadding: const EdgeInsets.only(bottom: 12),
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _scale,
                    decoration: _decoration(
                      'Tipo de escala',
                      Icons.event_repeat,
                    ),
                    items: const [
                      DropdownMenuItem(value: '5x2', child: Text('5x2')),
                      DropdownMenuItem(value: '6x1', child: Text('6x1')),
                      DropdownMenuItem(value: '12x36', child: Text('12x36')),
                      DropdownMenuItem(value: '4x2', child: Text('4x2')),
                      DropdownMenuItem(
                        value: 'Personalizada',
                        child: Text('Personalizada'),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => _scale = value ?? _scale),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _input(
                          controller: _dailyHours,
                          label: 'Jornada diária (h)',
                          icon: Icons.schedule,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          validator: (value) =>
                              _validateNumber(value, allowZero: false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _input(
                          controller: _weeklyHours,
                          label: 'Jornada semanal (h)',
                          icon: Icons.date_range,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          validator: (value) =>
                              _validateNumber(value, allowZero: false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _input(
                    controller: _defaultBreakMinutes,
                    label: 'Intervalo padrão (min)',
                    icon: Icons.free_breakfast_outlined,
                    keyboardType: TextInputType.number,
                    validator: (value) =>
                        _validateNumber(value, allowZero: true, integer: true),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _input(
                          controller: _overtimePercent,
                          label: 'Referência hora extra (%)',
                          icon: Icons.percent,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          validator: (value) =>
                              _validateNumber(value, allowZero: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _input(
                          controller: _nightAdditionalPercent,
                          label: 'Referência noturna (%)',
                          icon: Icons.nightlight_outlined,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          validator: (value) =>
                              _validateNumber(value, allowZero: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _scheduleTimeChoice(
                          'Início período noturno',
                          _nightStart,
                          () => _pickNightTime(true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _scheduleTimeChoice(
                          'Fim período noturno',
                          _nightEnd,
                          () => _pickNightTime(false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _input(
                    controller: _nightHourMinutes,
                    label: 'Duração hora noturna (min)',
                    icon: Icons.timelapse,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) =>
                        _validateNumber(value, allowZero: false),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Parâmetros de referência configuráveis; não classificam horas extras ou adicionais automaticamente.',
                    style: TextStyle(color: _mutedText, fontSize: 11),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _submit,
                      child: const Text('Salvar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _input({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    FormFieldValidator<String>? validator,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    validator: validator,
    decoration: _decoration(label, icon),
  );

  Widget _scheduleTimeChoice(
    String label,
    TimeOfDay time,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: _decoration(label, Icons.schedule),
        child: Text(_timeLabel(time)),
      ),
    ),
  );
}

class EmployeeProfileSheet extends StatelessWidget {
  const EmployeeProfileSheet({
    super.key,
    required this.employee,
    this.battery,
    this.contracts = const [],
    this.riskAlerts = const [],
    this.hospitalScopeName,
    this.localHospitalHours,
    this.externalHours,
    this.onManageContracts,
  });

  final Employee employee;
  final HumanBatterySnapshot? battery;
  final List<WorkContract> contracts;
  final List<ScheduleRiskAlert> riskAlerts;
  final String? hospitalScopeName;
  final double? localHospitalHours;
  final double? externalHours;
  final VoidCallback? onManageContracts;

  @override
  Widget build(BuildContext context) {
    final jornada = employee.jornada;
    final nightStart = TimeOfDay(
      hour: jornada.nightStartMinutes ~/ 60,
      minute: jornada.nightStartMinutes % 60,
    );
    final nightEnd = TimeOfDay(
      hour: jornada.nightEndMinutes ~/ 60,
      minute: jornada.nightEndMinutes % 60,
    );
    final details = <(String, String)>[
      ('Status', employee.active ? 'Ativo' : 'Desligado'),
      if (!employee.active && employee.archivedAt != null)
        ('Arquivado em', DateFormat('dd/MM/yyyy').format(employee.archivedAt!)),
      ('E-mail', employee.email),
      ('Telefone', employee.phone.isEmpty ? 'Não informado' : employee.phone),
      ('Cargo', employee.role),
      ('Área Hospitalar', employee.department),
      ('Admissão', DateFormat('dd/MM/yyyy').format(employee.hireDate)),
      ('Escala', jornada.scale),
      (
        'Jornada diária',
        '${_EmployeeFormSheetState._formatNumber(jornada.dailyHours)}h',
      ),
      (
        'Jornada semanal',
        '${_EmployeeFormSheetState._formatNumber(jornada.weeklyHours)}h',
      ),
      ('Intervalo padrão', '${jornada.defaultBreakMinutes} min'),
      (
        'Referência hora extra',
        '${_EmployeeFormSheetState._formatNumber(jornada.overtimePercent)}%',
      ),
      (
        'Referência noturna',
        '${_EmployeeFormSheetState._formatNumber(jornada.nightAdditionalPercent)}%',
      ),
      (
        'Período noturno',
        '${_EmployeeFormSheetState._timeLabel(nightStart)}–${_EmployeeFormSheetState._timeLabel(nightEnd)}',
      ),
      (
        'Hora noturna',
        '${_EmployeeFormSheetState._formatNumber(jornada.nightHourMinutes)} min',
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'PERFIL DO FUNCIONÁRIO',
            style: TextStyle(
              color: _mutedText,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            employee.name,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          if (employee.changedAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'Cadastro atualizado em '
              '${DateFormat('dd/MM/yyyy').format(employee.changedAt!)}.',
              style: const TextStyle(color: _warningColor, fontSize: 13),
            ),
          ],
          if (battery != null) ...[
            const SizedBox(height: 12),
            _Panel(
              child: Row(
                children: [
                  HumanBatteryIcon(
                    percent: battery!.percent,
                    color: battery!.color,
                    width: 36,
                    height: 58,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'BATERIA HUMANA (CONSOLIDADA)',
                          style: TextStyle(
                            color: _mutedText,
                            fontSize: 9,
                            letterSpacing: 1,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${formatCompactHours(battery!.weeklyHours)} / ${battery!.weeklyLimitHours.toInt()}h na semana',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          battery!.label,
                          style: TextStyle(
                            color: battery!.color,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (hospitalScopeName != null &&
                            localHospitalHours != null &&
                            externalHours != null &&
                            externalHours! > 0.01) ...[
                          const SizedBox(height: 5),
                          Text(
                            '${formatCompactHours(localHospitalHours!)} em $hospitalScopeName • '
                            '+${formatCompactHours(externalHours!)} externas (outro vínculo privado)',
                            style: const TextStyle(
                              color: _accentColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (riskAlerts.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'ALERTAS DE JORNADA E ESCALA',
              style: TextStyle(
                color: _mutedText,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 6),
            ...riskAlerts.map((alert) {
              final alertColor = alert.severity == ScheduleRiskSeverity.illegal
                  ? batteryRedColor
                  : alert.severity == ScheduleRiskSeverity.unsafe
                  ? _warningColor
                  : _accentColor;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: alertColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: alertColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${alert.badgeLabel} • ${alert.title}',
                        style: TextStyle(
                          color: alertColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        alert.description,
                        style: const TextStyle(color: _mutedText, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
          if (contracts.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'TRABALHOS / CONTRATOS',
              style: TextStyle(
                color: _mutedText,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 6),
            ...contracts.map(
              (contract) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _Panel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.work_outline,
                        size: 16,
                        color: _accentColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${contract.institution} • ${contract.role} (${formatCompactHours(contract.weeklyLimitHours)}/sem)',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          ...details.map(
            (detail) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 112,
                    child: Text(
                      detail.$1,
                      style: const TextStyle(color: _mutedText, fontSize: 13),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      detail.$2,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (onManageContracts != null) ...[
            OutlinedButton.icon(
              onPressed: onManageContracts,
              icon: const Icon(Icons.work_outline, size: 17),
              label: const Text('Gerenciar contratos'),
            ),
            const SizedBox(height: 8),
          ],
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }
}

class _StatData {
  const _StatData(this.label, this.value, this.icon, {this.color});

  final String label;
  final String value;
  final IconData icon;
  final Color? color;
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = const EdgeInsets.all(13)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: _cardBackground,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _borderColor),
    ),
    child: child,
  );
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700),
    ),
  );
}

InputDecoration _decoration(String label, IconData icon) => InputDecoration(
  labelText: label,
  prefixIcon: Icon(icon),
  filled: true,
  fillColor: _pageBackground,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: _borderColor),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: _borderColor),
  ),
);

const _quickWeeklyHoursOptions = <double>[24, 36, 40, 44, 60];

class _AddEmployeeByEmailDialog extends StatefulWidget {
  const _AddEmployeeByEmailDialog({
    required this.profileRepository,
    this.hospitalName,
  });

  final UserProfileRepository profileRepository;
  final String? hospitalName;

  @override
  State<_AddEmployeeByEmailDialog> createState() =>
      _AddEmployeeByEmailDialogState();
}

class _AddEmployeeByEmailDialogState extends State<_AddEmployeeByEmailDialog> {
  final _emailController = TextEditingController();
  final _weeklyHoursController = TextEditingController(text: '36');

  late String _selectedArea = hospitalRolesByArea.keys.first;
  late String _selectedRole = hospitalRolesByArea.values.first.first;

  UserProfile? _foundProfile;
  bool _searching = false;
  String? _searchError;
  String? _formError;

  @override
  void dispose() {
    _emailController.dispose();
    _weeklyHoursController.dispose();
    super.dispose();
  }

  Future<UserProfile?> _lookupEmail() async {
    final typedEmail = _emailController.text.trim();
    if (typedEmail.isEmpty || !typedEmail.contains('@')) {
      setState(() {
        _foundProfile = null;
        _searchError = 'Informe um e-mail válido cadastrado no Firebase.';
      });
      return null;
    }

    setState(() {
      _searching = true;
      _searchError = null;
      _formError = null;
    });

    final result = await widget.profileRepository.findByEmailInFirebase(
      typedEmail,
    );
    if (!mounted) return null;

    final profile = result.profile;
    if (profile == null) {
      setState(() {
        _searching = false;
        _foundProfile = null;
        _searchError =
            result.error ??
            'Nenhum perfil encontrado no Firebase com esse e-mail.';
      });
      return null;
    }

    if (profile.isAdmin || profile.isRh) {
      setState(() {
        _searching = false;
        _foundProfile = null;
        _searchError =
            'Esta conta pertence a um ${profile.isAdmin ? 'ADM' : 'RH'} e não pode ser adicionada como funcionário.';
      });
      return null;
    }

    if (profile.isDisabled) {
      setState(() {
        _searching = false;
        _foundProfile = null;
        _searchError = 'Esta conta está desativada no aplicativo.';
      });
      return null;
    }

    setState(() {
      _searching = false;
      _foundProfile = profile;
      _searchError = null;
    });
    return profile;
  }

  Future<void> _submit() async {
    final typedEmail = _emailController.text.trim().toLowerCase();
    var profile = _foundProfile;
    if (profile == null || profile.email.trim().toLowerCase() != typedEmail) {
      profile = await _lookupEmail();
      if (profile == null || !mounted) return;
    }

    final role = _selectedRole.trim();
    if (role.isEmpty) {
      setState(() {
        _formError = 'Selecione o cargo do funcionário.';
      });
      return;
    }

    final parsedHours = double.tryParse(
      _weeklyHoursController.text.trim().replaceAll(',', '.'),
    );
    if (parsedHours == null || parsedHours <= 0 || parsedHours > 168) {
      setState(() {
        _formError = 'Informe horas semanais válidas (entre 1 e 168).';
      });
      return;
    }

    Navigator.pop(context, (
      profile: profile,
      area: _selectedArea,
      role: role,
      weeklyHours: parsedHours,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final found = _foundProfile;
    final hospitalLabel = widget.hospitalName?.trim();
    final areaRoles = hospitalRolesByArea[_selectedArea] ?? const <String>[];
    return AlertDialog(
      backgroundColor: _cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _borderColor),
      ),
      title: const Text(
        'Adicionar Funcionários',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                hospitalLabel != null && hospitalLabel.isNotEmpty
                    ? 'Puxe o perfil pelo e-mail cadastrado no Firebase para vincular à equipe de $hospitalLabel.'
                    : 'Puxe o perfil pelo e-mail cadastrado no Firebase e defina a Área Hospitalar, o cargo e as horas semanais.',
                style: const TextStyle(color: _mutedText, fontSize: 11.5),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) {
                        if (_foundProfile != null || _searchError != null) {
                          setState(() {
                            _foundProfile = null;
                            _searchError = null;
                          });
                        }
                      },
                      onFieldSubmitted: (_) => _lookupEmail(),
                      decoration: _decoration(
                        'E-mail no Firebase *',
                        Icons.email_outlined,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 54,
                    child: FilledButton(
                      onPressed: _searching ? null : _lookupEmail,
                      style: FilledButton.styleFrom(
                        backgroundColor: _accentColor,
                        foregroundColor: _pageBackground,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _searching
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _pageBackground,
                              ),
                            )
                          : const Text(
                              'Buscar',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                ],
              ),
              if (_searchError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _searchError!,
                  style: const TextStyle(
                    color: Color(0xFFE5484D),
                    fontSize: 11.5,
                  ),
                ),
              ],
              if (found != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _successColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _successColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.verified_outlined,
                        color: _successColor,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              found.name.trim().isNotEmpty
                                  ? found.name.trim()
                                  : found.email,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${found.email} • Perfil encontrado no Firebase',
                              style: const TextStyle(
                                color: _mutedText,
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _selectedArea,
                decoration: _decoration(
                  'Área Hospitalar *',
                  Icons.local_hospital_outlined,
                ),
                items: hospitalRolesByArea.keys
                    .map(
                      (area) => DropdownMenuItem<String>(
                        value: area,
                        child: Text(
                          area,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value == null) return;
                  final rolesForArea =
                      hospitalRolesByArea[value] ?? const <String>[];
                  setState(() {
                    _selectedArea = value;
                    _selectedRole = rolesForArea.isEmpty
                        ? ''
                        : rolesForArea.first;
                    _formError = null;
                  });
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(_selectedArea),
                isExpanded: true,
                initialValue: areaRoles.contains(_selectedRole)
                    ? _selectedRole
                    : (areaRoles.isEmpty ? null : areaRoles.first),
                decoration: _decoration('Cargo *', Icons.badge_outlined),
                items: areaRoles
                    .map(
                      (role) => DropdownMenuItem<String>(
                        value: role,
                        child: Text(
                          role,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _selectedRole = value;
                    _formError = null;
                  });
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _weeklyHoursController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) {
                  if (_formError != null) setState(() => _formError = null);
                },
                decoration: _decoration(
                  'Horas semanais *',
                  Icons.schedule_outlined,
                ).copyWith(suffixText: 'h/sem'),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _quickWeeklyHoursOptions.map((hours) {
                  final label = '${hours.toInt()}h';
                  final selected =
                      double.tryParse(
                        _weeklyHoursController.text.trim().replaceAll(',', '.'),
                      ) ==
                      hours;
                  return ChoiceChip(
                    label: Text(label, style: const TextStyle(fontSize: 11)),
                    selected: selected,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      _weeklyHoursController.text = '${hours.toInt()}';
                      _formError = null;
                    }),
                  );
                }).toList(),
              ),
              if (_formError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _formError!,
                  style: const TextStyle(
                    color: Color(0xFFE5484D),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _searching ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: _accentColor,
            foregroundColor: _pageBackground,
          ),
          child: const Text('Adicionar'),
        ),
      ],
    );
  }
}
