// Isolated HTTP/Socket.IO tenant test. Never starts the WhatsApp manager or its workers.
import assert from "node:assert/strict";
import { createHash, randomBytes } from "node:crypto";
import { createServer, type Server as HttpServer } from "node:http";
import { parse } from "node:url";
import next from "next";
import { PrismaClient } from "@prisma/client";
import { Server as SocketServer } from "socket.io";
import { io as socketClient, type Socket } from "socket.io-client";
import { setupSocket, emitSessionRoomEvent, getSessionPublicRoom, getSessionPrivateRoom } from "../src/server/socket";

const dbUrl = new URL(process.env.DATABASE_URL ?? "");
const port = Number(process.env.PORT);
if (dbUrl.hostname !== "127.0.0.1" || dbUrl.pathname !== "/wa_akg_clean_test" ||
    [3306, 3307].includes(Number(dbUrl.port)) || !Number.isInteger(port) ||
    port < 1025 || process.env.NODE_ENV !== "production" ||
    process.env.BASE_URL !== `http://127.0.0.1:${port}`) throw Error("SANDBOX_GUARD_FAILED");
const prisma = new PrismaClient();
const hash = (x: string) => createHash("sha256").update(x).digest("hex");
const nonce = randomBytes(7).toString("hex");
const secret = () => randomBytes(32).toString("base64url");
const passed: string[] = [];
const app = next({ dev: false, hostname: "127.0.0.1", port });
let server: HttpServer | undefined;
let io: SocketServer | undefined;
let socket: Socket | undefined;
const base = process.env.BASE_URL;

async function http(path: string, headers: Record<string,string> = {}) {
  const response = await fetch(base + path, { headers: { ...headers, accept: "application/json" }, redirect: "manual", signal: AbortSignal.timeout(8000) });
  const value = await response.text();
  type ApiBody = {
    data: Array<Record<string, unknown>> & Record<string, unknown>;
    meta: { total: number };
    pagination: { total: number };
  };
  let body = {} as ApiBody;
  try { body = JSON.parse(value); } catch { /* Status is still observable. */ }
  return { status: response.status, body };
}
async function check(name: string, fn: () => Promise<void>) {
  await fn();
  passed.push(name);
  console.log("PASS " + name);
}
const delay = (ms:number) => new Promise(resolve => setTimeout(resolve,ms));
async function connectSocket(key:string, tenantId:string) {
  const client = socketClient(base, { path: "/api/socket/io", transports: ["websocket"], reconnection: false,
    timeout: 6000, auth: { apiKey: key }, extraHeaders: { "x-tenant-id": tenantId } });
  await new Promise<void>((resolve, reject) => {
    const timeout = setTimeout(() => reject(Error("SOCKET_TIMEOUT")), 7500);
    client.once("connect", () => { clearTimeout(timeout); resolve(); });
    client.once("connect_error", () => { clearTimeout(timeout); reject(Error("SOCKET_CONNECT_DENIED")); });
  });
  return client;
}
async function main() {
try {
  const userA = await prisma.user.create({ data: { email: `e2e-a-${nonce}@example.invalid`, password: "synthetic-not-for-login", emailVerified: true, role: "USER" } });
  const userB = await prisma.user.create({ data: { email: `e2e-b-${nonce}@example.invalid`, password: "synthetic-not-for-login", emailVerified: true, role: "SUPERADMIN" } });
  const tenantA = await prisma.tenant.create({ data: { name: "E2E tenant A", slug: `e2e-a-${nonce}` } });
  const tenantB = await prisma.tenant.create({ data: { name: "E2E tenant B", slug: `e2e-b-${nonce}` } });
  await prisma.tenantMembership.createMany({ data: [
    { userId: userA.id, tenantId: tenantA.id, role: "OWNER" },
    { userId: userB.id, tenantId: tenantB.id, role: "OWNER" },
    { userId: userA.id, tenantId: tenantB.id, role: "MEMBER" },
  ] });
  const sessionA = await prisma.session.create({ data: { userId: userA.id, tenantId: tenantA.id, sessionId: `e2e-a-${nonce}`, name: "Synthetic A", status: "DISCONNECTED", qr: "SYNTH-QR-A-NOT-A-SECRET" } });
  const sessionB = await prisma.session.create({ data: { userId: userB.id, tenantId: tenantB.id, sessionId: `e2e-b-${nonce}`, name: "Synthetic B", status: "DISCONNECTED", qr: "SYNTH-QR-B-NOT-A-SECRET" } });
  await prisma.contact.createMany({ data: [
    { tenantId: tenantA.id, sessionId: sessionA.id, jid: "00000000000001@s.whatsapp.net", name: "Fixture A" },
    { tenantId: tenantB.id, sessionId: sessionB.id, jid: "00000000000002@s.whatsapp.net", name: "Fixture B" },
  ] });
  await prisma.message.createMany({ data: [
    { tenantId: tenantA.id, sessionId: sessionA.id, remoteJid: "00000000000001@s.whatsapp.net",
      keyId: "fixture-message-a", fromMe: false, content: "SYNTH-MESSAGE-A" },
    { tenantId: tenantB.id, sessionId: sessionB.id, remoteJid: "00000000000002@s.whatsapp.net",
      keyId: "fixture-message-b", fromMe: false, content: "SYNTH-MESSAGE-B",
      mediaUrl: `/api/media/${sessionB.sessionId}-fixture-message-b.pdf` },
  ] });
  await prisma.webhook.createMany({ data: [
    { tenantId: tenantA.id, userId: userA.id, sessionId: sessionA.id, name: "Fixture webhook A",
      url: "https://example.invalid/hook?token=SYNTH-URL-A", secret: "SYNTH-HMAC-A",
      requestHeaders: "Authorization: Bearer SYNTH-HEADER-A", events: ["message.received"] },
    { tenantId: tenantB.id, userId: userB.id, sessionId: sessionB.id, name: "Fixture webhook B",
      url: "https://example.invalid/hook?token=SYNTH-URL-B", secret: "SYNTH-HMAC-B",
      requestHeaders: "Authorization: Bearer SYNTH-HEADER-B", events: ["message.received"] },
  ] });
  // One person belongs to two tenants: their global webhook in B must stay invisible in A.
  const foreignGlobal = await prisma.webhook.create({ data: {
    tenantId: tenantB.id, userId: userA.id, sessionId: null, name: "Foreign global webhook",
    url: "https://example.invalid/global?token=SYNTH-GLOBAL-B", secret: "SYNTH-HMAC-GLOBAL-B",
    requestHeaders: "Authorization: Bearer SYNTH-GLOBAL-HEADER-B", events: ["message.received"],
  } });
  const keyA = secret(), keyB = secret(), keyWriteA = secret(), oauthA = secret();
  await prisma.apiCredential.createMany({ data: [
    { tenantId: tenantA.id, userId: userA.id, name: "e2e-a", keyHash: hash(keyA), keyPrefix: "fixture-a", scopes: ["api:read", "sessions:read"] },
    { tenantId: tenantB.id, userId: userB.id, name: "e2e-b", keyHash: hash(keyB), keyPrefix: "fixture-b", scopes: ["api:read", "sessions:read"] },
    { tenantId: tenantA.id, userId: userA.id, name: "e2e-a-write", keyHash: hash(keyWriteA), keyPrefix: "fixture-w", scopes: ["api:read", "api:write", "sessions:read"] },
  ] });
  const clientId = `e2e-client-${nonce}`;
  await prisma.oAuthClient.create({ data: { clientId, tenantId: tenantA.id, name: "E2E client", redirectUris: ["http://127.0.0.1/callback"],
    allowedScopes: ["api:read", "sessions:read"], grantTypes: ["authorization_code"], isConfidential: false } });
  const grant = await prisma.oAuthGrant.create({ data: { clientId, tenantId: tenantA.id, userId: userA.id, scope: "api:read sessions:read",
    sessionCapabilities: { create: [{ tenantId: tenantA.id, sessionId: sessionA.id, capability: "READ" }] } } });
  await prisma.oAuthAccessToken.create({ data: { clientId, tenantId: tenantA.id, userId: userA.id, tokenHash: hash(oauthA),
    scope: "api:read sessions:read", grantType: "authorization_code", grantId: grant.id,
    sessionScope: { [sessionA.id]: "READ" }, expiresAt: new Date(Date.now() + 10*60*1000) } });
  console.log("FIXTURES_CREATED users=2 tenants=2 memberships=3 sessions=2 keys=3 oauthGrants=1 contacts=2");

  await app.prepare();
  const handler = app.getRequestHandler();
  server = createServer((req,res) => { void handler(req,res,parse(req.url ?? "/",true)).catch(() => {
    if (!res.headersSent) { res.statusCode = 500; res.end("internal_error"); }
  }); });
  io = new SocketServer(server, { path: "/api/socket/io", addTrailingSlash: false, cors: { origin: base } });
  setupSocket(io);
  await new Promise<void>((resolve,reject) => {
    server!.once("error",reject);
    server!.listen(port, "127.0.0.1", () => resolve());
  });
  console.log("HTTP_SOCKET_SERVER_READY loopback=true");
  const a = { "x-api-key": keyA, "x-tenant-id": tenantA.id };
  const b = { "x-api-key": keyB, "x-tenant-id": tenantB.id };
  const bearer = { authorization: "Bearer " + oauthA, "x-tenant-id": tenantA.id };
  const aWrite = { "x-api-key": keyWriteA, "x-tenant-id": tenantA.id };

  await check("anonymous-sessions-401", async () => { assert.equal((await http("/api/sessions")).status,401); });
  await check("api-key-A-owned-list", async () => {
    const r=await http("/api/sessions",a); assert.equal(r.status,200);
    assert.deepEqual(r.body.data.map(s=>s.sessionId),[sessionA.sessionId]);
  });
  await check("api-key-B-owned-list", async () => {
    const r=await http("/api/sessions",b); assert.equal(r.status,200);
    assert.deepEqual(r.body.data.map(s=>s.sessionId),[sessionB.sessionId]);
  });
  await check("cross-tenant-session-A-to-B", async () => { assert.equal((await http("/api/sessions/"+sessionB.sessionId,a)).status,403); });
  await check("cross-tenant-session-B-to-A-superadmin-key", async () => { assert.equal((await http("/api/sessions/"+sessionA.sessionId,b)).status,403); });
  await check("tenant-header-key-mismatch", async () => { assert.equal((await http("/api/sessions",{ "x-api-key": keyA,"x-tenant-id": tenantB.id })).status,401); });
  await check("cross-tenant-contacts-forbidden", async () => { assert.equal((await http("/api/contacts/"+sessionB.sessionId,a)).status,403); });
  await check("own-contacts-available", async () => {
    const r=await http("/api/contacts/"+sessionA.sessionId,a); assert.equal(r.status,200); assert.equal(r.body.meta.total,1);
  });
  await check("oauth-own-session", async () => {
    const r=await http("/api/sessions",bearer); assert.equal(r.status,200);
    assert.deepEqual(r.body.data.map(s=>s.sessionId),[sessionA.sessionId]);
  });
  await check("oauth-cross-tenant-session-denied", async () => {
    const r=await http("/api/sessions/"+sessionB.sessionId,bearer); assert.ok([401,403,404].includes(r.status));
  });
  await check("oauth-qr-route-denied", async () => {
    const r=await http("/api/sessions/"+sessionA.sessionId+"/qr",bearer); assert.ok([401,403,404].includes(r.status));
  });
  await check("superadmin-credential-cannot-use-system-settings", async () => {
    const r=await http("/api/settings/system",b); assert.ok([401,403].includes(r.status));
  });
  await check("no-qr-in-oauth-list", async () => {
    const r=await http("/api/sessions",bearer); assert.equal(r.status,200);
    assert.ok(!JSON.stringify(r.body).includes("SYNTH-QR-A-NOT-A-SECRET"));
  });
  await check("no-qr-in-api-key-list", async () => {
    const r=await http("/api/sessions",a); assert.equal(r.status,200);
    assert.ok(!JSON.stringify(r.body).includes("SYNTH-QR-A-NOT-A-SECRET"));
  });
  await check("no-qr-or-pairing-in-api-key-session-detail", async () => {
    const r=await http("/api/sessions/"+sessionA.sessionId,a);
    assert.equal(r.status,200);
    assert.equal(r.body.data.qr,undefined);
    assert.equal(r.body.data.config,undefined);
    assert.equal(r.body.data.pairingCode,null);
  });

  await check("bearer-webhook-headers-and-url-redacted", async () => {
    const r=await http("/api/webhooks/"+sessionA.sessionId,a);
    assert.equal(r.status,200); assert.equal(r.body.data.length,1);
    const w=r.body.data[0];
    assert.equal(w.secret,undefined); assert.equal(w.requestHeaders,undefined);
    assert.ok(!JSON.stringify(w).includes("SYNTH-URL-A"));
    assert.ok(!JSON.stringify(w).includes("SYNTH-HEADER-A"));
  });
  await check("oauth-webhook-headers-and-url-redacted", async () => {
    const r=await http("/api/webhooks/"+sessionA.sessionId,bearer);
    assert.equal(r.status,200); assert.equal(r.body.data.length,1);
    assert.equal(r.body.data[0].requestHeaders,undefined);
    assert.ok(!JSON.stringify(r.body).includes("SYNTH-URL-A"));
  });
  await check("cross-tenant-webhooks-denied", async () => {
    assert.equal((await http("/api/webhooks/"+sessionB.sessionId,a)).status,403);
  });
  await check("same-user-cross-tenant-global-webhook-hidden", async () => {
    const r=await http("/api/webhooks/"+sessionA.sessionId,a);
    assert.equal(r.status,200); assert.equal(r.body.data.length,1);
    assert.ok(!JSON.stringify(r.body).includes("SYNTH-GLOBAL-B"));
  });
  await check("same-user-cross-tenant-global-webhook-delete-denied", async () => {
    const response=await fetch(base+"/api/webhooks/"+sessionA.sessionId+"/"+foreignGlobal.id,
      {method:"DELETE",headers:aWrite,signal:AbortSignal.timeout(8000)});
    assert.equal(response.status,404);
    assert.equal(await prisma.webhook.count({where:{id:foreignGlobal.id}}),1);
  });
  await check("owned-message-search", async () => {
    const r=await http("/api/messages/"+sessionA.sessionId+"/search?q=SYNTH-MESSAGE-A",a);
    assert.equal(r.status,200); assert.equal(r.body.pagination.total,1);
  });
  await check("cross-tenant-message-search-denied", async () => {
    assert.equal((await http("/api/messages/"+sessionB.sessionId+"/search?q=SYNTH",a)).status,403);
  });
  await check("cross-tenant-media-reference-denied", async () => {
    const filename=sessionB.sessionId+"-fixture-message-b.pdf";
    const r=await http("/api/media/"+filename,a);
    assert.ok([403,404].includes(r.status));
  });
  await check("anonymous-media-reference-401", async () => {
    assert.equal((await http("/api/media/example.pdf")).status,401);
  });

  socket = await connectSocket(keyA,tenantA.id);
  await check("socket-same-tenant-join", async () => {
    socket!.emit("join-session",sessionA.sessionId); await delay(250);
    assert.ok(io!.sockets.adapter.rooms.get(getSessionPublicRoom(tenantA.id, sessionA.sessionId))?.has(socket!.id!));
  });
  await check("socket-cross-tenant-join-denied", async () => {
    socket!.emit("join-session",sessionB.sessionId); await delay(200);
    assert.ok(!io!.sockets.adapter.rooms.get(getSessionPublicRoom(tenantB.id, sessionB.sessionId))?.has(socket!.id!));
  });
  await check("socket-no-private-room-for-api-key", async () => {
    assert.ok(!io!.sockets.adapter.rooms.get(getSessionPrivateRoom(tenantA.id, sessionA.sessionId))?.has(socket!.id!));
  });
  await check("socket-delivery-recheck-revoked-key", async () => {
    let received = 0;
    socket!.on("connection.update",() => received++);
    await prisma.apiCredential.updateMany({ where: { keyHash: hash(keyA) }, data: { revokedAt: new Date() } });
    await emitSessionRoomEvent(io,tenantA.id,sessionA.sessionId,"connection.update",{status:"SYNTHETIC"}, "public");
    await delay(200);
    assert.equal(received,0);
    assert.ok(!io!.sockets.adapter.rooms.get(getSessionPublicRoom(tenantA.id,sessionA.sessionId))?.has(socket!.id!));
  });
  console.log(JSON.stringify({ status:"E2E_VERIFIED", checks:passed.length, pass:passed, method:"real-loopback-HTTP-and-SocketIO", synthetic:true }));
} catch (err:unknown) {
  const error = err instanceof Error ? err : null;
  const code = err && typeof err === "object" && "code" in err && typeof err.code === "string"
    ? err.code
    : error?.message?.startsWith("Expected") ? "ASSERTION_FAILED" : "TEST_FAILURE";
  console.log(JSON.stringify({ status:"E2E_FAILED", passed:passed.length, reason:code }));
  process.exitCode=1;
} finally {
  socket?.disconnect();
  if (io) await new Promise<void>(resolve=>io!.close(()=>resolve()));
  if (server?.listening) await new Promise<void>(resolve=>server!.close(()=>resolve()));
  await app.close();
  await prisma.$disconnect();
}
}
void main();
