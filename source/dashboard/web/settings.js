// Built by Saiful Pantho
// The General settings: sections that open and close, what each one says while closed, and the talk key.
(function () {
  var box = document.getElementById("s-general"), keyName = "Right Ctrl";

  // The chosen button or option of one setting, as the words shown on it.
  function chosen(key) {
    var g = box.querySelector('[data-key="' + key + '"]');
    if (!g) return "";
    if (g.tagName === "SELECT") return g.selectedOptions.length ? g.selectedOptions[0].textContent : "";
    if (g.type === "checkbox") return g.checked ? "1" : "0";
    var b = g.querySelector("button.on b") || g.querySelector("button.on");
    return b ? b.textContent : "";
  }

  // Write the line under each section heading, so the current choices show while it is closed.
  function summarize() {
    function put(id, text) { var el = document.getElementById(id); if (el) el.textContent = text; }
    var writer = document.querySelector("#writecard .preset.on b");
    put("sum-listen", chosen("Dictation") + (writer ? " · " + writer.textContent : ""));
    put("sum-talk", (chosen("Trigger") === "Tap once" ? "Tap " : "Hold ") + keyName + " · " + (chosen("ShowButton") === "1" ? chosen("ButtonSize") + " badge" : "Badge hidden"));
    put("sum-history", chosen("SaveHistory") === "1" ? "Saving history · " + chosen("KeepDays") : "Not saving history");
    put("sum-about", "Version " + document.getElementById("version").textContent);
    put("sum-remove", "Uninstall, with or without your data");
  }

  // Show or hide the row of talk keys.
  function keyRow(open) {
    document.getElementById("keypick").hidden = !open;
    document.getElementById("keychange").setAttribute("aria-expanded", open ? "true" : "false");
    document.querySelector("[data-capture]").textContent = "Press my own key";
  }

  // Open or close a section, and handle the talk key buttons; other clicks only refresh the summaries.
  box.addEventListener("click", function (e) {
    var t = e.target && e.target.closest ? e.target.closest("button") : null;
    if (!t) return;
    if (t.classList.contains("fold-head")) t.setAttribute("aria-expanded", t.parentNode.classList.toggle("open") ? "true" : "false");
    else if (t.id === "keychange") keyRow(document.getElementById("keypick").hidden);
    else if (t.hasAttribute("data-capture")) { t.textContent = "Press any key now, or Esc"; post("keycap"); }
    setTimeout(summarize, 0);
  });
  box.addEventListener("change", function () { setTimeout(summarize, 0); });

  // The program's messages: the talk key's name, the end of "press a key", and fresh values for the summaries.
  if (window.chrome && window.chrome.webview) window.chrome.webview.addEventListener("message", function (e) {
    var d = e.data;
    if (!d) return;
    if (d.type === "state" && d.talkKeyName) {
      keyName = d.talkKeyName;
      document.getElementById("keychange").textContent = keyName + " · Change";
      keyRow(false);
    }
    else if (d.type === "keycap") keyRow(true);
    setTimeout(summarize, 0);
  });
  summarize();
})();
