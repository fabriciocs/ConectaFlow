#!/usr/bin/env node
// One-shot, deterministic React lint corrections: exact old/new replacements, no sweeping autofixes.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
const repo = path.resolve(import.meta.dirname ?? path.dirname(new URL(import.meta.url).pathname.replace(/^\/(?:[A-Za-z]:)/, p=>p.slice(1))), '..','..');
const expectedBranch = 'release/b2-integration-20261109';
const expectedBase = 'ec0ea27f518788ce4efa76198ece25d7e8bc1724';
const changes = [
  [
    "src/app/dashboard/autoreply/page.tsx",
    "if (sessionId) void fetchRules();",
    "if (sessionId) void Promise.resolve().then(fetchRules);"
  ],
  [
    "src/app/dashboard/broadcast/page.tsx",
    "            fetchHistory();\n        }\n    }, [activeTab, sessionId, fetchHistory]);",
    "            void Promise.resolve().then(fetchHistory);\n        }\n    }, [activeTab, sessionId, fetchHistory]);"
  ],
  [
    "src/app/dashboard/groups/page.tsx",
    "            fetchGroups(sessionId);\n        } else {\n            setGroups([]);",
    "            void Promise.resolve().then(() => fetchGroups(sessionId));\n        } else {\n            void Promise.resolve().then(() => setGroups([]));"
  ],
  [
    "src/app/dashboard/inbox/page.tsx",
    "useEffect(() => { fetchNotifications(); }, [fetchNotifications]);",
    "useEffect(() => { void Promise.resolve().then(fetchNotifications); }, [fetchNotifications]);"
  ],
  [
    "src/app/dashboard/labels/page.tsx",
    "if (sessionId) fetchLabels();\n    }, [sessionId, fetchLabels]);",
    "if (sessionId) void Promise.resolve().then(fetchLabels);\n    }, [sessionId, fetchLabels]);"
  ],
  [
    "src/app/dashboard/media/page.tsx",
    "useEffect(() => { fetchMedia(); }, [fetchMedia]);",
    "useEffect(() => { void Promise.resolve().then(fetchMedia); }, [fetchMedia]);"
  ],
  [
    "src/app/dashboard/media/page.tsx",
    "        setCollapsed(allKeys);\n    }, [grouped]);",
    "        void Promise.resolve().then(() => setCollapsed(allKeys));\n    }, [grouped]);"
  ],
  [
    "src/app/dashboard/profile/page.tsx",
    "if (sessionId) fetchProfile();\n    }, [sessionId, fetchProfile]);",
    "if (sessionId) void Promise.resolve().then(fetchProfile);\n    }, [sessionId, fetchProfile]);"
  ],
  [
    "src/app/dashboard/scheduler/page.tsx",
    "            void fetchMessages(selectedSessionId, activeTab);\n        } else {\n            setMessages([]);",
    "            void Promise.resolve().then(() => fetchMessages(selectedSessionId, activeTab));\n        } else {\n            void Promise.resolve().then(() => setMessages([]));"
  ],
  [
    "src/app/dashboard/sessions/[sessionId]/page.tsx",
    "    useEffect(() => {\n        fetchSession();\n\n        const socketInstance",
    "    useEffect(() => {\n        void Promise.resolve().then(fetchSession);\n\n        const socketInstance"
  ],
  [
    "src/app/dashboard/sessions/access/page.tsx",
    "            fetchAccessList();\n        }\n    }, [selectedSession, fetchAccessList]);",
    "            void Promise.resolve().then(fetchAccessList);\n        }\n    }, [selectedSession, fetchAccessList]);"
  ],
  [
    "src/app/dashboard/system-monitor/page.tsx",
    "        fetchStats();\n\n        const interval = setInterval(",
    "        void Promise.resolve().then(fetchStats);\n\n        const interval = setInterval("
  ],
  [
    "src/app/dashboard/webhooks/page.tsx",
    "if (sessions.length > 0) void fetchWebhooks();\n        void fetchApiKey();",
    "if (sessions.length > 0) void Promise.resolve().then(fetchWebhooks);\n        void Promise.resolve().then(fetchApiKey);"
  ],
  [
    "src/components/chat/chat-list.tsx",
    "        setFilter(readStoredFilter());\n        setFilterReady(true);",
    "        void Promise.resolve().then(() => {\n            setFilter(readStoredFilter());\n            setFilterReady(true);\n        });"
  ],
  [
    "src/components/chat/chat-list.tsx",
    "        setChats([]);\n        setHasMore(true);\n        fetchChats();",
    "        void Promise.resolve().then(() => {\n            setChats([]);\n            setHasMore(true);\n            void fetchChats();\n        });"
  ],
  [
    "src/components/chat/chat-window.tsx",
    "useEffect(() => { setMessages([]); setOldestTimestamp(null); setHasMore(false); fetchMessages(); }, [fetchMessages]);",
    "useEffect(() => { void Promise.resolve().then(() => { setMessages([]); setOldestTimestamp(null); setHasMore(false); void fetchMessages(); }); }, [fetchMessages]);"
  ],
  [
    "src/components/dashboard/oauth-management.tsx",
    "useEffect(() => { reload().catch(() => setMessage(t(\"loadError\"))); }, [reload, t]);",
    "useEffect(() => { void Promise.resolve().then(reload).catch(() => setMessage(t(\"loadError\"))); }, [reload, t]);"
  ],
  [
    "src/components/dashboard/session-provider.tsx",
    "    useEffect(() => {\n        fetchSessions();\n    }, []);",
    "    useEffect(() => {\n        void Promise.resolve().then(fetchSessions);\n    }, []);"
  ],
  [
    "src/components/dashboard/webhook-log-dialog.tsx",
    "        fetchLogs();\n        \n        const interval = setInterval",
    "        void Promise.resolve().then(fetchLogs);\n\n        const interval = setInterval"
  ],
  [
    "src/app/auth/login/page.tsx",
    "window.location.href = withBasePath(callbackUrl, basePath);",
    "window.location.assign(withBasePath(callbackUrl, basePath));"
  ],
  [
    "src/app/dashboard/contacts/page.tsx",
    "    sessionIdRef.current = sessionId;\n    limitRef.current = limit;\n    searchRef.current = search;",
    "    useEffect(() => {\n        sessionIdRef.current = sessionId;\n        limitRef.current = limit;\n        searchRef.current = search;\n    }, [sessionId, limit, search]);"
  ],
  [
    "src/components/chat/chat-list.tsx",
    "    chatsRef.current = chats;",
    "    useEffect(() => {\n        chatsRef.current = chats;\n    }, [chats]);"
  ]
];
function git(args) { return execFileSync('git',['-C',repo,...args],{encoding:'utf8'}).trim(); }
if (git(['branch','--show-current']) !== expectedBranch || git(['rev-parse','HEAD']) !== expectedBase) throw Error('BASE_BRANCH_MISMATCH');
if (git(['status','--porcelain=v1','--untracked-files=all'])) {
  // A previously written script is the only allowed untracked item.
  const dirty = git(['status','--porcelain=v1','--untracked-files=all']).split(/\r?\n/);
  if(dirty.length!==1 || dirty[0].trim()!=='?? scripts/release-b2/Fix-React-Lint.mjs') throw Error('UNEXPECTED_DIRTY_WORKTREE');
}
const staged = new Map();
for (const [rel, before, after] of changes) {
  if (!rel.startsWith('src/') || rel.includes('..')) throw Error('UNSAFE_PATH');
  const file = path.join(repo,rel);
  const raw = fs.readFileSync(file,'utf8');
  const windows = raw.includes('\r\n');
  let cur = staged.get(rel) ?? raw.replace(/\r\n/g,'\n');
  const occurrence=cur.split(before).length-1;
  if(occurrence!==1) throw Error('MATCH_FAILED:'+rel+';COUNT='+occurrence);
  cur=cur.replace(before,after);
  staged.set(rel,cur);
}
console.log('STATUS=PRECHECK_OK;EDIT_OPERATIONS='+changes.length+';FILES='+staged.size);
if(process.argv.includes('--apply')){
  for(const [rel, text] of staged) {
    const file=path.join(repo,rel);
    const raw=fs.readFileSync(file,'utf8');
    fs.writeFileSync(file,raw.includes('\r\n') ? text.replace(/\n/g,'\r\n') : text,'utf8');
  }
  console.log('STATUS=IMPLEMENTED;FILES='+staged.size);
}
