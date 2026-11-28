/* The hop: one gold line draws from the app icon down to the iPhone shot's top, once, on load (docs/design/site.md,
   The hero). It is the page's only script. With scripts off the page is whole without it; with reduced motion
   the line is simply there. Nothing is requested, stored or measured beyond the positions of three elements. */
(function () {
  "use strict";
  var hero = document.querySelector(".hero");
  var svg = document.getElementById("hop");
  var path = document.getElementById("hop-path");
  var start = document.getElementById("hop-start");
  var end = document.getElementById("hop-end");
  if (!hero || !svg || !path || !start || !end || !path.getTotalLength) return;

  var reduced = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var animation = null;
  var played = false;

  function textRight(selector) {
    var el = hero.querySelector(selector);
    if (!el) return 0;
    var range = document.createRange();
    range.selectNodeContents(el);
    return range.getBoundingClientRect().right;
  }

  function build() {
    var h = hero.getBoundingClientRect();
    var a = start.getBoundingClientRect();
    var b = end.getBoundingClientRect();
    if (!h.width || !b.width) return false;
    svg.setAttribute("viewBox", "0 0 " + h.width + " " + h.height);

    var xt = b.left + b.width / 2 - h.left;
    var yt = b.top - h.top;
    var d;
    var mac = hero.querySelector(".shot--mac");
    var wide = mac && window.getComputedStyle(mac).display !== "none";

    if (wide) {
      // Out of the icon's right side, past the right of the words and the Mac window, and down into the phone.
      var x0 = a.right - h.left + 10;
      var y0 = a.top + a.height / 2 - h.top;
      var right = Math.max(
        textRight(".hero-title"), textRight(".lead"), mac.getBoundingClientRect().right
      ) - h.left;
      var xr = Math.min(Math.max(right + 12, xt + 40), h.width - 12);
      var drop = 90;
      d = "M" + x0 + " " + y0 +
        " C" + (x0 + (xr - x0) * 0.55) + " " + y0 + " " + xr + " " + y0 + " " + xr + " " + (y0 + drop) +
        " L" + xr + " " + (yt - 150) +
        " C" + xr + " " + (yt - 60) + " " + xt + " " + (yt - 90) + " " + xt + " " + yt;
    } else {
      // On a phone the words use the whole width, so the line drops from under them into the screen.
      var cta = hero.querySelector(".cta");
      var from = cta ? cta.getBoundingClientRect().bottom - h.top + 14 : yt - 60;
      d = "M" + xt + " " + from + " L" + xt + " " + yt;
    }
    path.setAttribute("d", d);
    return true;
  }

  function draw() {
    if (animation) { animation.cancel(); animation = null; }
    path.style.strokeDasharray = "";
    if (!build()) return;
    if (reduced || played || !path.animate) return;
    played = true;
    var length = path.getTotalLength();
    path.style.strokeDasharray = length + " " + length;
    animation = path.animate(
      [{ strokeDashoffset: length }, { strokeDashoffset: 0 }],
      { duration: 900, easing: "cubic-bezier(0.22, 1, 0.36, 1)", fill: "both" }
    );
    animation.onfinish = function () {
      path.style.strokeDasharray = "";
      animation.cancel();
      animation = null;
    };
  }

  function ready() {
    window.requestAnimationFrame(draw);
  }

  if (document.readyState === "complete") ready();
  else window.addEventListener("load", ready);

  var timer;
  window.addEventListener("resize", function () {
    window.clearTimeout(timer);
    timer = window.setTimeout(function () {
      if (animation) { animation.cancel(); animation = null; }
      path.style.strokeDasharray = "";
      build();
    }, 120);
  });
})();
