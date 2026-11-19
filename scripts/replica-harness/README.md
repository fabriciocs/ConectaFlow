# Harness determinístico de duas réplicas MCP

Este diretório contém somente novos testes/scripts. O harness carrega o handler MCP existente de um checkout-alvo e inicia dois processos Node independentes, cada um com seu próprio `Mcp-Session-Id` em memória.

## Execução

Na worktree do harness:

```text
node scripts/replica-harness/run.mjs --target C:\repos\WA-AKG
```

Para registrar os pré-requisitos de uma prova completa sem iniciar nada:

```text
node scripts/replica-harness/real-preflight.mjs --target C:\repos\WA-AKG
```

O argumento `--target` é documentado para clareza; o script também aceita `WA_AKG_HARNESS_TARGET_REPO`. A implementação atual usa a variável de ambiente quando fornecida e, na ausência dela, assume o checkout irmão `C:\repos\WA-AKG`.

O comando não conecta em MySQL, Redis, WhatsApp, ngrok, ChatGPT/Cloud ou qualquer endpoint externo. Cada processo possui:

- um backend OAuth/API sintético em `127.0.0.1`;
- tokens e sessões fixos, sem valor de produção;
- bloqueio explícito de qualquer `fetch` que não seja loopback;
- respostas de `/sessions` limitadas ao usuário sintético correspondente.

## O que é provado

O script importa o `mcp/wa-akg-mcp/src/http.mjs` do checkout-alvo e verifica em dois processos reais:

1. bearer obrigatório e metadata de recurso protegido;
2. audience/resource MCP estrita;
3. uma sessão criada na réplica A não é aceita na réplica B;
4. um usuário não pode reutilizar a sessão de outro usuário na mesma réplica;
5. uma réplica pode criar sua própria sessão para o mesmo usuário sem colisão;
6. cada usuário recebe apenas sua fixture sintética;
7. a inicialização MCP não chama `POST /sessions` nem cria sessão WA-AKG implicitamente.

O resultado `TESTED` significa que estes invariantes foram exercitados contra o handler MCP atual, em processos separados.

O preflight de réplica completa sempre é somente-leitura e retorna `NOT_VERIFIED` até que todos os pré-requisitos estejam presentes; ele não tenta corrigir a infraestrutura automaticamente.

## Limite da prova de múltiplas réplicas reais

Este harness não afirma que duas réplicas completas de WA-AKG estão prontas. A prova real exigiria, simultaneamente:

- duas instâncias do servidor Next/Socket.IO compilado;
- banco MySQL de teste isolado com todas as migrações aplicadas;
- Redis autenticado/TLS compartilhado para o adapter Socket.IO;
- proxy com afinidade para o handshake Socket.IO ou transporte WebSocket-only;
- afinidade do `Mcp-Session-Id` para o handler MCP, que atualmente mantém transports em memória;
- `WA_AKG_AUTH_STATE_KEY` de teste e uma fixture de AuthState, sem credencial WhatsApp real;
- observação dos leases distribuídos sem iniciar uma sessão WhatsApp real.

Sem esses serviços, um teste verde de unidade ou de handler não demonstra coordenação entre réplicas, Redis pub/sub, lease de Baileys ou failover. O harness portanto deixa essa parte explicitamente `NOT_VERIFIED`; ele não cria banco, migra schema, inicia Docker/Redis, pareia WhatsApp ou usa dados reais para fabricar uma aprovação.
