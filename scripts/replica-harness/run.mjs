import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { createInterface } from "node:readline";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

const harnessRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const defaultTarget = path.resolve(harnessRoot, "..", "WA-AKG");
const targetArgumentIndex = process.argv.indexOf("--target");
const targetArgument = targetArgumentIndex >= 0 ? process.argv[targetArgumentIndex + 1] : undefined;
const targetRepo = path.resolve(targetArgument || process.env.WA_AKG_HARNESS_TARGET_REPO || defaultTarget);
const publicOrigin = "https://replica-harness.invalid";
const resource = `${publicOrigin}/wa-akg/mcp`;
const childScript = path.join(harnessRoot, "scripts", "replica-harness", "replica-child.mjs");
const tokens = {
  userA: "harness-token-user-a-read",
  userB: "harness-token-user-b-read",
  wrongAudience: "harness-token-user-a-wrong-audience",
};

function responseText(response) {
  return response.text();
}

async function http(url, options = {}) {
  const response = await fetch(url, options);
  const text = await responseText(response);
  return { response, text };
}

function mcpBody(id, method, params = {}) {
  return JSON.stringify({
    jsonrpc: "2.0",
    id,
    method,
    params,
  });
}

async function initializeRequest(baseUrl, token, clientName) {
  return http(`${baseUrl}/mcp`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
      Accept: "application/json, text/event-stream",
    },
    body: mcpBody(1, "initialize", {
      protocolVersion: "2025-03-26",
      capabilities: {},
      clientInfo: { name: clientName, version: "deterministic-harness" },
    }),
  });
}

async function initialize(baseUrl, token, clientName) {
  const result = await initializeRequest(baseUrl, token, clientName);
  assert.equal(result.response.status, 200, result.text);
  const sessionId = result.response.headers.get("mcp-session-id");
  assert.ok(sessionId, "initialize must return Mcp-Session-Id");
  return { ...result, sessionId };
}

async function mcpCall(baseUrl, token, sessionId, id, method, params = {}) {
  return http(`${baseUrl}/mcp`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Mcp-Session-Id": sessionId,
      "Content-Type": "application/json",
      Accept: "application/json, text/event-stream",
    },
    body: mcpBody(id, method, params),
  });
}

async function waitForReady(child, label, stderr = () => "") {
  const lines = createInterface({ input: child.stdout });
  const ready = new Promise((resolve, reject) => {
    let settled = false;
    const cleanup = () => {
      clearTimeout(timer);
      lines.removeListener("line", onLine);
    };
    const finish = (callback, value) => {
      if (settled) return;
      settled = true;
      cleanup();
      callback(value);
    };
    const onLine = line => {
      try {
        const value = JSON.parse(line);
        if (value.kind === "ready") {
          finish(resolve, value);
        }
      } catch {
        // Child stdout is intentionally ignored unless it contains the ready record.
      }
    };
    const timer = setTimeout(() => finish(reject, new Error(`${label} did not become ready within 10 seconds${stderr() ? `: ${stderr()}` : ""}`)), 10_000);
    lines.on("line", onLine);
  });
  return { ready: await ready, lines };
}

function startReplica(replicaId) {
  const child = spawn(process.execPath, [childScript], {
    cwd: harnessRoot,
    env: {
      ...process.env,
      WA_AKG_HARNESS_TARGET_REPO: targetRepo,
      HARNESS_REPLICA_ID: replicaId,
      HARNESS_RESOURCE: resource,
      HARNESS_MCP_PORT: "0",
      HARNESS_API_PORT: "0",
      NODE_ENV: "test",
    },
    stdio: ["ignore", "pipe", "pipe"],
  });
  let stderr = "";
  child.stderr.on("data", chunk => { stderr += String(chunk).slice(-4000); });
  return { child, stderr: () => stderr };
}

async function stopReplica(replica) {
  if (replica.child.exitCode !== null || replica.child.signalCode !== null) return;
  const exited = once(replica.child, "exit");
  replica.child.kill("SIGTERM");
  try {
    await Promise.race([
      exited,
      new Promise((_, reject) => setTimeout(() => reject(new Error("replica did not stop cleanly")), 3_000)),
    ]);
  } catch {
    // The PID belongs to this harness child; force only that exact process so
    // a failed test cannot leave a local fixture server behind.
    replica.child.kill();
    await Promise.race([exited, new Promise(resolve => setTimeout(resolve, 1_000))]);
  }
}

async function main() {
  const first = startReplica("replica-a");
  const second = startReplica("replica-b");
  let firstReader;
  let secondReader;
  try {
    firstReader = await waitForReady(first.child, "replica-a", first.stderr);
    secondReader = await waitForReady(second.child, "replica-b", second.stderr);
    const firstBase = `http://127.0.0.1:${firstReader.ready.port}`;
    const secondBase = `http://127.0.0.1:${secondReader.ready.port}`;

    const unauthenticated = await http(`${firstBase}/mcp`);
    assert.equal(unauthenticated.response.status, 401);
    assert.match(unauthenticated.response.headers.get("www-authenticate") || "", /oauth-protected-resource/);

    const wrongAudience = await initializeRequest(firstBase, tokens.wrongAudience, "wrong-audience");
    assert.equal(wrongAudience.response.status, 401, wrongAudience.text);

    const firstUserA = await initialize(firstBase, tokens.userA, "user-a-on-replica-a");
    const firstSessionId = firstUserA.sessionId;

    const firstTools = await mcpCall(firstBase, tokens.userA, firstSessionId, 2, "tools/list");
    assert.equal(firstTools.response.status, 200, firstTools.text);
    assert.match(firstTools.text, /wa_akg_server_info/);
    assert.match(firstTools.text, /wa_akg_get_sessions/);

    const crossReplica = await mcpCall(secondBase, tokens.userA, firstSessionId, 3, "tools/list");
    assert.equal(crossReplica.response.status, 404, crossReplica.text);
    assert.match(crossReplica.text, /Unknown MCP session/);

    const crossUser = await mcpCall(firstBase, tokens.userB, firstSessionId, 4, "tools/list");
    assert.equal(crossUser.response.status, 403, crossUser.text);
    assert.match(crossUser.text, /another OAuth grant/);

    const secondUserA = await initialize(secondBase, tokens.userA, "user-a-on-replica-b");
    assert.notEqual(secondUserA.sessionId, firstSessionId, "each replica must issue an independent MCP session id");

    const secondUserB = await initialize(secondBase, tokens.userB, "user-b-on-replica-b");
    const userBUsingUserASession = await mcpCall(secondBase, tokens.userB, secondUserA.sessionId, 5, "tools/list");
    assert.equal(userBUsingUserASession.response.status, 403, userBUsingUserASession.text);
    assert.match(userBUsingUserASession.text, /another OAuth grant/);

    const firstSessions = await mcpCall(firstBase, tokens.userA, firstSessionId, 6, "tools/call", {
      name: "wa_akg_get_sessions",
      arguments: {},
    });
    assert.equal(firstSessions.response.status, 200, firstSessions.text);
    assert.match(firstSessions.text, /synthetic-session-a/);
    assert.doesNotMatch(firstSessions.text, /synthetic-session-b/);

    const secondSessions = await mcpCall(secondBase, tokens.userB, secondUserB.sessionId, 7, "tools/call", {
      name: "wa_akg_get_sessions",
      arguments: {},
    });
    assert.equal(secondSessions.response.status, 200, secondSessions.text);
    assert.match(secondSessions.text, /synthetic-session-b/);
    assert.doesNotMatch(secondSessions.text, /synthetic-session-a/);

    const firstSyntheticState = await http(`${firstBase}/__harness/state`);
    const secondSyntheticState = await http(`${secondBase}/__harness/state`);
    assert.equal(firstSyntheticState.response.status, 200);
    assert.equal(secondSyntheticState.response.status, 200);
    assert.equal(JSON.parse(firstSyntheticState.text).createSessionRequests, 0);
    assert.equal(JSON.parse(secondSyntheticState.text).createSessionRequests, 0);

    process.stdout.write(JSON.stringify({
      status: "TESTED",
      scope: "two-process-mcp-http",
      targetRepo,
      checks: {
        bearerAuth: "pass",
        strictAudience: "pass",
        userIsolation: "pass",
        replicaAffinity: "pass",
        noImplicitSessionCreation: "pass",
        syntheticBackendOnly: "pass",
      },
      limitation: "This harness does not prove two full Next/Socket.IO/Baileys replicas; see README.",
    }, null, 2) + "\n");
  } catch (error) {
    const details = [
      error instanceof Error ? error.message : String(error),
      first.stderr(),
      second.stderr(),
    ].filter(Boolean).join("\n");
    throw new Error(details);
  } finally {
    firstReader?.lines.close();
    secondReader?.lines.close();
    await Promise.allSettled([stopReplica(first), stopReplica(second)]);
  }
}

main().catch(error => {
  process.stderr.write(`${error instanceof Error ? error.message : String(error)}\n`);
  process.exitCode = 1;
});
