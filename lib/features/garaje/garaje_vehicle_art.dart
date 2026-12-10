import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'garaje_repository.dart';

/// Ilustración local del vehículo (sin red).
class GarajeVehicleArt extends StatelessWidget {
  const GarajeVehicleArt({
    super.key,
    this.kind = 'auto',
    this.artKey = 'sedan',
    this.height = 120,
    this.compact = false,
  });

  final String kind;
  final String artKey;
  final double height;
  final bool compact;

  static String assetFor(String artKey, {String kind = 'auto'}) {
    final key = normalizeArtKey(artKey, kind: kind);
    return switch (key) {
      'hatch' => 'assets/illustrations/garaje_hatch.jpg',
      'suv' => 'assets/illustrations/garaje_suv.jpg',
      'pickup' => 'assets/illustrations/garaje_pickup.jpg',
      'moto' => '',
      _ => 'assets/illustrations/garaje_car.jpg',
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final key = normalizeArtKey(artKey, kind: kind);
    final asset = assetFor(key, kind: kind);
    return ClipRRect(
      borderRadius: BorderRadius.circular(compact ? 14 : 20),
      child: ColoredBox(
        color: tokens.chipFill,
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: key == 'moto' || asset.isEmpty
              ? _KindFallback(kind: 'moto', tokens: tokens)
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      asset,
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      errorBuilder: (_, _, _) =>
                          _KindFallback(kind: kind, tokens: tokens),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            tokens.pageBackground.withValues(alpha: 0),
                            tokens.pageBackground.withValues(alpha: 0.08),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Selector horizontal de dibujos.
class VehicleArtPicker extends StatelessWidget {
  const VehicleArtPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.kind = 'auto',
  });

  final String value;
  final String kind;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final options = kind == 'moto'
        ? const ['moto']
        : vehicleArtKeys.where((k) => k != 'moto').toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Dibujo del vehículo',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: tokens.text,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: options.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final key = options[i];
              final selected = normalizeArtKey(value, kind: kind) == key;
              return InkWell(
                onTap: () => onChanged(key),
                borderRadius: BorderRadius.circular(16),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 128,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected ? tokens.accent : tokens.cardBorder,
                      width: selected ? 2 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: GarajeVehicleArt(
                          artKey: key,
                          kind: kind == 'moto' ? 'moto' : 'auto',
                          height: 56,
                          compact: true,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                        child: Text(
                          vehicleArtLabel(key),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected ? tokens.accent : tokens.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _KindFallback extends StatelessWidget {
  const _KindFallback({required this.kind, required this.tokens});
  final String kind;
  final AppTokens tokens;

  @override
  Widget build(BuildContext context) {
    final icon = switch (kind) {
      'moto' => Icons.two_wheeler_rounded,
      'camioneta' => Icons.airport_shuttle_rounded,
      'suv' => Icons.directions_car_filled_rounded,
      'otro' => Icons.directions_car_filled_rounded,
      _ => Icons.directions_car_rounded,
    };
    return Center(
      child: Icon(icon, size: 64, color: tokens.accent.withValues(alpha: 0.85)),
    );
  }
}
