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

SQLite is the source of truth for reads. Network pages are written to SQLite first, and the repository returns the corresponding stored records to the UI. Detail reads are served from SQLite when cached; a cache miss is fetched, stored, and then read back from SQLite. Search always queries SQLite, including when online.

Mutations update SQLite and enqueue `create`, `update`, or `delete` before attempting network synchronization. Contacts show `pending`, `synced`, or `failed`; failed operations are also reported in a persistent list banner. The queue flushes at startup, after connectivity returns, and after online mutations. Failures are retried automatically with exponential delays (2, 4, 8... up to 64 seconds); a failed contact retains its queue entry and can be retried later.

Conflict/ordering cases: if an unsynced contact is created then edited, the pending create payload is replaced with the latest values, even if its retry is waiting for backoff. Deleting that unsynced contact removes the create queue item and local row, so no unnecessary server delete is sent. For an existing contact edited then deleted offline, the pending update is removed and replaced by one delete operation; deletion wins and the row disappears locally immediately.

## Testing

The test command is:

```bash
flutter test
```

Approximate coverage: data/domain core paths roughly 45-55%. The suite covers offline creation and sync failure, plus form validation.

## Completion and assumptions

Completed: pagination, refresh, search, detail, create/edit/delete, SQLite cache, sync queue, optimistic UI, validation, and distinct loading/empty/error states.

DummyJSON create/update/delete endpoints are simulated and do not persist server-side. App-created records therefore remain authoritative in the local SQLite database, and remote IDs for newly created records are acknowledged only as a simulated sync result.
