import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

const String kXRempitOsmTileUrl =
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const String kXRempitUserAgentPackage = 'com.example.xrempit';
const double kXRempitMinZoom = 6.0;
const double kXRempitMaxZoom = 18.5;

final LatLngBounds kMalaysiaMapBounds = LatLngBounds(
  const LatLng(0.8, 99.5),
  const LatLng(7.6, 119.5),
);

TileLayer buildXRempitTileLayer() {
  return TileLayer(
    urlTemplate: kXRempitOsmTileUrl,
    userAgentPackageName: kXRempitUserAgentPackage,
    maxNativeZoom: 19,
    panBuffer: 1,
    keepBuffer: 2,
  );
}
