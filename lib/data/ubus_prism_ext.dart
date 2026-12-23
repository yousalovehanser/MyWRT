import 'models.dart';
import 'prism_models.dart';
import 'ubus_client.dart';
import 'ubus_openwrt_ext.dart';

/// Direct OpenWrt `/ubus` UCI, `rc`, and `file.read` extensions for
/// `luci-app-prism-rs` (Prism RS) and `luci-app-prism-rs-lite` (Prism RS Lite).
extension UbusPrismExtensions on UbusClient {
  static Map<String, dynamic>? _pickSection(
    Map<String, dynamic> values,
    String preferredKey,
  ) {
    Map<String, dynamic>? fallback;
    for (final entry in values.entries) {
      final m = asMap(entry.value);
      if (m.isEmpty) continue;
      fallback ??= m;
      if (entry.key == preferredKey) return m;
    }
    return fallback;
  }

  static bool _uciBool(Object? raw, {bool fallback = false}) {
    if (raw == null) return fallback;
    if (raw is bool) return raw;
    final s = raw.toString().trim().toLowerCase();
    if (s == '1' || s == 'true' || s == 'yes' || s == 'on') return true;
    if (s == '0' || s == 'false' || s == 'no' || s == 'off' || s.isEmpty) {
      return false;
    }
    return fallback;
  }

  Future<String> _readPrismVersion({
    required String versionPath,
    required List<String> packageNames,
  }) async {
    try {
      final res = await call('file', 'read', {'path': versionPath});
      final raw = asRawStr(res['data']) ?? '';
      for (final line in raw.split(RegExp(r'[\r\n]+'))) {
        final trimmed = line.trim();
        if (trimmed.isNotEmpty) return trimmed;
      }
    } catch (_) {}
    try {
      final pkg = await detectPackageVersion(packageNames);
      if (pkg != null && pkg.trim().isNotEmpty) return pkg.trim();
    } catch (_) {}
    return '';
  }

  Future<PrismRsSummary> fetchPrismRsSummary(
    List<RouterService> services, {
    PrismRsSummary? previous,
    bool forceVersionProbe = false,
  }) async {
    RouterService? svc;
    for (final s in services) {
      if (s.name == 'prism-rs') {
        svc = s;
        break;
      }
    }
    final values = await tryUciGet('prism_rs');
    if (svc == null && values.isEmpty) {
      return const PrismRsSummary(installed: false);
    }

    final cfg = _pickSection(values, 'config') ?? const <String, dynamic>{};
    final uciEnabled = _uciBool(cfg['enabled'], fallback: svc?.enabled ?? true);
    var version = previous?.version ?? '';
    if (version.isEmpty || forceVersionProbe) {
      final probed = await _readPrismVersion(
        versionPath: '/usr/share/prism-rs/version',
        packageNames: const ['luci-app-prism-rs', 'pig'],
      );
      if (probed.isNotEmpty) version = probed;
    }

    return PrismRsSummary(
      installed: true,
      running: svc?.running ?? false,
      enabled: cfg.containsKey('enabled')
          ? uciEnabled
          : (svc?.enabled ?? uciEnabled),
      version: version,
      mode: asStr(cfg['mode']) ?? 'rule',
      coreMode: asStr(cfg['core_mode']) ?? '',
      activeProfile: asStr(cfg['active_profile']) ?? '',
      mixedPort: asInt(cfg['mixed_port']) ?? 7890,
      dnsPort: asInt(cfg['dns_port']) ?? 1053,
      ctrlPort: asInt(cfg['ctrl_port']) ?? 9090,
    );
  }

  Future<PrismLiteSummary> fetchPrismLiteSummary(
    List<RouterService> services, {
    PrismLiteSummary? previous,
    bool forceVersionProbe = false,
  }) async {
    RouterService? svc;
    for (final s in services) {
      if (s.name == 'prism-rs-lite') {
        svc = s;
        break;
      }
    }
    final values = await tryUciGet('prism_rs_lite');
    if (svc == null && values.isEmpty) {
      return const PrismLiteSummary(installed: false);
    }

    final cfg = _pickSection(values, 'settings') ?? const <String, dynamic>{};
    final uciEnabled = _uciBool(cfg['enabled'], fallback: svc?.enabled ?? true);
    var version = previous?.version ?? '';
    if (version.isEmpty || forceVersionProbe) {
      final probed = await _readPrismVersion(
        versionPath: '/usr/share/prism-rs-lite/version',
        packageNames: const ['luci-app-prism-rs-lite'],
      );
      if (probed.isNotEmpty) version = probed;
    }

    return PrismLiteSummary(
      installed: true,
      running: svc?.running ?? false,
      enabled: cfg.containsKey('enabled')
          ? uciEnabled
          : (svc?.enabled ?? uciEnabled),
      version: version,
      targetHost: asStr(cfg['target_host']) ?? '',
      targetPort: asInt(cfg['target_port']) ?? 80,
      intervalHours: asInt(cfg['interval']) ?? 0,
      skipEnabled: _uciBool(cfg['skip_enabled']),
      banEnabled: _uciBool(cfg['ban_enabled']),
      skipVal: asInt(cfg['skip_val']) ?? 0,
      skipUnit: asStr(cfg['skip_unit']) ?? 'kb',
      skipSec: asInt(cfg['skip_sec']) ?? 0,
    );
  }

  Future<void> controlPrismRsService(String action) async {
    if (action == 'start' || action == 'stop') {
      try {
        await uciSetAndCommit('prism_rs', 'config', {
          'enabled': action == 'start' ? '1' : '0',
        });
      } catch (_) {}
    }
    await controlService('prism-rs', action);
  }

  Future<void> controlPrismLiteService(String action) async {
    if (action == 'start' || action == 'stop') {
      try {
        await uciSetAndCommit('prism_rs_lite', 'settings', {
          'enabled': action == 'start' ? '1' : '0',
        });
      } catch (_) {}
    }
    await controlService('prism-rs-lite', action);
  }
}