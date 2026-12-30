import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/presentation/screens/auth/login_screen.dart';
import 'package:smart_store/src/presentation/screens/auth/signup_screen.dart';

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
  testWidgets('navigating from Login Sign up to SignupScreen renders without dropdown error', (
    tester,
  ) async {
    LoginScreen.hasPlayedStartupIntro = true;
    final auth = _FakeAuthService();
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(
          path: '/login',
          builder: (_, _) => LoginScreen(authService: auth),
        ),
        GoRoute(
          path: '/signup',
          builder: (_, _) => SignupScreen(authService: auth),
        ),
      ],
    );

    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.text('Sign up'), findsOneWidget);
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();

    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('Main Branch'), findsOneWidget);
    expect(find.text('One dashboard for your Business'), findsOneWidget);
    expect(find.text('Inventory · Billing · UPI · Analytics'), findsOneWidget);
    expect(find.text('Main Store'), findsNothing);
    expect(find.text('Warehouse'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
