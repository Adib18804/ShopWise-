import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../models/sale_model.dart';
import '../models/sale_request.dart';
import '../repositories/sales_repository.dart';
import '../services/notification_service.dart';

class SalesState {
  const SalesState({
    this.isLoading = false,
    this.sale,
    this.error,
    this.successMessage,
  });
  final bool isLoading;
  final SaleModel? sale;
  final String? error;
  final String? successMessage;
}

class SalesController extends StateNotifier<SalesState> {
  SalesController(this._repository) : super(const SalesState());
  final SalesRepository _repository;

  Future<bool> processSale(SaleRequest request) async {
    state = const SalesState(isLoading: true);
    try {
      final sale = await _repository.processSale(request);
      state = SalesState(
        sale: sale,
        successMessage:
            'বিক্রয় সফলভাবে সম্পন্ন হয়েছে',
      );
      // Fire stock-out notifications for any product that just fell to or
      // below its minimum stock level.  This runs after the sale commits so
      // the shopkeeper sees the alert in the same session.
      _triggerPostSaleStockAlerts(sale);
      return true;
    } catch (error) {
      state = SalesState(
        error: error is ApiException ? error.message : error.toString(),
      );
      return false;
    }
  }

  /// Checks each sold product's current stock against its minimum and fires
  /// a local notification for any that are at or below the threshold.
  /// Runs asynchronously — sale result is not affected by any error here.
  void _triggerPostSaleStockAlerts(SaleModel sale) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || sale.items.isEmpty) return;

    Future(() async {
      try {
        final fs = FirebaseFirestore.instance;
        final productsCol =
            fs.collection('shops').doc(uid).collection('products');

        // Collect unique product docIds sold.
        final soldDocIds = sale.items
            .map((i) => i.productDocId)
            .whereType<String>()
            .toSet();
        if (soldDocIds.isEmpty) return;

        var lowCount = 0;
        for (final docId in soldDocIds) {
          final snap = await productsCol.doc(docId).get();
          if (!snap.exists) continue;
          final data = snap.data()!;
          final total = (data['total_stock'] as num?)?.toDouble() ?? 0;
          final issued = (data['issued_stock'] as num?)?.toDouble() ?? 0;
          final minimum = (data['minimum_stock'] as num?)?.toDouble() ?? 0;
          final available = (total - issued).clamp(0.0, double.infinity);
          // Alert if available stock is at or below minimum (and minimum > 0),
          // or if the product is completely out of stock.
          if (available <= 0 || (minimum > 0 && available <= minimum)) {
            lowCount++;
          }
        }

        if (lowCount > 0) {
          await NotificationService.instance.showStockOutWarning(lowCount);
        }
      } catch (_) {
        // Post-sale alerts are best-effort — never rethrow.
      }
    });
  }

  void clearResult() => state = const SalesState();
}

final salesRepositoryProvider = Provider<SalesRepository>(
  (ref) => SalesRepository(),
);

final salesProvider = StateNotifierProvider<SalesController, SalesState>(
  (ref) => SalesController(ref.watch(salesRepositoryProvider)),
);
