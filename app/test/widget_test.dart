// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:plantaolegal/main.dart';

void main() {
  testWidgets('shows the Plantão Legal login screen', (tester) async {
    await tester.pumpWidget(
      const PlantaoLegalApp(auth: null, firestore: null),
    );

    expect(find.text('Plantão Legal'), findsOneWidget);
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('ENTRAR'), findsOneWidget);
  });

  testWidgets('rejects login when email and password are empty', (tester) async {
    await tester.pumpWidget(
      const PlantaoLegalApp(auth: null, firestore: null),
    );

    await tester.tap(find.text('ENTRAR'));
    await tester.pumpAndSettle();

    expect(find.text('Informe seu e-mail.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsOneWidget);
    expect(find.byType(MainPage), findsNothing);
  });

  testWidgets('opens the separate account registration screen', (tester) async {
    await tester.pumpWidget(
      const PlantaoLegalApp(auth: null, firestore: null),
    );

    await tester.tap(find.text('Criar conta'));
    await tester.pumpAndSettle();

    expect(find.text('Crie sua conta'), findsOneWidget);
    expect(find.text('Nome'), findsOneWidget);
    expect(find.text('Confirmar senha'), findsOneWidget);
    expect(find.text('CRIAR CONTA'), findsOneWidget);
  });
}
