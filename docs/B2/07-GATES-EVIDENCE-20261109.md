# B2 — Próximos gates técnicos: evidências da execução de 2026-11-09

**Estado geral:** PARTIAL / RELEASE NO-GO. Esta revisão complementa e atualiza os estados históricos em `05-GATE-TRACKER.md`. Nenhum merge para `main`, push, deploy ou publicação de release foi autorizado ou efetuado nesta execução.

**Base:** `release/b2-integration-20261109`, commit inicial `60722d14975d2784efc7d2d444f0506b03383bb9`. Os estados abaixo pertencem à worktree isolada de integração, não demonstram funcionamento em produção.

**Atualização posterior — segundo ciclo de 2026-11-09:** o quadro histórico abaixo foi superado em vários gates. O estado mais recente e suas evidências estão registrados na seção **“Execução seguinte — lint, Prisma real, MCP e OpenAPI”** no fim deste arquivo. Não interpretar os estados antigos `FAILED`/`DEFERRED` como resultado das verificações recentes.

## Gates executados

| Gate | Estado | Evidência | Limitação |
| --- | --- | --- | --- |
| G01 — Preservação do trabalho | VERIFIED (anterior) | snapshots privados, hashes SHA-256 e worktrees originais preservadas | nunca limpar outras worktrees |
| G03 — Integração | PARTIAL | históricos auth/tenant e integração geral incorporados; 22 arquivos sem conflito integrados | 92 ocorrências de conflito documentadas, não equivalem a 92 arquivos únicos |
| G04 — Segurança administrativa | TESTED (direcionado) | controles de MFA/Origin/auditoria, proteção de último SUPERADMIN, teste de credenciais bearer | R15 e testes adversariais reais ainda NO-GO |
| G05 — Prisma V2.1 | TESTED (estático) | manifesto e bootstrap offline PASS; `prisma validate` EXIT=0 | nenhum banco foi criado, migrado ou restaurado nesta execução |
| G06 — Tenancy | PARTIAL | contratos de administração e controles herdados verificados estaticamente | falta integração real com dois tenants e dados sintéticos |
| G07 — OAuth/admin/MFA | TESTED (direcionado) | concessão OAuth desabilitada rejeitada antes de dependências; operações administrativas exigem Origin, MFA e razão; UI envia cabeçalhos | OAuth/QR/TOTP/PKCE e API keys end-to-end não executados |
| G10 — Testes unitários completos | VERIFIED | `npm test`: **284 testes, 284 PASS, 0 FAIL**, EXIT=0 | não substitui testes HTTP/DB reais |
| G10 — TypeScript | VERIFIED | `node node_modules/typescript/bin/tsc --noEmit`: EXIT=0 | validação estática |
| G10 — ESLint dos arquivos alterados | TESTED | 9 arquivos da primeira revisão: EXIT=0; revalidar novos ajustes e teste adicionado | não representa aprovação do lint global |
| G10 — ESLint global | FAILED | `npm run lint`: EXIT=1; 30 erros, 11 avisos | 21 set-state-in-effect, 4 refs-in-render, 2 component-in-render, 2 variable-before-declared, 1 immutability |
| G10 — Build e HTTP | DEFERRED | não executados no estado atual | requer espaço/infra adequados e pré-requisitos |
| G11–G13 — Upgrade e publicação | BLOCKED / DEFERRED | sem banco de ensaio, B1 oficial e gates completos | release continua NO-GO |

## Correções funcionais e de segurança

1. `src/app/api/oauth/token/route.ts`: rejeição explícita de grants desabilitados antes de consulta de cliente e rate limiter; grants aceitos permanecem limitados.
2. `src/lib/tenancy/privileged.ts`: operações com cookie exigem Origin válido, salvo GET/HEAD; helper exige sessão SUPERADMIN com email verificado e rejeita credenciais bearer.
3. `src/app/api/users/route.ts`: GET de diretório permitido exclusivamente à sessão SUPERADMIN verificada, sem exigir TOTP de escrita; POST mantém transação privilegiada com MFA, razão e auditoria. Respostas administrativas usam `Cache-Control: no-store`.
4. `src/app/api/users/[id]/route.ts`: proíbe exclusão ou rebaixamento do último SUPERADMIN e operações contra o próprio usuário administrativo.
5. `src/app/api/notifications/route.ts`: validação dos dados, gravação em transação privilegiada, auditoria e emissão Socket.IO somente após o commit; leitura individual mantém autenticação.
6. `src/app/api/settings/system/route.ts`: leitura requer sessão administrativa verificada; escrita permanece com MFA e transação.
7. Telas administrativas de usuários, configurações e notificações: cabeçalhos de step-up, campos de motivo/TOTP, limpeza de TOTP e correções React direcionadas.
8. `.codex/config.toml`: atribuição `WA_AKG_API_KEY` retirada da versão corrente; **pode permanecer em commits anteriores**. Não imprimir a chave, revisar histórico e planejar rotação/revogação autorizada antes de publicar.
9. `src/lib/__tests__/admin-directory-read-contract.test.ts`: regressão de contrato para leitura administrativa e criação sob MFA.

## Ambiente e segurança

- MySQL local existente não foi acessado por operações de migração, modificação ou ensaio.
- Imagem isolada MySQL 8.4 não está armazenada como tag local; o volume livre observado em C: foi de aproximadamente 4,4 GB.
- Nenhum container, banco, volume, dado real ou credencial de terceiros foi removido ou modificado.
- Patches de worktrees ainda conflitantes permanecem em snapshots privados sob `%LOCALAPPDATA%\ConectaFlow\B2\preservation-20261109-135337`.
- Logs desta execução: `%LOCALAPPDATA%\ConectaFlow\B2\next-gates-20261109`. Não adicionar os logs brutos ao Git.

## Sequência técnica pendente (menor DAG seguro)

**P1:** corrigir os erros ESLint por componente com testes de comportamento e rerun global; evitar desabilitar regras em massa.

**P2:** inspecionar os 92 conflitos por arquivo/precedência e integrar primeiramente patches de segurança, OAuth, QR, tenancy e réplica sem substituir implementações mais recentes.

**P3:** obter banco MySQL descartável independente (sem reutilizar bases de outros projetos), executar bootstrap V2 virgem, verificar tabelas/chaves e idempotência; reconciliar históricos V1 somente com backups e ensaio restaurável.

**P4:** executar matriz HTTP/Socket com identidades reais de teste, isolamento de dois tenants, OAuth/PKCE, TOTP/QR, API keys e webhooks; validar CORS, dados privados e limites.

**P5:** verificar paridade OpenAPI/Swagger, assets sob contexto, MCP, Next.js build e interfaces administrativas sem Playwright.

**P6:** definir B1 exata, ensaiar upgrade/rollback, revisar R15 e histórico de credenciais, revisar PR draft e obter autorização explícita antes de merge, push, tag, release ou deploy.

**Critério de aceite:** somente `VERIFIED` para cada gate obrigatório, evidências independentes com códigos de saída e cobertura demonstrada. Com qualquer gate obrigatório BLOCKED/FAILED, manter NO-GO.

## Execução seguinte — lint, Prisma real, MCP e OpenAPI

**Origem exata:** branch `release/b2-integration-20261109`, commit de partida `ec0ea27f518788ce4efa76198ece25d7e8bc1724`, mais alterações locais **não commitadas**. Este ciclo não realizou push, merge, tag, release nem deploy.

| Gate | Estado atualizado | Evidência objetiva | Risco residual |
| --- | --- | --- | --- |
| G10 — ESLint global | **VERIFIED** | `node node_modules/eslint/bin/eslint.js .` EXIT=0; 30 erros eliminados | avisos não impeditivos separados; exigem triagem posterior |
| G10 — TypeScript | **VERIFIED** | `node node_modules/typescript/bin/tsc --noEmit` EXIT=0 | estático, não prova os fluxos de runtime |
| G10 — Unitários | **TESTED / VERIFIED** | `npm test` EXIT=0 após correções React; suíte anterior apresentou 284/284 PASS | regressão visual e E2E ainda pendentes |
| G05 — Bootstrap offline | **VERIFIED** | `npm run db:bootstrap:v2:test` EXIT=0 | independente do ensaio MySQL real |
| G05 — Banco virgem V2.1 | **VERIFIED** | MySQL 8.0.40 nativo, datadir do sandbox identificado; 45 tabelas, duas migrações V2, segundo deploy idempotente, verificação SQL posterior, desligamento confirmado | NÃO representa migração de base V1 com dados |
| G03 — Reconciliação de patches | **PARTIAL** | relatório preservado: 92 ocorrências em 82 caminhos únicos; 22 novos arquivos já importados em ciclo anterior | conflito de OAuth, tenancy, sessão, webhooks, Prisma, MCP e segurança exige revisão sem sobrescrita |
| G09 — OpenAPI | **PARTIAL** | auditoria estática: 116 route.ts, 151 combinações método/rota, 86 caminhos OpenAPI, 101 correspondências; 50 gaps API→spec e 13 spec→API | contagens preliminares: alguns endpoints são internos e nomes dinâmicos podem produzir falsos positivos |
| G09 — MCP | **VERIFIED (unitários)** | `node --check` de server/http PASS; `npm ci` do subprojeto EXIT=0, lockfile/HEAD preservados; `node --test`: **12/12 PASS**, EXIT=0 | não prova comunicação real via WhatsApp/MCP remoto |
| G10 — Next.js build | **NOT_VERIFIED** | gerados BUILD_ID, routes-/prerender-/build-manifest.json e 74 páginas estáticas; exit code não confiável com Start-Process sem -Wait | reexecução adiada por espaço livre; erro de `DATABASE_URL` ausente foi registrado durante branding |
| G11–G13 | **BLOCKED / DEFERRED** | B1 sem baseline inequívoca; R15 e upgrade V1 não aprovados | não publicar nem executar migração em banco real |

### Artefatos e correções

- `scripts/release-b2/Fix-React-Lint.mjs`: script de substituições exatas com preflight; 19 arquivos corrigidos inicialmente, além de ajustes finais em componentes React, sem desabilitar regras de lint.
- `src/app/dashboard/labels/page.tsx`: color picker como componente estável fora da renderização pai, com botões e atributos `aria-`.
- `src/lib/branding-server.ts`: no cenário sem `DATABASE_URL` (build estático / instalação nova), retorna configuração de marca pública sem tentar conexão Prisma; a conexão é mantida se a variável existir.
- `scripts/release-b2/Test-PrismaV2-Fresh.ps1`: criação de datadir isolado, verificação de identidade do MySQL por caminho, migração/ledger/idempotência e shutdown; permite reutilizar somente sandbox já criado pelo próprio gate. Não apagar nem limpar diretórios de dados preservados.
- `scripts/release-b2/Test-Build-Safe.ps1`: controle de espaço livre e de processo de build; alterado para usar `System.Diagnostics.Process.Start` em vez de `Start-Process` para capturar código de saída. A alteração do runner teve validação sintática, mas **ainda não foi submetida a um novo Next build**.
- `scripts/release-b2/Check-OpenApiParity.mjs`: compara métodos e padrões estruturais sem expor APIs no documento público; relatório JSON fica apenas em diretório local privado.

### Evidência em disco local

- `%LOCALAPPDATA%\ConectaFlow\B2\lint-cycle-20261109`: execução ESLint/TS e passagem dos 30 erros para zero.
- `%LOCALAPPDATA%\ConectaFlow\B2\post-lint-gates-20261109`: unitários completos e bootstrap offline.
- `%LOCALAPPDATA%\ConectaFlow\B2\mysql-fresh-fe34c48b8e4f\retry-2b0654f3`: ensaio MySQL V2 bem-sucedido; os logs incluem o comprovante do bootstrap.
- `%LOCALAPPDATA%\ConectaFlow\B2\build-20261109-185516`: artefatos e erros do primeiro build, cujo exit code é inconclusivo.
- `%LOCALAPPDATA%\ConectaFlow\B2\openapi-parity-20261109.json`: auditoria detalhada de métodos e rotas.
- `%LOCALAPPDATA%\ConectaFlow\B2\mcp-gates-20261109`: diagnósticos MCP e execução de testes.
- `%LOCALAPPDATA%\ConectaFlow\B2\preservation-20261109-135337`: snapshots privados das worktrees.

### Restrições observadas

O espaço livre na unidade C: caiu para aproximadamente 1 GB durante o build e os ensaios. Não repetir builds pesados nem criar novas bases descartáveis até liberar espaço de forma autorizada. Os sandboxes nativos foram iniciados e parados sem modificar a instância MySQL existente. Não apagar dados, credenciais, volumes ou snapshots. Nenhum procedimento de upgrade V1 ou teste integrado completo de isolamento entre tenants foi realizado nesta fase.

**Decisão:** avanço demonstrado em lint, TypeScript, testes unitários, instalação V2.1 e auditorias estáticas; **RELEASE NO-GO** enquanto persistirem conflitos de integração, R15, upgrade V1, E2E e aceite de build.

### Fechamento do ciclo e conservação de espaço (continuação)

- **Regressão final sobre as alterações correntes:** ESLint global EXIT=0, `tsc --noEmit` EXIT=0 e `npm test` EXIT=0 (**284 PASS, 0 FAIL**). A suíte do MCP também finalizou **12 PASS, 0 FAIL**.
- **Integridade do diff:** `git -c core.safecrlf=false diff --check` EXIT=0 após remover linha vazia excedente no EOF deste relatório. Foram observados 23 arquivos rastreados alterados e quatro scripts novos não rastreados, sem alterações staged. O commit-base `ec0ea27f518788ce4efa76198ece25d7e8bc1724` permanece intacto; não executar commit/push sem autorização específica.
- **Segurança de credenciais:** `.codex/config.toml` não contém atribuição atual de `WA_AKG_API_KEY`. Uma busca por padrões de atribuição no histórico Git encontrou **três commits relevantes**. Revisar exposição e rotacionar/revogar chaves eventualmente comprometidas por procedimento autorizado; não imprimir seus valores. R15 permanece **BLOCKED**.
- **MySQL:** nenhuma instância criada pelo ensaio permaneceu ativa, e a porta TCP de teste 43308 ficou sem listener. Logs e datadirs dos ensaios foram preservados.
- **Disco:** o volume C: chegou a aproximadamente 300 MB livres, bloqueando novas operações pesadas. Após confirmar ausência de processo Next.js na worktree e regra Git de ignore, foram liberados **173 MB exclusivamente do cache gerado em `.next/cache` neste ciclo**. O restante de `.next` e os manifestos foram preservados. Não excluir arquivos de dados nem snapshots; não iniciar outro build ou servidor de integração com o espaço nessa condição.
- **Build:** os artefatos Next.js foram produzidos e 74 páginas estáticas geradas, porém o runner original não capturou exit code confiável. O runner foi corrigido e validado sintaticamente, mas não reexecutado por falta de espaço. Manter **NOT_VERIFIED**, não PASS.
- **OpenAPI:** o confronto estático de 116 arquivos de rota / 151 métodos versus 86 caminhos da especificação apontou 101 coincidências, 50 métodos sem correspondência e 13 métodos somente no spec. Não expor automaticamente rotas internas; validar falsos positivos de caminhos e documentar apenas APIs publicamente suportadas.
- **Integração e publicação:** continuam **PARTIAL/BLOCKED** os 82 caminhos únicos com conflito, upgrade V1 com backup/restore, isolamento entre tenants em dois usuários sintéticos, auditoria R13/R14/R15 e aceite de release. Nenhum merge, push, release ou deploy realizado.

**Próximo gate autorizado mais seguro:** liberar capacidade de disco sem remover dados/snapshots, obter baseline B1 imutável, classificar por contrato os conflitos críticos e ensaiar V1→V2 em cópia isolada com reversão demonstrável antes de qualquer publicação.

### Atualização posterior — build Next.js e smoke HTTP isolado (2026-11-09)

**Origem:** branch `release/b2-integration-20261109`, commit `ec0ea27f518788ce4efa76198ece25d7e8bc1724`, com alterações locais não commitadas preservadas. Esta seção substitui as classificações históricas de build e smoke HTTP acima, sem declarar os gates de release aprovados.

| Gate | Estado | Evidência |
| --- | --- | --- |
| Capacidade de disco | **VERIFIED** | Limpeza do cache npm compartilhado autorizada pelo usuário: `npm cache clean --force` EXIT=0; aproximadamente 4,78 GB recuperados; dependências instaladas, package-lock e Git preservados. |
| Next.js build de produção | **VERIFIED** | `scripts/release-b2/Test-Build-Safe.ps1`, executado no PowerShell 5.1, capturou `next build` EXIT=0 e wrapper EXIT=0. Manifests `BUILD_ID`, `routes-manifest.json`, `build-manifest.json`, `prerender-manifest.json`, `server/app-paths-manifest.json` confirmados e processo encerrado. |
| Traces privados do build | **VERIFIED — somente caminhos** | Inspeção somente leitura de 2.835 arquivos de saída, 168 traces `.nft.json` e 93.450 referências; zero referências a `data/media`, `.remote-desktop`, `.git` ou `.env` e zero caminhos privados no diretório de build. Não prova ausência de todo conteúdo privado incorporado em bytes. |
| HTTP público e controles de acesso sem sessão | **TESTED/VERIFIED no escopo** | Servidor Next.js temporário limitado a `127.0.0.1:43881`, ambiente sanitizado sem DATABASE_URL e MCP desativado; 8/8 respostas esperadas e metadata OAuth validada. |
| Controles HTTP testados | **PASS** | Página inicial 200, descoberta OAuth 200, sessões 401, QR 401, usuários 403, configurações 401, grant `client_credentials` rejeitado com 400 e acesso CORS hostil rejeitado 403 sem reflexão de origem. |
| Encerramento do servidor de teste | **VERIFIED** | PID de teste encerrado; porta 43881 sem listener; nenhum processo Node da worktree B2 em execução após smoke. |
| Integração com banco/tenancy real | **DEFERRED** | Nenhuma identidade, tenant ou dado real foi criado. Os scripts HTTP legados dependem da árvore de migrações V1 e exigem reconciliação antes da execução sobre a candidata V2.1. |

**Evidências locais, separadas do Git:**
- Build: `%LOCALAPPDATA%\ConectaFlow\B2\build-20261109-203455`.
- Ensaio HTTP inicial: `%LOCALAPPDATA%\ConectaFlow\B2\http-readonly-20261109-204259` (7/8; esperava incorretamente 403 para configurações).
- Ensaio HTTP final: `%LOCALAPPDATA%\ConectaFlow\B2\http-readonly-20261109-204409` (8/8; contrato da rota verificado como 401).
- Script temporário reproduzível: `%LOCALAPPDATA%\ConectaFlow\B2\Verify-B2-ReadOnly-Http.ps1`, usando apenas segredos sintéticos efêmeros e sem inicialização de WhatsApp.

**Limitações de aceite:** estes testes não substituem autenticação real, OAuth/PKCE completo, provisionamento MFA, dois tenants isolados, API keys, integração MCP/WhatsApp ponta a ponta, reconciliação V1→V2, testes de rollback ou segurança R13–R15. A release permanece **NO-GO**, sem push, merge ou deploy.

### Execução posterior — V1 reconciliada em sandbox e dois tenants sintéticos

**Novo dossiê canônico:** [10-V1-RECONCILIATION-TENANTS-20261109.md](10-V1-RECONCILIATION-TENANTS-20261109.md). Este registro **substitui o estado DEFERRED anterior para os testes SQL multi-tenant**, mas não declara o isolamento HTTP ponta a ponta aprovado.

- **VERIFIED (sandbox):** reprodução P3018, pré-condições estritas (checksum, coluna, índice, FK, ledger), reconciliação somente em base descartável e continuação para **15/15 migrações V1**; segundo deploy idempotente.
- **VERIFIED (equivalência física):** `prisma migrate diff` entre datasource V1 reconciliada e modelo canônico V2.1 retornou **EXIT=0** (`No difference detected`). O ledger permanece V1; isso **não equivale à conversão automática do histórico**.
- **VERIFIED (backup/restore):** 30 tabelas e 5 migrações iniciais com dois registros sintéticos, checksum idêntico e cópia restaurada preservada antes/depois da reconciliação.
- **VERIFIED (consultas SQL com escopo):** dois usuários e dois tenants sintéticos, com memberships, sessões, contatos e mensagens; matriz **11/11 PASS** para acesso esperado e consultas cruzadas sem resultados.
- **TESTED (política):** 37/37 testes direcionados de RBAC/ABAC, privilégios e escopo de credenciais aprovados; complementam, mas não substituem autenticação HTTP integrada.
- **RELEASE NO-GO:** bases existentes não foram modificadas; faltam B1 inequívoco, migração operacional ensaiada em restauração de base representativa, HTTP autenticado, OAuth/MFA/API keys e revisão R13–R15.

**Evidências privadas:** `%LOCALAPPDATA%\ConectaFlow\B2\v1restore-cab8782932ef`, `%LOCALAPPDATA%\ConectaFlow\B2\v1-lineages-20261109.json` e `%LOCALAPPDATA%\ConectaFlow\B2\reconcile-gates-20261109`. Nenhum push, merge ou deploy foi realizado.
