import 'package:flutter_test/flutter_test.dart';
import 'package:malaab_al_dawr/main.dart';

void main() {
  test('formats hours with Arabic 12-hour periods', () {
    expect(formatHour(0), '12:00 صباحًا');
    expect(formatHour(11), '11:00 صباحًا');
    expect(formatHour(12), '12:00 مساءً');
    expect(formatHour(23), '11:00 مساءً');
  });

  testWidgets('تعرض الشاشة الرئيسية اسم ملعب البدور السباعي', (tester) async {
    await tester.pumpWidget(const MalaabAlDawrApp());
    await tester.pump();

    expect(find.text('ملعب البدور السباعي'), findsOneWidget);
  });
}
