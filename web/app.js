// BioMech War — Light Landing Page Interactivity
// 1. Polls /health on the same origin for live Room-Code Server status.
// 2. Highlights the visitor's OS download card automatically.
// 3. Copy-to-clipboard button for the git clone snippet.

(function () {
  // 1. Live Room-Code Server health check (bounded timeout + visibility-aware polling)
  const dot = document.getElementById("status-dot");
  const text = document.getElementById("status-text");
  const HEALTH_TIMEOUT_MS = 6000;
  const HEALTH_REFRESH_MS = 30000;

  if (dot && text) {
    let activeController = null;
    let refreshTimer = null;
    let latestRequestId = 0;

    function setServerStatus(online) {
      dot.classList.toggle("online", online);
      dot.classList.toggle("offline", !online);
      text.textContent = online ? "ROOM SERVER ONLINE" : "ROOM SERVER OFFLINE";
    }

    function checkHealth() {
      if (activeController) {
        activeController.abort();
      }
      const controller = typeof AbortController !== "undefined" ? new AbortController() : null;
      activeController = controller;
      const requestId = ++latestRequestId;
      const timeoutId = controller
        ? setTimeout(() => controller.abort(), HEALTH_TIMEOUT_MS)
        : null;

      fetch("/health", {
        cache: "no-store",
        signal: controller ? controller.signal : undefined,
      })
        .then((res) => (res.ok ? res.json() : Promise.reject(new Error("HTTP " + res.status))))
        .then((data) => {
          if (requestId !== latestRequestId) return;
          setServerStatus(Boolean(data && data.ok));
        })
        .catch(() => {
          if (requestId !== latestRequestId) return;
          setServerStatus(false);
        })
        .finally(() => {
          if (timeoutId !== null) clearTimeout(timeoutId);
          if (activeController === controller) activeController = null;
        });
    }

    function startPolling() {
      if (refreshTimer !== null) clearInterval(refreshTimer);
      refreshTimer = setInterval(() => {
        if (document.visibilityState === "visible") {
          checkHealth();
        }
      }, HEALTH_REFRESH_MS);
    }

    document.addEventListener("visibilitychange", () => {
      if (document.visibilityState === "visible") {
        checkHealth();
        startPolling();
      }
    });

    window.addEventListener("pagehide", () => {
      if (refreshTimer !== null) {
        clearInterval(refreshTimer);
        refreshTimer = null;
      }
      if (activeController) {
        activeController.abort();
        activeController = null;
      }
    });

    checkHealth();
    startPolling();
  }

  // 2. Detect OS and highlight the matching download card
  const ua = (navigator.userAgent || "").toLowerCase();
  let detectedOs = null;
  if (ua.includes("mac")) detectedOs = "macos";
  else if (ua.includes("win")) detectedOs = "windows";
  else if (ua.includes("linux")) detectedOs = "linux";

  if (detectedOs) {
    const card = document.querySelector('.card[data-os="' + detectedOs + '"]');
    if (card) card.classList.add("recommended");
    const labelMap = {
      macos: "DOWNLOAD FOR MACOS (v0.2.0)",
      windows: "DOWNLOAD FOR WINDOWS (v0.2.0)",
      linux: "DOWNLOAD FOR LINUX (v0.2.0)",
    };
    const heroLabel = document.getElementById("hero-download-label");
    if (heroLabel && labelMap[detectedOs]) {
      heroLabel.textContent = labelMap[detectedOs];
    }
  }

  // 3. Copy quick-start snippet
  const copyBtn = document.getElementById("copy-clone");
  const snippet = document.getElementById("clone-snippet");
  if (copyBtn && snippet && navigator.clipboard) {
    copyBtn.addEventListener("click", () => {
      navigator.clipboard.writeText(snippet.textContent.trim()).then(() => {
        copyBtn.textContent = "COPIED";
        setTimeout(() => {
          copyBtn.textContent = "COPY";
        }, 1600);
      });
    });
  }
})();
