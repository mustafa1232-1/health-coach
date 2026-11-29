import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api.dart';
import 'i18n.dart';
import 'theme.dart';

/// Renders an AsyncValue with loading / error / data states.
class AsyncView<T> extends StatelessWidget {
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  const AsyncView({super.key, required this.value, required this.builder, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return value.when(
      data: builder,
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
      error: (e, _) => ErrorView(error: e, onRetry: onRetry),
    );
  }
}

class ErrorView extends StatelessWidget {
  final Object error;
  final VoidCallback? onRetry;
  const ErrorView({super.key, required this.error, this.onRetry});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off_rounded, size: 48, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(errorText(error), textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: Text(t('retry'))),
          ],
        ]),
      ),
    );
  }
}

String errorText(Object e) {
  if (e is ApiException) {
    final s = t('err_${e.code}');
    return s.startsWith('err_') ? t('err_generic') : s;
  }
  return t('err_generic');
}

void toast(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? badColor : null, behavior: SnackBarBehavior.floating));
}

/// Runs an async action with a snackbar on error. Returns the result or null.
Future<T?> runAction<T>(BuildContext context, Future<T> Function() fn, {String? success}) async {
  try {
    final r = await fn();
    if (success != null && context.mounted) toast(context, success);
    return r;
  } catch (e) {
    if (context.mounted) toast(context, errorText(e), error: true);
    return null;
  }
}

Future<bool> confirm(BuildContext context, String message, {String? title, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: title == null ? null : Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: badColor, minimumSize: const Size(64, 40)) : FilledButton.styleFrom(minimumSize: const Size(64, 40)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(t('confirm')),
        ),
      ],
    ),
  );
  return r ?? false;
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.text, this.action});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: Theme.of(context).colorScheme.outlineVariant),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.outline)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Row(children: [
        Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color});
  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final Color? color;
  final String? sub;
  final VoidCallback? onTap;
  const StatTile({super.key, required this.label, required this.value, this.icon, this.color, this.sub, this.onTap});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (icon != null)
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 18, color: c),
            ),
          if (icon != null) const SizedBox(width: 8),
          Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall)),
        ]),
        const SizedBox(height: 10),
        FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
        if (sub != null) Text(sub!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.outline)),
      ]),
    );
  }
}

/// Grid of stat tiles that adapts to width.
class StatGrid extends StatelessWidget {
  final List<Widget> children;
  const StatGrid({super.key, required this.children});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (c, cons) {
      final cols = cons.maxWidth > 900 ? 4 : cons.maxWidth > 560 ? 3 : 2;
      final w = (cons.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: children.map((e) => SizedBox(width: w, child: e)).toList());
    });
  }
}

class ScoreRing extends StatelessWidget {
  final num? score;
  final double size;
  final String? label;
  const ScoreRing({super.key, required this.score, this.size = 84, this.label});
  @override
  Widget build(BuildContext context) {
    final c = scoreColor(score);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(value: (score ?? 0) / 100, strokeWidth: size / 10, backgroundColor: c.withValues(alpha: .15), color: c, strokeCap: StrokeCap.round),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(score == null ? '-' : '${score!.round()}%', style: TextStyle(fontWeight: FontWeight.w800, fontSize: size / 4.6)),
          if (label != null) Text(label!, style: TextStyle(fontSize: size / 9, color: Theme.of(context).colorScheme.outline)),
        ]),
      ]),
    );
  }
}

class Avatar extends ConsumerWidget {
  final String? url;
  final String name;
  final double radius;
  final bool online;
  const Avatar({super.key, this.url, required this.name, this.radius = 22, this.online = false});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiProvider);
    final initials = name.trim().isEmpty ? '?' : name.trim().split(RegExp(r'\s+')).take(2).map((w) => w.characters.first).join();
    final cs = Theme.of(context).colorScheme;
    return Stack(children: [
      CircleAvatar(
        radius: radius,
        backgroundColor: cs.primaryContainer,
        foregroundImage: (url ?? '').isEmpty ? null : CachedNetworkImageProvider(api.authUrl(url)),
        child: Text(initials, style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.w700, fontSize: radius * .7)),
      ),
      if (online)
        PositionedDirectional(
          end: 0,
          bottom: 0,
          child: Container(width: radius * .5, height: radius * .5, decoration: BoxDecoration(color: okColor, shape: BoxShape.circle, border: Border.all(color: cs.surface, width: 2))),
        ),
    ]);
  }
}

class NetImage extends ConsumerWidget {
  final String? url;
  final double? height;
  final double? width;
  final BoxFit fit;
  final BorderRadius? radius;
  const NetImage(this.url, {super.key, this.height, this.width, this.fit = BoxFit.cover, this.radius});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiProvider);
    final img = (url ?? '').isEmpty
        ? Container(height: height, width: width, color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Icon(Icons.image_outlined))
        : CachedNetworkImage(
            imageUrl: api.authUrl(url),
            height: height,
            width: width,
            fit: fit,
            placeholder: (_, __) => Container(height: height, width: width, color: Theme.of(context).colorScheme.surfaceContainerHighest),
            errorWidget: (_, __, ___) => Container(height: height, width: width, color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Icon(Icons.broken_image_outlined)),
          );
    return radius == null ? img : ClipRRect(borderRadius: radius!, child: img);
  }
}

class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = switch (status) {
      'ACTIVE' || 'REVIEWED' || 'ON_TIME' => okColor,
      'PENDING' || 'UPLOADED' || 'LATE' => warnColor,
      'FROZEN' || 'REQUESTED' => infoColor,
      _ => badColor,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(8)),
      child: Text(t('status_$status'), style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

/// Opens a full-screen image viewer.
void openImage(BuildContext context, String url) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Center(child: InteractiveViewer(child: NetImage(url, fit: BoxFit.contain))),
    ),
  ));
}

class LabeledField extends StatelessWidget {
  final String label;
  final Widget child;
  const LabeledField(this.label, this.child, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(bottom: 6, left: 4, right: 4), child: Text(label, style: Theme.of(context).textTheme.labelLarge)),
          child,
        ]),
      );
}

/// Bottom sheet scaffold with title and scrollable content.
Future<T?> showAppSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .85,
        maxChildSize: .95,
        minChildSize: .4,
        builder: (c, sc) => Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(title, style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
          Expanded(child: PrimaryScrollController(controller: sc, child: builder(c))),
        ]),
      ),
    ),
  );
}
