import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dfu_controller.dart';
import '../theme.dart';
import 'shapes.dart';

/// Shows a snackbar. In a short window it stays under the side pane, clear of
/// the step's actions.
void showMessage(BuildContext context, String message, {VoidCallback? retry}) {
  final size = MediaQuery.sizeOf(context);
  final sidePane = isShort(context) && WindowSize.of(size.width) != WindowSize.compact;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        margin: sidePane ? EdgeInsets.fromLTRB(Space.l, 0, size.width - 304, Space.l) : null,
        action: retry == null ? null : SnackBarAction(label: 'Retry', onPressed: retry),
      ),
    );
}

/// Connect → Upload → Test boot → Confirm. The current step's marker morphs
/// from a circle into a Material shape. A rollback marks Test boot as failed.
class StepTrack extends StatelessWidget {
  const StepTrack({super.key, required this.step, this.failed = false});

  final DfuStep step;
  final bool failed;

  static const _labels = ['Connect', 'Upload', 'Test boot', 'Confirm'];

  @override
  Widget build(BuildContext context) {
    final current = failed
        ? DfuStep.testBoot.index + 1
        : step == DfuStep.done
        ? _labels.length
        : step.index + 1;
    final theme = Theme.of(context);
    final summary = current == _labels.length
        ? 'All steps done'
        : 'Step ${current + 1} of 4: ${_labels[current]}${failed ? ' failed' : ''}';
    return Semantics(
      container: true,
      liveRegion: true,
      label: summary,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final fits = _labelsFit(context, constraints.maxWidth / _labels.length - Space.xs);
            return Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < _labels.length; i++)
                      Expanded(
                        child: _StepMarker(
                          index: i,
                          last: i == _labels.length - 1,
                          label: fits ? _labels[i] : null,
                          done: i < current,
                          current: i == current,
                          failed: failed && i == current,
                        ),
                      ),
                  ],
                ),
                if (!fits) ...[
                  const SizedBox(height: Space.s),
                  Text(summary, textAlign: TextAlign.center, style: theme.textTheme.labelLarge),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  bool _labelsFit(BuildContext context, double width) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700);
    for (final label in _labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final fits = painter.width <= width;
      painter.dispose();
      if (!fits) return false;
    }
    return true;
  }
}

/// A marker centred in its cell, with half a connector on either side.
class _StepMarker extends StatelessWidget {
  const _StepMarker({
    required this.index,
    required this.last,
    required this.label,
    required this.done,
    required this.current,
    required this.failed,
  });

  final int index;
  final String? label;
  final bool last, done, current, failed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final filled = done || current;
    final label = this.label;
    Widget connector(bool visible, bool reached) => Expanded(
      child: AnimatedContainer(
        duration: motion(context, 150),
        height: 2,
        color: !visible
            ? Colors.transparent
            : reached
            ? scheme.primary
            : scheme.outlineVariant,
      ),
    );
    return Column(
      children: [
        Row(
          spacing: Space.xs,
          children: [
            connector(index > 0, filled),
            AnimatedContainer(
              duration: motion(context, 200),
              curve: settle,
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: failed
                    ? scheme.error
                    : filled
                    ? scheme.primary
                    : Colors.transparent,
                shape: MaterialShapeBorder(
                  shape: current ? MaterialShapes.cookie9Sided : MaterialShapes.circle,
                  side: filled ? BorderSide.none : BorderSide(color: scheme.outline),
                ),
              ),
              child: done || failed
                  ? Icon(failed ? Icons.close : Icons.check, size: 18, color: failed ? scheme.onError : scheme.onPrimary)
                  : Text(
                      '${index + 1}',
                      // The marker doesn't grow with the text around it.
                      textScaler: TextScaler.noScaling,
                      style: theme.textTheme.labelLarge?.copyWith(color: current ? scheme.onPrimary : scheme.onSurfaceVariant),
                    ),
            ),
            connector(!last, done),
          ],
        ),
        if (label != null) ...[
          const SizedBox(height: Space.s),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: current ? scheme.onSurface : scheme.onSurfaceVariant,
              fontWeight: current ? FontWeight.w700 : null,
            ),
          ),
        ],
      ],
    );
  }
}

/// The connected device and its image slots, as the device reports them.
class DevicePanel extends StatelessWidget {
  const DevicePanel({super.key, required this.state, required this.onRefresh, this.wide = false, this.board});

  final DfuState state;
  final VoidCallback? onRefresh;
  final String? board;

  /// Whether there is room for whole hashes.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.deviceName case final name?) Text(name, style: theme.textTheme.titleMedium),
        Text(state.deviceId ?? '', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: Space.m),
        Wrap(
          spacing: Space.s,
          runSpacing: Space.s,
          children: [
            switch (state.linkUp) {
              true => Tag(
                'Connected',
                icon: Icons.bluetooth_connected,
                color: scheme.secondaryContainer,
                onColor: scheme.onSecondaryContainer,
              ),
              // Expected after a reset, so not an error.
              false when state.activity == Activity.restarting => const Tag('Reconnecting…', icon: Icons.bluetooth_searching),
              false => Tag('Disconnected', icon: Icons.bluetooth_disabled, color: scheme.errorContainer, onColor: scheme.onErrorContainer),
            },
            if (state.writeSize > 0) Tag('${state.writeSize}-byte writes'),
          ],
        ),
        if (wide && (board != null || state.active != null)) ...[
          const SizedBox(height: Space.m),
          Text(
            [
              if (board case final label?) label,
              if (state.active case final image?) 'Running ${image.version}',
            ].join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
        if (wide) const Divider(height: Space.xl) else const SizedBox(height: Space.xl),
        Row(
          children: [
            Expanded(child: Text(state.linkUp ? 'Image slots' : 'Image slots, last seen', style: theme.textTheme.titleMedium)),
            IconButton(tooltip: 'Read the slots again', icon: const Icon(Icons.refresh), onPressed: onRefresh),
          ],
        ),
        const SizedBox(height: Space.s),
        for (final slot in [0, 1]) ...[
          SizedBox(
            width: double.infinity,
            child: SlotCard(
              image: state.images.where((image) => image.slot == slot).firstOrNull,
              slot: slot,
              wide: wide,
              receiving: slot == 1 && state.linkUp && state.activity == Activity.uploading
                  ? state.firmwareImage?.version ?? 'firmware'
                  : null,
            ),
          ),
          if (slot == 0) const SizedBox(height: Space.s),
        ],
      ],
    );
  }
}

class SlotCard extends StatelessWidget {
  const SlotCard({super.key, required this.image, required this.slot, this.wide = false, this.receiving});

  final SlotImage? image;
  final int slot;
  final bool wide;

  /// The version being uploaded into this slot, which replaces what it held.
  final String? receiving;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final receiving = this.receiving;
    final image = receiving == null ? this.image : null;
    final hash = image?.hash;
    return Card.filled(
      color: image?.active == true ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.xs, Space.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Slot $slot', style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: Space.xs),
            Text(receiving != null ? 'Receiving $receiving…' : image?.version ?? 'Empty', style: theme.textTheme.titleMedium),
            if (image != null) ...[
              const SizedBox(height: Space.s),
              Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  if (image.active) const Tag('active'),
                  if (image.confirmed) Tag('confirmed', color: scheme.primaryContainer, onColor: scheme.onPrimaryContainer),
                  if (image.pending) Tag('pending', color: scheme.primaryContainer, onColor: scheme.onPrimaryContainer),
                  if (image.bootable) const Tag('bootable'),
                  if (image.permanent) const Tag('permanent'),
                ],
              ),
            ],
            if (hash != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      wide ? _hexLines(hash) : abbreviatedHash(hash),
                      style: monospace.copyWith(fontSize: wide ? 11 : 12, color: scheme.onSurfaceVariant),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy hash',
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _hex(hash)));
                      showMessage(context, 'Hash copied');
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

String _hex(List<int> bytes) => bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

/// The whole hash, 32 digits to a line.
String _hexLines(List<int> bytes) {
  final hex = _hex(bytes);
  return [for (var i = 0; i < hex.length; i += 32) hex.substring(i, i + 32 > hex.length ? hex.length : i + 32)].join('\n');
}

String abbreviatedHash(List<int> bytes) {
  final hex = _hex(bytes);
  return hex.length <= 20 ? hex : '${hex.substring(0, 10)}…${hex.substring(hex.length - 10)}';
}

/// A small label with a text name, coloured by meaning.
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.icon, this.color, this.onColor});

  final String label;
  final IconData? icon;
  final Color? color, onColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = onColor ?? scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.s, vertical: Space.xs),
      decoration: BoxDecoration(color: color ?? scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: foreground), const SizedBox(width: Space.xs)],
          Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: foreground)),
        ],
      ),
    );
  }
}

/// Upload progress: the first hero moment.
class ProgressHero extends StatelessWidget {
  const ProgressHero({super.key, required this.state});

  final DfuState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fraction = state.total == 0 ? 0.0 : state.sent / state.total;
    final rate = state.rate, remaining = state.remaining;
    final onHero = scheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.all(Space.xl),
      decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Announced every 10 percent instead of on every update.
          Semantics(
            container: true,
            liveRegion: true,
            label: '${(fraction * 10).floor() * 10} percent uploaded',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${(fraction * 100).floor()}%',
                    style: theme.textTheme.displayLarge?.copyWith(color: onHero, fontWeight: FontWeight.w600, fontFeatures: tabular),
                  ),
                  const SizedBox(height: Space.l),
                  LinearProgressIndicator(
                    value: state.firstAck == null ? null : fraction,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    color: onHero,
                    backgroundColor: onHero.withValues(alpha: 0.2),
                    stopIndicatorColor: onHero,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.l),
          if (state.erasing)
            Row(
              children: [
                ShapeLoader(size: 24, color: onHero),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'The device is erasing slot 1. That can take about 10 seconds.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: onHero),
                    ),
                  ),
                ),
              ],
            )
          else if (state.silence.inSeconds >= 5)
            Semantics(
              liveRegion: true,
              child: Text(
                'Waiting for the device to answer. If it stays silent, the upload stops and can resume.',
                style: theme.textTheme.bodyMedium?.copyWith(color: onHero),
              ),
            )
          else
            DefaultTextStyle(
              style: theme.textTheme.bodyMedium!.copyWith(color: onHero, fontFeatures: tabular),
              child: Wrap(
                spacing: Space.l,
                runSpacing: Space.xs,
                children: [
                  Text('${_size(state.sent)} of ${_size(state.total)}'),
                  if (rate != null) Text('${_size(rate.round())}/s'),
                  if (remaining != null) Text(_remaining(remaining)),
                  if (state.firstAck == null) const Text('Starting'),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _remaining(Duration left) {
    if (left.inSeconds < 60) return 'About ${left.inSeconds < 1 ? 1 : left.inSeconds} s left';
    if (left.inMinutes < 60) return 'About ${left.inMinutes + 1} min left';
    return 'About ${left.inHours} h left';
  }
}

String _size(int bytes) => bytes < 1024 ? '$bytes B' : '${(bytes / 1024).toStringAsFixed(1)} KB';

String fileSize(int bytes) => _size(bytes);

/// An inline notice inside a step: an error, or the link dropping.
class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.icon, required this.title, required this.message, this.error = true, this.action});

  final IconData icon;
  final String title, message;
  final bool error;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = error ? scheme.errorContainer : scheme.surfaceContainerHigh;
    final foreground = error ? scheme.onErrorContainer : scheme.onSurface;
    return Container(
      padding: const EdgeInsets.all(Space.l),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(16)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foreground),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall?.copyWith(color: foreground)),
                      const SizedBox(height: Space.xs),
                      Text(message, style: theme.textTheme.bodyMedium?.copyWith(color: foreground)),
                    ],
                  ),
                ),
                if (action case final action?) ...[
                  const SizedBox(height: Space.m),
                  // A tonal button is as bright as the error card, so its
                  // shape would only show by hue.
                  error
                      ? FilledButtonTheme(
                          data: FilledButtonThemeData(style: _inverse(foreground, background).merge(theme.filledButtonTheme.style)),
                          child: action,
                        )
                      : action,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static ButtonStyle _inverse(Color fill, Color onFill) => ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled) ? fill.withValues(alpha: 0.12) : fill,
    ),
    foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? fill : onFill),
    overlayColor: WidgetStatePropertyAll(onFill.withValues(alpha: 0.1)),
  );
}

/// A centred badge, headline, explanation and actions: empty states and the
/// result moments.
class Showcase extends StatelessWidget {
  const Showcase({super.key, required this.badge, required this.title, this.message, this.titleStyle, this.children = const []});

  final Widget badge;
  final String title;
  final String? message;
  final TextStyle? titleStyle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Beside the text in a short window, above it elsewhere.
    final beside = isShort(context);
    final align = beside ? TextAlign.start : TextAlign.center;
    final text = Column(
      crossAxisAlignment: beside ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(title, textAlign: align, style: titleStyle ?? theme.textTheme.headlineSmall),
        ),
        if (message case final message?) ...[
          const SizedBox(height: Space.s),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Text(
              message,
              textAlign: align,
              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
        ...children,
      ],
    );
    if (beside) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          badge,
          const SizedBox(width: Space.xl),
          Expanded(child: text),
        ],
      );
    }
    return Column(
      children: [
        badge,
        const SizedBox(height: Space.xl),
        text,
      ],
    );
  }
}
