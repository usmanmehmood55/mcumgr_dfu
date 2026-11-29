import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The Expressive loading indicator: a shape that morphs through the Material
/// shape catalog while it turns. With reduced motion it holds one shape.
class ShapeLoader extends StatefulWidget {
  const ShapeLoader({super.key, this.size = 48, this.contained = false, this.color});

  final double size;

  /// Draws a container behind the shape, for use on busy backgrounds.
  final bool contained;

  /// The shape's color where the primary one wouldn't stand out.
  final Color? color;

  @override
  State<ShapeLoader> createState() => _ShapeLoaderState();
}

class _ShapeLoaderState extends State<ShapeLoader> with SingleTickerProviderStateMixin {
  static final _shapes = [
    MaterialShapes.softBurst,
    MaterialShapes.cookie9Sided,
    MaterialShapes.pentagon,
    MaterialShapes.pill,
    MaterialShapes.sunny,
    MaterialShapes.cookie4Sided,
    MaterialShapes.oval,
  ];
  static final _borders = _shapes.map((shape) => MaterialShapeBorder(shape: shape)).toList();
  static const _shapeDuration = Duration(milliseconds: 650);
  late final _cycle = AnimationController(vsync: this, duration: _shapeDuration * _borders.length);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reducesMotion(context)) {
      _cycle.stop();
      _cycle.value = 0;
    } else if (!_cycle.isAnimating) {
      _cycle.repeat();
    }
  }

  @override
  void dispose() {
    _cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inner = widget.contained ? widget.size * 38 / 48 : widget.size;
    final color = widget.color ?? (widget.contained ? scheme.onPrimaryContainer : scheme.primary);
    Widget shape = RepaintBoundary(
      child: AnimatedBuilder(
        animation: _cycle,
        builder: (context, _) {
          final segment = _shapeDuration.inMicroseconds;
          final elapsed = (_cycle.value * segment * _borders.length).round();
          final index = elapsed ~/ segment;
          final border = ShapeBorder.lerp(
            _borders[index % _borders.length],
            _borders[(index + 1) % _borders.length],
            Curves.easeInOutCubic.transform((elapsed % segment) / segment),
          )!;
          return Transform.rotate(
            angle: _cycle.value * 2 * math.pi,
            child: SizedBox.square(
              dimension: inner,
              child: DecoratedBox(
                decoration: ShapeDecoration(color: color, shape: border),
              ),
            ),
          );
        },
      ),
    );
    if (widget.contained) {
      shape = Container(
        width: widget.size,
        height: widget.size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
        child: shape,
      );
    }
    return Semantics(
      label: 'Loading',
      child: SizedBox.square(dimension: widget.size, child: shape),
    );
  }
}

/// An icon on a Material shape that morphs in from a circle when it first
/// appears. Used for the moments that matter: the new image running, the
/// update confirmed.
class ShapeBadge extends StatefulWidget {
  const ShapeBadge({super.key, required this.shape, required this.icon, required this.color, required this.onColor, this.size = 112});

  final RoundedPolygon shape;
  final IconData icon;
  final Color color, onColor;
  final double size;

  @override
  State<ShapeBadge> createState() => _ShapeBadgeState();
}

class _ShapeBadgeState extends State<ShapeBadge> {
  var _arrived = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _arrived = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final duration = motion(context, 180);
    final arrived = _arrived || duration == Duration.zero;
    return AnimatedScale(
      scale: arrived ? 1 : 0.95,
      duration: duration,
      curve: settle,
      child: AnimatedContainer(
        duration: duration,
        curve: settle,
        width: widget.size,
        height: widget.size,
        decoration: ShapeDecoration(
          color: widget.color,
          shape: MaterialShapeBorder(shape: arrived ? widget.shape : MaterialShapes.circle),
        ),
        child: Icon(widget.icon, size: widget.size * 0.4, color: widget.onColor),
      ),
    );
  }
}

/// Marks the moment the device confirms the new firmware.
class FirmwareConfirmedBadge extends StatelessWidget {
  const FirmwareConfirmedBadge({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = reducesMotion(context);
    final start = MaterialShapeBorder(shape: MaterialShapes.circle);
    final end = MaterialShapeBorder(shape: MaterialShapes.sunny);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: motion(context, 420),
          child: Icon(Icons.check, size: size * 0.4, color: scheme.onPrimaryContainer),
          builder: (context, value, check) {
            final progress = reduced ? 1.0 : value;
            final seal = settle.transform((progress / 0.6).clamp(0.0, 1.0));
            final pulse = Curves.easeOutCubic.transform(progress);
            return SizedBox.square(
              dimension: size,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (progress < 1)
                    Opacity(
                      opacity: 0.5 * (1 - progress),
                      child: Transform.scale(
                        scale: 0.95 + 0.27 * pulse,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: scheme.primary),
                          ),
                          child: SizedBox.square(dimension: size),
                        ),
                      ),
                    ),
                  Transform.scale(
                    scale: 0.95 + 0.05 * seal,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(color: scheme.primaryContainer, shape: ShapeBorder.lerp(start, end, seal)!),
                      child: SizedBox.square(
                        dimension: size,
                        child: Center(child: check),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Swaps its child with the Material shared-axis transition. A higher
/// [position] comes in from the right and a lower one from the left, so going
/// back retraces the way there. With reduced motion it only cross-fades.
class SharedAxisSwitcher extends StatefulWidget {
  const SharedAxisSwitcher({super.key, required this.position, required this.child});

  final int position;

  /// Needs a key that changes with its content.
  final Widget child;

  @override
  State<SharedAxisSwitcher> createState() => _SharedAxisSwitcherState();
}

class _SharedAxisSwitcherState extends State<SharedAxisSwitcher> with SingleTickerProviderStateMixin {
  static const _exitFraction = 140 / 220;
  late final _transition = AnimationController(vsync: this, duration: const Duration(milliseconds: 220), value: 1);
  GlobalKey _currentKey = GlobalKey();
  Widget? _previous;
  double _shift = 0;
  double _previousOpacity = 1;
  double _previousOffset = 0;

  @override
  void didUpdateWidget(SharedAxisSwitcher old) {
    super.didUpdateWidget(old);
    if (Widget.canUpdate(old.child, widget.child)) return;

    final entrance = settle.transform(_transition.value);
    _previous = KeyedSubtree(key: _currentKey, child: old.child);
    _currentKey = GlobalKey();
    _previousOpacity = entrance;
    _previousOffset = _shift * (1 - entrance);
    _shift = reducesMotion(context) ? 0 : 0.04 * widget.position.compareTo(old.position);
    if (MediaQuery.disableAnimationsOf(context)) {
      _transition.value = 1;
    } else {
      _transition.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = reducesMotion(context);
    final readingDirection = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    // Slot keys stay stable when an outgoing panel is added or removed.
    return AnimatedBuilder(
      animation: _transition,
      builder: (context, _) {
        final progress = MediaQuery.disableAnimationsOf(context) ? 1.0 : _transition.value;
        final arrival = settle.transform(progress);
        final departure = Curves.easeOutCubic.transform((progress / _exitFraction).clamp(0.0, 1.0));
        return Stack(
          alignment: Alignment.topCenter,
          children: [
            if (_previous != null && departure < 1 && _previousOpacity > 0)
              Positioned.fill(
                key: const ValueKey('outgoing'),
                child: IgnorePointer(
                  child: ExcludeFocus(
                    child: ExcludeSemantics(
                      child: ClipRect(
                        // The new step already sets the height, and the buttons
                        // below it stay clear of the old one.
                        child: OverflowBox(
                          alignment: Alignment.topCenter,
                          minHeight: 0,
                          maxHeight: double.infinity,
                          child: FractionalTranslation(
                            translation: Offset(reduced ? 0 : (_previousOffset - _shift * departure) * readingDirection, 0),
                            child: Opacity(opacity: _previousOpacity * (1 - departure), child: _previous),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            FractionalTranslation(
              key: const ValueKey('incoming'),
              translation: Offset(reduced ? 0 : _shift * (1 - arrival) * readingDirection, 0),
              child: Opacity(
                opacity: arrival,
                child: KeyedSubtree(key: _currentKey, child: widget.child),
              ),
            ),
          ],
        );
      },
    );
  }
}
