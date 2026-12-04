import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alfred/screens/investments/investment_summary.dart';

void main() {
  group('InvestmentSummary', () {
    testWidgets('exibe os valores financeiros da carteira', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InvestmentSummary(
              invested: 1000,
              current: 1200,
              result: 200,
              percentage: 20,
              hideValues: false,
            ),
          ),
        ),
      );

      expect(find.text('R\$ 1200,00'), findsOneWidget);
      expect(find.text('R\$ 1000,00'), findsOneWidget);
      expect(find.textContaining('R\$ 200,00'), findsOneWidget);
      expect(find.textContaining('+20.00%'), findsWidgets);
    });

    testWidgets('oculta os valores monetários quando solicitado', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InvestmentSummary(
              invested: 1000,
              current: 1200,
              result: 200,
              percentage: 20,
              hideValues: true,
            ),
          ),
        ),
      );

      expect(find.textContaining('R\$'), findsNothing);
      expect(find.text('••••••'), findsNWidgets(2));
      expect(find.textContaining('(+20.00%)'), findsOneWidget);
    });
  });
}
