# Escopo e planejamento

## Escopo da versão acadêmica

Implementar um aplicativo Flutter/Dart em modo escuro para registrar plantões e consultar carga horária, com navegação principal inspirada nas cinco telas do protótipo: resumo, novo plantão, calendário/histórico mensal, exportação e confirmação de relatório. O app oferece login/cadastro Firebase quando configurado, persistência local demonstrativa, cálculo de duração e horas extras, histórico mensal e geração local de PDF.

### Dentro do escopo

- Login e criação de conta por e-mail/senha com Firebase Authentication, quando as credenciais do projeto forem configuradas.
- Registro local de data e horários, cálculo automático de duração e excedente de uma jornada regular selecionável.
- Validação de data futura, horários iguais e jornada acima de 24 horas.
- Consulta do resumo e histórico mensal, exclusão de registro e geração de relatório PDF sob ação explícita.
- Restrição da rede do Firestore a Wi-Fi e apresentação do estado de conexão.

### Fora do escopo ou pendente

- Integração Firebase operacional: o repositório não contém `google-services.json`, opções FlutterFire nem identificador do projeto.
- Edição de plantão, alertas locais agendados e fila própria com indicação/retentativa de pendências.
- Criptografia dos registros locais e sincronização testada em dispositivos reais.
- O preview web serve para validar interface; não substitui testes Android nem configuração Firebase.

## EAP simplificada

```text
1. Plantão Legal
   1.1 Produto e UX
       1.1.1 Requisitos, protótipos e fluxo
       1.1.2 Telas de login, resumo, plantão, mensal e relatório
   1.2 Aplicativo Flutter
       1.2.1 Modelo Plantao e validações
       1.2.2 Navegação e CRUD disponível
       1.2.3 Exportação PDF
   1.3 Dados e serviços
       1.3.1 Autenticação Firebase
       1.3.2 Firestore por usuário e sincronização Wi-Fi
       1.3.3 Persistência offline local
   1.4 Qualidade e entrega
       1.4.1 Testes, análise estática e validação Android
       1.4.2 Diagramas, README e registro de IA
       1.4.3 Revisão, commits e publicação
```

## Planejamento sugerido de sprints

| Sprint | Objetivo | Entregáveis e critérios de aceite |
| --- | --- | --- |
| 1 — Base e autenticação | Criar app Flutter, tema e acesso | App inicia; login/cadastro validados com projeto Firebase da equipe; navegação após autenticação |
| 2 — Jornada | Implementar registro e resumo | Criar, consultar, calcular horas e validar horários; persistência local disponível offline |
| 3 — Histórico e relatório | Completar consultas e exportação | Navegar por mês, remover registro e gerar PDF local com os plantões do período |
| 4 — Integração e qualidade | Integrar Firebase e revisar entrega | Sincronização limitada a Wi-Fi testada; testes/análise sem erros; diagramas e documentação atualizados |

O planejamento é uma proposta para o grupo ajustar nos checkpoints. O código atual cobre parte dos objetivos; os itens marcados como pendentes precisam ser concluídos e testados com a configuração Firebase e dispositivos do grupo.
