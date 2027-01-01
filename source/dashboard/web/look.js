// Built by Saiful Pantho
// The marker look: puts the drawings from art.js in place of the plain icons and emoji.
(function () {
  "use strict";
  var art = window.ART;

  // Which badge drawing stands in for each emoji the program uses.
  var pick = { "🧼": 72, "😎": 16, "💬": 39, "📝": 86, "💼": 84, "📅": 28, "🎧": 14, "📖": 5, "📰": 60, "🎤": 0, "📓": 73, "📣": 4, "📚": 94, "🎓": 38,
    "🤖": 59, "🧩": 90, "⭐": 32, "💻": 77, "🖥️": 77, "☁️": 79, "✨": 59, "🔑": 82 };

  // Replace the contents of a node with the drawing for an emoji; anything unknown stays as text.
  window.drawing = function (node, emoji) {
    if (art && pick[emoji] !== undefined) node.innerHTML = art.badges[pick[emoji]][2];
    else node.textContent = emoji || "";
    node.setAttribute("aria-hidden", "true");
    return node;
  };

  if (!art) return;
  // The wobbly-line filter every marker drawing uses; held still so it costs nothing while idle.
  document.body.insertAdjacentHTML("afterbegin", art.boil.replace(/<animate[\s\S]*?<\/animate>/, ""));
  // The logo at the top of the side bar or the walkthrough.
  var logo = document.querySelector(".brand > svg, .walk-top > svg");
  if (logo) logo.outerHTML = art.logo;
  // The side bar icons.
  document.querySelectorAll("button.nav").forEach(function (button) {
    var icon = button.querySelector("svg");
    if (icon && art.nav[button.dataset.p]) icon.outerHTML = art.nav[button.dataset.p];
  });
  // Emoji written straight into the page.
  document.querySelectorAll(".preset .e").forEach(function (node) { window.drawing(node, node.textContent); });
}());
