# Baseline atual do MVP WA-AKG/n8n — 2026-11-22

## Escopo e fonte de verdade

Esta verificação é somente leitura e cobre o checkout `C:\repos\ConectaFlow`,
o diretório `C:\repos\n8n-local` e os endpoints locais observáveis. A
referência de código é a branch `release/prod-v3` no commit
`ef7ccf0956e9cd7da3f7d224d4c6ef37e1114352`.

O checkout histórico `C:\repos\WA-AKG` não existe neste host. O worktree atual
contém o arquivo não rastreado `$null`, preservado sem alteração.

## Evidência observada

| Item | Estado | Evidência |
|---|---|---|
| Checkout canônico | PARTIAL | `release/prod-v3@ef7ccf0`; há `$null` não rastreado. |
| Rotas de job/result | IMPLEMENTED | Existem `processing-jobs`, `processing-results` e ingestão interna no código. |
| OpenAPI | IMPLEMENTED_UNCOMMITTED | `swagger.json` documenta `GET /processing-jobs/{jobId}` e `GET /processing-results/{sessionId}`; alterações locais ainda não commitadas. |
| OAuth/API policy | IMPLEMENTED_UNCOMMITTED | Leituras exigem escopo de leitura e somente `GET` exato; alterações locais ainda não commitadas. |
| API session scope | IMPLEMENTED_UNCOMMITTED | `jobId` é resolvido para a sessão dentro do tenant da credencial antes da checagem de escopo; alterações locais ainda não commitadas. |
| MCP | IMPLEMENTED_UNCOMMITTED | MCP expõe somente as leituras autorizadas e mantém escrita bloqueada; alterações locais ainda não commitadas. |
| Docker/n8n | PARTIAL/BLOCKED | Docker daemon responde e somente `qdrant-local` está ativo; `docker compose config --quiet` passa, mas n8n não foi iniciado e os tokens requeridos estão ausentes. |
| Worker de áudio | PARTIAL/BLOCKED | Teste nativo do contrato passou 2/2; worker HTTP ainda não está ativo em `127.0.0.1:8765`. |
| API local | NOT VERIFIED | `127.0.0.1:43000/wa-akg/api/health` retornou 404 HTML; não é um healthcheck válido. |
| Tokens n8n | BLOCKED | `.env` não contém `AUDIO_WORKER_TOKEN` nem `WA_AKG_RESULT_WEBHOOK_TOKEN`. |
| Plugin EGM | NOT VERIFIED | `egm@openai-curated-remote` não expôs ferramenta utilizável nesta sessão. |

## Estado dos gates

- G0: `PARTIAL` — referência e runtime foram rechecados, mas a documentação
  histórica ainda precisa ser reconciliada com este snapshot.
- G1: `PARTIAL` — contratos existem; autenticação integrada do webhook e
  matriz HTTP ainda não foram executadas.
- G2: `PARTIAL/BLOCKED` — código e migrações existem; falta ensaio atual em
  MySQL descartável na referência canônica.
- G3: `BLOCKED` — Docker, n8n, worker e tokens locais não estão disponíveis.
- G4: `PARTIAL/BLOCKED` — rotas existem; isolamento HTTP/OAuth com duas
  identidades ainda não foi comprovado neste SHA.
- G5: `PARTIAL` — WP-1 passou nos testes focados: `mcp:check`, 14 testes MCP,
  8 testes OAuth, `node --check` e `git diff --check`; falta a prova HTTP
  com duas identidades/tenants e o fluxo real de runtime.
- G6: `BLOCKED/NO-GO` — não há evidência de E2E, build/release e operação atual.

## Próximo trabalho autorizado

1. Revisar e manter o patch WP-1 local até a decisão de commit; não declarar
   release enquanto estiver apenas no working tree.
2. Executar WP-2 em banco descartável, sem tocar `wa_akg`.
3. Só depois de tokens locais e Docker autorizados, executar WP-3.
4. Executar WP-4 com duas identidades/tenants e WP-5 com build, testes,
   contratos, E2E e reconciliação documental; não promover claims históricos
   para `VERIFIED` automaticamente.

## Evidência adicional de WP-1

Os seis arquivos de WP-1 foram integrados no checkout canônico a partir de
worktrees isoladas, sem commit, push ou merge. As validações locais passaram:

- `npm.cmd run mcp:check` — PASS;
- `npm.cmd --prefix mcp\\wa-akg-mcp test` — PASS, 14/14;
- `npx.cmd tsx --test src\\lib\\__tests__\\oauth-api-policy.test.ts` — PASS, 8/8;
- `node --check mcp\\wa-akg-mcp\\src\\server.mjs` — PASS;
- `git -c core.safecrlf=false diff --check` — PASS.

Validação adicional do runtime local, sem iniciar serviços:

- `docker compose config --quiet` — PASS, com avisos de variáveis de token
  ausentes;
- `audio-worker\\.venv\\Scripts\\python.exe -m unittest discover -s tests -v`
  executado em `audio-worker` — PASS, 2/2.
- `npm.cmd test` — PASS, 287/287;
- `npx.cmd tsc --noEmit --pretty false` — PASS;
- `npm.cmd run lint` — PASS, 0 erros e 2 warnings não bloqueantes;
- `npm.cmd run build` — PASS, build Next concluído e rotas de processamento
  presentes no inventário gerado.

Correções de G6 integradas antes da suíte completa desta fase:

- teste de catálogo i18n compatível com ES modules;
- campos de step-up MFA nas telas de usuários e configurações, com limpeza do
  TOTP em memória;
- guarda de método no gate administrativo, mantendo GET apenas para operações
  de leitura;
- teste do rate-limit OAuth alinhado à rejeição antecipada de
  `client_credentials`;
- tipo de auditoria `Notification` incluído no contrato administrativo.

Esses resultados validam contratos e guardas locais, não provam persistência,
execução do n8n, worker de áudio, HTTP live ou isolamento de produção.

Nenhum serviço foi iniciado, nenhum segredo foi exibido e nenhuma migração,
publicação, ativação, mensagem ou alteração externa foi realizada nesta coleta.
