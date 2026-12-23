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

/// Maps logical interfaces that currently carry a default route (IPv4/IPv6)
/// onto physical ports, mirroring Lusion's "上行链路" port marker.
///
/// For bridge interfaces (`br-lan` etc.) only bridge members with an active
/// carrier are marked; for PPPoE the parent physical device (`pon`/`eth*`) is
/// marked as well.
Set<String> computeUplinkPortNames({
  required List<NetworkInterfaceDetail> interfaces,
  required Map<String, NetworkDeviceStatus> devices,
}) {
  final result = <String>{};
  final physPattern = RegExp(r'^(lan\d+|wan\d*|eth\d+|pon\d*|sfp\d+|usb\d*)$');
  for (final iface in interfaces) {
    if (!iface.isUplink) continue;
    final devNames = <String>{
      if ((iface.l3Device ?? '').trim().isNotEmpty) iface.l3Device!.trim(),
      if ((iface.device ?? '').trim().isNotEmpty) iface.device!.trim(),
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
        final chosen = active.isNotEmpty ? active : st.bridgeMembers;
        for (final m in chosen) {
          result.add(m.toLowerCase());
        }
        continue;
      }
      if (physPattern.hasMatch(key)) {
        result.add(key);
      }
    }
  }
  return result;
}

/// Returns the display names of logical uplinks feeding [portName].
List<String> uplinkLabelsForPort({
  required String portName,
  required List<NetworkInterfaceDetail> interfaces,
  required Map<String, NetworkDeviceStatus> devices,
}) {
  final target = portName.toLowerCase();
  final labels = <String>[];
  for (final iface in interfaces) {
    if (!iface.isUplink) continue;
    final devNames = <String>{
      if ((iface.l3Device ?? '').trim().isNotEmpty) iface.l3Device!.trim(),
      if ((iface.device ?? '').trim().isNotEmpty) iface.device!.trim(),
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
        final chosen = active.isNotEmpty ? active : st.bridgeMembers;
        if (chosen.any((m) => m.toLowerCase() == target)) {
          matches = true;
          break;
        }
      }
    }
    if (matches) {
      final label = iface.name.toUpperCase();
      if (!labels.contains(label)) labels.add(label);
    }
  }
  return labels;
}