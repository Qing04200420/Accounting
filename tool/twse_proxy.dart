import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

const _upstream =
    'https://openapi.twse.com.tw/v1/exchangeReport/STOCK_DAY_AVG_ALL';
const _cacheDuration = Duration(minutes: 30);

Future<void> main(List<String> arguments) async {
  final port = arguments.isEmpty ? 8787 : int.parse(arguments.first);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  List<int>? cachedBody;
  DateTime? cachedAt;

  stdout.writeln('TWSE Web proxy: http://localhost:$port/twse/closing-prices');
  stdout.writeln('按 Ctrl+C 可停止服務。');

  await for (final request in server) {
    final response = request.response;
    response.headers
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Methods', 'GET, OPTIONS')
      ..set('Access-Control-Allow-Headers', 'Accept, Content-Type');

    if (request.method == 'OPTIONS') {
      response.statusCode = HttpStatus.noContent;
      await response.close();
      continue;
    }
    if (request.method != 'GET' || request.uri.path != '/twse/closing-prices') {
      response.statusCode = HttpStatus.notFound;
      response.write('Not found');
      await response.close();
      continue;
    }

    try {
      final now = DateTime.now();
      if (cachedBody == null ||
          cachedAt == null ||
          now.difference(cachedAt) >= _cacheDuration) {
        final upstream = await http.get(Uri.parse(_upstream), headers: const {
          'Accept': 'application/json',
        }).timeout(const Duration(seconds: 30));
        if (upstream.statusCode != HttpStatus.ok) {
          throw HttpException('TWSE HTTP ${upstream.statusCode}');
        }
        cachedBody = upstream.bodyBytes;
        cachedAt = now;
      }
      response.headers.contentType = ContentType.json;
      response.headers.set('Cache-Control', 'no-store');
      response.add(cachedBody);
    } on Object catch (error) {
      response.statusCode = HttpStatus.badGateway;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode({'error': error.toString()}));
    }
    await response.close();
  }
}
