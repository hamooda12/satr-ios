# Satr (ستر)

[العربية](README.md)

This is a copy of [Satr by Mustafa Hasan](https://github.com/mustafahasan06/satr) with [the iPhone](#on-iphone-safari-only) added.

An Android app that covers swear words in Arabic, Arabizi and English with a strip of cloth, in most apps.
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

## On iPhone (Safari only)

Covers the words on every site you open in Safari, with the same lists. It sends nothing and does not change the page.
Needs iOS 17.2 or newer. There are two ways; use only one of them.

### The Satr app, with a settings page

The free program [Sideloadly](https://sideloadly.io) installs it from Windows or a Mac with an ordinary Apple Account, without the paid developer program.

1. Get `Satr.ipa`: open the latest successful build on the [Actions](https://github.com/hamooda12/satr-ios/actions/workflows/iphone.yml) page and take `Satr-ipa`, or run `gh run download -R hamooda12/satr-ios -n Satr-ipa`.
2. Connect the iPhone, drop the file on Sideloadly, enter your Apple Account, turn on automatic refresh and press Start. Do not remove the app extensions (PlugIns) in its options: they are all there is to Satr.
3. On the iPhone: Settings › Privacy & Security › Developer Mode. Then Settings › General › VPN & Device Management › your account › Trust.
4. Open the Satr app, tap "Turn on Satr" and follow the two steps on the screen.

Your own words and mild insults: in Safari, open the page menu next to the address and choose Satr.

A free signature lasts 7 days. Sideloadly renews it by itself while the computer and the iPhone are on the same Wi-Fi, and Satr reminds you a day before it ends. Apple allows three such apps on a phone.

This way has been tested in Safari on an iOS 26 simulator, in Arabic and English, and not on a real iPhone yet.

### A window over every app (trial, from iOS 27)

The Satr app has a button "Open the window". Once you allow it, Satr captures the screen, reads it on the phone with Apple's text recognition, and shows it in a floating window with the words covered. It stores and sends nothing.

An iPhone lets an app draw over another one only in a window like this. A captured screen has the window in it too, so when the screen has changed and is still again, the window folds for a moment, captures what is under it, and opens again with the carpet where the word is. Satr first tests whether your phone allows this. If not, the window shows the text next to it. Your own words do not work in it yet, and it has not been tested on a real iPhone.

### One file with the Userscripts app, nothing to renew

1. Install the free app [Userscripts](https://apps.apple.com/app/userscripts/id1463298887) from the App Store and open it once.
2. On a computer run `python build_ios.py`, then put `dist/satr.user.js` in a folder on iCloud Drive (on icloud.com, for example). Choose that folder in the Userscripts app, and set it to "Keep Downloaded" in the Files app.
3. Turn Userscripts on in Safari's extension settings and allow it on all websites.
4. Open any site, open Userscripts from the page menu once so that it reads the new file, then reload the page.

To cover mild insults or add your own words, change the lines `STRICT` and `OWN` at the top of the file. This way has been tested on a real iPhone.

### Its limits

It does not cover what you type in ordinary text boxes, a word split between two elements of the page, or text inside a shadow DOM. There is no parent PIN: anyone can turn it off in Settings.

## What it can't do

- It can't cover text inside pictures and videos, or anything spoken.
- A word can show for a moment before its strip appears.
- It covers a whole text box when an app does not say where its letters are.
- A strip can appear in an empty place when another page with a swear word lies behind the one you see.
- The PIN makes it hard to turn Satr off, not impossible: safe mode or a computer gets around it. It works best together with a good talk.
- Nobody can recover the PIN. If you forget it, start the phone in safe mode, remove Satr and install it again.
- No list has every swear word. If one is missing, or an ordinary word is covered, please [report it](https://github.com/mustafahasan06/satr/issues).
- On iPhone it covers the words where they are in Safari only. For other apps there is [a window, as a trial](#a-window-over-every-app-trial-from-ios-27).

## Change the words

The words live in [satr-font](https://github.com/mustafahasan06/satr-font/blob/main/README.en.md). Satr looks each word up in that font, so both share one list.
Phrases and mild insults are in the file `phrases.txt` of the same project.

## Build

Needs Python 3.11 and a JDK, both or newer (JDK 21 for the tests). For now it builds on Windows only.
It does not need the Android SDK. The first build downloads about 220 MB of open-source tools to `tools`.

```sh
python build_apk.py
mvn test

python build_ios.py
node --test test/ios.test.mjs
```

The tests save a picture of every screen in `build/screens`.

The iPhone app needs Xcode, so GitHub builds it on every push (`.github/workflows/iphone.yml`) and tries it in Safari on a simulator. It tries the reading and the window on a drawn screen, because a simulator cannot capture its own. It needs Xcode 27. On a Mac: `python3 build_ios.py`, then `xcodegen generate` in `ios/app`.
`dist/satr-safari.zip` is the extension alone, for [Apple's packager](https://developer.apple.com/documentation/safariservices/packaging-and-distributing-safari-web-extensions-with-app-store-connect) in the paid program.

The first build also makes your own signing key in the folder `.satr` in your home folder. Android refuses an update signed with
another key, so your own build cannot replace the released app without uninstalling it first.

## Credits

The app is under the [MIT licence](LICENSE). The fonts inside it have their own licences:
see [credits](licenses/credits.txt).
