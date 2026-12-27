import 'package:flutter/material.dart';

import '../Theme/app_theme.dart';

class LaunchSplashGate extends StatefulWidget {
  static final ValueNotifier<bool> isComplete = ValueNotifier<bool>(true);

  final Widget child;
  final Duration duration;
  final bool enabled;

  const LaunchSplashGate({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1800),
    this.enabled = true,
  });

  @override
  State<LaunchSplashGate> createState() => _LaunchSplashGateState();
}

class _LaunchSplashGateState extends State<LaunchSplashGate>
    with SingleTickerProviderStateMixin {
  static const AssetImage _logoAsset = AssetImage('assets/icon/app_icon.png');

  late final AnimationController _controller;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _wordmarkFade;
  late final Animation<Offset> _wordmarkSlide;
  late final Animation<double> _overlayFade;
  bool _finished = false;
  bool _fadingOut = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _logoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.38, curve: Curves.easeOutCubic),
    );
    _logoScale = Tween<double>(begin: 0.93, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.42, curve: Curves.easeOutCubic),
      ),
    );
    _wordmarkFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.16, 0.48, curve: Curves.easeOutCubic),
    );
    _wordmarkSlide = Tween<Offset>(
      begin: const Offset(0, 0.10),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.16, 0.48, curve: Curves.easeOutCubic),
      ),
    );
    _overlayFade = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.72, 1.0, curve: Curves.easeInOutCubic),
      ),
    );

    if (!widget.enabled) {
      _finished = true;
      LaunchSplashGate.isComplete.value = true;
      return;
    }

    LaunchSplashGate.isComplete.value = false;
    _controller.addListener(_handleTick);
    _controller.addStatusListener(_handleStatus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startAfterLogoReady();
    });
  }

  Future<void> _startAfterLogoReady() async {
    if (!mounted || _started) return;
    _started = true;
    try {
      await precacheImage(_logoAsset, context).timeout(
        const Duration(milliseconds: 220),
        onTimeout: () {},
      );
    } catch (_) {
      // Proceed even if precaching fails.
    }
    if (!mounted || _finished) return;
    _controller.forward();
  }

  void _handleTick() {
    if (!_fadingOut && _controller.value >= 0.72) {
      setState(() => _fadingOut = true);
    }
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted && !_finished) {
      setState(() => _finished = true);
      LaunchSplashGate.isComplete.value = true;
    }
  }

  @override
  void dispose() {
    if (!_finished) {
      LaunchSplashGate.isComplete.value = true;
    }
    _controller.removeListener(_handleTick);
    _controller.removeStatusListener(_handleStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Stack(
      children: [
        RepaintBoundary(child: widget.child),
        if (!_finished)
          Positioned.fill(
          child: RepaintBoundary(
            child: IgnorePointer(
              ignoring: _fadingOut,
              child: FadeTransition(
                opacity: _overlayFade,
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FadeTransition(
                          opacity: _logoFade,
                          child: ScaleTransition(
                            scale: _logoScale,
                            child: Container(
                              width: 88,
                              height: 88,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: statusColors.cardBorder,
                                  width: 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.28 : 0.10,
                                    ),
                                    blurRadius: 12,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(21),
                                child: Image.asset(
                                  'assets/icon/app_icon.png',
                                  width: 88,
                                  height: 88,
                                  cacheWidth: 176,
                                  cacheHeight: 176,
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.medium,
                                ),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      FadeTransition(
                        opacity: _wordmarkFade,
                        child: SlideTransition(
                          position: _wordmarkSlide,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text.rich(
                                TextSpan(
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                    decoration: TextDecoration.none,
                                  ),
                                  children: [
                                    TextSpan(
                                      text: 'X',
                                      style: TextStyle(
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                    TextSpan(
                                      text: 'Rempit',
                                      style: TextStyle(
                                        color: theme.colorScheme.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Road Safety Reporting & Dispatch',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: statusColors.mutedText,
                                  decoration: TextDecoration.none,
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
          ),
        ),
        ),
      ],
    );
  }
}
