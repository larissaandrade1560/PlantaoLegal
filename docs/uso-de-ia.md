# Registro de uso de IA (IAGen)

O uso de IA generativa é permitido pela disciplina como ferramenta de apoio,
desde que documentado e compreendido pelo grupo. Este arquivo registra **como**
a IA foi usada, **quais erros ela cometeu** e **como foram corrigidos**.
Todo código gerado foi revisado, executado e testado (`flutter analyze`,
`flutter test`, `flutter build web`) antes de entrar no repositório.

Ferramentas usadas: GitHub Copilot (Unidade I / primeira versão) e Claude
Code (reestruturação da Unidade II).

## 1. Prompts mais eficientes

Os melhores resultados vieram de prompts com **contexto completo + critérios
verificáveis + restrições**. Exemplos reais:

1. *"Considere o estudo de caso do Plantão Legal (PDF) e o aditivo da
   Unidade II. Implemente com Flutter, Riverpod e Clean Architecture: N
   contratos por usuário, plantão pertence a um contrato, bateria humana
   consolidada considerando duração, consecutivos, descanso e noturnos,
   detecção de sobreposição, notificação diária às 20h acima de 60h, PDF e
   CSV, criptografia dos relatórios locais e fila de sincronização só via
   Wi-Fi. Imite o protótipo do Figma (imagem anexa)."*
2. *"Escreva testes para: plantão 19h→7h = 12h; plantão de domingo para
   segunda dividido entre semanas; sobreposição entre vínculos; descanso
   menor que 11h; bateria ≤ 20% acima de 60h; backoff da fila."*
3. *"Rode flutter analyze e flutter test, e corrija até não haver erros."*

O que **não** funcionou bem: prompts genéricos ("faça o app de plantões")
geravam telas fora do protótipo e regras inventadas (ex.: perfis de RH que
não existem no estudo de caso).

## 2. Erros gerados pela IA e como foram resolvidos

| # | Erro da IA | Como identificamos | Correção |
| --- | --- | --- | --- |
| 1 | Código chamava `String.toUpper()` (não existe em Dart) | `flutter analyze` | Trocado por `toUpperCase()` |
| 2 | Teste do template ainda usava `MyApp`, já removida | `flutter test` | Teste reescrito para a tela real de login |
| 3 | Datas em `pt_BR` falhavam sem inicializar o locale | Exceção ao abrir o app | `initializeDateFormatting('pt_BR')` no `main` |
| 4 | Versão anterior criou perfis RH/funcionário, fora do estudo de caso | Revisão contra o PDF do aditivo | Modelo refeito: `Usuario → Contrato → Plantao` |
| 5 | Primeira ideia somava `Duration(days: 1)` ao fim do plantão noturno — erra em dia de horário de verão (23h/25h) | Revisão + teste de virada de dia | Aritmética de calendário com `DateTime(a, m, d + 1, h)` e duração por instantes UTC (`core/utils/date_utils.dart`) |
| 6 | `Color` usado no serviço de notificações sem import | `flutter analyze` (erro `undefined_method`) | Import de `dart:ui` |
| 7 | Uso de `?? ''` em valor não-nulo e retorno anulável desnecessário no formulário | `flutter analyze` (warnings `dead_code`) | Tipos ajustados para não-nulos |
| 8 | Painel "Por vínculo" só aparecia com 2+ contratos, mas o aditivo exige dashboard individual sempre | Teste de widget do cadastro falhou | Painel exibido sempre |
| 9 | Teste esperava um único texto "12h / 60h", mas ele aparece no cabeçalho e no vínculo | `flutter test` | Asserção corrigida para `findsWidgets` |
| 10 | Teste assíncrono de adulteração usava `expect(() => future, throws)` (não aguarda) | Revisão do teste | `await expectLater(future, throwsA(...))` |
| 11 | Cadastro gravava o vínculo inicial depois que a sessão já tinha sido criada (corrida) | Revisão do fluxo de providers | Instituição gravada **antes** do `createUser` e consumida na criação da sessão |
| 12 | API de `flutter_local_notifications` v23 mudou para parâmetros nomeados (`initialize(settings:)`, `cancel(id:)`) — a IA sugeriu a API antiga | Leitura do código-fonte do pacote | Chamadas atualizadas |

## 3. Bibliotecas escolhidas e justificativa

| Biblioteca | Por que |
| --- | --- |
| `firebase_core`, `firebase_auth` | Autenticação obrigatória (stack da disciplina) por e-mail/senha |
| `cloud_firestore` | Banco remoto obrigatório; estrutura `users/{uid}/contratos` e `/plantoes` |
| `flutter_riverpod` | Gerência de estado exigida (Riverpod ou Bloc). Escolhido por permitir injeção de dependências (overrides) — essencial para testar sem Firebase |
| `shared_preferences` | Persistência local offline-first simples e compatível com Android e web |
| `connectivity_plus` | Saber se a conexão é Wi-Fi: a sincronização só ocorre em Wi-Fi |
| `flutter_local_notifications`, `timezone`, `flutter_timezone` | Notificação diária às 20h e lembrete de fim de plantão, agendados nativamente (AlarmManager) e reagendados após reboot |
| `pdf` | Geração do PDF 100% local |
| `share_plus` | Compartilhar PDF/CSV no WhatsApp pela folha de compartilhamento do Android |
| `cryptography` | AES-256-GCM para guardar o relatório cifrado no aparelho |
| `flutter_secure_storage` | Guardar a chave AES no Android Keystore |
| `intl`, `flutter_localizations` | Datas, moeda e seletores de data/hora em português |

## 4. Limitações conhecidas (revisão humana)

- O build Android (`flutter build apk`) precisa ser validado por quem tem o
  Android SDK instalado; a verificação automática foi feita com
  `flutter analyze`, `flutter test` e `flutter build web`.
- O login real depende de o método **E-mail/senha** estar ativado no
  Firebase Console do projeto `app-plantao-legal` e de as regras
  `app/firestore.rules` estarem publicadas.
- `shared_preferences` não é criptografado; os **relatórios** são cifrados,
  mas os registros de plantão locais não. Em produção, recomenda-se
  `sqflite_sqlcipher` ou Hive com criptografia.
- A "Bateria Humana" e a previsão são indicadores informativos (pesos
  definidos pelo grupo), não substituem avaliação médica.
