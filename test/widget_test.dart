import 'package:expense_tracker/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(const MyApp());
  await tester.pumpAndSettle();
}

Future<void> addAccount(
  WidgetTester tester, {
  required String name,
  required String balance,
}) async {
  await tester.tap(find.text('新增帳戶').first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).at(0), name);
  await tester.enterText(find.byType(TextField).at(1), balance);
  await tester.tap(find.widgetWithText(FilledButton, '儲存'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('顯示第一版導覽與總覽', (tester) async {
    await pumpApp(tester);

    expect(find.text('安心記帳'), findsOneWidget);
    expect(find.text('總覽'), findsOneWidget);
    expect(find.text('明細'), findsOneWidget);
    expect(find.text('預算'), findsOneWidget);
    expect(find.text('帳單'), findsOneWidget);
    expect(find.text('先建立第一個帳戶'), findsOneWidget);
  });

  testWidgets('新增帳戶後更新淨資產', (tester) async {
    await pumpApp(tester);
    await addAccount(tester, name: '生活帳戶', balance: '2000');

    expect(tester.takeException(), isNull);
    expect(find.text('生活帳戶'), findsOneWidget);
    expect(find.text('2,000 元'), findsAtLeastNWidgets(1));
  });

  testWidgets('可新增支出並顯示在明細', (tester) async {
    await pumpApp(tester);
    await addAccount(tester, name: '現金錢包', balance: '2000');

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '午餐');
    await tester.enterText(find.byType(TextField).at(1), '120');
    await tester.tap(find.widgetWithText(FilledButton, '儲存'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('明細'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('午餐'), findsOneWidget);
    expect(find.text('-120'), findsOneWidget);
  });

  testWidgets('帳戶會在重新建立 App 後保留', (tester) async {
    await pumpApp(tester);
    await addAccount(tester, name: '銀行 A', balance: '8888');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await pumpApp(tester);

    expect(find.text('銀行 A'), findsOneWidget);
    expect(find.text('8,888 元'), findsAtLeastNWidgets(1));
  });

  testWidgets('預算與帳單頁可開啟', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('預算'));
    await tester.pumpAndSettle();
    expect(find.text('尚未設定預算'), findsOneWidget);

    await tester.tap(find.text('帳單'));
    await tester.pumpAndSettle();
    expect(find.text('尚未建立定期帳單'), findsOneWidget);
  });

  testWidgets('投資頁可開啟並顯示證券功能', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('投資'));
    await tester.pumpAndSettle();

    expect(find.text('投資總覽'), findsOneWidget);
    expect(find.text('證券戶'), findsOneWidget);
    expect(find.text('標的'), findsOneWidget);
    expect(find.text('更新收盤價'), findsOneWidget);
    expect(find.text('記錄買賣／股利'), findsOneWidget);
  });

  testWidgets('建立證券戶、標的並買進後更新持倉與淨資產', (tester) async {
    await pumpApp(tester);
    await addAccount(tester, name: '交割銀行', balance: '100000');
    await tester.tap(find.text('投資'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('證券戶'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('新增證券戶'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '主力證券');
    await tester.tap(find.widgetWithText(FilledButton, '儲存'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('標的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('新增標的'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '2330');
    await tester.enterText(find.byType(TextField).at(1), '台積電');
    await tester.enterText(find.byType(TextField).at(2), '600');
    await tester.tap(find.widgetWithText(FilledButton, '儲存'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('記錄買賣／股利'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '100');
    await tester.enterText(find.byType(TextField).at(1), '500');
    await tester.tap(find.widgetWithText(FilledButton, '儲存'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('2330 台積電'), findsOneWidget);
    expect(find.text('60,000 元'), findsAtLeastNWidgets(1));

    await tester.tap(find.text('總覽'));
    await tester.pumpAndSettle();
    expect(find.text('109,928.75 元'), findsAtLeastNWidgets(1));
  });
}
