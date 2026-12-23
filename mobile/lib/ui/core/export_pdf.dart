import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../data/models/app_models.dart';
import 'i18n.dart';

String _pdfSafe(String text) {
  final stripped = text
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

String _stripInline(String line) {
  return line
      .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\*([^*]+)\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m.group(1) ?? '');
}

List<pw.Widget> _buildMessageBody(String content, PdfColor emerald) {
  final lines = content.split('\n');
  final widgets = <pw.Widget>[];

  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) {
      widgets.add(pw.SizedBox(height: 4));
      continue;
    }

    if (line.startsWith('### ') || line.startsWith('## ') || line.startsWith('# ')) {
      final heading = _stripInline(line.replaceFirst(RegExp(r'^#{1,3}\s+'), ''));
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 5, bottom: 2),
          child: pw.Text(
            _pdfSafe(heading),
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: emerald,
            ),
          ),
        ),
      );
      continue;
    }

    final isBullet = line.startsWith('- ') || line.startsWith('* ');
    final cleanText = _pdfSafe(_stripInline(isBullet ? line.substring(2) : line));

    if (isBullet) {
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(left: 8, bottom: 2),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                '-  ',
                style: pw.TextStyle(fontSize: 9.8, fontWeight: pw.FontWeight.bold, color: emerald),
              ),
              pw.Expanded(
                child: pw.Text(cleanText, style: const pw.TextStyle(fontSize: 9.8, lineSpacing: 2.4)),
              ),
            ],
          ),
        ),
      );
    } else {
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 2.5),
          child: pw.Text(cleanText, style: const pw.TextStyle(fontSize: 9.8, lineSpacing: 2.4)),
        ),
      );
    }
  }
  return widgets;
}

Future<void> exportThreadAsPdf(
  ConversationThread thread,
  String userName,
  String lang,
) async {
  final isEn = lang == 'en';
  final doc = pw.Document();
  final emerald = PdfColor.fromHex('#0B6E4F');
  final emeraldLight = PdfColor.fromHex('#10B981');
  final blueBrand = PdfColor.fromHex('#0284C7');
  final softBg = PdfColor.fromHex('#F4F6F4');
  final emeraldBg = PdfColor.fromHex('#ECFDF5');

  final dt = DateTime.fromMillisecondsSinceEpoch(
    thread.updatedAt > 0 ? thread.updatedAt : DateTime.now().millisecondsSinceEpoch,
  );
  final dateStr =
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(34, 34, 34, 36),
      header: (ctx) {
        if (ctx.pageNumber == 1) return pw.SizedBox();
        return pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 10),
          padding: const pw.EdgeInsets.only(bottom: 4),
          decoration: pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: emerald, width: 0.7)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                _pdfSafe('CodeNum BJ - ${thread.title}'),
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700),
              ),
              pw.Text(
                dateStr,
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
              ),
            ],
          ),
        );
      },
      footer: (ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10),
        padding: const pw.EdgeInsets.only(top: 5),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300, width: 0.6)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Text(
                _pdfSafe(
                  isEn
                      ? 'General legal information only - does not replace a licensed legal professional.'
                      : "Information juridique generale uniquement - ne remplace pas l'avis d'un professionnel du droit.",
                ),
                style: pw.TextStyle(fontSize: 7.5, fontStyle: pw.FontStyle.italic, color: PdfColors.grey600),
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Text(
              'Page ${ctx.pageNumber} / ${ctx.pagesCount}',
              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: emerald),
            ),
          ],
        ),
      ),
      build: (ctx) => [
        // Bannière exécutive
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(16),
          decoration: pw.BoxDecoration(
            color: emerald,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            border: pw.Border(bottom: pw.BorderSide(color: emeraldLight, width: 3)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'CodeNum BJ',
                style: pw.TextStyle(
                  fontSize: 19,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                _pdfSafe(
                  isEn
                      ? 'Benin Digital & Penal Law AI Assistant - Official Conversation Brief'
                      : 'Assistant Juridique IA (Droit du Numerique & Code Penal du Benin) - Compte Rendu',
                ),
                style: const pw.TextStyle(fontSize: 9.2, color: PdfColors.grey200),
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                _pdfSafe('${isEn ? 'Prepared for' : 'Etabli pour'} : $userName   |   $dateStr'),
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.white),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 10),
        // Encadré Objet
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: pw.BoxDecoration(
            color: softBg,
            border: pw.Border(left: pw.BorderSide(color: emerald, width: 3.5)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                isEn ? 'SUBJECT / CONVERSATION' : 'OBJET DE LA DISCUSSION',
                style: pw.TextStyle(
                  fontSize: 7.5,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey600,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                _pdfSafe(thread.title),
                style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: PdfColors.black),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 12),

        // Messages
        for (final m in thread.messages) ...[
          pw.Container(
            width: double.infinity,
            margin: const pw.EdgeInsets.only(bottom: 10),
            padding: const pw.EdgeInsets.fromLTRB(12, 8, 10, 9),
            decoration: pw.BoxDecoration(
              color: m.role == 'user' ? softBg : PdfColors.white,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
              border: pw.Border(
                left: pw.BorderSide(
                  color: m.role == 'user' ? blueBrand : emerald,
                  width: 3,
                ),
                top: const pw.BorderSide(color: PdfColors.grey200, width: 0.6),
                right: const pw.BorderSide(color: PdfColors.grey200, width: 0.6),
                bottom: const pw.BorderSide(color: PdfColors.grey200, width: 0.6),
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      m.role == 'user'
                          ? (isEn ? 'USER QUESTION' : 'QUESTION UTILISATEUR')
                          : (isEn ? 'CODENUM BJ - LEGAL ANALYSIS' : 'CODENUM BJ - ANALYSE JURIDIQUE'),
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        color: m.role == 'user' ? blueBrand : emerald,
                      ),
                    ),
                    if (m.createdAt != null)
                      pw.Text(
                        () {
                          final mt = DateTime.fromMillisecondsSinceEpoch(m.createdAt!);
                          return '${mt.hour.toString().padLeft(2, '0')}:${mt.minute.toString().padLeft(2, '0')}';
                        }(),
                        style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                      ),
                  ],
                ),
                pw.SizedBox(height: 5),
                ..._buildMessageBody(m.content, emerald),
                if (m.sources.isNotEmpty) ...[
                  pw.SizedBox(height: 6),
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: pw.BoxDecoration(
                      color: emeraldBg,
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                    ),
                    child: pw.Text(
                      _pdfSafe(
                        '${isEn ? 'Legal sources' : 'Sources juridiques'} : ${m.sources.map((s) => s.label).join('  |  ')}',
                      ),
                      style: pw.TextStyle(
                        fontSize: 8.2,
                        fontStyle: pw.FontStyle.italic,
                        color: emerald,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    ),
  );

  final safeName = stripMarkdownForDisplay(thread.title)
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  final fileName = 'codenumbj-${safeName.isEmpty ? 'discussion' : safeName}.pdf';
  await Printing.sharePdf(bytes: await doc.save(), filename: fileName);
}
