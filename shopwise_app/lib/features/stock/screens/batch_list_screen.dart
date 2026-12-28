import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/shopwise_palette.dart';
import '../../../models/batch_model.dart';
import '../../../models/product_model.dart';
import '../../../providers/batch_provider.dart';
import 'batch_detail_screen.dart';
import 'batch_form_screen.dart';
import 'fefo_screen.dart';
import 'stock_history_screen.dart';

class BatchListScreen extends ConsumerStatefulWidget {
  const BatchListScreen({required this.product, super.key});
  final ProductModel product;

  @override
  ConsumerState<BatchListScreen> createState() => _BatchListScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<ProductModel>('product', product));
  }
}

class _BatchListScreenState extends ConsumerState<BatchListScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
        () => ref.read(batchProvider(widget.product.id).notifier).load());
  }

  Future<void> _openAddBatch() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => BatchFormScreen(
          productId: widget.product.id,
          productName: widget.product.name,
          unit: widget.product.unit,
        ),
      ),
    );
    if ((saved ?? false) && mounted) {
      await ref.read(batchProvider(widget.product.id).notifier).load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(batchProvider(widget.product.id));
    final notifier = ref.read(batchProvider(widget.product.id).notifier);
    return Scaffold(
      appBar: AppBar(
        title: const Text('স্টক ও ব্যাচ'),
        backgroundColor: context.shopColors.primary,
        foregroundColor: context.shopColors.textOnPrimary,
        actions: [
          IconButton(
            tooltip: 'স্টক ইতিহাস',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => StockHistoryScreen(
                    productId: widget.product.id,
                    productName: widget.product.name),
              ),
            ),
          ),
          IconButton(
            tooltip: 'FEFO পরামর্শ',
            icon: const Icon(Icons.sort),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FefoScreen(
                    productId: widget.product.id,
                    productName: widget.product.name),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SizedBox(
          height: 56,
          child: FilledButton.icon(
            onPressed: _openAddBatch,
            icon: const Icon(Icons.add_rounded, size: 24),
            label: const Text(
              'স্টক যোগ করুন',
              softWrap: true,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: context.shopColors.accent,
              foregroundColor: context.shopColors.textOnPrimary,
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: notifier.load,
        child: state.isLoading && state.batches.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  Card(
                    child: ListTile(
                      leading:
                          const CircleAvatar(child: Icon(Icons.inventory_2)),
                      title: Text(widget.product.name,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                          'মোট স্টক: ${_quantity(state.currentStock)} ${widget.product.unit}'),
                    ),
                  ),
                  if (state.error != null)
                    Card(
                      color: Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.errorContainer : Colors.red.shade50,
                      child: ListTile(
                        leading:
                            const Icon(Icons.error_outline, color: Colors.red),
                        title: Text(state.error!),
                        trailing: IconButton(
                            icon: const Icon(Icons.refresh),
                            onPressed: notifier.load),
                      ),
                    ),
                  if (!state.isLoading && state.batches.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 48),
                      child:
                          Center(child: Text('কোনো ব্যাচ নেই। স্টক যোগ করুন।')),
                    ),
                  ...state.batches.map(
                    (batch) => _BatchCard(
                      batch: batch,
                      unit: widget.product.unit,
                      onTap: () async {
                        final changed = await Navigator.of(context).push<bool>(
                          MaterialPageRoute<bool>(
                            builder: (_) => BatchDetailScreen(
                                product: widget.product, batch: batch),
                          ),
                        );
                        if ((changed ?? false) && mounted)
                          await notifier.load();
                      },
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  static String _quantity(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2);
}

class _BatchCard extends StatelessWidget {
  const _BatchCard(
      {required this.batch, required this.unit, required this.onTap});
  final BatchModel batch;
  final String unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = batch.status ?? 'ACTIVE';
    final color = switch (status) {
      'EXPIRED' => Colors.red,
      'NEAR_EXPIRY' => Colors.deepOrange,
      'LOW_STOCK' => Colors.orange,
      'DEPLETED' => Colors.grey,
      _ => Colors.green,
    };
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: ListTile(
        onTap: onTap,
        title: Text(batch.batchNumber?.isNotEmpty ?? false
            ? batch.batchNumber!
            : 'ব্যাচ #${batch.id}'),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'পরিমাণ: ${batch.quantity} $unit  •  ক্রয়: ৳${batch.purchasePrice.toStringAsFixed(2)}'),
              const SizedBox(height: 5),
              Text(batch.expiryStatusText),
            ],
          ),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.circle, color: color, size: 13),
            const SizedBox(height: 4),
            Text(_statusLabel(status),
                style: TextStyle(color: color, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  String _statusLabel(String status) => switch (status) {
        'EXPIRED' => 'মেয়াদ শেষ',
        'NEAR_EXPIRY' => 'মেয়াদ আসন্ন',
        'LOW_STOCK' => 'কম স্টক',
        'DEPLETED' => 'শেষ',
        _ => 'সক্রিয়',
      };

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<BatchModel>('batch', batch));
    properties.add(StringProperty('unit', unit));
    properties.add(ObjectFlagProperty<VoidCallback>.has('onTap', onTap));
  }
}
