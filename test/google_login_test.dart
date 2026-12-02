import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:nudgr/main.dart';
import 'package:nudgr/features/auth/auth_provider.dart';
import 'package:nudgr/features/auth/login_screen.dart';
import 'package:nudgr/core/theme/app_text_styles.dart';

class _ControlledLogin extends AuthProvider {
  final result = Completer<bool>();
  AuthState _stage = AuthState.unauthenticated;
  int attempts = 0;
  @override
  AuthState get state => _stage;
  @override
  String? get error => 'Please try again.';
  @override
  Future<bool> signInWithGoogle() async {
    attempts++;
    _stage = AuthState.loading;
    notifyListeners();
    final value = await result.future;
    _stage = AuthState.unauthenticated;
    notifyListeners();
    return value;
  }
}

void main() {
  testWidgets(
    'sign-in keeps the form and its progress visible across text-size changes',
    (tester) async {
      final auth = _ControlledLogin();
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const MaterialApp(
            builder: AppTextStyles.scaleText,
            home: AuthGate(),
          ),
        ),
      );
      final google = find.text('Continue with Google');
      await tester.ensureVisible(google);
      await tester.tap(google);
      await tester.pump();
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(auth.attempts, 1);
      auth.result.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Please try again.'), findsOneWidget);
      expect(google, findsOneWidget);
    },
  );
}
