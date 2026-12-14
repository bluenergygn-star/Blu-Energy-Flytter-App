import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme.dart';

/// OpenStreetMap basemap centered on Conakry.
/// Standard OSM tiles are online-only; never prefetch or cache offline regions.
class CityMap extends StatelessWidget {
  const CityMap({super.key, this.route = false, this.markers = const [], this.height = 260, this.center = conakry});
  final bool route;
  final List<MapMarker> markers;
  final double height;
  final LatLng center;

  static const LatLng conakry = LatLng(9.5935, -13.6600);

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: FlutterMap(
          options: MapOptions(
            initialCenter: center,
            initialZoom: 11.2,
            minZoom: 10,
            maxZoom: 18,
            backgroundColor: const Color(0xFFE8EEF2),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.blueenergy.blue_energy',
              maxNativeZoom: 19,
            ),
            if (markers.any((m) => m.point != null))
              MarkerLayer(
                markers: [
                  for (final marker in markers)
                    if (marker.point case final point?)
                      Marker(
                        point: point,
                        width: 48,
                        height: 54,
                        child: GestureDetector(
                          onTap: marker.onTap,
                          child: marker.child ?? _pin(marker.highlighted),
                        ),
                      ),
                ],
              ),
            if (route)
              const _RouteNotice(),
            const _OsmAttribution(),
          ],
        ),
      );

  Widget _pin(bool highlighted) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 38,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: highlighted ? BE.blue : Colors.white, width: highlighted ? 2 : 1),
            boxShadow: BE.shadow,
          ),
          child: Icon(Icons.storefront_rounded, size: 19, color: highlighted ? BE.blue : BE.dark),
        ),
        Container(
          width: 12,
          height: 12,
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(color: BE.blue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
        ),
      ]);
}

class MapMarker {
  const MapMarker(this.x, this.y, {this.point, this.highlighted = false, this.onTap, this.child});
  // Kept for compatibility with existing callers; real OSM markers use [point].
  final double x;
  final double y;
  final LatLng? point;
  final bool highlighted;
  final VoidCallback? onTap;
  final Widget? child;
}

class _OsmAttribution extends StatelessWidget {
  const _OsmAttribution();
  @override
  Widget build(BuildContext context) => Positioned(
        right: 8, // le bouton retour occupe la gauche
        top: 8 + MediaQuery.paddingOf(context).top, // sous la barre d'état en plein écran
        child: Material(
          color: Colors.white.withAlpha(235),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
              child: const Text('© OpenStreetMap contributors',
                  style: TextStyle(fontSize: 10, color: BE.blue, decoration: TextDecoration.underline)),
            ),
          ),
        ),
      );
}

/// Route coordinates arrive from dispatch later; avoid showing a fabricated route.
class _RouteNotice extends StatelessWidget {
  const _RouteNotice();
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}