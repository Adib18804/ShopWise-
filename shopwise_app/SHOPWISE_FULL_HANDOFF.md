# ShopWise — Full Project and Agent Handoff

## 1. Start here

Project name: ShopWise
Application directory: D:\Projects\ShopWise\shopwise_app
Git repository root: D:\Projects\ShopWise
Primary entry point: lib/main.dart
Existing context: SHOPWISE_AGENT_CONTEXT.md
This document is a source-based handoff. Check the current files and git status before making changes. The working tree already contained many modified and untracked files. Preserve those changes.

ShopWise is a Flutter business assistant for small shops in Bangladesh. It helps an owner manage products, stock batches, sales, customer credit, expenses, reports and reminders. The UI supports Bangla and English, uses BDT by default in the intended market, and has shop-type-specific behavior.

Supported shop types in ShopType are general, pharmacy, stationery and library. General covers ordinary grocery-style retail. Pharmacy and grocery workflows benefit from batch expiry tracking. Library has separate book issue and return flows. Do not assume that a separate supermarket or hospital module exists.

## 2. Architecture

The active business backend is Cloud Firestore accessed directly from Flutter. Firebase Authentication supplies the current account. There is no separate REST server required by the current core business flows. Older API models, Dio/Retrofit dependencies and API constants remain in the repository, so trace actual callers before relying on the older README.

Typical path:

~~~text
Screen / widget
  -> Riverpod provider or notifier
  -> service or repository
  -> Firestore query or transaction
  -> Dart model
  -> provider state and UI
~~~

Some screens, including period reports, query Firestore directly. Local persistence includes SQLite via sqflite for pending sales and SharedPreferences for small preferences and notification bookkeeping. Notifications use flutter_local_notifications and timezone. They are local scheduled reminders, not a fully server-driven push service.

Versions observed in pubspec.yaml: app 1.0.4+6, Dart SDK >=3.0.0 <4.0.0. Consult pubspec.lock for exact resolved dependencies. Main packages include flutter_riverpod, firebase_core, firebase_auth, cloud_firestore, sqflite, shared_preferences, flutter_local_notifications, timezone, intl and fl_chart.

## 3. Directory map

- lib/main.dart — initializes Flutter, local environment asset, Firebase, notifications and offline queue; constructs MaterialApp with theme provider and splash screen.
- lib/widgets/layout/main_shell.dart — main navigation with Home, Stock, central sale action, Insights and More.
- lib/features/ — screens grouped by business feature.
- lib/models/ — typed data and Firestore/legacy JSON conversions.
- lib/providers/ — Riverpod state, streams, refresh and calculations.
- lib/repositories/ — sales, customers, invoices, library, reports and feedback operations.
- lib/services/ — product, category, batch, shop, notification and local queue services.
- lib/core/theme/ — AppTheme, AppColors and ShopWisePalette theme extension.
- lib/core/localized_digit_input_formatter.dart — localized numeric input handling.
- lib/core/constants/ and lib/core/network/ — shared constants and error types; some legacy API pieces remain.
- android/ — Android app and platform integration. Other Flutter platform folders also exist.
- test/ — model, widget and legacy-import tests.
- README.md — introductory material, partly older than current implementation.

## 4. Screen and feature map

### Startup and shop setup
- lib/features/auth/screens/ contains splash, welcome, login, registration and forgot-password screens.
- lib/providers/auth_provider.dart and lib/services/auth_service.dart connect account state to the app.
- lib/features/shop/screens/shop_setup_screen.dart, lib/services/shop_service.dart, lib/providers/shop_provider.dart and lib/models/shop_model.dart handle shop profile and type.
- The shell is displayed after the startup flow determines a shop is available.

### Dashboard and smart insights
- lib/features/dashboard/screens/dashboard_screen.dart renders the summary, chart, quick actions and smart insights.
- lib/providers/insight_provider.dart fetches products, batches and recent invoices and computes rule-based insights.
- lib/models/insight_models.dart defines SmartSummary, stock-out, expiry and slow-stock alerts.
- Low-stock and predicted stock-out recommendations use current stock and recent sales velocity. Expiry alerts cover up to 30 days. Slow-moving items are identified using recent sales and product age.
- Dashboard refreshes on initial load and app resume, with a guard against overlapping loads. Local reminders are refreshed from the latest summary.

### Products and categories
- lib/features/products/screens/ contains list, form and detail screens.
- lib/services/product_service.dart and lib/providers/product_provider.dart handle product operations.
- lib/models/product_model.dart includes name, unit, SKU/barcode, selling price, default purchase price, minimum stock, target stock days and optional book author/ISBN.
- lib/features/categories/screens/, lib/services/category_service.dart and lib/providers/category_provider.dart cover categories.

### Stock and batches
- lib/features/stock/screens/ includes batch list, form, detail, FEFO suggestions and stock history.
- lib/services/batch_service.dart and lib/providers/batch_provider.dart handle batch operations and stock transactions.
- Batches carry quantity, purchase price, purchase date, optional expiry and active state.
- Product total_stock tracks physical stock. issued_stock represents library copies on loan. Available stock is total_stock minus issued_stock.
- Batch edits and activation changes should keep product totals and stock history consistent in a transaction.

### Sales and invoices
- lib/features/sales/screens/create_sale_screen.dart builds cart, discounts, payment and optional customer selection.
- lib/providers/sales_provider.dart calls lib/repositories/sales_repository.dart.
- The repository resolves product IDs, plans FEFO deductions, then checks current batches and product availability in a Firestore transaction. It updates batches and product totals, creates an invoice and stock transactions, and updates customer due when applicable.
- Expired or inactive batches are excluded. Batch state is checked again at commit time. Invalid quantities, duplicate cart lines, invalid totals and deleted customer/product records are rejected.
- lib/repositories/invoice_repository.dart, lib/providers/sale_history_provider.dart and sale_history_screen.dart display history.
- Invoice cost_of_goods is captured from the batches used when available. Older invoices may lack it.

### Customer credit and payments
- lib/features/customers/screens/customer_list_screen.dart, lib/providers/customer_provider.dart, lib/repositories/customer_repository.dart and lib/models/customer_model.dart implement customer records, outstanding due and payments.
- New payments have a separate history under the customer. The customer model also stores last_payment_at. Historical payments that were never recorded cannot be reconstructed reliably.
- A sale with a selected customer and positive due increments the customer's balance in the sale transaction. Payment recording reduces the balance.

### Library
- lib/repositories/library_issue_repository.dart handles issue, return and reminder refresh.
- lib/features/sales/screens/library_issue_history_screen.dart displays loans and returns.
- Issue records track product, member, quantity, issue date, due date and status. Issuing changes issued_stock, returning releases it. Stock transaction records capture the movement.
- Library issue is a separate online flow. Do not treat a loan as a normal retail sale.

### Reports and expenses
- lib/repositories/reports_repository.dart and lib/providers/reports_provider.dart supply daily totals, payment breakdown and seven-day chart.
- lib/features/reports/screens/report_screen.dart displays the daily report. Its calendar action opens period_report_screen.dart.
- Period reports support day/month/year ranges and recorded expenses. Expense entry and reads currently live in the period report screen.
- Estimated net result depends on recorded invoice costs and expenses. Missing historical costs should produce an incomplete/unknown result, not an invented profit.

### Local reminders and appearance
- lib/services/notification_service.dart schedules local daily business reminders, future expiry reminders and library due reminders. The daily message uses the most recently loaded snapshot. It does not fetch fresh server data while the app is closed.
- Android delivery depends on notification permission and OS scheduling. A force-stopped app and device power policies can affect delivery. No always-on background sync service is implemented.
- lib/core/theme/app_theme.dart and shopwise_palette.dart define light/dark Material themes and semantic colors. Use context.shopColors for surfaces, text and status colors.
- lib/providers/theme_provider.dart persists theme mode. lib/providers/language_provider.dart supplies Bangla/English strings and formatting. Some screens still have fixed labels or intentional white foregrounds on colored cards.

## 5. Data layout

Conceptual Firestore paths. Read the model and repository for exact fields before changing them.

~~~text
shops/{shopId}
  products/{productId}
  categories/{categoryId}
  batches/{batchId}
  invoices/{invoiceId}
  stock_transactions/{transactionId}
  customers/{customerId}
    payments/{paymentId}
  library_issues/{issueId}
  expenses/{expenseId}
users/{userId}
feedback/{feedbackId}
~~~

The current shop ID is normally the account UID. Firestore document IDs are strings. Some legacy model APIs expose deterministic integer IDs derived from document IDs. Keep the actual docId where available and avoid assuming the integer ID is the Firestore path.

Common product fields include name, unit, selling_price, default_purchase_price, minimum_stock, total_stock, issued_stock and is_active. Batches include product_id, quantity, purchase_price, expiry_date and is_active. Invoices include items, total_amount, discount, paid_amount, due_amount, payments, created_at and cost_of_goods when known. Customer records include total_due and last_payment_at. Date fields commonly use Firestore timestamps.

## 6. Offline behavior and consistency

- lib/services/offline_sale_queue.dart stores pending sale payloads in local SQLite database shopwise_pending_sales.db.
- The queue retries while the app process is running. A stable invoice ID is used for queued retries; the server invoice is checked before processing. Failed entries remain available for review.
- The queue is not a complete offline-first database. A pending sale is not a finalized invoice until the online transaction succeeds. A timer cannot guarantee sync while the app is terminated.
- lib/services/legacy_sale_import.dart recognizes selected old preference keys and requires an explicit shop ID, original ID, timestamp and items. Imported entries go to review and require individual confirmation. Original preferences are preserved. Unknown formats are skipped. Inspect a real legacy sample before claiming complete migration.
- Concurrent sales are checked against current batch quantities and available product stock inside the transaction. Real multi-device testing is still needed.
- Never create a duplicate sale after an ambiguous network result. Review existing invoice state and stable IDs when changing retries.

## 7. How to implement a feature

1. Identify the owning business flow and inspect its screen, provider, repository/service and model.
2. Decide whether the feature needs new stored fields or a new collection. Handle absent fields in existing documents and preserve old records.
3. Put business calculations in a repository/service or a testable pure helper. Keep widgets responsible for presentation and user input.
4. Update Riverpod state or streams after a successful write. Represent loading, empty and error states.
5. Use the existing palette and localization helpers. Check both themes, Bangla digits, narrow screens and long text.
6. For stock or money changes, keep related writes consistent in a transaction and test concurrent updates, insufficient stock, retries and duplicate submissions.
7. Add focused tests for calculations, parsing and old-data behavior. Test on an isolated test dataset before any real-device business transactions.
8. Run analysis and tests. Record what was actually tested and what remains unverified.

Examples of extension points
- New insight: add a model in insight_models.dart, calculate in insight_provider.dart, render on the dashboard and optionally schedule a local reminder.
- New report: extend the report repository or period report flow, account for missing historical data and add tests for date boundaries.
- New shop type: update ShopType, setup UI, type-dependent screen behavior and backward-compatible parsing.
- New payment method: update sale and customer payment input, stored values, display labels and report aggregation.
- New dark UI: use ShopWisePalette or Theme.of(context).colorScheme; retain readable contrast for text on colored backgrounds.

## 8. Local development

From PowerShell:

~~~powershell
Set-Location 'D:\Projects\ShopWise\shopwise_app'
flutter --version
flutter pub get
flutter devices
flutter run -d <device-id>
flutter analyze
flutter test
~~~

For an Android release bundle, after reviewing the intended version and using the project's existing local release setup:

~~~powershell
flutter build appbundle --release
~~~

The usual output is build\app\outputs\bundle\release\app-release.aab. The current version is in pubspec.yaml. A new Play upload needs an unused version code. A build does not prove device behavior. Do not publish automatically.

Local runtime configuration is supplied separately by the project owner. The app loads a .env asset and has platform configuration files. Do not copy their values into handoff documents, logs or chat.

## 9. Verification and known limits

The most recent local run reported 10 passing Flutter tests, including legacy-import parsing, model parsing and startup widget tests. Analyzer output had no filtered errors or warnings, but reported 875 informational issues. Flutter also printed desktop plugin registration notices. These results do not establish full feature coverage.

A connected Android emulator was visible as emulator-5554. No physical phone was connected during the last check. Real-device offline sync, simultaneous sales, notification delivery and full visual dark-mode coverage remain unverified.

Suggested manual checks on an isolated test shop
- Create a product and batch, then record a sale and compare invoice, batch quantity and total stock.
- On two devices attempt to sell the last available units at the same time. Confirm only valid quantities commit.
- Turn off connectivity, save a pending sale, restart the app, reconnect and check that exactly one invoice is created.
- Review a supported legacy import before syncing it. Confirm unknown records are preserved.
- Issue and return a library book; inspect available stock and reminder behavior.
- Check customer credit and payment history, daily and period reports, and missing-cost handling.
- Toggle dark mode across auth, dashboard, stock, sales, customer, reports, library and dialogs.
- Check scheduled local reminders after permission is granted and the app is backgrounded.

Do not claim all bugs are fixed or release readiness solely from the existing tests. Background reminders use snapshots, and old data with unknown format needs a real sample for migration. No new AAB or Play release was produced as part of the last fixes.

## 10. Agent handoff rules

Read the relevant source files before editing. Preserve existing uncommitted work and avoid destructive cleanup. Do not assume README claims reflect current runtime behavior. Use small changes and focused tests. Never run test sales against a live shop without explicit authorization. Report changed files, test results, remaining limitations and any required manual verification.
