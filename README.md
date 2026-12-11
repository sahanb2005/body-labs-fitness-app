<div align="center">

<img src="mobile/assets/images/body_labs_logo.png" alt="BODY LABS FITNESS NETWORK Logo" width="160" />

# BODY LABS FITNESS NETWORK

### Futuristic Cross-Platform Gym Management & Athlete Platform (iOS + Android + Web)

[![Flutter](https://img.shields.io/badge/Flutter-3.x%20(iOS%20%7C%20Android%20%7C%20Web)-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Node.js](https://img.shields.io/badge/Node.js-24%20TypeScript-339933?style=for-the-badge&logo=nodedotjs&logoColor=white)](https://nodejs.org)
[![Prisma](https://img.shields.io/badge/Prisma-ORM%20(SQLite%20%2F%20PostgreSQL)-2D3748?style=for-the-badge&logo=prisma&logoColor=white)](https://www.prisma.io)
[![Security](https://img.shields.io/badge/Security-Argon2id%20%2B%20JWT%20Rotation-FF2424?style=for-the-badge&logo=shield&logoColor=white)](#security-architecture)
[![PayHere](https://img.shields.io/badge/Payments-PayHere%20Sri%20Lanka%20LKR-00E676?style=for-the-badge)](#online-payments-payhere)

*A unified, cyber-obsidian dual-portal gym ecosystem connecting **Gym Owners** and **Athletes** — built with high-contrast futuristic motion design, visual face-ID overdue tracking, PayHere LKR online checkout, and defense-in-depth backend security.*

</div>

---

## Live App Preview

<div align="center">

| Owner Portal — Month-End Unpaid Face Radar | Client Portal — Holographic Athlete Hub |
| :---: | :---: |
| <img src="docs/screenshots/owner_unpaid_face_radar.png" alt="Owner Month-End Unpaid Face Radar" width="290" /> | <img src="docs/screenshots/client_athlete_hub.png" alt="Client Holographic Member Pass" width="290" /> |
| *Large authenticated face-portrait grid with Card Numbers, overdue month counters, instant Mark Paid & direct Call.* | *3D-tilt Holographic Digital Member Pass, live Active/Due status, online PayHere checkout & special gym events.* |

</div>

---

## Key Features

### 1. Gym Owner Command Center
- **Multi-Branch Architecture**: Register and manage multiple gym branches with independent monthly fees and month-end due dates, plus an instant branch switcher (`All Branches` or per-branch scope).
- **Live Command Dashboard**: Real-time monthly revenue in `LKR`, collection percentage progress bar, payment channel breakdown (**Cash / Desk Card / PayHere Online**), active vs. unpaid member metrics, confirmed coach sessions, and recent payment feed.
- **Client Registration with Face Capture & Credential Provisioning**: Register new members under any branch, capture or upload their **face portrait** via device camera/gallery, assign or auto-generate unique **Card / Register Numbers** (e.g. `BL-CMB-0001`), and automatically issue copy-ready client app login credentials.
- **Instant Card Number Lookup & Payment Marking**: Search any member by Card/Register Number, Name, or Phone to inspect their face portrait, interactive **12-Month Payment Matrix**, and full chronological payment history — then mark **Cash** or **Desk Card** payments with automatic receipt generation and duplicate-month protection.
- **Month-End Unpaid / Overdue Visual Face Radar**: Dedicated unpaid tab toggling between *"Unpaid This Month"* and *"Past Due / Overdue"* — rendering large face portraits, card numbers, unpaid months, and balance due so owners can visually recognize members on the gym floor and follow up with one-tap **Mark Paid** or **Call**.
- **Coaches, Packages & Available Date Slots**: Add coaches per branch, create LKR training packages, publish open coaching dates/time slots, and track confirmed member bookings.
- **Special Events Publisher**: Broadcast competitions, transformation challenges, workshops, or network-wide special events and monitor live member RSVP counts.

### 2. Client Athlete Hub
- **Unified Secure Login**: Athletes log in using owner-provided credentials with a built-in prompt to upgrade temporary passwords to a private password.
- **3D Holographic Digital Member Pass**: Gesture-interactive dark-carbon athlete card featuring the Body Labs watermark, shimmer scanline, face portrait, Card Number, branch badge, and real-time `ACTIVE` / `PAYMENT DUE` status.
- **Monthly Payments & Online PayHere Checkout**: Inspect 12-month payment history & receipts (Cash, Desk Card, and Online) and pay due monthly fees online via **PayHere** (Visa, MasterCard, Frimi, Genie, eZ Cash) with an integrated Sandbox simulator + Live WebView.
- **Coach Package Discovery & Slot Booking**: Browse branch coaches and training packages, choose an available coach date/time slot, pay online, and lock the slot atomically (zero double-bookings) with a dedicated **My Bookings** tracker.
- **Special Events & One-Tap RSVP**: Stay up to date on gym competitions and challenges and reserve spots with a single tap.

---

## System Architecture

```mermaid
flowchart LR
    subgraph Mobile["Flutter Cross-Platform App (iOS + Android + Web)"]
        OwnerUI["Owner Command Center"]
        ClientUI["Client Athlete Hub"]
        Keystore["Android Keystore / iOS Keychain"]
        Dio["Dio + Auto 401 Refresh Interceptor"]
    end

    subgraph Backend["Super-Secure Node.js 24 + TypeScript API"]
        Guard["Helmet + CORS + Rate Limiter + Zod"]
        Auth["Argon2id + JWT + Refresh Token Families"]
        Modules["Branches, Clients, Payments, Coaches, Events"]
        Media["Authenticated EXIF-Stripped Face Media"]
        PayHere["PayHere Server Hash Signer & Webhook Verifier"]
        Audit["Immutable AuditLog"]
    end

    subgraph Infra["Persistence & Gateways"]
        DB["Prisma ORM (SQLite Dev / PostgreSQL Prod)"]
        Vault["Private Media Storage"]
        Gateway["PayHere Sri Lanka (Sandbox / Live)"]
    end

    OwnerUI --> Dio
    ClientUI --> Dio
    Dio <--> Keystore
    Dio <--> Guard
    Guard --> Auth
    Auth --> Modules
    Auth --> Media
    Auth --> PayHere
    Modules --> DB
    Modules --> Audit
    Audit --> DB
    Media --> Vault
    PayHere <--> Gateway
```

---

## Security Architecture

| Layer | Security Implementation |
| :--- | :--- |
| **Password Hashing** | Native Node.js 24 OpenSSL **Argon2id** (`19 MiB` memory, random 16-byte nonce, constant-time `timingSafeEqual` verification) |
| **Session & Token Rotation** | Short-lived JWT Access Tokens (`15m`) + opaque Rotating Refresh Tokens (`30d`, HMAC-SHA256 hashed in DB) with **automatic token-reuse family revocation** |
| **Mobile Credential Storage** | Hardware-backed encryption via `flutter_secure_storage` (Android EncryptedSharedPreferences/Keystore & iOS Keychain) |
| **Multi-Tenant RBAC** | Strict `OWNER` vs `CLIENT` role guards and per-resource branch ownership enforcement across every endpoint |
| **Protected Face Portraits** | Magic-byte validation via `sharp`, full EXIF/GPS stripping, normalized `512x512` WebP under private UUID keys, served only via JWT-authenticated ownership-checked routes (`/api/media/faces/:clientId`) |
| **Payment Integrity** | PayHere `MERCHANT_SECRET` never leaves the server; webhook validates `md5sig` using timing-safe comparison, amount/currency matching, and idempotent settlement |
| **Concurrency & Defense** | Atomic Prisma `$transaction` coach slot locking, unique `(clientId, billingYear, billingMonth)` payment constraint, `helmet`, `zod` strict validation, tiered brute-force `express-rate-limit`, and immutable `AuditLog` |

---

## Repository Structure

```text
GYM/
├── backend/                     # Node.js 24 + TypeScript + Express 5 + Prisma API
│   ├── prisma/
│   │   ├── schema.prisma        # Full multi-branch relational schema
│   │   └── seed.ts              # Realistic Body Labs demo dataset + WebP face portraits
│   ├── src/
│   │   ├── config/              # Zod-validated env & Prisma client
│   │   ├── middleware/          # JWT auth, RBAC, centralized error handler
│   │   ├── modules/             # auth, branches, clients, payments, coaches, events, media
│   │   └── utils/               # Argon2id, JWT, PayHere signer, Sharp media, Audit logger
│   ├── tests/                   # Vitest + Supertest security & workflow test suite
│   ├── docker-compose.yml       # Production-ready PostgreSQL 16 service
│   └── .env.example             # Environment configuration template
├── mobile/                      # Flutter Cross-Platform App (iOS + Android + Web)
│   ├── assets/images/           # Body Labs Fitness Network emblem
│   ├── android/                 # Native Android project (lk.bodylabs.body_labs)
│   ├── ios/                     # Native iOS Xcode project & permissions
│   └── lib/
│       ├── core/                # Obsidian/Crimson theme, Dio client, SecureStore, models, auth state
│       ├── features/
│       │   ├── auth/            # Animated Splash, Login Terminal, Owner Registration
│       │   ├── owner/           # Command Hub, Members, Client Detail, Unpaid Face Radar, Coaches, Events
│       │   └── client/          # Athlete Hub, Holographic Pass, Online Payments, Coach Booking, Events
│       └── shared/widgets/      # GlassCard, NeonButton, FuturisticBackground, AuthorizedFaceAvatar, PayHere Sheet
└── docs/screenshots/            # Verified UI preview screenshots
```

---

## Quick Start (Local Development)

### Prerequisites
- **Node.js** `v24+` & **npm**
- **Flutter SDK** `3.24+` (tested on Flutter `3.50.2` / Dart `3.14.2`)
- Android Studio / Xcode (for mobile builds)

### 1. Start the Secure Backend API
```bash
cd backend
cp .env.example .env
npm install
npx prisma generate
npx prisma db push
npm run seed
npm run dev
```
The API runs on `http://localhost:4000` (`/api/health`).

Run the automated security & API test suite:
```bash
npm test
```

### 2. Run the Flutter Mobile App
```bash
cd mobile
flutter pub get
```

- **Physical Android Phone (USB Debugging — Recommended)**:
  ```bash
  adb reverse tcp:4000 tcp:4000
  flutter run --dart-define=API_BASE_URL=http://127.0.0.1:4000
  ```
- **Android Emulator**:
  ```bash
  flutter run
  ```
  *(Automatically connects to `http://10.0.2.2:4000`.)*
- **iOS Simulator / iPhone (macOS)**:
  ```bash
  flutter run
  ```
- **Chrome / Web Preview**:
  ```bash
  flutter run -d chrome
  ```

### Default Seeded Accounts
| Role | Username | Password | Notes |
| :--- | :--- | :--- | :--- |
| **Gym Owner (Single Exclusive)** | `IsharaBody@2021` | `1234` | Forced 6-digit phone OTP verification & credential update on first login |
| **Client (First-Time Login / Due)** | `dilshan` | `Client@2026!` | Card `BL-CMB-0003` — triggers first-time profile onboarding & PayHere due flow |
| **Client (Paid)** | `kasun` | `Client@2026!` | Card `BL-CMB-0001` — active current-month pass |

---

## Core REST API Endpoints

| Area | Key Endpoints |
| :--- | :--- |
| **Auth** | `POST /api/auth/register-owner`, `POST /api/auth/login`, `POST /api/auth/refresh`, `POST /api/auth/logout`, `POST /api/auth/change-password`, `GET /api/auth/me` |
| **Branches** | `GET /api/branches`, `POST /api/branches`, `PATCH /api/branches/:id`, `GET /api/branches/dashboard` |
| **Clients** | `POST /api/clients` *(multipart face upload)*, `GET /api/clients?q=`, `GET /api/clients/by-card/:cardNumber`, `GET /api/clients/:id`, `POST /api/clients/:id/face`, `POST /api/clients/:id/reset-credentials` |
| **Payments** | `POST /api/payments/mark`, `GET /api/payments/unpaid`, `GET /api/payments/history`, `GET /api/payments/my`, `POST /api/payments/online/monthly/initiate`, `POST /api/payments/payhere/notify` |
| **Coaches** | `GET /api/coaches`, `POST /api/coaches`, `POST /api/coaches/:id/packages`, `POST /api/coaches/:id/slots`, `POST /api/coaches/bookings/initiate`, `GET /api/coaches/bookings/my` |
| **Events** | `GET /api/events`, `POST /api/events`, `DELETE /api/events/:id`, `POST /api/events/:id/rsvp` |
| **Private Media** | `GET /api/media/faces/:clientId`, `GET /api/media/coaches/:coachId`, `GET /api/media/events/:eventId` |

---

## Production Launch Checklist

1. **Database**: Switch `provider = "postgresql"` in `backend/prisma/schema.prisma`, launch PostgreSQL (`docker compose up -d` or managed DB), and run migrations.
2. **Environment**: Set `NODE_ENV=production`, strong 64-char `JWT_ACCESS_SECRET` & `JWT_REFRESH_SECRET`, restricted `CORS_ORIGINS`, HTTPS `APP_PUBLIC_BASE_URL`, `PAYHERE_SANDBOX=false`, and live PayHere merchant credentials.
3. **Cloud Media**: Connect face/event image storage to Cloudflare R2 or AWS S3 for stateless cloud deployments.
4. **Mobile Release**: Set `android:usesCleartextTraffic="false"` in `AndroidManifest.xml`, configure Android release signing keystore, and build release artifacts (`flutter build appbundle` / `flutter build ipa`).

---

<div align="center">
  <sub>Built for <b>BODY LABS FITNESS NETWORK (EST 2021)</b></sub>
</div>
