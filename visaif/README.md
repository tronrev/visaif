# Visaif

Visaif is a standalone Flutter app that acts like an in-app browser for visa workflows (Visa/TDAC/TM30), with:

- Multi-profile passport identities (1 passport per profile)
- Profile selection before autofill
- Form detection + automatic filling
- Local encrypted storage
- Human-in-the-loop submit (no auto-submit by default)

## MVP scope

- Profile CRUD (manual)
- Active profile selector
- Browser screen with URL bar
- TM30 autofill mapping (initial)
- Fill report summary (filled/missing/failed)

## Architecture

- Flutter UI + WebView (`flutter_inappwebview`)
- Autofill engine (detector + mappings + JS bridge)
- Local repository for passport profiles

## Run

```bash
cd visaif
flutter pub get
flutter run
```

## Notes

This scaffold includes core models, repositories, and autofill interfaces so implementation can be expanded quickly.
