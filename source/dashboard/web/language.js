// Built by Saiful Pantho
// The Language section: the searchable pickers, the other languages and how mixed speech is written.
(function () {
  var variants = ["English (American)", "English (British)", "English (Australian)", "English (Canadian)"];
  var others = ("Afrikaans,Albanian,Amharic,Arabic,Bengali,Bulgarian,Catalan,Chinese,Croatian,Czech,Danish,Dutch,Estonian,Filipino,Finnish,French,German,Greek,Gujarati,Hebrew,Hindi,Hungarian,Icelandic,Indonesian,Irish,Italian,Japanese,Kannada,Korean,Latvian,Lithuanian,Malay,Marathi,Nepali,Norwegian,Persian,Polish,Portuguese,Punjabi,Romanian,Russian,Serbian,Slovak,Slovenian,Spanish,Swahili,Swedish,Tamil,Telugu,Thai,Turkish,Ukrainian,Urdu,Vietnamese,Welsh").split(",");
  var lang = { main: variants[0], others: [], writing: "own" }, adding = false;

  function $(id) { return document.getElementById(id); }
  function english(name) { return name.indexOf("English") === 0; }

  // The names a picker offers: the main one leaves out itself, the other leaves out what is already chosen.
  function offered(id) {
    var taken = id === "mainpick" ? [lang.main] : lang.others.concat(lang.main);
    var hasEnglish = id === "addpick" && taken.some(english);
    return variants.concat(others).filter(function (n) { return taken.indexOf(n) < 0 && !(hasEnglish && english(n)); });
  }

  // Fill a picker's list with what matches the search, and offer to add what is not listed.
  function fill(id) {
    var box = $(id), q = box.querySelector("input").value.trim(), list = box.querySelector(".picklist");
    list.textContent = "";
    var names = offered(id).filter(function (n) { return n.toLowerCase().indexOf(q.toLowerCase()) >= 0; });
    var typed = !names.length && q;
    (typed ? [q] : names).forEach(function (name) {
      var b = document.createElement("button");
      b.type = "button"; b.textContent = typed ? 'Add "' + name + '"' : name; b.dataset.name = name;
      list.appendChild(b);
    });
  }

  // Open or close one picker; only one is open at a time.
  function open(id, on) {
    ["mainpick", "addpick"].forEach(function (p) {
      var box = $(p), show = on && p === id;
      box.querySelector(".pickbox").hidden = !show;
      box.querySelector(".pickfield").setAttribute("aria-expanded", show ? "true" : "false");
      if (show) { var input = box.querySelector("input"); input.value = ""; fill(p); input.focus(); }
    });
  }

  // Put the saved choice on the page.
  function render() {
    $("mainpick").querySelector(".pickfield span").textContent = lang.main;
    $("addpick").querySelector(".pickfield span").textContent = "Choose a language";
    $("otherbox").hidden = !lang.others.length;
    var chips = $("chips"); chips.textContent = "";
    lang.others.forEach(function (name) {
      var b = document.createElement("button");
      b.type = "button"; b.className = "btn ghost small"; b.textContent = name + " ×";
      // The chip's own marker: app.js treats anything marked data-remove as Remove Hollrback.
      b.setAttribute("aria-label", "Remove " + name); b.dataset.droplang = name;
      chips.appendChild(b);
    });
    var extra = lang.others.length > 0 || adding;
    $("showadd").hidden = extra; $("addline").hidden = !extra;
    // The three ways of writing matter only with a second language or a main one that is not English.
    $("modes").hidden = !lang.others.length && english(lang.main);
    var bangla = lang.others.indexOf("Bengali") >= 0 || lang.main === "Bengali";
    var samples = { own: bangla ? "আমি meeting টা Thursday তে করতে চাই" : "Each language in its own letters",
      latin: bangla ? "Ami meeting ta Thursday te korte chai" : "Spoken words, spelled with English letters",
      translate: bangla && english(lang.main) ? "I want to hold the meeting on Thursday." : "Whatever you speak comes out in " + lang.main };
    document.querySelectorAll(".mode-pick").forEach(function (b) {
      var mode = b.dataset.writing;
      b.querySelector("small").textContent = samples[mode];
      if (mode === "translate") b.querySelector("b").textContent = "Translate to " + lang.main;
      b.setAttribute("aria-pressed", mode === lang.writing ? "true" : "false");
    });
    var windows = document.querySelector('#listenpick [data-value="windows"]');
    $("winlang").hidden = !(windows && windows.classList.contains("on"));
    $("sum-lang").textContent = [lang.main].concat(lang.others).join(", ");
  }

  // Clicks inside the section.
  $("langcard").addEventListener("click", function (e) {
    var t = e.target.closest ? e.target.closest("button") : null;
    if (!t) return;
    var box = t.closest(".picker");
    if (t.classList.contains("pickfield")) open(box.id, box.querySelector(".pickbox").hidden);
    else if (t.dataset.name) { post("lang|" + (box.id === "mainpick" ? "main" : "add") + "|" + t.dataset.name); adding = false; open("", false); }
    // A language chip takes that language off the list.
    else if (t.dataset.droplang) post("lang|del|" + t.dataset.droplang);
    else if (t.id === "showadd") { adding = true; render(); open("addpick", true); }
    else if (t.id === "langreset") { adding = false; post("lang|reset"); }
    else if (t.dataset.writing) post("lang|writing|" + t.dataset.writing);
  });
  // Typing searches; Enter takes the first match, Escape closes.
  ["mainpick", "addpick"].forEach(function (id) {
    var input = $(id).querySelector("input");
    input.addEventListener("input", function () { fill(id); });
    input.addEventListener("keydown", function (e) {
      if (e.key === "Escape") open("", false);
      if (e.key === "Enter") { var first = $(id).querySelector(".picklist button"); if (first) first.click(); }
    });
  });

  // Fresh values from the program; the Windows note also follows the listening choice.
  if (window.chrome && window.chrome.webview) window.chrome.webview.addEventListener("message", function (e) {
    if (e.data && e.data.type === "state" && e.data.language) { lang = e.data.language; render(); }
  });
  document.getElementById("listenpick").addEventListener("click", function () { setTimeout(render, 0); });
  render();
})();
