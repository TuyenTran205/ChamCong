import 'dart:math' as math;

import 'package:cham_cong/core/database/app_database.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:uuid/uuid.dart';

class LocalCashflowRepository implements ICashflowRepository {
  final AppDatabase _database;
  final Uuid _uuid = const Uuid();

  LocalCashflowRepository(this._database);

  @override
  Stream<List<CategoryItem>> watchCategories() async* {
    yield await _fetchCategories();
    await for (final _ in _database.changes) {
      yield await _fetchCategories();
    }
  }

  Future<List<CategoryItem>> _fetchCategories() async {
    final rows = await _database.db.query(
      'categories',
      where: 'deleted_at IS NULL',
      orderBy: 'sort_order ASC',
    );
    return rows.map(_mapCategory).toList();
  }

  @override
  Stream<List<CashTransaction>> watchTransactionsForCycle(String cycleId) async* {
    yield await _fetchTransactions(cycleId);
    await for (final _ in _database.changes) {
      yield await _fetchTransactions(cycleId);
    }
  }

  Future<List<CashTransaction>> _fetchTransactions(String cycleId) async {
    final rows = await _database.db.query(
      'transactions',
      where: 'cycle_id = ? AND deleted_at IS NULL',
      whereArgs: [cycleId],
      orderBy: 'occurred_at DESC, created_at DESC',
    );
    return rows.map(_mapTransaction).toList();
  }

  @override
  Stream<List<RecurringFixedRecord>> watchFixedRecordsForCycle(String cycleId) async* {
    yield await _fetchFixedRecords(cycleId);
    await for (final _ in _database.changes) {
      yield await _fetchFixedRecords(cycleId);
    }
  }

  Future<List<RecurringFixedRecord>> _fetchFixedRecords(String cycleId) async {
    final rows = await _database.db.query(
      'recurring_fixed_records',
      where: 'cycle_id = ? AND deleted_at IS NULL',
      whereArgs: [cycleId],
      orderBy: 'due_day ASC, title ASC',
    );
    return rows.map(_mapFixedRecord).toList();
  }

  @override
  Stream<List<MonthlyCashflowPoint>> watchMonthlyTrends({
    required DateTime anchorMonth,
    int months = 6,
  }) async* {
    yield await _fetchMonthlyTrends(anchorMonth, months);
    await for (final _ in _database.changes) {
      yield await _fetchMonthlyTrends(anchorMonth, months);
    }
  }

  Future<List<MonthlyCashflowPoint>> _fetchMonthlyTrends(
    DateTime anchorMonth,
    int months,
  ) async {
    final settingsRows = await _database.db.query(
      'app_settings',
      where: 'id = ?',
      whereArgs: ['default'],
      limit: 1,
    );
    final payNextMonth = settingsRows.isEmpty
        ? true
        : (((settingsRows.first['salary_pay_next_month'] as int?) ?? 1) == 1);

    final cyclesRows = await _database.db.query(
      'work_cycles',
      where: 'deleted_at IS NULL',
    );
    final txRows = await _database.db.query(
      'transactions',
      where: 'deleted_at IS NULL',
    );
    final logRows = await _database.db.query(
      'attendance_logs',
      where: 'deleted_at IS NULL',
    );

    Map<String, Object?>? findCycleRow(DateTime m) {
      for (final c in cyclesRows) {
        final s = DateTime.parse(c['start_date'] as String);
        if (s.year == m.year && s.month == m.month) return c;
      }
      return null;
    }

    int salaryFromCycleRow(Map<String, Object?> cycleRow, DateTime m) {
      final isSettled = ((cycleRow['is_salary_settled'] as int?) ?? 0) == 1;
      if (isSettled) {
        return (cycleRow['settled_amount'] as int?) ?? 0;
      }
      final cycleId = cycleRow['id'] as String;
      final monthPrefix =
          '${m.year.toString().padLeft(4, '0')}-${m.month.toString().padLeft(2, '0')}-';
      final seenDates = <String>{};
      var workedDays = 0.0;
      for (final l in logRows) {
        if (l['cycle_id'] != cycleId) continue;
        final workDate = (l['work_date'] as String?) ?? '';
        if (!workDate.startsWith(monthPrefix)) continue;
        if (!seenDates.add(workDate)) continue;
        if (l['session_type'] == 'planned' || l['verify_status'] == 'planned') continue;
        workedDays += (l['day_value'] as num).toDouble();
      }
      if (workedDays <= 0) return 0;
      final targetDays = (cycleRow['target_days'] as num).toDouble();
      final baseSalary = cycleRow['base_salary'] as int;
      final allowance = (cycleRow['allowance'] as int?) ?? 0;
      final workMode = cycleRow['work_mode'] as String;
      final excessRule = (cycleRow['excess_rule'] as String?) ?? 'unitPrice';
      final pkg = baseSalary + (workMode == 'official' ? allowance : 0);
      if (targetDays <= 0) return 0;
      final effectiveDays = excessRule == 'fixedCap' ? math.min(workedDays, targetDays) : workedDays;
      return ((pkg / targetDays).round() * effectiveDays).round();
    }

    final result = <MonthlyCashflowPoint>[];
    for (var i = months - 1; i >= 0; i--) {
      final mDate = DateTime(anchorMonth.year, anchorMonth.month - i, 1);
      final cycleRow = findCycleRow(mDate);

      var extraIncome = 0;
      var settlementTxIncome = 0;
      var expense = 0;
      var savings = 0;

      if (cycleRow != null) {
        final cycleId = cycleRow['id'] as String;
        for (final tx in txRows.where((t) => t['cycle_id'] == cycleId)) {
          final type = tx['type'] as String;
          final source = (tx['source'] as String?) ?? 'manual';
          final amount = tx['amount'] as int;
          if (type == 'income') {
            if (source == 'salarySettlement') {
              settlementTxIncome += amount;
            } else {
              extraIncome += amount;
            }
          } else if (type == 'expense') {
            expense += amount;
          } else if (type == 'savingsTransfer') {
            savings += amount;
          }
        }
      }

      var salaryIncome = 0;
      if (payNextMonth) {
        if (settlementTxIncome > 0) {
          salaryIncome = settlementTxIncome;
        } else {
          final prevDate = DateTime(mDate.year, mDate.month - 1, 1);
          final prevCycleRow = findCycleRow(prevDate);
          if (prevCycleRow != null) {
            salaryIncome = salaryFromCycleRow(prevCycleRow, prevDate);
          }
        }
      } else {
        if (settlementTxIncome > 0) {
          salaryIncome = settlementTxIncome;
        } else if (cycleRow != null) {
          salaryIncome = salaryFromCycleRow(cycleRow, mDate);
        }
      }

      result.add(
        MonthlyCashflowPoint(
          year: mDate.year,
          month: mDate.month,
          label: 'T${mDate.month}',
          totalIncome: extraIncome + salaryIncome,
          totalExpense: expense,
          totalSavings: savings,
        ),
      );
    }
    return result;
  }

  @override
  Future<void> addTransaction({
    required String cycleId,
    required String categoryId,
    required TransactionType type,
    required int amount,
    required String title,
    String note = '',
    DateTime? occurredAt,
    bool isWorkRelated = false,
    TransactionSource source = TransactionSource.manual,
  }) async {
    final now = DateTime.now();
    final nowUtcIso = now.toUtc().toIso8601String();
    await _database.db.insert('transactions', {
      'id': _uuid.v4(),
      'cycle_id': cycleId,
      'category_id': categoryId,
      'type': type.name,
      'amount': amount,
      'title': title,
      'note': note,
      'occurred_at': (occurredAt ?? now).toIso8601String(),
      'is_work_related': isWorkRelated ? 1 : 0,
      'source': source.name,
      'created_at': nowUtcIso,
      'updated_at': nowUtcIso,
      'sync_status': 'pending',
    });
    _database.notifyChanged();
  }

  @override
  Future<void> updateTransaction(CashTransaction transaction) async {
    final nowUtcIso = DateTime.now().toUtc().toIso8601String();
    await _database.db.update(
      'transactions',
      {
        'category_id': transaction.categoryId,
        'type': transaction.type.name,
        'amount': transaction.amount,
        'title': transaction.title,
        'note': transaction.note,
        'occurred_at': transaction.occurredAt.toIso8601String(),
        'is_work_related': transaction.isWorkRelated ? 1 : 0,
        'updated_at': nowUtcIso,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [transaction.id],
    );
    _database.notifyChanged();
  }

  @override
  Future<void> deleteTransaction(String transactionId) async {
    final nowUtcIso = DateTime.now().toUtc().toIso8601String();
    await _database.db.update(
      'transactions',
      {
        'deleted_at': nowUtcIso,
        'updated_at': nowUtcIso,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [transactionId],
    );
    _database.notifyChanged();
  }

  @override
  Future<void> toggleFixedRecordPaid(RecurringFixedRecord record, bool isPaid) async {
    final now = DateTime.now();
    final nowUtcIso = now.toUtc().toIso8601String();

    await _database.db.transaction((txn) async {
      if (isPaid) {
        final txId = record.paidTransactionId ?? _uuid.v4();
        if (record.paidTransactionId == null) {
          await txn.insert('transactions', {
            'id': txId,
            'cycle_id': record.cycleId,
            'category_id': record.categoryId,
            'type': TransactionType.expense.name,
            'amount': record.amount,
            'title': record.title,
            'note': 'Thanh toán khoản cố định hàng tháng',
            'occurred_at': now.toIso8601String(),
            'is_work_related': 0,
            'source': TransactionSource.fixedBill.name,
            'created_at': nowUtcIso,
            'updated_at': nowUtcIso,
            'sync_status': 'pending',
          });
        }
        await txn.update(
          'recurring_fixed_records',
          {
            'is_paid': 1,
            'paid_transaction_id': txId,
            'updated_at': nowUtcIso,
            'sync_status': 'pending',
          },
          where: 'id = ?',
          whereArgs: [record.id],
        );
      } else {
        if (record.paidTransactionId != null) {
          await txn.update(
            'transactions',
            {
              'deleted_at': nowUtcIso,
              'updated_at': nowUtcIso,
              'sync_status': 'pending',
            },
            where: 'id = ?',
            whereArgs: [record.paidTransactionId],
          );
        }
        await txn.update(
          'recurring_fixed_records',
          {
            'is_paid': 0,
            'paid_transaction_id': null,
            'updated_at': nowUtcIso,
            'sync_status': 'pending',
          },
          where: 'id = ?',
          whereArgs: [record.id],
        );
      }
    });
    _database.notifyChanged();
  }

  @override
  Future<void> addRecurringFixedTemplate({
    required String cycleId,
    required String title,
    required int amount,
    required String categoryId,
    int dueDay = 5,
  }) async {
    final nowUtcIso = DateTime.now().toUtc().toIso8601String();
    final templateId = _uuid.v4();
    await _database.db.transaction((txn) async {
      await txn.insert('recurring_fixed_templates', {
        'id': templateId,
        'title': title,
        'default_amount': amount,
        'category_id': categoryId,
        'due_day': dueDay,
        'is_active': 1,
        'created_at': nowUtcIso,
        'updated_at': nowUtcIso,
        'sync_status': 'pending',
      });
      await txn.insert('recurring_fixed_records', {
        'id': _uuid.v4(),
        'cycle_id': cycleId,
        'template_id': templateId,
        'title': title,
        'amount': amount,
        'category_id': categoryId,
        'due_day': dueDay,
        'is_paid': 0,
        'paid_transaction_id': null,
        'created_at': nowUtcIso,
        'updated_at': nowUtcIso,
        'sync_status': 'pending',
      });
    });
    _database.notifyChanged();
  }

  @override
  Future<void> updateRecurringFixedRecord({
    required RecurringFixedRecord record,
    required String title,
    required int amount,
    required String categoryId,
  }) async {
    final nowUtcIso = DateTime.now().toUtc().toIso8601String();
    await _database.db.transaction((txn) async {
      await txn.update(
        'recurring_fixed_records',
        {
          'title': title,
          'amount': amount,
          'category_id': categoryId,
          'updated_at': nowUtcIso,
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [record.id],
      );
      await txn.update(
        'recurring_fixed_templates',
        {
          'title': title,
          'default_amount': amount,
          'category_id': categoryId,
          'updated_at': nowUtcIso,
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [record.templateId],
      );
      if (record.isPaid && record.paidTransactionId != null) {
        await txn.update(
          'transactions',
          {
            'title': title,
            'amount': amount,
            'category_id': categoryId,
            'updated_at': nowUtcIso,
            'sync_status': 'pending',
          },
          where: 'id = ?',
          whereArgs: [record.paidTransactionId],
        );
      }
    });
    _database.notifyChanged();
  }

  @override
  Future<void> deleteRecurringFixedRecord(String recordId) async {
    final nowUtcIso = DateTime.now().toUtc().toIso8601String();
    await _database.db.transaction((txn) async {
      final rows = await txn.query(
        'recurring_fixed_records',
        where: 'id = ?',
        whereArgs: [recordId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final templateId = rows.first['template_id'] as String;
      final paidTxId = rows.first['paid_transaction_id'] as String?;
      if (paidTxId != null) {
        await txn.update(
          'transactions',
          {
            'deleted_at': nowUtcIso,
            'updated_at': nowUtcIso,
            'sync_status': 'pending',
          },
          where: 'id = ?',
          whereArgs: [paidTxId],
        );
      }
      await txn.update(
        'recurring_fixed_records',
        {
          'deleted_at': nowUtcIso,
          'updated_at': nowUtcIso,
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [recordId],
      );
      await txn.update(
        'recurring_fixed_templates',
        {
          'is_active': 0,
          'deleted_at': nowUtcIso,
          'updated_at': nowUtcIso,
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [templateId],
      );
    });
    _database.notifyChanged();
  }

  CategoryItem _mapCategory(Map<String, Object?> row) {
    return CategoryItem(
      id: row['id'] as String,
      name: row['name'] as String,
      groupType: CategoryGroup.values.byName(row['group_type'] as String),
      iconKey: row['icon_key'] as String,
      sortOrder: (row['sort_order'] as int?) ?? 0,
      isSystem: ((row['is_system'] as int?) ?? 0) == 1,
    );
  }

  CashTransaction _mapTransaction(Map<String, Object?> row) {
    return CashTransaction(
      id: row['id'] as String,
      cycleId: row['cycle_id'] as String,
      categoryId: row['category_id'] as String,
      type: TransactionType.values.byName(row['type'] as String),
      amount: row['amount'] as int,
      title: row['title'] as String,
      note: (row['note'] as String?) ?? '',
      occurredAt: DateTime.parse(row['occurred_at'] as String),
      isWorkRelated: ((row['is_work_related'] as int?) ?? 0) == 1,
      source: TransactionSource.values.byName((row['source'] as String?) ?? 'manual'),
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      deletedAt: row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String) : null,
      syncStatus: SyncStatus.values.byName((row['sync_status'] as String?) ?? 'pending'),
    );
  }

  RecurringFixedRecord _mapFixedRecord(Map<String, Object?> row) {
    return RecurringFixedRecord(
      id: row['id'] as String,
      cycleId: row['cycle_id'] as String,
      templateId: row['template_id'] as String,
      title: row['title'] as String,
      amount: row['amount'] as int,
      categoryId: row['category_id'] as String,
      dueDay: (row['due_day'] as int?) ?? 5,
      isPaid: ((row['is_paid'] as int?) ?? 0) == 1,
      paidTransactionId: row['paid_transaction_id'] as String?,
    );
  }
}
