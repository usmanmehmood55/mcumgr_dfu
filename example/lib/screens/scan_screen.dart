import 'package:app_settings/app_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';

import '../dfu_controller.dart';
import '../theme.dart';
import '../widgets/parts.dart';
import '../widgets/shapes.dart';

/// Finding and connecting to a device.
class ScanScreen extends StatelessWidget {
  const ScanScreen({super.key, required this.controller});

  final DfuController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final compact = WindowSize.of(MediaQuery.sizeOf(context).width) == WindowSize.compact;
    // Empty states sit lower, nearer the middle of a tall window.
    final listing = !kIsWeb && state.problem == null && (state.devices.isNotEmpty || state.scan == ScanStatus.scanning);
    final lead = listing || isShort(context) ? 0.0 : MediaQuery.sizeOf(context).height * 0.14;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar(title: Text('MCUmgr DFU')),
          SliverSafeArea(
            top: false,
            sliver: SliverPadding(
              padding: EdgeInsets.fromLTRB(compact ? Space.l : Space.xl, Space.l + lead, compact ? Space.l : Space.xl, Space.l),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: SharedAxisSwitcher(position: state.devices.length.clamp(0, 1), child: _content(context, state)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, DfuState state) {
    final scheme = Theme.of(context).colorScheme;
    if (state.problem case final problem?) {
      final (icon, title, message) = switch (problem) {
        BleProblem.unsupported => (
          Icons.bluetooth_disabled,
          'Bluetooth LE isn’t available',
          kIsWeb
              ? 'This browser has no Web Bluetooth. Open the example in Chrome or Edge.'
              : 'This device has no Bluetooth LE radio the app can use.',
        ),
        BleProblem.poweredOff => (
          Icons.bluetooth_disabled,
          'Bluetooth is off',
          kIsWeb ? 'Turn Bluetooth on, then scan again.' : 'Turn Bluetooth on and the scan starts by itself.',
        ),
        BleProblem.unauthorized => (
          Icons.lock_outline,
          'Bluetooth permission needed',
          'Allow this app to use Bluetooth in your system settings, then scan again.',
        ),
      };
      return Showcase(
        key: ValueKey(problem),
        badge: ShapeBadge(shape: MaterialShapes.gem, icon: icon, color: scheme.errorContainer, onColor: scheme.onErrorContainer, size: 96),
        title: title,
        message: message,
        children: [
          const SizedBox(height: Space.xxl),
          _scanButton(context, 'Scan again'),
          if (problem == BleProblem.unauthorized && !kIsWeb) ...[
            const SizedBox(height: Space.s),
            OutlinedButton(style: mediumButton(context), onPressed: AppSettings.openAppSettings, child: const Text('Open settings')),
          ],
        ],
      );
    }

    if (kIsWeb) {
      final connecting = state.connectingId != null;
      final choosing = state.scan == ScanStatus.scanning;
      if (connecting || choosing) {
        return Showcase(
          key: ValueKey(connecting ? 'web-connecting' : 'web-choosing'),
          badge: const SizedBox.square(dimension: 96, child: Center(child: ShapeLoader(size: 32))),
          title: connecting ? 'Connecting to your device' : 'Choose a device in your browser',
        );
      }
      return Showcase(
        key: const ValueKey('web-idle'),
        badge: ShapeBadge(
          shape: MaterialShapes.cookie9Sided,
          icon: Icons.bluetooth_searching,
          color: scheme.primaryContainer,
          onColor: scheme.onPrimaryContainer,
          size: 96,
        ),
        title: 'Find your device',
        message: 'Power on your board, then choose it in your browser.',
        children: [
          const SizedBox(height: Space.xxl),
          _scanButton(context, 'Choose a device'),
        ],
      );
    }

    if (state.devices.isEmpty && state.scan != ScanStatus.scanning) {
      final firstRun = state.scan == ScanStatus.idle;
      return Showcase(
        key: ValueKey(firstRun),
        badge: ShapeBadge(
          shape: firstRun ? MaterialShapes.cookie9Sided : MaterialShapes.pentagon,
          icon: firstRun ? Icons.bluetooth_searching : Icons.search_off,
          color: firstRun ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          onColor: firstRun ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          size: 96,
        ),
        title: firstRun ? 'Find your device' : 'No devices found',
        message: firstRun ? 'Power on your board, then scan.' : 'Check that your device is on and nearby.',
        children: [
          const SizedBox(height: Space.xxl),
          _scanButton(context, firstRun ? 'Scan for devices' : 'Scan again'),
        ],
      );
    }

    final smp = <BleDevice>[], other = <BleDevice>[];
    for (final device in state.devices.values) {
      (DfuController.isSmpDevice(device) ? smp : other).add(device);
    }
    return Column(
      key: const ValueKey('devices'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Nearby devices', style: Theme.of(context).textTheme.titleMedium)),
            if (state.scan == ScanStatus.scanning) ...[
              const ShapeLoader(size: 24),
              const SizedBox(width: Space.s),
              TextButton(onPressed: controller.stopScan, child: const Text('Stop')),
            ] else
              TextButton.icon(onPressed: controller.scan, icon: const Icon(Icons.refresh), label: const Text('Scan again')),
          ],
        ),
        const SizedBox(height: Space.m),
        if (state.devices.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xxxl),
            child: Text(
              'Looking for devices…',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ..._group(context, 'MCUmgr devices', smp),
        if (other.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Other Bluetooth devices (${other.length})', style: _groupStyle(context)),
            children: [Builder(builder: (_) => Column(children: _rows(other, advertised: false)))],
          ),
      ],
    );
  }

  List<Widget> _group(BuildContext context, String title, List<BleDevice> devices) {
    if (devices.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: Space.m, bottom: Space.s),
        child: Text(title, style: _groupStyle(context)),
      ),
      ..._rows(devices, advertised: true),
    ];
  }

  TextStyle? _groupStyle(BuildContext context) {
    final theme = Theme.of(context);
    return theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant);
  }

  List<Widget> _rows(List<BleDevice> devices, {required bool advertised}) => [
    for (final (index, device) in devices.indexed)
      Padding(
        key: ValueKey(device.deviceId),
        padding: const EdgeInsets.only(bottom: 2),
        child: _DeviceTile(
          device: device,
          advertised: advertised,
          first: index == 0,
          last: index == devices.length - 1,
          connecting: controller.state.connectingId == device.deviceId,
          onTap: controller.state.busy ? null : () => controller.connect(device),
        ),
      ),
  ];

  Widget _scanButton(BuildContext context, String label) => FilledButton.icon(
    // Not while the update covers this screen: Return would reach it.
    autofocus: focusesPrimary && !controller.state.inUpdate,
    style: mediumButton(context),
    onPressed: controller.scan,
    icon: const Icon(Icons.bluetooth_searching),
    label: Text(label),
  );
}

/// One row of the grouped device list: large outer corners, small inner ones.
class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.device,
    required this.first,
    required this.last,
    required this.connecting,
    required this.advertised,
    this.onTap,
  });

  final BleDevice device;
  final bool first, last, connecting, advertised;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const outer = Radius.circular(20), inner = Radius.circular(4);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: first ? outer : inner, bottom: last ? outer : inner),
    );
    return Material(
      color: scheme.surfaceContainer,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        minTileHeight: 72,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.l),
        onTap: onTap,
        leading: Container(
          width: 40,
          height: 40,
          decoration: ShapeDecoration(
            color: advertised ? scheme.primaryContainer : scheme.surfaceContainerHighest,
            shape: MaterialShapeBorder(shape: MaterialShapes.cookie4Sided),
          ),
          child: Icon(
            advertised ? Icons.memory : Icons.bluetooth,
            size: 20,
            color: advertised ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          ),
        ),
        title: Text(device.name?.isNotEmpty == true ? device.name! : 'Unnamed device', maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${device.rssi == null ? '' : '${device.rssi} dBm · '}${_shortId(device.deviceId)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontFeatures: tabular),
        ),
        trailing: connecting ? const ShapeLoader(size: 32) : const Icon(Icons.chevron_right),
      ),
    );
  }

  /// Apple platforms give devices a long UUID, so keep the ends that tell two apart.
  static String _shortId(String id) => id.length <= 20 ? id : '${id.substring(0, 8)}…${id.substring(id.length - 4)}';
}
