import { Grid, palette, noise2 } from "../lib/kit.js";

// Fields seen from just above the ground, with the landing cross in the middle.
export const meta = {
  slug: "dropzone", name: "Dropzone", category: "sky", note: "Fields with a landing target.", tags: [],
  cols: 170, rows: 30, fps: 8, palette: palette(["#4d6ba0", "#7d97c6", "#ffb02e"]),
};
export default function create() {
  const g = new Grid(meta.cols, meta.rows);
  return (t) => {
    g.clear();
    for (let y = 0; y < meta.rows; y++) {
      const near = 3 / (y + 2.4), depth = near * 16;
      for (let x = 0; x < meta.cols; x++) {
        const across = (x - meta.cols / 2) * near * 0.115;
        const field = noise2(Math.floor(across / 1.5) * 3.1, Math.floor(depth / 1.3) * 5.7, 8);
        const edge = Math.abs(across / 1.5 - Math.round(across / 1.5)) < 0.035 || Math.abs(depth / 1.3 - Math.round(depth / 1.3)) < 0.05;
        const sway = Math.sin(across * 9 + t * 0.35 + field * 20) * 0.12;
        const level = Math.max(0, Math.min(5, Math.floor((field + sway) * 6)));
        const cx = across, cy = (depth - 2.75) * 0.62;
        const cross = Math.hypot(cx, cy) < 0.5 && (Math.abs(cx - cy) < 0.11 || Math.abs(cx + cy) < 0.11);
        if (cross) g.set(x, y, "X", "2");
        else if (edge) g.set(x, y, "+", "1");
        else g.set(x, y, " .,:;\""[level], "0");
      }
    }
    return g.frame();
  };
}
