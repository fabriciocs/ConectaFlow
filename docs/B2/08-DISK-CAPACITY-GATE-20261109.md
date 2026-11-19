# B2 — Gate de capacidade da unidade C: (2026-11-09)

Estado: **PARTIAL / BLOCKED**. A manutenção não destrutiva concluiu, mas ainda não há espaço suficiente para builds e ensaios pesados.

## Baseline e pré-condições

- Worktree: `C:\repos\WA-AKG-B2-integration`.
- Branch: `release/b2-integration-20261109`.
- HEAD preservado: `ec0ea27f518788ce4efa76198ece25d7e8bc1724`.
- Estado inicial: 27 entradas modified/untracked, staged=0, sem processo Node específico da B2.
- Unidade C: NTFS, Healthy, capacidade aproximada 954 GB.
- Espaço livre no início desta manutenção: cerca de 355 MB, com flutuação por processos externos.

## Operações executadas

1. Diagnóstico somente leitura dos diretórios conhecidos e arquivos de cache.
2. Teste de compactação NTFS em um arquivo de TypeScript de aproximadamente 9 MB. `compact.exe` EXIT=0, atributo Compressed confirmado, SHA-256 idêntico antes/depois; economia observada de aproximadamente 6 MB.
3. Compactação NTFS recursiva iniciada **apenas** em `node_modules` da worktree B2. Por baixa eficiência, foi cancelada pelo operador após cerca de sete minutos, encerrando exclusivamente o processo `compact.exe` pertencente a esta execução. O processo agregador encerrou com EXIT=22 porque a operação completa não terminou. Quatro arquivos amostrados conservaram SHA-256 idêntico; HEAD e contagem de alterações Git também permaneceram iguais. Economia observada até o cancelamento: aproximadamente 125 MB.
4. Compactação direcionada de mais 13 arquivos grandes e não comprimidos (`.js`, `.map`, `.json`) dentro de dependências da B2. 13/13 arquivos com hashes SHA-256 preservados e nenhum erro; ganho adicional de aproximadamente 36 MB.
5. Execução de leitura real das dependências comprimidas via Node: `require('typescript')` e `require('next/package.json')`, EXIT=0.
6. Inventário somente leitura do cache npm `%LOCALAPPDATA%\npm-cache\_cacache`: aproximadamente **4.728,2 MB**, **22.701 arquivos**. Não houve exclusão, limpeza, compactação ou movimentação desse cache compartilhado.

## Resultados e limites

| Gate | Estado | Evidência |
| --- | --- | --- |
| Ambiente, branch, processos | VERIFIED | B2 na branch esperada; nenhum Node da B2 antes da compressão |
| NTFS e teste de compressão | VERIFIED | volume Healthy; arquivo de amostra preservou SHA-256 |
| Compactação dirigida de 13 arquivos | VERIFIED | 13/13 SHA-256 idênticos; ganho medido de 36 MB |
| Compactação recursiva | PARTIAL | interrompida por baixa eficiência, depois de ganho de cerca de 125 MB |
| Compatibilidade das dependências | TESTED | importações TypeScript e Next.js EXIT=0 |
| Espaço para build e integração | **BLOCKED** | medição após ações: cerca de 437–442 MB livres; abaixo da margem operacional necessária |
| Git | VERIFIED | HEAD preservado; nenhum commit, push, merge, reset ou mudança staged |
| Bancos, volumes e snapshots | VERIFIED (escopo da ação) | nenhuma exclusão ou modificação deliberada desses ativos |

## Ação necessária e autorização

**Não iniciar** novo Next.js build, sandbox MySQL, testes integrados com escrita em disco ou operações de migração até restabelecer a margem de segurança. Para este gate, recomenda-se atingir pelo menos **3 GB livres em C:**, preferencialmente **5 GB**, com novo preflight.

O cache npm compartilhado é o candidato de maior potencial observado (cerca de 4,73 GB). A limpeza por `npm cache clean --force` removeria somente dados de cache npm e não o `node_modules` instalado, mas **alteraria a capacidade de instalações offline de outros projetos**. **Exige autorização explícita do usuário**; não executar automaticamente.

Não excluir bancos, diretórios `mysql-fresh-*`, snapshots, logs de evidência, volumes Docker, credenciais, arquivos do usuário ou outras worktrees. Não executar `git clean`, resets destrutivos ou comandos globais de limpeza.

## Evidências locais

- RAW de compactação: `%LOCALAPPDATA%\ConectaFlow\B2\disk-gate-20261109\ntfs-compress.stdout.log` e `ntfs-compress.stderr.log`.
- Registros de gates anteriores: `docs/B2/07-GATES-EVIDENCE-20261109.md`.
- Não houve mudanças em produção, push ou deploy.

**Próximo passo:** obter autorização para limpeza seletiva ou integral de cache compartilhado, ou liberação de espaço pelo usuário; medir novamente o volume C: e só então retomar build com captura confiável do exit code e integração V1→V2.
