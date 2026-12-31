import { contextBridge, ipcRenderer } from "electron";

import { ipc } from "./preload.base";

/**
 * Bitwarden Preload script.
 *
 * This file contains the "glue" between the main process and the renderer process. Please ensure
 * that you have read through the following articles before modifying any preload script.
 *
 * https://www.electronjs.org/docs/latest/tutorial/tutorial-preload
 * https://www.electronjs.org/docs/latest/api/context-bridge
 */

// Each team owns a subspace of the `ipc` global variable in the renderer.
export { ipc };

contextBridge.exposeInMainWorld("ipc", ipc);

// Write-only token settings. Never expose stored credentials to a renderer.
contextBridge.exposeInMainWorld("vaultAccess", {
  configure: (server: string, action: string, id?: string, secret?: string) =>
    ipcRenderer.invoke("vault-access:settings", server, action, id, secret),
});
