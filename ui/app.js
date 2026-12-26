const $ = (id) => document.getElementById(id);
const tablet = $("tablet"), screen_ = $("screen"), notes = $("notes"), unit = $("unit"), bodycam = $("bodycam");
const IDLE = 10 * 60 * 1000;
let page = null, idle = 0;

const tell = (name, data = {}) => fetch(`https://${window.GetParentResourceName()}/${name}`, {
  method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(data),
}).catch(() => {});

function resize() {
  const scale = innerHeight / 1080;
  // Narrow windows (4:3) shrink the tablet a little more, so it always fits.
  tablet.style.transform = `translate(-50%, -50%) scale(${Math.min(scale, innerWidth / 1600)})`;
  notes.style.transform = unit.style.transform = bodycam.style.transform = `scale(${scale})`;
}
addEventListener("resize", resize);
resize();

function unload() {
  page?.remove();
  page = null;
}

function load(url) {
  unload();
  page = document.createElement("iframe");
  page.title = "RoleCAD";
  page.addEventListener("load", () => { page?.classList.add("ready"); page?.focus(); });
  page.src = url;
  screen_.append(page);
}

function note({ kind = "", heading, title, text }) {
  const card = document.createElement("div");
  card.className = `note ${kind}`;
  for (const [tag, value] of [["small", heading], ["strong", title], ["p", text]]) {
    if (!value) continue;
    const line = document.createElement(tag);
    line.textContent = value;
    card.append(line);
  }
  notes.prepend(card);
  while (notes.children.length > 4) notes.lastChild.remove();
  setTimeout(() => card.remove(), kind === "panic" || kind === "assigned" ? 12000 : 7000);
}

const messages = {
  open({ url, loading, closeLabel }) {
    clearTimeout(idle);
    $("loading").textContent = loading;
    $("close").setAttribute("aria-label", closeLabel);
    if (url) load(url);
    tablet.hidden = false;
    page?.focus();
  },
  close() {
    tablet.hidden = true;
    // An open page costs memory in the game, so it goes after a while.
    clearTimeout(idle);
    idle = setTimeout(() => { unload(); tell("unloaded"); }, IDLE);
  },
  unload() { clearTimeout(idle); unload(); },
  note,
  unit({ callsign, status, label, radio }) {
    unit.hidden = !callsign;
    if (!callsign) return;
    unit.dataset.status = status;
    unit.children[1].textContent = callsign;
    unit.children[2].textContent = label ?? status;
    unit.children[3].textContent = radio ?? "";
  },
};

addEventListener("message", ({ source, data }) => {
  if (page && source === page.contentWindow) {
    if (data?.rolecad !== true) return;
    if (data.type === "close") tell("close");
    if (data.type === "waypoint") tell("waypoint", { x: data.x, y: data.y });
    return;
  }
  // Other frames, such as pages opened inside the tablet, are not the game.
  if (source && source !== window && source !== window.parent) return;
  if (Object.hasOwn(messages, data?.type)) messages[data.type](data);
});
addEventListener("keydown", (event) => { if (event.key === "Escape") tell("close"); });
$("close").addEventListener("click", () => tell("close"));
// After the other script as well.
addEventListener("load", () => tell("ready"));
