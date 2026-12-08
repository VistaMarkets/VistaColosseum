/// Sample account shown on the Settings screen (Figma 442:102). Simulated.
abstract final class SettingsMock {
  /// Bio as designed; the backend caps bios at 60 characters.
  static const bio = 'Macro-first. Mostly BTC and SOL, rarely past 5x.';

  /// The design shows an Ethereum-style `0x7a3f…C41b`, but the backend's
  /// Phase 1 wallet is a Solana (base58) address, so the demo shows one.
  /// Not a real wallet.
  static const wallet = '7a3fQm9ZkL2vXcR8tHy4NbW1uPe6sDgJ5oViC41b';

  /// First four and last four characters.
  static String get walletShort =>
      '${wallet.substring(0, 4)}…${wallet.substring(wallet.length - 4)}';

  /// Notification categories, in the inbox's order (`NoteKind`). Live mode
  /// saves them as the staged contract's fields (`NotificationsSession`).
  static const categories = [
    ('positions', 'Positions', 'Fills, stop-loss, take-profit and liquidation'),
    ('calls', 'Calls', 'Your calls settling, joined or copied'),
    ('people', 'People', 'New followers and calls from people you follow'),
    ('markets', 'Markets', 'Your market and big moves in what you hold'),
  ];

  static const termsVersion = '2026-09-16';
  static const country = 'United States';
}
