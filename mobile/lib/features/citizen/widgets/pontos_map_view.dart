import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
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

    // Pontos fechados abaixo, abertos no meio, destacados e selecionado no topo.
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

    final mapHeight = _expanded ? 450.0 : 310.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      height: mapHeight,
      decoration: BoxDecoration(
        color: const Color(0xFFEBEFEA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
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
                      color: AppColors.primary.withValues(alpha: 0.07),
                      borderColor: AppColors.primary.withValues(alpha: 0.30),
                      borderStrokeWidth: 1.2,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (userLoc != null)
                    Marker(
                      point: LatLng(userLoc.latitude, userLoc.longitude),
                      width: 28,
                      height: 28,
                      child: const _UserLocationPin(),
                    ),
                  for (final point in orderedPins)
                    Marker(
                      point: LatLng(point.latitude!, point.longitude!),
                      width: point.id == widget.selectedPointId ? 40 : 34,
                      height: point.id == widget.selectedPointId ? 48 : 42,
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

          // Controles minimalistas estilo shadcn/Lucide
          Positioned(
            top: 10,
            right: 10,
            child: Column(
              children: [
                _MapControlGroup(
                  children: [
                    _MapControlButton(
                      tooltip: 'Aproximar mapa',
                      icon: LucideIcons.plus,
                      onPressed: () => _zoomBy(1.2),
                    ),
                    const Divider(height: 1, thickness: 1, color: AppColors.divider),
                    _MapControlButton(
                      tooltip: 'Afastar mapa',
                      icon: LucideIcons.minus,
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
                      icon: LucideIcons.locateFixed,
                      color: userLoc != null
                          ? const Color(0xFF2563EB)
                          : AppColors.textDark,
                      onPressed: _centerOnUser,
                    ),
                    const Divider(height: 1, thickness: 1, color: AppColors.divider),
                    _MapControlButton(
                      tooltip: 'Ver todos os pontos',
                      icon: LucideIcons.scan,
                      onPressed: fitAll,
                    ),
                    const Divider(height: 1, thickness: 1, color: AppColors.divider),
                    _MapControlButton(
                      tooltip: _expanded ? 'Reduzir mapa' : 'Expandir mapa',
                      icon: _expanded
                          ? LucideIcons.minimize2
                          : LucideIcons.maximize2,
                      onPressed: () => setState(() => _expanded = !_expanded),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Legenda discreta
          Positioned(
            left: 10,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LegendDot(color: AppColors.primaryDark, label: 'Destaque'),
                  SizedBox(width: 9),
                  _LegendDot(color: AppColors.primaryLight, label: 'Aberto'),
                  SizedBox(width: 9),
                  _LegendDot(color: Color(0xFF9CA3AF), label: 'Fechado'),
                ],
              ),
            ),
          ),

          // Atribuição OSM discreta
          Positioned(
            right: 8,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                '© OpenStreetMap',
                style: TextStyle(
                  fontSize: 9,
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
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.18),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Container(
          width: 11,
          height: 11,
          decoration: const BoxDecoration(
            color: Color(0xFF2563EB),
            shape: BoxShape.circle,
          ),
        ),
      ),
    ),
  );
}

/// Pino minimalista puro (estilo shadcn/Lucide), sem borda externa.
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

    final pinColor = closed
        ? const Color(0xFF9CA3AF)
        : (featured ? AppColors.primaryDark : AppColors.primaryLight);
    final width = selected ? 34.0 : (featured ? 30.0 : 26.0);
    final height = selected ? 44.0 : (featured ? 39.0 : 34.0);

    return Semantics(
      button: true,
      label:
          '${point.nome}, ${closed ? 'fechado no momento' : 'aberto agora'}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: closed ? 0.80 : 1.0,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 140),
              scale: selected ? 1.08 : 1.0,
              alignment: Alignment.bottomCenter,
              child: CustomPaint(
                size: Size(width, height),
                painter: _MinimalMapPinPainter(
                  color: pinColor,
                  closed: closed,
                  featured: featured,
                  selected: selected,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MinimalMapPinPainter extends CustomPainter {
  const _MinimalMapPinPainter({
    required this.color,
    required this.closed,
    required this.featured,
    required this.selected,
  });

  final Color color;
  final bool closed;
  final bool featured;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final r = size.width * 0.44;
    final cy = r + 1.5;
    final tipY = size.height - 3.5;

    // Sombra suave no ponto de contato no mapa
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, size.height - 2),
        width: size.width * (selected ? 0.52 : 0.42),
        height: 4.2,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: closed ? 0.14 : 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );

    // Silhueta pura de pino (gota limpa, sem borda)
    final path = Path()
      ..moveTo(cx, tipY)
      ..cubicTo(
        cx - r * 0.92,
        cy + r * 0.92,
        cx - r,
        cy + r * 0.30,
        cx - r,
        cy,
      )
      ..arcToPoint(
        Offset(cx + r, cy),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..cubicTo(
        cx + r,
        cy + r * 0.30,
        cx + r * 0.92,
        cy + r * 0.92,
        cx,
        tipY,
      )
      ..close();

    canvas.drawPath(path, Paint()..color = color);

    // Centro limpo minimalista (círculo branco ou traço de fechado)
    if (closed) {
      final slashPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.92)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      final d = r * 0.36;
      canvas.drawLine(
        Offset(cx - d, cy - d),
        Offset(cx + d, cy + d),
        slashPaint,
      );
    } else {
      canvas.drawCircle(
        Offset(cx, cy),
        featured ? r * 0.34 : r * 0.32,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MinimalMapPinPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.closed != closed ||
      oldDelegate.featured != featured ||
      oldDelegate.selected != selected;
}

class _MapControlGroup extends StatelessWidget {
  const _MapControlGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: 34,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppColors.border),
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
        width: 34,
        height: 33,
        child: Icon(icon, size: 15, color: color),
      ),
    ),
  );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text(
        label,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: AppColors.textDark,
        ),
      ),
    ],
  );
}
