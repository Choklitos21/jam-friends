# Music Jam

Flutter app (Android + iOS) for shared YouTube Music listening sessions ("JAMs"): create a room, invite people by code, link or QR, build a shared queue, and control playback together through the embedded YouTube player.

## Status

Early development. The roadmap, architecture decisions and feature checklist live in [`docs/plan/README.md`](docs/plan/README.md).

## Stack

- Flutter + Riverpod + go_router
- Supabase (Auth with Google, Postgres, Realtime, Edge Functions)
- YouTube IFrame Player (embedded) and YouTube Data API v3 (search, via Edge Function)

## Setup

1. Install Flutter (Dart SDK `^3.12.2`).
2. Copy `env/example.json` to `env/dev.json` and fill in your own values. Never commit real values.
3. Install dependencies and run:

```bash
flutter pub get
flutter run --dart-define-from-file=env/dev.json
```

## Useful commands

```bash
flutter analyze
flutter test
flutter build apk --dart-define-from-file=env/dev.json
```
