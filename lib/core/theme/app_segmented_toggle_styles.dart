import 'package:flutter/material.dart';

import 'app_styles.dart';

/// يوفر المظهر والهوامش الموحدة لمفتاح الاختيار الثنائي.
class AppSegmentedToggleStyles {
  AppSegmentedToggleStyles._();

  /// يعرض المفتاح بأقل حشو وهوامش مع الحفاظ على مساحة لمس مناسبة.
  static Widget build({
    required String label,
    required Color color,
    required bool selected,
    required bool enabled,
    required VoidCallback onTap,
  }) =>
      Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            height: AppStyles.controlHeight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: AppStyles.segmentedTrackWidth,
                  height: AppStyles.segmentedTrackHeight,
                  padding: const EdgeInsets.all(1),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(AppStyles.segmentedTrackHeight),
                  ),
                  child: Align(
                    alignment: selected
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox(width: AppStyles.segmentedThumbSize, height: AppStyles.segmentedThumbSize),
                    ),
                  ),
                ),
                const SizedBox(width: AppStyles.segmentedLabelGap),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: AppStyles.fontSize,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
