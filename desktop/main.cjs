const { app, BrowserWindow, shell } = require("electron");
const path = require("node:path");

function openExternal(url) {
  try {
    const parsedUrl = new URL(url);
    if (parsedUrl.protocol === "https:" || parsedUrl.protocol === "http:") {
      void shell.openExternal(parsedUrl.toString()).catch((error) => {
        console.error("Could not open external link:", error);
      });
    }
  } catch (error) {
    console.error("Could not parse external link:", error);
  }
}

function createWindow() {
  const window = new BrowserWindow({
    width: 1200,
    height: 800,
    minWidth: 720,
    minHeight: 560,
    backgroundColor: "#0b1720",
    autoHideMenuBar: true,
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  });

  window.webContents.setWindowOpenHandler(({ url }) => {
    openExternal(url);
    return { action: "deny" };
  });

  window.webContents.on("will-navigate", (event, url) => {
    if (!url.startsWith("file://")) {
      event.preventDefault();
      openExternal(url);
    }
  });

  void window
    .loadFile(path.join(__dirname, "../app/src/main/assets/index.html"))
    .catch((error) => {
      console.error("Could not load MegaGramm:", error);
      app.quit();
    });
}

app.whenReady().then(() => {
  createWindow();

  app.on("activate", () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
}).catch((error) => {
  console.error("Could not start MegaGramm:", error);
  app.quit();
});

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});
