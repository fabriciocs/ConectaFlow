// Administrative MFA E2E, synthetic accounts and disposable loopback database only.
import assert from "node:assert/strict";
import { randomBytes, createHmac } from "node:crypto";
import { createServer, type Server as HttpServer } from "node:http";
import { parse } from "node:url";
import next from "next";
import bcrypt from "bcryptjs";
import { PrismaClient } from "@prisma/client";

const db = new URL(process.env.DATABASE_URL ?? "");
const port = Number(process.env.PORT);
if (db.hostname !== "127.0.0.1" || db.pathname !== "/wa_akg_clean_test" ||
  [3306, 3307].includes(Number(db.port)) || !Number.isInteger(port) ||
  port < 1025 || process.env.NODE_ENV !== "production" ||
  process.env.BASE_URL !== "http://127.0.0.1:" + port) throw Error("SANDBOX_GUARD_FAILED");
const base = process.env.BASE_URL;
const prisma = new PrismaClient();
const app = next({ dev: false, hostname: "127.0.0.1", port });
let server: HttpServer | undefined;
const checks: string[] = [];
const nonce = randomBytes(7).toString("hex");
const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

function base32(bytes: Buffer): string {
  let value=0, bits=0, result="";
  for (const byte of bytes) {
    value=(value<<8)|byte; bits+=8;
    while (bits>=5) { bits-=5; result+=alphabet[(value>>>bits)&31]; }
    value &= (1<<bits)-1;
  }
  if (bits) result+=alphabet[(value<<(5-bits))&31];
  return result;
}
function totp(secret: Buffer, offset=0): string {
  const step=Math.floor(Date.now()/30000)+offset;
  const counter=Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(step));
  const digest=createHmac("sha1",secret).update(counter).digest();
  const pos=digest[digest.length-1]&15;
  return ((digest.readUInt32BE(pos)&0x7fffffff)%1000000).toString().padStart(6,"0");
}
function collectCookies(res: Response, jar: Map<string,string>): void {
  for (const item of res.headers.getSetCookie()) {
    const pair=item.split(";",1)[0];
    const i=pair.indexOf("=");
    if (i>0) jar.set(pair.slice(0,i),pair.slice(i+1));
  }
}
function cookies(jar: Map<string,string>): string {
  return Array.from(jar.entries()).map(([k,v])=>k+"="+v).join("; ");
}
async function api(method:string, path:string, headers:Record<string,string>={}, value?:unknown) {
  const r=await fetch(base+path,{
    method,redirect:"manual",signal:AbortSignal.timeout(12000),
    headers:{accept:"application/json",...headers,...(value===undefined?{}:{"content-type":"application/json"})},
    ...(value===undefined?{}:{body:JSON.stringify(value)})
  });
  let body: unknown=null;
  try { body=await r.json(); } catch { /* Status remains observable. */ }
  return { status:r.status, body, requestId:r.headers.get("x-request-id") };
}
async function login(email:string,password:string,expectedId:string) {
  const jar=new Map<string,string>();
  const csrf=await fetch(base+"/api/auth/csrf",{redirect:"manual",signal:AbortSignal.timeout(12000)});
  collectCookies(csrf,jar);
  const csrfJson=await csrf.json() as {csrfToken?:string};
  assert.equal(csrf.status,200);
  assert.ok(csrfJson.csrfToken);
  const form=new URLSearchParams({
    csrfToken:csrfJson.csrfToken, email,password,
    callbackUrl:base+"/dashboard", json:"true"
  });
  const signin=await fetch(base+"/api/auth/callback/credentials",{
    method:"POST",redirect:"manual",signal:AbortSignal.timeout(15000),
    headers:{
      "content-type":"application/x-www-form-urlencoded",
      "origin":base,"cookie":cookies(jar),"x-auth-return-redirect":"1"
    },body:form
  });
  collectCookies(signin,jar);
  const response=await api("GET","/api/auth/session",{cookie:cookies(jar)});
  const account=(response.body && typeof response.body==="object" && "user" in response.body)
    ? (response.body as {user?:{id?:string}}).user : null;
  if (account?.id!==expectedId) {
    console.log("LOGIN_DIAGNOSTIC csrf_status="+csrf.status+" callback_status="+signin.status+
      " session_status="+response.status+" cookie_names="+Array.from(jar.keys()).join(","));
    throw Error("AUTH_COOKIE_LOGIN_FAILED");
  }
  return cookies(jar);
}
async function check(name:string, fn:()=>Promise<void>) {
  try { await fn(); checks.push(name); console.log("PASS "+name); }
  catch(err) { console.log("FAIL "+name); throw err; }
}
type Identity={id:string;email:string;password:string;seed:Buffer;cookie:string};
async function main() {
  try {
    const identities: Identity[]=[];
    const totpKeys: Record<string,string>={};
    for(let i=0;i<5;i++){
      const email="admin-gate-"+nonce+"-"+i+"@example.invalid";
      const password=randomBytes(28).toString("base64url");
      const seed=randomBytes(20);
      const user=await prisma.user.create({data:{
        email,name:"Synthetic admin "+i,password:await bcrypt.hash(password,10),
        emailVerified:true,role:"SUPERADMIN"
      }});
      identities.push({id:user.id,email,password,seed,cookie:""});
      totpKeys[user.id]=base32(seed);
    }
    const regularEmail="regular-gate-"+nonce+"@example.invalid";
    const regularPassword=randomBytes(28).toString("base64url");
    const regular=await prisma.user.create({data:{
      email:regularEmail,name:"Synthetic regular",
      password:await bcrypt.hash(regularPassword,10),emailVerified:true,role:"USER"
    }});
    // No real account or secret is read or written; all TOTP keys exist only in this process.
    process.env.WA_AKG_ADMIN_TOTP_KEYS=JSON.stringify(totpKeys);
    console.log("SYNTHETIC_IDENTITIES users=6 superadmins=5");
    await app.prepare();
    const handler=app.getRequestHandler();
    server=createServer((req,res)=>{void handler(req,res,parse(req.url??"/",true)).catch(()=>{
      if(!res.headersSent){res.statusCode=500;res.end("internal_error");}
    });});
    await new Promise<void>((resolve,reject)=>{
      server!.once("error",reject);
      server!.listen(port,"127.0.0.1",()=>resolve());
    });
    console.log("HTTP_AUTH_READY loopback=true");
    await check("anonymous-users-denied",async()=>{
      assert.ok([401,403].includes((await api("GET","/api/users")).status));
    });
    await check("authjs-rejects-tampered-csrf-token",async()=>{
      const jar=new Map<string,string>();
      const start=await fetch(base+"/api/auth/csrf",{redirect:"manual"});
      collectCookies(start,jar);
      assert.equal(start.status,200);
      const form=new URLSearchParams({csrfToken:"invalid",email:identities[0].email,
        password:identities[0].password,callbackUrl:base+"/dashboard",json:"true"});
      const attempt=await fetch(base+"/api/auth/callback/credentials",{
        method:"POST",redirect:"manual",headers:{"content-type":"application/x-www-form-urlencoded",
          cookie:cookies(jar),origin:base,"x-auth-return-redirect":"1"},body:form
      });
      collectCookies(attempt,jar);
      const observed=await api("GET","/api/auth/session",{cookie:cookies(jar)});
      const data=observed.body && typeof observed.body==="object" && "user" in observed.body
        ? (observed.body as {user?:{id?:string}}).user : null;
      assert.equal(data?.id,undefined);
    });
    for(const identity of identities) identity.cookie=await login(identity.email,identity.password,identity.id);
    const userCookie=await login(regularEmail,regularPassword,regular.id);
    await check("real-authjs-cookies-issued",async()=>{
      assert.ok(identities.every(x=>x.cookie.includes("session-token")));
    });
    await check("regular-user-cannot-list-users",async()=>{
      assert.equal((await api("GET","/api/users",{cookie:userCookie})).status,403);
    });
    await check("verified-browser-admin-list",async()=>{
      assert.equal((await api("GET","/api/users",{cookie:identities[0].cookie})).status,200);
    });
    const a=identities[0], b=identities[1], c=identities[2], n=identities[3], e=identities[4];
    const settings={appName:"Synthetic MFA Gate",logoUrl:"",faviconUrl:"/favicon.ico",timezone:"UTC",enableRegistration:false};
    const adminHeaders=(x:Identity,otp?:string,origin=base)=>({
      cookie:x.cookie,origin,
      "x-wa-akg-admin-reason":"Synthetic authorized gate validation",
      ...(otp?{"x-wa-akg-admin-totp":otp}:{})
    });
    await check("admin-missing-mfa-rejected",async()=>{
      assert.equal((await api("POST","/api/settings/system",adminHeaders(a),settings)).status,400);
    });
    await check("admin-wrong-totp-rejected",async()=>{
      const valid=totp(a.seed);
      const invalid=(Number(valid)+1)%1000000;
      assert.equal((await api("POST","/api/settings/system",
        adminHeaders(a,invalid.toString().padStart(6,"0")),settings)).status,403);
    });
    await check("cross-origin-mfa-request-rejected",async()=>{
      assert.equal((await api("POST","/api/settings/system",
        adminHeaders(a,totp(a.seed),"https://invalid.example"),settings)).status,403);
    });
    await check("missing-origin-mfa-request-rejected",async()=>{
      assert.equal((await api("POST","/api/settings/system",{
        cookie:a.cookie,"x-wa-akg-admin-reason":"Synthetic denied missing origin",
        "x-wa-akg-admin-totp":totp(a.seed)
      },settings)).status,403);
    });
    await check("ordinary-user-cannot-admin-even-with-mfa-format",async()=>{
      assert.equal((await api("POST","/api/settings/system",{
        cookie:userCookie,origin:base,"x-wa-akg-admin-reason":"Synthetic denied request",
        "x-wa-akg-admin-totp":"000000"
      },settings)).status,403);
    });
    await check("bearer-cannot-admin-even-with-browser-cookie",async()=>{
      const denied=await api("POST","/api/settings/system",{
        ...adminHeaders(a,totp(a.seed)),"x-api-key":"synthetic-placeholder"
      },settings);
      assert.ok([401,403].includes(denied.status));
    });
    const codeA=totp(a.seed);
    await check("valid-totp-writes-system-settings",async()=>{
      const response=await api("POST","/api/settings/system",adminHeaders(a,codeA),settings);
      assert.equal(response.status,200);
      assert.ok(response.requestId);
      const saved=await prisma.systemConfig.findUnique({where:{id:"default"}});
      assert.equal(saved?.appName,settings.appName);
      const audit=await prisma.adminAccessEvent.findFirst({where:{actorUserId:a.id,action:"SYSTEM_SETTINGS_UPDATE"}});
      assert.equal(audit?.outcome,"ALLOWED");
      assert.equal(audit?.requestId,response.requestId);
      assert.equal(audit?.resourceId,"default");
    });
    await check("replayed-totp-rejected",async()=>{
      const response=await api("POST","/api/settings/system",adminHeaders(a,codeA),settings);
      assert.equal(response.status,403);
      const count=await prisma.adminAccessEvent.count({where:{actorUserId:a.id,action:"SYSTEM_SETTINGS_UPDATE"}});
      assert.equal(count,1);
    });
    const createEmail="created-admin-gate-"+nonce+"@example.invalid";
    let createdId="";
    await check("mfa-creates-user-with-audit",async()=>{
      const response=await api("POST","/api/users",adminHeaders(b,totp(b.seed)),{
        name:"Synthetic created",email:createEmail,password:randomBytes(22).toString("base64url"),role:"USER"
      });
      assert.equal(response.status,201);
      const created=await prisma.user.findUnique({where:{email:createEmail}});
      assert.ok(created);
      createdId=created.id;
      const audit=await prisma.adminAccessEvent.findFirst({where:{actorUserId:b.id,action:"PLATFORM_USER_CREATE"}});
      assert.equal(audit?.outcome,"ALLOWED");
      assert.equal(audit?.resourceId,createdId);
    });
    await check("mfa-updates-user-with-audit",async()=>{
      const response=await api("PATCH","/api/users/"+createdId,adminHeaders(c,totp(c.seed)),{name:"Synthetic updated"});
      assert.equal(response.status,200);
      const created=await prisma.user.findUnique({where:{id:createdId}});
      assert.equal(created?.name,"Synthetic updated");
      const audit=await prisma.adminAccessEvent.findFirst({where:{actorUserId:c.id,action:"PLATFORM_USER_UPDATE"}});
      assert.equal(audit?.outcome,"ALLOWED");
      assert.equal(audit?.resourceId,createdId);
    });
    await check("mfa-broadcasts-notification-with-audit",async()=>{
      const response=await api("POST","/api/notifications",adminHeaders(n,totp(n.seed)),{
        title:"Synthetic test",message:"Synthetic broadcast",type:"INFO",broadcast:true
      });
      assert.equal(response.status,200);
      assert.equal(await prisma.notification.count({where:{title:"Synthetic test"}}),7);
      const audit=await prisma.adminAccessEvent.findFirst({where:{actorUserId:n.id,action:"PLATFORM_NOTIFICATION_SEND"}});
      assert.equal(audit?.outcome,"ALLOWED");
    });
    await check("mfa-deletes-user-with-audit",async()=>{
      const response=await api("DELETE","/api/users/"+createdId,adminHeaders(e,totp(e.seed)));
      assert.equal(response.status,200);
      assert.equal(await prisma.user.count({where:{id:createdId}}),0);
      const audit=await prisma.adminAccessEvent.findFirst({where:{actorUserId:e.id,action:"PLATFORM_USER_DELETE"}});
      assert.equal(audit?.outcome,"ALLOWED");
      assert.equal(audit?.resourceId,createdId);
    });
    console.log(JSON.stringify({status:"ADMIN_MFA_E2E_VERIFIED",checks:checks.length,
      pass:checks,method:"real-AuthJS-HTTP-cookie-TOTP-Prisma",synthetic:true}));
  } catch(err:unknown) {
    const code=err instanceof Error && err.name==="AssertionError" ? "ASSERTION_FAILED" :
      err instanceof Error ? err.message.replace(/[^A-Z_]/g,"").slice(0,64) : "UNKNOWN_FAILURE";
    console.log(JSON.stringify({status:"ADMIN_MFA_E2E_FAILED",passed:checks.length,reason:code}));
    process.exitCode=1;
  } finally {
    if(server?.listening) await new Promise<void>(resolve=>server!.close(()=>resolve()));
    await app.close();
    await prisma.$disconnect();
  }
}
void main();
