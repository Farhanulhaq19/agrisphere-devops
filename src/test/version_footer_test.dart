import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agrisphere/presentation/shared/widgets/version_footer.dart';

void main() {
  testWidgets('VersionFooter shows the release string the API returns', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: VersionFooter(show: true, load: () async => 'App Version: v1.0.0')),
    ));
    await tester.pump();
    expect(find.byKey(const Key('app-version')), findsOneWidget);
    expect(find.textContaining('App Version: v'), findsOneWidget);
  });

  testWidgets('VersionFooter stays hidden when the API cannot be reached', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: VersionFooter(show: true, load: () async => null)),
    ));
    await tester.pump();
    expect(find.byKey(const Key('app-version')), findsNothing);
  });

  testWidgets('VersionFooter is not shown outside the web build', (tester) async {
    var called = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: VersionFooter(show: false, load: () async {
        called = true;
        return 'App Version: v1.0.0';
      })),
    ));
    await tester.pump();
    expect(find.byKey(const Key('app-version')), findsNothing);
    expect(called, isFalse);
  });
}
