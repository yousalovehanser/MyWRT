import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maofan_router/data/demo_router_backend.dart';
import 'package:maofan_router/data/models.dart';
import 'package:maofan_router/data/prefs_store.dart';
import 'package:maofan_router/data/router_store.dart';
import 'package:maofan_router/data/ubus_client.dart';
import 'package:maofan_router/data/ubus_prism_ext.dart';
import 'package:maofan_router/ui/app_icons.dart';
import 'package:maofan_router/ui/localizations.dart';
import 'package:maofan_router/views/apps_view.dart';
import 'package:prism_ui/prism_ui.dart' as ui;

void main() {
  group('Prism RS / Prism RS Lite integration', () {
    test(
      'UbusPrismExtensions detects RS and Lite configs, versions, and controls services',
      () async {
        final demo = DemoRouterBackend(profileName: 'Test Demo');
        final client = UbusClient(demoBackend: demo);
        addTearDown(client.dispose);

        await client.login(
          baseUrl: 'http://demo.mywrt.local',
          username: 'root',
          password: '',
        );

        final svcs = await client.fetchServices();
        final rs = await client.fetchPrismRsSummary(svcs);
        expect(rs.installed, isTrue);
        expect(rs.running, isTrue);
        expect(rs.enabled, isTrue);
        expect(rs.version, '2.0.0-r104');
        expect(rs.mode, 'rule');
        expect(rs.modeLabel, '规则分流');
        expect(rs.mixedPort, 7890);
        expect(rs.dnsPort, 1053);
        expect(rs.ctrlPort, 9090);
        expect(rs.profileName, 'default.yaml');

        final lite = await client.fetchPrismLiteSummary(svcs);
        expect(lite.installed, isTrue);
        expect(lite.running, isTrue);
        expect(lite.version, '1.0.0-r27');
        expect(lite.targetHost, '192.168.2.11');
        expect(lite.targetPort, 80);
        expect(lite.targetLabel, '192.168.2.11:80');
        expect(lite.intervalHours, 48);
        expect(lite.skipEnabled, isTrue);
        expect(lite.skipLabel, contains('900 KB'));

        await client.controlPrismRsService('stop');
        var nextSvcs = await client.fetchServices();
        var nextRs = await client.fetchPrismRsSummary(nextSvcs, previous: rs);
        expect(nextRs.running, isFalse);
        expect(nextRs.enabled, isFalse);

        await client.controlPrismRsService('start');
        nextSvcs = await client.fetchServices();
        nextRs = await client.fetchPrismRsSummary(nextSvcs, previous: nextRs);
        expect(nextRs.running, isTrue);
        expect(nextRs.enabled, isTrue);

        await client.controlPrismLiteService('stop');
        nextSvcs = await client.fetchServices();
        var nextLite = await client.fetchPrismLiteSummary(
          nextSvcs,
          previous: lite,
        );
        expect(nextLite.running, isFalse);
        expect(nextLite.enabled, isFalse);

        await client.controlPrismLiteService('start');
        nextSvcs = await client.fetchServices();
        nextLite = await client.fetchPrismLiteSummary(
          nextSvcs,
          previous: nextLite,
        );
        expect(nextLite.running, isTrue);
        expect(nextLite.enabled, isTrue);
      },
    );

    test(
      'RouterStore loads, controls, caches and builds panel URLs for both cards',
      () async {
        final store = RouterStore(prefs: PrefsStore.inMemory());
        addTearDown(store.dispose);
        await store.init();
        await store.enterDemoMode();
        await store.refreshApps();

        expect(store.prismRs.installed, isTrue);
        expect(store.prismRs.running, isTrue);
        expect(store.prismLite.installed, isTrue);
        expect(store.prismLite.running, isTrue);
        expect(
          store.prismRsPanelUrl,
          'http://demo.mywrt.local:9090/ui/',
        );
        expect(
          store.prismLitePanelUrl,
          'http://demo.mywrt.local/cgi-bin/luci/admin/services/prism_rs_lite/main',
        );

        final stopped = await store.controlPrismRs('stop');
        expect(stopped.ok, isTrue);
        expect(store.prismRs.running, isFalse);

        final restarted = await store.controlPrismRs('start');
        expect(restarted.ok, isTrue);
        expect(store.prismRs.running, isTrue);

        final liteStopped = await store.controlPrismLite('stop');
        expect(liteStopped.ok, isTrue);
        expect(store.prismLite.running, isFalse);

        final liteStarted = await store.controlPrismLite('start');
        expect(liteStarted.ok, isTrue);
        expect(store.prismLite.running, isTrue);

        // Home dashboard catalog exposes both Prism cards for "添加卡片".
        expect(
          store.availableDashboardCards,
          containsAll([DashboardCardId.prismRs, DashboardCardId.prismLite]),
        );
        await store.addDashboardCard(DashboardCardId.prismRs);
        await store.addDashboardCard(DashboardCardId.prismLite);
        expect(store.dashboardCards, contains(DashboardCardId.prismRs));
        expect(store.dashboardCards, contains(DashboardCardId.prismLite));

        // Logout clears cached summaries.
        await store.logout();
        expect(store.prismRs.installed, isFalse);
        expect(store.prismLite.installed, isFalse);
      },
    );

    testWidgets('AppsView renders Prism RS and Prism RS Lite service cards', (
      WidgetTester tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(430, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = RouterStore(prefs: PrefsStore.inMemory());
      addTearDown(store.dispose);
      await store.init();
      await store.enterDemoMode();
      await store.refreshApps();

      final scheme = ui.ColorScheme.fromSeed(
        seedColor: const Color(0xFF5B7CFA),
        brightness: Brightness.light,
      );
      await tester.pumpWidget(
        ui.PrismApp(
          title: 'Prism Cards Test',
          theme: ui.ThemeData(colorScheme: scheme),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: const [
            MaofanLocalizationsDelegate(),
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (context, child) {
            final size = MediaQuery.sizeOf(context);
            return ui.ViewScope(
              size: size,
              isMobile: size.width < 700,
              child: child!,
            );
          },
          home: AppsView(store: store),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 65));
      }

      expect(find.byType(PrismRsBrandIcon), findsOneWidget);
      expect(find.byType(PrismLiteBrandIcon), findsOneWidget);
      expect(find.text('Prism RS'), findsOneWidget);
      expect(find.text('Prism RS Lite'), findsOneWidget);
      expect(find.text('模式 规则分流'), findsOneWidget);
      expect(find.text('周期 48h'), findsOneWidget);
      expect(find.text('版本 2.0.0-r104'), findsOneWidget);
      expect(find.text('版本 1.0.0-r27'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(seconds: 5));
    });
  });
}