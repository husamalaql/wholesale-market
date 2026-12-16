import 'package:flutter/material.dart';

import '../../core/theme/app_dialog_styles.dart';
import '../../core/theme/app_input_styles.dart';
import '../../core/theme/app_vehicle_table_styles.dart';
import 'app_svg_icon.dart';

/// يمثل خياراً واحداً في قائمة الاختيار المنبثقة.
class AppSelectionOption {
  const AppSelectionOption({required this.value, required this.label});

  final String value;
  final String label;
}

/// حقل اختيار موحد يعرض الخيارات في نافذة بحث وجدول بدلاً من القائمة المنسدلة.
class AppSelectionField extends StatelessWidget {
  const AppSelectionField({
    super.key,
    required this.label,
    required this.options,
    required this.selectedValue,
    required this.onChanged,
    required this.decoration,
    this.selectedText,
    this.enabled = true,
    this.textStyle = AppInputStyles.inputText,
  });

  final String label;
  final List<AppSelectionOption> options;
  final String? selectedValue;
  final ValueChanged<String?> onChanged;
  final InputDecoration decoration;
  final String? selectedText;
  final bool enabled;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) {
    final selected = options.where((option) => option.value == selectedValue);
    final display = selectedText ?? (selected.isEmpty ? '' : selected.first.label);
    return InkWell(
      onTap: enabled
          ? () async {
              final value = await AppSelectionDialog.show(
                context: context,
                title: label,
                options: options,
              );
              if (value != null) onChanged(value);
            }
          : null,
      borderRadius: BorderRadius.circular(AppDialogStyles.panelRadius),
      child: InputDecorator(
        decoration: decoration.copyWith(
          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
        ),
        child: Text(
          display.isEmpty ? 'اختر' : display,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textStyle,
        ),
      ),
    );
  }
}

/// تعرض خيارات الحقل في نافذة موحدة قابلة للبحث وتعيد قيمة الصف المختار.
class AppSelectionDialog {
  AppSelectionDialog._();

  static Future<String?> show({
    required BuildContext context,
    required String title,
    required List<AppSelectionOption> options,
  }) async {
    final search = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        barrierDismissible: false,
        barrierColor: AppDialogStyles.barrier,
        builder: (dialogContext) {
          final maxHeight = MediaQuery.sizeOf(dialogContext).height *
              AppDialogStyles.selectionMaxHeightFactor;
          return StatefulBuilder(
            builder: (context, setDialogState) {
              final query = search.text.trim().toLowerCase();
              final filtered = options.where((option) =>
                  query.isEmpty || option.label.toLowerCase().contains(query)).toList();
              final rowHeight = AppVehicleTableStyles.headerHeight +
                  AppVehicleTableStyles.rowHeight * filtered.length;
              // يخصم ارتفاع البحث والفواصل والحشو حتى تبقى النافذة ضمن حدها الأقصى.
              final tableHeight = rowHeight.clamp(72.0, maxHeight - 71).toDouble();
              return Dialog(
                backgroundColor: Colors.transparent,
                elevation: AppDialogStyles.dialogElevation,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: AppDialogStyles.selectionHorizontalInset,
                  vertical: AppDialogStyles.selectionVerticalInset,
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Container(
                    width: double.infinity,
                    constraints: BoxConstraints(maxHeight: maxHeight),
                    padding: AppDialogStyles.selectionPanelPadding,
                    decoration: AppDialogStyles.selectionPanelDecoration,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: search,
                                onChanged: (_) => setDialogState(() {}),
                                decoration: AppInputStyles.decoration(label: 'بحث').copyWith(
                                  prefixIcon: const Padding(
                                    padding: EdgeInsets.all(14),
                                    child: AppSvgIcon(name: 'search', size: 20),
                                  ),
                                ),
                                style: AppInputStyles.inputText,
                              ),
                            ),
                            const SizedBox(width: AppDialogStyles.selectionSearchGap),
                            ElevatedButton(
                              onPressed: () => Navigator.of(dialogContext).pop(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppDialogStyles.selectionCloseBackground,
                                foregroundColor: AppDialogStyles.selectionCloseForeground,
                                elevation: 0,
                                minimumSize: const Size(0, AppDialogStyles.selectionCloseHeight),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: const Text('إغلاق'),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppDialogStyles.selectionSearchGap),
                        Container(
                          width: double.infinity,
                          height: tableHeight,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(
                              color: AppDialogStyles.selectionTableBorder,
                              width: AppDialogStyles.selectionTableBorderWidth,
                            ),
                            borderRadius: BorderRadius.circular(
                              AppDialogStyles.selectionTableRadius,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppVehicleTableStyles.clipRadius,
                            ),
                            child: filtered.isEmpty
                                ? const Center(child: Text('لا توجد نتائج'))
                                : LayoutBuilder(
                                    builder: (context, constraints) =>
                                        SingleChildScrollView(
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            minWidth: constraints.maxWidth,
                                          ),
                                          child: DataTable(
                                            showCheckboxColumn: false,
                                            headingRowHeight: AppVehicleTableStyles.headerHeight,
                                            dataRowMinHeight: AppVehicleTableStyles.rowHeight,
                                            dataRowMaxHeight: AppVehicleTableStyles.rowHeight,
                                            horizontalMargin: AppVehicleTableStyles.horizontalMargin,
                                            columnSpacing: AppVehicleTableStyles.columnSpacing,
                                            headingTextStyle: AppVehicleTableStyles.headerText,
                                            dataTextStyle: AppVehicleTableStyles.cellText,
                                            headingRowColor: const WidgetStatePropertyAll(
                                              AppVehicleTableStyles.headerBackground,
                                            ),
                                            dividerThickness: .6,
                                            border: AppVehicleTableStyles.dataTableBorder,
                                            columns: [DataColumn(label: Text(title))],
                                            rows: filtered.asMap().entries.map((entry) => DataRow(
                                              color: WidgetStatePropertyAll(
                                                entry.key.isEven
                                                    ? AppVehicleTableStyles.rowBackground
                                                    : AppVehicleTableStyles.alternateRowBackground,
                                              ),
                                              onSelectChanged: (_) =>
                                                  Navigator.of(dialogContext).pop(entry.value.value),
                                              cells: [DataCell(Text(
                                                entry.value.label,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ))],
                                            )).toList(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      search.dispose();
    }
  }
}
