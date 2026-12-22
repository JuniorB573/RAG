import 'package:flutter/material.dart';

import '../../../data/models/app_models.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../chat/chat_view_model.dart';

class LawInfo {
  const LawInfo({
    required this.id,
    required this.badge,
    required this.title,
    required this.subtitle,
  });

  final String id;
  final String badge;
  final String title;
  final String subtitle;
}

List<LawInfo> lawCatalogFor(String lang) {
  final isEn = lang == 'en';
  return [
    LawInfo(
      id: 'CODE-DU-NUMERIQUE',
      badge: isEn ? 'Law 2017-20' : 'Loi 2017-20',
      title: isEn
          ? 'Digital Code of the Republic of Benin'
          : 'Code du numérique en République du Bénin',
      subtitle: isEn
          ? 'Networks, personal data, cybercrime, electronic records'
          : 'Réseaux, données personnelles, cybercriminalité, écrits électroniques',
    ),
    LawInfo(
      id: 'LOI-2020-35-CODE-NUMERIQUE',
      badge: isEn ? 'Law 2020-35' : 'Loi 2020-35',
      title: isEn
          ? 'Law Amending the Digital Code'
          : 'Loi modifiant le Code du numérique',
      subtitle: isEn
          ? 'ARCEP & APDP reform and transitional provisions (2021)'
          : 'Réforme de l’ARCEP, de l’APDP et dispositions transitoires (2021)',
    ),
    LawInfo(
      id: 'le-nouveau-code-penal-2018',
      badge: isEn ? 'Law 2018-16' : 'Loi 2018-16',
      title: isEn
          ? 'Penal Code of the Republic of Benin'
          : 'Code pénal en République du Bénin',
      subtitle: isEn
          ? 'General offenses, privacy and computer crimes'
          : 'Infractions générales, vie privée et infractions informatiques',
    ),
  ];
}

class LawLibraryView extends StatefulWidget {
  const LawLibraryView({
    super.key,
    required this.chatViewModel,
    required this.lang,
    required this.canAsk,
    required this.onAskArticle,
  });

  final ChatViewModel chatViewModel;
  final String lang;
  final bool canAsk;
  final void Function(LawInfo law, SourceItem article) onAskArticle;

  @override
  State<LawLibraryView> createState() => _LawLibraryViewState();
}

class _LawLibraryViewState extends State<LawLibraryView> {
  String _selectedLawId = 'LOI-2020-35-CODE-NUMERIQUE';
  List<SourceItem> _articles = [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadLaw(_selectedLawId);
  }

  Future<void> _loadLaw(String id) async {
    setState(() {
      _selectedLawId = id;
      _loading = true;
    });
    final list = await widget.chatViewModel.getArticlesForLaw(id);
    if (!mounted) return;
    setState(() {
      _articles = list;
      _loading = false;
    });
  }

  void _openArticleReader(LawInfo law, SourceItem item) {
    final t = AppStrings.of(widget.lang);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        builder: (_, ctrl) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${law.badge} — ${item.label}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.emeraldLight,
                      ),
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald),
                    onPressed: widget.canAsk
                        ? () {
                            Navigator.pop(ctx);
                            widget.onAskArticle(law, item);
                          }
                        : null,
                    child: Text(t.explainBtn, style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              if (item.ctx.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(item.ctx, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
              const Divider(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  controller: ctrl,
                  child: SelectableText(
                    item.text,
                    style: const TextStyle(fontSize: 14.5, height: 1.55),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(widget.lang);
    final catalog = lawCatalogFor(widget.lang);
    final law = catalog.firstWhere((l) => l.id == _selectedLawId);
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _articles.take(100).toList()
        : _articles
            .where((a) =>
                (a.article ?? '').toLowerCase().contains(q) ||
                a.text.toLowerCase().contains(q) ||
                a.ctx.toLowerCase().contains(q))
            .take(100)
            .toList();

    return Column(
      children: [
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            itemCount: catalog.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final item = catalog[i];
              final active = item.id == _selectedLawId;
              return GestureDetector(
                onTap: () => _loadLaw(item.id),
                child: Container(
                  width: 230,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: active
                        ? AppTheme.emerald.withValues(alpha: 0.16)
                        : Theme.of(context).cardTheme.color,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: active ? AppTheme.emerald : Colors.grey.withValues(alpha: 0.25),
                      width: active ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.badge,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.emeraldLight,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: TextField(
            textCapitalization: TextCapitalization.sentences,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: t.searchHint(law.badge),
              prefixIcon: const Icon(Icons.search),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Text(
                t.articlesShown(filtered.length, _articles.length),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final art = filtered[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          title: Text(
                            art.label,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: AppTheme.emeraldLight,
                            ),
                          ),
                          subtitle: Text(
                            art.text.replaceAll('\n', ' '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _openArticleReader(law, art),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
