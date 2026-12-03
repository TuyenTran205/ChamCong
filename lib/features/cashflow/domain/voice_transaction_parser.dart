import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';

class ParsedVoiceTransaction {
  final TransactionType type;
  final int? amount;
  final String title;
  final String categoryId;
  final bool isWorkRelated;

  const ParsedVoiceTransaction({
    required this.type,
    required this.amount,
    required this.title,
    required this.categoryId,
    required this.isWorkRelated,
  });
}

class VoiceTransactionParser {
  static ParsedVoiceTransaction parse(String rawTranscript) {
    final trimmed = rawTranscript.trim();
    final lower = trimmed.toLowerCase();

    final type = _detectType(lower);
    final isWorkRelated = _containsAny(lower, [
      'đi làm',
      'công ty',
      'văn phòng',
      'cty',
    ]);
    final extracted = _extractAmount(lower);
    final categoryId = _detectCategory(lower, type);
    final cleanTitle = _cleanTitle(trimmed, extracted.matchedSpan, type);

    return ParsedVoiceTransaction(
      type: type,
      amount: extracted.amount,
      title: cleanTitle,
      categoryId: categoryId,
      isWorkRelated: type == TransactionType.expense ? isWorkRelated : false,
    );
  }

  static TransactionType _detectType(String lower) {
    if (_containsAny(lower, ['tiết kiệm', 'để dành', 'cất quỹ', 'gửi tiết kiệm'])) {
      return TransactionType.savingsTransfer;
    }
    if (_containsAny(lower, ['nhận lương', 'lương', 'thu nhập', 'thu ', 'bán ', 'thưởng', 'hoàn tiền', 'được cho'])) {
      return TransactionType.income;
    }
    return TransactionType.expense;
  }

  static String _detectCategory(String lower, TransactionType type) {
    if (type == TransactionType.savingsTransfer) return 'cat_sav_fund';
    if (type == TransactionType.income) {
      return _containsAny(lower, ['lương', 'công']) ? 'cat_inc_salary' : 'cat_inc_extra';
    }
    if (_containsAny(lower, ['cà phê', 'cafe', 'coffee', 'trà sữa', 'nước ép', 'sinh tố'])) {
      return 'cat_flex_coffee';
    }
    if (_containsAny(lower, ['cơm', 'ăn', 'phở', 'bún', 'bánh mì', 'trưa', 'tối', 'sáng', 'đồ ăn'])) {
      return 'cat_daily_food';
    }
    if (_containsAny(lower, ['xăng', 'đổ xăng', 'grab', 'be ', 'taxi', 'xe buýt', 'bus', 'gửi xe'])) {
      return 'cat_daily_commute';
    }
    if (_containsAny(lower, ['internet', 'wifi', 'mạng'])) return 'cat_fixed_net';
    if (_containsAny(lower, ['4g', 'điện thoại', 'nạp thẻ'])) return 'cat_fixed_mobile';
    if (_containsAny(lower, ['nhà trọ', 'tiền nhà', 'phòng trọ'])) return 'cat_fixed_rent';
    if (_containsAny(lower, ['điện', 'tiền điện', 'nước'])) return 'cat_fixed_util';
    if (_containsAny(lower, ['thuốc', 'y tế', 'khám', 'bệnh', 'siêu thị'])) return 'cat_daily_health';
    if (_containsAny(lower, ['xem phim', 'giải trí', 'nhậu', 'bạn bè', 'game'])) return 'cat_flex_fun';
    if (_containsAny(lower, ['mua', 'tai nghe', 'áo', 'quần', 'giày', 'sạc', 'dây', 'phụ kiện'])) {
      return 'cat_flex_shop';
    }
    return 'cat_flex_other';
  }

  static ({int? amount, String? matchedSpan}) _extractAmount(String lower) {
    // 1. Compound "X triệu Y" (e.g. "1 triệu 5", "2tr5", "1 triệu rưỡi")
    final compoundMillion = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(?:triệu|tr)\s*(?:(rưỡi)|(\d{1,3}))?',
    ).firstMatch(lower);
    if (compoundMillion != null) {
      final major = double.tryParse(compoundMillion.group(1)!.replaceAll(',', '.')) ?? 0;
      var total = (major * 1000000).round();
      if (compoundMillion.group(2) != null) {
        total += 500000;
      } else if (compoundMillion.group(3) != null) {
        final tail = compoundMillion.group(3)!;
        final tailNum = int.tryParse(tail) ?? 0;
        if (tail.length == 1) {
          total += tailNum * 100000;
        } else if (tail.length == 2) {
          total += tailNum * 10000;
        } else {
          total += tailNum * 1000;
        }
      }
      return (amount: total, matchedSpan: compoundMillion.group(0));
    }

    // 2. Thousands ("45k", "45 nghìn", "45 ngàn", "45.5k")
    final thousandMatch = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(?:k|nghìn|ngàn)\b',
    ).firstMatch(lower);
    if (thousandMatch != null) {
      final numVal = double.tryParse(thousandMatch.group(1)!.replaceAll(',', '.')) ?? 0;
      return (amount: (numVal * 1000).round(), matchedSpan: thousandMatch.group(0));
    }

    // 3. Hundreds ("5 trăm")
    final hundredMatch = RegExp(r'(\d+)\s*trăm\b').firstMatch(lower);
    if (hundredMatch != null) {
      final numVal = int.tryParse(hundredMatch.group(1)!) ?? 0;
      return (amount: numVal * 100000, matchedSpan: hundredMatch.group(0));
    }

    // 4. Plain digits with optional dot/comma separators (e.g. "45.000", "45000")
    final plainMatch = RegExp(r'\b(\d{1,3}(?:[.,]\d{3})+|\d{4,9})\b').firstMatch(lower);
    if (plainMatch != null) {
      final digits = plainMatch.group(1)!.replaceAll('.', '').replaceAll(',', '');
      final val = int.tryParse(digits);
      if (val != null && val > 0) {
        return (amount: val, matchedSpan: plainMatch.group(0));
      }
    }

    return (amount: null, matchedSpan: null);
  }

  static String _cleanTitle(String raw, String? matchedSpan, TransactionType type) {
    var result = raw;
    if (matchedSpan != null && matchedSpan.isNotEmpty) {
      final idx = result.toLowerCase().indexOf(matchedSpan.toLowerCase());
      if (idx >= 0) {
        result = result.replaceRange(idx, idx + matchedSpan.length, '');
      }
    }
    result = result
        .replaceAll(RegExp(r'\b(đồng|vnd|đ|hết|mất|giá|khoảng|tầm)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (result.isEmpty) {
      return switch (type) {
        TransactionType.income => 'Khoản thu mới',
        TransactionType.savingsTransfer => 'Trích tiết kiệm',
        TransactionType.expense => 'Khoản chi mới',
      };
    }
    return result[0].toUpperCase() + result.substring(1);
  }

  static bool _containsAny(String source, List<String> keywords) {
    return keywords.any((k) => source.contains(k));
  }
}
