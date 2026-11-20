import 'package:flutter/material.dart';

/// Catálogo de iconos para categorías (gastos / ingresos).
class CategoryIconCatalog {
  const CategoryIconCatalog._();

  static const List<IconData> all = [
    Icons.restaurant_rounded,
    Icons.directions_bus_rounded,
    Icons.bolt_rounded,
    Icons.local_hospital_rounded,
    Icons.sports_esports_rounded,
    Icons.school_rounded,
    Icons.home_rounded,
    Icons.shopping_bag_rounded,
    Icons.shopping_cart_rounded,
    Icons.local_cafe_rounded,
    Icons.local_grocery_store_rounded,
    Icons.local_gas_station_rounded,
    Icons.flight_rounded,
    Icons.hotel_rounded,
    Icons.fitness_center_rounded,
    Icons.pets_rounded,
    Icons.child_care_rounded,
    Icons.phone_android_rounded,
    Icons.wifi_rounded,
    Icons.water_drop_rounded,
    Icons.local_laundry_service_rounded,
    Icons.content_cut_rounded,
    Icons.movie_rounded,
    Icons.music_note_rounded,
    Icons.book_rounded,
    Icons.card_giftcard_rounded,
    Icons.volunteer_activism_rounded,
    Icons.account_balance_rounded,
    Icons.credit_card_rounded,
    Icons.savings_rounded,
    Icons.attach_money_rounded,
    Icons.work_rounded,
    Icons.handshake_rounded,
    Icons.trending_up_rounded,
    Icons.storefront_rounded,
    Icons.construction_rounded,
    Icons.car_rental_rounded,
    Icons.two_wheeler_rounded,
    Icons.directions_car_rounded,
    Icons.subway_rounded,
    Icons.local_taxi_rounded,
    Icons.local_pharmacy_rounded,
    Icons.medical_services_rounded,
    Icons.spa_rounded,
    Icons.celebration_rounded,
    Icons.sports_soccer_rounded,
    Icons.sports_basketball_rounded,
    Icons.camera_alt_rounded,
    Icons.laptop_rounded,
    Icons.headphones_rounded,
    Icons.checkroom_rounded,
    Icons.cleaning_services_rounded,
    Icons.handyman_rounded,
    Icons.receipt_long_rounded,
    Icons.percent_rounded,
    Icons.card_membership_rounded,
    Icons.redeem_rounded,
    Icons.favorite_rounded,
    Icons.star_rounded,
    Icons.category_rounded,
    Icons.more_horiz_rounded,
  ];

  static IconData fromCode(int? code) {
    if (code == null) return Icons.category_rounded;
    for (final i in all) {
      if (i.codePoint == code) return i;
    }
    // Solo iconos del catálogo (constantes) para tree-shake en release.
    return Icons.category_rounded;
  }

  /// Icono por defecto según nombre conocido (seed / sin code).
  static IconData forName(String name, {String kind = 'expense'}) {
    final n = name.trim().toLowerCase();
    return switch (n) {
      'alimentación' || 'alimentacion' => Icons.restaurant_rounded,
      'transporte' => Icons.directions_bus_rounded,
      'servicios' => Icons.bolt_rounded,
      'salud' => Icons.local_hospital_rounded,
      'ocio' => Icons.sports_esports_rounded,
      'educación' || 'educacion' => Icons.school_rounded,
      'sueldo' => Icons.work_rounded,
      'otros ingresos' => Icons.attach_money_rounded,
      _ => kind == 'income'
          ? Icons.trending_up_rounded
          : Icons.category_rounded,
    };
  }

  static int codeForName(String name, {String kind = 'expense'}) =>
      forName(name, kind: kind).codePoint;

  static IconData resolve(CategoryIconRef ref) {
    if (ref.iconCode != null) return fromCode(ref.iconCode);
    return forName(ref.name, kind: ref.kind);
  }
}

class CategoryIconRef {
  const CategoryIconRef({
    required this.name,
    required this.kind,
    this.iconCode,
  });

  final String name;
  final String kind;
  final int? iconCode;
}
