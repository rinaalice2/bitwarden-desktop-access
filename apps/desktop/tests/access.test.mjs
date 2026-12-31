import assert from "node:assert/strict";
import test from "node:test";
import { accessOrigin, requestOrigin, validToken, accessHeaders } from "../src/main/access-policy.ts";

const origin = "https://vault.example";
const token = { origin, id: "device.access", secret: "test-only" };
const initial = { Authorization: "Bearer test", Cookie: "unrelated" };
test("Dedicate one HTTPS origin to the token", () => {
  assert.equal(accessOrigin("https://VAULT.example:443/"), origin);
  assert.equal(accessOrigin("https://[::1]:8080/"), "https://[::1]:8080");
  for (const raw of ["", null, "http://vault.example", "https://host/..", "https://host/?",
    "https://host#x", "https://user@host", "https://host\\other", "https://host/api"]) {
    assert.equal(accessOrigin(raw), null);
  }
});
test("Validate both credentials and bind them to the stored origin", () => {
  assert.ok(validToken(token, origin));
  for (const invalid of ["", "abc\r\nInjected", " ", "a".repeat(4097), null]) {
    assert.equal(validToken({ ...token, id: invalid }, origin), false);
    assert.equal(validToken({ ...token, secret: invalid }, origin), false);
  }
  assert.equal(validToken(token, "https://different.example"), false);
});
test("Keep API, attachments and WSS on-site and remove headers on every redirected hop", () => {
  for (const url of [origin + "/identity/connect/token", origin + "/api/sync?q=1",
    origin + "/attachments/abc", "wss://vault.example/notifications/hub"]) {
    assert.equal(requestOrigin(url), origin);
    const sent = accessHeaders(initial, url, token);
    assert.equal(sent["CF-Access-Client-Id"], token.id);
    assert.equal(sent["CF-Access-Client-Secret"], token.secret);
    assert.equal(sent.Authorization, initial.Authorization);
    for (const other of [origin + ".example", origin + ":9443", "http://vault.example",
      "https://user@vault.example", "ws://vault.example", "https://sub.vault.example"]) {
      assert.deepEqual(accessHeaders(sent, other, token), initial);
    }
    assert.deepEqual(accessHeaders(sent, url), initial);
    assert.deepEqual(accessHeaders({ ...sent, "cf-access-client-secret": "extra" }, url), initial);
  }
});
