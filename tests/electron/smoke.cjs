// Only a temporary local profile, fake credentials and loopback servers are used.
const { app, BrowserWindow, session, safeStorage } = require("electron");
const assert = require("node:assert/strict");
const { X509Certificate } = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const https = require("node:https");
const { installAccess } = require("./access.main.js");
const { once } = require("node:events");

const profile = path.join(__dirname, "temporary-profile");
fs.mkdirSync(profile, { recursive: true });
app.setPath("userData", profile);
if (process.platform === "linux") app.commandLine.appendSwitch("password-store", "gnome-libsecret");

const cert = fs.readFileSync(path.join(__dirname, "local.pem"));
const key = fs.readFileSync(path.join(__dirname, "local.key"));
const fingerprint = new X509Certificate(cert).fingerprint256;
const seen = [];
async function listen(redirect) {
  const server = https.createServer({ key, cert }, (req, res) => {
    seen.push(req.headers);
    res.setHeader("Access-Control-Allow-Origin", "*");
    if (req.url === "/redirect" && redirect) res.writeHead(302, { Location: redirect });
    res.end("ok");
  });
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  return "https://127.0.0.1:" + server.address().port;
}

async function run() {
  await app.whenReady();
  const target = await listen();
  const origin = await listen(target);
  const client = session.fromPartition("persist:smoke");
  // Trust exactly the locally generated certificate in this isolated test session.
  client.setCertificateVerifyProc(({ hostname, certificate }, done) => {
    const local = hostname === "127.0.0.1" &&
      new X509Certificate(certificate.data).fingerprint256 === fingerprint;
    done(local ? 0 : -3);
  });
  const win = new BrowserWindow({ show: false, webPreferences: {
    session: client, sandbox: true, contextIsolation: true, nodeIntegration: false,
    preload: path.join(__dirname, "preload.cjs"),
  } });
  installAccess(client, (sender) => sender === win.webContents);
  await win.loadFile(path.join(__dirname, "index.html"));
  const call = (...args) => win.webContents.executeJavaScript(
    "window.configure(..."+ JSON.stringify([origin, ...args]) +")",
  );
  const get = (route) => win.webContents.executeJavaScript(
    "fetch("+ JSON.stringify(origin + route) +").then(r => r.text())",
  );
  const secret = "test-only-not-a-real-secret";
  assert.equal(await call("status"), "empty");
  assert.equal(await call("save", "test", "bad\ninput"), "invalid");
  const result = await call("save", "device.access", secret);
  if (process.platform === "linux") console.log("Storage:", safeStorage.getSelectedStorageBackend());
  assert.equal(result, "saved");
  const dir = path.join(profile, "access-v1");
  const stored = fs.readFileSync(path.join(dir, fs.readdirSync(dir)[0]));
  assert.ok(!stored.includes(secret));
  assert.equal(JSON.parse((await safeStorage.decryptStringAsync(stored)).result).origin, origin);
  assert.equal(await call("status"), "saved");
  assert.equal(await get("/api/sync"), "ok");
  assert.equal(seen.at(-1)["cf-access-client-id"], "device.access");
  assert.equal(seen.at(-1)["cf-access-client-secret"], secret);
  assert.equal(await get("/redirect"), "ok");
  assert.equal(seen.at(-2)["cf-access-client-secret"], secret);
  assert.equal(seen.at(-1)["cf-access-client-secret"], undefined);
  assert.equal(seen.at(-1)["cf-access-client-id"], undefined);
  assert.equal(await call("remove"), "empty");
  assert.equal(await get("/after"), "ok");
  assert.equal(seen.at(-1)["cf-access-client-secret"], undefined);
  assert.deepEqual(fs.readdirSync(dir), []);
  console.log("PASS encrypted storage, renderer IPC, HTTPS API, cross-port redirect, removal");
}

setTimeout(() => app.exit(2), 90000);
run().then(() => app.exit(0), (err) => { console.error(err); app.exit(1); });
