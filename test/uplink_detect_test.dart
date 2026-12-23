import 'package:flutter_test/flutter_test.dart';
import 'package:maofan_router/data/models.dart';
import 'package:maofan_router/data/uplink_detect.dart';

void main() {
  test('bypass router LAN interface with default route is detected as bypass', () {
    final lan = NetworkInterfaceDetail.fromJson({
      'interface': 'lan',
      'proto': 'static',
      'up': true,
      'device': 'br-lan',
      'l3_device': 'br-lan',
      'route': [
        {'target': '0.0.0.0', 'mask': 0, 'nexthop': '192.168.2.1'},
      ],
    });
    expect(lan.hasDefaultRoute4, isTrue);
    expect(lan.hasDefaultRoute, isTrue);
    expect(lan.isUplink, isTrue);
    expect(lan.gateway, '192.168.2.1');

    final wan = NetworkInterfaceDetail.fromJson({
      'interface': 'wan',
      'proto': 'pppoe',
      'up': false,
      'device': 'pon',
    });
    expect(wan.hasDefaultRoute, isFalse);
    expect(wan.isUplink, isFalse);

    final devices = {
      'br-lan': const NetworkDeviceStatus(
        name: 'br-lan',
        up: true,
        carrier: true,
        bridgeMembers: ['lan1', 'lan2'],
      ),
      'lan1': const NetworkDeviceStatus(
        name: 'lan1',
        up: true,
        carrier: true,
      ),
      'lan2': const NetworkDeviceStatus(
        name: 'lan2',
        up: true,
        carrier: true,
      ),
    };
    final ifaces = [lan, wan];
    expect(detectUplinkMode(ifaces), UplinkMode.bypass);
    // Without gateway MAC resolution two active members are ambiguous: do not
    // label every plugged-in LAN port as uplink.
    expect(
      computeUplinkPortNames(interfaces: ifaces, devices: devices),
      isEmpty,
    );
    expect(
      computeUplinkPortNames(
        interfaces: ifaces,
        devices: devices,
        bypassPort: 'lan1',
      ),
      {'lan1'},
    );
    expect(
      uplinkLabelsForPort(
        portName: 'lan1',
        interfaces: ifaces,
        devices: devices,
        bypassPort: 'lan1',
      ),
      ['LAN'],
    );
    expect(
      uplinkLabelsForPort(
        portName: 'lan2',
        interfaces: ifaces,
        devices: devices,
        bypassPort: 'lan1',
      ),
      isEmpty,
    );
  });

  test('bypass router marks the only active LAN member when unresolved', () {
    final lan = NetworkInterfaceDetail.fromJson({
      'interface': 'lan',
      'proto': 'static',
      'up': true,
      'device': 'br-lan',
      'l3_device': 'br-lan',
      'route': [
        {'target': '0.0.0.0', 'mask': 0, 'nexthop': '192.168.2.1'},
      ],
    });
    final devices = {
      'br-lan': const NetworkDeviceStatus(
        name: 'br-lan',
        up: true,
        carrier: true,
        bridgeMembers: ['lan1', 'lan2'],
      ),
      'lan1': const NetworkDeviceStatus(
        name: 'lan1',
        up: true,
        carrier: true,
      ),
      'lan2': const NetworkDeviceStatus(
        name: 'lan2',
        up: true,
        carrier: false,
      ),
    };
    expect(
      computeUplinkPortNames(interfaces: [lan], devices: devices),
      {'lan1'},
    );
  });

  test('main router picks lowest metric WAN and only marks its parent port', () {
    final wan = NetworkInterfaceDetail.fromJson({
      'interface': 'wan',
      'proto': 'pppoe',
      'up': true,
      'metric': 1,
      'device': 'pon',
      'l3_device': 'pppoe-wan',
      'route': [
        {'target': '0.0.0.0', 'mask': 0, 'nexthop': '100.64.0.1'},
      ],
    });
    final wan2 = NetworkInterfaceDetail.fromJson({
      'interface': 'wan2',
      'proto': 'pppoe',
      'up': true,
      'metric': 10,
      'device': 'pon2',
      'l3_device': 'pppoe-wan2',
      'route': [
        {'target': '0.0.0.0', 'mask': 0, 'nexthop': '100.64.0.2'},
      ],
    });
    final devices = {
      'pon': const NetworkDeviceStatus(name: 'pon', up: true, carrier: true),
      'pon2': const NetworkDeviceStatus(name: 'pon2', up: true, carrier: true),
      'lan1': const NetworkDeviceStatus(name: 'lan1', up: true, carrier: true),
    };
    // Interface order reversed on purpose: metric must win, not list order.
    final ifaces = [wan2, wan];
    expect(primaryUplinkInterface(ifaces)?.name, 'wan');
    expect(detectUplinkMode(ifaces), UplinkMode.dialup);
    expect(
      computeUplinkPortNames(interfaces: ifaces, devices: devices),
      {'pon'},
    );
    expect(
      uplinkLabelsForPort(
        portName: 'pon',
        interfaces: ifaces,
        devices: devices,
      ),
      ['WAN'],
    );
    expect(
      uplinkLabelsForPort(
        portName: 'pon2',
        interfaces: ifaces,
        devices: devices,
      ),
      isEmpty,
    );
  });

  test('only lowest-metric IPv4 egress is picked as default route', () {
    // mwan3 load balancing: wan (metric 1) and wan2 (metric 10) both have an
    // IPv4 default route; wan6/wan6_2 only have IPv6 default routes.
    final wans = <Map<String, dynamic>>[
      {
        'name': 'wan2',
        'role': 'wan',
        'up': true,
        'metric': 10,
        '_has_route4': true,
        '_has_route6': false,
      },
      {
        'name': 'wan6_2',
        'role': 'wan',
        'up': true,
        'metric': 20,
        '_has_route4': false,
        '_has_route6': true,
      },
      {
        'name': 'wan6',
        'role': 'wan',
        'up': true,
        'metric': 1,
        '_has_route4': false,
        '_has_route6': true,
      },
      {
        'name': 'wan',
        'role': 'wan',
        'up': true,
        'metric': 1,
        '_has_route4': true,
        '_has_route6': true,
      },
    ];
    final egress = pickPrimaryWanEgress(wans);
    expect(egress?['name'], 'wan');
    for (final w in wans) {
      w['is_default_route'] = identical(w, egress);
    }
    expect(
      wans.where((w) => w['is_default_route'] == true).map((w) => w['name']),
      ['wan'],
    );
    expect(wans.firstWhere((w) => w['name'] == 'wan2')['is_default_route'], isFalse);
    expect(wans.firstWhere((w) => w['name'] == 'wan6')['is_default_route'], isFalse);
    expect(wans.firstWhere((w) => w['name'] == 'wan6_2')['is_default_route'], isFalse);
  });

  test('IPv6 egress is picked only when no IPv4 default route exists', () {
    final wans = <Map<String, dynamic>>[
      {
        'name': 'wan6_2',
        'role': 'wan',
        'up': true,
        'metric': 20,
        '_has_route4': false,
        '_has_route6': true,
      },
      {
        'name': 'wan6',
        'role': 'wan',
        'up': true,
        'metric': 1,
        '_has_route4': false,
        '_has_route6': true,
      },
    ];
    expect(pickPrimaryWanEgress(wans)?['name'], 'wan6');
  });

  test('gatewayMacFromArp parses /proc/net/arp', () {
    const table = '''
IP address       HW type     Flags       HW address            Mask     Device
192.168.2.1      0x1         0x2         ec:cf:70:8b:92:09     *        br-lan
192.168.2.50     0x1         0x2         00:11:22:33:44:55     *        br-lan
''';
    expect(gatewayMacFromArp(table, '192.168.2.1'), 'EC:CF:70:8B:92:09');
    expect(gatewayMacFromArp(table, '192.168.2.99'), isNull);
  });

  test('PortInfo parses uplink marker', () {
    final port = PortInfo.fromJson({
      'name': 'lan1',
      'label': 'LAN1',
      'role': 'lan',
      'media': 'rj45',
      'up': true,
      'uplink': true,
    });
    expect(port.isUplink, isTrue);
  });
}