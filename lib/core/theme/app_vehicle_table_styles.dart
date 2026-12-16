import 'package:flutter/material.dart';

import 'app_input_styles.dart';

/// يجمع ألوان وأبعاد وخطوط جداول المركبات لتوحيد مظهرها بين التسجيل والسجل.
class AppVehicleTableStyles {
  AppVehicleTableStyles._();

  static const double borderRadius = AppInputStyles.borderRadius;
  static const double clipRadius = borderRadius - 1.8;
  static const double headerHeight = 40;
  static const double rowHeight = 42;
  static const double horizontalMargin = 8;
  static const double columnSpacing = 10;

  static const Color headerBackground = Color(0xFFE6EEE9);
  static const Color headerBottomBorder = Color(0xFF82958A);
  static const Color headerCellDivider = Color(0xFFCBD7D0);
  static const Color rowBackground = Colors.white;
  static const Color alternateRowBackground = Color(0xFFF1F6F4);
  static const Color rowDivider = Color(0xFFDCE5DF);
  static const Color cellDivider = Color(0xFFE1E7E3);

  static const BorderSide outerBorderSide =
      BorderSide(color: Color(0xFF64766C), width: 1.8);
  static Border get outerBorder => const Border.fromBorderSide(outerBorderSide);

  static TextStyle get headerText => const TextStyle(
        color: Color(0xFF202824),
        fontSize: 14,
        fontWeight: FontWeight.w800,
      );

  static TextStyle get cellText => const TextStyle(
        color: Color(0xFF202824),
        fontSize: 14,
        fontWeight: FontWeight.w600,
      );

  static const TableBorder dataTableBorder = TableBorder(
    horizontalInside: BorderSide(color: rowDivider, width: .6),
    verticalInside: BorderSide(color: cellDivider, width: .7),
  );
}
