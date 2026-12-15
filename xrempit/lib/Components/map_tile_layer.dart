import 'package:flutter_map/flutter_map.dart';

const String kXRempitOsmTileUrl =
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const String kXRempitUserAgentPackage = 'com.example.xrempit';

TileLayer buildXRempitTileLayer() {
  return TileLayer(
    urlTemplate: kXRempitOsmTileUrl,
    userAgentPackageName: kXRempitUserAgentPackage,
    maxNativeZoom: 19,
  );
}
