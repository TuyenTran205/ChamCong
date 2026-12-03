import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class AppFormatters {
  static final NumberFormat _vnNumber = NumberFormat('#,##0', 'vi_VN');

  /// Formats integer VND amount with dot separators and lowercase `đ` (per UI/UX spec).
  static String formatVnd(
    int amount, {
    bool withUnit = true,
    bool showPlus = false,
  }) {
    final absFormatted = _vnNumber.format(amount.abs()).replaceAll(',', '.');
    final prefix = amount < 0
        ? '-'
        : (showPlus && amount > 0 ? '+' : '');
    return withUnit ? '$prefix$absFormatted đ' : '$prefix$absFormatted';
  }

  static String formatWorkDays(double days) {
    if ((days - days.roundToDouble()).abs() < 0.001) {
      return days.round().toString();
    }
    return days.toStringAsFixed(1).replaceAll('.', ',');
  }

  static String formatDayMonth(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m';
  }

  static String formatFullDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m/${date.year}';
  }

  static String formatDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatTimeHm(DateTime date) {
    final h = date.hour.toString().padLeft(2, '0');
    final m = date.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String weekdayShortVi(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'Thứ 2';
      case DateTime.tuesday:
        return 'Thứ 3';
      case DateTime.wednesday:
        return 'Thứ 4';
      case DateTime.thursday:
        return 'Thứ 5';
      case DateTime.friday:
        return 'Thứ 6';
      case DateTime.saturday:
        return 'Thứ 7';
      case DateTime.sunday:
      default:
        return 'CN';
    }
  }

  /// Computes inclusive [start, end] calendar-month cycle dates from day 1 to last day of month.
  static ({DateTime start, DateTime end, String label}) computeCalendarMonthRange(
    int year,
    int month,
  ) {
    final start = DateTime(year, month, 1);
    final end = DateTime(year, month + 1, 0, 23, 59, 59);
    return (
      start: start,
      end: end,
      label: 'Tháng ${month.toString().padLeft(2, '0')}/$year',
    );
  }

  /// Computes inclusive [start, end] cycle dates for a given [anchor] date and [startDay] (1..28).
  static ({DateTime start, DateTime end, String label}) computeCycleRange(
    DateTime anchor,
    int startDay,
  ) {
    if (startDay <= 1) {
      return computeCalendarMonthRange(anchor.year, anchor.month);
    }
    final clampedStart = startDay.clamp(1, 28);
    late DateTime start;
    late DateTime end;
    if (anchor.day >= clampedStart) {
      start = DateTime(anchor.year, anchor.month, clampedStart);
      end = DateTime(anchor.year, anchor.month + 1, clampedStart - 1, 23, 59, 59);
    } else {
      start = DateTime(anchor.year, anchor.month - 1, clampedStart);
      end = DateTime(anchor.year, anchor.month, clampedStart - 1, 23, 59, 59);
    }
    return (
      start: start,
      end: end,
      label: 'Chu kỳ ${formatDayMonth(start)}–${formatDayMonth(end)}',
    );
  }

  /// Parses integer VND from user input containing dot/comma thousand separators.
  static int? parseVndDigits(String input) {
    final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    return int.tryParse(digits);
  }

  /// Formats integer value for text-field editing with `.` thousand separators.
  static String formatDigitsInput(int amount) {
    return formatVnd(amount, withUnit: false);
  }
}

/// Formats digits as `500.000` / `3.000.000` live while typing in money fields.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final rawDigits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (rawDigits.isEmpty) {
      return const TextEditingValue(text: '');
    }
    final parsed = int.tryParse(rawDigits);
    final formatted =
        parsed != null ? AppFormatters.formatVnd(parsed, withUnit: false) : rawDigits;

    final selectionEnd = newValue.selection.end.clamp(0, newValue.text.length);
    final digitsAfterCursor = newValue.text
        .substring(selectionEnd)
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;

    var newOffset = formatted.length;
    var counted = 0;
    for (var i = formatted.length - 1; i >= 0; i--) {
      if (counted == digitsAfterCursor) {
        newOffset = i + 1;
        break;
      }
      if (formatted[i] != '.') {
        counted++;
      }
      if (counted == digitsAfterCursor && i == 0) {
        newOffset = 0;
      }
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newOffset.clamp(0, formatted.length)),
    );
  }
}
