import 'models.dart';

/// Compact summary of `luci-app-prism-rs` (UCI `prism_rs`, service `prism-rs`).
class PrismRsSummary {
  const PrismRsSummary({
    this.installed = false,
    this.running = false,
    this.enabled = false,
    this.version = '',
    this.mode = 'rule',
    this.coreMode = '',
    this.activeProfile = '',
    this.mixedPort = 7890,
    this.dnsPort = 1053,
    this.ctrlPort = 9090,
  });

  final bool installed;
  final bool running;
  final bool enabled;
  final String version;
  final String mode;
  final String coreMode;
  final String activeProfile;
  final int mixedPort;
  final int dnsPort;
  final int ctrlPort;

  String get modeLabel => switch (mode.trim().toLowerCase()) {
    'global' => '全局代理',
    'direct' => '直连模式',
    'rule' => '规则分流',
    _ => mode.trim().isEmpty ? '规则分流' : mode.trim(),
  };

  String get profileName {
    final raw = activeProfile.trim();
    if (raw.isEmpty) return '';
    final idx = raw.lastIndexOf('/');
    return idx >= 0 && idx + 1 < raw.length ? raw.substring(idx + 1) : raw;
  }

  Map<String, dynamic> toJson() => {
    'installed': installed,
    'running': running,
    'enabled': enabled,
    'version': version,
    'mode': mode,
    'coreMode': coreMode,
    'activeProfile': activeProfile,
    'mixedPort': mixedPort,
    'dnsPort': dnsPort,
    'ctrlPort': ctrlPort,
  };

  factory PrismRsSummary.fromJson(Map<String, dynamic> json) =>
      PrismRsSummary(
        installed: asBool(json['installed']),
        running: asBool(json['running']),
        enabled: asBool(json['enabled']),
        version: asStr(json['version']) ?? '',
        mode: asStr(json['mode']) ?? 'rule',
        coreMode: asStr(json['coreMode']) ?? '',
        activeProfile: asStr(json['activeProfile']) ?? '',
        mixedPort: asInt(json['mixedPort']) ?? 7890,
        dnsPort: asInt(json['dnsPort']) ?? 1053,
        ctrlPort: asInt(json['ctrlPort']) ?? 9090,
      );
}

/// Compact summary of `luci-app-prism-rs-lite` (UCI `prism_rs_lite`,
/// service `prism-rs-lite`). Lite runs on the main router and schedules
/// speed-tests/optimization against the Prism RS router.
class PrismLiteSummary {
  const PrismLiteSummary({
    this.installed = false,
    this.running = false,
    this.enabled = false,
    this.version = '',
    this.targetHost = '',
    this.targetPort = 80,
    this.intervalHours = 0,
    this.skipEnabled = false,
    this.banEnabled = false,
    this.skipVal = 0,
    this.skipUnit = 'kb',
    this.skipSec = 0,
  });

  final bool installed;
  final bool running;
  final bool enabled;
  final String version;
  final String targetHost;
  final int targetPort;
  final int intervalHours;
  final bool skipEnabled;
  final bool banEnabled;
  final int skipVal;
  final String skipUnit;
  final int skipSec;

  String get targetLabel {
    final h = targetHost.trim();
    if (h.isEmpty) return '';
    return targetPort > 0 ? '$h:$targetPort' : h;
  }

  String get scheduleLabel =>
      intervalHours > 0 ? '每 $intervalHours 小时' : '未设置周期';

  String get skipLabel {
    if (!skipEnabled) return '已关闭';
    final unit = skipUnit.trim().isEmpty ? 'KB' : skipUnit.trim().toUpperCase();
    final parts = <String>[
      if (skipVal > 0) '$skipVal $unit',
      if (skipSec > 0) '$skipSec 秒',
    ];
    return parts.isEmpty ? '已开启' : '已开启（${parts.join(' / ')}）';
  }

  Map<String, dynamic> toJson() => {
    'installed': installed,
    'running': running,
    'enabled': enabled,
    'version': version,
    'targetHost': targetHost,
    'targetPort': targetPort,
    'intervalHours': intervalHours,
    'skipEnabled': skipEnabled,
    'banEnabled': banEnabled,
    'skipVal': skipVal,
    'skipUnit': skipUnit,
    'skipSec': skipSec,
  };

  factory PrismLiteSummary.fromJson(Map<String, dynamic> json) =>
      PrismLiteSummary(
        installed: asBool(json['installed']),
        running: asBool(json['running']),
        enabled: asBool(json['enabled']),
        version: asStr(json['version']) ?? '',
        targetHost: asStr(json['targetHost']) ?? '',
        targetPort: asInt(json['targetPort']) ?? 80,
        intervalHours: asInt(json['intervalHours']) ?? 0,
        skipEnabled: asBool(json['skipEnabled']),
        banEnabled: asBool(json['banEnabled']),
        skipVal: asInt(json['skipVal']) ?? 0,
        skipUnit: asStr(json['skipUnit']) ?? 'kb',
        skipSec: asInt(json['skipSec']) ?? 0,
      );
}