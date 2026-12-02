/* The Star Map, drawn live and lit by the pointer (docs/design/site-sky.md).
   The hero draws the demo library's Links view from starmap.json, the only file it requests. The shared page
   (docs/design/share-links.md) draws a shared set or path with StarMap.draw(canvas, chart), from the places its link
   carries; nothing is requested. Pointer positions stay in the page. */
(function () {
  "use strict";
  var narrow = window.matchMedia("(max-width: 700px)");
  var reduced = window.matchMedia("(prefers-reduced-motion: reduce)");
  var cutoff = 0.02, dotRadius = 2.5, haloRadius = 14, lineAlpha = 0.16;
  // The light of a star at the far end of a lit link, and so of every star on a lit chart.
  var litFloor = 0.85;

  function mix(a, b, t) {
    return a + (b - a) * t;
  }

  function between(a, b, t) {
    return { x: mix(a.x, b.x, t), y: mix(a.y, b.y, t) };
  }

  function distanceSquared(a, b) {
    return (a.x - b.x) ** 2 + (a.y - b.y) ** 2;
  }

  function easeOut(t) {
    return 1 - (1 - Math.min(1, Math.max(0, t))) ** 3;
  }

  function rgba(star, alpha) {
    return "rgba(" + star.rgb + "," + alpha + ")";
  }

  function cloud(context, star, radius) {
    var g = context.createRadialGradient(star.x, star.y, 0, star.x, star.y, radius);
    g.addColorStop(0, star.color);
    g.addColorStop(0.3, rgba(star, 0.45));
    g.addColorStop(0.65, rgba(star, 0.12));
    g.addColorStop(1, rgba(star, 0));
    return g;
  }

  function halo(context, star, radius, strength) {
    // With the quiet layer already down, add the difference of the two radial ramps.
    var g = context.createRadialGradient(star.x, star.y, 0, star.x, star.y, radius);
    g.addColorStop(0, rgba(star, strength ? 0.30 * strength : 0.10));
    if (strength) {
      g.addColorStop(haloRadius / radius, rgba(star, (0.10 + 0.30 * strength) * (1 - haloRadius / radius)));
    }
    g.addColorStop(1, rgba(star, 0));
    return g;
  }

  function disc(context, star, radius, color, alpha) {
    context.beginPath();
    context.arc(star.x, star.y, radius, 0, 2 * Math.PI);
    context.fillStyle = color;
    context.globalAlpha = alpha;
    context.fill();
  }

  function trace(context, curve, amount, reverse) {
    var a = reverse ? curve.end : curve.start;
    var b = reverse ? curve.start : curve.end;
    var c = curve.control;
    var control = amount === 1 ? c : between(a, c, amount);
    var end = amount === 1 ? b : between(control, between(c, b, amount), amount);
    context.beginPath();
    context.moveTo(a.x, a.y);
    context.quadraticCurveTo(control.x, control.y, end.x, end.y);
  }

  function linkGradient(context, link) {
    var a = link.curve.start, b = link.curve.end;
    var gradient = context.createLinearGradient(a.x, a.y, b.x, b.y);
    gradient.addColorStop(0, link.from.color);
    gradient.addColorStop(1, link.to.color);
    return gradient;
  }

  function overlaps(a, b) {
    return a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top;
  }

  function hits(a, b, rect) {
    if (Math.max(a.x, b.x) < rect.left || Math.min(a.x, b.x) > rect.right) return false;
    var dx = b.x - a.x;
    var t0 = dx ? (rect.left - a.x) / dx : 0;
    var t1 = dx ? (rect.right - a.x) / dx : 1;
    var y0 = mix(a.y, b.y, Math.max(0, Math.min(t0, t1)));
    var y1 = mix(a.y, b.y, Math.min(1, Math.max(t0, t1)));
    return Math.max(y0, y1) >= rect.top && Math.min(y0, y1) <= rect.bottom;
  }

  function labelGap(light, crossGap) {
    return Math.sqrt((dotRadius + 1.1 * light + 9) ** 2 - crossGap ** 2);
  }

  /* One live map on one canvas. Pointer events are read on `host`.
     options.home: the id of the star lit at rest, as if the pointer rested on it (the hero's Velvet Static). Without
       one, the whole chart is lit as a path at rest, no star is current and nothing is named until the pointer comes.
     options.box(width, height, phone, style, aspect, bounds): where the map's box sits in the canvas, in CSS px.
     options.labelArea(box, width, height, labelRoom): where names may go; by default past the box's sides. */
  function create(canvas, host, options) {
    var ctx = canvas.getContext("2d");
    var rest = document.createElement("canvas");
    var base = rest.getContext("2d");
    var ink = document.createElement("canvas");
    var inkContext = ink.getContext("2d");
    if (!ctx || !base || !inkContext) return null;

    var lit = !options.home;
    var data, chart, current, labels = [];
    var pointer, light, atHome = true, hitRadius = 56;
    var touch, linkPointer;
    var inView = false, needsLayout = true, frame = null, lastFrame = null;
    var needsPaint = true, wasAnimating = false;
    var ready = document.readyState === "complete", fadeStart = ready ? performance.now() : null;
    var leaveAt = null, returnTimer = null, returning;
    var selectedAt = -Infinity;

    function stroke(context, link, width, alpha, amount, reverse) {
      trace(context, link.curve, amount, reverse);
      context.strokeStyle = context === base ? linkGradient(base, link) : link.gradient;
      context.globalAlpha = alpha;
      context.lineWidth = width;
      context.stroke();
    }

    function glow(target, link, amount) {
      var width = target.canvas.width;
      target.save();
      target.globalCompositeOperation = "lighter";
      target.globalAlpha = 1;
      target.strokeStyle = "#fff";
      target.lineWidth = 1.75;
      target.shadowColor = rgba(link.from, 0.60);
      target.shadowBlur = 6 * chart.dpr;
      // Move the solid stroke out of view and leave its shadow on the curve.
      target.shadowOffsetX = width;
      target.translate(-width / chart.dpr, 0);
      trace(target, link.curve, amount, link.to === current);
      target.stroke();
      target.restore();
    }

    function highlight(target, link, amount, previousAlpha) {
      var tile = link.tile, dpr = chart.dpr;
      inkContext.setTransform(1, 0, 0, 1, 0, 0);
      inkContext.clearRect(0, 0, tile.width, tile.height);
      inkContext.setTransform(dpr, 0, 0, dpr, -tile.x, -tile.y);
      trace(inkContext, link.curve, amount, link.to === current);
      inkContext.globalCompositeOperation = "source-over";
      inkContext.strokeStyle = link.inkGradient;
      inkContext.globalAlpha = 0.90;
      inkContext.lineWidth = 1.75;
      inkContext.stroke();
      // Keep the full 90% at the wider edges and compensate for the 1px stroke already underneath.
      inkContext.globalCompositeOperation = "destination-out";
      inkContext.globalAlpha = 1 - (0.90 - previousAlpha) / (0.90 * (1 - previousAlpha));
      inkContext.lineWidth = 1;
      inkContext.stroke();
      target.globalAlpha = 1;
      target.drawImage(ink, 0, 0, tile.width, tile.height, tile.x / dpr, tile.y / dpr, tile.width / dpr, tile.height / dpr);
    }

    // A star's light: its cloud and halo, added.
    function starGlow(target, star, l, radiusLight) {
      var radius = haloRadius + 4 * radiusLight;
      disc(target, star, chart.cloudRadius, star.cloud, 0.14 * l);
      disc(target, star, radius, halo(target, star, radius, l), 1);
    }

    // A star's dot at light l: wider, brighter, with a white middle past 0.2.
    function starDot(target, star, l) {
      var extension = 1.1 * l;
      target.beginPath();
      target.arc(star.x, star.y, dotRadius + extension / 2, 0, 2 * Math.PI);
      target.lineWidth = extension;
      target.strokeStyle = star.color;
      target.globalAlpha = 0.55 + 0.45 * l;
      target.stroke();
      disc(target, star, dotRadius, star.color, l);
      if (l > 0.2) disc(target, star, (dotRadius + extension) * 0.45, "#fff", 0.90 * l);
    }

    function drawRest() {
      base.globalCompositeOperation = "lighter";
      chart.stars.forEach(function (star) {
        disc(base, star, chart.cloudRadius, cloud(base, star, chart.cloudRadius), 0.09);
        disc(base, star, haloRadius, halo(base, star, haloRadius, 0), 1);
      });
      base.globalCompositeOperation = "source-over";
      chart.links.forEach(function (link) { stroke(base, link, 1, lineAlpha, 1, false); });
      chart.stars.forEach(function (star) { disc(base, star, dotRadius, star.color, 0.55); });
      if (!lit) return;
      // A lit chart's path is the same in every frame, so it's drawn here once: every star at the lit floor and
      // every link lit. Each frame then adds only what the pointer's light brings above the floor.
      base.globalCompositeOperation = "lighter";
      chart.stars.forEach(function (star) { starGlow(base, star, litFloor, litFloor); });
      chart.links.forEach(function (link) { glow(base, link, 1); });
      base.globalCompositeOperation = "source-over";
      chart.links.forEach(function (link) { highlight(base, link, 1, lineAlpha); });
      chart.stars.forEach(function (star) { starDot(base, star, litFloor); });
    }

    function draw(now) {
      var tile = chart.tile;
      ctx.globalAlpha = 1;
      ctx.clearRect(tile.x, tile.y, tile.width, tile.height);
      ctx.drawImage(rest, tile.x, tile.y, tile.width, tile.height);

      var amount = reduced.matches ? 1 : easeOut((now - selectedAt) / 240);
      if (lit) {
        // Only the stars the light lifts above the path's floor: the rest is in the rest layer.
        var near = chart.stars.filter(function (star) { return star.light > litFloor + 0.01; });
        ctx.globalCompositeOperation = "lighter";
        near.forEach(function (star) { starGlow(ctx, star, star.light - litFloor, star.light); });
        ctx.globalCompositeOperation = "source-over";
        near.forEach(function (star) { starDot(ctx, star, star.light); });
      } else {
        var route = current ? current.links : [];
        ctx.globalCompositeOperation = "lighter";
        chart.stars.forEach(function (star) {
          if (star.light > cutoff) starGlow(ctx, star, star.light, star.light);
        });
        if (amount) route.forEach(function (link) { glow(ctx, link, amount); });

        ctx.globalCompositeOperation = "source-over";
        chart.links.forEach(function (link) {
          var active = route.includes(link);
          var extra = link.light > cutoff ? 0.34 * link.light : 0;
          // Solve for the extra alpha composited over the quiet stroke.
          var alpha = lineAlpha;
          if (extra && (!active || amount < 1)) {
            stroke(ctx, link, 1, extra / (1 - lineAlpha), 1, false);
            alpha += extra;
          }
          if (active && amount) highlight(ctx, link, amount, alpha);
        });
        chart.stars.forEach(function (star) {
          if (star.light > cutoff) starDot(ctx, star, star.light);
        });
      }

      if (!amount || !labels.length) return;
      ctx.fillStyle = chart.ink;
      ctx.textAlign = "left";
      ctx.textBaseline = "middle";
      ctx.shadowColor = "rgba(0, 0, 0, 0.6)";
      ctx.shadowOffsetY = chart.dpr;
      ctx.shadowBlur = 2 * chart.dpr;
      labels.forEach(function (label) {
        var adjustment = labelGap(label.star.light, label.crossGap) - labelGap(1, label.crossGap);
        ctx.font = label.font;
        ctx.globalAlpha = amount * (label.star === current ? 1 : 0.72);
        ctx.fillText(label.star.title, label.x + label.dx * adjustment, label.y + label.dy * adjustment);
      });
      ctx.shadowColor = "transparent";
      ctx.shadowOffsetY = ctx.shadowBlur = 0;
    }

    function placeNames() {
      if (!current) return [];
      var names = [current];
      if (!chart.phone) names = names.concat(Array.from(current.neighbours));
      var sides = [[1, 0], [-1, 0], [0, -1], [0, 1]];
      var offsets = [0, -4, 4, -8, 8, -12, 12, -16, 16, -20, 20, -24, 24];
      var area = chart.labelArea;
      var placed = [];
      ctx.textAlign = "left";
      ctx.textBaseline = "middle";
      function clearOfStars(star, rect) {
        return !chart.stars.some(function (other) {
          return other !== star && other.x > rect.left - 6 && other.x < rect.right + 6 &&
            other.y > rect.top - 6 && other.y < rect.bottom + 6;
        });
      }
      names.forEach(function (star) {
        // A linked star's name can be left out; the current star's never is. With no clear side, its name may
        // cross a lit link before it may cover a star.
        if (!place(star, 0) && star === current && !place(star, 1)) place(star, 2);
      });
      return placed;

      function place(star, relax) {
        var font = star === current ? chart.currentFont : chart.neighbourFont;
        ctx.font = font;
        var metrics = ctx.measureText(star.title);
        var left = metrics.actualBoundingBoxLeft || 0;
        var right = metrics.actualBoundingBoxRight || metrics.width;
        var ascent = metrics.actualBoundingBoxAscent || 7;
        var descent = metrics.actualBoundingBoxDescent || 7;
        var width = left + right, height = ascent + descent;
        var order = sides;
        if (star !== current) {
          var x = star.x - current.x, y = star.y - current.y;
          var away = Math.abs(x) >= Math.abs(y) ? (x >= 0 ? 0 : 1) : (y < 0 ? 2 : 3);
          order = [sides[away]].concat(sides.filter(function (_, i) { return i !== away; }));
        }
        return order.some(function (side) {
          var dx = side[0], dy = side[1];
          return offsets.some(function (offset) {
            // Slide the label along the side to clear a crossing, keeping its nearest edge 9px from the dot.
            var crossGap = Math.max(0, Math.abs(offset) - (dx ? height : width) / 2);
            if (crossGap > 8) return false;
            var gap = labelGap(1, crossGap);
            var x = star.x + dx * (gap + width / 2) + dy * offset - width / 2;
            var y = star.y + dy * (gap + height / 2) + dx * offset - height / 2;
            // Keep shadows inside the box and away from other labels.
            var rect = { left: x - 3, right: x + width + 3, top: y - 3, bottom: y + height + 3 };
            if (rect.left < area.left || rect.right > area.right || rect.top < area.top || rect.bottom > area.bottom) return false;
            if (placed.some(function (name) { return overlaps(rect, name.rect); })) return false;
            if (relax < 2 && !clearOfStars(star, rect)) return false;
            var glyphs = { left: x - 1, right: x + width + 1, top: y - 1, bottom: y + height + 1 };
            if (!relax && (lit ? chart.links : current.links).some(function (link) {
              return link.segments.some(function (p, i, points) { return i && hits(points[i - 1], p, glyphs); });
            })) return false;
            placed.push({ star: star, font: font, x: x + left, y: y + ascent, dx: dx, dy: dy, crossGap: crossGap, rect: rect });
            return true;
          });
        });
      }
    }

    function prepareLinks(links, dpr) {
      var maxWidth = 0, maxHeight = 0;
      links.forEach(function (link) {
        link.gradient = linkGradient(ctx, link);
        var a = link.curve.start, b = link.curve.end, c = link.curve.control;
        var x = Math.floor((Math.min(a.x, b.x, c.x) - 2) * dpr);
        var y = Math.floor((Math.min(a.y, b.y, c.y) - 2) * dpr);
        var width = Math.ceil((Math.max(a.x, b.x, c.x) + 2) * dpr) - x;
        var height = Math.ceil((Math.max(a.y, b.y, c.y) + 2) * dpr) - y;
        link.tile = { x: x, y: y, width: width, height: height };
        maxWidth = Math.max(maxWidth, width);
        maxHeight = Math.max(maxHeight, height);
      });
      ink.width = maxWidth;
      ink.height = maxHeight;
      links.forEach(function (link) {
        inkContext.setTransform(dpr, 0, 0, dpr, -link.tile.x, -link.tile.y);
        link.inkGradient = linkGradient(inkContext, link);
      });
    }

    function layout(bounds) {
      var width = bounds.width, height = bounds.height;
      var dpr = window.devicePixelRatio || 1, phone = narrow.matches;
      if (chart && chart.width === width && chart.height === height && chart.dpr === dpr && chart.phone === phone) return;
      var style = window.getComputedStyle(canvas);
      var box = options.box(width, height, phone, style, data.aspect, bounds);
      var w = box.width;
      // The clouds and the light's reach are set for the map at 1440 (442px) and on a 390 phone (351px); a smaller
      // map takes smaller ones, so it doesn't drown in its own colour.
      var scale = w / (phone ? 351 : 442);
      var cloudRadius = Math.round(Math.min(phone ? 64 : 72, Math.max(40, (phone ? 56 : 72) * scale)));
      var range = Math.min(phone ? 120 : 160, Math.max(90, (phone ? 120 : 160) * scale));
      var font = style.getPropertyValue("--font").trim();

      function project(p) {
        return { x: box.x + p.x * box.width, y: box.y + p.y * box.height };
      }

      var stars = data.stars.map(function (star) {
        var rgb = star.color.slice(1).match(/../g).map(function (byte) { return parseInt(byte, 16); }).join(",");
        return Object.assign(project(star.position), star, { rgb: rgb, links: [], neighbours: new Set(), light: 0 });
      });
      var byID = new Map(stars.map(function (star) { return [star.id, star]; }));
      var links = data.links.map(function (link) {
        var from = byID.get(link.from), to = byID.get(link.to);
        var mid = between(from, to, 0.5);
        var curve = link.curve ? {
          start: project(link.curve.start), control: project(link.curve.control), end: project(link.curve.end)
        } : {
          start: from, control: { x: mid.x - 0.12 * (to.y - from.y), y: mid.y + 0.12 * (to.x - from.x) }, end: to
        };
        var segments = [];
        for (var i = 0; i <= 12; i += 1) {
          var t = i / 12;
          segments.push(between(between(curve.start, curve.control, t), between(curve.control, curve.end, t), t));
        }
        var entry = { from: from, to: to, curve: curve, mid: segments[6], segments: segments, light: 0 };
        from.links.push(entry);
        to.links.push(entry);
        from.neighbours.add(to);
        to.neighbours.add(from);
        return entry;
      });

      canvas.width = Math.ceil(width * dpr);
      canvas.height = Math.ceil(height * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      var currentFont = "600 13px " + font, neighbourFont = "400 12px " + font;
      ctx.font = currentFont;
      var labelRoom = Math.max.apply(null, stars.map(function (star) {
        return ctx.measureText(star.title).width;
      })) + 20;
      var labelArea = options.labelArea ? options.labelArea(box, width, height, labelRoom) : {
        left: Math.max(0, box.x - labelRoom), right: Math.min(width, box.x + box.width + labelRoom),
        top: Math.max(0, box.y - 32), bottom: Math.min(height, box.y + box.height + 32)
      };
      // Copy just the part of the canvas the map can paint, including its clouds and labels.
      var left = Math.floor(Math.max(0, Math.min(box.x - cloudRadius, labelArea.left)) * dpr);
      var top = Math.floor(Math.max(0, box.y - cloudRadius) * dpr);
      var right = Math.ceil(Math.min(width, Math.max(box.x + box.width + cloudRadius, labelArea.right)) * dpr);
      var bottom = Math.ceil(Math.min(height, box.y + box.height + cloudRadius) * dpr);
      var tile = { x: left / dpr, y: top / dpr, width: (right - left) / dpr, height: (bottom - top) / dpr };
      rest.width = right - left;
      rest.height = bottom - top;
      base.setTransform(dpr, 0, 0, dpr, -left, -top);
      chart = {
        stars: stars, links: links, home: options.home ? byID.get(options.home) : null, width: width, height: height,
        phone: phone, dpr: dpr, box: box, tile: tile, labelArea: labelArea, cloudRadius: cloudRadius, range: range,
        currentFont: currentFont, neighbourFont: neighbourFont, ink: style.getPropertyValue("--ink-1").trim()
      };
      stars.forEach(function (star) { star.cloud = cloud(ctx, star, cloudRadius); });
      prepareLinks(links, dpr);
      drawRest();
      if (atHome) pointer = light = chart.home;
      current = nearest(returning ? light : pointer, hitRadius);
      selectedAt = -Infinity;
      labels = placeNames();
      return true;
    }

    function nearest(p, range) {
      if (!p) return null;
      var best = null, limit = range * range;
      chart.stars.forEach(function (star) {
        var d = distanceSquared(star, p);
        if (d > limit || (d === limit && best)) return;
        best = star;
        limit = d;
      });
      return best;
    }

    function trackLight(now, dt) {
      if (reduced.matches) {
        light = pointer;
      } else if (returning) {
        var progress = easeOut((now - returning.start) / 600);
        light = between(returning.from, chart.home, progress);
        if (progress === 1) {
          returning = null;
          atHome = true;
          pointer = light = chart.home;
        }
      } else {
        // A lit chart has no light at rest, so the first light comes on where the pointer is.
        light = !light || !pointer || distanceSquared(light, pointer) < 0.01
          ? pointer : between(light, pointer, -Math.expm1(-dt / 90));
      }
      var next = nearest(returning ? light : pointer, hitRadius);
      if (next !== current) {
        current = next;
        selectedAt = now;
        labels = placeNames();
      }
      return !!returning || light !== pointer;
    }

    function lightChart(now, snap) {
      var range = chart.range;
      var transitioning = false;
      function falloff(p) { return light ? Math.exp(-distanceSquared(p, light) / (range * range)) : 0; }
      function update(item, value) {
        if (snap || reduced.matches) {
          item.light = item.target = value;
          item.started = -Infinity;
          return;
        }
        if (Math.abs(value - item.target) > 0.001) {
          // Follow the moving light without restarting a brightness change every frame.
          if (now - item.started >= 160) {
            item.started = now;
            item.fromLight = item.light;
          }
          item.target = value;
        }
        var fraction = easeOut((now - item.started) / 160);
        item.light = fraction === 1 ? item.target : mix(item.fromLight, item.target, fraction);
        transitioning = transitioning || fraction < 1;
      }
      chart.stars.forEach(function (star) {
        // On a lit chart every star is at the end of a lit link, so each holds the linked stars' floor.
        var floor = star === current ? 1 : lit || (current && current.neighbours.has(star)) ? litFloor : 0;
        update(star, Math.max(floor, falloff(star)));
      });
      chart.links.forEach(function (link) { update(link, falloff(link.mid)); });
      return transitioning;
    }

    function active() { return inView && !document.hidden; }

    function wake() {
      if (frame === null && active() && data && ready) frame = window.requestAnimationFrame(tick);
    }

    function tick(now) {
      frame = null;
      var resized = false;
      if (needsLayout) {
        var bounds = canvas.getBoundingClientRect();
        if (!bounds.width || !bounds.height) return;
        resized = layout(bounds);
        needsLayout = false;
      }
      var moving = trackLight(now, lastFrame === null ? 1000 / 60 : now - lastFrame);
      var fading = lightChart(now, resized);
      var animating = moving || fading || (!reduced.matches && current && now - selectedAt < 240);
      if (resized || needsPaint || animating || wasAnimating) draw(now);
      needsPaint = false;
      wasAnimating = animating;
      var opacity = reduced.matches ? 1 : Math.min(1, (now - fadeStart) / 400);
      canvas.style.opacity = opacity;
      if (animating || opacity < 1) {
        lastFrame = now;
        wake();
      } else {
        lastFrame = null;
      }
    }

    function clearReturn() {
      window.clearTimeout(returnTimer);
      returnTimer = leaveAt = returning = null;
    }

    function armReturn() {
      if (!active() || leaveAt === null || returnTimer !== null) return;
      returnTimer = window.setTimeout(function () {
        returnTimer = leaveAt = null;
        if (lit) {
          // Back to the path at rest: the light goes out and the stars ease back to the path's floor.
          atHome = true;
          pointer = light = null;
          needsPaint = true;
        } else {
          returning = { from: light, start: performance.now() };
        }
        wake();
      }, Math.max(0, leaveAt - performance.now()));
    }

    function suspendOrWake() {
      if (active()) {
        armReturn();
        wake();
      } else {
        window.cancelAnimationFrame(frame);
        window.clearTimeout(returnTimer);
        frame = lastFrame = returnTimer = null;
        touch = linkPointer = null;
      }
    }

    function resize() {
      needsLayout = true;
      wake();
    }

    function local(event) {
      var bounds = canvas.getBoundingClientRect();
      return { x: event.clientX - bounds.left, y: event.clientY - bounds.top };
    }

    function setPointer(point, radius) {
      clearReturn();
      atHome = false;
      pointer = point;
      hitRadius = radius;
      needsPaint = true;
      wake();
    }

    function onLink(event) {
      return event.target.closest("a, button, .badge");
    }

    host.addEventListener("pointerdown", function (event) {
      if (onLink(event)) {
        linkPointer = event.pointerId;
        return;
      }
      if (!chart || !active() || event.pointerType !== "touch" || !event.isPrimary) return;
      var point = local(event);
      if (point.x < 0 || point.x > chart.width || point.y < 0 || point.y > chart.height) return;
      touch = { id: event.pointerId, start: point, dragging: false };
    });

    host.addEventListener("pointermove", function (event) {
      if (!chart || !active() || event.pointerId === linkPointer || onLink(event)) return;
      var point = local(event);
      if (event.pointerType !== "touch") {
        var area = chart.labelArea;
        if (point.x < area.left - 40 || point.x > area.right + 40 || point.y < area.top - 40 || point.y > area.bottom + 40) {
          away();
          return;
        }
        setPointer(point, 56);
        return;
      }
      if (!touch || touch.id !== event.pointerId) return;
      if (!touch.dragging) {
        var dx = Math.abs(point.x - touch.start.x), dy = Math.abs(point.y - touch.start.y);
        if (Math.max(dx, dy) < 8) return;
        if (dx <= dy) {
          touch = null;
          return;
        }
        touch.dragging = true;
        host.setPointerCapture(event.pointerId);
      }
      setPointer(point, 44);
    });

    function finishTouch(event) {
      if (event.pointerId === linkPointer) linkPointer = null;
      if (!touch || touch.id !== event.pointerId) return;
      if (event.type === "pointerup") {
        var point = local(event);
        var box = chart.box;
        var tap = Math.max(Math.abs(point.x - touch.start.x), Math.abs(point.y - touch.start.y)) < 8;
        if (touch.dragging || (tap && point.x >= box.x && point.x <= box.x + box.width &&
            point.y >= box.y && point.y <= box.y + box.height && nearest(point, 44))) {
          setPointer(point, 44);
        }
      }
      touch = null;
    }

    host.addEventListener("pointerup", finishTouch);
    host.addEventListener("pointercancel", finishTouch);
    function away() {
      if (!chart || atHome || reduced.matches || leaveAt !== null || returning) return;
      leaveAt = performance.now() + 1200;
      armReturn();
    }

    host.addEventListener("pointerleave", function (event) {
      if (event.pointerId === linkPointer) linkPointer = null;
      if (event.pointerType !== "touch") away();
    });

    reduced.addEventListener("change", function () {
      if (reduced.matches) {
        if (leaveAt !== null || returning) pointer = light;
        clearReturn();
        if (fadeStart !== null) fadeStart = -Infinity;
      }
      needsPaint = true;
      wake();
    });
    new IntersectionObserver(function (entries) {
      inView = entries[0].isIntersecting;
      suspendOrWake();
    }).observe(host);
    new ResizeObserver(resize).observe(canvas);
    window.addEventListener("resize", resize);
    document.addEventListener("visibilitychange", suspendOrWake);
    if (!ready) window.addEventListener("load", function () {
      ready = true;
      fadeStart = performance.now();
      wake();
    }, { once: true });

    return {
      setData: function (map) {
        data = map;
        chart = null;
        current = null;
        labels = [];
        clearReturn();
        atHome = true;
        needsLayout = needsPaint = true;
        wake();
      }
    };
  }

  /* StarMap.draw(canvas, chart): draws a chart in starmap.json's own shape, { aspect, stars: [{ id, title, key,
     color: "#rrggbb", position: { x, y } }], links: [{ from, to, curve? }] }, with positions from 0 to 1 across and
     down the map's box. The box is the canvas's parent element, fitted at the chart's aspect; the canvas may overhang
     it so the clouds aren't cut at the box's edge, and names stay inside the box. With no chart.home the whole chart
     is lit as a path. Drawing again on the same canvas replaces its chart. */
  var drawn = new WeakMap();
  window.StarMap = {
    draw: function (canvas, chart) {
      var map = drawn.get(canvas);
      if (!map) {
        var frame = canvas.parentElement;
        map = create(canvas, frame, {
          home: chart.home || null,
          box: function (width, height, phone, style, aspect, bounds) {
            var f = frame.getBoundingClientRect();
            var w = Math.min(f.width, f.height * aspect);
            return {
              x: f.left - bounds.left + (f.width - w) / 2, y: f.top - bounds.top + (f.height - w / aspect) / 2,
              width: w, height: w / aspect
            };
          },
          labelArea: function (box) {
            return { left: box.x, right: box.x + box.width, top: box.y, bottom: box.y + box.height };
          }
        });
        if (!map) return;
        drawn.set(canvas, map);
      }
      map.setData(chart);
    }
  };

  // The hero: the demo library's map, Velvet Static lit at rest.
  var hero = document.querySelector(".hero");
  var heroCanvas = hero && hero.querySelector(".sky-map");
  if (!heroCanvas) return;
  var heroMap = create(heroCanvas, hero, {
    home: "demo:velvet-static",
    box: function (width, height, phone, style, aspect) {
      var mapTop = parseFloat(style.getPropertyValue("--map-top")) || (phone ? 0.05 : 0.06);
      var mapHeight = parseFloat(style.getPropertyValue("--map-height")) || (phone ? 0.51 : 0.46);
      var w = Math.min(width * (phone ? 0.90 : 1), height * mapHeight * aspect);
      return { x: (width - w) / 2, y: height * mapTop, width: w, height: w / aspect };
    }
  });
  if (!heroMap) return;

  fetch("starmap.json", { mode: "same-origin", credentials: "omit" })
    .then(function (response) { return response.ok ? response.json() : null; })
    .then(function (map) {
      if (!map || !map.stars.some(function (star) { return star.id === "demo:velvet-static"; })) return;
      heroMap.setData(map);
    })
    .catch(function () { /* The night-sky picture stands on its own. */ });
})();
