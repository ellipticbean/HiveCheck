# frozen_string_literal: true

module HiveCheck
  module Reports
    # A single self-contained HTML page. The whole library is drawn as a shelf of album
    # spines at the top; below it, the albums that need work, as a checklist.
    class Html
      def initialize(result)
        @result = result
      end

      def write(path)
        File.binwrite(path, render)
        path
      end

      def render
        TEMPLATE.sub("%%TITLE%%") { escape(title) }.sub("%%DATA%%") { safe_json(data) }
      end

      private

      def title
        "HiveCheck report - #{Time.now.strftime("%b %-d, %Y")}"
      end

      def data
        r = @result
        problems = r.albums_with_issues
        index = problems.each_with_index.to_h { |album, i| [album.object_id, i] }
        {
          version: VERSION,
          generated: Time.now.strftime("%B %-d, %Y at %-I:%M %p"),
          roots: r.roots.map { |root| HiveCheck.display_path(root) },
          tracks: r.track_count,
          albums: r.albums.size,
          seconds: r.seconds.round,
          unsupported: r.unsupported,
          checks: CHECKS.values.map do |c|
            { id: c.id, title: c.title, severity: c.severity, fix: c.fix }
          end,
          problemAlbums: problems.map do |album|
            {
              artist: album.artist,
              name: album.name,
              folder: HiveCheck.display_path(album.folder),
              tracks: album.tracks.size,
              rank: album.worst_rank,
              issues: album.issues.map do |issue|
                { check: issue.check.id, message: issue.message, files: issue.files.map { |f| File.basename(f) } }
              end,
            }
          end,
          # Every album A to Z, for the shelf: [artist, album, tracks, worst severity or nil, index in problemAlbums or -1]
          shelf: r.albums.sort_by { |a| [shelf_key(a.artist), shelf_key(a.name)] }.map do |album|
            worst = album.issues.min_by { |i| SEVERITY_RANK[i.severity] }&.severity
            [album.artist, album.name, album.tracks.size, worst, index.fetch(album.object_id, -1)]
          end,
        }
      end

      # Sort the way a record shop would: ignore case, punctuation and a leading "The".
      def shelf_key(text)
        text.to_s.downcase.sub(/\A(?:the|a|an)\s+/, "").gsub(/[^\p{Alnum}\s]/, "")
      end

      # Data goes inside a <script> tag, so nothing in it may close that tag early.
      def safe_json(value)
        JSON.generate(value).gsub("</", "<\\/").gsub("\u2028", "\\u2028").gsub("\u2029", "\\u2029")
      end

      def escape(text)
        text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub('"', "&quot;")
      end

      TEMPLATE = <<~'HTML'
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>%%TITLE%%</title>
        <style>
          :root {
            --paper: #e6e9ec; --sheet: #f3f5f7; --ink: #1c2128; --ink-2: #545d69; --rule: #c4cad2;
            --rack: #2a2521; --ledge: #5c4c3f;
            --problem: #c2352b; --fix: #c7861a; --note: #7a8794; --link: #1d5ba6;
            --type: Bahnschrift, "DIN Alternate", "Roboto Condensed", "Arial Narrow", Arial, sans-serif;
            --type-narrow: "Bahnschrift SemiCondensed", "DIN Condensed", "Roboto Condensed", "Arial Narrow", Arial, sans-serif;
          }
          * { box-sizing: border-box; }
          html { background: var(--paper); }
          body { margin: 0; color: var(--ink); font: 15px/1.45 var(--type); }
          a { color: var(--link); }
          button, input, select { font: inherit; color: inherit; }
          :focus-visible { outline: 2px solid var(--link); outline-offset: 2px; }
          [hidden] { display: none !important; }

          .page { max-width: 1160px; margin: 0 auto; padding: 22px 24px 56px; }
          .bar { display: flex; justify-content: space-between; align-items: center; gap: 16px; }
          .brand { font-weight: 700; font-size: 17px; }
          .search { width: min(380px, 100%); padding: 8px 12px; border: 1px solid var(--rule); background: var(--sheet); border-radius: 3px; }
          .search:focus { border-color: var(--link); }
          h1 { font-family: var(--type-narrow); font-weight: 700; font-size: 46px; line-height: 1.05; margin: 28px 0 6px; overflow-wrap: anywhere; }
          .lede { margin: 0 0 22px; color: var(--ink-2); font-size: 16px; max-width: 70ch; }
          .lede strong { color: var(--ink); font-weight: 600; }

          /* The shelf: every album as a spine, A to Z */
          .rack { background: var(--rack); padding: 14px 14px 10px; border-radius: 2px; }
          .spines { --h: 46px; --gap: 10px; --unit: 1px;
            display: flex; flex-wrap: wrap; align-content: flex-start; column-gap: 1px; row-gap: var(--gap); padding-bottom: 4px;
            background: repeating-linear-gradient(to bottom, transparent 0 var(--h), var(--ledge) var(--h) calc(var(--h) + 4px), transparent calc(var(--h) + 4px) calc(var(--h) + var(--gap))); }
          .spine { display: block; height: var(--h); width: calc(var(--w) * var(--unit)); border-radius: 1px 1px 0 0; }
          .spine.has { cursor: pointer; }
          .spine.error { background: var(--problem); }
          .spine.warning { background: var(--fix); }
          .spine.info { background: #6f7b88; }
          .spine.c0 { background: #353c44; } .spine.c1 { background: #3f4750; }
          .spine.c2 { background: #2f353c; } .spine.c3 { background: #464f59; }
          .spine.found { box-shadow: 0 0 0 2px #fff; position: relative; z-index: 1; }
          @media (prefers-reduced-motion: no-preference) {
            .spine.has { transition: transform .12s; }
            .spine.has:hover { transform: translateY(-4px); }
          }
          .key { display: flex; flex-wrap: wrap; justify-content: space-between; gap: 6px 18px; margin: 10px 0 34px; color: var(--ink-2); font-size: 14px; }
          .key span { display: inline-flex; align-items: center; gap: 6px; margin-right: 16px; }
          .sw { width: 9px; height: 15px; display: inline-block; border-radius: 1px; flex: none; }

          .work { display: grid; grid-template-columns: 250px minmax(0, 1fr); gap: 36px; align-items: start; }
          .filters { position: sticky; top: 14px; max-height: calc(100vh - 28px); overflow: auto; padding: 2px 2px 2px 10px; margin-left: -10px; }
          .filters h2 { font-size: 15px; margin: 0 0 6px; }
          .filter-toggle { display: none; }
          .filters h3 { font-size: 13.5px; font-weight: 600; color: var(--ink-2); margin: 16px 0 4px; display: flex; gap: 7px; align-items: center; }
          .filters ul { list-style: none; margin: 0; padding: 0; }
          .pick { width: calc(100% + 8px); display: flex; justify-content: space-between; gap: 10px; text-align: left; border: 0; background: none;
            padding: 4px 8px; margin-left: -8px; cursor: pointer; border-radius: 2px; }
          .pick:hover { background: var(--sheet); }
          .pick[aria-pressed="true"] { background: var(--ink); color: var(--sheet); }
          .pick .n { color: var(--ink-2); font-variant-numeric: tabular-nums; }
          .pick[aria-pressed="true"] .n { color: #c9d0d8; }
          .tip { margin: 14px 0 0; padding: 10px 12px; background: var(--sheet); border-left: 3px solid var(--link); font-size: 14px; }
          .tip strong { display: block; margin-bottom: 2px; }
          .options { margin-top: 18px; padding-top: 12px; border-top: 1px solid var(--rule); display: grid; gap: 8px; font-size: 14px; }
          .options label { display: flex; gap: 8px; align-items: center; cursor: pointer; }
          .options select { padding: 4px 6px; border: 1px solid var(--rule); background: var(--sheet); border-radius: 3px; }

          .count { color: var(--ink-2); margin: 0 0 6px; font-size: 14px; }
          .albums { border-top: 2px solid var(--ink); }
          .album { display: grid; grid-template-columns: minmax(0, 1fr) auto; gap: 2px 16px; padding: 14px 0 14px 14px; border-bottom: 1px solid var(--rule); border-left: 4px solid transparent; }
          .album.error { border-left-color: var(--problem); }
          .album.warning { border-left-color: var(--fix); }
          .album.info { border-left-color: var(--note); }
          .album h3 { font-family: var(--type-narrow); font-size: 21px; font-weight: 600; margin: 0; line-height: 1.2; overflow-wrap: anywhere; }
          .by { margin: 0; color: var(--ink-2); }
          .done { grid-row: 1 / 3; grid-column: 2; align-self: start; display: flex; gap: 6px; align-items: center; font-size: 14px; color: var(--ink-2); cursor: pointer; padding: 3px 4px 0 0; }
          .done input { width: 16px; height: 16px; margin: 0; accent-color: var(--ink); }
          .issues { grid-column: 1 / -1; list-style: none; margin: 8px 0 0; padding: 0; }
          .issues > li { display: grid; grid-template-columns: 12px minmax(0, 1fr); gap: 8px; padding: 3px 0; }
          .issues > li::before { content: ""; width: 8px; height: 8px; margin-top: 6px; border-radius: 1px; background: var(--note); }
          .issues > li.error::before { background: var(--problem); }
          .issues > li.warning::before { background: var(--fix); }
          .issues strong { font-weight: 600; }
          .issues details { color: var(--ink-2); font-size: 14px; }
          .issues summary { cursor: pointer; width: fit-content; }
          .issues details ul { margin: 4px 0 2px; padding-left: 18px; }
          .where { grid-column: 1 / -1; display: flex; gap: 12px; align-items: baseline; margin: 6px 0 0; color: var(--ink-2); font-size: 13.5px; font-weight: 300; min-width: 0; }
          .where span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
          .copy { border: 0; background: none; padding: 0; color: var(--link); text-decoration: underline; cursor: pointer; flex: none; font-size: 13.5px; font-weight: 400; }
          .album.is-done { opacity: .55; }
          .album.is-done .issues, .album.is-done .where { display: none; }
          .album.is-done h3 { text-decoration: line-through; }
          .empty { padding: 40px 0; color: var(--ink-2); }
          .more { margin: 18px 0 0; padding: 8px 16px; border: 1px solid var(--ink); background: none; border-radius: 3px; cursor: pointer; }
          .more:hover { background: var(--sheet); }
          footer { margin-top: 48px; padding-top: 12px; border-top: 1px solid var(--rule); color: var(--ink-2); font-size: 13.5px; }

          @media (max-width: 820px) {
            .page { padding: 16px 16px 40px; }
            .work { grid-template-columns: 1fr; gap: 24px; }
            .filters { position: static; max-height: none; margin: 0; padding: 0; }
            .filter-toggle { display: block; width: 100%; text-align: left; padding: 9px 12px; border: 1px solid var(--rule); background: var(--sheet); border-radius: 3px; cursor: pointer; }
            .filters:not(.open) .filter-body { display: none; }
            .filters.open .filter-body { margin-top: 16px; }
            h1 { font-size: 34px; }
            .bar { flex-wrap: wrap; }
            .search { width: 100%; }
            .rack { padding: 10px 10px 6px; }
            .spines { --h: 26px; --gap: 7px; --unit: .6px; }
          }
        </style>
        </head>
        <body>
        <div class="page">
          <div class="bar">
            <div class="brand">HiveCheck</div>
            <input class="search" type="search" id="search" placeholder="Find an album, artist or folder" aria-label="Find an album, artist or folder">
          </div>

          <h1 id="heading"></h1>
          <p class="lede" id="lede"></p>

          <div class="rack" aria-hidden="true"><div class="spines" id="spines"></div></div>
          <div class="key" id="key"></div>

          <div class="work">
            <aside class="filters" id="filters" aria-label="Filters">
              <button class="filter-toggle" type="button" id="filterToggle" aria-expanded="false" aria-controls="filterBody">Filter and sort</button>
              <div class="filter-body" id="filterBody">
              <h2>Show</h2>
              <ul><li><button class="pick" type="button" id="all" aria-pressed="true"><span>Everything to look at</span><span class="n" id="allCount"></span></button></li></ul>
              <div id="groups"></div>
              <div id="tip"></div>
              <div class="options">
                <label><input type="checkbox" id="showNotes" checked> Include heads-ups</label>
                <label><input type="checkbox" id="hideDone"> Hide albums marked done</label>
                <label>Order <select id="sort">
                  <option value="rank">Most serious first</option>
                  <option value="artist">Artist, A to Z</option>
                  <option value="issues">Most issues first</option>
                </select></label>
              </div>
              </div>
            </aside>

            <main>
              <p class="count" id="count" aria-live="polite"></p>
              <div class="albums" id="albums"></div>
              <button class="more" id="more" type="button" hidden>Show more albums</button>
            </main>
          </div>

          <footer id="footer"></footer>
        </div>

        <script type="application/json" id="data">%%DATA%%</script>
        <script>
        (() => {
          const data = JSON.parse(document.getElementById("data").textContent);
          const checks = Object.fromEntries(data.checks.map(c => [c.id, c]));
          const rank = { error: 0, warning: 1, info: 2 };
          const groupNames = { error: "Problems", warning: "Worth fixing", info: "Heads-ups" };
          const colorVar = { error: "var(--problem)", warning: "var(--fix)", info: "var(--note)" };
          const $ = id => document.getElementById(id);
          const el = (tag, props = {}, ...children) => {
            const node = Object.assign(document.createElement(tag), props);
            for (const child of children) if (child != null) node.append(child);
            return node;
          };
          const sw = color => { const s = el("i", { className: "sw" }); s.style.background = color; return s; };
          const fmt = n => n.toLocaleString();
          const plural = (n, word, many = word + "s") => `${fmt(n)} ${n === 1 ? word : many}`;

          let active = null, limit = 60;

          // Albums ticked off as done are remembered in this browser.
          const storeKey = "hivecheck-done:" + data.roots.join("|");
          let done = new Set();
          try { done = new Set(JSON.parse(localStorage.getItem(storeKey) || "[]")); } catch { /* storage unavailable */ }
          const saveDone = () => { try { localStorage.setItem(storeKey, JSON.stringify([...done])); } catch { /* ignore */ } };
          const keyOf = a => `${a.folder}\n${a.artist}\n${a.name}`;

          $("heading").textContent = data.roots.join(", ");
          const lede = $("lede");
          lede.append(`${plural(data.tracks, "track")} in ${plural(data.albums, "album")}. `);
          lede.append(el("strong", { textContent: data.problemAlbums.length
            ? `${fmt(data.problemAlbums.length)} ${data.problemAlbums.length === 1 ? "needs" : "need"} a look.`
            : "Nothing needs fixing." }));
          lede.append(` Checked ${data.generated}.`);

          // The shelf
          const spines = $("spines");
          const shade = s => { let h = 0; for (const ch of s) h = (h * 31 + ch.charCodeAt(0)) >>> 0; return "c" + (h % 4); };
          const frag = document.createDocumentFragment();
          for (const [artist, name, tracks, worst, idx] of data.shelf) {
            const spine = el("span", { className: `spine ${worst || shade(artist + name)}${idx >= 0 ? " has" : ""}`,
              title: `${artist}: ${name}${worst ? "" : " (nothing to fix)"}` });
            spine.style.setProperty("--w", 2 + Math.min(Math.max(tracks, 1), 7));
            spine.dataset.idx = idx;
            frag.append(spine);
          }
          spines.append(frag);
          spines.addEventListener("click", e => {
            const idx = Number(e.target.dataset?.idx ?? -1);
            if (idx < 0) return;
            const album = data.problemAlbums[idx];
            for (const s of spines.querySelectorAll(".found")) s.classList.remove("found");
            e.target.classList.add("found");
            if (album.rank === 2) $("showNotes").checked = true;
            active = null; limit = 60;
            $("search").value = album.name;
            render();
            $("count").scrollIntoView({ behavior: "smooth", block: "start" });
          });

          const tally = { error: 0, warning: 0, info: 0 };
          for (const entry of data.shelf) if (entry[3]) tally[entry[3]]++;
          const clean = data.shelf.length - tally.error - tally.warning - tally.info;
          $("key").append(
            el("div", {},
              el("span", {}, sw(colorVar.error), `Has a problem (${fmt(tally.error)})`),
              el("span", {}, sw(colorVar.warning), `Worth fixing (${fmt(tally.warning)})`),
              el("span", {}, sw("#6f7b88"), `Heads-ups only (${fmt(tally.info)})`),
              el("span", {}, sw("#3f4750"), `Nothing to fix (${fmt(clean)})`)),
            el("div", { textContent: "Every album, A to Z. Wider spines have more tracks. Click a colored one to find it." }));

          // Filters
          const counts = {};
          for (const a of data.problemAlbums) for (const id of new Set(a.issues.map(i => i.check))) counts[id] = (counts[id] || 0) + 1;
          const buttons = [$("all")];
          for (const sev of ["error", "warning", "info"]) {
            const found = data.checks.filter(c => c.severity === sev && counts[c.id]).sort((a, b) => counts[b.id] - counts[a.id]);
            if (!found.length) continue;
            const list = el("ul");
            for (const c of found) {
              const b = el("button", { className: "pick", type: "button" },
                el("span", { textContent: c.title }), el("span", { className: "n", textContent: fmt(counts[c.id]) }));
              b.dataset.check = c.id;
              b.setAttribute("aria-pressed", "false");
              buttons.push(b);
              list.append(el("li", {}, b));
            }
            $("groups").append(el("div", { className: `group g-${sev}` }, el("h3", {}, sw(colorVar[sev]), groupNames[sev]), list));
          }
          for (const b of buttons) b.addEventListener("click", () => { active = b.dataset.check || null; limit = 60; render(); });
          $("filterToggle").addEventListener("click", () => {
            const open = $("filters").classList.toggle("open");
            $("filterToggle").setAttribute("aria-expanded", String(open));
          });

          const copy = async (text, button) => {
            try { await navigator.clipboard.writeText(text); }
            catch {
              const area = el("textarea", { value: text });
              document.body.append(area); area.select(); document.execCommand("copy"); area.remove();
            }
            button.textContent = "Copied";
            setTimeout(() => (button.textContent = "Copy folder path"), 1400);
          };

          const row = album => {
            const showNotes = $("showNotes").checked;
            const issues = album.issues
              .filter(i => (showNotes || checks[i.check].severity !== "info") && (!active || i.check === active))
              .sort((a, b) => rank[checks[a.check].severity] - rank[checks[b.check].severity]);
            const worst = album.issues.map(i => checks[i.check].severity).sort((a, b) => rank[a] - rank[b])[0];
            const key = keyOf(album);
            const article = el("article", { className: `album ${worst}${done.has(key) ? " is-done" : ""}` });
            const box = el("input", { type: "checkbox", checked: done.has(key) });
            box.addEventListener("change", () => {
              box.checked ? done.add(key) : done.delete(key);
              saveDone();
              article.classList.toggle("is-done", box.checked);
              if ($("hideDone").checked) render(); else updateCount();
            });
            const list = el("ul", { className: "issues" });
            for (const issue of issues) {
              const check = checks[issue.check];
              const body = el("div", {}, el("strong", { textContent: check.title }), `. ${issue.message}`);
              if (issue.files.length) {
                body.append(el("details", {}, el("summary", { textContent: plural(issue.files.length, "file") }),
                  el("ul", {}, ...issue.files.map(f => el("li", { textContent: f })))));
              }
              list.append(el("li", { className: check.severity }, body));
            }
            const copyButton = el("button", { className: "copy", type: "button", textContent: "Copy folder path" });
            copyButton.addEventListener("click", () => copy(album.folder, copyButton));
            article.append(
              el("h3", { textContent: album.name }),
              el("label", { className: "done" }, box, "Done"),
              el("p", { className: "by", textContent: `${album.artist}, ${plural(album.tracks, "track")}` }),
              list,
              el("p", { className: "where" }, el("span", { textContent: album.folder, title: album.folder }), copyButton));
            return article;
          };

          const relevant = a => a.issues.filter(i => $("showNotes").checked || checks[i.check].severity !== "info");
          let shown = [];
          const updateCount = () => {
            const everything = data.problemAlbums.filter(a => relevant(a).length);
            const doneCount = everything.filter(a => done.has(keyOf(a))).length;
            $("count").textContent = shown.length
              ? `Showing ${fmt(Math.min(limit, shown.length))} of ${plural(shown.length, "album")}.` + (doneCount ? ` ${fmt(doneCount)} marked done.` : "")
              : "";
          };

          const render = () => {
            const query = $("search").value.trim().toLowerCase();
            const showNotes = $("showNotes").checked;
            const hideDone = $("hideDone").checked;
            if (!showNotes && active && checks[active].severity === "info") active = null;
            for (const b of buttons) b.setAttribute("aria-pressed", String((b.dataset.check || null) === active));
            for (const g of document.querySelectorAll(".g-info")) g.hidden = !showNotes;
            if (!query) for (const s of spines.querySelectorAll(".found")) s.classList.remove("found");

            const everything = data.problemAlbums.filter(a => relevant(a).length);
            $("allCount").textContent = fmt(everything.length);
            shown = everything.filter(a => {
              if (active && !relevant(a).some(i => i.check === active)) return false;
              if (hideDone && done.has(keyOf(a))) return false;
              return !query || `${a.artist} ${a.name} ${a.folder}`.toLowerCase().includes(query);
            });
            const byName = (a, b) => a.artist.localeCompare(b.artist) || a.name.localeCompare(b.name);
            const sort = $("sort").value;
            if (sort === "artist") shown.sort(byName);
            else if (sort === "issues") shown.sort((a, b) => b.issues.length - a.issues.length || byName(a, b));
            else shown.sort((a, b) => a.rank - b.rank || b.issues.length - a.issues.length || byName(a, b));

            $("albums").replaceChildren(...shown.slice(0, limit).map(row));
            if (!shown.length) {
              $("albums").append(el("p", { className: "empty", textContent: data.problemAlbums.length
                ? "No albums match. Clear the search or pick another filter."
                : "Every album looks good. Nothing to fix." }));
            }
            $("more").hidden = shown.length <= limit;
            updateCount();

            $("filterToggle").textContent = active ? `Filter and sort (showing ${checks[active].title.toLowerCase()})` : "Filter and sort";
            $("tip").replaceChildren(...(active
              ? [el("p", { className: "tip" }, el("strong", { textContent: "How to fix it" }), checks[active].fix)]
              : []));
          };

          $("more").addEventListener("click", () => { limit += 120; render(); });
          $("search").addEventListener("input", () => { limit = 60; render(); });
          for (const id of ["showNotes", "hideDone", "sort"]) $(id).addEventListener("change", () => { limit = 60; render(); });

          const skipped = Object.entries(data.unsupported).map(([ext, n]) => `.${ext} (${fmt(n)})`).join(", ");
          $("footer").textContent = `HiveCheck ${data.version}. The scan took ${plural(data.seconds, "second")}.` +
            (skipped ? ` Skipped files in formats it can't read yet: ${skipped}.` : "") +
            " HiveCheck only reads your files. It never changes them.";
          render();
        })();
        </script>
        </body>
        </html>
      HTML
    end
  end
end
