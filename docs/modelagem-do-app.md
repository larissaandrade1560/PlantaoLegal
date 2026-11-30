# Modelagem do aplicativo — Unidade II

Este documento reúne os artefatos técnicos pedidos na Unidade II: casos de uso
atualizados com o aditivo, diagrama de classes de domínio, modelagem do
Firestore (e o mapeamento Dart → Firestore), arquitetura e o fluxo de
navegação real do app.

## 1. Diagrama de casos de uso (com as regras do aditivo)

```mermaid
flowchart LR
  T([Trabalhador])
  FB[(Firebase Auth)]
  FS[(Cloud Firestore)]
  SO[[Notificações locais do Android]]

  T --> UC1((Criar conta / Entrar / Recuperar senha))
  T --> UC2((Gerenciar vínculos - CRUD de contratos))
  T --> UC3((Registrar plantão em até 3 interações))
  T --> UC4((Editar / excluir plantão))
  T --> UC5((Consultar bateria humana consolidada))
  T --> UC6((Consultar dashboard por vínculo))
  T --> UC7((Consultar histórico mensal / calendário))
  T --> UC8((Gerar relatório PDF e CSV))
  T --> UC9((Compartilhar PDF no WhatsApp))
  T --> UC10((Ver previsão de exaustão 2 semanas))

  UC3 -.include.-> UC11((Detectar conflitos e jornadas ilegais))
  UC4 -.include.-> UC11
  UC3 -.include.-> UC12((Calcular duração atravessando dias / DST))
  UC5 -.include.-> UC13((Calcular bateria: horas, noites, sequência, descanso))
  UC8 -.include.-> UC14((Criptografar cópia local AES-256))
  UC9 -.extend.-> UC8

  UC1 --> FB
  UC2 -. fila de sincronização, só Wi-Fi .-> FS
  UC3 -. fila de sincronização, só Wi-Fi .-> FS
  UC4 -. fila de sincronização, só Wi-Fi .-> FS
  UC5 --> UC15((Alerta diário às 20h enquanto > 60h))
  UC3 --> UC16((Lembrete de fim de plantão))
  UC15 --> SO
  UC16 --> SO
```

Regras de negócio do aditivo cobertas:

| Regra | Onde está no código |
| --- | --- |
| Plantão pertence a um contrato; N contratos por usuário | `Plantao.contratoId`, `Contrato`, `ContratosScreen` |
| Bateria soma todos os contratos em tempo real | `BatteryCalculator.daSemana`, `bateriaSemanaProvider` (Riverpod recalcula a cada alteração) |
| Bateria considera duração, consecutivos, descanso e noturnos | `BatteryCalculator` (pesos documentados no código) |
| Notificação diária às 20h enquanto > 60h | `LocalNotificationService.atualizarAlertaSemanal`, chamado pelo `HomeShell` |
| Lembrete de fim de plantão | `LocalNotificationService.agendarLembreteFim` |
| Plantão 19h→7h e vários dias | `calcularFim` (`core/utils/date_utils.dart`), campo "dias extras" |
| Horário de verão / fusos | início e fim guardados como instantes UTC; duração = `fim - inicio` |
| Conflitos, sobreposição e jornadas ilegais | `ConflictDetector` (sobreposição bloqueia o salvamento) |
| Contrato com carga, instituição, remuneração e limite | `Contrato` + `ContratoFormScreen` |
| Dashboard consolidado e por vínculo | `SummaryScreen` (bateria + "Por vínculo"), `ContratosScreen` |
| PDF completo, CSV para Excel, estatísticas mensais | `ReportService`, `EstatisticasMensais`, `ExportScreen` |
| Compartilhar PDF no WhatsApp | `share_plus` (abre a folha de compartilhamento do Android) |
| Riverpod + Clean Architecture | `lib/domain`, `lib/data`, `lib/presentation/providers` |
| Offline-first + fila resiliente | `LocalFirstJornadaRepository`, `SyncQueue`, `SyncService` |
| Criptografia dos relatórios locais | `ReportCipher` (AES-256-GCM, chave no Android Keystore) |
| Previsão de exaustão 2 semanas | `ExhaustionForecast` |
| Testes automatizados (≥ 5) | `test/` — 19 testes |

## 2. Diagrama de classes (modelos de domínio)

O diagrama completo também está em [`diagrama-classes.mmd`](./diagrama-classes.mmd).

```mermaid
classDiagram
  direction LR
  class AppUser {
    +String uid
    +String email
    +String nome
    +TipoAtividade profissao
    +primeiroNome() String
    +toMap() Map
    +fromMap(Map) AppUser
  }
  class Contrato {
    +String id
    +String instituicao
    +String cargo
    +double cargaHorariaSemanal
    +double limiteSemanal
    +double remuneracao
    +TipoRemuneracao tipoRemuneracao
    +DateTime updatedAt
    +bool deleted
    +remuneracaoEstimada(horas, plantoes) double
    +toMap() Map
    +fromMap(Map) Contrato
  }
  class Plantao {
    +String id
    +String contratoId
    +DateTime inicio (UTC)
    +DateTime fim (UTC)
    +TipoAtividade tipoAtividade
    +DateTime updatedAt
    +bool deleted
    +duracao() Duration
    +horas() double
    +sobrepoe(Plantao) bool
    +horasEntre(de, ate) double
    +toMap() Map
    +fromMap(Map) Plantao
  }
  class Bateria {
    +double carga
    +double horasSemana
    +double horasNoturnas
    +int maiorSequencia
    +int descansosCurtos
    +status() StatusBateria
    +acimaDoLimite() bool
  }
  class Alerta {
    +TipoAlerta tipo
    +Severidade severidade
    +String titulo
    +String mensagem
    +List~String~ plantaoIds
    +bloqueante() bool
  }
  class EstatisticasMensais {
    +double horas
    +double mediaSemanal
    +int semanasAcimaDoLimite
    +double horasNoturnas
    +double bateriaMedia
    +List~EstatisticaContrato~ porContrato
    +calcular(...)$ EstatisticasMensais
  }
  class PrevisaoExaustao {
    +List~PrevisaoSemana~ semanas
    +double mediaHistorica
    +probabilidade() double
  }
  class WorkloadCalculator {
    +horasNoIntervalo(...)$ double
    +horasNoturnas(Plantao)$ double
    +maiorSequenciaDeDias(...)$ int
    +descansosEntreJornadas(...)$ List
  }
  class BatteryCalculator {
    +daSemana(plantoes, ref)$ Bateria
    +mediaDoMes(plantoes, mes)$ double
  }
  class ConflictDetector {
    +analisarSemana(...)$ List~Alerta~
    +validarNovo(Plantao, existentes)$ List~Alerta~
  }
  class ExhaustionForecast {
    +prever(plantoes, agora)$ PrevisaoExaustao
  }
  class AuthRepository {
    <<interface>>
    +entrar(email, senha) AppUser
    +cadastrar(...) AppUser
    +recuperarSenha(email)
    +sair()
  }
  class JornadaRepository {
    <<interface>>
    +contratos() List~Contrato~
    +plantoes() List~Plantao~
    +salvarPlantao(Plantao)
    +excluirPlantao(id)
    +salvarContrato(Contrato)
    +excluirContrato(id)
  }

  AppUser "1" --> "0..*" Contrato : possui
  Contrato "1" --> "0..*" Plantao : agrupa
  BatteryCalculator ..> Bateria : cria
  BatteryCalculator ..> WorkloadCalculator
  ConflictDetector ..> Alerta : cria
  ExhaustionForecast ..> PrevisaoExaustao : cria
  EstatisticasMensais ..> BatteryCalculator
  JornadaRepository ..> Plantao
  JornadaRepository ..> Contrato
  AuthRepository ..> AppUser
```

## 3. Arquitetura (Clean Architecture + Riverpod)

```mermaid
flowchart TB
  subgraph presentation[Apresentação - lib/presentation]
    UI[Telas Flutter] --> P[Providers Riverpod<br/>JornadaNotifier, bateriaSemanaProvider,<br/>alertasSemanaProvider, previsaoProvider]
  end
  subgraph domain[Domínio - lib/domain - Dart puro, sem Flutter]
    E[Entidades<br/>Plantao, Contrato, AppUser]
    S[Regras<br/>Battery, Conflict, Forecast, Stats]
    R[Interfaces<br/>AuthRepository, JornadaRepository]
  end
  subgraph data[Dados - lib/data]
    L[LocalFirstJornadaRepository<br/>SharedPreferences por UID]
    Q[SyncQueue persistida<br/>coalescência + backoff]
    SS[SyncService<br/>só com Wi-Fi]
    FA[FirebaseAuthRepository]
    RD[FirestoreRemoteDataSource]
    RS[ReportService PDF/CSV<br/>ReportCipher AES-GCM]
    NS[LocalNotificationService]
  end
  P --> S
  P --> R
  L -.implementa.-> R
  FA -.implementa.-> R
  L --> Q --> SS --> RD
  RD --> FS[(Firestore)]
  FA --> AUTH[(Firebase Auth)]
```

A camada de domínio não importa Flutter nem Firebase, por isso é testada com
`flutter test` sem emulador. As dependências concretas são injetadas por
`ProviderScope.overrides` em `main.dart` (e substituídas por *fakes* nos testes).

## 4. Modelagem do banco (Cloud Firestore)

```text
users (coleção)
└── {uid} (documento)                      ← AppUser.toMap()
    ├── uid, email, nome, profissao, createdAt
    ├── contratos (subcoleção)
    │   └── {contratoId}                   ← Contrato.toMap()
    │       ├── id, instituicao, cargo
    │       ├── cargaHorariaSemanal, limiteSemanal
    │       ├── remuneracao, tipoRemuneracao ("porHora" | "porPlantao" | "mensal")
    │       ├── updatedAt (ms epoch UTC), deleted (bool), syncedAt (server)
    └── plantoes (subcoleção)
        └── {plantaoId}                    ← Plantao.toMap()
            ├── id, contratoId  ──────────►  referência a contratos/{contratoId}
            ├── inicio, fim (ms epoch UTC), fusoMinutos
            ├── tipoAtividade ("medico" | "enfermeiro" | ...)
            ├── observacao, updatedAt, deleted, syncedAt (server)
```

Decisões:

- **Plantões em subcoleção plana com `contratoId`** (chave estrangeira) em vez de
  `contratos/{id}/plantoes`: a bateria precisa somar *todos* os vínculos; com
  a estrutura plana isso é uma única leitura, sem `collectionGroup`.
- **Datas como inteiros UTC** (`millisecondsSinceEpoch`): comparação e
  subtração exatas, sem ambiguidade de fuso ou horário de verão.
  `fusoMinutos` guarda o offset do aparelho no registro, para auditoria.
- **Exclusão lógica** (`deleted: true`): a exclusão feita offline em um
  aparelho é propagada aos outros; as regras proíbem `delete` físico.
- **Relatórios não vão para o Firestore**: são gerados e guardados só no
  aparelho, criptografados (compromisso do projeto).
- Regras de segurança em [`app/firestore.rules`](../app/firestore.rules): cada
  usuário só lê/escreve `users/{seu uid}/**`, com validação de campos.

### Mapeamento classe Dart → documento Firestore

| Classe Dart (`lib/domain/entities`) | Campo Dart | Campo Firestore | Tipo no Firestore |
| --- | --- | --- | --- |
| `AppUser` | `uid` | id do documento `users/{uid}` e `uid` | string |
| `AppUser` | `profissao` (`TipoAtividade`) | `profissao` | string (`enum.name`) |
| `Contrato` | `id` | id do documento e `id` | string |
| `Contrato` | `limiteSemanal`, `cargaHorariaSemanal`, `remuneracao` | idem | number |
| `Contrato` | `tipoRemuneracao` (`TipoRemuneracao`) | `tipoRemuneracao` | string |
| `Contrato` / `Plantao` | `updatedAt` (`DateTime` UTC) | `updatedAt` | int (ms) |
| `Contrato` / `Plantao` | `deleted` | `deleted` | bool |
| `Plantao` | `contratoId` | `contratoId` | string (FK) |
| `Plantao` | `inicio`, `fim` (`DateTime` UTC) | `inicio`, `fim` | int (ms) |
| `Plantao` | `tipoAtividade` | `tipoAtividade` | string |

A conversão é feita por `toMap()` / `fromMap()` em cada entidade; o mesmo
mapa é usado no armazenamento local (JSON) e no Firestore.

## 5. Offline-first e sincronização

```mermaid
sequenceDiagram
  participant U as Usuário
  participant UI as Tela (Riverpod)
  participant L as Repositório local
  participant Q as SyncQueue
  participant S as SyncService
  participant F as Firestore
  U->>UI: Salvar plantão
  UI->>L: salvarPlantao()
  L->>L: grava no aparelho (funciona sem rede)
  L->>Q: enfileira upsert (coalesce por documento)
  L-->>UI: mudanças → bateria/alertas recalculados
  alt Wi-Fi disponível
    S->>Q: processar()
    Q->>F: set(users/uid/plantoes/id)
    F-->>Q: ok → remove da fila
  else Sem Wi-Fi ou erro
    Q->>Q: mantém, tentativas++, backoff 5s→10s→…→30min
  end
  Note over S: ao conectar no Wi-Fi: envia a fila e baixa a nuvem<br/>(mescla "última escrita vence")
```

## 6. Fluxo de navegação real

```mermaid
flowchart TD
  A[Abrir app] --> G{Sessão Firebase ativa?}
  G -- não --> L[Login]
  L -- Criar conta --> C[Cadastro]
  C -- conta criada --> H
  L -- Esqueci a senha --> L
  L -- entrar --> H
  G -- sim, mesmo offline --> H

  subgraph H[App - navegação inferior]
    R[Resumo<br/>bateria, alertas, por vínculo,<br/>plantões da semana, previsão]
    N[Plantão<br/>formulário novo]
    M[Mensal<br/>calendário + histórico]
    E[Exportar<br/>PDF / CSV]
  end
  R -- + NOVO PLANTÃO --> N
  N -- SALVAR PLANTÃO --> R
  R -- VER MÊS --> M
  R -- RELATÓRIO PDF --> E
  R -- toque no plantão --> ED[Editar plantão]
  M -- toque no plantão --> ED
  R -- ícone maleta --> V[Vínculos]
  N -- GERENCIAR --> V
  V --> VF[Novo / editar vínculo]
  R -- ícone perfil --> P[Perfil: sincronização, vínculos, sair]
  P -- sair --> L
  E -- GERAR --> E2[Relatório pronto] -- EXPORTAR --> W[Folha de compartilhamento<br/>WhatsApp, e-mail...]
```

Fluxo principal em 3 interações (requisito do estudo de caso):
**Abrir → tocar em "+ NOVO PLANTÃO" → (ajustar início/fim, se necessário) → "SALVAR PLANTÃO"**.
Os padrões (data de hoje, horários, vínculo e atividade do último plantão)
permitem registrar em menos de 30 segundos.
