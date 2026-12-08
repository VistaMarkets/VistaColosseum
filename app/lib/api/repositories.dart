import '../auth/auth_session.dart';
import '../features/assets/assets_repository.dart';
import '../features/calls/calls_repository.dart';
import '../features/live/prices_repository.dart';
import '../features/markets/explore_repository.dart';
import '../features/notifications/notifications_repository.dart';
import '../features/people/traders_repository.dart';
import '../features/portfolio/portfolio_repository.dart';
import '../features/wallet/wallet_repository.dart';

/// The repositories the screens read, defaulting to demo fixtures.
/// Each starts as its mock, so the demo, tests and any repository live mode
/// does not cover yet keep today's data. Tests may assign a fake.
abstract final class Repositories {
  static AssetsRepository assets = const MockAssetsRepository();

  /// Prices and their history. Live as soon as live mode is (no
  /// `API_STAGED` needed); the replay of a real call reads its history.
  static PricesRepository prices = const MockPricesRepository();

  /// The Gateway's calls and feeds, or null: the demo's calls are the
  /// simulated store (`CallsStore`).
  static CallsRepository? callsRepository;
  static CallsRepository get calls => callsRepository!;
  static bool get callsLive => callsRepository != null;

  /// The Gateway's Explore rails and social reads, or null: the demo
  /// derives its rails from its own stores.
  static ExploreRepository? exploreRepository;
  static ExploreRepository get explore => exploreRepository!;
  static bool get exploreLive => exploreRepository != null;

  /// The Gateway's inbox and notification switches, or null: the demo's
  /// notes are fixtures (`Notifications`).
  static NotificationsRepository? notificationsRepository;
  static NotificationsRepository get notifications => notificationsRepository!;
  static bool get notificationsLive => notificationsRepository != null;

  /// The Gateway's portfolio, or null: the demo's portfolio is the
  /// simulated store itself (`Scenario`), so there is no mock to swap in.
  static PortfolioRepository? portfolioRepository;

  /// The portfolio repository; only read when [portfolioLive].
  static PortfolioRepository get portfolio => portfolioRepository!;

  /// True when equity, positions and orders come from the Gateway.
  static bool get portfolioLive => portfolioRepository != null;

  /// The Gateway's people and follow graph, or null: the demo's people are
  /// fixtures (`FollowMock`, `Scenario.followed`).
  static TradersRepository? tradersRepository;
  static TradersRepository get traders => tradersRepository!;
  static bool get tradersLive => tradersRepository != null;

  /// The Gateway's wallet reads (address, balance, deposits), or null: the
  /// demo moves no funds, so Settings › Deposit stays a note.
  static WalletRepository? walletRepository;
  static WalletRepository get wallet => walletRepository!;
  static bool get walletLive => walletRepository != null;

  /// Opens the `/v1/ws` `balances` subscription the wallet screen holds
  /// while shown, or null with [walletRepository]. On web it is the stub,
  /// which opens no socket (`balances_socket_stub.dart`).
  static Stream<String> Function()? walletFrames;

  /// The signed-in session live mode runs on, or null (the demo, or the
  /// demo env with `API=live`). The wallet screen reads it to decide
  /// whether an address it cannot verify may be shown on a dev build.
  static AuthSession? session;

  /// True when [assets] is the Gateway's, so writes (asset follows) are sent.
  static bool get assetsLive => assets is! MockAssetsRepository;
}
