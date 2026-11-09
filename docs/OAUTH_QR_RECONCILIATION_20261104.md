# Matriz de reconciliação OAuth, QR e Socket.IO — 2026-11-04

**Escopo:** comparação somente leitura das worktrees antigas `WA-AKG-qr-fix` e `WA-AKG-oauth-hardening-2` contra `integration/wa-akg-main-20261104`. Não houve cópia ou descarte dessas alterações neste gate. Classificações abaixo referem-se aos trechos inspecionados, não a todas as diferenças dessas worktrees.

| Domínio / arquivos | Implementação atual | Origem antiga | Decisão |
| --- | --- | --- | --- |
| `src/server/socket.ts` (salas) | Usa salas `tenant:<id>:session:public/private:<sessionId>`, bind de tenant na sessão e rechecagem de membership/grants/credencial a cada emissão | Adiciona salas `session:public/private:<sessionId>` sem prefixo de tenant e libera sala privada ao SUPERADMIN por papel | **CURRENT_WINS**. Não copiar versão antiga; perde controles tenant-bound |
| `src/server/socket.ts` (API keys) | Valida chave de tenant, escopo `api:read`, revogação/expiração e seleção de tenant | Passa a validar chave e remover chave na query string, mas não conserva o mesmo contexto de tenant | **ALREADY_COVERED** nos trechos observados; verificar em teste real |
| `src/modules/whatsapp/instance.ts` | Atualizações públicas contêm somente status; QR e pairing code trafegam pela sala privada com rechecagem de acesso; sessão e escrita vinculadas ao tenant | Introduz salas privadas e normalização de telefone em lógica anterior a tenancy | **CURRENT_WINS** nesses pontos |
| `src/app/api/sessions/[sessionId]/route.ts` | `canAccessSession(user,request,id)`, sanitização OAuth, não revela pairing code a OAuth bearer | Sanitização OAuth e ocultação de pairing code já propostas, mas chamadas legadas `canAccessSession(user.id,user.role,id)` | **ALREADY_COVERED** para sanitização; não copiar assinatura legada |
| `src/app/api/oauth/authorize/decision/route.ts` | Exige tenant selecionado, membership ativa, autorização vinculada ao tenant e capacidades READ/WRITE | Lógica anterior permitia SUPERADMIN selecionar sessões por papel em nome de outros usuários | **CURRENT_WINS**: não transferir privilégios de plataforma para OAuth bearer |
| `src/lib/oauth/service.ts` | `approveAuthorizationRequest` exige tenant ativo e propriedade da sessão dentro da transação; concessão/código/token transportam `tenantId` | Implementação anterior introduz capacidades de sessão sem o vínculo completo de tenant | **CURRENT_WINS** nos trechos conferidos; revisar diferenças restantes manualmente |
| DCR/CIMD/discovery, QR frontend e workers | Há alterações adicionais e testes em múltiplas worktrees | Não foi concluída a reconciliação linha a linha | **DEFERRED** até provas dirigidas de compatibilidade e E2E |

## Evidências executadas

- `npm test` — **228 PASS / 0 FAIL** na worktree de integração (2026-11-04).
- `npm run mcp:test` — **8 PASS / 0 FAIL**.
- `npm run replica:harness -- --target C:\repos\WA-AKG-main-integration` — **exit 0**, simulação HTTP/MCP de dois processos com autenticação bearer, audience, isolamento entre usuários e afinidade de réplica.
- Esses testes **não** comprovam runtime HTTP/Socket.IO/WhatsApp real com duas identidades e banco de dados isolado.

## Próxima validação obrigatória

Criar um sandbox HTTP com banco MySQL efêmero e identidades sintéticas de dois tenants, sem mensagens externas nem contas reais. Confirmar respostas 401/403/404 para tentativas cruzadas e payloads sem QR/pairing code, além de grants OAuth tenant-bound. Conferir superadministrador somente em contexto privilegiado com MFA, razão e trilha de auditoria. Integrar alterações restantes das worktrees somente quando houver comportamento único não coberto e teste direcionado.

**Proibições de integração:** não copiar arquivos inteiros de branches antigas; não autorizar acesso a mídia/QR por papel global; não dar bypass de tenant a bearer OAuth; não executar Git reset/clean/rebase, merge ou push sem os gates.
