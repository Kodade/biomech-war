(() => {
  const hero = document.querySelector("#hero-download");
  const badge = document.querySelector("[data-release]");
  const platforms = document.querySelectorAll("[data-os]");
  const ua = navigator.userAgent;
  const system = navigator.userAgentData?.platform || navigator.platform || ua;
  const mobile = /Android|iPhone|iPad|iPod|CrOS/i.test(ua) ||
    (/Mac/i.test(system) && navigator.maxTouchPoints > 1);
  const os = mobile ? null : /Win/i.test(system) ? "windows" :
    /Mac/i.test(system) ? "macos" : /Linux/i.test(system) ? "linux" : null;
  const recommended = document.querySelector(`[data-os="${os}"]`);

  // The HTML links remain usable during lookup, offline or on GitHub rate limits.
  if (recommended) {
    recommended.classList.add("recommended");
    hero.href = recommended.href;
    hero.querySelector("span").textContent = "Download for " +
      { macos: "macOS", windows: "Windows", linux: "Linux" }[os];
    if (os !== "linux") {
      document.querySelector("#hero-trust").textContent =
        (os === "macos" ? "Universal · " : "") + recommended.querySelector("span").textContent;
    }
  } else {
    document.querySelector(".secondary").hidden = true;
  }

  async function getJSON(url, signal) {
    const response = await fetch(url, { signal, cache: "no-store" });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    return response.json();
  }

  async function resolveRelease() {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 6000);
    try {
      const release = await getJSON("https://api.github.com/repos/Kodade/biomech-war/releases/latest", controller.signal);
      const tag = release.tag_name;
      if (typeof tag !== "string" || !/^v\d+\.\d+\.\d+([+.-][\w.-]+)?$/.test(tag)) return;
      const names = {
        macos: `BioMechWar-${tag}-macOS-signed.dmg`,
        windows: "BioMechWar-Windows.zip",
        linux: "BioMechWar-Linux.tar.gz",
      };
      const assets = Array.isArray(release.assets) ? release.assets : [];
      badge.textContent = tag;
      badge.href = release.html_url || badge.href;
      for (const link of platforms) {
        const name = names[link.dataset.os];
        const asset = assets.find(item => item?.name === name && item.browser_download_url);
        link.href = asset?.browser_download_url || badge.href;
      }
      if (recommended) hero.href = recommended.href;
    } catch {
      // Keep the complete fallback release together.
    } finally {
      clearTimeout(timeout);
    }
  }
  resolveRelease();

  const health = document.querySelector("#health");
  const rooms = document.querySelector("#rooms");
  const server = "https://biomechwar.kodade.com";
  let active;
  let refresh;

  async function poll() {
    const controller = new AbortController();
    active = controller;
    const timeout = setTimeout(() => controller.abort(), 6000);
    const [status, directory] = await Promise.all([
      getJSON(server + "/health", controller.signal).catch(() => null),
      getJSON(server + "/rooms", controller.signal).catch(() => null),
    ]);
    clearTimeout(timeout);
    if (active !== controller) return;
    health.dataset.state = status?.ok ? "online" : "unknown";
    health.textContent = status?.ok ? "Room server online" : "Server status unavailable";
    const count = directory?.ok && Array.isArray(directory.rooms)
      ? directory.rooms.length : status?.public_rooms;
    rooms.textContent = Number.isInteger(count) && count >= 0
      ? `${count} public server${count === 1 ? "" : "s"}` : "— public servers";
    refresh = setTimeout(poll, 30000);
  }

  function stop() {
    clearTimeout(refresh);
    active?.abort();
    active = null;
  }
  function resume() {
    stop();
    if (!document.hidden) poll();
  }
  document.addEventListener("visibilitychange", resume);
  window.addEventListener("pagehide", stop);
  window.addEventListener("pageshow", event => {
    if (event.persisted) resume();
  });
  resume();

  // Only load the silent loop while the hero is in view and motion is wanted.
  const dialog = document.querySelector("dialog");
  const scene = document.querySelector(".scene video");
  const motion = document.querySelector("#motion");
  const clock = document.querySelector("#clock");
  const reduced = matchMedia("(prefers-reduced-motion: reduce)");
  let enabled = !reduced.matches && !navigator.connection?.saveData;
  let visible = !("IntersectionObserver" in window);

  function showState(playing) {
    motion.parentElement.classList.toggle("playing", playing);
    motion.setAttribute("aria-label", playing ? "Pause background video" : "Play background video");
  }

  function syncScene() {
    if (!enabled || !visible || document.hidden || dialog?.open) {
      scene.pause();
      return;
    }
    if (!scene.src) scene.src = scene.dataset.src;
    scene.muted = true;
    scene.play().catch(error => {
      if (error.name !== "AbortError") {
        enabled = false;
        showState(false);
      }
    });
  }

  if (scene.canPlayType("video/mp4")) {
    motion.hidden = false;
    motion.addEventListener("click", () => {
      enabled = scene.paused;
      syncScene();
    });
    scene.addEventListener("playing", () => {
      scene.classList.add("ready");
      showState(true);
    });
    scene.addEventListener("pause", () => showState(false));
    scene.addEventListener("error", () => {
      scene.classList.remove("ready");
      motion.hidden = true;
    });
    scene.addEventListener("timeupdate", () => {
      clock.textContent = new Date(scene.currentTime * 1000).toISOString().slice(11, 19);
    });
    reduced.addEventListener("change", () => {
      enabled = !reduced.matches && !navigator.connection?.saveData;
      syncScene();
    });
    document.addEventListener("visibilitychange", syncScene);
    if ("IntersectionObserver" in window) {
      new IntersectionObserver(([entry]) => {
        visible = entry.isIntersecting;
        syncScene();
      }).observe(scene);
    }
    syncScene();
  }

  const copy = document.querySelector("#copy-clone");
  if (navigator.clipboard) {
    copy.hidden = false;
    copy.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(document.querySelector("#clone-snippet").textContent);
        copy.textContent = "Copied";
      } catch {
        copy.textContent = "Copy failed";
      }
      setTimeout(() => { copy.textContent = "Copy"; }, 1800);
    });
  }

  // Keep the direct MP4 link as a fallback. Load the player only on request.
  const watch = document.getElementById("watch");
  const player = dialog?.querySelector("video");
  const fallback = document.getElementById("fallback");
  if (!player || !dialog.showModal || !player.canPlayType("video/mp4")) return;
  watch.setAttribute("aria-haspopup", "dialog");
  watch.addEventListener("click", event => {
    if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    fallback.hidden = true;
    dialog.showModal();
    syncScene();
    player.src = watch.href;
    player.play().catch(error => {
      if (error.name === "NotSupportedError" && dialog.open) fallback.hidden = false;
    });
  });
  player.addEventListener("error", () => { if (dialog.open) fallback.hidden = false; });
  dialog.addEventListener("click", event => {
    if (event.target === dialog) dialog.close();
  });
  dialog.addEventListener("close", () => {
    syncScene();
    player.pause();
    player.removeAttribute("src");
    player.load();
    watch.focus({ preventScroll: true });
  });
})();
