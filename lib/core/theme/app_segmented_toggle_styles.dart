import 'package:flutter/material.dart';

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
            height: 56,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 24,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(20),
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
                      child: SizedBox(width: 18, height: 18),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 16,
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
