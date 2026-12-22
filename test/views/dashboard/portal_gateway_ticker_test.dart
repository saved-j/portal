import 'package:fl_clash/views/dashboard/portal_gateway.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// An idle, dark portal is a still picture: its endless clock must not run
/// at the display rate behind a black disc. It runs while the portal is lit
/// and during the short open/close transitions only.
void main() {
  testWidgets('a dark idle portal holds no active ticker', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: PortalGatewayCore(isStart: false, suspended: false, runTime: null),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.binding.hasScheduledFrame, isFalse);

    // A widget that is animating keeps scheduling frames.
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: PortalGatewayCore(isStart: true, suspended: false, runTime: 0),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isTrue);
  });
}
