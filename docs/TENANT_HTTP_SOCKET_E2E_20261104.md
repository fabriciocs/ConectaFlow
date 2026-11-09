# Gate E — HTTP/Socket.IO e isolamento multi-tenant (2026-11-04)

**Estado: VERIFIED para os cenários sintéticos abaixo; PARTIAL para o gate completo de segurança.**
O ensaio utiliza dois usuários, dois tenants, duas sessões e credenciais geradas somente para teste, incluindo um usuário com membership em ambos os tenants. Nunca utiliza contas reais, sessões WhatsApp reais ou o banco local com dados.

## Execução reproduzível

Em Windows PowerShell 5.1, a partir do repositório de integração:

```powershell
Set-Location C:\repos\WA-AKG-main-integration
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Verify-TenantHttpE2E.ps1
```

O wrapper cria um container efêmero `mysql:8.0` em tmpfs, com porta aleatória vinculada exclusivamente a loopback. Não reutiliza os bancos MySQL em 3306/3307. Exige estado exato da cadeia de 11 migrações concluídas e falha esperada da 12ª, valida a existência de coluna/índice/FK e ausência de dados antes de `migrate resolve --applied`. Finaliza `migrate deploy` e `migrate status` (14 migrações, Tenant e ProcessingResult). O servidor HTTP de testes usa a compilação Next existente e monta exclusivamente o request handler HTTP e Socket.IO, sem subir o gerenciador Baileys/WhatsApp, scheduler, worker, telemetria ou MCP externo.

Arquivos locais do ensaio: `scripts/tenant-e2e-network.ts`, `scripts/tenant-e2e-preload.cjs`, `scripts/Verify-TenantHttpE2E.ps1`. Os registros stdout/stderr são separados e armazenados fora do Git em `%LOCALAPPDATA%\WA-AKG\MigrationSafety\clean-prisma-<id>`. Não imprimir API keys geradas, segredos de autenticação, credenciais de sandbox nem logs sem sanitização.

## Resultados confirmados

Última execução após correções de lint/types do harness: evidências em `%LOCALAPPDATA%\WA-AKG\MigrationSafety\clean-prisma-a49240db7de1`. Resultado `E2E_PROCESS_EXIT=0`, `E2E_VERIFIED checks=28`, `CLEANUP_EXIT=0`.

Os **28 asserts HTTP/Socket.IO** passaram:
- Anônimo bloqueado; duas APIs keys reconhecem somente suas sessões; cabeçalho de tenant incompatível rejeitado.
- Negação cruzada de detalhes das sessões, contatos, mensagens pesquisadas, webhooks e referências de mídia (sem ler arquivos reais).
- OAuth vinculado ao próprio tenant e à sessão concedida; QR proibido, sem transferir poderes globais SUPERADMIN à credencial bearer.
- Respostas API key/OAuth de sessões não incluem QR nem configuração privada; detalhe por API key não oferece pairing code.
- URLs de webhooks são saneadas; header privado e segredo HMAC não aparecem nos retornos bearer.
- **Mesmo usuário em dois tenants:** webhook global do tenant B não é listado pelo tenant A, e uma tentativa DELETE usando chave de escrita A recebe 404; a existência do registro B é conferida no banco efêmero após a operação.
- Socket.IO só permite entrar na sala pública do próprio tenant; API key não entra na sala privada; ao revogar a API key, o evento não é entregue e a sala é abandonada.

## Correções desenvolvidas em resposta ao E2E

1. `src/app/api/sessions/route.ts` e `src/app/api/sessions/[sessionId]/route.ts`: sanitizar dados sensíveis para **todos** os métodos bearer, não somente OAuth; evitar QR/config/pairing code em API keys.
2. `src/app/api/webhooks/[sessionId]/route.ts`: redaction de URL/headers para bearer, filtro por `tenantId` na consulta, preenchimento de `tenantId` na criação.
3. `src/app/api/webhooks/[sessionId]/[id]/route.ts`: redaction de credenciais na resposta, filtro por tenant nas verificações e nos update/delete finais.
4. Harness e wrapper novos registram exclusivamente testes descartáveis; não permitem tráfego externo de WhatsApp.

Após as alterações de aplicação, `npm test` retornou 228 testes aprovados e `npm run build -- --webpack` terminou com código 0 e 66 páginas geradas, usando dependências atualmente disponíveis em junction. O build padrão Turbopack não foi validado com dependências isoladas nesta etapa.

## Fora do alcance — continuam NOT_VERIFIED

- Fluxo completo de login de navegador, cookies reais e SUPERADMIN com TOTP, motivo, elevação e auditoria; o E2E verifica apenas que a API key de um SUPERADMIN **não** adquire privilégio.
- Tráfego WhatsApp real, saída de mensagens, workers e agendadores, entrega de webhooks externos, mídia em bytes e comportamento de múltiplas réplicas Next/Baileys distribuídas.
- Integração final de todas as diferenças nas worktrees OAuth/QR e commercial/mobile.
- Bootstrap convencional `prisma migrate deploy` em banco virgem sem a reconciliação restrita a sandbox; não foi modificado o histórico de migrations.

**Decisão:** gate E VERIFIED nos 28 casos executados, ainda PARTIAL para aprovação de `main`. Não houve push, merge, deploy, mensagens externas ou alteração do banco local com dados.

## Fechamento de qualidade do harness

Após a última rodada E2E, foram corrigidos exclusivamente os tipos TypeScript e uma regra de lint do preload CommonJS de testes, sem modificar a lógica do protocolo ou de autorização. Reexecutados: `npm run lint` — **exit 0**, 0 erros e 13 avisos preexistentes; `tsc --noEmit` — **exit 0**. A suíte E2E foi repetida **após** as correções de tipos/lint e permaneceu com 28/28 verificações aprovadas e cleanup exit 0. Uma correção posterior restringiu-se ao texto informativo da quantidade de fixtures (3 chaves e 3 memberships, em vez de 2), sem alterar cenários de autorização.
