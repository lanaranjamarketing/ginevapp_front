import 'package:flutter_test/flutter_test.dart';
import 'package:gievapp_front/main.dart';

void main() {
  testWidgets('Carga inicial de GinevApp', (WidgetTester tester) async {
    await tester.pumpWidget(const GinevApp());
    expect(find.byType(GinevApp), findsOneWidget);
  });
}