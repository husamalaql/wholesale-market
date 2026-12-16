import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_text_sizes.dart';

/// يجمع جميع قياسات وألوان وتنسيقات نافذة الرسائل وأجزائها.
class AppDialogStyles {
  AppDialogStyles._();

  static const EdgeInsets panelPadding = EdgeInsets.all(12);
  static const double panelRadius = 14;
  static const double maxWidth = 390;
  static const double horizontalInset = 18;
  static const double maxMessageHeightFactor = 0.65;
  static const double blurSigma = 5;
  static const double dialogElevation = 0;
  static const double titleMessageGap = 11;
  static const double sectionGap = 5;
  static const double actionColumnGap = 5;
  static const double actionHeight = 51;
  static const EdgeInsets actionTextPadding =
      EdgeInsets.symmetric(horizontal: 4);

  static const Color transparent = Colors.transparent;
  static const Color barrier = Color(0x7A081222);
  static const Color confirmForeground = AppColors.white;
  static const Color cancelBackground = Color(0xFFedf1f6);
  static const Color cancelForeground = Color(0xFF536176);
  static const Color warningAction = Color(0xFFb77912);
  static const Color dangerAction = Color(0xFFbd3549);

  static BoxDecoration get panelDecoration => BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: const Color(0xFFdce4ee)),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(panelRadius),
        ),
      );

  static BorderRadius get singleActionRadius => const BorderRadius.vertical(
        bottom: Radius.circular(panelRadius),
      );

  static BorderRadius get confirmActionRadius => const BorderRadius.only(
        bottomRight: Radius.circular(panelRadius),
      );

  static BorderRadius get cancelActionRadius => const BorderRadius.only(
        bottomLeft: Radius.circular(panelRadius),
      );


  // تنسيقات نافذة الاختيار المشتركة لقوائم ComboBox وجداول الاختيار.
  static const double selectionMaxHeightFactor = 0.60;
  static const double selectionHorizontalInset = 8;
  static const double selectionVerticalInset = 12;
  static const double selectionSearchGap = 5;
  static const double selectionCloseHeight = 48;
  static const EdgeInsets selectionPanelPadding = EdgeInsets.all(5);
  static const Color selectionPanelBackground = Color(0xFFF1F6F3);
  static const Color selectionTableBorder = Color(0xFF2E7D32);
  static const Color selectionCloseBackground = Color(0xFFbd3549);
  static const Color selectionCloseForeground = Colors.white;
  static const double selectionTableBorderWidth = 1.8;
  static const double selectionTableRadius = 12;
  static const double selectionPanelRadius = 12;

  static BoxDecoration get selectionPanelDecoration => BoxDecoration(
        color: selectionPanelBackground,
        borderRadius: BorderRadius.circular(selectionPanelRadius),
      );

  static TextStyle get title => const TextStyle(
        color: Color(0xFF1d2b42),
        fontSize: AppTextSizes.dialogTitle,
        fontWeight: FontWeight.w800,
      );

  static TextStyle get body => const TextStyle(
        color: Color(0xFF4c5c72),
        fontSize: AppTextSizes.dialogBody,
        fontWeight: FontWeight.w600,
        height: 1.85,
      );

  static TextStyle actionText(Color foregroundColor) => TextStyle(
        color: foregroundColor,
        fontSize: AppTextSizes.dialogButton,
        fontWeight: FontWeight.w800,
      );
}
