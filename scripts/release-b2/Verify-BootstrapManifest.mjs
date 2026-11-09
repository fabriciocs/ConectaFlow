import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
const root = path.resolve(path.dirname(new URL(import.meta.url).pathname.replace(/^\/(?:[A-Za-z]:)/, s=>s.slice(1))), '..', '..');
const manifest = JSON.parse(fs.readFileSync(path.join(root,'prisma/bootstrap-v2/manifest.json'),'utf8'));
const hash = b => crypto.createHash('sha256').update(b).digest('hex');
const files = [
  ['schema','prisma/schema.prisma','schemaSha256'],
  ['baseline','prisma/bootstrap-v2/migrations/'+manifest.migrationName+'/migration.sql','baselineSha256']
];
let all=true;
for (const [label,rel,key] of files) {
  const raw=fs.readFileSync(path.join(root,rel));
  const canonical=Buffer.from(raw.toString('utf8').replace(/\r\n/g,'\n'),'utf8');
  const gitBlob=execFileSync('git',['-C',root,'show','HEAD:'+rel],{maxBuffer:32*1024*1024});
  const canonicalCRLF=Buffer.from(canonical.toString('utf8').replace(/\n/g,'\r\n'),'utf8');
  const matches={raw:hash(raw)===manifest[key],normalLF:hash(canonical)===manifest[key],normalCRLF:hash(canonicalCRLF)===manifest[key],gitBlob:hash(gitBlob)===manifest[key]};
  console.log('CHECK='+label+';RAW_MATCH='+matches.raw+';LF_MATCH='+matches.normalLF+';CRLF_MATCH='+matches.normalCRLF+';GIT_BLOB_MATCH='+matches.gitBlob+';WORK_BYTES='+raw.length+';BLOB_BYTES='+gitBlob.length);
  all=all&&(matches.raw||matches.normalLF||matches.gitBlob);
}
const initial = execFileSync('git',['-C',root,'show',manifest.sourceCommit+':prisma/schema.prisma'],{maxBuffer:32*1024*1024});
const initialCRLF=Buffer.from(initial.toString('utf8').replace(/\r\n/g,'\n').replace(/\n/g,'\r\n'),'utf8');
console.log('SOURCE_COMMIT_SCHEMA_MATCH='+ (hash(initial)===manifest.schemaSha256)+';CRLF_MATCH='+(hash(initialCRLF)===manifest.schemaSha256));
console.log('MANIFEST_VERIFICATION='+ (all?'PASS_CANONICAL_MATCH':'FAIL_SCHEMA_DRIFT'));
if (!all) process.exitCode=1;
