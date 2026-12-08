import '../../api/gateway_client.dart';
import 'funding_repository.dart';
import 'step_up.dart';
import 'withdrawal_intent.dart';

/// Where deposit and withdraw get their data: the demo until live mode
/// installs the Gateway's ([Repositories.configure] with `API_STAGED`
/// naming `funding`).
abstract final class Funding {
  static FundingRepository repository = DemoFundingRepository();

  /// Where the `X-Vista-Step-Up` proof for saving an address comes from.
  /// It follows [repository] unless set: the demo's stand-in with the demo,
  /// and [UnavailableStepUp] with anything that moves real money, until the
  /// backend's step-up confirmation exists (the VBE step-up spec, not
  /// written yet). Tied to the repository so live mode cannot be installed
  /// without it.
  static StepUpPort get stepUp =>
      _stepUp ??
      (repository.simulated ? const DemoStepUp() : const UnavailableStepUp());
  static set stepUp(StepUpPort? port) => _stepUp = port;
  static StepUpPort? _stepUp;

  /// Where the withdrawal the user confirmed is kept, with its idempotency
  /// key, until the Gateway gives a final answer (VBE audit F-09).
  static WithdrawalIntentStore intents = PrefsWithdrawalIntentStore();

  /// Back to the demo (tests).
  static void reset() {
    repository = DemoFundingRepository();
    _stepUp = null;
    intents = MemoryWithdrawalIntentStore();
    DemoFundingRepository.reset();
  }
}

/// How a refusal is shown: a sheet that stops the flow, or a line on the
/// screen the user is on.
enum ProblemKind { sheet, inline }

/// A Gateway refusal in the user's words (withdrawal spec §5.5, MoonPay
/// handoff step 1). Unknown tokens fall back to a safe retry message.
class FundingProblem {
  const FundingProblem(this.title, this.body, {this.kind = ProblemKind.inline});

  final String title;
  final String body;
  final ProblemKind kind;

  /// The sheet with "View orders" for open orders.
  bool get isOrdersOpen => title == _ordersOpen.title;

  static const _ordersOpen = FundingProblem(
    'Close your open orders first',
    'Withdrawals wait until none are open, so money in a trade can’t leave '
        'halfway through it.',
    kind: ProblemKind.sheet,
  );

  /// A withdrawal send that may have gone through: the request left the
  /// phone and no answer said it was refused. A timeout, a dropped
  /// connection, a 5xx other than the refusals the contract lists, or a
  /// success the app could not read. The withdrawal can already be
  /// `SUBMITTED` (VBE audit F-09), so the app must not say nothing was sent.
  static bool outcomeUnknown(Object error) {
    if (error is! GatewayException) return true;
    if (error.status == 0) {
      return error.error == 'timeout' || error.error == 'network';
    }
    if (error.status >= 200 && error.status < 300) return true;
    if (error.status >= 500) {
      return !_refusedBeforeWriting.contains(error.error);
    }
    return false;
  }

  /// 5xx answers the withdrawal spec (§5.5) gives before any withdrawal row
  /// is written, so nothing was sent.
  static const _refusedBeforeWriting = {
    'WITHDRAWALS_DISABLED',
    'BALANCE_UNVERIFIED',
    'FEE_UNAVAILABLE',
    'DECIMALS_UNAVAILABLE',
  };

  /// The backend answered after it looked the idempotency key up, so the
  /// answer is about every send under that key, earlier ones included. VBE
  /// `WithdrawalService.request` refuses `WITHDRAWALS_DISABLED`,
  /// `DECIMALS_UNAVAILABLE` and body errors before that lookup (its step 1,
  /// spec §5.5), and the Gateway or the phone can refuse before Merchant
  /// is reached at all (`401`, `429`, `no_token`). Those say nothing about
  /// an earlier send under the same key that got no answer, so its key is
  /// kept (dw-review of PR #147, HIGH). Listed by what is known to come
  /// after the lookup; anything else is treated as before it.
  static bool answeredAfterKeyLookup(Object error) =>
      error is GatewayException && _afterKeyLookup.contains(error.error);

  static const _afterKeyLookup = {
    'DELEGATION_INACTIVE',
    'DISCLOSURE_STALE',
    'DESTINATION_UNKNOWN',
    'DESTINATION_COOLING_OFF',
    'DESTINATION_RETIRED',
    'DESTINATION_IS_SELF',
    'DESTINATION_DENIED',
    'DESTINATION_OFF_CURVE',
    'DESTINATION_NOT_WALLET',
    'DESTINATION_INVALIDATED',
    'ORDERS_OPEN',
    'WITHDRAWAL_IN_FLIGHT',
    'INSUFFICIENT_BALANCE',
    'INSUFFICIENT_SOL_FOR_FEES',
    'SWEEP_AMOUNT_MISMATCH',
    'AMOUNT_BELOW_RENT_EXEMPT',
    'FEE_ABOVE_MAX',
    'WITHDRAWAL_LIMIT_EXCEEDED',
    'BALANCE_UNVERIFIED',
    'FEE_UNAVAILABLE',
  };

  /// The phone could not keep the withdrawal's key, so nothing was sent.
  static const intentNotSaved = FundingProblem(
    'Can’t save this on your phone',
    'Vista keeps a record of each withdrawal before sending it, so a retry '
        'can’t send it twice, and that record couldn’t be saved. Nothing '
        'was sent. Try again in a moment.',
  );

  /// What the Review screen shows when [outcomeUnknown].
  static const sendUnknown = FundingProblem(
    'We couldn’t tell if it was sent',
    'Vista didn’t hear back in time, so this withdrawal may already be on '
        'its way. Check Transfers before you start a new one. Trying again '
        'here sends the same request, so it can’t go out twice.',
  );

  /// Saving an address needs a confirmation this build can't make yet.
  static const stepUpUnavailable = FundingProblem(
    'Saving addresses isn’t on yet',
    'Vista can’t confirm it’s you for a new address on this version of the '
        'app yet. Nothing was saved.',
  );

  /// [of] for a withdrawal send: [sendUnknown] when it may have gone out.
  static FundingProblem ofWithdrawal(Object error) =>
      outcomeUnknown(error) ? sendUnknown : of(error);

  static FundingProblem of(Object error) {
    if (error is! GatewayException) return _generic;
    return switch (error.error) {
      'ORDERS_OPEN' => _ordersOpen,
      'WITHDRAWAL_IN_FLIGHT' => const FundingProblem(
        'One withdrawal at a time',
        'Your last withdrawal is still on its way. You can start another once '
            'it’s final on Solana, usually within a minute.',
        kind: ProblemKind.sheet,
      ),
      'WITHDRAWALS_DISABLED' => const FundingProblem(
        'Withdrawals are paused',
        'We’ve paused withdrawals for everyone for now. Your funds stay in '
            'your own wallet and you can still trade. You can still remove '
            'saved addresses.',
        kind: ProblemKind.sheet,
      ),
      'DESTINATION_COOLING_OFF' => const FundingProblem(
        'This address isn’t ready yet',
        'It can’t receive money yet. Try again in a little while.',
      ),
      'DESTINATION_RETIRED' => const FundingProblem(
        'Add this address again',
        'It was paused after a change to your account. Add it again to keep '
            'using it.',
      ),
      'DESTINATION_EXISTS' => const FundingProblem(
        'Already saved',
        'This address is already in your saved addresses.',
      ),
      'DESTINATION_IS_SELF' => const FundingProblem(
        'That’s your own Vista wallet',
        'Withdraw to a wallet or exchange address outside Vista.',
      ),
      'DESTINATION_INVALID' ||
      'DESTINATION_OFF_CURVE' ||
      'DESTINATION_NOT_WALLET' => const FundingProblem(
        'Not a Solana wallet address',
        'Check you copied a Solana address, not one for another network.',
      ),
      'DESTINATION_DENIED' || 'DESTINATION_INVALIDATED' => const FundingProblem(
        'This address can’t receive withdrawals',
        'Pick another wallet or exchange address.',
      ),
      'DESTINATION_LIMIT' => const FundingProblem(
        'Too many addresses',
        'You can save up to 10 addresses and add 5 in a day.',
      ),
      'CONTACT_EMAIL_UNVERIFIED' => const FundingProblem(
        'Verify your email first',
        'We email you whenever an address is added, so a verified email is '
            'needed first.',
      ),
      'CONTACT_EMAIL_RECENT' => const FundingProblem(
        'Your email changed recently',
        'For your safety, try again 24 hours after changing it.',
      ),
      'STEP_UP_REQUIRED' => const FundingProblem(
        'Confirm it’s you',
        'Saving an address needs a fresh confirmation. Try again.',
      ),
      'INSUFFICIENT_BALANCE' => const FundingProblem(
        'More than you have',
        'Lower the amount, or use Max.',
      ),
      'INSUFFICIENT_SOL_FOR_FEES' => const FundingProblem(
        'Add a little SOL',
        'Network fees are paid in SOL, and there isn’t enough left to pay '
            'this one.',
      ),
      'AMOUNT_BELOW_RENT_EXEMPT' => const FundingProblem(
        'Send a bit more SOL',
        'A brand-new wallet needs at least 0.00089 SOL to open.',
      ),
      'SWEEP_AMOUNT_MISMATCH' => const FundingProblem(
        'Your balance just changed',
        'Tap Max again to send everything.',
      ),
      'WITHDRAWAL_LIMIT_EXCEEDED' => const FundingProblem(
        'Over today’s limit',
        'That’s more than can be withdrawn in a day. Try a smaller amount.',
      ),
      'FEE_ABOVE_MAX' || 'FEE_UNAVAILABLE' => const FundingProblem(
        'Network fees are high right now',
        'Try again in a few minutes.',
      ),
      'BALANCE_UNVERIFIED' => const FundingProblem(
        'Can’t read your balance right now',
        'We couldn’t reach Solana. Your funds haven’t moved.',
      ),
      'AMOUNT_INVALID' || 'AMOUNT_PRECISION' => const FundingProblem(
        'Check the amount',
        'That amount can’t be sent. Try another.',
      ),
      'REGION_BLOCKED' => const FundingProblem(
        'Not available where you are',
        'Deposits and withdrawals aren’t offered in your region.',
        kind: ProblemKind.sheet,
      ),
      'TERMS_STALE' => const FundingProblem(
        'Accept the latest terms',
        'Open Settings to review and accept them, then try again.',
        kind: ProblemKind.sheet,
      ),
      'RATE_LIMITED' || 'rate_limited' => const FundingProblem(
        'Too many tries',
        'Wait a moment and try again.',
      ),
      _ => _generic,
    };
  }

  static const _generic = FundingProblem(
    'Something went wrong',
    'Nothing was sent. Try again in a moment.',
  );
}
