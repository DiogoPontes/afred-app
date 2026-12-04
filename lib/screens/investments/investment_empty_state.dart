import 'package:flutter/material.dart';

class InvestmentEmptyState extends StatelessWidget {
  final bool hasFilters;
  final VoidCallback onAdd;
  final VoidCallback onClearFilters;

  const InvestmentEmptyState({
    super.key,
    required this.hasFilters,
    required this.onAdd,
    required this.onClearFilters,
  });

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.secondary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: const Color(0xFFC79A2E).withOpacity(.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.account_balance_wallet_outlined,
                  size: 34, color: Color(0xFFC79A2E)),
            ),
            const SizedBox(height: 16),
            Text(
              hasFilters ? 'Nenhum resultado encontrado' : 'Sua carteira começa aqui',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 7),
            Text(
              hasFilters
                  ? 'Tente alterar a busca ou remover os filtros aplicados.'
                  : 'Cadastre seu primeiro investimento para acompanhar seu patrimônio.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 18),
            if (hasFilters)
              OutlinedButton.icon(
                onPressed: onClearFilters,
                icon: const Icon(Icons.filter_alt_off),
                label: const Text('Limpar filtros'),
              )
            else
              ElevatedButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: const Text('Adicionar investimento'),
              ),
          ],
        ),
      ),
    );
  }
}
