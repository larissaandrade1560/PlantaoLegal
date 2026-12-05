import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:plantaolegal/main.dart';
import 'package:plantaolegal/models/employee.dart';
import 'package:plantaolegal/models/jornada.dart';
import 'package:plantaolegal/models/plantao.dart';
import 'package:plantaolegal/models/user_profile.dart';
import 'package:plantaolegal/models/work_contract.dart';
import 'package:plantaolegal/screens/account_page.dart';
import 'package:plantaolegal/screens/contracts_page.dart';
import 'package:plantaolegal/screens/employee_management_page.dart';
import 'package:plantaolegal/services/battery_service.dart';
import 'package:plantaolegal/services/contract_repository.dart';
import 'package:plantaolegal/services/employee_repository.dart';
import 'package:plantaolegal/services/hospital_directory_repository.dart';
import 'package:plantaolegal/services/night_hours_calculator.dart';
import 'package:plantaolegal/services/notification_service.dart';
import 'package:plantaolegal/services/plantao_repository.dart';
import 'package:plantaolegal/services/report_export_service.dart';
import 'package:plantaolegal/services/schedule_validation_service.dart';
import 'package:plantaolegal/services/sync_queue_service.dart';
import 'package:plantaolegal/services/user_profile_repository.dart';
import 'package:plantaolegal/services/workload_calculator.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    Intl.defaultLocale = 'pt_BR';
  });

  test('activity is persisted and older shifts use the default activity', () {
    final shift = Plantao(
      id: '1',
      date: DateTime(2026, 11, 23),
      start: DateTime(2026, 11, 23, 7),
      end: DateTime(2026, 11, 23, 19),
      regularHours: 12,
      activity: 'Enfermeiro',
    );

    expect(Plantao.fromMap(shift.toMap()).activity, 'Enfermeiro');
    expect(
      Plantao.fromMap({
        'id': '2',
        'date': '2026-11-23T00:00:00.000',
        'start': '2026-11-23T07:00:00.000',
        'end': '2026-11-23T19:00:00.000',
        'regularHours': 12,
      }).activity,
      'Não informado',
    );
  });

  test('employee jornada defaults and settings survive persistence', () {
    final employee = Employee(
      id: '1',
      name: 'Ana Costa',
      email: 'ana@example.com',
      role: 'Técnico de enfermagem',
      department: 'Área assistencial',
      hireDate: DateTime(2026, 1, 1),
      active: true,
      jornada: const Jornada(
        scale: '12x36',
        dailyHours: 12,
        weeklyHours: 42,
        defaultBreakMinutes: 60,
      ),
    );
    final restored = Employee.fromMap(employee.toMap());
    final legacyMap = employee.toMap()..remove('jornada');

    expect(restored.jornada.scale, '12x36');
    expect(restored.jornada.weeklyHours, 42);
    expect(Employee.fromMap(legacyMap).jornada.weeklyHours, 44);
    expect(Jornada.fromMap(null).nightHourMinutes, 52.5);
    expect(employee.toFirestoreMap(), isNot(contains('salary')));
  });

  test('personal profile has immediate access unless disabled', () {
    final selfRegistered = UserProfile.fromMap('user-1', {
      'role': 'pessoal',
      'status': 'pending',
      'employeeId': null,
    });
    final disabled = UserProfile.fromMap('user-2', {
      'role': 'pessoal',
      'status': 'disabled',
      'employeeId': 'employee-2',
    });

    expect(selfRegistered.isReady, isTrue);
    expect(selfRegistered.isRh, isFalse);
    expect(selfRegistered.effectiveEmployeeId, 'user-1');
    expect(disabled.isReady, isFalse);
  });

  test('effective hours subtract recorded interval across midnight', () {
    final shift = Plantao(
      id: '1',
      date: DateTime(2026, 11, 23),
      start: DateTime(2026, 11, 23, 22),
      end: DateTime(2026, 11, 24, 7),
      regularHours: 8,
      employeeId: 'nurse-1',
      employeeName: 'Ana Costa',
      intervalStart: DateTime(2026, 11, 24, 2),
      intervalEnd: DateTime(2026, 11, 24, 3),
    );
    final restored = Plantao.fromMap(shift.toMap());

    expect(restored.durationHours, 9.0);
    expect(restored.effectiveHours, 8.0);
    expect(restored.employeeId, 'nurse-1');
  });

  test('night hours account for overnight shifts and their interval', () {
    final result = calculateNightHours(
      start: DateTime(2026, 11, 23, 22),
      end: DateTime(2026, 11, 24, 7),
      intervalStart: DateTime(2026, 11, 24, 1),
      intervalEnd: DateTime(2026, 11, 24, 2),
      jornada: const Jornada(),
    );

    expect(result.clock, const Duration(hours: 6));
    expect(
      result.reduced,
      Duration(seconds: (6 * 60 * 60 * 60 / 52.5).round()),
    );
  });

  test('monthly workload compares only the selected employee records', () {
    final employee = Employee(
      id: 'nurse-1',
      name: 'Ana Costa',
      email: 'ana@example.com',
      role: 'Técnico de enfermagem',
      department: 'Área assistencial',
      hireDate: DateTime(2026, 11, 1),
      active: true,
      jornada: const Jornada(weeklyHours: 44),
    );
    final shift = Plantao(
      id: '1',
      date: DateTime(2026, 11, 23),
      start: DateTime(2026, 11, 23, 7),
      end: DateTime(2026, 11, 23, 19),
      regularHours: 8,
      employeeId: employee.id,
      intervalStart: DateTime(2026, 11, 23, 12),
      intervalEnd: DateTime(2026, 11, 23, 13),
    );
    final unrelatedShift = Plantao(
      id: '2',
      date: DateTime(2026, 11, 24),
      start: DateTime(2026, 11, 24, 7),
      end: DateTime(2026, 11, 24, 19),
      regularHours: 8,
      employeeId: 'other-employee',
    );

    final workload = calculateEmployeeMonthlyWorkload(
      employee: employee,
      records: [shift, unrelatedShift],
      month: DateTime(2026, 11),
    );

    expect(workload.workedHours, 11.0);
    expect(workload.shiftCount, 1);
    expect(workload.expectedHours, closeTo(44 * 30 / 7, 0.001));
  });

  test('human battery snapshot follows NR-17 thresholds', () {
    final rested = calculateHumanBatterySnapshot(0);
    final moderate = calculateHumanBatterySnapshot(36);
    final overloaded = calculateHumanBatterySnapshot(66);

    expect(rested.percent, 100);
    expect(rested.label, 'DESCANSADO');
    expect(rested.isOverloaded, isFalse);

    expect(moderate.percent, 52);
    expect(moderate.label, 'MODERADO');
    expect(moderate.remainingHours, 24);

    expect(overloaded.isOverloaded, isTrue);
    expect(overloaded.label, 'RISCO DE FADIGA');
    expect(overloaded.exceededHours, 6);
  });

  testWidgets(
    'derives shift activity automatically from the selected employee role without activity grid',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final employee = Employee(
        id: 'nurse-auto',
        name: 'Clara Souza',
        email: 'clara@example.com',
        role: 'Enfermeiro',
        department: 'Equipe de enfermagem',
        hireDate: DateTime(2026, 1, 1),
        active: true,
        jornada: const Jornada(defaultBreakMinutes: 0),
      );
      Plantao? saved;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPlantaoPage(
              employees: [employee],
              onSave: (shift) async => saved = shift,
            ),
          ),
        ),
      );

      expect(find.text('TIPO DE ATIVIDADE'), findsNothing);
      await tester.ensureVisible(find.text('SALVAR PLANTÃO'));
      await tester.tap(find.text('SALVAR PLANTÃO'));
      await tester.pumpAndSettle();

      expect(saved?.activity, 'Enfermeiro');
    },
  );

  testWidgets('saves a shift linked to the selected employee', (tester) async {
    tester.view.physicalSize = const Size(1200, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final employee = Employee(
      id: 'nurse-1',
      name: 'Ana Costa',
      email: 'ana@example.com',
      role: 'Técnico de enfermagem',
      department: 'Área assistencial',
      hireDate: DateTime(2026, 1, 1),
      active: true,
    );
    Plantao? saved;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddPlantaoPage(
            employees: [employee],
            onSave: (shift) async {
              saved = shift;
            },
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Não houve intervalo neste plantão'));
    await tester.tap(find.text('Não houve intervalo neste plantão'));
    await tester.ensureVisible(find.text('SALVAR PLANTÃO'));
    await tester.tap(find.text('SALVAR PLANTÃO'));
    await tester.pumpAndSettle();

    expect(saved?.employeeId, employee.id);
    expect(saved?.employeeName, employee.name);
    expect(saved?.effectiveHours, 6.0);
  });

  testWidgets('shows the Plantão Legal login screen', (tester) async {
    await tester.pumpWidget(const PlantaoLegalApp(auth: null, firestore: null));

    expect(find.text('PLANTÃO LEGAL'), findsOneWidget);
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('ENTRAR'), findsOneWidget);
  });

  testWidgets('renders the Figma human battery status on employee summary', (
    tester,
  ) async {
    final today = DateTime.now();
    final shift = Plantao(
      id: '1',
      date: today,
      start: DateTime(today.year, today.month, today.day, 7),
      end: DateTime(today.year, today.month, today.day, 19),
      regularHours: 12,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SummaryPage(
            records: [shift],
            weeklyHours: 36,
            isWifi: true,
            onNewPlantao: () {},
            onOpenMonth: () {},
            onOpenReport: () {},
          ),
        ),
      ),
    );

    expect(find.text('52%'), findsOneWidget);
    expect(find.text('MODERADO'), findsOneWidget);
    expect(find.text('de 60h (limite NR-17 / OMS)'), findsOneWidget);
    expect(find.text('Restam 24:00 esta semana'), findsOneWidget);
  });

  testWidgets(
    'employee interface separates RH controls and opens top-right menu',
    (tester) async {
      final employee = Employee(
        id: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'Médico',
        department: 'Área assistencial',
        hireDate: DateTime(2025, 3, 1),
        active: true,
      );
      const profile = UserProfile(
        uid: 'uid-emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'pessoal',
        status: 'active',
        employeeId: 'emp-1',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: MainPage(
            auth: null,
            firestore: null,
            initialProfile: profile,
            initialEmployees: [employee],
            initialRecords: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Menu 3 linhas no canto superior direito (endDrawer).
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();

      expect(find.text('Conta'), findsOneWidget);
      expect(find.text('Meus Trabalhos'), findsOneWidget);
      expect(find.text('Desconectar'), findsOneWidget);
      expect(find.text('Equipe'), findsNothing);
      expect(find.text('Acessos'), findsNothing);

      // Abre a tela Conta a partir do menu.
      await tester.tap(find.text('Conta'));
      await tester.pumpAndSettle();
      expect(find.text('Minha Conta'), findsOneWidget);
      expect(find.text('Carlos Silva'), findsOneWidget);

      // Volta para a tela principal e testa separação nas abas Plantão e Mensal.
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Plantão'));
      await tester.pumpAndSettle();
      expect(find.text('Funcionário'), findsNothing);

      await tester.tap(find.text('Mensal'));
      await tester.pumpAndSettle();
      expect(find.text('Fechamento por funcionário'), findsNothing);
      expect(find.text('Toda a equipe'), findsNothing);

      await tester.tap(find.text('Relatório'));
      await tester.pumpAndSettle();
      expect(find.text('FECHAMENTO POR FUNCIONÁRIO'), findsNothing);
      expect(find.text('Dentro do limite NR-17'), findsOneWidget);
    },
  );

  testWidgets('RH interface shows team dashboard and RH menu options', (
    tester,
  ) async {
    final employee = Employee(
      id: 'emp-1',
      name: 'Carlos Silva',
      email: 'carlos@hospital.com',
      role: 'Médico',
      department: 'Área assistencial',
      hireDate: DateTime(2025, 3, 1),
      active: true,
    );
    const rhProfile = UserProfile(
      uid: 'uid-rh',
      name: 'Gestor RH',
      email: 'rh@hospital.com',
      role: 'rh',
      status: 'active',
      employeeId: null,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MainPage(
          auth: null,
          firestore: null,
          initialProfile: rhProfile,
          initialEmployees: [employee],
          initialRecords: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('PAINEL DA EQUIPE'), findsOneWidget);
    expect(find.text('ATIVOS'), findsOneWidget);
    expect(find.text('de 60h (limite NR-17 / OMS)'), findsNothing);

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();

    expect(find.text('Conta'), findsOneWidget);
    expect(find.text('Equipe'), findsWidgets);
    expect(find.text('Desconectar'), findsOneWidget);
    expect(find.text('Hospitais e Acessos'), findsNothing);
    expect(find.text('Acessos'), findsNothing);
    expect(find.text('Meus Trabalhos'), findsNothing);
  });

  testWidgets('selecting an area presents its matching roles without salary', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: EmployeeFormSheet())),
    );

    expect(find.textContaining('Salário'), findsNothing);
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Diagnóstico e apoio terapêutico').last);
    await tester.pumpAndSettle();

    expect(find.text('Técnico em radiologia'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    expect(
      find.text('Técnico em laboratório / análises clínicas'),
      findsOneWidget,
    );
  });

  testWidgets('editing an employee preserves hidden salary data', (
    tester,
  ) async {
    final employee = Employee(
      id: '1',
      name: 'Ana Costa',
      email: 'ana@example.com',
      role: 'Enfermeiro',
      department: 'Área assistencial',
      hireDate: DateTime(2023, 1, 1),
      active: true,
      salary: 5200.0,
    );
    Employee? saved;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await showModalBottomSheet<Employee>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => EmployeeFormSheet(employee: employee),
                );
              },
              child: const Text('Editar'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Salário'), findsNothing);
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(saved?.salary, 5200.0);
    expect(saved?.jornada.weeklyHours, 44);
  });

  testWidgets('rejects login when email and password are empty', (
    tester,
  ) async {
    await tester.pumpWidget(const PlantaoLegalApp(auth: null, firestore: null));

    await tester.tap(find.text('ENTRAR'));
    await tester.pumpAndSettle();

    expect(find.text('Informe seu e-mail.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsOneWidget);
    expect(find.byType(MainPage), findsNothing);
  });

  testWidgets('does not bypass authentication when Firebase is unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(const PlantaoLegalApp(auth: null, firestore: null));
    await tester.enterText(find.byType(TextFormField).at(0), 'rh@gmail.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'senha-incorreta');

    await tester.tap(find.text('ENTRAR'));
    await tester.pumpAndSettle();

    expect(find.byType(MainPage), findsNothing);
    expect(
      find.text('Autenticação indisponível: o Firebase não foi inicializado.'),
      findsOneWidget,
    );
  });

  testWidgets('opens the separate account registration screen', (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PlantaoLegalApp(auth: null, firestore: null));

    await tester.tap(find.text('Criar conta'));
    await tester.pumpAndSettle();

    expect(find.text('Crie sua conta'), findsOneWidget);
    expect(find.text('Nome'), findsOneWidget);
    expect(find.text('Hospital / Local'), findsOneWidget);
    expect(find.text('Cargo / Função'), findsOneWidget);
    expect(find.text('Escala'), findsOneWidget);
    expect(find.text('Área de atuação'), findsNothing);
    expect(find.text('Confirmar senha'), findsOneWidget);
    expect(find.text('CRIAR CONTA'), findsOneWidget);
  });

  testWidgets('filters employees by name on the management screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'plantao_legal_employees': jsonEncode([
        {
          'id': '1',
          'name': 'Mariana Costa',
          'email': 'mariana@hrmasters.com',
          'phone': '(31) 98765-4321',
          'role': 'Analista de Marketing',
          'department': 'Marketing',
          'hireDate': '2026-11-03T00:00:00.000',
          'status': 'Ativo',
          'salary': 5200,
        },
        {
          'id': '2',
          'name': 'Rafael Mendes',
          'email': 'rafael@hrmasters.com',
          'phone': '(31) 97654-3210',
          'role': 'Desenvolvedor Front-end Pleno',
          'department': 'Tecnologia',
          'hireDate': '2022-08-01T00:00:00.000',
          'status': 'Ativo',
          'salary': 8400,
        },
      ]),
    });
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: EmployeeManagementPage())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('2 funcionários encontrados'), findsOneWidget);

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Buscar por nome, e-mail ou cargo',
      ),
      'Mariana',
    );
    await tester.pumpAndSettle();

    expect(find.text('1 funcionário encontrado'), findsOneWidget);
  });

  test(
    'work contract and shift contract link persist and consolidate in battery',
    () {
      final contractA = WorkContract(
        id: 'hosp-a',
        employeeId: 'emp-1',
        institution: 'Hospital São Lucas',
        role: 'Médico',
        dailyHours: 12,
        weeklyLimitHours: 36,
        remuneration: 1800,
      );
      final contractB = WorkContract(
        id: 'upa-b',
        employeeId: 'emp-1',
        institution: 'UPA Central',
        role: 'Médico plantonista',
        dailyHours: 12,
        weeklyLimitHours: 36,
      );

      expect(
        WorkContract.fromMap(contractA.toMap()).institution,
        'Hospital São Lucas',
      );

      final weekStart = weekStartForDate(DateTime.now());
      final shifts = [
        for (var i = 0; i < 3; i++)
          Plantao(
            id: 'a-$i',
            date: weekStart.add(Duration(days: i)),
            start: weekStart.add(Duration(days: i, hours: 7)),
            end: weekStart.add(Duration(days: i, hours: 19)),
            regularHours: 12,
            employeeId: 'emp-1',
            contractId: contractA.id,
            contractName: contractA.institution,
          ),
        for (var i = 0; i < 3; i++)
          Plantao(
            id: 'b-$i',
            date: weekStart.add(Duration(days: i + 3)),
            start: weekStart.add(Duration(days: i + 3, hours: 7)),
            end: weekStart.add(Duration(days: i + 3, hours: 19)),
            regularHours: 12,
            employeeId: 'emp-1',
            contractId: contractB.id,
            contractName: contractB.institution,
          ),
      ];

      expect(Plantao.fromMap(shifts.first.toMap()).contractId, 'hosp-a');
      expect(
        Plantao.fromMap(shifts.first.toMap()).contractName,
        'Hospital São Lucas',
      );

      // 36h Hospital A + 36h UPA B = 72h (> 60h -> risco de fadiga em vermelho).
      final battery = calculateEmployeeWeeklyBattery(
        employeeId: 'emp-1',
        records: shifts,
      );
      expect(battery.weeklyHours, 72);
      expect(battery.contractCount, 2);
      expect(battery.isOverloaded, isTrue);
      expect(battery.label, 'RISCO DE FADIGA');
      expect(battery.color, batteryRedColor);
    },
  );

  testWidgets('RH team page renders employee battery icon badge per employee', (
    tester,
  ) async {
    final weekStart = weekStartForDate(DateTime.now());
    SharedPreferences.setMockInitialValues({
      'plantao_legal_employees': jsonEncode([
        {
          'id': 'emp-1',
          'name': 'Mariana Costa',
          'email': 'mariana@hospital.com',
          'phone': '(31) 98765-4321',
          'role': 'Médico plantonista',
          'department': 'Área assistencial',
          'hireDate': '2026-01-03T00:00:00.000',
          'status': 'Ativo',
        },
      ]),
    });
    final shifts = [
      for (var i = 0; i < 3; i++)
        Plantao(
          id: 's-$i',
          date: weekStart.add(Duration(days: i)),
          start: weekStart.add(Duration(days: i, hours: 7)),
          end: weekStart.add(Duration(days: i, hours: 19)),
          regularHours: 12,
          employeeId: 'emp-1',
          contractId: 'hosp-a',
          contractName: 'Hospital A',
        ),
    ];

    tester.view.physicalSize = const Size(1200, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: EmployeeManagementPage(records: shifts)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(EmployeeBatteryBadge), findsOneWidget);
    expect(find.text('52%'), findsOneWidget);
    expect(find.text('36:00'), findsOneWidget);
    expect(find.text('MODERADO'), findsOneWidget);
  });

  testWidgets('contracts page shows multiple jobs and consolidated battery', (
    tester,
  ) async {
    final employee = Employee(
      id: 'emp-1',
      name: 'Carlos Silva',
      email: 'carlos@hospital.com',
      role: 'Médico',
      department: 'Área assistencial',
      hireDate: DateTime(2025, 1, 1),
      active: true,
    );
    final contracts = [
      const WorkContract(
        id: 'c1',
        employeeId: 'emp-1',
        institution: 'Hospital São Lucas',
        role: 'Médico',
        dailyHours: 12,
        weeklyLimitHours: 36,
      ),
      const WorkContract(
        id: 'c2',
        employeeId: 'emp-1',
        institution: 'UPA Central',
        role: 'Plantonista',
        dailyHours: 12,
        weeklyLimitHours: 24,
      ),
    ];
    final weekStart = weekStartForDate(DateTime.now());
    final shifts = [
      Plantao(
        id: 'p1',
        date: weekStart,
        start: weekStart.add(const Duration(hours: 7)),
        end: weekStart.add(const Duration(hours: 19)),
        regularHours: 12,
        employeeId: 'emp-1',
        contractId: 'c1',
        contractName: 'Hospital São Lucas',
      ),
      Plantao(
        id: 'p2',
        date: weekStart.add(const Duration(days: 1)),
        start: weekStart.add(const Duration(days: 1, hours: 7)),
        end: weekStart.add(const Duration(days: 1, hours: 19)),
        regularHours: 12,
        employeeId: 'emp-1',
        contractId: 'c2',
        contractName: 'UPA Central',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContractsPage(
            employee: employee,
            contracts: contracts,
            records: shifts,
            onSaveContract: (_) async {},
            onToggleContractActive: (_, _) async {},
          ),
        ),
      ),
    );

    expect(find.text('Hospital São Lucas'), findsOneWidget);
    expect(find.text('UPA Central'), findsOneWidget);
    expect(find.text('24:00 / 60h'), findsOneWidget);
    expect(find.text('ADICIONAR TRABALHO'), findsOneWidget);
  });

  testWidgets('saving a shift links it to the selected contract', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final employee = Employee(
      id: 'emp-1',
      name: 'Carlos Silva',
      email: 'carlos@hospital.com',
      role: 'Médico',
      department: 'Área assistencial',
      hireDate: DateTime(2025, 1, 1),
      active: true,
    );
    const contract = WorkContract(
      id: 'c1',
      employeeId: 'emp-1',
      institution: 'Hospital São Lucas',
      role: 'Médico',
      dailyHours: 12,
      weeklyLimitHours: 36,
    );
    Plantao? saved;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddPlantaoPage(
            isRh: false,
            lockedEmployeeId: employee.id,
            employees: [employee],
            contracts: const [contract],
            onSave: (shift) async {
              saved = shift;
            },
          ),
        ),
      ),
    );

    expect(find.text('Contrato deste plantão'), findsOneWidget);
    await tester.ensureVisible(find.text('Não houve intervalo neste plantão'));
    await tester.tap(find.text('Não houve intervalo neste plantão'));
    await tester.ensureVisible(find.text('SALVAR PLANTÃO'));
    await tester.tap(find.text('SALVAR PLANTÃO'));
    await tester.pumpAndSettle();

    expect(saved?.contractId, 'c1');
    expect(saved?.contractName, 'Hospital São Lucas');
  });

  test(
    'detectShiftConflicts catches same-day, overnight and multi-contract overlaps',
    () {
      final existing = Plantao(
        id: 'p1',
        date: DateTime(2026, 11, 28),
        start: DateTime(2026, 11, 28, 19),
        end: DateTime(2026, 11, 29, 7),
        regularHours: 12,
        employeeId: 'emp-1',
        contractId: 'c1',
        contractName: 'Hospital São Lucas',
      );
      final overlapping = Plantao(
        id: 'p2',
        date: DateTime(2026, 11, 29),
        start: DateTime(2026, 11, 29, 6),
        end: DateTime(2026, 11, 29, 14),
        regularHours: 8,
        employeeId: 'emp-1',
        contractId: 'c2',
        contractName: 'UPA Central',
      );
      final touchingWithoutOverlap = Plantao(
        id: 'p3',
        date: DateTime(2026, 11, 29),
        start: DateTime(2026, 11, 29, 7),
        end: DateTime(2026, 11, 29, 19),
        regularHours: 12,
        employeeId: 'emp-1',
        contractId: 'c2',
        contractName: 'UPA Central',
      );

      final conflicts = detectShiftConflicts(
        candidate: overlapping,
        existingRecords: [existing],
      );
      expect(conflicts, hasLength(1));
      expect(conflicts.first.overlapDuration, const Duration(hours: 1));
      expect(conflicts.first.message, contains('Hospital São Lucas'));

      expect(
        detectShiftConflicts(
          candidate: touchingWithoutOverlap,
          existingRecords: [existing],
        ),
        isEmpty,
      );
    },
  );

  test('evaluateScheduleRisks detects illegal and unsafe work patterns', () {
    final baseMonday = DateTime(2026, 11, 23);
    final contract = const WorkContract(
      id: 'c1',
      employeeId: 'emp-1',
      institution: 'Hospital A',
      role: 'Médico',
      dailyHours: 12,
      weeklyLimitHours: 36,
    );
    // 7 dias consecutivos + sem intervalo (> 6h) + descanso < 11h + > 60h semanais + > 12h contínuas.
    final shifts = [
      for (var day = 0; day < 7; day++)
        Plantao(
          id: 'd-$day',
          date: baseMonday.add(Duration(days: day)),
          start: baseMonday.add(Duration(days: day, hours: 7)),
          end: baseMonday.add(Duration(days: day, hours: 21)), // 14h contínuas sem pausa
          regularHours: 12,
          employeeId: 'emp-1',
          contractId: 'c1',
          contractName: 'Hospital A',
        ),
    ];

    final risks = evaluateScheduleRisks(
      employeeId: 'emp-1',
      records: shifts,
      contracts: [contract],
      referenceDate: baseMonday,
    );
    final codes = risks.map((r) => r.code).toSet();

    expect(codes, contains('weekly_over_60h'));
    expect(codes, contains('intershift_rest_under_11h'));
    expect(codes, contains('missing_break_over_6h'));
    expect(codes, contains('continuous_over_12h'));
    expect(codes, contains('consecutive_days_over_6'));
    expect(codes, contains('contract_limit_exceeded_c1'));
  });

  testWidgets(
    'AddPlantaoPage blocks overlapping shift and explains why in dialog',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final employee = Employee(
        id: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'Médico',
        department: 'Área assistencial',
        hireDate: DateTime(2025, 1, 1),
        active: true,
      );
      final today = DateTime.now();
      // Plantão já salvo hoje 12:00 -> 18:00 (mesmo horário padrão do formulário).
      final existing = Plantao(
        id: 'existing-1',
        date: today,
        start: DateTime(today.year, today.month, today.day, 12),
        end: DateTime(today.year, today.month, today.day, 18),
        regularHours: 6,
        employeeId: 'emp-1',
        contractId: 'c1',
        contractName: 'Hospital São Lucas',
      );
      var saveCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPlantaoPage(
              isRh: false,
              lockedEmployeeId: 'emp-1',
              employees: [employee],
              existingRecords: [existing],
              onSave: (_) async {
                saveCalled = true;
              },
            ),
          ),
        ),
      );

      expect(find.text('CONFLITO DE ESCALA — BLOQUEADO'), findsOneWidget);

      await tester.ensureVisible(find.text('Não houve intervalo neste plantão'));
      await tester.tap(find.text('Não houve intervalo neste plantão'));
      await tester.ensureVisible(find.text('SALVAR PLANTÃO'));
      await tester.tap(find.text('SALVAR PLANTÃO'));
      await tester.pumpAndSettle();

      expect(saveCalled, isFalse);
      expect(find.text('Conflito de escala'), findsOneWidget);
      expect(find.textContaining('Hospital São Lucas'), findsWidgets);
    },
  );

  testWidgets(
    'AccountPage shows ATIVO for autonomous employee and active contracts count',
    (tester) async {
      final employee = Employee(
        id: 'uid-emp-9',
        name: 'Julia Lima',
        email: 'julia@hospital.com',
        role: 'Enfermeiro',
        department: 'Área assistencial',
        hireDate: DateTime(2026, 11, 20),
        active: true,
      );
      const profile = UserProfile(
        uid: 'uid-emp-9',
        name: 'Julia Lima',
        email: 'julia@hospital.com',
        role: 'pessoal',
        status: 'pending',
        employeeId: null,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountPage(
              profile: profile,
              linkedEmployee: employee,
              activeContractsCount: 2,
              onSignOut: () {},
            ),
          ),
        ),
      );

      expect(find.text('ATIVO'), findsOneWidget);
      expect(find.text('PENDENTE'), findsNothing);
      expect(find.text('2 vínculos'), findsOneWidget);
    },
  );

  testWidgets(
    'SummaryPage switches between consolidated and per-contract view keeping consolidated battery',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final weekStart = weekStartForDate(DateTime.now());
      final contracts = const [
        WorkContract(
          id: 'c1',
          employeeId: 'emp-1',
          institution: 'Hospital Norte',
          role: 'Médico',
          dailyHours: 12,
          weeklyLimitHours: 36,
        ),
        WorkContract(
          id: 'c2',
          employeeId: 'emp-1',
          institution: 'Clínica Sul',
          role: 'Plantonista',
          dailyHours: 12,
          weeklyLimitHours: 24,
        ),
      ];
      final shifts = [
        Plantao(
          id: 's1',
          date: weekStart,
          start: weekStart.add(const Duration(hours: 7)),
          end: weekStart.add(const Duration(hours: 19)),
          regularHours: 12,
          employeeId: 'emp-1',
          contractId: 'c1',
          contractName: 'Hospital Norte',
        ),
        Plantao(
          id: 's2',
          date: weekStart.add(const Duration(days: 1)),
          start: weekStart.add(const Duration(days: 1, hours: 7)),
          end: weekStart.add(const Duration(days: 1, hours: 19)),
          regularHours: 12,
          employeeId: 'emp-1',
          contractId: 'c2',
          contractName: 'Clínica Sul',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SummaryPage(
              employeeId: 'emp-1',
              records: shifts,
              contracts: contracts,
              weeklyHours: 24,
              isWifi: true,
              onNewPlantao: () {},
              onOpenMonth: () {},
              onOpenReport: () {},
            ),
          ),
        ),
      );

      expect(find.text('VISÃO POR VÍNCULO'), findsOneWidget);
      expect(find.text('Consolidado'), findsOneWidget);
      expect(find.text('CONSOLIDADO (2 TRABALHOS)'), findsOneWidget);

      await tester.tap(find.text('Clínica Sul').first);
      await tester.pumpAndSettle();

      // Bateria permanece consolidada, mas seção inferior mostra apenas o vínculo selecionado.
      expect(find.text('CONSOLIDADO (2 TRABALHOS)'), findsOneWidget);
      expect(find.text('SEM. VÍNCULO'), findsOneWidget);
      expect(find.text('PLANTÕES • CLÍNICA SUL'), findsOneWidget);
    },
  );

  testWidgets(
    'MonthlyPage lets employee remove a shift after confirmation dialog',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final today = DateTime.now();
      final shift = Plantao(
        id: 'shift-del-1',
        date: today,
        start: DateTime(today.year, today.month, today.day, 8),
        end: DateTime(today.year, today.month, today.day, 14),
        regularHours: 6,
        employeeId: 'emp-1',
        contractId: 'c1',
        contractName: 'Hospital Norte',
      );
      Plantao? deleted;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MonthlyPage(
              records: [shift],
              employees: const [],
              isRh: false,
              onDelete: (item) async {
                deleted = item;
              },
            ),
          ),
        ),
      );

      await tester.ensureVisible(find.byTooltip('Remover plantão'));
      await tester.tap(find.byTooltip('Remover plantão'));
      await tester.pumpAndSettle();

      expect(find.text('Remover plantão?'), findsOneWidget);
      await tester.tap(find.text('Remover'));
      await tester.pumpAndSettle();

      expect(deleted?.id, 'shift-del-1');
    },
  );

  testWidgets(
    'AddPlantaoPage displays 24h times and triggers onSavedSuccess after save',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final employee = Employee(
        id: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'Médico',
        department: 'Área assistencial',
        hireDate: DateTime(2025, 1, 1),
        active: true,
      );
      var redirected = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPlantaoPage(
              isRh: false,
              lockedEmployeeId: 'emp-1',
              employees: [employee],
              onSave: (_) async {},
              onSavedSuccess: () => redirected = true,
            ),
          ),
        ),
      );

      expect(find.text('12:00'), findsOneWidget);
      expect(find.text('18:00'), findsOneWidget);
      expect(find.textContaining('PM'), findsNothing);

      await tester.ensureVisible(find.text('Não houve intervalo neste plantão'));
      await tester.tap(find.text('Não houve intervalo neste plantão'));
      await tester.ensureVisible(find.text('SALVAR PLANTÃO'));
      await tester.tap(find.text('SALVAR PLANTÃO'));
      await tester.pumpAndSettle();

      expect(redirected, isTrue);
    },
  );

  testWidgets(
    'MainPage lets employee remove their own shift from Monthly tab',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final today = DateTime.now();
      final employee = Employee(
        id: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'Médico',
        department: 'Hospital Central',
        hireDate: DateTime(2025, 1, 1),
        active: true,
      );
      const profile = UserProfile(
        uid: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'pessoal',
        status: 'pending',
        employeeId: null,
      );
      final shift = Plantao(
        id: 'own-shift-1',
        date: today,
        start: DateTime(today.year, today.month, today.day, 8),
        end: DateTime(today.year, today.month, today.day, 14),
        regularHours: 6,
        employeeId: 'emp-1',
        employeeName: 'Carlos Silva',
        contractId: 'c1',
        contractName: 'Hospital Central',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: MainPage(
            auth: null,
            firestore: null,
            initialProfile: profile,
            initialEmployees: [employee],
            initialRecords: [shift],
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mensal'));
      await tester.pumpAndSettle();
      expect(find.text('08:00 → 14:00'), findsOneWidget);

      await tester.ensureVisible(find.byTooltip('Remover plantão'));
      await tester.tap(find.byTooltip('Remover plantão'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remover'));
      await tester.pumpAndSettle();

      expect(find.text('08:00 → 14:00'), findsNothing);
      expect(find.text('Plantão removido'), findsOneWidget);
    },
  );

  testWidgets(
    'ContractsPage and ContractRepository permanently delete a contract after confirmation',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final employee = Employee(
        id: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'Médico',
        department: 'Hospital A',
        hireDate: DateTime(2025, 1, 1),
        active: true,
      );
      const contract = WorkContract(
        id: 'c-del-1',
        employeeId: 'emp-1',
        institution: 'Hospital Temporário',
        role: 'Porteiro',
        dailyHours: 12,
        weeklyLimitHours: 24,
      );
      const repo = ContractRepository();
      await repo.upsert(contract);

      WorkContract? deleted;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ContractsPage(
              employee: employee,
              contracts: const [contract],
              records: const [],
              onSaveContract: (_) async {},
              onToggleContractActive: (_, _) async {},
              onDeleteContract: (item) async {
                deleted = item;
                await repo.delete(item.id);
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect(find.text('Excluir trabalho?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
      await tester.pumpAndSettle();

      expect(deleted?.id, 'c-del-1');
      expect(await repo.loadAll(employeeId: 'emp-1'), isEmpty);
    },
  );

  test('report export builds valid PDF bytes and Brazilian-Excel CSV', () async {
    final month = DateTime(2026, 11, 1);
    final contracts = const [
      WorkContract(
        id: 'c1',
        employeeId: 'emp-1',
        institution: 'Hospital São Lucas',
        role: 'Segurança',
        dailyHours: 12,
        weeklyLimitHours: 36,
      ),
      WorkContract(
        id: 'c2',
        employeeId: 'emp-1',
        institution: 'Clínica Central',
        role: 'Atendente',
        dailyHours: 6,
        weeklyLimitHours: 24,
      ),
    ];
    final shifts = [
      Plantao(
        id: 'p1',
        date: DateTime(2026, 11, 28),
        start: DateTime(2026, 11, 28, 5),
        end: DateTime(2026, 11, 28, 15),
        regularHours: 10,
        activity: 'Segurança',
        employeeId: 'emp-1',
        contractId: 'c1',
        contractName: 'Hospital São Lucas',
        intervalStart: DateTime(2026, 11, 28, 8),
        intervalEnd: DateTime(2026, 11, 28, 9),
      ),
      Plantao(
        id: 'p2',
        date: DateTime(2026, 11, 30),
        start: DateTime(2026, 11, 30, 12),
        end: DateTime(2026, 11, 30, 18),
        regularHours: 6,
        activity: 'Atendente',
        employeeId: 'emp-1',
        contractId: 'c2',
        contractName: 'Clínica Central',
      ),
    ];

    final pdfBytes = await buildMonthlyReportPdf(
      month: month,
      allRecords: shifts,
      employees: const [],
      contracts: contracts,
      isRh: false,
    );
    expect(pdfBytes.length, greaterThan(1000));
    expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');

    final csv = buildMonthlyReportCsv(
      month: month,
      allRecords: shifts,
      employees: const [],
      contracts: contracts,
      isRh: false,
    );
    expect(csv.startsWith('\uFEFF'), isTrue);
    expect(csv, contains('Hospital São Lucas'));
    expect(csv, contains('Clínica Central'));
    expect(csv, contains('28/11/2026;Hospital São Lucas;Segurança;05:00;15:00;08:00 - 09:00;9,00'));
    expect(csv, contains('30/11/2026;Clínica Central;Atendente;12:00;18:00;Sem pausa;6,00'));
  });

  test('ADM default email resolves as ADM and promotes account to RH hospital', () async {
    SharedPreferences.setMockInitialValues({});
    final admProfile = UserProfile.fromMap('uid-adm', {
      'nome': 'Admin Geral',
      'email': 'ADM@gmail.com',
      'role': 'pessoal',
      'status': 'pending',
      'employeeId': null,
    });
    expect(admProfile.isAdmin, isTrue);
    expect(admProfile.isRh, isFalse);
    expect(admProfile.isReady, isTrue);

    const profileRepo = UserProfileRepository(null);
    await profileRepo.upsertLocalProfile(
      const UserProfile(
        uid: 'uid-hosp-1',
        name: 'Conta Hospital 1',
        email: 'hosp1@gmail.com',
        role: 'pessoal',
        status: 'pending',
        employeeId: null,
      ),
    );
    await profileRepo.updateAccess(
      uid: 'uid-hosp-1',
      role: 'rh',
      status: 'active',
      employeeId: null,
      name: 'Hospital São Lucas',
      email: 'hosp1@gmail.com',
    );

    final hospitals = await const HospitalDirectoryRepository().loadAll();
    expect(hospitals, hasLength(1));
    expect(hospitals.first.id, 'uid-hosp-1');
    expect(hospitals.first.name, 'Hospital São Lucas');
  });

  testWidgets(
    'ADM interface opens Hospitais e Acessos and separates RH/employee menus',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      const admProfile = UserProfile(
        uid: 'uid-adm',
        name: 'Administrador',
        email: 'adm@gmail.com',
        role: 'adm',
        status: 'active',
        employeeId: null,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: MainPage(
            auth: null,
            firestore: null,
            initialProfile: admProfile,
            initialEmployees: [],
            initialRecords: [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PAINEL ADMINISTRADOR (ADM)'), findsOneWidget);
      expect(find.text('GERENCIAR HOSPITAIS E ACESSOS'), findsOneWidget);

      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();

      expect(find.text('Conta'), findsOneWidget);
      expect(find.text('Hospitais e Acessos'), findsOneWidget);
      expect(find.text('Equipe Geral'), findsOneWidget);
      expect(find.text('Desconectar'), findsOneWidget);
      expect(find.text('Meus Trabalhos'), findsNothing);
    },
  );

  testWidgets(
    'RH hospital isolation hides other hospital details while preserving consolidated battery',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final weekStart = weekStartForDate(DateTime.now());
      final empBoth = Employee(
        id: 'emp-1',
        name: 'Carlos Multi',
        email: 'carlos@hosp.com',
        role: 'Segurança',
        department: 'Hospital São Lucas',
        hireDate: DateTime(2026, 1, 1),
        active: true,
      );
      final empOtherOnly = Employee(
        id: 'emp-2',
        name: 'Maria Externa',
        email: 'maria@hosp.com',
        role: 'Enfermeiro',
        department: 'Hospital Santa Clara',
        hireDate: DateTime(2026, 1, 1),
        active: true,
      );
      final contracts = const [
        WorkContract(
          id: 'c-hosp1',
          employeeId: 'emp-1',
          institution: 'Hospital São Lucas',
          hospitalId: 'rh-hosp-1',
          role: 'Segurança',
          dailyHours: 12,
          weeklyLimitHours: 36,
        ),
        WorkContract(
          id: 'c-hosp2',
          employeeId: 'emp-1',
          institution: 'Hospital Santa Clara',
          hospitalId: 'rh-hosp-2',
          role: 'Atendente',
          dailyHours: 12,
          weeklyLimitHours: 24,
        ),
        WorkContract(
          id: 'c-other',
          employeeId: 'emp-2',
          institution: 'Hospital Santa Clara',
          hospitalId: 'rh-hosp-2',
          role: 'Enfermeiro',
          dailyHours: 12,
          weeklyLimitHours: 36,
        ),
      ];
      final shifts = [
        Plantao(
          id: 's-hosp1',
          date: weekStart,
          start: weekStart.add(const Duration(hours: 7)),
          end: weekStart.add(const Duration(hours: 16)), // 9h no Hospital 1
          regularHours: 9,
          employeeId: 'emp-1',
          employeeName: 'Carlos Multi',
          contractId: 'c-hosp1',
          contractName: 'Hospital São Lucas',
        ),
        Plantao(
          id: 's-hosp2',
          date: weekStart.add(const Duration(days: 1)),
          start: weekStart.add(const Duration(days: 1, hours: 7)),
          end: weekStart.add(const Duration(days: 1, hours: 19)), // 12h no Hospital 2
          regularHours: 12,
          employeeId: 'emp-1',
          employeeName: 'Carlos Multi',
          contractId: 'c-hosp2',
          contractName: 'Hospital Santa Clara',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmployeeManagementPage(
              initialEmployees: [empBoth, empOtherOnly],
              hospitalId: 'rh-hosp-1',
              hospitalName: 'Hospital São Lucas',
              records: shifts,
              contracts: contracts,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Vê Carlos (tem vínculo aqui), NÃO vê Maria (só do outro hospital) nem nome do outro hospital.
      expect(find.text('Carlos Multi'), findsOneWidget);
      expect(find.text('Maria Externa'), findsNothing);
      expect(find.textContaining('Hospital Santa Clara'), findsNothing);

      // Bateria consolidada real: 9h + 12h = 21:00 (72%) + indicação discreta de horas externas privadas.
      expect(find.text('21:00'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(
        find.textContaining('9:00 neste hospital • +12:00 externas (privado)'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ContractFormSheet lets employee pick ADM hospital or Outro local avulso',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      WorkContract? result;
      const hospitals = [
        HospitalAccount(
          id: 'rh-hosp-1',
          name: 'Hospital São Lucas',
          email: 'lucas@hosp.com',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showModalBottomSheet<WorkContract>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const ContractFormSheet(
                      employeeId: 'emp-1',
                      defaultRole: 'Segurança',
                      hospitals: hospitals,
                    ),
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      expect(find.text('Hospital São Lucas'), findsOneWidget);
      await tester.ensureVisible(find.text('Salvar'));
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      expect(result?.institution, 'Hospital São Lucas');
      expect(result?.hospitalId, 'rh-hosp-1');
      expect(result?.isOfficialHospital, isTrue);
    },
  );

  testWidgets('LoginPage opens Esqueci minha senha dialog and validates email', (
    tester,
  ) async {
    await tester.pumpWidget(const PlantaoLegalApp(auth: null, firestore: null));

    expect(find.text('Esqueci minha senha'), findsOneWidget);
    await tester.tap(find.text('Esqueci minha senha'));
    await tester.pumpAndSettle();

    expect(find.text('Redefinir senha'), findsOneWidget);
    await tester.tap(find.text('Enviar link'));
    await tester.pumpAndSettle();
    expect(find.text('Informe seu e-mail.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'E-mail cadastrado'),
      'primavera@gmail.com',
    );
    await tester.tap(find.text('Enviar link'));
    await tester.pumpAndSettle();
    expect(
      find.text('Recuperação indisponível: o Firebase não foi inicializado.'),
      findsOneWidget,
    );
  });

  testWidgets('ContractsPage hides Lançar plantão button to avoid confusion', (
    tester,
  ) async {
    final employee = Employee(
      id: 'emp-1',
      name: 'Carlos Silva',
      email: 'carlos@hospital.com',
      role: 'Médico',
      department: 'Hospital São Lucas',
      hireDate: DateTime(2025, 1, 1),
      active: true,
    );
    const contract = WorkContract(
      id: 'c1',
      employeeId: 'emp-1',
      institution: 'Hospital São Lucas',
      role: 'Médico',
      dailyHours: 12,
      weeklyLimitHours: 36,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContractsPage(
            employee: employee,
            contracts: const [contract],
            records: const [],
            onSaveContract: (_) async {},
            onToggleContractActive: (_, _) async {},
            onDeleteContract: (_) async {},
          ),
        ),
      ),
    );

    expect(find.text('Hospital São Lucas'), findsOneWidget);
    expect(find.text('Lançar plantão'), findsNothing);
    expect(find.text('Excluir'), findsOneWidget);
  });

  test(
    'UserProfileRepository.removeProfileFromApp hides account and removes hospital',
    () async {
      SharedPreferences.setMockInitialValues({});
      const repo = UserProfileRepository(null);
      await repo.updateAccess(
        uid: 'uid-primavera',
        role: 'rh',
        status: 'active',
        employeeId: null,
        name: 'Hospital Primavera',
        email: 'primavera@gmail.com',
      );
      expect(await const HospitalDirectoryRepository().loadAll(), hasLength(1));

      await repo.removeProfileFromApp('uid-primavera');

      expect(await const HospitalDirectoryRepository().loadAll(), isEmpty);
      expect(await repo.loadAll(), isEmpty);
    },
  );

  testWidgets(
    'AddPlantaoPage recurring weekly mode saves shifts for selected weekdays across 1 month',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final employee = Employee(
        id: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'Médico',
        department: 'Hospital São Lucas',
        hireDate: DateTime(2025, 1, 1),
        active: true,
      );
      const contract = WorkContract(
        id: 'c1',
        employeeId: 'emp-1',
        institution: 'Hospital São Lucas',
        role: 'Médico',
        dailyHours: 6,
        weeklyLimitHours: 36,
      );
      final savedShifts = <Plantao>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPlantaoPage(
              isRh: false,
              lockedEmployeeId: 'emp-1',
              employees: [employee],
              contracts: const [contract],
              onSave: (shift) async => savedShifts.add(shift),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Repetir na semana'));
      await tester.pumpAndSettle();

      // Desmarca o dia inicial padrão e marca apenas Terça e Quinta (2x/sem * 4 sem = 8 plantões).
      final todayLabel = const [
        'Seg',
        'Ter',
        'Qua',
        'Qui',
        'Sex',
        'Sáb',
        'Dom',
      ][DateTime.now().weekday - 1];
      await tester.tap(find.text(todayLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ter'));
      await tester.tap(find.text('Qui'));
      await tester.pumpAndSettle();

      expect(find.textContaining('8 plantões selecionados'), findsOneWidget);
      expect(find.text('SALVAR 8 PLANTÕES'), findsOneWidget);

      await tester.ensureVisible(find.text('Não houve intervalo neste plantão'));
      await tester.tap(find.text('Não houve intervalo neste plantão'));
      await tester.ensureVisible(find.text('SALVAR 8 PLANTÕES'));
      await tester.tap(find.text('SALVAR 8 PLANTÕES'));
      await tester.pumpAndSettle();

      expect(savedShifts, hasLength(8));
      expect(
        savedShifts.every(
          (s) =>
              s.date.weekday == DateTime.tuesday ||
              s.date.weekday == DateTime.thursday,
        ),
        isTrue,
      );
      expect(
        savedShifts.every((s) => s.contractId == 'c1'),
        isTrue,
      );
    },
  );

  testWidgets(
    'AddPlantaoPage recurring weekly mode blocks batch if any generated date conflicts',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final employee = Employee(
        id: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'Médico',
        department: 'Hospital São Lucas',
        hireDate: DateTime(2025, 1, 1),
        active: true,
      );
      final nextWeekSameDay = DateTime.now().add(const Duration(days: 7));
      final existing = Plantao(
        id: 'conflict-next-week',
        date: nextWeekSameDay,
        start: DateTime(
          nextWeekSameDay.year,
          nextWeekSameDay.month,
          nextWeekSameDay.day,
          12,
        ),
        end: DateTime(
          nextWeekSameDay.year,
          nextWeekSameDay.month,
          nextWeekSameDay.day,
          18,
        ),
        regularHours: 6,
        employeeId: 'emp-1',
        contractId: 'c2',
        contractName: 'Hospital Santa Clara',
      );
      var saveCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPlantaoPage(
              isRh: false,
              lockedEmployeeId: 'emp-1',
              employees: [employee],
              existingRecords: [existing],
              onSave: (_) async => saveCount++,
            ),
          ),
        ),
      );

      // No modo Dia único hoje não há conflito; ao ligar Repetir na semana (4 sem), bate com a próxima semana!
      expect(find.text('CONFLITO DE ESCALA — BLOQUEADO'), findsNothing);
      await tester.tap(find.text('Repetir na semana'));
      await tester.pumpAndSettle();

      expect(find.text('CONFLITO DE ESCALA — BLOQUEADO'), findsOneWidget);
      await tester.ensureVisible(find.text('Não houve intervalo neste plantão'));
      await tester.tap(find.text('Não houve intervalo neste plantão'));
      await tester.ensureVisible(find.text('SALVAR 4 PLANTÕES'));
      await tester.tap(find.text('SALVAR 4 PLANTÕES'));
      await tester.pumpAndSettle();

      expect(saveCount, 0);
      expect(find.text('Conflito de escala'), findsOneWidget);
      expect(find.textContaining('Hospital Santa Clara'), findsWidgets);
    },
  );

  testWidgets(
    'AddPlantaoPage edits an existing shift preserving id without self-conflict',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final employee = Employee(
        id: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'Médico',
        department: 'Hospital São Lucas',
        hireDate: DateTime(2025, 1, 1),
        active: true,
      );
      const contract = WorkContract(
        id: 'c1',
        employeeId: 'emp-1',
        institution: 'Hospital São Lucas',
        role: 'Médico',
        dailyHours: 12,
        weeklyLimitHours: 36,
      );
      const secondContract = WorkContract(
        id: 'c2',
        employeeId: 'emp-1',
        institution: 'Hospital Primavera',
        role: 'Enfermeiro',
        dailyHours: 12,
        weeklyLimitHours: 36,
      );
      final today = DateTime.now();
      final existing = Plantao(
        id: 'shift-edit-1',
        date: today,
        start: DateTime(today.year, today.month, today.day, 8),
        end: DateTime(today.year, today.month, today.day, 14),
        regularHours: 6,
        activity: 'Médico',
        employeeId: 'emp-1',
        employeeName: 'Carlos Silva',
        contractId: 'c1',
        contractName: 'Hospital São Lucas',
      );
      Plantao? updated;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPlantaoPage(
              editingRecord: existing,
              isRh: false,
              lockedEmployeeId: 'emp-1',
              employees: [employee],
              contracts: const [contract, secondContract],
              existingRecords: [existing],
              onSave: (shift) async => updated = shift,
            ),
          ),
        ),
      );

      // Não pode acusar conflito consigo mesmo e deve mostrar ATUALIZAR PLANTÃO sem modo recorrente.
      expect(find.text('CONFLITO DE ESCALA — BLOQUEADO'), findsNothing);
      expect(find.text('Repetir na semana'), findsNothing);
      expect(find.text('08:00'), findsOneWidget);
      expect(find.text('14:00'), findsOneWidget);
      expect(find.text('ATUALIZAR PLANTÃO'), findsOneWidget);

      await tester.tap(find.text('Hospital São Lucas • Médico'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hospital Primavera • Enfermeiro').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('ATUALIZAR PLANTÃO'));
      await tester.tap(find.text('ATUALIZAR PLANTÃO'));
      await tester.pumpAndSettle();

      expect(updated?.id, 'shift-edit-1');
      expect(updated?.contractId, 'c2');
      expect(updated?.activity, 'Enfermeiro');
    },
  );

  testWidgets('MainPage lets employee edit an existing shift from Monthly tab', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final today = DateTime.now();
    final employee = Employee(
      id: 'emp-1',
      name: 'Carlos Silva',
      email: 'carlos@hospital.com',
      role: 'Médico',
      department: 'Hospital Central',
      hireDate: DateTime(2025, 1, 1),
      active: true,
    );
    const profile = UserProfile(
      uid: 'emp-1',
      name: 'Carlos Silva',
      email: 'carlos@hospital.com',
      role: 'pessoal',
      status: 'pending',
      employeeId: null,
    );
    final shift = Plantao(
      id: 'shift-upd-1',
      date: today,
      start: DateTime(today.year, today.month, today.day, 8),
      end: DateTime(today.year, today.month, today.day, 14),
      regularHours: 6,
      activity: 'Médico',
      employeeId: 'emp-1',
      employeeName: 'Carlos Silva',
      contractId: 'c1',
      contractName: 'Hospital Central',
    );

    const contracts = [
      WorkContract(
        id: 'c1',
        employeeId: 'emp-1',
        institution: 'Hospital Central',
        role: 'Médico',
        dailyHours: 12,
        weeklyLimitHours: 36,
      ),
      WorkContract(
        id: 'c2',
        employeeId: 'emp-1',
        institution: 'Hospital Primavera',
        role: 'Enfermeiro',
        dailyHours: 12,
        weeklyLimitHours: 36,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: MainPage(
          auth: null,
          firestore: null,
          initialProfile: profile,
          initialEmployees: [employee],
          initialContracts: contracts,
          initialRecords: [shift],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mensal'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip('Editar plantão'));
    await tester.tap(find.byTooltip('Editar plantão'));
    await tester.pumpAndSettle();

    expect(find.text('Editar plantão'), findsOneWidget);
    await tester.tap(find.text('Hospital Central • Médico'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hospital Primavera • Enfermeiro').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('ATUALIZAR PLANTÃO'));
    await tester.tap(find.text('ATUALIZAR PLANTÃO'));
    await tester.pumpAndSettle();

    expect(find.text('ENFERMEIRO'), findsOneWidget);
  });

  test(
    'Promoting account to RH cleans up orphan employee and contract records',
    () async {
      SharedPreferences.setMockInitialValues({});
      const empRepo = EmployeeRepository();
      const contractRepo = ContractRepository();
      final profileRepo = UserProfileRepository(null);

      final rhAsOldEmployee = Employee(
        id: 'uid-unimed',
        name: 'Unimed',
        email: 'unimed@gmail.com',
        role: 'RH',
        department: 'Unimed',
        hireDate: DateTime(2026, 11, 28),
        active: true,
      );
      final regularEmp = Employee(
        id: 'uid-costa',
        name: 'Costa',
        email: 'costa@gmail.com',
        role: 'Segurança',
        department: 'Unimed',
        hireDate: DateTime(2026, 11, 28),
        active: true,
      );
      await empRepo.upsertLocal(rhAsOldEmployee);
      await empRepo.upsertLocal(regularEmp);
      await contractRepo.upsert(
        const WorkContract(
          id: 'default-uid-unimed',
          employeeId: 'uid-unimed',
          institution: 'Unimed',
          role: 'RH',
          dailyHours: 12,
          weeklyLimitHours: 36,
        ),
      );
      await contractRepo.upsert(
        const WorkContract(
          id: 'default-uid-costa',
          employeeId: 'uid-costa',
          institution: 'Unimed',
          hospitalId: 'uid-unimed',
          role: 'Segurança',
          dailyHours: 8,
          weeklyLimitHours: 40,
        ),
      );

      await profileRepo.updateAccess(
        uid: 'uid-unimed',
        role: 'rh',
        status: 'active',
        employeeId: null,
        name: 'Unimed',
        email: 'unimed@gmail.com',
      );

      final remainingEmployees = await empRepo.load();
      final remainingContracts = await contractRepo.loadAll();

      expect(remainingEmployees.map((e) => e.id), ['uid-costa']);
      expect(remainingContracts.map((c) => c.employeeId), ['uid-costa']);
    },
  );

  testWidgets(
    'RH hospital Equipe never lists its own RH account or ADM as an employee',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final rhSelf = Employee(
        id: 'rh-unimed',
        name: 'Unimed',
        email: 'unimed@gmail.com',
        role: 'RH',
        department: 'Unimed',
        hireDate: DateTime(2026, 11, 28),
        active: true,
      );
      final admSelf = Employee(
        id: 'uid-adm',
        name: 'ADM',
        email: 'adm@gmail.com',
        role: 'Admin',
        department: 'Unimed',
        hireDate: DateTime(2026, 11, 28),
        active: true,
      );
      final costa = Employee(
        id: 'emp-costa',
        name: 'Costa',
        email: 'costa@gmail.com',
        role: 'Segurança',
        department: 'Unimed',
        hireDate: DateTime(2026, 11, 28),
        active: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmployeeManagementPage(
              initialEmployees: [rhSelf, admSelf, costa],
              hospitalId: 'rh-unimed',
              hospitalName: 'Unimed',
              excludedEmployeeIds: const {'rh-unimed', 'uid-adm'},
              contracts: const [
                WorkContract(
                  id: 'c-costa',
                  employeeId: 'emp-costa',
                  institution: 'Unimed',
                  hospitalId: 'rh-unimed',
                  role: 'Segurança',
                  dailyHours: 8,
                  weeklyLimitHours: 40,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Costa'), findsOneWidget);
      expect(find.text('unimed@gmail.com'), findsNothing);
      expect(find.text('adm@gmail.com'), findsNothing);
      expect(find.text('1 funcionário encontrado'), findsOneWidget);
    },
  );

  testWidgets(
    'AddPlantaoPage syncs activity role automatically when switching contract',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final employee = Employee(
        id: 'emp-1',
        name: 'Costa',
        email: 'costa@gmail.com',
        role: 'Segurança',
        department: 'Unimed',
        hireDate: DateTime(2026, 1, 1),
        active: true,
        jornada: const Jornada(defaultBreakMinutes: 0),
      );
      const contracts = [
        WorkContract(
          id: 'c1',
          employeeId: 'emp-1',
          institution: 'Unimed',
          role: 'Segurança',
          dailyHours: 8,
          weeklyLimitHours: 40,
        ),
        WorkContract(
          id: 'c2',
          employeeId: 'emp-1',
          institution: 'Hospital Primavera',
          role: 'Atendente',
          dailyHours: 6,
          weeklyLimitHours: 30,
        ),
      ];
      Plantao? saved;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPlantaoPage(
              isRh: false,
              lockedEmployeeId: 'emp-1',
              employees: [employee],
              contracts: contracts,
              onSave: (record) async => saved = record,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Unimed • Segurança'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hospital Primavera • Atendente').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('SALVAR PLANTÃO'));
      await tester.tap(find.text('SALVAR PLANTÃO'));
      await tester.pumpAndSettle();

      expect(saved?.contractId, 'c2');
      expect(saved?.activity, 'Atendente');
    },
  );

  testWidgets(
    'MonthlyPage shows selected-day filter banner and clears back to full month',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final day1 = DateTime(now.year, now.month, 1);
      final day2 = DateTime(now.year, now.month, 2);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MonthlyPage(
              isRh: false,
              employees: const [],
              records: [
                Plantao(
                  id: 's1',
                  date: day1,
                  start: DateTime(now.year, now.month, 1, 8),
                  end: DateTime(now.year, now.month, 1, 14),
                  regularHours: 6,
                  activity: 'Segurança',
                ),
                Plantao(
                  id: 's2',
                  date: day2,
                  start: DateTime(now.year, now.month, 2, 8),
                  end: DateTime(now.year, now.month, 2, 14),
                  regularHours: 6,
                  activity: 'Atendente',
                ),
              ],
              onDelete: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SEGURANÇA'), findsOneWidget);
      expect(find.text('ATENDENTE'), findsOneWidget);

      // Seleciona o dia 1 no calendário.
      await tester.tap(find.text('1').first);
      await tester.pumpAndSettle();

      expect(find.textContaining('Filtrando dia 01/'), findsOneWidget);
      expect(find.text('Ver mês inteiro'), findsOneWidget);
      expect(find.text('SEGURANÇA'), findsOneWidget);
      expect(find.text('ATENDENTE'), findsNothing);

      // Limpa o filtro de dia.
      await tester.tap(find.text('Ver mês inteiro'));
      await tester.pumpAndSettle();

      expect(find.text('Ver mês inteiro'), findsNothing);
      expect(find.text('ATENDENTE'), findsOneWidget);
    },
  );

  testWidgets(
    'ReportPage shares monthly PDF keeping original PDF layout intact',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      Uint8List? sharedBytes;
      String? sharedFilename;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportPage(
              employees: const [],
              contracts: const [
                WorkContract(
                  id: 'c1',
                  employeeId: 'emp-1',
                  institution: 'Hospital Central',
                  role: 'Médico',
                  dailyHours: 12,
                  weeklyLimitHours: 36,
                ),
              ],
              records: [
                Plantao(
                  id: 'p-share-1',
                  date: DateTime(now.year, now.month, 5),
                  start: DateTime(now.year, now.month, 5, 19),
                  end: DateTime(now.year, now.month, 6, 7),
                  regularHours: 12,
                  activity: 'Médico',
                  employeeId: 'emp-1',
                  contractId: 'c1',
                  contractName: 'Hospital Central',
                ),
              ],
              onSharePdf: (bytes, filename) async {
                sharedBytes = bytes;
                sharedFilename = filename;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shareButton = find.text('COMPARTILHAR PDF (WHATSAPP)');
      expect(shareButton, findsOneWidget);
      await tester.ensureVisible(shareButton);
      await tester.tap(shareButton);
      await tester.pumpAndSettle();

      expect(sharedFilename, 'plantao-legal-${DateFormat('yyyy-MM').format(now)}.pdf');
      expect(sharedBytes, isNotNull);
      expect(utf8.decode(sharedBytes!.take(5).toList()), '%PDF-');
      expect(find.text('PDF COMPARTILHADO'), findsOneWidget);

      // Ao trocar o mês, o botão volta ao estado inicial.
      await tester.tap(find.byTooltip('Mês anterior'));
      await tester.pumpAndSettle();
      expect(find.text('COMPARTILHAR PDF (WHATSAPP)'), findsOneWidget);
    },
  );

  test(
    'LocalNotificationService schedules daily 20h alert above 60h and cancels when reduced',
    () async {
      SharedPreferences.setMockInitialValues({});
      ensureTimeZonesInitialized();
      final sp = tz.getLocation('America/Sao_Paulo');
      final backend = _FakeNotificationBackend();
      final service = LocalNotificationService(backend: backend, location: sp);

      final referenceNow = tz.TZDateTime(sp, 2026, 11, 30, 14, 30);
      final monday = weekStartForDate(referenceNow);
      final overloadedRecords = [
        for (var i = 0; i < 6; i++)
          Plantao(
            id: 'over-$i',
            date: monday.add(Duration(days: i)),
            start: DateTime(monday.year, monday.month, monday.day + i, 7),
            end: DateTime(monday.year, monday.month, monday.day + i, 19),
            regularHours: 12,
            employeeId: 'emp-1',
            contractId: i.isEven ? 'c1' : 'c2',
            contractName: i.isEven ? 'Hospital A' : 'Hospital B',
          ),
      ];

      final highState = await service.syncForEmployee(
        employeeId: 'emp-1',
        records: overloadedRecords,
        now: referenceNow,
      );

      expect(highState.dailyOverloadAlertActive, isTrue);
      expect(highState.weeklyHours, 72);
      expect(backend.dailyScheduled, hasLength(1));
      expect(backend.dailyScheduled.single.id, dailyOverloadNotificationId);
      expect(backend.dailyScheduled.single.scheduledDate.hour, 20);
      expect(backend.dailyScheduled.single.scheduledDate.minute, 0);
      expect(backend.dailyScheduled.single.scheduledDate.day, 30);

      // Reduzindo para 48h (<= 60h), cancela automaticamente o alerta diário.
      final reducedState = await service.syncForEmployee(
        employeeId: 'emp-1',
        records: overloadedRecords.take(4).toList(),
        now: referenceNow,
      );

      expect(reducedState.dailyOverloadAlertActive, isFalse);
      expect(reducedState.weeklyHours, 48);
      expect(backend.cancelledIds, contains(dailyOverloadNotificationId));
    },
  );

  test(
    'nextDailyAlertDateTime rolls to next day 20h when called after 20h and schedules/cancels shift end reminders',
    () async {
      SharedPreferences.setMockInitialValues({});
      ensureTimeZonesInitialized();
      final sp = tz.getLocation('America/Sao_Paulo');
      final after20 = tz.TZDateTime(sp, 2026, 11, 30, 21, 15);
      final nextTrigger = nextDailyAlertDateTime(now: after20, location: sp);

      expect(nextTrigger.year, 2026);
      expect(nextTrigger.month, 12);
      expect(nextTrigger.day, 1);
      expect(nextTrigger.hour, 20);
      expect(nextTrigger.minute, 0);

      final backend = _FakeNotificationBackend();
      final service = LocalNotificationService(backend: backend, location: sp);
      final futureShift = Plantao(
        id: 'future-shift-1',
        date: DateTime(2026, 12, 1),
        start: DateTime(2026, 12, 1, 19),
        end: DateTime(2026, 12, 2, 7),
        regularHours: 12,
        employeeId: 'emp-1',
        contractName: 'Hospital Primavera',
      );

      final scheduledState = await service.syncForEmployee(
        employeeId: 'emp-1',
        records: [futureShift],
        now: after20,
      );
      expect(scheduledState.scheduledShiftEndCount, 1);
      expect(backend.onceScheduled, hasLength(1));
      expect(
        backend.onceScheduled.single.id,
        shiftEndNotificationId('future-shift-1'),
      );

      // Removendo o plantão, o lembrete agendado deve ser cancelado.
      final afterRemoveState = await service.syncForEmployee(
        employeeId: 'emp-1',
        records: const [],
        now: after20,
      );
      expect(afterRemoveState.scheduledShiftEndCount, 0);
      expect(
        backend.cancelledIds,
        contains(shiftEndNotificationId('future-shift-1')),
      );

      final resolvedLoc = resolveLocalTimeZoneLocation(reference: after20);
      expect(
        resolvedLoc.timeZone(after20.toUtc().millisecondsSinceEpoch).offset,
        after20.timeZoneOffset,
      );
    },
  );

  test(
    'Plantao handles DST spring-forward, fall-back and multi-day shifts accurately',
    () {
      // Horário de verão (entrada - spring forward em America/New_York: 08/03/2026 pula 02:00->03:00).
      // 19:00 até 07:00 tem 11h reais (não 12h); com 1h de pausa = 10h efetivas.
      final springForwardShift = Plantao(
        id: 'dst-spring',
        date: DateTime(2026, 3, 7),
        start: DateTime(2026, 3, 7, 19),
        end: DateTime(2026, 3, 8, 7),
        intervalStart: DateTime(2026, 3, 8, 0),
        intervalEnd: DateTime(2026, 3, 8, 1),
        regularHours: 12,
        timeZoneId: 'America/New_York',
      );
      expect(springForwardShift.durationHours, 11);
      expect(springForwardShift.effectiveHours, 10);

      // Saída do horário de verão (fall back em America/New_York: 01/11/2026 repete 01:00->02:00).
      // 19:00 até 07:00 tem 13h reais (não 12h); com 1h de pausa = 12h efetivas.
      final fallBackShift = Plantao(
        id: 'dst-fall',
        date: DateTime(2026, 10, 31),
        start: DateTime(2026, 10, 31, 19),
        end: DateTime(2026, 11, 1, 7),
        intervalStart: DateTime(2026, 10, 31, 23),
        intervalEnd: DateTime(2026, 11, 1, 0),
        regularHours: 12,
        timeZoneId: 'America/New_York',
      );
      expect(fallBackShift.durationHours, 13);
      expect(fallBackShift.effectiveHours, 12);

      // Plantão atravessando múltiplos dias consecutivos (sexta 19:00 até domingo 07:00 = 36h, -2h pausa = 34h).
      final multiDayShift = Plantao(
        id: 'multi-day-36h',
        date: DateTime(2026, 11, 27),
        start: DateTime(2026, 11, 27, 19),
        end: DateTime(2026, 11, 29, 7),
        intervalStart: DateTime(2026, 11, 28, 12),
        intervalEnd: DateTime(2026, 11, 28, 14),
        regularHours: 12,
        timeZoneId: 'America/Sao_Paulo',
      );
      expect(multiDayShift.durationHours, 36);
      expect(multiDayShift.effectiveHours, 34);
      final restored = Plantao.fromMap(multiDayShift.toMap());
      expect(restored.timeZoneId, 'America/Sao_Paulo');
      expect(restored.effectiveHours, 34);
    },
  );

  test(
    'detectShiftConflicts and intershift rest compare real UTC across different time zones',
    () {
      // 10:00-15:00 em São Paulo (UTC-3) = 13:00Z-18:00Z.
      final spShift = Plantao(
        id: 'tz-sp',
        date: DateTime(2026, 11, 30),
        start: DateTime(2026, 11, 30, 10),
        end: DateTime(2026, 11, 30, 15),
        regularHours: 5,
        employeeId: 'emp-1',
        contractName: 'Hospital SP',
        timeZoneId: 'America/Sao_Paulo',
      );
      // 14:00-20:00 em Manaus (UTC-4) = 18:00Z-00:00Z -> encosta exatamente às 18:00Z (sem sobreposição, mas descanso 0h < 11h).
      final manausAdjacent = Plantao(
        id: 'tz-manaus-adj',
        date: DateTime(2026, 11, 30),
        start: DateTime(2026, 11, 30, 14),
        end: DateTime(2026, 11, 30, 20),
        regularHours: 6,
        employeeId: 'emp-1',
        contractName: 'Hospital Manaus',
        timeZoneId: 'America/Manaus',
      );
      // 13:00-19:00 em Manaus (UTC-4) = 17:00Z-23:00Z -> sobrepõe 1h real (17:00Z-18:00Z)!
      final manausOverlap = Plantao(
        id: 'tz-manaus-ov',
        date: DateTime(2026, 11, 30),
        start: DateTime(2026, 11, 30, 13),
        end: DateTime(2026, 11, 30, 19),
        regularHours: 6,
        employeeId: 'emp-1',
        contractName: 'Hospital Manaus',
        timeZoneId: 'America/Manaus',
      );

      expect(
        detectShiftConflicts(
          candidate: manausAdjacent,
          existingRecords: [spShift],
        ),
        isEmpty,
      );
      final risksAdjacent = evaluateScheduleRisks(
        employeeId: 'emp-1',
        records: [spShift],
        candidate: manausAdjacent,
      );
      expect(
        risksAdjacent.any((a) => a.code == 'intershift_rest_under_11h'),
        isTrue,
      );

      final conflicts = detectShiftConflicts(
        candidate: manausOverlap,
        existingRecords: [spShift],
      );
      expect(conflicts, hasLength(1));
      expect(conflicts.single.overlapDuration, const Duration(hours: 1));
    },
  );

  testWidgets(
    'AddPlantaoPage allows saving a multi-day shift (+2 dias) with timezone metadata',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final employee = Employee(
        id: 'emp-1',
        name: 'Carlos Silva',
        email: 'carlos@hospital.com',
        role: 'Médico',
        department: 'Hospital Central',
        hireDate: DateTime(2025, 1, 1),
        active: true,
        jornada: const Jornada(defaultBreakMinutes: 0),
      );
      Plantao? saved;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddPlantaoPage(
              isRh: false,
              lockedEmployeeId: 'emp-1',
              employees: [employee],
              onSave: (shift) async => saved = shift,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abre opções avançadas de múltiplos dias e seleciona +2 dias (12:00 -> 18:00 +2 dias = 54h).
      await tester.tap(find.textContaining('Múltiplos dias & Fuso'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+2 dias'));
      await tester.pumpAndSettle();

      expect(find.text('54:00'), findsOneWidget);
      await tester.ensureVisible(find.text('SALVAR PLANTÃO'));
      await tester.tap(find.text('SALVAR PLANTÃO'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.durationHours, 54);
      expect(saved!.timeZoneId, isNotNull);
    },
  );

  test(
    'SyncQueueService deduplicates, respects Wi-Fi gate, retries resiliently and drains cleanly',
    () async {
      SharedPreferences.setMockInitialValues({});
      final queue = SyncQueueService(storageKey: 'test_sync_queue_1');

      await queue.enqueue(
        entityType: SyncEntityType.plantao,
        operation: SyncOperationType.upsert,
        recordId: 'shift-1',
        payload: {'id': 'shift-1', 'activity': 'Médico'},
      );
      // Segunda edição no mesmo plantão deve deduplicar mantendo apenas 1 item atualizado.
      await queue.enqueue(
        entityType: SyncEntityType.plantao,
        operation: SyncOperationType.upsert,
        recordId: 'shift-1',
        payload: {'id': 'shift-1', 'activity': 'Enfermeiro'},
      );
      await queue.enqueue(
        entityType: SyncEntityType.contract,
        operation: SyncOperationType.upsert,
        recordId: 'contract-1',
        payload: {'id': 'contract-1', 'institution': 'Hospital Primavera'},
      );

      final pending = await queue.loadPending();
      expect(pending, hasLength(2));
      expect(pending.first.payload?['activity'], 'Enfermeiro');

      // Sem Wi-Fi (canSync == false), não drena nada e preserva a fila inteira.
      final offlineResult = await queue.drain(
        canSync: false,
        executor: (_) async {},
      );
      expect(offlineResult.processed, 0);
      expect(offlineResult.remaining, 2);

      // Com Wi-Fi, simula falha transitória no primeiro item e sucesso no segundo.
      final syncedIds = <String>[];
      var failShiftOnce = true;
      final firstAttempt = await queue.drain(
        canSync: true,
        executor: (item) async {
          if (item.recordId == 'shift-1' && failShiftOnce) {
            failShiftOnce = false;
            throw StateError('Falha temporária de rede');
          }
          syncedIds.add(item.recordId);
        },
      );
      expect(firstAttempt.synced, 1);
      expect(firstAttempt.failed, 1);
      expect(firstAttempt.remaining, 1);
      expect(syncedIds, ['contract-1']);

      final afterFirst = await queue.loadPending();
      expect(afterFirst.single.recordId, 'shift-1');
      expect(afterFirst.single.attempts, 1);
      expect(afterFirst.single.lastError, contains('Falha temporária'));

      // Na próxima tentativa com Wi-Fi, o item pendente sincroniza e esvazia a fila.
      final secondAttempt = await queue.drain(
        canSync: true,
        executor: (item) async => syncedIds.add(item.recordId),
      );
      expect(secondAttempt.synced, 1);
      expect(secondAttempt.failed, 0);
      expect(secondAttempt.remaining, 0);
      expect(syncedIds, ['contract-1', 'shift-1']);
      expect(await queue.pendingCount(), 0);
    },
  );

  test(
    'PlantaoRepository and ContractRepository persist offline-first and queue mutations without Wi-Fi',
    () async {
      SharedPreferences.setMockInitialValues({});
      final queue = SyncQueueService(storageKey: 'test_sync_queue_2');
      var wifiOnline = false;

      final shiftRepo = PlantaoRepository(
        syncQueue: queue,
        isWifiAvailable: () => wifiOnline,
        enqueueWhenNoRemote: true,
      );
      final contractRepo = ContractRepository(
        syncQueue: queue,
        isWifiAvailable: () => wifiOnline,
        enqueueWhenNoRemote: true,
      );

      const contract = WorkContract(
        id: 'c-offline-1',
        employeeId: 'emp-1',
        institution: 'Hospital São Lucas',
        role: 'Médico',
        dailyHours: 12,
        weeklyLimitHours: 36,
      );
      final shift = Plantao(
        id: 's-offline-1',
        date: DateTime(2026, 11, 30),
        start: DateTime(2026, 11, 30, 7),
        end: DateTime(2026, 11, 30, 19),
        regularHours: 12,
        employeeId: 'emp-1',
        contractId: 'c-offline-1',
        contractName: 'Hospital São Lucas',
      );

      await contractRepo.upsert(contract);
      await shiftRepo.save(shift);

      // Dados disponíveis imediatamente offline (Offline-First) e enfileirados para Wi-Fi.
      final localContracts = await contractRepo.loadAll(employeeId: 'emp-1');
      final localShifts = await shiftRepo.load(isRh: false, employeeId: 'emp-1');
      expect(localContracts.map((c) => c.id), ['c-offline-1']);
      expect(localShifts.map((s) => s.id), ['s-offline-1']);
      expect(await queue.pendingCount(), 2);

      // Quando o Wi-Fi retorna, drena as pendências.
      wifiOnline = true;
      final drainedEntities = <SyncEntityType>[];
      final drainResult = await queue.drain(
        canSync: wifiOnline,
        executor: (item) async => drainedEntities.add(item.entityType),
      );
      expect(drainResult.synced, 2);
      expect(drainResult.remaining, 0);
      expect(drainedEntities, [
        SyncEntityType.contract,
        SyncEntityType.plantao,
      ]);
    },
  );
}

class _RecordedNotificationCall {
  const _RecordedNotificationCall({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledDate,
  });

  final int id;
  final String title;
  final String body;
  final tz.TZDateTime scheduledDate;
}

class _FakeNotificationBackend implements NotificationSchedulerBackend {
  final List<_RecordedNotificationCall> dailyScheduled = [];
  final List<_RecordedNotificationCall> onceScheduled = [];
  final List<int> cancelledIds = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  }) async {
    dailyScheduled.add(
      _RecordedNotificationCall(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
      ),
    );
  }

  @override
  Future<void> scheduleOnce({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  }) async {
    onceScheduled.add(
      _RecordedNotificationCall(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
      ),
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
  }
}
