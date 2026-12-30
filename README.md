# GymSetu
Flutter for Android and iOS • English interface • light, dark and system themes

<img src="docs/overview.png" width="300" alt="Owner overview"> <img src="docs/members.png" width="300" alt="Dark member directory">
<img src="docs/dark.png" width="300" alt="Dark overview"> <img src="docs/renewals.png" width="300" alt="Renewal desk">

## Version 0.2
- The logo types in at launch. Pressable cards, page transitions and attendance bars respond to the system reduced-motion setting.
- Open the bell to review the daily renewal queue. Seven days before and seven days after expiry are included. At day eight overdue, choose Continue daily, Follow up or Stop. A new approval resets this preference. Opened drafts do not confirm delivery.
- Under More → Team & payroll, choose a staff member to mark attendance, add a bonus or record a payout. Salary and commission are monthly rupee amounts. Saved payouts also appear in expenses. The app does not transfer funds. Rates are captured when the monthly ledger is first opened.

## Run the development build
Use Flutter 3.50.4 and an Android or iOS development environment.

```sh
flutter pub get
flutter test
flutter run
```

Without configuration, the app opens an offline demo with fictional records and a role preview under More. No external messaging, payment or cloud credentials are bundled. Demo edits persist on the device. Clear app data to reset. Use sample data only.

### Try it
1. Open Payments and approve Aarav's pending renewal. Check the expiry in Members.
2. Tap a member and select Update photo. Open Membership card to share the QR pass.
3. Select Check in and scan the pass or enter its eight-character ID. Confirm the member's photo. A second check-in today is blocked.
4. Switch branches from the header and try the same card. Transfer the member from the original branch to change access.
5. More includes plan editing, enquiries, staff salary records, equipment notes, monthly cash totals, deleted member recovery, activity and WhatsApp drafts. Review and send manually using a consenting test number. Phone input assumes India.

### Optional owner-only development backend
Apply supabase/migrations/202612300001_gym.sql to a fresh test project. Enable email authentication. Use the public key only.

```sh
flutter run --dart-define=SUPABASE_URL=https://PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=PUBLIC_KEY
```

Each owner has one workspace. The app caches a snapshot locally and retries sync every 30 seconds. A version mismatch halts sync to protect remote edits. There is no merge interface yet. Use one device per test account. Screen authentication is requested for private tools in cloud mode. The preview role switch is disabled there.

## Release boundaries
This is a development prototype. Do not onboard real gyms. The local cache is unencrypted, photos are embedded in snapshots, and conflict recovery, scalable storage, individual trainer accounts and server permissions are unfinished. The demo bypasses device authentication. The member QR identifies a record. Staff must compare the photo in person.

The following are planned and do not run in this build.

- Razorpay collection, webhook verification, payment links, platform billing and trial enforcement. Planned pricing is ₹299 setup, 7 free days, ₹799 monthly or ₹7,999 annually and ₹399 monthly per extra branch. Messaging costs extra.
- Meta WhatsApp automation, opt-in management, approved provider templates, scheduled media campaigns and delivery tracking. The current composer opens a manual draft. Reminder groups exclude pending payments.
- Owner-approved referral rewards, automated payroll processing, combined reports, workout and nutrition tracking, lead automation, real-time notifications and full audit rollback.
- AI creative generation, retention analysis, multilingual voice assistant and the separate platform admin web console.

Native camera, authentication and sharing require device testing. Configure signing and platform identifiers before distribution. Release signing is not configured.
