# B2 — Reconciliação V1, equivalência V2.1 e dois tenants sintéticos

Data: 2026-11-09. **Escopo exclusivamente local/sandbox.**
Branch: `release/b2-integration-20261109`. HEAD de partida: `ec0ea27f518788ce4efa76198ece25d7e8bc1724`.

## Objetivo e critérios

1. Reproduzir a falha histórica Prisma `P3018` na migração `20261031100000_add_inbound_event_message_id`.
2. Provar backup e restauração de dados inteiramente sintéticos ANTES da reconciliação.
3. Confirmar checksum da migração falhada e presença exata de coluna, índice e FK já existentes; reconciliar o ledger **somente** em banco recém-criado pelo ensaio.
4. Aplicar a cadeia V1 completa, repetir deploy sem novas migrações e comparar o esquema físico com o modelo Prisma canônico V2.1.
5. Criar dois usuários, dois tenants, memberships, sessões, contatos e mensagens sintéticas; verificar acesso cruzado negativo em consultas com escopo de tenant.
6. Desligar o MySQL de ensaio, preservar evidências privadas e não alterar os bancos existentes.

## Inventário imutável anterior à execução

- 15 worktrees; **8 hashes brutos de histórico V1**, normalizados para **5 históricos por conteúdo LF/CRLF**.
- Grupos normalizados: 5 migrações (4 worktrees), 12 (2), 13 (2), 14 (5), 15 (2).
- As migrações compartilhadas não têm diferenças semânticas de SQL observadas: só normalização LF/CRLF; diferentes worktrees deixam de conter sufixos mais recentes.
- Relatório JSON privado: `%LOCALAPPDATA%\ConectaFlow\B2\v1-lineages-20261109.json`.
- Identificação formal do release denominado `B1` continua **BLOCKED**; não inferir a identidade a partir de nomes de branch.

## Resultado do ensaio real isolado

Ferramenta: MySQL 8.0.40 instalado em Windows, datadir exclusivo, porta de teste `43309`, autenticação root temporária aleatória não persistida em arquivos nem logs do Git.

| Gate e prova | Estado | Evidência |
| --- | --- | --- |
| Instância MySQL criada e identificada por PID/datadir | **VERIFIED** | porta local e caminho exclusivo do sandbox |
| V1 inicial em banco novo | **VERIFIED** | 5 migrações; ledger 5/5 |
| Backup `mysqldump` + restore em outro schema | **VERIFIED** | arquivo 45.654 bytes; 30 tabelas, cinco migrações e dois registros sintéticos com checksum idêntico |
| Falha da cadeia V1 completa antes de reconciliar | **VERIFIED** | `P3018`, duplicação de `InboundEvent.messageId` |
| Pré-condições obrigatórias para reconciliar | **VERIFIED** | checksum da migration falhada, apenas um ledger falhado, 11 migrações já concluídas, coluna VARCHAR(191) NULL, índice **não único** esperado e FK com `ON DELETE SET NULL` / `ON UPDATE CASCADE` |
| Reconciliação restrita ao sandbox | **VERIFIED** | `prisma migrate resolve --applied` invocado **somente** depois da verificação acima e apenas na base descartável; ledger posteriormente validado |
| Continuação da cadeia V1 | **VERIFIED** | 15 migrações concluídas e zero falhas pendentes |
| Deploy seguinte | **VERIFIED** | `No pending migrations to apply` |
| Equivalência física do banco V1 reconciliado com schema canônico V2.1 | **VERIFIED em sandbox** | `prisma migrate diff --from-schema-datasource ... --to-schema-datamodel ... --exit-code` EXIT=0; `No difference detected` |
| Preservação da base restaurada para rollback | **VERIFIED** | checksum de registros sintéticos permaneceu idêntico após o ensaio de reconciliação |
| Dois tenants e dados sintéticos | **VERIFIED — consultas SQL com escopo** | 11/11 casos PASS: memberships A/B, sessão/contato/mensagem e rejeição de leituras cruzadas |
| Testes unitários de políticas RBAC/ABAC, API e acesso privilegiado | **VERIFIED** | 37/37 PASS em execução direcionada; não substituem autenticação real |
| Regressão unitária completa e TypeScript | **VERIFIED** | `npm test`: 284/284 PASS; `tsc --noEmit`: EXIT=0 após o ensaio |
| HTTP com dois usuários autenticados e chaves API reais de sandbox | **NOT_VERIFIED** | Não executado: exige fluxo de login e materialização isolada de sessões/credenciais |
| Release e migração de base existente | **BLOCKED / NO-GO** | exige inventário de ledger e dados reais, backup/restauração específico, baseline B1, ensaio restaurável e aprovação R13–R15 |

## Limitações e interpretação

**Migração V1→V2.1:** verificou-se a **equivalência do schema** da V1 reconciliada com o Prisma canônico V2.1. Isso NÃO converte o ledger do banco para as migrações V2 e NÃO autoriza aplicar `prisma migrate deploy` do histórico V2 sobre uma base V1. O histórico V1 deve continuar separado, acompanhado de política documentada para novos deployments. Não renomear/apagar migrações aplicadas, alterar checksums ou utilizar `migrate resolve` automaticamente em bancos existentes.

**Isolamento entre tenants:** o banco de teste não impõe isolamento por si só; os 11 testes exercitam consultas explicitamente filtradas por `tenantId`. A aplicação precisa demonstrar que todos os fluxos autenticados utilizam obrigatoriamente essas condições. Testar também membros revogados, perfil VIEWER, OAuth/API key tenant-bound e superadministrador auditado por requisições HTTP autenticadas, antes de declarar G06 VERIFIED ponta a ponta.

**Riscos remanescentes:** o histórico SQL V1 contém duplicação de objetos e requer reconciliação por estado físico+ledger; B1 não possui identificador inequívoco; existem conflitos de trabalho ainda não integrados; segurança R13–R15 e upgrade/rollback de uma base V1 com dados representativos permanecem pendentes. Não executar em produção, não fazer push/merge/release/deploy.

## Scripts e evidências

- Execução nova: `scripts/release-b2/Test-V1-Reconciled-Tenants.ps1` (PowerShell 5.1).
- Ensaio anterior que provou backup/restore e reprodução do erro: `scripts/release-b2/Test-V1-Synthetic-Restore.ps1`.
- Evidências RAW novas com datadir e dump, privadas: `%LOCALAPPDATA%\ConectaFlow\B2\v1restore-cab8782932ef`.
- Inventário das origens e hashes: `%LOCALAPPDATA%\ConectaFlow\B2\v1-lineages-20261109.json`.
- Logs de testes de política/TypeScript/regressão: `%LOCALAPPDATA%\ConectaFlow\B2\reconcile-gates-20261109`.

**Decisão:** `G05 V1` = **VERIFIED no sandbox**; equivalência física V1→V2.1 = **VERIFIED no sandbox**, mas upgrade operacional em banco existente = **BLOCKED**; `G06` = **PARTIAL** (SQL multi-tenant e políticas unitárias, falta E2E autenticado). `RELEASE = NO-GO`.

## Atualização posterior — HTTP autenticado e recuperação sintética (2026-11-09)

Esta seção substitui os estados parciais anteriores exclusivamente nos testes aqui descritos. Ambiente local descartável, sem uso de produção e sem envio de mensagens.

### Dois tenants por HTTP: VERIFIED no escopo testado

**30/30 testes PASS; processo de ensaio EXIT 0.** Foram exercitados dois usuários sintéticos, OWNER no tenant A e VIEWER no tenant B, autenticados por navegador e selecionando seus tenants explicitamente. As sessões retornaram somente dados do respectivo tenant.

Testes positivos: login de ambas as contas, listagem de membros pelo OWNER, leituras com chaves de API vinculadas ao usuário/tenant, Authorization Code OAuth com PKCE S256 e token bearer somente para leitura.

Testes negativos: acesso anônimo 401, tenant alheio 404, gerenciamento de membros negado ao VIEWER 403, chave revogada ou sem escopo 401, chave ou bearer de tenant diferente 401, chave de leitura tentando criar sessão 401, bearer tentando administração 401, PKCE incorreto 400, reutilização de authorization code 400 e consentimento OAuth entre tenants recusado.

O servidor Next.js foi limitado a 127.0.0.1:43882 e o banco MySQL a 127.0.0.1:43309, com segredos sintéticos efêmeros. Ambos foram encerrados. O primeiro ensaio falhou devido a uma fixture que atribuía Date a User.emailVerified (Boolean); a correção foi feita apenas no roteiro, não no código de produção.

Scripts executados: scripts/release-b2/Verify-B2-Http-Sandbox.mjs e scripts/release-b2/Test-V1-Http-Rollback.ps1. Evidência privada: %LOCALAPPDATA%\ConectaFlow\B2\v1restore-fcb2065aab0d\http-summary.json. O relatório não contém senhas, API keys ou tokens.

### Backup e restauração após falha simulada: VERIFIED em sandbox

**Execução EXIT 0.** Em novo MySQL isolado (127.0.0.1:43310), as quinze migrações V1 reconciliadas foram aplicadas, o segundo deploy foi idempotente, e o Prisma confirmou equivalência física com o schema canônico V2.1 (diff EXIT 0). A matriz SQL multi-tenant passou 11/11.

O backup completo da base V1 sintética reconciliada possui **88.438 bytes**, **45 tabelas** e quinze registros de migração. Seu SHA-256 foi preservado. A baseline foi restaurada; uma cópia independente sofreu alteração proposital de uma sessão e inclusão de uma tabela de falha simulada. Um terceiro schema recuperado do mesmo backup apresentou todas as tabelas, histórico e assinatura dos dados iguais à baseline, sem a tabela de falha. A instância MySQL foi desligada, preservando os dados de ensaio para auditoria.

Script: scripts/release-b2/Test-V1-Representative-Rollback.ps1. Evidências privadas: %LOCALAPPDATA%\ConectaFlow\B2\v1restore-9d04b9224a54.

### Limitações e decisão

O rollback testado corresponde à restauração em **outro schema descartável**. Não foi executado rollback in-place nem upgrade de banco existente. A equivalência do schema V1 reconciliado com V2.1 não transforma o ledger V1 em histórico Prisma V2. Não aplicar migrações V2, alterações de ledger ou reconciliação automática em bases existentes sem inventário, baseline B1 identificada, backup restaurável e aprovação dos gates R13–R15.

G05 reconciliação da V1: **VERIFIED em sandbox**. G06 acesso autenticado nos casos previstos: **VERIFIED em sandbox**. Recuperação sintética: **VERIFIED em sandbox**. Upgrade operacional de base existente: **BLOCKED**. MFA e superadministrador com auditoria ponta a ponta: **NOT_VERIFIED**. **RELEASE NO-GO**. Nenhum push, merge ou deploy foi realizado.

### Verificações finais da continuação

O roteiro HTTP passou no ESLint com EXIT 0; o teste direcionado dos contratos OAuth, PKCE e políticas de tenant completou **35/35 PASS, 0 FAIL**, EXIT 0. O novo arquivo JavaScript passou em node --check EXIT 0; os dois scripts PowerShell passaram no parser nativo 5.1 sem erros. Git diff --check EXIT 0, HEAD preservado, zero staged. Portas de ensaio 43309, 43310 e 43882 liberadas; nenhuma instância MySQL de ensaio ficou ativa. Logs de regressão: %LOCALAPPDATA%\ConectaFlow\B2\http-rollback-final-gates-20261109.

## Gate operacional — V1 sob o roteador V2.1 (2026-11-09)

**VERIFIED exclusivamente no sandbox sintético.** Script: scripts/release-b2/Test-V1-Operational-Upgrade.ps1 (PowerShell 5.1); MySQL isolado na porta 43311, datadir exclusivo, instâncias desligadas ao fim.

### Evidências reais

- Inventário do roteador scripts/prisma-bootstrap-v2.mjs: INSPECTED, linhagem V1, 45 tabelas, migrationCount=16, zero checksumErrors, schemaVersion=2.1.0. Os 16 registros históricos incluem **15 migrações concluídas** e **uma tentativa histórica falhada/rolled-back**; não confundir contagem bruta do ledger com migrações aplicadas.
- Destino incorreto com --deploy --expect-db: **BLOCKED / EXPECTED_DATABASE_REQUIRED**.
- V1 sem --allow-legacy-deploy: **BLOCKED / LEGACY_DEPLOY_REQUIRES_EXPLICIT_AUTHORIZATION**.
- Deploy explícito sobre a cópia V1 restaurada, com --deploy --expect-db e --allow-legacy-deploy: VERIFIED, resultingLineage=v1, migrationsAfter=16 e secondDeployExit=0. Nenhum registro de migração V2 inserido no ledger.
- Inspeção após deploy: V1, 16 registros, zero checksumErrors; comparação física independente com schema V2.1: Prisma diff EXIT=0. **O roteador sinaliza schemaDiffExit=NOT_RUN para V1; o diff de V1 foi executado separadamente pelo ensaio.**
- Assinatura dos dados, quantidade de 45 tabelas, 15 migrações concluídas e checksum do backup permaneceram idênticos. Simulação de falha/restore em schema separado PASS; MySQL desligado; wrapper EXIT=0.
- Regressão: npm run db:bootstrap:v2:test = **7/7 PASS, EXIT=0**; node --check do roteador = EXIT=0.

Evidências privadas: %LOCALAPPDATA%\ConectaFlow\B2\v1restore-320c90d437b0 e %LOCALAPPDATA%\ConectaFlow\B2\operational-router-20261109. Logs e dump não devem ser copiados para repositório público.

### Critérios de aceite para uma cópia representativa autorizada

1. **B1 ainda BLOCKED:** nenhuma tag/branch B1 inequívoca nas referências locais inspecionadas. O sourceCommit do manifesto V2 existe, mas não demonstra a identidade de B1. Registrar SHA, versão, origem e data do backup escolhido.
2. **Autorização separada:** identificar e autorizar explicitamente uma cópia de base V1 existente, sua origem, destino de teste e procedimento de mascaramento. Não acessar, copiar nem migrar banco existente por inferência.
3. **Preflight físico e ledger:** conferir versão MySQL, sql_mode, lower_case_table_names, charset, collation, permissões; identificar todos os registros da tabela _prisma_migrations e checksums, inclusive falhas e tentativas rolled back.
4. **Backup/recuperação:** ensaiar restore consistente em instância separada, preservar mídia/AuthState e configurações sob ACL, comprovar hashes, FKs e contagens; não incluir valores secretos em logs.
5. **Upgrade condicional:** exigir linhagem V1 sem drift, alvo exato, autorização explícita, reconciliação de P3018 somente após conferir efeito físico e ledger, sem migrate reset ou reescrita automática de migrações. Bloquear banco misto/desconhecido.
6. **Validação operacional:** após deploy, comparar schema, integridade dos dados, login, OAuth, API keys, tenants, MFA, QR, InboundEvent/ProcessingResult, AuthState, mídia e serviços; simular falha e recuperação com RPO/RTO previamente definidos.
7. **Release:** baseline B1 provada, gates R13–R15, análise de conflitos, plano de parada/retorno e aprovação explícita de produção. Até lá, NO-GO.

**Decisão:** VERIFIED a operação dual-lineage V1 no sandbox, bloqueios de destino e ausência de autorização, restore e integridade. BLOCKED a transição operacional em banco existente, a conversão do ledger V1 em V2 e a release. Nenhum push, merge ou deploy realizado.
