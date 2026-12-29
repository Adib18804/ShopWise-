import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/bd_product_catalog.dart';
import '../../../widgets/barcode_scanner_screen.dart';

import '../../../core/theme/shopwise_palette.dart';
import '../../../core/localized_digit_input_formatter.dart';
import '../../../features/auth/widgets/auth_button.dart';
import '../../../features/auth/widgets/auth_text_field.dart';
import '../../../models/product_model.dart';
import '../../../models/shop_model.dart';
import '../../../providers/category_provider.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/shop_provider.dart';

/// Product form screen (add/edit)
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.product});
  final ProductModel? product;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<ProductModel?>('product', product));
  }
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _skuController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _authorController = TextEditingController();
  final _isbnController = TextEditingController();
  final _sellingPriceController = TextEditingController();
  final _purchasePriceController = TextEditingController();
  final _minimumStockController = TextEditingController();
  final _targetStockDaysController = TextEditingController();

  int? _selectedCategoryId;
  String _selectedUnit = 'piece';
  bool _isSubmitting = false;

  final List<Map<String, String>> _units = [
    {'value': 'piece', 'label': 'টি'},
    {'value': 'kg', 'label': 'কেজি'},
    {'value': 'liter', 'label': 'লিটার'},
    {'value': 'packet', 'label': 'প্যাকেট'},
    {'value': 'box', 'label': 'বক্স'},
    {'value': 'dozen', 'label': 'ডজন'},
  ];

  bool get isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    // Load categories
    Future.microtask(
        () => ref.read(categoryProvider.notifier).loadCategories());

    if (isEditing) {
      _nameController.text = widget.product!.name;
      _skuController.text = widget.product!.sku ?? '';
      _barcodeController.text = widget.product!.barcode ?? '';
      _authorController.text = widget.product!.author ?? '';
      _isbnController.text = widget.product!.isbn ?? '';
      _selectedCategoryId = widget.product!.categoryId;
      _selectedUnit = widget.product!.unit;
      _sellingPriceController.text = widget.product!.sellingPrice.toString();
      _purchasePriceController.text =
          widget.product!.defaultPurchasePrice.toString();
      _minimumStockController.text = widget.product!.minimumStock.toString();
      _targetStockDaysController.text =
          widget.product!.targetStockDays.toString();
    } else {
      _sellingPriceController.text = '';
      _purchasePriceController.text = '0';
      _minimumStockController.text = '0';
      _targetStockDaysController.text = '7';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _authorController.dispose();
    _isbnController.dispose();
    _sellingPriceController.dispose();
    _purchasePriceController.dispose();
    _minimumStockController.dispose();
    _targetStockDaysController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    final isLibrary = ref.read(shopTypeProvider) == ShopType.library;
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedCategoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ক্যাটাগরি নির্বাচন করুন'),
          backgroundColor: context.shopColors.error,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final success = isEditing
        ? await ref.read(productProvider.notifier).updateProduct(
              id: widget.product!.id,
              categoryId: _selectedCategoryId,
              name: _nameController.text.trim(),
              sku: _skuController.text.trim().isEmpty
                  ? null
                  : _skuController.text.trim(),
              barcode: _barcodeController.text.trim().isEmpty
                  ? null
                  : _barcodeController.text.trim(),
              author: isLibrary ? _authorController.text.trim() : null,
              isbn: isLibrary ? _isbnController.text.trim() : null,
              unit: _selectedUnit,
              sellingPrice: double.parse(_sellingPriceController.text),
              defaultPurchasePrice: isLibrary
                  ? (widget.product?.defaultPurchasePrice ?? 0)
                  : double.parse(_purchasePriceController.text),
              minimumStock: double.parse(_minimumStockController.text),
              targetStockDays: int.parse(_targetStockDaysController.text),
            )
        : await ref.read(productProvider.notifier).createProduct(
              categoryId: _selectedCategoryId!,
              name: _nameController.text.trim(),
              sku: _skuController.text.trim().isEmpty
                  ? null
                  : _skuController.text.trim(),
              barcode: _barcodeController.text.trim().isEmpty
                  ? null
                  : _barcodeController.text.trim(),
              author: isLibrary ? _authorController.text.trim() : null,
              isbn: isLibrary ? _isbnController.text.trim() : null,
              unit: _selectedUnit,
              sellingPrice: double.parse(_sellingPriceController.text),
              defaultPurchasePrice:
                  isLibrary ? 0 : double.parse(_purchasePriceController.text),
              minimumStock: double.parse(_minimumStockController.text),
              targetStockDays: int.parse(_targetStockDaysController.text),
            );

    setState(() => _isSubmitting = false);

    if (!mounted) return;

    if (success) {
      Navigator.of(context).pop(true);
    } else {
      final error = ref.read(productProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'অপারেশন ব্যর্থ'),
          backgroundColor: context.shopColors.error,
        ),
      );
    }
  }

  Future<void> _showBdCatalogPicker(BuildContext context, bool isBn) async {
    String query = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = bdCommonProductCatalog.where((item) {
            if (query.trim().isEmpty) return true;
            final q = query.trim().toLowerCase();
            return item.nameBn.toLowerCase().contains(q) ||
                item.nameEn.toLowerCase().contains(q) ||
                item.categoryTag.toLowerCase().contains(q);
          }).toList(growable: false);

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            maxChildSize: 0.9,
            builder: (ctx, scrollController) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: isBn
                          ? 'পণ্য খুঁজুন (যেমন: চাল, তেল, নাপা)...'
                          : 'Search BD catalog (e.g. rice, oil, napa)...',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (v) => setModalState(() => query = v),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    controller: scrollController,
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (ctx, index) {
                      final item = filtered[index];
                      return ListTile(
                        title: Text(isBn ? item.nameBn : item.nameEn),
                        subtitle: Text(
                          '${item.categoryTag} · ${item.unit} · ৳${item.defaultSellingPrice.toStringAsFixed(0)}',
                        ),
                        trailing: const Icon(Icons.add_circle_outline),
                        onTap: () {
                          _nameController.text =
                              isBn ? item.nameBn : item.nameEn;
                          _sellingPriceController.text =
                              item.defaultSellingPrice.toStringAsFixed(0);
                          _purchasePriceController.text =
                              item.defaultPurchasePrice.toStringAsFixed(0);
                          Navigator.of(ctx).pop();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoryState = ref.watch(categoryProvider);
    final isPharmacy = ref.watch(shopTypeProvider) == ShopType.pharmacy;
    final isLibrary = ref.watch(shopTypeProvider) == ShopType.library;
    final isBn = ref.watch(appLocalizationsProvider).isBn;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing
              ? (isBn ? 'পণ্য সম্পাদনা' : 'Edit Product')
              : (isBn ? 'নতুন পণ্য' : 'New Product'),
        ),
        backgroundColor: context.shopColors.primary,
        foregroundColor: context.shopColors.textOnPrimary,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isEditing && !isLibrary) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isSubmitting
                        ? null
                        : () => _showBdCatalogPicker(context, isBn),
                    icon: const Icon(Icons.flash_on_outlined),
                    label: Text(
                      isBn
                          ? 'BD ক্যাটালগ থেকে দ্রুত বাছুন (জিরো-টাইপিং)'
                          : 'Quick Pick from BD Catalog',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              // Name field
              AuthTextField(
                controller: _nameController,
                label: isBn ? 'পণ্যের নাম *' : 'Product Name *',
                hint: isBn ? 'যেমন: দুধ, চাল' : 'e.g. Milk, Rice',
                prefixIcon: const Icon(Icons.inventory_2),
                enabled: !_isSubmitting,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return isBn ? 'পণ্যের নাম প্রয়োজন' : 'Product name is required';
                  }
                  if (value.trim().length < 2) {
                    return 'পণ্যের নাম কমপক্ষে ২ অক্ষর হতে হবে';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Category dropdown
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ক্যাটাগরি *',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.shopColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: _isSubmitting
                          ? context.shopColors.disabled
                          : context.shopColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.shopColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: _selectedCategoryId,
                        isExpanded: true,
                        hint: const Text('ক্যাটাগরি নির্বাচন করুন'),
                        icon: const Icon(Icons.arrow_drop_down),
                        items: categoryState.categories
                            .map(
                              (category) => DropdownMenuItem<int>(
                                value: category.id,
                                child: Text(category.name),
                              ),
                            )
                            .toList(),
                        onChanged: _isSubmitting
                            ? null
                            : (value) {
                                setState(() => _selectedCategoryId = value);
                              },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // SKU and barcode fields
              AuthTextField(
                controller: _skuController,
                label: 'SKU (ঐচ্ছিক)',
                hint: 'পণ্যের কোড',
                prefixIcon: const Icon(Icons.qr_code_2),
                enabled: !_isSubmitting,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AuthTextField(
                      controller: _barcodeController,
                      label: isBn ? 'বারকোড (ঐচ্ছিক)' : 'Barcode (Optional)',
                      hint: isBn ? 'পণ্যের বারকোড' : 'Product barcode',
                      prefixIcon: const Icon(Icons.qr_code),
                      enabled: !_isSubmitting,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: isBn ? 'ক্যামেরা দিয়ে স্ক্যান' : 'Scan barcode',
                    onPressed: _isSubmitting
                        ? null
                        : () async {
                            final code = await Navigator.of(context).push<String>(
                              MaterialPageRoute<String>(
                                builder: (_) => BarcodeScannerScreen(
                                  title: isBn
                                      ? 'বারকোড স্ক্যান করুন'
                                      : 'Scan Barcode',
                                ),
                              ),
                            );
                            if (code != null && mounted) {
                              _barcodeController.text = code;
                            }
                          },
                    icon: const Icon(Icons.qr_code_scanner),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (isLibrary) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    isBn ? 'বইয়ের তথ্য' : 'Book Details',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: context.shopColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AuthTextField(
                  controller: _authorController,
                  label: isBn ? 'লেখক' : 'Author',
                  hint: isBn ? 'লেখকের নাম' : 'Author name',
                  keyboardType: TextInputType.name,
                  prefixIcon: const Icon(Icons.person_outline),
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: 12),
                AuthTextField(
                  controller: _isbnController,
                  label: 'ISBN',
                  hint: 'ISBN',
                  prefixIcon: const Icon(Icons.menu_book_outlined),
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: 16),
              ],

              // Unit dropdown
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'একক *',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.shopColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: _isSubmitting
                          ? context.shopColors.disabled
                          : context.shopColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.shopColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedUnit,
                        isExpanded: true,
                        icon: const Icon(Icons.arrow_drop_down),
                        items: _units
                            .map(
                              (unit) => DropdownMenuItem<String>(
                                value: unit['value'],
                                child: Text(unit['label']!),
                              ),
                            )
                            .toList(),
                        onChanged: _isSubmitting
                            ? null
                            : (value) {
                                if (value != null) {
                                  setState(() => _selectedUnit = value);
                                }
                              },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Prices and stock policy
              AuthTextField(
                controller: _sellingPriceController,
                label: 'বিক্রয় মূল্য *',
                hint: '0.00',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: const [LocalizedDigitInputFormatter()],
                prefixIcon: const Icon(Icons.sell),
                enabled: !_isSubmitting,
                validator: _validatePositiveDecimal('বিক্রয় মূল্য'),
              ),
              const SizedBox(height: 16),
              if (!isLibrary) ...[
                AuthTextField(
                  controller: _purchasePriceController,
                  label: 'সাধারণ ক্রয় মূল্য *',
                  hint: '0.00',
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const [LocalizedDigitInputFormatter()],
                  prefixIcon: const Icon(Icons.shopping_bag),
                  enabled: !_isSubmitting,
                  validator: _validateNonNegativeDecimal('ক্রয় মূল্য'),
                ),
                const SizedBox(height: 16),
              ],
              AuthTextField(
                controller: _minimumStockController,
                label: 'সর্বনিম্ন স্টক',
                hint: 'স্টক কম হলে সতর্কতা',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: const [LocalizedDigitInputFormatter()],
                prefixIcon: const Icon(Icons.notification_important),
                enabled: !_isSubmitting,
                validator: _validateNonNegativeDecimal('সর্বনিম্ন স্টক'),
              ),
              const SizedBox(height: 16),
              AuthTextField(
                controller: _targetStockDaysController,
                label: 'লক্ষ্য স্টক দিন',
                hint: '7',
                keyboardType: TextInputType.number,
                prefixIcon: const Icon(Icons.calendar_today),
                enabled: !_isSubmitting,
                validator: (value) {
                  final number = int.tryParse(value ?? '');
                  if (number == null || number < 1)
                    return 'কমপক্ষে ১ দিন লিখুন';
                  return null;
                },
              ),
              if (isPharmacy) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.shopColors.accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color:
                            context.shopColors.accent.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.medication_outlined,
                          color: context.shopColors.accentDark),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isBn
                              ? 'ওষুধের স্টক যোগ করার সময় ব্যাচ নম্বর ও মেয়াদ শেষের তারিখ দিতে হবে।'
                              : 'Enter a batch number and expiry date when adding medicine stock.',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 32),

              // Submit button
              AuthButton(
                text: isEditing ? 'সংরক্ষণ করুন' : 'তৈরি করুন',
                onPressed: _handleSubmit,
                isLoading: _isSubmitting,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? Function(String?) _validateNonNegativeDecimal(String label) =>
      (value) {
        final number = double.tryParse(value ?? '');
        if (number == null || number < 0) return 'সঠিক $label লিখুন';
        return null;
      };

  String? Function(String?) _validatePositiveDecimal(String label) => (value) {
        final number = double.tryParse(value ?? '');
        if (number == null || number <= 0) return 'শূন্যের বেশি $label লিখুন';
        return null;
      };

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<bool>('isEditing', isEditing));
  }
}
