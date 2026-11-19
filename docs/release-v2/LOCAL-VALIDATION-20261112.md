# ConectaFlow — gates de homologação Prod V2.1 (2026-11-12)

**Branch de trabalho local:** `fix/prod-v2-next-parsed-url-20261111` em `C:\repos\ConectaFlow-prod-v2-verify-1c842784`.
**HEAD prévio:** `31e27835e186a6f0a573f94c1e9ef22540cc9c64`.
**Release remota:** `release/prod-v2`, SHA `1c8427841457f470b751904ccbdf18437e2f8f39`.
**Decisão:** `LOCAL_STATIC_TESTS_PASSED / PRODUCTION_NO_GO`. Nada foi publicado ou implantado.

## 1. Correções locais implementadas

- Lint: correção de 32 erros e 10 avisos sem desativar regras. Tratamentos React Hooks, componentes estáveis, referências durante a renderização, imports e uso de `next/image` sem alterar a origem de assets.
- OAuth: `src/lib/__tests__/oauth-token-route.test.ts` usa mock limitado à transação do rate limiter. Cobre HTTP 400 para grant desabilitado e HTTP 429 com armazenamento indisponível. A implementação de produção permanece fail-closed.
- Bootstrap Prisma: `sha256Canonical` normaliza CRLF/LF para checksums de SQL/schema versionados; registros de migração aceitam tanto o hash bruto como o canônico, rejeitando alterações reais.
- Prisma V2.1: manifesto com `schemaVersion=2.1.0`, hash canônico atual e hash anterior preservado; migração aditiva `20261108120000_add_channel_identity_linking` espelhada da V1, com hash pinado e verificação cruzada. SQL e checksum da baseline V2.0 foram preservados.
- Teste unitário de checksums adiciona fixture sintética CRLF e confirma rejeição de SQL adulterado. Nenhum schema existente foi modificado.

## 2. Comandos realmente executados

| Comando ou inspeção | Estado | Evidência |
|---|---|---|
| `eslint . --max-warnings 0` | VERIFIED | exit 0; zero erros e avisos |
| `npm test` | TESTED | exit 0 |
| `npm run mcp:test` | TESTED | exit 0 |
| `npm run db:bootstrap:v2:test` | TESTED | exit 0 |
| `npm run test:release-v2` | TESTED | primeira execução sob carga: 16/17, timeout de 30 s em `plan`; repetição isolada: exit 0 |
| `tsc --noEmit --incremental false` | VERIFIED | exit 0 |
| `prisma validate --schema prisma/schema.prisma` | VERIFIED | exit 0 |
| `npm run build` | TESTED | exit 0 com ambiente sintético e telemetria desativada |
| `git diff --check` | VERIFIED | exit 0 |
| Rastreamento `.next/**/*.nft.json` | TESTED | 167 arquivos; 93.185 referências; zero caminhos sensíveis monitorados |
| `node scripts/prisma-bootstrap-v2.mjs` sem `--deploy` | VERIFIED | leitura da base restaurada: V1, 43 tabelas, 14 migrações, zero erros de checksum |
| `prisma migrate diff` contra base restaurada | VERIFIED | 2 `CREATE TABLE`, 6 relações FK; nenhum `DROP` entre comandos detectados |

**Logs locais da matriz:** `C:\Users\fabri\AppData\Local\Temp\ConectaFlow-v2-final-regression-20261112-180612`.
**Reteste release:** `C:\Users\fabri\AppData\Local\Temp\ConectaFlow-v2-release-retest-20261112-181620`.

## 3. Gates operacionais bloqueados

### R1 — upgrade V1→V2 e rollback: BLOCKED

Fonte preservada: banco local `conectaflow_restore_20261111_201357_new`, restaurado anteriormente; 43 tabelas e 14 migrações Prisma concluídas. A inspeção e o diff foram **somente leitura**.

A tentativa de criar um banco isolado de ensaio falhou: a credencial específica do restore não possui privilégio de `CREATE DATABASE`; `MySQL80` está operacional e `read_only=0`. Nenhum banco de ensaio foi criado. A senha da `.env` não autenticou com essa instalação; não houve tentativa de elevação ou alteração de grants.

**Desbloqueio:** operador deve provisionar um banco novo e vazio, com permissão restrita para migrações, distinto da base restaurada e da produção. Em seguida copiar a baseline, validar quantidade de linhas por tabela, executar `prisma-bootstrap-v2.mjs --deploy --expect-db <banco-isolado> --allow-legacy-deploy`, repetir para idempotência, confirmar schema e ensaiar recuperação de outro clone. Jamais executar esse ensaio sobre a origem restaurada.

### S1 — identidade privada age histórica: P0 / BLOCKED

O repositório `fabriciocs/ConectaFlow` está público. Há objeto histórico `backups/.age-backup-key`, ainda alcançável no Git (dois commits e quatro associações com refs remotas). A chave local `C:\repos\.age-backup-key` **corresponde ao blob histórico** (comparação por hash, nenhum valor secreto impresso).

No repositório privado `fabriciocs/system-backups` há um release com um artefato criptografado `.age` de 14.112.658 bytes. Não foi comprovado que o artefato utiliza a identidade exposta; essa dependência deve ser verificada em ambiente seguro antes de recriptografar.

**Desbloqueio:** inventário de destinatários e ativos, nova identidade age em ambiente confiável, recriptografia de cópias com validação de restore, troca dos destinatários configurados, auditoria de acesso e limpeza coordenada das refs/histórico após autorização específica. Não excluir identidades antigas antes de comprovar recuperação. Nada foi rotacionado ou exposto nesta execução.

### T1 — dois tenants HTTP, OAuth, API keys, perfis, MFA: BLOCKED

A suíte unitária com políticas multi-tenant, privilégios, scopes, OAuth e TOTP passou. **Não** houve teste HTTP integrado com dois tenants em MySQL isolado, nem prova de autorização ponta a ponta ou fluxos reais de sessão.

**Desbloqueio:** banco de teste provisionado, fixtures sintéticas em tenants independentes, roles globais USER/STAFF/SUPERADMIN e papéis por tenant OWNER/ADMIN/MEMBER/VIEWER, chaves API e grants OAuth com scopes distintos, TOTP, testes de acesso cruzado negado (inclusive contorno por ID), testes positivos no mesmo tenant, auditoria e ausência de vazamento de dados. Nenhum envio de WhatsApp real.

## 4. Preservação e decisão

A worktree principal `C:\repos\ConectaFlow` permaneceu limpa. As mudanças deste ciclo estão apenas na branch e na worktree isoladas, **não commitadas**, sem staging, push, merge, release, deploy, edição de credenciais, limpeza de histórico ou migrações em bases existentes. O sucesso dos testes estáticos não homologa comportamento visual, sessões reais, dados privados no runtime ou upgrade.

**Decisão: `PRODUCTION_NO_GO`** enquanto os gates R1, S1 e T1 não forem testados e verificados com autorização, evidência de segurança e rollback.
