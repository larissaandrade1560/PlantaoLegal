# Changelog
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
