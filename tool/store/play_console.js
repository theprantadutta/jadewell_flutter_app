// Fills the screenshots of every language on Play Console's store listing page.
// Paste into the page through the browser tool; docs/AUTOPILOT.md has the steps.
// Worked on 2026-12-29. If Google changes the page, check the labels used below.
//
// 1. Run this file. It adds a file box labelled "JWBOX pictures".
// 2. Upload every bundle from tool/store/bundle.py into that box, one per call.
// 3. runAll([['es-419', 'es'], ['de-DE', 'de'], ...]), then read LOG and busy.
// It only saves drafts. It never sends anything for review.

window.w = (ms) => new Promise((r) => setTimeout(r, ms));
window.F = {}; // picture name -> File
window.LOG = [];
window.SC = ['01-board', '02-home', '03-hint', '04-daily', '05-collection', '06-leaderboard', '07-cleared', '08-dark'];

document.getElementById('jwbox')?.remove();
const jwbox = document.createElement('input');
Object.assign(jwbox, { type: 'file', multiple: true, id: 'jwbox' });
jwbox.setAttribute('aria-label', 'JWBOX pictures');
jwbox.style.cssText = 'position:fixed;left:70px;bottom:4px;z-index:99999;width:200px';
jwbox.addEventListener('change', async () => {
  for (const f of [...jwbox.files]) {
    const b = await f.arrayBuffer();
    const n = new DataView(b).getUint32(0, true);
    let at = 4 + n;
    for (const [name, size] of JSON.parse(new TextDecoder().decode(b.slice(4, 4 + n)))) {
      F[name] = new File([b.slice(at, at + size)], name, { type: 'image/png' });
      at += size;
    }
  }
});
document.body.appendChild(jwbox);

window.until = async (test, ms) => {
  for (const t = Date.now(); Date.now() - t < ms; await w(300)) {
    try { if (test()) return true; } catch (_) {}
  }
  return false;
};
const buttons = () => [...document.querySelectorAll('button,[role=button]')];
window.langBtn = () =>
  buttons().find((b) => b.offsetParent && / – [a-z]{2}(-[A-Z0-9]+)?\s*(arrow_drop_down)?$/.test(b.innerText.trim().replace(/\n/g, ' ')));
window.go = async (locale) => {
  langBtn().click();
  await w(1200);
  [...document.querySelectorAll('[role=option],[role=menuitem],[role=menuitemradio],material-select-item')]
    .find((x) => x.innerText.includes('– ' + locale))?.click();
  await w(2500);
  return langBtn().innerText.split('\n')[0];
};

// Picture slots in page order: 0 icon, 1 feature graphic, 2 phone, 3 foldable,
// 4 7 inch, 5 10 inch (4 and 5 only once "Tablet assets" is open).
window.libs = () => [...document.querySelectorAll('button')].filter((b) => /Open asset library/.test(b.innerText));
window.slot = (i) => {
  let p = libs()[i];
  for (let q = p; q && [...q.querySelectorAll('button')].filter((b) => /Open asset library/.test(b.innerText)).length <= 1; q = q.parentElement) p = q;
  return p;
};
window.has = (i) => [...slot(i).querySelectorAll('[aria-label^="Remove "]')].map((b) => b.getAttribute('aria-label').slice(7));
window.box = (name) => [...document.querySelectorAll('[role=checkbox]')].find((e) => e.getAttribute('aria-label') === name);
const labelled = (l) => [...document.querySelectorAll('button')].find((b) => b.offsetParent && (b.getAttribute('aria-label') || '').includes(l));
const selected = () => document.querySelectorAll('[role=checkbox][aria-checked=true]').length;

// Gives pictures to the open library, which also attaches them to the open slot.
window.put = (names) => {
  const input = [...document.querySelectorAll('input[type=file]')].find((e) => e.id !== 'jwbox');
  const d = new DataTransfer();
  for (const n of names) d.items.add(F[n]);
  if (names.length > 1) input.multiple = true;
  input.files = d.files;
  input.dispatchEvent(new Event('change', { bubbles: true }));
};
window.clearSlot = async (i) => {
  for (let n = 0; n < 40 && has(i).length; n++) {
    slot(i).querySelector('[aria-label^="Remove "]').click();
    await w(350); // the list is rebuilt after every removal
  }
};

// Eight at once land in random order, so: upload together, empty the slot, tick
// them in order and attach. The bar's first button is Delete: never go by position.
window.fill = async (i, set) => {
  const want = SC.map((s) => `koi-${set}-${s}.png`);
  const done = () => has(i).join() === want.join();
  if (done()) return set + ' ok';
  if (!(await until(() => want.every((n) => F[n]), 900000))) return set + ' FILES MISSING';
  libs()[i].scrollIntoView({ block: 'center' });
  if (!libs()[i].disabled) libs()[i].click();
  if (!(await until(() => box(want[0]) || document.querySelectorAll('input[type=file]').length > 1, 15000))) return set + ' NO LIBRARY';
  await w(1500);
  if (!want.every(box)) {
    await clearSlot(i);
    put(want);
    if (!(await until(() => want.every(box) && has(i).length === 8, 180000))) return set + ' UPLOAD FAILED';
    await w(1500);
  }
  for (let attempt = 0; attempt < 3 && !done(); attempt++) {
    await clearSlot(i);
    await w(800);
    labelled('deselect all')?.click();
    await w(800);
    for (const n of want) {
      await until(() => box(n), 5000);
      box(n)?.click();
      await w(400);
    }
    if (!(await until(() => selected() === 8, 4000))) continue;
    labelled('Attach to listing').click();
    await until(done, 8000);
  }
  return set + (done() ? ' ok' : ' WRONG ORDER');
};

window.saveDraft = async () => {
  const b = () => [...document.querySelectorAll('button')].find((x) => /Save as draft/.test(x.innerText));
  if (b().disabled) return 'nothing to save';
  b().click();
  return (await until(() => b().disabled && /Your changes have been saved/.test(document.body.innerText), 30000)) ? 'saved' : 'SAVE FAILED';
};

// [[Play locale, picture language], ...]. Stops at the first problem.
window.runAll = async (list) => {
  window.busy = true;
  for (const [locale, language] of list) {
    const at = await go(locale);
    if (!at.endsWith(locale)) { LOG.push(locale + ' NOT OPENED: ' + at); break; }
    await w(1000);
    [...document.querySelectorAll('button')].find((b) => /Show content: Tablet assets/.test(b.getAttribute('aria-label') || ''))?.click();
    await w(1500);
    const r = [];
    for (const [i, set] of [[2, 'phone'], [4, 't7'], [5, 't10']]) {
      r.push(await fill(i, `${set}-${language}`));
      if (!r.at(-1).endsWith(' ok')) break;
    }
    r.push(await saveDraft());
    LOG.push(locale + ': ' + r.join(', '));
    if (r.some((x) => /[A-Z]{4}/.test(x))) break;
  }
  window.busy = false;
};
