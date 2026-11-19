import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

function source(relativeToSrc: string): string {
  return readFileSync(new URL("../../" + relativeToSrc, import.meta.url), "utf8");
}

test("global system settings writes require privileged MFA and audited transaction", () => {
  const route = source("app/api/settings/system/route.ts");
  assert.match(route, /withPrivilegedAdministration\(req,/);
  assert.match(route, /tx\.systemConfig\.upsert/);
  assert.match(route, /getPlatformAdministratorSessionUser\(request\)/);
});

test("user creation uses privileged transaction and rejects unverified bearer reads", () => {
  const route = source("app/api/users/route.ts");
  assert.match(route, /withPrivilegedAdministration\(request,/);
  assert.match(route, /tx\.user\.create/);
  assert.match(route, /getPlatformAdministratorSessionUser\(request\)/);
  assert.doesNotMatch(route, /getAuthenticatedUser/);
});

test("user changes and deletions each require MFA and audit", () => {
  const route = source("app/api/users/[id]/route.ts");
  assert.equal((route.match(/withPrivilegedAdministration\(request,/g) ?? []).length, 2);
  assert.match(route, /tx\.user\.update/);
  assert.match(route, /tx\.user\.delete/);
  assert.match(route, /Last superadmin cannot be deleted/);
});

test("global notification broadcast writes inside privileged transaction", () => {
  const route = source("app/api/notifications/route.ts");
  assert.match(route, /withPrivilegedAdministration\(request,/);
  assert.match(route, /tx\.notification\.createMany/);
  assert.match(route, /result\.ok && global\.io/);
});

test("admin privileged gate rejects bearer and requires TOTP, reason, audit", () => {
  const gate = source("lib/tenancy/privileged.ts");
  assert.match(gate, /request\.headers\.has\("authorization"\)/);
  assert.match(gate, /request\.headers\.has\("x-api-key"\)/);
  assert.match(gate, /mfa_and_reason_required/);
  assert.match(gate, /request.method !== "GET"/);
  assert.match(gate, /origin && origin !== requestPublicOrigin/);
  assert.match(gate, /verifyAdminTotp/);
  assert.match(gate, /tx\.adminAccessEvent\.createMany/);
  assert.match(gate, /tx\.adminAccessEvent\.update/);
});

test("admin UI supplies step-up credentials without persisting TOTP", () => {
  for (const path of ["app/dashboard/users/page.tsx", "app/dashboard/settings/page.tsx", "app/dashboard/notifications/page.tsx"]) {
    const page = source(path);
    assert.match(page, /AdminStepUpFields/);
    assert.match(page, /x-wa-akg-admin-totp/);
    assert.match(page, /x-wa-akg-admin-reason/);
    assert.ok(page.includes('setAdminTotp("")'));
  }
  const fields = source("components/admin-step-up-fields.tsx");
  assert.doesNotMatch(fields, /localStorage|sessionStorage/);
});
