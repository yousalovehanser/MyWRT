import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:maofan_router/data/lusion_compat.dart';

void main() {
  test('encodes and decodes Lusion device remarks as unpadded base64url', () {
    const name = '客厅电视 2F';
    final token = encodeLusionDeviceNameToken(name);
    expect(token.contains('='), isFalse);
    expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(token), isTrue);
    expect(decodeLusionDeviceNameToken(token), name);
  });

  test('parses lusion-device-names output with uppercase MAC keys', () {
    final token = encodeLusionDeviceNameToken('书房主机');
    final parsed = parseLusionDeviceNames(
      'aa:bb:cc:dd:ee:ff $token\r\ninvalid line\n',
    );
    expect(parsed, {'AA:BB:CC:DD:EE:FF': '书房主机'});
  });

  test('parses lusion-clients ports, stations, online and presence', () {
    final raw = jsonEncode({
      'ports': {'aa:bb:cc:dd:ee:ff': 'lan2'},
      'stations': {'11:22:33:44:55:66': 'phy0-ap0'},
      'online': ['AA:BB:CC:DD:EE:FF', '11:22:33:44:55:66'],
      'neigh': {'aa:bb:cc:dd:ee:ff': 'REACHABLE'},
      'has_neigh': 1,
      'presence': {
        'aa:bb:cc:dd:ee:ff': {'online_at': 1700000000, 'offline_at': 0},
        '22:22:22:22:22:22': {'online_at': 1699990000, 'offline_at': 1700000000},
      },
    });
    final meta = parseLusionClients(raw);
    expect(meta, isNotNull);
    expect(meta!.hasOnlineSet, isTrue);
    expect(meta.ports['aa:bb:cc:dd:ee:ff'], 'lan2');
    expect(meta.stations['11:22:33:44:55:66'], 'phy0-ap0');
    expect(meta.online, {'aa:bb:cc:dd:ee:ff', '11:22:33:44:55:66'});
    expect(meta.neigh['aa:bb:cc:dd:ee:ff'], 'REACHABLE');
    expect(meta.presence['aa:bb:cc:dd:ee:ff']?['online_at'], 1700000000);
    expect(meta.presence['22:22:22:22:22:22']?['offline_at'], 1700000000);
  });

  test('malformed lusion-clients output returns null', () {
    expect(parseLusionClients('not-json'), isNull);
    expect(parseLusionClients(''), isNull);
  });

  test('parses flowtable summary and detects active NPU offload', () {
    final summary = parseLusionFlowtableSummary(
      'version=1 source=flowtable sample=104023 interval_ms=3000 '
      'status=ok connections=152 hw=152 sw=0\n',
    );
    expect(summary, isNotNull);
    expect(summary!.connections, 152);
    expect(summary.hw, 152);
    expect(summary.sw, 0);
    expect(summary.npuActive, isTrue);
    expect(parseLusionFlowtableSummary('status=ok connections=1'), isNull);
    expect(parseLusionFlowtableSummary(''), isNull);
  });

  test('parses NSS load preferring the Avg column', () {
    const sample = 'CPU 0 Min Avg Max\n'
        'load 4% 18.5% 32%\n';
    expect(parseLusionNssLoad(sample), closeTo(18.5, 0.001));
    expect(parseLusionNssLoad('7%'), closeTo(7, 0.001));
    expect(parseLusionNssLoad('no percentages here'), isNull);
    expect(parseLusionNssLoad('101%'), isNull);
  });
}