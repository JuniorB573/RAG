import 'package:flutter/material.dart';

/// Affiche proprement du Markdown (titres ###, gras **...**, italique *...*, puces -)
/// sans jamais laisser apparaître d'astérisques bruts à l'écran.
class CleanMarkdownText extends StatelessWidget {
  const CleanMarkdownText({
    super.key,
    required this.text,
    this.baseStyle,
    this.accentColor = const Color(0xFF10B981),
  });

  final String text;
  final TextStyle? baseStyle;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final defaultStyle = baseStyle ??
        Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 14.5, height: 1.55) ??
        const TextStyle(fontSize: 14.5, height: 1.55);

    final lines = text.split('\n');
    final widgets = <Widget>[];

    for (final rawLine in lines) {
      final line = rawLine.trimRight();
      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      if (line.startsWith('### ') || line.startsWith('## ') || line.startsWith('# ')) {
        final heading = line.replaceFirst(RegExp(r'^#{1,3}\s+'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: SelectableText(
              heading.replaceAll('**', ''),
              style: defaultStyle.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: (defaultStyle.fontSize ?? 14.5) + 1.5,
                color: accentColor,
              ),
            ),
          ),
        );
        continue;
      }

      final isBullet = line.trimLeft().startsWith('- ') || line.trimLeft().startsWith('* ');
      final content = isBullet ? line.trimLeft().substring(2) : line;
      final spans = _parseInlineSpans(content, defaultStyle);

      if (isBullet) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: defaultStyle.copyWith(color: accentColor, fontWeight: FontWeight.bold)),
                Expanded(child: SelectableText.rich(TextSpan(children: spans, style: defaultStyle))),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: SelectableText.rich(TextSpan(children: spans, style: defaultStyle)),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  List<TextSpan> _parseInlineSpans(String input, TextStyle base) {
    final spans = <TextSpan>[];
    final regex = RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*)');
    var last = 0;

    for (final m in regex.allMatches(input)) {
      if (m.start > last) {
        spans.add(TextSpan(text: input.substring(last, m.start)));
      }
      final token = m.group(0)!;
      if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: base.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (token.startsWith('*') && token.endsWith('*')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: base.copyWith(fontStyle: FontStyle.italic, color: Colors.grey),
          ),
        );
      }
      last = m.end;
    }
    if (last < input.length) {
      spans.add(TextSpan(text: input.substring(last)));
    }
    return spans;
  }
}
