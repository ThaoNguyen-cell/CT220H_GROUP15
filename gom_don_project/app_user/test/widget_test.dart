import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_user/main.dart';

void main() {
  testWidgets('Smoke test: Khởi chạy GomDonUserApp hiển thị màn hình Đăng nhập không lỗi',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const GomDonUserApp());
    await tester.pumpAndSettle();

    expect(find.text('GomĐơn'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });
}
