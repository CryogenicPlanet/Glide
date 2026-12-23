// The figure: the same errand done by looking around, and done through Glide. It has no clock,
// because it shows the kind of steps and doesn't measure them.
type Kind = "look" | "act" | "wrong" | "done";
type Step = { readonly name: string; readonly x: number; readonly w: number; readonly kind: Kind };

const NS = "http://www.w3.org/2000/svg";
const LEFT = 16, RIGHT = 1000;
const hunting: ReadonlyArray<Step> = [
  { name: "look", x: 16, w: 78, kind: "look" }, { name: "switch app", x: 100, w: 104, kind: "act" }, { name: "look", x: 210, w: 78, kind: "look" },
  { name: "scroll tabs", x: 294, w: 116, kind: "act" }, { name: "look", x: 416, w: 78, kind: "look" }, { name: "wrong tab", x: 500, w: 100, kind: "wrong" },
  { name: "go back", x: 606, w: 84, kind: "act" }, { name: "look", x: 696, w: 78, kind: "look" }, { name: "click", x: 780, w: 66, kind: "act" }, { name: "there", x: 852, w: 76, kind: "done" },
];
const gliding: ReadonlyArray<Step> = [
  { name: "⌃⌥G", x: 16, w: 70, kind: "act" }, { name: "type a name", x: 92, w: 112, kind: "act" }, { name: "read the list", x: 210, w: 124, kind: "look" },
  { name: "Return", x: 340, w: 76, kind: "act" }, { name: "there", x: 422, w: 76, kind: "done" },
];
const fill: Record<Kind, string> = { look: "var(--color-clip-soft)", act: "var(--color-clip)", wrong: "var(--color-signal)", done: "var(--color-amber)" };

const add = (parent: Element, name: string, attributes: Record<string, string | number>, text?: string): SVGElement => {
  const node = document.createElementNS(NS, name);
  Object.entries(attributes).forEach(([key, value]) => node.setAttribute(key, String(value)));
  if (text !== undefined) node.textContent = text;
  parent.append(node);
  return node;
};

export const drawFall = (svg: SVGSVGElement): void => {
  const clip = add(add(svg, "defs", {}), "clipPath", { id: "fallen" });
  const seen = add(clip, "rect", { x: 0, y: 0, width: RIGHT, height: 260 });
  const track = (label: string, steps: ReadonlyArray<Step>, y: number): void => {
    add(svg, "text", { x: LEFT, y, "font-size": 14, fill: "var(--color-ink)" }, label);
    const layer = (parent: Element, lit: boolean): void =>
      steps.forEach((step) => {
        add(parent, "rect", { x: step.x, y: y + 14, width: step.w, height: 38, fill: lit ? fill[step.kind] : "none", stroke: "var(--color-term-rule)" });
        add(parent, "text", { x: step.x + step.w / 2, y: y + 38, "font-size": 13, "text-anchor": "middle", fill: !lit ? "var(--color-faint)" : step.kind === "look" ? "var(--color-ink)" : "var(--color-term)" }, step.name);
      });
    layer(svg, false);
    layer(add(svg, "g", { "clip-path": "url(#fallen)" }), true);
  };
  track("Finding a tab by looking", hunting, 34);
  track("Finding it with Glide", gliding, 138);
  const head = add(svg, "line", { x1: 0, x2: 0, y1: 8, y2: 200, stroke: "var(--color-ink)", "stroke-width": 1.5 });
  const place = (x: number): void => {
    seen.setAttribute("width", String(x));
    head.setAttribute("transform", `translate(${x} 0)`);
  };
  const end = 946;
  if (matchMedia("(prefers-reduced-motion: reduce)").matches || new URLSearchParams(location.search).has("still")) return place(end);
  place(LEFT);
  const watcher = new IntersectionObserver((entries) => {
    if (!entries.some((entry) => entry.isIntersecting)) return;
    watcher.disconnect();
    const start = performance.now();
    const frame = (now: number): void => {
      place(LEFT + Math.min(1, (Math.max(0, now - start) % 17500) / 13000) * (end - LEFT));
      requestAnimationFrame(frame);
    };
    requestAnimationFrame(frame);
  }, { threshold: 0.2 });
  watcher.observe(svg);
};
