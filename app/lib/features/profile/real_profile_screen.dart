import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../api/repositories.dart';
import '../../charting/charting.dart';
import '../../design_system/design_system.dart';
import '../share/share_actions.dart';
import '../people/traders_repository.dart';
import '../people/traders_session.dart';

/// A real person's profile in live mode (`API_STAGED=traders`), from
/// `GET /v1/traders/{traderId}` and its `/stats`. It shows what the
/// Gateway has: handle, bio, counts, Follow, and the record for a chosen
/// period. The demo profile's market, holdings and receipts have no
/// endpoint yet, so they are not drawn; calls arrive with the feed.
class RealProfileScreen extends StatefulWidget {
  const RealProfileScreen({super.key, required this.trader});

  /// Who, as a list named them; the profile loads on open.
  final TraderRef trader;

  static Route<void> route(TraderRef trader) =>
      MaterialPageRoute(builder: (_) => RealProfileScreen(trader: trader));

  @override
  State<RealProfileScreen> createState() => _RealProfileScreenState();
}

class _RealProfileScreenState extends State<RealProfileScreen> {
  TraderProfile? _profile;
  bool _failed = false;

  /// The record's period; all-time comes with the profile.
  StatsPeriod _period = StatsPeriod.all;
  final _stats = <StatsPeriod, TraderStats>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await Repositories.traders.profile(widget.trader.traderId);
      if (!mounted) return;
      setState(() {
        _profile = p;
        _stats[p.stats.period] = p.stats;
      });
    } catch (e) {
      debugPrint('RealProfileScreen: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _choose(StatsPeriod period) async {
    setState(() => _period = period);
    if (_stats.containsKey(period)) return;
    try {
      final s = await Repositories.traders.stats(
        widget.trader.traderId,
        period,
      );
      if (mounted) setState(() => _stats[period] = s);
    } catch (e) {
      debugPrint('RealProfileScreen stats: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            VistaTitleBar(
              title: widget.trader.handle,
              onBack: () => Navigator.of(context).maybePop(),
              actions: [
                VistaGlyphButton(
                  glyph: '↗',
                  size: 20,
                  semanticLabel: 'Share',
                  onPressed: () => shareProfile(
                    context,
                    widget.trader.handle,
                    demoRecord: false,
                    bio: _profile?.bio,
                    followers: _profile?.followerCount,
                  ),
                ),
              ],
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final p = _profile;
    if (p == null) {
      return _failed
          ? VistaEmptyState(
              message: 'Profile unavailable',
              actionLabel: 'Try again',
              onAction: () {
                setState(() => _failed = false);
                _load();
              },
            )
          : const SingleChildScrollView(
              child: Column(
                children: [
                  VistaSkeletonProfileHeader(bannerHeight: 142),
                  Padding(
                    padding: EdgeInsets.all(VistaSpace.gutter),
                    child: VistaSkeletonList(),
                  ),
                ],
              ),
            );
    }
    const gap = SizedBox(height: VistaSpace.xl);
    final handle = p.ref.handle;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.lg,
        VistaSpace.gutter,
        MediaQuery.paddingOf(context).bottom + VistaSpace.xl,
      ),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: CircleAvatar(
            radius: 39,
            backgroundColor: VistaColors.surfaceRaised,
            foregroundColor: VistaColors.textSecondary,
            child: Text(
              handle.isEmpty ? '?' : handle.characters.first.toUpperCase(),
              style: VistaType.titleDense,
            ),
          ),
        ),
        const SizedBox(height: VistaSpace.md),
        Row(
          children: [
            Expanded(
              child: Text(
                handle,
                style: VistaType.titleCalm,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: VistaSpace.md),
            ListenableBuilder(
              listenable: Listenable.merge([
                TradersSession.followers,
                TradersSession.following,
              ]),
              builder: (context, _) => VistaFollowButton(
                following: TradersSession.follows(p.ref),
                onPressed: () => TradersSession.toggleFollow(p.ref),
              ),
            ),
          ],
        ),
        Text('@$handle', style: VistaType.secondary),
        if (p.bio.isNotEmpty) ...[
          const SizedBox(height: VistaSpace.md),
          Text(p.bio, style: VistaType.bodyCalm),
        ],
        gap,
        DecoratedBox(
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.all(VistaSpace.gutter),
            child: Row(
              children: [
                Expanded(
                  child: VistaCountStat(
                    value: groupDigits(p.followerCount.toDouble(), 0),
                    label: 'Followers',
                  ),
                ),
                Expanded(
                  child: VistaCountStat(
                    value: groupDigits(p.followingCount.toDouble(), 0),
                    label: 'Following',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: VistaSpace.xxl),
        Text('Record', style: VistaType.headline),
        const SizedBox(height: VistaSpace.lg),
        VistaSpanSelector(
          labels: [for (final s in StatsPeriod.values) s.label],
          selectedIndex: _period.index,
          onChanged: (i) => _choose(StatsPeriod.values[i]),
        ),
        gap,
        _record(_stats[_period]),
      ],
    );
  }

  /// Win rate, average return, calls and average hold; dashes while the
  /// chosen period loads.
  Widget _record(TraderStats? s) {
    final ret = s?.avgReturnPct.value;
    return Row(
      children: [
        Expanded(
          child: VistaCountStat(
            value: s == null ? '—' : '${s.winRatePct.text}%',
            label: 'Win rate',
          ),
        ),
        Expanded(
          child: VistaCountStat(
            value: ret == null
                ? '—'
                : '${ret < Decimal.zero ? '−' : '+'}'
                      '${ret.abs().toStringAsFixed(1)}%',
            label: 'Avg return',
            valueColor: ret == null
                ? VistaColors.textMuted
                : ret < Decimal.zero
                ? VistaColors.short
                : VistaColors.long,
          ),
        ),
        Expanded(
          child: VistaCountStat(
            value: s == null ? '—' : '${s.callCount}',
            label: 'Calls',
          ),
        ),
        Expanded(
          child: VistaCountStat(
            value: s == null ? '—' : holdLabel(s.avgHoldSeconds),
            label: 'Avg hold',
          ),
        ),
      ],
    );
  }
}

/// "2.1d", "5.0h", "30m": the contract sends seconds and leaves the label
/// to the client.
String holdLabel(int seconds) {
  if (seconds >= 86400) return '${(seconds / 86400).toStringAsFixed(1)}d';
  if (seconds >= 3600) return '${(seconds / 3600).toStringAsFixed(1)}h';
  return '${(seconds / 60).round()}m';
}
