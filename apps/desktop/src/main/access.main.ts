import { createHash, randomUUID } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";

import { app, ipcMain, safeStorage } from "electron";

import { accessHeaders, accessOrigin, requestOrigin, ServiceToken, validToken } from "./access-policy";

async function secureStorage() {
  if (!(await safeStorage.isAsyncEncryptionAvailable())) {
    return false;
  }
  return process.platform !== "linux" ||
    !["basic_text", "unknown"].includes(safeStorage.getSelectedStorageBackend());
}

export function installAccess(
  session: Electron.Session,
  trusted: (sender: Electron.WebContents) => boolean,
) {
  const dir = join(app.getPath("userData"), "access-v1");
  const fileFor = (origin: string) => join(dir, createHash("sha256").update(origin).digest("hex"));
  const cache = new Map<string, Promise<ServiceToken>>();
  const read = async (origin: string) => {
    if (!(await secureStorage())) {
      throw new Error("Keyring unavailable");
    }
    const { result } = await safeStorage.decryptStringAsync(readFileSync(fileFor(origin)));
    const token: unknown = JSON.parse(result);
    if (!validToken(token, origin)) {
      throw new Error("Invalid record");
    }
    return token;
  };

  ipcMain.handle("vault-access:settings", async (event, server: unknown, action: unknown,
    id: unknown, secret: unknown) => {
    const origin = accessOrigin(server);
    if (!origin || event.senderFrame !== event.sender.mainFrame || !trusted(event.sender)) {
      return "invalid";
    }
    const file = fileFor(origin);
    try {
      if (action === "status") {
        return existsSync(file) ? "saved" : "empty";
      }
      if (action === "remove") {
        rmSync(file, { force: true });
        cache.delete(origin);
        return "empty";
      }
      const token = { origin, id, secret };
      if (action !== "save" || !validToken(token, origin)) {
        return "invalid";
      }
      if (!(await secureStorage())) {
        return "storage";
      }
      const bytes = await safeStorage.encryptStringAsync(JSON.stringify(token));
      mkdirSync(dir, { recursive: true, mode: 0o700 });
      const temp = join(dir, randomUUID());
      try {
        writeFileSync(temp, bytes, { mode: 0o600, flag: "wx" });
        renameSync(temp, file);
      } finally {
        rmSync(temp, { force: true });
      }
      cache.set(origin, Promise.resolve(token));
      return "saved";
    } catch {
      return "storage";
    }
  });

  session.webRequest.onBeforeSendHeaders((details, done) => {
    const origin = requestOrigin(details.url);
    const send = (token?: ServiceToken) =>
      done({ requestHeaders: accessHeaders(details.requestHeaders, details.url, token) });
    const sender = details.webContents;
    if (!origin || !sender || !trusted(sender) || !existsSync(fileFor(origin))) {
      send();
      return;
    }
    const pending = cache.get(origin) ?? read(origin);
    cache.set(origin, pending);
    void pending.then(
      (token) => {
        if (cache.get(origin) === pending) {
          send(token);
        } else {
          done({ cancel: true });
        }
      },
      () => {
        if (cache.get(origin) === pending) {
          cache.delete(origin);
        }
        done({ cancel: true });
      },
    );
  });
}
