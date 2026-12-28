import 'package:flutter/material.dart';

class XRempitPageTransitionsBuilder extends PageTransitionsBuilder {
  const XRempitPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    final outgoingCurve = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final outgoingScale = Tween<double>(
      begin: 1.0,
      end: 0.965,
    ).animate(outgoingCurve);
    final outgoingOpacity = Tween<double>(
      begin: 1.0,
      end: 0.92,
    ).animate(outgoingCurve);

    Widget result = ScaleTransition(
      scale: outgoingScale,
      child: FadeTransition(
        opacity: outgoingOpacity,
        child: child,
      ),
    );

    if (route.isFirst) {
      return result;
    }

    final incomingCurve = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutQuart,
      reverseCurve: Curves.easeInCubic,
    );
    final incomingSlide = Tween<Offset>(
      begin: const Offset(0, 0.045),
      end: Offset.zero,
    ).animate(incomingCurve);
    final incomingScale = Tween<double>(
      begin: 0.975,
      end: 1.0,
    ).animate(incomingCurve);

    return FadeTransition(
      opacity: incomingCurve,
      child: SlideTransition(
        position: incomingSlide,
        child: ScaleTransition(
          scale: incomingScale,
          child: result,
        ),
      ),
    );
  }
}

class SmoothEntrance extends StatefulWidget {
  final Widget child;
  final int delayMs;
  final int durationMs;
  final double slideOffsetY;
  final double beginScale;

  const SmoothEntrance({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.durationMs = 420,
    this.slideOffsetY = 0.04,
    this.beginScale = 0.98,
  });

  @override
  State<SmoothEntrance> createState() => _SmoothEntranceState();
}

class _SmoothEntranceState extends State<SmoothEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  late final Animation<double> _scale;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final totalMs = widget.durationMs + widget.delayMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs > 0 ? totalMs : 1),
    );

    final startFrac =
        totalMs > 0 ? (widget.delayMs / totalMs).clamp(0.0, 0.7) : 0.0;
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(startFrac, 1.0, curve: Curves.easeOutQuart),
    );

    _opacity = curve;
    _slide = Tween<Offset>(
      begin: Offset(0, widget.slideOffsetY),
      end: Offset.zero,
    ).animate(curve);
    _scale = Tween<double>(
      begin: widget.beginScale,
      end: 1.0,
    ).animate(curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: ScaleTransition(
          scale: _scale,
          child: widget.child,
        ),
      ),
    );
  }
}

class ScrollRevealItem extends StatelessWidget {
  final int index;
  final Widget child;

  const ScrollRevealItem({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final staggerMs = index < 5 ? index * 40 : 0;
    return SmoothEntrance(
      delayMs: staggerMs,
      durationMs: 340,
      slideOffsetY: 0.035,
      beginScale: 0.982,
      child: child,
    );
  }
}
