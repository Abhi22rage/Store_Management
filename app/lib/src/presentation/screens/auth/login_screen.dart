import 'dart:async';
import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/core/services/store_profile_service.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class LoginScreen extends StatefulWidget {
  final AuthService authService;

  /// Plays the startup splash-to-login morph only once per cold app start.
  static bool hasPlayedStartupIntro = false;

  static const String hasLoggedInKey = 'has_logged_in_before';
  static const String splashGifAsset = 'assets/images/splash.gif';

  /// Stops right on frame 29 (3000ms - 30ms = 2970ms) so the looping GIF
  /// never restarts at blank frame 0 before morphing into Login.
  static const Duration splashGifDuration = Duration(milliseconds: 2970);

  const LoginScreen({super.key, required this.authService});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _credentialController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _isReturningUser = false;

  // Phase 1: Optional GIF splash (or fallback logo reveal if splash.gif isn't bundled yet)
  bool _showSplashStage = false;
  bool _hasSplashGif = false;
  bool _gifTimerStarted = false;
  bool _splashDisposed = false;
  Timer? _splashTimer;

  // Phase 2: 8-step choreographed morph from splash into login screen
  late final AnimationController _morphController;
  late final AnimationController _revealLogoController;

  static const Color _headerNavyDark = Color(0xFF0B1E38);
  static const Color _headerNavyMid = Color(0xFF153156);
  static const Color _headerSlate = Color(0xFF1E293B);
  static const Color _inputBorder = Color(0xFFCBD5E1);
  static const Color _amberSoft = Color(0xFFFCD34D);
  // Matches splash.gif outer background (#D9E3E9 -> #D4E1E9) for seamless crossfade
  static const Color _splashBg = Color(0xFFD8E3E9);

  @override
  void initState() {
    super.initState();
    _morphController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1950),
    );
    _revealLogoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    _loadReturningUserFlag();

    if (LoginScreen.hasPlayedStartupIntro) {
      _morphController.value = 1.0;
      _showSplashStage = false;
    } else {
      LoginScreen.hasPlayedStartupIntro = true;
      _showSplashStage = true;
      _startStartupSequence();
    }
  }

  Future<void> _startStartupSequence() async {
    bool gifAvailable = false;
    try {
      await rootBundle.load(LoginScreen.splashGifAsset);
      gifAvailable = true;
    } catch (_) {
      gifAvailable = false;
    }

    if (!mounted || _splashDisposed) return;

    if (gifAvailable) {
      setState(() => _hasSplashGif = true);
      // Safety fallback in case frameBuilder doesn't fire (replaced as soon as frame 0 paints)
      _splashTimer = Timer(
        LoginScreen.splashGifDuration + const Duration(milliseconds: 1800),
        _beginMorphToLogin,
      );
    } else {
      // Smooth fallback logo reveal until splash.gif is placed in app/assets/images/
      await _revealLogoController.forward();
      if (!mounted || _splashDisposed) return;
      _splashTimer = Timer(
        const Duration(milliseconds: 350),
        _beginMorphToLogin,
      );
    }
  }

  void _beginMorphToLogin() {
    if (!mounted || _splashDisposed || !_showSplashStage) return;
    setState(() => _showSplashStage = false);
    _morphController.forward();
  }

  void _skipStartupAnimation() {
    _splashDisposed = true;
    _splashTimer?.cancel();
    _splashTimer = null;
    if (mounted) {
      setState(() => _showSplashStage = false);
      _morphController.value = 1.0;
    }
  }

  Future<void> _loadReturningUserFlag() async {
    final prefs = await SharedPreferences.getInstance();
    final hasLoggedIn = prefs.getBool(LoginScreen.hasLoggedInKey) ?? false;
    if (mounted && hasLoggedIn != _isReturningUser) {
      setState(() => _isReturningUser = hasLoggedIn);
    }
  }

  @override
  void dispose() {
    _splashDisposed = true;
    _splashTimer?.cancel();
    _morphController.dispose();
    _revealLogoController.dispose();
    _credentialController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    final credential = _credentialController.text.trim();
    final password = _passwordController.text;

    if (credential.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your email/phone and password'),
        ),
      );
      setState(() => _isLoading = false);
      return;
    }

    final errorMessage = await widget.authService.login(credential, password);
    if (!mounted) return;

    if (errorMessage == null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(LoginScreen.hasLoggedInKey, true);
      await StoreProfileService().refreshFromRemote(
        userId: widget.authService.currentUser?.id,
      );
      if (!mounted) return;
      setState(() => _isLoading = false);
      context.go('/dashboard');
    } else {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Login failed: $errorMessage')));
    }
  }

  String get _greetingTitle => _isReturningUser ? 'Welcome Back!' : 'Welcome!';

  String get _greetingHelper => _isReturningUser
      ? 'Pick up right where you left off'
      : 'Sign in to start managing your retail store';

  double _interval(double begin, double end, [Curve curve = Curves.easeOut]) {
    final t = _morphController.value;
    if (t <= begin) return 0.0;
    if (t >= end) return 1.0;
    return curve.transform((t - begin) / (end - begin));
  }

  Widget _staggeredReveal(
    double begin,
    double end,
    Widget child, {
    double slideY = 14,
    Curve curve = Curves.easeOutCubic,
  }) {
    final p = _interval(begin, end, curve);
    return Opacity(
      opacity: p,
      child: Transform.translate(
        offset: Offset(0, slideY * (1 - p)),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: (_showSplashStage || _morphController.value < 0.85)
            ? _skipStartupAnimation
            : null,
        child: AnimatedBuilder(
          animation: Listenable.merge([
            _morphController,
            _revealLogoController,
          ]),
          builder: (context, _) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final isDesktop = constraints.maxWidth >= 840;
                final isMobileMorphing =
                    !isDesktop &&
                    !_showSplashStage &&
                    _morphController.value < 1.0;

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // Layer 1: Login layout (animates via _morphController)
                    if (isDesktop)
                      _buildDesktopLayout(constraints)
                    else
                      _buildMobileLayout(
                        constraints,
                        showInlineLogo: !isMobileMorphing,
                      ),

                    // Layer 2: Splash overlay smoothly dissolves behind the hero logo (0.06 -> 0.34)
                    if (_showSplashStage || _morphController.value < 0.34)
                      IgnorePointer(
                        ignoring: !_showSplashStage,
                        child: Opacity(
                          opacity: _showSplashStage
                              ? 1.0
                              : (1.0 - _interval(0.06, 0.34, Curves.easeOut)),
                          child: _buildSplashOverlay(constraints),
                        ),
                      ),

                    // Layer 3: Single continuous hero logo ABOVE splash so it never vanishes or pops
                    if (isMobileMorphing) _buildMobileHeroLogo(constraints),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  void _onSplashGifFirstFrame() {
    if (_gifTimerStarted || _splashDisposed || !_showSplashStage) return;
    _gifTimerStarted = true;
    _splashTimer?.cancel();
    _splashTimer = Timer(LoginScreen.splashGifDuration, _beginMorphToLogin);
  }

  Widget _buildSplashOverlay(BoxConstraints constraints) {
    final isDesktop = constraints.maxWidth >= 840;
    final logoReveal = CurvedAnimation(
      parent: _revealLogoController,
      curve: Curves.easeOutBack,
    ).value;
    final fallbackScale = lerpDouble(0.76, 1.0, logoReveal)!;
    final fallbackSize = isDesktop ? 220.0 : 216.0;

    return Container(
      color: _splashBg,
      alignment: Alignment.center,
      child: _hasSplashGif
          ? Image.asset(
              LoginScreen.splashGifAsset,
              fit: BoxFit.contain,
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              gaplessPlayback: true,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (frame != null || wasSynchronouslyLoaded) {
                  _onSplashGifFirstFrame();
                }
                return child;
              },
              errorBuilder: (_, _, _) {
                _onSplashGifFirstFrame();
                return _buildLogoBadge(size: fallbackSize, padding: 6);
              },
            )
          : Opacity(
              opacity: _revealLogoController.value.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: fallbackScale,
                child: _buildLogoBadge(size: fallbackSize, padding: 6),
              ),
            ),
    );
  }

  static const double _mobileHeaderHeight = 176.0;
  static const double _mobileCurveHeight = 44.0;
  static const double _mobileFinalLogoSize = 160.0;

  double get _mobileFinalLogoTop {
    // Curve apex at horizontal center sits at y ≈ 0.10 * curveHeight below (headerHeight - curveHeight)
    final curveApexY =
        _mobileHeaderHeight - _mobileCurveHeight + (_mobileCurveHeight * 0.10);
    // Final logo sits 1/4th (40px) inside the blue header section
    return curveApexY - (_mobileFinalLogoSize * 0.25);
  }

  /// Aligns the morph starting point with the emblem inside `splash.gif` (360×640).
  double _mobileStartLogoTop(BoxConstraints constraints) {
    if (_hasSplashGif) {
      const gifAspect = 360.0 / 640.0;
      final screenAspect = constraints.maxWidth / constraints.maxHeight;
      final renderedHeight = screenAspect > gifAspect
          ? constraints.maxHeight
          : constraints.maxWidth / gifAspect;
      final gifTop = (constraints.maxHeight - renderedHeight) / 2;
      // Emblem visual center sits ~43% down the 360×640 GIF frame
      final emblemCenterY = gifTop + (renderedHeight * 0.43);
      return (emblemCenterY - (_mobileFinalLogoSize / 2)).clamp(
        _mobileFinalLogoTop,
        constraints.maxHeight - _mobileFinalLogoSize - 40,
      );
    }
    return ((constraints.maxHeight - _mobileFinalLogoSize) / 2).clamp(
      _mobileFinalLogoTop,
      360.0,
    );
  }

  Widget _buildMobileHeroLogo(BoxConstraints constraints) {
    final finalLogoTop = _mobileFinalLogoTop;
    final startLogoTop = _mobileStartLogoTop(constraints);
    // Cross-dissolve logo cleanly ON TOP before splash GIF begins fading out (0.00 -> 0.14)
    final logoOpacity = _interval(0.00, 0.14, Curves.easeOut);
    // Step 3: Scale down smoothly from ~138% to 100% and glide upward to header seam
    final logoMorph = _interval(0.08, 0.56, Curves.easeInOutCubic);
    final currentLogoTop = lerpDouble(startLogoTop, finalLogoTop, logoMorph)!;
    final currentLogoScale = lerpDouble(1.38, 1.0, logoMorph)!;

    return Positioned(
      top: currentLogoTop,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: Opacity(
            opacity: logoOpacity,
            child: Transform.scale(
              scale: currentLogoScale,
              child: _buildLogoBadge(size: _mobileFinalLogoSize, padding: 5),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileLayout(
    BoxConstraints constraints, {
    required bool showInlineLogo,
  }) {
    const headerHeight = _mobileHeaderHeight;
    const curveHeight = _mobileCurveHeight;
    const finalLogoSize = _mobileFinalLogoSize;
    final finalLogoTop = _mobileFinalLogoTop;
    final contentTop = finalLogoTop + finalLogoSize + 14.0;

    // Step 2: Background crossfade from splash tint -> login background
    final bgCrossfade = _interval(0.04, 0.34, Curves.easeOut);
    // Step 4: Navy-blue header expands smoothly down into top header
    final headerExpand = _interval(0.08, 0.48, Curves.easeOutCubic);
    final titleFade = _interval(0.36, 0.60, Curves.easeOut);
    // Step 5: Curved white wave slides smoothly upward from the bottom
    final waveSlide = _interval(0.20, 0.56, Curves.easeOutCubic);
    // Step 6: Welcome heading fades in
    final welcomeP = _interval(0.44, 0.66, Curves.easeOut);
    // Step 7: Login card slides upward & fades into view
    final cardP = _interval(0.50, 0.76, Curves.easeOutCubic);

    return ColoredBox(
      color: Color.lerp(_splashBg, AppTheme.background, bgCrossfade)!,
      child: CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Column(
                      children: [
                        // Step 4 + Step 5: Expanding navy header & upward-sliding curved wave
                        SizedBox(
                          height: headerHeight,
                          width: double.infinity,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRect(
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  heightFactor: headerExpand.clamp(0.001, 1.0),
                                  child: _buildAtmosphericBackground(),
                                ),
                              ),
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                bottom: curveHeight + 36,
                                child: SafeArea(
                                  bottom: false,
                                  child: Center(
                                    child: Opacity(
                                      opacity: titleFade,
                                      child: Transform.translate(
                                        offset: Offset(0, 8 * (1 - titleFade)),
                                        child: Text(
                                          'SMART COUNTER POS',
                                          style: GoogleFonts.manrope(
                                            fontSize: 24,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 2.2,
                                            color: _amberSoft.withValues(
                                              alpha: 0.94,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: -1,
                                height: curveHeight,
                                child: Opacity(
                                  opacity: waveSlide,
                                  child: Transform.translate(
                                    offset: Offset(
                                      0,
                                      (curveHeight + 48) * (1 - waveSlide),
                                    ),
                                    child: CustomPaint(
                                      painter: _HeaderCurvePainter(
                                        color: AppTheme.background,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: contentTop - headerHeight),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Step 6: Welcome heading fades in
                                Opacity(
                                  opacity: welcomeP,
                                  child: Transform.translate(
                                    offset: Offset(0, 12 * (1 - welcomeP)),
                                    child: Column(
                                      children: [
                                        Text(
                                          _greetingTitle,
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.outfit(
                                            fontSize: 28,
                                            fontWeight: FontWeight.w800,
                                            height: 1.15,
                                            color: AppTheme.primary,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          _greetingHelper,
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                            color: AppTheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                // Step 7 & 8: Card slides up + staggered fields/buttons
                                Opacity(
                                  opacity: cardP,
                                  child: Transform.translate(
                                    offset: Offset(0, 32 * (1 - cardP)),
                                    child: _buildFormCard(padding: 22),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Inline settled logo (scrolls cleanly with form once morph completes)
                    if (showInlineLogo)
                      Positioned(
                        top: finalLogoTop,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: _buildLogoBadge(
                            size: finalLogoSize,
                            padding: 5,
                          ),
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                // Bottom 2 tagline lines (last stagger beat)
                SafeArea(
                  top: false,
                  child: _staggeredReveal(
                    0.82,
                    1.00,
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 20,
                                height: 2,
                                decoration: BoxDecoration(
                                  color: AppTheme.secondary,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'One dashboard for your Business',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 20,
                                height: 2,
                                decoration: BoxDecoration(
                                  color: AppTheme.secondary,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Inventory · Billing · UPI · Analytics',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.4,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    slideY: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout(BoxConstraints constraints) {
    final bgCrossfade = _interval(0.00, 0.30, Curves.easeOut);
    final panelReveal = _interval(0.08, 0.52, Curves.easeOutCubic);
    final welcomeP = _interval(0.36, 0.62, Curves.easeOut);
    final cardP = _interval(0.44, 0.72, Curves.easeOutCubic);

    return ColoredBox(
      color: Color.lerp(_splashBg, AppTheme.background, bgCrossfade)!,
      child: Row(
        children: [
          // Left Brand Panel
          Expanded(
            flex: 5,
            child: Opacity(
              opacity: panelReveal,
              child: Transform.translate(
                offset: Offset(-28 * (1 - panelReveal), 0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildAtmosphericBackground(),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 48,
                          vertical: 40,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                _buildLogoBadge(size: 46, padding: 2.5),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      RichText(
                                        text: TextSpan(
                                          style: GoogleFonts.outfit(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                          children: const [
                                            TextSpan(text: 'Smart '),
                                            TextSpan(
                                              text: 'Counter',
                                              style: TextStyle(
                                                color: AppTheme.accent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        'RETAIL POS',
                                        style: GoogleFonts.manrope(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 2.0,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 400),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  RichText(
                                    text: TextSpan(
                                      style: GoogleFonts.outfit(
                                        fontSize: 36,
                                        fontWeight: FontWeight.w800,
                                        height: 1.15,
                                        color: Colors.white,
                                      ),
                                      children: const [
                                        TextSpan(
                                          text: 'One dashboard\nfor your ',
                                        ),
                                        TextSpan(
                                          text: 'Business.',
                                          style: TextStyle(
                                            color: AppTheme.accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    'Run sales, track clothing variants, scan supplier bills with AI, and monitor every branch in real time.',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13.5,
                                      height: 1.55,
                                      color: const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  const SizedBox(height: 28),
                                  _buildFeatureItem(
                                    'Fast invoicing & UPI QR tracking',
                                  ),
                                  const SizedBox(height: 12),
                                  _buildFeatureItem(
                                    'AI purchase bill OCR & stock ledger',
                                  ),
                                  const SizedBox(height: 12),
                                  _buildFeatureItem(
                                    'Multi-branch analytics & staff roles',
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              'Inventory · Billing · UPI · Analytics',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Right Form Panel
          Expanded(
            flex: 7,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(40),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        opacity: welcomeP,
                        child: Transform.translate(
                          offset: Offset(0, 14 * (1 - welcomeP)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _greetingTitle,
                                style: GoogleFonts.outfit(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                  color: AppTheme.primary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _greetingHelper,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Opacity(
                        opacity: cardP,
                        child: Transform.translate(
                          offset: Offset(0, 30 * (1 - cardP)),
                          child: _buildFormCard(padding: 28),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAtmosphericBackground() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_headerNavyDark, _headerNavyMid, _headerSlate],
          stops: [0.0, 0.58, 1.0],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.7, -0.7),
                radius: 0.9,
                colors: [
                  AppTheme.secondary.withValues(alpha: 0.22),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.7, 0.75),
                radius: 1.0,
                colors: [
                  AppTheme.salesValueColor.withValues(alpha: 0.28),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoBadge({required double size, required double padding}) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(
          color: AppTheme.outlineVariant.withValues(alpha: 0.9),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.16),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipOval(
        child: Image.asset('assets/images/app_icon.png', fit: BoxFit.cover),
      ),
    );
  }

  Widget _buildFeatureItem(String text) {
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.accent.withValues(alpha: 0.2),
          ),
          child: const Icon(Icons.check_rounded, size: 14, color: _amberSoft),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: const Color(0xFFE2E8F0),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFormCard({required double padding}) {
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _staggeredReveal(
            0.58,
            0.78,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildInputLabel('Email or Phone Number'),
                const SizedBox(height: 6),
                _buildTextField(
                  controller: _credentialController,
                  hint: 'name@business.com',
                  icon: Icons.person_outline_rounded,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.next,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _staggeredReveal(
            0.64,
            0.84,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildInputLabel('Password'),
                const SizedBox(height: 6),
                _buildTextField(
                  controller: _passwordController,
                  hint: 'Enter your password',
                  icon: Icons.lock_outline_rounded,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _handleLogin(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: const Color(0xFF64748B),
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _staggeredReveal(
            0.70,
            0.88,
            Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                onTap: () {},
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Text(
                    'Forgot Password?',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.secondary,
                    ),
                  ),
                ),
              ),
            ),
            slideY: 8,
          ),
          const SizedBox(height: 16),
          _staggeredReveal(
            0.74,
            0.92,
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _handleLogin,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: AppTheme.onPrimary,
                  disabledBackgroundColor: AppTheme.primary.withValues(
                    alpha: 0.65,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'SIGN IN',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: AppTheme.accent,
                          ),
                        ],
                      ),
              ),
            ),
            slideY: 12,
          ),
          const SizedBox(height: 16),
          _staggeredReveal(
            0.79,
            0.96,
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  "Don't have an account? ",
                  style: GoogleFonts.plusJakartaSans(
                    color: AppTheme.onSurfaceVariant,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                InkWell(
                  onTap: () => context.go('/signup'),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Text(
                      'Sign up',
                      style: GoogleFonts.plusJakartaSans(
                        color: AppTheme.secondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            slideY: 10,
          ),
        ],
      ),
    );
  }

  Widget _buildInputLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: AppTheme.primary,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    Widget? suffixIcon,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        color: AppTheme.onSurface,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.plusJakartaSans(
          color: AppTheme.outline,
          fontSize: 13.5,
        ),
        prefixIcon: Icon(icon, color: AppTheme.outline, size: 19),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: AppTheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.secondary, width: 1.8),
        ),
      ),
    );
  }
}

class _HeaderCurvePainter extends CustomPainter {
  final Color color;

  const _HeaderCurvePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.45)
      ..quadraticBezierTo(
        size.width / 2,
        -size.height * 0.25,
        size.width,
        size.height * 0.45,
      )
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _HeaderCurvePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
