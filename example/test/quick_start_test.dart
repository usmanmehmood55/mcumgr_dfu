import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mcumgr_dfu/mcumgr_dfu.dart';
import 'package:mcumgr_dfu_example/quick_start.dart';
import 'package:mcumgr_dfu_example/universal_ble_smp_transport.dart';
import 'package:universal_ble/universal_ble.dart';

/// A board with two slots that answers SMP over a fake Bluetooth link.
class _Board extends UniversalBlePlatform {
  static const id = 'board';

  /// What MCUboot does with an image marked for a test boot.
  bool acceptsImage = true;
  bool _linked = false;
  int _uploadSize = 0;
  List<Map<String, Object?>> slots = [
    {'slot': 0, 'version': '1.0.0', 'hash': _hash(1), 'active': true, 'confirmed': true, 'pending': false},
  ];

  static Uint8List _hash(int byte) => Uint8List.fromList(List.filled(32, byte));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<BleConnectionState> getConnectionState(String deviceId) async =>
      _linked ? BleConnectionState.connected : BleConnectionState.disconnected;

  @override
  Future<void> connect(
    String deviceId, {
    Duration? connectionTimeout,
    bool autoConnect = false,
    ConnectionPlatformConfig? platformConfig,
  }) async => _setLink(true);

  @override
  Future<void> disconnect(String deviceId) async => _setLink(false);

  void _setLink(bool linked) {
    _linked = linked;
    Future.delayed(const Duration(milliseconds: 5), () => updateConnection(id, linked));
  }

  @override
  Future<List<BleService>> discoverServices(
    String deviceId,
    bool withDescriptors, {
    DiscoverServicesPlatformConfig? platformConfig,
  }) async => [
    BleService(UniversalBleSmpTransport.service, [
      BleCharacteristic(UniversalBleSmpTransport.characteristic, const [
        CharacteristicProperty.notify,
        CharacteristicProperty.writeWithoutResponse,
      ], const []),
    ]),
  ];

  @override
  Future<void> setNotifiable(String deviceId, String service, String characteristic, BleInputProperty property) async {}

  @override
  Future<int> requestMtu(String deviceId, int expectedMtu) async => 247;

  @override
  Future<void> writeValue(String deviceId, String service, String characteristic, Uint8List value, BleOutputProperty property) async {
    final operation = value[0], group = value[5], command = value[7];
    final request = SmpCbor.decode(value.sublist(8)) as Map;
    final body = SmpCbor.encode(switch ((group, command)) {
      (1, 0) => _imageState(operation == 2 ? request : null),
      (1, 1) => _upload(request),
      _ => _reset(),
    });
    await Future<void>.delayed(const Duration(milliseconds: 3));
    updateCharacteristicValue(
      deviceId,
      characteristic,
      Uint8List.fromList([operation + 1, 0, body.length >> 8, body.length & 255, 0, group, value[6], command, ...body]),
      null,
      serviceId: service,
    );
  }

  Map<String, Object?> _imageState(Map? write) {
    if (write != null) {
      final slot = slots.firstWhere((slot) => '${slot['hash']}' == '${write['hash']}');
      slot[write['confirm'] == true ? 'confirmed' : 'pending'] = true;
    }
    return {'images': slots};
  }

  Map<String, Object?> _upload(Map request) {
    final offset = request['off'] as int, next = offset + (request['data'] as List).length;
    if (offset == 0) _uploadSize = request['len'] as int;
    if (next == _uploadSize) {
      slots = [
        slots.first,
        {'slot': 1, 'version': '1.0.1', 'hash': _hash(2), 'active': false, 'confirmed': false, 'pending': false},
      ];
    }
    return {'off': next};
  }

  Map<String, Object?> _reset() {
    Future.delayed(const Duration(milliseconds: 50), () {
      final swaps = slots.length > 1 && (slots[1]['pending'] == true ? acceptsImage : slots[0]['confirmed'] != true);
      if (swaps) {
        slots = [
          {...slots[1], 'slot': 0, 'active': true, 'pending': false},
          {...slots[0], 'slot': 1, 'active': false},
        ];
      }
      _setLink(false);
    });
    return {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Board board;
  final image = Uint8List(2000);

  setUp(() => UniversalBle.setInstance(board = _Board()));

  Future<bool> update({required bool works}) => updateFirmware(_Board.id, image, onProgress: (_) {}, deviceWorks: () async => works);

  test('keeps an image that works', () async {
    final progress = <double>[];
    final kept = await updateFirmware(_Board.id, image, onProgress: progress.add, deviceWorks: () async => true);
    expect(kept, isTrue);
    expect(progress.last, 1);
    expect(board.slots.first, containsPair('version', '1.0.1'));
    expect(board.slots.first, containsPair('confirmed', true));
  });

  test('reports an image that MCUboot did not keep', () async {
    board.acceptsImage = false;
    expect(await update(works: true), isFalse);
    expect(board.slots.first, containsPair('version', '1.0.0'));
  });

  test('rolls back an image that does not work', () async {
    expect(await update(works: false), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(board.slots.first, containsPair('version', '1.0.0'));
  });

  for (final path in ['../README.md', 'example.md']) {
    test('$path shows the code in quick_start.dart', () {
      String squeeze(String code) => code.replaceAll(RegExp(r'\s+'), ' ').trim();
      final source = squeeze(File('lib/quick_start.dart').readAsStringSync());
      final blocks = RegExp(r'```dart\n(.*?)```', dotAll: true).allMatches(File(path).readAsStringSync());
      expect(blocks, isNotEmpty);
      for (final block in blocks) {
        expect(source, contains(squeeze(block.group(1)!)));
      }
    });
  }
}
