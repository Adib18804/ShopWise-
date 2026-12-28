import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../providers/language_provider.dart';

/// Period totals use invoice revenue after discounts. Expense records are
/// separate from inventory purchases and never alter sales or stock.
class PeriodReportScreen extends ConsumerStatefulWidget {
  const PeriodReportScreen({super.key});

  @override
  ConsumerState<PeriodReportScreen> createState() => _PeriodReportScreenState();
}

class _PeriodReportScreenState extends ConsumerState<PeriodReportScreen> {
  int _period = 1;
  DateTime _anchor = DateTime.now();
  bool _loading = false;
  String? _error;
  String? _expenseError;
  double? _sales;
  double? _expenses;
  double? _costOfGoods;
  int _count = 0;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _expenseDocs = [];
  int _generation = 0;

  DateTime get _start => DateTime(_anchor.year,
      _period == 2 ? 1 : _anchor.month, _period == 0 ? _anchor.day : 1);
  DateTime get _end => _period == 2
      ? DateTime(_start.year + 1)
      : _period == 1
          ? DateTime(_start.year, _start.month + 1)
          : DateTime(_start.year, _start.month, _start.day + 1);

  CollectionReference<Map<String, dynamic>> _collection(String name) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Please sign in first');
    return FirebaseFirestore.instance
        .collection('shops')
        .doc(uid)
        .collection(name);
  }

  double? _number(dynamic value) {
    final number = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '');
    return number != null && number.isFinite && number >= 0 ? number : null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final start = Timestamp.fromDate(_start);
    final end = Timestamp.fromDate(_end);
    setState(() {
      _loading = true;
      _error = null;
      _expenseError = null;
      _sales = null;
      _expenses = null;
      _costOfGoods = null;
      _expenseDocs = [];
    });
    try {
      final invoices = await _collection('invoices')
          .where('created_at', isGreaterThanOrEqualTo: start)
          .where('created_at', isLessThan: end)
          .get(const GetOptions(source: Source.server));
      double total = 0;
      double cost = 0;
      bool missingCost = false;
      int count = 0;
      bool incomplete = false;
      for (final doc in invoices.docs) {
        final data = doc.data();
        if (data['status'] != null && data['status'] != 'completed') continue;
        final amount = _number(data['total_amount']);
        if (amount == null) {
          incomplete = true;
          continue;
        }
        total += amount;
        final invoiceCost = _number(data['cost_of_goods']);
        if (invoiceCost == null) {
          missingCost = true;
        } else {
          cost += invoiceCost;
        }
        count++;
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _sales = incomplete ? null : total;
        _costOfGoods = incomplete || missingCost ? null : cost;
        _count = count;
        if (incomplete)
          _error =
              'কিছু চালানের পরিমাণ পাওয়া যায়নি। মোট বিক্রি দেখানো যাচ্ছে না।';
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() => _error =
          'বিক্রির তথ্য আনা যায়নি। ইন্টারনেট সংযোগ দেখে আবার চেষ্টা করুন।');
    }
    try {
      final expenses = await _collection('expenses')
          .where('date', isGreaterThanOrEqualTo: start)
          .where('date', isLessThan: end)
          .get(const GetOptions(source: Source.server));
      double total = 0;
      bool incomplete = false;
      for (final doc in expenses.docs) {
        final amount = _number(doc.data()['amount']);
        if (amount == null) {
          incomplete = true;
        } else {
          total += amount;
        }
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _expenseDocs = expenses.docs;
        _expenses = incomplete ? null : total;
        if (incomplete) _expenseError = 'কিছু খরচের পরিমাণ সঠিক নয়।';
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(
          () => _expenseError = 'খরচের তথ্য আনা যায়নি। আবার চেষ্টা করুন।');
    } finally {
      if (mounted && generation == _generation)
        setState(() => _loading = false);
    }
  }

  Future<void> _addExpense() async {
    String name = '';
    String amount = '';
    DateTime date = DateTime.now();
    final key = GlobalKey<FormState>();
    final entry = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('খরচ যোগ করুন'),
          content: SingleChildScrollView(
            child: Form(
              key: key,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(
                  onChanged: (value) => name = value,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'খরচের বিবরণ'),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'বিবরণ লিখুন' : null,
                ),
                TextFormField(
                  onChanged: (value) => amount = value,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'পরিমাণ (৳)'),
                  validator: (v) {
                    final n = _number(v);
                    return n == null || n <= 0 || n > 100000000
                        ? 'সঠিক পরিমাণ লিখুন'
                        : null;
                  },
                ),
                TextButton(
                  onPressed: () async {
                    final selected = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                    );
                    if (selected != null && context.mounted)
                      update(() => date = selected);
                  },
                  child: Text(DateFormat('yyyy-MM-dd').format(date)),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('বাতিল')),
            FilledButton(
              onPressed: () {
                if (!key.currentState!.validate()) return;
                Navigator.pop(context, {
                  'description': name.trim(),
                  'amount': _number(amount),
                  'date': Timestamp.fromDate(
                      DateTime(date.year, date.month, date.day)),
                  'created_at': FieldValue.serverTimestamp(),
                });
              },
              child: const Text('সংরক্ষণ'),
            ),
          ],
        ),
      ),
    );
    if (entry == null || !mounted) return;
    setState(() => _loading = true);
    try {
      await _collection('expenses').add(entry);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('খরচ সংরক্ষিত হয়েছে')));
      await _load();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('খরচ সংরক্ষণ করা যায়নি।')));
    }
  }

  String _money(double value) => '৳ ' + NumberFormat('#,##0.00').format(value);

  @override
  Widget build(BuildContext context) {
    final isBn = ref.watch(appLocalizationsProvider).isBn;
    return Scaffold(
      appBar: AppBar(title: Text(isBn ? 'সময়ভিত্তিক রিপোর্ট' : 'Period Report')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _addExpense,
        icon: const Icon(Icons.add),
        label: Text(isBn ? 'খরচ যোগ' : 'Add Expense'),
      ),
      body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
          children: [
            SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text(isBn ? 'দিন' : 'Day')),
                ButtonSegment(value: 1, label: Text(isBn ? 'মাস' : 'Month')),
                ButtonSegment(value: 2, label: Text(isBn ? 'বছর' : 'Year')),
              ],
              selected: {_period},
              onSelectionChanged: (selection) {
                setState(() => _period = selection.first);
                _load();
              },
            ),
            TextButton.icon(
              icon: const Icon(Icons.calendar_month),
              label: Text(DateFormat('yyyy-MM-dd').format(_start) +
                  ' — ' +
                  DateFormat('yyyy-MM-dd')
                      .format(_end.subtract(const Duration(days: 1)))),
              onPressed: () async {
                final selected = await showDatePicker(
                  context: context,
                  initialDate: _anchor,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (selected != null && mounted) {
                  setState(() => _anchor = selected);
                  _load();
                }
              },
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null) Text(_error!),
            if (_sales != null)
              Card(
                  child: ListTile(
                title: const Text('মোট বিক্রি'),
                subtitle: Text(
                    _money(_sales!) + ' · ' + _count.toString() + ' চালান'),
              )),
            if (_expenseError != null) Text(_expenseError!),
            if (_expenses != null)
              Card(
                  child: ListTile(
                title: const Text('মোট খরচ'),
                subtitle: Text(_money(_expenses!)),
              )),
            if (_sales != null && _expenses != null)
              Card(
                  child: ListTile(
                title: const Text('বিক্রি থেকে খরচ বাদ'),
                subtitle: Text(_money(_sales! - _expenses!) +
                    '\nপণ্যের ক্রয়মূল্য বাদ দেওয়া হয়নি।'),
              )),
            if (_sales != null && _expenses != null)
              Card(
                  child: ListTile(
                title: const Text('আনুমানিক নিট লাভ'),
                subtitle: Text(_costOfGoods == null
                    ? 'কিছু পুরোনো চালানে ক্রয়মূল্য নেই। নিট লাভ নির্ণয় করা যাচ্ছে না।'
                    : _money(_sales! - _costOfGoods! - _expenses!) +
                        '\nবিক্রি থেকে পণ্যের ক্রয়মূল্য ও নথিভুক্ত খরচ বাদ।'),
              )),
            TextButton.icon(
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
                label: const Text('আবার লোড করুন')),
            const Text('খরচের তালিকা',
                style: TextStyle(fontWeight: FontWeight.bold)),
            for (final doc in _expenseDocs)
              ListTile(
                title: Text(doc.data()['description']?.toString() ?? 'খরচ'),
                subtitle: Text(doc.data()['date'] is Timestamp
                    ? DateFormat('yyyy-MM-dd')
                        .format((doc.data()['date'] as Timestamp).toDate())
                    : '—'),
                trailing: Text(_number(doc.data()['amount']) == null
                    ? '—'
                    : _money(_number(doc.data()['amount'])!)),
              ),
          ]),
    );
  }
}
