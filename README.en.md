# Satr (ستر)

[العربية](README.md)

An Android app that covers swear words in Arabic, Arabizi (`a7a`, `kosomak`) and English with a strip of cloth, in most apps.
It is for parents who want to protect a child, and for teens who don't want to see these words themselves.
Satr means a curtain: covering what should not be seen.

<img src="docs/screens-en.png" alt="Screens of Satr: welcome, home, my words, and the lock with the parent PIN">

<img src="docs/bars.png" width="500" alt="Swear words covered in Arabic, Arabizi and English text">

**This is a test version.** It works on a POCO phone with HyperOS 3. Other phones have not been tried.

## What it does

- Covers only the word and leaves the rest of the text readable. It knows the Arabic dialects from Morocco to the Gulf.
- **For your child's phone:** a parent PIN protects the settings, and also appears when someone tries to turn Satr off or remove it.
- **For your own phone:** a wait of your choice before it turns off (10 minutes, an hour or a day), so you can change your mind.
- **My words:** add any word or phrase you want covered.
- **Mild insults:** an extra option that covers words such as حمار (donkey) and كلب (dog), even when they are meant normally.
- Sends a notification when the phone has stopped it.

## Privacy

Satr uses Android's Accessibility permission to read the text on the screen. That is a powerful permission, so:

- The app has [no internet permission](AndroidManifest.xml), so it cannot send your text anywhere. It only asks to send notifications and to run after a restart.
- It never saves your texts. It keeps only your settings, your own words and today's number of covered words, on the phone.
- All of the code is here to check.

## Install

Needs Android 13 or newer.

1. Download `Satr.apk` from [Releases](https://github.com/mustafahasan06/satr/releases) and open it on the phone.
2. Open Satr and follow the steps. It asks you to turn it on in the accessibility settings.
3. If Android says "Restricted setting", tap **Open App info** in Satr, allow restricted settings (in the ⋮ menu or at the bottom
   of the page), then go back and turn it on. This may be needed again after an update.
4. On Xiaomi, Redmi and POCO, also turn on Autostart and set Battery saver to "No restrictions".

## What it can't do

- It can't cover text inside pictures and videos, or anything spoken.
- A word can show for a moment before its strip appears.
- It covers a whole text box when an app does not say where its letters are.
- A strip can appear in an empty place when another page with a swear word lies behind the one you see.
- The PIN makes it hard to turn Satr off, not impossible: safe mode or a computer gets around it. It works best together with a good talk.
- Nobody can recover the PIN. If you forget it, start the phone in safe mode, remove Satr and install it again.
- No list has every swear word. If one is missing, or an ordinary word is covered, please [report it](https://github.com/mustafahasan06/satr/issues).
- It does not work on iPhone, where apps cannot read or cover other apps.

## Change the words

The words live in [satr-font](https://github.com/mustafahasan06/satr-font/blob/main/README.en.md). Satr looks each word up in that font, so both share one list.
Phrases and mild insults are in the file `phrases.txt` of the same project.

## Build

Needs Python 3.11 and a JDK, both or newer (JDK 21 for the tests). For now it builds on Windows only.
It does not need the Android SDK. The first build downloads about 220 MB of open-source tools to `tools`.

```sh
python build_apk.py
mvn test
```

The tests save a picture of every screen in `build/screens`.

The first build also makes your own signing key in the folder `.satr` in your home folder. Android refuses an update signed with
another key, so your own build cannot replace the released app without uninstalling it first.

## Credits

The app is under the [MIT licence](LICENSE). The fonts inside it have their own licences:
see [credits](licenses/credits.txt).
