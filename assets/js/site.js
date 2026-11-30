/* Contoso Cloud PKI VPN lab - router, click-through navigation, animated diagrams */
(function () {
  "use strict";
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var $$ = function (s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); };
  var chapters = $$("section.chapter");
  var ids = chapters.map(function (c) { return c.id; });
  var visited = {};
  try { visited = JSON.parse(localStorage.getItem("cpki-visited") || "{}"); } catch (e) {}

  /* ---------- theme ---------- */
  var themeBtn = $("#themeBtn");
  function setTheme(t) { document.documentElement.setAttribute("data-theme", t); try { localStorage.setItem("cpki-theme", t); } catch (e) {} if (themeBtn) themeBtn.textContent = t === "dark" ? "Light" : "Dark"; }
  setTheme((function () { try { return localStorage.getItem("cpki-theme"); } catch (e) { return null; } })() || "light");
  if (themeBtn) themeBtn.onclick = function () { setTheme(document.documentElement.getAttribute("data-theme") === "dark" ? "light" : "dark"); };

  /* ---------- router ---------- */
  function show(id, push) {
    if (ids.indexOf(id) < 0) id = ids[0];
    chapters.forEach(function (c) { c.hidden = c.id !== id; });
    var cur = document.getElementById(id);
    cur.classList.remove("chapter"); void cur.offsetWidth; cur.classList.add("chapter");
    $$("nav.side a.item").forEach(function (a) {
      var on = a.getAttribute("href") === "#" + id;
      a.classList.toggle("on", on);
      if (visited[a.getAttribute("href").slice(1)]) a.classList.add("done");
    });
    visited[id] = 1; try { localStorage.setItem("cpki-visited", JSON.stringify(visited)); } catch (e) {}
    var i = ids.indexOf(id);
    var bar = $(".progress b"); if (bar) bar.style.width = Math.round(((i + 1) / ids.length) * 100) + "%";
    if (push !== false && location.hash !== "#" + id) history.pushState(null, "", "#" + id);
    document.title = (cur.getAttribute("data-title") || "") + " · Contoso Cloud PKI VPN lab";
    window.scrollTo({ top: 0, behavior: "smooth" });
    document.body.classList.remove("navopen");
    $$(".diagram", cur).forEach(function (d) { if (d._dg) d._dg.go(0); });
  }
  window.addEventListener("popstate", function () { show(location.hash.slice(1), false); });
  $$("nav.side a.item, a.jump").forEach(function (a) {
    a.addEventListener("click", function (e) { var h = a.getAttribute("href"); if (h && h[0] === "#") { e.preventDefault(); show(h.slice(1)); } });
  });
  function step(delta) {
    var cur = chapters.filter(function (c) { return !c.hidden; })[0];
    var i = ids.indexOf(cur.id) + delta;
    if (i >= 0 && i < ids.length) show(ids[i]);
  }
  /* pager */
  chapters.forEach(function (c, i) {
    var p = document.createElement("div"); p.className = "pager";
    if (i > 0) p.innerHTML += '<a href="#' + ids[i - 1] + '" class="jump pv"><small>Previous</small>&larr; ' + chapters[i - 1].getAttribute("data-title") + "</a>";
    else p.innerHTML += "<span style='flex:1'></span>";
    if (i < ids.length - 1) p.innerHTML += '<a href="#' + ids[i + 1] + '" class="jump nx"><small>Next</small>' + chapters[i + 1].getAttribute("data-title") + " &rarr;</a>";
    c.appendChild(p);
    var h = document.createElement("div"); h.className = "kbd-hint"; h.innerHTML = "Keyboard: <kbd>&larr;</kbd> <kbd>&rarr;</kbd> chapters &middot; <kbd>M</kbd> menu &middot; in a diagram press <kbd>Space</kbd> for the next build";
    c.appendChild(h);
    $$("a.jump", p).forEach(function (a) { a.addEventListener("click", function (e) { e.preventDefault(); show(a.getAttribute("href").slice(1)); }); });
  });
  document.addEventListener("keydown", function (e) {
    if (/input|textarea|select/i.test(e.target.tagName)) return;
    if (e.key === "ArrowRight") step(1);
    else if (e.key === "ArrowLeft") step(-1);
    else if (e.key === "m" || e.key === "M") document.body.classList.toggle("navopen");
    else if (e.key === " " ) {
      var cur = chapters.filter(function (c) { return !c.hidden; })[0];
      var d = $(".diagram", cur); if (d && d._dg) { e.preventDefault(); d._dg.next(); }
    } else if (e.key === "Escape") $(".lightbox").classList.remove("on");
  });
  var burger = $(".burger"); if (burger) burger.onclick = function () { document.body.classList.toggle("navopen"); };

  /* ---------- copy buttons ---------- */
  $$("pre").forEach(function (pre) {
    if (pre.classList.contains("nocopy")) return;
    var b = document.createElement("button"); b.className = "copy"; b.textContent = "Copy";
    b.onclick = function () {
      var txt = pre.querySelector("code") ? pre.querySelector("code").innerText : pre.innerText.replace(/Copy$/, "");
      (navigator.clipboard ? navigator.clipboard.writeText(txt) : Promise.reject()).then(function () { b.textContent = "Copied"; setTimeout(function () { b.textContent = "Copy"; }, 1400); }, function () { b.textContent = "Select + copy"; });
    };
    pre.appendChild(b);
  });

  /* ---------- lightbox ---------- */
  var lb = $(".lightbox");
  $$("figure.shot img").forEach(function (img) {
    img.addEventListener("click", function () {
      $("img", lb).src = img.src; $("p", lb).textContent = img.alt || ""; lb.classList.add("on");
    });
  });
  lb.addEventListener("click", function () { lb.classList.remove("on"); });

  /* ---------- diagrams ---------- */
  var NS = "http://www.w3.org/2000/svg";
  function el(tag, attrs, parent) {
    var e = document.createElementNS(NS, tag);
    for (var k in attrs) if (attrs[k] !== undefined && attrs[k] !== null) e.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(e);
    return e;
  }
  var GRP = {
    azure: { fill: "rgba(0,120,212,.045)", stroke: "#0078d4", dash: "" },
    vnet: { fill: "rgba(73,197,177,.07)", stroke: "#2b9a88", dash: "6 4" },
    subnet: { fill: "rgba(255,255,255,.55)", stroke: "#8a8886", dash: "3 3" },
    ms: { fill: "rgba(134,97,197,.06)", stroke: "#8661c5", dash: "" },
    net: { fill: "rgba(199,80,0,.05)", stroke: "#c75000", dash: "6 4" },
    dev: { fill: "rgba(16,124,16,.05)", stroke: "#107c10", dash: "" },
    plain: { fill: "rgba(0,0,0,.02)", stroke: "#c8c6c4", dash: "4 4" }
  };
  function clip(cx, cy, w, h, tx, ty) {
    var dx = tx - cx, dy = ty - cy; if (!dx && !dy) return [cx, cy];
    var sx = dx ? (w / 2) / Math.abs(dx) : Infinity, sy = dy ? (h / 2) / Math.abs(dy) : Infinity, s = Math.min(sx, sy);
    return [cx + dx * s, cy + dy * s];
  }
  var DG_SEQ = 0;
  function Diagram(host, spec) {
    var self = this; this.spec = spec; var uid = spec.id + "-" + (++DG_SEQ); this.uid = uid; this.i = 0; this.timer = null; this.anim = null;
    var W = spec.w || 1100, H = spec.h || 600;
    var svg = el("svg", { viewBox: "0 0 " + W + " " + H, role: "img", "aria-label": spec.title || "diagram" });
    var defs = el("defs", {}, svg);
    var mk = el("marker", { id: "arr-" + uid, viewBox: "0 0 10 10", refX: 9, refY: 5, markerWidth: 7, markerHeight: 7, orient: "auto-start-reverse" }, defs);
    el("path", { d: "M0,0 L10,5 L0,10 z", fill: "#605e5c" }, mk);
    var mk2 = el("marker", { id: "arrh-" + uid, viewBox: "0 0 10 10", refX: 9, refY: 5, markerWidth: 7, markerHeight: 7, orient: "auto-start-reverse" }, defs);
    el("path", { d: "M0,0 L10,5 L0,10 z", fill: "#0078d4" }, mk2);
    this.items = {};
    (spec.groups || []).forEach(function (g) {
      var st = GRP[g.style || "plain"];
      var gg = el("g", { "class": "grp", "data-id": g.id }, svg);
      el("rect", { x: g.x, y: g.y, width: g.w, height: g.h, rx: 12, fill: st.fill, stroke: st.stroke, "stroke-width": 1.4, "stroke-dasharray": st.dash }, gg);
      if (g.icon) el("image", { href: "assets/icons/" + g.icon + ".svg", x: g.x + 10, y: g.y + 8, width: 20, height: 20 }, gg);
      var t = el("text", { x: g.x + (g.icon ? 36 : 12), y: g.y + 23, "font-size": 13, "font-weight": 600, fill: st.stroke }, gg); t.textContent = g.label || "";
      if (g.sub) { var t2 = el("text", { x: g.x + (g.icon ? 36 : 12), y: g.y + 39, "font-size": 11.5, fill: "#605e5c" }, gg); t2.textContent = g.sub; }
      self.items[g.id] = gg;
    });
    var nodePos = {};
    (spec.nodes || []).forEach(function (n) {
      var w = n.w || 132, h = n.h || (n.sub ? 92 : 78);
      nodePos[n.id] = { x: n.x, y: n.y, w: w, h: h };
      var gg = el("g", { "class": "node", "data-id": n.id }, svg);
      if (n.kind === "lane") {
        el("rect", { "class": "nbox", x: n.x - w / 2, y: n.y - h / 2, width: w, height: h, rx: 10, fill: "#fff", stroke: "#c8c6c4" }, gg);
        el("line", { "class": "lane", x1: n.x, y1: n.y + h / 2, x2: n.x, y2: n.laneEnd || H - 10 }, gg);
      } else {
        el("rect", { "class": "nbox", x: n.x - w / 2, y: n.y - h / 2, width: w, height: h, rx: 10, fill: n.fill || "#fff", stroke: n.stroke || "#c8c6c4", "stroke-width": 1.2 }, gg);
      }
      if (n.icon) el("image", { href: "assets/icons/" + n.icon + ".svg", x: n.x - 18, y: n.y - h / 2 + 8, width: 36, height: 36 }, gg);
      if (n.emoji) { var em = el("text", { x: n.x, y: n.y - h / 2 + 36, "text-anchor": "middle", "font-size": 28 }, gg); em.textContent = n.emoji; }
      var ly = n.icon || n.emoji ? n.y - h / 2 + 60 : n.y - (n.sub ? 6 : -4);
      var lines = String(n.label || "").split("\n");
      lines.forEach(function (ln, k) { var t = el("text", { x: n.x, y: ly + k * 15, "text-anchor": "middle", "font-size": 12.5, "font-weight": 600, fill: "#1b1b1b" }, gg); t.textContent = ln; });
      if (n.sub) { var s = el("text", { x: n.x, y: ly + lines.length * 15, "text-anchor": "middle", "font-size": 10.8, fill: "#605e5c" }, gg); s.textContent = n.sub; }
      self.items[n.id] = gg;
    });
    this.paths = {};
    (spec.edges || []).forEach(function (e) {
      var gg = el("g", { "class": "edge", "data-id": e.id }, svg);
      var pts;
      if (e.pts) pts = e.pts.slice();
      else {
        var A = nodePos[e.from], B = nodePos[e.to];
        var via = e.via || [];
        var first = via.length ? via[0] : [B.x, B.y], last = via.length ? via[via.length - 1] : [A.x, A.y];
        var p1 = clip(A.x, A.y, A.w + 8, A.h + 8, first[0], first[1]);
        var p2 = clip(B.x, B.y, B.w + 10, B.h + 10, last[0], last[1]);
        pts = [p1].concat(via).concat([p2]);
      }
      var d = "M" + pts.map(function (p) { return p[0].toFixed(1) + "," + p[1].toFixed(1); }).join(" L");
      var path = el("path", { d: d, "marker-end": e.both === "none" ? null : "url(#arr-" + uid + ")", "marker-start": e.both === true ? "url(#arr-" + uid + ")" : null }, gg);
      if (e.label) {
        var mid = e.lpos || [(pts[0][0] + pts[pts.length - 1][0]) / 2, (pts[0][1] + pts[pts.length - 1][1]) / 2 - 6];
        var lines = String(e.label).split("\n");
        lines.forEach(function (ln, k) {
          var bgw = ln.length * 6.1 + 10;
          el("rect", { x: mid[0] - bgw / 2, y: mid[1] - 11 + k * 14, width: bgw, height: 14, rx: 3, fill: "rgba(255,255,255,.85)" }, gg);
          var t = el("text", { x: mid[0], y: mid[1] + k * 14, "text-anchor": "middle" }, gg); t.textContent = ln;
        });
      }
      self.items[e.id] = gg; self.paths[e.id] = path;
    });
    this.packet = el("circle", { r: 6.5, fill: "#0078d4", "class": "packet", opacity: 0 }, svg);
    this.packetLabel = el("text", { "font-size": 11, "font-weight": 700, fill: "#0078d4", opacity: 0 }, svg);
    host.appendChild(svg);
    var bar = document.createElement("div"); bar.className = "dg-bar";
    bar.innerHTML = '<button class="btn sec pv" title="Previous build">&#9664;</button><button class="btn nx" title="Next build (Space)">Next &#9654;</button><button class="btn sec play" title="Auto play">Auto</button><div class="cap"></div><div class="dg-dots"></div>';
    host.appendChild(bar);
    this.cap = $(".cap", bar); this.dots = $(".dg-dots", bar);
    (spec.steps || []).forEach(function (s, k) { var i = document.createElement("i"); i.title = s.t || ""; i.onclick = function () { self.stop(); self.go(k); }; self.dots.appendChild(i); });
    $(".pv", bar).onclick = function () { self.stop(); self.go(self.i - 1); };
    $(".nx", bar).onclick = function () { self.stop(); self.next(); };
    var pb = $(".play", bar);
    pb.onclick = function () { if (self.timer) { self.stop(); } else { pb.textContent = "Pause"; self.timer = setInterval(function () { self.next(true); }, spec.auto || 5200); } };
    this.stop = function () { if (self.timer) clearInterval(self.timer); self.timer = null; pb.textContent = "Auto"; };
    host._dg = this; this.go(0);
  }
  Diagram.prototype.next = function (loop) { var n = this.spec.steps.length; this.go(this.i + 1 >= n ? (loop ? 0 : n - 1) : this.i + 1); };
  Diagram.prototype.go = function (k) {
    var steps = this.spec.steps || []; if (!steps.length) return;
    k = Math.max(0, Math.min(steps.length - 1, k)); this.i = k;
    var s = steps[k], self = this;
    var shown = {};
    for (var j = 0; j <= k; j++) (steps[j].show || []).forEach(function (id) { shown[id] = 1; });
    if (s.only) { shown = {}; s.only.forEach(function (id) { shown[id] = 1; }); }
    var hot = {}; (s.hot || []).forEach(function (id) { hot[id] = 1; }); (s.flow || []).forEach(function (id) { hot[id] = 1; });
    Object.keys(this.items).forEach(function (id) {
      var it = self.items[id];
      var vis = s.all || shown[id] || hot[id];
      it.style.opacity = vis ? "" : "0";
      it.classList.toggle("dim", !!(vis && s.focus && !hot[id]));
      it.classList.toggle("hot", !!hot[id]);
      var p = self.paths[id]; if (p) p.setAttribute("marker-end", hot[id] ? "url(#arrh-" + self.uid + ")" : "url(#arr-" + self.uid + ")");
    });
    this.cap.innerHTML = '<b>' + (k + 1) + "/" + steps.length + " &middot; " + (s.t || "") + "</b><br>" + (s.c || "");
    $$("i", this.dots).forEach(function (d, j) { d.classList.toggle("on", j === k); });
    this.flow(s.flow || [], s.tag);
  };
  Diagram.prototype.flow = function (list, tag) {
    var self = this; if (this.anim) cancelAnimationFrame(this.anim);
    this.packet.setAttribute("opacity", 0); this.packetLabel.setAttribute("opacity", 0);
    if (!list.length) return;
    var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches; if (reduce) return;
    var segs = list.map(function (id) { var p = self.paths[id]; return { p: p, len: p ? p.getTotalLength() : 0 }; }).filter(function (x) { return x.p; });
    var speed = 0.32, idx = 0, t0 = null;
    function frame(ts) {
      if (t0 === null) t0 = ts;
      var seg = segs[idx], dur = Math.max(500, seg.len / speed);
      var f = Math.min(1, (ts - t0) / dur);
      var pt = seg.p.getPointAtLength(seg.len * f);
      self.packet.setAttribute("cx", pt.x); self.packet.setAttribute("cy", pt.y); self.packet.setAttribute("opacity", 1);
      if (tag) { self.packetLabel.textContent = tag; self.packetLabel.setAttribute("x", pt.x + 9); self.packetLabel.setAttribute("y", pt.y - 9); self.packetLabel.setAttribute("opacity", 1); }
      if (f >= 1) { idx++; t0 = ts; if (idx >= segs.length) { idx = 0; t0 = ts + 650; } }
      self.anim = requestAnimationFrame(frame);
    }
    this.anim = requestAnimationFrame(frame);
  };
  $$(".diagram[data-dg]").forEach(function (host) {
    var src = document.getElementById("dg-" + host.getAttribute("data-dg"));
    if (!src) return;
    try { new Diagram(host, JSON.parse(src.textContent)); } catch (e) { host.innerHTML = "<p>Diagram failed to load: " + e + "</p>"; }
  });

  /* ---------- animated story: scenes are <g class="sc"> groups, CSS runs the motion ---------- */
  function Story(host) {
    var self = this; this.i = 0; this.timer = null;
    this.scenes = $$(".sc", host);
    var bar = document.createElement("div"); bar.className = "dg-bar";
    bar.innerHTML = '<button class="btn sec pv" title="Previous scene">&#9664;</button><button class="btn nx" title="Next scene (Space)">Next &#9654;</button><button class="btn sec play" title="Play all scenes">Auto</button><button class="btn sec rp" title="Replay this scene">&#8635;</button><div class="cap" aria-live="polite"></div><div class="dg-dots"></div>';
    host.appendChild(bar);
    this.cap = $(".cap", bar); this.dots = $(".dg-dots", bar);
    this.scenes.forEach(function (s, k) { var d = document.createElement("i"); d.title = s.getAttribute("data-t") || ""; d.onclick = function () { self.stop(); self.go(k); }; self.dots.appendChild(d); });
    $(".pv", bar).onclick = function () { self.stop(); self.go(self.i - 1); };
    $(".nx", bar).onclick = function () { self.stop(); self.next(); };
    $(".rp", bar).onclick = function () { self.go(self.i); };
    var pb = $(".play", bar);
    this.stop = function () { if (self.timer) clearTimeout(self.timer); self.timer = null; pb.textContent = "Auto"; };
    this.play = function () {
      pb.textContent = "Pause";
      (function tick() { self.timer = setTimeout(function () { self.next(true); tick(); }, +(self.scenes[self.i].getAttribute("data-dur") || 8000)); })();
    };
    pb.onclick = function () { if (self.timer) { self.stop(); } else { self.go(self.i); self.play(); } };
    host._dg = this; this.go(0);
  }
  Story.prototype.next = function (loop) { var n = this.scenes.length; this.go(this.i + 1 >= n ? (loop ? 0 : n - 1) : this.i + 1); };
  Story.prototype.go = function (k) {
    var n = this.scenes.length; k = Math.max(0, Math.min(n - 1, k)); this.i = k;
    this.scenes.forEach(function (s) { s.classList.remove("on"); });
    var s = this.scenes[k]; void s.getBoundingClientRect(); s.classList.add("on");
    this.cap.innerHTML = "<b>" + (k + 1) + "/" + n + " &middot; " + (s.getAttribute("data-t") || "") + "</b><br>" + (s.getAttribute("data-c") || "");
    $$("i", this.dots).forEach(function (d, j) { d.classList.toggle("on", j === k); });
  };
  $$(".story[data-story]").forEach(function (host) { try { new Story(host); } catch (e) { host.insertAdjacentHTML("beforeend", "<p>Story failed to load: " + e + "</p>"); } });

  show(location.hash.slice(1) || ids[0], false);
})();
