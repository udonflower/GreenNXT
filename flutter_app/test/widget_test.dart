import 'dart:ui';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greennxt_app/main.dart';
import 'package:greennxt_app/widgets/twin3d/digital_twin_view.dart';
import 'package:greennxt_app/widgets/twin3d/twin_math.dart';
import 'package:greennxt_app/widgets/twin3d/twin_scene.dart';

void main() {
  testWidgets('GreenNXT shows node popup on hover, AI Brain, and Data/MCU',
      (WidgetTester tester) async {
    await tester.pumpWidget(const GreenNxtApp());
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('GreenNXT'), findsOneWidget);
    expect(find.byType(DigitalTwinView), findsOneWidget);
    expect(find.text('Bangunan Setia 1'), findsNothing);

    // Hover over the rooftop 'building' crest shape
    final twinFinder = find.byType(DigitalTwinView);
    final twinBox = tester.renderObject<RenderBox>(twinFinder);
    final twinTopLeft = twinBox.localToGlobal(Offset.zero);
    final scene = buildScene(gbiStatus: 'OPTIMAL');
    final buildingNode = scene.nodes.firstWhere((n) => n.id == 'building');
    final localTarget =
        TwinProjector(TwinCamera(), twinBox.size).project(buildingNode.anchor);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    await mouse.moveTo(twinTopLeft + localTarget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Bangunan Setia 1'), findsOneWidget);

    await mouse.moveTo(twinTopLeft + const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Bangunan Setia 1'), findsNothing);

    // Navigate to Data/MCU -> Studio & Database tabs
    await tester.tap(find.text('Data/MCU'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Database History & Saved Datasets'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -320));
    await tester.pump();
    expect(find.text('Manual Collected Data Entry'), findsOneWidget);

    await tester.tap(find.text('Database'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Database Explorer & Supabase Sync'), findsOneWidget);

    // Navigate to Forecast -> AI Brain (RF) tab
    await tester.tap(find.text('Forecast'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('AI Brain (RF)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 3));
    expect(
      find.text('Random Forest AI — How It Thinks'),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -780));
    await tester.pump();
    expect(
      find.text('What the AI Looks At (5 Clues)'),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -360));
    await tester.pump();
    expect(
      find.text('How 100 AI Mini-Experts Voted'),
      findsOneWidget,
    );
  });
}
