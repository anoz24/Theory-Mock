# Real-Time Driving Theory Mock Exam System

Two Flutter mobile applications (**`Examiner/`** and **`Candidate/`**) sharing one Firebase backend (**Firebase Auth**, **Cloud Firestore**, and **Firebase Cloud Messaging HTTP v1**).

Examiners create exam categories and True/False mock exams, monitor up to **2 concurrent candidates in real time**, and receive **push notifications** (with tap-to-navigate deep linking) whenever a candidate finishes or times out. Candidates register/sign in, browse categories, filter exams by date, claim one of the 2 live slots atomically, take timed True/False exams, and view their results.

---

## Table of Contents

1. [System Architecture](#system-architecture)
2. [Features Overview](#features-overview)
3. [Project Structure & Cubits](#project-structure--cubits)
4. [Course Labs → Project Mapping (Sections 1–8)](#course-labs--project-mapping-sections-18)
5. [Firebase Data Model, Concurrency & Security Rules](#firebase-data-model-concurrency--security-rules)
6. [End-to-End FCM Notification Flow](#end-to-end-fcm-notification-flow)
7. [Setup & Run Guide (Step-by-Step)](#setup--run-guide-step-by-step)
8. [Testing, Analysis & TA Demo Checklist](#testing-analysis--ta-demo-checklist)
9. [Known Limitations](#known-limitations)

---

## System Architecture

Both apps follow a strict **3-layer Clean Architecture** so UI widgets and state management stay completely decoupled from Firebase:

```text
UI (view/) ──▶ Cubit (cubit/) ──▶ Repository (data/repositories/) ──▶ Firebase
```

- **UI (`features/*/view/`)** never imports Firebase; it reads state via `BlocBuilder`, handles one-time navigation/snackbars via `BlocListener` / `BlocConsumer`, and calls Cubit methods.
- **Cubits (`features/*/cubit/`)** never import Firebase; every feature uses the **2-file Cubit pattern** (`*_cubit.dart` + `*_state.dart`) with `Equatable` states and `StreamSubscription` cleanup in `close()`.
- **Repositories (`data/repositories/`)** own all Firebase Auth, Cloud Firestore, FCM, and local notification calls.

```mermaid
flowchart LR
  subgraph CandidateApp ["Candidate App (Candidate/)"]
    C_UI["Auth / Browse / ExamDetail / ExamSession / Result"]
    C_Cubit["AuthCubit, BrowseCubit, ExamEntryCubit, ExamSessionCubit, ResultCubit"]
    C_Repo["AuthRepository, CategoriesRepository, ExamsRepository, NotificationsRepository"]
    C_UI --> C_Cubit --> C_Repo
  end

  subgraph Firebase ["Shared Firebase Backend"]
    Auth["Firebase Auth\n(Password + Anonymous)"]
    FS["Cloud Firestore\n(categories, exams, questions, attempts)"]
    FCM["Firebase Cloud Messaging\n(HTTP v1 • topic: examiners)"]
  end

  subgraph ExaminerApp ["Examiner App (Examiner/)"]
    E_Repo["AuthRepository, CategoriesRepository, ExamsRepository, AttemptsRepository, NotificationsRepository"]
    E_Cubit["CategoriesCubit, ExamsCubit, ExamFormCubit, LiveMonitorCubit, ResultsCubit, NotificationsCubit"]
    E_UI["Categories / Exams / ExamForm / LiveMonitor / Results"]
    E_Repo --> E_Cubit --> E_UI
  end

  C_Repo <--> Auth
  C_Repo <--> FS
  C_Repo -- "Service Account + googleapis_auth\nPOST messages:send" --> FCM
  FCM -- "Foreground, Background, Terminated Push" --> E_Repo
  E_Repo <--> Auth
  E_Repo <--> FS
```

---

## Features Overview

### Examiner App (`Examiner/`)
- **Silent Anonymous Sign-In:** Automatically signs in anonymously at launch via `AuthRepository.ensureSignedInAnonymously()` (no login screen).
- **Categories Management:** Grid of exam categories with camera or gallery image selection (`image_picker`), compressed and stored as Base64 in Firestore, plus delete confirmation that cascades to all exams and questions in that category.
- **Exams List & Builder:** Create exams with category pre-selected, title, date/time picker, duration (minutes), *"Show Final Score to Candidates"* toggle, and a dynamic list of True/False questions (add/remove freely, at least 1 required).
- **Live Monitor (Dual-Slot Telemetry):** Streams active attempts (`status == 'active'`) in real time. Displays candidate chips (`1 of 2` / `2 of 2` slots) and lets the examiner switch between candidates to inspect their current question number, progress bar, and each answered question marked **Correct (+1)** or **Incorrect (0)** against the answer key.
- **Results & Answer Breakdown:** Lists finished, timed-out, and quit attempts with score, formatted time taken, and an expandable per-question answer breakdown. Supports deep linking directly to a specific `attemptId` (highlights, auto-expands, and scrolls to that candidate).
- **FCM Push Notifications & Permission UX:**
  - Subscribes to FCM topic `examiners` and logs `FCM Token: ...` in the debug console.
  - Handles foreground (heads-up local notification + floating in-app `SnackBar`), background (`onMessageOpenedApp`), and terminated (`getInitialMessage` + `getNotificationAppLaunchDetails`) notification taps to navigate directly to `/exams/:examId/results/:attemptId`.
  - Includes an in-app notification bell with unread badge and history sheet, plus a live Android notification permission banner (**Enable** re-prompt + **Settings** native deep link via `MainActivity.kt` `MethodChannel`) that auto-refreshes when returning to the app.

### Candidate App (`Candidate/`)
- **Authentication & Route Guard:** Email/password registration (with display name) and login, persistent session via `authStateChanges`, and `GoRouter` redirect guard (`AppRouter.create(authCubit)`).
- **Browse & Date Filter:** Browse categories and filter category exams by date (`date >= dayStart && date < dayEnd`) with real-time slot counts (`2 slot(s) available` / `Full (2/2 active)`).
- **Live Exam Entry:** Streams the exam document in real time and computes the action button state:
  - **Start Exam** (admits candidate via atomic Firestore transaction)
  - **Exam Full (Waiting for open slot...)** (flips automatically to **Start Exam** as soon as another candidate finishes, quits, or times out)
  - **Already Taken (1 attempt limit)** (enforced by `{examId}_{uid}` document ID)
- **Timed Exam Session:** Question pager with **Back** / **Next** buttons, horizontal numbered question palette (answer out of order), immediate local state updates + Firestore progress writes (`answers`, `currentIndex`), live countdown derived from `endsAt`, auto-submission on `TimeExpired` (`timeout`), and quit confirmation (`quit`, score `0`). Both finish/quit/timeout free the candidate's slot in `activeSlots`.
- **Direct FCM Push on Completion:** On `finishExam` or `handleTimeExpired`, `ExamSessionCubit` triggers `NotificationsRepository.sendExamCompletedNotification(...)` using `googleapis_auth` and a Firebase service account JSON in `Candidate/assets/firebase/` to push directly to the `examiners` topic.
- **Result Screen:** Displays score (`score / totalQuestions` + percentage), candidate name, duration, and total questions when `showScore == true`, or **"Submitted"** when hidden by the examiner. Uses a cache-safe `getAttempt` stream plus `initialAttempt` fallback so results always appear immediately.

---

## Project Structure & Cubits

### `Candidate/`
```text
Candidate/
├── assets/firebase/
│   └── service-account.json.example   # Template (place your real *.json here; gitignored)
├── lib/
│   ├── main.dart                      # Firebase init, MultiRepositoryProvider, AuthCubit, GoRouter
│   ├── firebase_options.dart.example  # Template for FlutterFire config
│   ├── core/
│   │   ├── router/app_router.dart       # GoRouter + AuthCubit redirect guard
│   │   └── theme/app_theme.dart         # Material 3 theme (Highway Indigo & Daylight Asphalt)
│   ├── data/
│   │   ├── models/
│   │   │   ├── attempt_model.dart
│   │   │   ├── category_model.dart
│   │   │   ├── exam_model.dart
│   │   │   ├── question_model.dart
│   │   │   └── user_model.dart
│   │   └── repositories/
│   │       ├── auth_repository.dart
│   │       ├── categories_repository.dart
│   │       ├── exams_repository.dart
│   │       └── notifications_repository.dart   # googleapis_auth + FCM HTTP v1 sender
│   └── features/
│       ├── auth/          (cubit/auth_cubit.dart, auth_state.dart, view/login_screen.dart, register_screen.dart)
│       ├── browse/        (cubit/browse_cubit.dart, browse_state.dart, view/browse_screen.dart, category_exams_screen.dart)
│       ├── exam_entry/    (cubit/exam_entry_cubit.dart, exam_entry_state.dart, view/exam_detail_screen.dart)
│       ├── exam_session/  (cubit/exam_session_cubit.dart, exam_session_state.dart, view/exam_session_screen.dart)
│       └── result/        (cubit/result_cubit.dart, result_state.dart, view/result_screen.dart)
└── test/                  (36 unit, Cubit, and widget tests)
```

| Candidate Cubit | Responsibility | Key Methods |
|---|---|---|
| `AuthCubit` | Session stream, login, register, logout | `checkAuthStatus()`, `login()`, `register()`, `logout()` |
| `BrowseCubit` | Categories stream, category exams stream, date filter | `loadCategories()`, `loadExamsByCategory()`, `filterByDate()`, `clearDateFilter()` |
| `ExamEntryCubit` | Live slot status, 1-attempt check, admission transaction | `watchExam()`, `startExam()` |
| `ExamSessionCubit` | Timer, answers, navigation, finish/quit/timeout, FCM trigger | `initSession()`, `selectAnswer()`, `goToQuestion()`, `nextQuestion()`, `previousQuestion()`, `finishExam()`, `quitExam()`, `handleTimeExpired()` |
| `ResultCubit` | Load exam, attempt (with `initialAttempt` fallback), question count | `loadResult()` |

### `Examiner/`
```text
Examiner/
├── android/app/src/main/
│   ├── AndroidManifest.xml            # POST_NOTIFICATIONS, CAMERA, READ_MEDIA_IMAGES, exam_completions channel
│   └── kotlin/com/anoz/examiner/MainActivity.kt  # MethodChannel for Android Notification Settings
├── lib/
│   ├── main.dart                      # Firebase init, background FCM handler, lifecycle observer, _NotificationsBridge
│   ├── firebase_options.dart.example  # Template for FlutterFire config
│   ├── core/
│   │   ├── router/app_router.dart       # GoRouter routes incl. /exams/:examId/results/:attemptId
│   │   └── theme/app_theme.dart         # Material 3 theme
│   ├── data/
│   │   ├── models/
│   │   │   ├── attempt_model.dart
│   │   │   ├── attempt_notification.dart       # AttemptNotification & NotificationNavigationTarget
│   │   │   ├── category_model.dart
│   │   │   ├── exam_model.dart
│   │   │   └── question_model.dart
│   │   └── repositories/
│   │       ├── attempts_repository.dart
│   │       ├── auth_repository.dart
│   │       ├── categories_repository.dart
│   │       ├── exams_repository.dart
│   │       └── notifications_repository.dart   # FCM topic, local heads-up notifications, permission & settings
│   └── features/
│       ├── categories/    (cubit/categories_cubit.dart, categories_state.dart, view/categories_screen.dart, widgets/add_category_sheet.dart)
│       ├── exams/         (cubit/exams_cubit.dart, exams_state.dart, view/exams_screen.dart)
│       ├── exam_form/     (cubit/exam_form_cubit.dart, exam_form_state.dart, view/exam_form_screen.dart)
│       ├── live_monitor/  (cubit/live_monitor_cubit.dart, live_monitor_state.dart, view/live_monitor_screen.dart)
│       ├── results/       (cubit/results_cubit.dart, results_state.dart, view/results_screen.dart)
│       └── notifications/ (cubit/notifications_cubit.dart, notifications_state.dart)
└── test/                  (46 unit, Cubit, and widget tests)
```

| Examiner Cubit | Responsibility | Key Methods |
|---|---|---|
| `CategoriesCubit` | Stream categories, create with image, cascade delete | `loadCategories()`, `addCategory()`, `deleteCategory()` |
| `ExamsCubit` | Stream exams in a category, delete exam | `loadExams()`, `deleteExam()` |
| `ExamFormCubit` | Form state, dynamic question list, validation, submit | `updateTitle()`, `updateDate()`, `updateDuration()`, `toggleShowScore()`, `addQuestion()`, `removeQuestion()`, `updateQuestionText()`, `updateQuestionAnswer()`, `submitForm()` |
| `LiveMonitorCubit` | Stream active attempts, load key, switch candidate | `watchActiveAttempts()`, `selectCandidate()` |
| `ResultsCubit` | Stream finished attempts, load questions, expand/select attempt | `loadResults()`, `selectAttempt()` |
| `NotificationsCubit` | Pure-FCM stream, enrichment, deduplication, history, permission & deep-link state | `initialize()`, `refreshPermissionStatus()`, `requestPermission()`, `openNotificationSettings()`, `openNotification()`, `clearPendingNavigation()`, `markAllRead()`, `dismiss()` |

---

## Course Labs → Project Mapping (Sections 1–8)

This table connects every section from the TA's Flutter Course Labs directly to how it is implemented in `Candidate/` and `Examiner/`.

| Lab Section | Lab Topic & TA Example | Where It Lives in This Project | How We Extended It |
|---|---|---|---|
| **Section 1** | **Dart OOP & Environment Setup** (`Dart Example.txt`: constructors, named parameters, classes, JDK/Android paths) | All models under `Candidate/lib/data/models/` and `Examiner/lib/data/models/` | Added `Equatable`, `copyWith`, `fromMap`/`toMap` Firestore serialization, and `NotificationNavigationTarget.fromDataMap` / `toJson`. |
| **Section 2** | **Flutter Basics & Stateful Quiz UI** (`HomeScreen` cycling questions with `ElevatedButton` answers) | `Candidate/lib/features/exam_session/view/exam_session_screen.dart` & `core/theme/app_theme.dart` | Replaced local `setState` quiz list with `ExamSessionCubit`, a horizontal numbered question palette, countdown timer, True/False cards, and Material 3 `AppTheme`. |
| **Section 3** | **Multi-Screen Navigation & Reusable Widgets** (`MaterialApp.routes`, `Navigator.pushNamed`, `product.dart`, `details_screen.dart`) | `Candidate/lib/core/router/app_router.dart` & `Examiner/lib/core/router/app_router.dart` | Upgraded `MaterialApp.routes` to declarative `go_router` with path parameters (`/exams/:examId/results/:attemptId`), typed `extra` objects, and `AuthCubit` redirect guard. |
| **Section 4** | **Forms & Input Validation** (`create_screen.dart` with `GlobalKey<FormState>`, `TextFormField`, `validator`) | `Candidate/lib/features/auth/view/{login,register}_screen.dart`, `Examiner/lib/features/categories/view/widgets/add_category_sheet.dart`, `Examiner/lib/features/exam_form/view/exam_form_screen.dart` | Combined `Form` validators with `ExamFormCubit` validation for dynamic question lists, date/time pickers, and `SegmentedButton<bool>` True/False toggles. |
| **Section 5** | **State Management: Cubit** (`RestaurantCubit` + `RestaurantState` with `flutter_bloc`, `copyWith`, `BlocProvider`, `BlocBuilder`) | All `features/*/cubit/` folders in both apps (11 Cubits total, 2-file pattern) | Used `MultiRepositoryProvider` + `BlocProvider` + `BlocListener` (for navigation/snackbars) + `BlocConsumer` + `bloc_test` unit tests for every Cubit. |
| **Section 6** | **Firebase Cloud Firestore** (`ChatCubit` streaming `.snapshots()` via `StreamSubscription` and canceling in `close()`) | `CategoriesRepository`, `ExamsRepository`, `AttemptsRepository` in both apps + `firestore.rules` | Added atomic `runTransaction` (2-slot concurrency), `WriteBatch` (finish/quit/timeout & cascade delete), stale-cache guard in `getAttempt`, and role-based `firestore.rules`. |
| **Section 7** | **Firebase Auth & Image Picker** (`AuthCubit`, `login_screen.dart`, `register_screen.dart`, `UserImagePicker`) | `Candidate/.../auth/`, `Examiner/.../auth_repository.dart`, `Examiner/.../add_category_sheet.dart` | Candidate uses Email/Password with display name; Examiner uses silent Anonymous auth; `AddCategorySheet` supports both Camera and Gallery and stores Base64 in Firestore. |
| **Section 8** | **FCM, Local Notifications & Service Account HTTP v1** (`NotificationRepository`, `NotificationCubit`, `SendNotificationScreen` with `googleapis_auth` + `assets/firebase/*.json`, `POST_NOTIFICATIONS`, `minSdk >= 23`) | `Candidate/lib/data/repositories/notifications_repository.dart` (sender) & `Examiner/lib/data/repositories/notifications_repository.dart` + `Examiner/lib/features/notifications/` (receiver) | Replaced the hardcoded `deviceToken` in `SendNotificationScreen` with `topic: "examiners"` so any Examiner device receives pushes automatically; added background/terminated tap-to-navigate, permission banner, and Android Settings `MethodChannel`. |

---

### Section-by-Section Lab Study Guide & TA Defense Q&A

Use this guide when presenting to the TA so everyone on the team can point to the exact file, explain how it builds on the lab, and answer the TA's questions cleanly.

#### Section 1 — Dart OOP & Environment Setup
- **What the Lab Covered:** `Dart Example.txt` (`Person`, `Address`, positional vs named constructors `Person.namedParameters({...})`, nullable fields) and setting up Flutter/JDK/Android SDK paths (`All Paths.pdf`, `Required Flutter programs to download.pdf`).
- **Exact Match in Our Code:**
  - Every data model in [`Candidate/lib/data/models/`](Candidate/lib/data/models/) and [`Examiner/lib/data/models/`](Examiner/lib/data/models/) (`AttemptModel`, `ExamModel`, `CategoryModel`, `QuestionModel`, `UserModel`, `AttemptNotification`, `NotificationNavigationTarget`).
  - Named constructors with `required` and default values (`this.showScore = true`, `this.answers = const {}`), `factory *.fromMap(...)` for Firestore deserialization, `toMap()`, and `copyWith(...)`.
- **How We Upgraded It:** Every model extends `Equatable` so Cubits and `bloc_test` compare states by value instead of object reference.
- **TA Questions & Answers:**
  - *Q: Why do your models use `const` constructors, `copyWith`, and `Equatable`?*
    **A:** Cubits emit immutable state objects. `Equatable` ensures `flutter_bloc` only rebuilds the UI when field values actually change, and `copyWith` lets us update one field without mutating the previous state.

#### Section 2 — Flutter Basics & Stateful Quiz UI
- **What the Lab Covered:** Building a quiz `HomeScreen` (`StatefulWidget`) that tracks `questionIndex`, displays a question string, maps a list of answer strings to `ElevatedButton`s, and calls `setState` to advance (`Labs/Section 2/first_app/lib/Screens/home_screen.dart`).
- **Exact Match in Our Code:**
  - [`Candidate/lib/features/exam_session/view/exam_session_screen.dart`](Candidate/lib/features/exam_session/view/exam_session_screen.dart) is the full evolution of the Section 2 quiz screen.
  - Material 3 styling in [`Candidate/lib/core/theme/app_theme.dart`](Candidate/lib/core/theme/app_theme.dart) and [`Examiner/lib/core/theme/app_theme.dart`](Examiner/lib/core/theme/app_theme.dart).
- **How We Upgraded It:** Instead of a hardcoded list + `setState`, questions load from Firestore, candidates can jump to any question via a horizontal numbered palette, answers are saved to Firestore in real time, and a live countdown timer auto-submits on timeout.
- **TA Questions & Answers:**
  - *Q: Why didn't you keep the quiz state inside `setState` like Section 2?*
    **A:** `setState` mixes UI with timers and Firestore writes. Moving that logic into `ExamSessionCubit` keeps the widget purely declarative and makes the scoring/timer logic unit-testable.

#### Section 3 — Multi-Screen Navigation, Models & Reusable Components
- **What the Lab Covered:** `Restaurant` model, `GridView` with `SliverGridDelegateWithFixedCrossAxisCount` + reusable `Product` card, `Navigator.pushNamed` with `arguments`, and reading `ModalRoute.of(context)!.settings.arguments` in `DetailsScreen`.
- **Exact Match in Our Code:**
  - 2-column `GridView.builder` for categories in [`Candidate/lib/features/browse/view/browse_screen.dart`](Candidate/lib/features/browse/view/browse_screen.dart) and [`Examiner/lib/features/categories/view/categories_screen.dart`](Examiner/lib/features/categories/view/categories_screen.dart).
  - Reusable sub-widgets like `_AnswerOptionCard`, `_MetricTile`, `_DetailRow`, and `PositionActionDelete`.
  - Typed route definitions in [`Candidate/lib/core/router/app_router.dart`](Candidate/lib/core/router/app_router.dart) and [`Examiner/lib/core/router/app_router.dart`](Examiner/lib/core/router/app_router.dart).
- **How We Upgraded It:** Replaced `MaterialApp.routes` + `ModalRoute.of(context)` with **`go_router`**, giving us URL path parameters (`/categories/:categoryId/exams`, `/exams/:examId/results/:attemptId`), typed `extra` objects, and an automatic auth `redirect` guard.
- **TA Questions & Answers:**
  - *Q: How do you pass data between screens and protect routes when logged out?*
    **A:** We pass IDs in the URL path (`state.pathParameters['examId']`) and optional cached models in `state.extra`. In `Candidate`, `AppRouter.create(authCubit)` listens to `authCubit.stream` via `GoRouterRefreshStream` and redirects unauthenticated users to `/login`.

#### Section 4 — Flutter Forms & Input Validation
- **What the Lab Covered:** `CreateScreen` using `GlobalKey<FormState>`, `TextEditingController`, `TextFormField` with `validator`, `obscureText` password toggle, `ScaffoldMessenger.showSnackBar` on invalid input, and `dispose()`.
- **Exact Match in Our Code:**
  - [`Candidate/lib/features/auth/view/login_screen.dart`](Candidate/lib/features/auth/view/login_screen.dart) and [`register_screen.dart`](Candidate/lib/features/auth/view/register_screen.dart) (`GlobalKey<FormState>`, `TextEditingController`s, email/password/confirm-password validators, eye-icon visibility toggle, `dispose()`).
  - [`Examiner/lib/features/categories/view/widgets/add_category_sheet.dart`](Examiner/lib/features/categories/view/widgets/add_category_sheet.dart) (form key + image-required snackbar check).
  - [`Examiner/lib/features/exam_form/view/exam_form_screen.dart`](Examiner/lib/features/exam_form/view/exam_form_screen.dart) + [`exam_form_cubit.dart`](Examiner/lib/features/exam_form/cubit/exam_form_cubit.dart) (title, date/time picker, duration > 0, `SegmentedButton<bool>` True/False selector, and dynamic question validation).
- **TA Questions & Answers:**
  - *Q: Where does validation happen when creating an exam?*
    **A:** Simple field rules (like email format/password match) use `TextFormField.validator` in the UI, while cross-field rules in `ExamFormCubit.submitForm()` verify non-empty title, `durationMin > 0`, at least 1 question, and no blank question statements before writing to Firestore.

#### Section 5 — State Management (`Cubit` + `flutter_bloc`)
- **What the Lab Covered:** Comparing `Provider` (`ChangeNotifier` + `notifyListeners`) vs **`Cubit`** (`RestaurantCubit` + `RestaurantState` with `copyWith`, `BlocProvider`, `BlocBuilder`).
- **Exact Match in Our Code:**
  - **Every single feature in both apps** uses the exact 2-file `Cubit` + `State` pattern from Section 5 (`*_cubit.dart` + `*_state.dart` — 5 Cubits in `Candidate/`, 6 Cubits in `Examiner/`).
  - `MultiRepositoryProvider` + `BlocProvider` at app/screen roots, `BlocBuilder` for rendering, and `BlocListener` / `BlocConsumer` for one-time side effects (snackbars and `GoRouter` navigation).
- **How We Upgraded It:** Added `RepositoryProvider` so Cubits depend on Repository classes (not `FirebaseFirestore.instance` directly), and wrote full `bloc_test` + `mocktail` test suites for all 11 Cubits.
- **TA Questions & Answers:**
  - *Q: Why use `BlocListener` instead of navigating inside `BlocBuilder`?*
    **A:** `BlocBuilder` can run multiple times on rebuilds; `BlocListener` (with `listenWhen`) fires once per state transition, which prevents duplicate snackbars or double navigation pushes.

#### Section 6 — Firebase Cloud Firestore (Real-Time Streams & CRUD)
- **What the Lab Covered:** `ChatCubit` subscribing to `.snapshots()` with a `StreamSubscription` and canceling it in `close()`, `Timestamp`, `.add()`, `.update()`, and `.delete()` (`NewMessage`, `EditMessageBottomSheet`).
- **Exact Match in Our Code:**
  - Every streaming Cubit (`AuthCubit`, `BrowseCubit`, `ExamEntryCubit`, `CategoriesCubit`, `ExamsCubit`, `LiveMonitorCubit`, `ResultsCubit`) stores a `StreamSubscription?`, cancels any previous subscription before re-subscribing, checks `if (isClosed) return;`, and cancels in `@override Future<void> close()`.
  - All Firestore queries and writes live in `CategoriesRepository`, `ExamsRepository`, and `AttemptsRepository`.
- **How We Upgraded It:**
  - **Atomic Slot Transaction (`startAttempt`):** Uses `FirebaseFirestore.instance.runTransaction` to expire old slots, enforce max 2 concurrent candidates, and create `attempts/{examId}_{uid}` atomically.
  - **Atomic WriteBatch:** `finishAttempt`, `timeoutAttempt`, `quitAttempt`, and `deleteCategory` / `deleteExam` use `WriteBatch` so attempt status and `activeSlots` (or exam + questions) update together.
  - **Stale-Cache Guard (`getAttempt`):** Filters `.where((doc) => doc.exists || !doc.metadata.isFromCache)` so `ResultScreen` never reads a stale cached `null` right after finishing an exam.
  - **Security Rules ([`firestore.rules`](firestore.rules)):** Enforces Examiner (`anonymous`) vs Candidate (`password`) permissions.
- **TA Questions & Answers:**
  - *Q: How do you prevent two candidates from taking the 2nd slot at the exact same time, or a crashed app from locking a slot forever?*
    **A:** `startAttempt` runs inside a Firestore `runTransaction` (which retries automatically if `exams/{examId}` changes mid-read) and drops any `activeSlots` entry whose `endsAt` timestamp is already in the past before checking `validSlots.length >= 2`.
  - *Q: Why did `firestore.rules` need `resource == null` on `attempts`?*
    **A:** Before a candidate starts an exam, `attempts/{examId}_{uid}` doesn't exist yet. Splitting `allow read` into `allow get` (allowing `resource == null` for single-doc existence checks) and `allow list` (strictly `resource.data.candidateId == request.auth.uid`) lets `startAttempt` check for prior attempts securely.

#### Section 7 — Firebase Authentication & Image Picker
- **What the Lab Covered:** `AuthCubit` listening to `authStateChanges()`, `signInWithEmailAndPassword`, `createUserWithEmailAndPassword`, `signOut`, `UserImagePicker` (`ImagePicker().pickImage` with `ImageSource.camera` / `gallery`), and storing Base64 images in Firestore.
- **Exact Match in Our Code:**
  - **Candidate Auth:** [`Candidate/lib/data/repositories/auth_repository.dart`](Candidate/lib/data/repositories/auth_repository.dart) + [`AuthCubit`](Candidate/lib/features/auth/cubit/auth_cubit.dart) + [`LoginScreen`](Candidate/lib/features/auth/view/login_screen.dart) + [`RegisterScreen`](Candidate/lib/features/auth/view/register_screen.dart).
  - **Examiner Auth:** Silent anonymous sign-in in [`Examiner/lib/data/repositories/auth_repository.dart`](Examiner/lib/data/repositories/auth_repository.dart) so examiners don't need an account while still having a verified `anonymous` auth token for `firestore.rules`.
  - **Image Picker + Base64:** [`Examiner/lib/features/categories/view/widgets/add_category_sheet.dart`](Examiner/lib/features/categories/view/widgets/add_category_sheet.dart) lets the examiner pick from **Camera** or **Gallery**, and [`CategoriesRepository.createCategory`](Examiner/lib/data/repositories/categories_repository.dart) encodes the file to `imageBase64` in Firestore (which `BrowseScreen` and `CategoriesScreen` decode with `Image.memory(base64Decode(...))`).
- **TA Questions & Answers:**
  - *Q: Why store category images as Base64 in Firestore?*
    **A:** Just like Section 7 (`image_base64`), storing compressed Base64 strings directly in Firestore works on the free Firebase Spark plan without needing Firebase Storage billing setup.

#### Section 8 — FCM, Local Notifications & Service Account HTTP v1
- **What the Lab Covered:**
  - `POST_NOTIFICATIONS` + `default_notification_channel_id` in `AndroidManifest.xml`, `minSdk >= 23`.
  - `NotificationRepository` requesting permission, printing `FCM Token: $token`, and initializing `flutter_local_notifications` to display foreground `RemoteMessage`s (`NotificationCubit`).
  - Top-level `firebaseMessagingBackgroundHandler` registered with `FirebaseMessaging.onBackgroundMessage(...)`.
  - `SendNotificationScreen` loading a Service Account JSON from `assets/firebase/`, extracting `project_id`, authenticating with `googleapis_auth` (`clientViaServiceAccount`), and `POST`ing to `https://fcm.googleapis.com/v1/projects/$projectId/messages:send`.
- **Exact Match in Our Code:**
  - **Sender (`Candidate/`):** [`Candidate/lib/data/repositories/notifications_repository.dart`](Candidate/lib/data/repositories/notifications_repository.dart) loads the service account JSON from `Candidate/assets/firebase/`, obtains an OAuth2 token via `googleapis_auth`, and calls the exact FCM HTTP v1 endpoint whenever `ExamSessionCubit.finishExam()` or `handleTimeExpired()` succeeds.
  - **Receiver (`Examiner/`):** [`Examiner/lib/data/repositories/notifications_repository.dart`](Examiner/lib/data/repositories/notifications_repository.dart) + [`NotificationsCubit`](Examiner/lib/features/notifications/cubit/notifications_cubit.dart) + [`Examiner/lib/main.dart`](Examiner/lib/main.dart) handle permissions, `FCM Token: $token` logging, top-level `@pragma('vm:entry-point')` `firebaseMessagingBackgroundHandler`, `exam_completions` Android channel, and foreground heads-up notifications.
- **How We Upgraded It:**
  - **Topic Messaging (`topic: "examiners"`) instead of hardcoded `deviceToken`:** Avoids pasting a new device token every time an emulator restarts and notifies all open/backgrounded Examiner devices simultaneously.
  - **Tap-to-Navigate Deep Linking:** Clicking a notification in **foreground** (`onDidReceiveNotificationResponse` / `SnackBar` / bell sheet), **background** (`onMessageOpenedApp`), or **terminated** (`getInitialMessage` / `getNotificationAppLaunchDetails`) parses `examId` and `attemptId` into `NotificationNavigationTarget` and navigates via `GoRouter` to `/exams/:examId/results/:attemptId`.
  - **Permission Status UX:** Shows a live **"Notifications are off"** banner with **Enable** and **Settings** (via native Kotlin `MethodChannel` in [`MainActivity.kt`](Examiner/android/app/src/main/kotlin/com/anoz/examiner/MainActivity.kt)) and refreshes automatically on app resume.
- **TA Questions & Answers:**
  - *Q: Why do you have a Service Account JSON inside `Candidate/assets/firebase/`?*
    **A:** FCM HTTP v1 requires an OAuth2 access token (`https://www.googleapis.com/auth/firebase.messaging`). Following Section 8, `Candidate` uses `googleapis_auth` (`clientViaServiceAccount`) to generate that token and send the push directly without needing a paid Blaze-plan Cloud Function. (It is excluded from Git in `.gitignore`.)
  - *Q: Why does `firebaseMessagingBackgroundHandler` have `@pragma('vm:entry-point')` and sit at the top level of the file?*
    **A:** When the app is in the background or terminated, Android spawns a separate background Dart isolate; `@pragma('vm:entry-point')` prevents Flutter's release-mode tree-shaker from stripping the handler.
  - *Q: How does tapping the notification open the exact candidate's result?*
    **A:** The FCM `data` map carries `examId` and `attemptId`. All three tap hooks (`onDidReceiveNotificationResponse`, `onMessageOpenedApp`, and `getInitialMessage`) emit a `NotificationNavigationTarget` into `NotificationsCubit.pendingNavigation`, and `_NotificationsBridge` in `main.dart` pushes `/exams/$examId/results/$attemptId` on `GoRouter`, which tells `ResultsScreen` to highlight, auto-expand, and scroll to that candidate's card.

---

## Firebase Data Model, Concurrency & Security Rules

### Firestore Collections
```text
categories/{categoryId}
  name: string
  imageUrl: string
  imageBase64: string

exams/{examId}
  categoryId: string
  title: string
  date: timestamp
  durationMin: number
  showScore: bool
  activeSlots: map<uid, timestamp endsAt>   // max 2 live entries

exams/{examId}/questions/{questionId}
  text: string
  correctAnswer: bool
  order: number

attempts/{examId}_{uid}                      // doc id enforces 1 attempt per candidate
  examId, candidateId, candidateName: string
  status: "active" | "finished" | "quit" | "timeout"
  startedAt, endsAt: timestamp
  currentIndex: number
  answers: map<questionId, bool>
  score: number
  durationSec: number
```

### Key Backend Rules
- **One Attempt Per Candidate:** Attempt document IDs are strictly `{examId}_{uid}`. Both `hasCandidateAttempted` and `startAttempt` refuse entry with `AlreadyTaken` if the document exists in any status.
- **Max 2 Concurrent Candidates (`startAttempt` transaction in [`Candidate/lib/data/repositories/exams_repository.dart`](Candidate/lib/data/repositories/exams_repository.dart)):**
  1. If `attempts/{examId}_{uid}` exists → return `AlreadyTaken`.
  2. Read `exams/{examId}` and drop any `activeSlots` entries whose `endsAt` is already in the past (prevents crashed sessions from blocking slots forever).
  3. If `validSlots.length >= 2` → return `Full`.
  4. Otherwise write `activeSlots[uid] = endsAt` and create `attempts/{examId}_{uid}` with `status: "active"` in the same transaction → return `Admitted`.
- **Slot Release & Scoring (`finishAttempt` / `timeoutAttempt` / `quitAttempt`):** Updates the attempt document and deletes `activeSlots.<uid>` in one atomic `WriteBatch`.
  - `finished`: +1 per answer matching `correctAnswer`.
  - `timeout`: +1 per answered question matching `correctAnswer`.
  - `quit`: score `0`.
- **Security Rules ([`firestore.rules`](firestore.rules)):**
  - **Examiner** (`sign_in_provider == 'anonymous'`): read/write categories, exams, questions; read/delete attempts.
  - **Candidate** (`sign_in_provider == 'password'`): read categories, exams, questions; update only `activeSlots` on `exams/{examId}`; `get` own attempt (including `resource == null` before creation), `list`/`update` own attempt (`candidateId == request.auth.uid`), and `create` only `{examId}_{uid}`.

---

## End-to-End FCM Notification Flow

```mermaid
sequenceDiagram
  autonumber
  participant C as Candidate App
  participant FS as Cloud Firestore
  participant FCM as FCM HTTP v1 API
  participant E as Examiner App

  C->>FS: Batch update attempt (status: finished/timeout, score, durationSec) & free activeSlots[uid]
  C->>C: Load assets/firebase/*.json & obtain OAuth2 token (googleapis_auth)
  C->>FCM: POST /v1/projects/{project_id}/messages:send (topic: "examiners")
  FCM-->>E: Push notification + data payload
  alt App in Foreground
    E->>E: FirebaseMessaging.onMessage -> NotificationsCubit -> Heads-up local notification + SnackBar
  else App in Background or Terminated
    E->>E: System tray notification -> tap triggers onMessageOpenedApp / getInitialMessage
  end
  E->>E: GoRouter.push('/exams/{examId}/results/{attemptId}') -> Highlights & expands candidate breakdown
```

### FCM Message Payload
```json
{
  "message": {
    "topic": "examiners",
    "notification": {
      "title": "{candidateName} finished {examTitle}",
      "body": "Score: {score}/{totalQuestions} • Time taken: {Xm Ys}"
    },
    "data": {
      "type": "exam_finished",
      "attemptId": "{examId}_{uid}",
      "examId": "{examId}",
      "candidateId": "{uid}",
      "candidateName": "{candidateName}",
      "examTitle": "{examTitle}",
      "score": "{score}",
      "totalQuestions": "{totalQuestions}",
      "durationSec": "{durationSec}",
      "status": "finished | timeout"
    }
  }
}
```

---

## Setup & Run Guide (Step-by-Step)

### Prerequisites
- **Flutter SDK** (`^3.13.0` Dart SDK; tested on Flutter `3.50.0` / Dart `3.14.0`)
- **Android Studio / Android SDK** (Emulator or physical Android device with Google Play Services for FCM; `minSdk` >= 23, Gradle `9.5.0`, AGP `9.3.1`, Kotlin `2.4.20`, Java JDK 17)
- A **Firebase project** (Spark free tier works — no Cloud Functions or Blaze plan required)

### 1. Firebase Console Setup
1. Create (or open) your Firebase project in the [Firebase Console](https://console.firebase.google.com/).
2. **Authentication → Sign-in method:** Enable both:
   - **Email/Password** (used by `Candidate/`)
   - **Anonymous** (used by `Examiner/`)
3. **Firestore Database:** Create a Firestore database, open the **Rules** tab, paste the contents of [`firestore.rules`](firestore.rules), and click **Publish**.
4. **Cloud Messaging:** Ensure Firebase Cloud Messaging API (V1) is enabled (enabled by default on new Firebase projects).

### 2. Add Firebase App Config Files (Gitignored)
Secrets and project-specific config files are excluded from Git in [`.gitignore`](.gitignore). Copy or generate them locally for both apps:
- **Candidate:**
  - `Candidate/lib/firebase_options.dart` (see [`Candidate/lib/firebase_options.dart.example`](Candidate/lib/firebase_options.dart.example) or run `flutterfire configure`)
  - `Candidate/android/app/google-services.json` (see [`Candidate/android/app/google-services.json.example`](Candidate/android/app/google-services.json.example), package `com.anoz.candidate`)
- **Examiner:**
  - `Examiner/lib/firebase_options.dart` (see [`Examiner/lib/firebase_options.dart.example`](Examiner/lib/firebase_options.dart.example) or run `flutterfire configure`)
  - `Examiner/android/app/google-services.json` (see [`Examiner/android/app/google-services.json.example`](Examiner/android/app/google-services.json.example), package `com.anoz.examiner`)

### 3. Add the Firebase Service Account JSON (for Direct FCM Push)
1. In Firebase Console → **Project Settings (gear icon) → Service accounts** → click **Generate new private key**.
2. Drop the downloaded `.json` file into **`Candidate/assets/firebase/`** (any `*.json` filename works automatically — e.g. `service-account.json` or `*-firebase-adminsdk-*.json`; see [`Candidate/assets/firebase/service-account.json.example`](Candidate/assets/firebase/service-account.json.example)).
3. This file is automatically ignored by `.gitignore` (`**/assets/firebase/*.json`).

### 4. Install Dependencies & Run Both Apps
```bash
# Terminal 1 — Examiner App
cd Examiner
flutter pub get
flutter run

# Terminal 2 — Candidate App
cd Candidate
flutter pub get
flutter run
```

> **Note:** If you add `service-account.json` or modify `AndroidManifest.xml`, always do a **full rebuild** (`flutter run`), not just hot reload.

### Troubleshooting
- **`[cloud_firestore/permission-denied]` in Examiner:** Make sure **Anonymous** sign-in is enabled in Firebase Authentication and [`firestore.rules`](firestore.rules) is published in Firebase Console, then restart the app.
- **No notification popup on Android:** If the app was installed before `POST_NOTIFICATIONS` was granted, tap **Enable** or **Settings** on the in-app permission banner (or inside the top-right bell sheet) to enable notifications in Android Settings.
- **Emulator notifications:** Make sure your Android Emulator image includes **Google Play / Google APIs** so FCM registration succeeds and prints `FCM Token: ...` in the Examiner debug console.

---

## Testing, Analysis & TA Demo Checklist

### Automated Checks
```bash
# Candidate (36 tests)
cd Candidate
flutter analyze
flutter test

# Examiner (46 tests)
cd Examiner
flutter analyze
flutter test
```

### Live Demo Flow (for TA Presentation)
1. **Examiner:** Launch app → verify `FCM Token: ...` in console & notifications enabled (bell icon) → create a category with camera/gallery image → create an exam with 2+ True/False questions (`Show Final Score` ON).
2. **Candidate 1 & Candidate 2:** Register/login on two devices/emulators → start the same exam → see **Examiner Live Monitor** update in real time as each candidate answers and switches questions.
3. **Candidate 3 (Concurrency Check):** Open the same exam while 2 candidates are active → button shows **Exam Full (Waiting for open slot...)**.
4. **Completion & Deep-Link Notification:** Candidate 1 submits the exam → sees their Result screen → **Examiner** receives an FCM push notification (`{candidateName} finished {examTitle}`, `Score: X/Y • Time taken: Xm Ys`) → tap the notification (foreground, background, or closed) to jump directly to Candidate 1's expanded Results card.
5. **One-Attempt & Slot Release:** Candidate 3's button flips to **Start Exam**; Candidate 1's button shows **Already Taken (1 attempt limit)**.

---

## Known Limitations
- **Answer key visibility:** Questions and `correctAnswer` live in `exams/{examId}/questions`, which candidates read during the session (acceptable for a mock-exam scope; server-side grading would move `correctAnswer` to a private subcollection).
- **Client-side Service Account JSON:** Bundling the service account JSON in `Candidate/assets/firebase/` follows the course lab architecture so FCM HTTP v1 works without a Blaze-plan Cloud Function backend; for a public production app, FCM sending should be moved to a backend server.
- **Timer accuracy:** Countdown relies on `attempt.endsAt` compared with the device clock at session start.
