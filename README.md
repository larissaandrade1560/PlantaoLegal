# Plantão Legal

## Visão geral

O Plantão Legal é um aplicativo acadêmico voltado para o controle de plantões, jornada de trabalho e horas extras. A proposta principal é ajudar profissionais com turnos irregulares a registrar sua carga horária de forma simples, privada e segura.

## Problema atendido

Profissionais de saúde e áreas operacionais costumam trabalhar em escalas alternadas, com plantões consecutivos e pouca disponibilidade para registrar horários com precisão. Isso dificulta o acompanhamento de horas trabalhadas, horas extras e descanso, aumentando o risco de fadiga e sobrecarga.

## Público-alvo

Na versão atual (`v0.12.0`), o aplicativo foi direcionado exclusivamente para profissionais da **Área Hospitalar**, organizados em 7 frentes de atuação:

- **Equipe médica** (clínicos, especialistas, plantonistas, residentes e direção técnica/clínica);
- **Equipe de enfermagem** (enfermeiros, técnicos e auxiliares de enfermagem);
- **Multiprofissionais da saúde** (fisioterapeutas, nutricionistas, psicólogos, farmacêuticos, biomédicos e áreas correlatas);
- **Diagnóstico e apoio terapêutico** (técnicos de radiologia, laboratório, hemoterapia, farmácia, gesso, instrumentadores e perfusionistas);
- **Atendimento e urgência** (socorristas, maqueiros, recepcionistas e atendentes de pronto-socorro);
- **Administrativo hospitalar** (gestão, RH, faturamento, TI, financeiro e arquivistas SAME);
- **Serviços gerais e apoio hospitalar** (higienização, lavanderia, cozinha/copa, manutenção, engenharia clínica, portaria/vigilância e motoristas).

> *Nota de escopo:* outros públicos externos previstos no estudo inicial (como bombeiros e motoristas de aplicativo) foram mantidos para futuras atualizações do projeto.

## Objetivo do projeto

O aplicativo deve permitir:

- registrar jornadas de trabalho rapidamente;
- calcular horas extras e carga horária;
- consultar histórico de plantões;
- visualizar um indicador de fadiga;
- gerar relatórios locais em PDF;
- manter funcionamento offline com privacidade.

## Aplicativo Flutter (v0.12.0)

O código do aplicativo está em [`app/`](./app/). Stack: **Dart + Flutter + Firebase (Authentication + Cloud Firestore)** com persistência **Offline-First** e sincronização via Wi-Fi.

```powershell
cd app
flutter pub get
flutter test           # 70 testes automatizados
flutter run -d chrome  # prévia no navegador
```

Para executar no Android (7.0+ / `minSdk 24`), inicie um emulador ou conecte um dispositivo com depuração USB e rode `flutter run` dentro de `app/`.

### Principais entregas da versão atual (`v0.12.0` — Gabriel Ramalho)

- **Escopo restrito do ADM em _Hospitais e Acessos_:** o administrador pode apenas **cadastrar hospitais** no catálogo e **denominar o RH responsável por aquele devido hospital**, sem editar, desativar ou remover contas de empregados nem promover novos ADMs ([`profile_access_page.dart`](./app/lib/screens/profile_access_page.dart)).
- **Sincronização completa de perfis do Firebase:** carregamento direto do Cloud Firestore (`usuarios` e `hospitais/principal/funcionarios`) com visualização somente leitura na aba de acessos e integração automática na **Equipe Geral** ([`user_profile_repository.dart`](./app/lib/services/user_profile_repository.dart)).
- **Adição de funcionários por e-mail do Firebase:** novo botão **Adicionar Funcionários** na tela de **Equipes**, puxando o perfil cadastrado pelo e-mail no Firebase e permitindo definir **Área Hospitalar**, **Cargo** e **Horas semanais** com criação automática do vínculo (`WorkContract`) ([`employee_management_page.dart`](./app/lib/screens/employee_management_page.dart)).
- **Catálogo oficial de _Área Hospitalar_:** remoção dos cargos antigos (incluindo *Bombeiro*) e adoção das 7 áreas hospitalares (*Equipe médica*, *Equipe de enfermagem*, *Multiprofissionais da saúde*, *Diagnóstico e apoio terapêutico*, *Atendimento e urgência*, *Administrativo* e *Serviços gerais e apoio*) com todos os seus cargos.

### Demais funcionalidades consolidadas (`v0.7.0` a `v0.11.0`)

- **Previsão de exaustão (2 semanas):** pela escala futura cadastrada e pela média das últimas 4 semanas, estima a probabilidade de passar de 60h em cada uma das próximas duas semanas ([`forecast_exhaustion.dart`](./app/lib/domain/usecases/forecast_exhaustion.dart)).
- **Relatórios locais cifrados:** cópia de cada PDF/CSV guardada com AES-256-GCM, chave no Android Keystore ([`aes_report_vault.dart`](./app/lib/data/aes_report_vault.dart)).
- **Riverpod e camadas `domain/`, `data/` e `presentation/`** nos módulos novos (as telas antigas ainda usam `setState`).

- **Bateria Humana multifator:** o percentual considera horas da semana, plantões noturnos, descanso entre jornadas (< 11h), dias consecutivos e plantões acima de 12h ([`fatigue_calculator.dart`](./app/lib/services/fatigue_calculator.dart)); 100% = descansado, 20% = exausto, vermelho acima de 60h.

- **Perfis separados (ADM, RH por hospital e Empregado):** conta padrão ADM para liberar hospitais (RH) e gerenciar acessos; isolamento de privacidade (LGPD) entre hospitais com exibição da Bateria Humana consolidada real.
- **Múltiplos vínculos / contratos:** cadastro, edição, arquivamento e exclusão de contratos com carga horária, instituição, remuneração e limite semanal; visão consolidada e individual no dashboard.
- **CRUD completo de plantões e escala recorrente:** cadastro rápido, edição, exclusão, repetição semanal por dias da semana, plantões multi-dia (até 72h), fusos horários IANA e horário de verão (DST).
- **Conflitos e segurança de jornada:** bloqueio automático de sobreposição de horários e alertas de jornadas ilegais/inseguras (interjornada < 11h, > 12h/dia, > 60h/sem, 7 dias consecutivos).
- **Notificações locais em background:** alerta diário recorrente às 20h quando a carga semanal ultrapassar 60h e lembrete no término dos plantões.
- **Relatórios locais:** geração de PDF corporativo, compartilhamento direto (WhatsApp/apps) e exportação em CSV (Excel).
- **Offline-First + fila resiliente Wi-Fi:** registros de plantões e contratos persistidos localmente com sincronização automática ao conectar no Wi-Fi e regras atualizadas em [`app/firestore.rules`](./app/firestore.rules).

## Artefatos e planejamento

- [Modelagem, casos de uso, classes e mapeamento Firestore](./docs/modelagem-do-app.md)
- [Diagrama de classes (Mermaid)](./docs/diagrama-classes.mmd)
- [Fluxograma completo do aplicativo (Mermaid)](./docs/fluxograma.mmd)
- [Escopo, EAP e planejamento de sprints](./docs/escopo-e-planejamento.md)
- [Registro de uso de IA e bibliotecas](./docs/uso-de-ia.md)
- [Declaração de uso de IA generativa (Portaria CNPq nº 2.664/2026)](./docs/declaracao-uso-ia.md)
- [Slides da apresentação da Unidade II (PDF)](./slides/Plantao-Legal-Unidade-II.pdf)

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
- Gabriel Ramalho — Apoio na estrutura dos requisitos funcionais e do CRUD.
- Genilson Dias — Apoio em requisitos não funcionais, privacidade, apoio nos requisitos referentes ao GitHub e apresentação do projeto.
- Hunald Barreto — Revisão final.

### Unidade II

- **Matheus Costa** — Evolução completa do aplicativo Flutter (`v0.7.0` a `v0.9.0`): implementação logo Figma, perfis ADM / RH por hospital (isolamento LGPD) e Empregado, múltiplos contratos/vínculos, CRUD de plantões com escala recorrente, bloqueio de conflitos e alertas de jornada, relatórios PDF/CSV com compartilhamento WhatsApp, notificações locais 20h (> 60h) e background Android, datas complexas/DST/multi-dia, fila de sincronização Offline-First (Wi-Fi), regras `firestore.rules` e 56 testes automatizados.
- Genilson Dias — Base inicial do aplicativo Flutter da Unidade II e configuração do Firebase (`app-plantao-legal`).
- **Larissa Andrade** — Coordenação da Unidade II, reestruturação do aplicativo conforme o aditivo e documentação (com apoio de IA, declarado em `docs/declaracao-uso-ia.md`):
  - consolidação do repositório em `app/` e remoção da cópia duplicada;
  - camada de domínio: contratos/vínculos, cálculo de carga com plantões que atravessam dias e horário de verão, Bateria Humana, detecção de conflitos, previsão de exaustão e estatísticas mensais;
  - camada de dados: persistência offline-first, fila de sincronização via Wi-Fi, Firebase Auth/Firestore, relatórios PDF/CSV com cópia criptografada e notificações locais;
  - telas com Riverpod (login, cadastro, resumo, novo plantão, mensal, exportação e vínculos), 20 testes automatizados, regras do Firestore e ajustes de build Android (AGP 9.1.1, Gradle 9.5.0);
  - documentação técnica (casos de uso, diagrama de classes, modelagem Firestore, escopo/EAP/sprints, uso de IA), declaração de uso de IA e slides da apresentação.
  - Evidência: commits `8a03995`, `1bf96cd`, `437a822`, `75c2568`, `6f04269`, `278328c`, `13d4011`, `ac9e562` e `608e087` (29–30/11/2026) na conta `larissaandrade1560`.
  - Nota: esse código foi substituído pela reescrita do commit `47f9d65` (01/12/2026) e permanece no histórico do Git.
  - Versões `v0.10.0` e `v0.11.0` (02/12/2026) sobre o código atual: Bateria Humana multifator, interface em português nos seletores de data/hora, previsão de exaustão para 2 semanas, relatórios locais cifrados (AES-256-GCM), Riverpod e camadas domain/data/presentation nos módulos novos, 11 testes novos (total 67), teste do app rodando e slides com as telas reais.
- **Gabriel Ramalho** — Diagrama de classes (`docs/diagrama-classes.mmd`), fluxograma completo do aplicativo (`docs/fluxograma.mmd`), apoio na modelagem e evolução da versão **`v0.12.0` (04/12/2026)**:
  - restrição da aba **Hospitais e Acessos** do ADM para permitir apenas cadastrar hospitais e denominar (ou alterar) o RH responsável por cada hospital, com atualização de `firestore.rules`;
  - sincronização completa dos perfis cadastrados no Firebase (`usuarios` e `hospitais/principal/funcionarios`) com listagem somente leitura e integração à **Equipe Geral**;
  - implementação do botão **Adicionar Funcionários** na tela de **Equipes** com busca pelo e-mail no Firebase, definição de **Área Hospitalar**, **Cargo** e **Horas semanais** e vínculo automático de contrato;
  - reestruturação completa dos cargos para o catálogo **Área Hospitalar** (7 áreas e cargos hospitalares, removendo cargos fora do escopo como *Bombeiro*) e 3 novos testes automatizados (total **70/70**).
- Hunald Barreto — Revisão e apoio na validação do projeto.

## Estrutura do repositório

```text
PlantaoLegal/
│
├── README.md
├── CHANGELOG.md
├── app/
│   ├── lib/
│   ├── test/
│   └── pubspec.yaml
│
├── slides/
│   └── Plantao-Legal-Unidade-II.pdf
│
└── docs/
    ├── escopo-e-planejamento.md
    ├── modelagem-do-app.md
    ├── uso-de-ia.md
    ├── declaracao-uso-ia.md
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
