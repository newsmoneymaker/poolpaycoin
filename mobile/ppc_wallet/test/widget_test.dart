import 'package:flutter_test/flutter_test.dart';

import 'package:ppc_wallet/main.dart';

void main() {
  testWidgets('App boots to the create/restore screen without a saved wallet', (WidgetTester tester) async {
    await tester.pumpWidget(const PpcWalletApp());
    await tester.pump();

    expect(find.text('Create new wallet'), findsOneWidget);
    expect(find.text('Restore wallet'), findsOneWidget);
  });
}
