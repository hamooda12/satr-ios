// The settings of the extension. They stay on the phone; extension.js reads them on every page.
const text = name => chrome.i18n.getMessage(name), $ = id => document.getElementById(id);
const arabic = text("app_name") === "ستر";
document.documentElement.lang = arabic ? "ar" : "en";
document.documentElement.dir = arabic ? "rtl" : "ltr";
for (const e of document.querySelectorAll("[data-text]")) e.textContent = text(e.dataset.text);
$("word").placeholder = $("word").ariaLabel = text("word_hint");

let own = [];

function show() {
  $("own").replaceChildren(...own.map(word => {
    const row = document.createElement("li"), strip = document.createElement("button"), remove = document.createElement("button");
    strip.className = "word";
    strip.textContent = word;
    strip.ariaLabel = text("covered_word");
    strip.onclick = () => { strip.ariaLabel = strip.classList.toggle("open") ? word : text("covered_word"); };
    remove.className = "delete";
    remove.textContent = text("delete");
    remove.onclick = () => save(own.filter(w => w !== word));
    row.append(strip, remove);
    return row;
  }));
}

function save(words) {
  own = words;
  chrome.storage.local.set({ own });
  show();
}

document.querySelector("form").onsubmit = event => {
  event.preventDefault();
  const word = $("word").value.trim().replace(/\s+/g, " ");
  // The same rule as in rules(): with one letter only it would cover almost everything.
  const usable = new Set(word.normalize("NFKD").toLowerCase().replace(/[^\p{L}\p{Nd}]/gu, "")).size > 1;
  $("error").textContent = usable ? "" : text("word_too_short");
  if (!usable) return;
  save([word, ...own.filter(w => w !== word)]);
  $("word").value = "";
};
$("strict").onchange = () => chrome.storage.local.set({ strict: $("strict").checked });

chrome.storage.local.get().then(s => {
  $("strict").checked = !!s.strict;
  own = s.own ?? [];
  show();
});
