# Portfo Modular Library

This library is an in-repository extraction area for the existing Portfo application.
The source feature files remain in place while modules are copied and their imports
are adjusted to reference stable package paths. UI pages are not redirected until
each module has been reviewed and the integration plan is explicit.

## Extraction map

| Source in `lib/features` | Modular destination | Responsibility |
|---|---|---|
| account_management/calculators/capital_pnl_calculator.dart | modules/capital | Capital, realized and floating PnL calculations |
| account_management/calculators/profit_loss_calculator.dart | modules/profit_loss | Realized PnL calculations |
| account_management/calculators/profit_targets_calculator.dart | modules/account_targets | Account and trade target calculations |
| account_management/models/asset.dart | modules/account/models | Asset model |
| account_management/repositories/account_repository.dart | modules/account/repositories | Account settings persistence |
| account_management/repositories/asset_repository.dart | modules/account/repositories | Asset persistence |
| account_management/repositories/capital_management_repository.dart | modules/capital/repositories | Capital summary and live-price completeness |
| account_management/repositories/profit_loss_repository.dart | modules/profit_loss/repositories | Periodic realized/floating PnL report |
| account_management/repositories/profit_targets_repository.dart | modules/account_targets/repositories | Target progress and persistence |
| trade_management/calculators/pnl_calculator.dart | modules/trading/calculators | Position PnL adapter, risk, reward and R:R |
| trade_management/models/* | modules/trading/models | Trade, custom-field and experience models |
| trade_management/repositories/* | modules/trading/repositories | Trade, notes, custom fields, experiences and PnL history |
| market/models/* | modules/market/models | Market quote and LBank ticker models |
| market/providers/market_provider_adapters.dart | modules/market/providers | Provider adapters |
| market/services/* | modules/market/services | Market gateway and LBank market service |
| lbankchartfutures/models/* | modules/charts/lbank/models | Chart drawing and Fibonacci models |
| lbankchartfutures/services/* | modules/charts/lbank/services | Drawing persistence, Fibonacci profiles and K-line service |

## Shared financial calculations

The independent calculation layer is in `shared/financial_calculations`:

- `realized_pnl.dart`: realized PnL from entry/exit prices and fee inputs.
- `floating_pnl.dart`: mark-to-market PnL from entry/current prices and fee inputs.
- `account_balance.dart`: combines initial capital, realized PnL and floating PnL.
- `trade_calculator.dart`: gross/net PnL, fees, ROI, risk, reward and risk/reward calculations.

The existing module calculators are compatibility adapters. They preserve their existing method signatures and persisted-value behavior while delegating the base formulas to these independent classes. Dedicated unit tests live under `test/modular_library/shared/financial_calculations`.

## Shared dependencies

Some extracted repositories intentionally continue to use existing application
infrastructure through package imports, including `AppDatabase` and the shared
`MarketDataService`. These are dependencies, not duplicated implementations.
They can be extracted into `shared` modules in a later pass after dependency
boundaries are documented.

## Current migration policy

- Do not delete the original feature implementation during extraction.
- Keep the copied business logic faithful to the source.
- Change only import paths required by the new module location.
- Do not connect screens to new paths until the module and its dependencies are reviewed.
- Add a module to `modular_library.dart` only after its imports are coherent.

## بخش دوم انتقال ماژول‌ها

در این مرحله، فایل‌های موجود از شاخه `main` بدون بازنویسی منطق اصلی به ساختار کتابخانه کپی شده‌اند:

- صفحه‌های مدیریت حساب، عملکرد حساب، سرمایه، سود و زیان، اهداف و تنظیمات.
- صفحه‌ها و دیالوگ‌های مدیریت معاملات، معاملات باز، تاریخچه، جزئیات و ثبت معامله.
- صفحه‌های بازار، درگاه داده بازار و عیب‌یابی منابع.
- صفحه و ویجت چارت فیوچرز LBank و صفحه چارت تکنیکال.
- دفترچه آدرس پروژه (داده، مخزن و صفحه).
- زیرساخت مشترک: پایگاه داده، سرویس داده بازار، تنظیمات قالب‌بندی اعداد، تایپوگرافی و تنظیمات ظاهری.

مسیرهای جدید در فایل `modular_library.dart` نیز export شده‌اند تا در مراحل بعدی قابل ارجاع باشند.

**نکته مهم:** این مرحله انتقال فایل و آماده‌سازی سطح دسترسی کتابخانه است؛ هنوز یکپارچه‌سازی وابستگی‌های داخلی فایل‌های منتقل‌شده، اصلاح importها برای استقلال کامل، و بررسی تحلیل ایستا/بیلد انجام نشده است. فایل‌های اصلی `lib/features` و `lib/core` حذف نشده‌اند.


## Shared financial arithmetic

- `shared/finance/pnl_math.dart` is the pure common arithmetic kernel for gross PnL, fees, and net PnL.
- Capital, profit/loss reporting, account targets, and trade calculators delegate their arithmetic to this kernel.
- Each module retains its existing storage semantics (for example, how a persisted `final_pnl` value of zero is interpreted); the shared kernel does not decide database fallback policy.
- Unit tests for the shared formulas live in `test/modular_library/shared/finance/pnl_math_test.dart`.
