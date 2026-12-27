<p align="center">
  <img src="app/assets/images/app_icon.png" alt="Smart Counter Logo" width="120" height="120" />
</p>

<h1 align="center">Smart Counter</h1>

Smart Counter is a modern, multi-branch retail **Point of Sale (POS), inventory, purchasing, and analytics platform** built for clothing and textile stores. It brings product variants, sales invoicing, UPI payments, AI-assisted purchase bill scanning, supplier management, stock transfers, financial reporting, and role-based staff operations together in one cross-platform application.

Smart Counter is designed to start as a single-store management app and scale smoothly across multiple branches with shared inventory tracking, branch-scoped staff permissions, and centralized PostgreSQL storage powered by Supabase.

## What the Core Provides

- **Inventory & Variant Catalog:** Products, categories, subcategories, size/color variants, per-variant images with built-in cropping, cost and retail price management, low-stock alerts, and CSV/Excel import and export.
- **Sales, Invoicing & UPI Payments:** Fast manual checkout, sequential invoice numbering, printable/shareable PDF invoices, and UPI QR payment tracking (`pending`, `processing`, `paid`, `failed`, `cancelled`).
- **Purchasing & Bill Lifecycle:** Manual stock entries, supplier purchase orders, monthly purchase views, pending bill payment tracking, purchase edit audits, and purchase returns.
- **AI Purchase Bill OCR:** Upload supplier bills (`PDF`, `JPG`, `JPEG`, `PNG`) to automatically extract structured invoice line items via a Supabase Edge Function powered by the Gemini Vision API, then review and match products before committing stock.
- **Stock Ledger & Multi-Branch Transfers:** Real-time stock movement ledger with SKU-level audit trails, branch switching, and inter-branch stock transfer workflows.
- **Suppliers:** Supplier directory with state code support, linked purchase records, and payable tracking.
- **Dashboard & Analytics:** Operational dashboard KPIs, stock valuation breakdowns, sales analytics with category and item drill-downs, and downloadable reports.
- **Users, RBAC & Audit Logs:** Supabase authentication (including Google Sign-In), guided first-time store setup, role-based access (`owner`, `manager`, `staff`), user verification/suspension workflows, soft deletes, branch scoping, and activity logging.

## Tech Stack

| Layer | Technology |
| --- | --- |
| **Client App** | Flutter (Dart `^3.11.1`), Material 3 |
| **State & Routing** | `flutter_bloc`, `equatable`, `go_router` |
| **Backend & Database** | Supabase (PostgreSQL, Auth, Storage, Edge Functions) |
| **OCR Edge Runtime** | Deno / TypeScript + Gemini Vision API |
| **Documents & Export** | `pdf`, `printing`, `csv`, `excel`, `qr_flutter`, `share_plus` |
| **Auth & Media** | `supabase_flutter`, `google_sign_in`, `image_picker`, `image_cropper`, `cached_network_image` |
| **Utilities** | Python 3 (database cloning helper script) |

## Repository Layout

```text
Store_Management/
├── app/                         # Flutter application (Android, iOS, Web, Desktop)
│   ├── lib/
│   │   ├── main.dart            # App entry point, Supabase init, BLoC & router setup
│   │   └── src/
│   │       ├── core/            # Env config, models, services, platform utils
│   │       ├── data/            # Data layer scaffolding
│   │       ├── domain/          # Domain layer scaffolding
│   │       └── presentation/    # Screens, BLoCs, widgets, routing, theme
│   ├── test/                    # Unit & widget test suites
│   └── pubspec.yaml             # Flutter dependencies and launcher icon config
├── backend/
│   ├── migrations/              # SQL schema & incremental PostgreSQL migrations
│   └── src/                     # Placeholder Node.js/Express MVC scaffold
├── supabase/
│   └── functions/
│       └── extract-purchase-bill/  # Deno Edge Function for AI OCR invoice extraction
├── shared/
│   ├── assets/                  # Shared brand/placeholder assets
│   └── scripts/
│       └── clone_database.py    # Utility to clone core settings between Supabase projects
└── docs/                        # Business requirements, architecture notes, UI mockups
```

> **Note:** All live backend operations currently run through **Supabase** (PostgreSQL, Auth, Storage, and Edge Functions). `backend/migrations/` is the source of truth for SQL database migrations, while `backend/src/` is reserved as a future Node.js/Express service scaffold.

## Quick Start for Developers

### Prerequisites

- **Flutter SDK** compatible with Dart `^3.11.1`
- **Supabase project** (PostgreSQL database, Auth enabled, and a public `product-images` Storage bucket)
- **Supabase CLI** (optional, required only if deploying or developing Edge Functions locally)
- **Gemini API key** (required only for the `extract-purchase-bill` OCR Edge Function)

### 1. Clone and Install App Dependencies

```bash
git clone https://github.com/Abhi22rage/Store_Management.git
cd Store_Management/app
flutter pub get
```

### 2. Configure Environments

Environment selection is managed in [`app/lib/src/core/env/env.dart`](app/lib/src/core/env/env.dart), which supports both a default code toggle (`AppEnvironment.dev` / `AppEnvironment.prod`) and a compile-time CLI override:

```bash
# Run against Development / Staging
flutter run --dart-define=ENV=dev

# Run against Production
flutter run --dart-define=ENV=prod
```

Configure your own Supabase project values (`supabaseUrl`, `supabaseAnonKey`, and `storageUrl` pointing to your `product-images` bucket) for each environment before deploying to your own infrastructure.

### 3. Apply Database Migrations

Apply the SQL migrations in `backend/migrations/` to your Supabase PostgreSQL database in chronological order (via the Supabase SQL Editor or CLI). Key schema components include:

- Core catalog & variants (`items`, `items_size`, `categories`)
- Sales, invoices & payments (`sales`, sequential invoice numbers, UPI payment records)
- Purchases, returns, edits & OCR extractions (`purchases`, `purchase_payments`, `purchase_bill_extractions`)
- Multi-branch & audit (`branches`, `stock_transfers`, `stock_movements`, `activity_logs`)
- Auth & RBAC (`profiles` with verification, role, branch scoping, and soft-delete fields)

### 4. Deploy the OCR Edge Function (Optional)

To enable automated supplier bill scanning, set your Gemini API secret and deploy the Edge Function:

```bash
supabase secrets set GEMINI_API_KEY=<YOUR_GEMINI_API_KEY>
supabase functions deploy extract-purchase-bill
```

### 5. Run Tests

```bash
cd app
flutter test
```

The test suite covers analytics models and exports, stock valuation and low-stock utilities, OCR product matching, purchase verification/editing/returns, invoice helpers, supplier workflows, and user management/profile screens.

## Deployment Options

- **Mobile (Android / iOS):** Android-first touch-friendly experience built with Flutter (`flutter build apk` / `flutter build appbundle` / `flutter build ios`), passing `--dart-define=ENV=prod` for live builds.
- **Web & Desktop:** Supports Flutter Web, Windows, macOS, and Linux targets with platform-aware CSV and PDF download helpers (`flutter build web` / `flutter build windows`).
- **Backend (Supabase Cloud or Self-Hosted):** Host PostgreSQL, Auth, Storage, and Edge Functions on Supabase Cloud or a self-hosted Supabase instance.

## Documentation

- Business requirements: [`docs/DETAILS OF BUSINESS.md`](docs/DETAILS%20OF%20BUSINESS.md)
- Monorepo layout notes: [`docs/monorepo_structure.md`](docs/monorepo_structure.md)
- UI design prototypes: [`docs/Ui design/`](docs/Ui%20design)

## License

No license file is currently included in this repository. All rights reserved until a license is added.
