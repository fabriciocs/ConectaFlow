import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

const route = readFileSync(new URL("../../app/api/users/route.ts", import.meta.url), "utf8");

test("user directory read requires a verified platform administrator browser session", () => {
  const [getBody] = route.split("export async function GET(request: Request) {")[1]?.split("export function POST") ?? [];
  assert.ok(getBody, "GET route is required");
  assert.match(getBody, /request\.headers\.has\("authorization"\)/);
  assert.match(getBody, /request\.headers\.has\("x-api-key"\)/);
  assert.match(getBody, /getPlatformAdministratorSessionUser\(request\)/);
  assert.doesNotMatch(getBody, /withPrivilegedAdministration\(/, "Read should not require a TOTP write challenge");
  assert.match(getBody, /"Cache-Control": "no-store"/);
});

test("user creation still requires privileged MFA, audit, and transactional writes", () => {
  const [, postBody] = route.split("export function POST");
  assert.ok(postBody);
  assert.match(postBody, /withPrivilegedAdministration\(request,/);
  assert.match(postBody, /tx\.user\.create/);
  assert.match(postBody, /tx\.tenant\.create/);
});
