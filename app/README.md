# Plantão Legal — Flutter

## Executar

```powershell
flutter pub get
flutter run -d chrome
```

Para executar no Android, inicie um emulador ou conecte um dispositivo com depuração USB e use `flutter run`. Para análise e testes:

```powershell
flutter analyze
flutter test
```

## Firebase

O grupo precisa criar/configurar o projeto Firebase e ativar Authentication por e-mail/senha e Cloud Firestore. Configure as plataformas com a [documentação FlutterFire](https://firebase.google.com/docs/flutter/setup), gere `firebase_options.dart` com FlutterFire CLI e inicialize com `DefaultFirebaseOptions.currentPlatform`. O arquivo gerado contém configuração específica do projeto e não está incluído neste repositório.

Sem configuração, o app abre em modo demonstrativo local. Não use esse modo nem a persistência `SharedPreferences` com dados reais de jornada; o cache ainda não é criptografado. Restrinja as regras do Firestore para que cada usuário acesse somente `usuarios/{uid}` e seus documentos.

## Estrutura

- `lib/main.dart`: telas, navegação e integração de apresentação.
- `lib/models/plantao.dart`: modelo de domínio e conversão de/para mapas.
- `lib/services/plantao_repository.dart`: acesso local e Firestore.
- `test/widget_test.dart`: teste básico da tela de login.
