import 'dart:ui' show FontFeature;
import 'dart:async';

import 'package:drift/drift.dart' show Value, OrderingTerm;
import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../db/repo.dart';
import '../../theme.dart';
import '../../util/dates.dart';
import '../../widgets/common.dart';

/// Stopwatch-style study session. The start time is persisted, so the timer
/// keeps counting if the app is closed.
class StudyTimerScreen extends StatefulWidget {
  const StudyTimerScreen({super.key, this.subjectId});
  final int? subjectId;

  @override
  State<StudyTimerScreen> createState() => _StudyTimerScreenState();
}

class _StudyTimerScreenState extends State<StudyTimerScreen> {
  List<Subject> _subjects = [];
  List<Topic> _topics = [];
  int? _subjectId;
  int? _topicId;
  DateTime? _start;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _subjects = await (db.select(db.subjects)..where((s) => s.archived.equals(false))).get();
    final runningSubject = int.tryParse(Prefs.I.get('timer_subject') ?? '');
    final startMs = int.tryParse(Prefs.I.get('timer_start') ?? '');
    if (runningSubject != null && startMs != null) {
      _subjectId = runningSubject;
      _topicId = int.tryParse(Prefs.I.get('timer_topic') ?? '');
      _start = DateTime.fromMillisecondsSinceEpoch(startMs);
      _startTicking();
    } else {
      _subjectId = widget.subjectId ?? (_subjects.isEmpty ? null : _subjects.first.id);
    }
    await _loadTopics();
    if (mounted) setState(() {});
  }

  Future<void> _loadTopics() async {
    if (_subjectId == null) {
      _topics = [];
      return;
    }
    _topics = await (db.select(db.topics)
          ..where((t) => t.subjectId.equals(_subjectId!))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
  }

  void _startTicking() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Duration get _elapsed => _start == null ? Duration.zero : DateTime.now().difference(_start!);

  Future<void> _begin() async {
    if (_subjectId == null) {
      toast(context, 'Add a subject first');
      return;
    }
    _start = DateTime.now();
    await Prefs.I.set('timer_subject', '$_subjectId');
    await Prefs.I.set('timer_topic', _topicId?.toString());
    await Prefs.I.set('timer_start', '${_start!.millisecondsSinceEpoch}');
    _startTicking();
    setState(() {});
  }

  Future<void> _finish({bool save = true}) async {
    final minutes = _elapsed.inMinutes;
    final subject = _subjectId;
    final topic = _topicId;
    final started = _start;
    _tick?.cancel();
    await Prefs.I.set('timer_subject', null);
    await Prefs.I.set('timer_topic', null);
    await Prefs.I.set('timer_start', null);
    setState(() => _start = null);
    if (save && subject != null && started != null) {
      final m = minutes < 1 ? 1 : minutes;
      await db.into(db.studySessions).insert(StudySessionsCompanion.insert(
            subjectId: subject,
            topicId: Value(topic),
            day: dayKey(started),
            minutes: m,
          ));
      if (mounted) toast(context, 'Saved ${fmtMinutes(m)} of study');
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _manual() async {
    if (_subjectId == null) return;
    final r = await promptText(context, 'Minutes studied', initial: '30', number: true);
    final m = int.tryParse(r ?? '');
    if (m == null || m <= 0) return;
    final day = await pickDay(context, initial: todayKey());
    if (day == null) return;
    await db.into(db.studySessions).insert(StudySessionsCompanion.insert(subjectId: _subjectId!, topicId: Value(_topicId), day: day, minutes: m));
    if (mounted) {
      toast(context, 'Added ${fmtMinutes(m)}');
      Navigator.pop(context);
    }
  }

  String _clock(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final running = _start != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Study session')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const SizedBox(height: 10),
        Center(child: Text(_clock(_elapsed), style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]))),
        const SizedBox(height: 6),
        Center(child: Text(running ? 'Focus. You can leave the app, the timer keeps running.' : 'Pick a subject and start', style: const TextStyle(color: kMuted))),
        const SizedBox(height: 24),
        const FieldLabel('SUBJECT'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in _subjects)
            ChoiceChip(
              label: Text(s.name),
              selected: _subjectId == s.id,
              onSelected: running
                  ? null
                  : (_) async {
                      _subjectId = s.id;
                      _topicId = null;
                      await _loadTopics();
                      if (mounted) setState(() {});
                    },
            ),
        ]),
        if (_subjects.isEmpty) const Text('No subjects yet. Add one from the Study screen.', style: TextStyle(color: kMuted)),
        if (_topics.isNotEmpty) ...[
          const FieldLabel('TOPIC (OPTIONAL)'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in _topics)
              ChoiceChip(
                label: Text(t.name),
                selected: _topicId == t.id,
                onSelected: running ? null : (sel) => setState(() => _topicId = sel ? t.id : null),
              ),
          ]),
        ],
        const SizedBox(height: 30),
        if (!running)
          FilledButton.icon(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            onPressed: _begin,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start'),
          )
        else ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            onPressed: _finish,
            icon: const Icon(Icons.stop),
            label: const Text('Stop and save'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () async {
              if (await confirm(context, 'Discard this session without saving?', ok: 'Discard')) _finish(save: false);
            },
            child: const Text('Discard'),
          ),
        ],
        if (!running) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: _manual, icon: const Icon(Icons.edit_calendar_outlined), label: const Text('Add time manually')),
        ],
      ]),
    );
  }
}
