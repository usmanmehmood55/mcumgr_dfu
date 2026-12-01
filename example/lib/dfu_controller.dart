import 'dart:async';

import 'package:file_picker/file_picker.dart' show FilePicker;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mcumgr_dfu/mcumgr_dfu.dart';
import 'package:universal_ble/universal_ble.dart';

import 'mcuboot_image.dart';
import 'universal_ble_smp_transport.dart';

/// Why scanning can't start.
enum BleProblem { unsupported, poweredOff, unauthorized }

enum ScanStatus { idle, scanning, finished }

/// The step of one update. [DfuState.step] derives it from the device's
/// image slots, so reconnecting lands on the step the device is at.
enum DfuStep { upload, testBoot, confirm, done }

/// What the controller is doing right now. Only one thing at a time.
enum Activity { idle, connecting, reading, uploading, restarting, confirming }

/// One entry of the MCUboot image list.
class SlotImage {
  SlotImage.fromMap(Map<String, Object?> map)
    : slot = map['slot'] as int? ?? 0,
      version = '${map['version'] ?? '?'}',
      hash = map['hash'] is List<int> ? Uint8List.fromList(map['hash'] as List<int>) : null,
      active = map['active'] == true,
      confirmed = map['confirmed'] == true,
      pending = map['pending'] == true,
      bootable = map['bootable'] == true,
      permanent = map['permanent'] == true;

  final int slot;
  final String version;
  final Uint8List? hash;
  final bool active, confirmed, pending, bootable, permanent;
}

/// A failure shown in the current step. [canReconnect] means a new connection
/// may fix it.
class DfuIssue {
  const DfuIssue(this.title, this.message, {this.canReconnect = false});
  final String title, message;
  final bool canReconnect;
}

/// Everything the screens show. The controller mutates it and notifies.
class DfuState {
  BleProblem? problem;
  ScanStatus scan = ScanStatus.idle;

  /// In the order they were found, so the list doesn't move under a finger.
  final devices = <String, BleDevice>{};
  String? connectingId;

  String? deviceId, deviceName;
  bool linkUp = false;
  int writeSize = 0;
  List<SlotImage> images = const [];

  Uint8List? firmware;
  String? firmwareName;
  McubootImage? firmwareImage;

  /// Why the last chosen file can't be uploaded.
  String? firmwareProblem;
  bool reassembly = false;

  Activity activity = Activity.idle;
  int sent = 0, total = 0;
  DateTime? firstAck;
  bool erasing = false, cancelling = false;

  /// When the wait for a reset began.
  DateTime? waitingSince;
  Duration? get waiting => waitingSince == null ? null : DateTime.now().difference(waitingSince!);

  bool uploadedThisSession = false;
  Uint8List? uploadedHash;

  /// The image marked for a test boot, until a connection shows the result.
  Uint8List? testedHash;
  bool rolledBack = false;
  String? confirmedVersion;

  DfuIssue? issue;
  bool needsRepick = false;

  bool get inUpdate => deviceId != null;
  bool get busy => activity != Activity.idle;

  /// Work that leaving would interrupt.
  bool get working => activity == Activity.uploading || activity == Activity.restarting;
  SlotImage? get active => images.where((image) => image.active).firstOrNull;

  /// The image in the other slot: the upload, or the previous image after a
  /// test boot swapped them.
  SlotImage? get candidate => images.where((image) => !image.active && image.hash != null).firstOrNull;

  Uint8List? get confirmationHash => uploadedHash ?? firmwareImage?.hash;

  bool get canConfirm {
    final running = active?.hash;
    return linkUp && active?.confirmed == false && running != null && listEquals(running, confirmationHash);
  }

  /// Whether a file can be chosen for the next upload.
  bool get canChoose => inUpdate && step == DfuStep.upload && !busy;

  /// Whether the chosen image is in the other slot already.
  bool get firmwareIsUploaded => firmwareImage != null && listEquals(firmwareImage!.hash, candidate?.hash);

  bool get firmwareIsRunning => firmwareImage != null && listEquals(firmwareImage!.hash, active?.hash);

  DfuStep get step {
    final active = this.active;
    if (confirmedVersion != null) return DfuStep.done;
    if (active == null) return DfuStep.upload;
    if (rolledBack || !active.confirmed) return DfuStep.confirm;
    final candidate = this.candidate;
    if (candidate != null && (candidate.pending || uploadedThisSession)) return DfuStep.testBoot;
    return DfuStep.upload;
  }

  /// What the device acknowledged in the last 10 seconds. Counting from the
  /// first acknowledgement leaves out what an earlier upload already sent.
  final _acks = <({DateTime at, int sent})>[];

  void startProgress(int size) {
    sent = 0;
    total = size;
    firstAck = null;
    _acks.clear();
  }

  void acknowledge(int bytes, DateTime now) {
    firstAck ??= now;
    erasing = false;
    sent = bytes;
    _acks.add((at: now, sent: bytes));
    while (_acks.length > 2 && now.difference(_acks.first.at) > const Duration(seconds: 10)) {
      _acks.removeAt(0);
    }
  }

  /// How long the device has been silent during an upload.
  Duration get silence => _acks.isEmpty ? Duration.zero : DateTime.now().difference(_acks.last.at);

  /// Bytes per second, recently.
  double? get rate {
    if (_acks.length < 2) return null;
    final seconds = DateTime.now().difference(_acks.first.at).inMilliseconds / 1000;
    final bytes = _acks.last.sent - _acks.first.sent;
    return seconds < 1 || bytes <= 0 ? null : bytes / seconds;
  }

  Duration? get remaining {
    final rate = this.rate;
    return rate == null ? null : Duration(seconds: ((total - sent) / rate).round());
  }
}

/// A short message for a snackbar, optionally with a retry.
class DfuNotice {
  const DfuNotice(this.message, {this.retry});
  final String message;
  final Future<void> Function()? retry;
}

/// Ends a step that the user left by disconnecting.
class _Left implements Exception {}

/// Drives one firmware update of one device and keeps [state] in step with
/// what the device reports.
class DfuController extends ChangeNotifier {
  final state = DfuState();
  final _notices = StreamController<DfuNotice>.broadcast();
  Stream<DfuNotice> get notices => _notices.stream;

  UniversalBleSmpTransport? _transport;
  McuMgrClient? _client;
  StreamSubscription<SmpConnection>? _linkWatch;
  StreamSubscription<BleDevice>? _scanResults;
  StreamSubscription<AvailabilityState>? _availability;
  Timer? _scanTimer, _scanUpdate, _eraseTimer, _ticker;
  int _generation = 0;
  bool _cancelUpload = false, _expectReset = false, _disposed = false;

  /// Goes up on every disconnect, so work started before it stops and leaves
  /// the state alone.
  int _session = 0;
  Future<void> _closing = Future.value();
  DateTime _lastProgress = DateTime(0);

  void _update(void Function(DfuState state) change) {
    if (_disposed) return;
    change(state);
    notifyListeners();
  }

  // Scanning

  Future<void> scan() async {
    if (state.scan == ScanStatus.scanning || state.inUpdate || state.busy) return;
    if (kIsWeb) return _chooseWebDevice();
    final problem = await _checkBluetooth();
    _update((s) {
      s.problem = problem;
      s.devices.clear();
    });
    _availability ??= UniversalBle.availabilityStream.listen(_availabilityChanged);
    if (problem != null) return;
    await _scanResults?.cancel();
    _scanResults = UniversalBle.scanStream.listen((device) {
      final known = state.devices[device.deviceId];
      // Advertisements and scan responses can each carry part of this.
      if (device.name?.isEmpty ?? true) device.name = known?.name;
      if (known != null && device.services.isEmpty) device.services = known.services;
      if (device.name == null && !isSmpDevice(device)) return;
      // The scan rows only display name, signal and SMP capability. Signal
      // changes constantly, so it reaches the screen at most twice a second.
      if (known != null && known.name == device.name && isSmpDevice(known) == isSmpDevice(device)) {
        state.devices[device.deviceId] = device;
        if (known.rssi == device.rssi || (_scanUpdate?.isActive ?? false)) return;
        _scanUpdate = Timer(const Duration(milliseconds: 500), () => _update((_) {}));
        return;
      }
      _update((s) => s.devices[device.deviceId] = device);
    });
    _update((s) => s.scan = ScanStatus.scanning);
    try {
      await UniversalBle.startScan();
    } catch (error) {
      await stopScan();
      _notices.add(DfuNotice('Scanning failed: $error', retry: scan));
      return;
    }
    _scanTimer = Timer(const Duration(seconds: 15), stopScan);
  }

  Future<void> _chooseWebDevice() async {
    _update((s) {
      s.problem = null;
      s.scan = ScanStatus.scanning;
    });
    final BleDevice picked;
    try {
      picked = await _requestDevice();
    } catch (error) {
      final problem = await _checkBluetooth();
      _update((s) {
        s.problem = problem;
        s.scan = ScanStatus.idle;
      });
      if (problem == null && !_closedChooser(error)) _notices.add(DfuNotice('Choosing a device failed: $error', retry: scan));
      return;
    }
    _update((s) => s.scan = ScanStatus.idle);
    await connect(picked);
  }

  /// Web only: opens the browser's chooser. It needs a click, so call it first.
  Future<BleDevice> _requestDevice() =>
      UniversalBle.requestDevice(scanFilter: ScanFilter(withServices: [UniversalBleSmpTransport.service]));

  /// Whether the user closed the chooser, as opposed to the browser failing.
  static bool _closedChooser(Object error) => '$error'.contains('UserCancelledDialogError') || '$error'.contains('DeviceNotFoundError');

  /// Shows Bluetooth going off, and picks the scan up again when it is back.
  /// Only watched once the user scans, because iOS and macOS ask for permission
  /// as soon as the app looks at Bluetooth.
  void _availabilityChanged(AvailabilityState availability) {
    switch (availability) {
      case AvailabilityState.poweredOff || AvailabilityState.unauthorized:
        unawaited(stopScan());
        _update((s) {
          s.devices.clear();
          s.problem = availability == AvailabilityState.poweredOff ? BleProblem.poweredOff : BleProblem.unauthorized;
        });
      case AvailabilityState.poweredOn when state.problem != null:
        _update((s) => s.problem = null);
        if (!state.inUpdate && !state.busy) unawaited(scan());
      default:
        break;
    }
  }

  /// Whether [device] advertises the SMP service. Not every MCUmgr device does.
  static bool isSmpDevice(BleDevice device) => device.services.contains(UniversalBleSmpTransport.service);

  Future<void> stopScan() async {
    _scanTimer?.cancel();
    if (state.scan != ScanStatus.scanning) return;
    _update((s) => s.scan = ScanStatus.finished);
    await UniversalBle.stopScan().catchError((Object _) {});
  }

  Future<BleProblem?> _checkBluetooth() async {
    try {
      if (!kIsWeb) await UniversalBle.requestPermissions();
    } catch (_) {
      return BleProblem.unauthorized;
    }
    try {
      return switch (await UniversalBle.getBluetoothAvailabilityState()) {
        AvailabilityState.unsupported => BleProblem.unsupported,
        AvailabilityState.unauthorized => BleProblem.unauthorized,
        AvailabilityState.poweredOff => BleProblem.poweredOff,
        _ => null,
      };
    } catch (_) {
      return kIsWeb ? BleProblem.unsupported : null;
    }
  }

  // Connecting

  Future<void> connect(BleDevice device) async {
    if (state.busy) return;
    if (!kIsWeb) await stopScan();
    _update((s) {
      s.connectingId = device.deviceId;
      s.activity = Activity.connecting;
    });
    try {
      await _closing;
      await _attach(device.deviceId);
      _update((s) => s.deviceName = device.name);
    } catch (error) {
      _notices.add(DfuNotice('Couldn’t connect to ${device.name ?? device.deviceId}. ${_describe(error)}', retry: () => connect(device)));
    } finally {
      _update((s) {
        s.connectingId = null;
        s.activity = Activity.idle;
      });
    }
  }

  /// Connects to [id], opens SMP on a new transport and reads the slots.
  Future<void> _attach(String id) async {
    final session = _session;
    await UniversalBle.connect(id, timeout: const Duration(seconds: 15));
    final transport = UniversalBleSmpTransport(id, ++_generation);
    final client = McuMgrClient(transport);
    try {
      if (session != _session) throw _Left();
      await client.open();
      final images = await client.images();
      if (session != _session) throw _Left();
      _transport = transport;
      _client = client;
      _update((s) {
        s.deviceId = id;
        s.linkUp = true;
        s.writeSize = transport.maximumWriteSize;
        s.images = images.map(SlotImage.fromMap).toList();
        s.needsRepick = false;
      });
      _readTestResult();
    } catch (_) {
      await client.close().catchError((Object _) {});
      await transport.dispose();
      // Leave the link alone if the user already connected to it again.
      if (session == _session || id != state.connectingId && id != state.deviceId) {
        await UniversalBle.disconnect(id).catchError((Object _) {});
      }
      rethrow;
    }
    _linkWatch = transport.connectionUpdates.listen((connection) {
      if (!connection.isConnected && !_expectReset) unawaited(_linkLost());
    });
  }

  /// After a test boot, the device runs the tested image or went back to the
  /// old one. An image that is still pending hasn't been tried yet.
  void _readTestResult() {
    final tested = state.testedHash;
    if (tested == null || state.images.any((image) => image.pending && listEquals(image.hash, tested))) return;
    _update((s) {
      s.rolledBack = !listEquals(s.active?.hash, tested);
      s.testedHash = null;
    });
    unawaited(state.rolledBack ? HapticFeedback.errorNotification() : HapticFeedback.successNotification());
  }

  Future<void> _linkLost() async {
    _cancelUpload = true;
    await _detach();
    _update((s) => s.linkUp = false);
  }

  Future<void> _detach({String? disconnect}) async {
    final client = _client, transport = _transport;
    _client = null;
    _transport = null;
    await _linkWatch?.cancel();
    _linkWatch = null;
    await client?.close().catchError((Object _) {});
    await transport?.dispose();
    if (disconnect != null) await UniversalBle.disconnect(disconnect).catchError((Object _) {});
  }

  Future<void> reconnect() => _step(Activity.connecting, () async {
    final id = state.deviceId!;
    if (state.linkUp) await _detach(disconnect: id);
    await _attach(id);
    _update((s) => s.issue = null);
  }, failure: 'Couldn’t reconnect');

  /// Web only: the browser lost track of the device, so the user picks it again.
  Future<void> pickAgain() async {
    final BleDevice picked;
    try {
      picked = await _requestDevice();
    } catch (error) {
      if (!_closedChooser(error)) _notices.add(DfuNotice('Choosing a device failed: $error', retry: pickAgain));
      return;
    }
    _update((s) => s.issue = null);
    if (picked.deviceId == state.deviceId) return reconnect();
    // Another device: what happened on the first one doesn't apply to it.
    await disconnect();
    await connect(picked);
  }

  /// Leaves the device at once and closes the link behind it. The chosen image
  /// and the upload option stay for the next device.
  Future<void> disconnect() {
    _session++;
    _cancelUpload = true;
    _expectReset = false;
    _eraseTimer?.cancel();
    _ticker?.cancel();
    final id = state.deviceId;
    _update((s) {
      s
        ..deviceId = null
        ..deviceName = null
        ..linkUp = false
        ..images = const []
        ..activity = Activity.idle
        ..erasing = false
        ..cancelling = false
        ..waitingSince = null
        ..uploadedThisSession = false
        ..uploadedHash = null
        ..testedHash = null
        ..rolledBack = false
        ..confirmedVersion = null
        ..issue = null
        ..needsRepick = false;
    });
    return _closing = _detach(disconnect: id);
  }

  /// Leaves a device that is restarting, which it finishes on its own.
  Future<void> stopWaiting() {
    _notices.add(const DfuNotice('The device finishes restarting on its own. Connect again to see which image it runs.'));
    return disconnect();
  }

  // Upload

  Future<void> pickFirmware() async {
    final session = _session;
    final file = await FilePicker.pickFile(dialogTitle: 'Signed MCUboot image (.bin)');
    if (file == null || session != _session || state.busy) return;
    final bytes = await file.readAsBytes();
    if (session != _session || state.busy) return;
    setFirmware(bytes, file.name);
  }

  static const demoFirmwareVersions = ['1.0.0', '1.0.1', '1.0.2'];
  static const demoBoards = {
    'nRF52832': 'nRF52 DK',
    'nRF52840': 'nRF52840 DK',
    'nRF54L15': 'nRF54L15 DK',
  };

  String? get connectedDemoBoard {
    for (final chip in demoBoards.keys) {
      if (state.deviceName == 'MCUmgr $chip') return chip;
    }
    return null;
  }

  String? get suggestedDemoVersion {
    final running = state.active?.version;
    if (connectedDemoBoard == null || running == null) return null;
    final index = demoFirmwareVersions.indexOf(
      running.replaceFirstMapped(RegExp(r'^(\d+\.\d+\.\d+)[+.]0$'), (match) => match[1]!),
    );
    return index >= 0 && index + 1 < demoFirmwareVersions.length ? demoFirmwareVersions[index + 1] : null;
  }

  static String _demoAssetName(String chip, String version) => 'mcumgr-demo-${chip.toLowerCase()}-$version.signed.bin';

  static Future<Uint8List> _loadDemoFirmware(String chip, String version) async {
    final data = await rootBundle.load('assets/firmware/${_demoAssetName(chip, version)}');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static Future<McubootImage> demoImage(String chip, String version) async =>
      McubootImage.parse(await _loadDemoFirmware(chip, version));

  Future<void> selectDemoFirmware(String chip, String version, {bool continueIfStaged = false}) async {
    final session = _session;
    final image = await _loadDemoFirmware(chip, version);
    if (session != _session || state.busy) return;
    setFirmware(image, _demoAssetName(chip, version));
    if (continueIfStaged && state.step == DfuStep.upload && state.firmwareIsUploaded && !state.firmwareIsRunning) {
      skipUpload();
    }
  }

  /// Keeps the file only if it is an image MCUboot can boot.
  void setFirmware(Uint8List bytes, String name) => _update((s) {
    s.issue = null;
    s.firmwareProblem = null;
    s.firmwareName = name;
    try {
      s.firmwareImage = McubootImage.parse(bytes);
      s.firmware = bytes;
      // Choosing an image while confirming replaces what the device is compared with.
      if (s.step == DfuStep.confirm) s.uploadedHash = null;
    } on FormatException catch (error) {
      s.firmwareImage = null;
      s.firmware = null;
      s.firmwareProblem = error.message;
    }
  });

  void setReassembly(bool value) => _update((s) => s.reassembly = value);

  Future<void> upload() async {
    final session = _session, image = state.firmware!, hash = state.firmwareImage!.hash;
    _cancelUpload = false;
    _update((s) {
      s.startProgress(image.length);
    });
    // The device may erase slot 1 before answering the first request.
    _eraseTimer = Timer(const Duration(seconds: 3), () {
      if (state.sent == 0 && state.activity == Activity.uploading) _update((s) => s.erasing = true);
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _update((_) {}));
    try {
      await _step(
        Activity.uploading,
        () async {
          await _client!.upload(
            image,
            allowFragmentation: state.reassembly,
            cancelled: () => _cancelUpload,
            onProgress: (progress) {
              final now = DateTime.now();
              state.acknowledge((progress * image.length).round(), now);
              // Acknowledgements can come faster than the screen needs them.
              if (now.difference(_lastProgress) < const Duration(milliseconds: 100)) return;
              _lastProgress = now;
              _update((_) {});
            },
          );
          await _refresh();
          _update((s) {
            s.uploadedThisSession = true;
            s.uploadedHash = hash;
          });
          unawaited(HapticFeedback.successNotification());
        },
        failure: 'The upload stopped',
        retry: upload,
      );
    } finally {
      if (session == _session) {
        _eraseTimer?.cancel();
        _ticker?.cancel();
        _update((s) {
          s.erasing = false;
          s.cancelling = false;
        });
      }
    }
  }

  /// Goes on to the test boot with the image that is in slot 1 already.
  void skipUpload() => _update((s) {
    s.issue = null;
    s.uploadedThisSession = true;
  });

  void cancelUpload() => _update((s) {
    s.cancelling = true;
    _cancelUpload = true;
  });

  // Test boot, confirm and reset

  Future<void> testAndReset() => _step(Activity.restarting, () async {
    final hash = state.candidate!.hash!;
    await _client!.test(hash);
    _update((s) => s.testedHash = hash);
    await _resetAndReconnect();
  }, failure: 'The test boot failed');

  Future<void> confirm() => _step(Activity.confirming, () async {
    if (!state.canConfirm) {
      _update(
        (s) => s.issue = const DfuIssue('Confirmation blocked', 'Verify that the running image matches the firmware you intend to keep.'),
      );
      return;
    }
    final active = state.active!;
    await _client!.confirm(active.hash!);
    await _refresh();
    _update((s) => s.confirmedVersion = active.version);
    unawaited(HapticFeedback.successNotification());
  }, failure: 'Confirming failed');

  /// Resets an unconfirmed test boot, so MCUboot goes back to the previous image.
  Future<void> resetWithoutConfirming() => _step(Activity.restarting, () async {
    final previous = state.candidate;
    await _resetAndReconnect();
    final active = state.active;
    if (previous?.hash != null && active != null && active.confirmed && listEquals(active.hash, previous!.hash)) {
      _notices.add(DfuNotice('Rolled back to ${active.version}.'));
    } else {
      _update(
        (s) => s.issue = const DfuIssue(
          'Rollback could not be verified',
          'Read the image slots or check the device’s serial log to verify the running firmware.',
        ),
      );
    }
  }, failure: 'The reset failed');

  Future<void> resetDevice() => _step(Activity.restarting, _resetAndReconnect, failure: 'The reset failed');

  /// Starts over on the same device after a confirmed update or a rollback.
  void startOver() => _update((s) {
    s.confirmedVersion = null;
    s.rolledBack = false;
    s.testedHash = null;
    s.uploadedThisSession = false;
    s.uploadedHash = null;
    s.issue = null;
  });

  void dismissIssue() => _update((s) => s.issue = null);

  Future<void> refresh() => _step(Activity.reading, _refresh, failure: 'Reading the slots failed');

  Future<void> _refresh() async {
    final images = await _client!.images();
    _update((s) => s.images = images.map(SlotImage.fromMap).toList());
  }

  /// Resets the device, waits for the link to drop, and reconnects to the
  /// same device with a new transport generation. Stops if the user leaves.
  Future<void> _resetAndReconnect() async {
    final id = state.deviceId!, session = _session;
    final gone = _transport!.connectionUpdates.firstWhere((connection) => !connection.isConnected).timeout(const Duration(seconds: 30));
    unawaited(gone.then<void>((_) {}, onError: (Object _) {}));
    _expectReset = true;
    _update((s) => s.waitingSince = DateTime.now());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _update((_) {}));
    try {
      await _client!.reset();
      await gone;
      await _detach();
      if (session != _session) throw _Left();
      _expectReset = false;
      _update((s) => s.linkUp = false);
      // Swapping images can take a minute or more. On the web, a browser that
      // lost the device won't find it by waiting.
      final deadline = DateTime.now().add(const Duration(seconds: kIsWeb ? 60 : 120));
      while (true) {
        await Future<void>.delayed(const Duration(seconds: 3));
        if (session != _session) throw _Left();
        try {
          await _attach(id);
          return;
        } catch (_) {
          if (session != _session || DateTime.now().isBefore(deadline)) continue;
          _update((s) => s.needsRepick = kIsWeb);
          rethrow;
        }
      }
    } finally {
      if (session == _session) {
        _expectReset = false;
        _ticker?.cancel();
        _update((s) => s.waitingSince = null);
      }
    }
  }

  /// Runs one step. A busy device becomes a snackbar the user can retry from;
  /// anything else becomes an issue shown in the step.
  Future<void> _step(Activity activity, Future<void> Function() body, {required String failure, Future<void> Function()? retry}) async {
    if (state.busy) return;
    final session = _session;
    _update((s) {
      s.activity = activity;
      s.issue = null;
    });
    try {
      await body();
    } catch (error) {
      if (session != _session) return;
      if (error is McuMgrError && error.kind == McuMgrErrorKind.uploadCancelled) {
        if (state.linkUp) _notices.add(const DfuNotice('Upload cancelled. Upload the same image to resume.'));
      } else if (error is SmpCommandError && error.retryable) {
        _notices.add(DfuNotice('The device is busy. $failure.', retry: retry ?? () => _step(activity, body, failure: failure)));
      } else {
        final canReconnect = switch (error) {
          SmpCommandError() => false,
          McuMgrError(:final kind) => kind.retryAfterReconnect,
          _ => true,
        };
        _update((s) => s.issue = DfuIssue(failure, _describe(error), canReconnect: canReconnect));
        unawaited(HapticFeedback.errorNotification());
      }
    } finally {
      if (session == _session) _update((s) => s.activity = Activity.idle);
    }
  }

  /// What went wrong and, where the app knows, what to do about it.
  static String _describe(Object error) => switch (error) {
    McuMgrError(kind: McuMgrErrorKind.reassemblyRequired) =>
      'The link carries too little per write for this device. If its firmware reassembles SMP requests, enable SMP reassembly before uploading.',
    McuMgrError(kind: McuMgrErrorKind.uploadHashMismatch) => 'The device received a damaged image. Upload it again.',
    McuMgrError() => '${error.message}.',
    SmpCommandError() => switch (error.v1Result) {
      SmpV1Result.noMemory => 'The device ran out of memory. Check its SMP buffer settings.',
      SmpV1Result.notSupported => 'The firmware doesn’t support this command. Enable MCUmgr’s image and OS groups.',
      SmpV1Result.accessDenied => 'The device denied access. It may need pairing first.',
      SmpV1Result.badState => 'The device can’t do this in its current state. Read the slots again.',
      _ =>
        'The device refused the command (${error.group == null ? '' : 'group ${error.group}, '}code ${error.code}). Its serial console may say why.',
    },
    UniversalBleException(:final message) => message,
    TimeoutException() => 'The device didn’t answer in time. Check that it is powered and nearby.',
    _ => '$error',
  };

  @override
  void dispose() {
    _session++;
    _disposed = true;
    _cancelUpload = true;
    _scanTimer?.cancel();
    _scanUpdate?.cancel();
    _eraseTimer?.cancel();
    _ticker?.cancel();
    unawaited(_scanResults?.cancel());
    unawaited(_availability?.cancel());
    unawaited(_detach(disconnect: state.deviceId));
    unawaited(_notices.close());
    super.dispose();
  }
}
