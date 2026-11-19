# B2 — Registro de gates, decisões e evidências
Baseline observada em 2026-11-09; revisto a cada alteração de SHA. Não usar como substituto de verificação ao vivo.

**Atualização mais recente:** consultar [07-GATES-EVIDENCE-20261109.md](07-GATES-EVIDENCE-20261109.md) antes de interpretar o quadro histórico abaixo. Na candidata B2, Prisma V2.1 e testes estáticos foram incorporados, a suíte unitária está em 284/284 PASS e o ESLint global permanece FAILED (30 erros / 11 avisos). O quadro abaixo foi preservado como registro de baseline, não como estado final da branch.

## Estado agregado
PREPARAÇÃO = IMPLEMENTED; FETCH/FF PULL = VERIFIED; WORKTREE REPAIR = VERIFIED; INTEGRAÇÃO = BLOCKED; RELEASE = NO-GO.
A PR #2 é draft, destinada a documentação e preparação; ainda não contém merge de todas as features.

| Gate | Requisito | Estado atual | Evidência / lacuna | Próximo ato |
| --- | --- | --- | --- | --- |
| G00 | Inventário de repo e fontes | VERIFIED (snapshot) | Git refs, worktrees, pacote, routes, schema | revalidar antes de escrever |
| G01 | Preservação de TODO trabalho | PARTIAL | estados locais identificados; patches não consolidados em snapshots restauráveis | salvar snapshots com checksum/ACL |
| G02 | B1 identificado; delta e upstream | PARTIAL / BLOCKED | fetch completo e upstream verificados; B1 sem tag/release inequívoca | identificar commit/artefato B1 |
| G03 | Integração e conflitos | BLOCKED | autenticação, segurança, tenant, OAuth, QR, deps, réplica, UI não integrados | integrar com worktrees isolados |
| G04 | Segurança R01–R15 | BLOCKED | documento da branch de remediação registra R15 NO-GO | revisão e testes adversariais |
| G05 | Prisma V1/V2 e P3018 | BLOCKED | B2 não contém arquivos V2; ensaio de banco virgem não feito nessa candidata | trazer implementação e testar backup/restore |
| G06 | Isolamento multi-tenant | BLOCKED | branch de tenant separada; cobertura integrada desconhecida | matriz de grants e 2 tenants/2 users |
| G07 | OAuth/MFA/logout/API keys | BLOCKED | código/worktrees concorrentes não integrados; fluxos reais não validados | contrato unificado + testes |
| G08 | Sessão/QR/replica/WhatsApp | BLOCKED | worktree QR e replica com alterações pendentes | testes idempotentes e leases |
| G09 | OpenAPI/UI/MCP/assets | PARTIAL | 104 route.ts e 86 paths Swagger observados, paridade não analisada | matriz método/rota e teste por URL base |
| G10 | TypeScript/lint/unit/build/MCP | FAILED em baseline histórico; NOT_VERIFIED em B2 final | testes auth separados: TS erro, lint 32 errors/10 warnings, unit+bootstrap offline PASS; branch mudou durante teste | fixar SHA, reinstalar deps isoladas e reexecutar |
| G11 | Ensaio upgrade B1→B2 | BLOCKED | backup/restore/B1 não comprovados para B2 | ensaio de instalação nova e de base restaurada |
| G12 | Merge/release assinada | BLOCKED | PR #2 draft e main preservada, nenhuma tag B2 | liberar só depois de G00–G11 |
| G13 | Upgrade/observabilidade produção | DEFERRED | nenhuma ação de produção autorizada/executada | aprovação e janela específicas |
| G14 | Handover e documentação | IMPLEMENTED (parcial) | docs/B2 e guia preparados, não representam aceite funcional | completar após integração e release |

## Discrepâncias que NÃO devem ser normalizadas automaticamente
D01: B1 é designação informal sem commit/tag/release oficialmente identificado no histórico consultado.
D02: a candidata B2 continua na família de package.json versão 1.7.0; definir versão somente depois da decisão do release owner.
D03: bootstrap V2 e esquema tenant existem em outras branches, não na candidata B2.
D04: worktrees com mudanças untracked/unstaged têm risco de perda em merge ou clean; preservar via snapshot externo antes de integrar.
D05: quatro worktrees sob .remote-desktop perderam caminhos ao renomear C:/repos/WA-AKG para C:/repos/ConectaFlow; repair verificado e patches deps mantidos.
D06: testes anteriores da branch auth tiveram HEAD concorrente alterado durante execução; não provam qualidade da candidata B2.
D07: upstream alterou funding e badge do projeto original; merge de ancestry B2 preservou conteúdo e identidade do fork.
D08: GitHub apresenta duas PRs draft e nenhuma release B1/B2 publicada no momento da inspeção.
D09: scripts npm na B2 ainda não incluem db:bootstrap:v2:test. O Check foi adaptado para distinguir ausência de gate de sucesso dos testes independentes.
D10: endpoints no swagger e arquivos route.ts usam granularidades diferentes; contagens isoladas não determinam mismatch.

## Registro de evidência por tarefa (schema obrigatório)
Campos mínimos em futuros reports locais protegidos:
task_id, gate_id, scope, worktree, base_sha, result_sha, command_or_tool, expected, observed, exit_code, status, started_at, completed_at, log_ref, reviewer, risk, conflicts, rollback, approval_ref.
Observação: NUNCA enviar segredo, DB dump, AuthState, cookies, chave privada ou mensagem de WhatsApp para docs GitHub, PR ou logs não protegidos.

## Condição de decisão
READY_FOR_REVIEW somente com todos G00–G11 completos e verificáveis. RELEASE_GO só após revisão, aprovação e tag vinculada ao SHA assinado. Um gate bloqueado resulta em NO-GO, não em bypass ou documento declarando sucesso.

## Atualização validada do ciclo operacional posterior (2026-11-09)

Esta seção **substitui as classificações históricas acima apenas no escopo explicitamente testado**, sem apagar o inventário inicial. Referência primária: 10-V1-RECONCILIATION-TENANTS-20261109.md.

- G05 — **VERIFIED em sandbox**: V1 reconstruída e reconciliada (15 migrações efetivamente concluídas, 16 registros históricos no ledger), V2.1 fisicamente equivalente, backup/restore, idempotência e roteador operacional --allow-legacy-deploy validado; execução sem autorização e alvo incorreto negadas. A base real continua BLOCKED.
- G06 — **VERIFIED nos 30 cenários HTTP sintéticos**: dois usuários/tenants, OWNER/VIEWER, chaves de API, OAuth/PKCE e negativas cruzadas. Não inclui superadmin/MFA real nem todos os endpoints.
- G10 — **VERIFIED nos testes documentados**: build Next.js EXIT 0, HTTP 30/30 PASS, 284/284 unitário, TypeScript EXIT 0, bootstrap V2 7/7 PASS; a matriz inteira R13–R15 não foi concluída e o quadro acima não é registro de testes recentes.
- G11 — **VERIFIED somente na simulação sintética**: 45 tabelas, dump consistente, falha simulada, restauração em novo schema com ledger e checksum intactos, roteador V1 em base restaurada com deploy idempotente. **BLOCKED para upgrade de cópia V1 representativa de origem comprovada**, sem baseline B1 definida e autorização específica.
- G02/G03/G04/G07–G09/G12/G13 — permanecem PARTIAL, BLOCKED ou DEFERRED em seus escopos completos. Release NO-GO. Sem push, merge, deploy nem migração de banco existente.

O arquivo 03-UPGRADE-AND-SYNC-RUNBOOK.md descreve passos condicionais e teve fatos inicialmente válidos que foram superados por execuções posteriores; para decidir, usar a evidência do ciclo mais recente antes de aplicar comandos operacionais.

## Reavaliação B1, base representativa e segurança (2026-11-10)

**Fatos verificados nesta revisão, sem promoção de release:**

- G02/B1 — **BLOCKED.** O repositório GitHub antes acessado como fabriciocs/WA-AKG agora resolve para fabriciocs/ConectaFlow. A listagem de releases desse repositório retornou **zero releases**; busca por branches B1 retornou zero. Há branches release/b2-integration-20261109 e release/prod-v1, mas nenhuma prova que uma delas defina formalmente B1. Refs locais: origin/release/prod-v1 = bce2435649c675ba87cdb9606d844b81ee3db109 (package 1.6.4); tag v1.7.0 = 3381a7d584b8a0a93263aec9cc36fd77f91b2625 (package 1.7.0); origin/main = e7936598319fc6c07584b24dbf21814f45fc2e56 (package 1.7.0). Nenhuma é promovida para B1 por inferência. O sourceCommit do manifesto Prisma V2 também não define B1.
- G11/cópia V1 representativa — **BLOCKED.** Apenas bancos V1 sintéticos descartáveis foram autorizados/testados (15 migrações, 45 tabelas, restore e roteador V2.1 verificados). Nenhum backup existente de origem operacional foi selecionado e autorizado para inspeção, cópia, mascaramento ou upgrade. Não acessar dados reais implicitamente.
- G04/R13 — **FAILED como gate agregado; testes parciais VERIFIED.** Em candidata dirty HEAD ec0ea27, TypeScript EXIT=0, lint global EXIT=0, testes unitários 284/284 PASS, router Prisma 7/7 PASS, MCP check EXIT=0 e MCP 12/12 PASS. Os testes HTTP sintéticos 30/30 e rollback da rodada anterior permanecem válidos em seu escopo. Entretanto, npm audit --omit=dev --json retornou EXIT=1, com **49 entradas de pacotes vulneráveis em produção (41 high, 8 moderate, 0 critical)**. Não interpretar 49 como CVEs independentes. Adicionais R13 permanecem não executados: Socket.IO com identidade revogada, MFA administrativo atual por HTTP, refresh/expiração e operação completa de serviços/artefatos sem segredos.
- MFA/superadmin — **PARTIAL.** Código atual exige role SUPERADMIN, e-mail verificado, sessão sem bearer, Origin para escrita, TOTP e justificativa com auditoria transacional; contratos unitários fazem parte dos 284 PASS. Um relatório anterior do próprio repositório foi confirmado em %LOCALAPPDATA%\WA-AKG\MigrationSafety\clean-prisma-0f2851246a36: ADMIN_MFA_E2E_VERIFIED, 17 casos sintéticos (2026-11-04). Essa prova histórica não está vinculada ao estado dirty da B2 atual. Tentativa de gerar script novo de MFA HTTP foi bloqueada por proteção da ferramenta na configuração de TOTP; scripts incompletos criados nesta rodada foram removidos após verificar que eram untracked e exclusivos do ensaio. Nenhum segredo foi configurado em conta real.
- R14 — **PARTIAL / BLOCKED.** Backup/recovery SQL de sandbox comprovado, mas faltam mídia privada, AuthState, chave de criptografia, restore de serviços em staging, RPO/RTO e rollback de banco representativo autorizado.
- R15 — **BLOCKED / NOT RUN.** Necessita R13 e R14 aprovados, resolução de vulnerabilidades aplicáveis, baseline/artefato imutável e autorização explícita do responsável. Sem push, merge, deploy ou publicação.

Evidências RAW privadas: %LOCALAPPDATA%\ConectaFlow\B2\r13-regression-20261110-001925 e %LOCALAPPDATA%\ConectaFlow\B2\r13-dependency-audit-20261110-003037. Não executar npm audit fix --force: as recomendações incluem downgrades ou trocas de major incompatíveis para next-auth, Baileys, Jimp e outros componentes. Fazer triagem de aplicabilidade e atualização controlada em worktree isolada antes de qualquer liberação.

**Decisão:** manter B1, upgrade real, R13–R15 e release em NO-GO; somente os controles locais executados receberam VERIFIED.

## Decisão do usuário — referência de código B1 (2026-11-10)

O usuário selecionou a última versão da linha release/B como referência de código para a baseline B1.

- Busca no remoto GitHub e via git ls-remote: somente a branch release/b2-integration-20261109 foi localizada; nenhuma branch literal release/B ou release/B1 foi encontrada.
- Commit mais recente da branch local: ec0ea27f518788ce4efa76198ece25d7e8bc1724, committer 2026-11-09T18:17:56-03:00.
- Commit da mesma branch no remoto: 8e93961b0c48cda8643ebc186195cd1d06937957. O remoto é ancestral do commit local; há 28 commits locais à frente e zero atrás.
- A worktree local contém 38 entradas modificadas ou não rastreadas e zero staged. Essas mudanças NÃO fazem parte do commit ec0ea27 e NÃO definem uma baseline imutável. Preservá-las integralmente.
- Seleção provisória da baseline de CÓDIGO: fixar ec0ea27 por SHA. O usuário não confirmou que um banco V1 implantado provém do mesmo commit.
- Baseline de BANCO e upgrade de cópia V1 representativa: BLOCKED. Não há backup V1 específico selecionado ou autorizado para acesso/cópia/migração. Inventário do ledger _prisma_migrations e vínculo artefato+configuração+dados continuam necessários.
- Release, merge ou deploy: NO-GO, enquanto R13/R14/R15 não forem aprovados.

A decisão permite referenciar a linha de código, mas não autoriza mexer em bancos existentes.

## Bancos locais B1/B2 criados — 2026-11-11

**VERIFIED:** O arquivo de ambiente de C:\repos\ConectaFlow (repositório que sucedeu o antigo C:\repos\WA-AKG) foi utilizado apenas em memória para autenticação no MySQL80 local 127.0.0.1:3306, sem exibir ou persistir senhas. A base preexistente configurada era wa_akg e foi preservada.

Três bancos foram criados, após verificação prévia de inexistência, com charset utf8mb4 e collation utf8mb4_unicode_ci, todos com zero tabelas:

- wa_akg_b1_baseline_20261111 — reserva para a baseline B1;
- wa_akg_b2_upgrade_20261111 — reserva para o ensaio de upgrade B2;
- wa_akg_b2_rollback_20261111 — reserva para o ensaio de rollback/restauração.

Preflight: serviço MySQL80 ativo, URL de conexão local validada, banco wa_akg existente, três nomes novos disponíveis. Pós-gate: três schemas novos criados, charset/collation e vazios confirmados, banco original ainda existente.

Escopo autorizado: apenas CREATE DATABASE nos três destinos e consultas de inventário. Não foram executados migrates, imports, restores, alterações do .env, grants, cópias de dados reais, push, merge ou deploy. A escolha da versão de código B1 não prova a origem de um backup V1 correspondente. A população dos schemas e o upgrade representativo permanecem BLOCKED até que exista backup com procedência e autorização adequada.

## Gate B1 restore -> V2.1 em cópia real isolada — 2026-11-11

**IMPLEMENTED / VERIFIED apenas em novos bancos locais autorizados; RELEASE NO-GO.**

### Procedência e restauração B1

Fonte: backup já descriptografado localmente da identificação backup-fabriciocs-snapshot-20261111T224050Z, em C:\repos\system-backups-restored-fabriciocs-snapshot-20261111T224050Z\contents\__recovery\mysql-consistent.sql. Header do dump identifica MySQL 8.0.40 e banco de origem wa_akg. Arquivo imutável de 33.959.657 bytes, SHA-256 c9e9bdd7c5cafed599ec16b09dc080e5820d33ea3af14b9928c1d72b7d2956a6. Não contém CREATE DATABASE, USE nem DROP DATABASE. Uma restauração de referência já existia: conectaflow_restore_20261111_201357_new, com 43 tabelas e 14 migrações V1 concluídas, zero pendentes/falhadas no ledger.

Utilizando apenas a conexão local do arquivo C:\repos\ConectaFlow\.env, MySQL80 127.0.0.1:3306, a mesma cópia foi importada para três bancos antes vazios:
- wa_akg_b1_baseline_20261111: 43 tabelas, 14 migrações, preservado como baseline;
- wa_akg_b2_upgrade_20261111: inicialmente 43 tabelas e 14 migrações; depois upgrade aditivo autorizado somente nesta cópia;
- wa_akg_b2_rollback_20261111: 43 tabelas e 14 migrações, preservado como ponto de recuperação.

Após as três importações, todas coincidiam com a restauração de referência nas contagens de linhas das 43 tabelas, definições das 498 colunas e checksums do ledger. Nenhuma linha real, senha, credencial ou dado de mensagem foi emitido nos logs da execução.

### Divergência de checksums e reconciliação segura

A inspeção do roteador Prisma B2 detectou 13 checksumErrors de 14 migrações V1. Comparação por bytes provou que 13 arquivos no repo B2 diferem dos hashes gravados no banco apenas por LF/CRLF; o último coincide exatamente. Os 14 arquivos SQL históricos presentes no snapshot e na worktree principal correspondem exatamente aos 14 hashes armazenados no ledger.

Foi criado um diretório de migrações temporário FORA do Git em %LOCALAPPDATA%\ConectaFlow\B2\real-v1-restore-20261111\historical-v1-overlay, contendo cópias byte a byte dos 14 SQL históricos, schema.prisma da candidata B2, migration_lock.toml e somente a 15ª migração nova 20261108120000_add_channel_identity_linking. A migração nova foi verificada como aditiva: duas CREATE TABLE, nenhum DROP, ALTER, TRUNCATE, DELETE, UPDATE ou INSERT.

Nenhum migration.sql rastreado no Git foi alterado. Nenhum checksum do ledger foi reescrito e nenhum prisma migrate resolve, reset ou rebase foi executado. ATENÇÃO: o roteador CANÔNICO da worktree B2 ainda apontará 13 divergências de checksum enquanto seus arquivos históricos mantiverem bytes diferentes; o sucesso do diretório temporário NÃO autoriza utilizar o roteador canônico em produção sem reconciliar essa diferença de forma rastreável e não destrutiva.

### Upgrade da cópia B2 e validação

MySQL de destino exclusivamente wa_akg_b2_upgrade_20261111; B1, rollback e wa_akg original permaneceram fora do escopo de escrita.

- Preflight: baseline e rollback com 43 tabelas, upgrade com 43, 14 migrações concluídas, hash bruto dos 14 arquivos históricos idêntico ao ledger, 15ª migração ausente e arquivo novo idêntico à candidata B2.
- prisma migrate status antes: 15 migrações conhecidas, apenas 20261108120000_add_channel_identity_linking pendente (EXIT 1 esperado).
- prisma migrate deploy contra schema temporário: EXIT 0. O upgrade ficou com 45 tabelas e 15 migrações Prisma concluídas. Foram criadas ChannelIdentityLink e ChannelLinkChallenge, ambas vazias.
- prisma migrate status depois: schema atualizado, sem pendências.
- prisma migrate diff (datasource vs. datamodel do schema temporário): EXIT 0.
- Segundo prisma migrate deploy: EXIT 0, idempotente.
- Integridade: as 42 tabelas de negócio preexistentes mantiveram as mesmas contagens de linhas e definições de colunas entre B1, B2-upgrade e B2-rollback. CHECKSUM TABLE EXTENDED de nove tabelas de negócio relevantes coincidiu nas três bases.
- Final: B1 43 tabelas/14 migrações, B2-upgrade 45/15, B2-rollback 43/14, original wa_akg ainda 43 tabelas. Não houve inicialização do Next.js, workers, MCP ou WhatsApp.

### Gates remanescentes

VERIFIED: origem física do dump e seu SHA, restauração dos três bancos, integridade estrutural e contagens, reconciliação dos históricos por bytes em diretório isolado, upgrade aditivo e sua idempotência, comparação Prisma sem diferenças, rollback copy preservada.

PARTIAL/BLOCKED: correspondência formal do SHA de código B1 ec0ea27 com o dump de dados específico; alinhar arquivos de migração históricos da worktree B2 aos hashes reais SEM perder trabalho ou reescrever ledger; teste de rollback operacional em serviço real e recuperação de mídia/AuthState; segurança R13–R15; HTTP autenticado na cópia representativa (não iniciado por risco de ativar WhatsApp real). Todas as cópias persistem localmente e podem conter dados sensíveis do backup; limitar seu acesso e não expor conexão externamente.

RELEASE NO-GO. Não houve commit, push, merge, deploy ou alteração do banco original wa_akg.

## Gate posterior — consistência byte a byte e roteador Prisma canônico (2026-11-11)

**VERIFIED na cópia B2 e em sandbox sintético; RELEASE NO-GO.**

### Causa e remediação de checksums

A consulta somente de leitura à tabela _prisma_migrations de wa_akg_b2_upgrade_20261111 identificou exatamente 15 registros aplicados. O Git armazena os SQL da candidata como LF e a worktree Windows usa core.autocrlf=true, que reescreveu 13 SQL históricos para CRLF. A comparação normalizada e o histórico restaurado provaram SQL equivalente; somente as quebras de linha mudavam. Os 13 checksums do banco exigiam bytes LF, enquanto as duas migrações 20261103190500_additive_multi_tenancy e 20261108120000_add_channel_identity_linking exigiam os bytes CRLF já presentes.

A correção preservou previamente os 13 arquivos originais da worktree e seus hashes em %LOCALAPPDATA%\ConectaFlow\B2\eol-fix-20261111-204714. Foram copiados apenas os 13 SQL históricos com bytes exatos do snapshot, após verificar que estavam sem alterações Git e que o conteúdo normalizado coincidia. Foi criado C:\repos\WA-AKG-B2-integration\.gitattributes com regra text eol=lf para migration.sql e exceções text eol=crlf para as duas migrações acima. A regra precisa entrar em commit autorizado para proteger checkouts futuros; continua untracked. Nenhuma mudança de conteúdo SQL, rewrite de ledger, migrate resolve, reset, checkout destrutivo ou alteração de banco existente ocorreu nesta fase.

Pós-condições: **15/15 hashes SHA-256 dos migration.sql iguais aos registrados no banco B2**, git ls-files --eol confirmou i/lf w/lf para a migração antiga e i/lf w/crlf para as duas exceções, 0 arquivos de migração com git diff, git diff --check EXIT 0, HEAD ec0ea27 preservado e zero staged.

### Roteador canônico validado sem overlay

O programa scripts/prisma-bootstrap-v2.mjs foi usado diretamente da worktree B2 (não mais sobre um overlay) e conectado exclusivamente à cópia wa_akg_b2_upgrade_20261111 mediante DATABASE_URL de processo para loopback 127.0.0.1:3306. Inspeção: INSPECTED, linhagem v1, 45 tabelas, 15 linhas de migração, **checksumErrors=0**. Com --deploy --expect-db e --allow-legacy-deploy, retornou VERIFIED EXIT 0, resultingLineage=v1, migrationsAfter=15, secondDeployExit=0, checksumErrors=0. O histórico V1 foi mantido. Nenhum banco B1, rollback ou wa_akg original foi designado como destino.

Evidência privada: %LOCALAPPDATA%\ConectaFlow\B2\real-v1-restore-20261111\canonical-router-inspect-after-eol.stdout.json e canonical-router-deploy-after-eol.stdout.json.

### HTTP autenticado sem utilizar dados do backup

O teste reproduzível scripts/release-b2/Test-V1-Http-Rollback.ps1 e Verify-B2-Http-Sandbox.mjs utilizou instância MySQL exclusiva em 127.0.0.1:43309, datadir sintético, Next.js em 127.0.0.1:43882, ambiente de processo com credenciais efêmeras e WA_AKG_MCP_ENABLED=false. Não foi encontrado arquivo .env ativo na worktree B2; apenas .env.example. Os testes não enviaram mensagens por WhatsApp e não acessaram bases reais restauradas.

Resultados: reprodução controlada do P3018, reconciliação somente sintética, 15 migrações V1 e segundo deploy idempotente, schema diff EXIT 0, **11/11 verificações SQL de dois tenants** e **30/30 verificações HTTP autenticadas**, incluindo usuário, perfil OWNER/VIEWER, API keys, OAuth com PKCE, escopos e negativas entre tenants. Runner EXIT 0; processos HTTP/MySQL descartáveis encerrados. Evidência privada: %LOCALAPPDATA%\ConectaFlow\B2\v1restore-660ed16dd3db.

**Limite:** WA/MCP foi desabilitado no processo do teste, porém não há demonstração de bloqueio de egress por firewall; não declarar que todo tráfego externo foi tecnicamente impedido. Não houve login em WhatsApp real nem MFA de superadmin real.

**Pendências:** inclusão controlada de .gitattributes no versionamento, verificação pós-merge em checkout novo, backup de mídia/AuthState, gates MFA/superadmin completos, vulnerabilidades de dependências R13, recuperação operacional R14 e revisão de release R15. Sem push, merge, release ou deploy.

### Regressão estática e unitária final do gate EOL

Após a normalização dos treze arquivos e validação do roteador canônico, a execução local dos seguintes comandos terminou com EXIT 0: npm run db:bootstrap:v2:test (**7/7 PASS**), node node_modules/typescript/bin/tsc --noEmit (**EXIT 0**), npm run lint (**EXIT 0**) e npm test (**284/284 PASS**). Logs stdout/stderr distintos: %LOCALAPPDATA%\ConectaFlow\B2\eol-regression-20261111-205358. O teste HTTP/SQL reproduzível encerrou-se com RESULT_EXIT=0, 30/30 HTTP, 11/11 SQL e HTTP/MySQL temporários fechados.

**Decisão:** o gate de checksum byte a byte, validação do roteador canônico e integração autenticada sintética está VERIFIED. A regra local .gitattributes é nova e permanece NÃO RASTREADA até que um commit seja expressamente autorizado; sem versioná-la, novos clones Windows continuarão sujeitos a divergência de checksum. Build completo não foi repetido nesta etapa, pois os arquivos TS/JS de aplicação não foram alterados. R13–R15 continuam NO-GO pelos motivos de auditoria de dependências, MFA/superadmin e recuperação operacional descritos acima.
