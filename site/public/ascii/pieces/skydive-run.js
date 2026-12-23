import { Grid, palette } from "../lib/kit.js";

// Skydive gets a task, opens Glide, types a name, reads the list and presses Return.
export const meta = {
  slug: "skydive-run", name: "Skydive Run", category: "screens", note: "An agent using Glide.", tags: [],
  cols: 104, rows: 33, fps: 12,
  palette: palette(["#eee8dc", "#a3adbd", "#34425a", "#ff9dc0", "#ffb02e", "#8fb4ff"]),
};

const runs = [
  { task: "open the login bug", type: "codex: login", landed: "Fix login redirect", rows: [["Fix login redirect", "codex", "jump"], ["Login copy review", "codex", "jump"], ["Session expiry bug", "codex", "jump"]] },
  { task: "find the budget email", type: "email: budget", landed: "Q1 budget, final", rows: [["Q1 budget, final", "email", "open"], ["Re: budget questions", "email", "open"], ["Travel budget", "email", "open"]] },
  { task: "back to my notes window", type: "windows: notes", landed: "Design notes", rows: [["Design notes", "window", "raise"], ["Meeting notes", "window", "raise"], ["Release notes", "window", "raise"]] },
];
const each = 11;

export default function create() {
  const g = new Grid(meta.cols, meta.rows);
  return (now) => {
    const t = now + 5.4, run = runs[Math.floor(t / each) % runs.length], at = t % each;
    g.clear();
    g.text(2, 1, "Skydive", "5"); g.text(11, 1, `"${run.task}"`, "0");
    g.hline(0, meta.cols - 1, 2, "─", "2");
    g.vline(34, 3, meta.rows - 3, "│", "2");
    g.hline(0, meta.cols - 1, meta.rows - 2, "─", "2");
    g.text(2, meta.rows - 1, "illustrative", "1");
    g.text(meta.cols - 23, meta.rows - 1, "nobody at the keyboard", "1");

    const steps = [[0.4, "press", "⌃⌥G"], [2.2, "type", run.type], [5, "read", "top result"], [6.8, "press", "Return"], [8.4, "landed", ""]];
    steps.forEach(([start, verb, what], i) => {
      const y = 5 + i * 4;
      if (at < start) return g.text(3, y, "·", "2");
      const last = i === steps.length - 1;
      g.text(3, y, last ? "■" : "●", last ? "4" : "5");
      g.text(6, y, verb, last ? "4" : "1");
      g.text(13, y, what, "0");
      if (!last) g.vline(3, y + 1, y + 3, "┊", "2");
    });

    if (at >= 0.4 && at < 8.4) {
      const typed = run.type.slice(0, Math.max(0, Math.floor((at - 2.2) * 7)));
      g.box(42, 6, 56, 20, "light", "2");
      g.text(45, 8, "❯", "4"); g.text(48, 8, typed || "Search", typed ? "0" : "2");
      g.hline(43, 96, 10, "─", "2");
      if (typed.length === run.type.length)
        run.rows.forEach(([name, from, verb], i) => {
          const y = 13 + i * 4, first = i === 0;
          if (first) g.box(44, y - 1, 52, 3, "light", "4");
          g.text(47, y, name, first ? "0" : "1");
          g.text(72, y, from, "3");
          g.text(first ? 84 : 86, y, first ? `${verb} ↵` : verb, first ? "4" : "1");
        });
    }
    if (at >= 8.4) {
      g.box(40, 5, 61, 23, "light", "1");
      g.text(43, 6, "● ● ●", "2"); g.text(52, 6, run.landed, "0");
      g.hline(41, 99, 7, "─", "2");
      [46, 38, 50, 29, 0, 44, 48, 33, 0, 41, 24].forEach((n, i) => n && g.hline(45, 45 + n, 10 + i, "─", "2"));
      g.text(45, 24, "The right one is in front.", "4");
    }
    return g.frame();
  };
}
