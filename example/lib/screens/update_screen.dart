import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;

import 'package:material_ui/material_ui.dart';

import '../dfu_controller.dart';
import '../theme.dart';
import '../widgets/firmware_drop.dart';
import '../widgets/parts.dart';
import '../widgets/shapes.dart';

/// A button in the step's action bar. [onPressed] is null while disabled.
class _Action {
  const _Action(this.label, this.onPressed, {this.icon, this.note, this.autofocus = true});
  final String label;

  /// What it does to the device, shown under the button.
  final String? note;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Whether Return may press it without the user choosing it first.
  final bool autofocus;
}

/// What one step shows: its content and up to two actions.
class _StepView {
  const _StepView(this.body, {this.primary, this.secondary, this.centered = false});
  final Widget body;

  /// Whether the actions line up with a centred body.
  final bool centered;
  final _Action? primary, secondary;
}

/// The update of a connected device. Compact and medium windows fold the
/// device panel above the step; expanded windows put it in a side pane, and
/// short ones put it there with the step track.
class UpdateScreen extends StatelessWidget {
  const UpdateScreen({super.key, required this.controller, required this.onLeave});

  final DfuController controller;

  /// Disconnects, asking first while something is running.
  final VoidCallback onLeave;
  DfuState get state => controller.state;

  @override
  Widget build(BuildContext context) {
    final size = WindowSize.of(MediaQuery.sizeOf(context).width);
    final short = isShort(context);
    final sidePane = size == WindowSize.expanded || short && size != WindowSize.compact;
    // Pinned on phones, within thumb reach, and where they would be off screen.
    // Elsewhere, next to what they act on.
    final phone = size == WindowSize.compact;
    final low = MediaQuery.sizeOf(context).height < 760;
    final pinned = (phone || low && !sidePane) && !short && !hasLargeText(context);
    final gutter = size == WindowSize.compact ? Space.l : Space.xl;
    final view = _view(context);
    // Panel and steps as one group, so wide windows don't pull them apart.
    final group = sidePane && !short;
    const groupWidth = 16.0 + 360 + 24 + 640 + 24;
    final lead = group ? ((MediaQuery.sizeOf(context).height - 900) * 0.2).clamp(0.0, 120.0) : 0.0;
    final panel = DevicePanel(state: state, wide: true, onRefresh: state.busy || !state.linkUp ? null : controller.refresh);
    final track = StepTrack(step: state.step, failed: state.rolledBack);
    final actions = _ActionBar(key: const ValueKey('actions'), view: view, stacked: size == WindowSize.compact, short: short);

    final stepPane = SingleChildScrollView(
      // Pinned actions keep snackbars clear of the content; inline ones need
      // room to scroll past them.
      padding: EdgeInsets.fromLTRB(gutter, short ? 0 : Space.l + lead, gutter, pinned ? Space.l : Space.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!sidePane) ...[_compactPanel(context), SizedBox(height: short ? Space.m : Space.xl)],
              if (!(short && sidePane)) ...[track, SizedBox(height: short ? Space.l : (phone ? Space.xl : Space.xxl))],
              ..._notices(context),
              SharedAxisSwitcher(
                position: state.step.index,
                child: KeyedSubtree(
                  key: ValueKey((
                    state.step,
                    state.activity == Activity.restarting || state.activity == Activity.uploading ? state.activity : null,
                  )),
                  child: view.body,
                ),
              ),
              if (!pinned) ...[SizedBox(height: short ? Space.l : Space.xxl), actions],
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: _appBar(context, grouped: group, width: groupWidth),
      bottomNavigationBar: pinned && view.primary == null && view.secondary == null || !pinned
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: Space.m),
              child: Padding(
                padding: EdgeInsets.fromLTRB(gutter, Space.s, gutter, 0),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: SizedBox(width: double.infinity, child: actions),
                  ),
                ),
              ),
            ),
      body: SafeArea(
        top: false,
        bottom: !pinned || (view.primary == null && view.secondary == null),
        child: FirmwareDrop(
          enabled: state.canChoose,
          onDrop: controller.setFirmware,
          child: !sidePane
              ? stepPane
              : Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: group ? groupWidth : double.infinity),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (short)
                          SizedBox(
                            width: 304,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(Space.l, 0, 0, Space.l),
                              child: Column(
                                children: [
                                  track,
                                  const SizedBox(height: Space.l),
                                  _compactPanel(context),
                                ],
                              ),
                            ),
                          )
                        else
                          SizedBox(
                            width: 360 + Space.l,
                            child: SingleChildScrollView(
                              padding: EdgeInsets.fromLTRB(Space.l, lead, 0, Space.l),
                              child: Container(
                                padding: const EdgeInsets.all(Space.xl),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(28),
                                ),
                                child: panel,
                              ),
                            ),
                          ),
                        Expanded(child: stepPane),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  /// Over a group, as wide as the group, with the actions in the open.
  PreferredSizeWidget _appBar(BuildContext context, {required bool grouped, required double width}) {
    final reset = !state.busy && state.linkUp ? controller.resetDevice : null;
    final toolbarHeight = isShort(context) ? 48.0 : Theme.of(context).appBarTheme.toolbarHeight ?? kToolbarHeight;
    final bar = AppBar(
      toolbarHeight: toolbarHeight,
      centerTitle: grouped ? false : null,
      scrolledUnderElevation: grouped ? 0 : null,
      leading: IconButton(tooltip: 'Disconnect and go back', icon: const BackButtonIcon(), onPressed: onLeave),
      title: Text(state.deviceName ?? 'Firmware update'),
      actions: grouped
          ? [
              TextButton.icon(onPressed: reset, icon: const Icon(Icons.restart_alt), label: const Text('Reset device')),
              const SizedBox(width: Space.s),
              TextButton.icon(onPressed: onLeave, icon: const Icon(Icons.bluetooth_disabled), label: const Text('Disconnect')),
              const SizedBox(width: Space.l),
            ]
          : [
              SizedBox.square(
                dimension: toolbarHeight,
                child: Center(
                  child: PopupMenuButton<VoidCallback>(
                    tooltip: 'More',
                    icon: Icon(Icons.adaptive.more),
                    iconSize: 24,
                    onSelected: (action) => action(),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: controller.resetDevice,
                        enabled: reset != null,
                        child: const ListTile(leading: Icon(Icons.restart_alt), title: Text('Reset device')),
                      ),
                      PopupMenuItem(
                        value: onLeave,
                        child: const ListTile(leading: Icon(Icons.bluetooth_disabled), title: Text('Disconnect')),
                      ),
                    ],
                  ),
                ),
              ),
              // The horizontal glyph is 12 logical pixels wider than it is tall.
              if (Icons.adaptive.more == Icons.more_horiz) const SizedBox(width: 6),
            ],
    );
    if (!grouped) return bar;
    return PreferredSize(
      preferredSize: bar.preferredSize,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: bar,
        ),
      ),
    );
  }

  Widget _compactPanel(BuildContext context) {
    final active = state.active;
    final candidate = state.candidate;
    final running = switch (active) {
      null => 'Active image unknown',
      _ when state.linkUp => 'Running ${active.version}',
      _ => 'Last seen: ${active.version}',
    };
    final slotStatus = switch (candidate) {
      _ when state.linkUp && state.activity == Activity.uploading => 'Updating slot 1',
      null when !state.linkUp && state.images.isEmpty => 'Slot 1 unknown',
      null => 'Slot 1 empty',
      _ => 'Slot ${candidate.slot}: ${candidate.version}${candidate.pending ? ' (pending)' : ''}',
    };
    return Card.filled(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(state.linkUp ? Icons.bluetooth_connected : Icons.bluetooth_disabled),
        title: const Text('Device and slots'),
        subtitle: Text('$running · $slotStatus'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (context) => SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('Device and slots', style: Theme.of(context).textTheme.titleLarge)),
                          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
                        ],
                      ),
                      const SizedBox(height: Space.s),
                      DevicePanel(state: state, onRefresh: state.busy || !state.linkUp ? null : controller.refresh),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The link dropping and step failures, above the step content.
  List<Widget> _notices(BuildContext context) {
    final issue = state.issue;
    final connecting = state.activity == Activity.connecting;
    final reconnect = FilledButton.tonal(
      onPressed: state.busy ? null : controller.reconnect,
      child: Text(connecting ? 'Reconnecting…' : 'Reconnect'),
    );
    final Widget notice;
    if (state.activity == Activity.restarting) {
      return const [];
    } else if (state.needsRepick && !state.busy) {
      notice = NoticeCard(
        icon: Icons.bluetooth_searching,
        title: 'The browser lost the device',
        message: 'Browsers can only reconnect to a device they recently saw. Pick it in the chooser again.',
        action: FilledButton.tonal(onPressed: controller.pickAgain, child: const Text('Pick the device again')),
      );
    } else if (!state.linkUp) {
      notice = NoticeCard(
        icon: Icons.bluetooth_disabled,
        title: issue?.title ?? 'The device disconnected',
        message: [?issue?.message, 'This step and your chosen image are kept. Reconnect to continue.'].join(' '),
        error: issue != null,
        action: reconnect,
      );
    } else if (issue != null) {
      notice = NoticeCard(
        icon: Icons.error_outline,
        title: issue.title,
        message: issue.message,
        action: issue.canReconnect ? reconnect : FilledButton.tonal(onPressed: controller.dismissIssue, child: const Text('Dismiss')),
      );
    } else {
      return const [];
    }
    return [notice, const SizedBox(height: Space.xl)];
  }

  // Any step can lead to a reset, so waiting for one comes before the steps.
  _StepView _view(BuildContext context) => switch (state.step) {
    _ when state.activity == Activity.restarting => _restarting(context),
    DfuStep.upload => _upload(context),
    DfuStep.testBoot => _testBoot(context),
    DfuStep.confirm => _confirm(context),
    DfuStep.done => _done(context),
  };

  bool get _ready => state.linkUp && !state.busy;

  _StepView _restarting(BuildContext context) => _StepView(
    Showcase(
      badge: const ShapeLoader(size: 64, contained: true),
      title: state.linkUp ? 'Restarting device…' : 'Reconnecting…',
      message: 'Swapping images can take a minute or two.',
      children: [
        if (state.waiting case final waiting?) ...[
          const SizedBox(height: Space.s),
          Text(
            '${waiting.inMinutes}:${(waiting.inSeconds % 60).toString().padLeft(2, '0')} elapsed',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, fontFeatures: tabular),
          ),
        ],
      ],
    ),
    centered: true,
    secondary: _Action('Stop waiting', controller.stopWaiting),
  );

  _StepView _upload(BuildContext context) {
    final uploading = state.activity == Activity.uploading;
    final canUpload = _ready && state.firmware != null && !state.firmwareIsRunning;
    return _StepView(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (uploading) _Heading('Uploading ${state.firmwareImage?.version ?? 'firmware'}…') else const _Heading('Upload firmware'),
          const SizedBox(height: Space.xl),
          if (uploading)
            ProgressHero(state: state)
          else ...[
            if (state.firmwareProblem case final problem?) ...[
              NoticeCard(icon: Icons.error_outline, title: 'Can’t upload ${state.firmwareName}', message: problem),
              const SizedBox(height: Space.m),
            ],
            if (state.firmware == null)
              _FirmwareChoices(controller: controller)
            else
              _FileCard(state: state, onPick: state.busy ? null : (anchor) => _pickFirmware(anchor, controller)),
            if (state.firmwareIsRunning) ...[
              const SizedBox(height: Space.m),
              const NoticeCard(
                icon: Icons.info_outline,
                title: 'The device already runs this image',
                message: 'Its hash matches slot 0. Choose a build with a different version or content.',
                error: false,
              ),
            ],
            if (state.firmwareIsUploaded) ...[
              const SizedBox(height: Space.m),
              const NoticeCard(
                icon: Icons.info_outline,
                title: 'This image is already in slot 1',
                message: 'Its hash matches, so you can test boot it without uploading it again.',
                error: false,
              ),
            ],
            const SizedBox(height: Space.m),
            _UploadOptions(controller: controller),
          ],
        ],
      ),
      primary: uploading
          ? null
          : state.firmwareIsUploaded
          ? _Action('Continue to test boot', _ready ? controller.skipUpload : null, icon: Icons.arrow_forward)
          : _Action('Upload', canUpload ? controller.upload : null, icon: Icons.upload),
      secondary: uploading
          ? state.cancelling
                ? const _Action('Cancelling…', null)
                : _Action('Cancel upload', controller.cancelUpload)
          : state.firmwareIsUploaded
          ? _Action('Upload again', canUpload ? controller.upload : null)
          : null,
    );
  }

  _StepView _testBoot(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final candidate = state.candidate, active = state.active;
    final pending = candidate?.pending ?? false;
    return _StepView(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading('Test boot the new image', 'The device restarts into it. Nothing is permanent until you confirm it.'),
          const SizedBox(height: Space.xl),
          Container(
            padding: const EdgeInsets.all(Space.l),
            decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                Expanded(child: _Version('Running', active?.version ?? '?')),
                Icon(Icons.arrow_forward, color: scheme.onSurfaceVariant),
                const SizedBox(width: Space.l),
                Expanded(child: _Version('Ready to test', candidate?.version ?? '?', emphasis: true)),
              ],
            ),
          ),
          if (pending) ...[
            const SizedBox(height: Space.m),
            Text(
              'Slot 1 is already marked for a test boot. Reset to run it before you upload another image.',
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
      primary: _Action(
        pending ? 'Reset to test' : 'Reset and test boot',
        _ready && candidate?.hash != null ? controller.testAndReset : null,
        icon: Icons.restart_alt,
      ),
      secondary: state.uploadedThisSession && !pending ? _Action('Upload another', state.busy ? null : controller.startOver) : null,
    );
  }

  _StepView _confirm(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = state.active!;
    if (state.rolledBack) {
      return _StepView(
        Showcase(
          badge: ShapeBadge(shape: MaterialShapes.gem, icon: Icons.undo, color: scheme.errorContainer, onColor: scheme.onErrorContainer),
          title: 'The device booted ${active.version} again',
          message:
              'MCUboot didn’t keep the test image. It may have failed MCUboot’s checks or crashed while booting. '
              'Check the serial console, then upload again.',
        ),
        centered: true,
        primary: _Action('Upload again', state.busy ? null : controller.startOver, icon: Icons.upload),
      );
    }
    final previous = state.candidate?.version;
    return _StepView(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading(
            'Keep ${active.version}?',
            'The device is running it as a test. Check that it works, then confirm to keep it after every reset.',
          ),
          const SizedBox(height: Space.xl),
          _HashCheck(running: active.hash, expected: state.confirmationHash, uploaded: state.uploadedHash != null),
          if (state.firmwareProblem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: Space.s),
              child: Semantics(
                liveRegion: true,
                child: Text(problem, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.error)),
              ),
            ),
          if (state.uploadedHash == null || !state.canConfirm && state.linkUp)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Builder(
                builder: (anchor) => TextButton.icon(
                  onPressed: state.busy ? null : () => _pickFirmware(anchor, controller),
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(state.confirmationHash == null ? 'Choose firmware to verify' : 'Change verification image'),
                ),
              ),
            ),
        ],
      ),
      primary: _Action(
        state.activity == Activity.confirming ? 'Confirming…' : 'Confirm ${active.version}',
        _ready && state.canConfirm ? controller.confirm : null,
        icon: Icons.check,
        autofocus: false,
      ),
      secondary: _Action(
        'Reset without confirming',
        _ready ? controller.resetWithoutConfirming : null,
        note: 'Resetting goes back to ${previous ?? 'the previous image'}.',
      ),
    );
  }

  _StepView _done(BuildContext context) {
    return _StepView(
      Showcase(
        badge: FirmwareConfirmedBadge(size: WindowSize.of(MediaQuery.sizeOf(context).width) == WindowSize.compact ? 96 : 128),
        title: 'Firmware ${state.confirmedVersion} confirmed',
        message: 'The device keeps it after every reset.',
      ),
      centered: true,
      primary: _Action('Disconnect', onLeave, icon: Icons.bluetooth_disabled),
      secondary: _Action('Update again', controller.startOver),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, [this.message]);

  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: theme.textTheme.headlineMedium)),
        if (message case final message?) ...[
          const SizedBox(height: Space.s),
          Text(message, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ],
    );
  }
}

/// The evidence for confirming: whether the running image is the one that was
/// uploaded or chosen, and the hashes behind that.
class _HashCheck extends StatelessWidget {
  const _HashCheck({required this.running, required this.expected, required this.uploaded});

  final List<int>? running, expected;

  /// Whether [expected] was uploaded now, or chosen to compare with.
  final bool uploaded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final running = this.running, expected = this.expected;
    final matches = running != null && listEquals(running, expected);
    final source = uploaded ? 'the image you uploaded' : 'the image you chose';
    final (icon, color, text) = switch (expected) {
      null => (Icons.info_outline, scheme.onSurfaceVariant, 'Choose the image you meant to run, to compare it with the device.'),
      _ when matches => (Icons.verified_outlined, scheme.primary, 'Matches $source'),
      _ => (Icons.error_outline, scheme.error, 'Doesn’t match $source'),
    };
    final hashStyle = monospace.copyWith(fontSize: 12, color: scheme.onSurfaceVariant);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Space.l),
        decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: Space.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.xs,
                children: [
                  Text(text, style: theme.textTheme.titleMedium),
                  if (running != null) Text('Running ${abbreviatedHash(running)}', style: hashStyle),
                  if (expected != null && !matches) Text('Expected ${abbreviatedHash(expected)}', style: hashStyle),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The SMP reassembly switch, folded away under its current value.
class _UploadOptions extends StatefulWidget {
  const _UploadOptions({required this.controller});

  final DfuController controller;

  @override
  State<_UploadOptions> createState() => _UploadOptionsState();
}

class _UploadOptionsState extends State<_UploadOptions> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = widget.controller.state;
    final secondary = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return Card.filled(
      color: theme.colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        onExpansionChanged: (open) => setState(() => _open = open),
        title: const Text('Upload options'),
        // The switch says it while the tile is open.
        subtitle: _open ? null : Text(state.reassembly ? 'SMP reassembly on' : 'SMP reassembly off', style: secondary),
        children: [
          SwitchListTile(
            title: const Text('SMP reassembly'),
            subtitle: Text('Faster uploads. The device’s firmware must support it.', style: secondary),
            value: state.reassembly,
            onChanged: state.busy ? null : widget.controller.setReassembly,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              // With the button's own 12, its label lines up with the text above.
              padding: const EdgeInsets.fromLTRB(Space.xs, Space.s, Space.l, Space.s),
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Zephyr build option'),
                    content: const SelectableText('CONFIG_MCUMGR_TRANSPORT_BT_REASSEMBLY=y'),
                    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
                  ),
                ),
                child: const Text('Show Zephyr build option'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Version extends StatelessWidget {
  const _Version(this.label, this.version, {this.emphasis = false});

  final String label, version;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: Space.xs),
        Text(
          version,
          style: theme.textTheme.titleLarge?.copyWith(
            color: emphasis ? theme.colorScheme.primary : null,
            fontWeight: emphasis ? FontWeight.w700 : null,
          ),
        ),
      ],
    );
  }
}

const _browseFirmware = 'Browse for a signed .bin';

class _FirmwareChoices extends StatelessWidget {
  const _FirmwareChoices({required this.controller});

  final DfuController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final chip = controller.connectedDemoBoard;
    final suggestion = controller.suggestedDemoVersion;
    final enabled = state.linkUp && !state.busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chip != null) ...[
          Text(
            [
              DfuController.demoBoards[chip]!,
              if (state.active case final active?) 'Running ${active.version}',
            ].join(' · '),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: Space.s),
        ],
        FilledButton.tonal(
          onPressed: !enabled
              ? null
              : chip == null
              ? controller.pickFirmware
              : suggestion == null
              ? () => _chooseDemoVersion(context, controller, chip)
              : () => controller.selectDemoFirmware(chip, suggestion, continueIfStaged: true),
          child: Text(chip == null ? _browseFirmware : suggestion == null ? 'Choose a demo version' : 'Use demo $suggestion'),
        ),
        Wrap(
          spacing: Space.s,
          children: [
            if (chip != null && suggestion != null)
              TextButton(
                onPressed: enabled ? () => _chooseDemoVersion(context, controller, chip) : null,
                child: const Text('Other demo versions'),
              ),
            TextButton(
              onPressed: !enabled
                  ? null
                  : chip == null
                  ? () => _chooseDemoBoard(context, controller)
                  : controller.pickFirmware,
              child: Text(chip == null ? 'Choose a demo board' : _browseFirmware),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> _chooseDemoBoard(BuildContext context, DfuController controller) async {
  final device = controller.state.deviceId;
  final chip = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Choose a demo board'),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.s),
          child: Text('Match the model printed on your kit.'),
        ),
        for (final board in DfuController.demoBoards.entries)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: Space.xl),
            onTap: () => Navigator.pop(context, board.key),
            title: Text(board.value),
            subtitle: board.key == 'nRF52832' ? const Text('nRF52832') : null,
          ),
      ],
    ),
  );
  if (chip == null || !context.mounted || controller.state.deviceId != device || controller.state.busy) return;
  await _chooseDemoVersion(context, controller, chip);
}

Future<void> _chooseDemoVersion(BuildContext context, DfuController controller, String chip) async {
  final device = controller.state.deviceId;
  final images = Future.wait([
    for (final version in DfuController.demoFirmwareVersions) DfuController.demoImage(chip, version),
  ]);
  final version = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text('${DfuController.demoBoards[chip]} demo versions'),
      children: [
        FutureBuilder(
          future: images,
          builder: (context, snapshot) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, version) in DfuController.demoFirmwareVersions.indexed)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: Space.xl),
                    title: Text(version),
                    subtitle: switch (snapshot.data?[index].hash) {
                      final hash? when listEquals(hash, controller.state.active?.hash) => const Text('Running'),
                      final hash? when listEquals(hash, controller.state.candidate?.hash) => const Text('Already in slot 1'),
                      _ => null,
                    },
                    onTap: () => Navigator.pop(context, version),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
  if (version == null || !context.mounted || controller.state.deviceId != device || controller.state.busy) return;
  await controller.selectDemoFirmware(chip, version, continueIfStaged: true);
}

Future<void> _pickFirmware(BuildContext context, DfuController controller) async {
  final device = controller.state.deviceId;
  final chip = controller.connectedDemoBoard;
  final browse = await showDialog<bool>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Choose firmware'),
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: Space.xl),
          onTap: () => Navigator.pop(context, true),
          title: const Text(_browseFirmware),
        ),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: Space.xl),
          onTap: () => Navigator.pop(context, false),
          title: Text(chip == null ? 'Choose a demo board' : 'Choose a demo version'),
        ),
      ],
    ),
  );
  if (browse == null || !context.mounted || controller.state.deviceId != device || controller.state.busy) return;
  if (browse) {
    await controller.pickFirmware();
  } else if (chip == null) {
    await _chooseDemoBoard(context, controller);
  } else {
    await _chooseDemoVersion(context, controller, chip);
  }
}

class _FileCard extends StatelessWidget {
  const _FileCard({required this.state, required this.onPick});

  final DfuState state;

  /// Gets the card's context, to open the choices beside it.
  final void Function(BuildContext anchor)? onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final firmware = state.firmware!;
    return Card.filled(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.m),
        child: Row(
          children: [
            Icon(Icons.description_outlined, color: scheme.onPrimaryContainer),
            const SizedBox(width: Space.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Version ${state.firmwareImage?.version ?? '?'} · ${fileSize(firmware.length)}',
                    style: theme.textTheme.titleMedium?.copyWith(color: scheme.onPrimaryContainer),
                  ),
                  Text(
                    state.firmwareName ?? 'Image',
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onPrimaryContainer, fontFeatures: tabular),
                  ),
                ],
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: scheme.onPrimaryContainer),
              onPressed: onPick == null ? null : () => onPick!(context),
              child: const Text('Change'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The step's actions, the primary one first. New buttons can land where the
/// old ones were, so they ignore presses for a moment: a double tap on Upload
/// must not cancel the upload.
class _ActionBar extends StatefulWidget {
  const _ActionBar({super.key, required this.view, required this.stacked, required this.short});

  final _StepView view;
  final bool stacked, short;

  @override
  State<_ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends State<_ActionBar> {
  Timer? _settling;

  @override
  void didUpdateWidget(_ActionBar old) {
    super.didUpdateWidget(old);
    final before = old.view, now = widget.view;
    if (now.primary?.label == before.primary?.label && now.secondary?.label == before.secondary?.label) return;
    _settling?.cancel();
    _settling = Timer(const Duration(milliseconds: 500), () {});
  }

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  VoidCallback? _press(_Action action) {
    final onPressed = action.onPressed;
    if (onPressed == null) return null;
    return () {
      if (!(_settling?.isActive ?? false)) onPressed();
    };
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final primary = view.primary, secondary = view.secondary;
    final style = mediumButton(context);
    final theme = Theme.of(context);
    final note = secondary?.note;
    final buttons = [
      if (primary != null)
        FilledButton.icon(
          // A new button for every step, so each can take the focus.
          key: ValueKey((primary.label, primary.onPressed != null)),
          autofocus: primary.autofocus && focusesPrimary,
          style: style,
          onPressed: _press(primary),
          icon: primary.icon == null ? null : Icon(primary.icon),
          label: Text(primary.label),
        ),
      if (secondary != null)
        OutlinedButton(
          style: style,
          onPressed: _press(secondary),
          child: Text(secondary.label, textAlign: TextAlign.center),
        ),
    ];
    final centered = widget.stacked || view.centered && !widget.short;
    final controls = widget.stacked
        ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: Space.s, children: buttons)
        : Wrap(
            // A short window puts a centred body's badge beside its text instead.
            alignment: centered ? WrapAlignment.center : WrapAlignment.start,
            spacing: Space.m,
            runSpacing: Space.s,
            children: buttons,
          );
    if (note == null) return controls;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s,
      children: [
        controls,
        Text(
          note,
          textAlign: centered ? TextAlign.center : TextAlign.start,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
