// Built by Saiful Pantho
// All page behaviour: clicks, changes, theme and messages from the program.

// Send one plain string to the program, and do nothing when there is no program.
function post(text) { if (window.chrome && window.chrome.webview) window.chrome.webview.postMessage(text); }

// Show one page section, mark its side bar button, and open the settings submenu only on settings.
function showPage(name) {
  var pages = document.querySelectorAll("section.page");
  for (var i = 0; i < pages.length; i++) pages[i].classList.toggle("on", pages[i].id === name);
  var navs = document.querySelectorAll("button.nav");
  for (var j = 0; j < navs.length; j++) navs[j].classList.toggle("on", navs[j].dataset.p === name);
  document.getElementById("subnav").classList.toggle("open", name === "settings");
}

// Show one settings group and mark the matching buttons in the side bar and in the tabs.
function showTab(name) {
  var sets = [document.getElementById("subnav"), document.getElementById("stabs")];
  for (var i = 0; i < sets.length; i++) {
    var list = sets[i].querySelectorAll("button");
    for (var j = 0; j < list.length; j++) list[j].classList.toggle("on", list[j].dataset.t === name);
  }
}

// Show only the panel of the chosen settings group.
function showPanels(name) {
  document.getElementById("s-general").hidden = name !== "general";
  document.getElementById("s-aikeys").hidden = name !== "aikeys";
}

// Turn the dark look on or off, mark the theme button, and remember the choice when asked.
function setTheme(mode, remember) {
  document.body.classList.toggle("dark", mode === "dark");
    post("theme|" + mode); // The window's title bar follows the theme.
  var list = document.querySelectorAll(".mode button");
  for (var i = 0; i < list.length; i++) list[i].classList.toggle("on", list[i].dataset.m === mode);
  if (remember) localStorage.setItem("theme", mode);
}

// The look the page starts with: dark, unless light was picked.
setTheme(localStorage.getItem("theme") === "light" ? "light" : "dark", false);

// One timer for the toast, cleared and restarted by every new message.
var toastTimer = 0;
function toast(text) {
  var box = document.getElementById("toast");
  box.textContent = text; box.classList.add("show");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(function () { box.classList.remove("show"); }, 1800);
}

// Fill every control from the settings the program sent.
function applyState(settings) {
  var groups = document.querySelectorAll("[data-key]");
  for (var i = 0; i < groups.length; i++) {
    var g = groups[i], value = settings[g.dataset.key];
    if (value === undefined || value === null) continue;
    var list = g.querySelectorAll("button[data-value]");
    for (var j = 0; j < list.length; j++) list[j].classList.toggle("on", list[j].dataset.value === String(value));
    if (g.type === "checkbox") g.checked = String(value) === "1"; // A switch carries the key itself.
    if (g.tagName === "SELECT") g.value = String(value); // So does a drop down.
  }
}

// Put the History reset button back to rest and hide its warning.
function calmReset(button) {
  button.textContent = "Reset to default";
  document.getElementById("resetwarn").hidden = true;
}

// History reset deletes old dictations, so the first press only warns and the second press resets.
function confirmReset(button, click) {
  if (button.textContent !== "Sure?") {
    button.textContent = "Sure?";
    document.getElementById("resetwarn").hidden = false;
    button.focus();
    return false;
  }
  if (click.detail > 1) return false; // A double click does not count as the second press.
  calmReset(button);
  return true;
}

// Leaving the History reset button cancels the question.
var historyReset = document.querySelector('[data-reset="history"]');
if (historyReset) historyReset.addEventListener("blur", function () { calmReset(historyReset); });

// One click listener for the whole page.
document.addEventListener("click", function (e) {
  var t = e.target && e.target.closest ? e.target.closest("button") : null;
  if (!t) return;
  if (t.dataset.p) { showPage(t.dataset.p); return; } // Side bar page buttons.
  if (t.dataset.t) { showPage("settings"); showTab(t.dataset.t); showPanels(t.dataset.t); return; } // Settings group buttons.
  if (t.dataset.m) { setTheme(t.dataset.m, true); return; } // Light and dark buttons.
  if (t.dataset.reset) { // Reset buttons on the cards; only History asks a second time.
    if (t.dataset.reset !== "history" || confirmReset(t, e)) post("reset|" + t.dataset.reset);
    return;
  }
  if (t.hasAttribute("data-find")) { post("find"); return; } // Bring the floating button back.
  if (t.hasAttribute("data-remove")) { post("remove|" + (document.getElementById("wipe").checked ? "1" : "0")); return; } // Remove Hollrback.
  if (t.hasAttribute("data-site")) { post("site"); return; } // The website on the About card.
  if (t.hasAttribute("data-update")) { showUpdate("Checking...", false); post("update"); return; } // Check for updates.
  if (t.hasAttribute("data-installupdate")) { post("installupdate"); return; } // Install the newer version.
  if (t.hasAttribute("data-getupdate")) { post("getupdate"); return; } // Open the download page.
  var group = t.closest("[data-key]"); // Choice buttons inside a group with a settings key.
  if (!t.dataset.value || !group) return;
  var list = group.querySelectorAll("button[data-value]");
  for (var i = 0; i < list.length; i++) list[i].classList.toggle("on", list[i] === t);
  post("set|" + group.dataset.key + "|" + t.dataset.value);
});

// One change listener for the whole page.
document.addEventListener("change", function (e) {
  var el = e.target;
  if (!el || !el.dataset || !el.dataset.key) return;
  if (el.type === "checkbox") post("set|" + el.dataset.key + "|" + (el.checked ? "1" : "0")); // Tick boxes.
  else if (el.tagName === "SELECT") post("set|" + el.dataset.key + "|" + el.value); // Drop down lists.
});

// The update line on the About card: buttons only when there is something newer, Update now first when it can install.
function showUpdate(text, newer, install) {
  document.getElementById("updatetext").textContent = text;
  document.getElementById("installupdate").hidden = !install;
  var page = document.getElementById("getupdate");
  page.hidden = !newer;
  page.classList.toggle("ghost", install === true);
}

// Messages from the program arrive here as an object.
if (window.chrome && window.chrome.webview) window.chrome.webview.addEventListener("message", function (e) {
  var data = e.data;
  if (!data) return;
  if (data.type === "state") {
    applyState(data.settings || {});
    var version = document.getElementById("version");
    if (version && data.version) version.textContent = data.version;
  }
  else if (data.type === "toast") toast(data.text || "");
  else if (data.type === "update") showUpdate(data.text || "", data.newer === true, data.install === true);
  else if (data.type === "open") { var tab = document.querySelector('[data-t="' + data.tab + '"]'); if (tab) tab.click(); } // Jump to a settings group.
});

// Tell the program the page is ready so it sends the settings.
post("ready");