import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../services/quotes.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

class QuotesScreen extends StatelessWidget {
  const QuotesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tabs = ['Today', 'Saved', ...quoteCategories, 'Mine'];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Quotes'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: kOrange,
            labelColor: kOrange,
            unselectedLabelColor: kMuted,
            tabs: [for (final t in tabs) Tab(text: t[0].toUpperCase() + t.substring(1))],
          ),
        ),
        floatingActionButton: FloatingActionButton(onPressed: () => editQuote(context, null), child: const Icon(Icons.add)),
        body: Live<List<Quote>>(
          load: () => db.allQuotes(),
          builder: (context, all) => TabBarView(children: [
            _TodayTab(all: all),
            _QuoteList(all.where((q) => q.favorite).toList(), empty: 'Tap ♥ on a quote to save it here.'),
            for (final c in quoteCategories) _QuoteList(all.where((q) => q.category == c).toList()),
            _QuoteList(all.where((q) => q.custom).toList(), empty: 'Add your own quotes with +'),
          ]),
        ),
      ),
    );
  }
}

class _TodayTab extends StatefulWidget {
  const _TodayTab({required this.all});
  final List<Quote> all;

  @override
  State<_TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends State<_TodayTab> {
  int? _id;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Quote?>(
      future: db.quoteOfDay(todayKey()),
      builder: (context, snap) {
        Quote? q = snap.data;
        if (_id != null) {
          final match = widget.all.where((x) => x.id == _id);
          if (match.isNotEmpty) q = match.first;
        }
        if (q == null) return const SizedBox.shrink();
        final quote = q;
        return ListView(padding: const EdgeInsets.all(18), children: [
          const SizedBox(height: 20),
          AppCard(
            color: const Color(0xFF2A211B),
            padding: const EdgeInsets.all(22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Pill(quote.category),
              const SizedBox(height: 16),
              Text('“${quote.body}”', style: const TextStyle(fontSize: 22, height: 1.4, fontStyle: FontStyle.italic)),
              const SizedBox(height: 14),
              Text('— ${quote.author}', style: const TextStyle(color: kMuted)),
            ]),
          ),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            OutlinedButton.icon(
              icon: Icon(quote.favorite ? Icons.favorite : Icons.favorite_border, color: quote.favorite ? kRed : null),
              label: Text(quote.favorite ? 'Saved' : 'Save'),
              onPressed: () {
                setState(() => _id = quote.id);
                db.toggleFavorite(quote);
              },
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              icon: const Icon(Icons.shuffle),
              label: const Text('Shuffle'),
              onPressed: () async {
                final r = await db.randomQuote(excludeId: quote.id);
                if (r != null) setState(() => _id = r.id);
              },
            ),
          ]),
        ]);
      },
    );
  }
}

class _QuoteList extends StatelessWidget {
  const _QuoteList(this.quotes, {this.empty = 'No quotes here.'});
  final List<Quote> quotes;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (quotes.isEmpty) return EmptyState(empty, icon: '💬');
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
      itemCount: quotes.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final q = quotes[i];
        return AppCard(
          onTap: q.custom ? () => editQuote(context, q) : null,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(q.body, style: const TextStyle(height: 1.35)),
                const SizedBox(height: 6),
                Text('${q.author.isEmpty ? 'Unknown' : q.author} · ${q.category}', style: const TextStyle(color: kMuted, fontSize: 12)),
              ]),
            ),
            IconButton(
              icon: Icon(q.favorite ? Icons.favorite : Icons.favorite_border, color: q.favorite ? kRed : kMuted, size: 20),
              onPressed: () => db.toggleFavorite(q),
            ),
          ]),
        );
      },
    );
  }
}

Future<void> editQuote(BuildContext context, Quote? q) async {
  final body = TextEditingController(text: q?.body ?? '');
  final author = TextEditingController(text: q?.author ?? '');
  var cat = q?.category ?? 'mindset';
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(q == null ? 'Add your quote' : 'Edit quote'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: body, autofocus: true, minLines: 2, maxLines: 6, decoration: const InputDecoration(hintText: 'Quote')),
            const SizedBox(height: 10),
            TextField(controller: author, decoration: const InputDecoration(hintText: 'Author (optional)')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: cat,
              items: [for (final c in quoteCategories) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) => setS(() => cat = v ?? cat),
              decoration: const InputDecoration(labelText: 'Category'),
            ),
          ]),
        ),
        actions: [
          if (q != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Delete', style: TextStyle(color: kRed))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (r == 'delete' && q != null) {
    await (db.delete(db.quotes)..where((x) => x.id.equals(q.id))).go();
  } else if (r == 'save' && body.text.trim().isNotEmpty) {
    final c = QuotesCompanion(body: Value(body.text.trim()), author: Value(author.text.trim()), category: Value(cat), custom: const Value(true));
    if (q == null) {
      await db.into(db.quotes).insert(c);
    } else {
      await (db.update(db.quotes)..where((x) => x.id.equals(q.id))).write(c);
    }
  }
}
