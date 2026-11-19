import test from "node:test";
import assert from "node:assert/strict";
import { parseSystemSettingsInput } from "../system-settings";

const validSettings = {
  appName: "Atendimento Pro",
  logoUrl: "/brand.svg",
  faviconUrl: "https://cdn.example.test/favicon.ico",
  timezone: "America/Sao_Paulo",
  enableRegistration: false,
};

test("accepts the supported SUPERADMIN system settings contract", () => {
  const result = parseSystemSettingsInput(validSettings);
  assert.equal(result.success, true);
});

test("rejects unsafe assets and unknown fields", () => {
  const result = parseSystemSettingsInput({
    ...validSettings,
    logoUrl: "javascript:alert(1)",
    secret: "must-not-be-persisted",
  });
  assert.equal(result.success, false);
});

test("rejects incomplete settings instead of applying implicit defaults", () => {
  const result = parseSystemSettingsInput({ appName: "Atendimento Pro" });
  assert.equal(result.success, false);
});
