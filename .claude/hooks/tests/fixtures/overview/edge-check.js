// 專案地圖的量線腳本：整份檔案內容就是一個函式，原樣當 Playwright MCP browser_evaluate 的 function 參數。
// 帶 g（{mods:[{id,x,y,w,h}], groups:[{x,y,w,h}], edges:[{from,to,pts:[[x,y],…]}]}）就量 g；不帶就讀畫布上的主地圖（世界座標）。
//   through      一條線穿過「不是自己起訖」的模組框（框內縮 1px），每個「線×框」算一次；throughList 只列前 6 筆
//   crossings    兩條線互相穿越的點；落在任一模組框外擴 4px 內的不算（端點匯流）。重疊著走、碰一下又分開都不算
//   edgeOverlap  兩條線疊著走合計超過 8px 的對數（平行、相距不到 1px）；同起點或同終點的是合併出入口，不算
//   loose        任一端沒接在自己起訖框上的線（離框超過 4px）
//   modOverlap／groupOverlap  模組框、群組框兩兩重疊的對數（只共用一條邊不算）
(g) => {
  const root = typeof document === 'undefined' ? null : document.documentElement;

  const curve = (p0, p1, p2, p3) => Array.from({length: 16}, (_, i) => {
    const t = (i + 1) / 16, u = 1 - t;
    return [0, 1].map(k => u * u * u * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k] + t * t * t * p3[k]);
  });
  const points = d => {
    const tokens = d.match(/[a-z]|-?(\d+\.?\d*|\.\d+)(e-?\d+)?/gi) || [];
    const out = [];
    let cmd = '', i = 0;
    const next = () => [Number(tokens[i++]), Number(tokens[i++])];
    while (i < tokens.length) {
      if (/^[a-z]$/i.test(tokens[i])) cmd = tokens[i++];
      if (cmd === 'M' || cmd === 'L') out.push(next());
      else if (cmd === 'C') { const a = next(), b = next(), c = next(); out.push(...curve(out[out.length - 1], a, b, c)); }
      else throw new Error('edge-check 不認得的路徑指令：' + cmd);
    }
    return out;
  };
  const read = () => {
    const world = document.getElementById('world');
    const num = (e, k) => Number(e.getAttribute(k));
    const rect = r => ({x: num(r, 'x'), y: num(r, 'y'), w: num(r, 'width'), h: num(r, 'height')});
    return {
      mods: [...world.querySelectorAll('.mod')].map(m => {
        const at = m.transform.baseVal.consolidate().matrix, box = rect(m.querySelector(':scope > rect.box'));
        return {id: m.dataset.id, x: at.e + box.x, y: at.f + box.y, w: box.w, h: box.h};
      }),
      groups: [...world.querySelectorAll('rect.grp')].map(rect),
      edges: [...world.querySelectorAll('path.edge')].map(p => ({from: p.dataset.from, to: p.dataset.to, pts: points(p.getAttribute('d'))}))
    };
  };

  const geo = g || read();
  const edges = geo.edges.map(e => ({
    from: e.from, to: e.to,
    pts: e.pts.filter((p, i) => !i || p[0] !== e.pts[i - 1][0] || p[1] !== e.pts[i - 1][1])
  }));

  // Liang–Barsky：線段是否有任何一段落在框內
  const clips = (a, b, box) => {
    const dx = b[0] - a[0], dy = b[1] - a[1];
    let t0 = 0, t1 = 1;
    return [[-dx, a[0] - box.x0], [dx, box.x1 - a[0]], [-dy, a[1] - box.y0], [dy, box.y1 - a[1]]].every(([p, q]) => {
      if (!p) return q >= 0;
      if (p < 0) t0 = Math.max(t0, q / p); else t1 = Math.min(t1, q / p);
      return t0 <= t1;
    });
  };
  const grow = (m, d) => ({x0: m.x - d, y0: m.y - d, x1: m.x + m.w + d, y1: m.y + m.h + d});

  const through = [];
  edges.forEach(e => geo.mods.forEach(m => {
    if (m.id === e.from || m.id === e.to) return;
    const box = grow(m, -1);
    if (e.pts.some((p, i) => i && clips(e.pts[i - 1], p, box))) through.push(e.from + '->' + e.to + ' 穿 ' + m.id);
  }));

  // 交點在線段 i 上時，該折線「進來」與「離開」的方向；交點是整條線的端點就沒有其中一邊
  const EPS = 1e-6;
  const sides = (pts, i, t, at) => {
    const before = t > EPS ? pts[i] : pts[i - 1], after = t < 1 - EPS ? pts[i + 1] : pts[i + 2];
    return before && after ? [before, after].map(p => Math.atan2(p[1] - at[1], p[0] - at[0])) : null;
  };
  const turn = (a, from) => (a - from + 4 * Math.PI) % (2 * Math.PI);
  const same = (a, b) => Math.min(turn(a, b), turn(b, a)) < 1e-4;
  // 兩條線在交點的四個方向交錯排列才是穿過去；頂點剛好碰到、共用主幹後分開都不算
  const passes = (p, q) => !q.some(a => p.some(b => same(a, b)))
    && (turn(q[0], p[0]) < turn(p[1], p[0])) !== (turn(q[1], p[0]) < turn(p[1], p[0]));
  const ports = geo.mods.map(m => grow(m, 4));
  const inside = (c, b) => c[0] >= b.x0 && c[0] <= b.x1 && c[1] >= b.y0 && c[1] <= b.y1;
  const atPort = c => ports.some(b => inside(c, b));
  const touches = (id, c) => geo.mods.some((m, i) => m.id === id && inside(c, ports[i]));
  const loose = edges.filter(e => !touches(e.from, e.pts[0]) || !touches(e.to, e.pts[e.pts.length - 1])).length;

  const cross = (P, Q) => {
    const hits = [];
    for (let i = 0; i + 1 < P.length; i++) {
      for (let j = 0; j + 1 < Q.length; j++) {
        const a = P[i], b = P[i + 1], c = Q[j], d = Q[j + 1];
        const rx = b[0] - a[0], ry = b[1] - a[1], sx = d[0] - c[0], sy = d[1] - c[1];
        const den = rx * sy - ry * sx;
        if (Math.abs(den) < EPS) continue;
        const t = ((c[0] - a[0]) * sy - (c[1] - a[1]) * sx) / den, u = ((c[0] - a[0]) * ry - (c[1] - a[1]) * rx) / den;
        if (t < -EPS || t > 1 + EPS || u < -EPS || u > 1 + EPS) continue;
        const at = [a[0] + t * rx, a[1] + t * ry];
        if (atPort(at) || hits.some(h => Math.hypot(h[0] - at[0], h[1] - at[1]) < 0.5)) continue;
        const p = sides(P, i, t, at), q = sides(Q, j, u, at);
        if (p && q && passes(p, q)) hits.push(at);
      }
    }
    return hits.length;
  };
  let crossings = 0;
  edges.forEach((e, i) => edges.slice(i + 1).forEach(f => { crossings += cross(e.pts, f.pts); }));

  const along = (a, b, c, d) => {
    const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
    if (!len) return 0;
    const ux = (b[0] - a[0]) / len, uy = (b[1] - a[1]) / len;
    const at = p => [(p[0] - a[0]) * ux + (p[1] - a[1]) * uy, Math.abs((p[1] - a[1]) * ux - (p[0] - a[0]) * uy)];
    const [s, ds] = at(c), [t, dt] = at(d);
    return Math.max(ds, dt) < 1 ? Math.max(0, Math.min(len, Math.max(s, t)) - Math.max(0, Math.min(s, t))) : 0;
  };
  const merged = (e, f) => e.from === f.from || e.to === f.to;
  const pieces = pts => pts.slice(1).map((p, i) => [pts[i], p]);
  const stacked = (P, Q) => pieces(P).reduce((n, [a, b]) => n + pieces(Q).reduce((k, [c, d]) => k + along(a, b, c, d), 0), 0) > 8;
  const edgeOverlap = edges.reduce((n, e, i) => n + edges.slice(i + 1).filter(f => !merged(e, f) && stacked(e.pts, f.pts)).length, 0);

  const hit = (a, b) => a.x < b.x + b.w - 0.01 && b.x < a.x + a.w - 0.01 && a.y < b.y + b.h - 0.01 && b.y < a.y + a.h - 0.01;
  const pairs = rs => rs.reduce((n, a, i) => n + rs.slice(i + 1).filter(b => hit(a, b)).length, 0);

  return {
    layout: (root && root.dataset.layout) || null,
    mods: geo.mods.length, edges: edges.length,
    through: through.length, throughList: through.slice(0, 6), crossings, edgeOverlap, loose,
    modOverlap: pairs(geo.mods), groupOverlap: pairs(geo.groups)
  };
}
