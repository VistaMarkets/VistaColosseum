/// Where the `X-Vista-Step-Up` proof for saving a withdrawal address comes
/// from (VBE withdrawal spec FR-46, `gateway-openapi.yaml`
/// `saveWithdrawalDestination`).
///
/// Merchant refuses a save with no proof, or with one it does not accept,
/// as `403 STEP_UP_REQUIRED`. The app used to send none at all, so every
/// live save was refused and no withdrawal could follow (VBE audit F-01).
/// Every save now asks this port first and sends what it returns.
///
/// What a proof is belongs to the VBE step-up spec, which is not written
/// yet. Until it is, live mode installs [UnavailableStepUp], so the app says
/// saving is not on yet instead of sending a request it knows will be
/// refused. When the spec lands, only the live binding changes.
abstract interface class StepUpPort {
  /// Whether this build can make a proof at all. Asked first, so a build
  /// that can't says so before anything else (PR #147 review, F5).
  Future<bool> available();

  /// A proof for saving [address], or null when this build cannot make one.
  Future<String?> proofForSave(String address);
}

/// The live binding until the VBE step-up spec defines the proof: it has
/// none to give.
class UnavailableStepUp implements StepUpPort {
  const UnavailableStepUp();

  @override
  Future<bool> available() async => false;

  @override
  Future<String?> proofForSave(String address) async => null;
}

/// The demo's stand-in. The demo repository moves no money and does not
/// check it.
class DemoStepUp implements StepUpPort {
  const DemoStepUp();

  @override
  Future<bool> available() async => true;

  @override
  Future<String?> proofForSave(String address) async => 'demo-step-up';
}
