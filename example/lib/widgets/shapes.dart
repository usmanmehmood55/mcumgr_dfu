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
    final duration = motion(context, 700);
    final arrived = _arrived || duration == Duration.zero;
    return AnimatedScale(
      scale: arrived ? 1 : 0.8,
      duration: duration,
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutBack,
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

class _SharedAxisSwitcherState extends State<SharedAxisSwitcher> {
  var _forward = true;

  @override
  void didUpdateWidget(SharedAxisSwitcher old) {
    super.didUpdateWidget(old);
    if (widget.position != old.position) _forward = widget.position > old.position;
  }

  @override
  Widget build(BuildContext context) {
    final shift = reducesMotion(context)
        ? 0.0
        : _forward
        ? 0.06
        : -0.06;
    return AnimatedSwitcher(
      duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
      transitionBuilder: (child, animation) {
        final entering = child.key == widget.child.key;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(begin: Offset(entering ? shift : -shift, 0), end: Offset.zero).animate(animation),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
