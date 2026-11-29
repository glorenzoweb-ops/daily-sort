// Finds a short solution for the board a screen reader describes, so the
// screenshot script can reach the result sheet. Best-first search with a
// simple "marbles out of place" score; good enough for one daily.

/** tubes: arrays of color names (bottom to top). picky: {tube, color} or null. */
export function solve(tubes, capacity, picky, maxStates = 400000) {
  const key = (s) => s.map((t) => t.join(',')).join('|');
  const done = (s) =>
    s.every((t) => t.length === 0 || (t.length === capacity && t.every((c) => c === t[0])));
  const score = (s) => {
    let h = 0;
    for (const t of s) {
      for (let i = 1; i < t.length; i++) if (t[i] !== t[i - 1]) h++;
      if (t.length && t.length < capacity) h += 0.5;
    }
    return h;
  };
  const start = tubes.map((t) => [...t]);
  const seen = new Map([[key(start), null]]);
  let frontier = [{ s: start, path: [], f: score(start) }];
  let explored = 0;
  while (frontier.length && explored < maxStates) {
    frontier.sort((a, b) => a.f - b.f);
    const { s, path } = frontier.shift();
    explored++;
    if (done(s)) return path;
    for (let from = 0; from < s.length; from++) {
      const src = s[from];
      if (!src.length) continue;
      const color = src[src.length - 1];
      let run = 1;
      while (run < src.length && src[src.length - 1 - run] === color) run++;
      if (run === src.length && run === capacity) continue; // already sorted
      for (let to = 0; to < s.length; to++) {
        if (to === from) continue;
        const dst = s[to];
        if (dst.length >= capacity) continue;
        if (dst.length && dst[dst.length - 1] !== color) continue;
        if (picky && picky.tube === to && color !== picky.color) continue;
        if (!dst.length && run === src.length) continue; // pointless move
        const n = Math.min(run, capacity - dst.length);
        const next = s.map((t) => [...t]);
        for (let k = 0; k < n; k++) next[to].push(next[from].pop());
        const k2 = key(next);
        if (seen.has(k2)) continue;
        seen.set(k2, true);
        frontier.push({ s: next, path: [...path, [from, to]], f: path.length * 0.35 + score(next) });
      }
    }
    if (frontier.length > 20000) frontier = frontier.sort((a, b) => a.f - b.f).slice(0, 5000);
  }
  return null;
}

/** Reads "Tube 3 of 7. bottom to top: red, blue. full" labels. */
export function parseTubes(labels) {
  const tubes = [];
  let picky = null;
  for (const l of labels) {
    const m = l.match(/^Tube (\d+) of \d+\.\s*(.*)$/);
    if (!m) continue;
    const i = Number(m[1]) - 1;
    const body = m[2];
    const colors = body.match(/bottom to top: ([^.]*)/);
    tubes[i] = colors ? colors[1].split(',').map((c) => c.trim().split(' ')[0]) : [];
    const p = body.match(/only takes (\w+)/);
    if (p) picky = { tube: i, color: p[1] };
  }
  return { tubes, picky };
}
