# Contacts Manager

Offline-first Flutter contacts application for the take-home assignment.

## Environment

- Flutter: **3.47.4 stable**
- Dart: **3.13.3**
- Android SDK/Android Studio for Android builds

## Setup

```bash
flutter pub get
flutter run
```

Build the APK:

```bash
flutter build apk --debug
```

Analyze and test:

```bash
flutter analyze
flutter test
```

## Architecture

```text
presentation (BLoC + widgets)
  -> domain (entities + repository interface)
  -> data (repository implementation + Dio + SQLite)
```

- `lib/domain` contains entities and repository contracts.
- `lib/data/remote` contains Dio networking.
- `lib/data/local` contains SQLite and sync queue persistence.
- `lib/data/repositories` coordinates remote, local, connectivity, and sync.
- `lib/presentation` contains BLoC state and screens.
- `get_it` is the composition root/DI container.
- `go_router` owns app routes.

## State and storage choices

BLoC was chosen because events and immutable states make pagination, search, refresh, loading, error, and optimistic mutations explicit and testable. SQLite through `sqflite` is the persistent source of truth. Dio provides timeout-aware typed networking and `connectivity_plus` observes availability.

## Sync and conflict behavior

SQLite is the first source for reads. The UI never performs an API call directly. Search runs against SQLite while offline.

Mutations update SQLite immediately and enqueue `create`, `update`, or `delete`. Reconnecting triggers queue flushing. Failed operations use exponential backoff and mark the affected contact as `failed`.

Conflict/ordering case: if an unsynced contact is created then edited, the existing create queue item is replaced with the latest payload. Deleting that unsynced contact removes the create queue item and local row. For a synced contact edited then deleted offline, stale update work is removed and replaced by one delete operation.

## Testing

The test command is:

```bash
flutter test
```

Approximate coverage: data/domain core paths roughly 45-55%. The suite covers offline creation and sync failure, plus form validation.

## Completion and assumptions

Completed: pagination, refresh, search, detail, create/edit/delete, SQLite cache, sync queue, optimistic UI, validation, and distinct loading/empty/error states.

DummyJSON create/update/delete endpoints are simulated and do not persist server-side. App-created records therefore remain authoritative in the local SQLite database, and remote IDs for newly created records are acknowledged only as a simulated sync result.
