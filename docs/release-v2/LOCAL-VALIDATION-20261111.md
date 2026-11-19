# Prod V2 — validação local da candidata (2026-11-11)

## Identidade e isolamento

- Repositório: `fabriciocs/ConectaFlow`.
- HEAD remoto `release/prod-v2` validado: `1c8427841457f470b751904ccbdf18437e2f8f39`.
- Branch de correção **somente local**: `fix/prod-v2-next-parsed-url-20261111`.
- Commit local de correção: `1aba9456a7ff01b3909e0802df630a7b02f1e12d`.
- Worktree de execução: `C:\repos\ConectaFlow-prod-v2-verify-1c842784`.
- Ambiente: Windows, Node.js 24.22.0, npm 11.19.1.
- Banco de dados: URL sintética intencionalmente inacessível; **nenhuma migração real executada**.
- Instalações: `npm ci --ignore-scripts --no-audit --no-fund --prefer-offline` na raiz e no MCP; ambas concluídas com exit 0.
- Produção, `main` e `release/prod-v1`: sem alteração deliberada. Nenhum push, merge ou deploy neste ciclo.

## Comandos e evidências

| Verificação | SHA/cenário | Resultado observado |
|---|---|---|
| `npm run test:release-v2` | remoto `1c842784` | **TESTED / PASS**, 17/17 testes |
| `npm run mcp:check` | remoto `1c842784` | **TESTED / PASS**, exit 0 |
| `node --test scripts/__tests__/container-start-v2.test.mjs` | remoto `1c842784` | **TESTED / PASS**, exit 0 |
| `npm run mcp:test` | dependências instaladas | **TESTED / PASS**; conjunto com 12 testes |
| `npm run db:bootstrap:v2:test` | banco indisponível; testes unitários puros | **TESTED / PASS**, exit 0 |
| `prisma generate` e `prisma validate` | schema do checkout isolado | **TESTED / PASS** (não é teste de migração) |
| `tsc --noEmit --incremental false` | SHA remoto `1c842784` | **FAILED**: TS2345 no `src/server/index.ts` |
| `tsc --noEmit --incremental false` | correção local `1aba9456` | **TESTED / PASS**, exit 0 |
| `eslint src/server/index.ts` | correção local `1aba9456` | **TESTED / PASS**, exit 0 |
| `npm run lint` | validação geral | **FAILED**, 32 erros e 10 avisos |
| `npm test` | URL de banco sintética inacessível | **FAILED**, 272/273 aprovados; teste OAuth recebeu 429 em vez de 400 |
| `npm run build` | commit local `1aba9456` e ambiente sintético | **TESTED / PASS**, exit 0 |
| `git diff --check` e status Git | worktrees isoladas | **VERIFIED**, sem problemas no diff e checkout principal preservado |

## Diagnóstico do OAuth

O teste `oauth-token-route.test.ts` exige HTTP 400 para `client_credentials` desabilitado. A rota chama `checkOAuthRateLimitDistributed` **antes** de analisar o grant. Esse limitador usa transação Prisma e falha fechado com HTTP 429 quando o armazenamento está indisponível. A execução com conexão sintética inacessível não permite validar a resposta 400. Não foi alterado o comportamento de segurança; o teste depende de sandbox MySQL isolado ou mock confiável.

## Ajuste de tipagem do Next.js

O objeto passado ao `getRequestHandler` continha somente `pathname` e `query`, mas a tipagem atual requer o formato completo `NextUrlWithParsedQuery`. A correção local utiliza `node:url.parse` para completar a estrutura, preservando os valores existentes de `pathname` e `query`. TypeScript, ESLint focal e build passaram após essa alteração. A correção permanece **não publicada**.

## Rastreamento do build

- Arquivos `.nft.json` analisados: **167**.
- Referências de arquivos verificadas: **93.148**.
- Referências a `.env`, `data/media`, `backups` ou `.age-backup-key`: **0**.
- Arquivos de ambiente locais `.env*` relevantes no checkout: **0**.
- Limitação: não demonstra isolamento real de mídia privada, uploads nem ausência de segredos em ambientes com dados reais. O resultado é estático e restrito ao checkout sintético.

## Gates pendentes e decisão

- **BLOCKED — P0:** chave age histórica no Git exige rotação/recriptografia e tratamento autorizado do histórico.
- **FAILED — lint geral:** corrigir 32 erros; validar novamente sem suprimir regras de segurança.
- **BLOCKED — teste OAuth unitário:** reproduzir em MySQL de teste isolado ou fornecer mock controlado.
- **BLOCKED — Prisma/upgrade:** inventário da baseline V1, ensaio restaurável, migrações P3018, rollback.
- **BLOCKED — integração:** 2 tenants, chaves API, OAuth, MFA, superadministrador, WhatsApp e HTTP em sandbox.
- **DEFERRED — publicação:** mudança de servidor somente em branch local; push/merge/release/deploy não executados.
- **Decisão:** `GIT_INTEGRATED / PRODUCTION_NO_GO`.

Este documento registra apenas evidências efetivamente obtidas neste ciclo; sucesso de build e testes estáticos **não** equivale a homologação de produção.
