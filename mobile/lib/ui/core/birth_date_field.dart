import 'package:flutter/material.dart';

class BirthDateField extends StatelessWidget {
  const BirthDateField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.lang,
    required this.label,
  });

  final String value; // YYYY-MM-DD or ''
  final ValueChanged<String> onChanged;
  final String lang;
  final String label;

  static const _monthsFr = [
    'Janvier',
    'Février',
    'Mars',
    'Avril',
    'Mai',
    'Juin',
    'Juillet',
    'Août',
    'Septembre',
    'Octobre',
    'Novembre',
    'Décembre',
  ];

  static const _monthsEn = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  Widget build(BuildContext context) {
    final isEn = lang == 'en';
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value.trim());
    var year = match?.group(1);
    var month = match?.group(2);
    var day = match?.group(3);

    final nowYear = DateTime.now().year;
    final years = [for (var y = nowYear; y >= 1920; y--) y.toString()];

    final yInt = int.tryParse(year ?? '') ?? 2000;
    final mInt = int.tryParse(month ?? '') ?? 1;
    final maxDays = DateTime(yInt, mInt + 1, 0).day;
    final days = [for (var d = 1; d <= maxDays; d++) d.toString().padLeft(2, '0')];
    if (day != null && int.parse(day) > maxDays) {
      day = maxDays.toString().padLeft(2, '0');
    }

    final months = isEn ? _monthsEn : _monthsFr;

    void emit({String? y, String? m, String? d}) {
      final ny = y ?? year ?? (nowYear - 20).toString();
      final nm = m ?? month ?? '01';
      final ndRaw = int.tryParse(d ?? day ?? '01') ?? 1;
      final limit = DateTime(int.parse(ny), int.parse(nm) + 1, 0).day;
      final nd = (ndRaw > limit ? limit : ndRaw).toString().padLeft(2, '0');
      onChanged('$ny-$nm-$nd');
    }

    final menuBg = Theme.of(context).colorScheme.surface;
    final itemStyle = TextStyle(
      fontSize: 12.5,
      color: Theme.of(context).colorScheme.onSurface,
    );

    final dayDrop = DropdownButtonFormField<String>(
      initialValue: day,
      isExpanded: true,
      isDense: true,
      iconSize: 18,
      dropdownColor: menuBg,
      style: itemStyle,
      decoration: InputDecoration(
        hintText: isEn ? 'Day' : 'Jour',
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      ),
      items: [
        for (final d in days)
          DropdownMenuItem(value: d, child: Text('${int.parse(d)}', style: itemStyle)),
      ],
      onChanged: (v) {
        if (v != null) emit(d: v);
      },
      validator: (v) => (v == null || v.isEmpty) ? 'Req.' : null,
    );

    final monthDrop = DropdownButtonFormField<String>(
      initialValue: month,
      isExpanded: true,
      isDense: true,
      iconSize: 18,
      dropdownColor: menuBg,
      style: itemStyle,
      decoration: InputDecoration(
        hintText: isEn ? 'Month' : 'Mois',
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      ),
      items: [
        for (var i = 0; i < months.length; i++)
          DropdownMenuItem(
            value: (i + 1).toString().padLeft(2, '0'),
            child: Text(months[i], overflow: TextOverflow.ellipsis, style: itemStyle),
          ),
      ],
      onChanged: (v) {
        if (v != null) emit(m: v);
      },
      validator: (v) => (v == null || v.isEmpty) ? 'Req.' : null,
    );

    final yearDrop = DropdownButtonFormField<String>(
      initialValue: years.contains(year) ? year : null,
      isExpanded: true,
      isDense: true,
      iconSize: 18,
      dropdownColor: menuBg,
      style: itemStyle,
      decoration: InputDecoration(
        hintText: isEn ? 'Year' : 'Année',
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      ),
      items: [
        for (final y in years)
          DropdownMenuItem(value: y, child: Text(y, style: itemStyle)),
      ],
      onChanged: (v) {
        if (v != null) emit(y: v);
      },
      validator: (v) => (v == null || v.isEmpty) ? 'Req.' : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 6),
        Row(
          children: isEn
              ? [
                  Expanded(flex: 4, child: monthDrop),
                  const SizedBox(width: 6),
                  Expanded(flex: 3, child: dayDrop),
                  const SizedBox(width: 6),
                  Expanded(flex: 4, child: yearDrop),
                ]
              : [
                  Expanded(flex: 3, child: dayDrop),
                  const SizedBox(width: 6),
                  Expanded(flex: 4, child: monthDrop),
                  const SizedBox(width: 6),
                  Expanded(flex: 4, child: yearDrop),
                ],
        ),
      ],
    );
  }
}
