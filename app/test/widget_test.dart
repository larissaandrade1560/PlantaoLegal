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
}
