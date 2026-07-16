import 'dart:convert';

import 'package:expense_tracker/twse_price_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('解析證交所收盤價、民國日期與 .TW 代號', () async {
    final client = MockClient((request) async {
      expect(request.url, TwsePriceService.officialEndpoint);
      return http.Response.bytes(
        utf8.encode(jsonEncode([
          {
            'Date': '1150715',
            'Code': '0050',
            'Name': '元大台灣50',
            'ClosingPrice': '106.30',
          },
          {
            'Date': '1150715',
            'Code': '2330',
            'Name': '台積電',
            'ClosingPrice': '1,580.00',
          },
          {
            'Date': '1150715',
            'Code': '9999',
            'ClosingPrice': '',
          },
        ])),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final service = TwsePriceService(client: client);

    final result = await service.fetchClosingPrices();

    expect(result.pricesCents['0050'], 10630);
    expect(result.pricesCents['2330'], 158000);
    expect(result.pricesCents.containsKey('9999'), isFalse);
    expect(result.tradeDate, DateTime(2026, 7, 15));
    expect(normalizeTwseSymbol(' 2330.tw '), '2330');
  });

  test('HTTP 錯誤會轉成可讀的服務錯誤', () async {
    final service = TwsePriceService(
      client: MockClient((_) async => http.Response('error', 503)),
    );

    expect(
      service.fetchClosingPrices(),
      throwsA(
        isA<TwsePriceException>().having(
          (error) => error.message,
          'message',
          contains('503'),
        ),
      ),
    );
  });
}
