# Modelagem do aplicativo

## Casos de uso

```mermaid
flowchart LR
  usuario([Profissional])
  auth([Firebase Authentication])
  firestore[(Cloud Firestore)]
  local[(Armazenamento local)]
  pdf([Gerador/compartilhador de PDF])

  usuario --> UC1((Criar conta ou entrar))
  usuario --> UC2((Registrar plantão))
  usuario --> UC3((Consultar resumo e carga))
  usuario --> UC4((Consultar histórico mensal))
  usuario --> UC5((Excluir plantão))
  usuario --> UC6((Exportar relatório PDF))
  UC1 <--> auth
  UC2 --> local
  UC2 -. Wi-Fi disponível .-> firestore
  UC3 --> local
  UC4 --> local
  UC5 --> local
  UC5 -. Wi-Fi disponível .-> firestore
  UC6 --> pdf
```

O acesso aos dados é individual: os registros remotos ficam sob o UID autenticado. O armazenamento local permite consulta e registro sem rede; a sincronização remota deve ocorrer apenas em Wi-Fi.

## Diagrama de classes de domínio

```mermaid
classDiagram
  class Usuario {
    +String uid
    +String email
    +criarConta()
    +entrar()
    +sair()
  }
  class Plantao {
    +String id
    +DateTime date
    +DateTime start
    +DateTime end
    +double regularHours
    +Duration duration
    +double durationHours
    +double extraHours
    +toMap()
    +fromMap(map)
  }
  class PlantaoRepository {
    +load() Future~List~Plantao~~
    +save(plantao) Future~void~
    +delete(id) Future~void~
  }
  class Relatorio {
    +DateTime periodo
    +List~Plantao~ plantoes
    +gerarPdf()
  }
  Usuario "1" --> "0..*" Plantao : possui
  PlantaoRepository ..> Plantao : persiste
  Relatorio "1" o-- "0..*" Plantao : consolida
```

`Plantao` e `PlantaoRepository` correspondem às classes implementadas em `app/lib/models/plantao.dart` e `app/lib/services/plantao_repository.dart`. A autenticação usa `FirebaseAuth`; `Usuario` e `Relatorio` no diagrama representam os conceitos de domínio, não classes Dart independentes nesta versão.

## Firestore e mapeamento Dart

```text
usuarios (coleção)
└── {uid} (documento: email, createdAt)
    └── plantao (subcoleção)
        └── {id} (documento)
            ├── id: String
            ├── date: String ISO-8601
            ├── start: String ISO-8601
            ├── end: String ISO-8601
            └── regularHours: number
```

`Plantao.toMap()` converte a instância para os campos do documento; `Plantao.fromMap()` reconstrói o objeto. O repositório salva uma cópia local em `SharedPreferences` para o modo offline e acessa a subcoleção do usuário autenticado quando o Firebase está configurado. A cópia local desta versão acadêmica não é criptografada; antes de uso com dados reais, deve ser substituída por armazenamento local protegido.

## Fluxo real de navegação

```text
Login
  ├── Criar conta (Firebase configurado)
  └── Entrar
       └── Navegação inferior
            ├── Resumo: carga semanal e plantões recentes
            ├── Plantão: formulário e cálculo de duração/extras
            ├── Mensal: navegação por mês e histórico com exclusão
            └── Exportar: relatório mensal em PDF
```

A edição de registros, alertas locais agendados e sincronização de registros pendentes ainda não estão implementados. A navegação mensal permite consultar e excluir; não deve ser interpretada como CRUD completo.
