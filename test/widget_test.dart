import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_manager/main.dart';

void main() {
  testWidgets('app loads', (tester) async {
    await tester.pumpWidget(const App());
    expect(find.text('Dashboard'), findsOneWidget);
  });
}
