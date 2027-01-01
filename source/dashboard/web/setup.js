// Built by Saiful Pantho
// The first-run walkthrough: builds each step on the page and talks to the program with post(). Keys are never shown back.
(function () {
  // What the user chose so far; serviceReady is true once a key is saved for the chosen service.
  var answers = { hear: "", service: "", savedKind: "", serviceId: "", serviceName: "", serviceReady: false, keyNext: "tidy", tidy: "", cleanModel: "" };
  // The steps already left, so Back can return to them.
  var history = [];
  // The step on screen now.
  var current = "hear";
  // The area of the card that holds the current step.
  var stage = document.getElementById("stage");
  // The check that enables Next, the Next and Back buttons, the change hook, the answer the program owes, and whether it is busy.
  var gate = null, gateBtn = null, backBtn = null, onChange = null, pending = null, busy = false;

  // Make an element with a class and text, set with textContent so text is never read as HTML.
  function make(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; }

  // Make a button with a class, a label and a click handler.
  function btn(label, cls, fn) { var b = make("button", cls, label); b.type = "button"; b.addEventListener("click", fn); return b; }

  // Make a labelled text box; a secret box hides what is typed.
  function field(label, placeholder, secret) {
    var wrap = make("div", "walk-field"), lab = make("label", "", label), input = make("input");
    input.type = secret ? "password" : "text";
    input.placeholder = placeholder;
    input.autocomplete = "off";
    input.spellcheck = false;
    lab.appendChild(input);
    wrap.appendChild(lab);
    return { wrap: wrap, input: input };
  }

  // Make one radio choice with a bold title and a plain line under it; checked when it was chosen before.
  function choice(name, value, title, line, checked) {
    var lab = make("label", "walk-choice"), input = make("input"), words = make("div");
    input.type = "radio";
    input.name = name;
    input.value = value;
    input.checked = !!checked;
    words.appendChild(make("b", "", title));
    words.appendChild(make("small", "", line));
    lab.appendChild(input);
    lab.appendChild(words);
    marker(lab, { windows: 77, online: 79, google: 59, other: 82, local: 77, none: 96 }[value]);
    return lab;
  }

  // Add one of the marker drawings from art.js at the end of a part of the step.
  function marker(parent, index) {
    var spot = make("span", "walk-art");
    spot.setAttribute("aria-hidden", "true");
    spot.innerHTML = window.ART.badges[index][2];
    parent.appendChild(spot);
  }

  // Return the value of the chosen radio in a group, or "" when none is chosen.
  function picked(name) { var el = document.querySelector('input[name="' + name + '"]:checked'); return el ? el.value : ""; }

  // Start a new step: clear the card, reset the step state, and add the focused heading.
  function frame(title) {
    gate = null; gateBtn = null; backBtn = null; onChange = null; pending = null; busy = false;
    stage.textContent = "";
    var h = make("h1", "", title);
    h.tabIndex = -1;
    marker(stage, { hear: 0, service: 79, key: 44, tidy: 59, connect: 77, practice: 39 }[current]);
    stage.appendChild(h);
    h.focus();
    return stage;
  }

  // Enable or disable the Next button from the step's check; nothing goes on while busy.
  function recheck() { if (gateBtn && gate) gateBtn.disabled = busy || !gate(); }

  // Mark the page as waiting for the program, which stops Next and Back.
  function setBusy(on) { busy = on; if (backBtn) backBtn.disabled = on || history.length === 0; recheck(); }

  // Add the Back and Next row; Next is enabled only when canGo() is true and nothing is busy.
  function nav(nextText, canGo, onNext) {
    var row = make("div", "walk-nav");
    backBtn = btn("Back", "walk-back", goBack);
    backBtn.disabled = history.length === 0;
    var next = btn(nextText, "walk-next", onNext);
    row.appendChild(backBtn);
    row.appendChild(next);
    stage.appendChild(row);
    gate = canGo; gateBtn = next;
    recheck();
    return row;
  }

  // Typing and choices update the Next button; a choice may also call onChange to refresh a note.
  stage.addEventListener("input", function () { recheck(); });
  stage.addEventListener("change", function () { if (onChange) onChange(); recheck(); });

  // Move to another step, remembering the one left so Back can return to it.
  function go(step) { history.push(current); current = step; render(); }

  // Return to the step shown before this one, unless the page is waiting for the program.
  function goBack() { if (busy || history.length === 0) return; current = history.pop(); render(); }

  // Draw the step that is current.
  function render() {
    var steps = { hear: stepHear, service: stepService, key: stepKey, tidy: stepTidy, connect: stepConnect, practice: stepPractice };
    steps[current]();
  }

  // Receive a result from the program and hand it to the step that is waiting for it.
  function onResult(d) {
    var waiting = pending;
    pending = null;
    setBusy(false);
    if (waiting) waiting(d);
  }

  // Step 1: how Hollrback hears the user, Windows voice typing or an online AI service.
  function stepHear() {
    frame("How should Hollrback hear you?");
    var group = make("div", "walk-group");
    group.setAttribute("role", "radiogroup");
    group.appendChild(choice("hear", "windows", "Windows voice typing", "Uses the dictation built into Windows. No key needed.", answers.hear === "windows"));
    group.appendChild(choice("hear", "online", "Online AI service", "Your voice is sent to the service you choose. Needs internet and a key. The service may charge.", answers.hear === "online"));
    stage.appendChild(group);
    // Other languages are picked on the Settings page.
    stage.appendChild(make("p", "walk-note", "Starts in English. Change the language any time in Settings."));
    nav("Next", function () { return picked("hear") !== ""; }, function () {
      var pick = picked("hear");
      // A different way of hearing needs its service set up afresh.
      if (pick !== answers.hear) { answers.serviceReady = false; answers.savedKind = ""; }
      answers.hear = pick;
      answers.keyNext = "tidy";
      post("walk|hear|" + (pick === "windows" ? "windows" : "cloud"));
      go(pick === "online" ? "service" : "tidy");
    });
  }

  // Step 2 (online only): which online service, Google Gemini or another one.
  function stepService() {
    frame("Which service?");
    var group = make("div", "walk-group");
    group.setAttribute("role", "radiogroup");
    group.appendChild(choice("service", "google", "Google Gemini", "Free key available, with usage limits. On the free plan, Google uses what you send to improve its products.", answers.service === "google"));
    group.appendChild(choice("service", "other", "Another service", "You give its name, address and model. Its price and terms apply.", answers.service === "other"));
    stage.appendChild(group);
    stage.appendChild(make("p", "walk-note", "Plans and terms belong to each provider and can change. Check theirs before you choose."));
    nav("Next", function () { return picked("service") !== ""; }, function () {
      answers.service = picked("service");
      go("key");
    });
  }

  // Step 3 (online only): open the key page, paste the key, and test by saying a sentence before saving.
  function stepKey() {
    var google = answers.service === "google";
    frame("Get your key and paste it");
    stage.appendChild(make("p", "walk-lead", "Open the service's key page, create a key, copy it, then paste it here."));
    if (google) stage.appendChild(btn("Open the key page", "walk-link", function () { post("walk|openkey|google"); }));
    var name = null, url = null, model = null;
    // Reached from the tidying step, the service only tidies; otherwise it listens.
    var cleanOnly = answers.keyNext === "practice";
    // Another service needs its name, address and model as well.
    if (!google) {
      name = field("Name", "For example: My service");
      url = field("Address", "https://example.com/v1/chat/completions");
      model = field(cleanOnly ? "Cleanup model (tidies your words)" : "Listening model (turns your voice into text)", "Type the model name");
      stage.appendChild(name.wrap); stage.appendChild(url.wrap); stage.appendChild(model.wrap);
    }
    var key = field("Your key", "Paste the key here", true);
    stage.appendChild(key.wrap);
    var out = make("p", "walk-result");
    out.hidden = true;
    // Show a result or a plain message under the test button.
    function showOut(text) { out.textContent = text; out.hidden = false; }
    // The page has what it needs to save; the key is the only thing that must be typed for Gemini.
    function filled() {
      // Coming Back to a service already saved needs nothing typed again.
      if (key.input.value.trim() === "") return answers.savedKind === answers.service && (google || (name.input.value + url.input.value + model.input.value).trim() === "");
      return google || (name.input.value.trim() !== "" && url.input.value.trim() !== "" && model.input.value.trim() !== "");
    }
    var test = btn("Test: say a sentence", "walk-test", function () {
      var k = key.input.value.trim();
      if (k === "") { showOut("Paste the key first."); return; }
      if (!google && (url.input.value.trim() === "" || model.input.value.trim() === "")) { showOut("Fill in the address and the model first."); return; }
      if (google) post("walk|testspeech|google|" + k);
      else post("walk|testspeech|other|" + url.input.value.trim() + "|" + model.input.value.trim() + "|" + k);
      setBusy(true);
      test.disabled = true;
      showOut("Listening for 4 seconds. Say a sentence now.");
      pending = function (d) {
        test.disabled = false;
        if (!d.ok) showOut(d.text);
        else showOut(d.text ? "Heard: \"" + d.text + "\"" : "Nothing was heard. Try again and speak clearly.");
      };
    });
    // The spoken test belongs to listening only.
    if (!cleanOnly) stage.appendChild(make("div", "walk-row")).appendChild(test);
    stage.appendChild(out);
    nav("Next", filled, function () {
      var k = key.input.value.trim();
      if (k === "") {
        if (cleanOnly) { answers.tidy = "online"; post("walk|tidy|online|" + answers.serviceId); }
        go(answers.keyNext);
        return;
      }
      if (google) post("walk|savekey|google|" + k);
      else post("walk|savekey|" + (cleanOnly ? "cleaner" : "other") + "|" + name.input.value.trim() + "|" + url.input.value.trim() + "|" + model.input.value.trim() + "|" + k);
      setBusy(true);
      pending = function (d) {
        if (!d.ok) { showOut(d.text); return; }
        // The key is saved, so the box is cleared and the service is known for the steps after.
        key.input.value = "";
        answers.serviceReady = true;
        answers.savedKind = answers.service;
        answers.serviceId = d.id;
        answers.serviceName = d.name;
        // Reached from the tidying step, the online service is chosen at once.
        if (answers.keyNext === "practice") { answers.tidy = "online"; post("walk|tidy|online|" + d.id); }
        go(answers.keyNext);
      };
    });
  }

  // Step 4: how the words are tidied: a model on this PC, an online service, or no cleanup at all.
  function stepTidy() {
    frame("How should your words be tidied?");
    var group = make("div", "walk-group");
    group.setAttribute("role", "radiogroup");
    group.appendChild(choice("tidy", "local", "A model on this PC", "Your text stays on this PC. Needs a program you run yourself.", answers.tidy === "local"));
    group.appendChild(choice("tidy", "online", "Online AI service", "Your text is sent to the service you choose. It may charge.", answers.tidy === "online"));
    group.appendChild(choice("tidy", "none", "No cleanup", "You get the words as they were heard.", answers.tidy === "none"));
    stage.appendChild(group);
    var info = make("p", "walk-note");
    stage.appendChild(info);
    // Your own service that listens needs its cleanup model named here.
    var own = answers.serviceReady && answers.service === "other" && answers.hear === "online";
    var model = field("Cleanup model (tidies your words)", "Type the model name");
    model.input.value = answers.cleanModel;
    stage.appendChild(model.wrap);
    var out = make("p", "walk-result");
    out.hidden = true;
    stage.appendChild(out);
    // Say which online service will tidy, or that one is added next.
    function showInfo() {
      model.wrap.hidden = !(own && picked("tidy") === "online");
      if (picked("tidy") !== "online") { info.textContent = ""; return; }
      info.textContent = "";
      // A service already set up is confirmed in a highlighted box, with its name in bold.
      info.className = answers.serviceReady ? "walk-result" : "walk-note";
      if (!answers.serviceReady) { info.textContent = "You will add the service it uses next."; return; }
      info.appendChild(make("b", "", answers.serviceName));
      info.appendChild(document.createTextNode(" will tidy your words, using the key you already added. You can change this later in Settings, under AI and keys."));
    }
    onChange = showInfo;
    showInfo();
    nav("Next", function () { return picked("tidy") !== "" && (model.wrap.hidden || model.input.value.trim() !== ""); }, function () {
      var v = picked("tidy");
      answers.tidy = v;
      if (v === "local") { post("walk|tidy|local"); go("connect"); return; }
      if (v === "none") { post("walk|tidy|none"); go("practice"); return; }
      // Online: use the service already added, otherwise add one first.
      if (answers.serviceReady) {
        answers.cleanModel = own ? model.input.value.trim() : "";
        post("walk|tidy|online|" + answers.serviceId + (own ? "|" + answers.cleanModel : ""));
        setBusy(true);
        pending = function (d) {
          if (!d.ok) { out.textContent = d.text; out.hidden = false; return; }
          go("practice");
        };
        return;
      }
      answers.keyNext = "practice";
      go("service");
    });
  }

  // Step 5 (model on this PC only): where the model runs and its name, with a test of the cleanup.
  function stepConnect() {
    frame("Connect your model");
    stage.appendChild(make("p", "walk-lead", "Start your program first, then tell Hollrback where it is."));
    var url = field("Address", "http://localhost:1234/v1");
    var model = field("Model name", "Type the model name");
    stage.appendChild(url.wrap); stage.appendChild(model.wrap);
    var out = make("p", "walk-result");
    out.hidden = true;
    // Show a result or a plain message under the test button.
    function showOut(text) { out.textContent = text; out.hidden = false; }
    var test = btn("Test the cleanup", "walk-test", function () {
      if (url.input.value.trim() === "" || model.input.value.trim() === "") { showOut("Fill in the address and the model name first."); return; }
      post("walk|testtidy|" + url.input.value.trim() + "|" + model.input.value.trim());
      setBusy(true);
      test.disabled = true;
      showOut("Asking your model. This can take a moment.");
      pending = function (d) {
        test.disabled = false;
        showOut(d.ok ? "Tidied: \"" + d.text + "\"" : d.text);
      };
    });
    stage.appendChild(make("div", "walk-row")).appendChild(test);
    stage.appendChild(out);
    nav("Next", function () { return url.input.value.trim() !== "" && model.input.value.trim() !== ""; }, function () {
      post("walk|savelocal|" + url.input.value.trim() + "|" + model.input.value.trim());
      setBusy(true);
      pending = function (d) {
        if (!d.ok) { showOut(d.text); return; }
        go("practice");
      };
    });
  }

  // Step 6: a practice box to try dictation in; Finish closes the walkthrough.
  function stepPractice() {
    frame("Try it now");
    stage.appendChild(make("p", "walk-lead", "Click in the box. Hold the right Ctrl key, talk, and let go."));
    var wrap = make("div", "walk-field"), lab = make("label", "", "Practice box"), area = make("textarea", "walk-practice");
    area.id = "practice-box";
    area.placeholder = "Your words will appear here";
    lab.htmlFor = "practice-box";
    wrap.appendChild(lab); wrap.appendChild(area);
    stage.appendChild(wrap);
    stage.appendChild(make("p", "walk-note", "You can change any of this later in Settings."));
    // A switch for saving history, on by default; a change is sent to the program at once.
    var hist = make("div", "walk-row"), histBox = document.createElement("input");
    histBox.type = "checkbox"; histBox.className = "switch"; histBox.checked = true;
    histBox.addEventListener("change", function () { post("set|SaveHistory|" + (histBox.checked ? "1" : "0")); });
    hist.appendChild(histBox);
    hist.appendChild(make("span", "", "Your dictations are saved as plain text on this PC, so you can search and fix them. Turn this off for private mode."));
    stage.appendChild(hist);
    nav("Finish", function () { return true; }, function () { post("walk|finish"); });
  }

  // Build the first step, and listen for results from the program.
  render();
  if (window.chrome && window.chrome.webview) window.chrome.webview.addEventListener("message", function (e) {
    var d = e.data;
    if (d && d.type === "result") onResult(d);
  });
})();
