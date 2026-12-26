"""Build Satr for Safari on iPhone, from the same code: dist/satr.user.js, one file for the free app Userscripts,
and an extension with a page for the settings: dist/app for the iPhone app in ios/app, dist/satr-safari.zip to upload to Apple.

Needs Python 3.11 or newer, nothing else. Run: python build_ios.py    Test: node --test test/ios.test.mjs
"""
import json
import re
import shutil
import struct
import xml.etree.ElementTree as ET
import zipfile
import zlib
from build_apk import DIST, FONT, PARTS, ROOT, tool

VERSION = re.search(r'MARKETING_VERSION: "(.+?)"', (ROOT / "ios/app/project.yml").read_text(encoding="utf-8"))[1]
LISTS = FONT.replace("releases/download", "raw/refs/tags")  # the same version of satr-font as the Android app
PARTS |= {
    "latin": (f"{LISTS}/words.txt", "13725e5403cc4dd06464cde6842b0d5448b023467ab7f2d43477565165899eb0"),
    "arabizi": (f"{LISTS}/words-arabizi.txt", "2b4b98789344867d92b7d1347788fc1913fe1f0dcd9faaeffef46a4a269f904c"),
    "arabic": (f"{LISTS}/words-ar.txt", "fadbb8805a10c0ee35fb0b90bbbec80be3c3cb9d9504265c0473ad4bae1114bc"),
    "real": (f"{LISTS}/real-ar.txt", "f01211ce9183140aac9663a9a23c39a117d5e66f65c72b58ee321c38657f2ed8"),
}

# There is deliberately no GM permission: the script reads the page, so it must not be able to send anything.
HEAD = f"""// ==UserScript==
// @name         Satr ستر
// @description  يستر الكلمات البذيئة في سفاري. Covers swear words in Safari.
// @version      {VERSION}
// @match        *://*/*
// @run-at       document-start
// @inject-into  content
// @grant        none
// ==/UserScript==
// Satr is under the MIT licence. Where the word lists come from: https://github.com/mustafahasan06/satr-font/blob/main/README.en.md#credits

// ---- الإعدادات / Settings ----
const STRICT = false;  // true: يستر أيضًا الشتائم الخفيفة مثل حمار وكلب / also covers mild insults
const OWN = [];        // كلماتك / your own words, for example: ["كلمة", "عبارة من كلمتين"]
"""


# The only permission is to keep the settings on the phone. The page with the settings may not load or send anything.
MANIFEST = {
    "manifest_version": 3, "name": "__MSG_app_name__", "description": "__MSG_about__", "version": VERSION, "default_locale": "en",
    "icons": {str(n): f"icon-{n}.png" for n in (48, 96, 128, 256, 512, 1024)},
    "permissions": ["storage"],
    "content_scripts": [{"matches": ["*://*/*"], "js": ["satr.js"], "run_at": "document_start", "all_frames": True, "match_about_blank": True}],
    "action": {"default_popup": "popup.html"},
    "content_security_policy": {"extension_pages": "default-src 'none'; script-src 'self'; style-src 'self'"},
}
ABOUT = {"en": "Covers swear words in Safari, in Arabic, Arabizi and English.", "ar": "يستر الكلمات البذيئة في سفاري، بالعربية والعربيزي والإنجليزية."}
TEXTS = ("app_name", "strict", "strict_text", "words", "words_text", "word_hint", "word_too_short", "words_note", "covered_word", "add", "delete")


def texts(language, folder):
    """The Android app's own texts, in the form that extensions use."""
    strings = {e.get("name"): "".join(e.itertext()) for e in ET.parse(ROOT / f"res/{folder}/strings.xml").iter("string")}
    return {"about": {"message": ABOUT[language]}, **{name: {"message": strings[name]} for name in TEXTS}}


def icon(size):
    """The Android app's icon as a PNG. It is made of upright rectangles only, so it needs no drawing library."""
    android = "{http://schemas.android.com/apk/res/android}"
    def rgb(color):
        return bytes.fromhex(color[-6:])

    def at(dp):  # Android shows the middle 72 of the 108 dp
        return min(max(round((dp - 18) * size / 72), 0), size)

    stops = [(float(i.get(android + "offset")) * 108, rgb(i.get(android + "color"))) for i in ET.parse(ROOT / "res/drawable/icon_back.xml").iter("item")]
    back = bytearray()
    for x in range(size):
        dp = 18 + (x + .5) * 72 / size
        n = next(i for i in range(1, len(stops)) if dp <= stops[i][0])
        (a, from_), (b, to) = stops[n - 1:n + 1]
        back += bytes(round(p + (q - p) * (dp - a) / (b - a)) for p, q in zip(from_, to))
    rows = [bytearray(back) for _ in range(size)]
    for path in ET.parse(ROOT / "res/drawable/icon_front.xml").iter("path"):
        for x, y, w, h in re.findall(r"M([\d.]+),([\d.]+)h([\d.]+)v([\d.]+)h-[\d.]+z", path.get(android + "pathData")):
            left, right = at(float(x)), at(float(x) + float(w))
            for row in rows[at(float(y)):at(float(y) + float(h))]:
                row[left * 3:right * 3] = rgb(path.get(android + "fillColor")) * (right - left)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">2I5B", size, size, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"".join(b"\0" + row for row in rows), 9)) + chunk(b"IEND", b""))


def main():
    def entries(name):
        lines = (l.strip() for l in tool(name).read_text(encoding="utf-8").splitlines())
        return "\n".join(l for l in lines if l and not l.startswith("#"))

    def source(name):
        return (ROOT / "ios" / name).read_text(encoding="utf-8")

    def script(last):
        return f"(() => {{\nconst LISTS = {lists};\n\n{source('satr.js')}\n{last}\n}})();\n"

    lists = json.dumps({n: entries(n) for n in ("latin", "arabizi", "arabic", "real", "phrases")}, ensure_ascii=False)
    tool("words")  # the font's test words, for test/ios.test.mjs
    DIST.mkdir(exist_ok=True)
    out = DIST / "satr.user.js"
    out.write_text(f"{HEAD}\n{script('start(() => finder(LISTS, STRICT, OWN));')}", encoding="utf-8", newline="\n")
    print(f"saved {out} ({out.stat().st_size // 1024} KB)")

    files = {"manifest.json": json.dumps(MANIFEST, indent=2), "satr.js": script(source("extension.js")),
             **{name: source(name) for name in ("popup.html", "popup.css", "popup.js")},
             **{f"_locales/{l}/messages.json": json.dumps(texts(l, f), ensure_ascii=False, indent=2) for l, f in (("en", "values"), ("ar", "values-ar"))},
             # The word lists and their rules have to travel with these, as in the APK.
             **{name: (ROOT / "licenses" / name).read_text(encoding="utf-8") for name in ("credits.txt", "Childsafe-MIT.txt")},
             **{name: icon(int(size)) for size, name in MANIFEST["icons"].items()}}
    out = DIST / "satr-safari.zip"
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name, content in files.items():
            z.writestr(name, content)
    print(f"saved {out} ({out.stat().st_size // 1024} KB)")

    # What Xcode needs besides ios/app: the same files, and the icon in the form it wants.
    app = DIST / "app"
    shutil.rmtree(app, ignore_errors=True)
    image = {"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    files = {**{f"extension/{name}": content for name, content in files.items()},
             "words.js": "var find = " + script("return finder(LISTS, false, []);"),  # for the window over other apps
             "Assets.xcassets/AppIcon.appiconset/icon.png": files["icon-1024.png"],
             "Assets.xcassets/AppIcon.appiconset/Contents.json": json.dumps({"images": [image], "info": {"author": "xcode", "version": 1}})}
    for name, content in files.items():
        (app / name).parent.mkdir(parents=True, exist_ok=True)
        (app / name).write_bytes(content if isinstance(content, bytes) else content.encode())
    print(f"saved {app}")


if __name__ == "__main__":
    main()
