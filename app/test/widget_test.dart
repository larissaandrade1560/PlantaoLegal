import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:plantaolegal/app.dart';
import 'package:plantaolegal/domain/entities/app_user.dart';
import 'package:plantaolegal/domain/repositories/auth_repository.dart';
import 'package:plantaolegal/presentation/providers/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fakes.dart';

Future<void> _abrirApp(WidgetTester tester, AuthRepository auth) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
        connectivityServiceProvider.overrideWithValue(FakeConnectivity()),
        relogioProvider.overrideWithValue(() => DateTime(2026, 10, 1, 8)),
      ],
      child: const PlantaoLegalApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('login bloqueia campos vazios e credenciais erradas', (
    tester,
  ) async {
    await _abrirApp(tester, FakeAuthRepository());
    expect(find.text('PLANTÃO LEGAL'), findsOneWidget);

    await tester.tap(find.byKey(const Key('login_entrar')));
    await tester.pumpAndSettle();
    expect(find.text('Informe seu e-mail.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('login_email')),
      'ana@hospital.com',
    );
    await tester.enterText(find.byKey(const Key('login_senha')), 'errada');
    await tester.tap(find.byKey(const Key('login_entrar')));
    await tester.pumpAndSettle();
    expect(find.text('E-mail ou senha incorretos.'), findsOneWidget);
  });

  testWidgets('cadastro valida senha e cria conta com vínculo inicial', (
    tester,
  ) async {
    await _abrirApp(tester, FakeAuthRepository());
    await tester.tap(find.byKey(const Key('login_criar_conta')));
    await tester.pumpAndSettle();
    expect(find.text('Criar conta'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('cadastro_nome')),
      'Bruno Lima',
    );
    await tester.enterText(
      find.byKey(const Key('cadastro_email')),
      'bruno@upa.com',
    );
    await tester.enterText(find.byKey(const Key('cadastro_senha')), '123');
    await tester.enterText(
      find.byKey(const Key('cadastro_confirmacao')),
      '321',
    );
    await tester.ensureVisible(find.byKey(const Key('cadastro_salvar')));
    await tester.tap(find.byKey(const Key('cadastro_salvar')));
    await tester.pumpAndSettle();
    expect(
      find.text('A senha deve ter ao menos 6 caracteres.'),
      findsOneWidget,
    );
    expect(find.text('As senhas não conferem.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cadastro_senha')), '123456');
    await tester.enterText(
      find.byKey(const Key('cadastro_confirmacao')),
      '123456',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Hospital São Lucas'),
      'UPA Centro',
    );
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.ensureVisible(find.byKey(const Key('cadastro_salvar')));
    await tester.tap(find.byKey(const Key('cadastro_salvar')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('novo_plantao')), findsOneWidget);
    expect(find.text('UPA Centro'), findsWidgets);
  });

  testWidgets('fluxo principal: Novo Plantão > Salvar atualiza a bateria', (
    tester,
  ) async {
    final auth = FakeAuthRepository(
      inicial: const AppUser(uid: 'u1', email: 'ana@hospital.com', nome: 'Ana'),
    );
    await _abrirApp(tester, auth);
    expect(find.text('100%'), findsOneWidget);

    // Sem vínculo: cadastra um.
    await tester.tap(find.byTooltip('Vínculos'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('novo_contrato')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('contrato_instituicao')),
      'Hospital A',
    );
    await tester.tap(find.byKey(const Key('salvar_contrato')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();

    // Abrir > Novo Plantão > (07:00–19:00 padrão) > Salvar.
    await tester.tap(find.byKey(const Key('novo_plantao')));
    await tester.pumpAndSettle();
    expect(find.text('Novo Plantão'), findsOneWidget);
    expect(find.byKey(const Key('duracao')), findsOneWidget);
    expect(find.text('12h'), findsWidgets);
    await tester.ensureVisible(find.byKey(const Key('salvar_plantao')));
    await tester.tap(find.byKey(const Key('salvar_plantao')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('novo_plantao')), findsOneWidget);
    expect(find.text('100%'), findsNothing);
    expect(find.textContaining('12h / 60h'), findsWidgets);
  });
}
