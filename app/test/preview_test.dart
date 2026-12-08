import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/api/gateway_client.dart';
import 'package:vista_colosseum/auth/preview.dart';

void main() {
  test('preview signs in with any button and starts as a new user', () async {
    final session = PreviewAuthSession();
    expect(session.current.isAuthenticated, isFalse);
    await session.signIn(loginMethod: 'google');
    expect(session.current.loginMethod, 'google');

    final accounts = PreviewAccounts();
    await expectLater(
      accounts.me(),
      throwsA(
        isA<GatewayException>().having(
          (e) => e.error,
          'error',
          'ACCOUNT_MISSING',
        ),
      ),
    );
    final made = await accounts.bootstrap(
      termsVersion: PreviewAccounts.termsVersion,
      country: 'GB',
      loginMethod: 'google',
    );
    expect(made.country, 'GB');
    // No step to hold on: the gate asks for the handle because it is missing.
    expect(made.onboardingStep, isNull);
    expect(made.handle, isNull);
    expect((await accounts.me()).country, 'GB');

    final named = await accounts.update(handle: 'maya_1');
    expect(named.handle, 'maya_1');
    expect((await accounts.me()).handle, 'maya_1');
    expect((await accounts.me()).country, 'GB');
  });
}
