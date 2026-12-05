# Changelog

## [0.12.0] - 2026-12-04 - Gestão hospitalar do ADM, perfis do Firebase, adição de funcionários por e-mail e Área Hospitalar (Gabriel Ramalho)

> **Responsável pela entrega:** Gabriel Ramalho

### Adicionado

- **Cadastro de hospitais e denominação exclusiva de RH no ADM** ([profile_access_page.dart](app/lib/screens/profile_access_page.dart), [hospital_directory_repository.dart](app/lib/services/hospital_directory_repository.dart), [user_profile_repository.dart](app/lib/services/user_profile_repository.dart)):
  - Fluxo dedicado **Cadastrar hospital** com validação de nome duplicado e persistência local/nuvem (`hospitais_catalogo`), permitindo que hospitais cadastrados fiquem disponíveis mesmo antes da definição de RH (`AGUARDANDO RH` / `RH DEFINIDO`).
  - Fluxo dedicado **Denominar RH** / **Alterar RH** por hospital: associa uma conta cadastrada não-ADM àquele hospital específico e reverte automaticamente o RH anterior para conta pessoal em caso de substituição.
- **Sincronização direta de todos os perfis do Firebase** (`UserProfileRepository.syncFromFirebase` e `findByEmailInFirebase`):
  - Consulta direta ao servidor do Cloud Firestore (`Source.server` com fallback para cache) unindo as coleções `usuarios` e `hospitais/principal/funcionarios`, com parsing tolerante e diagnóstico visível em caso de restrição nas regras.
  - Botão **Firebase** e lista somente leitura **Perfis cadastrados no Firebase** na aba **Hospitais e Acessos**, além de sincronização automática dos perfis pessoais na aba **Equipe Geral** ([main.dart](app/lib/main.dart)).
- **Botão _Adicionar Funcionários_ na tela de Equipes** ([employee_management_page.dart](app/lib/screens/employee_management_page.dart)):
  - Permite buscar o perfil do funcionário pelo **e-mail cadastrado no Firebase**, bloquear contas ADM/RH/desativadas e definir **Área Hospitalar**, **Cargo** e **Horas semanais**.
  - Salva o funcionário pelo UID real do Firebase e cria/atualiza automaticamente o vínculo (`WorkContract`) com o hospital, cargo e limite semanal definidos.
- **3 novos testes automatizados** em [adm_hospital_access_test.dart](app/test/adm_hospital_access_test.dart) cobrindo cadastro de hospital, denominação/troca de RH, restrição de permissões do ADM e adição de funcionários por e-mail (total **70/70**).

### Alterado

- **Restrição do escopo do ADM na aba _Hospitais e Acessos_**: o ADM agora pode apenas cadastrar hospitais e denominar o RH de cada hospital; removidos controles para criar novos ADMs, editar/desativar contas de empregados ou remover contas. Regras de segurança atualizadas em [firestore.rules](app/firestore.rules).
- **Novo catálogo _Área Hospitalar_**: removidos os cargos antigos (incluindo *Bombeiro*) e substituídos por 7 áreas hospitalares e seus respectivos cargos:
  - *Equipe médica* (Médico clínico geral, Médico especialista, Médico plantonista, Médico residente, Diretor clínico, Diretor técnico);
  - *Equipe de enfermagem* (Enfermeiro, Enfermeiro chefe / coordenador de enfermagem, Enfermeiro assistencial, Enfermeiro obstetra, Técnico de enfermagem, Auxiliar de enfermagem);
  - *Multiprofissionais da saúde* (Fisioterapeuta, Nutricionista, Psicólogo, Assistente social, Fonoaudiólogo, Terapeuta ocupacional, Farmacêutico, Biomédico, Bioquímico, Dentista / cirurgião-dentista bucomaxilofacial, Educador físico);
  - *Diagnóstico e apoio terapêutico* (Técnico em radiologia, Técnico em laboratório / análises clínicas, Técnico em hemoterapia, Técnico em nutrição e dietética, Técnico em farmácia, Técnico em gesso (ortopédico), Instrumentador cirúrgico, Perfusionista);
  - *Atendimento e urgência* (Socorrista / condutor de ambulância, Maqueiro, Recepcionista, Atendente de pronto-socorro);
  - *Administrativo* (Diretor geral / superintendente, Gerente administrativo, Analista de recursos humanos, Auxiliar administrativo, Faturista / auditor de contas médicas, Secretário(a) / telefonista, Analista de TI / técnico de informática, Contador / auxiliar financeiro, Arquivista (SAME – Serviço de Arquivo Médico e Estatística));
  - *Serviços gerais e apoio* (Auxiliar de limpeza / higienização, Auxiliar de lavanderia, Cozinheiro / copeiro, Auxiliar de manutenção, Eletricista / técnico de engenharia clínica, Porteiro / vigilante, Motorista).

### Verificação

- Executado em 04/12/2026 com Flutter 3.50.1: `flutter analyze --no-fatal-infos` sem erros nem avisos e `flutter test` com **70/70** testes aprovados.

## [0.11.0] - Previsão de exaustão, relatórios cifrados, Riverpod e camadas de domínio/dados

### Adicionado

- **Previsão de exaustão para as próximas 2 semanas** (aditivo): caso de uso [forecast_exhaustion.dart](app/lib/domain/usecases/forecast_exhaustion.dart). Para cada janela de 7 dias a partir de hoje, soma as horas da escala já cadastrada e o desgaste extra (mesmo cálculo da Bateria Humana), acrescenta 80% do que falta para chegar à carga média das últimas 4 semanas e converte a carga projetada em probabilidade de passar de 60h (curva logística: 60h = 50%, 70h ≈ 88%). Card "Previsão de exaustão · 2 semanas" no Resumo, com risco baixo, moderado ou alto.
- **Criptografia dos relatórios locais** (aditivo): [aes_report_vault.dart](app/lib/data/aes_report_vault.dart). Toda vez que um PDF ou CSV é gerado, compartilhado ou exportado, uma cópia é guardada no aparelho cifrada com **AES-256-GCM** (nonce aleatório por relatório, MAC contra adulteração). A chave fica no armazenamento seguro do sistema (`flutter_secure_storage`: Android Keystore). Guarda os 12 relatórios mais recentes.
- **Riverpod** (`flutter_riverpod`): `ProviderScope` na raiz do app e providers em [app_providers.dart](app/lib/presentation/providers/app_providers.dart) para a previsão (recalculada quando os plantões mudam), o relógio, o cofre de relatórios e a chave. O card de previsão é um `ConsumerWidget`.
- **Camadas de Clean Architecture para os módulos novos**: `lib/domain/` (entidades, caso de uso e contrato `ReportVault`), `lib/data/` (implementação AES) e `lib/presentation/` (providers e widget).
- 7 testes automatizados novos em [forecast_and_vault_test.dart](app/test/forecast_and_vault_test.dart) (total **67/67**).

### Limitações

- As telas antigas (`main.dart`) continuam com `setState`; a migração para Riverpod e para as camadas foi feita nos módulos novos (previsão e relatórios cifrados), não no app inteiro.

### Verificação

- `flutter test`: **67/67** aprovados; `flutter analyze`: sem erros (apenas infos de depreciação do `material.dart`).

## [0.10.0] - Bateria Humana multifator e interface em português

### Adicionado

- **Bateria Humana que não depende só das horas** (aditivo da Unidade II): novo [fatigue_calculator.dart](app/lib/services/fatigue_calculator.dart). O percentual passa a usar a carga equivalente = horas da semana + desgaste extra:
  - plantões noturnos: +0,5h por hora entre 22h e 5h (CLT art. 73);
  - descanso entre jornadas: + as horas que faltaram para 11h (CLT art. 66);
  - plantões consecutivos: +4h por dia a partir do 6º dia seguido (CLT art. 67);
  - duração do plantão: +0,5h por hora acima de 12h.
- Linha "Desgaste extra" no card da bateria do Resumo, explicando quanto cada fator pesou.
- O desgaste extra entra também na bateria média da visualização mensal e no status da bateria do PDF e do CSV.
- 4 testes automatizados novos em [fatigue_test.dart](app/test/fatigue_test.dart) (total **60/60**).

### Corrigido

- Seletores de data e hora em português (`flutter_localizations`, locale `pt_BR`); antes apareciam "Select time", "Cancel" e "OK".
- A bateria do mês na aba Mensal agora diz que é a "média semanal do mês", para não ser confundida com a bateria da semana atual do Resumo.
- Mensagem "Excedeu 0h do limite" não aparece mais quando o risco vem do desgaste extra e não das horas.

### Verificação

- Executado em 02/12/2026 com Flutter 3.50.1: `flutter test` **60/60** aprovados; `flutter analyze` sem erros (8 infos de depreciação do `material.dart`, introduzida no Flutter 3.47).
- Testado rodando (versão web): cadastro, login, plantão 19h→7h (12h, 7h noturnas), alerta de jornada sem intervalo e calendário mensal.

## [0.9.1] - Declaração de uso de IA, participação individual e slides (somente documentação)

### Adicionado

- [`docs/declaracao-uso-ia.md`](docs/declaracao-uso-ia.md): declaração de uso de IA generativa no formato da Portaria CNPq nº 2.664/2026 (ferramenta e versão, etapa e finalidade por integrante).
- Links da declaração e dos slides da Unidade II no README.

### Corrigido

- `docs/uso-de-ia.md`: restaurado o registro detalhado (prompts e 12 erros da IA com correções) e atualizada a lista de bibliotecas conforme o `pubspec.yaml` atual.
- README: restaurada a participação individual de Larissa Andrade na Unidade II, com os commits como evidência.
- `docs/modelagem-do-app.md`: removida a frase que dizia que edição de registros e alertas agendados não estavam implementados.

### Registro

A reescrita de 01/12/2026 (commit `47f9d65`) substituiu a reestruturação de 29/11, e com ela saíram itens que o aditivo exige: gerência de estado com Riverpod, separação em camadas (Clean Architecture), criptografia dos relatórios locais e previsão de exaustão para as próximas 2 semanas. O código anterior continua no histórico do Git.

### Verificação

- Executado em 02/12/2026 com Flutter 3.50.1 (stable): `flutter analyze` sem erros nem avisos (7 infos de depreciação do `material.dart`, introduzida no Flutter 3.47) e `flutter test` com **56/56** testes aprovados.

## [0.9.0] - Compartilhamento de PDF, notificações diárias (>60h), datas complexas/DST e fila resiliente Offline-First

### Adicionado

- **Compartilhamento direto do relatório PDF (WhatsApp / apps):** novo botão **COMPARTILHAR PDF (WHATSAPP)** na aba **Relatório** ([main.dart](app/lib/main.dart)) utilizando `Printing.sharePdf(...)`, preservando integralmente o design do PDF gerado em [report_export_service.dart](app/lib/services/report_export_service.dart).
- **Notificações locais recorrentes e configuração nativa Android em background:**
  - Novo serviço [notification_service.dart](app/lib/services/notification_service.dart) integrado a `flutter_local_notifications` e `timezone`.
  - Agendamento automático de alerta diário às **20:00** sempre que a carga semanal consolidada ultrapassar **60h**, com cancelamento automático assim que a carga voltar para **≤ 60h** (ou ao desconectar).
  - Lembretes locais no término de plantões futuros/em andamento e indicador visual na tela inicial quando o alerta diário estiver ativo.
  - Permissões (`POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `SCHEDULE_EXACT_ALARM`, `VIBRATE`), receivers de agendamento/boot no [AndroidManifest.xml](app/android/app/src/main/AndroidManifest.xml), `minSdk >= 24` (Android 7.0+) e `coreLibraryDesugaring` no [build.gradle.kts](app/android/app/build.gradle.kts).
- **Datas complexas, plantões multi-dia, fusos horários IANA e horário de verão (DST):**
  - Novo motor [shift_time_calculator.dart](app/lib/services/shift_time_calculator.dart) com conversão para UTC via base IANA (`timezone`), tratando sem erro dias de 23h/25h em transições de horário de verão (DST), intervalos após a meia-noite e plantões atravessando vários dias consecutivos (até 72h).
  - Campo opcional `timeZoneId` em [plantao.dart](app/lib/models/plantao.dart) (100% retrocompatível), cálculo noturno ajustado em [night_hours_calculator.dart](app/lib/services/night_hours_calculator.dart) e comparação em UTC real em [schedule_validation_service.dart](app/lib/services/schedule_validation_service.dart) para conflitos e descanso interjornada `< 11h` entre fusos diferentes.
  - Barra recolhível **Múltiplos dias & Fuso** (`Auto`, `+1 dia`, `+2 dias`, `+3 dias` e seletor de fuso IANA) em `AddPlantaoPage`, mantendo o fluxo rápido do cadastro diário.
- **Persistência Offline-First, fila de sincronização resiliente (Wi-Fi) e contratos no Firestore:**
  - Novo serviço [sync_queue_service.dart](app/lib/services/sync_queue_service.dart) com fila persistente local, deduplicação por registro, contagem de tentativas/erros e drenagem automática somente quando conectado ao Wi-Fi.
  - Integração Offline-First em [plantao_repository.dart](app/lib/services/plantao_repository.dart) e [contract_repository.dart](app/lib/services/contract_repository.dart) (incluindo sincronização da coleção `hospitais/principal/contratos` no Firestore) e indicador discreto de pendências na UI.
  - Regras de segurança atualizadas em [firestore.rules](app/firestore.rules) com suporte a perfil **ADM**, CRUD de contratos pelo próprio empregado e edição/arquivamento dos próprios plantões.

### Verificação

- `flutter analyze`: 0 novos avisos/erros.
- `flutter test`: **56/56** testes automatizados aprovados (8 novos testes cobrindo compartilhamento de PDF, notificação diária 20h > 60h e cancelamento, lembrete de fim de plantão, DST entrada/saída, plantões multi-dia, conflito entre fusos diferentes e fila resiliente Offline-First).

## [0.8.4] - Correção de conta RH na Equipe e melhorias da revisão completa

### Corrigido

- **Conta RH/ADM não aparece mais como funcionário na Equipe:** ao promover uma conta para **RH** ou **ADM** (ou removê-la no painel ADM), o sistema agora limpa automaticamente o registro antigo de funcionário e contrato órfão (`EmployeeRepository.removeLocal` e `ContractRepository.deleteByEmployee`), além de filtrar contas RH/ADM tanto no painel do hospital quanto na visão global do ADM.
- **Proteção contra sobrescrita de edições locais (`PlantaoRepository` e `EmployeeRepository`):** quando uma edição local ainda não puder ser gravada no Firestore devido às regras remotas, o recarregamento não volta mais para a versão antiga da nuvem.
- **Alertas de interjornada no painel do RH com dados consolidados (LGPD):** cards de plantões da semana no painel do RH agora sinalizam interjornada < 11h considerando o histórico consolidado do trabalhador, sem expor nomes ou detalhes de outros hospitais.

### Melhorado

- **Sincronização automática do cargo ao trocar de contrato no Novo Plantão:** trocar o hospital/trabalho no seletor atualiza automaticamente a atividade para o cargo daquele contrato e exibe um destaque visual quando o cargo for personalizado (fora dos 6 atalhos fixos, ex.: `Atendente`, `Porteiro`).
- **Filtro de dia mais claro na aba Mensal:** ao tocar em um dia do calendário, exibe a faixa `Filtrando dia dd/MM/yyyy` com botão rápido **Ver mês inteiro**.
- **Atalho Enter no Login:** pressionar Enter no campo de senha aciona o login diretamente.
- 4 novos testes automatizados (total **48/48**).

## [0.8.3] - Edição de plantões existentes (CRUD completo)

### Adicionado

- Botão **Editar plantão** (`Icons.edit_outlined`) nos cards de plantão das abas **Resumo** e **Mensal** (para Empregado e RH), abrindo a tela **Editar plantão** pré-preenchida com data, horários, intervalo, atividade e contrato.
- Validação de conflitos e alertas durante a edição ignorando o próprio plantão editado (`editingRecord.id`), mas bloqueando sobreposição com outros plantões.
- 2 novos testes automatizados (total **44/44**) cobrindo edição de plantão sem falso conflito e fluxo completo a partir da aba Mensal.

## [0.8.2] - Escala recorrente por dias da semana no cadastro de plantões

### Adicionado

- Seletor **`Dia único` | `Repetir na semana`** na tela **Novo Plantão** ([main.dart](app/lib/main.dart)), permitindo marcar dias da semana (`Seg` a `Dom`) e repetir por **1 semana**, **2 semanas** ou **1 mês (4 semanas)** de uma só vez.
- Validação em lote de conflitos de escala e alertas de jornada ilegal/insegura para todas as datas geradas antes de salvar.
- 2 novos testes automatizados (total **42/42**) cobrindo lançamento recorrente mensal e bloqueio em lote quando qualquer data futura conflita.

## [0.8.1] - Recuperação de senha, simplificação de Meus Trabalhos e remoção de contas no ADM

### Adicionado

- Fluxo **Esqueci minha senha** na tela de **Login** integrado ao `sendPasswordResetEmail` do Firebase Authentication.
- Opção **Remover conta da lista do app** dentro do gerenciamento de conta do **ADM**, ocultando contas antigas e removendo-as do catálogo de hospitais.

### Ajustado

- Removido o botão `+ Lançar plantão` de dentro de **Meus Trabalhos** e aprimorado o texto explicativo para deixar mais clara a diferença entre contratos fixos (**Meus Trabalhos**) e turnos diários (aba **Plantão**).

## [0.8.0] - Perfil ADM padrão, múltiplos hospitais (RH) com privacidade e seleção oficial de hospitais

### Adicionado

- **Perfil ADM padrão (`adm@gmail.com`)** com painel dedicado (`AdmDashboardPage`) e tela exclusiva **Hospitais e Acessos**, responsável por liberar contas como **RH** definindo o **Nome do Hospital** e gerenciar/desativar contas.
- **Catálogo de hospitais (`hospital_directory_repository.dart`)**: hospitais liberados pelo ADM como RH aparecem automaticamente no seletor de **Hospital / Local** tanto na tela **Criar conta** quanto em **Meus Trabalhos**, mantendo a opção **Outro local (avulso)**.
- **Isolamento e privacidade entre hospitais (LGPD):** cada conta RH visualiza apenas os funcionários, plantões, calendário e relatórios do seu próprio hospital — mas continua vendo a **Bateria Humana consolidada real** do trabalhador (indicando horas externas de forma anônima, sem revelar outros hospitais).
- Testes automatizados ampliados para **37/37** cobrindo ADM, promoção para RH/Hospital, isolamento multi-hospital com bateria consolidada e seleção de hospital nos contratos.

### Ajustado

- Removida a `Área de atuação` fixa da tela **Conta** e do **Cadastro**, pois o mesmo empregado pode exercer funções diferentes em cada hospital/trabalho.
- Menu lateral (`☰`) do **RH** simplificado para **Conta**, **Equipe** e **Desconectar** (a gestão global de **Hospitais e Acessos** passou a ser exclusiva do **ADM**).

## [0.7.1] - Correções de fluxo do plantão, exclusão de trabalhos, PDF profissional e Excel (CSV)

### Adicionado

- Botão **Excluir** permanente (com confirmação) para trabalhos/contratos em **Meus Trabalhos**, além de Editar e Arquivar.
- Exportação de relatório em **Excel (CSV)** (`report_export_service.dart` + `csv_exporter.dart`) com codificação UTF-8 BOM e separador `;` para abrir corretamente no Excel em português.

### Ajustado

- Layout do **Relatório PDF** redesenhado com cabeçalho escuro corporativo, 4 cards de indicadores, selo colorido da Bateria Humana/NR-17, colunas calibradas sem quebra no meio das palavras e numeração de páginas.
- Formulário **Novo Plantão** agora exibe horários em formato brasileiro **24h** (`12:00` / `18:00`) e redireciona automaticamente para o **Resumo** ao salvar com confirmação em destaque.

### Corrigido

- Falso aviso de conflito exibido imediatamente após salvar um plantão porque o formulário permanecia parado na mesma data/horário recém-gravados.
- Botão **Remover plantão** do empregado na aba **Mensal**, que falhava por verificação restrita ao RH, além de persistir exclusões locais para não reaparecerem ao recarregar.
- Caracteres inválidos (`☒`) no PDF causados por símbolos Unicode (`•`, `—`, `–`, `→`) não suportados pela fonte Helvetica padrão.

## [0.7.0] - Separação Empregado/RH, múltiplos contratos, conflitos e alertas de jornada

### Adicionado

- Menu lateral no canto superior direito (`☰`) separado por perfil:
  - Empregado: **Conta**, **Meus Trabalhos** e **Desconectar**;
  - RH: **Conta**, **Equipe**, **Acessos** e **Desconectar**.
- Nova tela **Minha Conta** (`AccountPage`) com dados do perfil, status ativo e vínculos.
- Suporte a **múltiplos trabalhos/contratos** (`WorkContract`, `ContractRepository` e `ContractsPage`) com instituição, cargo, duração padrão, limite semanal e remuneração opcional; cada plantão pertence a um único contrato e a **Bateria Humana** consolida as horas de todos os contratos em tempo real.
- Visão **consolidada e individual por vínculo** no Resumo (mantendo a Bateria Humana sempre consolidada) e filtro por trabalho na Visão Mensal.
- Ícone visual de **Bateria Humana** por funcionário na aba **Equipe** do RH (`EmployeeBatteryBadge`), com indicador de carga semanal, nível de fadiga e detalhamento no perfil.
- Motor automático de validação de escalas (`schedule_validation_service.dart`):
  - **Bloqueio de conflitos/sobreposições** de horários entre plantões no mesmo dia, atravessando a madrugada ou entre contratos diferentes, com banner em tempo real e diálogo explicativo ao tentar salvar;
  - **Identificação automática de jornadas ilegais ou inseguras** (carga > 60h/semana NR-17/OMS, descanso interjornada < 11h Art. 66 CLT, plantão > 6h sem intervalo Art. 71 CLT, jornada contínua efetiva > 12h, 7+ dias consecutivos sem folga Art. 67 CLT e excesso do limite do contrato), exibida para Empregado e RH.
- Cadastro autônomo de novos usuários com área de atuação, cargo e escala, liberando entrada imediata na interface de Empregado enquanto o RH atua em modo de monitoramento.
- Suporte ao cadastro de **datas futuras** no formulário de plantão (alinhado ao requisito de escala futura).
- Exclusão de plantão com diálogo de confirmação na Visão Mensal também para o Empregado.
- Coluna **Trabalho** e resumo por contrato no **Relatório PDF** mensal.
- Suite ampliada para **29 testes automatizados** cobrindo separação de interfaces, múltiplos contratos, bateria na Equipe RH, detecção/bloqueio de conflitos, alertas de jornada, conta e remoção de plantão.

### Ajustado

- Identidade visual alinhada ao protótipo de alta fidelidade no Figma (tema escuro `#0B0F14` / `#141920`, azul calmo `#589CFF`, âmbar moderado `#D9A63B` e alerta vermelho `#E5484D` acima de 60h para contraste em uso noturno hospitalar), incluindo padronização das telas de **Acessos**, **Equipe** e **Relatório**.
- Persistência offline-first reforcada para plantões, funcionários e contratos em `SharedPreferences` com fallback seguro caso o Firestore não esteja sincronizado.

### Corrigido

- Erro de `Target ID already exists` no Firestore Web ao inicializar listener de conectividade junto com o carregamento do perfil.
- Status exibido como `Pendente` em `Conta` para usuários com cadastro autônomo ativo.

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
