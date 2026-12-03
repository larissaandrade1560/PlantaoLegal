# Registro de uso de IA (IAGen)

O uso de IA generativa é permitido pela disciplina como ferramenta de apoio,
desde que documentado e compreendido pelo grupo. Este arquivo registra **como**
a IA foi usada, **quais erros ela cometeu** e **como foram corrigidos**.
Todo código gerado foi revisado, executado e testado (`flutter analyze`,
`flutter test`, `flutter build web`) antes de entrar no repositório.

Declaração formal (Portaria CNPq nº 2.664/2026): [`declaracao-uso-ia.md`](./declaracao-uso-ia.md).

Ferramentas usadas por Larissa Andrade: Claude (Anthropic), pelo Claude Code
e pelo claude.ai, na reestruturação de 29–30/11/2026 e na documentação.
Ferramentas usadas por Matheus Costa nos commits de 01/12/2026 (app atual,
versões 0.7.0 a 0.9.0): Google Antigravity. Genilson Dias usou o GitHub Copilot na primeira versão do app (27/11/2026).

> **Nota:** as seções 1 e 2 descrevem a reestruturação com Riverpod e
> Clean Architecture (commits de 29/11). Esse código foi substituído no
> commit `47f9d65` (01/12) e continua disponível no histórico do Git.
> A seção 3 descreve as bibliotecas do código **atual**.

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

## 3. Bibliotecas do código atual e justificativa

Conferidas com `app/pubspec.yaml` em 02/12/2026.

| Biblioteca | Por que |
| --- | --- |
| `firebase_core`, `firebase_auth` | Autenticação obrigatória (stack da disciplina) por e-mail/senha |
| `cloud_firestore` | Banco remoto obrigatório (plantões, contratos, hospitais e perfis) |
| `shared_preferences` | Persistência local offline-first e fila de sincronização |
| `connectivity_plus` | Saber se a conexão é Wi-Fi: a sincronização só ocorre em Wi-Fi |
| `flutter_local_notifications`, `timezone` | Alerta diário às 20h acima de 60h, lembrete de fim de plantão, fusos e horário de verão |
| `pdf`, `printing` | Geração do PDF local e compartilhamento (WhatsApp) |
| `intl` | Datas, horas e moeda em português |
| `flutter_localizations` | Tradução dos componentes do Flutter (seletores de data e hora) para português |
| `flutter_riverpod` | Gerência de estado exigida pelo aditivo (Riverpod ou Bloc). Usado nos módulos novos (previsão de exaustão e relatórios cifrados) por permitir injeção de dependências e override nos testes |
| `cryptography` | AES-256-GCM puro em Dart (funciona no Android e na web) para cifrar os relatórios locais |
| `flutter_secure_storage` | Guarda a chave AES no Android Keystore |

As telas antigas (`main.dart`) ainda usam `setState`; a migração para Riverpod
foi feita nos módulos novos.

## 4. Limitações conhecidas (revisão humana)

- O build Android (`flutter build apk`) precisa ser validado por quem tem o
  Android SDK instalado.
- O login real depende de o método **E-mail/senha** estar ativado no
  Firebase Console do projeto `app-plantao-legal` e de as regras
  `app/firestore.rules` estarem publicadas.
- `shared_preferences` não é criptografado para os registros de plantão;
  os **relatórios** guardados no aparelho são cifrados (AES-256-GCM). Em
  produção, recomenda-se `sqflite_sqlcipher` ou Hive com criptografia também
  para os plantões.
- A "Bateria Humana" é um indicador informativo, não substitui avaliação
  médica.
