# Modelagem do aplicativo

## Casos de uso

```mermaid
flowchart LR
  usuario([Profissional])
  auth([Firebase Authentication])
  firestore[(Cloud Firestore])
  local[(Armazenamento demonstrativo)]
  pdf([Gerador/compartilhador de PDF])

  usuario --> UC1((Criar conta ou entrar))
  usuario --> UC2((Registrar plantão e intervalo))
  usuario --> UC3((Consultar resumo e jornada))
  usuario --> UC4((Consultar fechamento mensal))
  usuario --> UC5((Arquivar plantão))
  usuario --> UC6((Exportar relatório PDF))
  UC1 <--> auth
  UC2 --> firestore
  UC3 --> firestore
  UC4 --> firestore
  UC5 --> firestore
  UC2 -. modo demonstrativo .-> local
  UC6 --> pdf
```

O acesso remoto depende do perfil autenticado e do vínculo com o funcionário. O RH gerencia a equipe e pode arquivar plantões; cada profissional consulta e registra apenas os próprios plantões. `SharedPreferences` é usado somente no modo demonstrativo sem Firebase.

## Domínio

```mermaid
classDiagram
  class Usuario {
    +String uid
    +String email
    +String role
    +String status
    +String employeeId
  }
  class Plantao {
    +String id
    +DateTime date
    +DateTime start
    +DateTime end
    +double regularHours
    +String activity
    +String employeeId
    +String employeeName
    +DateTime intervalStart
    +DateTime intervalEnd
    +DateTime deletedAt
    +String deletedBy
    +Duration effectiveDuration
  }
  class Employee {
    +String id
    +String name
    +String role
    +String department
    +Jornada jornada
  }
  class Jornada {
    +String scale
    +double dailyHours
    +double weeklyHours
    +int defaultBreakMinutes
  }
  class EmployeeMonthlyWorkload {
    +double workedHours
    +double expectedHours
    +double balanceHours
    +int shiftCount
  }
  class PlantaoRepository {
    +load(isRh, employeeId)
    +save(plantao)
    +archive(id)
  }
  Employee "1" --> "0..*" Plantao : realiza
  Employee "1" *-- "1" Jornada : possui
  PlantaoRepository ..> Plantao : persiste
  EmployeeMonthlyWorkload ..> Employee : compara
  EmployeeMonthlyWorkload ..> Plantao : consolida
```

Cada funcionário tem escala, jornada diária e semanal e parâmetros de referência editáveis. Os valores iniciais são 5x2, 8 horas por dia, 44 por semana, intervalo padrão de 60 minutos, referência de hora extra de 50%, adicional noturno de 20%, período 22:00–05:00 e hora noturna de 52,5 minutos. Esses parâmetros não geram cálculo remuneratório automático.

O plantão registra funcionário, entrada, saída e intervalo efetivamente realizado. `effectiveHours` desconta o intervalo. O fechamento mensal soma as horas e compara com uma previsão proporcional à jornada semanal cadastrada, considerando os dias de vínculo no mês. O saldo é apenas comparativo; não classifica horas extras, adicionais noturnos, feriados ou banco de horas.

## Estrutura Firestore

```text
usuarios/{uid}
  uid, email, nome, role, status, employeeId, createdAt

hospitais/principal/funcionarios/{employeeId}
  id, name, email, phone, role, department, hireDate, status, jornada
  # salary não é enviado para o Firestore

hospitais/principal/plantoes/{shiftId}
  id, date, start, end, regularHours, activity
  employeeId, employeeName, intervalStart, intervalEnd
  createdBy, deletedAt, deletedBy
```

Datas de início, fim e intervalo são armazenadas como texto ISO-8601; `deletedAt` é timestamp ou `null`. Plantões não são apagados: o RH os arquiva preenchendo `deletedAt` e `deletedBy`.

As regras em `app/firestore.rules` negam acesso por padrão. Novos cadastros recebem `role: "pessoal"`, `status: "pending"` e `employeeId: null`. Após o RH ativar e vincular o perfil, a pessoa pode consultar e criar plantões do funcionário associado. O RH inicial deve ser promovido manualmente no Console do Firebase.

## Configuração do Firebase

O ID definido em `app/.firebaserc` (`app-plantao-legal`) é apenas um candidato; confirme no Console se está disponível ou substitua pelo ID real. Com uma conta Google do responsável:

1. Crie o projeto Firebase e habilite Authentication com e-mail/senha e Cloud Firestore.
2. Cadastre os apps Web e Android. O identificador Android definido é `br.com.app.plantaolegal`.
3. Na pasta `app`, rode `flutterfire configure` e selecione Android e Web. Use o `firebase_options.dart` gerado em `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)`. Não edite nem compartilhe chaves privadas.
4. Atualize `app/.firebaserc` com o ID confirmado e publique as regras usando `firebase deploy --only firestore:rules`.
5. Crie a primeira conta pelo app. No Console do Firestore, altere `usuarios/{uid}` para `role: "rh"`, `status: "active"` e `employeeId: null`.
6. Cadastre os funcionários pela tela Equipe. Para cada profissional, associe manualmente o perfil `usuarios/{uid}` ao cadastro: `role: "pessoal"`, `status: "active"` e `employeeId` igual ao ID do funcionário. Até o vínculo, a conta fica bloqueada na tela de aprovação.

As consultas pessoais filtram por funcionário e por `deletedAt == null`. Se o Firestore solicitar um índice composto, crie-o pelo link de erro do próprio Console.

## Navegação e limitações

```text
Login
  └── Perfil
       ├── Pendente/desativado: acesso aos dados bloqueado
       └── Ativo
            ├── Resumo
            ├── Plantão
            ├── Mensal
            ├── Exportar
            └── RH: Equipe e arquivamento de plantões
```

A edição de registros e alertas locais agendados ainda não estão implementados. A cópia local de demonstração não é criptografada e não deve conter dados reais de jornada ou de funcionários.
