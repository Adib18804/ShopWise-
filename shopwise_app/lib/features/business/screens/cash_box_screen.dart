import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/reports_provider.dart';

class CashBoxScreen extends ConsumerStatefulWidget {
  const CashBoxScreen({super.key});

  @override
  ConsumerState<CashBoxScreen> createState() => _CashBoxScreenState();
}

class _CashBoxScreenState extends ConsumerState<CashBoxScreen> {
  final _openingCtrl = TextEditingController(text: '0');
  final _expenseCtrl = TextEditingController(text: '0');
  final _actualCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final savedOpening = prefs.getDouble('cash_box_opening') ?? 0;
    final savedExpense = prefs.getDouble('cash_box_expense') ?? 0;
    if (mounted) {
      setState(() {
        _openingCtrl.text = savedOpening.toStringAsFixed(0);
        _expenseCtrl.text = savedExpense.toStringAsFixed(0);
      });
    }
  }

  Future<void> _saveValues() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(
      'cash_box_opening',
      double.tryParse(_openingCtrl.text.trim()) ?? 0,
    );
    await prefs.setDouble(
      'cash_box_expense',
      double.tryParse(_expenseCtrl.text.trim()) ?? 0,
    );
  }

  @override
  void dispose() {
    _openingCtrl.dispose();
    _expenseCtrl.dispose();
    _actualCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isBn = ref.watch(appLocalizationsProvider).isBn;
    final report = ref.watch(reportsProvider).summary;
    final cashSales = report?.paidByMethod['cash'] ??
        report?.totalSalesAmount ??
        0;
    final opening = double.tryParse(_openingCtrl.text.trim()) ?? 0;
    final expense = double.tryParse(_expenseCtrl.text.trim()) ?? 0;
    final expected = opening + cashSales - expense;
    final actual = double.tryParse(_actualCtrl.text.trim());
    final diff = actual == null ? null : actual - expected;

    return Scaffold(
      appBar: AppBar(
        title: Text(isBn ? 'দৈনিক ক্যাশ বক্স' : 'Daily Cash Box'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _openingCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: isBn ? 'দিনের শুরুতে ক্যাশ (৳)' : 'Opening Cash (৳)',
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              setState(() {});
              _saveValues();
            },
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: Text(isBn ? 'আজকের নগদ বিক্রি' : "Today's Cash Sales"),
              trailing: Text(
                '৳${cashSales.toStringAsFixed(0)}',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _expenseCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: isBn ? 'আজকের নগদ খরচ (৳)' : "Today's Cash Expense (৳)",
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              setState(() {});
              _saveValues();
            },
          ),
          const SizedBox(height: 16),
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: ListTile(
              title: Text(
                isBn ? 'ক্যাশে থাকার কথা' : 'Expected Cash in Drawer',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              trailing: Text(
                '৳${expected.toStringAsFixed(0)}',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _actualCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: isBn
                  ? 'হাতে গণনা করা আসল ক্যাশ (৳)'
                  : 'Actual Counted Cash (৳)',
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (diff != null) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                title: Text(isBn ? 'পার্থক্য' : 'Difference'),
                trailing: Text(
                  '${diff >= 0 ? '+' : ''}৳${diff.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: diff == 0
                        ? Colors.green
                        : (diff > 0 ? Colors.blue : Colors.red),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
