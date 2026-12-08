import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/core/links/link_target.dart';

/// Pushes and links come from outside the app: only the allowlist opens.
void main() {
  group('push data', () {
    test('each allowed target', () {
      expect(
        LinkTarget.fromPush({'type': 'asset', 'ticker': 'sol'}),
        const AssetLink('SOL'),
      );
      expect(
        LinkTarget.fromPush({'type': 'trader', 'handle': 'kaito.eth'}),
        const ProfileLink('kaito.eth'),
      );
      expect(
        LinkTarget.fromPush({'type': 'market', 'symbol': 'orion'}),
        const MarketLink('ORION'),
      );
      expect(
        LinkTarget.fromPush({
          'type': 'call',
          'handle': 'kaito.eth',
          'ticker': 'ETH',
        }),
        const CallLink('kaito.eth', 'ETH'),
      );
      expect(LinkTarget.fromPush({'type': 'inbox'}), const InboxLink());
    });

    test('anything else is nothing', () {
      for (final data in <Map<String, Object?>>[
        {},
        {'type': 'route', 'route': '/settings'},
        {'type': 'asset'},
        {'type': 'asset', 'ticker': 'SOL/../x'},
        {'type': 'asset', 'ticker': 'TOOLONGTICKER1'},
        {'type': 'asset', 'ticker': 42},
        {'type': 'trader', 'handle': 'a b'},
        {'type': 'trader', 'handle': '<script>'},
        {'type': 'call', 'handle': 'kaito.eth'},
        {'type': 'url', 'url': 'https://evil.example'},
      ]) {
        expect(LinkTarget.fromPush(data), isNull, reason: '$data');
      }
    });
  });

  group('links', () {
    test("Vista's own links", () {
      expect(
        LinkTarget.fromUri(Uri.parse('https://vistamarkets.xyz/a/btc')),
        const AssetLink('BTC'),
      );
      expect(
        LinkTarget.fromUri(Uri.parse('https://www.vistamarkets.xyz/u/Orion')),
        const ProfileLink('Orion'),
      );
      expect(
        LinkTarget.fromUri(Uri.parse('https://vistamarkets.xyz/m/zed')),
        const MarketLink('ZED'),
      );
    });

    test('other schemes, hosts, paths and extras are rejected', () {
      for (final link in [
        'http://vistamarkets.xyz/a/btc',
        'vista://a/btc',
        'intent://vistamarkets.xyz/a/btc',
        'https://vistamarkets.xyz.evil.example/a/btc',
        'https://evil.example/a/btc',
        'https://vistamarkets.xyz:8443/a/btc',
        'https://user@vistamarkets.xyz/a/btc',
        'https://vistamarkets.xyz/a/btc?next=/settings',
        'https://vistamarkets.xyz/a/btc#x',
        'https://vistamarkets.xyz/a',
        'https://vistamarkets.xyz/a/btc/more',
        'https://vistamarkets.xyz/settings/x',
        'https://vistamarkets.xyz/c/abc123',
      ]) {
        expect(LinkTarget.fromUri(Uri.parse(link)), isNull, reason: link);
      }
    });
  });
}
