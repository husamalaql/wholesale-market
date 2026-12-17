import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_styles.dart';
import 'app_text_sizes.dart';

/// يجمع جميع قياسات وألوان وتنسيقات نوافذ الرسائل والاختيار.
class AppDialogStyles {
  AppDialogStyles._();

  static const EdgeInsets panelPadding = AppStyles.dialogPadding;
  static const double panelRadius = AppStyles.dialogRadius;
  static const double maxWidth = AppStyles.dialogMaxWidth;
  static const double horizontalInset = AppStyles.dialogHorizontalInset;
  static const double maxMessageHeightFactor = AppStyles.dialogMaxHeightFactor;
  static const double blurSigma = AppStyles.dialogBlur;
  static const double dialogElevation = AppStyles.dialogElevation;
  static const double titleMessageGap = AppStyles.dialogTitleGap;
  static const double sectionGap = AppStyles.dialogSectionGap;
  static const double actionColumnGap = AppStyles.dialogActionGap;
  static const double actionHeight = AppStyles.dialogActionHeight;
  static const EdgeInsets actionTextPadding = AppStyles.dialogActionPadding;

  static const Color transparent = Colors.transparent;
  static const Color barrier = AppStyles.dialogBarrier;
  static const Color confirmForeground = AppColors.white;
  static const Color cancelBackground = AppStyles.dialogCancelBackground;
  static const Color cancelForeground = AppStyles.dialogCancelForeground;
  static const Color warningAction = AppStyles.dialogWarning;
  static const Color dangerAction = AppStyles.dialogDanger;

  static BoxDecoration get panelDecoration => BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: AppStyles.dialogPanelBorder),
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

  static const double selectionMaxHeightFactor = AppStyles.selectionMaxHeightFactor;
  static const double selectionHorizontalInset = AppStyles.selectionHorizontalInset;
  static const double selectionVerticalInset = AppStyles.selectionVerticalInset;
  static const double selectionSearchGap = AppStyles.selectionSearchGap;
  static const double selectionCloseHeight = AppStyles.selectionCloseHeight;
  static const EdgeInsets selectionPanelPadding = AppStyles.selectionPanelPadding;
  static const Color selectionPanelBackground = AppStyles.selectionPanelBackground;
  static const Color selectionTableBorder = AppStyles.selectionTableBorder;
  static const Color selectionCloseBackground = AppStyles.selectionCloseBackground;
  static const Color selectionCloseForeground = AppStyles.selectionCloseForeground;
  static const double selectionTableBorderWidth = AppStyles.selectionTableBorderWidth;
  static const double selectionTableRadius = AppStyles.selectionTableRadius;
  static const double selectionPanelRadius = AppStyles.selectionPanelRadius;

  static BoxDecoration get selectionPanelDecoration => BoxDecoration(
        color: selectionPanelBackground,
        borderRadius: BorderRadius.circular(selectionPanelRadius),
      );

  static TextStyle get title => const TextStyle(
        color: AppStyles.dialogTitleText,
        fontSize: AppTextSizes.dialogTitle,
        fontWeight: FontWeight.w800,
      );

  static TextStyle get body => const TextStyle(
        color: AppStyles.dialogBodyText,
        fontSize: AppTextSizes.dialogBody,
        fontWeight: FontWeight.w600,
        height: AppStyles.dialogBodyLineHeight,
      );

  static TextStyle actionText(Color foregroundColor) => TextStyle(
        color: foregroundColor,
        fontSize: AppTextSizes.dialogButton,
        fontWeight: FontWeight.w800,
      );
}