import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/employee.dart';
import '../models/jornada.dart';
import '../services/employee_repository.dart';

const _pageBackground = Color(0xFF0C0F14);
const _cardBackground = Color(0xFF151A20);
const _borderColor = Color(0xFF29313A);
const _mutedText = Color(0xFF8994A1);
const _accentColor = Color(0xFF4F9FFF);
const _successColor = Color(0xFF29A35A);
const _warningColor = Color(0xFFF08A3C);

const _rolesByArea = <String, List<String>>{
  'Área assistencial': [
    'Médico',
    'Médico plantonista',
    'Médico diarista',
    'Médico especialista',
    'Médico intensivista',
    'Diretor técnico médico',
    'Enfermeiro',
    'Técnico de enfermagem',
    'Auxiliar de enfermagem',
    'Coordenador de enfermagem',
    'Gerente de enfermagem',
    'Fisioterapeuta',
    'Nutricionista',
    'Psicólogo',
    'Assistente social',
    'Fonoaudiólogo',
  ],
  'Diagnóstico e apoio terapêutico': [
    'Técnico de radiologia',
    'Técnico de laboratório',
    'Biomédico',
    'Farmacêutico',
    'Técnico de farmácia',
  ],
  'Apoio operacional e hotelaria hospitalar': [
    'Auxiliar de higienização',
    'Auxiliar de limpeza hospitalar',
    'Profissional de rouparia',
    'Profissional de lavanderia',
    'Copeiro hospitalar',
    'Cozinheiro hospitalar',
    'Maqueiro',
    'Profissional de manutenção',
    'Engenheiro clínico',
    'Recepcionista hospitalar',
    'Porteiro',
    'Segurança patrimonial',
    'Técnico em Segurança do Trabalho',
    'Coordenador de hotelaria hospitalar',
    'Gerente de manutenção',
  ],
  'Área administrativa e financeira': [
    'Analista de faturamento hospitalar',
    'Coordenador de faturamento',
    'Assistente de autorização de convênios',
    'Assistente de compras',
    'Almoxarife',
    'Profissional de recursos humanos',
    'Analista de RH',
    'Coordenador de recursos humanos',
    'Gerente de recursos humanos',
    'Técnico de informática',
    'Analista de TI',
    'Coordenador de tecnologia da informação',
    'Gerente financeiro',
    'Diretor financeiro',
    'Profissional de controladoria',
    'Gerente administrativo hospitalar',
    'Diretor administrativo',
  ],
  'Gestão e direção hospitalar': [
    'Diretor geral',
    'Diretor clínico',
    'Diretor técnico',
    'Gerente administrativo',
    'Gerente de projetos',
    'Gerente de farmácia',
    'Coordenador de farmácia',
    'Coordenador de tecnologia da informação',
    'Coordenador de hotelaria hospitalar',
  ],
};

class EmployeeManagementPage extends StatefulWidget {
  const EmployeeManagementPage({
    super.key,
    this.firestore,
    this.auth,
    this.onEmployeesChanged,
  });

  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final ValueChanged<List<Employee>>? onEmployeesChanged;

  @override
  State<EmployeeManagementPage> createState() => _EmployeeManagementPageState();
}

class _EmployeeManagementPageState extends State<EmployeeManagementPage> {
  late final EmployeeRepository _repository = EmployeeRepository(
    firestore: widget.firestore,
    auth: widget.auth,
  );
  final TextEditingController _searchController = TextEditingController();

  List<Employee> _employees = [];
  String _department = '';
  String _status = 'Todos';
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadEmployees();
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

  void _openProfile(Employee employee) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _cardBackground,
      builder: (_) => EmployeeProfileSheet(employee: employee),
    );
  }

  List<Employee> get _filteredEmployees {
    final query = _searchController.text.trim().toLowerCase();
    return _employees.where((employee) {
      final matchesQuery =
          query.isEmpty ||
          '${employee.name} ${employee.email} ${employee.role}'
              .toLowerCase()
              .contains(query);
      final matchesDepartment =
          _department.isEmpty || employee.department == _department;
      final matchesStatus =
          _status == 'Todos' ||
          (_status == 'Ativos' && employee.active) ||
          (_status == 'Arquivados' && !employee.active);
      return matchesQuery && matchesDepartment && matchesStatus;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _employees.where((employee) => employee.active).length;
    final departments = {
      ..._rolesByArea.keys,
      ..._employees.map((employee) => employee.department),
    }.toList()..sort();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _pageHeader(),
        const SizedBox(height: 18),
        _statistics(activeCount),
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

  Widget _pageHeader() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'GESTÃO DE PESSOAS',
              style: TextStyle(
                color: _mutedText,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Funcionários',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 4),
            Text(
              'Pessoas em primeiro lugar.',
              style: TextStyle(color: _mutedText, fontSize: 13),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      FilledButton.icon(
        onPressed: _loading ? null : () => _openForm(),
        icon: const Icon(Icons.add, size: 19),
        label: const Text('Adicionar'),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      ),
    ],
  );

  Widget _statistics(int activeCount) {
    final archivedCount = _employees.length - activeCount;
    final stats = [
      _StatData(
        'Total de registros',
        '${_employees.length}',
        Icons.people_alt_outlined,
      ),
      _StatData(
        'Funcionários ativos',
        '$activeCount',
        Icons.person_outline,
        color: _successColor,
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
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        initialValue: _department.isEmpty || departments.contains(_department)
            ? _department
            : '',
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Área de atuação',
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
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
                        style: const TextStyle(color: _mutedText, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Ações do funcionário',
                  onSelected: (action) {
                    if (action == 'profile') _openProfile(employee);
                    if (action == 'edit') _openForm(employee: employee);
                    if (action == 'archive') _archive(employee);
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'profile',
                      child: Text('Ver perfil'),
                    ),
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Editar cadastro'),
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
            Text(employee.role, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 3),
            Text(
              '${employee.jornada.scale} • '
              '${_EmployeeFormSheetState._formatNumber(employee.jornada.weeklyHours)}h/sem • '
              '${_EmployeeFormSheetState._formatNumber(employee.jornada.dailyHours)}h/dia',
              style: const TextStyle(color: _mutedText, fontSize: 10),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                _Tag(label: employee.department, color: _accentColor),
                _Tag(
                  label: employee.active ? 'Ativo' : 'Arquivado',
                  color: employee.active ? _successColor : _warningColor,
                ),
                if (employee.changedAt != null)
                  const _Tag(
                    label: 'Atualizado',
                    color: _warningColor,
                  ),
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
    _role = employee?.role ?? '';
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
    _department = employee?.department ?? '';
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

  static String _timeLabel(TimeOfDay time) => DateFormat('HH:mm').format(
    DateTime(2000, 1, 1, time.hour, time.minute),
  );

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
    if (_department.isNotEmpty && !departments.contains(_department)) {
      departments.add(_department);
    }
    final roles = [...?_rolesByArea[_department]];
    if (_role.isNotEmpty && !roles.contains(_role)) roles.add(_role);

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
                  'Área de atuação *',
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
                    decoration: _decoration('Tipo de escala', Icons.event_repeat),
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
                    validator: (value) => _validateNumber(
                      value,
                      allowZero: true,
                      integer: true,
                    ),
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
  const EmployeeProfileSheet({super.key, required this.employee});

  final Employee employee;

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
      ('Área de atuação', employee.department),
      ('Admissão', DateFormat('dd/MM/yyyy').format(employee.hireDate)),
      ('Escala', jornada.scale),
      ('Jornada diária', '${_EmployeeFormSheetState._formatNumber(jornada.dailyHours)}h'),
      ('Jornada semanal', '${_EmployeeFormSheetState._formatNumber(jornada.weeklyHours)}h'),
      ('Intervalo padrão', '${jornada.defaultBreakMinutes} min'),
      ('Referência hora extra', '${_EmployeeFormSheetState._formatNumber(jornada.overtimePercent)}%'),
      ('Referência noturna', '${_EmployeeFormSheetState._formatNumber(jornada.nightAdditionalPercent)}%'),
      (
        'Período noturno',
        '${_EmployeeFormSheetState._timeLabel(nightStart)}–${_EmployeeFormSheetState._timeLabel(nightEnd)}',
      ),
      ('Hora noturna', '${_EmployeeFormSheetState._formatNumber(jornada.nightHourMinutes)} min'),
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
