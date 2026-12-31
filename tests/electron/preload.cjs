const { contextBridge, ipcRenderer } = require("electron");
contextBridge.exposeInMainWorld("configure", (...args) =>
  ipcRenderer.invoke("vault-access:settings", ...args),
);
