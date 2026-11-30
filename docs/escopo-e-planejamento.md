# Escopo e planejamento — Unidade II

## Escopo do projeto

Aplicativo móvel Flutter/Dart (Android 7.0+), com Firebase Authentication e
Cloud Firestore, que funciona como um **diário de bordo de plantões** para
trabalhadores com múltiplos vínculos (médicos, enfermeiros, técnicos,
seguranças, motoristas, bombeiros). O app calcula a carga horária semanal e
mensal, mostra a "Bateria Humana" consolidada de todos os vínculos e alerta
quando a jornada fica insegura (acima de 60h semanais — NR-17 / OMS).

### Dentro do escopo

- Login, cadastro e recuperação de senha (Firebase Auth).
- CRUD de **contratos/vínculos** (instituição, cargo, carga horária, limite
  semanal, remuneração).
- CRUD de **plantões** vinculados a um contrato, registro em até 3 interações.
- Cálculo de duração atravessando dias, plantões de vários dias, DST e fusos.
- Bateria Humana (horas, noturnos, consecutivos, descanso) e dashboard
  consolidado + por vínculo.
- Detecção de sobreposição, descanso < 11h, jornadas > 12h / > 24h, limite
  do vínculo e 7 dias sem descanso.
- Previsão de exaustão para as próximas 2 semanas.
- Histórico mensal em calendário, estatísticas mensais.
- Relatório PDF completo e CSV (Excel), compartilháveis no WhatsApp; cópia
  local criptografada (AES-256).
- Notificação local diária às 20h acima de 60h e lembrete de fim de plantão.
- Offline-first com fila de sincronização resiliente (somente Wi-Fi).
- Riverpod + Clean Architecture; testes automatizados.

### Fora do escopo

- Versão iOS; integração com sistemas de escala de hospitais.
- Envio de relatórios para a nuvem (proibido pelo compromisso do projeto).
- Diagnóstico médico de fadiga (o indicador é informativo).

## EAP simplificada

```text
1. Plantão Legal
   1.1 Gestão e documentação
       1.1.1 Escopo, EAP e sprints
       1.1.2 README, CHANGELOG, registro de uso de IA
   1.2 Design (Unidade I)
       1.2.1 Pesquisa, personas e requisitos
       1.2.2 Protótipos de baixa e alta fidelidade (Figma)
   1.3 Modelagem (Unidade II)
       1.3.1 Casos de uso com o aditivo
       1.3.2 Diagrama de classes
       1.3.3 Modelagem Firestore e mapeamento Dart → Firestore
       1.3.4 Fluxo de navegação
   1.4 Aplicativo Flutter
       1.4.1 Domínio: entidades, bateria, conflitos, previsão, estatísticas
       1.4.2 Dados: armazenamento local, fila de sync, Firebase Auth/Firestore
       1.4.3 Apresentação: login, cadastro, resumo, plantão, mensal, exportar, vínculos
       1.4.4 Serviços: notificações locais, PDF/CSV, criptografia
   1.5 Qualidade e entrega
       1.5.1 Testes automatizados e análise estática
       1.5.2 Validação em emulador/dispositivo Android
       1.5.3 Apresentação e arguição (03/12 e 10/12)
```

## Planejamento em sprints

| Sprint | Período | Objetivo | Entregáveis / critério de aceite |
| --- | --- | --- | --- |
| 1 | 03/11 – 09/11 | Base e autenticação | Projeto Flutter, tema escuro do protótipo, Firebase configurado, login/cadastro funcionando |
| 2 | 10/11 – 16/11 | Contratos e plantões | CRUD de vínculos e plantões; cálculo 19h→7h; armazenamento local offline |
| 3 | 17/11 – 23/11 | Regras do aditivo | Bateria consolidada, conflitos/sobreposição, previsão, notificações das 20h |
| 4 | 24/11 – 30/11 | Relatórios, sync e qualidade | PDF/CSV + WhatsApp, criptografia, fila Wi-Fi, 20 testes, documentação técnica |
| 5 | 01/12 – 10/12 | Validação e apresentação | Teste em dispositivo Android, ajustes visuais finos, ensaio da arguição |

Os checkpoints semanais devem registrar no `CHANGELOG.md` o que cada
integrante entregou, com commits feitos pela própria conta do GitHub.
