# ShopWise — Project Context for the Next Agent

## 1. Project identity and location

ShopWise is a Flutter/Dart mobile business assistant for small shops in Bangladesh. It helps owners track products, batches, sales, customer credit, library loans and business summaries. It supports general shops, pharmacies, stationery shops and libraries. The primary tested target so far is Android.

The full Flutter project was found at **D:\Projects\ShopWise\shopwise_app**. Run commands from that directory, which contains `pubspec.yaml`, `lib/` and `android/`. The current Codex workspace `C:\Users\h\Desktop\ShopWise` was observed to contain a separate `firestore.rules` file only. Do not assume that editing that folder changes the Flutter app. Confirm the actual path in your environment before editing.

This handoff describes the observed source and recent changes. It is not a guarantee that every feature works in production. No credentials, passwords or private configuration values are included.

## 2. Product goals

- Give shopkeepers a simple Bangla/English interface for day-to-day business.
- Track inventory by product and purchase batch, including expiry dates where relevant.
- Record sales, payment methods, customer credit and payments.
- Show actionable stock, expiry and sales insights.
- Support library-specific borrowing and returns.
- Keep existing sales and inventory data intact when adding features.

## 3. Architecture

The app is primarily a Flutter client using Firebase services directly. Do not assume a separately deployed REST backend exists. Some API-related dependencies and constants remain from an older design.

Typical flow

```text
Flutter screen / widget
  -> Riverpod provider or notifier
  -> service / repository
  -> Cloud Firestore
  -> model conversion
  -> provider state
  -> UI
```

Some screens call Firestore directly, notably the period report screen. Firebase Authentication supplies the current account identity. Cloud Firestore stores shop records and business data. Local notifications use the Flutter local notifications plugin and timezone package. SharedPreferences stores small local preferences and pending-sale records.

Key versions observed in `pubspec.yaml` include app version `1.0.4+6`, Dart SDK `>=3.0.0 <4.0.0`, Riverpod 2, cloud_firestore, firebase_auth, flutter_local_notifications, timezone, intl and fl_chart. Check the lockfile for resolved versions.

## 4. Main folders

| Path | Purpose |
| --- | --- |
| `lib/main.dart` | App startup, Firebase initialization, theme and offline queue startup |
| `lib/widgets/layout/main_shell.dart` | Home, Stock, new sale FAB, Insights and More navigation |
| `lib/features/` | Screens grouped by feature |
| `lib/models/` | Dart data objects and Firestore conversions |
| `lib/providers/` | Riverpod state, loading and business calculations |
| `lib/repositories/` | Business operations and Firestore queries |
| `lib/services/` | Product, batch, shop, category, notification and local queue services |
| `lib/core/theme/` | Light/dark theme and ShopWise palette |
| `lib/core/localized_digit_input_formatter.dart` | Numeric input normalization |
| `lib/providers/language_provider.dart` | Bangla/English strings and language state |
| `android/` | Android project and platform integration |
| `test/` | Existing Dart and widget tests |
| `README.md` | Older overview; some descriptions may be out of date |

Keep secrets and private configuration out of handoff documents. The project uses a local `.env` asset and platform configuration files. Do not copy their values into chat or source control.

## 5. Navigation and UI

The main shell has Home, Stock, a central plus button, Insights and More.

- Home opens `features/dashboard/screens/dashboard_screen.dart`.
- Stock opens `features/products/screens/products_screen.dart`.
- The plus button opens `features/sales/screens/create_sale_screen.dart`.
- Insights opens `features/reports/screens/report_screen.dart`.
- More opens a sheet with profile, dark mode, sales or library history, customers, support and other options.
- Shop setup is in `features/shop/screens/shop_setup_screen.dart`.
- Welcome, login, registration and splash screens live under `features/auth/screens/`.

The app has language and theme providers. Some newer screens still contain fixed Bangla labels, so localization is not yet uniform. Review layouts on small screens and in dark mode when changing UI.

## 6. Feature map

| Feature | Main files | Behavior and limitations |
| --- | --- | --- |
| Shop setup | `services/shop_service.dart`, `providers/shop_provider.dart`, `models/shop_model.dart` | Stores name, address, phone, currency and shop type. Types are general, pharmacy, stationery and library. |
| Products | `services/product_service.dart`, `providers/product_provider.dart`, `features/products/screens/` | Create, edit, list and search products. Fields include prices, unit, SKU/barcode, minimum stock and optional book details. |
| Categories | `services/category_service.dart`, `providers/category_provider.dart`, `features/categories/screens/` | Category CRUD and default category creation. |
| Batches and stock | `services/batch_service.dart`, `providers/batch_provider.dart`, `features/stock/screens/` | Batch quantity, purchase price, expiry, adjustments, FEFO suggestions and stock transaction history. |
| Sales | `repositories/sales_repository.dart`, `providers/sales_provider.dart`, `features/sales/screens/create_sale_screen.dart` | Builds a sale from cart items, discount, payment and optional customer. Transaction updates batch quantities, product stock, invoice and customer due. |
| Sale history | `repositories/invoice_repository.dart`, `providers/sale_history_provider.dart`, `features/sales/screens/sale_history_screen.dart` | Reads recorded invoices. |
| Customer credit | `repositories/customer_repository.dart`, `providers/customer_provider.dart`, `features/customers/screens/customer_list_screen.dart` | Customers, running due, payment recording and payment history. New payment records can include cash, bKash, Nagad or bank. |
| Library | `repositories/library_issue_repository.dart`, `features/sales/screens/library_issue_history_screen.dart` | Issues copies to members, tracks due dates and returns. Uses issued stock and separate issue records. Offline library issue is not supported. |
| Smart insights | `providers/insight_provider.dart`, `models/insight_models.dart` | Calculates low-stock, predicted stock-out, expiry and slow-moving stock from fetched data. Recommendations are rule based. |
| Daily reports | `repositories/reports_repository.dart`, `providers/reports_provider.dart`, `features/reports/screens/report_screen.dart` | Daily totals, payment-method breakdown and seven-day sales chart. |
| Period reports and expenses | `features/reports/screens/period_report_screen.dart` | Day/month/year selection, sales and recorded expenses, estimated net result when cost data exists. Open via the calendar icon in Reports. |
| Local reminders | `services/notification_service.dart` | Library reminders plus daily business reminders and future expiry reminders based on the most recently loaded snapshot. |
| Pending sales | `services/offline_sale_queue.dart`, `features/sales/screens/pending_sales_screen.dart` | Offline drafts are stored locally and retried while the app runs. Open Pending sales from the new-sale screen. |
| Settings and feedback | `features/profile/screens/`, `features/dashboard/screens/feedback_screen.dart`, `repositories/feedback_repository.dart` | Profile, theme/language and feedback screens. |

## 7. Data layout

Business records are stored beneath a shop document. The shop document ID is the owner's current account ID in the existing design. Paths below are conceptual and field lists are partial.

```text
shops/{shopId}
  products/{productId}
  categories/{categoryId}
  batches/{batchId}
  stock_transactions/{transactionId}
  invoices/{invoiceId}
  customers/{customerId}
    payments/{paymentId}
  library_issues/{issueId}
  expenses/{expenseId}
```

- Product fields include `name`, `unit`, `selling_price`, `default_purchase_price`, `minimum_stock`, `total_stock`, `issued_stock`, `is_active`, `category_id` and timestamps.
- Batch fields include `product_id`, `batch_number`, `quantity`, `purchase_price`, `expiry_date` and active status.
- Invoice fields include `invoice_number`, `total_amount`, `discount`, `paid_amount`, `due_amount`, `payments`, `items`, `status`, `created_at` and optional customer details.
- New sales also attempt to store `cost_of_goods` calculated from the batch prices used in the transaction. Older invoices may not have it.
- Customer payment records include amount, method, timestamp and before/after due values.
- Expense records include description, amount, date and creation timestamp.
- Library issues contain product and member references, quantity, issue date, due date and status.

Some UI models use a deterministic integer hash of Firestore document IDs for compatibility. Use the actual document ID for persistent references. Hashes are not guaranteed unique.

## 8. Important business flows

### Stock and FEFO

A product can have multiple batches. Stock additions and adjustments update batch quantities and product totals and record stock transactions. Sales prefer batches with earlier expiry dates, with no-expiry batches last. Check the implementation before changing stock arithmetic because both batch quantities and product totals are used.

### Sale

The repository resolves product IDs, plans batch deductions and calculates the invoice. A Firestore transaction rereads relevant documents, validates stock and writes stock changes, invoice and optional customer due changes. New cost snapshots are derived from batch prices read inside that transaction. Do not recompute historical cost from today's product price.

### Credit

A due sale requires a selected customer in the current sale screen. Recording payment reduces the customer balance and writes a payment record in a transaction. Existing historical balances may predate payment history records.

### Library

Library issue and return use separate operations. Issuing increases `issued_stock`; available stock is total stock minus issued stock. The issue record includes a due date. Return processing updates the issue and available copies. Reminder scheduling is local to the device.

### Insights

The insight provider fetches products, batches and recent invoices. Stock-out estimates use recent sales velocity and minimum stock. Expiry alerts use batch dates and remaining quantities. Restock suggestions and slow-moving detection are calculated in Dart. The dashboard can display a generic loading failure if an underlying data load fails.

### Reports

Daily summaries and charts aggregate invoices. The newer period report requests invoices and expenses for a selected calendar period from the server. It displays estimated net result only when the included invoices have cost snapshots. The calculation subtracts recorded cost of goods and recorded expenses from sales after discounts. It is not a tax or audited accounting report. If historical cost is missing, the screen reports that net profit is unavailable.

### Offline sales

The new queue stores pending sale requests in SharedPreferences. When the app is running, a timer attempts synchronization. A stable invoice ID is used for retries and the server transaction checks whether the invoice already exists. Stock is validated at sync time. The UI only offers pending sale confirmation when the internet status provider reports offline. Pending records are not final invoices until synced.

Important limitations include local preference durability, stale cached products, multi-device stock conflicts, no offline library issue, and no background sync guarantee after app termination. Failed stock validation leaves a pending record for review and retry. The queue is experimental and needs end-to-end testing before real financial use.

### Notifications

Local scheduled reminders can fire while the app is not open, subject to the operating system. The daily reminder is generic. Future expiry reminders are based on the last loaded snapshot, limited to a bounded number of scheduled entries, and refreshed from the dashboard. Changes on another device may not be reflected until refresh. Library reminders are scheduled on issue. This is not a continuously running server-side notification service.

## 9. Implementation workflow for future features

1. Read the relevant screen, provider, model and repository before making changes.
2. Identify the existing data shape and whether old documents may omit fields.
3. Keep changes backward compatible and avoid inventing historical values.
4. Implement business calculations in a testable service or repository, then expose loading, empty, error and success states in the UI.
5. For stock or balance changes, preserve atomic updates and handle concurrent edits and retries.
6. Add focused tests using synthetic data. Test empty data, fractional quantities, rounding, older records and failure cases.
7. Run static analysis and a debug build. Use a separate test environment for any operation that writes business data.
8. Verify the UI on an emulator in both languages and themes. Do not claim production readiness from a successful build alone.

### Suggested next work

- Validate offline pending sales with connection loss before, during and after commit, app restart, duplicate retry and insufficient stock. Consider a durable local database and a visible conflict-resolution workflow before production use.
- Verify expense entry and historical cost snapshots with representative test data. Older invoices cannot yield exact profit without recorded costs.
- Refresh scheduled reminders after relevant stock changes and on app resume. Add a clear settings experience and delivery verification.
- Extend report export and period filters if needed. Define how returns, refunds, expenses and cost adjustments should affect totals before implementing them.
- Forgot Password remains unimplemented in the current app. No changes for that feature were made in the recent work.
- Improve consistency of English/Bangla labels and dark theme on older screens.

## 10. Run and build

From PowerShell

```powershell
Set-Location D:\Projects\ShopWise\shopwise_app
flutter devices
flutter pub get
flutter run -d emulator-5554
```

Use the device ID actually shown by `flutter devices`.

```powershell
flutter analyze --no-pub
flutter build apk --debug --no-pub
flutter build appbundle --release
```

The last command produces a release bundle and should be used only when preparing a release. Increment the build number for a new Play upload and review release readiness before publishing. No new AAB was created in the latest work.

The latest debug build succeeded. The analyzer reported no compile errors in the last filtered check, but many existing lint notices remain. Android build output included Kotlin plugin and SDK XML warnings. No complete end-to-end verification of the newest offline, notification or profit flows has been performed.

## 11. Manual verification checklist

Use an isolated test shop and synthetic records.

- Add a product and two batches with different expiry dates and purchase prices.
- Record a sale and verify FEFO deduction, total stock, invoice amount and payment breakdown.
- Record a due sale and a payment. Check the remaining balance and payment history.
- Open period reports, select a date and add a test expense. Check totals and net result against the recorded invoice cost.
- Disconnect the emulator, save a pending sale, reconnect and verify one invoice and one stock deduction. Repeat after app restart and with insufficient stock.
- Check the pending list for failed records. Do not treat a pending draft as a completed sale.
- Verify library issue and return separately while online.
- Check local reminder delivery and refresh behavior. OS settings and power management may affect delivery.
- Check the dashboard and screens in Bangla, English, light and dark modes.

## 12. Handoff cautions

The README describes some older architecture, including API and push-notification concepts. Prefer the current source when it disagrees with the README. Do not assume an external API or push server exists.

Do not modify production data during testing. Do not publish, deploy or distribute a release without explicit authorization. Do not expose local configuration, account credentials or customer information in messages. Preserve unrelated user changes.

Before implementing a requested feature, inspect the current files again. This document is a snapshot and the project may have changed.

## 13. Practical implementation examples

### Add a business feature

For example, to add a stock-level filter to the product list

1. Inspect `products_screen.dart`, `product_provider.dart`, `product_model.dart` and `product_service.dart`.
2. Derive the filter from existing `availableStock` and `minimumStock` values. Decide how a zero minimum should behave.
3. Keep the selected filter in UI state if it is only a display preference. Use a provider if multiple screens share it.
4. Render an empty state when no products match and keep the existing search behavior.
5. Verify products with zero stock, exactly the minimum, fractional quantities and issued library copies.

### Add a new stored business record

For example, an expense category

1. Decide whether existing expense documents need a new optional field or a separate record. Keep old documents readable.
2. Add a typed model with tolerant parsing for optional fields.
3. Put Firestore reads and writes in a repository, following the existing customer and sales repository patterns.
4. Expose loading, success and failure through Riverpod when state is shared.
5. Add a form with validation and a list that handles empty and error states.
6. Verify with synthetic records in a separate test environment. Review the effects on period reports and older data.

### Extend a report

1. Define the date range as an inclusive start and exclusive end in the shop's intended local time.
2. Query the required records and aggregate completed invoices only. Avoid counting the same cash twice as both a sale and a later credit payment.
3. Distinguish revenue, cash collected, cost of goods, expenses and outstanding balances.
4. Show unknown values when required historical data is absent. Do not silently substitute today's costs.
5. Test month/year boundaries, discounts, partial payments, missing costs and empty periods.

### Troubleshooting ordinary UI and data issues

- Start with the screen's state provider and identify which load produced an error.
- Follow the provider to its repository or service and inspect the expected field types.
- Check whether the issue occurs with a new synthetic record or only older records.
- Add narrowly scoped debug diagnostics without logging private customer information.
- Reproduce with a test shop before changing accounting or stock logic.

### Offline workflow to verify

1. Open the app online and load products before disconnecting.
2. Create a normal sale while the app reports offline and explicitly save it as pending.
3. Open Pending sales from the sale screen to inspect the local record.
4. Reconnect with the app running. The queue attempts sync periodically.
5. Confirm the invoice and stock changes occur once. If stock is insufficient, the draft should remain pending for review.
6. Test interrupted commits and app restarts separately. The local queue is not a substitute for a fully validated durable offline database.

### Agent handoff prompt

> Read SHOPWISE_AGENT_CONTEXT.md and inspect the current source before editing. Work in the Flutter directory containing pubspec.yaml. Preserve existing business data and unrelated changes. For the requested feature, trace the UI, provider, model and repository, implement a small compatible change, and verify with static analysis and a debug build. Report what was actually verified and what remains untested. Do not publish or modify live business data without explicit authorization.
