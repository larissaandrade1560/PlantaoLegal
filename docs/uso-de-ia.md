# Registro de uso de IA

Este registro descreve o apoio de IA utilizado para estruturar a primeira versão Flutter a partir dos requisitos e telas fornecidos. Deve ser complementado pelo grupo com os prompts e decisões reais de cada integrante nas próximas sprints; não substitui a autoria e a revisão humana.

## Prompts úteis

- “A partir dos requisitos e do protótipo do Plantão Legal, implemente telas Flutter em modo escuro para resumo, novo plantão, histórico mensal e relatório, com navegação inferior e validação de horários.”
- “Revise o modelo Dart e o repositório offline/Firestore; mantenha os registros isolados por UID e só habilite a rede Firestore em Wi-Fi.”
- “Execute a análise estática e os testes Flutter, corrija os erros de compilação encontrados e atualize o teste de fumaça para a tela de login.”

Prompts mais eficientes forneceram o contexto do estudo de caso, critérios verificáveis, plataforma (Flutter/Dart) e limitações (offline, privacidade e Wi-Fi) em conjunto, e pediram validação do resultado.

## Erros encontrados e correções

| Problema identificado | Correção aplicada |
| --- | --- |
| O código chamava `String.toUpper()`, método inexistente em Dart, impedindo a análise/compilação | Substituição por `toUpperCase()` e nova execução de `flutter analyze` |
| O teste gerado pelo template ainda criava `MyApp`, classe removida na implementação do app | Atualização do teste para verificar os elementos da tela real de login |
| Formatação de datas em `pt_BR` exigia inicialização dos símbolos de locale | Inicialização de `pt_BR` antes de montar a aplicação |
| A primeira análise apontou campo não utilizado e parâmetros `sum` sinalizados pelo lint | Remoção do estado não utilizado e renomeação dos acumuladores |

Após as correções, `flutter analyze` concluiu sem problemas e `flutter test` passou. Isso não substitui testes de integração com Firebase nem validação em Android.

## Bibliotecas e justificativas

| Biblioteca | Uso |
| --- | --- |
| `firebase_core` | Inicialização da plataforma Firebase |
| `firebase_auth` | Autenticação por e-mail e senha |
| `cloud_firestore` | Persistência remota dos registros por usuário |
| `connectivity_plus` | Identificação do tipo de conexão para controlar a rede |
| `shared_preferences` | Cache local demonstrativo simples; não é armazenamento criptografado |
| `intl` | Formatação de datas e horários em português |
| `pdf` e `printing` | Montagem, visualização e compartilhamento explícito do relatório PDF |

## Limitações e revisão humana

Firebase não foi configurado porque as credenciais e o ID do projeto precisam ser fornecidos pelo grupo. Sem configuração, o app abre em modo demonstrativo local; não afirmar que autenticação ou sincronização remota foram validadas. A persistência em `SharedPreferences` é uma solução de protótipo, não recomendada para guardar dados sensíveis de jornada em produção. O grupo deve revisar regras de acesso Firestore, privacidade, cálculos, interface contra o Figma e comportamento offline antes da entrega final.
