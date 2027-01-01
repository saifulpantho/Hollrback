// Built by Saiful Pantho
// The Word book page: words to spell right and pairs to write, saved at once.
(function () {
  "use strict";

  // The two lists as the program last sent them.
  var st = { spell: [], pairs: [] };

  // Make one element with a class and text, using createElement and textContent only.
  function el(tag, cls, text) {
    var node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text !== undefined) node.textContent = text;
    return node;
  }

  // Remove every child of one element.
  function clearNode(node) { while (node.firstChild) node.removeChild(node.firstChild); }

  // Send both lists to the program, which saves them at once.
  function save() {
    // Saving before the list arrives would replace the whole file.
    if (!loaded) { toast("Your words are still loading. Try again."); post("words|list"); return; }
    post("words|save|" + JSON.stringify({ spell: st.spell, pairs: st.pairs }));
  }
  var loaded = false;

  // Show the card of one tab and mark its button.
  function showTab(name) {
    var btns = document.querySelectorAll("#wtabs button");
    for (var i = 0; i < btns.length; i++) btns[i].classList.toggle("on", btns[i].dataset.wtab === name);
    document.getElementById("w-spell").hidden = name !== "spell";
    document.getElementById("w-say").hidden = name !== "say";
  }

  // Draw the word chips; each chip has a remove button.
  function renderChips() {
    var box = document.getElementById("w-chips");
    clearNode(box);
    st.spell.forEach(function (word, i) {
      var chip = el("span", "chip", word), x = el("button", "", "\u00d7");
      x.setAttribute("aria-label", "Remove " + word);
      x.addEventListener("click", function () { st.spell.splice(i, 1); renderChips(); save(); });
      chip.appendChild(x);
      box.appendChild(chip);
    });
  }

  // Draw the pair rows; the text is kept as typed and saved when a box is left.
  function renderPairs() {
    var box = document.getElementById("w-pairs");
    clearNode(box);
    st.pairs.forEach(function (pair, i) {
      var row = el("div", "pair"), from = el("input"), to = el("input"), x = el("button", "x", "\u2715");
      from.type = to.type = "text";
      from.value = pair.from; to.value = pair.to;
      from.setAttribute("aria-label", "When I say"); to.setAttribute("aria-label", "Write"); x.setAttribute("aria-label", "Remove pair");
      from.addEventListener("input", function () { pair.from = from.value; });
      to.addEventListener("input", function () { pair.to = to.value; });
      from.addEventListener("change", save); to.addEventListener("change", save);
      x.addEventListener("click", function () { st.pairs.splice(i, 1); renderPairs(); save(); });
      row.appendChild(from); row.appendChild(el("span", "arrow", "\u2192")); row.appendChild(to); row.appendChild(x);
      box.appendChild(row);
    });
  }

  // Build the Spell it right card: the add box and the word chips.
  function buildSpellCard() {
    var card = el("div", "card"), row = el("div", "hist-bar"), input = el("input"), add = el("button", "btn", "Add");
    card.id = "w-spell";
    card.appendChild(el("h2", "", "Spell it right"));
    card.appendChild(el("p", "sub", "Names and words that should always be spelled exactly like this."));
    input.type = "text"; input.placeholder = "Add a word, like Local AI Engine"; input.setAttribute("aria-label", "New word");
    // Add the typed word when it is not empty, then save.
    add.addEventListener("click", function () {
      var v = input.value.trim();
      if (!v) { toast("Type a word first."); return; }
      if (!loaded) { save(); return; }
      st.spell.push(v); input.value = ""; renderChips(); save();
    });
    input.addEventListener("keydown", function (e) { if (e.key === "Enter") add.click(); });
    row.appendChild(input); row.appendChild(add);
    card.appendChild(row);
    card.appendChild(el("div", "chips")).id = "w-chips";
    return card;
  }

  // Build the When I say, write card: the heading row, the pair rows and the add button.
  function buildPairCard() {
    var card = el("div", "card"), head = el("div", "pair pair-head"), addBtn = el("button", "btn ghost small add-pair", "+ Add a pair");
    card.id = "w-say";
    card.hidden = true;
    card.appendChild(el("h2", "", "When I say, write"));
    card.appendChild(el("p", "sub", "When the left side is heard, Hollrback writes the right side instead."));
    head.appendChild(el("span", "", "When I say")); head.appendChild(el("span")); head.appendChild(el("span", "", "Write")); head.appendChild(el("span"));
    card.appendChild(head);
    card.appendChild(el("div")).id = "w-pairs";
    // Add an empty pair; the program skips it until both sides have text.
    addBtn.addEventListener("click", function () { st.pairs.push({ from: "", to: "" }); renderPairs(); });
    card.appendChild(addBtn);
    return card;
  }

  // Build the Word book page once: heading, tabs and both cards.
  function buildPage() {
    var sec = document.getElementById("words"), tabs = el("div", "tabs"), seg = el("div", "seg");
    if (!sec) return;
    clearNode(sec);
    sec.appendChild(el("div", "head")).appendChild(el("h1", "", "My words"));
    sec.lastChild.appendChild(el("p", "", "Teach Hollrback the names and phrases you use."));
    seg.id = "wtabs";
    // Each tab button shows its own card.
    [["spell", "Spell it right"], ["say", "When I say, write"]].forEach(function (t) {
      var b = el("button", "", t[1]);
      b.dataset.wtab = t[0];
      b.addEventListener("click", function () { showTab(t[0]); });
      seg.appendChild(b);
    });
    tabs.appendChild(seg);
    sec.appendChild(tabs);
    sec.appendChild(buildSpellCard());
    sec.appendChild(buildPairCard());
    showTab("spell");
  }

  // Take the lists from the program when they arrive and draw them.
  function onMessage(e) {
    var data = e.data;
    if (!data || data.type !== "words") return;
    loaded = true;
    st.spell = Array.isArray(data.spell) ? data.spell : [];
    st.pairs = Array.isArray(data.pairs) ? data.pairs : [];
    renderChips(); renderPairs();
  }

  // Ask for the lists each time the Word book side button is clicked.
  document.addEventListener("click", function (e) {
    var btn = e.target && e.target.closest ? e.target.closest("button.nav") : null;
    if (btn && btn.dataset.p === "words") post("words|list");
  });

  // Listen for the program's replies.
  if (window.chrome && window.chrome.webview) window.chrome.webview.addEventListener("message", onMessage);

  // Build the page now, or once the document has loaded.
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", buildPage);
  else buildPage();
})();
