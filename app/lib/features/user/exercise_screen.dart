import 'dart:async';
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../common/providers.dart';
import 'today_screen.dart' show exerciseName, exerciseDose;

bool isDirectVideo(String url) => url.contains('/api/files/') || RegExp(r'\.(mp4|mov|m4v|webm)(\?|$)', caseSensitive: false).hasMatch(url);

class VideoBox extends ConsumerStatefulWidget {
  final String url;
  const VideoBox({super.key, required this.url});
  @override
  ConsumerState<VideoBox> createState() => _VideoBoxState();
}

class _VideoBoxState extends ConsumerState<VideoBox> {
  VideoPlayerController? _v;
  ChewieController? _c;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final v = VideoPlayerController.networkUrl(Uri.parse(ref.read(apiProvider).authUrl(widget.url)));
      await v.initialize();
      if (!mounted) { await v.dispose(); return; }
      setState(() {
        _v = v;
        _c = ChewieController(videoPlayerController: v, autoPlay: false, looping: true, aspectRatio: v.value.aspectRatio);
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    _v?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (failed) return AspectRatio(aspectRatio: 16 / 9, child: Center(child: Text(t('video_failed'))));
    if (_c == null) return const AspectRatio(aspectRatio: 16 / 9, child: Center(child: CircularProgressIndicator()));
    return AspectRatio(aspectRatio: _v!.value.aspectRatio, child: Chewie(controller: _c!));
  }
}

class ExerciseScreen extends ConsumerWidget {
  final Json item;
  final String date;
  final bool editable;
  const ExerciseScreen({super.key, required this.item, required this.date, required this.editable});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ex = item['exercise'] as Json;
    final video = (ex['videoUrl'] ?? '').toString();
    final done = item['log']?['completed'] == true;
    return Scaffold(
      appBar: AppBar(title: Text(exerciseName(ex))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (video.isNotEmpty && isDirectVideo(video))
          ClipRRect(borderRadius: BorderRadius.circular(16), child: VideoBox(url: video))
        else if (video.isNotEmpty)
          AppCard(
            onTap: () => launchUrl(Uri.parse(video), mode: LaunchMode.externalApplication),
            child: Row(children: [const Icon(Icons.ondemand_video, size: 36, color: badColor), const SizedBox(width: 12), Expanded(child: Text(t('watch_demo_video')))]),
          ),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if ((ex['muscleGroup'] ?? '').toString().isNotEmpty) Chip(avatar: const Icon(Icons.accessibility_new, size: 18), label: Text(ex['muscleGroup'])),
          if ((ex['equipment'] ?? '').toString().isNotEmpty) Chip(avatar: const Icon(Icons.fitness_center, size: 18), label: Text(ex['equipment'])),
          if (exerciseDose(item).isNotEmpty) Chip(avatar: const Icon(Icons.repeat, size: 18), label: Text(exerciseDose(item))),
        ]),
        if ((ex['description'] ?? '').toString().isNotEmpty) ...[SectionTitle(t('how_to')), Text(ex['description'], style: const TextStyle(height: 1.6))],
        if ((item['notes'] ?? '').toString().isNotEmpty) ...[SectionTitle(t('coach_notes')), Text(item['notes'])],
        SectionTitle(t('workout_timer')),
        WorkoutTimer(sets: (item['sets'] as num?)?.toInt() ?? 1, workSec: (item['durationSec'] as num?)?.toInt(), restSec: (item['restSec'] as num?)?.toInt() ?? 60),
        const SizedBox(height: 24),
        if (editable)
          FilledButton.icon(
            icon: Icon(done ? Icons.check_circle : Icons.check),
            style: done ? FilledButton.styleFrom(backgroundColor: okColor) : null,
            onPressed: () async {
              final r = await runAction(context, () => ref.read(apiProvider).post('/me/exercise-logs', {'courseExerciseId': item['id'], 'date': date, 'completedSets': item['sets'], 'completedReps': item['reps']}), success: t('great_job'));
              ref.invalidate(todayProvider);
              if (r != null && context.mounted) Navigator.pop(context);
            },
            label: Text(done ? t('completed') : t('mark_done')),
          ),
      ]),
    );
  }
}

/// Counts sets, work time (if timed) and rest between sets.
class WorkoutTimer extends StatefulWidget {
  final int sets;
  final int? workSec;
  final int restSec;
  const WorkoutTimer({super.key, required this.sets, this.workSec, required this.restSec});
  @override
  State<WorkoutTimer> createState() => _WorkoutTimerState();
}

class _WorkoutTimerState extends State<WorkoutTimer> {
  int set = 1;
  String phase = 'ready'; // ready | work | rest | done
  int remaining = 0;
  int elapsed = 0;
  Timer? _t;

  void _tick(Timer _) {
    setState(() {
      if (phase == 'work' && widget.workSec == null) {
        elapsed++;
        return;
      }
      remaining--;
      if (remaining > 0) {
        if (remaining <= 3) HapticFeedback.lightImpact();
        return;
      }
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      if (phase == 'work') {
        _afterWork();
      } else if (phase == 'rest') {
        set++;
        _startWork();
      }
    });
  }

  void _startWork() {
    phase = 'work';
    elapsed = 0;
    remaining = widget.workSec ?? 0;
  }

  void _afterWork() {
    if (set >= widget.sets) {
      phase = 'done';
      _t?.cancel();
    } else {
      phase = 'rest';
      remaining = widget.restSec;
    }
  }

  void _start() {
    _t?.cancel();
    setState(() {
      set = 1;
      _startWork();
    });
    _t = Timer.periodic(const Duration(seconds: 1), _tick);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  String _fmt(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final color = switch (phase) { 'work' => okColor, 'rest' => warnColor, 'done' => infoColor, _ => Theme.of(context).colorScheme.outline };
    final big = switch (phase) {
      'work' => widget.workSec == null ? _fmt(elapsed) : _fmt(remaining),
      'rest' => _fmt(remaining),
      'done' => '✓',
      _ => '${widget.sets} × ${widget.workSec != null ? _fmt(widget.workSec!) : t('set')}',
    };
    return AppCard(
      child: Column(children: [
        Text(switch (phase) { 'work' => t('work'), 'rest' => t('rest'), 'done' => t('well_done'), _ => t('ready') }, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 18)),
        const SizedBox(height: 8),
        Text(big, style: TextStyle(fontSize: 48, fontWeight: FontWeight.w900, color: color, fontFeatures: const [FontFeature.tabularFigures()])),
        if (phase == 'work' || phase == 'rest') Text('${t('set')} ${ltr('$set / ${widget.sets}')}'),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: FilledButton(onPressed: phase == 'ready' || phase == 'done' ? _start : null, child: Text(phase == 'done' ? t('again') : t('start')))),
          const SizedBox(width: 8),
          if (phase == 'work' && widget.workSec == null)
            Expanded(child: OutlinedButton(onPressed: () => setState(_afterWork), child: Text(t('set_done')))),
          if (phase == 'rest') Expanded(child: OutlinedButton(onPressed: () => setState(() => remaining = 1), child: Text(t('skip_rest')))),
          if (phase == 'work' && widget.workSec != null) Expanded(child: OutlinedButton(onPressed: () => setState(() => remaining = 1), child: Text(t('skip')))),
        ]),
      ]),
    );
  }
}
