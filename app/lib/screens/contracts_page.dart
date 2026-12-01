import 'package:flutter/material.dart';

import '../models/employee.dart';
import '../models/plantao.dart';
import '../models/work_contract.dart';
import '../services/battery_service.dart';
import '../services/hospital_directory_repository.dart';

const _contractsBg = Color(0xFF0B0F14);
const _contractsPanel = Color(0xFF141920);
const _contractsBorder = Color(0xFF252D38);
const _contractsMuted = Color(0xFF8A95A5);
const _contractsBlue = Color(0xFF589CFF);
const _contractsGreen = Color(0xFF34C77B);
const _contractsRed = Color(0xFFE5484D);
const _customHospitalOption = '__custom_hospital__';

class ContractsPage extends StatelessWidget {
  const ContractsPage({
    super.key,
    required this.employee,
    required this.contracts,
    required this.records,
    required this.onSaveContract,
    required this.onToggleContractActive,
    this.hospitals = const [],
    this.onDeleteContract,
  });

  final Employee? employee;
  final List<WorkContract> contracts;
  final List<Plantao> records;
  final List<HospitalAccount> hospitals;
  final Future<void> Function(WorkContract contract) onSaveContract;
  final Future<void> Function(WorkContract contract, bool active)
  onToggleContractActive;
  final Future<void> Function(WorkContract contract)? onDeleteContract;

  Future<void> _confirmDelete(
    BuildContext context,
    WorkContract contract,
  ) async {
    final deleteCallback = onDeleteContract;
    if (deleteCallback == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _contractsPanel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: _contractsBorder),
        ),
        title: const Text(
          'Excluir trabalho?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'O contrato "${contract.institution}" (${contract.role}) será removido permanentemente da sua lista.\n\nPlantões já registrados mantêm o histórico no calendário e no relatório.',
          style: const TextStyle(color: _contractsMuted, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _contractsRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await deleteCallback(contract);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Trabalho "${contract.institution}" excluído.')),
    );
  }

  Future<void> _openForm(BuildContext context, {WorkContract? contract}) async {
    final targetEmployee = employee;
    if (targetEmployee == null) return;
    final result = await showModalBottomSheet<WorkContract>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _contractsPanel,
      builder: (_) => ContractFormSheet(
        employeeId: targetEmployee.id,
        defaultRole: targetEmployee.role,
        hospitals: hospitals,
        contract: contract,
      ),
    );
    if (result == null) return;
    await onSaveContract(result);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          contract == null
              ? 'Trabalho adicionado com sucesso.'
              : 'Trabalho atualizado.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final targetEmployee = employee;
    if (targetEmployee == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Nenhum vínculo de funcionário ativo encontrado para gerenciar contratos.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _contractsMuted, fontSize: 12),
          ),
        ),
      );
    }

    final employeeContracts = contracts
        .where((item) => item.employeeId == targetEmployee.id)
        .toList();
    final activeContracts = employeeContracts
        .where((item) => item.active)
        .toList();
    final battery = calculateEmployeeWeeklyBattery(
      employeeId: targetEmployee.id,
      records: records,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _contractsPanel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: battery.isOverloaded
                  ? _contractsRed.withValues(alpha: 0.5)
                  : _contractsBorder,
            ),
          ),
          child: Row(
            children: [
              HumanBatteryIcon(
                percent: battery.percent,
                color: battery.color,
                width: 44,
                height: 74,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'BATERIA CONSOLIDADA (TODOS OS TRABALHOS)',
                      style: TextStyle(
                        color: _contractsMuted,
                        fontSize: 9,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${formatCompactHours(battery.weeklyHours)} / ${battery.weeklyLimitHours.toInt()}h',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${activeContracts.length} contrato(s) ativo(s) • ${battery.label}',
                      style: TextStyle(
                        color: battery.color,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: const Color(0xFF15253A).withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _contractsBlue.withValues(alpha: 0.3)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 15, color: _contractsBlue),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Aqui ficam os seus vínculos/contratos fixos com cada hospital (cadastrados 1 vez). Os turnos do dia a dia são registrados na aba Plantão e somam juntos na Bateria Humana.',
                  style: TextStyle(color: Colors.white70, fontSize: 10),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'CONTRATOS E VÍNCULOS',
              style: TextStyle(
                color: _contractsMuted,
                fontSize: 10,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${employeeContracts.length} cadastrado(s)',
              style: const TextStyle(color: _contractsMuted, fontSize: 10),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (employeeContracts.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _contractsPanel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _contractsBorder),
            ),
            child: const Text(
              'Nenhum trabalho cadastrado ainda. Adicione seus hospitais ou contratos abaixo.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _contractsMuted, fontSize: 12),
            ),
          ),
        ...employeeContracts.map((contract) {
          final weeklyHours = calculateContractWeeklyHours(
            contractId: contract.id,
            records: records,
          );
          final exceeded = weeklyHours > contract.weeklyLimitHours;
          final progress = contract.weeklyLimitHours <= 0
              ? 0.0
              : (weeklyHours / contract.weeklyLimitHours).clamp(0.0, 1.0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _contractsPanel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: exceeded
                      ? _contractsRed.withValues(alpha: 0.5)
                      : _contractsBorder,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.local_hospital_outlined,
                          size: 18,
                          color: _contractsBlue,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              contract.institution,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              contract.role,
                              style: const TextStyle(
                                color: _contractsMuted,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              contract.isOfficialHospital
                                  ? 'Hospital cadastrado no app'
                                  : 'Local avulso',
                              style: TextStyle(
                                color: contract.isOfficialHospital
                                    ? _contractsBlue
                                    : _contractsMuted,
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (contract.active
                                      ? _contractsGreen
                                      : _contractsMuted)
                                  .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          contract.active ? 'ATIVO' : 'ARQUIVADO',
                          style: TextStyle(
                            color: contract.active
                                ? _contractsGreen
                                : _contractsMuted,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Ações do contrato',
                        onSelected: (action) async {
                          if (action == 'edit') {
                            await _openForm(context, contract: contract);
                          } else if (action == 'toggle') {
                            await onToggleContractActive(
                              contract,
                              !contract.active,
                            );
                          } else if (action == 'delete') {
                            await _confirmDelete(context, contract);
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('Editar trabalho'),
                          ),
                          PopupMenuItem(
                            value: 'toggle',
                            child: Text(
                              contract.active ? 'Arquivar' : 'Reativar',
                            ),
                          ),
                          if (onDeleteContract != null)
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                'Excluir trabalho',
                                style: TextStyle(color: _contractsRed),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Semana: ${formatCompactHours(weeklyHours)} / ${formatCompactHours(contract.weeklyLimitHours)}',
                        style: TextStyle(
                          color: exceeded ? _contractsRed : Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${formatCompactHours(contract.dailyHours)}/plantão',
                        style: const TextStyle(
                          color: _contractsMuted,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      backgroundColor: _contractsBorder,
                      color: exceeded ? _contractsRed : _contractsBlue,
                    ),
                  ),
                  if (contract.remuneration != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Remuneração de referência: R\$ ${contract.remuneration!.toStringAsFixed(2).replaceAll('.', ',')}',
                      style: const TextStyle(
                        color: _contractsMuted,
                        fontSize: 10,
                      ),
                    ),
                  ],
                  if (onDeleteContract != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _confirmDelete(context, contract),
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 15,
                          color: _contractsRed,
                        ),
                        label: const Text(
                          'Excluir',
                          style: TextStyle(
                            color: _contractsRed,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () => _openForm(context),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('ADICIONAR TRABALHO'),
          style: FilledButton.styleFrom(
            backgroundColor: _contractsBlue,
            foregroundColor: _contractsBg,
            minimumSize: const Size.fromHeight(48),
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }
}

class ContractFormSheet extends StatefulWidget {
  const ContractFormSheet({
    super.key,
    required this.employeeId,
    required this.defaultRole,
    this.hospitals = const [],
    this.contract,
  });

  final String employeeId;
  final String defaultRole;
  final List<HospitalAccount> hospitals;
  final WorkContract? contract;

  @override
  State<ContractFormSheet> createState() => _ContractFormSheetState();
}

class _ContractFormSheetState extends State<ContractFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _institution;
  late final TextEditingController _role;
  late final TextEditingController _dailyHours;
  late final TextEditingController _weeklyLimit;
  late final TextEditingController _remuneration;
  late String _selectedHospitalId;

  @override
  void initState() {
    super.initState();
    final existing = widget.contract;
    _selectedHospitalId = _resolveInitialHospitalId(existing);
    _institution = TextEditingController(
      text: _selectedHospitalId == _customHospitalOption
          ? (existing?.institution ?? '')
          : '',
    );
    _role = TextEditingController(text: existing?.role ?? widget.defaultRole);
    _dailyHours = TextEditingController(
      text: _formatInput(existing?.dailyHours ?? 12),
    );
    _weeklyLimit = TextEditingController(
      text: _formatInput(existing?.weeklyLimitHours ?? 36),
    );
    _remuneration = TextEditingController(
      text: existing?.remuneration == null
          ? ''
          : _formatInput(existing!.remuneration!),
    );
  }

  String _resolveInitialHospitalId(WorkContract? existing) {
    if (widget.hospitals.isEmpty) return _customHospitalOption;
    if (existing == null) return widget.hospitals.first.id;
    if (existing.hospitalId != null &&
        widget.hospitals.any((h) => h.id == existing.hospitalId)) {
      return existing.hospitalId!;
    }
    final normalized = existing.institution.trim().toLowerCase();
    for (final hospital in widget.hospitals) {
      if (hospital.name.trim().toLowerCase() == normalized) {
        return hospital.id;
      }
    }
    return _customHospitalOption;
  }

  HospitalAccount? get _selectedHospital {
    for (final hospital in widget.hospitals) {
      if (hospital.id == _selectedHospitalId) return hospital;
    }
    return null;
  }

  @override
  void dispose() {
    _institution.dispose();
    _role.dispose();
    _dailyHours.dispose();
    _weeklyLimit.dispose();
    _remuneration.dispose();
    super.dispose();
  }

  String _formatInput(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  double? _parseOptionalDouble(String raw) {
    final clean = raw.trim().replaceAll(',', '.');
    if (clean.isEmpty) return null;
    return double.tryParse(clean);
  }

  String? _validatePositive(String? raw) {
    final value = _parseOptionalDouble(raw ?? '');
    if (value == null || !value.isFinite || value <= 0) {
      return 'Informe um valor maior que zero.';
    }
    return null;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final existing = widget.contract;
    final selectedHospital = _selectedHospital;
    final institutionName = selectedHospital != null
        ? selectedHospital.name
        : _institution.text.trim();
    Navigator.pop(
      context,
      WorkContract(
        id:
            existing?.id ??
            'contract-${DateTime.now().microsecondsSinceEpoch}',
        employeeId: widget.employeeId,
        institution: institutionName,
        hospitalId: selectedHospital?.id,
        role: _role.text.trim(),
        dailyHours: _parseOptionalDouble(_dailyHours.text)!,
        weeklyLimitHours: _parseOptionalDouble(_weeklyLimit.text)!,
        remuneration: _parseOptionalDouble(_remuneration.text),
        active: existing?.active ?? true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final isCustom = _selectedHospitalId == _customHospitalOption;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
                    color: _contractsMuted.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                widget.contract == null
                    ? 'Adicionar trabalho'
                    : 'Editar trabalho',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Selecione um hospital liberado pelo ADM ou informe um local avulso. Os horários de cada plantão são lançados depois na aba Plantão.',
                style: TextStyle(color: _contractsMuted, fontSize: 11),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _selectedHospitalId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Hospital / Local *',
                  prefixIcon: Icon(Icons.local_hospital_outlined),
                ),
                items: [
                  ...widget.hospitals.map(
                    (hospital) => DropdownMenuItem(
                      value: hospital.id,
                      child: Text(
                        hospital.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const DropdownMenuItem(
                    value: _customHospitalOption,
                    child: Text('Outro local (avulso)'),
                  ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _selectedHospitalId = value);
                },
              ),
              if (widget.hospitals.isEmpty) ...[
                const SizedBox(height: 6),
                const Text(
                  'Nenhum hospital (RH) liberado pelo ADM ainda. Você pode cadastrar um local avulso abaixo.',
                  style: TextStyle(color: _contractsMuted, fontSize: 10),
                ),
              ],
              if (isCustom) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _institution,
                  decoration: const InputDecoration(
                    labelText: 'Nome do local avulso *',
                    prefixIcon: Icon(Icons.apartment_outlined),
                  ),
                  validator: (value) =>
                      (value == null || value.trim().length < 2)
                      ? 'Informe o nome do hospital ou local.'
                      : null,
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _role,
                decoration: const InputDecoration(
                  labelText: 'Cargo / Função neste local *',
                  hintText: 'Ex.: Médico, Enfermeiro, Segurança, Atendente...',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (value) => (value == null || value.trim().length < 2)
                    ? 'Informe o cargo ou função.'
                    : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _dailyHours,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Duração padrão (h) *',
                        prefixIcon: Icon(Icons.schedule),
                      ),
                      validator: _validatePositive,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _weeklyLimit,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Limite semanal (h) *',
                        prefixIcon: Icon(Icons.date_range),
                      ),
                      validator: _validatePositive,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _remuneration,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Remuneração (R\$) — opcional',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
                validator: (raw) {
                  if (raw == null || raw.trim().isEmpty) return null;
                  final value = _parseOptionalDouble(raw);
                  if (value == null || !value.isFinite || value < 0) {
                    return 'Informe um valor válido.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 18),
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
                      style: FilledButton.styleFrom(
                        backgroundColor: _contractsBlue,
                        foregroundColor: _contractsBg,
                      ),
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
}
