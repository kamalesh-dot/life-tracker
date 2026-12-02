import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../theme.dart';
import '../util/dates.dart';

/// Rebuilds whenever the database changes. [deps] re-subscribes when changed.
class Live<T> extends StatefulWidget {
  const Live({super.key, required this.load, required this.builder, this.deps});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;
  final Object? deps;

  @override
  State<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<Live<T>> {
  StreamSubscription<T>? _sub;
  T? _data;
  bool _has = false;
  Object? _error;

  void _subscribe() {
    _sub?.cancel();
    _sub = db.watchAny<T>(() => widget.load()).listen((d) {
      if (mounted) {
        setState(() {
          _data = d;
          _has = true;
          _error = null;
        });
      }
    }, onError: (Object e) {
      if (mounted) setState(() => _error = e);
    });
  }

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant Live<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deps != widget.deps) {
      _has = false;
      _subscribe();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Padding(padding: const EdgeInsets.all(16), child: Text('Error: $_error', style: const TextStyle(color: kRed)));
    }
    if (!_has) {
      return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    }
    return widget.builder(context, _data as T);
  }
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap, this.color});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.icon});
  final String title;
  final Widget? trailing;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Row(children: [
        if (icon != null) Padding(padding: const EdgeInsets.only(right: 6), child: Text(icon!, style: const TextStyle(fontSize: 16))),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

class Bar extends StatelessWidget {
  const Bar(this.value, {super.key, this.color = kOrange, this.height = 6});
  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.isNaN ? 0 : value.clamp(0, 1).toDouble(),
        minHeight: height,
        color: color,
        backgroundColor: kBorder,
      ),
    );
  }
}

class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.value, required this.label, this.size = 64, this.color = kOrange});
  final double value; // 0..1
  final String label;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(
            value: value.clamp(0, 1).toDouble(),
            strokeWidth: size / 10,
            color: color,
            backgroundColor: kBorder,
            strokeCap: StrokeCap.round,
          ),
        ),
        Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: size / 4.2)),
      ]),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.icon, this.color = kText, this.sub});
  final String label;
  final String value;
  final String? icon;
  final Color color;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: kMuted, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 6),
        Row(children: [
          if (icon != null) Text('$icon ', style: const TextStyle(fontSize: 16)),
          Flexible(
            child: Text(value,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: color), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ]),
        if (sub != null) Text(sub!, style: const TextStyle(color: kMuted, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = '✨'});
  final String text;
  final String icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(children: [
        Text(icon, style: const TextStyle(fontSize: 34)),
        const SizedBox(height: 8),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(color: kMuted)),
      ]),
    );
  }
}

class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({super.key, required this.month, required this.onChanged});
  final int month;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => onChanged(addMonths(month, -1))),
      GestureDetector(
        onTap: () => onChanged(currentMonthKey()),
        child: Text(fmtMonth(month, 'MMM yyyy'), style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => onChanged(addMonths(month, 1))),
    ]);
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = kOrange, this.onTap});
  final String text;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withOpacity(0.16), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

// ----------------------------------------------------------------- dialogs --

Future<String?> promptText(BuildContext context, String title,
    {String initial = '', String hint = '', bool number = false, bool multiline = false, String ok = 'Save'}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        minLines: multiline ? 3 : 1,
        maxLines: multiline ? 8 : 1,
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : (multiline ? TextInputType.multiline : TextInputType.text),
        inputFormatters: number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))] : null,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: multiline ? null : (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(ok)),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String message, {String ok = 'Delete'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: ok == 'Delete' ? kRed : kOrange),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<int?> pickDay(BuildContext context, {int? initial}) async {
  final init = initial != null ? keyToDate(initial) : DateTime.now();
  final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(2015), lastDate: DateTime(2100));
  return d == null ? null : dayKey(d);
}

Future<String?> pickTime(BuildContext context, {String? initial}) async {
  final t = parseTime(initial);
  final r = await showTimePicker(
      context: context, initialTime: t == null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay(hour: t.$1, minute: t.$2));
  return r == null ? null : timeStr(r.hour, r.minute);
}

const emojiChoices = [
  '✅', '📖', '🏋️', '💧', '🧘', '🏃', '🚴', '🥗', '😴', '🧴', '🌙', '✂️', '🦷', '💊', '🧹', '🧺', '🗓️', '💰',
  '📚', '💻', '☕', '🎸', '🎨', '📷', '🌱', '🧩', '♟️', '✍️', '🎯', '🔥', '⭐', '🏆', '🚀', '🎮', '🍳', '🌍',
  '🏠', '🏍️', '🔧', '🛢️', '❄️', '🐜', '📄', '🗂️', '❤️', '🎁', '🛒', '🍔', '🎬', '📺', '🧠', '🙏', '📝', '🌞',
];

Future<String?> pickEmoji(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: GridView.count(
          crossAxisCount: 8,
          shrinkWrap: true,
          children: [
            for (final e in emojiChoices)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => Navigator.pop(ctx, e),
                child: Center(child: Text(e, style: const TextStyle(fontSize: 24))),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<int?> pickColor(BuildContext context, int current) {
  return showModalBottomSheet<int>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Wrap(spacing: 14, runSpacing: 14, children: [
          for (final c in palette)
            GestureDetector(
              onTap: () => Navigator.pop(ctx, c),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: Color(c),
                child: c == current ? const Icon(Icons.check, color: Colors.black) : null,
              ),
            ),
        ]),
      ),
    ),
  );
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Pushes a page.
Future<T?> go<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6, left: 2),
        child: Text(text, style: const TextStyle(color: kMuted, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}
