import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stroy_app/core/waybill_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('waybill exports many actual dispatch lines with Kazakh text', () async {
    final sample = <String, dynamic>{
      'number': 'JK-101',
      'request_number': 'REQ-1001',
      'issued_at': '2026-11-28T06:15:00.000Z',
      'warehouse': 'Бас қойма',
      'storekeeper': 'Әли Қоймашы',
      'items': List.generate(
        100,
        (index) => {
          'name': index == 0 ? 'Цемент М400' : 'Арматура 12 мм ($index)',
          'unit': index == 0 ? 'қап' : 'метр',
          'quantity': index == 0 ? 15 : index + 0.5,
        },
      ),
    };
    final bytes = await buildWaybillPdf(sample);
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(10000));
    final samplePath = Platform.environment['STROY_PDF_CHECK_OUTPUT'];
    if (samplePath != null) await File(samplePath).writeAsBytes(bytes);
  });
}
