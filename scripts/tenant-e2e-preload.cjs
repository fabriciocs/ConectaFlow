// Test harness only: provide the Next.js runtime's Node async-local-storage global.
// Node's --require preload intentionally uses CommonJS before Next.js initializes.
// eslint-disable-next-line @typescript-eslint/no-require-imports
globalThis.AsyncLocalStorage = require('node:async_hooks').AsyncLocalStorage;
