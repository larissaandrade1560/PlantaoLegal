import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:plantaolegal/models/employee.dart';
import 'package:plantaolegal/models/user_profile.dart';
import 'package:plantaolegal/models/work_contract.dart';
import 'package:plantaolegal/screens/employee_management_page.dart';
import 'package:plantaolegal/screens/profile_access_page.dart';
import 'package:plantaolegal/services/hospital_directory_repository.dart';
import 'package:plantaolegal/services/user_profile_repository.dart';

void main() {
  test(
    'ADM registers hospital and designates RH cleanly, reverting replaced RH to pessoal',
    () async {
      SharedPreferences.setMockInitialValues({});
      const repo = UserProfileRepository(null);

      const adm = UserProfile(
        uid: 'uid-adm',
        name: 'Administrador',
        email: 'adm@gmail.com',
        role: 'adm',
        status: 'active',
        employeeId: null,
      );
      const maria = UserProfile(
        uid: 'uid-maria',
        name: 'Maria Souza',
        email: 'maria@saolucas.com',
        role: 'pessoal',
        status: 'active',
        employeeId: 'uid-maria',
      );
      const joao = UserProfile(
        uid: 'uid-joao',
        name: 'João Lima',
        email: 'joao@saolucas.com',
        role: 'pessoal',
        status: 'active',
        employeeId: 'uid-joao',
      );

      await repo.upsertLocalProfile(adm);
      await repo.upsertLocalProfile(maria);
      await repo.upsertLocalProfile(joao);

      final hospital = await repo.registerHospital(name: 'Hospital São Lucas');
      expect(hospital.name, 'Hospital São Lucas');
      expect(hospital.hasRh, isFalse);

      await expectLater(
        () => repo.registerHospital(name: 'hospital são lucas'),
        throwsStateError,
      );

      await expectLater(
        () => repo.assignHospitalRh(hospital: hospital, targetProfile: adm),
        throwsStateError,
      );

      final assigned1 = await repo.assignHospitalRh(
        hospital: hospital,
        targetProfile: maria,
      );
      expect(assigned1.hospital.id, hospital.id);
      expect(assigned1.hospital.effectiveRhUid, 'uid-maria');
      expect(assigned1.hospital.email, 'maria@saolucas.com');
      expect(assigned1.hospital.rhName, 'Maria Souza');

      final hospitalsAfter1 = await const HospitalDirectoryRepository().loadAll();
      expect(hospitalsAfter1, hasLength(1));
      expect(hospitalsAfter1.first.id, hospital.id);

      var allProfiles = await repo.loadAll();
      final mariaUpdated = allProfiles.firstWhere((p) => p.uid == 'uid-maria');
      expect(mariaUpdated.isRh, isTrue);
      expect(mariaUpdated.hospitalName, 'Hospital São Lucas');

      final assigned2 = await repo.assignHospitalRh(
        hospital: assigned1.hospital,
        targetProfile: joao,
      );
      expect(assigned2.hospital.effectiveRhUid, 'uid-joao');
      expect(assigned2.hospital.email, 'joao@saolucas.com');

      allProfiles = await repo.loadAll();
      final mariaReverted = allProfiles.firstWhere((p) => p.uid == 'uid-maria');
      final joaoPromoted = allProfiles.firstWhere((p) => p.uid == 'uid-joao');
      expect(mariaReverted.isPersonal, isTrue);
      expect(mariaReverted.name, 'Maria Souza');
      expect(joaoPromoted.isRh, isTrue);
      expect(joaoPromoted.hospitalName, 'Hospital São Lucas');
    },
  );

  testWidgets(
    'ProfileAccessPage restricts ADM to ONLY registering hospitals and designating hospital RH',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      const repo = UserProfileRepository(null);

      await repo.upsertLocalProfile(
        const UserProfile(
          uid: 'uid-adm',
          name: 'Administrador',
          email: 'adm@gmail.com',
          role: 'adm',
          status: 'active',
          employeeId: null,
        ),
      );
      await repo.upsertLocalProfile(
        const UserProfile(
          uid: 'uid-rh-cand',
          name: 'Carla Gestora',
          email: 'carla@primavera.com',
          role: 'pessoal',
          status: 'active',
          employeeId: 'uid-rh-cand',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ProfileAccessPage(
              repository: repo,
              employees: [],
              currentUid: 'uid-adm',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hospitais e Acessos'), findsOneWidget);
      expect(find.text('CADASTRAR HOSPITAL'), findsOneWidget);
      expect(find.text('Gerenciar conta'), findsNothing);
      expect(find.text('Remover conta da lista do app'), findsNothing);
      expect(find.text('Empregados'), findsNothing);

      await tester.tap(find.text('CADASTRAR HOSPITAL'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nome do Hospital *'),
        'Hospital Primavera',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Cadastrar'));
      await tester.pumpAndSettle();

      expect(find.text('Hospital Primavera'), findsOneWidget);
      expect(find.text('AGUARDANDO RH'), findsOneWidget);
      expect(find.text('Denominar RH'), findsOneWidget);

      await tester.tap(find.text('Denominar RH'));
      await tester.pumpAndSettle();

      expect(find.text('ADM (Administrador Geral)'), findsNothing);
      expect(find.text('Desativado'), findsNothing);
      expect(find.text('Remover conta da lista do app'), findsNothing);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('carla@primavera.com').last);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Denominar RH'));
      await tester.pumpAndSettle();

      expect(find.text('RH DEFINIDO'), findsOneWidget);
      expect(
        find.text('RH responsável: Carla Gestora (carla@primavera.com)'),
        findsOneWidget,
      );
      expect(find.text('Alterar RH'), findsOneWidget);
      expect(find.text('PERFIS CADASTRADOS NO FIREBASE'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
    },
  );

  testWidgets(
    'EmployeeManagementPage Adicionar Funcionários pulls profile by email and saves role and weekly hours',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1200, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const repo = UserProfileRepository(null);
      await repo.upsertLocalProfile(
        const UserProfile(
          uid: 'uid-lucas',
          name: 'Dr. Lucas Ferreira',
          email: 'lucas@saolucas.com',
          role: 'pessoal',
          status: 'active',
          employeeId: 'uid-lucas',
        ),
      );
      await repo.upsertLocalProfile(
        const UserProfile(
          uid: 'uid-adm',
          name: 'Administrador',
          email: 'adm@gmail.com',
          role: 'adm',
          status: 'active',
          employeeId: null,
        ),
      );

      final savedContracts = <WorkContract>[];
      var latestEmployees = <Employee>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmployeeManagementPage(
              initialEmployees: const [],
              hospitalId: 'hosp-lucas',
              hospitalName: 'Hospital São Lucas',
              profileRepository: repo,
              onSaveContract: (contract) async => savedContracts.add(contract),
              onEmployeesChanged: (list) => latestEmployees = list,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Apenas 1 botão Adicionar Funcionários visível na tela de Equipes
      expect(find.text('Adicionar Funcionários'), findsOneWidget);

      await tester.tap(find.text('Adicionar Funcionários'));
      await tester.pumpAndSettle();

      // Bloqueia tentativa de adicionar conta ADM
      await tester.enterText(
        find.widgetWithText(TextFormField, 'E-mail no Firebase *'),
        'adm@gmail.com',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Buscar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('não pode ser adicionada como funcionário'),
        findsOneWidget,
      );

      // Puxa o funcionário real pelo e-mail cadastrado (case-insensitive)
      await tester.enterText(
        find.widgetWithText(TextFormField, 'E-mail no Firebase *'),
        'LUCAS@SAOLUCAS.COM',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Buscar'));
      await tester.pumpAndSettle();

      expect(find.text('Dr. Lucas Ferreira'), findsOneWidget);
      expect(find.textContaining('Perfil encontrado no Firebase'), findsOneWidget);
      expect(find.text('Bombeiro'), findsNothing);
      expect(find.text('Área Hospitalar *'), findsOneWidget);

      // Seleciona Área Hospitalar ("Equipe médica") e Cargo ("Médico plantonista")
      await tester.tap(find.byType(DropdownButtonFormField<String>).at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Equipe médica').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Médico plantonista').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Horas semanais *'),
        '44',
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Adicionar'));
      await tester.pumpAndSettle();

      expect(latestEmployees, hasLength(1));
      expect(latestEmployees.first.id, 'uid-lucas');
      expect(latestEmployees.first.name, 'Dr. Lucas Ferreira');
      expect(latestEmployees.first.role, 'Médico plantonista');
      expect(latestEmployees.first.jornada.weeklyHours, 44);
      expect(latestEmployees.first.department, 'Hospital São Lucas');

      expect(savedContracts, hasLength(1));
      expect(savedContracts.first.employeeId, 'uid-lucas');
      expect(savedContracts.first.hospitalId, 'hosp-lucas');
      expect(savedContracts.first.institution, 'Hospital São Lucas');
      expect(savedContracts.first.role, 'Médico plantonista');
      expect(savedContracts.first.weeklyLimitHours, 44);

      // Funcionário aparece imediatamente na lista de Equipes
      expect(find.text('Dr. Lucas Ferreira'), findsOneWidget);
      expect(find.text('Médico plantonista'), findsOneWidget);
    },
  );
}
