// Size every <ascii-art data-cols data-rows> to its frame, then load the
// vendored ASCII runtime, then draw any figures. Size BEFORE the runtime loads, or pieces flash
// at the default 12px and jump.
import { drawFall } from "./fall";

const CHAR_W = 0.602; // advance width of Menlo/Plex Mono per px of font size

type Fit = "cover" | "width" | "contain";

const fitOf = (el: HTMLElement): Fit =>
  el.dataset.fit === "cover" ? "cover" : el.dataset.fit === "width" ? "width" : "contain";

// cover: fill the frame (crops edges). width: span the frame's width. contain: fit inside, 10% air.
const sizeFor = (el: HTMLElement): number => {
  const parent = el.parentElement;
  if (!parent) return 12;
  const box = parent.getBoundingClientRect();
  const cols = Number(el.dataset.cols) || 80;
  const rows = Number(el.dataset.rows) || 30;
  const byW = box.width / (cols * CHAR_W);
  const byH = box.height > 0 ? box.height / rows : byW;
  const fit = fitOf(el);
  const size = fit === "cover" ? Math.max(byW, byH) : fit === "width" ? byW : Math.min(byW, byH) * 0.9;
  return Math.max(3, Math.round(size * 10) / 10);
};

const arts = [...document.querySelectorAll<HTMLElement>("ascii-art[data-cols]")];
arts.forEach((el) => el.setAttribute("size", String(sizeFor(el))));

// On resize change only the CSS variable: changing the size attribute restarts the piece.
const ro = new ResizeObserver((entries) =>
  entries.forEach((entry) => {
    const el = entry.target.querySelector<HTMLElement>("ascii-art[data-cols]");
    if (el) el.style.setProperty("--ascii-size", `${sizeFor(el)}px`);
  }),
);
arts.forEach((el) => el.parentElement && ro.observe(el.parentElement));

// The runtime is served from /public as-is (Vite must not bundle it), so add it as a module tag.
const runtime = document.createElement("script");
runtime.type = "module";
runtime.src = "/ascii/runtime/ascii.js";
document.head.append(runtime);

const figure = document.querySelector<SVGSVGElement>("svg[data-fall]");
if (figure) drawFall(figure);

document.querySelectorAll<HTMLButtonElement>("[data-copy]").forEach((button) => {
  const label = button.textContent;
  button.addEventListener("click", async () => {
    const source = document.getElementById(button.dataset.copy ?? "");
    if (!source) return;
    const copied = await navigator.clipboard.writeText(source.textContent ?? "").then(() => true, () => false);
    if (!copied) getSelection()?.selectAllChildren(source);
    button.textContent = copied ? "Copied" : "Press Command-C";
    setTimeout(() => { button.textContent = label; }, 2000);
  });
});
