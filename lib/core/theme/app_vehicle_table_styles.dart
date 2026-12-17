import 'package:flutter/material.dart';

import 'app_styles.dart';
import 'app_text_sizes.dart';

/// يجمع ألوان وأبعاد وخطوط جداول المركبات لتوحيد مظهرها بين التسجيل والسجل.
class AppVehicleTableStyles {
  AppVehicleTableStyles._();

  static const double borderRadius = AppStyles.controlRadius;
  static const double clipRadius = borderRadius - 1.8;
  static const double headerHeight = AppStyles.tableHeaderHeight;
  static const double rowHeight = AppStyles.tableRowHeight;
  static const double horizontalMargin = AppStyles.tableHorizontalMargin;
  static const double columnSpacing = AppStyles.tableColumnSpacing;

  static const Color headerBackground = AppStyles.tableHeaderBackground;
  static const Color headerBottomBorder = AppStyles.tableHeaderBorder;
  static const Color headerCellDivider = AppStyles.tableHeaderDivider;
  static const Color rowBackground = AppStyles.tableRowBackground;
  static const Color alternateRowBackground = AppStyles.tableAlternateRowBackground;
  static const Color rowDivider = AppStyles.tableRowDivider;
  static const Color cellDivider = AppStyles.tableCellDivider;

  static const BorderSide outerBorderSide = AppStyles.tableOuterBorder;
  static const Border outerBorder = Border.fromBorderSide(outerBorderSide);

  static TextStyle get headerText => const TextStyle(
        color: AppStyles.tableText,
        fontSize: AppTextSizes.input,
        fontWeight: FontWeight.w800,
      );

  static TextStyle get cellText => const TextStyle(
        color: AppStyles.tableText,
        fontSize: AppTextSizes.input,
        fontWeight: FontWeight.w600,
      );

  static const TableBorder dataTableBorder = TableBorder(
    horizontalInside: BorderSide(color: rowDivider, width: .6),
    verticalInside: BorderSide(color: cellDivider, width: .7),
  );
}