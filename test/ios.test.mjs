// Run build_ios.py first, then: node --test test/ios.test.mjs    The cases are those of the font and of SatrTest.java.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = path => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const { finder, rules } = new Function(`${read("ios/satr.js")}\nreturn { finder, rules };`)();
const lists = { latin: read("tools/words.txt"), arabizi: read("tools/words-arabizi.txt"), arabic: read("tools/words-ar.txt"),
  real: read("tools/real-ar.txt"), phrases: "" };
const find = finder(lists, false, []);
const whole = w => [[0, w.length]];

const cases = read("tools/test.py");
const section = name => cases.split(`${name} = """`)[1].split('"""')[0].trim().split(/\s+/);

test("words of the font's own test", () => {
  const hide = section("HIDE"), show = section("SHOW");
  assert.ok(hide.length > 80 && show.length > 120);
  assert.deepEqual(hide.filter(w => find(w).length !== 1), []);
  assert.deepEqual(show.filter(w => find(w).length), []);
  const prefixed = cases.split("PREFIXED = {")[1].split("}")[0].match(/(?<=")[^"]+(?=":)/g);
  assert.deepEqual(prefixed.filter(w => find(w).length !== 1), []);
});

test("every listed word, in each case style", () => {
  const title = w => w[0].toUpperCase() + w.slice(1);
  const words = [lists.latin, lists.arabizi, lists.arabic].flatMap(l => l.split("\n")).map(l => l.trim())
    .filter(l => l && l[0] !== "#").map(l => l.replace(/[+*~=]/g, ""));
  assert.ok(words.length > 2800);
  assert.deepEqual(words.flatMap(w => [w, w.toUpperCase(), title(w)]).filter(w => find(w).length !== 1), []);
});

test("spaces, invisible characters and harmless text", () => {
  for (const w of ["f u c k", "S H I T", "ك س م ك", "ا ح ا", "ش ر م و ط", "\u200eكس\u200f", "ك\u200bس", "fu\u200dck"]) assert.deepEqual(find(w), whole(w), w);
  for (const w of ["", " ", "a b c", "أ ب ت", "😀", "😀 👍🏽 ❤️", "1 2 3 4", "ص ب ا ح", "I a m", "\u200e"]) assert.deepEqual(find(w), [], w);
  assert.deepEqual(find("you f u c k كس hello"), [[4, 11], [12, 14]]);
});

test("phrases", () => {
  const list = "# note\nابن/بنت كلب/كلاب\nيلعن/انعل ابو~/ام~\nيا كلب\nyel3an abouk\n? حمار~\n? ساف/حقير*\n? عير\n! بعير/العزى\n";
  const covered = (text, strict, own) => {
    const out = text.split("");
    for (const [from, to] of rules(list, strict, own)(text)) out.fill("#", from, to);
    return out.join("");
  };
  const own = ["يا فاشل", "zift", "butt", "god", "10x", "يا ابن الحمار", "sh!t", "you're dumb", "م", "ممم", "!!"];
  for (const [text, want] of [
    ["يا ابن الكلب روح", "يا ######### روح"], ["وابن كلب", "########"], ["إبنُ الكَلْبِ", "#############"], ["#ابن_الكلب", "##########"],
    ["يابن الكلب", "##########"], ["يا كلبببب", "#########"], ["يافاشل", "######"], ["الابن والكلب", "الابن والكلب"],
    ["عندي ابن، كلب، وقطة", "عندي ابن، كلب، وقطة"], ["بنت\nكلب", "بنت\nكلب"], ["but no butt, buttt", "but no ####, #####"],
    ["good goood zifffft", "good ##### #######"], ["100x 10x", "100x ###"], ["يابن الحمار، ياابن الحمار", "###########، ############"],
    ["sh!t", "####"], ["you're dumb", "###########"], ["ابن خالي والكلب", "ابن خالي والكلب"],
    ["ابن. ثم سطر جديد: كلب", "ابن. ثم سطر جديد: كلب"], ["ابن كلبي", "ابن كلبي"], ["الله يلعن ابوكم", "الله ##########"],
    ["بنت كلاب", "########"], ["انعل امك", "########"], ["يا كلب وكلب", "###### وكلب"], ["ياكلب", "#####"],
    ["yel3an abouk ya", "############ ya"], ["الحمار حيوان", "الحمار حيوان"], ["أنت يا فاشلة", "أنت ########"],
    ["أنت يا فاشل", "أنت #######"], ["ya ZIFT", "ya ####"], ["zifta", "zifta"], ["😀 كلب", "😀 كلب"], ["", ""]]) assert.equal(covered(text, false, own), want);
  assert.equal(covered("الحمار حيوان", true, []), "###### حيوان");
  assert.equal(covered("والحقيرين سافلات فاس سا", true, []), "######### ###### فاس سا");
  assert.equal(covered("يا عير البعير والعزى", true, []), "يا ### البعير والعزى");
  assert.equal(covered("يا عير البعير والعزى", true, ["عزي", "العزى"]), "يا ### البعير ######");
  assert.deepEqual(finder({ ...lists, phrases: list }, false, [])("ابن كلب، fuck"), [[0, 7], [9, 13]]);
});
