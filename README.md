# Contacts Manager

A Flutter contacts app with paginated browsing, search, contact editing, and offline changes that sync when a connection is available.

## Requirements

- Flutter **3.47.4 stable**
- Dart **3.13.3**
- Android Studio and an Android SDK for Android builds

## Run it

From the project directory:

```bash
flutter pub get
flutter run
```

To build a debug APK:

```bash
flutter build apk --debug
```

## How it is put together

```text
Screens and BLoC
      |
Domain entities and repository contract
      |
Repository implementation
   /             \
SQLite          Dio API
```

The UI talks to the domain repository rather than making HTTP calls itself. The repository coordinates the local database, remote API, connectivity checks, and sync queue. The main folders are:

- `lib/presentation`: screens and BLoC events/state
- `lib/domain`: contact entity and repository contract
- `lib/data/local`: SQLite database and pending-sync queue
- `lib/data/remote`: API requests
- `lib/data/repositories`: local/remote coordination

`get_it` wires up dependencies, and `go_router` handles navigation.

## State and storage

The contacts screens use BLoC. Keeping screen state in events and states makes loading, pagination, search, errors, and refreshes easier to reason about and test.

SQLite (`sqflite`) is the app's local source of truth. API pages are saved to SQLite before being shown, and search runs against the database. If a detail record is not cached, the repository fetches it, saves it, and reads it back locally. This also lets the app show cached contacts when offline.

## Offline changes and conflicts

Create, edit, and delete operations update SQLite and the sync queue together in a database transaction. A contact is marked `pending` until its queued operation succeeds; failed operations mark the contact `failed` and are shown in the list. Deletes have no visible row to mark, so the list shows a count of queued failures instead.

The queue is flushed when the app starts, when connectivity returns, and after an online edit. Failed operations stay queued and retry with exponential delays, starting at two seconds and capped at 64 seconds. Retry attempts and their next eligible time are stored in SQLite.

For example, if a new contact is created offline and then edited before syncing, the queued create is updated with the latest contact values rather than adding a separate update. If that contact is deleted before it has synced, the local row and queued create are both removed. For an existing contact edited and then deleted offline, the pending update is replaced with a delete; the delete wins.

## Tests

Run the complete test suite with:

```bash
flutter test
```

This covers repository/sync paths, offline behavior, failures, search timing, pagination retry, form validation, duplicate saves, and selected layout cases. To regenerate line coverage:

```bash
flutter test --coverage
```

The latest data/domain line-coverage run measured **about 31% (96 of 314 executable lines)**. It is an approximate line metric; some database and network integration behavior is mocked rather than exercised against a live service.

## What is included

Implemented: paginated contacts, debounced name/email search, pull-to-refresh, contact detail/create/edit/delete, inline validation, SQLite caching, offline mutations, queued sync with retries, and loading/empty/error states.

Not included: automated tests against a live API or real connectivity changes, and production server-side conflict resolution.

## Assumptions and known limitations

- The sample API is DummyJSON. Its create, update, and delete endpoints simulate responses and do not persist changes. SQLite is therefore authoritative for app-created or edited records; a fresh installation cannot recover those changes from DummyJSON.
- When the app is offline and the local database has no contacts, the list shows its empty state. Pull-to-refresh fetches contacts once the device is online. Reconnecting currently resumes queued writes but does not automatically refresh the contacts list.
- Retry delays are capped, but retries do not stop after a fixed number of attempts. Failed operations remain queued until they succeed or the user removes the affected contact.
- Rotation and large-text layouts have widget-level size tests, but behavior has not been verified on every physical device.

For local checks, run:

```bash
flutter analyze
flutter test
```
