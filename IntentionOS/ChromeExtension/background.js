const SERVER = "http://localhost:9999/report-url";

function report(url, title, event) {
  if (!url || url.startsWith("chrome://") || url.startsWith("chrome-extension://")) return;

  fetch(SERVER, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ url, title: title || "", event, timestamp: Date.now() })
  }).catch(() => {
    // Server not running — silently ignore
  });
}

// Tab switched
chrome.tabs.onActivated.addListener((activeInfo) => {
  chrome.tabs.get(activeInfo.tabId, (tab) => {
    if (tab && tab.url) report(tab.url, tab.title, "tab_switch");
  });
});

// URL changed within a tab
chrome.tabs.onUpdated.addListener((tabId, changeInfo, tab) => {
  if (changeInfo.url) {
    report(changeInfo.url, tab.title, "navigation");
  }
});

// Chrome window gained focus
chrome.windows.onFocusChanged.addListener((windowId) => {
  if (windowId === chrome.windows.WINDOW_ID_NONE) return;

  chrome.tabs.query({ active: true, windowId }, (tabs) => {
    if (tabs[0] && tabs[0].url) report(tabs[0].url, tabs[0].title, "window_focus");
  });
});
