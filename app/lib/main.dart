import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'active_call_host.dart';
import 'profile_setup_page.dart';
import 'glass/glass_sheet.dart';
import 'glass/glass_settings.dart';
import 'upload_center.dart';
import 'glass_nav.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'media_visibility.dart';
import 'ph.dart';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show LicenseRegistry, LicenseEntryWithLineBreaks;
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'feed_snapshot.dart';
import 'inbox_snapshot.dart';
import 'notifications_snapshot.dart';
import 'profile_snapshot.dart';
import 'stories_snapshot.dart';
import 'auth_page.dart';
import 'calls_page.dart';
import 'chat_pages.dart';
import 'creator_drafts_page.dart';
import 'feed_page.dart';
import 'rooms_page.dart';
import 'stories_page.dart' show addStory;
import 'onboarding_page.dart';
import 'profile_pages.dart';
import 'reels_page.dart';
import 'ui.dart';
import 'wallet_page.dart';

/// Phone photos decode to several MB each; the default 100 MB / 1000-image
/// cache evicts photos just outside the scroll window on long feeds, which
/// reads as repeat loading when someone scrolls back. Doubling the byte
/// budget keeps the visible window plus its neighbours resident.
void applyImageCacheBudget() {
  PaintingBinding.instance.imageCache.maximumSize = 2000;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 192 << 20;
}

void main() {
  // Must be first: applyImageCacheBudget() reads PaintingBinding.instance, which
  // throws before the binding exists and leaves the app on a blank white screen.
  WidgetsFlutterBinding.ensureInitialized();
  registerPhosphorLicense();
  applyImageCacheBudget();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL-NotoSansDevanagari.txt');
    yield LicenseEntryWithLineBreaks(['Noto Sans Devanagari'], text);
  });
  runApp(const SanjaalApp());
}

ThemeData buildTheme(Brightness b, {String? fontFamily, List<String>? fontFamilyFallback = const ['NotoDev']}) {
  final light = b == Brightness.light;
  // PR1 identity; white light-mode surfaces follow owner-provided references.
  final scheme = ColorScheme(
    brightness: b,
    // v4 identity: one accent only, true-black dark surfaces, measured glass floors.
    primary: light ? const Color(0xFFB3122B) : const Color(0xFFFF5468),
    onPrimary: light ? Colors.white : const Color(0xFF3A0008),
    primaryContainer: light ? const Color(0xFFF3E4DF) : const Color(0xFF3A2220),
    onPrimaryContainer: light ? const Color(0xFF5B0A17) : const Color(0xFFFFD9DC),
    secondary: light ? const Color(0xFF24405F) : const Color(0xFF9DB8DC),
    onSecondary: light ? Colors.white : const Color(0xFF0B2038),
    error: light ? const Color(0xFFB3261E) : const Color(0xFFFFB4AB),
    onError: light ? Colors.white : const Color(0xFF601410),
    surface: light ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
    onSurface: light ? const Color(0xFF0B0B0C) : const Color(0xFFF5F5F4),
    surfaceContainerLowest: light ? Colors.white : const Color(0xFF000000),
    surfaceContainerLow: light ? const Color(0xFFF5F5F5) : const Color(0xFF141416),
    surfaceContainer: light ? const Color(0xFFF0F1F3) : const Color(0xFF1C1C1E),
    surfaceContainerHigh: light ? const Color(0xFFE9EBEE) : const Color(0xFF232326),
    surfaceContainerHighest: light ? const Color(0xFFE2E4E8) : const Color(0xFF2C2C30),
    onSurfaceVariant: light ? const Color(0xFF5F636A) : const Color(0xFF9A9AA0),
    outline: light ? const Color(0xFF7A7469) : const Color(0xFF8B857A),
    outlineVariant: light ? const Color(0xFFDCDDE0) : const Color(0xFF2A2A2D),
  );
  const cardR = BorderRadius.all(Radius.circular(12));
  const buttonR = BorderRadius.all(Radius.circular(14));
  const inputR = BorderRadius.all(Radius.circular(14));
  const shape = RoundedRectangleBorder(borderRadius: buttonR);
  final labelStyle = TextStyle(fontFamily: fontFamily, fontFamilyFallback: fontFamilyFallback, fontWeight: FontWeight.w600, fontSize: 14, letterSpacing: -0.15);
  final base = ThemeData(brightness: b, fontFamily: fontFamily, useMaterial3: true).textTheme.apply(fontFamilyFallback: fontFamilyFallback);
  // Material's default tracking (+0.25 to +0.5 on body text) reads loose and
  // Android-like; iOS system type is tightened instead.
  final t0 = base.copyWith(
    headlineMedium: base.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.6),
    headlineSmall: base.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
    titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.3),
    titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.2),
    bodyLarge: base.bodyLarge?.copyWith(fontSize: 15.5, height: 1.38, letterSpacing: -0.2),
    bodyMedium: base.bodyMedium?.copyWith(fontSize: 14, height: 1.34, letterSpacing: -0.15),
    bodySmall: base.bodySmall?.copyWith(letterSpacing: -0.05),
    labelLarge: base.labelLarge?.copyWith(letterSpacing: -0.15),
    labelSmall: base.labelSmall?.copyWith(letterSpacing: 0.1, fontWeight: FontWeight.w600),
  );
  // v4: tabular numerals everywhere so balances, counts and timestamps do not jitter.
  TextStyle? tab(TextStyle? s) => s?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  final text = t0.copyWith(
    displayLarge: tab(t0.displayLarge), displayMedium: tab(t0.displayMedium), displaySmall: tab(t0.displaySmall),
    headlineLarge: tab(t0.headlineLarge), headlineMedium: tab(t0.headlineMedium), headlineSmall: tab(t0.headlineSmall),
    titleLarge: tab(t0.titleLarge), titleMedium: tab(t0.titleMedium), titleSmall: tab(t0.titleSmall),
    bodyLarge: tab(t0.bodyLarge), bodyMedium: tab(t0.bodyMedium), bodySmall: tab(t0.bodySmall),
    labelLarge: tab(t0.labelLarge), labelMedium: tab(t0.labelMedium), labelSmall: tab(t0.labelSmall),
  );
  return ThemeData(
    fontFamily: fontFamily,
    colorScheme: scheme,
    textTheme: text,
    useMaterial3: true,
    scaffoldBackgroundColor: scheme.surface,
    // No Android water ripple; pressed state is a quiet tint, as on iOS.
    splashFactory: NoSplash.splashFactory,
    highlightColor: scheme.onSurface.withValues(alpha: .06),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      TargetPlatform.fuchsia: CupertinoPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontFamily: fontFamily, fontFamilyFallback: fontFamilyFallback, color: scheme.onSurface, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: scheme.primary,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: scheme.outlineVariant,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: cardR),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 60,
      elevation: 0,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 11, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500, color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 1,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? scheme.primaryContainer : Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? scheme.onPrimaryContainer : scheme.onSurfaceVariant),
        side: WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
        iconColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: shape, minimumSize: const Size(64, 48), textStyle: labelStyle)),
    // Secondary buttons are quiet tonal fills (no outline, neutral text), as in the Instagram references.
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: shape, minimumSize: const Size(64, 44), side: BorderSide.none, backgroundColor: scheme.surfaceContainer, foregroundColor: scheme.onSurface, textStyle: labelStyle)),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: shape, foregroundColor: scheme.onSurfaceVariant, textStyle: labelStyle)),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: scheme.onSurface)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: inputR, borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: inputR, borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: inputR, borderSide: BorderSide(color: scheme.primary, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    // v4: filled pill chips, no outline.
    chipTheme: ChipThemeData(shape: const StadiumBorder(), side: BorderSide.none, backgroundColor: scheme.surfaceContainer),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: shape, backgroundColor: scheme.onSurface, contentTextStyle: base.bodyMedium?.copyWith(color: scheme.surface)),
    bottomSheetTheme: BottomSheetThemeData(
      showDragHandle: true,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: scheme.surface, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: .7), space: 1, thickness: .5),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
  );
}

/// One scroll feel everywhere: iOS-style bounce, no Android stretch/glow.
class _BounceScrollBehavior extends MaterialScrollBehavior {
  const _BounceScrollBehavior();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

class SanjaalApp extends StatefulWidget {
  const SanjaalApp({super.key, this.fontFamily});
  // Optional host-review font. Normal launches retain platform typography.
  final String? fontFamily;
  @override
  State<SanjaalApp> createState() => _SanjaalAppState();
}

class _SanjaalAppState extends State<SanjaalApp> {
  final session = Session();
  final _navigatorKey = GlobalKey<NavigatorState>();
  bool _createAccount = false;
  bool _finishingOnboarding = false;
  bool _preferencesLoading = true;
  bool _preferencesFailed = false;
  bool _preferencesReading = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    session.restore();
  }

  Future<void> _loadPreferences() async {
    if (_preferencesReading) return;
    _preferencesReading = true;
    final reload = _preferencesFailed;
    if (!_preferencesLoading) {
      setState(() { _preferencesLoading = true; _preferencesFailed = false; });
    }
    try {
      // Wait for both reads before presenting any account. Neither failure
      // clears storage or authorizes silently replacing a saved preference.
      if (reload) await (await SharedPreferences.getInstance()).reload();
      await Future.wait([prefs.load(), glassSettings.load(), FeedSnapshot.prime(), InboxSnapshot.prime(), StoriesSnapshot.prime(), NotificationsSnapshot.prime(), ProfileSnapshot.prime()]);
      if (mounted) setState(() { _preferencesLoading = false; _preferencesFailed = false; });
    } catch (_) {
      if (mounted) setState(() { _preferencesLoading = false; _preferencesFailed = true; });
    } finally {
      _preferencesReading = false;
    }
  }

  Future<void> _finishOnboarding(bool create) async {
    if (_finishingOnboarding) return;
    _finishingOnboarding = true;
    try {
      // Pick the destination before notifying, but keep welcome visible until
      // persistence succeeds. A rejection must not silently advance the root.
      _createAccount = create;
      await prefs.finishOnboarding();
    } catch (_) {
      if (mounted) {
        final context = _navigatorKey.currentContext;
        if (context != null && context.mounted) showInfo(context, t_('Could not save your welcome choice. Try again.'));
      }
    } finally {
      _finishingOnboarding = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => MaterialApp(
        title: 'Sanjaal',
        navigatorObservers: [mediaRoutes],
        navigatorKey: _navigatorKey,
        builder: (context, child) => ActiveCallHost(session: session,
            navigatorKey: _navigatorKey, child: child ?? const SizedBox.shrink()),
        debugShowCheckedModeBanner: false,
        scrollBehavior: const _BounceScrollBehavior(),
        theme: buildTheme(Brightness.light, fontFamily: widget.fontFamily),
        darkTheme: buildTheme(Brightness.dark, fontFamily: widget.fontFamily),
        themeMode: prefs.mode,
        home: KeyedSubtree(
          // Locale changes must not discard a signed-out member's form.
          // Signed-in routes retain their existing full locale rebuild.
          key: ValueKey(session.user == null ? 'signed-out' : prefs.lang),
          child: ListenableBuilder(
            listenable: session,
            builder: (context, _) {
              if (_preferencesFailed) {
                return Scaffold(body: SafeArea(child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal:24, vertical:56),
                  child: EmptyState(icon:Ph.error_outline,
                    title:t_('Device preferences could not be loaded.'),
                    hint:t_('Your saved settings were not reset. Try again. If this continues, close and reopen Sanjaal.'),
                    action:OutlinedButton(onPressed:_preferencesLoading ? null : _loadPreferences, child:Text(t_('Try again')))),
                )));
              }
              if (_preferencesLoading || session.loading || !prefs.ready || session.recoveringAccount || (session.authenticating && session.user!=null)) {
                return StartupWaking(waitingOnServer: session.loading);
              }
              if (session.restoreError != null) {
                return RestoreSessionPage(session: session);
              }
              if (session.user == null) {
                return prefs.seenOnboarding
                    ? AuthPage(session: session, initialRegister: _createAccount)
                    : OnboardingPage(onContinue: (create) {
                        _finishOnboarding(create);
                      });
              }
              if (session.profileSetupPending) {
                return ProfileSetupPage(
                  key: ValueKey('profile-setup-${session.accountViewGeneration}'),
                  session: session,
                );
              }
              return HomeShell(key: ValueKey(session.accountViewGeneration), session: session);
            },
          ),
        ),
      ),
    );
  }
}

/// A recoverable cold start must not look like a deliberate sign-out.
/// Startup screen. The logo shows at once; if the server is still answering
/// after a few seconds (a sleeping free host needs up to a minute), say so
/// instead of leaving a silent logo. After the request times out the member
/// reaches RestoreSessionPage, which has Try again.
class StartupWaking extends StatefulWidget {
  const StartupWaking({super.key, required this.waitingOnServer});
  final bool waitingOnServer;
  @override
  State<StartupWaking> createState() => _StartupWakingState();
}

class _StartupWakingState extends State<StartupWaking> {
  Timer? _timer;
  bool _slow = false;
  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _slow = true);
    });
  }
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final show = _slow && widget.waitingOnServer;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(child: Center(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Logo(size: 96),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            child: show
              ? Column(key: const ValueKey('startup-waking'), children: [
                  const SizedBox(height: 32),
                  SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: scheme.primary)),
                  const SizedBox(height: 18),
                  Text(t_('Waking Sanjaal up'), textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(t_('Our server rests when it is quiet. This can take up to a minute.'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ])
              : const SizedBox.shrink(),
          ),
        ]),
      ))),
    );
  }
}

class RestoreSessionPage extends StatelessWidget {
  const RestoreSessionPage({super.key, required this.session});
  final Session session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Wordmark(size: 20)),
    body: SafeArea(child: SingleChildScrollView(child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      child: EmptyState(
        icon: Ph.cloud_off,
        title: t_('Could not restore your sign-in. Try again.'),
        hint: t_('Your account has not been opened. Check your connection and try again.'),
        action: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:16,vertical:12)),
          onPressed: session.loading || session.recoveringAccount ? null : session.accountViewNeedsRefresh ? session.recoverAccountView : session.restore,
          icon: const PhIcon('arrow-clockwise'),
          label: Text(t_('Try again')),
        ),
      ),
    ))),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.session});
  final Session session;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int tab = 0;
  int unread = 0;
  bool _navCompact = false;
  Timer? _navIdle;
  void _touchNav() {
    _navIdle?.cancel();
    if (_navCompact) setState(() => _navCompact = false);
    _navIdle = Timer(const Duration(seconds: 3), () { if (mounted && tab == 1) setState(() => _navCompact = true); });
  }
  int _contentRevision = 0;
  int _reelRevision = 0;
  int _storyRevision = 0;
  bool _foreground = true;
  final _visited = <int>{0};
  Timer? _poll;
  Timer? _ring;
  bool _ringing = false;
  String? _lastCall;
  final feedKey = GlobalKey<FeedListState>();
  final feedPageKey = GlobalKey<FeedPageState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground = WidgetsBinding.instance.lifecycleState == null || WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    widget.session.prefetchHome();
    _initialUnread();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _refreshUnread());
    _ring = Timer.periodic(const Duration(seconds: 5), (_) => _checkIncoming());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground || !mounted) return;
    setState(() => _foreground = foreground);
    if (foreground) {
      _refreshUnread();
      _checkIncoming();
    }
  }

  void _showTab(int index) {
    // Retapping Home scrolls the visible feed to the top; posts and the
    // For you/Following subtab stay, and nothing is refetched.
    if (index == 0 && tab == 0) feedPageKey.currentState?.scrollActiveToTop();
    setState(() { tab = index; _visited.add(index); });
    _touchNav();
    // Only a tab tap is throttled. Foreground return, the 30s poll and Retry still refresh at once.
    if (DateTime.now().difference(_unreadAt) > const Duration(seconds: 20)) _refreshUnread();
  }

  Future<void> _checkIncoming() async {
    if (_ringing || !mounted || !_foreground || ActiveCallHost.busy(context)) return;
    _ringing = true;
    try {
      final j = await widget.session.call('GET', '/calls/incoming') as Map<String, dynamic>;
      final list = (j['data'] as List).cast<Map<String, dynamic>>();
      if (list.isEmpty || !mounted || !_foreground || ActiveCallHost.busy(context)) return;
      if (list.first['public_id'] == _lastCall) return;
      _lastCall = list.first['public_id'] as String;
      HapticFeedback.heavyImpact();
      await Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => IncomingCallPage(session: widget.session, call: list.first)));
    } catch (_) {
    } finally {
      _ringing = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _navIdle?.cancel();
    _poll?.cancel();
    _ring?.cancel();
    super.dispose();
  }

  Future<void> _initialUnread() async {
    if (!widget.session.homePending) return _refreshUnread();
    final n = (await widget.session.takeHome('unread_messages') as num?)?.toInt();
    if (n == null) return _refreshUnread();
    _unreadAt = DateTime.now();
    if (mounted && n != unread) setState(() => unread = n);
  }

  bool _unreadInFlight = false;
  DateTime _unreadAt = DateTime.fromMillisecondsSinceEpoch(0);
  Future<void> _refreshUnread() async {
    if (!_foreground || _unreadInFlight) return;
    _unreadInFlight = true;
    _unreadAt = DateTime.now();
    try {
      final j = await widget.session.call('GET', '/notifications/summary') as Map<String, dynamic>;
      final n = (j['unread_messages'] as num?)?.toInt() ?? 0;
      if (mounted && n != unread) setState(() => unread = n);
    } catch (_) {
    } finally {
      _unreadInFlight = false;
    }
  }

  Future<void> _compose() async {
    final what = await showReviewedGlassSheet<String>(context: context, showDragHandle: true, isScrollControlled: true, opacity: .78, builder: (_) => const CreateSheet());
    if (what == null || !mounted) return;
    await _create(what);
  }

  Future<void> _create(String what) async {
    if (what == 'room') {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => RoomsPage(session: widget.session)));
      return;
    }
    if (what == 'drafts') {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => CreatorDraftsPage(session: widget.session)));
      return;
    }
    if (what == 'story') {
      if (await addStory(context, widget.session) && mounted) {
        setState(() { _storyRevision++; tab = 0; _visited.add(0); });
        showInfo(context, 'Your story is up. It shows in the row at the top of Home.');
      }
      return;
    }
    final p = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => ComposePage(session: widget.session, startWithVideo: what == 'reel', backgroundUpload: true)));
    if (p != null && mounted) {
      showInfo(context, p['kind'] == 'reel' ? 'Your reel is live in the Reels tab.' : 'Your post is up.');
      if (p['kind'] != 'reel') {
        feedKey.currentState?.insertFirst(p);
      }
      setState(() {
        _contentRevision++;
        if (p['kind'] == 'reel') _reelRevision++;
        tab = p['kind'] == 'reel' ? 1 : 0;
        _visited.add(tab);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final pages = [
      FeedPage(key: feedPageKey, session: s, onCompose: _compose, forYouKey: feedKey, storyRevision: _storyRevision),
      ReelsPage(session: s, active: tab == 1 && _foreground, contentRevision: _reelRevision, onCreate: () => _create('reel'), bottomInset: GlassNavBar.contentInset(context)),
      ChatsPage(session: s, active: tab == 2 && _foreground),
      WalletPage(session: s),
      MePage(session: s, onCompose: _compose, contentRevision: _contentRevision),
    ];
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([s, UploadCenter.of(s)]),
        builder: (context, child) {
          final uploads = UploadCenter.of(s);
          final headerVisible = s.offline || uploads.busy || uploads.restoring || uploads.error != null || uploads.result != null;
          // A visible status strip owns the top inset for the whole stack.
          // Without a strip, destinations retain their existing inset policy,
          // including full-bleed Reels. Keep one subtree across transitions.
          return SafeArea(top: headerVisible, bottom: false, left: false, right: false, child: child!);
        },
        child: Column(children: [
        UploadStrip(center: UploadCenter.of(s), destination: tab),
        ListenableBuilder(
          listenable: s,
          builder: (context, _) => s.offline ? _OfflineBanner(onRetry: _refreshUnread) : const SizedBox.shrink(),
        ),
        Expanded(child: NotificationListener<UserScrollNotification>(
          onNotification: (event) {
            if (event.direction != ScrollDirection.idle && !_navCompact) {
              _navIdle?.cancel(); setState(() => _navCompact = true);
            }
            return false;
          }, child: IndexedStack(index: tab, children: [
          for (var i = 0; i < pages.length; i++)
            _visited.contains(i) ? TickerMode(enabled: i == tab && _foreground, child: pages[i]) : const SizedBox.shrink(),
        ]))),
      ])),
      extendBody: true,
      bottomNavigationBar: GlassNavBar(
        immersive: tab == 1,
        index: tab,
        compact: _navCompact,
        onTouch: _touchNav,
        onSelected: _showTab,
        items: [
          NavItem(t_('Home'), 'house', 'house-fill'),
          NavItem(t_('Reels'), 'play-circle', 'play-circle-fill'),
          NavItem(t_('Chats'), 'chat-circle', 'chat-circle-fill', badge: unread),
          NavItem(t_('Wallet'), 'wallet', 'wallet-fill'),
          NavItem(t_('Me'), 'user-circle', 'user-circle-fill'),
        ],
      ),
    );
  }
}

/// Shown above the tabs after a request failed for lack of a connection. Retry makes one
/// request; the banner clears when any request gets a response.
class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          child: Row(children: [
            const PhIcon('wifi-slash', size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(t_('No connection. Some things may be out of date.'), style: Theme.of(context).textTheme.bodyMedium)),
            TextButton(onPressed: onRetry, child: Text(t_('Retry'))),
          ]),
        ),
      ),
    );
  }
}
