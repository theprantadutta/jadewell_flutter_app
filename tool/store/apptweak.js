// Collects real Google Play search suggestions from AppTweak's free tool:
// https://www.apptweak.com/en/free-tools/keyword-auto-suggestions
// Paste into the page through the browser tool, then:
//
//   suggest([['us', 'mahjong'], ['jp', '麻雀'], ['kr', '마작']])
//
// Read R (country|word -> suggestions) and LG (what was really searched, and
// how many requests were refused). About 90 seconds a search. Don't shorten the
// pause: one search is 27 to 54 requests and the site then answers HTTP 429,
// which the page shows as "No suggestions".

window.R = {};
window.LG = [];
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const el = (id) => document.getElementById(id);
const set = (e, v) => {
  const proto = e.tagName === 'SELECT' ? HTMLSelectElement.prototype : HTMLInputElement.prototype;
  Object.getOwnPropertyDescriptor(proto, 'value').set.call(e, v);
  e.dispatchEvent(new Event('input', { bubbles: true }));
  e.dispatchEvent(new Event('change', { bubbles: true }));
};
const grab = () =>
  [...document.querySelectorAll('input[type=checkbox]')].map((c) => (c.closest('label') || c.parentElement).innerText.trim()).filter(Boolean);

window.suggest = async (list) => {
  window.doneG = 0;
  // Once, and first: changing the store resets the country a moment later.
  set(el('store'), 'android');
  await wait(6000);
  for (const [country, word] of list) {
    set(el('country'), country);
    await wait(3500);
    const local = [...el('language').options].find((o) => !/english/i.test(o.text));
    if (local && country !== 'us') set(el('language'), local.value);
    await wait(500);
    set(document.querySelector('input[placeholder="Type a keyword"]'), word);
    performance.clearResourceTimings();
    [...document.querySelectorAll('button,input[type=submit]')].find((b) => /^suggest$/i.test((b.innerText || b.value || '').trim())).click();
    await wait(11000);
    const calls = performance.getEntriesByType('resource').filter((r) => /hints\.json/.test(r.name));
    R[country + '|' + word] = [...new Set(grab())];
    LG.push([el('country').value, word, el('store').value, el('language').selectedOptions[0].text,
      R[country + '|' + word].length, calls.filter((r) => r.responseStatus === 429).length + '/' + calls.length + ' refused'].join(' '));
    await wait(75000);
  }
  window.doneG = 1;
};
