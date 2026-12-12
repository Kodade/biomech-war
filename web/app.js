// BioMech War — Light Landing Page Interactivity
// 1. Polls /health on the same origin for live Room-Code Server status.
// 2. Highlights the visitor's OS download card automatically.
// 3. Copy-to-clipboard button for the git clone snippet.

(function () {
  // 1. Live Room-Code Server health check
  const dot = document.getElementById("status-dot");
  const text = document.getElementById("status-text");

  fetch("/health", { cache: "no-store" })
    .then((res) => (res.ok ? res.json() : Promise.reject(new Error("HTTP " + res.status))))
    .then((data) => {
      if (data && data.ok) {
        dot.classList.add("online");
        text.textContent = "ROOM SERVER ONLINE";
      } else {
        dot.classList.add("offline");
        text.textContent = "ROOM SERVER OFFLINE";
      }
    })
    .catch(() => {
      dot.classList.add("offline");
      text.textContent = "ROOM SERVER OFFLINE";
    });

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
      macos: "DOWNLOAD FOR MACOS (v0.1.9)",
      windows: "DOWNLOAD FOR WINDOWS (v0.1.9)",
      linux: "DOWNLOAD FOR LINUX (v0.1.9)",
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
