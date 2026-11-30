# Plantão Legal

## Visão geral

O Plantão Legal é um aplicativo acadêmico voltado para o controle de plantões, jornada de trabalho e horas extras. A proposta principal é ajudar profissionais com turnos irregulares a registrar sua carga horária de forma simples, privada e segura.

## Problema atendido

Profissionais de saúde e áreas operacionais costumam trabalhar em escalas alternadas, com plantões consecutivos e pouca disponibilidade para registrar horários com precisão. Isso dificulta o acompanhamento de horas trabalhadas, horas extras e descanso, aumentando o risco de fadiga e sobrecarga.

## Público-alvo

- médicos;
- enfermeiros;
- técnicos de enfermagem;
- seguranças;
- motoristas de aplicativo;
- bombeiros.

## Objetivo do projeto

O aplicativo deve permitir:

- registrar jornadas de trabalho rapidamente;
- calcular horas extras e carga horária;
- consultar histórico de plantões;
- visualizar um indicador de fadiga;
- gerar relatórios locais em PDF;
- manter funcionamento offline com privacidade.

## Aplicativo Flutter (Unidade II)

> **Atenção:** clone o projeto numa pasta sem acentos (ex.: `C:/dev/PlantaoLegal`); o Android não compila em caminhos como `projetoplantão`.

O código está em [`app/`](./app/). Stack: **Dart + Flutter + Firebase (Authentication + Cloud Firestore)**, com **Riverpod** e **Clean Architecture**.

```powershell
cd app
flutter pub get
flutter run            # emulador/dispositivo Android
flutter run -d chrome  # prévia no navegador
flutter test           # 20 testes automatizados
```

### Telas (fiéis ao protótipo do Figma)

| Tela | O que faz |
| --- | --- |
| Login / Cadastro | E-mail e senha (Firebase Auth), recuperação de senha, profissão e vínculo inicial |
| Resumo | Bateria Humana consolidada, horas da semana/mês, alertas de conflito, painel por vínculo, plantões da semana, previsão de exaustão |
| Plantão | Novo/editar plantão em até 3 interações; duração calculada (19h→7h, vários dias); vínculo e tipo de atividade |
| Mensal | Calendário do mês, bateria média, estatísticas e histórico por semana |
| Exportar | Estatísticas mensais, PDF completo e CSV (Excel), compartilhamento no WhatsApp |
| Vínculos | CRUD de contratos (instituição, carga, limite semanal, remuneração) |

### Regras do aditivo implementadas

- N contratos por usuário; cada plantão pertence a um contrato; bateria soma todos em tempo real.
- Bateria considera duração, plantões consecutivos, descanso entre jornadas (< 11h) e plantões noturnos; fica vermelha acima de 60h.
- Detecção de sobreposição (bloqueia salvar), descanso insuficiente, jornada > 12h / > 24h, limite do vínculo e 7 dias sem folga.
- Notificação local diária às 20h enquanto a semana passar de 60h; lembrete de fim de plantão.
- Offline-first: tudo é salvo no aparelho; **fila de sincronização resiliente** (coalescência + backoff) envia ao Firestore **somente via Wi-Fi**.
- Relatórios gerados localmente; cópia no aparelho **criptografada (AES-256-GCM)**; nunca enviados ao Firebase.
- Datas guardadas como instantes UTC: cálculos corretos com horário de verão, fusos e plantões de vários dias.
- Previsão de exaustão das próximas 2 semanas (escala futura + média histórica, curva logística).

### Firebase

Projeto `app-plantao-legal` (já configurado em `app/lib/firebase_options.dart` e `app/android/app/google-services.json`). No Firebase Console é preciso:
1. **Authentication → Sign-in method → E-mail/senha: ativar.**
2. **Firestore Database: criar** e publicar as regras de [`app/firestore.rules`](./app/firestore.rules) (`firebase deploy --only firestore:rules`).

## Artefatos técnicos (Unidade II)

- [Casos de uso, diagrama de classes, modelagem Firestore, mapeamento Dart → Firestore, arquitetura e fluxo de navegação](./docs/modelagem-do-app.md)
- [Diagrama de classes (Mermaid)](./docs/diagrama-classes.mmd)
- [Escopo, EAP e sprints](./docs/escopo-e-planejamento.md)
- [Registro de uso de IA](./docs/uso-de-ia.md)
- [Slides da apresentação](https://claude.ai/artifact/CQyx2vJMRQsSHZryUqQURu) (privado: compartilhe pelo menu Share antes de divulgar)
## Principais funcionalidades

O protótipo contempla as seguintes funcionalidades:

- cadastro de plantões;
- registro de data e horários;
- cálculo da duração do plantão;
- acompanhamento de horas extras;
- consulta ao histórico;
- calendário de plantões;
- indicador de carga horária/fadiga;
- geração de relatórios;
- funcionamento offline.

---

## Protótipo

O projeto foi desenvolvido em duas etapas de prototipação:

### Baixa fidelidade

A baixa fidelidade foi utilizada para explorar a estrutura das telas, organização das informações e fluxo de navegação antes da definição visual final.

Arquivo: [`docs/Prototipo-de-baixa-fidelidade.jpeg`](./docs/Prototipo-de-baixa-fidelidade.jpeg)

### Alta fidelidade

A alta fidelidade representa a proposta final da interface, incluindo identidade visual, cores, tipografia, componentes, informações, navegação e interações.

Arquivo: [`docs/Prototipo-de-alta-fidelidade.pdf`](./docs/Prototipo-de-alta-fidelidade.pdf)

---

## Fluxo principal

O fluxo principal do aplicativo contempla:

```text
Tela Inicial
     │
     ├── Novo Plantão
     │      ├── Data
     │      ├── Horário de início
     │      ├── Horário de término
     │      └── Salvar
     │
     ├── Histórico
     │      └── Calendário / Plantões
     │
     └── Relatórios
            └── Gerar relatório
```

## Participação individual

### Unidade I

- Larissa Andrade — Liderança no projeto, definição do problema, requisitos, documentação, slides e prototipação.
- Matheus Costa — Apoio na definição e revisão das funcionalidades e suporte na prototipação, revisão da documentação.
- Gabriel Ramalho — Apoio na estrutura dos requisitos funcionais e do CRUD
- Genilson Dias — Apoio em requisitos não funcionais, privacidade, apoio nos requisitos referentes ao Github e apresentação do projeto.
- Hunald Barreto — Revisão final

### Unidade II

- **Larissa Andrade** — Coordenação da Unidade II e reestruturação do aplicativo Flutter conforme o aditivo (com apoio de IA, documentado em `docs/uso-de-ia.md`):
  - consolidação do repositório em `app/` e remoção da cópia duplicada;
  - camada de domínio: contratos/vínculos, cálculo de carga com plantões que atravessam dias e horário de verão, Bateria Humana, detecção de conflitos, previsão de exaustão e estatísticas mensais;
  - camada de dados: persistência offline-first, fila de sincronização via Wi-Fi, Firebase Auth/Firestore, relatórios PDF/CSV com cópia criptografada e notificações locais;
  - telas de login, cadastro, resumo, novo plantão, mensal, exportação e vínculos, seguindo o protótipo do Figma;
  - 20 testes automatizados; regras do Firestore; ajustes de build Android (memória do Gradle, AGP 9.1.1, Gradle 9.5.0);
  - documentação técnica (casos de uso, diagrama de classes, modelagem Firestore, fluxo de navegação, escopo/EAP/sprints, uso de IA) e slides da apresentação.
  - Evidência: commits de 29–30/11/2026 na conta `larissaandrade1560`.
- Genilson Dias — Primeira versão do app Flutter da Unidade II e configuração do projeto Firebase (`app-plantao-legal`) — commits de 27/11/2026.
- Matheus Costa — [descrever a participação na Unidade II]
- Gabriel Ramalho — [descrever a participação na Unidade II]
- Hunald Barreto — [descrever a participação na Unidade II]
## Estrutura do repositório

```text
PlantaoLegal/
│
├── README.md
├── CHANGELOG.md
├── app/
│   ├── lib/
│   │   ├── main.dart, app.dart        # inicialização (Firebase, Riverpod) e AuthGate
│   │   ├── core/                      # tema, utilitários de data (DST), criptografia
│   │   ├── domain/                    # entidades, regras (bateria, conflitos, previsão), interfaces
│   │   ├── data/                      # armazenamento local, fila de sync, Firebase, PDF/CSV, notificações
│   │   └── presentation/              # providers Riverpod, telas e widgets
│   ├── test/                          # testes de domínio, dados e widgets
│   ├── firestore.rules
│   └── pubspec.yaml
│
└── docs/
    ├── escopo-e-planejamento.md
    ├── modelagem-do-app.md
    ├── diagrama-classes.mmd
    ├── uso-de-ia.md
    ├── benchmark.md
    ├── estudo-de-caso.md
    ├── personas.md
    ├── pesquisa.md
    └── requisitos.md
```

## figma link
https://www.figma.com/design/eWMV2kegSIzYKbp38WpLS6/Prot%25C3%25B3tipo-2?node-id=0-1&p=f&t=EgHy22j4THG4Vvu1-0

## Observação

Este repositório foi ajustado para atender ao checklist da professora, incluindo requisitos mínimos, CRUD, priorização e documentação centralizada no arquivo de requisitos.
