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

  group('DailyReminderPlanner', () {
    test('schedules daily 09:00 attendance and 19:00 cashflow slots accurately', () {
      final morningSlots = DailyReminderPlanner.nextDailySlots(
        now: DateTime(2026, 12, 12, 8, 30),
      );
      expect(morningSlots[0], DateTime(2026, 12, 12, 9, 0));
      expect(morningSlots[1], DateTime(2026, 12, 12, 19, 0));

      final afternoonSlots = DailyReminderPlanner.nextDailySlots(
        now: DateTime(2026, 12, 12, 10, 0),
      );
      expect(afternoonSlots[0], DateTime(2026, 12, 13, 9, 0));
      expect(afternoonSlots[1], DateTime(2026, 12, 12, 19, 0));

      final nightSlots = DailyReminderPlanner.nextDailySlots(
        now: DateTime(2026, 12, 12, 22, 30),
      );
      expect(nightSlots[0], DateTime(2026, 12, 13, 9, 0));
      expect(nightSlots[1], DateTime(2026, 12, 13, 19, 0));
    });
  });
}
