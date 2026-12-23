// Draws a sugar glider in a 520 by 460 space. Its wings are made of the things Glide finds, and
// any that match `query` light up. `sway` tilts it, in radians.
const glider = (() => {
  const cell = 9.6, line = 17;
  const words =
    "inbox design notes terminal budget calendar alex t3 docs codex window tab proposal chat claude finder rex email figma sam files music neon invoice photos session roadmap maps safari draft team settings review slides trip receipts pdf wiki repo ideas menu travel ";

  // One side of the outline, from the neck to the wing tip and down to the tail. The other mirrors it.
  const bezier = (a, b, c, d) => Array.from({ length: 60 }, (_, i) => {
    const t = i / 59, u = 1 - t;
    return [0, 1].map((k) => u ** 3 * a[k] + 3 * u * u * t * b[k] + 3 * u * t * t * c[k] + t ** 3 * d[k]);
  });
  const side = [
    ...bezier([60, -34], [120, -40], [160, -92], [232, -84]),
    ...bezier([232, -84], [252, -78], [238, -52], [222, -40]),
    ...bezier([222, -40], [130, 24], [70, 70], [26, 158]),
    ...bezier([26, 158], [18, 176], [8, 182], [0, 182]),
  ];
  const wings = new Path2D();
  side.forEach(([x, y], i) => (i ? wings.lineTo(x, y) : wings.moveTo(x, y)));
  side.toReversed().forEach(([x, y]) => wings.lineTo(-x, y));
  wings.closePath();

  const head = Array.from({ length: 160 }, (_, i) => {
    const a = (i / 160) * Math.PI * 2;
    return [Math.cos(a) * 84, -46 + Math.sin(a) * 64];
  });
  const ear = Array.from({ length: 60 }, (_, i) => {
    const a = -Math.PI * 0.93 + (i / 59) * Math.PI * 1.22;
    return [62 + Math.cos(a) * 30, -108 + Math.sin(a) * 32];
  });
  const mirror = (points) => points.map(([x, y]) => [-x, y]);
  const inHead = (x, y) => (x / 104) ** 2 + ((y + 46) / 87) ** 2 < 1;

  // Places a character every so often along a line, picked by which way the line runs.
  const trace = (points, gap) => {
    let walked = gap;
    return points.flatMap(([x, y], i) => {
      const [px, py] = points[Math.max(0, i - 1)];
      walked += Math.hypot(x - px, y - py);
      if (walked < gap) return [];
      walked = 0;
      const [nx, ny] = points[Math.min(points.length - 1, i + 1)];
      const angle = ((Math.atan2(ny - py, nx - px) * 180) / Math.PI + 180) % 180;
      return [{ x, y, c: angle < 24 || angle > 156 ? "-" : angle < 68 ? "\\" : angle > 112 ? "/" : "|" }];
    });
  };
  const outline = [
    ...[...trace(side, 11), ...trace(mirror(side), 11)].filter(({ x, y }) => !inHead(x, y)),
    // The scarf covers the chin.
    ...trace(head, 11).filter(({ y }) => y < -8), ...trace(ear, 11), ...trace(mirror(ear), 11),
  ];

  // Fill the wings row by row, keeping each word whole so a match is easy to read.
  const probe = document.createElement("canvas").getContext("2d");
  const inside = (x, y) => probe.isPointInPath(wings, x - 9, y - 5) && probe.isPointInPath(wings, x + 9, y - 5) && probe.isPointInPath(wings, x - 9, y + 5) && probe.isPointInPath(wings, x + 9, y + 5) && !inHead(x, y);
  const list = words.trim().split(" ");
  const placed = [];
  for (let y = -66; y < 180; y += line) {
    const columns = Array.from({ length: 50 }, (_, i) => (i - 24.5) * cell);
    const runs = columns.reduce((all, x) => {
      const last = all.at(-1);
      if (!inside(x, y)) return last?.length ? [...all, []] : all;
      return last ? [...all.slice(0, -1), [...last, x]] : [[x]];
    }, []);
    for (const run of runs) {
      let at = 0;
      while (at < run.length) {
        const room = run.length - at;
        const pick = list.findIndex((word) => word.length <= room);
        if (pick < 0) break;
        const [word] = list.splice(pick, 1);
        placed.push({ word, y, xs: run.slice(at, at + word.length) });
        at += word.length + 1;
      }
    }
  }

  const matches = (query) => {
    const text = query.trim().toLowerCase();
    return text ? placed.filter(({ word }) => word.includes(text)) : [];
  };

  const draw = (context, { query = "", sway = 0 } = {}) => {
    const put = (c, x, y, color, alpha = 1) => {
      context.globalAlpha = alpha;
      context.fillStyle = color;
      context.fillText(c, x, y);
    };
    const dot = (x, y, radius, color) => {
      context.globalAlpha = 1;
      context.fillStyle = color;
      context.beginPath();
      context.arc(x, y, radius, 0, 7);
      context.fill();
    };
    context.save();
    context.translate(262, 236);
    context.rotate(-0.13 + sway);
    context.font = '400 16px "IBM Plex Mono", monospace';
    context.textAlign = "center";
    context.textBaseline = "middle";

    const found = new Set(matches(query));
    const searching = query.trim() !== "";
    for (const item of placed) {
      const lit = found.has(item);
      item.xs.forEach((x, i) => put(item.word[i], x, item.y, lit ? "#ffd166" : "#dfe9dd", lit ? 1 : searching ? 0.5 : 0.85));
    }
    outline.forEach(({ x, y, c }) => put(c, x, y, "#7cc7a6"));

    // The scarf, round the neck and streaming out behind.
    for (let i = 0; i <= 14; i++) {
      const a = Math.PI * (0.16 + (i / 14) * 0.68);
      for (const row of [0, 9]) put("~", Math.cos(a) * 88, -46 + Math.sin(a) * 66 + row, "#ffb547");
    }
    for (let i = 0; i < 15; i++) {
      const t = i / 14;
      for (const row of [-9, 0, 9])
        put("~", -96 - t * 128, -70 - 78 * t ** 0.8 + row + Math.sin(t * 8 + sway * 14) * 6, "#ffb547", 1 - t * 0.35);
    }

    // It looks at the first match, or straight ahead.
    const target = [...found][0];
    const angle = target ? Math.atan2(target.y + 40, target.xs[0]) : -0.5;
    for (const x of [-34, 34]) {
      dot(x, -48, 18, "#f4efe4");
      dot(x + Math.cos(angle) * 7, -48 + Math.sin(angle) * 7, 9.5, "#10261f");
      dot(x + Math.cos(angle) * 7 + 3, -51 + Math.sin(angle) * 7, 2.6, "#f4efe4");
    }
    dot(0, -22, 4.5, "#f4efe4");
    put("w", 0, -9, "#f4efe4");
    for (const [x, y, radius] of [[236, -76, 4], [-236, -76, 3], [0, 184, 3.4]]) dot(x, y, radius, "#f4efe4");
    context.restore();
  };
  return { draw, matches };
})();
