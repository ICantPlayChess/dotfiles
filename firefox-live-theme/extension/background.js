const HOST_NAME = "quickshell_live_theme";

let port = null;
let retryDelayMs = 1000;

function applyTheme(payload) {
  if (!payload || !payload.colors) {
    return;
  }
  browser.theme.update({
    colors: payload.colors
  }).catch((err) => {
    console.error("Quickshell Live Theme: browser.theme.update failed:", err);
  });
}

function connect() {
  try {
    port = browser.runtime.connectNative(HOST_NAME);
  } catch (err) {
    console.error("Quickshell Live Theme: connectNative failed:", err);
    scheduleReconnect();
    return;
  }

  retryDelayMs = 1000;

  port.onMessage.addListener((message) => {
    applyTheme(message);
  });

  port.onDisconnect.addListener(() => {
    if (browser.runtime.lastError) {
      console.warn("Quickshell Live Theme: host disconnected:", browser.runtime.lastError.message);
    }
    port = null;
    scheduleReconnect();
  });

  try {
    port.postMessage({ type: "ping" });
  } catch (err) {
    console.warn("Quickshell Live Theme: ping failed:", err);
  }
}

function scheduleReconnect() {
  const delay = retryDelayMs;
  retryDelayMs = Math.min(retryDelayMs * 2, 15000);
  setTimeout(connect, delay);
}

connect();
