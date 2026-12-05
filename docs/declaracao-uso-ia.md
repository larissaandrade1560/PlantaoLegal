# Declaração de uso de Inteligência Artificial generativa

Declaração feita conforme a Portaria CNPq nº 2.664/2026, exigida na entrega do
Projeto – Unidade II (Programação para Dispositivos Móveis).

**O grupo utilizou ferramentas de IA generativa neste trabalho.** O uso foi de
apoio: todo conteúdo gerado foi lido, revisado, executado e testado pelos
integrantes antes de entrar no repositório. Os integrantes respondem pela
autoria e pelo conteúdo final.

## Ferramentas, etapas e finalidades

| Integrante | (i) Ferramenta e versão/modelo | (ii) Etapa do trabalho | (iii) Finalidade específica |
| --- | --- | --- | --- |
| Larissa Andrade | Claude (Anthropic), pelo Claude Code e pelo claude.ai — modelo Claude Opus | Implementação da reestruturação do app (29–30/11/2026) | Gerar e revisar código Flutter das camadas de domínio, dados e telas com Riverpod; escrever testes automatizados; corrigir erros apontados por `flutter analyze` e `flutter test` |
| Larissa Andrade | Claude (Anthropic), pelo claude.ai — modelo Claude Opus | Documentação técnica (29–30/11 e 02/12/2026) | Organizar e revisar a redação de README, CHANGELOG, modelagem, escopo/EAP e registro de uso de IA |
| Larissa Andrade | Claude (Anthropic), pelo claude.ai — modelo Claude Opus | Slides da apresentação (30/11 e 02/12/2026) | Estruturar o roteiro e o layout dos slides a partir do código e dos documentos do grupo |
| Larissa Andrade | Claude Code — modelo Claude Opus 5.5 | Ajustes finais e verificação (02/12/2026) | Implementar a Bateria Humana multifator, a tradução dos seletores, a previsão de exaustão, a criptografia dos relatórios e os providers Riverpod; escrever 11 testes; executar `flutter analyze`, `flutter test` e o app, e conferir se a documentação descreve o código entregue |
| Genilson Dias | GitHub Copilot (GitHub/Microsoft) — versão/modelo a confirmar pelo integrante | Primeira versão do app Flutter (Unidade II, 27/11/2026) | Apoio na escrita do código da base inicial do app e da integração com o Firebase |
| Matheus Costa | Google Antigravity — modelo Gemini 4 Neon Extra High | Evolução do app (`v0.7.0` a `v0.9.0`, commits de 01/12/2026) | Apoio na implementação das telas e serviços do app (perfis ADM/RH, contratos, plantões, notificações, PDF/CSV, fila offline), nos testes automatizados e no CHANGELOG |
| Gabriel Ramalho | GitHub Copilot no Visual Studio Code (VS Code) | Diagrama de classes, fluxograma e evolução da versão `v0.12.0` (03–04/12/2026) | Apoio na implementação da gestão hospitalar do ADM, sincronização de perfis do Firebase, adição de funcionários por e-mail, catálogo de Área Hospitalar, testes automatizados e atualização do README/CHANGELOG |
| Hunald Barreto | *a declarar por Hunald Barreto (ou "não utilizou")* | Revisão e validação | — |

## O que a IA não fez

- Não gerou fontes, referências bibliográficas, dados de pesquisa ou entrevistas.
- Não gerou resultados de testes: os números citados (testes aprovados,
  avisos do analisador) vêm da execução real dos comandos.
- Não definiu os requisitos: eles vêm do estudo de caso e do aditivo da
  Unidade II, e as decisões de escopo foram do grupo.

## Registro detalhado

Os prompts mais eficientes, os erros cometidos pela IA e as correções feitas
estão em [`uso-de-ia.md`](./uso-de-ia.md).
