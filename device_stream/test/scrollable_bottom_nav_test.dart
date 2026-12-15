import 'package:device_stream/ui/widgets/scrollable_bottom_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('bottom tabs scroll horizontally and select the final destination', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      bottomNavigationBar: ScrollableBottomNav(
        destinations: const [
          (icon: Icons.home, label: 'Home'),
          (icon: Icons.share, label: 'Share'),
          (icon: Icons.tv, label: 'Watch'),
          (icon: Icons.download, label: 'Transfers'),
          (icon: Icons.settings, label: 'Settings'),
          (icon: Icons.devices, label: 'Ecosystem'),
        ],
        selectedIndex: selected,
        onDestinationSelected: (index) => selected = index,
      ),
    )));
    final scroll = find.byType(SingleChildScrollView);
    expect(tester.widget<SingleChildScrollView>(scroll).scrollDirection, Axis.horizontal);
    await tester.drag(scroll, const Offset(-420, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ecosystem'));
    expect(selected, 5);
    expect(tester.takeException(), isNull);
  });
}
