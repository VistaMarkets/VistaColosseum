/// Paths to vector assets exported from Figma (file yIxjFkwJAwBa07RgSmVv1D).
///
/// Nav icons are single-colour glyphs, tinted by selection state.
abstract final class VistaAssets {
  static const String _dir = 'assets/figma';

  // Welcome (as-built Figma 250:3227) and the sign-in buttons' Apple and
  // Google marks.
  static const String welcomeArt = '$_dir/welcome_art.svg';

  /// The Welcome sunrise: the eight frames of Figma's `Welcome / Sunrise ·
  /// ASCII loop` (component set 140:2385), exported at 3x as PNGs because
  /// the scene's Geist Mono isn't bundled. Transparent, so they cross-fade
  /// cleanly. The first is the still for reduced motion.
  static const List<String> welcomeAscii = [
    '$_dir/welcome_ascii_1.png',
    '$_dir/welcome_ascii_2.png',
    '$_dir/welcome_ascii_3.png',
    '$_dir/welcome_ascii_4.png',
    '$_dir/welcome_ascii_5.png',
    '$_dir/welcome_ascii_6.png',
    '$_dir/welcome_ascii_7.png',
    '$_dir/welcome_ascii_8.png',
  ];

  /// The Vista mark: two slanted Paper bars (as-built Figma 250:3241).
  static const String logoMark = '$_dir/logo_mark.svg';
  static const String socialApple = '$_dir/social_apple.svg';
  static const String socialGoogle = '$_dir/social_google.svg';

  /// The mountains artwork behind both listing previews (357:3998 and
  /// 439:4475 in the approved row 04).
  static const String marketListingMountains =
      '$_dir/market_listing_mountains.png';

  /// The Paper and Ash lock tiles from the locked-account frame (459:4778).
  static const String accountLockedTiles = '$_dir/account_locked_tiles.png';

  // Email sign-in (Figma 1755:1098, 1755:1145): the logo scene over both
  // steps. A PNG, as the frame has it; transparent so it sits on any dark.
  static const String emailLogoScene = '$_dir/email_logo_scene.png';

  /// The email step's ASCII scene, sun, palms and dune: the eight frames of
  /// Figma's `Email / Sun + palms + dune · ASCII loop` (component set
  /// 257:3555), exported like [welcomeAscii].
  static const List<String> emailAscii = [
    '$_dir/email_ascii_1.png',
    '$_dir/email_ascii_2.png',
    '$_dir/email_ascii_3.png',
    '$_dir/email_ascii_4.png',
    '$_dir/email_ascii_5.png',
    '$_dir/email_ascii_6.png',
    '$_dir/email_ascii_7.png',
    '$_dir/email_ascii_8.png',
  ];

  /// Portfolio's still ASCII scenes (as-built done row 07), exported at 3x
  /// like [welcomeAscii], each clipped to its card's corners as Figma
  /// draws it. "Your market": the mountains at sunrise (195:2498, 232 × 96
  /// at the card's right), the sunrise behind a listed market (310:3798,
  /// the card's full 370 × 96) and the pre-dawn horizon on the locked card
  /// (648:5383, 370 × 96). "Invite friends": the scene at the card's right
  /// (308:3866, 300 × 96; the empty card's 636:5479, 300 × 86).
  static const String portfolioMarketAscii = '$_dir/portfolio_market_ascii.png';
  static const String portfolioMarketLiveAscii =
      '$_dir/portfolio_market_live_ascii.png';
  static const String portfolioMarketLockedAscii =
      '$_dir/portfolio_market_locked_ascii.png';
  static const String portfolioInviteAscii = '$_dir/portfolio_invite_ascii.png';
  static const String portfolioInviteEmptyAscii =
      '$_dir/portfolio_invite_empty_ascii.png';

  /// The referral earnings card's still ASCII artwork (Figma 408:4226).
  static const String referralEarningsAscii =
      '$_dir/referral_earnings_ascii.png';

  // Icons.
  static const String referral = '$_dir/referral_button.svg';
  static const String notifications = '$_dir/notif_bell.svg';
  static const String back = '$_dir/back_chevron.svg';
  static const String backSmall = '$_dir/back_chevron_small.svg';
  static const String search = '$_dir/search.svg';
  static const String search16 = '$_dir/search_16.svg';
  static const String bell = '$_dir/bell.svg';
  static const String settings = '$_dir/settings.svg';
  static const String topBarAvatar = '$_dir/topbar_avatar.svg';
  static const String lock = '$_dir/lock.svg';
  static const String lockSmall = '$_dir/lock_small.svg';
  static const String lockNotice = '$_dir/lock_notice.svg';
  static const String longArrow = '$_dir/long_arrow.svg';
  static const String navHome = '$_dir/nav_home.svg';
  static const String navExplore = '$_dir/nav_compass.svg';
  // People and profile share artwork from the approved R8 frames.
  static const String peopleCallerWeekAscii =
      '$_dir/people_caller_week_ascii.png';
  static const List<String> peopleRankAscii = [
    '$_dir/people_rank_one_ascii.png',
    '$_dir/people_rank_two_ascii.png',
    '$_dir/people_rank_three_ascii.png',
  ];
  static const String profileShareAscii = '$_dir/profile_share_ascii.png';
  static const String profileStoryAscii = '$_dir/profile_story_ascii.png';
  static const String profilePrivateAscii = '$_dir/profile_private_ascii.png';
  static const String profileKaitoBanner = '$_dir/profile_hero_kaito.png';

  static const String navPeople = '$_dir/nav_people.svg';
  static const String navPortfolio = '$_dir/nav_portfolio.svg';

  /// Edit profile's contact sheet glyphs (Figma 248:4065, 248:4071, 248:4081).
  static const String editProfileImage = '$_dir/edit_profile_image.svg';
  static const String editProfileCamera = '$_dir/edit_profile_camera.svg';
  static const String editProfileLock = '$_dir/edit_profile_lock.svg';

  /// The transfer ledger's deposit and withdrawal arrows (Figma row 07).
  static const String transferUp = '$_dir/transfer_up.svg';
  static const String transferDown = '$_dir/transfer_down.svg';

  // Social rail buttons (circle + glyph).
  static const String like = '$_dir/like_button.svg';

  /// The rail's Like before it is pressed: the heart as an outline.
  static const String likeOutline = '$_dir/like_outline_button.svg';
  static const String traders = '$_dir/traders_button.svg';

  /// The rail's "people in" count: who has joined a call.
  static const String peopleIn = '$_dir/people_in_button.svg';
  static const String share = '$_dir/share_button.svg';

  // Avatars and coins (placeholders from the mock).
  static const String personAvatar = '$_dir/person_avatar.svg';
  static const String profileAvatar = '$_dir/profile_avatar.svg';
  static const String callerAvatar = '$_dir/caller_avatar.svg';
  static const String coinEth = '$_dir/coin_eth.svg';
  static const String fillAvatar1 = '$_dir/fill_avatar_1.svg';
  static const String fillAvatar2 = '$_dir/fill_avatar_2.svg';
  static const String fillAvatar3 = '$_dir/fill_avatar_3.svg';

  // Portfolio.
  static const String portfolioAvatar = '$_dir/portfolio_avatar.svg';
  static const String pagerDots = '$_dir/pager_dots.svg';
  static const String pagerDotsMarket = '$_dir/pager_dots_market.svg';
  // Your market (Figma 168:110): market-cap chart on a 370×150 box, holder
  // avatars and record timeline rails.
  static const String marketDotLattice = '$_dir/market_dot_lattice.svg';
  static const String marketBaseline = '$_dir/market_baseline.svg';
  static const String marketClipAbove = '$_dir/market_clip_above.svg';
  static const String marketClipBelow = '$_dir/market_clip_below.svg';
  static const String marketLiveHalo = '$_dir/market_live_halo.svg';

  /// The change line's arrow (Figma 232:177), pointing up; turned for down.
  static const String changeArrowUp = '$_dir/change_arrow_up.svg';
  static const String holdersAvatars = '$_dir/holders_avatars.svg';
  static const String timelineRight = '$_dir/timeline_rail_right.svg';
  static const String timelineWrong = '$_dir/timeline_rail_wrong.svg';
  static const String timelineOpen = '$_dir/timeline_rail_open.svg';
  // Profile (Figma 303:102).
  static const String profileDotLattice = '$_dir/profile_dot_lattice.svg';
  static const String profileBaseline = '$_dir/profile_baseline.svg';
  static const String profileClipAbove = '$_dir/profile_clip_above.svg';
  static const String profileClipBelow = '$_dir/profile_clip_below.svg';
  static const String coinSolSmall = '$_dir/coin_sol_20.svg';
  static const String coinEthSmall = '$_dir/coin_eth_20.svg';
  static const String coinBtcBackground = '$_dir/coin_btc_bg.svg';
  static const String coinCashBackground = '$_dir/coin_cash_bg.svg';
  static const String railCallOpen = '$_dir/rail_call_open.svg';
  static const String railCallRight = '$_dir/rail_call_right.svg';
  // Trader market (Figma 236:102 chart open; 237/241 swiped up). The chart
  // is exported at two heights with different price scales: tall (506) when
  // the chart is open, short (196) when the panels are up.
  static const String traderAvatar = '$_dir/trader_avatar.svg';
  static const String star = '$_dir/star.svg';

  /// [star] filled in the favourite colour, for the watched state.
  static const String starFilled = '$_dir/star_filled.svg';

  /// Share call sheet (Figma 462:474): the Vista mark on the share card,
  /// the caller avatar, and the share targets.
  static const String shareLogo = '$_dir/share_logo.svg';
  static const String shareAvatar = '$_dir/share_avatar.svg';
  static const String shareMessages = '$_dir/share_messages.svg';
  static const String shareTelegram = '$_dir/share_telegram.svg';
  static const String shareX = '$_dir/share_x.svg';
  static const String shareCopyLink = '$_dir/share_copy_link.svg';
  static const String chevronBox = '$_dir/chevron_box.svg';
  static const String chartTypeToggle = '$_dir/chart_type_toggle.svg';
  static const String tmBaseline = '$_dir/tm_baseline.svg';
  static const String tmLastPrice = '$_dir/tm_last_price.svg';
  static const String liveDotSmall = '$_dir/live_dot_small.svg';
  static const String railRecordOpen = '$_dir/rail_record_open.svg';
  static const String railRecordRight = '$_dir/rail_record_right.svg';
  static const String railRecordWrong = '$_dir/rail_record_wrong.svg';
  // Markets (Figma 185:110 Assets, 222:110 Traders). Coins come at 20pt for
  // the favourites rail and 22pt for list rows.
  static const String coinBtcRail = '$_dir/coin_btc_rail.svg';
  static const String coinEthRail = '$_dir/coin_eth_rail.svg';
  static const String coinSolRail = '$_dir/coin_sol_rail.svg';
  static const String coinBtcRow = '$_dir/coin_btc_row.svg';
  static const String coinEthRow = '$_dir/coin_eth_row.svg';
  static const String coinSolRow = '$_dir/coin_sol_row.svg';
  static const String coinArbRow = '$_dir/coin_arb_row.svg';
  static const String coinAvaxRow = '$_dir/coin_avax_row.svg';
  static const String traderAvatarRail = '$_dir/trader_avatar_rail.svg';
  static const String traderAvatarRow = '$_dir/trader_avatar_row.svg';
  static const String spark24UpA = '$_dir/spark24_up_a.svg';
  static const String spark24UpB = '$_dir/spark24_up_b.svg';
  static const String spark24Down = '$_dir/spark24_down.svg';
  // Asset trade (Figma 206:110 chart open; 214:110 / 214:428 / 214:746).
  static const String assetAvatar = '$_dir/asset_avatar_32.svg';
  static const String tradeLastPrice = '$_dir/trade_last_price.svg';
  static const String chartTypeCandles = '$_dir/chart_type_candles.svg';

  /// Figma 186:2462 "Intervals": the chart-type control's two glyphs and
  /// the timeframes' ⌄, exported from the frame.
  static const String chartCandlesGlyph = '$_dir/chart_candles_glyph.svg';
  static const String chartLineGlyph = '$_dir/chart_line_glyph.svg';
  static const String chevronDown24 = '$_dir/chevron_down_24.svg';
  static const String rangeDot = '$_dir/range_dot.svg';
  static const String callerAvatarShort = '$_dir/caller_avatar_short_32.svg';
  // Position sheet (Figma 104:110).
  static const String positionAvatarEth = '$_dir/position_avatar_eth.svg';
  static const String positionTpLine = '$_dir/position_tp_line.svg';
  static const String positionSlLine = '$_dir/position_sl_line.svg';
  // Make a market (Figma 175:218 button, 338:102 create, 329:102 consent,
  // 348:624 live).
  static const String makeMarketButtonDots =
      '$_dir/make_market_button_dots.svg';
  static const String mmCardLattice = '$_dir/mm_card_lattice.svg';
  static const String mmPreviewChart = '$_dir/mm_preview_chart.svg';
  static const String mmImageGlow = '$_dir/mm_image_glow.svg';
  static const String mmImageInner = '$_dir/mm_image_inner.svg';
  static const String termsDashedLine = '$_dir/terms_dashed_line.svg';
  static const String mmLiveLattice = '$_dir/mm_live_lattice.svg';
  static const String mmLiveAvatar = '$_dir/mm_live_avatar.svg';
  static const String feesDot = '$_dir/fees_dot.svg';
  static const String coinPlaceholder = '$_dir/coin_placeholder.svg';

  /// Solana on Portfolio's position rows (Figma done 103:2079 "SOL logo"):
  /// a plain #8D42E9 disc, 30 across, no mark.
  static const String coinSolPortfolio = '$_dir/coin_sol_portfolio.svg';
  static const String sparkEth = '$_dir/spark_eth.svg';
  static const String sparkSol = '$_dir/spark_sol.svg';
  static const String spark0xreal = '$_dir/spark_0xreal.svg';

  // Signal replay chart layers (drawn on a 360×403 canvas in Figma).
  static const String chartDotLattice = '$_dir/dot_lattice.svg';
  static const String chartBaseline = '$_dir/baseline_entry.svg';
  static const String chartAboveEntry = '$_dir/clip_above_entry.svg';
  static const String chartBelowEntry = '$_dir/clip_below_entry.svg';
  static const String markerEntry = '$_dir/marker_entry.svg';
  static const String markerFunding = '$_dir/marker_funding.svg';
  static const String markerWhale = '$_dir/marker_whale.svg';
  static const String markerBreakout = '$_dir/marker_breakout.svg';
  static const String markerLiveHalo = '$_dir/marker_live_halo.svg';
  static const String markerLive = '$_dir/marker_live.svg';
}
