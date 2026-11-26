import test from "node:test";
import assert from "node:assert/strict";
import { NextRequest } from "next/server";
import { POST } from "@/app/api/oauth/token/route";
import { prisma } from "@/lib/prisma";

function unsupportedGrantRequest() {
  return new NextRequest("http://localhost/api/oauth/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: "grant_type=client_credentials&client_id=disabled-test-client",
  });
}

test("OAuth token endpoint rejects client_credentials before the rate-limit gate", async (t) => {
  t.mock.method(prisma, "$transaction", async () => {
    throw new Error("rate-limit must not be reached for unsupported grants");
  });
  const response = await POST(unsupportedGrantRequest());
  assert.equal(response.status, 400);
  assert.deepEqual(await response.json(), {
    error: "unsupported_grant_type",
    error_description: "The client_credentials grant is not supported",
  });
});

test("OAuth token endpoint fails closed when the shared rate-limit store is unavailable", async (t) => {
  t.mock.method(prisma, "$transaction", async () => {
    throw new Error("synthetic rate-limit database failure");
  });
  const response = await POST(new NextRequest("http://localhost/api/oauth/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: "grant_type=authorization_code",
  }));
  assert.equal(response.status, 429);
  assert.deepEqual(await response.json(), {
    error: "slow_down",
    error_description: "Too many token requests",
  });
  assert.equal(response.headers.get("Retry-After"), "60");
});
