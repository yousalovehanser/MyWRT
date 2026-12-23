import 'models.dart';

/// Shared route helpers used by both the full MaoFan/Lusion parser and the
/// OpenWrt fallback snapshot so "default route" detection stays consistent.
bool rawMapHasDefaultRoute4(Map<String, dynamic> m) {
  for (final r in asList(m['route'])) {
    final rm = asMap(r);
    final target = asStr(rm['target']);
    final mask = asInt(rm['mask']);
    if (target == '0.0.0.0' && (mask ?? -1) == 0) return true;
  }
  return false;
}

bool rawMapHasDefaultRoute6(Map<String, dynamic> m) {
  for (final r in asList(m['route'])) {
    final rm = asMap(r);
    final target = asStr(rm['target']);
    final mask = asInt(rm['mask']);
    if (target == '::' && (mask ?? 0) == 0) return true;
  }
  return false;
}

bool rawMapHasDefaultRoute(Map<String, dynamic> m) =>
    rawMapHasDefaultRoute4(m) || rawMapHasDefaultRoute6(m);

/// How the router currently reaches the internet, derived from routing facts
/// instead of a hard-coded device name.
enum UplinkMode {
  /// Default route exits through a dial-up WAN (PPPoE/PPP/QMI/NCM/WWAN...).
  dialup,

  /// Default route exits through a regular WAN (DHCP/static) or no live route.
  wanUplink,

  /// Default route exits through LAN/br-lan (single-arm bypass router).
  bypass,
}

const _dialupProtos = <String>{
  'pppoe',
  'ppp',
  'pppoa',
  'pptp',
  'l2tp',
  'qmi',
  'ncm',
  'mbim',
  'wwan',
  '3g',
};

bool _isLanUplinkDevice(String? dev, String? name) {
  final l = (dev ?? '').trim().toLowerCase();
  if (l == 'lan' || l.startsWith('br-lan')) return true;
  final n = (name ?? '').trim().toLowerCase();
  return n == 'lan';
}

bool _isDialupInterface(NetworkInterfaceDetail iface) {
  final proto = iface.proto.trim().toLowerCase();
  if (_dialupProtos.contains(proto)) return true;
  final dev = (iface.l3Device ?? '').trim().toLowerCase();
  final phys = (iface.device ?? '').trim().toLowerCase();
  return dev.startsWith('pppoe') || phys.startsWith('pppoe');
}

/// Picks the primary default-route interface: IPv4 default route first, then
/// the smallest route metric, so interface ordering from ubus cannot flip it.
NetworkInterfaceDetail? primaryUplinkInterface(
  List<NetworkInterfaceDetail> interfaces,
) {
  final links = interfaces.where((i) => i.isUplink).toList();
  if (links.isEmpty) return null;
  final v4 = links.where((i) => i.hasDefaultRoute4).toList();
  final pool = v4.isNotEmpty ? v4 : links;
  pool.sort((a, b) {
    final ma = a.metric ?? 1 << 30;
    final mb = b.metric ?? 1 << 30;
    final c = ma.compareTo(mb);
    if (c != 0) return c;
    return a.name.compareTo(b.name);
  });
  return pool.first;
}

/// Whether the router behaves as a dial-up gateway, regular WAN gateway or a
/// single-arm bypass router (LAN uplink -> main router).
UplinkMode detectUplinkMode(List<NetworkInterfaceDetail> interfaces) {
  final primary = primaryUplinkInterface(interfaces);
  if (primary == null) return UplinkMode.wanUplink;
  if (_isLanUplinkDevice(primary.l3Device ?? primary.device, primary.name)) {
    return UplinkMode.bypass;
  }
  if (_isDialupInterface(primary)) return UplinkMode.dialup;
  return UplinkMode.wanUplink;
}

/// Picks the single primary default-route egress from snapshot `wans` maps.
///
/// Multi-WAN load balancing (mwan3) can leave a default route on both `wan`
/// (low metric) and `wan2` (higher metric), and `wan6*` interfaces carry an
/// IPv6 default route. "默认路由" should describe only the primary egress:
/// prefer a live IPv4 default route, then the smallest route metric.
Map<String, dynamic>? pickPrimaryWanEgress(
  List<Map<String, dynamic>> wans,
) {
  final candidates = wans
      .where(
        (w) =>
            w['up'] == true &&
            (w['_has_route4'] == true || w['_has_route6'] == true),
      )
      .toList();
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) {
    final a4 = a['_has_route4'] == true ? 0 : 1;
    final b4 = b['_has_route4'] == true ? 0 : 1;
    if (a4 != b4) return a4.compareTo(b4);
    final ma = asInt(a['metric']) ?? (1 << 30);
    final mb = asInt(b['metric']) ?? (1 << 30);
    if (ma != mb) return ma.compareTo(mb);
    final ra = a['role'] == 'wan' ? 0 : 1;
    final rb = b['role'] == 'wan' ? 0 : 1;
    if (ra != rb) return ra.compareTo(rb);
    return (a['name'] ?? '').toString().compareTo(
      (b['name'] ?? '').toString(),
    );
  });
  return candidates.first;
}

/// Parses `/proc/net/arp` and returns the uppercase MAC for [ip], or null.
String? gatewayMacFromArp(String arpTable, String ip) {
  final target = ip.trim();
  if (target.isEmpty) return null;
  final macRe = RegExp(r'^[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}$');
  for (final line in arpTable.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase().startsWith('ip address')) {
      continue;
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length < 4 || parts[0] != target) continue;
    final mac = parts[3].toUpperCase();
    if (!macRe.hasMatch(mac) || mac == '00:00:00:00:00:00') continue;
    return mac;
  }
  return null;
}

/// Maps the primary logical uplink onto physical ports, mirroring Lusion's
/// "上行链路" port marker.
///
/// Only the primary default-route interface is considered (lowest metric), and
/// on a bypass router the physical bridge port is pinned to [bypassPort] (the
/// gateway MAC's FDB port) instead of marking every active LAN member.
Set<String> computeUplinkPortNames({
  required List<NetworkInterfaceDetail> interfaces,
  required Map<String, NetworkDeviceStatus> devices,
  String? bypassPort,
}) {
  final result = <String>{};
  final primary = primaryUplinkInterface(interfaces);
  if (primary == null) return result;
  final mode = detectUplinkMode(interfaces);
  final exactBypassPort = (bypassPort ?? '').trim().toLowerCase();
  if (mode == UplinkMode.bypass && exactBypassPort.isNotEmpty) {
    result.add(exactBypassPort);
    return result;
  }
  final physPattern = RegExp(r'^(lan\d+|wan\d*|eth\d+|pon\d*|sfp\d+|usb\d*)$');
  final devNames = <String>{
    if ((primary.l3Device ?? '').trim().isNotEmpty) primary.l3Device!.trim(),
    if ((primary.device ?? '').trim().isNotEmpty) primary.device!.trim(),
  };
  for (final dev in devNames) {
    final key = dev.toLowerCase();
    final st = devices[dev] ?? devices[key];
    if (st != null && st.bridgeMembers.isNotEmpty) {
      final active = st.bridgeMembers.where((member) {
        final ms = devices[member] ?? devices[member.toLowerCase()];
        if (ms == null) return false;
        return ms.up && ms.carrier;
      }).toList();
      if (mode == UplinkMode.bypass) {
        // Without gateway MAC resolution, only a single active member is
        // unambiguous; never label every plugged-in LAN port as the uplink.
        if (active.length == 1) result.add(active.first.toLowerCase());
      } else {
        final chosen = active.isNotEmpty ? active : st.bridgeMembers;
        for (final m in chosen) {
          result.add(m.toLowerCase());
        }
      }
      continue;
    }
    if (physPattern.hasMatch(key)) {
      result.add(key);
    }
  }
  return result;
}

/// Returns the display names of the primary logical uplink feeding [portName].
List<String> uplinkLabelsForPort({
  required String portName,
  required List<NetworkInterfaceDetail> interfaces,
  required Map<String, NetworkDeviceStatus> devices,
  String? bypassPort,
}) {
  final primary = primaryUplinkInterface(interfaces);
  if (primary == null) return const [];
  final target = portName.toLowerCase();
  final mode = detectUplinkMode(interfaces);
  final exactBypassPort = (bypassPort ?? '').trim().toLowerCase();
  if (mode == UplinkMode.bypass && exactBypassPort.isNotEmpty) {
    return exactBypassPort == target ? [primary.name.toUpperCase()] : const [];
  }
  final devNames = <String>{
    if ((primary.l3Device ?? '').trim().isNotEmpty) primary.l3Device!.trim(),
    if ((primary.device ?? '').trim().isNotEmpty) primary.device!.trim(),
  };
  var matches = false;
  for (final dev in devNames) {
    final key = dev.toLowerCase();
    if (key == target) {
      matches = true;
      break;
    }
    final st = devices[dev] ?? devices[key];
    if (st != null) {
      final active = st.bridgeMembers.where((member) {
        final ms = devices[member] ?? devices[member.toLowerCase()];
        return ms != null && ms.up && ms.carrier;
      }).toList();
      final chosen = mode == UplinkMode.bypass
          ? (active.length == 1 ? active : const <String>[])
          : (active.isNotEmpty ? active : st.bridgeMembers);
      if (chosen.any((m) => m.toLowerCase() == target)) {
        matches = true;
        break;
      }
    }
  }
  return matches ? [primary.name.toUpperCase()] : const [];
}