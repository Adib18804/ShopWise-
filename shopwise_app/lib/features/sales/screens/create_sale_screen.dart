import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../widgets/barcode_scanner_screen.dart';

import '../../../core/theme/shopwise_palette.dart';
import '../../../core/localized_digit_input_formatter.dart';
import '../../../models/product_model.dart';
import '../../../models/customer_model.dart';
import '../../../models/sale_request.dart';
import '../../../models/shop_model.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/customer_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/sales_provider.dart';
import '../../../providers/internet_status_provider.dart';
import '../../../services/offline_sale_queue.dart';
import 'pending_sales_screen.dart';
import '../../../providers/shop_provider.dart';
import '../../../repositories/library_issue_repository.dart';

class CreateSaleScreen extends ConsumerStatefulWidget {
  const CreateSaleScreen({super.key});

  @override
  ConsumerState<CreateSaleScreen> createState() => _CreateSaleScreenState();
}

class _CreateSaleScreenState extends ConsumerState<CreateSaleScreen> {
  final _searchController = TextEditingController();
  final _discountController = TextEditingController(text: '0.00');
  final _paidController = TextEditingController(text: '0.00');
  final Map<int, _SaleCartLine> _cart = {};
  Timer? _searchDebounce;
  String _searchQuery = '';
  String _paymentMethod = 'cash';
  bool _paidAmountEdited = false;
  DateTime? _returnDate;
  String? _selectedCustomerDocId;
  bool _isIssuingLibrary = false;
  bool _savingOffline = false;

  int get _subtotalCents => _cart.values.fold<int>(
        0,
        (sum, line) =>
            sum +
            _lineTotalCents(
              line.quantityCents,
              _toCents(line.product.sellingPrice),
            ),
      );

  int get _discountCents => _parseCents(_discountController.text) ?? 0;

  int get _payableCents =>
      (_subtotalCents - _discountCents).clamp(0, 999999999999);

  @override
  void initState() {
    super.initState();
    _discountController.addListener(_onTotalsChanged);
    _paidController.addListener(_onTotalsChanged);
    Future.microtask(() {
      ref.read(customerProvider.notifier).init();
      if (mounted && ref.read(productProvider).products.isEmpty) {
        ref.read(productProvider.notifier).loadProducts();
      }
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _discountController.dispose();
    _paidController.dispose();
    super.dispose();
  }

  void _onTotalsChanged() {
    if (!_paidAmountEdited) _setPaidAmount(_payableCents);
    if (mounted) setState(() {});
  }

  void _setPaidAmount(int cents) {
    final value = _formatMoney(cents);
    if (_paidController.text == value) return;
    _paidController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _searchQuery = value.trim().toLowerCase());
    });
  }

  List<ProductModel> _visibleProducts(List<ProductModel> products) {
    if (_searchQuery.isEmpty) return products;
    return products
        .where(
          (product) =>
              product.name.toLowerCase().contains(_searchQuery) ||
              (product.sku?.toLowerCase().contains(_searchQuery) ?? false) ||
              (product.barcode?.toLowerCase().contains(_searchQuery) ?? false),
        )
        .toList(growable: false);
  }

  void _addProduct(ProductModel product) {
    final current = _cart[product.id]?.quantityCents ?? 0;
    final available = _toQuantityCents(product.availableStock);
    if (current + 100 > available) {
      _showMessage(
        '\u098f\u0987 \u09aa\u09a3\u09cd\u09af\u09c7\u09b0 \u09aa\u09b0\u09cd\u09af\u09be\u09aa\u09cd\u09a4 \u09b8\u09cd\u099f\u0995 \u09a8\u09c7\u0987',
      );
      return;
    }
    setState(
      () => _cart[product.id] = _SaleCartLine(
        product: product,
        quantityCents: current + 100,
      ),
    );
    _syncDefaultPaidAmount();
  }

  void _changeQuantity(_SaleCartLine line, int deltaCents) {
    final next = line.quantityCents + deltaCents;
    if (next <= 0) {
      setState(() => _cart.remove(line.product.id));
    } else if (next > _toQuantityCents(line.product.availableStock)) {
      _showMessage(
        '\u09b8\u09cd\u099f\u0995\u09c7\u09b0 \u099a\u09c7\u09df\u09c7 \u09ac\u09c7\u09b6\u09bf \u09aa\u09b0\u09bf\u09ae\u09be\u09a3 \u09ac\u09bf\u0995\u09cd\u09b0\u09bf \u0995\u09b0\u09be \u09af\u09be\u09ac\u09c7 \u09a8\u09be',
      );
      return;
    } else {
      setState(
        () => _cart[line.product.id] = line.copyWith(quantityCents: next),
      );
    }
    _syncDefaultPaidAmount();
  }

  Future<void> _editQuantity(_SaleCartLine line) async {
    final controller =
        TextEditingController(text: _formatQuantity(line.quantityCents));
    final quantity = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          '\u09aa\u09b0\u09bf\u09ae\u09be\u09a3 \u09aa\u09b0\u09bf\u09ac\u09b0\u09cd\u09a4\u09a8 \u0995\u09b0\u09c1\u09a8',
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            const LocalizedDigitInputFormatter(),
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
          ],
          decoration: InputDecoration(
            labelText:
                '\u09aa\u09b0\u09bf\u09ae\u09be\u09a3 (${line.product.unit})',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('\u09ac\u09be\u09a4\u09bf\u09b2'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, double.tryParse(controller.text)),
            child: const Text('\u09a0\u09bf\u0995 \u0986\u099b\u09c7'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || quantity == null) return;
    final quantityCents = _toQuantityCents(quantity);
    if (quantityCents <= 0) {
      _showMessage(
        '\u09aa\u09b0\u09bf\u09ae\u09be\u09a3 \u09b6\u09c2\u09a8\u09cd\u09af\u09c7\u09b0 \u09ac\u09c7\u09b6\u09bf \u09b9\u09a4\u09c7 \u09b9\u09ac\u09c7',
      );
      return;
    }
    if (quantityCents > _toQuantityCents(line.product.availableStock)) {
      _showMessage(
        '\u09b8\u09cd\u099f\u0995\u09c7\u09b0 \u099a\u09c7\u09df\u09c7 \u09ac\u09c7\u09b6\u09bf \u09aa\u09b0\u09bf\u09ae\u09be\u09a3 \u09ac\u09bf\u0995\u09cd\u09b0\u09bf \u0995\u09b0\u09be \u09af\u09be\u09ac\u09c7 \u09a8\u09be',
      );
      return;
    }
    setState(
      () =>
          _cart[line.product.id] = line.copyWith(quantityCents: quantityCents),
    );
    _syncDefaultPaidAmount();
  }

  void _syncDefaultPaidAmount() {
    if (!_paidAmountEdited) _setPaidAmount(_payableCents);
  }

  Future<void> _confirmSale() async {
    final isLibrary = ref.read(shopTypeProvider) == ShopType.library;
    if (_cart.isEmpty) {
      _showMessage(
        '\u09ac\u09bf\u0995\u09cd\u09b0\u09bf\u09b0 \u099c\u09a8\u09cd\u09af \u0985\u09a8\u09cd\u09a4\u09a4 \u098f\u0995\u099f\u09bf \u09aa\u09a3\u09cd\u09af \u09af\u09cb\u0997 \u0995\u09b0\u09c1\u09a8',
      );
      return;
    }
    if (isLibrary && _returnDate == null) {
      final isBn = ref.read(appLocalizationsProvider).isBn;
      _showMessage(
          isBn ? 'ফেরতের তারিখ নির্বাচন করুন' : 'Select a return date');
      return;
    }
    final customers = ref.read(customerProvider).customers;
    CustomerModel? selectedCustomer;
    for (final customer in customers) {
      if (customer.docId == _selectedCustomerDocId) {
        selectedCustomer = customer;
        break;
      }
    }
    if (isLibrary && selectedCustomer == null) {
      final isBn = ref.read(appLocalizationsProvider).isBn;
      _showMessage(isBn ? 'সদস্য নির্বাচন করুন' : 'Select a library member');
      return;
    }
    if (isLibrary) {
      await _issueLibraryBooks(selectedCustomer!);
      return;
    }
    final discountCents = _parseCents(_discountController.text);
    final paidCents = _parseCents(_paidController.text);
    if (discountCents == null || discountCents < 0) {
      _showMessage(
        '\u09b8\u09a0\u09bf\u0995 \u099b\u09be\u09dc\u09c7\u09b0 \u09aa\u09b0\u09bf\u09ae\u09be\u09a3 \u09b2\u09bf\u0996\u09c1\u09a8',
      );
      return;
    }
    if (discountCents > _subtotalCents) {
      _showMessage(
        '\u099b\u09be\u09dc \u09ae\u09cb\u099f \u09ae\u09c2\u09b2\u09cd\u09af\u09c7\u09b0 \u09ac\u09c7\u09b6\u09bf \u09b9\u09a4\u09c7 \u09aa\u09be\u09b0\u09c7 \u09a8\u09be',
      );
      return;
    }
    if (paidCents == null || paidCents < 0) {
      _showMessage(
        '\u09b8\u09a0\u09bf\u0995 \u099c\u09ae\u09be\u09b0 \u09aa\u09b0\u09bf\u09ae\u09be\u09a3 \u09b2\u09bf\u0996\u09c1\u09a8',
      );
      return;
    }
    final payableCents = _subtotalCents - discountCents;
    if (paidCents > payableCents) {
      _showMessage(
        '\u099c\u09ae\u09be\u09b0 \u09aa\u09b0\u09bf\u09ae\u09be\u09a3 \u09ae\u09cb\u099f \u09aa\u09cd\u09b0\u09a6\u09c7\u09df \u099f\u09be\u0995\u09be\u09b0 \u099a\u09c7\u09df\u09c7 \u09ac\u09c7\u09b6\u09bf \u09b9\u09a4\u09c7 \u09aa\u09be\u09b0\u09c7 \u09a8\u09be',
      );
      return;
    }
    final dueCents = payableCents - paidCents;
    if (dueCents > 0 && selectedCustomer == null) {
      final isBn = ref.read(appLocalizationsProvider).isBn;
      _showMessage(isBn
          ? 'বাকি বিক্রির জন্য আগে গ্রাহক/সদস্য নির্বাচন করুন'
          : 'Select a customer/member before recording a due sale');
      return;
    }
    if (dueCents > 0 &&
        selectedCustomer != null &&
        selectedCustomer.creditLimit != null) {
      final newTotalDue = selectedCustomer.totalDue + (dueCents / 100);
      if (newTotalDue > selectedCustomer.creditLimit!) {
        final l = ref.read(appLocalizationsProvider);
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              l.isBn ? 'বকেয়া লিমিট অতিক্রম করেছে!' : 'Credit Limit Exceeded!',
            ),
            content: Text(
              l.isBn
                  ? '${selectedCustomer!.name}-এর বকেয়া লিমিট ${l.formatAmount(selectedCustomer.creditLimit!)} টাকা।\nএই বিক্রির পর মোট বাকি হবে ${l.formatAmount(newTotalDue)} টাকা।\n\nতবুও কি বাকি রাখতে চান?'
                  : '${selectedCustomer!.name} has a credit limit of ${l.formatAmount(selectedCustomer.creditLimit!)}.\nNew total due will be ${l.formatAmount(newTotalDue)}.\n\nContinue with due sale?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l.isBn ? 'বাতিল' : 'Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l.isBn ? 'তবুও বাকি রাখুন' : 'Continue'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
    }

    final request = SaleRequest(
      items: _cart.values
          .map(
            (line) => SaleRequestItem(
              productId: line.product.id,
              quantity: line.quantityCents / 100,
              unitPrice: line.product.sellingPrice,
            ),
          )
          .toList(growable: false),
      discount: discountCents / 100,
      payments: paidCents == 0
          ? const []
          : [
              SaleRequestPayment(
                amount: paidCents / 100,
                paymentMethod: _paymentMethod,
              ),
            ],
      returnDate: isLibrary ? _returnDate : null,
      customerDocId: selectedCustomer?.docId,
      customerName: selectedCustomer?.name,
    );

    final online = ref.read(internetStatusProvider).valueOrNull;
    if (online == false) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
                title: const Text('Offline বিক্রি'),
                content: const Text(
                    'বিক্রি pending হিসেবে সংরক্ষণ হবে। সংযোগ ফিরলে স্টক যাচাই করে জমা হবে। চালান এখনো চূড়ান্ত হবে না।'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('বাতিল')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Pending রাখুন')),
                ],
              ));
      if (confirmed != true || !mounted) return;
      setState(() => _savingOffline = true);
      try {
        await OfflineSaleQueue.instance.enqueue(request);
        if (!mounted) return;
        _showMessage('বিক্রি pending রাখা হয়েছে', isError: false);
        Navigator.of(context).pop(true);
      } catch (_) {
        if (mounted) _showMessage('Pending বিক্রি সংরক্ষণ করা যায়নি।');
      } finally {
        if (mounted) setState(() => _savingOffline = false);
      }
      return;
    }
    final succeeded =
        await ref.read(salesProvider.notifier).processSale(request);
    if (!mounted) return;
    final result = ref.read(salesProvider);
    if (succeeded) {
      final isBn = ref.read(appLocalizationsProvider).isBn;
      final shopName =
          ref.read(shopProvider).shop?.shopName ?? 'ShopWise';
      final receiptLines = _cart.values.map((line) {
        final qty = _formatQuantity(line.quantityCents);
        final lineTotal =
            (_lineTotalCents(line.quantityCents, _toCents(line.product.sellingPrice)) / 100)
                .toStringAsFixed(0);
        return '• ${line.product.name} ($qty ${line.product.unit}) = ৳$lineTotal';
      }).join('\n');
      final totalStr = (payableCents / 100).toStringAsFixed(0);
      final paidStr = (paidCents / 100).toStringAsFixed(0);
      final dueStr = (dueCents / 100).toStringAsFixed(0);
      final receiptText = isBn
          ? '🧾 *$shopName — ডিজিটাল রিসিট*\n'
              '${selectedCustomer != null ? 'গ্রাহক: ${selectedCustomer.name}\n' : ''}'
              '----------------\n'
              '$receiptLines\n'
              '----------------\n'
              'মোট: ৳$totalStr\n'
              'পরিশোধ: ৳$paidStr\n'
              '${dueCents > 0 ? 'বাকি: ৳$dueStr\n' : ''}'
              'ধন্যবাদ!'
          : '🧾 *$shopName — Digital Receipt*\n'
              '${selectedCustomer != null ? 'Customer: ${selectedCustomer.name}\n' : ''}'
              '----------------\n'
              '$receiptLines\n'
              '----------------\n'
              'Total: ৳$totalStr\n'
              'Paid: ৳$paidStr\n'
              '${dueCents > 0 ? 'Due: ৳$dueStr\n' : ''}'
              'Thank you!';

      setState(() {
        _cart.clear();
        _discountController.text = '0.00';
        _paidAmountEdited = false;
        _returnDate = null;
      });
      _syncDefaultPaidAmount();
      ref.read(productProvider.notifier).refreshProducts();

      if (!isLibrary && mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(isBn ? 'বিক্রি সম্পন্ন! 🎉' : 'Sale Complete! 🎉'),
            content: SingleChildScrollView(child: Text(receiptText)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(isBn ? 'বন্ধ করুন' : 'Done'),
              ),
              FilledButton.icon(
                onPressed: () async {
                  final rawPhone = selectedCustomer?.phone.trim() ?? '';
                  final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
                  final normalized =
                      digits.startsWith('01') && digits.length == 11
                          ? '88$digits'
                          : digits;
                  final uri = Uri.parse(
                    normalized.isNotEmpty
                        ? 'https://wa.me/$normalized?text=${Uri.encodeComponent(receiptText)}'
                        : 'https://wa.me/?text=${Uri.encodeComponent(receiptText)}',
                  );
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                icon: const Icon(Icons.chat_outlined, size: 18),
                label: Text(isBn ? 'WhatsApp রিসিট' : 'WhatsApp Receipt'),
              ),
            ],
          ),
        );
      } else {
        _showMessage(
          isBn ? 'বই ইস্যু সফল হয়েছে' : 'Book issued successfully',
          isError: false,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } else {
      _showMessage(
        result.error ??
            '\u09ac\u09bf\u0995\u09cd\u09b0\u09df \u09b8\u09ae\u09cd\u09aa\u09a8\u09cd\u09a8 \u0995\u09b0\u09be \u09af\u09be\u09df\u09a8\u09bf',
      );
    }
  }

  Future<void> _issueLibraryBooks(CustomerModel member) async {
    setState(() => _isIssuingLibrary = true);
    try {
      await LibraryIssueRepository().issueBooks(
        memberId: member.docId,
        memberName: member.name,
        items: _cart.values
            .map((line) => SaleRequestItem(
                  productId: line.product.id,
                  quantity: line.quantityCents / 100,
                  unitPrice: line.product.sellingPrice,
                ))
            .toList(growable: false),
        dueDate: _returnDate!,
      );
      if (!mounted) return;
      final isBn = ref.read(appLocalizationsProvider).isBn;
      _showMessage(isBn ? 'বই ইস্যু সফল হয়েছে' : 'Book issued successfully',
          isError: false);
      setState(() {
        _cart.clear();
        _returnDate = null;
        _selectedCustomerDocId = null;
        _isIssuingLibrary = false;
      });
      ref.read(productProvider.notifier).refreshProducts();
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isIssuingLibrary = false);
      _showMessage(error.toString());
    }
  }

  Future<void> _chooseReturnDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final isBn = ref.read(appLocalizationsProvider).isBn;
    final picked = await showDatePicker(
      context: context,
      initialDate: _returnDate ?? today.add(const Duration(days: 14)),
      firstDate: today,
      lastDate: DateTime(today.year + 3),
      helpText: isBn ? 'ফেরতের তারিখ নির্বাচন করুন' : 'Select return date',
    );
    if (picked != null && mounted) setState(() => _returnDate = picked);
  }

  void _showMessage(String message, {bool isError = true}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? context.shopColors.error : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(internetStatusProvider);
    final productState = ref.watch(productProvider);
    final salesState = ref.watch(salesProvider);
    final customerState = ref.watch(customerProvider);
    final shopType = ref.watch(shopTypeProvider);
    final isLibrary = shopType == ShopType.library;
    final isBn = ref.watch(appLocalizationsProvider).isBn;
    final showFefo =
        shopType == ShopType.general || shopType == ShopType.pharmacy;
    final products = _visibleProducts(productState.products);

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: isBn ? 'ভয়েস বিক্রি (বাংলা)' : 'Voice to Sale',
            icon: const Icon(Icons.mic_outlined),
            onPressed: () => _startVoiceSale(isBn),
          ),
          IconButton(
            tooltip: isBn ? 'বারকোড স্ক্যান' : 'Scan Barcode',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () => _scanBarcodeToCart(isBn),
          ),
          IconButton(
              tooltip: 'Pending sales',
              icon: const Icon(Icons.pending_actions),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => const PendingSalesScreen())))
        ],
        title: Text(
          isLibrary
              ? (isBn ? 'বই ইস্যু করুন' : 'Issue Book')
              : (isBn ? 'নতুন বিক্রয়' : 'New Sale'),
        ),
        backgroundColor: context.shopColors.primary,
        foregroundColor: context.shopColors.textOnPrimary,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(
                '\u09aa\u09a3\u09cd\u09af \u0996\u09c1\u0981\u099c\u09c1\u09a8',
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText:
                      '\u09aa\u09a3\u09cd\u09af\u09c7\u09b0 \u09a8\u09be\u09ae, SKU \u09ac\u09be \u09ac\u09be\u09b0\u0995\u09cb\u09a1 \u09b2\u09bf\u0996\u09c1\u09a8',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '\u09ae\u09c1\u099b\u09c1\u09a8',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          icon: const Icon(Icons.close),
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _buildProducts(
                productState,
                products,
                showFefo: showFefo,
                isLibrary: isLibrary,
                isBn: isBn,
              ),
              const SizedBox(height: 18),
              _sectionTitle('\u0995\u09be\u09b0\u09cd\u099f (${_cart.length})'),
              const SizedBox(height: 8),
              if (_cart.isEmpty)
                _emptyCart()
              else
                ..._cart.values.map(_cartItem),
              const SizedBox(height: 12),
              _buildSummary(isLibrary: isLibrary),
              const SizedBox(height: 12),
              _buildCustomerSelector(customerState.customers, isLibrary, isBn),
              if (isLibrary) ...[
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: Icon(Icons.event_available,
                        color: context.shopColors.primary),
                    title: Text(isBn ? 'ফেরতের তারিখ *' : 'Return date *'),
                    subtitle: Text(
                      _returnDate == null
                          ? (isBn ? 'তারিখ নির্বাচন করুন' : 'Choose a date')
                          : _formatDate(_returnDate!, isBn),
                    ),
                    trailing: const Icon(Icons.calendar_month),
                    onTap: salesState.isLoading || _isIssuingLibrary
                        ? null
                        : _chooseReturnDate,
                  ),
                ),
              ],
              if (!isLibrary) ...[
                const SizedBox(height: 18),
                _sectionTitle('\u09aa\u09c7\u09ae\u09c7\u09a8\u09cd\u099f'),
                const SizedBox(height: 8),
                _buildPaymentSection(),
              ],
              if (!isLibrary && salesState.error != null) ...[
                const SizedBox(height: 10),
                Text(
                  salesState.error!,
                  style: TextStyle(color: context.shopColors.error),
                ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Container(
          height: 58,
          decoration: BoxDecoration(
            gradient: context.shopColors.warningGradient,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: context.shopColors.accent.withValues(alpha: 0.28),
                blurRadius: 16,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: salesState.isLoading || _isIssuingLibrary || _savingOffline
                  ? null
                  : _confirmSale,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (salesState.isLoading || _isIssuingLibrary)
                    const SizedBox.square(
                      dimension: 21,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  else
                    const Icon(
                      Icons.point_of_sale_rounded,
                      color: Colors.white,
                    ),
                  const SizedBox(width: 10),
                  Text(
                    isLibrary
                        ? (_isIssuingLibrary
                            ? (isBn ? 'ইস্যু হচ্ছে...' : 'Issuing...')
                            : (isBn ? 'ইস্যু নিশ্চিত করুন' : 'Confirm Issue'))
                        : salesState.isLoading
                            ? '\u09ac\u09bf\u0995\u09cd\u09b0\u09df \u09aa\u09cd\u09b0\u0995\u09cd\u09b0\u09bf\u09df\u09be\u09a7\u09c0\u09a8...'
                            : '\u09ac\u09bf\u0995\u09cd\u09b0\u09df \u09a8\u09bf\u09b6\u09cd\u099a\u09bf\u09a4 \u0995\u09b0\u09c1\u09a8',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProducts(
    ProductState state,
    List<ProductModel> products, {
    required bool showFefo,
    required bool isLibrary,
    required bool isBn,
  }) {
    if (state.isLoading && state.products.isEmpty) {
      return const SizedBox(
        height: 150,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (state.error != null && state.products.isEmpty) {
      return _InfoCard(
        icon: Icons.error_outline,
        message: state.error!,
        actionLabel:
            '\u0986\u09ac\u09be\u09b0 \u099a\u09c7\u09b7\u09cd\u099f\u09be \u0995\u09b0\u09c1\u09a8',
        onAction: () => ref.read(productProvider.notifier).loadProducts(),
      );
    }
    if (products.isEmpty) {
      return const _InfoCard(
        icon: Icons.inventory_2_outlined,
        message:
            '\u0995\u09cb\u09a8\u09cb \u09aa\u09a3\u09cd\u09af \u09aa\u09be\u0993\u09df\u09be \u09af\u09be\u09df\u09a8\u09bf',
      );
    }

    final quickSellProducts = products
        .where((p) => _toQuantityCents(p.availableStock) >= 100)
        .take(10)
        .toList(growable: false);

    final maxHeight =
        (MediaQuery.sizeOf(context).height * 0.28).clamp(150.0, 250.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (quickSellProducts.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              isBn ? 'এক-ট্যাপে বিক্রি (Quick Sell)' : 'Quick Sell (1-Tap)',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: context.shopColors.textSecondary,
                  ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: quickSellProducts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final product = quickSellProducts[index];
                final inCart = _cart[product.id]?.quantityCents ?? 0;
                final stockCents = _toQuantityCents(product.availableStock);
                final canAdd = inCart + 100 <= stockCents;
                return ActionChip(
                  avatar: Icon(
                    Icons.flash_on,
                    size: 16,
                    color: canAdd
                        ? context.shopColors.accent
                        : context.shopColors.textSecondary,
                  ),
                  label: Text(
                    '${product.name} · ৳${product.sellingPrice.toStringAsFixed(0)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: canAdd ? () => _addProduct(product) : null,
                );
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
        Container(
      height: maxHeight,
      decoration: BoxDecoration(
        color: context.shopColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.shopColors.divider),
      ),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        itemCount: products.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final product = products[index];
          final inCart = _cart[product.id]?.quantityCents ?? 0;
          final stockCents = _toQuantityCents(product.availableStock);
          final canAdd = inCart + 100 <= stockCents;
          // Feature 2: wrap in Consumer so each tile independently watches
          // its own FEFO hint without rebuilding the whole list.
          return Consumer(
            builder: (ctx, watchRef, _) {
              final docId = product.docId ?? '';
              final fefoAsync = docId.isNotEmpty && showFefo
                  ? watchRef.watch(_fefoHintProvider(docId))
                  : const AsyncData<DateTime?>(null);
              final earliestExpiry = fefoAsync.valueOrNull;

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                    title: Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      isLibrary
                          ? '${product.author ?? (isBn ? 'বই' : 'Book')}${product.isbn == null ? '' : ' · ISBN ${product.isbn}'} · ${isBn ? 'স্টক' : 'Stock'} ${_formatQuantity(stockCents)} ${product.unit}'
                          : '৳${product.sellingPrice.toStringAsFixed(2)} · স্টক ${_formatQuantity(stockCents)} ${product.unit}',
                    ),
                    trailing: IconButton.filled(
                      tooltip: 'কার্টে যোগ করুন',
                      style: IconButton.styleFrom(
                        backgroundColor: context.shopColors.accent,
                        foregroundColor: context.shopColors.textOnAccent,
                      ),
                      onPressed: canAdd ? () => _addProduct(product) : null,
                      icon: const Icon(Icons.add),
                    ),
                  ),
                  // FEFO hint badge — only shown when a dated batch exists.
                  if (showFefo && earliestExpiry != null)
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 6,
                        right: 6,
                        bottom: 4,
                      ),
                      child: _FefoBadge(expiryDate: earliestExpiry),
                    ),
                ],
              );
            },
          );
        },
      ),
        ),
      ],
    );
  }

  Future<void> _editByPieces(_SaleCartLine line) async {
    final isBn = ref.read(appLocalizationsProvider).isBn;
    final piecesCtrl = TextEditingController();
    final perPackCtrl = TextEditingController(text: '10');
    final ratio = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isBn
              ? '${line.product.name} — পিস থেকে ${line.product.unit}'
              : '${line.product.name} — Pieces to ${line.product.unit}',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: piecesCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isBn ? 'কত পিস বিক্রি?' : 'Pieces sold',
                hintText: isBn ? 'যেমন: ৩' : 'e.g. 3',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: perPackCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isBn
                    ? '১ ${line.product.unit}-এ কত পিস?'
                    : 'Pieces per ${line.product.unit}',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isBn ? 'বাতিল' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final pieces = double.tryParse(piecesCtrl.text.trim()) ?? 0;
              final perPack = double.tryParse(perPackCtrl.text.trim()) ?? 0;
              if (pieces > 0 && perPack > 0) {
                Navigator.of(ctx).pop(pieces / perPack);
              } else {
                Navigator.of(ctx).pop();
              }
            },
            child: Text(isBn ? 'সেট করুন' : 'Apply'),
          ),
        ],
      ),
    );
    piecesCtrl.dispose();
    perPackCtrl.dispose();
    if (ratio == null || ratio <= 0 || !mounted) return;
    final stockCents = _toQuantityCents(line.product.availableStock);
    final calculatedCents = (ratio * 100).round();
    final clamped = calculatedCents.clamp(1, stockCents > 0 ? stockCents : 1);
    setState(() {
      _cart[line.product.id] = _SaleCartLine(
        product: line.product,
        quantityCents: clamped,
      );
    });
    _syncDefaultPaidAmount();
  }

  Future<void> _editByAmount(_SaleCartLine line) async {
    final isBn = ref.read(appLocalizationsProvider).isBn;
    final ctrl = TextEditingController();
    final amount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isBn
              ? '${line.product.name} — কত টাকার?'
              : '${line.product.name} — Enter Amount (৳)',
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            prefixText: '৳ ',
            hintText: isBn ? 'যেমন: ৫০' : 'e.g. 50',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isBn ? 'বাতিল' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = double.tryParse(ctrl.text.trim());
              Navigator.of(ctx).pop(parsed);
            },
            child: Text(isBn ? 'হিসাব করুন' : 'Apply'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (amount == null || amount <= 0 || !mounted) return;
    final stockCents = _toQuantityCents(line.product.availableStock);
    final calculatedCents =
        ((amount / line.product.sellingPrice) * 100).round();
    final clamped = calculatedCents.clamp(1, stockCents > 0 ? stockCents : 1);
    setState(() {
      _cart[line.product.id] = _SaleCartLine(
        product: line.product,
        quantityCents: clamped,
      );
    });
    _syncDefaultPaidAmount();
  }

  Future<void> _scanBarcodeToCart(bool isBn) async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => BarcodeScannerScreen(
          title: isBn ? 'বারকোড স্ক্যান করুন' : 'Scan Barcode',
        ),
      ),
    );
    if (code == null || !mounted) return;
    final products = ref.read(productProvider).products;
    final match = products.where((p) => p.barcode == code).firstOrNull;
    if (match == null) {
      _showMessage(
        isBn
            ? 'বারকোড ($code) পাওয়া যায়নি'
            : 'No product found for barcode $code',
      );
      return;
    }
    _addProduct(match);
    _showMessage(
      isBn ? '${match.name} কার্টে যোগ হয়েছে' : 'Added ${match.name}',
      isError: false,
    );
  }

  Future<void> _startVoiceSale(bool isBn) async {
    final speech = SpeechToText();
    final available = await speech.initialize();
    if (!available || !mounted) {
      _showMessage(
        isBn ? 'ভয়েস ইনপুট চালু করা যায়নি' : 'Speech recognition unavailable',
      );
      return;
    }
    var spoken = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          if (!speech.isListening) {
            speech.listen(
              localeId: isBn ? 'bn_BD' : 'en_US',
              onResult: (result) {
                setModalState(() => spoken = result.recognizedWords);
              },
            );
          }
          return AlertDialog(
            title: Text(isBn ? 'বলে বিক্রি করুন 🎙️' : 'Voice-to-Sale 🎙️'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  spoken.isEmpty
                      ? (isBn
                          ? 'বলুন: যেমন "চাল, সাবান"...'
                          : 'Speak product names...')
                      : spoken,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  speech.stop();
                  Navigator.of(ctx).pop();
                },
                child: Text(isBn ? 'বন্ধ' : 'Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  speech.stop();
                  Navigator.of(ctx).pop();
                },
                child: Text(isBn ? 'কার্টে যোগ করুন' : 'Add to Cart'),
              ),
            ],
          );
        },
      ),
    );
    if (spoken.trim().isEmpty || !mounted) return;
    final lower = spoken.toLowerCase();
    final products = ref.read(productProvider).products;
    var added = 0;
    for (final p in products) {
      if (lower.contains(p.name.toLowerCase())) {
        _addProduct(p);
        added++;
      }
    }
    _showMessage(
      added > 0
          ? (isBn
              ? '$addedটি পণ্য কার্টে যোগ হয়েছে'
              : 'Added $added item(s) to cart')
          : (isBn
              ? '"$spoken" থেকে কোনো পণ্য মেলেনি'
              : 'No matching product for "$spoken"'),
      isError: added == 0,
    );
  }

  Widget _cartItem(_SaleCartLine line) {
    final isLibrary = ref.read(shopTypeProvider) == ShopType.library;
    final lineTotal = _lineTotalCents(
      line.quantityCents,
      _toCents(line.product.sellingPrice),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      elevation: 2,
      color: context.shopColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    line.product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  if (!isLibrary)
                    Text(
                      '\u09F3${_formatMoney(lineTotal)}',
                      style: TextStyle(color: context.shopColors.textSecondary),
                    ),
                ],
              ),
            ),
            if (!isLibrary && line.product.sellingPrice > 0)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: ref.read(appLocalizationsProvider).isBn
                    ? 'পিস → পাতা/প্যাক'
                    : 'Piece to Strip/Pack',
                onPressed: () => _editByPieces(line),
                icon: const Icon(Icons.medication_outlined, size: 20),
              ),
            if (!isLibrary && line.product.sellingPrice > 0)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: ref.read(appLocalizationsProvider).isBn
                    ? 'টাকা দিয়ে ওজন/পরিমাণ'
                    : 'Set by amount (৳)',
                onPressed: () => _editByAmount(line),
                icon: const Icon(Icons.calculate_outlined, size: 20),
              ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: '\u098f\u0995 \u0995\u09ae\u09be\u09a8',
              onPressed: () => _changeQuantity(line, -100),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            InkWell(
              onTap: () => _editQuantity(line),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Text(
                  '${_formatQuantity(line.quantityCents)} ${line.product.unit}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: '\u098f\u0995 \u09ac\u09be\u09dc\u09be\u09a8',
              onPressed: () => _changeQuantity(line, 100),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyCart() => const _InfoCard(
        icon: Icons.shopping_cart_outlined,
        message:
            '\u09ac\u09bf\u0995\u09cd\u09b0\u09bf\u09b0 \u099c\u09a8\u09cd\u09af \u09aa\u09a3\u09cd\u09af \u09af\u09cb\u0997 \u0995\u09b0\u09c1\u09a8',
      );

  Widget _buildSummary({required bool isLibrary}) => Card(
        color: context.shopColors.surface,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: isLibrary
                ? [
                    _summaryRow(
                      'মোট কপি',
                      _formatQuantity(_cart.values.fold<int>(
                        0,
                        (total, line) => total + line.quantityCents,
                      )),
                      bold: true,
                    ),
                  ]
                : [
                    _summaryRow(
                      '\u09b8\u09be\u09ac\u099f\u09cb\u099f\u09be\u09b2',
                      '\u09F3${_formatMoney(_subtotalCents)}',
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Expanded(child: Text('\u099b\u09be\u09dc')),
                        SizedBox(
                          width: 130,
                          child: TextField(
                            controller: _discountController,
                            textAlign: TextAlign.end,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            inputFormatters: _moneyInputFormatters,
                            decoration: const InputDecoration(
                              prefixText: '\u09F3 ',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    _summaryRow(
                      '\u09ae\u09cb\u099f \u09aa\u09cd\u09b0\u09a6\u09c7\u09df',
                      '\u09F3${_formatMoney(_payableCents)}',
                      bold: true,
                    ),
                  ],
          ),
        ),
      );

  Widget _buildPaymentSection() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                initialValue: _paymentMethod,
                decoration: const InputDecoration(
                  labelText:
                      '\u09aa\u09c7\u09ae\u09c7\u09a8\u09cd\u099f \u09aa\u09a6\u09cd\u09a7\u09a4\u09bf',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'cash',
                    child: Text('\u09a8\u0997\u09a6 (Cash)'),
                  ),
                  DropdownMenuItem(
                    value: 'bkash',
                    child: Text('\u09ac\u09bf\u0995\u09be\u09b6 (Bkash)'),
                  ),
                  DropdownMenuItem(
                    value: 'nagad',
                    child: Text('\u09a8\u0997\u09a6 (Nagad)'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _paymentMethod = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _paidController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _moneyInputFormatters,
                onChanged: (_) => _paidAmountEdited = true,
                decoration: const InputDecoration(
                  labelText: '\u099c\u09ae\u09be \u099f\u09be\u0995\u09be',
                  prefixText: '\u09F3 ',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildCustomerSelector(
    List<CustomerModel> customers,
    bool isLibrary,
    bool isBn,
  ) =>
      DropdownButtonFormField<String>(
        value: _selectedCustomerDocId ?? '',
        decoration: InputDecoration(
          labelText: isLibrary
              ? (isBn ? 'সদস্য নির্বাচন করুন *' : 'Select member *')
              : (isBn
                  ? 'গ্রাহক (বাকি হলে নির্বাচন করুন)'
                  : 'Customer (required for due)'),
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.person_outline),
        ),
        items: [
          DropdownMenuItem<String>(
            value: '',
            child: Text(isBn ? 'নির্বাচন করা হয়নি' : 'Walk-in / none'),
          ),
          ...customers.map((customer) => DropdownMenuItem<String>(
                value: customer.docId,
                child: Text(customer.name, overflow: TextOverflow.ellipsis),
              )),
        ],
        onChanged: (value) => setState(
          () => _selectedCustomerDocId =
              value == null || value.isEmpty ? null : value,
        ),
      );

  Widget _summaryRow(String label, String value, {bool bold = false}) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null,
          ),
          Text(
            value,
            style: bold
                ? const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)
                : null,
          ),
        ],
      );

  Widget _sectionTitle(String text) => Text(
        text,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.bold,
          color: context.shopColors.textPrimary,
        ),
      );

  String _formatDate(DateTime date, bool isBn) {
    var value = '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    if (isBn) {
      const latin = '0123456789';
      const bengali = '০১২৩৪৫৬৭৮৯';
      for (var i = 0; i < latin.length; i++) {
        value = value.replaceAll(latin[i], bengali[i]);
      }
    }
    return value;
  }
}

class _SaleCartLine {
  const _SaleCartLine({required this.product, required this.quantityCents});
  final ProductModel product;
  final int quantityCents;

  _SaleCartLine copyWith({int? quantityCents}) => _SaleCartLine(
        product: product,
        quantityCents: quantityCents ?? this.quantityCents,
      );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: context.shopColors.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: context.shopColors.textSecondary),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      );

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<IconData>('icon', icon));
    properties.add(StringProperty('message', message));
    properties.add(StringProperty('actionLabel', actionLabel));
    properties.add(ObjectFlagProperty<VoidCallback?>.has('onAction', onAction));
  }
}

// =============================================================================
// Feature 2: FEFO badge widget
// =============================================================================

/// Shows a compact orange hint strip: "এই ব্যাচটি আগে বিক্রি করুন (মেয়াদ: DD/MM/YY)"
class _FefoBadge extends StatelessWidget {
  const _FefoBadge({required this.expiryDate});
  final DateTime expiryDate;

  @override
  Widget build(BuildContext context) {
    final d = expiryDate;
    final dateStr =
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year.toString().substring(2)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: context.shopColors.accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
            color: context.shopColors.accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 12,
            color: context.shopColors.accent,
          ),
          const SizedBox(width: 4),
          Text(
            'এই ব্যাচটি আগে বিক্রি করুন (মেয়াদ: $dateStr)',
            style: TextStyle(
              fontSize: 11,
              color: context.shopColors.accentDark,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<DateTime>('expiryDate', expiryDate));
  }
}

// =============================================================================
// Money / quantity helpers (unchanged)
// =============================================================================
final _moneyInputFormatters = <TextInputFormatter>[
  const LocalizedDigitInputFormatter(),
  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
];

// =============================================================================
// Feature 2: FEFO hint provider
// =============================================================================

/// Fetches the earliest non-expired expiry date for a product's active batches.
/// Returns null if no dated batches exist (no hint needed).
/// Uses a family provider keyed by the Firestore product doc id (String).
final _fefoHintProvider =
    FutureProvider.family<DateTime?, String>((ref, productDocId) async {
  if (productDocId.isEmpty) return null;
  try {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    final snap = await FirebaseFirestore.instance
        .collection('shops')
        .doc(uid)
        .collection('batches')
        .where('product_id', isEqualTo: productDocId)
        .get();

    DateTime? earliest;
    var eligibleBatchCount = 0;
    for (final doc in snap.docs) {
      final data = doc.data();
      final active = data['is_active'] as bool? ?? true;
      final qty = (data['quantity'] as num?)?.toDouble() ?? 0;
      if (!active || qty <= 0) continue;
      final raw = data['expiry_date'];
      DateTime? expiry;
      if (raw is Timestamp) expiry = raw.toDate();
      if (expiry == null) continue;
      // Skip already-expired batches — the FEFO hint is about "sell this first"
      // among current stock, not about promoting expired goods.
      final today = DateTime.now();
      if (expiry.isBefore(DateTime(today.year, today.month, today.day))) {
        continue;
      }
      eligibleBatchCount++;
      if (earliest == null || expiry.isBefore(earliest)) earliest = expiry;
    }
    // A single batch needs no allocation hint; show the badge when there is a
    // choice to make and FEFO identifies which expiry should be consumed first.
    return eligibleBatchCount > 1 ? earliest : null;
  } catch (_) {
    return null;
  }
});

int _toCents(double amount) => (amount * 100).round();

int _toQuantityCents(double quantity) => (quantity * 100).round();

int _lineTotalCents(int quantityCents, int unitPriceCents) =>
    (quantityCents * unitPriceCents + 50) ~/ 100;

int? _parseCents(String input) {
  final match = RegExp(r'^(\d+)(?:\.(\d{0,2}))?$').firstMatch(input.trim());
  if (match == null) return null;
  final whole = int.tryParse(match.group(1)!);
  final fraction = int.tryParse((match.group(2) ?? '').padRight(2, '0')) ?? 0;
  return whole == null ? null : whole * 100 + fraction;
}

String _formatMoney(int cents) =>
    '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';

String _formatQuantity(int quantityCents) {
  final whole = quantityCents ~/ 100;
  final fraction = quantityCents % 100;
  if (fraction == 0) return '$whole';
  if (fraction % 10 == 0) return '$whole.${fraction ~/ 10}';
  return '$whole.${fraction.toString().padLeft(2, '0')}';
}
