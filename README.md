<div align="center">

# Klean Cors

**Capture anything. Understand everything. Organize intelligently. Execute confidently.**

*An offline-first, AI-powered productivity workspace built with Flutter & Dart — turning raw notes, OCR snapshots, voice dictation, and Android share intents into prioritized, conflict-free daily execution plans.*

<p>
  <img src="https://img.shields.io/badge/Flutter-3.44+-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter 3.44+" />
  <img src="https://img.shields.io/badge/Dart-^3.12.0-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart ^3.12.0" />
  <img src="https://img.shields.io/badge/State-Riverpod_3-2D7A6E?style=for-the-badge" alt="Riverpod 3" />
  <img src="https://img.shields.io/badge/AI-Gemini_2.5_Flash-B4533C?style=for-the-badge&logo=googlegemini&logoColor=white" alt="Gemini 2.5 Flash" />
</p>

<p>
  <a href="https://github.com/abidshareef/KleanCors/commits">
    <img src="https://img.shields.io/github/last-commit/abidshareef/KleanCors?style=flat-square&color=2F6F5E" alt="Last Commit" />
  </a>
  <a href="https://github.com/abidshareef/KleanCors">
    <img src="https://img.shields.io/github/repo-size/abidshareef/KleanCors?style=flat-square&color=A66A17" alt="Repo Size" />
  </a>
  <img src="https://img.shields.io/badge/Tests-36_Passing-2F6F5E?style=flat-square" alt="36 Tests Passing" />
  <img src="https://img.shields.io/badge/Analyzer-0_Issues-2F6F5E?style=flat-square" alt="0 Analyzer Issues" />
  <img src="https://img.shields.io/badge/Platforms-Android_%7C_Web-52525B?style=flat-square" alt="Android and Web" />
</p>

[Overview](#overview) •
[System Flow](#system-flow) •
[Core Capabilities](#core-capabilities) •
[Smart Planner Engine](#smart-planner-engine) •
[Architecture](#architecture) •
[Quick Start](#quick-start) •
[Verification](#verification--test-suite)

</div>

---

## Overview

Most productivity tools force you to structure tasks manually before you can even capture them—or rely blindly on cloud LLMs that invent deadlines, leak credentials, and break offline.

**Klean Cors** bridges unstructured daily intake and deterministic execution:

- **Zero-Friction Intake** — Capture raw text, pasted notices, camera/gallery images (on-device ML Kit OCR), voice dictation, or native Android share intents (`ACTION_SEND`, `ACTION_PROCESS_TEXT`).
- **Dual-Mode Intelligence** — Uses **Google Gemini** (`gemini-2.5-flash` by default) when configured, and falls back seamlessly to a **deterministic offline parser, planner, and grounded assistant** whenever offline or unconfigured.
- **Human-in-the-Loop Disambiguation** — Never silently guesses vague deadlines like *"sometime next week"*; extracted tasks open in an editable review sheet first.
- **Zero Hallucinations** — Both the cloud and offline assistant validate every citation against real persisted task IDs.
- **Editorial Craft** — Warm parchment light mode and deep obsidian charcoal dark mode with adaptive `NavigationBar` (`< 720dp`) and `NavigationRail` (`>= 720dp`) layouts.

---

## System Flow

```mermaid
flowchart LR
    subgraph Intake["1. Multi-Modal Capture"]
        T["Text & Clipboard"]
        I["Image + ML Kit OCR"]
        V["Voice Dictation"]
        S["Android Share Intent"]
    end

    subgraph Extract["2. Understanding Layer"]
        G["GeminiClient\n(Structured JSON + Vision)"]
        O["OfflineTaskParser\n(Deterministic Local NLP)"]
    end

    subgraph Review["3. Review & Persist"]
        R["ExtractionReviewSheet\n(Edit & Disambiguate)"]
        DB["LocalStore\n(SQLite / Web Fallback)"]
    end

    subgraph Execute["4. Plan & Execute"]
        P["SmartPlannerEngine\n0.5U + 0.3I + 0.2E"]
        F["Focus Session Timer"]
        A["Grounded Assistant"]
        N["Local Notifications"]
    end

    T & I & V & S --> G
    G -- "Offline / No Key / Error" --> O
    G --> R
    O --> R
    R --> DB
    DB --> P & A & N
    P --> F
```

---

## Core Capabilities

| Module | What It Does | Implementation Highlights |
| :--- | :--- | :--- |
| **Intelligent Capture** | Converts raw text, OCR scans, voice transcripts, and Android shares into structured task drafts | `CaptureScreen`, `ExtractionReviewSheet`, `OcrService`, `VoiceCaptureService`, `ShareIntentService` |
| **Task Extraction** | Parses multi-clause input, relative dates (`today`, `tomorrow`, `by Friday`, `next Monday`), priority, category, and duration | `TaskExtractionService`, `GeminiClient`, `OfflineTaskParser` |
| **Smart Task Manager** | Live search, category chips, next-step checklists, completion sync, and views for **Today**, **Upcoming**, **Overdue**, **Completed**, and **All** | `TasksScreen`, `TaskEditorSheet`, `SqlTaskRepository` |
| **Daily Planner & Focus** | Generates conflict-free time blocks within working hours around locked blocks, with explicit overflow tracking and a focus timer | `PlannerScreen`, `SmartPlannerEngine`, `SqlScheduleRepository` |
| **Grounded Assistant** | Answers schedule and workload questions strictly from saved tasks, today's blocks, and preferences with clickable task chips | `AssistantScreen`, `AssistantService`, `SqlAssistantRepository` |
| **Smart Reminders** | Schedules local deadline notifications with runtime permission checks and configurable lead times | `NotificationService` (`flutter_local_notifications` + `timezone`) |
| **Settings & Config** | Theme mode, working hours, break intervals, focus session length, runtime Gemini API configuration, and workspace reset | `SettingsScreen`, `ApiConfigStore`, `PrefsPreferencesRepository` |

---

## Smart Planner Engine

`SmartPlannerEngine` ranks every pending task on a normalized `0..100` scale using deterministic weighted scoring:

$$\text{Score} = 0.5 \cdot \text{Urgency} + 0.3 \cdot \text{Importance} + 0.2 \cdot \text{Effort}$$

- **Urgency ($0.5$):** Boosts overdue tasks (`100`) and scales approaching deadlines smoothly down toward distant tasks.
- **Importance ($0.3$):** Combines task priority (`high` / `medium` / `low`) with user `preferredCategories`.
- **Effort ($0.2$):** Favors tasks aligned with the user's configured `focusSessionMinutes`.
- **Conflict-Free Guarantees:**
  - Respects `workingStartMinutes`..`workingEndMinutes` and `breakMinutes` gaps between blocks.
  - Preserves existing `isLocked` schedule blocks without duplicating their underlying tasks.
  - Never schedules blocks in the past (rounds `today` start times forward safely from `now`).
  - Moves excess items into `unscheduledTasks` (**Unscheduled Overflow**) instead of overbooking capacity.

---

## Editorial Design System

Klean Cors uses semantic `ThemeExtension<KleanColors>` tokens tuned for readability and calm visual hierarchy:

| Token | Light Mode (*Warm Parchment*) | Dark Mode (*Obsidian Charcoal*) | Role |
| :--- | :---: | :---: | :--- |
| `background` | `#F7F5F0` | `#111214` | Primary canvas |
| `surface` | `#FFFFFF` | `#191B1F` | Cards & sheets |
| `inkPrimary` | `#18181B` | `#F3F1EC` | High-contrast copy |
| `accent` | `#B4533C` | `#D9775F` | Primary editorial terracotta |
| `sage` | `#2F6F5E` | `#52A38C` | Completion & healthy states |
| `amber` | `#A66A17` | `#D49A45` | Warnings & upcoming cues |
| `danger` | `#B42318` | `#E56B63` | Overdue & destructive actions |

---

## Architecture

The codebase follows a clean layered separation across UI features, domain contracts, local persistence, and AI/device services:

```text
lib/
├── main.dart                         # App entrypoint, SharedPreferences & device bridge init
├── app/
│   ├── app_shell.dart                # Responsive NavigationBar (<720dp) / NavigationRail (>=720dp)
│   ├── klean_formatters.dart         # Shared date, duration, and label formatters
│   ├── providers.dart                # Riverpod dependency graph & reactive state notifiers
│   └── router.dart                   # StatefulShellRoute GoRouter navigation (5 tabs + /settings)
├── core/
│   ├── config/app_config.dart        # --dart-define defaults & runtime ApiConfigStore
│   ├── theme/                        # KleanColors, AppTypography, Light & Dark ThemeData
│   └── widgets/                      # KleanCard, KleanButton, KleanBadge, KleanStatusBanner, etc.
├── domain/
│   ├── models/                       # TaskItem, CaptureRecord, ScheduleBlock, UserPreferences, AssistantMessage
│   └── repositories/                 # Abstract repository interfaces
├── data/
│   ├── local/
│   │   ├── app_database.dart         # SQLite schema v1 (4 tables + indexes)
│   │   └── local_store.dart          # SqliteLocalStore (native/test) & Web SharedPreferences fallback
│   └── repositories/                 # Concrete SQLite / LocalStore / SharedPreferences repositories
├── services/
│   ├── ai/
│   │   ├── gemini_client.dart        # Gemini REST client (header auth, retries, key redaction)
│   │   ├── offline_task_parser.dart  # Deterministic multi-clause & relative-date parser
│   │   ├── task_extraction_service.dart
│   │   ├── smart_planner_engine.dart # Weighted priority scoring & conflict-free scheduler
│   │   └── assistant_service.dart    # Grounded cloud + offline productivity assistant
│   └── device/
│       ├── image_capture_service.dart
│       ├── ocr_service.dart          # On-device Google ML Kit OCR (Android)
│       ├── voice_capture_service.dart
│       ├── notification_service.dart # Scheduled local reminders
│       └── share_intent_service.dart # Native Android share bridge (MainActivity.kt)
└── features/
    ├── dashboard/                    # Daily overview, progress ring, suggested next action
    ├── capture/                      # Multi-modal capture + ExtractionReviewSheet
    ├── tasks/                        # Filtered task lists, search, TaskEditorSheet
    ├── planner/                      # Daily schedule timeline + Focus Session Timer
    ├── assistant/                    # Grounded AI chat with cited task chips
    └── settings/                     # Preferences, theme, notifications, Gemini API config, reset
```

---

## Quick Start

### Prerequisites

- **Flutter SDK** `3.44+` (Dart `^3.12.0`)
- **Chrome** (for Web run) and/or **Android Studio / Android SDK** (`minSdk 24`, Java 17)

### 1. Clone & Install Dependencies

```bash
git clone https://github.com/abidshareef/KleanCors.git
cd KleanCors
flutter pub get
```

### 2. Configure Environment (Optional)

Klean Cors works **100% offline out of the box**. To enable Google Gemini cloud extraction and conversational answers, either configure your key inside **Settings** at runtime or create a local `.env` file (gitignored):

```bash
cp .env.example .env
```

```env
# Optional — omit to use deterministic offline engines
GEMINI_API_KEY=
GEMINI_MODEL=gemini-2.5-flash
```

> **Security Note:** `.env` and `.env.*` (except `.env.example`) are excluded in `.gitignore`. `GeminiClient` sends keys strictly via the `x-goog-api-key` HTTP header (never in URLs), validates model names against `^[a-zA-Z0-9._-]+$`, and redacts keys from all error messages.

### 3. Run & Build

```bash
# Run on Chrome (Web)
flutter run -d chrome

# Run with .env defines (Android / Web)
flutter run --dart-define-from-file=.env

# Build production Web bundle
flutter build web --release

# Build Android release APK (requires local Android SDK)
flutter build apk --release --dart-define-from-file=.env
```

---

## Verification & Test Suite

Verified cleanly against the current codebase:

- `flutter analyze` → **No issues found**
- `flutter test` → **36 / 36 tests passing**

<details>
<summary><strong>Inspect Full Test Coverage & Storage Details</strong></summary>

### Test Files (`36` automated tests)

| Suite | Focus |
| :--- | :--- |
| `test/data/database_persistence_test.dart` | SQLite schema & indexes, `copyWith` null-clearing, CRUD & restart persistence across repositories, SQL identifier allowlisting, `PrefsPreferencesRepository` |
| `test/services/ai/offline_task_parser_test.dart` | Multi-clause splitting, paired-verb preservation, late-evening `"today"` deadline handling, ambiguous cue flagging |
| `test/services/ai/task_extraction_service_test.dart` | Gemini JSON extraction, header-only API key transmission, calendar-invalid date rejection, HTTP 429/503 retries, graceful offline fallback, key redaction |
| `test/services/ai/smart_planner_engine_test.dart` | Weighted `0.5*U + 0.3*I + 0.2*E` scoring, overdue boost, working hours/break/locked-block constraints, past-time protection, overflow handling |
| `test/services/ai/assistant_service_test.dart` | Grounded prompt context, stripping hallucinated `citedTaskIds`, deterministic offline queries |
| `test/widgets/klean_cors_app_test.dart` | Empty state verification, full end-to-end user journey (`capture -> review -> save -> complete -> planner -> assistant -> settings`), dark-mode `NavigationRail` layout |
| `test/widget_test.dart` | Clean root app boot smoke test |

### Local Persistence (`AppDatabase` v1)

- **Native / Desktop / Tests:** `sqflite` (`klean_cors.db`) with tables `tasks`, `captures`, `schedule_blocks`, and `assistant_messages`, indexed on `tasks(deadline)`, `tasks(status)`, and `tasks(source_capture_id)`.
- **Flutter Web (`kIsWeb`):** `LocalStore` routes persistence cleanly to `SharedPreferences` without requiring native SQLite binaries.

</details>

<details>
<summary><strong>Platform Capability Matrix</strong></summary>

| Capability | Android (`minSdk 24`) | Flutter Web | Notes |
| :--- | :---: | :---: | :--- |
| Task Capture, Planner & Focus Timer | Full | Full | Identical deterministic engine |
| Local Persistence | SQLite (`sqflite`) | `SharedPreferences` | Transparently routed via `LocalStore` |
| Gemini Cloud AI & Offline Fallbacks | Full | Full | Configurable at build or runtime |
| On-Device ML Kit OCR | Full | Graceful notice | Cloud Vision / manual text still available |
| Native Share Intent Intake | Full | N/A | Handled in `MainActivity.kt` |
| Local Scheduled Notifications | Full | Graceful fallback | Uses `flutter_local_notifications` + `timezone` |

</details>

---

<div align="center">

Built by **[Abid Shareef](https://github.com/abidshareef)** • Powered by Flutter, Riverpod, SQLite & Gemini

</div>
