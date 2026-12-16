import 'package:flutter/material.dart';

import '../widgets/lbank_candlestick_chart.dart';

/// Independent entry page for the read-only LBank linear-futures candlestick chart.
class LBankChartFuturesPage extends StatefulWidget {
  const LBankChartFuturesPage({super.key});

  @override
  State<LBankChartFuturesPage> createState() => _LBankChartFuturesPageState();
}

class _LBankChartFuturesPageState extends State<LBankChartFuturesPage> {
  final TextEditingController _symbolController =
      TextEditingController(text: 'GOLDUSDT');
  String _symbol = 'GOLDUSDT';

  @override
  void dispose() {
    _symbolController.dispose();
    super.dispose();
  }

  void _applySymbol() {
    final normalized = _symbolController.text
        .trim()
        .toUpperCase()
        .replaceAll('/', '')
        .replaceAll('-', '');
    if (normalized.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('نماد معتبر وارد کن.')),
      );
      return;
    }
    setState(() => _symbol = normalized);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('چارت LBank Futures')),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _symbolController,
                        textCapitalization: TextCapitalization.characters,
                        textDirection: TextDirection.ltr,
                        onSubmitted: (_) => _applySymbol(),
                        decoration: const InputDecoration(
                          labelText: 'نماد بازار',
                          hintText: 'GOLDUSDT',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _applySymbol,
                      child: const Text('نمایش'),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Row(
                  children: [
                    const Icon(Icons.circle, size: 8, color: Colors.green),
                    const SizedBox(width: 6),
                    Text(
                      'بازار: $_symbol',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const Spacer(),
                    const Text('داده عمومی و فقط خواندنی LBank'),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: LBankCandlestickChart(
                  key: ValueKey(_symbol),
                  symbol: _symbol,
                ),
              ),
            ],
          ),
        ),
      );
}
