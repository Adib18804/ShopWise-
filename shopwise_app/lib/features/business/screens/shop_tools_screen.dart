import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../providers/language_provider.dart';
import 'cash_box_screen.dart';
import 'supplier_ledger_screen.dart';

class ShopToolsScreen extends ConsumerStatefulWidget {
  const ShopToolsScreen({super.key});

  @override
  ConsumerState<ShopToolsScreen> createState() => _ShopToolsScreenState();
}

class _ShopToolsScreenState extends ConsumerState<ShopToolsScreen> {
  bool _staffMode = false;
  String _bkashNumber = '';
  String _nagadNumber = '';
  String? _memoImagePath;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _staffMode = prefs.getBool('shopwise_staff_mode') ?? false;
        _bkashNumber = prefs.getString('shopwise_bkash_number') ?? '';
        _nagadNumber = prefs.getString('shopwise_nagad_number') ?? '';
        _memoImagePath = prefs.getString('shopwise_last_memo_path');
      });
    }
  }

  Future<void> _toggleStaffMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('shopwise_staff_mode', value);
    if (mounted) setState(() => _staffMode = value);
  }

  Future<void> _setupQrNumbers(bool isBn) async {
    final bkashCtrl = TextEditingController(text: _bkashNumber);
    final nagadCtrl = TextEditingController(text: _nagadNumber);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isBn ? 'বিকাশ / নগদ পেমেন্ট সেটআপ' : 'bKash / Nagad Setup'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: bkashCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'bKash Number'),
            ),
            TextField(
              controller: nagadCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Nagad Number'),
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
    if (ok == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('shopwise_bkash_number', bkashCtrl.text.trim());
      await prefs.setString('shopwise_nagad_number', nagadCtrl.text.trim());
      if (mounted) {
        setState(() {
          _bkashNumber = bkashCtrl.text.trim();
          _nagadNumber = nagadCtrl.text.trim();
        });
      }
    }
    bkashCtrl.dispose();
    nagadCtrl.dispose();
  }

  Future<void> _captureMemo(bool isBn) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.camera);
    if (file == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('shopwise_last_memo_path', file.path);
    if (mounted) {
      setState(() => _memoImagePath = file.path);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn
                ? 'সাপ্লায়ার মেমো সেভ হয়েছে (অফলাইন)'
                : 'Supplier memo saved offline',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = ref.watch(appLocalizationsProvider).isBn;

    return Scaffold(
      appBar: AppBar(
        title: Text(isBn ? 'বিজনেস টুলস ও অটোমেশন' : 'Business Tools'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: Text(
                isBn ? 'সাপ্লায়ার / মহাজন বাকি খাতা' : 'Supplier Ledger',
              ),
              subtitle: Text(
                isBn
                    ? 'কোম্পানির বাকি ও পেমেন্ট হিসাব (অফলাইন)'
                    : 'Track supplier dues offline',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SupplierLedgerScreen(),
                ),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.point_of_sale_outlined),
              title: Text(isBn ? 'দৈনিক ক্যাশ বক্স' : 'Daily Cash Box Closing'),
              subtitle: Text(
                isBn
                    ? 'দিনের শুরু ও শেষের ক্যাশ মিলিয়ে নিন'
                    : 'Reconcile opening & closing drawer cash',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CashBoxScreen(),
                ),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.qr_code_2_outlined),
              title: Text(isBn ? 'বিকাশ / নগদ পেমেন্ট QR' : 'bKash / Nagad QR'),
              subtitle: Text(
                (_bkashNumber.isEmpty && _nagadNumber.isEmpty)
                    ? (isBn ? 'নম্বর সেট করুন' : 'Tap to set numbers')
                    : 'bKash: $_bkashNumber · Nagad: $_nagadNumber',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _setupQrNumbers(isBn),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(
                isBn ? 'পাইকারি মেমো স্ক্যান (ছবি)' : 'Supplier Memo Capture',
              ),
              subtitle: Text(
                _memoImagePath == null
                    ? (isBn
                        ? 'মেমোর ছবি তুলে অফলাইনে সেভ রাখুন'
                        : 'Capture invoice photo offline')
                    : (isBn ? 'সর্বশেষ মেমো সেভ আছে' : 'Last memo saved'),
              ),
              trailing: const Icon(Icons.camera_alt_outlined),
              onTap: () => _captureMemo(isBn),
            ),
          ),
          if (_memoImagePath != null && File(_memoImagePath!).existsSync())
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(_memoImagePath!),
                  height: 160,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.badge_outlined),
              title: Text(isBn ? 'স্টাফ মোড (Staff Access)' : 'Staff Mode'),
              subtitle: Text(
                isBn
                    ? 'কর্মচারী শুধু বিক্রি ও স্টক যোগ করতে পারবে'
                    : 'Restrict profit & delete actions for staff',
              ),
              value: _staffMode,
              onChanged: _toggleStaffMode,
            ),
          ),
        ],
      ),
    );
  }
}
