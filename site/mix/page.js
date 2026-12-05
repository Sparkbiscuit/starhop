(function () {
  "use strict";
  const mix = window.StarhopMix;
  const byId = id => document.getElementById(id);
  const selects = { a: byId("key-a"), b: byId("key-b") };
  const bpms = { a: byId("bpm-a"), b: byId("bpm-b") };
  const colors = [
    ["#0bc7a6", "#71e6c9"], ["#68c36d", "#9de29f"], ["#a8b532", "#cbd77d"],
    ["#d6a20a", "#f0c871"], ["#f28e42", "#febe92"], ["#fb817a", "#ffbab3"],
    ["#f37fb0", "#ffb5d1"], ["#da87de", "#f4b4f7"], ["#b296ff", "#d1c4fe"],
    ["#81a8ff", "#b6ceff"], ["#22b8fb", "#95d7ff"], ["#0dc1d0", "#61e3f1"]
  ]; // KeyPaletteTable.swift's dark A/B colours.
  let activeSong = "b", announceTimer;
  const wheelButtons = new Map();

  function point(code) {
    const key = mix.parseKey(code);
    const angle = (key.number % 12) * Math.PI / 6 - Math.PI / 2;
    const radius = key.letter === "A" ? 28.2 : 42.5;
    return { x: 50 + Math.cos(angle) * radius, y: 50 + Math.sin(angle) * radius };
  }

  for (const song of ["a", "b"]) {
    for (const key of mix.KEYS) {
      const option = document.createElement("option");
      option.value = key.code;
      option.textContent = `${key.code}, ${key.name}`;
      selects[song].append(option);
    }
  }
  selects.a.value = "8A";
  selects.b.value = "9A";

  for (const key of mix.KEYS) {
    const button = document.createElement("button");
    const p = point(key.code);
    button.type = "button";
    button.className = "wheel-key";
    button.textContent = key.code;
    button.dataset.key = key.code;
    button.style.setProperty("--x", `${p.x}%`);
    button.style.setProperty("--y", `${p.y}%`);
    button.style.setProperty("--key-color", colors[key.number - 1][key.letter === "A" ? 0 : 1]);
    button.addEventListener("click", () => {
      selects[activeSong].value = key.code;
      refresh();
    });
    button.addEventListener("keydown", event => {
      let number = key.number, letter = key.letter;
      switch (event.key) {
        case "ArrowRight": number = number % 12 + 1; break;
        case "ArrowLeft": number = (number + 10) % 12 + 1; break;
        case "ArrowUp": case "ArrowDown": letter = letter === "A" ? "B" : "A"; break;
        case "Home": number = 1; break;
        case "End": number = 12; break;
        default: return;
      }
      event.preventDefault();
      for (const node of wheelButtons.values()) node.tabIndex = -1;
      const next = wheelButtons.get(`${number}${letter}`);
      next.tabIndex = 0;
      next.focus();
    });
    wheelButtons.set(key.code, button);
    byId("wheel-keys").append(button);
  }

  function drawWheel() {
    for (const [code, button] of wheelButtons) {
      const key = mix.parseKey(code);
      const occupants = ["a", "b"].filter(song => selects[song].value === code).map(song => song.toUpperCase());
      button.dataset.occupant = occupants.join(" + ");
      button.classList.toggle("selected", occupants.length > 0);
      button.classList.toggle("neighbour", mix.baseKeyScore(mix.keyRelation(selects.a.value, code)) >= 0.7);
      button.setAttribute("aria-pressed", String(selects[activeSong].value === code));
      button.setAttribute("aria-label", `${code}, ${key.name}${occupants.length ? `, song ${occupants.join(" and ")}` : ""}. Set song ${activeSong.toUpperCase()} to this key`);
      button.tabIndex = selects[activeSong].value === code ? 0 : -1;
    }
    byId("wheel").setAttribute("aria-label", `Key wheel for song ${activeSong.toUpperCase()}`);
    byId("wheel-song").textContent = `Song ${activeSong.toUpperCase()}`;
    byId("wheel-key").textContent = selects[activeSong].value;
    byId("wheel-name").textContent = mix.parseKey(selects[activeSong].value).name;
    const a = point(selects.a.value), b = point(selects.b.value);
    byId("pair-link").setAttribute("d", `M ${a.x * 4.2} ${a.y * 4.2} L ${b.x * 4.2} ${b.y * 4.2}`);
  }

  function showResult() {
    const valid = ["a", "b"].map(song => {
      const input = bpms[song];
      const ok = input.validity.valid && Number.isFinite(input.valueAsNumber);
      input.setAttribute("aria-invalid", String(!ok));
      return ok;
    }).every(Boolean);
    byId("bpm-error").hidden = valid;
    if (!valid) {
      byId("result").dataset.band = "unknown";
      byId("verdict").textContent = "Add both BPMs to check the mix";
      byId("key-pair").textContent = `${selects.a.value} to ${selects.b.value}`;
      byId("key-reason").textContent = mix.relationText(selects.a.value, selects.b.value);
      byId("key-shift").hidden = true;
      byId("tempo-pair").textContent = "";
      byId("tempo-reason").textContent = "Enter a BPM from 1 to 999 for each song.";
      byId("tempo-multiple").hidden = true;
      return;
    }
    const result = mix.check(selects.a.value, selects.b.value, bpms.a.valueAsNumber, bpms.b.valueAsNumber);
    const time = result.tempo;
    byId("result").dataset.band = result.band;
    byId("verdict").textContent = mix.bandText(result);
    byId("key-pair").textContent = `${selects.a.value} to ${selects.b.value}`;
    byId("key-reason").textContent = mix.relationText(selects.a.value, selects.b.value);
    byId("key-shift").hidden = result.key.shift === 0;
    const shift = mix.shiftText(result.key.shift);
    byId("key-shift").textContent = shift ? `${shift[0].toUpperCase()}${shift.slice(1)}. B then plays in ${result.key.shiftedTo}.` : "";
    byId("tempo-pair").textContent = `${time.fromBPM} to ${time.toBPM} BPM`;
    const meaning = time.pitch <= 2 ? "smooth" : time.pitch <= mix.MAX_PITCH ? "a small pitch ride" :
      time.pitch <= mix.PITCH_RIDE_LIMIT ? "needs a pitch ride" : "a big tempo jump";
    byId("tempo-reason").textContent = `${mix.percentText(time.percent)}: ${meaning}`;
    byId("tempo-multiple").hidden = time.multiplier === 1;
    byId("tempo-multiple").textContent = time.multiplier === 2
      ? `Double time fits better: count B at ${time.toBPM * 2} BPM.`
      : `Half time fits better: count B at ${time.toBPM / 2} BPM.`;
  }

  function refresh(immediate = true) {
    drawWheel();
    clearTimeout(announceTimer);
    // Don't announce every digit while someone is typing a tempo.
    if (immediate) showResult();
    else announceTimer = setTimeout(showResult, 350);
  }

  document.querySelectorAll("[data-song]").forEach(button => {
    button.addEventListener("click", () => {
      activeSong = button.dataset.song;
      document.querySelectorAll("[data-song]").forEach(node => node.setAttribute("aria-pressed", String(node === button)));
      drawWheel();
    });
  });
  for (const song of ["a", "b"]) {
    selects[song].addEventListener("change", () => refresh());
    bpms[song].addEventListener("input", () => refresh(false));
    bpms[song].addEventListener("change", () => refresh());
    bpms[song].addEventListener("keydown", event => {
      if (event.key === "Enter") { event.preventDefault(); refresh(); }
    });
  }
  byId("pair-form").addEventListener("submit", event => { event.preventDefault(); refresh(); });
  byId("swap").addEventListener("click", () => {
    [selects.a.value, selects.b.value] = [selects.b.value, selects.a.value];
    [bpms.a.value, bpms.b.value] = [bpms.b.value, bpms.a.value];
    refresh();
  });
  refresh();
  byId("checker").hidden = false;
})();
