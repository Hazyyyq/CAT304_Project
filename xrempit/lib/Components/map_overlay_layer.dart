import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

/// Single-world canvas overlay for the 10 km geofence circle and suggested red
/// police dispatch route.
///
/// Replaces `flutter_map`'s `CircleLayer` and `PolylineLayer`, whose
/// `FeatureLayerUtils.workAcrossWorlds` labeled-switch loop hits a Dart Web DDC
/// compiler infinite-loop assertion (`Infinite loop going beyond 30 for world
/// width ...`) on bleeding-edge Flutter Web builds.
class XRempitMapOverlayLayer extends StatelessWidget {
  static const Distance _distance = Distance();

  final LatLng? circleCenter;
  final double circleRadiusMeters;
  final Color? circleFillColor;
  final Color? circleBorderColor;
  final double circleBorderWidth;

  final List<LatLng> routePoints;
  final List<LatLng> secondaryRoutePoints;
  final Color routeColor;
  final double routeStrokeWidth;
  final Color routeBorderColor;
  final double routeBorderWidth;

  const XRempitMapOverlayLayer({
    super.key,
    this.circleCenter,
    this.circleRadiusMeters = 0,
    this.circleFillColor,
    this.circleBorderColor,
    this.circleBorderWidth = 2.5,
    this.routePoints = const [],
    this.secondaryRoutePoints = const [],
    this.routeColor = const Color(0xFFDC2626),
    this.routeStrokeWidth = 5.0,
    this.routeBorderColor = Colors.white,
    this.routeBorderWidth = 1.8,
  });

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final mapSize = camera.nonRotatedSize;
    if (!mapSize.width.isFinite ||
        !mapSize.height.isFinite ||
        mapSize.width <= 0 ||
        mapSize.height <= 0) {
      return const SizedBox.shrink();
    }

    return SizedBox.expand(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _XRempitMapOverlayPainter(
              camera: camera,
              distance: _distance,
              circleCenter: circleCenter,
              circleRadiusMeters: circleRadiusMeters,
              circleFillColor: circleFillColor,
              circleBorderColor: circleBorderColor,
              circleBorderWidth: circleBorderWidth,
              routePoints: routePoints,
              secondaryRoutePoints: secondaryRoutePoints,
              routeColor: routeColor,
              routeStrokeWidth: routeStrokeWidth,
              routeBorderColor: routeBorderColor,
              routeBorderWidth: routeBorderWidth,
            ),
          ),
        ),
      ),
    );
  }
}

class _XRempitMapOverlayPainter extends CustomPainter {
  final MapCamera camera;
  final Distance distance;

  final LatLng? circleCenter;
  final double circleRadiusMeters;
  final Color? circleFillColor;
  final Color? circleBorderColor;
  final double circleBorderWidth;

  final List<LatLng> routePoints;
  final List<LatLng> secondaryRoutePoints;
  final Color routeColor;
  final double routeStrokeWidth;
  final Color routeBorderColor;
  final double routeBorderWidth;

  const _XRempitMapOverlayPainter({
    required this.camera,
    required this.distance,
    required this.circleCenter,
    required this.circleRadiusMeters,
    required this.circleFillColor,
    required this.circleBorderColor,
    required this.circleBorderWidth,
    required this.routePoints,
    required this.secondaryRoutePoints,
    required this.routeColor,
    required this.routeStrokeWidth,
    required this.routeBorderColor,
    required this.routeBorderWidth,
  });

  @override
  bool? hitTest(Offset position) => false;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || !size.width.isFinite || !size.height.isFinite) return;
    final viewport = Offset.zero & size;

    canvas.save();
    canvas.clipRect(viewport);

    if (circleCenter != null && circleRadiusMeters > 0) {
      final centerPx = camera.latLngToScreenOffset(circleCenter!);
      final southLatLng =
          distance.offset(circleCenter!, circleRadiusMeters, 180);
      final southPx = camera.latLngToScreenOffset(southLatLng);
      final radiusPx = (centerPx - southPx).distance;

      if (centerPx.dx.isFinite &&
          centerPx.dy.isFinite &&
          radiusPx.isFinite &&
          radiusPx > 0 &&
          viewport.overlaps(
            Rect.fromCircle(
              center: centerPx,
              radius: radiusPx + circleBorderWidth,
            ),
          )) {
        if (circleFillColor != null) {
          canvas.drawCircle(
            centerPx,
            radiusPx,
            Paint()
              ..style = PaintingStyle.fill
              ..color = circleFillColor!,
          );
        }
        if (circleBorderColor != null && circleBorderWidth > 0) {
          canvas.drawCircle(
            centerPx,
            radiusPx,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = circleBorderWidth
              ..color = circleBorderColor!,
          );
        }
      }
    }

    _paintRoutePath(canvas, routePoints);
    _paintRoutePath(canvas, secondaryRoutePoints);

    canvas.restore();
  }

  void _paintRoutePath(Canvas canvas, List<LatLng> points) {
    if (points.length < 2) return;
    final offsets = <Offset>[];
    for (final pt in points) {
      if (!pt.latitude.isFinite || !pt.longitude.isFinite) continue;
      final px = camera.latLngToScreenOffset(pt);
      if (px.dx.isFinite && px.dy.isFinite) {
        offsets.add(px);
      }
    }
    if (offsets.length < 2) return;

    final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (var i = 1; i < offsets.length; i++) {
      path.lineTo(offsets[i].dx, offsets[i].dy);
    }

    if (routeBorderWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = routeBorderColor
          ..strokeWidth = routeStrokeWidth + routeBorderWidth * 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = routeColor
        ..strokeWidth = routeStrokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _XRempitMapOverlayPainter oldDelegate) {
    return camera != oldDelegate.camera ||
        circleCenter != oldDelegate.circleCenter ||
        circleRadiusMeters != oldDelegate.circleRadiusMeters ||
        circleFillColor != oldDelegate.circleFillColor ||
        circleBorderColor != oldDelegate.circleBorderColor ||
        routePoints != oldDelegate.routePoints ||
        secondaryRoutePoints != oldDelegate.secondaryRoutePoints ||
        routeColor != oldDelegate.routeColor ||
        routeStrokeWidth != oldDelegate.routeStrokeWidth;
  }
}
