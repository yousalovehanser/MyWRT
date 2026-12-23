import 'package:flutter_test/flutter_test.dart';
import 'package:maofan_router/data/models.dart';
import 'package:maofan_router/data/uplink_detect.dart';

void main() {
  test('bypass router LAN interface with default route is detected as uplink', () {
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
        carrier: false,
      ),
    };
    final ports = computeUplinkPortNames(
      interfaces: [lan, wan],
      devices: devices,
    );
    expect(ports, {'lan1'});
    expect(
      uplinkLabelsForPort(
        portName: 'lan1',
        interfaces: [lan, wan],
        devices: devices,
      ),
      ['LAN'],
    );
  });

  test('main router WAN pppoe resolves uplink to pon port', () {
    final wan = NetworkInterfaceDetail.fromJson({
      'interface': 'wan',
      'proto': 'pppoe',
      'up': true,
      'device': 'pon',
      'l3_device': 'pppoe-wan',
      'route': [
        {'target': '0.0.0.0', 'mask': 0, 'nexthop': '100.64.0.1'},
      ],
    });
    final devices = {
      'pon': const NetworkDeviceStatus(name: 'pon', up: true, carrier: true),
      'lan1': const NetworkDeviceStatus(name: 'lan1', up: true, carrier: true),
    };
    expect(
      computeUplinkPortNames(interfaces: [wan], devices: devices),
      {'pon'},
    );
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