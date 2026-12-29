# Music Jam

Flutter app (Android + iOS) for shared YouTube Music listening sessions ("JAMs"): create a room, invite people by code, link or QR, build a shared queue, and control playback together through the embedded YouTube player.

## Status

Early development. The roadmap, architecture decisions and feature checklist live in [`docs/plan/README.md`](docs/plan/README.md).

## Stack

- Flutter + Riverpod + go_router
- Supabase (Auth with Google, Postgres, Realtime, Edge Functions)
- YouTube IFrame Player (embedded) and YouTube Data API v3 (search, via Edge Function)

## Setup

1. Install Flutter (Dart SDK `^3.12.2`). Tested with Flutter 3.50.4 (stable) and Dart 3.14.4.
2. Copy `env/example.json` to `env/dev.json` and fill in your own values. Never commit real values.
3. Install dependencies and run:

```bash
flutter pub get
flutter run --dart-define-from-file=env/dev.json
```

## Local backend (Supabase)

Requires Docker and the Supabase CLI.

```bash
supabase start                     # start the local stack (API on :54321, Studio on :54323)
supabase db reset                  # recreate the local DB from supabase/migrations + seed.sql
supabase migration new <name>      # create a new migration
supabase db push                   # apply migrations to the linked cloud project
supabase functions serve           # run Edge Functions locally
supabase stop                      # stop the local stack
```

To use the local backend from a physical Android device, forward the port first:

```bash
adb reverse tcp:54321 tcp:54321
```

## Useful commands

```bash
flutter analyze
flutter test
flutter build apk --dart-define-from-file=env/dev.json
```
