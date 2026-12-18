# frozen_string_literal: true

module HiveCheck
  module Reports
    # A single self-contained HTML page: summary, filters, search, and every album that needs work.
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
        {
          version: VERSION,
          generated: Time.now.strftime("%B %-d, %Y at %-I:%M %p"),
          roots: r.roots.map { |root| HiveCheck.display_path(root) },
          tracks: r.track_count,
          albums: r.albums.size,
          seconds: r.seconds.round(1),
          unsupported: r.unsupported,
          checks: CHECKS.values.map do |c|
            { id: c.id, title: c.title, severity: c.severity, label: SEVERITY_LABEL[c.severity], fix: c.fix }
          end,
          problemAlbums: r.albums_with_issues.map do |album|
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
        }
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
            --bg: #131210; --surface: #1c1a17; --surface-2: #24211d; --border: #34302a;
            --text: #eee8de; --muted: #a59d90; --honey: #f5bf45;
            --error: #f0605a; --warning: #f0913a; --info: #6fa8c8; --good: #7cc68a;
            --radius: 12px;
          }
          * { box-sizing: border-box; }
          body { margin: 0; background: var(--bg); color: var(--text);
            font: 15px/1.5 "Segoe UI", system-ui, -apple-system, sans-serif; }
          .wrap { max-width: 1080px; margin: 0 auto; padding: 32px 20px 64px; }
          header { display: flex; align-items: flex-end; justify-content: space-between; gap: 16px; flex-wrap: wrap; }
          .brand { font-size: 28px; font-weight: 700; letter-spacing: -0.02em; }
          .brand span { color: var(--honey); }
          .meta { color: var(--muted); font-size: 13px; }
          .meta code { color: var(--text); }
          code, .mono { font-family: Consolas, "Cascadia Mono", ui-monospace, monospace; font-size: 12.5px; }
          .tiles { display: grid; grid-template-columns: repeat(4, 1fr); gap: 12px; margin: 24px 0; }
          .tile { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius); padding: 14px 16px; }
          .tile b { display: block; font-size: 26px; font-weight: 700; }
          .tile small { color: var(--muted); }
          .tile.good b { color: var(--good); } .tile.bad b { color: var(--honey); }
          .panel { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius); padding: 16px; margin-bottom: 18px; }
          .panel h2 { font-size: 13px; text-transform: uppercase; letter-spacing: .08em; color: var(--muted); margin: 0 0 12px; font-weight: 600; }
          .legend { float: right; text-transform: none; letter-spacing: 0; font-weight: 400; display: inline-flex; gap: 6px; align-items: center; }
          .legend .dot { margin-left: 8px; }
          .chips { display: flex; flex-wrap: wrap; gap: 8px; }
          .chip { display: inline-flex; align-items: center; gap: 8px; border: 1px solid var(--border); background: var(--surface-2);
            color: var(--text); border-radius: 999px; padding: 6px 12px; font: inherit; font-size: 13.5px; cursor: pointer; }
          .chip:hover { border-color: #4a443b; }
          .chip[aria-pressed="true"] { border-color: var(--honey); background: #2d2618; }
          .chip .n { color: var(--muted); font-variant-numeric: tabular-nums; }
          .dot { width: 9px; height: 9px; border-radius: 50%; flex: none; }
          .dot.error { background: var(--error); } .dot.warning { background: var(--warning); } .dot.info { background: var(--info); }
          .toolbar { display: flex; gap: 10px; flex-wrap: wrap; align-items: center; margin: 4px 0 16px; }
          .toolbar input[type=search] { flex: 1; min-width: 220px; background: var(--surface); border: 1px solid var(--border);
            color: var(--text); border-radius: 10px; padding: 10px 14px; font: inherit; }
          .toolbar input[type=search]:focus { outline: 2px solid var(--honey); outline-offset: -1px; }
          .toolbar select, .toolbar label { background: var(--surface); border: 1px solid var(--border); color: var(--text);
            border-radius: 10px; padding: 9px 12px; font: inherit; font-size: 14px; }
          .toolbar label { display: inline-flex; gap: 8px; align-items: center; cursor: pointer; }
          .count { color: var(--muted); font-size: 13px; margin-bottom: 10px; }
          .album { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius); margin-bottom: 12px; overflow: hidden; }
          .album-head { display: flex; justify-content: space-between; gap: 12px; padding: 14px 16px 10px; align-items: flex-start; }
          .album-title { font-weight: 650; font-size: 16px; }
          .album-artist { color: var(--muted); }
          .folder { display: flex; gap: 8px; align-items: center; padding: 0 16px 10px; color: var(--muted); min-width: 0; }
          .folder code { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--muted); }
          .copy { background: none; border: 1px solid var(--border); color: var(--muted); border-radius: 6px; font-size: 12px; padding: 2px 8px; cursor: pointer; flex: none; }
          .copy:hover { color: var(--text); border-color: #4a443b; }
          .badges { display: flex; gap: 6px; flex: none; }
          .badge { font-size: 12px; border-radius: 999px; padding: 2px 9px; font-weight: 600; }
          .badge.error { background: #3a1f1d; color: #ff9a94; } .badge.warning { background: #3a2a18; color: #ffbd7a; } .badge.info { background: #1b2a33; color: #a5cde3; }
          .issues { border-top: 1px solid var(--border); }
          .issue { display: grid; grid-template-columns: 9px 1fr; gap: 12px; padding: 10px 16px; border-top: 1px solid #26231f; }
          .issue:first-child { border-top: 0; }
          .issue .dot { margin-top: 7px; }
          .issue b { font-weight: 600; }
          .issue .msg { color: #d6cfc3; }
          .issue a { color: var(--muted); font-size: 12.5px; margin-left: 6px; }
          details { margin-top: 4px; color: var(--muted); font-size: 13px; }
          details ul { margin: 6px 0 0; padding-left: 18px; }
          summary { cursor: pointer; }
          .empty { text-align: center; color: var(--muted); padding: 48px 0; }
          .fixes dt { font-weight: 600; display: flex; gap: 8px; align-items: center; margin-top: 12px; }
          .fixes dd { margin: 2px 0 0 17px; color: #d6cfc3; }
          .more { display: block; margin: 16px auto 0; background: var(--surface-2); color: var(--text); border: 1px solid var(--border);
            border-radius: 10px; padding: 10px 18px; font: inherit; cursor: pointer; }
          footer { color: var(--muted); font-size: 12.5px; margin-top: 32px; text-align: center; }
          @media (max-width: 720px) { .tiles { grid-template-columns: repeat(2, 1fr); } .album-head { flex-direction: column; } }
        </style>
        </head>
        <body>
        <div class="wrap">
          <header>
            <div>
              <div class="brand">Hive<span>Check</span></div>
              <div class="meta" id="meta"></div>
            </div>
          </header>

          <div class="tiles" id="tiles"></div>

          <div class="panel">
            <h2>What was found <span class="legend"><span class="dot error"></span>problem <span class="dot warning"></span>worth fixing <span class="dot info"></span>heads-up</span></h2>
            <div class="chips" id="checks"></div>
          </div>

          <div class="toolbar">
            <input type="search" id="search" placeholder="Search artist, album or folder" aria-label="Search">
            <select id="sort" aria-label="Sort albums">
              <option value="rank">Most serious first</option>
              <option value="artist">Artist A-Z</option>
              <option value="issues">Most issues first</option>
            </select>
            <label><input type="checkbox" id="hideInfo"> Hide heads-ups</label>
          </div>

          <div class="count" id="count"></div>
          <div id="albums"></div>
          <button class="more" id="more" hidden>Show more albums</button>

          <div class="panel fixes" style="margin-top:28px">
            <h2>How to fix each one</h2>
            <dl id="fixes"></dl>
          </div>

          <footer id="footer"></footer>
        </div>

        <script type="application/json" id="data">%%DATA%%</script>
        <script>
        (() => {
          const data = JSON.parse(document.getElementById("data").textContent);
          const checks = Object.fromEntries(data.checks.map(c => [c.id, c]));
          const el = (tag, props = {}, ...children) => {
            const node = Object.assign(document.createElement(tag), props);
            for (const child of children) if (child != null) node.append(child);
            return node;
          };
          const fmt = n => n.toLocaleString();
          const plural = (n, word) => `${fmt(n)} ${word}${n === 1 ? "" : "s"}`;

          // header and tiles
          document.getElementById("meta").append(
            "Scanned ", ...data.roots.flatMap((r, i) => [i ? ", " : "", el("code", { textContent: r })]),
            ` on ${data.generated}`);
          const clean = data.albums - data.problemAlbums.length;
          const pct = data.albums ? Math.round(clean * 100 / data.albums) : 100;
          const tile = (value, label, cls = "") => el("div", { className: `tile ${cls}` }, el("b", { textContent: value }), el("small", { textContent: label }));
          document.getElementById("tiles").append(
            tile(fmt(data.tracks), "tracks"),
            tile(fmt(data.albums), "albums"),
            tile(fmt(data.problemAlbums.length), "albums to look at", "bad"),
            tile(`${pct}%`, "albums look good", "good"));

          // counts per check
          const counts = {};
          for (const a of data.problemAlbums) for (const id of new Set(a.issues.map(i => i.check))) counts[id] = (counts[id] || 0) + 1;
          const rank = { error: 0, warning: 1, info: 2 };
          const found = data.checks.filter(c => counts[c.id]).sort((a, b) => rank[a.severity] - rank[b.severity] || counts[b.id] - counts[a.id]);

          let activeCheck = null, limit = 60;
          const chipBox = document.getElementById("checks");
          if (!found.length) chipBox.append(el("span", { textContent: "Nothing! Every album looks good." }));
          for (const c of found) {
            const chip = el("button", { className: "chip", type: "button", title: c.label },
              el("span", { className: `dot ${c.severity}` }), c.title, el("span", { className: "n", textContent: fmt(counts[c.id]) }));
            chip.setAttribute("aria-pressed", "false");
            chip.addEventListener("click", () => {
              activeCheck = activeCheck === c.id ? null : c.id;
              for (const other of chipBox.children) other.setAttribute("aria-pressed", "false");
              if (activeCheck) chip.setAttribute("aria-pressed", "true");
              limit = 60; render();
            });
            chipBox.append(chip);
          }

          // how-to-fix list
          const fixes = document.getElementById("fixes");
          for (const c of found) {
            fixes.append(el("dt", { id: `fix-${c.id}` }, el("span", { className: `dot ${c.severity}` }), c.title),
              el("dd", { textContent: c.fix }));
          }

          const copy = async (text, button) => {
            try { await navigator.clipboard.writeText(text); }
            catch {
              const area = el("textarea", { value: text });
              document.body.append(area); area.select(); document.execCommand("copy"); area.remove();
            }
            button.textContent = "Copied";
            setTimeout(() => (button.textContent = "Copy path"), 1200);
          };

          const albumCard = album => {
            const hideInfo = document.getElementById("hideInfo").checked;
            const issues = album.issues.filter(i => !(hideInfo && checks[i.check].severity === "info") && (!activeCheck || i.check === activeCheck));
            const bySeverity = { error: 0, warning: 0, info: 0 };
            for (const i of album.issues) bySeverity[checks[i.check].severity]++;
            const badges = el("div", { className: "badges" });
            const words = { error: ["problem", "problems"], warning: ["to fix", "to fix"], info: ["heads-up", "heads-ups"] };
            for (const sev of ["error", "warning", "info"]) {
              const n = bySeverity[sev];
              if (n) badges.append(el("span", { className: `badge ${sev}`, textContent: `${fmt(n)} ${words[sev][n === 1 ? 0 : 1]}` }));
            }
            const copyButton = el("button", { className: "copy", type: "button", textContent: "Copy path" });
            copyButton.addEventListener("click", () => copy(album.folder, copyButton));
            const list = el("div", { className: "issues" });
            for (const issue of issues.sort((a, b) => rank[checks[a.check].severity] - rank[checks[b.check].severity])) {
              const check = checks[issue.check];
              const body = el("div", {},
                el("b", { textContent: check.title }), " ",
                el("span", { className: "msg", textContent: issue.message }),
                el("a", { href: `#fix-${check.id}`, textContent: "how to fix" }));
              if (issue.files.length) {
                body.append(el("details", {},
                  el("summary", { textContent: plural(issue.files.length, "file") }),
                  el("ul", {}, ...issue.files.map(f => el("li", { className: "mono", textContent: f })))));
              }
              list.append(el("div", { className: "issue" }, el("span", { className: `dot ${check.severity}` }), body));
            }
            return el("article", { className: "album" },
              el("div", { className: "album-head" },
                el("div", {}, el("div", { className: "album-title", textContent: album.name }),
                  el("div", { className: "album-artist", textContent: `${album.artist} · ${plural(album.tracks, "track")}` })),
                badges),
              el("div", { className: "folder" }, el("code", { textContent: album.folder, title: album.folder }), copyButton),
              list);
          };

          const box = document.getElementById("albums");
          const more = document.getElementById("more");
          const render = () => {
            const query = document.getElementById("search").value.trim().toLowerCase();
            const hideInfo = document.getElementById("hideInfo").checked;
            const sort = document.getElementById("sort").value;
            let list = data.problemAlbums.filter(a => {
              const relevant = a.issues.filter(i => !(hideInfo && checks[i.check].severity === "info"));
              if (!relevant.length) return false;
              if (activeCheck && !relevant.some(i => i.check === activeCheck)) return false;
              return !query || `${a.artist} ${a.name} ${a.folder}`.toLowerCase().includes(query);
            });
            const byName = (a, b) => a.artist.localeCompare(b.artist) || a.name.localeCompare(b.name);
            if (sort === "artist") list.sort(byName);
            else if (sort === "issues") list.sort((a, b) => b.issues.length - a.issues.length || byName(a, b));
            else list.sort((a, b) => a.rank - b.rank || b.issues.length - a.issues.length || byName(a, b));

            box.replaceChildren(...list.slice(0, limit).map(albumCard));
            if (!list.length) box.append(el("div", { className: "empty", textContent: data.problemAlbums.length ? "No albums match." : "Nothing to fix. Your library looks great!" }));
            document.getElementById("count").textContent = list.length ? `Showing ${fmt(Math.min(limit, list.length))} of ${plural(list.length, "album")}` : "";
            more.hidden = list.length <= limit;
          };
          more.addEventListener("click", () => { limit += 120; render(); });
          for (const id of ["search", "sort", "hideInfo"]) document.getElementById(id).addEventListener("input", () => { limit = 60; render(); });

          const skipped = Object.entries(data.unsupported).map(([ext, n]) => `.${ext} (${fmt(n)})`).join(", ");
          document.getElementById("footer").textContent =
            `HiveCheck ${data.version} · scanned in ${data.seconds}s` + (skipped ? ` · skipped formats it can't read yet: ${skipped}` : "");
          render();
        })();
        </script>
        </body>
        </html>
      HTML
    end
  end
end
