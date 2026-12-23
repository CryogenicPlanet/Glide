// The desktop in the hero. Skydive gets an errand, opens Glide, types a name and presses Return,
// and the window it wanted comes to the front.
type Row = readonly [title: string, from: string, verb: string];
type Errand = { readonly ask: string; readonly type: string; readonly target: string; readonly rows: ReadonlyArray<Row> };
type Phase = "asked" | "opened" | "typed" | "landed";

const errands: ReadonlyArray<Errand> = [
  { ask: "Open the login bug", type: "codex: login", target: "codex", rows: [["Fix login redirect", "Codex", "jump"], ["Login copy review", "Codex", "jump"], ["Session expiry bug", "Codex", "jump"]] },
  { ask: "Find the budget email", type: "email: budget", target: "mail", rows: [["Q1 budget, final", "Email", "open"], ["Re: budget questions", "Email", "open"], ["Travel budget", "Email", "open"]] },
  { ask: "Back to my design notes", type: "windows: notes", target: "notes", rows: [["Design notes", "Window", "raise"], ["Meeting notes", "Window", "raise"], ["Release notes", "Window", "raise"]] },
];
const starts: ReadonlyArray<readonly [Phase, number]> = [["asked", 0], ["opened", 1500], ["typed", 2200], ["landed", 5600]];
const lap = 9000;
const typing = 85; // milliseconds a letter
const says: Record<Phase, string> = { asked: "", opened: "Opening Glide", typed: "Typing a name into Glide", landed: "There it is" };

const find = <T extends HTMLElement>(root: HTMLElement, name: string): T => {
  const node = root.querySelector<T>(`[data-${name}]`);
  if (!node) throw new Error(`The stage has no ${name}`);
  return node;
};

export const runStage = (stage: HTMLElement): void => {
  const ask = find(stage, "ask"), status = find(stage, "status"), panel = find(stage, "panel"), query = find(stage, "query"), rows = find(stage, "rows"), keys = find(stage, "keys");
  const windows = [...stage.querySelectorAll<HTMLElement>("[data-window]")];

  const show = (index: number, at: number): void => {
    const errand = errands[index % errands.length];
    if (!errand) return;
    const phase = starts.findLast(([, start]) => at >= start)?.[0] ?? "asked";
    const letters = phase === "typed" ? Math.floor((at - 2200) / typing) : phase === "landed" ? errand.type.length : 0;
    const typed = errand.type.slice(0, letters), ready = letters >= errand.type.length;
    const key = `${index}:${phase}:${typed.length}`;
    if (stage.dataset.key === key) return;
    stage.dataset.key = key;

    ask.textContent = errand.ask;
    status.textContent = phase === "typed" && ready ? "Reading the top result" : says[phase];
    status.parentElement?.classList.toggle("opacity-0", phase === "asked");
    const open = phase === "opened" || phase === "typed";
    panel.classList.toggle("opacity-0", !open);
    panel.classList.toggle("scale-95", !open);
    keys.classList.toggle("opacity-0", phase !== "opened" && !(phase === "typed" && typed.length < 3));
    query.textContent = typed;
    rows.classList.toggle("opacity-0", !ready);
    [...rows.children].forEach((row, i) => {
      const [title, from, verb] = errand.rows[i] ?? ["", "", ""];
      [title, from, i === 0 ? `${verb} ↵` : verb].forEach((text, cell) => { const slot = row.children[cell]; if (slot) slot.textContent = text; });
    });
    windows.forEach((one) => {
      const chosen = phase === "landed" && one.dataset.window === errand.target;
      one.classList.toggle("is-front", chosen);
      one.classList.toggle("is-back", phase === "landed" && !chosen);
    });
  };

  if (matchMedia("(prefers-reduced-motion: reduce)").matches || new URLSearchParams(location.search).has("still")) return show(0, 5500);
  const clock = { at: 0, last: 0, seen: true };
  new IntersectionObserver(([entry]) => { clock.seen = entry?.isIntersecting ?? true; }).observe(stage);
  const frame = (now: number): void => {
    if (clock.seen) clock.at += Math.min(100, now - (clock.last || now));
    clock.last = now;
    show(Math.floor(clock.at / lap), clock.at % lap);
    requestAnimationFrame(frame);
  };
  requestAnimationFrame(frame);
};
