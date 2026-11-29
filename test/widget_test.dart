import 'package:flutter_test/flutter_test.dart';
import 'package:malaab_al_dawr/main.dart';

void main() {
  testWidgets('تعرض الشاشة الرئيسية اسم ملعب الدور', (tester) async {
    await tester.pumpWidget(const MalaabAlDawrApp());
    await tester.pump();

    expect(find.text('ملعب الدور'), findsOneWidget);
  });
}
