import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../data/models/app_models.dart';
import 'i18n.dart';

String _pdfSafe(String text) {
  final stripped = stripMarkdownForDisplay(text)
      .replaceAll('’', "'")
      .replaceAll('‘', "'")
      .replaceAll('“', '"')
      .replaceAll('”', '"')
      .replaceAll('«', '"')
      .replaceAll('»', '"')
      .replaceAll('—', '-')
      .replaceAll('–', '-')
      .replaceAll('•', '-')
      .replaceAll('…', '...')
      .replaceAll('œ', 'oe')
      .replaceAll('Œ', 'OE')
      .replaceAll('€', 'EUR');
  final sb = StringBuffer();
  for (final rune in stripped.runes) {
    if ((rune >= 0x20 && rune <= 0xff) || rune == 0x0a) {
      sb.writeCharCode(rune);
    } else {
      sb.write(' ');
    }
  }
  return sb.toString();
}

Future<void> exportThreadAsPdf(
  ConversationThread thread,
  String userName,
  String lang,
) async {
  final isEn = lang == 'en';
  final doc = pw.Document();
  final dt = DateTime.fromMillisecondsSinceEpoch(
    thread.updatedAt > 0 ? thread.updatedAt : DateTime.now().millisecondsSinceEpoch,
  );
  final dateStr =
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (ctx) => [
        pw.Text(
          'CodeNum BJ',
          style: pw.TextStyle(
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
            color: PdfColor.fromHex('#0B6E4F'),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          _pdfSafe(
            isEn
                ? 'Benin Digital Law AI Assistant - Exported conversation'
                : 'Assistant juridique du Bénin - Discussion exportée',
          ),
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          _pdfSafe(thread.title),
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          _pdfSafe('$userName  |  $dateStr'),
          style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey600),
        ),
        pw.Divider(height: 18, thickness: 0.7),
        for (final m in thread.messages) ...[
          pw.SizedBox(height: 6),
          pw.Text(
            m.role == 'user' ? (isEn ? 'You' : 'Vous') : 'CodeNum BJ',
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: m.role == 'user'
                  ? PdfColors.blueGrey800
                  : PdfColor.fromHex('#0B6E4F'),
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            _pdfSafe(m.content),
            style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3),
          ),
          if (m.sources.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              _pdfSafe('Sources : ${m.sources.map((s) => s.label).join(' | ')}'),
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ],
          pw.SizedBox(height: 8),
        ],
      ],
    ),
  );

  final safeName = thread.title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  final fileName = 'codenumbj-${safeName.isEmpty ? 'discussion' : safeName}.pdf';
  await Printing.sharePdf(bytes: await doc.save(), filename: fileName);
}
