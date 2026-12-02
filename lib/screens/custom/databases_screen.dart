import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, OrderingTerm;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';
import '../today/today_screen.dart' show pickAndStoreImage;

const fieldTypes = ['text', 'number', 'date', 'status', 'checkbox', 'select'];
const defaultStatus = ['Not started', 'In progress', 'Done'];

class DbField {
  DbField(this.name, this.type, [List<String>? options]) : options = options ?? [];
  String name;
  String type;
  List<String> options;

  Map<String, dynamic> toJson() => {'name': name, 'type': type, 'options': options};
  static DbField fromJson(Map<String, dynamic> j) =>
      DbField(j['name'] as String, j['type'] as String, ((j['options'] ?? []) as List).map((e) => e.toString()).toList());
}

List<DbField> parseFields(String json) {
  try {
    return (jsonDecode(json) as List).map((e) => DbField.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  } catch (_) {
    return [];
  }
}

Map<String, dynamic> parseValues(String json) {
  try {
    return Map<String, dynamic>.from(jsonDecode(json) as Map);
  } catch (_) {
    return {};
  }
}

List<Map<String, dynamic>> parseChecklist(String json) {
  try {
    return (jsonDecode(json) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return [];
  }
}

String displayValue(DbField f, dynamic v) {
  if (v == null || v == '') return '';
  switch (f.type) {
    case 'date':
      return v is int ? fmtDay(v, 'd MMM yyyy') : '';
    case 'checkbox':
      return v == true ? '☑' : '☐';
    default:
      return '$v';
  }
}

class DatabasesScreen extends StatelessWidget {
  const DatabasesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Databases')),
      floatingActionButton: FloatingActionButton(onPressed: () => _create(context), child: const Icon(Icons.add)),
      body: Live<List<CustomDb>>(
        load: () => db.select(db.customDbs).get(),
        builder: (context, list) => list.isEmpty
            ? const EmptyState('Create your own tracker, like a reading list, workout log or movie list.\nTap + to start.', icon: '🗂️')
            : ListView(padding: const EdgeInsets.all(14), children: [
                for (final d in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      onTap: () => go(context, DatabaseScreen(dbId: d.id)),
                      child: Row(children: [
                        Text(d.icon, style: const TextStyle(fontSize: 26)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            Text('${parseFields(d.fieldsJson).length} fields', style: const TextStyle(color: kMuted, fontSize: 12)),
                          ]),
                        ),
                        const Icon(Icons.chevron_right),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final name = await promptText(context, 'New database', hint: 'e.g. Books to read');
    if (name == null || name.isEmpty) return;
    final fields = [
      DbField('Status', 'status', [...defaultStatus]),
      DbField('Date', 'date'),
    ];
    final id = await db.into(db.customDbs).insert(CustomDbsCompanion.insert(name: name, fieldsJson: Value(jsonEncode(fields.map((f) => f.toJson()).toList()))));
    if (context.mounted) go(context, DatabaseScreen(dbId: id));
  }
}

enum _DbView { list, table, board }

class _DbData {
  _DbData(this.db, this.entries, this.templates);
  final CustomDb? db;
  final List<DbEntry> entries;
  final List<PageTemplate> templates;
}

class DatabaseScreen extends StatefulWidget {
  const DatabaseScreen({super.key, required this.dbId});
  final int dbId;

  @override
  State<DatabaseScreen> createState() => _DatabaseScreenState();
}

class _DatabaseScreenState extends State<DatabaseScreen> {
  _DbView _view = _DbView.list;

  Future<_DbData> _load() async => _DbData(
        await (db.select(db.customDbs)..where((d) => d.id.equals(widget.dbId))).getSingleOrNull(),
        await (db.select(db.entries)
              ..where((e) => e.dbId.equals(widget.dbId))
              ..orderBy([(e) => OrderingTerm.desc(e.updatedAt)]))
            .get(),
        await (db.select(db.templates)..where((t) => t.dbId.equals(widget.dbId))).get(),
      );

  @override
  Widget build(BuildContext context) {
    return Live<_DbData>(
      load: _load,
      builder: (context, d) {
        final cdb = d.db;
        if (cdb == null) return Scaffold(appBar: AppBar(), body: const EmptyState('Not found'));
        final fields = parseFields(cdb.fieldsJson);
        return Scaffold(
          appBar: AppBar(
            title: Text('${cdb.icon} ${cdb.name}'),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'fields') {
                    await go(context, FieldsEditorScreen(cdb: cdb));
                  } else if (v == 'rename') {
                    final n = await promptText(context, 'Rename database', initial: cdb.name);
                    if (n != null && n.isNotEmpty) await (db.update(db.customDbs)..where((x) => x.id.equals(cdb.id))).write(CustomDbsCompanion(name: Value(n)));
                  } else if (v == 'icon') {
                    final e = await pickEmoji(context);
                    if (e != null) await (db.update(db.customDbs)..where((x) => x.id.equals(cdb.id))).write(CustomDbsCompanion(icon: Value(e)));
                  } else if (v == 'templates') {
                    await go(context, TemplatesScreen(templates: d.templates, cdb: cdb));
                  } else if (v == 'delete' && await confirm(context, 'Delete "${cdb.name}" and all its entries?')) {
                    await (db.delete(db.entries)..where((x) => x.dbId.equals(cdb.id))).go();
                    await (db.delete(db.templates)..where((x) => x.dbId.equals(cdb.id))).go();
                    await (db.delete(db.customDbs)..where((x) => x.id.equals(cdb.id))).go();
                    if (context.mounted) Navigator.pop(context);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'fields', child: Text('Edit fields')),
                  PopupMenuItem(value: 'templates', child: Text('Templates')),
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'icon', child: Text('Change icon')),
                  PopupMenuItem(value: 'delete', child: Text('Delete database')),
                ],
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: () async {
              PageTemplate? tpl;
              if (d.templates.isNotEmpty) {
                final pick = await showModalBottomSheet<int>(
                  context: context,
                  builder: (ctx) => SafeArea(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      ListTile(leading: const Icon(Icons.note_add_outlined), title: const Text('Blank page'), onTap: () => Navigator.pop(ctx, -1)),
                      for (final t in d.templates)
                        ListTile(leading: Text(t.icon, style: const TextStyle(fontSize: 20)), title: Text('From template: ${t.name}'), onTap: () => Navigator.pop(ctx, t.id)),
                    ]),
                  ),
                );
                if (pick == null) return;
                if (pick != -1) tpl = d.templates.firstWhere((t) => t.id == pick);
              }
              if (context.mounted) go(context, EntryScreen(cdb: cdb, template: tpl));
            },
            child: const Icon(Icons.add),
          ),
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: SegmentedButton<_DbView>(
                segments: const [
                  ButtonSegment(value: _DbView.list, icon: Icon(Icons.view_list, size: 18), label: Text('List')),
                  ButtonSegment(value: _DbView.table, icon: Icon(Icons.table_chart_outlined, size: 18), label: Text('Table')),
                  ButtonSegment(value: _DbView.board, icon: Icon(Icons.view_kanban_outlined, size: 18), label: Text('Board')),
                ],
                selected: {_view},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _view = s.first),
              ),
            ),
            Expanded(
              child: d.entries.isEmpty
                  ? const EmptyState('No entries yet. Tap + to add one.', icon: '📄')
                  : switch (_view) {
                      _DbView.list => _ListView(cdb: cdb, fields: fields, entries: d.entries),
                      _DbView.table => _TableView(cdb: cdb, fields: fields, entries: d.entries),
                      _DbView.board => _BoardView(cdb: cdb, fields: fields, entries: d.entries),
                    },
            ),
          ]),
        );
      },
    );
  }
}

class _ListView extends StatelessWidget {
  const _ListView({required this.cdb, required this.fields, required this.entries});
  final CustomDb cdb;
  final List<DbField> fields;
  final List<DbEntry> entries;

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 100), children: [
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            onTap: () => go(context, EntryScreen(cdb: cdb, entry: e)),
            child: Row(children: [
              Text(e.icon, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.title.isEmpty ? 'Untitled' : e.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Builder(builder: (_) {
                    final vals = parseValues(e.valuesJson);
                    final parts = [for (final f in fields) if (displayValue(f, vals[f.name]).isNotEmpty) '${f.name}: ${displayValue(f, vals[f.name])}'];
                    return parts.isEmpty ? const SizedBox.shrink() : Text(parts.join(' · '), style: const TextStyle(color: kMuted, fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis);
                  }),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }
}

class _TableView extends StatelessWidget {
  const _TableView({required this.cdb, required this.fields, required this.entries});
  final CustomDb cdb;
  final List<DbField> fields;
  final List<DbEntry> entries;

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.only(bottom: 100), children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: [const DataColumn(label: Text('Title')), for (final f in fields) DataColumn(label: Text(f.name))],
          rows: [
            for (final e in entries)
              DataRow(
                onSelectChanged: (_) => go(context, EntryScreen(cdb: cdb, entry: e)),
                cells: [
                  DataCell(Text('${e.icon} ${e.title.isEmpty ? 'Untitled' : e.title}')),
                  for (final f in fields) DataCell(Text(displayValue(f, parseValues(e.valuesJson)[f.name]))),
                ],
              ),
          ],
        ),
      ),
    ]);
  }
}

class _BoardView extends StatelessWidget {
  const _BoardView({required this.cdb, required this.fields, required this.entries});
  final CustomDb cdb;
  final List<DbField> fields;
  final List<DbEntry> entries;

  @override
  Widget build(BuildContext context) {
    final groupField = fields.where((f) => f.type == 'status' || f.type == 'select').cast<DbField?>().firstOrNull;
    if (groupField == null) return const EmptyState('Add a Status or Select field to use the board view.', icon: '🧩');
    final cols = groupField.options.isEmpty ? [...defaultStatus] : groupField.options;
    final all = [...cols, ''];
    return ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(14, 10, 14, 100), children: [
      for (final c in all)
        Builder(builder: (context) {
          final items = entries.where((e) {
            final v = '${parseValues(e.valuesJson)[groupField.name] ?? ''}';
            return c.isEmpty ? !cols.contains(v) : v == c;
          }).toList();
          if (c.isEmpty && items.isEmpty) return const SizedBox.shrink();
          return Container(
            width: 250,
            margin: const EdgeInsets.only(right: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.only(left: 4, bottom: 8), child: Text('${c.isEmpty ? 'No value' : c} · ${items.length}', style: const TextStyle(fontWeight: FontWeight.w700))),
              Expanded(
                child: ListView(children: [
                  for (final e in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        onTap: () => go(context, EntryScreen(cdb: cdb, entry: e)),
                        child: Row(children: [
                          Text(e.icon),
                          const SizedBox(width: 8),
                          Expanded(child: Text(e.title.isEmpty ? 'Untitled' : e.title)),
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert, size: 18),
                            onSelected: (v) async {
                              final vals = parseValues(e.valuesJson)..[groupField.name] = v;
                              await (db.update(db.entries)..where((x) => x.id.equals(e.id)))
                                  .write(EntriesCompanion(valuesJson: Value(jsonEncode(vals)), updatedAt: Value(DateTime.now())));
                            },
                            itemBuilder: (_) => [for (final o in cols) PopupMenuItem(value: o, child: Text('Move to $o'))],
                          ),
                        ]),
                      ),
                    ),
                ]),
              ),
            ]),
          );
        }),
    ]);
  }
}

// -------------------------------------------------------------- entry page --

class EntryScreen extends StatefulWidget {
  const EntryScreen({super.key, required this.cdb, this.entry, this.template});
  final CustomDb cdb;
  final DbEntry? entry;
  final PageTemplate? template;

  @override
  State<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends State<EntryScreen> {
  late final List<DbField> _fields = parseFields(widget.cdb.fieldsJson);
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late Map<String, dynamic> _values;
  late List<Map<String, dynamic>> _checklist;
  late String _icon;
  String? _cover;
  final Map<String, TextEditingController> _ctrls = {};

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    final t = widget.template;
    _title = TextEditingController(text: e?.title ?? t?.name ?? '');
    _notes = TextEditingController(text: e?.notes ?? t?.notes ?? '');
    _values = parseValues(e?.valuesJson ?? t?.valuesJson ?? '{}');
    _checklist = parseChecklist(e?.checklistJson ?? t?.checklistJson ?? '[]');
    if (t != null && e == null) {
      for (final c in _checklist) {
        c['done'] = false;
      }
    }
    _icon = e?.icon ?? t?.icon ?? widget.cdb.icon;
    _cover = e?.cover;
    for (final f in _fields.where((f) => f.type == 'text' || f.type == 'number')) {
      _ctrls[f.name] = TextEditingController(text: '${_values[f.name] ?? ''}');
    }
  }

  Map<String, dynamic> _collect() {
    final v = {..._values};
    for (final f in _fields) {
      final c = _ctrls[f.name];
      if (c == null) continue;
      v[f.name] = f.type == 'number' ? (num.tryParse(c.text) ?? '') : c.text;
    }
    return v;
  }

  Future<void> _save() async {
    final c = EntriesCompanion(
      dbId: Value(widget.cdb.id),
      title: Value(_title.text.trim()),
      icon: Value(_icon),
      cover: Value(_cover),
      valuesJson: Value(jsonEncode(_collect())),
      notes: Value(_notes.text),
      checklistJson: Value(jsonEncode(_checklist)),
      updatedAt: Value(DateTime.now()),
    );
    if (widget.entry == null) {
      await db.into(db.entries).insert(c);
    } else {
      await (db.update(db.entries)..where((x) => x.id.equals(widget.entry!.id))).write(c);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _saveAsTemplate() async {
    final name = await promptText(context, 'Template name', initial: _title.text.trim().isEmpty ? 'Template' : _title.text.trim());
    if (name == null || name.isEmpty) return;
    await db.into(db.templates).insert(TemplatesCompanion.insert(
          dbId: Value(widget.cdb.id),
          name: name,
          icon: Value(_icon),
          valuesJson: Value(jsonEncode(_collect())),
          notes: Value(_notes.text),
          checklistJson: Value(jsonEncode(_checklist)),
        ));
    if (mounted) toast(context, 'Template saved');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry == null ? 'New page' : 'Page'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'template') {
                await _saveAsTemplate();
              } else if (v == 'delete' && widget.entry != null && await confirm(context, 'Delete this page?')) {
                await (db.delete(db.entries)..where((x) => x.id.equals(widget.entry!.id))).go();
                if (mounted) Navigator.pop(context);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'template', child: Text('Save as template')),
              if (widget.entry != null) const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_cover != null && File(_cover!).existsSync())
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(_cover!), height: 140, fit: BoxFit.cover)),
        Row(children: [
          TextButton.icon(
            icon: const Icon(Icons.image_outlined, size: 18),
            label: Text(_cover == null ? 'Add cover' : 'Change cover'),
            onPressed: () async {
              final p = await pickAndStoreImage('cover');
              if (p != null) setState(() => _cover = p);
            },
          ),
          if (_cover != null) TextButton(onPressed: () => setState(() => _cover = null), child: const Text('Remove')),
        ]),
        Row(children: [
          GestureDetector(
            onTap: () async {
              final e = await pickEmoji(context);
              if (e != null) setState(() => _icon = e);
            },
            child: Text(_icon, style: const TextStyle(fontSize: 36)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Untitled', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
            ),
          ),
        ]),
        const Divider(),
        for (final f in _fields) _fieldEditor(f),
        const FieldLabel('CHECKLIST'),
        for (var i = 0; i < _checklist.length; i++)
          Row(children: [
            Checkbox(value: _checklist[i]['done'] == true, onChanged: (v) => setState(() => _checklist[i]['done'] = v == true)),
            Expanded(child: Text('${_checklist[i]['t']}', style: TextStyle(decoration: _checklist[i]['done'] == true ? TextDecoration.lineThrough : null))),
            IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _checklist.removeAt(i))),
          ]),
        TextButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Add item'),
          onPressed: () async {
            final t = await promptText(context, 'Checklist item');
            if (t != null && t.isNotEmpty) setState(() => _checklist.add({'t': t, 'done': false}));
          },
        ),
        const FieldLabel('NOTES'),
        TextField(controller: _notes, minLines: 5, maxLines: 20, decoration: const InputDecoration(hintText: 'Write anything…')),
        const SizedBox(height: 40),
      ]),
    );
  }

  Widget _fieldEditor(DbField f) {
    Widget body;
    switch (f.type) {
      case 'text':
      case 'number':
        body = TextField(
          controller: _ctrls[f.name],
          keyboardType: f.type == 'number' ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          decoration: const InputDecoration(isDense: true),
        );
      case 'date':
        final v = _values[f.name];
        body = Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.event, size: 18),
            label: Text(v is int ? fmtDay(v, 'd MMM yyyy') : 'Pick date'),
            onPressed: () async {
              final d = await pickDay(context, initial: v is int ? v : null);
              if (d != null) setState(() => _values[f.name] = d);
            },
          ),
        );
      case 'checkbox':
        body = Align(alignment: Alignment.centerLeft, child: Checkbox(value: _values[f.name] == true, onChanged: (v) => setState(() => _values[f.name] = v == true)));
      default: // status | select
        final opts = f.options.isEmpty ? [...defaultStatus] : f.options;
        body = Wrap(spacing: 8, children: [
          for (final o in opts)
            ChoiceChip(
              label: Text(o),
              selected: _values[f.name] == o,
              onSelected: (s) => setState(() => _values[f.name] = s ? o : ''),
            ),
        ]);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        SizedBox(width: 100, child: Text(f.name, style: const TextStyle(color: kMuted))),
        Expanded(child: body),
      ]),
    );
  }
}

// ------------------------------------------------------------ fields editor --

class FieldsEditorScreen extends StatefulWidget {
  const FieldsEditorScreen({super.key, required this.cdb});
  final CustomDb cdb;

  @override
  State<FieldsEditorScreen> createState() => _FieldsEditorScreenState();
}

class _FieldsEditorScreenState extends State<FieldsEditorScreen> {
  late List<DbField> _fields = parseFields(widget.cdb.fieldsJson);

  Future<void> _persist() => (db.update(db.customDbs)..where((x) => x.id.equals(widget.cdb.id)))
      .write(CustomDbsCompanion(fieldsJson: Value(jsonEncode(_fields.map((f) => f.toJson()).toList()))));

  Future<void> _edit(DbField? f) async {
    final name = TextEditingController(text: f?.name ?? '');
    final options = TextEditingController(text: f?.options.join(', ') ?? '');
    var type = f?.type ?? 'text';
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(f == null ? 'New field' : 'Edit field'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, autofocus: true, decoration: const InputDecoration(hintText: 'Field name')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: type,
                items: [for (final t in fieldTypes) DropdownMenuItem(value: t, child: Text(t))],
                onChanged: f == null ? (v) => setS(() => type = v ?? type) : null,
                decoration: const InputDecoration(labelText: 'Type'),
              ),
              if (type == 'status' || type == 'select') ...[
                const SizedBox(height: 10),
                TextField(controller: options, decoration: const InputDecoration(labelText: 'Options (comma separated)')),
              ],
            ]),
          ),
          actions: [
            if (f != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Delete', style: TextStyle(color: kRed))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (r == 'delete' && f != null) {
      setState(() => _fields.remove(f));
    } else if (r == 'save' && name.text.trim().isNotEmpty) {
      final opts = options.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      setState(() {
        if (f == null) {
          _fields.add(DbField(name.text.trim(), type, type == 'status' && opts.isEmpty ? [...defaultStatus] : opts));
        } else {
          f.name = name.text.trim();
          f.options = opts;
        }
      });
    }
    await _persist();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fields')),
      floatingActionButton: FloatingActionButton(onPressed: () => _edit(null), child: const Icon(Icons.add)),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        const Text('Renaming a field keeps the old values hidden under the old name. Delete and re-add if unsure.', style: TextStyle(color: kMuted, fontSize: 12)),
        const SizedBox(height: 8),
        for (final f in _fields)
          ListTile(
            leading: const Icon(Icons.drag_indicator),
            title: Text(f.name),
            subtitle: Text(f.type + (f.options.isEmpty ? '' : ' · ${f.options.join(', ')}')),
            onTap: () => _edit(f),
          ),
      ]),
    );
  }
}

class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key, required this.templates, required this.cdb});
  final List<PageTemplate> templates;
  final CustomDb cdb;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Templates')),
      body: Live<List<PageTemplate>>(
        load: () => (db.select(db.templates)..where((t) => t.dbId.equals(cdb.id))).get(),
        builder: (context, list) => list.isEmpty
            ? const EmptyState('Open any page and choose "Save as template" to reuse its layout.', icon: '📑')
            : ListView(children: [
                for (final t in list)
                  ListTile(
                    leading: Text(t.icon, style: const TextStyle(fontSize: 22)),
                    title: Text(t.name),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => (db.delete(db.templates)..where((x) => x.id.equals(t.id))).go(),
                    ),
                    onTap: () => go(context, EntryScreen(cdb: cdb, template: t)),
                  ),
              ]),
      ),
    );
  }
}
