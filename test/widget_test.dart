import 'package:cham_cong/core/database/app_database.dart';
import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/services/notification_service.dart';
import 'package:cham_cong/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _pumpRealAsync(WidgetTester tester, {int ticks = 6}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets(
      'shows Liquid Glass Intro on first launch, enters MainShell, and switches tabs + dark theme',
      (WidgetTester tester) async {
    late AppDatabase db;
    await tester.runAsync(() async {
      db = await AppDatabase.openInMemory();
    });
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(() => db.close());
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          notificationServiceProvider.overrideWithValue(NoopNotificationService()),
        ],
        child: const TimekeepingApp(),
      ),
    );
    await _pumpRealAsync(tester, ticks: 10);

    // Liquid Glass Intro appears on first launch
    expect(find.text('Timekeeping'), findsOneWidget);
    expect(find.text('Bỏ qua'), findsOneWidget);

    await tester.tap(find.text('Bỏ qua'));
    await _pumpRealAsync(tester, ticks: 24);

    // Overview screen loads default 10-day 3tr CTV config & clear remaining budget label
    expect(find.text('Tổng quan'), findsWidgets);
    expect(find.textContaining('3.000.000 đ'), findsWidgets);
    expect(find.text('Còn được tiêu hàng ngày'), findsOneWidget);
    expect(find.textContaining('Còn tiêu tháng này:'), findsOneWidget);

    // Navigate to Chấm công: verify primary action button is visible and hittable without scrolling
    await tester.tap(find.text('Chấm công').last);
    await _pumpRealAsync(tester, ticks: 4);
    expect(find.text('Xuất CSV'), findsOneWidget);
    expect(find.text('Ghi công ngày này').hitTestable(), findsOneWidget);

    // Navigate to Dòng tiền: Fixed Bills & Ledger visible right at top without scrolling past charts
    await tester.tap(find.text('Dòng tiền').last);
    await _pumpRealAsync(tester, ticks: 4);
    expect(find.text('Ghi bằng giọng nói'), findsOneWidget);
    expect(find.text('Khoản cố định tháng').hitTestable(), findsOneWidget);
    expect(find.text('Sổ thu – chi tháng').hitTestable(), findsOneWidget);

    // Scroll down slightly to confirm charts render below the ledger
    await tester.drag(find.byType(ListView).last, const Offset(0, -320));
    await _pumpRealAsync(tester, ticks: 2);
    expect(find.text('Tỷ trọng chi tiêu tháng'), findsOneWidget);
    expect(find.text('Thu – Chi qua các tháng'), findsOneWidget);

    // Swipe left on a seeded fixed bill to verify delete confirmation dialog
    await tester.ensureVisible(find.byType(Dismissible).first);
    await _pumpRealAsync(tester, ticks: 2);
    await tester.drag(find.byType(Dismissible).first, const Offset(-450, 0));
    await _pumpRealAsync(tester, ticks: 3);
    expect(find.textContaining('Xoá "'), findsOneWidget);
    expect(find.text('Huỷ'), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await _pumpRealAsync(tester, ticks: 3);

    // Navigate to Cài đặt and switch section tab to Giao diện, then pick dark preset
    await tester.tap(find.text('Cài đặt').last);
    await _pumpRealAsync(tester, ticks: 4);
    expect(find.text('Công & Lương'), findsOneWidget);
    expect(find.text('Giao diện'), findsOneWidget);
    expect(find.text('Hệ thống'), findsOneWidget);

    await tester.tap(find.text('Giao diện'));
    await _pumpRealAsync(tester, ticks: 3);
    expect(find.text('Icon & Nền Timekeeping'), findsOneWidget);
    expect(find.text('Bảng màu nền Liquid Glass'), findsOneWidget);

    await tester.ensureVisible(find.text('Đêm Navy Kính'));
    await _pumpRealAsync(tester, ticks: 2);
    await tester.tap(find.text('Đêm Navy Kính'));
    await _pumpRealAsync(tester, ticks: 6);

    final container = ProviderScope.containerOf(tester.element(find.byType(MainShell)));
    expect(container.read(liquidGlassPaletteProvider).isDark, true);
  });
}
