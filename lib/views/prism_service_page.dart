import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as ui;

import '../data/router_store.dart';
import '../ui/app_icons.dart';
import '../ui/dashboard_chrome.dart';

enum PrismServiceKind { rs, lite }

/// Native overview page for our Prism RS / Prism RS Lite services.
///
/// The card on AppsView controls start/stop/restart through ubus; this page
/// shows the router's real UCI state and opens the corresponding web panel.
class PrismServicePage extends StatefulWidget {
  const PrismServicePage({
    super.key,
    required this.store,
    required this.kind,
  });

  final RouterStore store;
  final PrismServiceKind kind;

  @override
  State<PrismServicePage> createState() => _PrismServicePageState();
}

class _PrismServicePageState extends State<PrismServicePage> {
  bool _busy = false;

  String _cleanVersion(String raw) {
    final v = raw.trim();
    if (v.isEmpty) return '未知';
    return v.replaceFirst(RegExp(r'^v'), '');
  }

  Future<void> _refresh() async {
    await widget.store.refreshApps(showIndicator: true, forceVersionProbe: true);
  }

  Future<void> _control(String action) async {
    setState(() => _busy = true);
    final res = widget.kind == PrismServiceKind.rs
        ? await widget.store.controlPrismRs(action)
        : await widget.store.controlPrismLite(action);
    if (!mounted) return;
    setState(() => _busy = false);
    showActionToast(context, res);
  }

  Future<void> _openPanel(String url) async {
    final opened = await widget.store.prefs.openUrl(url);
    if (!mounted) return;
    showActionToast(
      context,
      opened
          ? (ok: true, message: '已在浏览器打开面板')
          : (ok: false, message: '无法打开浏览器，请手动访问：$url'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final isRs = widget.kind == PrismServiceKind.rs;
    return ui.PrismScaffold(
      backgroundColor: ui.SurfaceLevel.page.colorOf(context.colorScheme),
      topBackdrop: const TopThemeGradient(),
      bar: RouterScaffoldBar(
        showBack: true,
        title: Text(isRs ? 'Prism RS' : 'Prism RS Lite'),
        loading: store.busyNotifier,
        pillActions: [
          BarRefreshIconButton(
            busy: store.busyNotifier,
            onPressed: () => unawaited(_refresh()),
          ),
        ],
      ),
      body: Builder(
        builder: (bodyCtx) {
          final topPad = MediaQuery.paddingOf(bodyCtx).top + 8;
          final bottomPad = MediaQuery.paddingOf(bodyCtx).bottom + 28;
          return ListenableBuilder(
            listenable: store.appsRevision,
            builder: (context, _) {
              final rs = store.prismRs;
              final lite = store.prismLite;
              final running = isRs ? rs.running : lite.running;
              final panelUrl = isRs
                  ? store.prismRsPanelUrl
                  : store.prismLitePanelUrl;
              final subtitle = isRs
                  ? '${rs.modeLabel} · 版本 ${_cleanVersion(rs.version)}'
                  : '${lite.scheduleLabel} · 版本 ${_cleanVersion(lite.version)}';

              return ListView(
                padding: EdgeInsets.fromLTRB(16, topPad, 16, bottomPad),
                children: [
                  DashboardCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [
                        Row(
                          spacing: 14,
                          children: [
                            isRs
                                ? const PrismRsBrandIcon(size: 48, radius: 15)
                                : const PrismLiteBrandIcon(size: 48, radius: 15),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 6,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        isRs ? 'Prism RS' : 'Prism RS Lite',
                                        style: ui.AppTextStyle.headline.of(
                                          context,
                                        ),
                                      ),
                                      StatusPill(
                                        label: running ? '运行中' : '已停止',
                                        tone: running
                                            ? StatusTone.success
                                            : StatusTone.muted,
                                        showDot: true,
                                      ),
                                    ],
                                  ),
                                  Text(
                                    subtitle,
                                    style: ui.AppTextStyle.caption1
                                        .of(context)
                                        .copyWith(
                                          color: context
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Text(
                          isRs
                              ? 'Prism RS 主代理核心，提供规则分流、DNS 与节点调度能力。'
                              : 'Prism RS Lite 轻量测速调度器，运行在主路由并定时测速、筛选旁路由 RS 节点。',
                          style: ui.AppTextStyle.caption1.of(context).copyWith(
                            color: context.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: ui.FilledButton(
                                onPressed: () => _openPanel(panelUrl),
                                child: Text(isRs ? '打开核心面板' : '打开 LuCI 面板'),
                              ),
                            ),
                            Expanded(
                              child: ui.TonalButton(
                                label: _busy ? '处理中' : '重启服务',
                                glyph: AppIcons.refresh,
                                size: ui.TonalButtonSize.section,
                                onPressed: _busy ? null : () => _control('restart'),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: ui.TonalButton(
                                label: _busy
                                    ? '处理中'
                                    : (running ? '停止服务' : '启动服务'),
                                glyph: running ? AppIcons.pause : AppIcons.play,
                                size: ui.TonalButtonSize.section,
                                onPressed: _busy
                                    ? null
                                    : () => _control(running ? 'stop' : 'start'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (isRs)
                    _InfoCard(
                      title: '运行配置',
                      rows: [
                        ('运行模式', rs.modeLabel),
                        ('核心模式', rs.coreMode.trim().isEmpty ? '未知' : rs.coreMode),
                        ('混合代理端口', '${rs.mixedPort}'),
                        ('DNS 端口', '${rs.dnsPort}'),
                        ('控制端口', '${rs.ctrlPort}'),
                        (
                          '当前配置',
                          rs.profileName.isEmpty ? '未设置' : rs.profileName,
                        ),
                        ('版本', _cleanVersion(rs.version)),
                      ],
                    )
                  else
                    _InfoCard(
                      title: '运行配置',
                      rows: [
                        ('测速目标', lite.targetLabel.isEmpty ? '未设置' : lite.targetLabel),
                        ('调度周期', lite.scheduleLabel),
                        ('低速跳过', lite.skipLabel),
                        ('防 BAN', lite.banEnabled ? '已开启' : '已关闭'),
                        ('版本', _cleanVersion(lite.version)),
                      ],
                    ),
                  const SizedBox(height: 12),
                  DashboardBlock(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 6,
                            children: [
                              Text(
                                '面板地址',
                                style: ui.AppTextStyle.caption2
                                    .of(context)
                                    .copyWith(
                                      color: context.colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              Text(
                                panelUrl,
                                style: ui.AppTextStyle.caption1
                                    .of(context, emphasized: true)
                                    .toTabular,
                              ),
                            ],
                          ),
                        ),
                        ui.TonalButton(
                          label: '复制',
                          glyph: AppIcons.copy,
                          size: ui.TonalButtonSize.compact,
                          onPressed: () =>
                              copyWithToast(context, '面板地址', panelUrl),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.rows});

  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return DashboardBlock(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(title, style: ui.AppTextStyle.headline.of(context)),
          for (final row in rows)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    row.$1,
                    style: ui.AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    row.$2,
                    textAlign: TextAlign.right,
                    style: ui.AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .toTabular,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}