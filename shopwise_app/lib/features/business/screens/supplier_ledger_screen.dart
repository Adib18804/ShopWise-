import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../providers/language_provider.dart';

class SupplierEntry {
  SupplierEntry({
    required this.id,
    required this.name,
    required this.phone,
    required this.dueAmount,
  });

  factory SupplierEntry.fromJson(Map<String, dynamic> json) => SupplierEntry(
        id: json['id'] as String,
        name: json['name'] as String,
        phone: (json['phone'] as String?) ?? '',
        dueAmount: (json['dueAmount'] as num?)?.toDouble() ?? 0,
      );

  final String id;
  final String name;
  final String phone;
  double dueAmount;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'dueAmount': dueAmount,
      };
}

class SupplierLedgerScreen extends ConsumerStatefulWidget {
  const SupplierLedgerScreen({super.key});

  @override
  ConsumerState<SupplierLedgerScreen> createState() =>
      _SupplierLedgerScreenState();
}

class _SupplierLedgerScreenState extends ConsumerState<SupplierLedgerScreen> {
  static const _storageKey = 'shopwise_supplier_ledger_v1';
  List<SupplierEntry> _suppliers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      final list = (jsonDecode(raw) as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(SupplierEntry.fromJson)
          .toList();
      if (mounted) {
        setState(() {
          _suppliers = list;
          _loading = false;
        });
      }
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_suppliers.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _addSupplier(bool isBn) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final dueCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isBn ? 'নতুন সাপ্লায়ার / মহাজন' : 'Add Supplier'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: isBn ? 'নাম / কোম্পানি *' : 'Name / Company *',
              ),
            ),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: isBn ? 'ফোন নম্বর' : 'Phone',
              ),
            ),
            TextField(
              controller: dueCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: isBn ? 'বর্তমান বাকি (৳)' : 'Current Due (৳)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isBn ? 'বাতিল' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isBn ? 'সংরক্ষণ' : 'Save'),
          ),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      setState(() {
        _suppliers.add(
          SupplierEntry(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            name: nameCtrl.text.trim(),
            phone: phoneCtrl.text.trim(),
            dueAmount: double.tryParse(dueCtrl.text.trim()) ?? 0,
          ),
        );
      });
      await _save();
    }
    nameCtrl.dispose();
    phoneCtrl.dispose();
    dueCtrl.dispose();
  }

  Future<void> _adjustDue(SupplierEntry s, bool isPayment, bool isBn) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isPayment
              ? (isBn ? '${s.name} — পরিশোধ' : 'Pay ${s.name}')
              : (isBn ? '${s.name} — নতুন বাকি' : 'Add Due for ${s.name}'),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(prefixText: '৳ '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isBn ? 'বাতিল' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isBn ? 'নিশ্চিত করুন' : 'Confirm'),
          ),
        ],
      ),
    );
    final amt = double.tryParse(ctrl.text.trim()) ?? 0;
    ctrl.dispose();
    if (ok == true && amt > 0) {
      setState(() {
        if (isPayment) {
          s.dueAmount = (s.dueAmount - amt).clamp(0, double.infinity);
        } else {
          s.dueAmount += amt;
        }
      });
      await _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = ref.watch(appLocalizationsProvider).isBn;
    final totalDue =
        _suppliers.fold<double>(0, (sum, item) => sum + item.dueAmount);

    return Scaffold(
      appBar: AppBar(
        title: Text(isBn ? 'সাপ্লায়ার / মহাজন খাতা' : 'Supplier Ledger'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addSupplier(isBn),
        icon: const Icon(Icons.add),
        label: Text(isBn ? 'নতুন মহাজন' : 'Add Supplier'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Card(
                  margin: const EdgeInsets.all(16),
                  child: ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: Text(
                      isBn ? 'মোট মহাজন বাকি' : 'Total Supplier Due',
                    ),
                    trailing: Text(
                      '৳${totalDue.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _suppliers.isEmpty
                      ? Center(
                          child: Text(
                            isBn
                                ? 'কোনো সাপ্লায়ার যোগ করা হয়নি (অফলাইনেও সেভ থাকে)'
                                : 'No suppliers added yet (works offline)',
                          ),
                        )
                      : ListView.builder(
                          itemCount: _suppliers.length,
                          itemBuilder: (ctx, i) {
                            final s = _suppliers[i];
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 6),
                              child: ListTile(
                                title: Text(s.name),
                                subtitle: Text(
                                  '${s.phone.isNotEmpty ? '${s.phone} · ' : ''}${isBn ? 'বাকি' : 'Due'}: ৳${s.dueAmount.toStringAsFixed(0)}',
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: isBn ? 'বাকি যোগ' : 'Add Due',
                                      icon: const Icon(Icons.add_circle_outline),
                                      onPressed: () =>
                                          _adjustDue(s, false, isBn),
                                    ),
                                    IconButton(
                                      tooltip: isBn ? 'পরিশোধ' : 'Pay',
                                      icon: const Icon(Icons.payments_outlined),
                                      onPressed: () =>
                                          _adjustDue(s, true, isBn),
                                    ),
                                    if (s.phone.isNotEmpty)
                                      IconButton(
                                        tooltip: 'WhatsApp',
                                        icon: const Icon(Icons.chat_outlined),
                                        onPressed: () {
                                          final uri = Uri.parse(
                                            'https://wa.me/?text=${Uri.encodeComponent('আসসালামু আলাইকুম ${s.name}, বর্তমান হিসাব: ৳${s.dueAmount.toStringAsFixed(0)}')}',
                                          );
                                          launchUrl(uri,
                                              mode: LaunchMode
                                                  .externalApplication);
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
