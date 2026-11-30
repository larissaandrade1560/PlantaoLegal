// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:plantaolegal/main.dart';
import 'package:plantaolegal/models/employee.dart';
import 'package:plantaolegal/models/jornada.dart';
import 'package:plantaolegal/models/plantao.dart';
import 'package:plantaolegal/models/user_profile.dart';
import 'package:plantaolegal/screens/employee_management_page.dart';
import 'package:plantaolegal/services/night_hours_calculator.dart';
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

  test('personal profile needs active status and an employee link', () {
    final pending = UserProfile.fromMap('user-1', {
      'role': 'pessoal',
      'status': 'pending',
      'employeeId': null,
    });
    final active = UserProfile.fromMap('user-1', {
      'role': 'pessoal',
      'status': 'active',
      'employeeId': 'employee-1',
    });

    expect(pending.isReady, isFalse);
    expect(active.isReady, isTrue);
    expect(active.isRh, isFalse);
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

  testWidgets('lets the user select a shift activity', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AddPlantaoPage(onSave: (_) async {})),
      ),
    );

    final nurseChip = find.widgetWithText(ChoiceChip, 'Enfermeiro');
    expect(tester.widget<ChoiceChip>(nurseChip).selected, isFalse);

    await tester.tap(nurseChip);
    await tester.pump();

    expect(tester.widget<ChoiceChip>(nurseChip).selected, isTrue);
  });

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

  testWidgets('keeps the priority battery full until its rule is defined', (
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
            weeklyHours: 12,
            isWifi: true,
            onNewPlantao: () {},
            onOpenMonth: () {},
            onOpenReport: () {},
          ),
        ),
      ),
    );

    expect(find.text('BATERIA DA PRIORIDADE'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('CÁLCULO DE PRIORIDADE PENDENTE'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator).first,
          )
          .value,
      1.0,
    );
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

    expect(find.text('Técnico de radiologia'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    expect(find.text('Técnico de laboratório'), findsOneWidget);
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
    await tester.pumpWidget(const PlantaoLegalApp(auth: null, firestore: null));

    await tester.tap(find.text('Criar conta'));
    await tester.pumpAndSettle();

    expect(find.text('Crie sua conta'), findsOneWidget);
    expect(find.text('Nome'), findsOneWidget);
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
}
