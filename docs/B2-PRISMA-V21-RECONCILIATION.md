# B2 — Prisma V2.1: reconciliação de identidade WhatsApp

Estado: IMPLEMENTED / TESTED (offline). Migração real: NOT_VERIFIED.
Branch: `release/b2-integration-20261109`. Escopo exclusivamente local.

## Problema

O baseline imutável V2 foi gerado no commit `86b3b0a4c21955e41e311ed9c081665781f79f2b`. O schema canônico posterior passou a conter as tabelas de vinculação de identidade WhatsApp. Sem revisão adicional, o checksum de schema do manifesto deixava de corresponder ao schema atual.

Em Windows, os bytes LF/CRLF do baseline e do schema também podem diferir sem mudança semântica. A verificação agora aceita apenas essas duas representações textuais, mantendo a rejeição de outras alterações.

## Alterações

- `prisma/bootstrap-v2/manifest.json`: schemaVersion 2.1.0, hash do schema atual e referência à revisão.
- `prisma/bootstrap-v2/migrations/20261108120000_add_channel_identity_linking/migration.sql`: cópia byte a byte da revisão aditiva V1, sem modificar o baseline inicial V2.
- `scripts/prisma-bootstrap-v2.mjs`: verificação de hash independente de LF/CRLF, mantendo proteção contra drift.
- `scripts/release-b2/Verify-BootstrapManifest.mjs`: diagnóstico offline de hash do schema e do baseline.
- `src/server/index.ts`: parser completo de URL Node.js, compatível com o handler Next.js.

O diff Prisma da revisão de origem para o schema atual apresentou duas operações CREATE TABLE e nenhuma operação destrutiva. Isso é uma análise estática, não uma migração executada.

## Gates

1. G-MANIFEST: JSON válido, hashes e teste offline aprovados — TESTED.
2. G-V2-FRESH: aplicar V2 em banco MySQL descartável e vazio, verificar ledger, tabelas, constraints e segundo deploy idempotente — PENDING.
3. G-V1-HISTORIES: ensaiar os três históricos V1 com backups restauráveis e dados sintéticos — PENDING.
4. G-TENANT: comprovar isolamento entre tenants, RBAC/ABAC e herança de permissões pelas chaves API — PENDING.
5. G-AUTH: OAuth/PKCE, QR, sessões WhatsApp, MFA/TOTP e autorização em rotas — PENDING.
6. G-QUALITY: typecheck, lint, testes, build, integração HTTP e evidências de segurança — PENDING.
7. G-RELEASE: reconciliação dos patches conflitantes, revisão de alterações, rollback, release notes e aprovação explícita — BLOCKED.

## Restrições

Não executar o bootstrap em bancos existentes sem inventário, backup e ensaio restaurável. Não usar `prisma migrate resolve` para mascarar falhas. Não tocar nos containers ou bancos de outros projetos. Não publicar B2, realizar merge em main ou deploy enquanto os gates obrigatórios estiverem pendentes.

## Evidências locais

Logs: `%LOCALAPPDATA%\ConectaFlow\B2\continuation-20261109`.
Patches preservados: `%LOCALAPPDATA%\ConectaFlow\B2\preservation-20261109-135337`.
Os testes e suas limitações devem ser atualizados conforme resultados reais, não inferidos.
