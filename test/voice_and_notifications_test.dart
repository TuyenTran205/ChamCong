import 'dart:math';

import 'package:cham_cong/core/services/notification_service.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:cham_cong/features/cashflow/domain/voice_transaction_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VoiceTransactionParser', () {
    test('parses expense with k suffix, category, and đi làm tag', () {
      final parsed = VoiceTransactionParser.parse('Cà phê sáng 35k đi làm');
      expect(parsed.type, TransactionType.expense);
      expect(parsed.amount, 35000);
      expect(parsed.categoryId, 'cat_flex_coffee');
      expect(parsed.isWorkRelated, true);
    });

    test('parses compound million format and shopping category', () {
      final parsed = VoiceTransactionParser.parse('Mua tai nghe 1 triệu 5');
      expect(parsed.type, TransactionType.expense);
      expect(parsed.amount, 1500000);
      expect(parsed.categoryId, 'cat_flex_shop');
      expect(parsed.title.toLowerCase(), contains('tai nghe'));
    });

    test('parses income and savings utterances', () {
      final salary = VoiceTransactionParser.parse('Nhận lương 3 triệu');
      expect(salary.type, TransactionType.income);
      expect(salary.amount, 3000000);
      expect(salary.categoryId, 'cat_inc_salary');

      final save = VoiceTransactionParser.parse('Tiết kiệm 600 nghìn');
      expect(save.type, TransactionType.savingsTransfer);
      expect(save.amount, 600000);
      expect(save.categoryId, 'cat_sav_fund');
    });
  });

  group('RandomNotificationPlanner', () {
    test('schedules random daily cashflow slots strictly between 06:00 and 23:59', () {
      for (final seed in [1, 42, 999]) {
        final slots = RandomNotificationPlanner.pickRandomCashflowTimes(
          now: DateTime(2026, 12, 3, 5, 30),
          days: 7,
          random: Random(seed),
        );
        expect(slots.length, 7);
        for (final slot in slots) {
          expect(slot.hour, inInclusiveRange(6, 23));
          expect(slot.minute, inInclusiveRange(0, 59));
        }
      }
    });
  });
}
