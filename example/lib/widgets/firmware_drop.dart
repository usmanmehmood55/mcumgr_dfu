import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Whether files can be dragged into the window.
bool get canDropFiles => kIsWeb || defaultTargetPlatform == TargetPlatform.macOS;

/// Takes a firmware file dropped anywhere on [child].
class FirmwareDrop extends StatefulWidget {
  const FirmwareDrop({super.key, required this.enabled, required this.onDrop, required this.child});

  final bool enabled;
  final void Function(Uint8List bytes, String name) onDrop;
  final Widget child;

  @override
  State<FirmwareDrop> createState() => _FirmwareDropState();
}

class _FirmwareDropState extends State<FirmwareDrop> {
  var _over = false;

  @override
  Widget build(BuildContext context) {
    if (!canDropFiles) return widget.child;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DropTarget(
      enable: widget.enabled,
      onDragEntered: (_) => setState(() => _over = true),
      onDragExited: (_) => setState(() => _over = false),
      onDragDone: (drop) async {
        setState(() => _over = false);
        final file = drop.files.firstOrNull;
        if (file == null) return;
        final bytes = await file.readAsBytes();
        if (mounted && widget.enabled) widget.onDrop(bytes, file.name);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_over && widget.enabled)
            IgnorePointer(
              child: Container(
                margin: const EdgeInsets.all(Space.l),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: scheme.primary, width: 2),
                ),
                child: Text('Drop the signed .bin here', style: theme.textTheme.headlineSmall),
              ),
            ),
        ],
      ),
    );
  }
}
