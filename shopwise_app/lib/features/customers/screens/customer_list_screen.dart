import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/shopwise_palette.dart';
import '../../../core/localized_digit_input_formatter.dart';
import '../../../models/customer_model.dart';
import '../../../models/shop_model.dart';
import '../../../providers/customer_provider.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/shop_provider.dart';
import '../../../repositories/customer_repository.dart';

/// Baki Khata — shows every customer with their outstanding balance.
/// FAB opens the "New Customer" form; tapping a card opens "Record Payment".
class CustomerListScreen extends ConsumerStatefulWidget {
  const CustomerListScreen({super.key});

  @override
  ConsumerState<CustomerListScreen> createState() => _CustomerListScreenState();
}

class _CustomerListScreenState extends ConsumerState<CustomerListScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(customerProvider.notifier).init());
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(appLocalizationsProvider);
    final state = ref.watch(customerProvider);
    final isLibrary = ref.watch(shopTypeProvider) == ShopType.library;

    return Scaffold(
      backgroundColor: context.shopColors.background,
      appBar: AppBar(
        title: Text(
          isLibrary
              ? (l.isBn ? 'সদস্য' : 'Members')
              : (l.isBn ? 'বাকি খাতা' : 'Customer Credit (Baki)'),
        ),
        backgroundColor: context.shopColors.primary,
        foregroundColor: context.shopColors.textOnPrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(customerProvider.notifier).refresh(),
          ),
        ],
      ),
      body: _body(context, l, state, isLibrary: isLibrary),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.shopColors.primary,
        icon: Icon(
          Icons.person_add_rounded,
          color: context.shopColors.textOnPrimary,
        ),
        label: Text(
          isLibrary
              ? (l.isBn ? 'নতুন সদস্য' : 'New Member')
              : (l.isBn ? 'নতুন গ্রাহক' : 'New Customer'),
          style: TextStyle(color: context.shopColors.textOnPrimary),
        ),
        onPressed: () =>
            _showNewCustomerSheet(context, l, isLibrary: isLibrary),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l,
    CustomerState state, {
    required bool isLibrary,
  }) {
    if (state.isLoading && state.customers.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // Show error snackbar
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (state.error != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(state.error!),
            backgroundColor: context.shopColors.error,
          ),
        );
        ref.read(customerProvider.notifier).clearMessages();
      }
      if (state.successMessage != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(state.successMessage!),
            backgroundColor: context.shopColors.success,
          ),
        );
        ref.read(customerProvider.notifier).clearMessages();
      }
    });

    // Summary banner — total outstanding across all customers
    final totalDue = state.customers.fold<double>(
      0,
      (sum, c) => sum + c.totalDue,
    );
    final hasDue = totalDue > 0.005;

    return Column(
      children: [
        if (hasDue)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  context.shopColors.riskMedium.withValues(alpha: 0.85),
                  context.shopColors.riskHigh.withValues(alpha: 0.85),
                ],
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.account_balance_wallet_outlined,
                  color: context.shopColors.textOnAccent,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l.isBn
                        ? 'মোট বাকি: ${l.formatAmount(totalDue)}'
                        : 'Total outstanding: ${l.formatAmount(totalDue)}',
                    style: TextStyle(
                      color: context.shopColors.textOnAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: state.customers.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.people_outline,
                        size: 72,
                        color: context.shopColors.textDisabled,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        isLibrary
                            ? (l.isBn ? 'কোনো সদস্য নেই' : 'No members yet')
                            : (l.isBn ? 'কোনো গ্রাহক নেই' : 'No customers yet'),
                        style: TextStyle(
                          fontSize: 18,
                          color: context.shopColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () =>
                      ref.read(customerProvider.notifier).refresh(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                    itemCount: state.customers.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final customer = state.customers[index];
                      final shopName =
                          ref.read(shopProvider).shop?.shopName ?? 'ShopWise';
                      return _CustomerCard(
                        customer: customer,
                        l: l,
                        onPayment: () =>
                            _showPaymentSheet(context, customer, l),
                        onHistory: () =>
                            _showPaymentHistory(context, customer, l),
                        onCall: () => _callCustomer(context, customer, l),
                        onMessage: () => _messageCustomer(
                          context,
                          customer,
                          l,
                          shopName: shopName,
                        ),
                        onWhatsApp: () => _whatsappCustomer(
                          context,
                          customer,
                          l,
                          shopName: shopName,
                        ),
                        onContact: () => _showContactSheet(
                          context,
                          customer,
                          l,
                          shopName,
                        ),
                        onDelete: () => _confirmDelete(context, customer, l),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _callCustomer(
    BuildContext context,
    CustomerModel customer,
    AppLocalizations l,
  ) async {
    if (customer.phone.trim().isEmpty) {
      _showContactError(context, l.isBn ? 'ফোন নম্বর নেই' : 'No phone number');
      return;
    }
    final launched = await launchUrl(
      Uri(scheme: 'tel', path: customer.phone.trim()),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      _showContactError(
        context,
        l.isBn ? 'কল অ্যাপ খোলা যায়নি' : 'Unable to open dialer',
      );
    }
  }

  Future<void> _messageCustomer(
    BuildContext context,
    CustomerModel customer,
    AppLocalizations l, {
    required String shopName,
  }) async {
    if (customer.phone.trim().isEmpty) {
      _showContactError(context, l.isBn ? 'ফোন নম্বর নেই' : 'No phone number');
      return;
    }
    final message = l.isBn
        ? 'আসসালামু আলাইকুম, আপনার $shopName-এ ${l.formatAmount(customer.totalDue)} টাকা বাকি আছে। অনুগ্রহ করে পরিশোধ করুন।'
        : 'Assalamu Alaikum, you have ${l.formatAmount(customer.totalDue)} due at $shopName. Please make the payment.';
    final launched = await launchUrl(
      Uri(
        scheme: 'sms',
        path: customer.phone.trim(),
        queryParameters: {'body': message},
      ),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      _showContactError(
        context,
        l.isBn ? 'মেসেজ অ্যাপ খোলা যায়নি' : 'Unable to open messaging app',
      );
    }
  }

  Future<void> _whatsappCustomer(
    BuildContext context,
    CustomerModel customer,
    AppLocalizations l, {
    required String shopName,
  }) async {
    final rawPhone = customer.phone.trim();
    if (rawPhone.isEmpty) {
      _showContactError(context, l.isBn ? 'ফোন নম্বর নেই' : 'No phone number');
      return;
    }
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final normalized = digits.startsWith('01') && digits.length == 11
        ? '88$digits'
        : digits;
    final message = l.isBn
        ? 'আসসালামু আলাইকুম, আপনার $shopName-এ ${l.formatAmount(customer.totalDue)} টাকা বাকি আছে। অনুগ্রহ করে পরিশোধ করুন।'
        : 'Assalamu Alaikum, you have ${l.formatAmount(customer.totalDue)} due at $shopName. Please make the payment.';
    final uri = Uri.parse(
      'https://wa.me/$normalized?text=${Uri.encodeComponent(message)}',
    );
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      _showContactError(
        context,
        l.isBn ? 'WhatsApp খোলা যায়নি' : 'Unable to open WhatsApp',
      );
    }
  }

  void _showContactSheet(
    BuildContext context,
    CustomerModel customer,
    AppLocalizations l,
    String shopName,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          decoration: BoxDecoration(
            color: sheetContext.shopColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                customer.name,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.shopColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l.formatAmount(customer.totalDue),
                style: TextStyle(
                  color: context.shopColors.riskHigh,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _callCustomer(context, customer, l);
                      },
                      icon: const Icon(Icons.call),
                      label: Text(l.isBn ? 'কল' : 'Call'),
                      style: FilledButton.styleFrom(
                        backgroundColor: context.shopColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _messageCustomer(
                          context,
                          customer,
                          l,
                          shopName: shopName,
                        );
                      },
                      icon: const Icon(Icons.sms_outlined),
                      label: Text(l.isBn ? 'মেসেজ' : 'Message'),
                      style: FilledButton.styleFrom(
                          backgroundColor: context.shopColors.accent),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showContactError(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ───────────────────────────────────────────────────── New customer sheet ──

  void _showNewCustomerSheet(
    BuildContext context,
    AppLocalizations l, {
    required bool isLibrary,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) => _NewCustomerSheet(l: l, isLibrary: isLibrary),
    );
  }

  // ─────────────────────────────────────────────────── Record payment sheet ──

  void _showPaymentSheet(
    BuildContext context,
    CustomerModel customer,
    AppLocalizations l,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) => SingleChildScrollView(
          child: _RecordPaymentSheet(customer: customer, l: l)),
    );
  }

  void _showPaymentHistory(
    BuildContext context,
    CustomerModel customer,
    AppLocalizations l,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Container(
          height: MediaQuery.sizeOf(sheetContext).height * 0.7,
          decoration: BoxDecoration(
            color: sheetContext.shopColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  l.isBn
                      ? '${customer.name}-এর পেমেন্ট ইতিহাস'
                      : '${customer.name} payment history',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream:
                      CustomerRepository().paymentHistoryStream(customer.docId),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Text(l.isBn
                            ? 'পেমেন্ট ইতিহাস লোড করা যায়নি'
                            : 'Could not load payment history'),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final payments = snapshot.data!.docs;
                    if (payments.isEmpty) {
                      return Center(
                        child: Text(l.isBn
                            ? 'এখনো কোনো পেমেন্ট রেকর্ড নেই'
                            : 'No recorded payments yet'),
                      );
                    }
                    return ListView.builder(
                      itemCount: payments.length,
                      itemBuilder: (context, index) {
                        final data = payments[index].data();
                        final amount =
                            (data['amount'] as num?)?.toDouble() ?? 0;
                        final stamp = data['recorded_at'];
                        final date = stamp is Timestamp ? stamp.toDate() : null;
                        return ListTile(
                          leading: const Icon(Icons.payments_outlined),
                          title: Text(l.formatAmount(amount)),
                          subtitle: Text(date == null
                              ? '—'
                              : '${_customerDate(date)} · '
                                  '${(data['payment_method'] ?? 'cash') == 'cash' ? (l.isBn ? 'নগদ' : 'Cash') : data['payment_method']}'),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────── Delete confirm ──

  Future<void> _confirmDelete(
    BuildContext context,
    CustomerModel customer,
    AppLocalizations l,
  ) async {
    final isLibrary = ref.read(shopTypeProvider) == ShopType.library;
    final hasDue = customer.hasDue;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          isLibrary
              ? (l.isBn ? 'সদস্য মুছবেন?' : 'Delete member?')
              : (l.isBn ? 'গ্রাহক মুছবেন?' : 'Delete customer?'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.isBn
                  ? '"${customer.name}" কে মুছে ফেলা হবে।'
                  : 'Delete "${customer.name}"?',
            ),
            // ── Outstanding due warning ──────────────────────────────────
            if (hasDue) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.errorContainer : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.outline : Colors.red.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Colors.red, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.isBn
                            ? 'এই ${isLibrary ? "সদস্যের" : "গ্রাহকের"} '
                                '${l.formatAmount(customer.totalDue)} টাকা বাকি আছে। '
                                'মুছে ফেললে বাকির রেকর্ড চিরতরে হারিয়ে যাবে।'
                            : 'This ${isLibrary ? "member" : "customer"} has '
                                '${l.formatAmount(customer.totalDue)} outstanding. '
                                'Deleting will permanently remove the due record.',
                        style: TextStyle(fontSize: 13, color: Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.onErrorContainer : Colors.red),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(l.no),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor:
                  hasDue ? Colors.red.shade700 : context.shopColors.error,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(
              hasDue
                  ? (l.isBn ? 'তারপরও মুছুন' : 'Delete anyway')
                  : l.yes,
            ),
          ),
        ],
      ),
    );
    if ((ok ?? false) && mounted) {
      await ref.read(customerProvider.notifier).deleteCustomer(customer.docId);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({
    required this.customer,
    required this.l,
    required this.onPayment,
    required this.onHistory,
    required this.onCall,
    required this.onMessage,
    required this.onWhatsApp,
    required this.onContact,
    required this.onDelete,
  });
  final CustomerModel customer;
  final AppLocalizations l;
  final VoidCallback onPayment;
  final VoidCallback onHistory;
  final VoidCallback onCall;
  final VoidCallback onMessage;
  final VoidCallback onWhatsApp;
  final VoidCallback onContact;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final hasDue = customer.hasDue;
    return Card(
      elevation: 3,
      shadowColor: context.shopColors.cardShadow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 23,
                  backgroundColor: hasDue
                      ? context.shopColors.riskMedium.withValues(alpha: 0.12)
                      : context.shopColors.primary.withValues(alpha: 0.1),
                  child: Text(
                    customer.name.isNotEmpty
                        ? customer.name[0].toUpperCase()
                        : '?',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: hasDue
                          ? context.shopColors.riskMedium
                          : context.shopColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customer.name,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: context.shopColors.textPrimary,
                        ),
                      ),
                      if (customer.phone.isNotEmpty)
                        Text(
                          customer.phone,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.shopColors.textSecondary,
                          ),
                        ),
                      if (customer.lastPaymentAt != null)
                        Text(
                          l.isBn
                              ? 'শেষ পেমেন্ট: ${_customerDate(customer.lastPaymentAt!)}'
                              : 'Last payment: ${_customerDate(customer.lastPaymentAt!)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (hasDue)
                  InkWell(
                    onTap: onContact,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        l.formatAmount(customer.totalDue),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: context.shopColors.riskMedium,
                        ),
                      ),
                    ),
                  )
                else
                  Text(
                    l.isBn ? 'পরিষ্কার' : 'Clear',
                    style: TextStyle(
                      color: context.shopColors.success,
                      fontSize: 12,
                    ),
                  ),
                IconButton(
                  icon: Icon(Icons.delete_outline,
                      color: context.shopColors.error),
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                ),
              ],
            ),
            if (customer.creditLimit != null) ...[
              const SizedBox(height: 6),
              Text(
                l.isBn
                    ? 'বকেয়া লিমিট: ৳${customer.creditLimit!.toStringAsFixed(0)}'
                    : 'Credit limit: ৳${customer.creditLimit!.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 12,
                  color: (hasDue && customer.totalDue >= customer.creditLimit!)
                      ? context.shopColors.error
                      : context.shopColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (hasDue ||
                customer.phone.trim().isNotEmpty ||
                customer.lastPaymentAt != null) ...[
              const Divider(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (customer.phone.trim().isNotEmpty) ...[
                    IconButton.outlined(
                      onPressed: onCall,
                      tooltip: l.isBn ? 'কল করুন' : 'Call customer',
                      icon: const Icon(Icons.call, size: 19),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      onPressed: onMessage,
                      tooltip: l.isBn ? 'SMS পাঠান' : 'Send SMS',
                      icon: const Icon(Icons.sms_outlined, size: 19),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      onPressed: onWhatsApp,
                      tooltip:
                          l.isBn ? 'WhatsApp রিমাইন্ডার' : 'WhatsApp reminder',
                      icon: Icon(
                        Icons.chat_outlined,
                        size: 19,
                        color: context.shopColors.success,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                  if (customer.lastPaymentAt != null)
                    IconButton.outlined(
                      onPressed: onHistory,
                      tooltip: l.isBn ? 'পেমেন্ট ইতিহাস' : 'Payment history',
                      icon: const Icon(Icons.history, size: 19),
                      visualDensity: VisualDensity.compact,
                    ),
                  if (hasDue) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: onPayment,
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: Text(l.isBn ? 'পেমেন্ট' : 'Pay'),
                      style: TextButton.styleFrom(
                          foregroundColor: context.shopColors.success),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<CustomerModel>('customer', customer));
    properties.add(DiagnosticsProperty<AppLocalizations>('l', l));
    properties
        .add(ObjectFlagProperty<VoidCallback>.has('onPayment', onPayment));
    properties
        .add(ObjectFlagProperty<VoidCallback>.has('onHistory', onHistory));
    properties.add(ObjectFlagProperty<VoidCallback>.has('onCall', onCall));
    properties
        .add(ObjectFlagProperty<VoidCallback>.has('onMessage', onMessage));
    properties
        .add(ObjectFlagProperty<VoidCallback>.has('onContact', onContact));
    properties.add(ObjectFlagProperty<VoidCallback>.has('onDelete', onDelete));
  }
}

String _customerDate(DateTime date) {
  final localDate = date.toLocal();
  return '${localDate.day.toString().padLeft(2, '0')}/'
      '${localDate.month.toString().padLeft(2, '0')}/${localDate.year}';
}

// ─────────────────────────────────────────────────────── New Customer Sheet ──

class _NewCustomerSheet extends ConsumerStatefulWidget {
  const _NewCustomerSheet({required this.l, required this.isLibrary});
  final AppLocalizations l;
  final bool isLibrary;

  @override
  ConsumerState<_NewCustomerSheet> createState() => _NewCustomerSheetState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<AppLocalizations>('l', l));
    properties.add(DiagnosticsProperty<bool>('isLibrary', isLibrary));
  }
}

class _NewCustomerSheetState extends ConsumerState<_NewCustomerSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _limitCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _limitCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final parsedLimit = double.tryParse(_limitCtrl.text.trim());
    final customer = await ref.read(customerProvider.notifier).createCustomer(
          name: _nameCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          creditLimit: (parsedLimit != null && parsedLimit > 0)
              ? parsedLimit
              : null,
        );
    if (!mounted) return;
    if (customer != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.l;
    final state = ref.watch(customerProvider);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: context.shopColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: context.shopColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                widget.isLibrary
                    ? (l.isBn ? 'নতুন সদস্য যোগ করুন' : 'Add New Member')
                    : (l.isBn ? 'নতুন গ্রাহক যোগ করুন' : 'Add New Customer'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.shopColors.textPrimary,
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameCtrl,
                enabled: !state.isSubmitting,
                decoration: InputDecoration(
                  labelText: l.isBn ? 'নাম *' : 'Name *',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.person_outline),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? (l.isBn ? 'নাম প্রয়োজন' : 'Name required')
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phoneCtrl,
                enabled: !state.isSubmitting,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: l.isBn ? 'ফোন নম্বর *' : 'Phone *',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.phone_outlined),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return l.isBn ? 'ফোন নম্বর প্রয়োজন' : 'Phone required';
                  }
                  return null;
                },
              ),
              if (!widget.isLibrary) ...[
                const SizedBox(height: 14),
                TextFormField(
                  controller: _limitCtrl,
                  enabled: !state.isSubmitting,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: l.isBn
                        ? 'বকেয়া লিমিট (ঐচ্ছিক, ৳)'
                        : 'Credit Limit (Optional, ৳)',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.warning_amber_outlined),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: context.shopColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: state.isSubmitting ? null : _submit,
                  child: state.isSubmitting
                      ? SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            color: context.shopColors.textOnPrimary,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(
                          l.isBn ? 'সংরক্ষণ করুন' : 'Save',
                          style: const TextStyle(fontSize: 16),
                        ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────── Record Payment Sheet ──

class _RecordPaymentSheet extends ConsumerStatefulWidget {
  const _RecordPaymentSheet({required this.customer, required this.l});
  final CustomerModel customer;
  final AppLocalizations l;

  @override
  ConsumerState<_RecordPaymentSheet> createState() =>
      _RecordPaymentSheetState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<CustomerModel>('customer', customer));
    properties.add(DiagnosticsProperty<AppLocalizations>('l', l));
  }
}

class _RecordPaymentSheetState extends ConsumerState<_RecordPaymentSheet> {
  String _method = 'cash';
  final _amountCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    // Pre-fill with full due amount.
    _amountCtrl.text = widget.customer.totalDue.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.tryParse(_amountCtrl.text) ?? 0;
    final updated = await ref
        .read(customerProvider.notifier)
        .recordPayment(widget.customer.docId, amount, method: _method);
    if (!mounted) return;
    if (updated != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.l;
    final state = ref.watch(customerProvider);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: context.shopColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: context.shopColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                l.isBn ? 'পেমেন্ট রেকর্ড করুন' : 'Record Payment',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.shopColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.customer.name,
                style: TextStyle(
                  fontSize: 15,
                  color: context.shopColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${l.isBn ? 'বর্তমান বাকি' : 'Current balance'}: '
                '${l.formatAmount(widget.customer.totalDue)}',
                style: TextStyle(
                  color: context.shopColors.riskMedium,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _amountCtrl,
                enabled: !state.isSubmitting,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  const LocalizedDigitInputFormatter(),
                  FilteringTextInputFormatter.allow(
                    RegExp(r'^\d*\.?\d{0,2}'),
                  ),
                ],
                decoration: InputDecoration(
                  labelText: l.isBn ? 'পেমেন্টের পরিমাণ *' : 'Payment Amount *',
                  prefixText: '৳ ',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.payments_outlined),
                ),
                validator: (v) {
                  final n = double.tryParse(v ?? '');
                  if (n == null || n <= 0) {
                    return l.isBn
                        ? 'সঠিক পরিমাণ লিখুন'
                        : 'Enter a valid amount';
                  }
                  if (n > widget.customer.totalDue + 0.01) {
                    return l.isBn
                        ? 'পেমেন্ট বাকির বেশি হতে পারে না'
                        : 'Cannot exceed balance';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _method,
                decoration: InputDecoration(
                    labelText: l.isBn ? 'পেমেন্ট মাধ্যম' : 'Payment method',
                    border: const OutlineInputBorder()),
                items: [
                  DropdownMenuItem(
                      value: 'cash', child: Text(l.isBn ? 'নগদ' : 'Cash')),
                  const DropdownMenuItem(value: 'bkash', child: Text('bKash')),
                  const DropdownMenuItem(value: 'nagad', child: Text('Nagad')),
                  DropdownMenuItem(
                      value: 'bank', child: Text(l.isBn ? 'ব্যাংক' : 'Bank')),
                ],
                onChanged: state.isSubmitting
                    ? null
                    : (v) {
                        if (v != null) setState(() => _method = v);
                      },
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: context.shopColors.success,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: state.isSubmitting ? null : _submit,
                  child: state.isSubmitting
                      ? SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            color: context.shopColors.textOnPrimary,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(
                          l.isBn ? 'পেমেন্ট সংরক্ষণ করুন' : 'Save Payment',
                          style: const TextStyle(fontSize: 16),
                        ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
