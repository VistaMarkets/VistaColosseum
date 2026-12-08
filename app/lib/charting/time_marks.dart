/// Label spacings the time axis may use, finest first.
const _spacings = [
  Duration(minutes: 1),
  Duration(minutes: 5),
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(hours: 1),
  Duration(hours: 2),
  Duration(hours: 4),
  Duration(hours: 6),
  Duration(hours: 12),
  Duration(days: 1),
  Duration(days: 2),
  Duration(days: 7),
  Duration(days: 14),
  Duration(days: 30),
];

/// Indexes of the candles that get a time label.
///
/// Picks the finest clock spacing (15m, 1h, 2h, 1 day…) that keeps labels at
/// least [minGap] apart when each candle is [slot] wide, then labels only
/// the candles that open on a whole multiple of it, so the axis reads 06:00,
/// 08:00, 10:00 rather than wherever the window happens to start. Without
/// [period] it takes the time each candle covers from the first two. With
/// [utcBoundaries] a whole multiple is read on the UTC clock, for buckets
/// aligned to it: on a local clock a 4h bucket may never land on one.
///
/// Spacings of a day or more label the first candle in each stretch (each
/// week, each month, each quarter), so 3-day and weekly candles, which
/// rarely open exactly on such a boundary, still get their labels. Past
/// two weeks the stretches are calendar months: 1, 2, 3, 6 or 12.
List<int> timeMarks(
  List<DateTime> times,
  double slot, {
  double minGap = 56,
  Duration? period,
  bool utcBoundaries = false,
}) {
  if (slot <= 0 || (period == null && times.length < 2)) return const [];
  period ??= times[1].difference(times[0]);
  if (period <= Duration.zero) return const [];
  final per = period;
  bool apart(double days) =>
      days * Duration.secondsPerDay / per.inSeconds * slot >= minGap;
  DateTime clock(DateTime t) => utcBoundaries ? t.toUtc() : t;

  final spacing = _markSpacings
      .where((s) => s >= per && apart(s.inSeconds / Duration.secondsPerDay))
      .firstOrNull;
  if (spacing != null && spacing < const Duration(days: 1)) {
    return [
      for (var i = 0; i < times.length; i++)
        if (_onBoundary(clock(times[i]), spacing)) i,
    ];
  }

  // A day or more: which stretch each candle opens in.
  final int Function(DateTime) stretch;
  final bool Function(DateTime) opens;
  if (spacing != null) {
    stretch = (t) => _dayNumber(t) ~/ spacing.inDays;
    opens = (t) => _onBoundary(t, spacing);
  } else {
    final months = _monthSteps.firstWhere(
      (m) => apart(m * _daysPerMonth),
      orElse: () => _monthSteps.last,
    );
    stretch = (t) => (t.year * 12 + t.month - 1) ~/ months;
    opens = (t) =>
        t.day == 1 &&
        t.hour == 0 &&
        t.minute == 0 &&
        (t.year * 12 + t.month - 1) % months == 0;
  }
  // The window's first candle is labelled only if it opens its stretch;
  // otherwise that stretch began before the window.
  return [
    for (var i = 0; i < times.length; i++)
      if (i == 0
          ? opens(clock(times[0]))
          : stretch(clock(times[i])) != stretch(clock(times[i - 1])))
        i,
  ];
}

/// [timeMarks]' spacings: the clock's, up to two weeks; months after.
final _markSpacings = [
  for (final s in _spacings)
    if (s <= const Duration(days: 14)) s,
];

/// Month stretches [timeMarks] may label, finest first.
const _monthSteps = [1, 2, 3, 6, 12];

/// An average month, in days, for spacing month labels.
const double _daysPerMonth = 30.44;

/// Whole days since 1970-01-01 on [t]'s own calendar.
int _dayNumber(DateTime t) =>
    DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// The clock times to label on an axis [width] wide that runs from [start]
/// to [end], for a chart with no candles to hang them on (the feed card's
/// replay): the finest spacing [timeMarks] would pick that keeps labels
/// [minGap] apart, and every whole multiple of it in the span. Returns the
/// times and the spacing, which [timeLabel] takes to write them.
(List<DateTime>, Duration) timeTicks(
  DateTime start,
  DateTime end,
  double width, {
  double minGap = 56,
}) {
  final span = end.difference(start);
  if (width <= 0 || span <= Duration.zero) return (const [], Duration.zero);
  final perMs = width / span.inMilliseconds;
  final spacing = _spacings.firstWhere(
    (s) => s.inMilliseconds * perMs >= minGap,
    orElse: () => _spacings.last,
  );
  final out = <DateTime>[];
  // Walk from the start's midnight, so each step lands on the clock.
  var t = DateTime(start.year, start.month, start.day);
  while (!t.isAfter(end)) {
    if (!t.isBefore(start) && _onBoundary(t, spacing)) out.add(t);
    t = spacing < const Duration(days: 1)
        ? t.add(spacing)
        : DateTime(t.year, t.month, t.day + 1);
  }
  return (out, spacing);
}

bool _onBoundary(DateTime t, Duration spacing) {
  if (spacing < const Duration(days: 1)) {
    final minutes = t.hour * 60 + t.minute;
    return t.second == 0 && minutes % spacing.inMinutes == 0;
  }
  if (t.hour != 0 || t.minute != 0) return false;
  final day =
      DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return day % spacing.inDays == 0;
}

/// Month abbreviations as labels and fixture dates write them ("Sep").
const monthAbbrs = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Clock time for intraday candles ("14:00"), date for daily ones ("26 Sep").
String timeLabel(DateTime t, Duration period) {
  if (period >= const Duration(days: 1)) {
    return '${t.day} ${monthAbbrs[t.month - 1]}';
  }
  String pad(int v) => v.toString().padLeft(2, '0');
  return '${pad(t.hour)}:${pad(t.minute)}';
}

/// A held candle's time, fuller than an axis mark: day and clock time for
/// intraday candles ("6 Dec 14:00"), day, month and year for daily ones
/// ("6 Dec 2026").
String readoutTime(DateTime t, Duration period) {
  final day = '${t.day} ${monthAbbrs[t.month - 1]}';
  if (period >= const Duration(days: 1)) return '$day ${t.year}';
  return '$day ${timeLabel(t, period)}';
}

/// [t] rounded down to the start of its [period] in local time: 14:45 →
/// 14:00 for 1h candles, midnight for daily ones.
DateTime alignToPeriod(DateTime t, Duration period) {
  final day = DateTime(t.year, t.month, t.day);
  if (period >= const Duration(days: 1)) return day;
  final minutes = t.hour * 60 + t.minute;
  return day.add(Duration(minutes: minutes - minutes % period.inMinutes));
}
