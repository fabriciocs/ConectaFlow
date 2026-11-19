# Gate administrativo HTTP real — 2026-11-04

## Resultado: VERIFIED dentro do escopo testado

Worktree: `C:\repos\WA-AKG-main-integration`, branch `integration/wa-akg-main-20261104`. Testes locais sem sessão WhatsApp ou dados pessoais reais. Docker Desktop/Linux Engine estava funcional no momento do ensaio; containers preexistentes do projeto `memorizacao-mvp` foram preservados.

A execução final de `powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts\Verify-AdminHttpE2E.ps1` terminou com **exit 0**: 17/17 asserts HTTP reais aprovados, `E2E_PROCESS_EXIT=0`, `SCHEMA_COUNTS=14:1:1`, `CLEANUP_EXIT=0`.

**Evidência final:** `%LOCALAPPDATA%\WA-AKG\MigrationSafety\clean-prisma-0f2851246a36`. Os logs do processo de rede ficam em `network-e2e.stdout.log` e `network-e2e.stderr.log` separados dos logs Prisma `first/resolve/deploy/status`. Logs não devem ser compartilhados sem inspecionar/redigir eventuais dados sensíveis.

### Casos testados

1. Anônimo não lista usuários administrativos.
2. Auth.js rejeita token CSRF adulterado no login por credenciais.
3. Login real de seis contas sintéticas em `/api/auth/csrf`, `/api/auth/callback/credentials` e `/api/auth/session` com cookies emitidos e reutilizados.
4. Usuário comum não lista usuários; SUPERADMIN verificado com sessão pode listar.
5. Falta de TOTP/justificativa impede mutação.
6. TOTP incorreto impede mutação.
7. Origem HTTP divergente impede mutação.
8. **Origem ausente em mutação também é recusada** (endurecimento feito neste gate).
9. Usuário comum não adquire privilégio mesmo enviando cabeçalhos com formato MFA.
10. Credencial API bearer, mesmo com cookie válido presente, não é autorizada a elevar privilégios.
11. TOTP válido permite salvar configurações globais, confirmado no Prisma, com `AdminAccessEvent` de resultado ALLOWED e `requestId`.
12. Reutilização do mesmo passo TOTP é negada sem duplicar auditoria de autorização.
13. Criação de usuário com registro de auditoria e `resourceId` correspondente.
14. Edição de usuário com auditoria e alteração persistida.
15. Broadcast sintético de notificações gravado e auditado.
16. Exclusão de usuário sintético, verificada por consulta Prisma, com auditoria e ID do recurso.
O item 4 reúne dois asserts distintos (negação para usuário comum e leitura autorizada para SUPERADMIN), totalizando 17 verificações HTTP.

Cada teste usa conta/cookie/chave TOTP gerados exclusivamente no processo de teste. O script grava apenas resultados, nunca senhas, TOTP ou cookies.

### Isolamento

O wrapper cria somente `mysql:8.0` em `tmpfs`, com porta local dinâmica diferente de 3306/3307 e base `wa_akg_clean_test`. A migração histórica `20261031100000_add_inbound_event_message_id` falha em banco virgem por coluna já existente; a reconciliação `prisma migrate resolve --applied` só acontece após validar precheck exato `1:1:1:1:11`, tabelas sem dados e container temporário. Em seguida foram verificadas 14 migrações e tabelas Tenant e ProcessingResult. **Não é uma solução geral para produção nem corrige o bootstrap padrão de banco virgem.**

O teste multi-tenant HTTP/Socket.IO também foi repetido: 28/28 asserts aprovados, exit 0 e cleanup 0, em `%LOCALAPPDATA%\WA-AKG\MigrationSafety\clean-prisma-f0481cb30ab9`. Essa execução foi anterior à alteração específica para exigir Origin em POST privilegiado; rotas multi-tenant do ensaio não foram modificadas por ela.

### Verificações estáticas

Depois das alterações finais: `npm test` 234/234; `npm run lint` exit 0 (13 avisos preexistentes, zero erros); `tsc --noEmit` exit 0; `git diff --check` exit 0. O build `npm run build -- --webpack` terminou exit 0 e gerou 66 páginas após o endurecimento da verificação Origin; warnings opcionais de FFmpeg/sensores continuam.

## Limites e NO-GO para main

- Formulários de usuários, settings e notificações foram compilados; **não houve exploração visual do navegador**. O teste HTTP exerce as respectivas APIs.
- Não foram testados provisionamento real de `WA_AKG_ADMIN_TOTP_KEYS`, onboarding de MFA para contas reais, recuperação/troca de autenticador, remoção de SUPERADMIN sob concorrência, e-mail de reverificação, SMTP ou notificações Socket.IO em broadcast real.
- A migração padrão Prisma em base virgem permanece pendente, sem alterar scripts aplicados em produção.
- Reconciliação OAuth/QR, workers, autenticação de WhatsApp real, integrações externas, multi-réplica completa e build Turbopack isolado continuam fora do escopo.
- Nenhum commit, push, merge ou deploy foi executado. Mudanças originais do usuário continuam preservadas. Decisão: **gate administrativo VERIFIED nos 17 casos; integração completa para main ainda NO-GO**.

## Próximo gate recomendado

Priorizar resolução segura e versionada do bootstrap Prisma em banco virgem, preservando checksums/histórico de instalações existentes, seguida da revisão das worktrees OAuth/QR e E2E de sessão de navegador com interface. Exigir testes e autorização específica antes de qualquer merge, push ou operação externa.
