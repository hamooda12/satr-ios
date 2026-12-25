// The end of satr.js in the extension: start at once with the usual words, then follow the settings from popup.js.
const change = start(() => finder(LISTS, false, []));
const settings = async always => {
  const { strict = false, own = [] } = await chrome.storage.local.get();
  if (always || strict || own.length) change(() => finder(LISTS, strict, own));
};
settings(false);
chrome.storage.onChanged.addListener(() => settings(true));
