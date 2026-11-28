import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:file_picker/file_picker.dart';

import 'warehouse_fields.dart';

Future<void> shareWaybill(Map<String, dynamic> dispatch) async {
  await FilePicker.saveFile(
    bytes: await buildWaybillPdf(dispatch),
    fileName: '${dispatch['number']}.pdf',
    mimeType: 'application/pdf',
  );
}

Future<Uint8List> buildWaybillPdf(Map<String, dynamic> dispatch) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/NotoSans-Regular.ttf'),
  );
  final document = pw.Document(
    title: 'Жүкқұжат ${dispatch['number']}',
    author: 'Stroy APP',
  );
  final date = DateTime.tryParse('${dispatch['issued_at']}');
  final dateLabel = date == null
      ? '—'
      : DateFormat('dd.MM.yyyy HH:mm')
            .format(date.toUtc().add(const Duration(hours: 5)));
  pw.Widget signature(String title, String name) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(title, style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 5),
      pw.Text(name, style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 23),
      pw.Divider(),
      pw.Text(
        'Қолы',
        style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
      ),
    ],
  );
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(42),
      theme: pw.ThemeData.withFont(base: font),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          '${context.pageNumber} / ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 9),
        ),
      ),
      build: (_) => [
        pw.Text(
          'Stroy APP',
          style: const pw.TextStyle(fontSize: 12, color: PdfColors.blueGrey700),
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          'Жүкқұжат № ${dispatch['number']}',
          style: const pw.TextStyle(fontSize: 24),
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          'Өтінім № ${dispatch['request_number']}  •  $dateLabel (UTC+5)',
        ),
        pw.Text('Қойма: ${dispatch['warehouse']}'),
        pw.SizedBox(height: 20),
        pw.Text('Баратын жері'),
        pw.SizedBox(height: 15),
        pw.Divider(),
        pw.SizedBox(height: 12),
        pw.Divider(),
        pw.SizedBox(height: 14),
        pw.TableHelper.fromTextArray(
          headers: const ['№', 'Материал атауы', 'Өлшемі', 'Берілген саны'],
          data: records(dispatch['items']).indexed
              .map(
                (entry) => [
                  '${entry.$1 + 1}',
                  '${entry.$2['name']}',
                  '${entry.$2['unit']}',
                  formatAmount(entry.$2['quantity']),
                ],
              )
              .toList(),
          columnWidths: const {
            0: pw.FixedColumnWidth(30),
            1: pw.FlexColumnWidth(3),
            2: pw.FlexColumnWidth(1),
            3: pw.FlexColumnWidth(1.2),
          },
          headerDecoration: const pw.BoxDecoration(
            color: PdfColors.blueGrey100,
          ),
          headerStyle: const pw.TextStyle(fontSize: 10),
          cellStyle: const pw.TextStyle(fontSize: 10),
          cellPadding: const pw.EdgeInsets.all(7),
          cellAlignment: pw.Alignment.centerLeft,
          cellAlignments: const {
            0: pw.Alignment.center,
            3: pw.Alignment.centerRight,
          },
        ),
        pw.SizedBox(height: 24),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: signature(
                'Берген қоймашы',
                '${dispatch['storekeeper'] ?? ''}',
              ),
            ),
            pw.SizedBox(width: 28),
            pw.Expanded(
              child: signature(
                'Жүкті алып кеткен адам',
                'Аты-жөні: ____________________',
              ),
            ),
          ],
        ),
      ],
    ),
  );
  return document.save();
}
