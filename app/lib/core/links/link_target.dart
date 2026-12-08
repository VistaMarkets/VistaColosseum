/// Where a tapped push or an incoming link may take someone, and nowhere
/// else. Both arrive from outside the app, so both are untrusted (#56):
/// another app can hand Vista any URI, and a push's data is only as good
/// as whoever sent it. Everything goes through this one allowlist, in Dart,
/// before anything opens.
///
/// The allowlist:
///
/// | Target  | Push data                            | Link                         |
/// |---------|--------------------------------------|------------------------------|
/// | Asset   | `{type: asset, ticker: SOL}`         | `https://vistamarkets.xyz/a/sol` |
/// | Profile | `{type: trader, handle: Orion}`      | `https://vistamarkets.xyz/u/Orion` |
/// | Market  | `{type: market, symbol: ORION}`      | `https://vistamarkets.xyz/m/orion` |
/// | Call    | `{type: call, handle: kaito.eth, ticker: ETH}` | (none: `/c/` codes need the Gateway) |
/// | Inbox   | `{type: inbox}`                      | (none)                       |
///
/// Links: https only, host `vistamarkets.xyz` or `www.vistamarkets.xyz`,
/// no port, user, query or fragment, exactly two path segments. Values:
/// tickers and symbols 1-12 letters or digits, handles 1-32 letters,
/// digits, `.`, `_` or `-`. Anything else is null, and the caller goes
/// Home.
sealed class LinkTarget {
  const LinkTarget();

  /// The target in a push's data, or null if it isn't one of the above.
  static LinkTarget? fromPush(Map<String, Object?> data) {
    String? field(String key) => switch (data[key]) {
      final String s => s,
      _ => null,
    };
    return switch (field('type')) {
      'asset' => AssetLink.of(field('ticker')),
      'trader' => ProfileLink.of(field('handle')),
      'market' => MarketLink.of(field('symbol')),
      'call' => CallLink.of(field('handle'), field('ticker')),
      'inbox' => const InboxLink(),
      _ => null,
    };
  }

  /// The target [uri] names, or null if it isn't one of Vista's links.
  static LinkTarget? fromUri(Uri uri) {
    if (uri.scheme != 'https' ||
        !hosts.contains(uri.host) ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final path = uri.pathSegments;
    if (path.length != 2) return null;
    final value = path[1];
    return switch (path[0]) {
      'a' => AssetLink.of(value),
      'u' => ProfileLink.of(value),
      'm' => MarketLink.of(value),
      _ => null,
    };
  }

  static const hosts = {'vistamarkets.xyz', 'www.vistamarkets.xyz'};

  static final _ticker = RegExp(r'^[A-Za-z0-9]{1,12}$');
  static final _handle = RegExp(r'^[A-Za-z0-9._-]{1,32}$');

  static String? _validTicker(String? s) =>
      s != null && _ticker.hasMatch(s) ? s.toUpperCase() : null;
  static String? _validHandle(String? s) =>
      s != null && _handle.hasMatch(s) ? s : null;
}

/// An asset's trade page.
class AssetLink extends LinkTarget {
  const AssetLink(this.ticker);
  final String ticker;

  static AssetLink? of(String? s) => switch (LinkTarget._validTicker(s)) {
    final t? => AssetLink(t),
    null => null,
  };

  @override
  bool operator ==(Object other) =>
      other is AssetLink && other.ticker == ticker;
  @override
  int get hashCode => ticker.hashCode;
}

/// Someone's profile.
class ProfileLink extends LinkTarget {
  const ProfileLink(this.handle);
  final String handle;

  static ProfileLink? of(String? s) => switch (LinkTarget._validHandle(s)) {
    final h? => ProfileLink(h),
    null => null,
  };

  @override
  bool operator ==(Object other) =>
      other is ProfileLink && other.handle == handle;
  @override
  int get hashCode => handle.hashCode;
}

/// A trader market, by its ticker.
class MarketLink extends LinkTarget {
  const MarketLink(this.symbol);
  final String symbol;

  static MarketLink? of(String? s) => switch (LinkTarget._validTicker(s)) {
    final t? => MarketLink(t),
    null => null,
  };

  @override
  bool operator ==(Object other) =>
      other is MarketLink && other.symbol == symbol;
  @override
  int get hashCode => symbol.hashCode;
}

/// A caller's call on an asset.
class CallLink extends LinkTarget {
  const CallLink(this.handle, this.ticker);
  final String handle;
  final String ticker;

  static CallLink? of(String? handle, String? ticker) {
    final h = LinkTarget._validHandle(handle);
    final t = LinkTarget._validTicker(ticker);
    return h == null || t == null ? null : CallLink(h, t);
  }

  @override
  bool operator ==(Object other) =>
      other is CallLink && other.handle == handle && other.ticker == ticker;
  @override
  int get hashCode => Object.hash(handle, ticker);
}

/// The notifications inbox.
class InboxLink extends LinkTarget {
  const InboxLink();

  @override
  bool operator ==(Object other) => other is InboxLink;
  @override
  int get hashCode => 0;
}
