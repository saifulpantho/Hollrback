// Built by Saiful Pantho
// Home page: voice rank, holler of the week, weekly tiles, time saved, bookshelf, secret badges and habits.
// Drawings and badge names come from art.js.
(function () {
  "use strict";

  // The section this page writes into and the side bar button that opens it.
  var root = document.getElementById("home");
  var navButton = document.querySelector('button.nav[data-p="home"]');

  // What the last message said, and what the user has picked or opened.
  var data = null, pickedRank = null, pickedBook = null, howOpen = false, spin = Math.floor(Math.random() * 9);

  // True after a click that opens the saved-time panel or changes its ideas, so its bars and cards move once.
  var mathMoves = false;

  // The voice ranks: name, colour, soft background, words needed and the line in the speech bubble.
  var ranks = [
    ["Whisper", "#7B8F8C", "var(--t6)", 0, "Everyone starts somewhere."],
    ["Murmur", "#1E9486", "var(--t2)", 1000, "People are starting to hear you."],
    ["Chatterbox", "#FF8A00", "var(--t1)", 5000, "Now you're talking."],
    ["Storyteller", "#7A55C7", "var(--t3)", 20000, "Gather round, they are listening."],
    ["Loudspeaker", "#D43A4A", "var(--t5)", 50000, "The whole street can hear you."],
    ["Town Crier", "#B8860B", "var(--t7)", 100000, "Hear ye! Nobody hollers like you."]
  ];

  // The bookshelf: name and the number of words that fills it.
  var books = [["Sticky note", 10], ["Postcard", 50], ["Letter", 500], ["Short story", 5000], ["Novella", 20000], ["Screenplay", 30000], ["Novel", 80000], ["Trilogy", 240000], ["Encyclopedia", 1000000]];

  // Things to do with saved time: the words, and the fewest minutes it needs. The order matches the drawings.
  var ideas = [["Watch an episode of your favourite show", 25], ["Cook a proper dinner", 40], ["Read a chapter of that book", 15], ["Take a walk around the neighbourhood", 15],
    ["Call someone you miss", 10], ["Take a nap (and a bit more)", 30], ["Fit in a home workout", 20], ["Water the plants, then just sit with them", 0], ["Play a whole album, start to finish", 40]];

  // Build one element with a class name and words, add it to a parent and return it.
  function add(parent, tag, cls, text) {
    var node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text !== undefined) node.textContent = text;
    parent.appendChild(node);
    return node;
  }

  // Put one of our own drawings (from art.js, never from the user) at the end of a parent.
  function draw(parent, svg) { parent.insertAdjacentHTML("beforeend", svg); return parent.lastElementChild; }

  // A card with a heading and, when given, a small line under it.
  function card(parent, title, sub) {
    var box = add(parent, "div", "card");
    add(box, "h2", "", title);
    if (sub) add(box, "p", "sub", sub);
    return box;
  }

  // A number with commas.
  function num(n) { return Number(n || 0).toLocaleString(); }

  // Minutes written as minutes, or as hours and minutes.
  function mins(m) { return m < 60 ? m + " min" : Math.floor(m / 60) + " h " + (m % 60) + " min"; }

  // The highest rank the words have reached.
  function reached(words) {
    var i = 0;
    while (i + 1 < ranks.length && words >= ranks[i + 1][3]) i++;
    return i;
  }

  // The voice rank card: the drawing, the progress to the next rank and the six ranks, unfound ones hidden.
  function hero(parent) {
    var got = reached(data.allWords), shown = pickedRank === null || pickedRank > got ? got : pickedRank;
    var rank = ranks[shown], next = ranks[got + 1];
    var box = add(parent, "div", "card hero");
    box.style.background = "linear-gradient(135deg," + rank[2] + ",var(--card) 55%," + rank[2] + ")";
    var top = add(box, "div", "herotop");
    draw(top, window.ART.hero.split("{{rank.color}}").join(rank[1]));
    var side = add(top, "div", "heroside");
    add(side, "div", "sub", "Your voice rank");
    add(side, "div", "rankname", rank[0]);
    // The hand-drawn squiggle under the rank name, in the rank's colour.
    draw(side, '<svg class="ink scr" width="220" height="14" viewBox="0 0 220 14" aria-hidden="true"><path class="draw" pathLength="1" d="M4 9 C50 3 120 12 216 5" style="stroke:' + rank[1] + ';stroke-width:6"></path></svg>');
    var line = shown === got && next ? num(data.allWords) + " words. A new rank unlocks in " + num(next[3] - data.allWords) + "." : rank[4];
    add(side, "div", "say", line);
    var track = add(box, "div", "track");
    var fill = add(track, "b", "");
    fill.style.width = next ? Math.max(2, Math.min(100, (data.allWords - ranks[got][3]) * 100 / (next[3] - ranks[got][3]))) + "%" : "100%";
    fill.style.background = rank[1];
    add(box, "div", "found", (next ? "Talk more to unlock the next rank. " : "Every rank found. ") + (got + 1) + " of " + ranks.length + " found.");
    var row = add(box, "div", "ranks");
    ranks.forEach(function (r, i) {
      var have = i <= got;
      var b = add(row, "button", "rank" + (have ? "" : " secret"));
      b.type = "button";
      var dot = add(b, "span", "dot", have ? "" : "?");
      dot.setAttribute("aria-hidden", "true");
      dot.style.background = have ? r[1] : "transparent";
      add(b, "b", "", have ? r[0] : "???");
      add(b, "span", "", have ? (i ? num(r[3]) + " words" : "start") : (i === got + 1 ? num(r[3] - data.allWords) + " words to go" : "Keep hollering"));
      if (!have) { b.disabled = true; b.setAttribute("aria-label", "A hidden rank"); return; }
      b.setAttribute("aria-pressed", i === shown);
      if (i === shown) b.style.borderColor = r[1];
      b.addEventListener("click", function () { pickedRank = i; render(); });
    });
  }

  // The dark card with the longest thing said in the last seven days.
  function week(parent) {
    var box = add(parent, "div", "card feature");
    var title = add(box, "h2", "withicon");
    draw(title, window.ART.trophy);
    add(title, "span", "", "Holler of the week");
    var l = data.longest;
    add(box, "p", "quote", l && l.words ? "“" + l.text + (l.text.length >= 160 ? "…" : "”") : "Nothing yet this week. Your longest holler will show up here.");
    if (l && l.words) add(box, "div", "when", new Date(l.day + "T12:00").toLocaleDateString("en", { weekday: "long" }) + " · " + num(l.words) + " words");
  }

  // One coloured tile: a drawing, a big number and a note.
  function tile(parent, colour, svg, big, note) {
    var box = add(parent, "div", "card stat");
    box.style.background = "var(" + colour + ")";
    var icon = add(box, "span", "emo");
    icon.setAttribute("aria-hidden", "true");
    draw(icon, svg);
    add(box, "div", "big", big);
    add(box, "div", "sub", note);
    return box;
  }

  // The saved minutes this week, never below zero.
  function saved() { return Math.max(0, data.typeMin - data.sayMin); }

  // The ideas that fit in the saved time, starting at a different one each visit.
  function fitting() {
    var list = [];
    for (var i = 0; i < ideas.length; i++) {
      var n = (spin + i) % ideas.length;
      if (ideas[n][1] <= saved()) list.push(n);
    }
    return list;
  }

  // The four weekly tiles.
  function tiles(parent) {
    var row = add(parent, "div", "stats");
    tile(row, "--t1b", window.ART.tiles.words, num(data.weekWords), "words hollered this week");
    var time = tile(row, "--t2b", window.ART.top[fitting()[0]], mins(saved()), "saved this week");
    var how = add(time, "button", "how", howOpen ? "Hide the math" : "How is this counted?");
    how.type = "button";
    how.setAttribute("aria-expanded", howOpen);
    how.addEventListener("click", function () { howOpen = !howOpen; mathMoves = howOpen; render(); root.querySelector(".how").focus(); });
    var streak = tile(row, "--t5b", window.ART.tiles.streak, data.streak + (data.streak === 1 ? " day" : " days"), "on a streak, best " + data.bestStreak);
    var days = add(streak, "div", "days");
    days.setAttribute("role", "img");
    days.setAttribute("aria-label", "Hollered on " + data.days.filter(Boolean).length + " of the last 7 days");
    data.days.forEach(function (on) { add(days, "span", "daydot" + (on ? " on" : ""), on ? "✓" : ""); });
    tile(row, "--t3b", window.ART.tiles.ums, num(data.ums), "\"ums\" zapped");
  }

  // The panel that explains the saved time and suggests what to do with it.
  function math(parent) {
    var box = card(parent, "Where the " + mins(saved()) + " come from", "The same " + num(data.weekWords) + " words, done two ways.");
    box.classList.add("math");
    if (mathMoves) box.classList.add("justopened");
    mathMoves = false;
    [["Typing them", data.typeMin, "#FF9AA5"], ["Hollering them", data.sayMin, "#FFB347"]].forEach(function (r) {
      var row = add(box, "div", "race");
      add(row, "span", "", r[0]);
      var bar = add(row, "i", "");
      bar.style.width = (data.typeMin ? r[1] * 100 / data.typeMin : 0) + "%";
      bar.style.background = r[2];
      add(row, "b", "", mins(r[1]));
    });
    add(box, "p", "sum", mins(data.typeMin) + " − " + mins(data.sayMin) + " = " + mins(saved()) + " yours again.");
    add(box, "p", "sub", "An estimate: it assumes you type 40 words a minute and speak 140.");
    add(box, "h2", "", "What " + mins(saved()) + " could be");
    add(box, "p", "sub", "Ideas that fit in the time you saved.");
    var list = add(box, "div", "ideas");
    fitting().slice(0, 3).forEach(function (n) {
      var idea = add(list, "div", "idea");
      draw(idea, window.ART.ideas[n]);
      add(idea, "b", "", ideas[n][0]);
    });
    if (fitting().length > 3) {
      var other = add(box, "button", "how", "Show me other ideas");
      other.type = "button";
      other.addEventListener("click", function () { spin += 3; mathMoves = true; render(); });
    }
  }

  // The nine things on the shelf, grey until there are enough words.
  function shelf(parent) {
    var have = data.allWords, done = 0;
    while (done < books.length && have >= books[done][1]) done++;
    var picked = pickedBook === null ? Math.min(done, books.length - 1) : pickedBook;
    var b = books[picked];
    var box = card(parent, "Your bookshelf", have >= b[1] ? b[0] + ": earned! You have hollered " + num(have) + " words." : b[0] + ": " + num(b[1] - have) + " words to go.");
    var row = add(box, "div", "shelf");
    books.forEach(function (book, i) {
      var item = add(row, "button", "shelfitem" + (have >= book[1] ? "" : " locked"));
      item.type = "button";
      draw(item, window.ART.books[i]);
      add(item, "span", "plank");
      add(item, "b", "", book[0]);
      add(item, "small", "", have >= book[1] ? "earned" : num(book[1] - have) + " words to go");
      item.addEventListener("click", function () { pickedBook = i; render(); root.querySelectorAll(".shelfitem")[i].focus(); });
    });
  }

  // The badges earned so far; the others stay secret and only their number is shown.
  function badges(parent) {
    var all = window.ART.badges, got = data.earned.slice().sort(function (a, b) { return a - b; });
    var box = card(parent, "Secret badges", got.length + " of " + all.length + " earned. " + (all.length - got.length) + " are still hidden, and each one shows up when you earn it.");
    var meter = add(box, "div", "meter");
    meter.setAttribute("aria-hidden", "true");
    add(meter, "b", "").style.width = got.length * 100 / all.length + "%";
    var grid = add(box, "div", "badgegrid");
    got.forEach(function (i, n) {
      var badge = add(grid, "div", "badge");
      badge.style.background = "var(--t" + (n % 5 + 1) + ")";
      draw(badge, all[i][2]);
      add(badge, "b", "", all[i][0]);
      add(badge, "small", "", all[i][1]);
      if (data.fresh.indexOf(i) >= 0) add(badge, "span", "freshtag", "NEW");
    });
  }

  // When and where the hollering happens, over the last seven days.
  function habits(parent) {
    var row = add(parent, "div", "pairrow");
    var when = card(row, "When you holler most", "Dictations by time of day this week");
    var bars = add(when, "div", "bars");
    var top = Math.max.apply(null, data.hours.concat(1));
    bars.setAttribute("role", "img");
    var busiest = data.hours.indexOf(top);
    var clock = function (h) { return (h % 12 || 12) + (h < 12 ? " AM" : " PM"); };
    bars.setAttribute("aria-label", busiest < 0 ? "Nothing yet this week" : "Busiest from " + clock(busiest * 2) + " to " + clock((busiest * 2 + 2) % 24));
    data.hours.forEach(function (n, i) {
      var bar = add(bars, "i", "");
      bar.style.height = n * 100 / top + "%";
      bar.title = clock(i * 2) + ": " + n;
    });
    var scale = add(when, "div", "scale");
    ["12 AM", "6 AM", "12 PM", "6 PM"].forEach(function (t) { add(scale, "span", "", t); });
    var where = card(row, "Where you holler", "Your top apps this week");
    data.apps.forEach(function (a) {
      var line = add(where, "div", "app-row");
      add(line, "span", "", a.name);
      add(add(line, "span", "t"), "b", "").style.width = a.pct + "%";
      add(line, "span", "", a.pct + "%");
    });
    if (!data.apps.length) add(where, "p", "sub", "Nothing yet this week.");
  }

  // True only right after new numbers arrive, so the outlines draw themselves then and not on every click.
  var fresh = true;

  // Draw the whole page from the last message.
  function render() {
    root.classList.toggle("drawn", !fresh);
    fresh = false;
    root.textContent = "";
    var head = add(root, "div", "head");
    add(head, "h1", "", "Ready to holler?");
    add(head, "p", "", "Here's what your voice got done.");
    if (!data) return;
    if (!data.on) add(root, "div", "card notice", "Turn on Save history under Settings to count your words and earn badges.");
    var side = add(root, "div", "topside");
    hero(side);
    week(side);
    tiles(root);
    if (howOpen) math(root);
    shelf(root);
    badges(root);
    habits(root);
  }

  // Ask the program for the home numbers.
  function load() { post("home|load"); }

  // Start: draw the heading, then redraw whenever numbers arrive.
  function start() {
    if (!root || !window.ART) return;
    render();
    if (navButton) navButton.addEventListener("click", function () { spin += 1; load(); });
    if (window.chrome && window.chrome.webview) window.chrome.webview.addEventListener("message", function (e) {
      if (e.data && e.data.type === "home") { data = e.data; fresh = true; render(); }
    });
  }

  start();
}());
