// Shared by index.html (Mac) and windows.html.

// Live demo. The slider sets the room's light; the laptop's brightness follows it, and the Dell copies the laptop.
const hero = document.querySelector(".hero");
const slider = document.querySelector("#room-light");
const readouts = document.querySelectorAll("[data-brightness]");

function showLight(light) {
  const percent = Math.round(10 + light * 85);
  hero.style.setProperty("--light", light);
  readouts.forEach((readout) => (readout.textContent = `${percent}%`));
  slider.value = Math.round(light * 100);
  slider.setAttribute("aria-valuetext", `Both screens at ${percent}%`);
}

let introRunning = false;
slider.addEventListener("input", () => {
  introRunning = false;
  showLight(slider.value / 100);
});
showLight(slider.value / 100);

// The first time the demo comes into view, the room gets dark, then bright, then settles: under five seconds, once.
const intro = [[0, 0.7], [1600, 0.12], [3400, 0.95], [4800, 0.7]];

function lightAt(ms) {
  for (let i = 1; i < intro.length; i++) {
    const [startMs, from] = intro[i - 1];
    const [endMs, to] = intro[i];
    if (ms < endMs) {
      const progress = Math.max(0, ms - startMs) / (endMs - startMs);
      return from + (to - from) * (1 - Math.cos(Math.PI * progress)) / 2;
    }
  }
  return intro[intro.length - 1][1];
}

function playIntro() {
  introRunning = true;
  const start = performance.now();
  requestAnimationFrame(function frame(now) {
    if (!introRunning) return;
    const elapsed = now - start;
    showLight(lightAt(elapsed));
    if (elapsed < 4800) requestAnimationFrame(frame);
    else introRunning = false;
  });
}

if (!matchMedia("(prefers-reduced-motion: reduce)").matches) {
  new IntersectionObserver((entries, observer) => {
    if (entries[0].isIntersecting) {
      observer.disconnect();
      playIntro();
    }
  }, { threshold: 0.5 }).observe(document.querySelector(".scene"));
}

// The header's Download button appears once the big ones have scrolled out of view.
// Visitors on Windows get the Windows beta from it, on either page.
const header = document.querySelector(".site-header");
new IntersectionObserver(([entry]) => header.classList.toggle("show-download", !entry.isIntersecting))
  .observe(document.querySelector(".hero .downloads"));
if (navigator.userAgent.includes("Windows")) {
  header.querySelector(".header-download").href = document.querySelector(".download-windows").href;
}

// Every command is pasted into Terminal or PowerShell, so each box gets a Copy button.
const copyKeys = navigator.userAgent.includes("Mac") ? "⌘C" : "Ctrl+C";
for (const box of document.querySelectorAll(".code")) {
  const code = box.querySelector("code");
  const button = document.createElement("button");
  button.type = "button";
  button.className = "copy";
  button.textContent = "Copy";
  button.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(code.textContent);
      button.textContent = "Copied";
    } catch {
      getSelection().selectAllChildren(code);
      button.textContent = `Press ${copyKeys}`;
    }
    setTimeout(() => (button.textContent = "Copy"), 2000);
  });
  box.querySelector(".code-bar").append(button);
}
