import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:arshia_vpn/engine/core_controller.dart';
import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/l10n/app_localizations.dart';
import 'package:arshia_vpn/ui/app.dart';
import 'package:arshia_vpn/ui/signin_dialog.dart';

import '../support/fake_api.dart';

void main() {
  testWidgets('the sign-in form is one a password manager fills and saves', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi();
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.textInput,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput,
        null,
      ),
    );
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();

    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].autofillHints, contains(AutofillHints.email));
    expect(fields[1].autofillHints, [AutofillHints.password]);
    expect(find.byType(AutofillGroup), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'me@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret-pass');
    calls.clear();
    List<MethodCall> finish() => calls
        .where((c) => c.method == 'TextInput.finishAutofillContext')
        .toList();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    await tester.pump();
    // Until Mozilla accepts the password, the form stays (the button busy)
    // and nothing is offered for saving.
    expect(api.signInEmail, 'me@example.com');
    expect(find.byType(AutofillGroup), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(finish(), isEmpty);

    // The next read finds it accepted: the save is asked for, then the
    // form's cancel when it closes follows (the engine ignores it then: no
    // field is connected any more).
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump();
    expect(finish(), isNotEmpty);
    expect(finish().first.arguments, true);

    // The code step's field is offered one-time codes.
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).autofillHints, [
      AutofillHints.oneTimeCode,
    ]);
    // The emailed code takes digits only, from the number keyboard; a
    // Persian keyboard's digits become 0-9.
    final code = tester.widget<TextField>(find.byType(TextField));
    expect(code.keyboardType, TextInputType.number);
    await tester.enterText(find.byType(TextField), '۱۲a3 4-۵٦');
    expect(code.controller!.text, '123456');

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('direct sign-in shows a 406 only after the final failure', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi()
      ..signInOutcome = {
        'password_accepted': true,
        'error': 'Token request returned HTTP 406.',
        'error_code': SignInError.tokenBlocked,
      };
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'me@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'pw');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    await tester.pump();

    final l = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l.signingIn), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('406'), findsNothing);

    api.signInProgress = {...api.signInOutcome!, 'step': SignInStep.failed};
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text(l.browserSignInBlocked), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('a blocked browser sign-in retries in the browser', (
    tester,
  ) async {
    stillMotion(tester);
    final core = CoreController(() async => FakeApi());
    addTearDown(core.dispose);
    const rawError =
        "Mozilla's security check refused this sign-in from here. "
        'Sign in with the browser in the ArshiaVPN app instead.';
    final state = SignInState.fromJson({
      'email': 'me@example.com',
      'step': SignInStep.failed,
      'error': rawError,
      'error_code': 'blocked',
    });
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(
              context,
              core,
              started: state,
              onBrowserRetry: () => retries++,
            ),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Mozilla did not complete the final step of adding the account '
        '(HTTP 406).',
      ),
      findsOneWidget,
    );
    expect(find.text(rawError), findsNothing);
    expect(retries, 0);

    await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
    await tester.pumpAndSettle();

    expect(retries, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('an email without an account says so and how to make one', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi()
      ..signInOutcome = {
        'step': SignInStep.failed,
        'message': 'The account was not added.',
        'error': 'No Firefox Account exists for this email.',
        'error_code': SignInError.noAccount,
      };
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa'),
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'nobody@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'pw');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    final l = lookupAppLocalizations(const Locale('fa'));
    // The form is back with the email as typed, to correct it.
    expect(find.text(l.signInFailed), findsNothing);
    expect(find.text('nobody@example.com'), findsOneWidget);
    expect(find.text(l.signInNoAccount), findsOneWidget);
    expect(find.text(l.signInNoAccountHint), findsOneWidget);
    expect(find.text(l.createAccountButton), findsOneWidget);
    expect(find.textContaining('No Firefox Account'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('an account without a password offers to set one', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi()
      ..signInOutcome = {
        'step': SignInStep.failed,
        'message': 'The account was not added.',
        'error': 'This account has no password.',
        'error_code': SignInError.noPassword,
      };
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa'),
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'google@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'pw');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    final l = lookupAppLocalizations(const Locale('fa'));
    // Its own text, and the button to set a password instead of Try again.
    expect(find.text(l.signInNoPassword), findsOneWidget);
    expect(find.text(l.setPasswordButton), findsOneWidget);
    expect(find.text(l.tryAgain), findsNothing);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });

  testWidgets('a wrong password keeps the form and what was typed', (
    tester,
  ) async {
    stillMotion(tester);
    final api = FakeApi()
      ..signInOutcome = {
        'step': SignInStep.failed,
        'error': 'Incorrect password.',
        'error_code': SignInError.wrongPassword,
      };
    final core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
    );
    core.start();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: VpnApp.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSignInDialog(context, core),
            child: const Text('add'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.textInput,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput,
        null,
      ),
    );
    bool saveAsked() => calls.any(
      (c) =>
          c.method == 'TextInput.finishAutofillContext' && c.arguments == true,
    );
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'me@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'almost-righ');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    final l = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l.signInWrongPassword), findsOneWidget);
    // A refused password is not offered for saving.
    expect(saveAsked(), isFalse);
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields, hasLength(2));
    expect(fields[0].controller!.text, 'me@example.com');
    expect(fields[1].controller!.text, 'almost-righ');
    expect(fields[1].focusNode!.hasFocus, isTrue);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);

    // Sending the corrected password starts a new sign-in.
    api.signInOutcome = null;
    await tester.enterText(find.byType(TextField).at(1), 'almost-right');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pumpAndSettle();
    // Accepted: now it is offered.
    expect(saveAsked(), isTrue);
    expect(find.text(l.signInWrongPassword), findsNothing);
    expect(find.text(l.stepEmailCode('me@example.com')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    core.dispose();
  });
}
