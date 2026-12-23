import { Grid, palette, fbm } from "../lib/kit.js";

// Clouds a long way below, thickening toward the bottom of the frame.
export const meta = {
  slug: "cloudbank", name: "Cloudbank", category: "sky", note: "Clouds seen from high up.", tags: [],
  cols: 170, rows: 54, fps: 10, palette: palette(["#4a68a0"]),
};
export default function create() {
  const g = new Grid(meta.cols, meta.rows);
  return (t) => {
    g.clear();
    for (let y = 0; y < meta.rows; y++)
      for (let x = 0; x < meta.cols; x++) {
        const value = fbm(x * 0.028 + t * 0.03, y * 0.085 + t * 0.045, 4, 3) - 0.62 + (y / meta.rows) * 0.26;
        if (value > 0) g.set(x, y, ".:-=+*"[Math.min(5, Math.floor(value * 22))], "0");
      }
    return g.frame();
  };
}
