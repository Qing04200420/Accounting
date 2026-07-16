import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class TwseClosingPriceResult {
  const TwseClosingPriceResult({
    required this.pricesCents,
    required this.tradeDate,
  });

  final Map<String, int> pricesCents;
  final DateTime? tradeDate;
}

class TwsePriceException implements Exception {
  const TwsePriceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TwsePriceService {
  TwsePriceService({
    http.Client? client,
    Uri? endpoint,
    this.timeout = const Duration(seconds: 20),
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        endpoint = endpoint ?? officialEndpoint;

  static final officialEndpoint = Uri.parse(
    'https://openapi.twse.com.tw/v1/exchangeReport/STOCK_DAY_AVG_ALL',
  );
  static final localWebProxyEndpoint = Uri.parse(
    const String.fromEnvironment(
      'TWSE_API_URL',
      defaultValue: 'http://localhost:8787/twse/closing-prices',
    ),
  );

  final http.Client _client;
  final bool _ownsClient;
  final Uri endpoint;
  final Duration timeout;

  Future<TwseClosingPriceResult> fetchClosingPrices() async {
    late final http.Response response;
    try {
      response = await _client.get(
        endpoint,
        headers: const {'Accept': 'application/json'},
      ).timeout(timeout);
    } on TimeoutException {
      throw const TwsePriceException('連線逾時，請稍後再試');
    } on Object catch (error) {
      throw TwsePriceException('無法連線到證交所：$error');
    }

    if (response.statusCode != 200) {
      throw TwsePriceException('證交所服務回傳錯誤（${response.statusCode}）');
    }

    late final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on Object {
      throw const TwsePriceException('證交所回傳的資料格式無法解析');
    }

    final Object? rawRows = decoded is Map ? decoded['value'] : decoded;
    if (rawRows is! List) {
      throw const TwsePriceException('證交所回傳資料缺少 value 清單');
    }

    final prices = <String, int>{};
    DateTime? tradeDate;
    for (final rawRow in rawRows) {
      if (rawRow is! Map) continue;
      final symbol = normalizeTwseSymbol(rawRow['Code']?.toString() ?? '');
      final priceText =
          (rawRow['ClosingPrice']?.toString() ?? '').replaceAll(',', '').trim();
      final price = double.tryParse(priceText);
      if (symbol.isNotEmpty && price != null && price >= 0) {
        prices[symbol] = (price * 100).round();
      }
      tradeDate ??= _parseTwseDate(rawRow['Date']?.toString() ?? '');
    }

    if (prices.isEmpty) {
      throw const TwsePriceException('證交所目前沒有可用的收盤價資料');
    }
    return TwseClosingPriceResult(
      pricesCents: Map.unmodifiable(prices),
      tradeDate: tradeDate,
    );
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

String normalizeTwseSymbol(String symbol) {
  var result = symbol.trim().toUpperCase();
  if (result.endsWith('.TW')) {
    result = result.substring(0, result.length - 3);
  }
  return result;
}

DateTime? _parseTwseDate(String value) {
  final digits = value.replaceAll(RegExp(r'\D'), '');
  try {
    if (digits.length == 7) {
      return DateTime(
        int.parse(digits.substring(0, 3)) + 1911,
        int.parse(digits.substring(3, 5)),
        int.parse(digits.substring(5, 7)),
      );
    }
    if (digits.length == 8) {
      return DateTime(
        int.parse(digits.substring(0, 4)),
        int.parse(digits.substring(4, 6)),
        int.parse(digits.substring(6, 8)),
      );
    }
  } on FormatException {
    return null;
  }
  return null;
}
