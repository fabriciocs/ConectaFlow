# Recuperação controlada de instalação limpa Prisma (MySQL 8.0)

## Situação e alcance

A migração histórica `20261031000000_inbound_event_receipts` já cria `InboundEvent.messageId`, `inbound_event_message_idx` e `InboundEvent_messageId_fkey`. A migração subsequente `20261031100000_add_inbound_event_message_id` repete esses objetos, causando `P3018` quando `prisma migrate deploy` parte de uma base vazia.

**Não editar migrations históricas já aplicadas, seus checksums, nem o banco com dados.** Não executar `prisma migrate reset`, `db push` ou `migrate resolve` indiscriminadamente. Um `migrate deploy` padrão ainda não é autossuficiente na instalação limpa: este documento descreve um procedimento **restrito ao sandbox**, não um reparo automático para produção.

## Verificador reproduzível — PowerShell 5.1

```powershell
Set-Location C:\repos\WA-AKG-main-integration
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Verify-CleanPrismaRecovery.ps1
```

O script usa uma imagem `mysql:8.0` pré-existente/baixada pelo Docker, com `--tmpfs` de dados, nome exclusivo e porta aleatória vinculada somente a `127.0.0.1`. Rejeita as portas 3306 e 3307. Cria unicamente `wa_akg_clean_test` dentro do container efêmero. A URL e a senha de banco são geradas na memória e usadas apenas no processo de teste. O script não lê `.env` nem se conecta aos bancos locais preexistentes.

O fluxo: (1) tenta `migrate deploy`; (2) caso apareça o P3018 **na migração exata**, exige 11 migrações previamente concluídas e 1 falha, coluna/índice/FK correspondentes exatamente, e zero registros de negócios; (3) somente então executa `migrate resolve --applied` para a migração redundante **dentro do container temporário**; (4) conclui `migrate deploy`, exige `migrate status` sem pendências e confirma `14:1:1` para migrações terminadas, tabela Tenant e tabela ProcessingResult; (5) encerra/remove somente o container criado por ele.

Arquivos de evidência de cada execução ficam em `%LOCALAPPDATA%\WA-AKG\MigrationSafety\clean-prisma-<identificador>`, fora do repositório. Nunca publicar logs contendo conexão, credenciais ou dados pessoais. Após qualquer falha, verificar `CLEANUP_EXIT` antes de iniciar outra tentativa.

## Verificações obtidas em 2026-11-04

Foram executadas duas validações positivas isoladas: a primeira diretamente da pasta de evidências e a segunda usando o script dentro do repositório. Na segunda execução:

- A tentativa inicial reproduziu P3018 (esperado), com evidência `PRECHECK=1:1:1:1:11`.
- `resolve_EXIT=0`, `deploy_EXIT=0`, `status_EXIT=0`.
- `SCHEMA_COUNTS=14:1:1`, `RESULT=VERIFIED_ISOLATED`, `CLEANUP_EXIT=0`.
- O Docker foi inspecionado após a execução e o container temporário não permaneceu ativo.

## Próximos gates

1. Implementar e testar um fluxo de bootstrap explícito para instalações novas, com controles equivalentes, antes de declarar `prisma migrate deploy` padrão como funcional.
2. Provar migrações em banco legado restaurado com verificação de checksums, FKs, contagens e preservação de dados; não repetir o backfill de 40.560 registros.
3. Executar autenticação HTTP/E2E de dois tenants distintos em banco isolado. Abranger OAuth, API keys, MCP, sessões, mídia, webhooks, Socket.IO, workers e ações privilegiadas com MFA e auditoria.
4. Resolver as alterações conflitantes das worktrees OAuth e QR mantendo autorização tenant-bound. Nenhum merge ou deploy antes desses gates.
