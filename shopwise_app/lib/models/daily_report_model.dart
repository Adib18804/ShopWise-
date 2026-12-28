class DailyReportModel {
  const DailyReportModel({
    required this.date,
    required this.totalSalesAmount,
    required this.totalItemsSold,
    required this.totalDueAmount,
    required this.salesTrend,
    this.paidByMethod = const {},
  });

  factory DailyReportModel.fromJson(Map<String, dynamic> json) =>
      DailyReportModel(
        date: json['date']?.toString() ?? '',
        totalSalesAmount: _number(json['total_sales_amount']),
        totalItemsSold: _number(json['total_items_sold']),
        totalDueAmount: _number(json['total_due_amount']),
        paidByMethod: (json['paid_by_method'] as Map?)?.map(
              (key, value) => MapEntry(key.toString(), _number(value)),
            ) ??
            const {},
        salesTrend: (json['sales_trend'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SalesTrendPoint.fromJson)
            .toList(growable: false),
      );
  final String date;
  final double totalSalesAmount;
  final double totalItemsSold;
  final double totalDueAmount;
  final List<SalesTrendPoint> salesTrend;

  /// Cash actually collected today, grouped by the method recorded on invoices.
  final Map<String, double> paidByMethod;

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }
}

class SalesTrendPoint {
  const SalesTrendPoint({required this.date, required this.salesAmount});

  factory SalesTrendPoint.fromJson(Map<String, dynamic> json) =>
      SalesTrendPoint(
        date: json['date']?.toString() ?? '',
        salesAmount: DailyReportModel._number(json['sales_amount']),
      );
  final String date;
  final double salesAmount;
}
