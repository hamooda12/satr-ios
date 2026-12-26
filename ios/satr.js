// Satr for Safari on iPhone. build_ios.py puts the word lists in front of this file and calls start().
// words() does what the font's build.py does, rules() what Rules.java does. Change them together.

const FROM = "ٱىیېةہھۃکڪگڤپٮں", TO = "اييي" + "هههه" + "ككك" + "فببن";
const FOLD = Object.fromEntries([...FROM].map((c, i) => [c, TO[i]]));
const PREFIXES = "و ف ب ك ل ال وال فال بال كال هال عال وبال لل ولل فلل وب فب ول فل وك فك".split(" ");
const ENDINGS = "هما ها هم هن ه كم كن كو ك نا ني ي".split(" ");
const SEPS = ".\\-_*,/~\u00b7\u2022";

const lines = text => text.split("\n").map(l => l.trim()).filter(l => l && l[0] !== "#");
const bare = entry => entry.replace(/[+*~=]/g, "");

/** Is this one word a swear word? The same answer as shaping it with Satr.ttf. */
function words(lists) {
  const latin = latinWords(lines(lists.latin));

  const arabizi = new Map();  // true: only the whole word counts
  const once = w => w.replace(/([a-z0-9])\1+/g, "$1");
  for (const e of lines(lists.arabizi)) {
    const w = once(bare(e));
    arabizi.set(w, e.endsWith("=") && arabizi.get(w) !== false);
  }
  const LEET = { "@": "a", "!": "i", "0": "o", "$": "s" };
  const known = w => {
    for (let n = 3; n <= w.length; n++) {
      const whole = arabizi.get(w.slice(0, n));
      if (whole === false || whole && n === w.length) return true;
    }
    return false;
  };
  const isArabizi = word => word.split(/[^a-z0-9@!$]+/).some(part => {
    if (!/[@!0$]/.test(part)) return known(once(part));
    const clear = p => once(p.replace(/[@!0$]/g, c => LEET[c]));
    return known(clear(part)) || known(clear(part.replace(/^[@!$]+|[@!$]+$/g, "")));  // "kos!" is "kosi" or "kos"
  });
  const split = new RegExp(`(?<![\\p{L}\\d])[a-z\\d@!$](?:[${SEPS}][a-z\\d@!$]){3,}`, "gu");

  const arabic = arabicWords(lines(lists.arabic), lines(lists.real));

  return word => {
    if (/[\u0600-\u06ff\ufb50-\ufefc]/.test(word) && arabic(word)) return true;
    if (!/[a-z\u00c0-\u024f\u1e00-\u1eff\uff21-\uff5a]/i.test(word)) return false;
    const w = word.normalize("NFKD").replace(/\p{M}/gu, "").toLowerCase().replace(/[øđıł]/g, c => "odil"["øđıł".indexOf(c)]);
    return latin(w) || isArabizi(w) || (w.match(split) ?? []).some(s => isArabizi(s.replace(new RegExp(`[${SEPS}]`, "g"), "")));
  };
}

function latinWords(entries) {
  const LEET = { a: "@4", e: "3", i: "1!|", l: "1|", o: "0", s: "$" };
  const LONG = { a: "*", b: "8", e: "*", g: "69", i: "*", o: "*", s: "5", t: "7+", u: "*v" };
  const start = "(?<!\\p{Script=Latin})", stop = "(?!\\p{Script=Latin})", EDGE = `[!${SEPS.replace("*", "")}]+`, EDGES = new RegExp(`^${EDGE}|${EDGE}$`, "g");
  const all = new Map(entries.map(e => [bare(e), { twist: e[0] === "+", inside: e.endsWith("*"), alone: e.endsWith("~") }]));
  for (const [w, e] of [...all]) if (e.alone && !w.endsWith("s")) all.set(w + "s", { ...all.get(w + "s"), alone: !all.get(w + "s")?.inside });  // plurals

  // Plain letters, as nearly every word is: look them up without doubled letters, then compare how often each letter stands there.
  const shape = w => {
    const times = [];
    let key = "";
    for (const c of w) c === key.at(-1) ? times[times.length - 1]++ : (key += c, times.push(1));
    return [key, times];
  };
  const shapes = new Map();
  let longest = 0;
  for (const [w, e] of all) {
    const [key, times] = shape(w);
    if (!shapes.has(key)) shapes.set(key, []);
    shapes.get(key).push({ ...e, times });
    longest = Math.max(longest, key.length);
  }
  const plain = word => {
    const [key, have] = shape(word);
    for (let at = 0; at < key.length; at++) for (let end = at + 1; end <= Math.min(key.length, at + longest); end++)
      for (const { times, twist, inside, alone } of shapes.get(key.slice(at, end)) ?? [])
        if ((inside || at === 0) && (!alone || end === key.length) && times.every((n, i) => have[at + i] >= n
            && (have[at + i] <= (twist ? 5 * n : n) || inside && i === 0 || !alone && i === times.length - 1))) return true;
    return false;
  };

  let pattern;
  const OTHER = new RegExp(`[^a-z\\d@$!|+${SEPS}]+`);
  return word => word.split(OTHER).some(part => {
    const core = part.replace(EDGES, "");
    return /^[a-z]*$/.test(core) ? plain(core) : /[a-z]/.test(core) && (pattern ??= twisted()).test(part);
  });

  function twisted() {
    const free = [], bound = [];
    for (const [w, { twist, inside, alone }] of all) {
      const sets = [...w].map(c => c + (LEET[c] ?? "") + (w.length > 3 ? LONG[c] ?? "" : ""));
      const number = sets.every(s => /[\d+$*]/.test(s)) ? `(?![\\d+$${SEPS}]{${w.length}})` : "";  // 80085
      const letters = sets.map(s => `[${s}]` + (twist ? "{1,5}" : "")), end = alone ? stop : "";
      (inside ? free : bound).push(number + letters.join("") + end);
      if (!twist) continue;
      if (w.length > 3) bound.push(number + letters.join(`[${SEPS}]?`) + end);
      else bound.push(number + letters.join(`[${SEPS.slice(1)}]?`) + end, number + letters.join("\\.") + end);  // "cu.m" is a unit
    }
    return new RegExp(`${free.join("|")}|${start}(?:${bound.join("|")})`, "u");
  }
}

function arabicWords(entries, real) {
  const OPEN = 1, CLOSED = 2, EXACT = 3, STAR = 4;

  /** What one written letter counts as: nothing for harakat and kashida, a space for anything that is not Arabic. */
  const fold = remember(x => /[\p{Mn}\p{Cf}\u0640]/u.test(x) ? "" : x === "*" ? x : [...x.normalize("NFKD")].filter(c => !/\p{Mn}/u.test(c))
    .map(c => /[\u0600-\u06ff]/.test(c) && /\p{Lo}/u.test(c) ? FOLD[c] ?? c : " ").join(""));

  /** The letters of a text that count, and next to them the same letters as they were written. */
  function read(text) {
    let to = "", raw = "";
    for (const x of text) for (const c of fold(x)) {
      if (c === to.at(-1) && c !== "ل" && c !== "*") continue;  // stretched. Not ل: للوطي is the prefix ل plus لوطي
      to += c;
      raw += x;
    }
    return [to, raw];
  }

  const list = new Map();
  for (const e of entries) {
    const w = read(bare(e))[0], kind = e.endsWith("~") ? CLOSED : e.endsWith("=") ? EXACT : OPEN;
    list.set(w, Math.min(kind, list.get(w) ?? EXACT));
  }
  const long = [...list].filter(([w]) => w.length > 3);
  // Places where a listed word is only a part of an ordinary word, for each of the font's four lookups. In each, the first that fits decides.
  const ordinary = { [OPEN]: [], [CLOSED]: [], [EXACT]: [], [STAR]: [] };
  for (const e of real.sort()) {
    const [r, written] = read(bare(e));
    for (let k = 0; k < r.length; k++) for (let end = k + 2; end <= r.length; end++) {
      const kind = list.get(r.slice(k, end));
      if (!kind) continue;
      const place = { r, written, k, open: kind === OPEN, whole: e.endsWith("=") && end === r.length && kind !== EXACT };
      ordinary[kind].push(place);
      if (end - k > 3) ordinary[STAR].push(place);
    }
  }

  const isOrdinary = (lookup, to, raw, at, ending) => {
    for (const { r, written, k, open, whole } of ordinary[lookup]) {
      const from = at - k, end = from + r.length;
      if (from < 0 || !to.startsWith(r, from)) continue;
      if ([...written].some((c, i) => "ىئ".includes(c) && raw[from + i] !== c)) continue;
      return !(whole && end < to.length && (open || end >= ending));  // بكس is a carton, بكسك is not
    }
    return false;
  };

  function check(to, raw) {
    const starts = new Set([0]);
    for (const from of to.length > 2 && to.startsWith("يا") ? [0, 2] : [0]) {
      starts.add(from);
      for (const p of PREFIXES) if (to.startsWith(p, from) && !/[أإآ]/.test(raw.slice(from, from + p.length))) starts.add(from + p.length);
    }
    let ending = to.length;
    for (const e of ENDINGS) if (to.endsWith(e)) ending = Math.min(ending, to.length - e.length);
    const fits = (kind, end) => kind === OPEN || end === to.length || kind === CLOSED && end >= ending;
    for (const at of starts) {
      for (let end = at + 2; end <= to.length; end++) {
        const w = to.slice(at, end);
        if (list.has(w) && fits(list.get(w), end) && !(isOrdinary(list.get(w), to, raw, at, ending)
            && (w.length < 4 || isOrdinary(STAR, to, raw, at, ending)))) return true;
      }
      if (to.includes("*") && long.some(([w, kind]) => fits(kind, at + w.length) && to[at] === w[0] && to[at + w.length - 1] === w.at(-1)
          && [...w].every((c, i) => to[at + i] === c || to[at + i] === "*"))) return true;  // ق**ة
    }
    return false;
  }

  const letter = "[\\p{Lo}\\p{Mn}]", one = `\\p{Lo}\\p{Mn}*`;
  const split = new RegExp(`(?<!${letter})(?:${PREFIXES.join("|")}|يا)?(?:${one}(?:\\*${one})+|${one}(?:[${SEPS}\u060c]${one}){2,})(?!${letter})`, "gu"), SEP = new RegExp(`[${SEPS}\u060c]`, "g");
  return word => {
    for (const s of word.match(split) ?? []) {  // written letter by letter, so the word may begin and end at any of them
      const [w] = read(s.replace(SEP, "")), least = s.includes("*") ? 2 : 3;  // "ك.س" can be initials
      for (let at = 0; at < w.length; at++) for (let end = at + least; end <= w.length; end++) if (list.has(w.slice(at, end))) return true;
    }
    const plain = word.replaceAll("*", " ");  // *كلمة*
    return (plain === word ? [word] : [plain, word]).some(text => {
      const [to, raw] = read(text);
      let at = 0;
      return to.split(" ").some(part => {
        const from = at;
        at += part.length + 1;
        return part.length > 1 && check(part, raw.slice(from, from + part.length));
      });
    });
  };
}

/** What needs more than one word: phrases, mild insults in strict mode, and the user's own words. Returns [from, to] pairs. */
function rules(list, strict, own) {
  const PRE = [...PREFIXES, "يا", "يال"], END = [...ENDINGS, "هكي"];
  const TOKEN = /[\p{L}\p{M}\p{N}\p{Cf}\u0640]+/gu;
  const GAP = /^(?:[^\S\r\n\v\f\u2028\u2029]{1,3}|[_\-.'’!*@$+/])$/;
  const byFirst = new Map(), starts = new Set(), innocent = new Set();

  const letter = remember(x => x.normalize("NFKD").toLowerCase().replace(/[^\p{L}\p{Nd}]|\u0640/gu, "").replace(/[\u0600-\u06ff]/g, c => FOLD[c] ?? c));
  const plain = word => {
    let out = "";
    for (const x of word) out += letter(x);
    return out.replace(/(\P{Nd})\1{3,}/gu, "$1$1$1");
  };

  /** The word itself, with stretched letters cut to one, without a prefix, and if loose without a pronoun ending. */
  function forms(word, first, loose) {
    const all = new Set([word]);
    if (/(.)\1/.test(word)) all.add(word.replace(/(\p{L})\1\1/gu, "$1$1"))
      .add(word.replace(/(\p{L})\1\1/gu, "$1").replace(/([\u0600-\u0643\u0645-\u06ff])\1{1,2}/g, "$1"));
    if (word < "\u0600") return all;
    for (const w of [...all]) for (const p of PRE) {
      if (!w.startsWith(p) || w.length <= p.length + 1 || !first && "وف".includes(p[0])) continue;
      all.add(w.slice(p.length));
      if (p.endsWith("ا")) all.add(w.slice(p.length - 1));  // يابن is يا ابن
    }
    if (loose) for (const w of [...all]) for (const e of END) if (w.endsWith(e) && w.length > e.length + 1) all.add(w.slice(0, -e.length));
    return all;
  }

  function add(phrase) {
    for (const w of phrase[0].keys()) if (w) byFirst.has(w) ? byFirst.get(w).push(phrase) : byFirst.set(w, [phrase]);
    if (phrase.length > 1 && phrase[0].has("يا"))  // often written as one word: يافاشل, يابن
      add([new Map([...phrase[1]].map(([w, loose]) => [("يا" + w).replaceAll("اا", "ا"), loose])), ...phrase.slice(2)]);
  }

  for (const l of lines(list)) {
    if (l[0] === "?" && !strict) continue;
    const line = l.replace(/^\?\s*/, "");
    if (line[0] === "!" || line.endsWith("*")) {
      for (const w of line.split("/")) (line[0] === "!" ? innocent : starts).add(plain(w));
      continue;
    }
    add(line.split(/\s+/).map(place => {
      const fits = new Map();
      for (const w of place.split("/")) fits.set(plain(w), w.endsWith("~") || !!fits.get(plain(w)));
      return fits;
    }));
  }
  for (const word of own) {
    const phrase = (word.match(TOKEN) ?? []).map(w => new Map([[plain(w), true]]));
    if (new Set(plain(word)).size < 2) continue;  // it would cover almost everything
    add(phrase);
    if (phrase.length === 1) innocent.delete(plain(word));
  }

  /** What can begin with this word. Nearly always nothing, so remember that. */
  const begins = remember(word => {
    const tight = forms(word, true, false), alone = ![...tight].some(f => innocent.has(f));
    const single = alone && [...tight].some(f => { for (let n = 2; n <= f.length; n++) if (starts.has(f.slice(0, n))) return true; });
    const phrases = [];
    for (const f of forms(word, true, true)) for (const p of byFirst.get(f) ?? [])
      if ((p.length > 1 || alone) && (p[0].get(f) || tight.has(f))) phrases.push(p);
    return single || phrases.length ? { single, phrases } : null;
  });

  function follows(word, fits) {
    const tight = forms(word, false, false);
    return [...forms(word, false, true)].some(f => fits.has(f) && (fits.get(f) || tight.has(f)));
  }

  return text => {
    const found = [], all = [];
    for (const m of text.matchAll(TOKEN)) {
      const w = plain(m[0]);
      if (w) all.push([w, m.index, m.index + m[0].length]);
    }
    for (let i = 0; i < all.length; i++) {
      const b = begins(all[i][0]);
      if (!b) continue;
      let end = b.single ? i : -1;
      for (const p of b.phrases) {
        const last = i + p.length - 1;
        if (last > end && last < all.length && p.every((fits, k) => !k
            || GAP.test(text.slice(all[i + k - 1][2], all[i + k][1])) && follows(all[i + k][0], fits))) end = last;
      }
      if (end >= 0) { found.push([all[i][1], all[end][2]]); i = end; }
    }
    return found;
  };
}

function remember(f) {
  let known = new Map();
  return key => {
    let value = known.get(key);
    if (value === undefined) {
      if (known.size > 20000) known = new Map();
      known.set(key, value = f(key));
    }
    return value;
  };
}

/** Start and end of everything to cover in a text, in order and without overlaps. */
function finder(lists, strict, own) {
  // Three or more single characters with spaces between them ("f u c k"), or one plain word.
  const WORD = /(?<!\S)\S(?:[ \u00a0]\S){2,}(?!\S)|\S+/g;
  const isWord = words(lists), isBad = remember(w => isWord(w.replace(/[\p{Cf}\s]+/gu, ""))), phrases = rules(lists.phrases, strict, own);
  return text => {
    const found = phrases(text);
    for (const m of text.matchAll(WORD)) if (isBad(m[0])) found.push([m.index, m.index + m[0].length]);
    found.sort((a, b) => a[0] - b[0]);
    const out = [];
    for (const [from, to] of found) {
      if (out.length && from < out.at(-1)[1]) out.at(-1)[1] = Math.max(out.at(-1)[1], to);
      else out.push([from, to]);
    }
    return out;
  };
}

/**
 * Covers the words on this page, and in whatever the page adds later. It never changes the page's own content.
 * prepare: makes the finder, only once there is text to read. Returns a function that takes another one, for new settings.
 */
function start(prepare) {
  if (!globalThis.Highlight) return () => {};  // iOS 17.1 or older
  const SLICE = 8;  // ms of work before the page gets its turn
  const SKIP = new Set(["script", "style", "noscript", "textarea", "title"]);
  const cloth = new Highlight(), drawn = new WeakMap(), boxes = new WeakMap(), queue = [], fresh = [];
  const sheet = new CSSStyleSheet();
  sheet.replaceSync("::highlight(satr){color:#26365e;background-color:#26365e;text-shadow:none}");
  CSS.highlights.set("satr", cloth);
  let find = null, walker = null, waiting = false;

  // Safari must not get a range whose text is hidden, as in a closed menu: it would paint every picture of the page instead, and
  // not the text when that is shown later. So such a range waits until its box has a size, which is before the page is painted.
  const probe = document.createRange();
  const shown = node => {
    probe.selectNodeContents(node);
    return probe.getClientRects().length > 0;
  };
  const again = box => {
    const nodes = boxes.get(box) ?? [];
    for (const node of nodes) if (shown(node)) {
      nodes.delete(node);
      for (const r of drawn.get(node) ?? []) cloth.add(r);
    }
    if (nodes.size) return;
    boxes.delete(box);
    sized.unobserve(box);
    seen.unobserve(box);
  };
  const sized = new ResizeObserver(all => all.forEach(c => { if (c.contentRect.width || c.contentRect.height) again(c.target); }));
  // A hidden word in the middle of a line has no size of its own when it comes back. This one notices it a frame later.
  const seen = new IntersectionObserver(all => all.forEach(c => { if (c.isIntersecting) again(c.target); }), { rootMargin: "50%" });

  function cover(node) {
    for (const r of drawn.get(node) ?? []) cloth.delete(r);
    drawn.delete(node);
    const parent = node.parentElement;
    if (!parent || SKIP.has(parent.localName) || !/\p{L}.|\d\p{L}/u.test(node.data)) return;
    const found = (find ??= prepare())(node.data);  // many frames have no text at all: they never load the lists
    if (!found.length) return;
    const ranges = found.map(([from, to]) => new StaticRange({ startContainer: node, startOffset: from, endContainer: node, endOffset: to }));
    drawn.set(node, ranges);
    fresh.push(node);
    // Safari does not paint highlights on text that cannot be selected (WebKit bug 278455).
    const style = getComputedStyle(parent), set = (name, value) => parent.style.setProperty(name, value, "important");
    if (style.webkitUserSelect === "none") set("-webkit-user-select", "text");
    if (style.webkitTextFillColor !== style.color) {  // it would be drawn over the bar, so let the text have it as its normal colour
      set("color", style.webkitTextFillColor);
      set("-webkit-text-fill-color", "currentcolor");
    }
  }

  // Asking whether text is shown makes Safari lay out the page, so ask for all new words together.
  function place() {
    for (const node of fresh.splice(0)) {
      if (!node.isConnected || !drawn.has(node)) continue;
      if (shown(node)) {
        for (const r of drawn.get(node)) cloth.add(r);
        continue;
      }
      let box = node.parentElement, display;
      while (/^(inline|contents)$/.test(display = getComputedStyle(box).display) && box.parentElement) box = box.parentElement;  // these have no size
      if (!boxes.has(box)) boxes.set(box, new Set());
      boxes.get(box).add(node);
      sized.observe(box);
      if (display === "none") seen.observe(box);
    }
  }

  function work() {
    waiting = false;
    if (!document.adoptedStyleSheets.includes(sheet)) document.adoptedStyleSheets.push(sheet);  // some pages replace the list
    const end = performance.now() + SLICE;
    for (let n = 1; walker || queue.length; n++) {
      if (!walker) {
        const root = queue.shift();
        if (!root.isConnected) continue;  // already gone again
        if (root.nodeType === Node.TEXT_NODE) cover(root);
        else if (root.nodeType === Node.ELEMENT_NODE) walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
      } else if (walker.nextNode()) cover(walker.currentNode);
      else walker = null;
      if (n % 16 === 0 && performance.now() > end) {
        waiting = true;
        setTimeout(work);
        break;
      }
    }
    place();
  }

  new MutationObserver(changes => {
    let gone = false;
    for (const c of changes) {
      if (c.type === "characterData") queue.push(c.target);
      else queue.push(...c.addedNodes);
      gone ||= c.removedNodes.length > 0;
    }
    if (gone) for (const r of cloth) if (!r.startContainer.isConnected) cloth.delete(r);
    if (!waiting) work();  // before the page is painted, so new words do not flash
  }).observe(document, { childList: true, subtree: true, characterData: true });
  if (document.documentElement) queue.push(document.documentElement);
  work();

  return next => {
    prepare = next;
    find = null;
    if (document.documentElement) queue.push(document.documentElement);
    if (!waiting) work();
  };
}
