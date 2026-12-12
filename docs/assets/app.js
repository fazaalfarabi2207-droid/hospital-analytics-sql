/* Hospital encounters, cost & coverage dashboard - Faza Al-Farabi */
(function () {
  'use strict';
  const X = window.DASH_DATA, F = D.fmt, E = X.enc;
  const Y = X.years.map(String), N = E.y.length;
  const CLS = X.classes, CLS_LABEL = { ambulatory: 'Ambulatory', outpatient: 'Outpatient', urgentcare: 'Urgent care', emergency: 'Emergency', wellness: 'Wellness', inpatient: 'Inpatient' };
  const PAY = X.payers, PCAT = X.payer_cat, AGE = X.age_groups, REASONS = X.reasons, PROCS = X.procs;
  const CATS = ['government', 'private', 'uninsured'], CAT_LABEL = { government: 'Government', private: 'Private', uninsured: 'Uninsured' };
  const payName = p => (p === 'NO_INSURANCE' ? 'No insurance' : p);
  const clean = s => s.replace(/\s*\((disorder|finding|procedure|situation|regime\/therapy|morphologic abnormality)\)$/i, '').replace(/\s+/g, ' ');
  const claim = Float64Array.from(E.claim), cov = Float64Array.from(E.cov);

  function compute(st) {
    const c = st.cls === 'all' ? -1 : CLS.indexOf(st.cls), pc = st.payer === 'all' ? null : st.payer, a = st.age === 'all' ? -1 : AGE.indexOf(st.age);
    const keepP = p => pc == null || PCAT[p] === pc;
    const ny = st.to - st.from + 1;
    const z = () => ({ n: 0, claim: 0, cov: 0, zero: 0 });
    const ctx = { st, tot: z(), years: [], byYear: Array.from({ length: ny }, z), byYearCls: Array.from({ length: ny }, () => CLS.map(() => 0)),
      byPayer: PAY.map(z), byCat: CATS.map(z), byCls: CLS.map(z), byAge: AGE.map(z), ageCls: AGE.map(() => CLS.map(() => 0)),
      byReason: REASONS.map(z), ptCost: new Float64Array(X.n_patients), clsClaims: CLS.map(() => []) };
    for (let y = st.from; y <= st.to; y++) ctx.years.push(y);
    const claims = [], seen = new Array(X.n_patients).fill(0);
    for (let i = 0; i < N; i++) {
      const y = E.y[i]; if (y < st.from || y > st.to) continue;
      const ci = E.c[i], pi = E.p[i], ai = E.a[i];
      if ((c >= 0 && ci !== c) || !keepP(pi) || (a >= 0 && ai !== a)) continue;
      const cl = claim[i], cv = cov[i], zr = cv === 0 ? 1 : 0;
      for (const t of [ctx.tot, ctx.byYear[y - st.from], ctx.byPayer[pi], ctx.byCat[CATS.indexOf(PCAT[pi])], ctx.byCls[ci], ctx.byAge[ai], ctx.byReason[E.r[i]]]) { t.n++; t.claim += cl; t.cov += cv; t.zero += zr; }
      ctx.byYearCls[y - st.from][ci]++; ctx.ageCls[ai][ci]++; ctx.ptCost[E.pt[i]] += cl; seen[E.pt[i]] = 1; claims.push(cl); ctx.clsClaims[ci].push(cl);
    }
    ctx.median = D.median(claims);
    ctx.patients = seen.reduce((s, v) => s + v, 0);
    ctx.clsMedian = ctx.clsClaims.map(D.median); ctx.clsClaims = null;
    // patient deciles sized like T-SQL NTILE(10): the first (n mod 10) groups get one extra patient
    const pts = Array.from(ctx.ptCost).filter((v, i) => seen[i]).sort((x, y) => y - x);
    const tot = pts.reduce((s, v) => s + v, 0), base = Math.floor(pts.length / 10), extra = pts.length % 10;
    let pos = 0;
    ctx.deciles = Array.from({ length: 10 }, (_, k) => { const size = base + (k < extra ? 1 : 0); let s = 0; for (let j = pos; j < pos + size; j++) s += pts[j]; pos += size; return { share: tot ? s / tot : 0, n: size, cost: s }; });
    // procedures: [y, cls, payer, age, proc, count, cost]
    ctx.proc = PROCS.map(() => ({ n: 0, cost: 0 }));
    for (const r of X.proc_cube) if (r[0] >= st.from && r[0] <= st.to && (c < 0 || r[1] === c) && keepP(r[2]) && (a < 0 || r[3] === a)) { ctx.proc[r[4]].n += r[5]; ctx.proc[r[4]].cost += r[6]; }
    // inpatient stays (discharge year)
    const S = X.stays, stayOk = c < 0 || CLS[c] === 'inpatient';
    ctx.stays = { n: 0, re: 0, fb: 0, byYear: ctx.years.map(() => ({ n: 0, re: 0, fb: 0 })), byPt: new Map(), ok: stayOk };
    if (stayOk) for (let i = 0; i < S.y.length; i++) {
      const y = S.y[i]; if (y < st.from || y > st.to || !keepP(S.p[i]) || (a >= 0 && S.a[i] !== a)) continue;
      ctx.stays.n++; ctx.stays.byYear[y - st.from].n++; ctx.stays.fb += S.fb[i]; ctx.stays.byYear[y - st.from].fb += S.fb[i];
      if (S.re[i]) { ctx.stays.re++; ctx.stays.byYear[y - st.from].re++; ctx.stays.byPt.set(S.pt[i], (ctx.stays.byPt.get(S.pt[i]) || 0) + 1); }
    }
    return ctx;
  }
  const unc = t => t.claim - t.cov;
  const range = st => (st.from === st.to ? Y[st.from] : `${Y[st.from]}–${Y[st.to]}`);
  const money = v => F.money(v, Math.abs(v) >= 1e6 ? 1 : 2);

  D.init({
    currency: '$',
    tabs: [{ id: 'cost', label: 'Cost & coverage' }, { id: 'util', label: 'Utilization' }, { id: 'patients', label: 'Patients & readmissions' }],
    filters: [
      { type: 'period', label: 'Years', labels: Y, presets: [{ label: 'All years', from: 0, to: Y.length - 1 }, { label: '2011–2016', from: 0, to: Y.indexOf('2016') }, { label: '2017–2022', from: Y.indexOf('2017'), to: Y.length - 1 }] },
      { type: 'select', key: 'cls', label: 'Encounter', all: 'All classes', options: CLS.map(k => [k, CLS_LABEL[k]]) },
      { type: 'select', key: 'payer', label: 'Payer', all: 'All payers', options: CATS.map(k => [k, CAT_LABEL[k]]) },
      { type: 'select', key: 'age', label: 'Age', all: 'All ages', options: AGE.map(k => [k, k]) }
    ],
    scope: ctx => `<b>${F.int(ctx.tot.n)}</b> encounters · <b>${F.int(ctx.patients)}</b> patients`,
    compute
  });

  /* ======================= COST & COVERAGE ======================= */
  D.kpis('cost', ctx => {
    const t = ctx.tot, yr = ctx.byYear;
    return [
      { hero: true, label: 'Total claim cost', value: money(t.claim), sub: `${range(ctx.st)} · ${F.int(t.n)} encounters`, spark: yr.map(x => x.claim) },
      { label: 'Covered by payers', value: F.pct(t.claim ? t.cov / t.claim : null), sub: `${money(t.cov)} paid by insurers`, spark: yr.map(x => (x.claim ? x.cov / x.claim : null)) },
      { label: 'Uncovered cost', value: money(unc(t)), sub: 'left to patients', spark: yr.map(unc) },
      { label: 'Zero-coverage encounters', value: F.pct(t.n ? t.zero / t.n : null), sub: `${F.int(t.zero)} with no payer coverage`, spark: yr.map(x => (x.n ? x.zero / x.n : null)) },
      { label: 'Median claim', value: ctx.median != null ? F.money2(ctx.median) : '–', sub: t.n ? `mean ${F.money0(t.claim / t.n)}: costs are skewed` : '' }
    ];
  });

  D.card({
    tab: 'cost', id: 'payer', span: 7, height: 360, title: 'Covered vs uncovered cost by payer',
    sub: ctx => { const U = unc(ctx.tot); const ni = ctx.byPayer[PAY.indexOf('NO_INSURANCE')];
      return U > 0 && ni.n ? `Patients without insurance carry <b>${money(unc(ni))}</b>, ${F.pct(unc(ni) / U, 0)} of all uncovered cost` : `${F.pct(ctx.tot.claim ? ctx.tot.cov / ctx.tot.claim : 0)} of claim cost is covered in this selection`; },
    render(ctx) {
      const T = D.T, idx = PAY.map((p, i) => i).filter(i => ctx.byPayer[i].n > 0).sort((x, y) => ctx.byPayer[x].claim - ctx.byPayer[y].claim);
      return {
        option: {
          grid: D.grid({ top: 34, right: 70 }), legend: D.legend({ data: ['Covered by payer', 'Uncovered'] }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const b = ctx.byPayer[idx[ps[0].dataIndex]]; return D.tip(payName(PAY[idx[ps[0].dataIndex]]), ps.map(p => ({ color: p.color, sq: true, value: money(p.value), name: p.seriesName.toLowerCase() })), `${F.pct(b.cov / b.claim)} covered · ${F.int(b.n)} encounters`); } }),
          xAxis: D.valAxis({ fmt: v => '$' + F.axis(v), splitNumber: 4 }),
          yAxis: D.catAxis(idx.map(i => payName(PAY[i])), { axisLabel: { color: T.ink, fontSize: 12 } }),
          series: [D.bar({ name: 'Covered by payer', stack: 'c', color: T.s[0], barMaxWidth: 18, data: idx.map(i => ctx.byPayer[i].cov) }),
            D.bar({ name: 'Uncovered', stack: 'c', color: T.s[1], barMaxWidth: 18, data: idx.map(i => unc(ctx.byPayer[i])),
              label: { show: true, position: 'right', color: T.ink2, fontSize: 11, fontFamily: T.font, formatter: p => { const b = ctx.byPayer[idx[p.dataIndex]]; return F.pct(b.cov / b.claim, 0) + ' covered'; } } })]
        },
        table: { head: ['Payer', 'Type', 'Encounters', 'Claim cost', 'Covered', 'Uncovered', 'Coverage'], rows: PAY.map((p, i) => [payName(p), CAT_LABEL[PCAT[i]], F.int(ctx.byPayer[i].n), F.money2(ctx.byPayer[i].claim), F.money2(ctx.byPayer[i].cov), F.money2(unc(ctx.byPayer[i])), F.pct(ctx.byPayer[i].claim ? ctx.byPayer[i].cov / ctx.byPayer[i].claim : null)]) },
        note: 'Payer = the payer recorded on the encounter. Five private payers paid almost nothing in this synthetic dataset.'
      };
    }
  });

  D.card({
    tab: 'cost', id: 'cat', span: 5, height: 360, title: 'Who carries the cost',
    sub: ctx => { const u = ctx.byCat.map(unc), s = u.reduce((x, y) => x + y, 0); return s > 0 ? `Uninsured encounters hold <b>${F.pct(u[2] / s, 0)}</b> of uncovered cost but <b>${F.pct(ctx.byCat[2].claim / ctx.tot.claim, 0)}</b> of claims` : ''; },
    render(ctx) {
      const T = D.T, col = [T.s[0], T.s[2], T.s[1]];
      const box = D.el('div');
      const part = (title, f, sub) => {
        const h = D.el('div', 'f-label', title); h.style.marginTop = box.childNodes.length ? '20px' : '0'; box.appendChild(h);
        box.appendChild(D.segbar(CATS.map((k, i) => ({ label: CAT_LABEL[k], value: Math.max(0, f(ctx.byCat[i])), color: col[i], extra: money(f(ctx.byCat[i])) }))));
        if (sub) { const s = D.el('div', 'card-note', sub); box.appendChild(s); }
      };
      part('Share of encounters', b => b.n);
      part('Share of claim cost', b => b.claim);
      part('Share of uncovered cost', unc);
      const list = D.el('div', 'stat-list'); list.style.marginTop = '14px';
      CATS.forEach((k, i) => { const b = ctx.byCat[i]; if (!b.n) return; const r = D.el('div', 'stat-row'); r.style.padding = '7px 0';
        r.appendChild(D.el('span', null, `${CAT_LABEL[k]} payers`)); const v = D.el('span', null, `${F.pct(b.cov / b.claim)} covered · avg gap ${F.money0(unc(b) / b.n)} per visit`); v.style.cssText = 'font-size:12.5px;color:var(--ink-2);font-variant-numeric:tabular-nums'; r.appendChild(v); list.appendChild(r); });
      box.appendChild(list);
      return { html: box, table: { head: ['Payer type', 'Encounters', 'Claim cost', 'Covered', 'Uncovered', 'Coverage'], rows: CATS.map((k, i) => [CAT_LABEL[k], F.int(ctx.byCat[i].n), F.money2(ctx.byCat[i].claim), F.money2(ctx.byCat[i].cov), F.money2(unc(ctx.byCat[i])), F.pct(ctx.byCat[i].claim ? ctx.byCat[i].cov / ctx.byCat[i].claim : null)]) } };
    }
  });

  D.card({
    tab: 'cost', id: 'year', span: 7, height: 300, title: 'Claim cost by year',
    sub: ctx => { const ys = ctx.byYear.map((b, k) => [ctx.years[k], b]).filter(x => x[1].claim > 0); if (ys.length < 2) return '';
      const s = ys.slice().sort((p, q) => p[1].cov / p[1].claim - q[1].cov / q[1].claim);
      if (Math.abs(s[0][1].cov / s[0][1].claim - s[s.length - 1][1].cov / s[s.length - 1][1].claim) < 0.005) return `Coverage stays at <b>${F.pct(s[0][1].cov / s[0][1].claim, 0)}</b> in every year of this selection`;
      return `Coverage ranged from <b>${F.pct(s[0][1].cov / s[0][1].claim, 0)}</b> (${Y[s[0][0]]}) to <b>${F.pct(s[s.length - 1][1].cov / s[s.length - 1][1].claim, 0)}</b> (${Y[s[s.length - 1][0]]})`; },
    render(ctx) {
      const T = D.T;
      return {
        option: {
          grid: D.grid(), legend: D.legend({ data: ['Covered by payer', 'Uncovered'] }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const b = ctx.byYear[ps[0].dataIndex]; return D.tip(Y[ctx.years[ps[0].dataIndex]], ps.slice().reverse().map(p => ({ color: p.color, sq: true, value: money(p.value), name: p.seriesName.toLowerCase() })), `${F.pct(b.claim ? b.cov / b.claim : null)} covered · ${F.int(b.n)} encounters`); } }),
          xAxis: D.catAxis(ctx.years.map(y => Y[y])),
          yAxis: D.valAxis({ fmt: v => '$' + F.axis(v) }),
          series: [D.bar({ name: 'Covered by payer', stack: 'y', color: T.s[0], data: ctx.byYear.map(b => b.cov) }), D.bar({ name: 'Uncovered', stack: 'y', color: T.s[1], data: ctx.byYear.map(unc) })]
        },
        table: { head: ['Year', 'Encounters', 'Claim cost', 'Covered', 'Uncovered', 'Coverage'], rows: ctx.byYear.map((b, k) => [Y[ctx.years[k]], F.int(b.n), F.money2(b.claim), F.money2(b.cov), F.money2(unc(b)), F.pct(b.claim ? b.cov / b.claim : null)]) },
        note: ctx.st.to === Y.length - 1 ? 'The data ends in early 2022, so 2022 is a partial year.' : null
      };
    }
  });

  D.card({
    tab: 'cost', id: 'cls', span: 5, height: 300, title: 'Mean vs median claim by encounter class',
    sub: ctx => { const i = CLS.indexOf('urgentcare'), b = ctx.byCls[i]; return b.n > 20 && ctx.clsMedian[i] ? `Urgent care: mean <b>${F.money0(b.claim / b.n)}</b> vs median <b>${F.money0(ctx.clsMedian[i])}</b>, a few very costly visits pull the mean up` : 'Means sit far above medians: claim costs are heavily skewed'; },
    render(ctx) {
      const T = D.T, idx = CLS.map((k, i) => i).filter(i => ctx.byCls[i].n > 0);
      return {
        option: {
          grid: D.grid(), legend: D.legend({ data: ['Mean', 'Median'] }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => D.tip(CLS_LABEL[CLS[idx[ps[0].dataIndex]]], ps.map(p => ({ color: p.color, sq: true, value: F.money0(p.value), name: p.seriesName.toLowerCase() + ' claim' })), `${F.int(ctx.byCls[idx[ps[0].dataIndex]].n)} encounters`) }),
          xAxis: D.catAxis(idx.map(i => CLS_LABEL[CLS[i]]), { axisLabel: { interval: 0 } }),
          yAxis: D.valAxis({ fmt: v => '$' + F.axis(v) }),
          series: [D.bar({ name: 'Mean', color: T.s[0], barMaxWidth: 16, barGap: '20%', data: idx.map(i => ctx.byCls[i].claim / ctx.byCls[i].n) }), D.bar({ name: 'Median', color: T.s[1], barMaxWidth: 16, data: idx.map(i => ctx.clsMedian[i]) })]
        },
        table: { head: ['Class', 'Encounters', 'Mean claim', 'Median claim', 'Total claim'], rows: CLS.map((k, i) => [CLS_LABEL[k], F.int(ctx.byCls[i].n), ctx.byCls[i].n ? F.money2(ctx.byCls[i].claim / ctx.byCls[i].n) : '–', ctx.clsMedian[i] != null ? F.money2(ctx.clsMedian[i]) : '–', F.money2(ctx.byCls[i].claim)]) }
      };
    }
  });

  D.card({
    tab: 'cost', id: 'reasons', span: 12, height: 340, title: 'Top reasons for care by claim cost',
    sub: ctx => { const r = ctx.byReason.map((b, i) => [i, b]).filter(x => x[0] !== REASONS.indexOf('(no reason recorded)') && x[1].claim > 0).sort((p, q) => q[1].claim - p[1].claim)[0];
      return r ? `Largest recorded reason: <b>${clean(REASONS[r[0]])}</b>, ${money(r[1].claim)} across ${F.int(r[1].n)} encounters` : ''; },
    render(ctx) {
      const T = D.T, NR = REASONS.indexOf('(no reason recorded)'), top = ctx.byReason.map((b, i) => [i, b]).filter(x => x[1].claim > 0 && x[0] !== NR).sort((p, q) => q[1].claim - p[1].claim).slice(0, 10).reverse();
      return {
        option: {
          grid: D.grid({ top: 4, right: 150 }),
          tooltip: D.tooltip({ trigger: 'item', formatter: p => { const x = top[p.dataIndex]; return D.tip(REASONS[x[0]], [{ color: T.s[0], sq: true, value: money(x[1].claim), name: 'claim cost' }, { value: F.pct(x[1].claim / ctx.tot.claim), name: 'of all claim cost' }, { value: F.pct(x[1].cov / x[1].claim), name: 'covered' }], `${F.int(x[1].n)} encounters`); } }),
          xAxis: D.valAxis({ fmt: v => '$' + F.axis(v), splitNumber: 5 }),
          yAxis: D.catAxis(top.map(x => clean(REASONS[x[0]])), { axisLabel: { color: T.ink, fontSize: 12, width: 260, overflow: 'truncate' } }),
          series: [D.bar({ horizontal: true, color: T.s[0], barMaxWidth: 16, data: top.map(x => x[1].claim),
            label: { show: true, position: 'right', color: T.ink, fontSize: 11.5, fontWeight: 600, fontFamily: T.font, formatter: p => `${money(p.value)}  ·  ${F.pct(p.value / ctx.tot.claim)}` } })]
        },
        table: { head: ['Reason', 'Encounters', 'Claim cost', 'Share', 'Covered'], rows: ctx.byReason.map((b, i) => [REASONS[i], b]).filter(x => x[1].n).sort((p, q) => q[1].claim - p[1].claim).map(x => [x[0], F.int(x[1].n), F.money2(x[1].claim), F.pct(x[1].claim / ctx.tot.claim, 2), F.pct(x[1].cov / x[1].claim)]) },
        note: `Reason = the diagnosis coded on the encounter. Encounters without a coded reason (check-ups and routine visits: ${money(ctx.byReason[REASONS.indexOf('(no reason recorded)')].claim)}) are left out of the chart but listed in the table.`
      };
    }
  });

  /* ======================= UTILIZATION ======================= */
  D.kpis('util', ctx => {
    const t = ctx.tot, yr = ctx.byYear, k = c => ctx.byCls[CLS.indexOf(c)].n, old = ctx.byAge[AGE.indexOf('80+')].n;
    return [
      { hero: true, label: 'Encounters', value: F.int(t.n), sub: `${range(ctx.st)} · ${F.int(ctx.patients)} patients`, spark: yr.map(x => x.n) },
      { label: 'Encounters per patient', value: ctx.patients ? F.num(t.n / ctx.patients, 1) : '–', sub: 'in this selection' },
      { label: 'Emergency & urgent care', value: F.int(k('emergency') + k('urgentcare')), sub: `${F.pct(t.n ? (k('emergency') + k('urgentcare')) / t.n : null)} of encounters` },
      { label: 'Inpatient encounters', value: F.int(k('inpatient')), sub: `${F.pct(t.n ? k('inpatient') / t.n : null)} of encounters` },
      { label: 'Patients aged 80+', value: F.pct(t.n ? old / t.n : null), sub: 'share of encounters' }
    ];
  });

  D.card({
    tab: 'util', id: 'yearcls', span: 8, height: 330, title: 'Encounters per year by class',
    sub: ctx => { const ys = ctx.byYear.map((b, k) => [ctx.years[k], b.n]).sort((p, q) => q[1] - p[1]); return ys.length ? `Busiest year: <b>${Y[ys[0][0]]}</b> with ${F.int(ys[0][1])} encounters` : ''; },
    render(ctx) {
      const T = D.T, used = CLS.map((k, i) => i).filter(i => ctx.byCls[i].n > 0);
      return {
        option: {
          grid: D.grid(), legend: D.legend({ data: used.map(i => CLS_LABEL[CLS[i]]) }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => D.tip(Y[ctx.years[ps[0].dataIndex]], ps.filter(p => p.value > 0).reverse().map(p => ({ color: p.color, sq: true, value: F.int(p.value), name: p.seriesName })), `${F.int(ctx.byYear[ps[0].dataIndex].n)} encounters`) }),
          xAxis: D.catAxis(ctx.years.map(y => Y[y])), yAxis: D.valAxis(),
          series: used.map(i => D.bar({ name: CLS_LABEL[CLS[i]], stack: 'c', color: T.s[i], data: ctx.byYearCls.map(r => r[i]) }))
        },
        table: { head: ['Year'].concat(CLS.map(k => CLS_LABEL[k])).concat(['Total']), rows: ctx.byYearCls.map((r, k) => [Y[ctx.years[k]]].concat(r.map(v => F.int(v))).concat([F.int(ctx.byYear[k].n)])) },
        note: 'Early 2014 shows a burst of ambulatory visits and 2021 a wave of vaccination visits; both are patterns in the source data.'
      };
    }
  });

  D.card({
    tab: 'util', id: 'age', span: 4, height: 330, title: 'Encounters by age group',
    sub: ctx => { const o = ctx.byAge[AGE.length - 1]; return ctx.tot.n ? `Patients aged 80+ generate <b>${F.pct(o.n / ctx.tot.n)}</b> of encounters` : ''; },
    render(ctx) {
      const T = D.T;
      return {
        option: {
          grid: D.grid({ top: 24 }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const b = ctx.byAge[ps[0].dataIndex]; return D.tip('Age ' + AGE[ps[0].dataIndex], [{ color: T.s[0], sq: true, value: F.int(b.n), name: 'encounters' }, { value: F.pct(ctx.tot.n ? b.n / ctx.tot.n : null), name: 'of encounters' }, { value: money(b.claim), name: 'claim cost' }]); } }),
          xAxis: D.catAxis(AGE, { axisLabel: { interval: 0 } }), yAxis: D.valAxis(),
          series: [D.bar({ color: T.s[0], data: ctx.byAge.map(b => b.n), label: D.valueLabel(v => F.pct(ctx.tot.n ? v / ctx.tot.n : 0, 0)) })]
        },
        table: { head: ['Age group', 'Encounters', 'Share', 'Claim cost', 'Avg claim'], rows: ctx.byAge.map((b, i) => [AGE[i], F.int(b.n), F.pct(ctx.tot.n ? b.n / ctx.tot.n : null), F.money2(b.claim), b.n ? F.money2(b.claim / b.n) : '–']) },
        note: 'Age at the time of the encounter.'
      };
    }
  });

  D.card({
    tab: 'util', id: 'agemix', span: 6, height: 300, title: 'Care mix by age group',
    sub: ctx => { const em = CLS.indexOf('emergency'), sh = ctx.ageCls.map(r => { const s = r.reduce((x, y) => x + y, 0); return s ? r[em] / s : 0; }); const i = sh.indexOf(Math.max(...sh));
      return sh[i] > 0 ? `Emergency visits are most common for ages <b>${AGE[i]}</b> (${F.pct(sh[i])} of their encounters)` : 'Share of each encounter class within every age group'; },
    render(ctx) {
      const T = D.T, used = CLS.map((k, i) => i).filter(i => ctx.byCls[i].n > 0), tot = ctx.ageCls.map(r => r.reduce((x, y) => x + y, 0));
      return {
        option: {
          grid: D.grid({ top: 34 }), legend: D.legend({ data: used.map(i => CLS_LABEL[CLS[i]]) }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => D.tip('Age ' + AGE[AGE.length - 1 - ps[0].dataIndex], ps.filter(p => p.value > 0).map(p => ({ color: p.color, sq: true, value: F.pct(p.value), name: p.seriesName }))) }),
          xAxis: D.valAxis({ max: 1, interval: 0.25, fmt: v => F.pct(v, 0) }),
          yAxis: D.catAxis(AGE.slice().reverse(), { axisLabel: { color: T.ink, fontSize: 12 } }),
          series: used.map(i => D.bar({ name: CLS_LABEL[CLS[i]], stack: 'm', horizontal: true, color: T.s[i], barMaxWidth: 22, data: ctx.ageCls.map((r, a) => (tot[a] ? r[i] / tot[a] : 0)).reverse() }))
        },
        table: { head: ['Age'].concat(CLS.map(k => CLS_LABEL[k])), rows: ctx.ageCls.map((r, a) => [AGE[a]].concat(r.map(v => F.pct(tot[a] ? v / tot[a] : null)))) }
      };
    }
  });

  D.card({
    tab: 'util', id: 'procs', span: 6, height: 300, title: 'Most costly procedures',
    sub: ctx => { const p = ctx.proc.map((b, i) => [i, b]).sort((x, y) => y[1].cost - x[1].cost)[0]; return p && p[1].cost ? `<b>${clean(PROCS[p[0]])}</b>: ${money(p[1].cost)} over ${F.int(p[1].n)} procedures` : 'No procedures in this selection'; },
    render(ctx) {
      const T = D.T, top = ctx.proc.map((b, i) => [i, b]).filter(x => x[1].cost > 0).sort((x, y) => y[1].cost - x[1].cost).slice(0, 8).reverse();
      return {
        option: {
          grid: D.grid({ top: 4, right: 64 }),
          tooltip: D.tooltip({ trigger: 'item', formatter: p => { const x = top[p.dataIndex]; return D.tip(PROCS[x[0]], [{ color: T.s[0], sq: true, value: money(x[1].cost), name: 'base cost' }, { value: F.int(x[1].n), name: 'procedures' }, { value: F.money0(x[1].cost / x[1].n), name: 'per procedure' }]); } }),
          xAxis: D.valAxis({ fmt: v => '$' + F.axis(v), splitNumber: 3 }),
          yAxis: D.catAxis(top.map(x => clean(PROCS[x[0]])), { axisLabel: { color: T.ink, fontSize: 11.5, width: 230, overflow: 'truncate' } }),
          series: [D.bar({ horizontal: true, color: T.s[0], barMaxWidth: 14, data: top.map(x => x[1].cost), label: D.valueLabel(v => money(v), 'right') })]
        },
        table: { head: ['Procedure', 'Count', 'Base cost', 'Per procedure'], rows: ctx.proc.map((b, i) => [PROCS[i], b]).filter(x => x[1].n).sort((x, y) => y[1].cost - x[1].cost).map(x => [x[0], F.int(x[1].n), F.money2(x[1].cost), F.money2(x[1].cost / x[1].n)]) }
      };
    }
  });

  /* ======================= PATIENTS & READMISSIONS ======================= */
  D.kpis('patients', ctx => {
    const s = ctx.stays, P = X.patients;
    return [
      { hero: true, label: 'Top 10% of patients', value: F.pct(ctx.deciles[0].share), sub: `of claim cost · ${F.int(ctx.deciles[0].n)} of ${F.int(ctx.patients)} patients` },
      { label: '30-day readmission rate', value: s.ok && s.n ? F.pct(s.fb / s.n) : '–', sub: s.ok ? `${F.int(s.fb)} of ${F.int(s.n)} discharges led to a readmission` : 'inpatient stays only', spark: s.byYear.map(b => (b.n >= 10 ? b.fb / b.n : null)) },
      { label: 'Patients readmitted', value: s.ok ? F.int(s.byPt.size) : '–', sub: s.byPt.size ? `${F.num(s.re / s.byPt.size, 1)} readmissions each on average` : '' },
      { label: 'Deaths (all years)', value: F.int(P.deceased), sub: `${F.pct(P.deceased / P.n, 1)} of ${F.int(P.n)} patients` },
      { label: 'Average age at death', value: F.num(P.avg_age_death, 1), sub: 'years, all deaths' }
    ];
  });

  D.card({
    tab: 'patients', id: 'deciles', span: 6, height: 300, title: 'Claim cost by patient decile',
    sub: ctx => `The costliest 10% of patients account for <b>${F.pct(ctx.deciles[0].share)}</b> of claim cost; the bottom half for ${F.pct(ctx.deciles.slice(5).reduce((s, d) => s + d.share, 0))}`,
    render(ctx) {
      const T = D.T, names = ctx.deciles.map((d, k) => (k === 0 ? 'Top 10%' : `${k * 10 + 1}–${(k + 1) * 10}%`));
      return {
        option: {
          grid: D.grid({ top: 24 }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const d = ctx.deciles[ps[0].dataIndex]; return D.tip(`Patients ranked ${names[ps[0].dataIndex]}`, [{ color: T.s[0], sq: true, value: F.pct(d.share), name: 'of claim cost' }, { value: money(d.cost), name: 'claim cost' }], `${F.int(d.n)} patients`); } }),
          xAxis: D.catAxis(names, { axisLabel: { interval: 0, fontSize: 10.5 } }),
          yAxis: D.valAxis({ fmt: v => F.pct(v, 0) }),
          series: [D.bar({ color: T.s[0], data: ctx.deciles.map((d, k) => ({ value: d.share, label: k < 2 ? D.valueLabel(v => F.pct(v)) : undefined })) })]
        },
        table: { head: ['Patient decile', 'Patients', 'Claim cost', 'Share'], rows: ctx.deciles.map((d, k) => [names[k], F.int(d.n), F.money2(d.cost), F.pct(d.share)]) },
        note: 'Patients ranked by their total claim cost in the selection, costliest first.'
      };
    }
  });

  D.card({
    tab: 'patients', id: 'readm', span: 6, height: 300, title: '30-day readmission rate by year',
    sub: ctx => { const s = ctx.stays; if (!s.ok) return 'Choose all classes or Inpatient to see readmissions'; const ys = s.byYear.map((b, k) => [ctx.years[k], b]).filter(x => x[1].n >= 10).sort((p, q) => q[1].fb / q[1].n - p[1].fb / p[1].n);
      return ys.length ? `Peaked at <b>${F.pct(ys[0][1].fb / ys[0][1].n)}</b> in ${Y[ys[0][0]]}; lowest <b>${F.pct(ys[ys.length - 1][1].fb / ys[ys.length - 1][1].n)}</b> in ${Y[ys[ys.length - 1][0]]}` : 'Too few inpatient stays in this selection'; },
    render(ctx) {
      const T = D.T, s = ctx.stays, data = s.byYear.map(b => (b.n >= 10 ? b.fb / b.n : null)), max = Math.max(...data.filter(v => v != null));
      return {
        option: {
          grid: D.grid({ top: 24 }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const b = s.byYear[ps[0].dataIndex]; return D.tip(Y[ctx.years[ps[0].dataIndex]], [{ color: T.critical, sq: true, value: b.n ? F.pct(b.fb / b.n) : '–', name: 'of discharges readmitted ≤ 30 days' }], `${F.int(b.fb)} of ${F.int(b.n)} discharges`); } }),
          xAxis: D.catAxis(ctx.years.map(y => Y[y])), yAxis: D.valAxis({ fmt: v => F.pct(v, 0), min: 0 }),
          series: [D.bar({ color: T.critical, data: data.map(v => ({ value: v, label: v === max ? D.valueLabel(x => F.pct(x)) : undefined })) })]
        },
        table: { head: ['Discharge year', 'Discharges', 'Readmissions', 'Rate'], rows: s.byYear.map((b, k) => [Y[ctx.years[k]], F.int(b.n), F.int(b.fb), b.n ? F.pct(b.fb / b.n) : '–']) },
        note: 'Rate = discharges followed by a new inpatient admission within 30 days ÷ discharges, by discharge year. Years with fewer than 10 discharges are hidden.'
      };
    }
  });

  D.card({
    tab: 'patients', id: 'readmpt', span: 6, height: 300, title: 'Readmissions are concentrated in few patients',
    sub: ctx => { const v = Array.from(ctx.stays.byPt.values()).sort((p, q) => q - p), s = v.reduce((p, q) => p + q, 0);
      return s ? `<b>${F.int(v.length)}</b> patients account for all ${F.int(s)} readmissions; the top 10 for <b>${F.pct(v.slice(0, 10).reduce((p, q) => p + q, 0) / s, 0)}</b>` : 'No readmissions in this selection'; },
    render(ctx) {
      const T = D.T, v = Array.from(ctx.stays.byPt.entries()).sort((p, q) => q[1] - p[1]), s = v.reduce((p, q) => p + q[1], 0), top = v.slice(0, 10);
      let cum = 0; const cumS = top.map(x => (cum += x[1]) / s);
      return {
        option: {
          grid: D.grid({ top: 24 }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => { const k = ps[0].dataIndex; return D.tip(`Patient ${k + 1} of the top 10`, [{ color: T.critical, sq: true, value: F.int(top[k][1]), name: 'readmissions' }, { value: F.pct(cumS[k]), name: 'cumulative share of readmissions' }]); } }),
          xAxis: D.catAxis(top.map((x, k) => '#' + (k + 1))), yAxis: D.valAxis(),
          series: [D.bar({ color: T.critical, data: top.map(x => x[1]), label: D.valueLabel(F.int) })]
        },
        table: { head: ['Rank', 'Readmissions', 'Cumulative share'], rows: v.map((x, k) => [String(k + 1), F.int(x[1]), F.pct(v.slice(0, k + 1).reduce((p, q) => p + q[1], 0) / s)]) },
        note: 'Patients are anonymous and ranked by number of 30-day readmissions.'
      };
    }
  });

  D.card({
    tab: 'patients', id: 'deaths', span: 6, height: 300, title: 'Deaths per year',
    sub: ctx => { const d = X.patients.deaths_by_year.filter(x => x[0] >= X.years[ctx.st.from] && x[0] <= X.years[ctx.st.to]); const s = d.reduce((p, q) => p + q[1], 0);
      return `<b>${F.int(s)}</b> patients died in ${range(ctx.st)} · average age at death ${F.num(X.patients.avg_age_death, 1)} (all years)`; },
    render(ctx) {
      const T = D.T, d = X.patients.deaths_by_year.filter(x => x[0] >= X.years[ctx.st.from] && x[0] <= X.years[ctx.st.to]);
      return {
        option: {
          grid: D.grid({ top: 24 }),
          tooltip: D.tooltip({ axisPointer: { type: 'shadow' }, formatter: ps => D.tip(String(d[ps[0].dataIndex][0]), [{ color: T.s[0], sq: true, value: F.int(ps[0].value), name: 'deaths' }]) }),
          xAxis: D.catAxis(d.map(x => String(x[0]))), yAxis: D.valAxis({ minInterval: 1 }),
          series: [D.bar({ color: T.s[0], data: d.map(x => x[1]) })]
        },
        table: { head: ['Year', 'Deaths'], rows: d.map(x => [String(x[0]), F.int(x[1])]) },
        note: 'Patient-level: only the year filter applies here.'
      };
    }
  });

  D.start();
})();
