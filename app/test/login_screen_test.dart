import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/presentation/screens/auth/login_screen.dart';

class _FakeAuthService extends ChangeNotifier implements AuthService {
  @override
  User? get currentUser => null;

  @override
  bool get isAuthenticated => false;

  @override
  bool get isLoading => false;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget buildSubject(Size size) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: LoginScreen(authService: _FakeAuthService()),
      ),
    );
  }

  setUp(() {
    // Default tests inspect the settled login screen directly unless testing intro
    LoginScreen.hasPlayedStartupIntro = true;
  });

  testWidgets('plays startup intro once and transitions smoothly to login screen', (
    tester,
  ) async {
    LoginScreen.hasPlayedStartupIntro = false;
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildSubject(const Size(390, 844)));
    // Flush rootBundle lookup for splash.gif
    await tester.pump(const Duration(milliseconds: 100));
    // Advance past full GIF playback + safety margin (6000ms max) and complete 8-step morph
    await tester.pump(const Duration(milliseconds: 6200));
    await tester.pumpAndSettle();

    expect(LoginScreen.hasPlayedStartupIntro, isTrue);
    expect(find.text('Welcome!'), findsOneWidget);
    expect(find.text('SIGN IN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('first-time open shows Welcome! and bottom business tagline on mobile', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildSubject(const Size(390, 844)));
    await tester.pumpAndSettle();

    expect(find.text('Welcome!'), findsOneWidget);
    expect(find.text('Welcome Back!'), findsNothing);
    expect(find.text('to Smart Counter'), findsNothing);
    expect(find.text('One dashboard for your Business'), findsOneWidget);
    expect(find.text('name@business.com'), findsOneWidget);
    expect(find.text('SIGN IN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning user sees Welcome Back! greeting', (tester) async {
    SharedPreferences.setMockInitialValues({
      LoginScreen.hasLoggedInKey: true,
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildSubject(const Size(390, 844)));
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back!'), findsOneWidget);
    expect(find.text('Pick up right where you left off'), findsOneWidget);
    expect(find.text('to Smart Counter'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders split desktop layout without overflow on wide screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildSubject(const Size(1280, 800)));
    await tester.pumpAndSettle();

    expect(find.text('Welcome!'), findsOneWidget);
    expect(find.text('RETAIL POS'), findsOneWidget);
    expect(find.text('SIGN IN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
