# Satr (ستر)

[العربية](README.md)

An Android app that covers swear words in Arabic, Arabizi (`a7a`, `kosomak`) and English with black bars, in most apps.
It is for parents who want to protect a child, and for teens who don't want to see these words themselves.

<img src="docs/bars.png" width="500" alt="Swear words covered in Arabic, Arabizi and English text">

**This is an early test version.** It works on a POCO phone with HyperOS 3. Other phones have not been tried.

## Privacy

Satr uses Android's Accessibility permission to read the text on the screen. That is a powerful permission, so:

- The app has [no permissions](AndroidManifest.xml) besides that one. Without internet permission it cannot send your text anywhere.
- It saves nothing. The test results it shows are app names and numbers, and they are gone when the app stops.
- All of the code is here to check.

## Install

Needs Android 13 or newer.

1. Download `Satr.apk` from [Releases](https://github.com/mustafahasan06/satr/releases) and open it on the phone.
2. Open Satr, tap **Accessibility settings** and turn Satr on.
3. If Android says "Restricted setting", tap **App info** in Satr, allow restricted settings (in the ⋮ menu or at the bottom
   of the page), then do step 2 again.
4. On Xiaomi, Redmi and POCO, also turn on Autostart and set Battery saver to "No restrictions" in **App info**.

## What it can't do

- It can't cover text inside pictures and videos, or anything spoken.
- A word can show for a moment before its bar appears.
- It covers a whole text box when an app does not say where its letters are.
- There is no parent PIN yet, so anyone holding the phone can turn it off.
- Insults that are also everyday words, such as كلب and حمار, are not covered.
- It does not work on iPhone, where apps cannot read or cover other apps.

## Change the words

The words live in [satr-font](https://github.com/mustafahasan06/satr-font/blob/main/README.en.md). Satr looks each word up in that font, so both share one list.

## Build

Needs Python 3.11 and a JDK, both or newer (JDK 21 for the tests). For now it builds on Windows only.
It does not need the Android SDK. The first build downloads about 220 MB of open-source tools to `tools`.

```sh
python build_apk.py
mvn test
```

The first build also makes your own signing key in the folder `.satr` in your home folder. Android refuses an update signed with
another key, so your own build cannot replace the released app without uninstalling it first.

## Credits

The app is under the [MIT licence](LICENSE). The font inside it has its own licences:
see [credits](licenses/credits.txt).
