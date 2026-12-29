import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../data/citizen/citizen_data.dart';

class PontosMapView extends ConsumerStatefulWidget {
  const PontosMapView({
    required this.points,
    required this.onPinTap,
    this.userLocation,
    this.radiusKm,
    this.selectedPointId,
    this.onRequestGps,
    this.locatingGps = false,
    super.key,
  });

  final List<PontoColetaData> points;
  final ValueChanged<PontoColetaData> onPinTap;
  final UserLocationData? userLocation;
  final double? radiusKm;
  final String? selectedPointId;
  final VoidCallback? onRequestGps;
  final bool locatingGps;

  @override
  ConsumerState<PontosMapView> createState() => PontosMapViewState();
}

class PontosMapViewState extends ConsumerState<PontosMapView> {
  static const _fallbackCenter = LatLng(-7.2160, -39.3220);

  final MapController _mapController = MapController();
  bool _expanded = false;
  bool _mapReady = false;

  List<PontoColetaData> get _geoPoints =>
      widget.points.where((p) => p.temCoordenadas).toList();

  LatLng get _initialCenter {
    if (widget.userLocation != null) {
      return LatLng(
        widget.userLocation!.latitude,
        widget.userLocation!.longitude,
      );
    }
    final geo = _geoPoints;
    if (geo.isNotEmpty) {
      final avgLat =
          geo.map((p) => p.latitude!).reduce((a, b) => a + b) / geo.length;
      final avgLng =
          geo.map((p) => p.longitude!).reduce((a, b) => a + b) / geo.length;
      return LatLng(avgLat, avgLng);
    }
    return _fallbackCenter;
  }

  /// Move suavemente a câmera do mapa para um ponto específico.
  void focusPoint(PontoColetaData point) {
    if (!_mapReady || !point.temCoordenadas) return;
    _mapController.move(
      LatLng(point.latitude!, point.longitude!),
      14.8,
    );
  }

  /// Enquadra todos os pontos visíveis e a posição do usuário no viewport.
  void fitAll() {
    if (!_mapReady) return;
    final coords = <LatLng>[
      for (final p in _geoPoints) LatLng(p.latitude!, p.longitude!),
      if (widget.userLocation != null)
        LatLng(widget.userLocation!.latitude, widget.userLocation!.longitude),
    ];
    if (coords.isEmpty) return;
    if (coords.length == 1) {
      _mapController.move(coords.first, 14.0);
      return;
    }
    final bounds = LatLngBounds.fromPoints(coords);
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(42),
        maxZoom: 15.0,
      ),
    );
  }

  void _zoomBy(double delta) {
    if (!_mapReady) return;
    final cam = _mapController.camera;
    final nextZoom = (cam.zoom + delta).clamp(4.0, 18.0);
    _mapController.move(cam.center, nextZoom);
  }

  void _centerOnUser() {
    if (widget.userLocation == null) {
      widget.onRequestGps?.call();
      return;
    }
    if (!_mapReady) return;
    _mapController.move(
      LatLng(widget.userLocation!.latitude, widget.userLocation!.longitude),
      13.6,
    );
  }

  @override
  void didUpdateWidget(covariant PontosMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final userChanged =
        oldWidget.userLocation?.latitude != widget.userLocation?.latitude ||
        oldWidget.userLocation?.longitude != widget.userLocation?.longitude;
    final radiusChanged = oldWidget.radiusKm != widget.radiusKm;
    if ((userChanged || radiusChanged) && _mapReady) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fitAll();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tileProviderOverride = ref.watch(mapTileProviderOverrideProvider);
    final geoPoints = _geoPoints;
    final userLoc = widget.userLocation;

    // Desenha pontos fechados por baixo, abertos no meio, destacados e selecionado no topo.
    final orderedPins = [...geoPoints]
      ..sort((a, b) {
        int weight(PontoColetaData p) {
          if (p.id == widget.selectedPointId) return 4;
          if (!p.fechadoAgora && p.destaqueAtivo) return 3;
          if (!p.fechadoAgora) return 2;
          return 1;
        }

        return weight(a).compareTo(weight(b));
      });

    final mapHeight = _expanded ? 440.0 : 300.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      height: mapHeight,
      decoration: BoxDecoration(
        color: const Color(0xFFE9EFEA),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          FlutterMap(
            key: const Key('pontos_interactive_map'),
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _initialCenter,
              initialZoom: 12.6,
              minZoom: 4,
              maxZoom: 18,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: () {
                _mapReady = true;
                if (geoPoints.length > 1 || userLoc != null) {
                  fitAll();
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                fallbackUrl:
                    'https://a.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
                userAgentPackageName: 'br.com.ecotech.app',
                tileProvider: tileProviderOverride,
              ),
              if (userLoc != null &&
                  widget.radiusKm != null &&
                  widget.radiusKm! > 0)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: LatLng(userLoc.latitude, userLoc.longitude),
                      radius: widget.radiusKm! * 1000,
                      useRadiusInMeter: true,
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderColor: AppColors.primary.withValues(alpha: 0.35),
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (userLoc != null)
                    Marker(
                      point: LatLng(userLoc.latitude, userLoc.longitude),
                      width: 34,
                      height: 34,
                      child: const _UserLocationPin(),
                    ),
                  for (final point in orderedPins)
                    Marker(
                      point: LatLng(point.latitude!, point.longitude!),
                      width: point.id == widget.selectedPointId ? 54 : 46,
                      height: point.id == widget.selectedPointId ? 58 : 48,
                      alignment: Alignment.topCenter,
                      child: _CollectionPointPin(
                        key: Key('map_pin_${point.id}'),
                        point: point,
                        selected: point.id == widget.selectedPointId,
                        onTap: () {
                          focusPoint(point);
                          widget.onPinTap(point);
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Controles flutuantes de zoom, GPS e enquadramento
          Positioned(
            top: 12,
            right: 12,
            child: Column(
              children: [
                _MapControlGroup(
                  children: [
                    _MapControlButton(
                      tooltip: 'Aproximar mapa',
                      icon: Icons.add,
                      onPressed: () => _zoomBy(1.2),
                    ),
                    const Divider(height: 1, thickness: 1, color: AppColors.divider),
                    _MapControlButton(
                      tooltip: 'Afastar mapa',
                      icon: Icons.remove,
                      onPressed: () => _zoomBy(-1.2),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _MapControlGroup(
                  children: [
                    _MapControlButton(
                      tooltip: userLoc == null
                          ? 'Usar minha localização'
                          : 'Centralizar em mim',
                      icon: widget.locatingGps
                          ? Icons.gps_not_fixed
                          : Icons.my_location,
                      color: userLoc != null
                          ? const Color(0xFF2563EB)
                          : AppColors.textDark,
                      onPressed: _centerOnUser,
                    ),
                    const Divider(height: 1, thickness: 1, color: AppColors.divider),
                    _MapControlButton(
                      tooltip: 'Ver todos os pontos',
                      icon: Icons.fit_screen_outlined,
                      onPressed: fitAll,
                    ),
                    const Divider(height: 1, thickness: 1, color: AppColors.divider),
                    _MapControlButton(
                      tooltip: _expanded ? 'Reduzir mapa' : 'Expandir mapa',
                      icon: _expanded
                          ? Icons.close_fullscreen
                          : Icons.open_in_full,
                      onPressed: () => setState(() => _expanded = !_expanded),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Legenda limpa no canto inferior esquerdo
          Positioned(
            left: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LegendDot(color: AppColors.primary, label: 'Aberto'),
                  SizedBox(width: 10),
                  _LegendDot(
                    color: AppColors.primaryDark,
                    borderColor: AppColors.gold,
                    label: 'Destaque',
                  ),
                  SizedBox(width: 10),
                  _LegendDot(color: Color(0xFF94A099), label: 'Fechado'),
                ],
              ),
            ),
          ),

          // Atribuição discreta OSM / CARTO
          Positioned(
            right: 10,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                '© OpenStreetMap',
                style: TextStyle(
                  fontSize: 9.5,
                  color: AppColors.textLight,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UserLocationPin extends StatelessWidget {
  const _UserLocationPin();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.2),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: const Color(0xFF2563EB),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x332563EB),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CollectionPointPin extends StatelessWidget {
  const _CollectionPointPin({
    required this.point,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final PontoColetaData point;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final closed = point.fechadoAgora;
    final featured = !closed && point.destaqueAtivo;
    final isTopTier = featured && point.destaqueNivel >= 2;

    final fillColor = closed
        ? const Color(0xFF9AA59E)
        : (isTopTier ? AppColors.primaryDark : AppColors.primary);
    final borderColor = closed
        ? const Color(0xFFE5EAE6)
        : (featured ? AppColors.gold : Colors.white);
    final size = selected ? 38.0 : (featured ? 35.0 : 32.0);

    return Semantics(
      button: true,
      label:
          '${point.nome}, ${closed ? 'fechado no momento' : 'aberto agora'}',
      child: GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: closed ? 0.78 : 1.0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      color: fillColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: borderColor,
                        width: featured || selected ? 2.6 : 2.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: closed
                              ? const Color(0x26000000)
                              : AppColors.primaryDark.withValues(
                                  alpha: selected ? 0.38 : 0.24,
                                ),
                          blurRadius: selected ? 10 : 6,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(
                      closed
                          ? Icons.schedule_rounded
                          : (featured ? LucideIcons.sparkles : LucideIcons.recycle),
                      size: selected ? 18 : 16,
                      color: closed
                          ? const Color(0xFFF3F5F4)
                          : (isTopTier ? AppColors.gold : Colors.white),
                    ),
                  ),
                  if (featured)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: AppColors.gold,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.4),
                        ),
                        child: const Icon(
                          Icons.star_rounded,
                          size: 9,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                ],
              ),
              CustomPaint(
                size: const Size(10, 6),
                painter: _PinTailPainter(color: fillColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinTailPainter extends CustomPainter {
  const _PinTailPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PinTailPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MapControlGroup extends StatelessWidget {
  const _MapControlGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.95),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.border),
      boxShadow: AppShadows.subtle,
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(mainAxisSize: MainAxisSize.min, children: children),
  );
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.color = AppColors.textDark,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      onTap: onPressed,
      child: SizedBox(
        width: 38,
        height: 36,
        child: Icon(icon, size: 18, color: color),
      ),
    ),
  );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.borderColor,
  });

  final Color color;
  final String label;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: borderColor == null
              ? null
              : Border.all(color: borderColor!, width: 1.8),
        ),
      ),
      const SizedBox(width: 4),
      Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.textDark,
        ),
      ),
    ],
  );
}
