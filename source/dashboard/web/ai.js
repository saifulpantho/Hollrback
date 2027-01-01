// Built by Saiful Pantho
// AI and keys page: builds the panel inside #s-aikeys and talks to the program with post().
(function () {
  // The panel this script fills.
  var host = document.getElementById("s-aikeys");
  // The latest settings from the program, the test results and the tests still running.
  var state = { provider: "", backup: "", backupModel: "", skip: "0", speech: {}, services: [], presets: [] }, results = {}, testing = {};
  // Model name lists the program sent, the ids already asked for, and the model boxes with their id getters.
  var models = {}, asked = {}, pickers = [];
  // Service rows by id and the controls the page reads later.
  var keyRows = {}, ui = {};
  // Make an element with a class and text, set with textContent so outside text is never parsed as HTML.
  function make(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; }
  // Make a button with a label, a class and a click handler.
  function btn(label, cls, fn) { var b = make("button", cls, label); b.type = "button"; b.addEventListener("click", fn); return b; }
  // Make a text box, or a password box when asked.
  function field(ph, type) { var i = make("input", "fld"); i.type = type || "text"; i.placeholder = ph; return i; }
  // Make a row with a title, an optional hint and a control on the right.
  function row(title, hint, control) {
    var r = make("div", "row"), t = make("div", "t");
    t.appendChild(make("b", "", title));
    if (hint) t.appendChild(make("small", "", hint));
    r.appendChild(t); r.appendChild(control);
    return r;
  }
  // Make a card heading with a reset link that sends ai|reset|KEY (marked data-aireset, not data-reset).
  function heading(text, key) {
    var h = make("h2", "", text), b = btn("Reset to default", "reset", function () { post("ai|reset|" + key); });
    b.dataset.aireset = key;
    h.appendChild(b);
    return h;
  }
  // True when a model belongs in this list: listening models under Listening, text models under Tidying.
  function fits(name, id, kind) {
    var hears = /transcribe|whisper|voxtral/i.test(name);
    if (kind === "tidy") return !hears && !/tts|embed|image|dall|moderation|rerank/i.test(name);
    return id === "speech" ? !/^gemma-/i.test(name) : hears;
  }
  // Make one line of an open model list.
  function line(label, cls, act) { return btn(label, "pick-item" + cls, act); }
  // Close a model list.
  function shut(p) { p.panel.hidden = true; p.open.setAttribute("aria-expanded", "false"); }
  // Save the chosen model and close the list.
  function choose(p, name) {
    shut(p); p.open.focus();
    if (name === p.current) return;
    p.current = name; fill(p); p.onChange(name);
  }
  // Show the saved model on the box and, when open, the models that match the search.
  function fill(p) {
    var id = p.getId(), all = models[id] || [];
    var list = all.filter(function (n) { return fits(n, id, p.kind); });
    // A server that names its speech models differently still gets to choose.
    if (p.kind === "listen" && !list.length) list = all;
    if (p.current && list.indexOf(p.current) < 0) list = [p.current].concat(list);
    // A saved model the service no longer lists is marked. Google's listening models are left alone, its list omits some.
    var gone = !!p.current && all.length > 0 && all.indexOf(p.current) < 0 && id !== "speech";
    p.open.textContent = p.current ? p.current + (gone ? " (not available now)" : "") : "Choose a model";
    p.open.title = gone ? "The service does not list this model now. Pick another." : p.current;
    p.open.classList.toggle("gone", gone);
    if (p.panel.hidden) return;
    var typed = p.search.value.trim(), q = typed.toLowerCase();
    var shown = list.filter(function (n) { return n.toLowerCase().indexOf(q) >= 0; });
    p.list.textContent = "";
    shown.forEach(function (n) { p.list.appendChild(line(gone && n === p.current ? n + " (not available now)" : n, n === p.current ? " on" : "", function () { choose(p, n); })); });
    if (!all.length) p.list.appendChild(make("div", "pick-note", "No list from the service yet"));
    else if (!shown.length) p.list.appendChild(make("div", "pick-note", "No model matches"));
    // A name that is not in the list can still be used as typed.
    if (typed && !list.some(function (n) { return n.toLowerCase() === q; })) p.list.appendChild(line("Use “" + typed + "”", " extra", function () { choose(p, typed); }));
    p.list.appendChild(line("Refresh the list", " extra", function () { delete models[id]; delete asked[id]; p.search.focus(); fill(p); askVisible(); }));
  }
  // Ask for the model lists of the drop downs on screen, once each.
  function askVisible() {
    pickers.forEach(function (p) {
      var id = p.getId();
      if (p.wrap.offsetParent === null || !id || models[id] || asked[id]) return;
      asked[id] = true; post("ai|models|" + id);
    });
  }
  // Make a model drop down with a search box in it.
  function picker(getId, kind, onChange) {
    var p = { getId: getId, kind: kind, onChange: onChange, current: "", wrap: make("div", "pick"), panel: make("div", "pick-panel"), search: field("Search models"), list: make("div", "pick-list") };
    p.open = btn("Choose a model", "fld pick-open", function () {
      if (!p.panel.hidden) { shut(p); return; }
      pickers.forEach(shut);
      p.panel.hidden = false; p.open.setAttribute("aria-expanded", "true");
      p.search.value = ""; askVisible(); fill(p); p.search.focus();
    });
    p.open.setAttribute("aria-expanded", "false");
    p.panel.hidden = true;
    p.search.addEventListener("input", function () { fill(p); });
    // Enter takes the first match, the arrows walk the list, Escape closes it.
    p.panel.addEventListener("keydown", function (e) {
      var items = Array.prototype.slice.call(p.list.querySelectorAll("button")), at = items.indexOf(document.activeElement);
      if (e.key === "Escape") { shut(p); p.open.focus(); }
      else if (e.key === "Enter" && document.activeElement === p.search && items.length) { e.preventDefault(); items[0].click(); }
      else if (e.key === "ArrowDown" || e.key === "ArrowUp") {
        e.preventDefault();
        var next = e.key === "ArrowDown" ? at + 1 : at - 1;
        if (next < 0) p.search.focus(); else if (items[next]) items[next].focus();
      }
    });
    // Clicking or tabbing away closes the list.
    document.addEventListener("mousedown", function (e) { if (!p.wrap.contains(e.target)) shut(p); });
    p.wrap.addEventListener("focusout", function (e) { if (e.relatedTarget && !p.wrap.contains(e.relatedTarget)) shut(p); });
    [p.search, p.list].forEach(function (x) { p.panel.appendChild(x); });
    p.wrap.appendChild(p.open); p.wrap.appendChild(p.panel);
    pickers.push(p);
    return p;
  }
  // Put the saved model on a drop down.
  function showModel(p, value) { p.current = value; fill(p); }
  // Find a service in the latest list by its id.
  function serviceById(id) { return state.services.filter(function (s) { return s.id === id; })[0] || null; }
  // The id that listens now; an empty setting means Google.
  function listenId() { return state.speech.service || "google"; }
  // What a service is used for right now.
  function usesOf(s) {
    var uses = [];
    if (s.id === listenId() && s.canListen) uses.push("listening");
    if (s.id === state.provider) uses.push("tidying");
    if (s.id === state.backup) uses.push("backup");
    return uses;
  }
  // Put a shown key out of sight again.
  function hideKey(r) {
    clearTimeout(r.timer);
    r.value.textContent = ""; r.value.hidden = true; r.show.textContent = "Show";
  }
  // Show the key the program sent, for half a minute.
  function gotKey(d) {
    var r = keyRows[d.id];
    if (!r) return;
    hideKey(r);
    r.value.textContent = String(d.key || ""); r.value.hidden = false; r.show.textContent = "Hide";
    r.timer = setTimeout(function () { hideKey(r); }, 30000);
  }
  // Update one service row: its dot, its status line in words, and which controls show.
  function paintRow(r, s) {
    var res = results[s.id], local = /^https?:\/\/(localhost|127\.0\.0\.1)(:|\/|$)/i.test(s.url || "");
    var saved = s.hasKey && !s.env, mask = s.tail ? "••••••••" + s.tail : "••••••••";
    var cls = "dot n", text = "No key";
    if (s.env) { cls = "dot y"; text = "Uses the Windows setting " + s.env; }
    else if (saved) { cls = "dot y"; text = "Key saved " + mask; }
    else if (local) { cls = "dot y"; text = "No key"; }
    if (res) { cls = res.ok ? "dot g" : "dot y"; text = res.text + (saved ? " · " + mask : ""); }
    var uses = usesOf(s);
    if (uses.length) text += " · used for " + uses.join(" and ");
    if (local) text += " · on this PC";
    r.dot.className = cls;
    r.line.textContent = text;
    r.title.textContent = s.name;
    r.key.hidden = r.save.hidden = !r.editing;
    r.show.hidden = !saved;
    r.replace.textContent = r.editing ? "Cancel" : (saved ? "Replace" : "Add key");
    if (!saved) hideKey(r);
  }
  // Make a button that acts only on a second click; the first shows "Sure?".
  function sureBtn(label, act) {
    var armed = false, b = btn(label, "btn ghost small", function () {
      if (!armed) { armed = true; b.textContent = "Sure?"; return; }
      armed = false; b.textContent = label; act();
    });
    b.addEventListener("blur", function () { armed = false; b.textContent = label; });
    return b;
  }
  // Build one service row: dot, name and status, key box, Save, Show, Replace, Test and Remove.
  function makeRow(s) {
    var r = { el: make("div", "key-row"), dot: make("span", "dot"), line: make("small", "key-line"), editing: false };
    var text = make("div", "key-text"), rename = field("Name");
    r.title = make("b", "key-name", s.name);
    r.title.title = "Click to rename";
    // Clicking the name swaps it for a box; leaving the box saves a changed name.
    r.title.addEventListener("click", function () { rename.value = r.title.textContent; rename.hidden = false; r.title.hidden = true; rename.focus(); });
    rename.hidden = true;
    rename.addEventListener("blur", function () {
      var v = rename.value.trim();
      rename.hidden = true; r.title.hidden = false;
      if (v && v !== r.title.textContent) post("ai|rename|" + s.id + "|" + v);
    });
    rename.addEventListener("keydown", function (e) { if (e.key === "Enter") rename.blur(); });
    r.key = field("Paste the key", "password");
    r.value = make("code", "key-value"); r.value.hidden = true;
    [r.title, rename, r.line, r.value].forEach(function (x) { text.appendChild(x); });
    r.save = btn("Save", "btn small", function () {
      var v = r.key.value.trim();
      if (!v) return;
      post("ai|key|" + s.id + "|" + v); r.key.value = ""; r.editing = false; delete results[s.id];
    });
    r.show = btn("Show", "btn ghost small", function () {
      if (r.value.hidden) post("ai|showkey|" + s.id); else hideKey(r);
    });
    r.replace = btn("Replace", "btn ghost small", function () {
      r.editing = !r.editing; r.key.value = ""; paintRow(r, serviceById(s.id) || s);
      if (r.editing) r.key.focus();
    });
    r.test = btn("Test", "btn ghost small", function () {
      if (testing[s.id]) return;
      testing[s.id] = true; r.test.textContent = "Testing…"; post("ai|test|" + s.id);
    });
    var remove = sureBtn("Remove", function () { hideKey(r); delete results[s.id]; post("ai|delete|" + s.id); });
    [r.dot, text, r.key, r.save, r.show, r.replace, r.test, remove].forEach(function (x) { r.el.appendChild(x); });
    return r;
  }
  // Add, refresh and remove service rows so they match the list, those in use first.
  function syncRows() {
    var seen = {};
    state.services.forEach(function (s) {
      seen[s.id] = true;
      if (!keyRows[s.id]) keyRows[s.id] = makeRow(s);
      paintRow(keyRows[s.id], s);
    });
    Object.keys(keyRows).forEach(function (id) { if (!seen[id]) { hideKey(keyRows[id]); delete keyRows[id]; } });
    var used = state.services.filter(function (s) { return usesOf(s).length; });
    var rest = state.services.filter(function (s) { return !usesOf(s).length; });
    ui.keyBody.textContent = "";
    if (!state.services.length) ui.keyBody.appendChild(make("p", "sub", "Nothing added yet. Hollrback needs one to tidy your words. A free Google Gemini key covers listening and tidying."));
    [["In use", used], ["Not in use", rest]].forEach(function (group) {
      if (!group[1].length) return;
      ui.keyBody.appendChild(make("h3", "key-group", group[0]));
      group[1].forEach(function (s) { ui.keyBody.appendChild(keyRows[s.id].el); });
    });
  }
  // Build the Listening card: who listens, its model and the backup model.
  function listenCard() {
    var c = make("div", "card");
    ui.speechModel = picker(function () { return "speech"; }, "listen", function (v) { post("ai|speechmodel|" + v); });
    ui.speechFallback = picker(function () { return "speech"; }, "listen", function (v) { post("ai|speechfallback|" + v); });
    ui.listen = make("select", "fld");
    ui.listen.addEventListener("change", function () { post("ai|service|" + ui.listen.value); state.speech.service = ui.listen.value === "google" ? "" : ui.listen.value; state.speech.serviceModel = ""; render(); });
    ui.other = picker(function () { return state.speech.service || ""; }, "listen", function (v) { post("ai|servicemodel|" + v); });
    c.appendChild(heading("Listening", "listen"));
    c.appendChild(make("p", "sub", "Turns your voice into text in Cloud AI mode"));
    ui.listenRow = c.appendChild(row("Service", "Only services that can listen are shown", ui.listen));
    ui.cannot = c.appendChild(make("p", "sub warn"));
    ui.otherRow = c.appendChild(row("Model", "Turns speech into text", ui.other.wrap));
    ui.geminiRow = c.appendChild(row("Model", "", ui.speechModel.wrap));
    ui.backupListenRow = c.appendChild(row("Backup when busy", "", ui.speechFallback.wrap));
    return c;
  }
  // Show only the listening rows that fit the added services.
  function showListen() {
    var able = state.services.filter(function (s) { return s.canListen; });
    var chosen = serviceById(listenId()), ok = !!chosen && chosen.canListen;
    ui.listenRow.hidden = !able.length;
    ui.cannot.hidden = ok;
    ui.cannot.textContent = !able.length ? "Add a service that can listen, such as Google Gemini, to use Cloud AI."
      : chosen ? "This service can't listen. Choose another under AI and keys." : "Choose a service to listen.";
    ui.geminiRow.hidden = ui.backupListenRow.hidden = !(ok && chosen.id === "google");
    ui.otherRow.hidden = !(ok && chosen.id !== "google");
    // A service other than Google needs its listening model picked before dictation works.
    if (ok && chosen.id !== "google" && !state.speech.serviceModel) { ui.cannot.hidden = false; ui.cannot.textContent = "Pick a listening model below, or dictation will not work."; }
  }
  // Build the Tidying card: service, its model, backup service with its model, and the skip switch.
  function tidyCard() {
    var c = make("div", "card");
    ui.provider = make("select", "fld");
    ui.provider.addEventListener("change", function () { post("ai|provider|" + ui.provider.value); state.provider = ui.provider.value; render(); });
    ui.tidyModel = picker(function () { return ui.provider.value; }, "tidy", function (v) { post("ai|model|" + ui.provider.value + "|" + v); });
    ui.backup = make("select", "fld");
    ui.backup.addEventListener("change", function () { post("ai|backup|" + ui.backup.value); state.backup = ui.backup.value; state.backupModel = ""; render(); });
    ui.backupModel = picker(function () { return ui.backup.value; }, "tidy", function (v) { post("ai|backupmodel|" + v); });
    ui.skip = make("input", "switch"); ui.skip.type = "checkbox";
    ui.skip.addEventListener("change", function () { post("ai|skip|" + (ui.skip.checked ? "1" : "0")); });
    c.appendChild(heading("Tidying", "tidy"));
    c.appendChild(make("p", "sub", "Cleans up what you said"));
    ui.noTidy = c.appendChild(make("p", "sub warn", "No service added yet. Your words are pasted as you said them."));
    ui.providerRow = c.appendChild(row("Service", "", ui.provider));
    ui.modelRow = c.appendChild(row("Model", "", ui.tidyModel.wrap));
    ui.backupRow = c.appendChild(row("Backup AI", "Used if the main one is off or busy", ui.backup));
    ui.backupModelRow = c.appendChild(row("Backup model", "For the same service, pick a different model", ui.backupModel.wrap));
    ui.skipRow = c.appendChild(row("Skip tidying", "Paste exactly what you said, fastest", ui.skip));
    return c;
  }
  // Build the services card: one row per added service, then the add row.
  function servicesCard() {
    var c = make("div", "card"), wrap = make("div", "add-grid"), add;
    // A field of the add form with its caption above it.
    function part(cls, caption, controls) {
      var f = make("div", "add-part " + cls), line = make("div", "add-line");
      f.cap = f.appendChild(make("small", "", caption));
      controls.forEach(function (x) { line.appendChild(x); });
      f.appendChild(line);
      return f;
    }
    c.appendChild(make("h2", "", "Your services"));
    c.appendChild(make("p", "sub", "Keys are kept in Windows Credential Manager on this computer. Click a name to change it."));
    // The same free-plan note the setup walkthrough shows for Google Gemini.
    c.appendChild(make("p", "sub", "Google Gemini's free plan: Google may use what you send to improve its products."));
    ui.keyBody = make("div");
    ui.preset = make("select", "fld"); ui.name = field("Name"); ui.url = field("Address"); ui.addKey = field("Paste key", "password");
    ui.preset.addEventListener("change", showOther);
    add = btn("Add", "btn small", function () {
      var v = ui.preset.value, mine = v === "other" || v === "localpc";
      post("ai|add|" + v + "|" + (mine ? ui.name.value.trim() : "") + "|" + (mine ? ui.url.value.trim() : "") + "|" + ui.can.value + "|" + ui.addKey.value.trim());
      ui.addKey.value = "";
    });
    // What an added service can do; only asked for your own and local services.
    ui.can = make("select", "fld");
    options(ui.can, [["0", "Tidy only"], ["1", "Listen and tidy"]]);
    wrap.appendChild(part("f-service", "Service", [ui.preset]));
    wrap.appendChild(part("f-name", "Name", [ui.name]));
    wrap.appendChild(part("f-can", "What it can do", [ui.can]));
    wrap.appendChild(part("f-url", "Address", [ui.url]));
    ui.keyPart = wrap.appendChild(part("f-key", "Key", [ui.addKey, add]));
    // The offer to add a local model server that was found running.
    ui.found = make("div", "row"); ui.found.hidden = true;
    c.appendChild(ui.keyBody);
    c.appendChild(ui.found);
    c.appendChild(make("h3", "key-group", "Add a service"));
    c.appendChild(wrap);
    return c;
  }
  // Open the AI and keys page at one card with its model list showing.
  function goPick(card, chosen) {
    document.querySelector("[data-t=aikeys]").click();
    setTimeout(function () {
      card.scrollIntoView({ block: "start" });
      var p = chosen();
      if (p && p.wrap.offsetParent && p.panel.hidden) p.open.click();
    }, 0);
  }
  // Put a tile above its small button, so the tiles in both cards line up.
  function column(tile, under) {
    var col = make("div", "pick-col");
    col.appendChild(tile); col.appendChild(under);
    return col;
  }
  // Build the card on General that says which AI writes the words back.
  function writeCard() {
    var c = document.getElementById("writecard");
    c.appendChild(make("h3", "", "How should Hollrback write back?"));
    c.appendChild(make("p", "sub", "Which AI tidies your words."));
    ui.writePicks = c.appendChild(make("div", "presets"));
    ui.writeNote = c.appendChild(make("p", "sub warn"));
    ui.writeAdd = c.appendChild(btn("Add a service", "btn small", function () { document.querySelector("[data-t=aikeys]").click(); }));
    // The listening tiles get the same shape: Cloud AI has a model to pick, Windows has none.
    var box = document.getElementById("listenpick");
    var cloud = box.querySelector("[data-value=cloud]"), win = box.querySelector("[data-value=windows]");
    ui.listenModel = btn("Select model", "btn ghost small", function () {
      goPick(ui.listenCard, function () { return listenId() === "google" ? ui.speechModel : ui.other; });
    });
    var blank = btn("Select model", "btn ghost small blank", function () {});
    blank.disabled = true; blank.setAttribute("aria-hidden", "true");
    box.appendChild(column(cloud, ui.listenModel));
    box.appendChild(column(win, blank));
  }
  // One tile for each added service, saying where it runs, with a button to pick its model.
  function showWrite() {
    ui.writePicks.textContent = "";
    state.services.forEach(function (s) {
      var here = /^https?:\/\/(localhost|127\.0\.0\.1)(:|\/|$)/i.test(s.url || "");
      function use() { if (s.id !== state.provider) { post("ai|provider|" + s.id); state.provider = s.id; render(); } }
      var b = btn("", "preset" + (s.id === state.provider ? " on" : ""), use);
      b.appendChild(window.drawing(make("span", "e"), here ? "💻" : "☁️"));
      b.appendChild(make("b", "", s.name));
      b.appendChild(make("small", "", here ? "On this PC. Your words stay here." : "Cloud. Your words are sent online."));
      var m = btn("Select model", "btn ghost small", function () { use(); goPick(ui.tidyCard, function () { return ui.tidyModel; }); });
      m.title = s.model ? "Now using " + s.model : "No model picked yet";
      ui.writePicks.appendChild(column(b, m));
    });
    var main = serviceById(state.provider);
    ui.writePicks.hidden = !state.services.length;
    ui.writeAdd.hidden = !!state.services.length;
    ui.writeNote.textContent = !state.services.length ? "Nothing added yet. Your words are pasted as you said them."
      : state.skip === "1" ? "Skip tidying is on under AI and keys, so your words are pasted as you said them."
      : main && !main.model ? "No model picked yet for " + main.name + "." : "";
    ui.writeNote.hidden = !ui.writeNote.textContent;
  }
  // Build the whole panel once: the two cards in a grid, then the services card.
  function build() {
    var grid = make("div", "grid g2");
    ui.listenCard = grid.appendChild(listenCard()); ui.tidyCard = grid.appendChild(tidyCard());
    host.appendChild(grid); host.appendChild(servicesCard());
    writeCard();
  }
  // Rebuild a drop down from a list of [value, label] pairs.
  function options(sel, pairs) { sel.textContent = ""; pairs.forEach(function (p) { var o = make("option", "", p[1]); o.value = p[0]; sel.appendChild(o); }); }
  // Turn services into drop down pairs.
  function pairsOf(list) { return list.map(function (s) { return [s.id, s.name]; }); }
  // Show name, address and ability for your own and local services, filled in for a local one.
  function showOther() {
    var v = ui.preset.value, mine = v === "other" || v === "localpc";
    ui.name.hidden = ui.url.hidden = ui.can.hidden = !mine;
    ui.keyPart.cap.textContent = mine ? "Key (leave empty if your server has none)" : "Key";
    if (v === ui.shownPreset) return;
    ui.shownPreset = v;
    var p = state.presets.filter(function (x) { return x.id === v; })[0] || {};
    ui.name.value = v === "localpc" ? p.defaultName : "";
    ui.url.value = v === "localpc" ? p.url : "";
  }
  // Offer the local server the program found.
  function gotLocal(d) {
    var t = make("div", "t");
    t.appendChild(make("b", "", d.name + " is running on this PC"));
    t.appendChild(make("small", "", "Add it to tidy your words without sending them online."));
    ui.found.textContent = "";
    ui.found.appendChild(t);
    ui.found.appendChild(btn("Add it", "btn small", function () { post("ai|add|localpc|" + d.name + "|" + d.url + "|0|"); ui.found.hidden = true; }));
    ui.found.hidden = false;
  }
  // Fill the page from the latest settings, hiding whatever does not apply.
  function render() {
    var list = state.services, main = serviceById(state.provider), spare = serviceById(state.backup);
    var able = list.filter(function (s) { return s.canListen || s.id === listenId(); });
    options(ui.provider, (main ? [] : [["", "Choose one"]]).concat(pairsOf(list)));
    options(ui.listen, (serviceById(listenId()) ? [] : [["", "Choose one"]]).concat(pairsOf(able)));
    options(ui.backup, [["", "None"]].concat(list.map(function (s) { return [s.id, s.id === state.provider ? "Same service" : s.name]; })));
    ui.provider.value = main ? state.provider : "";
    ui.listen.value = serviceById(listenId()) ? listenId() : "";
    ui.backup.value = spare ? state.backup : "";
    if (!ui.presetsDone && state.presets.length) { ui.presetsDone = true; options(ui.preset, state.presets.map(function (p) { return [p.id, p.name]; })); }
    ui.noTidy.hidden = !!list.length;
    ui.providerRow.hidden = ui.modelRow.hidden = ui.skipRow.hidden = !list.length;
    ui.backupRow.hidden = !list.length;
    ui.backupModelRow.hidden = !spare;
    showModel(ui.speechModel, state.speech.model || ""); showModel(ui.speechFallback, state.speech.fallback || "");
    showModel(ui.tidyModel, main ? (main.model || "") : "");
    showModel(ui.backupModel, state.backupModel || (spare && state.backup !== state.provider ? spare.model || "" : ""));
    showModel(ui.other, state.speech.serviceModel || "");
    ui.skip.checked = state.skip === "1";
    showListen();
    showWrite();
    var hear = serviceById(listenId());
    ui.listenModel.title = hear ? "Now listening with " + hear.name : "Add a service that can listen";
    syncRows();
    showOther();
    askVisible();
  }
  // Keep the settings the program sent, then redraw the page.
  function applyAi(d) {
    state = { provider: d.provider || "", backup: d.backup || "", backupModel: d.backupModel || "", skip: d.skip === "1" ? "1" : "0", speech: d.speech || {}, services: d.services || [], presets: d.presets || [] };
    // A list that failed before, perhaps for want of a key, may be asked for again.
    Object.keys(asked).forEach(function (id) { if (!models[id]) delete asked[id]; });
    render();
  }
  // Store the model names for one id and refill every list, or show the error with toast().
  function gotModels(d) {
    if (!d.id) return;
    if (d.error) { toast(String(d.error)); return; }
    models[d.id] = Array.isArray(d.models) ? d.models : [];
    pickers.forEach(fill);
  }
  // Store one test result, show it on its row and let the Test button work again.
  function gotTest(d) {
    var id = String(d.id || ""), ok = d.ok === "1" || d.ok === 1 || d.ok === true, s = serviceById(id);
    testing[id] = false;
    results[id] = ok ? { ok: true, text: "Test passed" } : { ok: false, text: "Test failed" + (d.error ? ": " + d.error : "") };
    if (!keyRows[id]) return;
    keyRows[id].test.textContent = "Test";
    if (s) paintRow(keyRows[id], s);
  }
  // Route the program's messages: settings, model names, test results, the local offer and a shown key.
  function onMessage(e) {
    var d = e.data;
    if (!d || typeof d !== "object") return;
    if (d.type === "ai") applyAi(d);
    else if (d.type === "models") gotModels(d);
    else if (d.type === "test") gotTest(d);
    else if (d.type === "local") gotLocal(d);
    else if (d.type === "keyvalue") gotKey(d);
  }
  // Start: build the panel, listen to the program, then say the page is ready.
  build();
  // Model lists are fetched once this page is on screen (any click may have opened it), not when the dashboard opens.
  document.addEventListener("click", function () { setTimeout(askVisible, 0); });
  if (window.chrome && window.chrome.webview) window.chrome.webview.addEventListener("message", onMessage);
  render();
  post("ai|ready");
})();
