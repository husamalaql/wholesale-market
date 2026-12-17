import 'package:flutter/material.dart';

import '../../core/theme/app_dialog_styles.dart';
import '../../core/theme/app_input_styles.dart';
import '../../core/theme/app_styles.dart';
import '../../core/theme/app_vehicle_table_styles.dart';
import 'app_svg_icon.dart';

/// يمثل خياراً واحداً في قائمة الاختيار المنبثقة.
class AppSelectionOption {
  const AppSelectionOption({required this.value, required this.label, this.cells = const []});

  final String value;
  final String label;
  final List<String> cells;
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
    this.columnHeaders,
    this.onAdd,
    this.enabled = true,
    this.textStyle = AppInputStyles.inputText,
  });

  final String label;
  final List<AppSelectionOption> options;
  final String? selectedValue;
  final ValueChanged<String?> onChanged;
  final InputDecoration decoration;
  final String? selectedText;
  final List<String>? columnHeaders;
  final Future<String?> Function(BuildContext context)? onAdd;
  final bool enabled;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) {
    final selected = options.where((option) => option.value == selectedValue);
    final display = selectedText ?? (selected.isEmpty ? '' : selected.first.label);
    final promptLabel = label.startsWith('اسم ')
        ? label.substring(4)
        : label.startsWith('رقم ')
            ? label.substring(4)
            : label;
    return InkWell(
      onTap: enabled
          ? () async {
              final value = await AppSelectionDialog.show(
                context: context,
                title: label,
                options: options,
                columnHeaders: columnHeaders,
                onAdd: onAdd,
              );
              if (value != null) onChanged(value);
            }
          : null,
      borderRadius: BorderRadius.circular(AppDialogStyles.panelRadius),
      child: InputDecorator(
        decoration: decoration.copyWith(suffixIcon: null),
        child: Text(
          display.isEmpty ? 'اختر $promptLabel' : display,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textStyle.copyWith(
            color: display.isEmpty ? AppStyles.inputHint : textStyle.color,
          ),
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
    List<String>? columnHeaders,
    Future<String?> Function(BuildContext context)? onAdd,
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
              final filtered = options.where((option) => query.isEmpty ||
                  option.label.toLowerCase().contains(query) ||
                  option.cells.any((cell) => cell.toLowerCase().contains(query))).toList();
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
                                  constraints: const BoxConstraints(
                                    minHeight: AppInputStyles.fieldHeight,
                                    maxHeight: AppInputStyles.fieldHeight,
                                  ),
                                  prefixIcon: const Padding(
                                    padding: EdgeInsets.all(14),
                                    child: AppSvgIcon(name: 'search', size: 20),
                                  ),
                                ),
                                style: AppInputStyles.inputText,
                              ),
                            ),
                            const SizedBox(width: AppDialogStyles.selectionSearchGap),
                            if (onAdd != null) ...[
                              ElevatedButton(
                                onPressed: () async {
                                  final value = await onAdd(dialogContext);
                                  if (value != null && dialogContext.mounted) {
                                    Navigator.of(dialogContext).pop(value);
                                  }
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF16834A),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  minimumSize: const Size(0, AppDialogStyles.selectionCloseHeight),
                                  maximumSize: const Size(double.infinity, AppDialogStyles.selectionCloseHeight),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: const Text('إضافة'),
                              ),
                              const SizedBox(width: AppDialogStyles.selectionSearchGap),
                            ],
                            ElevatedButton(
                              onPressed: () => Navigator.of(dialogContext).pop(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppDialogStyles.selectionCloseBackground,
                                foregroundColor: AppDialogStyles.selectionCloseForeground,
                                elevation: 0,
                                minimumSize: const Size(0, AppDialogStyles.selectionCloseHeight),
                                maximumSize: const Size(double.infinity, AppDialogStyles.selectionCloseHeight),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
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
                                            columns: (columnHeaders ?? [title]).map((header) => DataColumn(label: Text(header))).toList(),
                                            rows: filtered.asMap().entries.map((entry) => DataRow(
                                              color: WidgetStatePropertyAll(
                                                entry.key.isEven
                                                    ? AppVehicleTableStyles.rowBackground
                                                    : AppVehicleTableStyles.alternateRowBackground,
                                              ),
                                              onSelectChanged: (_) =>
                                                  Navigator.of(dialogContext).pop(entry.value.value),
                                              cells: (entry.value.cells.isEmpty
                                                  ? [entry.value.label]
                                                  : entry.value.cells).map((cell) => DataCell(Text(
                                                cell,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ))).toList(),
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
