import { Grid, palette, rng, noise2 } from "../lib/kit.js";

// A skydiver falls belly-down, arms and legs out. A sugar glider sails beside them, scarf streaming.
export const meta = {
  slug: "freefall", name: "Freefall", category: "sky", note: "A skydiver with a sugar glider alongside.", tags: [],
  cols: 100, rows: 46, fps: 20,
  palette: palette(["#eee8dc", "#8fa6cc", "#4d6ba0", "#ff9dc0", "#ffb02e", "#c9d3e4"]),
};

const W = 0.602; // a character is this wide for each unit of height
const capsule = (x, y, ax, ay, bx, by, r0, r1 = r0) => {
  const dx = bx - ax, dy = by - ay;
  const t = Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)));
  return Math.hypot(x - ax - dx * t, y - ay - dy * t) - (r0 + (r1 - r0) * t);
};
const disc = (x, y, cx, cy, rx, ry = rx) => (Math.hypot((x - cx) / rx, (y - cy) / ry) - 1) * Math.min(rx, ry);
const turn = (x, y, cx, cy, a) => {
  const c = Math.cos(-a), s = Math.sin(-a);
  return [(x - cx) * c - (y - cy) * s, (x - cx) * s + (y - cy) * c];
};

// Each part returns how far a point is from its edge (negative inside), a shade and a colour.
const diver = (x, y, t) => {
  const kick = Math.sin(t * 0.9) * 0.5, wave = Math.sin(t * 0.7 + 1) * 0.5;
  const limbs = [
    [capsule(x, y, -4, -4, -10.5, -4.8 + wave, 1.9, 1.6), 0.55], [capsule(x, y, -10.5, -4.8 + wave, -13, -11 + wave, 1.6, 1.2), 0.62],
    [capsule(x, y, 4, -4, 10.5, -4.8 - wave, 1.9, 1.6), 0.55], [capsule(x, y, 10.5, -4.8 - wave, 13, -11 - wave, 1.6, 1.2), 0.62],
    [capsule(x, y, -2.4, 6, -7, 11.5, 2.4, 1.9), 0.5], [capsule(x, y, -7, 11.5, -9.4, 6 + kick, 1.7, 1.3), 0.7],
    [capsule(x, y, 2.4, 6, 7, 11.5, 2.4, 1.9), 0.5], [capsule(x, y, 7, 11.5, 9.4, 6 - kick, 1.7, 1.3), 0.7],
  ];
  const parts = [
    ...limbs.map(([d, shade]) => ({ d, shade, key: "0" })),
    { d: capsule(x, y, 0, -4, 0, 5, 4.6, 3.6), shade: 0.45, key: "0" },
    { d: capsule(x, y, 0, -2.5, 0, 3, 2.7, 2.5), shade: 0.95, key: "1" }, // the pack
    { d: disc(x, y, 0, -11, 3.5, 3.7), shade: 0.8, key: "0" },
    { d: capsule(x, y, -1.7, -11.2, 1.7, -11.2, 1.05), shade: 0.12, key: "5" }, // goggles
  ];
  return parts.reduce((top, part) => (part.d < 0 ? part : top), null);
};
const glider = (x, y, t) => {
  const flap = Math.sin(t * 0.8) * 0.7;
  const ax = Math.abs(x);
  // One side of the wing: neck, wrist, ankle, tail.
  const wrist = [16, -8.5 - flap], ankle = [11.5, 8.5 + flap * 0.5];
  const across = (px, py, qx, qy) => (qx - px) * (y - py) - (qy - py) * (ax - px);
  const sag = Math.sin(Math.max(0, Math.min(1, (y - wrist[1]) / (ankle[1] - wrist[1]))) * Math.PI) * 2.6;
  const inWing = across(0, -5, ...wrist) > 0 && ax + sag < wrist[0] + ((y - wrist[1]) / (ankle[1] - wrist[1])) * (ankle[0] - wrist[0]) && y < 9.5 - ax * 0.08 && y > wrist[1];
  const parts = [
    { d: inWing ? -1 : 1, shade: 0.28 + (ax % 3 < 0.8 ? 0.2 : 0), key: "3" },
    { d: capsule(ax, y, 2, -5, ...wrist, 1.1, 0.8), shade: 0.85, key: "3" },
    { d: capsule(ax, y, 2, 7, ...ankle, 1, 0.8), shade: 0.85, key: "3" },
    { d: capsule(x, y, 0, -4, 0, 8, 2.7, 2.1), shade: 0.72, key: "3" },
    { d: capsule(x, y, 0, 8, Math.sin(t * 0.8) * 3, 21, 1.7, 1.1), shade: 0.75, key: "3" },
    { d: disc(ax, y, 3.5, -11.8, 1.5, 1.6), shade: 0.8, key: "3" },
    { d: disc(x, y, 0, -8.6, 4.7, 3.7), shade: 0.5, key: "3" },
    { d: disc(ax, y, 2.2, -9, 1.75, 1.75), shade: 1, key: "0" },
    { d: disc(ax, y, 2.2 - 0.5 * Math.sign(x || 1), -8.7, 0.75, 0.75), shade: 0, key: "0" }, // looking at the diver
    { d: Math.abs(y + 4.2) < 0.9 && ax < 4 ? -1 : 1, shade: 0.9, key: "4" },
  ];
  return parts.reduce((top, part) => (part.d < 0 ? part : top), null);
};

const ramp = " .:-=+*#%@";

export default function create() {
  const g = new Grid(meta.cols, meta.rows);
  const next = rng(9);
  const streaks = Array.from({ length: 34 }, () => ({ x: Math.floor(next() * meta.cols), y: next() * 60, long: 2 + Math.floor(next() * 4), speed: 2 + next() * 3 }));
  return (now) => {
    const t = now + 5;
    g.clear();
    // Air rushing up past them, slowly.
    for (const s of streaks) {
      const top = 52 - ((s.y + t * s.speed) % 60);
      for (let i = 0; i < s.long; i++) g.set(s.x, Math.round(top + i), i === 0 ? "'" : i === s.long - 1 ? "." : "|", "2");
    }
    const bob = Math.sin(t * 0.45) * 0.8, drift = Math.sin(t * 0.38 + 1) * 1.1;
    for (let row = 0; row < meta.rows; row++)
      for (let col = 0; col < meta.cols; col++) {
        const x = col * W, y = row;
        const a = turn(x, y, 17.5, 28 + bob, -0.16 + Math.sin(t * 0.33) * 0.05);
        const b = turn(x, y, 42.5, 15.5 + drift, 0.24 + Math.sin(t * 0.41) * 0.06);
        const part = diver(a[0] / 1.18, a[1] / 1.18, t) ?? glider(b[0], b[1], t);
        if (!part) continue;
        const grain = (noise2(col * 0.7, row * 0.9, 4) - 0.5) * 0.18;
        const level = part.shade === 0 ? 0 : Math.max(0.12, Math.min(0.99, part.shade + grain));
        g.set(col, row, ramp[Math.floor(level * ramp.length)], part.key);
      }
    // The scarf, streaming up and away from the glider's neck.
    for (let i = 0; i < 17; i++) {
      const u = i / 16, x = 45 + u * 13, y = 10.5 + drift - u * 8.5 + Math.sin(u * 7 - t * 1.1) * 0.9;
      for (const lift of [0, 1]) g.set(Math.round(x / W), Math.round(y + lift), "~", "4");
    }
    return g.frame();
  };
}
