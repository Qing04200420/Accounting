import 'dart:convert';

import 'package:expense_tracker/investment_models.dart';
import 'package:expense_tracker/investment_page.dart';
import 'package:expense_tracker/models.dart';
import 'package:expense_tracker/twse_price_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('進入投資頁會自動同步上市標的收盤價', (tester) async {
    final data = AppData(
      securities: const [
        SecurityItem(
          id: 'security_1',
          symbol: '0050',
          name: '元大台灣50',
          type: SecurityType.taiwanEtf,
          currentPriceCents: 10000,
        ),
      ],
    );
    final service = TwsePriceService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode([
            {
              'Date': '1150715',
              'Code': '0050',
              'ClosingPrice': '106.30',
            },
          ]),
          200,
        ),
      ),
    );
    var changed = 0;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: InvestmentPage(
          data: data,
          priceService: service,
          onChanged: () => changed++,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(data.securities.single.currentPriceCents, 10630);
    expect(data.twsePriceTradeDate, DateTime(2026, 7, 15));
    expect(data.twsePriceUpdatedAt, isNotNull);
    expect(changed, 1);
    expect(find.text('上市標的收盤價：2026/07/15'), findsOneWidget);
  });
}
