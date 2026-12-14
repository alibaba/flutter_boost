import 'package:flutter/material.dart';
import 'package:flutter_boost/flutter_boost.dart';
import 'package:flutter_boost/src/messages.dart';
import 'package:flutter_test/flutter_test.dart';

class _WidgetsTestBinding extends AutomatedTestWidgetsFlutterBinding
    implements WidgetsFlutterBinding {}

class _TestBoostBinding extends _WidgetsTestBinding with BoostFlutterBinding {}

class _GuardTestApp extends StatelessWidget {
  const _GuardTestApp({
    required this.onTapPage,
    required this.onBuildPage,
  });

  final void Function(String pageName) onTapPage;
  final void Function(String pageName) onBuildPage;

  Route<dynamic>? _routeFactory(
      RouteSettings settings, bool isContainerPage, String? uniqueId) {
    final String name = settings.name ?? '/';
    return PageRouteBuilder<dynamic>(
      settings: settings,
      pageBuilder: (_, __, ___) {
        onBuildPage(name);
        return Scaffold(
          body: Center(
            child: GestureDetector(
              key: ValueKey<String>('tap_$name'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onTapPage(name),
              child: SizedBox(
                width: 200,
                height: 200,
                child: Text('page:$name'),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FlutterBoostApp(
      _routeFactory,
      appBuilder: (Widget home) => MaterialApp(home: home),
      initialRoute: 'initial',
    );
  }
}

void main() {
  _TestBoostBinding();

  testWidgets(
      'hidden container ignores pointer taps without rebuilding and unlocks via show, moveToTop, or remove',
      (WidgetTester tester) async {
    final List<String> taps = <String>[];
    final List<String> builds = <String>[];

    await tester.pumpWidget(
      _GuardTestApp(
        onTapPage: taps.add,
        onBuildPage: builds.add,
      ),
    );
    await tester.pumpAndSettle();

    final FlutterBoostAppState? appState = BoostNavigator.instance.appState;
    expect(appState, isNotNull);

    // Push container A (simulating first Flutter page).
    appState!.pushContainer('pageA', uniqueId: 'u_a', isFromHost: true);
    await tester.pumpAndSettle();

    final int buildsBeforeHide = builds.where((e) => e == 'pageA').length;

    // Container A is visible -> tap succeeds.
    await tester.tap(find.byKey(const ValueKey<String>('tap_pageA')));
    await tester.pump();
    expect(taps, equals(<String>['pageA']));

    // Simulate a native/H5 page covering container A -> onContainerHide.
    appState.onContainerHide(CommonParams()..uniqueId = 'u_a');
    await tester.pump();

    // Toggling isContainerHidden must NOT rebuild pageA.
    expect(builds.where((e) => e == 'pageA').length, equals(buildsBeforeHide));

    // Tap while hidden must be ignored (prevents ghost taps during iOS pushRoute race).
    await tester.tap(find.byKey(const ValueKey<String>('tap_pageA')),
        warnIfMissed: false);
    await tester.pump();
    expect(taps, equals(<String>['pageA']));

    // Returning via onContainerShow restores interactivity.
    appState.onContainerShow(CommonParams()..uniqueId = 'u_a');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('tap_pageA')));
    await tester.pump();
    expect(taps, equals(<String>['pageA', 'pageA']));

    // Hide again, then pushContainer(existed) moveToTop must unlock even without onContainerShow.
    appState.onContainerHide(CommonParams()..uniqueId = 'u_a');
    await tester.pump();
    appState.pushContainer('pageA', uniqueId: 'u_a', isFromHost: true);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('tap_pageA')));
    await tester.pump();
    expect(taps, equals(<String>['pageA', 'pageA', 'pageA']));

    // Push opaque container B on top of A -> A is locked immediately.
    appState.pushContainer('pageB',
        uniqueId: 'u_b', isFromHost: true, opaque: true);
    await tester.pumpAndSettle();
    final BoostContainer containerA =
        appState.containers.firstWhere((c) => c.pageInfo.uniqueId == 'u_a');
    expect(containerA.isContainerHidden.value, isTrue);

    // Popping B via remove() unlocks A automatically even if onContainerShow is dropped.
    appState.remove('u_b');
    await tester.pumpAndSettle();
    expect(containerA.isContainerHidden.value, isFalse);
    await tester.tap(find.byKey(const ValueKey<String>('tap_pageA')));
    await tester.pump();
    expect(taps, equals(<String>['pageA', 'pageA', 'pageA', 'pageA']));

    // Pushing a transparent container C (opaque: false) must NOT lock underlying visible A.
    appState.pushContainer('pageC',
        uniqueId: 'u_c', isFromHost: true, opaque: false);
    await tester.pumpAndSettle();
    expect(containerA.isContainerHidden.value, isFalse);
  });
}
