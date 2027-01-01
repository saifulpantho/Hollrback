// Built by Saiful Pantho
// The History page: search, copy, correct and delete dictations, and manage the saved corrections.
(function () {
  "use strict";

  // Keeps the search timer and the last list the program sent.
  var st = { timer: 0, items: [], fixes: [], capped: false, shown: 0 };

  // Make one element with a class and text, using createElement and textContent only.
  function el(tag, cls, text) {
    var node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text !== undefined && text !== null) node.textContent = text;
    return node;
  }

  // Remove every child of one element.
  function clearNode(node) {
    while (node.firstChild) node.removeChild(node.firstChild);
  }

  // Ask the program for the list, using the text in the search box.
  function askList() {
    var box = document.getElementById("hist-search");
    post("hist|list|" + (box ? box.value : ""));
  }

  // Make a button that asks "Sure?" on the first click and runs the action on the second.
  function sureButton(label, cls, action) {
    var btn = el("button", cls, label), sure = false;
    btn.addEventListener("click", function () {
      // The first click only asks for confirmation.
      if (!sure) { sure = true; btn.textContent = "Sure?"; return; }
      action();
    });
    // Leaving the button cancels the confirmation.
    btn.addEventListener("blur", function () { sure = false; btn.textContent = label; });
    return btn;
  }

  // Format a date as yyyy-mm-dd in local time.
  function isoDay(d) {
    // Pad a number to two digits.
    function two(n) { return (n < 10 ? "0" : "") + n; }
    return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate());
  }

  // Turn a stamp like 2026-12-31 10:00:00 into Today, Yesterday, or the date.
  function dayLabel(stamp) {
    var day = String(stamp || "").slice(0, 10), now = new Date();
    if (day === isoDay(now)) return "Today";
    if (day === isoDay(new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1))) return "Yesterday";
    return day;
  }

  // Take the hour and minute out of a stamp.
  function clockPart(stamp) {
    return String(stamp || "").slice(11, 16);
  }

  // Build the form under an item for saving a correction.
  function fixForm(item, wrap) {
    var form = el("div", "fixform");
    var area = el("textarea"), note = el("input");
    area.rows = 3;
    area.value = item.after;
    area.setAttribute("aria-label", "The correct text");
    note.type = "text";
    note.placeholder = "Note (optional)";
    note.setAttribute("aria-label", "Note");
    var row = el("div", "hist-bar");
    var save = el("button", "btn small", "Save");
    var cancel = el("button", "btn ghost small", "Cancel");
    // Save sends the correction, then asks for the list again.
    save.addEventListener("click", function () {
      var correct = area.value.trim();
      if (!correct) { toast("Type the correct text first."); return; }
      post("hist|fix|" + item.time + "|" + JSON.stringify({ before: item.before, correct: correct, note: note.value.trim() }));
      askList();
    });
    // Cancel removes the form.
    cancel.addEventListener("click", function () { wrap.removeChild(form); });
    row.appendChild(save);
    row.appendChild(cancel);
    form.appendChild(area);
    form.appendChild(note);
    form.appendChild(row);
    return form;
  }

  // Build one history item: time, the cleaned text, the before text and its buttons.
  function itemNode(item) {
    var wrap = el("div", "item");
    var top = el("div", "top");
    var acts = el("span", "acts");
    top.appendChild(el("span", "", clockPart(item.time)));
    // Copy puts the cleaned text on the clipboard.
    var copy = el("button", "btn ghost small", "Copy");
    copy.addEventListener("click", function () { post("hist|copy|" + item.time + "|" + item.before); });
    // Fix opens or closes the correction form under the item.
    var fix = el("button", "btn ghost small", "Fix");
    fix.addEventListener("click", function () {
      var open = wrap.querySelector(".fixform");
      if (open) { wrap.removeChild(open); return; }
      wrap.appendChild(fixForm(item, wrap));
    });
    // Delete needs a second click.
    var del = sureButton("Delete", "btn danger small", function () { post("hist|delete|" + item.time + "|" + item.before); });
    acts.appendChild(copy);
    acts.appendChild(fix);
    acts.appendChild(del);
    top.appendChild(acts);
    // A click on the cleaned text shows what was really said.
    var body = el("div", "hist-text", item.after);
    body.addEventListener("click", function () { wrap.classList.toggle("open"); });
    var before = el("div", "before");
    before.appendChild(el("b", "", "You said: "));
    before.appendChild(document.createTextNode(item.before));
    wrap.appendChild(top);
    wrap.appendChild(body);
    wrap.appendChild(before);
    return wrap;
  }

  // Draw the saved corrections block with its count and a Delete button per correction.
  function renderFixes(fixes) {
    var box = document.getElementById("hist-fixes");
    clearNode(box);
    var details = el("details"), summary = el("summary", "", "Saved fixes (" + fixes.length + ")");
    details.appendChild(summary);
    fixes.forEach(function (f) {
      var row = el("div", "item");
      row.appendChild(el("div", "top", f.time));
      row.appendChild(el("div", "", f.heard + " \u2192 " + f.wrote));
      row.appendChild(el("div", "fix-meta", "Correct: " + f.correct));
      if (f.note) row.appendChild(el("div", "fix-meta", "Note: " + f.note));
      // Delete needs a second click, then asks for the list again.
      row.appendChild(sureButton("Delete", "btn danger small", function () { post("hist|unfix|" + f.id); askList(); }));
      details.appendChild(row);
    });
    box.appendChild(details);
  }

  // Draw the list, the count line and the saved corrections from the program's reply.
  function render(data) {
    st.items = data.items || [];
    st.fixes = data.fixes || [];
    st.capped = !!data.capped;
    st.shown = data.shown || 0;
    var list = document.getElementById("hist-list");
    clearNode(list);
    // Say so when nothing is shown.
    if (!st.items.length) list.appendChild(el("p", "hist-empty", (document.getElementById("hist-search") || {}).value ? "No dictation matches your search." : "Nothing here yet. History is off in private mode (Settings > History)."));
    // Put a day heading wherever the day changes.
    var lastLabel = "";
    st.items.forEach(function (item) {
      var label = dayLabel(item.time);
      if (label !== lastLabel) { list.appendChild(el("div", "day", label)); lastLabel = label; }
      list.appendChild(itemNode(item));
    });
    var count = document.getElementById("hist-count");
    // The list stops at its cap, so older matches are found by searching.
    count.textContent = st.capped ? "Showing the newest " + st.shown + ". Search to find older ones." : "";
    renderFixes(st.fixes);
  }

  // Take the list from the program when it arrives.
  function onMessage(e) {
    var data = e.data;
    if (data && data.type === "history") render(data);
  }

  // Build the whole History page once, replacing its placeholder content.
  function buildPage() {
    var sec = document.getElementById("history");
    if (!sec) return;
    clearNode(sec);
    var head = el("div", "head");
    head.appendChild(el("h1", "", "History"));
    head.appendChild(el("p", "", "Everything you've said, newest first. Click one to see what you actually said."));
    sec.appendChild(head);
    // The search box and the Delete all button.
    var card = el("div", "card hist-bar");
    var search = el("input");
    search.type = "search";
    search.id = "hist-search";
    search.placeholder = "Search your dictations\u2026";
    search.setAttribute("aria-label", "Search your dictations");
    // Wait until typing stops, then ask for the list once.
    search.addEventListener("input", function () {
      clearTimeout(st.timer);
      st.timer = setTimeout(askList, 300);
    });
    card.appendChild(search);
    card.appendChild(clearButton());
    sec.appendChild(card);
    sec.appendChild(clearPanel());
    // The line that says how many items are shown.
    var count = el("p", "hist-count", "");
    count.id = "hist-count";
    sec.appendChild(count);
    var list = el("div");
    list.id = "hist-list";
    sec.appendChild(list);
    var fixesBox = el("div");
    fixesBox.id = "hist-fixes";
    sec.appendChild(fixesBox);
  }

  // Ask for the list each time the History side button is clicked.
  document.addEventListener("click", function (e) {
    var btn = e.target && e.target.closest ? e.target.closest("button.nav") : null;
    if (btn && btn.dataset.p === "history") askList();
  });

  // Listen for the program's replies.
  if (window.chrome && window.chrome.webview) window.chrome.webview.addEventListener("message", onMessage);

  // Build the Delete all button, which opens the clear panel below the search row.
  function clearButton() {
    var btn = el("button", "btn danger", "Delete all");
    btn.addEventListener("click", function () {
      var panel = document.getElementById("hist-clear");
      if (panel) panel.hidden = !panel.hidden;
    });
    return btn;
  }

  // Build the Delete all panel: it says the saved corrections stay, with an unticked box to clear them too.
  function clearPanel() {
    var panel = el("div", "fixform hist-clear");
    panel.id = "hist-clear";
    panel.hidden = true;
    var warn = el("p", "", "This deletes all of your dictation history. Your saved corrections are kept, and they are still sent to the AI with each tidy.");
    var label = el("label", "clear-tick");
    var tick = el("input");
    tick.type = "checkbox";
    label.appendChild(tick);
    label.appendChild(document.createTextNode(" Also delete my saved corrections (off unless ticked)"));
    var row = el("div", "hist-bar");
    var go = el("button", "btn danger small", "Delete all history");
    // Delete all sends the choice, then hides the panel.
    go.addEventListener("click", function () {
      post("hist|clear|" + (tick.checked ? "1" : "0"));
      tick.checked = false;
      panel.hidden = true;
    });
    var stop = el("button", "btn ghost small", "Cancel");
    stop.addEventListener("click", function () { tick.checked = false; panel.hidden = true; });
    row.appendChild(go);
    row.appendChild(stop);
    panel.appendChild(warn);
    panel.appendChild(label);
    panel.appendChild(row);
    return panel;
  }

  // Build the page now, or once the document has loaded.
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", buildPage);
  else buildPage();
})();
