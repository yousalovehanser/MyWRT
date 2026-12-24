import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:maofan_router/data/lusion_compat.dart';
import 'package:maofan_router/data/ubus_client.dart';

void main() {
  test('Lusion fallback snapshot maps clients, remarks, traffic and latency',
      () async {
    final aliasToken = encodeLusionDeviceNameToken('书房主机');
    final client = UbusClient(
      postOverride: (uri, body) async {
        final req = jsonDecode(body) as Map<String, dynamic>;
        final params = req['params'] as List<dynamic>;
        final obj = params[1] as String;
        final method = params[2] as String;
        final args = params.length > 3 && params[3] is Map
            ? Map<String, dynamic>.from(params[3] as Map)
            : <String, dynamic>{};
        final id = req['id'];
        Map<String, dynamic> ok(Object? data) => {
          'jsonrpc': '2.0',
          'id': id,
          'result': [0, data ?? <String, dynamic>{}],
        };
        if (obj == 'session' && method == 'login') {
          return jsonEncode(ok({'ubus_rpc_session': 'sid-lusion'}));
        }
        if (obj == 'system' && method == 'board') {
          return jsonEncode(ok({
            'model': 'SG350H',
            'hostname': 'Bypass',
            'release': {'description': 'ImmortalWrt 24.10'},
          }));
        }
        if (obj == 'system' && method == 'info') {
          return jsonEncode(ok({
            'uptime': 123,
            'memory': {'total': 1000, 'free': 500, 'available': 600},
          }));
        }
        if (obj == 'network.interface' && method == 'dump') {
          return jsonEncode(ok({
            'interface': [
              {
                'interface': 'lan',
                'proto': 'static',
                'up': true,
                'device': 'br-lan',
                'l3_device': 'br-lan',
                'ipv4-address': [
                  {'address': '192.168.2.11', 'mask': 24},
                ],
                'route': [
                  {'target': '0.0.0.0', 'mask': 0, 'nexthop': '192.168.2.1'},
                ],
              },
            ],
          }));
        }
        if (obj == 'network.wireless' && method == 'status') {
          return jsonEncode(ok({
            'radio0': {
              'config': {'band': '5g', 'channel': 36, 'htmode': 'HE80'},
              'interfaces': [
                {
                  'ifname': 'phy0-ap0',
                  'config': {'ssid': 'TestWiFi', 'encryption': 'psk2'},
                },
              ],
            },
          }));
        }
        if (obj == 'network.device' && method == 'status') {
          return jsonEncode(ok({
            'br-lan': {
              'up': true,
              'carrier': true,
              'bridge-members': ['lan1'],
            },
            'lan1': {
              'up': true,
              'carrier': true,
              'speed': '1000F',
              'statistics': {'rx_bytes': 1000, 'tx_bytes': 2000},
            },
          }));
        }
        if (obj == 'luci-rpc' && method == 'getDHCPLeases') {
          return jsonEncode(ok({
            'dhcp_leases': [
              {'macaddr': 'aa:bb:cc:dd:ee:01', 'ipaddr': '192.168.2.50', 'hostname': 'desktop'},
              {'macaddr': 'aa:bb:cc:dd:ee:02', 'ipaddr': '192.168.2.51', 'hostname': 'phone'},
              {'macaddr': 'aa:bb:cc:dd:ee:03', 'ipaddr': '192.168.2.53', 'hostname': 'old-tv'},
              {'macaddr': 'aa:bb:cc:dd:ee:04', 'ipaddr': '192.168.2.54', 'hostname': 'nas'},
            ],
          }));
        }
        if (obj == 'luci-rpc' && method == 'getHostHints') {
          return jsonEncode(ok({
            'AA:BB:CC:DD:EE:03': {
              'name': 'old-tv',
              'ipaddrs': ['192.168.2.53'],
            },
            'AA:BB:CC:DD:EE:04': {
              'name': 'nas',
              'ipaddrs': ['192.168.2.54'],
            },
          }));
        }
        if (obj == 'luci.vantage' && method == 'wired') {
          return jsonEncode(ok({
            'hosts': [
              {'mac': 'aa:bb:cc:dd:ee:01', 'port': 'lan2'},
            ],
          }));
        }
        if (obj == 'luci.client-traffic' && method == 'snapshot') {
          return jsonEncode(ok(<String, dynamic>{}));
        }
        if (obj == 'file' && method == 'exec') {
          final cmd = args['command'] as String? ?? '';
          if (cmd.endsWith('/lusion-clients')) {
            return jsonEncode(ok({
              'stdout': jsonEncode({
                'ports': {'AA:BB:CC:DD:EE:01': 'lan2'},
                'stations': {'AA:BB:CC:DD:EE:02': 'phy0-ap0'},
                'online': [
                  'aa:bb:cc:dd:ee:01',
                  'aa:bb:cc:dd:ee:02',
                  'aa:bb:cc:dd:ee:04',
                ],
                'neigh': {'AA:BB:CC:DD:EE:01': 'REACHABLE'},
                'has_neigh': 1,
                'presence': {
                  'aa:bb:cc:dd:ee:01': {'online_at': 1700000001, 'offline_at': 0},
                  'aa:bb:cc:dd:ee:03': {'online_at': 1699990000, 'offline_at': 1700000000},
                },
              }),
            }));
          }
          if (cmd.endsWith('/lusion-device-names')) {
            return jsonEncode(ok({
              'code': 0,
              'stdout': 'AA:BB:CC:DD:EE:01 $aliasToken\n',
            }));
          }
          if (cmd.endsWith('/lusion-client-traffic')) {
            return jsonEncode(ok({
              'stdout': jsonEncode({
                'available': true,
                'source': 'conntrack',
                'ips': {
                  '192.168.2.54': {
                    'download_bytes_per_sec': 2048,
                    'upload_bytes_per_sec': 512,
                    'total_download': 4096,
                    'total_upload': 1024,
                  },
                },
              }),
            }));
          }
          if (cmd.endsWith('/lusion-latency')) {
            return jsonEncode(ok({'code': 0, 'stdout': '1.8\n'}));
          }
          return jsonEncode(ok({'code': 0, 'stdout': ''}));
        }
        if (obj == 'file' && method == 'read') {
          final path = args['path'] as String? ?? '';
          if (path == '/proc/net/nf_flowtable_summary') {
            return jsonEncode(ok({
              'data': 'version=1 source=flowtable interval_ms=3000 '
                  'status=ok connections=152 hw=152 sw=0\n',
            }));
          }
          if (path == '/sys/kernel/debug/qca-nss-drv/stats/cpu_load_ubi') {
            return jsonEncode(ok({'data': 'load 4% 18% 32%\n'}));
          }
          return jsonEncode(ok({'data': ''}));
        }
        if (obj == 'uci' && method == 'get') {
          return jsonEncode(ok({'values': <String, dynamic>{}}));
        }
        return jsonEncode(ok(<String, dynamic>{}));
      },
    );
    addTearDown(client.dispose);

    await client.login(
      baseUrl: 'http://lusion.mywrt.local',
      username: 'root',
      password: '',
    );
    final res = await client.fetchLusionFallbackSnapshot();
    final snap = res.snapshot;

    expect(snap.wan.gatewayLatencyMs, closeTo(1.8, 0.001));
    expect(snap.radios.single.clients, 1);

    final desktop = snap.clients.firstWhere(
      (c) => c.mac == 'aa:bb:cc:dd:ee:01',
    );
    expect(desktop.name, '书房主机');
    expect(desktop.customName, '书房主机');
    expect(desktop.device, 'lan2');
    expect(desktop.access, '有线');
    expect(desktop.online, isTrue);

    final phone = snap.clients.firstWhere(
      (c) => c.mac == 'aa:bb:cc:dd:ee:02',
    );
    expect(phone.access, 'Wi-Fi');
    expect(phone.wireless?.device, 'phy0-ap0');
    expect(phone.wireless?.band, '5 GHz');

    final nas = snap.clients.firstWhere(
      (c) => c.mac == 'aa:bb:cc:dd:ee:04',
    );
    expect(nas.online, isTrue);
    expect(snap.features.accel.npuAvailable, isTrue);
    expect(snap.features.accel.npuActive, isTrue);
    expect(snap.features.accel.flowHw, 152);
    expect(snap.features.accel.flowConnections, 152);
    expect(snap.features.accel.flowSw, 0);
    expect(snap.features.accel.nssLoad, closeTo(18, 0.001));
    expect(snap.accounting.source, 'lusion-client-traffic');
    expect(snap.accounting.rates['aa:bb:cc:dd:ee:04']?.rx, closeTo(2048, 0.1));

    expect(snap.offlineClients, hasLength(1));
    final oldTv = snap.offlineClients.single;
    expect(oldTv.mac, 'aa:bb:cc:dd:ee:03');
    expect(oldTv.online, isFalse);
    expect(oldTv.lastSeen, 1700000000);
    expect(oldTv.state, 'STALE');
  });
}