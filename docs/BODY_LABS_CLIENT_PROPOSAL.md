# PROJECT HANDOVER & LAUNCH COST PROPOSAL
## BODY LABS FITNESS NETWORK — Cross-Platform Mobile App (iOS & Android) & Secure Cloud Backend

<p align="center">
  <img src="../mobile/assets/images/body_labs_logo.png" alt="BODY LABS FITNESS NETWORK Logo" width="140" />
</p>

**Prepared For:** Management, BODY LABS FITNESS NETWORK (EST 2021)  
**Prepared By:** Sahan *(Software Development & Deployment Provided Complimentary — **LKR 0**)*  
**Date:** December 11, 2026  
**USD → LKR Reference:** CBSL Indicative Spot Rate `LKR 333.10` | **Estimated Bank Card Rate (incl. ~4% TT Selling + FX/Stamp Fee): `LKR 346.50 / USD`**

> **100% Transparent Cost-Only Handover:** All software engineering, futuristic UI/UX design, backend security development, testing, and App Store deployment work are provided **100% FREE (LKR 0)**. The client only covers the **exact mandatory third-party platform fees** (Google, Apple, Domain Registry, Cloud Server) required to publish and run the app live. All accounts will be registered directly under the client's name and card.

---

## 1. What the Client Receives (Included at LKR 0 Development Fee)

### A. Cross-Platform Mobile Application (Android + iOS)
- Custom-branded **BODY LABS** futuristic Obsidian Black & Electric Crimson UI with motion animations and custom native launcher icons.
- **Gym Owner Command Center**:
  - Multi-branch registration & live branch switcher (`All Branches` or per-branch view).
  - Real-time KPI Dashboard: monthly revenue (Cash / Desk Card / PayHere Online breakdown), collection percentage, active vs. unpaid member counts, and recent payment history.
  - Member registration with phone **camera/gallery face capture**, unique Card / Register Numbers (e.g., `BL-CMB-0001`), and auto-generated shareable member login credentials.
  - **Instant Card Number Search & Payment Marking**: Search by Card Number, Name, or Phone → verify member face portrait → view 12-month payment calendar & full payment history → mark Cash/Desk Card payments with receipt numbers (duplicate billing automatically prevented).
  - **Month-End Unpaid / Overdue Visual Face Radar**: Large face-portrait grid displaying unpaid/overdue members with Card Numbers, unpaid months, and balance due — with one-tap **Mark Paid** and **Call** actions.
  - Coach profiles, training packages (LKR), available date/time slot management, and confirmed booking tracking.
  - Special gym events publisher with live member RSVP counts.
- **Client (Member) Athlete Hub**:
  - Secure login using owner-issued username & password with private password update prompt.
  - Interactive 3D-tilt **Holographic Digital Member Pass** showing face portrait, Card Number, branch, and live `ACTIVE` / `PAYMENT DUE` status.
  - Full 12-month payment history, digital receipts, and **PayHere Online Monthly Payments**.
  - Coach package browsing, available date/time slot picker, online checkout with atomic slot locking (no double bookings), and **My Bookings** tracker.
  - Special gym events feed with one-tap RSVP.

### B. Enterprise-Secure Backend API
- **Argon2id** password hashing, short-lived JWT access tokens + rotating refresh tokens with automatic token-reuse revocation.
- Hardware-encrypted mobile token storage (**Android Keystore / iOS Keychain**).
- Strict Owner/Client RBAC and multi-tenant branch isolation.
- Private EXIF-stripped WebP face photo storage served only through JWT-verified ownership endpoints.
- Server-side **PayHere** cryptographic hash signing & timing-safe webhook (`md5sig`) verification, rate limiting, Zod validation, Helmet headers, and immutable `AuditLog`.

---

## 2. Mandatory Third-Party Purchases Needed to Publish Live (With Official Pricing Proof)

Every item below is billed directly by the official provider. Click the **Official Proof URL** to verify the published rate.

| # | Service / Provider | Billing Cycle | Official Rate | CBSL Spot LKR (`333.10`) | Est. Card Cost LKR *(incl. ~4% Bank FX)* | Official Proof URL | What the Client Gets |
| :---: | :--- | :--- | :--- | :---: | :---: | :--- | :--- |
| **1** | **Google Play Console** *(Android Publishing)* | **One-time (Lifetime)** | **$25 USD** | LKR 8,330 | **LKR 8,665** | https://support.google.com/googleplay/android-developer/answer/6112435 | Permanent official Google Play Store publisher account owned by Body Labs; publishes the Android app worldwide with unlimited future updates and analytics. *(Never renews.)* |
| **2** | **Apple Developer Program** *(iOS App Store)* | **Annual** | **$99 USD / yr** | LKR 32,980 | **LKR 34,305 / yr** | https://developer.apple.com/programs/ | Official Apple App Store publisher account for all iPhone/iPad members, TestFlight beta testing, and Apple Push Notification (APNs) certificates. |
| **3** | **Brand Domain Name** *(Choose 1 option)* | **Annual** | **LKR 5,000 / yr** *(Economy `.lk`)* or **$11.17 USD / yr** *(`.com`)* or **LKR 1,000 / yr** *(`.com.lk`)* | LKR 5,000 *(or LKR 3,720)* | **LKR 5,000 / yr** *(local LKR, VAT incl.)* *(or **LKR 3,870** for `.com`)* | https://www.domains.lk/domain-payments/ and https://www.cloudflare.com/products/registrar/ | Branded secure HTTPS endpoint (`https://api.bodylabs.lk`) required for PayHere payment webhooks, Apple iOS HTTPS security, and mandatory App Store Privacy/Refund Policy pages. |
| **4** | **24/7 Cloud Server + PostgreSQL Database** *(Recommended: Railway Hobby)* | **Monthly** | **$5 USD / mo** *(includes $5 usage credit)* | LKR 1,665 / mo | **LKR 1,735 / mo** *(~LKR 20,820 / yr)* | https://railway.com/pricing | 24/7 always-on live backend API server + dedicated PostgreSQL database storing all branches, members, payments, bookings, and audit logs with automatic SSL and zero sleep delays. |
| **4b** | *Optional Fixed-Tier Alternative:* **Render Cloud** *(Starter Web + Postgres)* | **Monthly** | **$13 USD / mo** *($7 + $6)* | LKR 4,330 / mo | **LKR 4,505 / mo** *(~LKR 54,060 / yr)* | https://render.com/pricing | Dedicated flat-rate Starter Web Service + Managed PostgreSQL with point-in-time recovery. |

---

## 3. Services Included at **LKR 0** (Official Free Tiers — Nothing to Buy!)

| Service | Official Price | Card Required? | Official Proof URL | What the Client Gets at LKR 0 |
| :--- | :--- | :---: | :--- | :--- |
| **PayHere Sri Lanka (LITE Plan)** *(Online Payments)* | **LKR 0 Setup** / **LKR 0 / month** *(3.30% deducted per online transaction only)* | No *(needs Sri Lankan BR + Bank Account)* | https://www.payhere.lk/pricing | Accepts Visa, MasterCard, FriMi, Genie, eZ Cash & mCash directly into the gym's bank account (up to LKR 200,000/mo online volume). **0% fee on Cash & Desk Card payments.** |
| **Firebase Cloud Messaging (FCM)** *(Spark Plan — Push Notifications)* | **$0 (100% Free, Unlimited)** | **No** | https://firebase.google.com/pricing | Unlimited Android & iOS push notifications for month-end payment reminders and special gym event alerts — zero Firebase purchase required. |
| **Cloudflare R2 Object Storage** *(Face Photos & Banners)* | **$0 / month** *(10 GB storage, 1M writes, 10M reads, $0 bandwidth)* | Card on file to activate *(billed $0 under 10 GB)* | https://developers.cloudflare.com/r2/pricing/ | Permanent private cloud storage for **300,000+ EXIF-stripped WebP member face portraits** (~30 KB each) with zero download/egress charges. |
| **Cloudflare / Let's Encrypt SSL** *(HTTPS Security)* | **$0 (Free)** | No | https://www.cloudflare.com/application-services/products/ssl/ | Bank-grade HTTPS encryption for logins, member photos, and payment webhooks. |
| **Codemagic Cloud iOS Builder** *(Free Tier)* | **$0 / month** *(500 Apple Silicon macOS mins/mo)* | No | https://codemagic.io/pricing/ | Compiles and publishes signed iOS apps directly to Apple App Store — **eliminates any need to buy a Mac**. |
| **Privacy Policy & Terms Hosting** *(Cloudflare Pages / GitHub Pages)* | **$0 (Free)** | No | https://pages.cloudflare.com/ | Hosts the mandatory Privacy Policy, Terms & Refund Policy web pages required by Google Play, Apple App Store, and PayHere. |

---

## 4. Exact Total Payable by Client (Zero Developer Profit / Zero Developer Out-of-Pocket)

### Option A — Full Launch: Android + iOS + PayHere + Cloud *(Recommended)*

| Cost Item | Amount (Estimated LKR incl. Bank FX) | Payment Timing |
| :--- | ---: | :--- |
| **Software Development, Design & Deployment Fee** | **LKR 0 (FREE)** | Complimentary |
| **Google Play Console** ($25 one-time) | **LKR 8,665** | Upfront (One-time lifetime) |
| **Apple Developer Program** ($99/yr) | **LKR 34,305** | Upfront (Year 1) |
| **`.lk` Brand Domain (`bodylabs.lk`)** | **LKR 5,000** | Upfront (Year 1) *(or LKR 3,870 for `.com`)* |
| **PayHere LITE + Firebase + R2 + SSL + Codemagic** | **LKR 0** | Free |
| **TOTAL UPFRONT TO PUBLISH BOTH APPS** | **~LKR 48,000** | Needed before Store submission |
| **Monthly Cloud Server + PostgreSQL** (Railway $5/mo) | **~LKR 1,735 / month** | Monthly *(or **~LKR 20,820** for full 12 months)* |
| **GRAND TOTAL FOR FULL YEAR 1 (All-Inclusive)** | **~LKR 68,800** | Covers 100% of Year 1 costs |
| *Year 2+ Ongoing Cost (No Google Play renewal)* | *~LKR 60,125 / year* | *(~LKR 5,010 / month average)* |

---

### Option B — Android-First Budget Launch *(Start with Google Play Now, Add iOS Later)*

| Cost Item | Amount (Estimated LKR incl. Bank FX) | Payment Timing |
| :--- | ---: | :--- |
| **Software Development, Design & Deployment Fee** | **LKR 0 (FREE)** | Complimentary |
| **Google Play Console** ($25 one-time) | **LKR 8,665** | Upfront (One-time lifetime) |
| **`.lk` Brand Domain (`bodylabs.lk`)** | **LKR 5,000** | Upfront (Year 1) |
| **PayHere LITE + Firebase + R2 + SSL** | **LKR 0** | Free |
| **TOTAL UPFRONT TO PUBLISH ANDROID APP** | **~LKR 13,700** | Needed before Play Store submission |
| **Monthly Cloud Server + PostgreSQL** (Railway $5/mo) | **~LKR 1,735 / month** | Monthly *(or **~LKR 20,820** for full 12 months)* |
| **GRAND TOTAL FOR FULL YEAR 1 (Android-Only)** | **~LKR 34,500** | Covers 100% of Year 1 costs |

---

## 5. Account Ownership & Billing Policy (Client Direct-Card Setup)

To keep all accounts permanently owned by **BODY LABS FITNESS NETWORK** and avoid any third-party card billing issues:
1. All external accounts (**Google Play**, **Apple Developer**, **Domain**, **Railway**, **Cloudflare**, **Firebase**, and **PayHere**) will be created using **Body Labs' official business email** and linked to **the Client's Visa/MasterCard** (international e-commerce enabled).
2. All online membership & coach payments collected via **PayHere** settle **directly into Body Labs' Sri Lankan bank account**.
3. **What the Client Needs to Provide to Start Publishing**:
   - Business Gmail / email address (e.g. `bodylabsfitness@gmail.com`)
   - International-enabled **Visa or MasterCard** (for Google Play, Apple Developer, Railway & Cloudflare R2 activation)
   - **NIC / Passport** (for Google Play & Apple Developer identity verification)
   - Sri Lankan **Business Registration (BR)** & **Bank Account details** (for PayHere merchant approval)
