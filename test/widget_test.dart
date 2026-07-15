import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/main.dart';

void main() {
  testWidgets('shows the expense tracker title and summary cards', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('簡易記帳'), findsOneWidget);
    expect(find.text('支出'), findsAtLeastNWidgets(1));
    expect(find.text('收入'), findsAtLeastNWidgets(1));
  });

  testWidgets('shows payment method and account summary controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.byType(FloatingActionButton).first);
    await tester.pumpAndSettle();

    expect(find.text('付款方式'), findsOneWidget);
    expect(find.text('新增帳戶'), findsOneWidget);
  });

  testWidgets('updates total assets when adding accounts', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('新增帳戶').first);
    await tester.pumpAndSettle();

    final nameField = find.byType(TextField).at(0);
    final balanceField = find.byType(TextField).at(1);

    await tester.enterText(nameField, '現金');
    await tester.enterText(balanceField, '2000');
    await tester.tap(find.text('新增帳戶').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('新增帳戶').first);
    await tester.pumpAndSettle();

    final secondNameField = find.byType(TextField).at(0);
    final secondBalanceField = find.byType(TextField).at(1);

    await tester.enterText(secondNameField, '銀行帳戶');
    await tester.enterText(secondBalanceField, '100000');
    await tester.tap(find.text('新增帳戶').last);
    await tester.pumpAndSettle();

    expect(find.text('102000 元'), findsAtLeastNWidgets(1));
  });
}
