# Plantão Legal — Flutter

## Executar

```powershell
flutter pub get
flutter run -d chrome
```

Para executar no Microsoft Edge:

```powershell
flutter run -d edge
```

Para executar no Android, inicie um emulador ou conecte um dispositivo com depuração USB e use `flutter run`. Para análise e testes:

```powershell
flutter analyze
flutter test
```

## Firebase

O projeto Firebase configurado em `.firebaserc` é `app-plantao-legal`. Ative Authentication por e-mail/senha e Cloud Firestore. Os apps Web e Android estão configurados (Android Application ID `plantao.legal.app`); as opções ficam em `lib/firebase_options.dart` e são usadas na inicialização. Para atualizar a configuração, execute `firebase login` e depois `flutterfire configure --project=app-plantao-legal --platforms=web,android` na pasta `app`.

Publique as regras definidas em `firestore.rules` com `firebase deploy --only firestore:rules`. Novas contas são `pessoal/pending`; o primeiro RH deve ser promovido manualmente no Console do Firestore para `role: rh`, `status: active`, `employeeId: null`. O RH associa manualmente cada conta Pessoal ao documento de funcionário correspondente. Veja os passos detalhados em [docs/modelagem-do-app.md](../docs/modelagem-do-app.md).

Sem configuração, o app abre em modo demonstrativo local. Não use esse modo nem `SharedPreferences` com dados reais; a cópia local não é criptografada.

## Estrutura

- `lib/main.dart`: telas, navegação e integração de apresentação.
- `lib/screens/employee_management_page.dart` e `lib/screens/profile_access_page.dart`: gerenciamento da equipe e das contas, restrito ao RH.
- `lib/models/user_profile.dart` e `lib/services/user_profile_repository.dart`: perfil, função e estado de acesso.
- `lib/models/employee.dart` e `lib/services/employee_repository.dart`: modelo e persistência de funcionários.
- `lib/models/plantao.dart`: modelo de domínio e conversão de/para mapas.
- `lib/services/plantao_repository.dart`: acesso Firestore por hospital/funcionário e arquivamento lógico.
- `test/widget_test.dart`: teste básico da tela de login.

Os dados de funcionários usam `SharedPreferences` apenas para demonstração. Os salários não são enviados ao Firestore. Revise e valide as regras no projeto real antes de inserir dados hospitalares.
