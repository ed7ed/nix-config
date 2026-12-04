;;; Headless neovim syntax highlighter to 24-bit ansi.
;;;
;;; Why this exists:
;;;   Terminal previewers (lf, fzf) require ansi-colored text on stdout.
;;;   `nvimpager -c` only reads vim's legacy regex `:syntax` engine (`synID`),
;;;   so it ignores tree-sitter highlights and isolates itself from
;;;   `~/.local/share/nvim` via `NVIM_APPNAME=nvimpager`.
;;;
;;; What this does:
;;;   Runs via `nvim -l` (compiled from fennel at nix build time), loads
;;;   tree-sitter parsers/queries and an optional colorscheme, renders
;;;   tree-sitter highlights (including injections) to 24-bit ansi, and falls
;;;   back to legacy `:syntax` when no parser exists. Files with existing ansi
;;;   codes pass through untouched, and output can be capped to a preview
;;;   height for fast previews on large files.
;;;
;;; Environment variables:
;;;   NVIM_HIGHLIGHT_SITE
;;;     Path to neovim site dir (parsers/queries/pack). Defaults to
;;;     `${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site`.
;;;   NVIM_HIGHLIGHT_TREESITTER_DIR
;;;     Explicit path to `nvim-treesitter`. If unset or missing, checks
;;;     `<site>/pack/core/opt/nvim-treesitter`, then falls back to
;;;     `NVIM_HIGHLIGHT_FALLBACK_TREESITTER` (bundled by the nix package).
;;;   NVIM_HIGHLIGHT_THEME
;;;     Path to a lua theme file to `dofile`. When unset or missing, neovim's
;;;     built-in default colorscheme is used.

(local max-file-bytes (* 512 1024))
(local lookahead-lines 50)
(local default-large-file-lines 200)
(local reset "\027[0m")
(local ansi-pattern "\027%[[0-9;?]*[ -/]*[@-~]")
(local sgr-flags [[:bold :1] [:italic :3] [:underline :4] [:strikethrough :9]])

;; ===========================================================================
;; Pure core (data in -> data out)
;; ===========================================================================

(fn non-empty [s]
  "Return `s` when it is a non-empty string, otherwise `nil`."
  (when (and s (not= s "")) s))

(fn memoize [f]
  "Memoize single-argument function `f`, supporting `nil` keys."
  (let [cache {}]
    (fn [k]
      (let [key (if (= k nil) :__nil__ k)]
        (when (= (. cache key) nil)
          (tset cache key (f k)))
        (. cache key)))))

(fn parse-args [argv]
  "Parse `[file max-lines width offset]` into an options map, or `nil`."
  (case (non-empty (. argv 1))
    nil nil
    file (let [max-lines (or (tonumber (. argv 2)) 0)
               max-cols (math.max (* (or (tonumber (. argv 3)) 0) 4) 2048)
               raw-offset (math.max 0 (or (tonumber (. argv 4)) 0))
               read-cap (if (> max-lines 0)
                            (+ raw-offset max-lines lookahead-lines)
                            0)]
           {: file : max-lines : max-cols : raw-offset : read-cap})))

(fn compute-window [total max-lines raw-offset]
  "Compute 0-indexed `{:start-row :vis-end :parse-end}` slice bounds."
  (let [capped? (> max-lines 0)
        max-start (math.max 0 (- total (if capped? max-lines 1)))
        start-row (math.min raw-offset max-start)
        vis-end (if capped? (math.min total (+ start-row max-lines)) total)
        parse-end (if capped?
                      (math.min total (+ start-row max-lines lookahead-lines))
                      total)]
    {: start-row : vis-end : parse-end}))

(fn resolve-config [env]
  "Resolve runtime paths from environment variables."
  (let [home (or env.HOME "")
        data-home (or (non-empty env.XDG_DATA_HOME) (.. home :/.local/share))]
    {:site (or (non-empty env.NVIM_HIGHLIGHT_SITE) (.. data-home :/nvim/site))
     :theme (non-empty env.NVIM_HIGHLIGHT_THEME)
     :explicit-ts (non-empty env.NVIM_HIGHLIGHT_TREESITTER_DIR)
     :fallback-ts (non-empty env.NVIM_HIGHLIGHT_FALLBACK_TREESITTER)}))

(fn has-ansi? [lines start-row end-row]
  "Check whether any of the first 50 lines in `(start-row, end-row]` have ANSI."
  (let [stop (math.min end-row (+ start-row lookahead-lines))]
    (faccumulate [found false i (+ start-row 1) stop &until found]
      (not= (: (. lines i) :find ansi-pattern) nil))))

(fn format-raw [lines start-row end-row]
  "Join lines `(start-row, end-row]` with a trailing newline."
  (.. (table.concat lines "\n" (+ start-row 1) end-row) "\n"))

(fn rgb->sgr [color fg?]
  "Convert a 24-bit RGB integer into an SGR truecolor parameter."
  (string.format "%d;2;%d;%d;%d" (if fg? 38 48) (math.floor (/ color 65536))
                 (% (math.floor (/ color 256)) 256) (% color 256)))

(fn hl->ansi [hl normal-fg normal-bg]
  "Encode a Neovim highlight table as a 24-bit ANSI SGR escape.
  Omits `bg` when it matches `normal-bg` to preserve terminal transparency."
  (let [attrs (or hl {})
        raw-fg (or attrs.fg normal-fg)
        raw-bg (when (not= attrs.bg normal-bg) attrs.bg)
        (fg bg) (if attrs.reverse (values raw-bg raw-fg) (values raw-fg raw-bg))
        parts (icollect [_ [k code] (ipairs sgr-flags) &into [:0]]
                (when (. attrs k) code))]
    (when fg (table.insert parts (rgb->sgr fg true)))
    (when bg (table.insert parts (rgb->sgr bg false)))
    (.. "\027[" (table.concat parts ";") :m)))

(fn pos<? [r1 c1 r2 c2]
  "Lexicographic comparison for 0-indexed (row, col) positions."
  (or (< r1 r2) (and (= r1 r2) (< c1 c2))))

(fn clamp-range [region range]
  "Intersect a 4-tuple included region with a 6-tuple Tree-sitter node range."
  (let [[r1 c1 r2 c2] region
        [a1 b1 _ a2 b2] range
        (sr sc) (if (pos<? r1 c1 a1 b1) (values a1 b1) (values r1 c1))
        (er ec) (if (pos<? a2 b2 r2 c2) (values a2 b2) (values r2 c2))]
    (when (pos<? sr sc er ec) (values sr sc er ec))))

(fn clip-region-rows [region range {: lines : start-row : end-row : max-cols}]
  "Clip `range` against a single `region` into `[row c0 c1]` triples."
  (case (clamp-range region range)
    (where (sr sc er ec) (not= sr nil)) (let [first-row (math.max start-row sr)
                                              last-row (math.min (- end-row 1)
                                                                 er)]
                                          (fcollect [r first-row last-row]
                                            (let [len (math.min (length (. lines
                                                                           (+ r
                                                                              1)))
                                                                max-cols)
                                                  c0 (if (= r sr) sc 0)
                                                  c1 (math.min (if (= r er) ec
                                                                   len)
                                                               len)]
                                              (when (> c1 c0) [r c0 c1]))))
    _ []))

(fn clip-spans [regions range ctx]
  "Clip a Tree-sitter `range` across `regions` into `[row c0 c1]` triples."
  (accumulate [out [] _ region (ipairs regions)]
    (let [rows (clip-region-rows region range ctx)]
      (icollect [_ triple (ipairs rows) &into out] triple))))

(fn concealed-rows-for [regions range start-row end-row]
  "Return 0-indexed row numbers concealed by `range` across `regions`."
  (accumulate [rows [] _ region (ipairs regions)]
    (case (clamp-range region range)
      (where (sr _ er ec) (not= sr nil))
      (let [last-row (if (and (> er sr) (= ec 0)) (- er 1) er)
            from (math.max start-row sr)
            to (math.min (- end-row 1) last-row)]
        (fcollect [r from to &into rows] r))
      _ rows)))

(fn span<? [a b]
  "Order two spans by ascending (priority, subtree, sequence)."
  (if (not= a.prio b.prio) (< a.prio b.prio)
      (not= a.subtree b.subtree) (< a.subtree b.subtree)
      (< a.seq b.seq)))

(fn merge-hl [base overlay]
  "Merge two highlight tables, preferring fields in `overlay`."
  (if (and base overlay)
      (vim.tbl_extend :force base overlay)
      (or overlay base)))

(fn apply-span-to-cell [cell {: hl : conceal : seq}]
  "Return a new cell with `span` layered on top of `cell`."
  (let [prev (or cell {})
        has-conceal? (not= conceal nil)]
    {:hl (merge-hl prev.hl hl)
     :conceal (if has-conceal? conceal prev.conceal)
     :conceal-id (if has-conceal? seq prev.conceal-id)}))

(fn paint-columns [spans]
  "Flatten overlapping spans for one line into a 1-indexed `{col -> cell}` map."
  (let [ordered (icollect [_ s (ipairs spans)] s)]
    (table.sort ordered span<?)
    (accumulate [cols {} _ span (ipairs ordered)]
      (faccumulate [acc cols c (+ span.start 1) span.stop]
        (doto acc
          (tset c (apply-span-to-cell (. acc c) span)))))))

(fn flush-run! [parts line run-start upto]
  "Append slice `[run-start, upto]` of `line` to `parts` when non-empty."
  (when (and run-start (>= upto run-start))
    (table.insert parts (line:sub run-start upto))))

(fn push-ansi! [parts last-ansi ansi]
  "Append `ansi` to `parts` only on transition, returning the active ANSI code."
  (if (not= ansi last-ansi)
      (do
        (table.insert parts ansi)
        ansi)
      last-ansi))

(fn step-conceal [{: parts : ansi : run-start : cid}
                  line
                  c
                  repl
                  next-cid
                  next-ansi]
  "Advance line-render state across a concealed column."
  (flush-run! parts line run-start (- c 1))
  (if (or (= next-cid cid) (= repl ""))
      {: parts : ansi :run-start nil :cid next-cid}
      (let [active (push-ansi! parts ansi next-ansi)]
        (table.insert parts repl)
        {: parts :ansi active :run-start nil :cid next-cid})))

(fn step-visible [{: parts : ansi : run-start} line c next-ansi]
  "Advance line-render state across a visible column."
  (if (not= next-ansi ansi)
      (do
        (flush-run! parts line run-start (- c 1))
        {: parts :ansi (push-ansi! parts ansi next-ansi) :run-start c :cid nil})
      {: parts : ansi :run-start (or run-start c) :cid nil}))

(fn render-step [state line c ansi-at conceal-at conceal-ansi]
  "Advance line-render state for column `c`."
  (case (conceal-at c)
    (where (repl cid) (not= repl nil))
    (step-conceal state line c repl cid (or conceal-ansi (ansi-at c)))
    _ (step-visible state line c (ansi-at c))))

(fn scan-line [line len ansi-at conceal-at conceal-ansi]
  "Fold line columns `1..len` into final `{:parts :ansi :run-start}` state."
  (let [init {:parts [] :ansi nil :run-start nil :cid nil}]
    (faccumulate [st init c 1 len]
      (render-step st line c ansi-at conceal-at conceal-ansi))))

(fn render-line [line len ansi-at conceal-at conceal-ansi]
  "Render the first `len` bytes of `line` with conceallevel=2, emitting ANSI
  codes only on transitions. `conceal-at` returns `(repl, id)` or `nil`."
  (if (= len 0)
      "\n"
      (let [{: parts : ansi : run-start} (scan-line line len ansi-at conceal-at
                                                    conceal-ansi)]
        (flush-run! parts line run-start len)
        (when ansi (table.insert parts reset))
        (table.insert parts "\n")
        (table.concat parts))))

(fn visible-rows [start-row end-row max-lines concealed-rows]
  "Collect up to `max-lines` (or all when 0) non-concealed 0-indexed rows."
  (let [limit (if (> max-lines 0) max-lines math.huge)]
    (faccumulate [rows [] r start-row (- end-row 1)
                  &until (>= (length rows) limit)]
      (if (. concealed-rows r)
          rows
          (doto rows (table.insert r))))))

(fn cell-conceal [cols c]
  "Return `(conceal, conceal-id)` for column `c` when concealed, else `nil`."
  (case (. cols c)
    (where {: conceal : conceal-id} (not= conceal nil)) (values conceal
                                                                conceal-id)))

(fn render-ts-row [line spans max-cols {: encode : normal-ansi : conceal-ansi}]
  "Render a single line from its Tree-sitter `spans`."
  (let [len (math.min (length line) max-cols)]
    (if (= len 0)
        "\n"
        (not spans)
        (.. normal-ansi (line:sub 1 len) reset "\n")
        (let [cols (paint-columns spans)
              ansi-at #(let [cell (. cols $1)] (encode (and cell cell.hl)))
              conceal-at #(cell-conceal cols $1)]
          (render-line line len ansi-at conceal-at conceal-ansi)))))

(fn render-ts-lines [lines window opts spans palette]
  "Render visible lines in `window` from Tree-sitter `spans`."
  (let [{: start-row : parse-end} window
        {: max-lines : max-cols} opts
        {: row-spans : concealed-rows} spans
        rows (visible-rows start-row parse-end max-lines concealed-rows)]
    (table.concat (icollect [_ r (ipairs rows)]
                    (render-ts-row (. lines (+ r 1)) (. row-spans r) max-cols
                                   palette)))))

;; ===========================================================================
;; Imperative shell (filesystem, neovim api, stdout)
;; ===========================================================================

(fn read-lines [path max-lines]
  "Read lines from regular non-empty `path`, capping reads for large files."
  (let [stat (vim.uv.fs_stat path)]
    (when (and stat (= stat.type :file) (> stat.size 0))
      (let [cap (if (> max-lines 0) max-lines default-large-file-lines)
            (ok lines) (if (<= stat.size max-file-bytes)
                           (pcall vim.fn.readfile path)
                           (pcall vim.fn.readfile path "" cap))]
        (when (and ok (> (length lines) 0))
          lines)))))

(fn append-rtp-if-exists! [path]
  "Append `path` to Neovim's `runtimepath` when it exists."
  (when (and path (vim.uv.fs_stat path))
    (vim.opt.runtimepath:append path)))

(fn scan-pack-dirs [pack-dir]
  "Return directory/symlink paths inside `pack-dir`."
  (case (vim.uv.fs_scandir pack-dir)
    nil []
    scandir (icollect [name typ #(vim.uv.fs_scandir_next scandir)]
              (when (or (= typ :directory) (= typ :link))
                (.. pack-dir "/" name)))))

(fn load-treesitter! [dir]
  "Add `dir`'s parsers/queries to `runtimepath` and load its plugins."
  (when (and dir (vim.uv.fs_stat dir))
    (when (vim.uv.fs_stat (.. dir :/parser))
      (vim.opt.runtimepath:append dir))
    (append-rtp-if-exists! (.. dir :/runtime))
    (each [_ script (ipairs [:/plugin/filetypes.lua
                             :/plugin/query_predicates.lua])]
      (pcall dofile (.. dir script)))
    true))

(fn setup-runtime! [{: site : theme : explicit-ts : fallback-ts}]
  "Configure Neovim options, colorschemes, Tree-sitter runtime, and theme."
  (set vim.o.termguicolors true)
  (set vim.wo.conceallevel 2)
  (append-rtp-if-exists! site)
  (let [pack-opt (.. site :/pack/core/opt)]
    (each [_ dir (ipairs (scan-pack-dirs pack-opt))]
      (when (vim.uv.fs_stat (.. dir :/colors))
        (vim.opt.runtimepath:append dir)))
    (or (load-treesitter! explicit-ts)
        (load-treesitter! (.. pack-opt :/nvim-treesitter))
        (load-treesitter! fallback-ts)))
  (when (and theme (vim.uv.fs_stat theme))
    (pcall dofile theme)))

(fn tree-overlaps? [root start-row end-row]
  "Return true when Tree-sitter `root` overlaps `[start-row, end-row)`."
  (let [(sr _ er _) (root:range)]
    (and (< sr end-row) (>= er start-row))))

(fn tree->descriptor [tstree ltree start-row end-row subtree]
  "Build an active subtree descriptor when `tstree` has highlights in range."
  (let [lang (ltree:lang)
        query (and tstree (vim.treesitter.query.get lang :highlights))
        root (and query (tstree:root))]
    (when (and root (tree-overlaps? root start-row end-row))
      {: lang : query : root :regions (tstree:included_ranges false) : subtree})))

(fn collect-active-trees [parser start-row end-row]
  "Collect descriptors for subtrees overlapping `[start-row, end-row)`."
  (let [trees []
        on-tree (fn [tstree ltree]
                  (let [idx (+ (length trees) 1)
                        desc (tree->descriptor tstree ltree start-row end-row
                                               idx)]
                    (when desc (table.insert trees desc))))]
    (parser:for_each_tree on-tree)
    trees))

(fn meta-attr [meta id key]
  "Read capture metadata `key` from capture-specific or shared query metadata."
  (or (?. meta key) (?. meta id key)))

(fn hl-capture? [name]
  "Return true when Tree-sitter capture `name` maps to a visible highlight."
  (and name (not (vim.startswith name "_")) (not= name :spell)
       (not= name :nospell)))

(fn capture-entry [query lang id node meta get-hl hl-id-of]
  "Extract highlight/conceal descriptor for one capture, or `nil` if inert."
  (let [name (. query.captures id)
        hl (when (hl-capture? name)
             (get-hl (hl-id-of (.. "@" name "." lang))))
        conceal (meta-attr meta id :conceal)
        conceal-lines (meta-attr meta id :conceal_lines)]
    (when (or hl (not= conceal nil) (not= conceal-lines nil))
      {: hl
       : conceal
       : conceal-lines
       :prio (or (tonumber (meta-attr meta id :priority)) 100)
       :range (vim.treesitter.get_range node 0 (?. meta id))})))

(fn append-row-span! [row-spans row span]
  "Append `span` to `row`'s bucket in `row-spans` and return `row-spans`."
  (let [bucket (or (. row-spans row) [])]
    (tset row-spans row bucket)
    (table.insert bucket span)
    row-spans))

(fn mark-concealed-rows [concealed-rows regions range start-row end-row]
  "Mark rows concealed by `range` across `regions` in `concealed-rows`."
  (let [rows (concealed-rows-for regions range start-row end-row)]
    (accumulate [acc concealed-rows _ r (ipairs rows)]
      (doto acc (tset r true)))))

(fn add-capture-spans [row-spans seq triples {: hl : conceal : prio} subtree]
  "Insert clipped `[row c0 c1]` spans into `row-spans`, returning `{:row-spans :seq}`."
  (accumulate [st {: row-spans : seq} _ [r c0 c1] (ipairs triples)]
    (let [next-seq (+ st.seq 1)
          span {:start c0
                :stop c1
                : hl
                : conceal
                : prio
                : subtree
                :seq next-seq}]
      {:row-spans (append-row-span! st.row-spans r span) :seq next-seq})))

(fn apply-capture [state entry {: regions : subtree} ctx]
  "Apply a single capture descriptor to `{:row-spans :concealed-rows :seq}`."
  (let [{: row-spans : concealed-rows : seq} state
        {: start-row : end-row} ctx
        next-cr (if (= entry.conceal-lines nil)
                    concealed-rows
                    (mark-concealed-rows concealed-rows regions entry.range
                                         start-row end-row))]
    (if (or entry.hl (not= entry.conceal nil))
        (let [triples (clip-spans regions entry.range ctx)
              updated (add-capture-spans row-spans seq triples entry subtree)]
          {:row-spans updated.row-spans
           :concealed-rows next-cr
           :seq updated.seq})
        {: row-spans :concealed-rows next-cr : seq})))

(fn collect-tree-spans [state tree ctx]
  "Fold all highlight/conceal captures from one active subtree into `state`."
  (let [{: lang : query : root} tree
        {: start-row : end-row : get-hl : hl-id-of} ctx
        iter (query:iter_captures root 0 start-row end-row)]
    (accumulate [st state id node meta iter]
      (case (capture-entry query lang id node meta get-hl hl-id-of)
        nil st
        entry (apply-capture st entry tree ctx)))))

(fn collect-ts-spans [parser lines {: start-row : parse-end} max-cols get-hl]
  "Collect `{:row-spans :concealed-rows}` from `parser`."
  (parser:parse [0 parse-end])
  (let [ctx {: lines
             : start-row
             :end-row parse-end
             : max-cols
             : get-hl
             :hl-id-of (memoize vim.api.nvim_get_hl_id_by_name)}
        trees (collect-active-trees parser start-row parse-end)
        init {:row-spans {} :concealed-rows {} :seq 0}]
    (accumulate [st init _ tree (ipairs trees)]
      (collect-tree-spans st tree ctx))))

(fn render-legacy-row [lnum line max-cols ansi-for-id conceal-ansi]
  "Render one 1-indexed buffer line via legacy `:syntax`."
  (let [len (math.min (length line) max-cols)
        ansi-at #(ansi-for-id (vim.fn.synID lnum $1 true))
        conceal-at #(let [[is-c repl cid] (vim.fn.synconcealed lnum $1)]
                      (when (= is-c 1) (values repl cid)))]
    (render-line line len ansi-at conceal-at conceal-ansi)))

(fn highlight-legacy [ft lines {: start-row : vis-end} {: max-cols} palette]
  "Fallback highlighter using Vim's legacy regex `:syntax` engine."
  (vim.cmd "syntax on")
  (set vim.bo.syntax ft)
  (when (> start-row 0) (vim.cmd "syntax sync fromstart"))
  (let [{: get-hl : encode : conceal-ansi} palette
        ansi-for-id (memoize #(encode (get-hl $1)))]
    (table.concat (fcollect [lnum (+ start-row 1) vis-end]
                    (render-legacy-row lnum (. lines lnum) max-cols ansi-for-id
                                       conceal-ansi)))))

(fn make-palette []
  "Build memoized highlight lookup and ANSI encoder from active colorscheme."
  (let [normal (vim.api.nvim_get_hl 0 {:name :Normal :link false})
        conceal-hl (vim.api.nvim_get_hl 0 {:name :Conceal :link false})
        encode (memoize #(hl->ansi $1 normal.fg normal.bg))
        get-hl (memoize (fn [id]
                          (let [hl (vim.api.nvim_get_hl 0 {: id :link false})]
                            (if (next hl) hl false))))]
    {: encode
     :normal-ansi (encode nil)
     :conceal-ansi (encode (if (next conceal-hl) conceal-hl nil))
     : get-hl}))

(fn get-ts-parser [file]
  "Return `(ft, parser)` for `file`, where `parser` may be `nil`."
  (let [ft (vim.filetype.match {:filename file :buf 0})
        lang (and ft (or (vim.treesitter.language.get_lang ft) ft))
        (ok parser) (if lang
                        (pcall vim.treesitter.get_parser 0 lang)
                        (values false nil))]
    (values ft (when ok parser))))

(fn render-buffer [file lines window opts]
  "Highlight `lines` for `file` via Tree-sitter, legacy `:syntax`, or raw."
  (setup-runtime! (resolve-config vim.env))
  (vim.api.nvim_buf_set_lines 0 0 -1 false lines)
  (let [palette (make-palette)
        (ft parser) (get-ts-parser file)]
    (if parser
        (let [spans (collect-ts-spans parser lines window opts.max-cols
                                      palette.get-hl)]
          (render-ts-lines lines window opts spans palette))
        ft
        (highlight-legacy ft lines window opts palette)
        (format-raw lines window.start-row window.vis-end))))

(fn highlight-file [opts]
  "Read and render the file described by `opts`, returning output or `nil`."
  (case (read-lines opts.file opts.read-cap)
    nil nil
    lines
    (let [window (compute-window (length lines) opts.max-lines opts.raw-offset)]
      (if (has-ansi? lines window.start-row window.vis-end)
          (format-raw lines window.start-row window.vis-end)
          (render-buffer opts.file lines window opts)))))

(fn main []
  (case (parse-args arg)
    nil (os.exit 1)
    opts (case (highlight-file opts)
           nil (os.exit 0)
           out (io.write out))))

(main)
