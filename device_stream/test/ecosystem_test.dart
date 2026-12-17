import 'package:device_stream/controllers/ecosystem_controller.dart';
import 'package:device_stream/models/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:device_stream/ui/screens/ecosystem_screen.dart';
import 'package:device_stream/ui/widgets/screenshot_grid.dart';

class _ConnectionUiController extends EcosystemController {
  _ConnectionUiController() : super(() => 'Test') { enabled = true; peer = 'Other device'; }
  bool online = true;
  @override
  bool get connected => online;
  @override
  bool get paired => true;
  void loseConnection() {
    online = false;
    status = 'Connection lost';
    notifyListeners();
  }
}

void main() {
  test('Ecosystem sync preferences default on and preserve explicit off values', () {
    const defaults = AppSettings(deviceName: 'Test');
    final initial = AppSettings.fromJson({}, defaults);
    expect(initial.ecosystemClipboardSync, isTrue);
    expect(initial.ecosystemScreenshotSync, isTrue);
    expect(initial.ecosystemAutoReconnect, isTrue);
    expect(initial.ecosystemCopyReceived, isTrue);
    final off = initial.copyWith(ecosystemClipboardSync: false,
      ecosystemScreenshotSync: false, ecosystemAutoReconnect: false, ecosystemCopyReceived: false);
    final loaded = AppSettings.fromJson(off.toJson(), defaults);
    expect(loaded.ecosystemClipboardSync, isFalse);
    expect(loaded.ecosystemScreenshotSync, isFalse);
    expect(loaded.ecosystemAutoReconnect, isFalse);
    expect(loaded.ecosystemCopyReceived, isFalse);
    final controller = EcosystemController(() => 'Test');
    expect(controller.enabled, isFalse);
    expect(controller.connected, isFalse);
    expect(controller.clipboardSyncSelected, isTrue);
    expect(controller.screenshotSyncSelected, isTrue);
    expect(controller.autoReconnect, isTrue);
    expect(controller.copyReceived, isTrue);
    expect(controller.clipboardSync, isFalse);
    expect(controller.screenshots, isFalse);
    controller.dispose();
  });

  testWidgets('received clipboard preference can be switched off independently', (tester) async {
    final controller = EcosystemController(() => 'Test');
    expect(controller.copyReceived, isTrue);
    await controller.setCopyReceived(false);
    expect(controller.copyReceived, isFalse);
    expect(controller.clipboardSyncSelected, isTrue);
    expect(controller.screenshotSyncSelected, isTrue);
    controller.dispose();
  });

  testWidgets('connected device with empty clipboard receives only the clipboard notice', (tester) async {
    final controller = _ConnectionUiController();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': '   '};
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: EcosystemScreen(controller: controller))));
    // The Screen sharing card sits above, so scroll the button into view.
    await tester.ensureVisible(find.byTooltip('Send clipboard'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Send clipboard'));
    await tester.pumpAndSettle();
    expect(find.text('No text in clipboard. Copy some text first.'), findsOneWidget);
    expect(find.text('Connect a device first.'), findsNothing);
    expect(find.text('Connected · Other device'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('pause and resume toggle only sync controls, keeping connection and history', (tester) async {
    final controller = _ConnectionUiController();
    var fullNotifications = 0;
    controller.addListener(() => fullNotifications++);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: EcosystemScreen(controller: controller))));
    final toggle = find.byKey(const ValueKey('ecosystem-sync-toggle'));
    final element = tester.element(toggle);
    final history = tester.widget(find.text('No screenshots yet'));
    final graphic = find.byKey(const ValueKey('ecosystem-device-graphic'));
    final originalPainter = tester.widget<CustomPaint>(graphic).painter!;
    expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Synchronization active'), findsOneWidget);
    final clipboardPreference = controller.clipboardSyncSelected;
    final screenshotPreference = controller.screenshotSyncSelected;
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(controller.syncPaused, isTrue);
    expect(controller.connected, isTrue);
    expect(controller.enabled, isTrue);
    expect(controller.clipboardSyncSelected, clipboardPreference);
    expect(controller.screenshotSyncSelected, screenshotPreference);
    expect(find.text('Resume sync'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Synchronization paused'), findsOneWidget);
    final pausedPainter = tester.widget<CustomPaint>(graphic).painter!;
    expect(pausedPainter.shouldRepaint(originalPainter), isTrue);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(tester.element(toggle), same(element));
    expect(tester.widget(find.text('No screenshots yet')), same(history));
    expect(fullNotifications, 0);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(controller.syncPaused, isFalse);
    expect(find.text('Pause sync'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Synchronization active'), findsOneWidget);
    expect(tester.widget<CustomPaint>(graphic).painter!.shouldRepaint(pausedPainter), isTrue);
    expect(controller.connected, isTrue);
    expect(fullNotifications, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('lost connection offers Nearby instead of Disconnect even with retained pairing', (tester) async {
    final controller = _ConnectionUiController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: EcosystemScreen(controller: controller))));
    expect(find.widgetWithText(OutlinedButton, 'Disconnect'), findsOneWidget);
    controller.loseConnection();
    await tester.pumpAndSettle();
    expect(controller.canPair, isTrue);
    expect(find.text('Disconnect'), findsNothing);
    expect(find.text('Nearby'), findsOneWidget);
    expect(find.text('Reconnecting · Other device'), findsOneWidget);
    expect(find.text('Cancel reconnect'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  for (final desktop in [false, true]) {
    testWidgets('screenshot menu opens the external viewer (desktop: $desktop)', (tester) async {
      final item = EcosystemItem('id', EcosystemKind.screenshot, 'Screenshot.png', 'Test', DateTime(2026), size: 1024);
      var opened = 0;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showScreenshotMenu(context, item,
            onView: () {}, onSave: (_) async {}, onCopy: (_) async {},
            onOpen: (_) async { opened++; },
            position: desktop ? const Offset(200, 150) : null),
          child: const Text('Actions'),
        ),
      ))));
      await tester.tap(find.text('Actions'));
      await tester.pumpAndSettle();
      expect(find.text('Screenshot.png'), findsOneWidget);
      expect(find.text('Copy image'), findsOneWidget);
      await tester.tap(find.text(desktop ? 'Open in default app' : 'Open in gallery'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('image preview uses the compact tonal copy and save controls', (tester) async {
    final item = EcosystemItem('id', EcosystemKind.screenshot, 'Screenshot.png', 'Test', DateTime(2026));
    var saved = 0;
    var copied = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showImagePreview(context, item,
          onSave: (_) async { saved++; }, onCopy: (_) async { copied++; }),
        child: const Text('Preview'),
      ),
    ))));
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    for (final label in ['Copy image', 'Save', 'Close']) {
      final button = tester.widget<IconButton>(find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == label));
      expect(button.visualDensity, VisualDensity.compact);
      expect((button.icon as Icon).size, 18);
    }
    await tester.tap(find.byTooltip('Copy image'));
    await tester.tap(find.byTooltip('Save'));
    expect(copied, 1);
    expect(saved, 1);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('only ordinary HTTP(S) links are classified as links', () {
    expect(isEcosystemLink('https://example.com/path?q=1'), isTrue);
    expect(isEcosystemLink('http://example.com'), isTrue);
    expect(isEcosystemLink('https://user:pass@example.com'), isFalse);
    expect(isEcosystemLink('javascript:alert(1)'), isFalse);
    expect(isEcosystemLink('https://example.com two words'), isFalse);
  });
  test('automatic clipboard filter skips common OTP and password patterns', () {
    expect(isSensitiveClipboard('123456'), isTrue);
    expect(isSensitiveClipboard('Password: example'), isTrue);
    expect(isSensitiveClipboard('Computer network notes'), isFalse);
  });
}
