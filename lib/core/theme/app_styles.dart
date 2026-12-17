import 'package:flutter/material.dart';

/// المصدر المركزي لأحجام الخطوط والألوان والمسافات وأبعاد مكونات الواجهة.
class AppStyles {
  AppStyles._();

  // الخطوط
  static const double fontSize = 18;
  static const double numericPasswordFontSize = fontSize;
  static const double numericPasswordHintFontSize = fontSize;
  static const double numericPasswordLetterSpacing = 8;
  static const TextStyle defaultTextStyle = TextStyle(fontSize: fontSize);
  static const TextTheme textTheme = TextTheme(
    displayLarge: defaultTextStyle, displayMedium: defaultTextStyle,
    displaySmall: defaultTextStyle, headlineLarge: defaultTextStyle,
    headlineMedium: defaultTextStyle, headlineSmall: defaultTextStyle,
    titleLarge: defaultTextStyle, titleMedium: defaultTextStyle,
    titleSmall: defaultTextStyle, bodyLarge: defaultTextStyle,
    bodyMedium: defaultTextStyle, bodySmall: defaultTextStyle,
    labelLarge: defaultTextStyle, labelMedium: defaultTextStyle,
    labelSmall: defaultTextStyle,
  );
  static const FontWeight regularWeight = FontWeight.w400;
  static const FontWeight mediumWeight = FontWeight.w600;
  static const FontWeight boldWeight = FontWeight.w800;

  // الألوان
  static const Color pageBackground = Color(0xFFF7F8F7);
  static const Color primary = Color(0xFF145C43);
  static const Color primaryPressed = Color(0xFF0D4934);
  static const Color textPrimary = Color(0xFF202824);
  static const Color textSecondary = Color(0xFF68736D);
  static const Color success = Color(0xFF16834A);
  static const Color info = Color(0xFF1769AA);
  static const Color warning = Color(0xFFB66A08);
  static const Color error = Color(0xFFB3261E);
  static const Color neutral = Color(0xFF53615A);
  static const Color white = Colors.white;
  static const Color pageAppBar = Color(0xFF145C43);
  static const Color pageAppBarForeground = Colors.white;
  static const Color dashboardBar = Color(0xFF145C43);
  static const Color dashboardBarIcon = Color(0xFFDDF2E5);
  static const Color drawerItemBackground = Color(0xFFE1F1E5);
  static const Color drawerIcon = Color(0xFF246B49);
  static const Color inputBackground = Color(0xFFF1F4F2);
  static const Color inputBorder = Color(0xFF718178);
  static const Color inputLabel = Color(0xFF8A9690);
  static const Color inputHint = Color(0xFFB8C2BC);
  static const Color exportExcel = Color(0xFFB9E5C7);
  static const Color exportPdf = Color(0xFFFFC6C6);
  static const Color inputText = Color(0xFF111111);
  static const Color authCardBorder = Color(0x52145C43);
  static const Color authCardShadow = Color(0x12000000);
  static const Color dialogPanelBorder = Color(0xFFdce4ee);
  static const Color dialogTitleText = Color(0xFF1d2b42);
  static const Color dialogBodyText = Color(0xFF4c5c72);
  static const Color tableText = Color(0xFF202824);
  static const Color toastShadow = Color(0x22000000);

  // المقاسات العامة
  static const double controlHeight = 56;
  static const double controlRadius = 12;
  static const double controlHorizontalMargin = 2;
  static const double controlVerticalMargin = 4;
  static const EdgeInsets inputPadding =
      EdgeInsets.symmetric(horizontal: 4, vertical: 16);
  static const double inputBorderWidth = 1.45;
  static const double inputFocusBorderWidth = 2.1;
  static const double inputErrorBorderWidth = 1.8;
  static const double buttonBorderWidth = 1.3;
  static const double buttonDisabledOpacity = .35;
  static const double buttonElevation = 0;
  static const double homeButtonHeight = 50;
  static const double authCardShadowBlur = 18;
  static const Offset authCardShadowOffset = Offset(0, 6);
  static const EdgeInsets buttonPadding =
      EdgeInsets.symmetric(horizontal: 4, vertical: 15);

  // النوافذ المنبثقة
  static const EdgeInsets dialogPadding = EdgeInsets.all(12);
  static const double dialogRadius = 14;
  static const double dialogMaxWidth = 390;
  static const double dialogHorizontalInset = 18;
  static const double dialogMaxHeightFactor = 0.65;
  static const double dialogBlur = 5;
  static const double dialogElevation = 0;
  static const double dialogTitleGap = 11;
  static const double dialogSectionGap = 5;
  static const double dialogActionGap = 5;
  static const double dialogActionHeight = 51;
  static const double dialogBodyLineHeight = 1.85;
  static const EdgeInsets dialogActionPadding =
      EdgeInsets.symmetric(horizontal: 4);
  static const Color dialogBarrier = Color(0x7A081222);
  static const Color dialogCancelBackground = Color(0xFFedf1f6);
  static const Color dialogCancelForeground = Color(0xFF536176);
  static const Color dialogWarning = Color(0xFFb77912);
  static const Color dialogDanger = Color(0xFFbd3549);

  // نوافذ الاختيار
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

  // الجداول
  static const double tableHeaderHeight = 40;
  static const double tableRowHeight = 42;
  static const double tableHorizontalMargin = 8;
  static const double tableColumnSpacing = 10;
  static const Color tableHeaderBackground = Color(0xFFE6EEE9);
  static const Color tableHeaderBorder = Color(0xFF82958A);
  static const Color tableHeaderDivider = Color(0xFFCBD7D0);
  static const Color tableRowBackground = Colors.white;
  static const Color tableAlternateRowBackground = Color(0xFFF1F6F4);
  static const Color tableRowDivider = Color(0xFFDCE5DF);
  static const Color tableCellDivider = Color(0xFFE1E7E3);
  static const BorderSide tableOuterBorder =
      BorderSide(color: Color(0xFF64766C), width: 1.8);

  // عناصر إضافية
  static const double segmentedTrackWidth = 42;
  static const double segmentedTrackHeight = 24;
  static const double segmentedThumbSize = 18;
  static const double segmentedLabelGap = 2;
  static const EdgeInsets toastPadding =
      EdgeInsets.symmetric(horizontal: 16, vertical: 13);
  static const double toastRadius = 11;
  static const double toastShadowBlur = 12;
  static const Offset toastShadowOffset = Offset(0, 4);
  static const double avatarRadius = 42;
  static const double authCardPadding = 18;
  static const double authCardRadius = 12;
  static const double authCardTitleGap = 18;
  static const double imagePickerSize = 96;
  static const double imagePickerRadius = 14;
  static const double imagePickerIconSize = 38;
}
