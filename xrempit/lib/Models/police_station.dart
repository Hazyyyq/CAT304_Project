import 'package:latlong2/latlong.dart';

import '../Services/proximity_alert_service.dart';

class PoliceStation {
  final String id;
  final String name;
  final String district;
  final LatLng coordinates;
  final String assignedOfficerName;
  final String assignedOfficerBadge;

  const PoliceStation({
    required this.id,
    required this.name,
    required this.district,
    required this.coordinates,
    required this.assignedOfficerName,
    required this.assignedOfficerBadge,
  });

  PoliceStation copyWithOfficer({
    required String officerName,
    required String officerBadge,
  }) {
    return PoliceStation(
      id: id,
      name: name,
      district: district,
      coordinates: coordinates,
      assignedOfficerName: officerName,
      assignedOfficerBadge: officerBadge,
    );
  }
}

/// Curated PDRM stations across Penang Island & Seberang Perai,
/// each assigned one dedicated on-duty officer.
const List<PoliceStation> kPenangPoliceStations = [
  PoliceStation(
    id: 'pg_sungai_nibong',
    name: 'Balai Polis Sungai Nibong',
    district: 'Timur Laut (Gelugor / USM)',
    coordinates: LatLng(5.3418, 100.2995),
    assignedOfficerName: 'Insp. Nurul Aina',
    assignedOfficerBadge: 'PDRM-PG101',
  ),
  PoliceStation(
    id: 'pg_jelutong',
    name: 'Balai Polis Jelutong',
    district: 'Timur Laut (Jelutong)',
    coordinates: LatLng(5.3895, 100.3168),
    assignedOfficerName: 'Sjn. Lim Wei Jian',
    assignedOfficerBadge: 'PDRM-PG102',
  ),
  PoliceStation(
    id: 'pg_ipd_timur_laut',
    name: 'IPD Timur Laut (Patani Road)',
    district: 'George Town',
    coordinates: LatLng(5.4126, 100.3198),
    assignedOfficerName: 'Insp. Ahmad Faiz',
    assignedOfficerBadge: 'PDRM-PG103',
  ),
  PoliceStation(
    id: 'pg_bayan_baru',
    name: 'Balai Polis Bayan Baru',
    district: 'Barat Daya (Bayan Baru)',
    coordinates: LatLng(5.3248, 100.2856),
    assignedOfficerName: 'Sjn. Rajesh Kumar',
    assignedOfficerBadge: 'PDRM-PG104',
  ),
  PoliceStation(
    id: 'pg_tanjung_tokong',
    name: 'Balai Polis Tanjung Tokong',
    district: 'Timur Laut (Tanjung Tokong)',
    coordinates: LatLng(5.4596, 100.3072),
    assignedOfficerName: 'Kpl. Hafizul Hakim',
    assignedOfficerBadge: 'PDRM-PG105',
  ),
  PoliceStation(
    id: 'pg_ipd_barat_daya',
    name: 'IPD Barat Daya (Balik Pulau)',
    district: 'Barat Daya (Balik Pulau)',
    coordinates: LatLng(5.3519, 100.2336),
    assignedOfficerName: 'Insp. Mohd Syafiq',
    assignedOfficerBadge: 'PDRM-PG106',
  ),
  PoliceStation(
    id: 'pg_ipd_spu',
    name: 'IPD Seberang Perai Utara (Butterworth)',
    district: 'Seberang Perai Utara',
    coordinates: LatLng(5.4244, 100.3831),
    assignedOfficerName: 'Insp. Tan Chee Keong',
    assignedOfficerBadge: 'PDRM-PG107',
  ),
  PoliceStation(
    id: 'pg_ipd_spt',
    name: 'IPD Seberang Perai Tengah (Bukit Mertajam)',
    district: 'Seberang Perai Tengah',
    coordinates: LatLng(5.3679, 100.4328),
    assignedOfficerName: 'Sjn. Zulkifli Hassan',
    assignedOfficerBadge: 'PDRM-PG108',
  ),
  PoliceStation(
    id: 'pg_ipd_sps',
    name: 'IPD Seberang Perai Selatan (Jawi)',
    district: 'Seberang Perai Selatan',
    coordinates: LatLng(5.2136, 100.4958),
    assignedOfficerName: 'Kpl. Kavitha Devi',
    assignedOfficerBadge: 'PDRM-PG109',
  ),
];

PoliceStation findNearestPoliceStation(
  LatLng target, {
  List<PoliceStation> stations = kPenangPoliceStations,
}) {
  assert(stations.isNotEmpty, 'stations list cannot be empty');
  PoliceStation nearest = stations.first;
  double bestDist = ProximityAlertService.calculateHaversineDistanceKm(
    nearest.coordinates,
    target,
  );

  for (var i = 1; i < stations.length; i++) {
    final candidate = stations[i];
    final dist = ProximityAlertService.calculateHaversineDistanceKm(
      candidate.coordinates,
      target,
    );
    if (dist < bestDist) {
      bestDist = dist;
      nearest = candidate;
    }
  }
  return nearest;
}
