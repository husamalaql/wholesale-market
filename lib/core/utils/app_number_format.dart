import 'package:flutter/services.dart';

/// ينسق القيم المالية بفواصل الآلاف ويعرض حتى منزلتين عشريتين عند الحاجة.
class AppNumberFormat {
  AppNumberFormat._();

  static double? parse(Object? value) =>
      double.tryParse((value ?? '').toString().replaceAll(',', '').trim());

  static String format(Object? value) {
    final number = parse(value);
    if (number == null) return value?.toString() ?? '—';

    final fixed = number.toStringAsFixed(2);
    final trimmed = fixed
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
    final parts = trimmed.split('.');
    final grouped = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return parts.length == 1 ? grouped : '$grouped.${parts[1]}';
  }
}

/// يضيف فواصل الآلاف أثناء الكتابة ويقيد الجزء العشري برقمين.
class ThousandsDecimalInputFormatter extends TextInputFormatter {
  String _sanitize(String value) {
    final result = StringBuffer();
    var hasDecimal = false;
    var decimalDigits = 0;
    var hasIntegerDigit = false;

    for (final rune in value.runes) {
      final character = String.fromCharCode(rune);
      if (RegExp(r'^[0-9]$').hasMatch(character)) {
        if (!hasDecimal || decimalDigits < 2) {
          result.write(character);
          if (hasDecimal) {
            decimalDigits++;
          } else {
            hasIntegerDigit = true;
          }
        }
      } else if (character == '.' && !hasDecimal) {
        if (!hasIntegerDigit) result.write('0');
        result.write('.');
        hasDecimal = true;
      }
    }
    return result.toString();
  }

  String _group(String value) {
    final parts = value.split('.');
    final integer = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return parts.length == 1 ? integer : '$integer.${parts[1]}';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cursor = newValue.selection.isValid
        ? newValue.selection.extentOffset.clamp(0, newValue.text.length).toInt()
        : newValue.text.length;
    final beforeCursor = _sanitize(
      newValue.text.substring(0, cursor).replaceAll(',', ''),
    );
    final sanitized = _sanitize(newValue.text.replaceAll(',', ''));
    final formatted = _group(sanitized);

    var offset = 0;
    var consumed = 0;
    while (offset < formatted.length && consumed < beforeCursor.length) {
      if (formatted[offset] != ',') consumed++;
      offset++;
    }
    if (offset < formatted.length && formatted[offset] == ',') offset++;

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
      composing: TextRange.empty,
    );
  }
}
