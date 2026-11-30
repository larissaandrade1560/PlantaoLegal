# Plantão Legal — app Flutter

## Executar

```powershell
flutter pub get
flutter run              # Android (emulador ou dispositivo com depuração USB)
flutter run -d chrome    # prévia web
flutter analyze
flutter test
```

## Firebase

Projeto `app-plantao-legal` (configuração em `lib/firebase_options.dart` e
`android/app/google-services.json`). No Console: ative **Authentication →
E-mail/senha**, crie o **Firestore** e publique as regras:

```powershell
firebase deploy --only firestore:rules
```

Para reconfigurar: `flutterfire configure --project=app-plantao-legal --platforms=web,android`.

## Arquitetura (Clean Architecture + Riverpod)

- `lib/domain` — Dart puro: entidades (`Plantao`, `Contrato`, `AppUser`),
  regras (`BatteryCalculator`, `ConflictDetector`, `ExhaustionForecast`,
  `EstatisticasMensais`) e interfaces de repositório.
- `lib/data` — `LocalFirstJornadaRepository` (offline-first), `SyncQueue` e
  `SyncService` (sincronização só via Wi-Fi), `FirebaseAuthRepository`,
  `FirestoreRemoteDataSource`, `ReportService` (PDF/CSV),
  `LocalNotificationService`.
- `lib/core` — tema do protótipo, utilitários de data seguros contra horário
  de verão, `ReportCipher` (AES-256-GCM).
- `lib/presentation` — providers Riverpod e telas.

Detalhes e diagramas: [`../docs/modelagem-do-app.md`](../docs/modelagem-do-app.md).
