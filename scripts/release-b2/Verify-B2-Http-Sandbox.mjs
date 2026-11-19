// B2 HTTP synthetic integration gate. Script constructed in safe chunks.
import { PrismaClient } from "@prisma/client";
import bcrypt from "bcryptjs";
import { randomBytes, createHash } from "node:crypto";
import { spawn } from "node:child_process";
import { createWriteStream, writeFileSync } from "node:fs";
import { join } from "node:path";

const id = process.env.B2_TEST_ID || "";
const dir = process.env.B2_EVIDENCE_DIR || "";
const db = new URL(process.env.DATABASE_URL || "https://invalid.invalid");
const port = Number(process.env.B2_HTTP_PORT || 43882);
if (!/^[a-f0-9]{12}$/.test(id) || !dir.toLowerCase().includes("v1restore-"+id)
    || db.protocol !== "mysql:" || db.hostname !== "127.0.0.1"
    || db.port !== "43309" || db.pathname !== "/b2v1_"+id || port !== 43882) {
  throw new Error("SANDBOX_DATABASE_IDENTITY_GUARD");
}
const base = "http://127.0.0.1:"+port;
const tenantA = "tenant-a-"+id, tenantB = "tenant-b-"+id;
const userA = "user-a-"+id, userB = "user-b-"+id;
const sessionA = "session-a-"+id, sessionB = "session-b-"+id;
const repo = process.cwd();
const prisma = new PrismaClient();
const checks = [];
let server = null;
const random = () => randomBytes(32).toString("base64url");
const sha256 = s => createHash("sha256").update(s).digest("hex");
const record = (name, ok, status) => {
  checks.push({name,pass:Boolean(ok),status:status??null});
  console.log("CASE="+name+";PASS="+Boolean(ok)+(status == null?"":";HTTP="+status));
};
class Cookies {
  constructor(){this.jar=new Map();}
  capture(r){
    for(const raw of r.headers.getSetCookie()){
      const pair=raw.split(";")[0],n=pair.indexOf("=");
      if(n<1)continue;
      const key=pair.slice(0,n),val=pair.slice(n+1);
      if(val)this.jar.set(key,val);else this.jar.delete(key);
    }
  }
  header(){return [...this.jar].map(([k,v])=>k+"="+v).join("; ");}
}
async function req(path,{method="GET",jar,headers={},body}={}){
  const h={...headers};
  if(jar&&jar.jar.size)h.cookie=jar.header();
  const controller=new AbortController();
  const timer=setTimeout(()=>controller.abort(),12000);
  try{
    const resp=await fetch(base+path,{method,headers:h,body,redirect:"manual",signal:controller.signal});
    if(jar)jar.capture(resp);
    const type=resp.headers.get("content-type")||"";
    const data=type.includes("json")?await resp.json().catch(()=>null):null;
    return {status:resp.status,data,location:resp.headers.get("location"),headers:resp.headers};
  }finally{clearTimeout(timer);}
}
function isOwn(resp,own,other){
  const arr=resp.data?.data;
  return resp.status===200&&Array.isArray(arr)&&arr.some(x=>x.id===own)
     &&arr.every(x=>x.id!==other);
}

async function login(email,password){
  const jar=new Cookies();
  const csrf=await req("/api/auth/csrf",{jar});
  if(csrf.status!==200||!csrf.data?.csrfToken)return {jar,ok:false,status:csrf.status};
  const body=new URLSearchParams({csrfToken:csrf.data.csrfToken,email,password,redirect:"false",json:"true",callbackUrl:base+"/dashboard"});
  const submit=await req("/api/auth/callback/credentials",{method:"POST",jar,headers:{"content-type":"application/x-www-form-urlencoded",origin:base},body:body.toString()});
  const session=await req("/api/auth/session",{jar});
  return {jar,ok:session.status===200&&Boolean(session.data?.user?.id),status:submit.status,userId:session.data?.user?.id};
}
async function seed(){
  const password=random(),passwordHash=await bcrypt.hash(password,10);
  const accountA=await prisma.user.findUnique({where:{id:userA}});
  const accountB=await prisma.user.findUnique({where:{id:userB}});
  if(!accountA?.email?.endsWith("@example.invalid")||!accountB?.email?.endsWith("@example.invalid"))throw new Error("SYNTHETIC_IDENTITY_MISMATCH");
  await prisma.user.update({where:{id:userA},data:{password:passwordHash,emailVerified:true}});
  await prisma.user.update({where:{id:userB},data:{password:passwordHash,emailVerified:true}});
  const viewer=await prisma.tenantMembership.updateMany({where:{tenantId:tenantB,userId:userB,status:"ACTIVE"},data:{role:"VIEWER"}});
  if(viewer.count!==1)throw new Error("SYNTHETIC_VIEWER_NOT_UPDATED");
  const keyA="wag_"+random(),keyB="wag_"+random(),limited="wag_"+random(),revoked="wag_"+random();
  for(const [name,key,tenant,user,scopes] of [
    ["ownerA",keyA,tenantA,userA,["api:read","sessions:read"]],
    ["viewerB",keyB,tenantB,userB,["api:read","sessions:read"]],
    ["noScopes",limited,tenantA,userA,[]],
    ["revoked",revoked,tenantA,userA,["api:read","sessions:read"]]
  ]){
    await prisma.apiCredential.create({data:{
      tenantId:tenant,userId:user,name:"Synthetic "+name,keyHash:sha256(key),
      keyPrefix:key.slice(0,8),scopes,
      ...(name==="revoked"?{revokedAt:new Date()}:{}),
    }});
  }
  const clientId="b2-test-"+id;
  await prisma.oAuthClient.create({data:{
    tenantId:tenantA,clientId,name:"B2 Synthetic OAuth",description:"Isolated loopback",
    redirectUris:[base+"/callback"],allowedScopes:["api:read","sessions:read"],
    grantTypes:["authorization_code","refresh_token"],isConfidential:false,
    createdById:userA
  }});
  return {emailA:accountA.email,emailB:accountB.email,password,keyA,keyB,limited,revoked,clientId};
}
async function startServer(){
  const safe={};
  for(const key of ["SystemRoot","WINDIR","PATH","TEMP","TMP","APPDATA","LOCALAPPDATA","USERPROFILE","COMSPEC","PATHEXT"]){
    if(process.env[key])safe[key]=process.env[key];
  }
  const secret=random()+random();
  Object.assign(safe,{
    NODE_ENV:"production",NEXT_TELEMETRY_DISABLED:"1",
    AUTH_SECRET:secret,NEXTAUTH_SECRET:secret,AUTH_TRUST_HOST:"true",
    AUTH_URL:base,NEXTAUTH_URL:base,BASE_URL:base,
    DATABASE_URL:process.env.DATABASE_URL,
    WA_AKG_MCP_ENABLED:"false",DISABLE_TELEMETRY:"true"
  });
  const out=createWriteStream(join(dir,"http-next.stdout.log"),{flags:"wx"});
  const err=createWriteStream(join(dir,"http-next.stderr.log"),{flags:"wx"});
  server=spawn(process.execPath,["node_modules/next/dist/bin/next","start","-H","127.0.0.1","-p",String(port)],{
    cwd:repo,env:safe,windowsHide:true,stdio:["ignore","pipe","pipe"]
  });
  server.stdout.pipe(out);
  server.stderr.pipe(err);
  const until=Date.now()+45000;
  while(Date.now()<until && server.exitCode===null){
    try{
      const r=await req("/");
      if(r.status>=200 && r.status<500){record("server-loopback-start",true,r.status);return;}
    }catch{}
    await new Promise(resolve=>setTimeout(resolve,700));
  }
  record("server-loopback-start",false,0);
  throw new Error("NEXT_SERVER_NOT_READY");
}

async function httpCases(){
  const empty=await req("/api/tenants");
  record("anonymous-tenants-denied",empty.status===401,empty.status);
  const none=await req("/api/sessions");
  record("anonymous-sessions-denied",none.status===401,none.status);
  const fixture=await seed();
  const loginA=await login(fixture.emailA,fixture.password);
  const loginB=await login(fixture.emailB,fixture.password);
  record("user-a-authenticated",loginA.ok&&loginA.userId===userA,loginA.status);
  record("user-b-authenticated",loginB.ok&&loginB.userId===userB,loginB.status);
  if(!loginA.ok||!loginB.ok)throw new Error("SYNTHETIC_LOGIN_UNAVAILABLE");
  const select=async(jar,tenant)=>req("/api/tenants/current",{
    jar,method:"POST",headers:{"x-tenant-id":tenant,origin:base}
  });
  const aSelected=await select(loginA.jar,tenantA);
  const bSelected=await select(loginB.jar,tenantB);
  record("owner-select-own-tenant",aSelected.status===200,aSelected.status);
  record("viewer-select-own-tenant",bSelected.status===200,bSelected.status);
  const aCross=await req("/api/tenants/current",{jar:loginA.jar,headers:{"x-tenant-id":tenantB}});
  record("owner-denied-other-tenant",aCross.status===404,aCross.status);
  const bCross=await req("/api/tenants/current",{jar:loginB.jar,headers:{"x-tenant-id":tenantA}});
  record("viewer-denied-other-tenant",bCross.status===404,bCross.status);
  const aMembers=await req("/api/tenants/current/members",{jar:loginA.jar,headers:{"x-tenant-id":tenantA}});
  record("owner-members-allowed",aMembers.status===200&&Array.isArray(aMembers.data?.members)&&
    aMembers.data.members.some(m=>m.userId===userA)&&aMembers.data.members.every(m=>m.tenantId===tenantA),aMembers.status);
  const bMembers=await req("/api/tenants/current/members",{jar:loginB.jar,headers:{"x-tenant-id":tenantB}});
  record("viewer-members-denied",bMembers.status===403,bMembers.status);
  const aSessions=await req("/api/sessions",{jar:loginA.jar});
  record("session-a-only-own",isOwn(aSessions,sessionA,sessionB),aSessions.status);
  const bSessions=await req("/api/sessions",{jar:loginB.jar});
  record("session-b-only-own",isOwn(bSessions,sessionB,sessionA),bSessions.status);
  const keyGet=async (value,tenant) => req("/api/sessions",{headers:{"x-api-key":value,...(tenant?{"x-tenant-id":tenant}:{})}});
  const keyA=await keyGet(fixture.keyA,tenantA);
  record("api-key-a-own-tenant",isOwn(keyA,sessionA,sessionB),keyA.status);
  const keyB=await keyGet(fixture.keyB,tenantB);
  record("api-key-b-own-tenant",isOwn(keyB,sessionB,sessionA),keyB.status);
  const wrong=await keyGet(fixture.keyA,tenantB);
  record("api-key-cross-tenant-denied",wrong.status===401,wrong.status);
  const limited=await keyGet(fixture.limited,tenantA);
  record("api-key-missing-scope-denied",limited.status===401,limited.status);
  const revoked=await keyGet(fixture.revoked,tenantA);
  record("api-key-revoked-denied",revoked.status===401,revoked.status);
  const adminKey=await req("/api/tenants/current/members",{headers:{"x-api-key":fixture.keyA,"x-tenant-id":tenantA}});
  record("api-key-no-tenant-admin",adminKey.status===401,adminKey.status);
  const writeKey=await req("/api/sessions",{method:"POST",headers:{"x-api-key":fixture.keyA,"x-tenant-id":tenantA,"content-type":"application/json"},body:"{}"});
  record("api-key-read-only-no-write",writeKey.status===401,writeKey.status);
  await oauthCases(fixture,loginA,loginB);
}
async function oauthCases(fixture,loginA,loginB){
  const verifier=random();
  const challenge=createHash("sha256").update(verifier).digest("base64url");
  const parameters=new URLSearchParams({
    response_type:"code",client_id:fixture.clientId,redirect_uri:base+"/callback",
    code_challenge:challenge,code_challenge_method:"S256",
    state:"state-"+id,scope:"api:read sessions:read"
  });
  const grant=await req("/api/oauth/authorize?"+parameters,{jar:loginA.jar});
  const consent=grant.location?new URL(grant.location,base):null;
  const requestId=consent?.searchParams.get("requestId");
  record("oauth-authorization-redirect",Boolean(requestId)&&[302,303,307,308].includes(grant.status),grant.status);
  if(!requestId)return;
  const selected=new URLSearchParams({requestId,decision:"approve"});
  selected.append("sessionIds",sessionA);
  const decision=await req("/api/oauth/authorize/decision",{method:"POST",jar:loginA.jar,
    headers:{origin:base,"content-type":"application/x-www-form-urlencoded"},body:selected.toString()});
  const callback=decision.location?new URL(decision.location,base):null;
  const code=callback?.searchParams.get("code");
  record("oauth-consent-code",decision.status===303&&Boolean(code)&&callback?.searchParams.get("state")==="state-"+id,decision.status);
  if(!code)return;
  const tokenRequest=async value=>req("/api/oauth/token",{method:"POST",
    headers:{"content-type":"application/x-www-form-urlencoded"},
    body:new URLSearchParams({grant_type:"authorization_code",client_id:fixture.clientId,
      redirect_uri:base+"/callback",code,code_verifier:value}).toString()});
  const wrong=await tokenRequest("A".repeat(43));
  record("oauth-pkce-reject-wrong-verifier",wrong.status===400,wrong.status);
  const minted=await tokenRequest(verifier);
  const access=minted.data?.access_token;
  record("oauth-code-exchange",minted.status===200&&typeof access==="string"&&access.length>24,minted.status);
  if(!access)return;
  const replay=await tokenRequest(verifier);
  record("oauth-replayed-code-denied",replay.status===400,replay.status);
  const bearer={authorization:"Bearer "+access};
  const oauthRead=await req("/api/sessions",{headers:bearer});
  record("oauth-token-tenant-a-own-session",isOwn(oauthRead,sessionA,sessionB),oauthRead.status);
  const oauthCross=await req("/api/sessions",{headers:{...bearer,"x-tenant-id":tenantB}});
  record("oauth-token-cross-tenant-denied",oauthCross.status===401,oauthCross.status);
  const oauthAdmin=await req("/api/tenants/current/members",{headers:{...bearer,"x-tenant-id":tenantA}});
  record("oauth-token-tenant-admin-denied",oauthAdmin.status===401,oauthAdmin.status);
  const oauthWrite=await req("/api/sessions",{method:"POST",headers:{...bearer,"content-type":"application/json"},body:"{}"});
  record("oauth-read-only-write-denied",oauthWrite.status===401,oauthWrite.status);
  const bGrant=await req("/api/oauth/authorize?"+parameters,{jar:loginB.jar});
  const bConsent=bGrant.location?new URL(bGrant.location,base):null;
  const bRequestId=bConsent?.searchParams.get("requestId");
  if(bRequestId){
    const bDecision=await req("/api/oauth/authorize/decision",{method:"POST",jar:loginB.jar,
      headers:{origin:base,"content-type":"application/x-www-form-urlencoded"},
      body:new URLSearchParams({requestId:bRequestId,decision:"approve"}).toString()});
    record("oauth-other-tenant-consent-denied",bDecision.status===400||bDecision.status===403,bDecision.status);
  }else record("oauth-other-tenant-consent-denied",bGrant.status===400||bGrant.status===403,bGrant.status);
}

async function shutdown(){
  if(!server)return true;
  if(server.exitCode!==null||server.signalCode!==null)return true;
  const exit=new Promise(resolve=>server.once("exit",()=>resolve(true)));
  server.kill("SIGTERM");
  await Promise.race([exit,new Promise(resolve=>setTimeout(resolve,3500))]);
  if(server.exitCode===null&&server.signalCode===null&&Number.isInteger(server.pid)){
    const killer=spawn("taskkill",["/PID",String(server.pid),"/T","/F"],{windowsHide:true,stdio:"ignore"});
    await new Promise(resolve=>{killer.once("exit",resolve);setTimeout(resolve,3000);});
    await Promise.race([exit,new Promise(resolve=>setTimeout(resolve,2000))]);
  }
  return server.exitCode!==null||server.signalCode!==null;
}
let phase="preflight";
let failure=null,stopped=false;
try{
  try{
    const already=await req("/");
    if(already.status>0)throw new Error("HTTP_PORT_NOT_ISOLATED");
  }catch(error){
    if(error.message==="HTTP_PORT_NOT_ISOLATED")throw error;
  }
  phase="start_server";
  await startServer();
  phase="authenticated_http_tests";
  await httpCases();
}catch(error){
  failure=phase+":"+(error?.code||error?.message||"error").replace(/[^A-Za-z0-9:._-]/g,"_").slice(0,110);
  console.log("RUN_FAILURE="+failure);
}finally{
  phase="shutdown";
  try{stopped=await shutdown();}catch{stopped=false;}
  await prisma.$disconnect().catch(()=>{});
  const passed=checks.filter(x=>x.pass).length;
  const failed=checks.filter(x=>!x.pass).length;
  const result={suite:"synthetic-http-tenant-api-oauth-pkce",sandboxId:id,
    passed,failed,total:checks.length,serverStopped:stopped,failure,
    assertions:checks,limitations:[
      "Two synthetic tenants and a disposable local MySQL instance only",
      "No external WhatsApp sends, no production user accounts",
      "No superadmin elevation or MFA provisioning exercised"
    ]};
  writeFileSync(join(dir,"http-summary.json"),JSON.stringify(result,null,2),{flag:"wx",mode:0o600});
  console.log("RESULT;PASSED="+passed+";FAILED="+failed+";TOTAL="+checks.length+";SERVER_STOPPED="+stopped+";REPORT=http-summary.json");
  if(failed||failure||!stopped||passed<20)process.exitCode=1;
}
