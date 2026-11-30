# Changelog

## [0.7.1] - 2026-11-30 - Build Android e apresentação

Responsável: Larissa Andrade

### Corrigido

- Memória do Gradle limitada a 2 GB (antes 8 GB, que travava máquinas com 8 GB de RAM).
- Android Gradle Plugin atualizado para 9.1.1 e Gradle para 9.5.0, exigidos pelo Flutter 3.50.

### Adicionado

- Slides da apresentação da Unidade II (link no README).
- Participação individual da Unidade II no README.

### Observado

- O Android não compila em pastas com acento no caminho (ex.: `projetoplantão`): use um caminho como `C:\dev\PlantaoLegal`.
- A primeira compilação Android exige o NDK 28.2.13676358 (Android Studio → SDK Manager → SDK Tools → NDK).


## [0.7.0] - 2026-11-29 - Unidade II: aditivo, Riverpod e Clean Architecture

### Adicionado

- Arquitetura em camadas (`domain`, `data`, `presentation`, `core`) com gerência de estado Riverpod.
- CRUD de vínculos (contratos) com instituição, cargo, carga horária, limite semanal e remuneração; cada plantão pertence a um contrato.
- "Bateria Humana" consolidada de todos os vínculos, considerando duração, plantões consecutivos, descanso entre jornadas e plantões noturnos; vermelha acima de 60h.
- Detecção automática de sobreposição (bloqueia salvar), descanso < 11h, jornadas > 12h e > 24h, limite do vínculo e 7 dias sem descanso.
- Previsão de exaustão para as próximas duas semanas.
- Dashboard consolidado e por vínculo; tela de vínculos.
- Edição de plantões, plantões de vários dias e cálculo seguro contra horário de verão/fusos (instantes UTC).
- Notificação local diária às 20h enquanto a semana passar de 60h e lembrete de fim de plantão (com reagendamento após reboot).
- Relatório PDF completo, CSV para Excel, estatísticas mensais e compartilhamento no WhatsApp.
- Cópia local do relatório criptografada com AES-256-GCM (chave no Android Keystore).
- Persistência offline-first e fila de sincronização resiliente (coalescência, backoff exponencial), sincronizando somente via Wi-Fi.
- Tela de cadastro com profissão, vínculo inicial e aviso de confidencialidade; recuperação de senha.
- 20 testes automatizados (domínio, dados e widgets).
- Regras do Firestore por usuário com validação de campos.
- Documentação: casos de uso com o aditivo, diagrama de classes, modelagem Firestore e mapeamento Dart → Firestore, fluxo de navegação, escopo/EAP/sprints e registro de uso de IA.

### Alterado

- App consolidado em `app/` (removida a cópia duplicada `PlantaoLegal-main/`).
- Modelo de perfis RH/funcionário substituído pelo modelo do estudo de caso (trabalhador → contratos → plantões).
- Android: `minSdk 24` (Android 7.0) e desugaring para notificações agendadas.
- Dependências atualizadas; `printing` substituído por `share_plus`.

## [0.6.1] - Validação de acesso e cadastro

### Adicionado

- Validação de e-mail e senha antes de permitir o login.
- Tela separada de criação de conta com nome, e-mail, senha e confirmação.
- Cadastro via Firebase Authentication e perfil do usuário no Firestore quando configurados.
- Mensagem explícita quando o cadastro é tentado sem Firebase configurado.
- Testes para bloquear login vazio e validar a navegação para cadastro.

## [0.6.0] - Aplicativo Flutter

### Adicionado

- Aplicativo Flutter em `app/` com telas de resumo, plantão, histórico mensal e exportação PDF.
- Autenticação Firebase e estrutura Firestore, condicionadas à configuração do projeto da equipe.
- Cache local demonstrativo e controle da rede Firestore por conectividade Wi-Fi.
- Modelagem Mermaid de casos de uso, domínio e mapeamento Firestore.
- Documentação de escopo, EAP, sprints e registro de uso de IA.
- Prévia web no Chrome para avaliação visual sem emulador Android.

### Corrigido

- Erros de análise Dart na implementação inicial e teste de template desatualizado.
- Inicialização de locale português usada na formatação de datas.

### Verificação

- `flutter analyze` sem problemas.
- `flutter test` aprovado.
- A integração remota Firebase ainda requer credenciais e validação pelo grupo.

## [0.5.0] - Atividade 04: prototipação

### Adicionado
- Representação das cinco telas principais do aplicativo:
 - Resumo;
 - Novo Plantão;
 - Histórico Mensal;
 - Relatório;
 - Exportação concluída.
- Navegação inferior com acesso às áreas Resumo, Plantão, Mensal e Exportar.
- Fluxo principal de cadastro, consulta e exportação de plantões.
- Identidade visual em modo escuro.
- Paleta de cores para ações, alertas, confirmações e informações secundárias.
- Tipografia e hierarquia visual.
- Cards de resumo da jornada.
- Indicador visual de carga semanal.
- Calendário de plantões.
- Formulário para cadastro de plantão.
- Tela de consolidação dos dados mensais.
- Estado visual de relatório gerado e exportado.
- Link público do protótipo no Figma.
- Visão geral da arquitetura do aplicativo.
- Seção de evolução entre baixa e alta fidelidade no README.

### Ajustado 

- README atualizado para a Atividade 04.
- Organização das funcionalidades conforme as telas do protótipo.
- Descrição do fluxo principal do aplicativo.
- Descrição das decisões de UI/UX.
- Estrutura do repositório atualizada.
- Responsabilidades individuais atualizadas.
- Melhor alinhamento entre protótipos, requisitos, personas e estudo de caso.
- Organização visual das informações.
- Padronização dos componentes e da navegação.
- Separação entre o protótipo estrutural e a proposta visual final.
- Revisão dos textos exibidos nas telas.
- Inclusão de observação sobre o caráter informativo do indicador de carga e fadiga.

### Documentado 

- Justificativa da paleta de cores.
- Justificativa da tipografia.
- Organização das informações.
- Estrutura de navegação.
- Componentes de interface.
- Decisões de acessibilidade.
- Decisões relacionadas ao contexto de uso.
- Arquitetura proposta para o sistema.
- Processamento e armazenamento local dos dados.

---

## [0.4.0] - Atividade 03: requisitos, CRUD e priorização

### Adicionado

- Documento principal de requisitos em `docs/requisitos.md`.
- Estrutura com 8 funcionalidades principais, 12 requisitos funcionais e 6 não funcionais.
- Seção de CRUD com criação, consulta, atualização e exclusão das informações relevantes.
- Priorização das funcionalidades em essenciais, importantes e secundárias.
- Arquivo de apresentação em PDF em `docs/apresentacaoRequisitos.pdf`.
- Atualização do README com responsabilidades individuais e documentação entregue.

### Ajustado

- Alinhamento do conteúdo ao problema, à pesquisa e às personas.
- Organização do documento para atender ao checklist da professora.
- Revisão final do escopo para evitar itens fora do solicitado.

## [0.3.0] - Reorganização do escopo

### Ajustado

- Mantém foco na Atividade 03.
- Eliminação de materiais fora do escopo solicitado.
- Organização do repositório para a entrega final da disciplina.

## [0.2.0] - Pesquisa e estudo de caso

### Adicionado

- Pesquisa sobre jornadas extensas, fadiga e burnout.
- Benchmark e personas.
- Documentação de contexto do projeto.

## [0.1.0] - Versão inicial

### Adicionado

- Criação do repositório.
- Estrutura inicial do projeto e documentação inicial.
