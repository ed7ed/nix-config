;;; Headless neovim tree-sitter syntax highlighter to 24-bit ansi.
;;;
;;; Renders tree-sitter highlights (with injections and conceal) or legacy
;;; `:syntax` fallback to stdout for terminal previewers (lf, fzf). Existing
;;; ansi escapes pass through untouched, and reads are capped on large files.
;;;
;;; Environment variables:
;;;   NVIM_HIGHLIGHT_SITE            Neovim site dir (default ~/.local/share/nvim/site)
;;;   NVIM_HIGHLIGHT_TREESITTER_DIR  Explicit nvim-treesitter path
;;;   NVIM_HIGHLIGHT_FALLBACK_TREESITTER  Nix-bundled fallback grammars/queries
;;;   NVIM_HIGHLIGHT_THEME           Optional lua colorscheme file to source

(local max-file-bytes (* 512 1024))
(local lookahead-lines 50)
(local default-large-file-lines 200)
(local reset "\027[0m")
(local ansi-pattern "\027%[[0-9;?]*[ -/]*[@-~]")
(local sgr-flags [[:bold :1] [:italic :3] [:underline :4] [:strikethrough :9]])
(local nil-sentinel {})

;; ===========================================================================
;; Pure core (data in -> data out, no external state or argument mutation)
;; ===========================================================================

(fn non-empty [s]
  "Return `s` when it is a non-empty string, otherwise `nil`."
  (when (and s (not= s "")) s))

(fn memoize [f]
  "Memoize unary `f`, caching both `nil` keys and `nil` results."
  (let [cache {}]
    (fn [k]
      (let [key (if (= k nil) nil-sentinel k)
            hit (. cache key)]
        (if (not= hit nil)
            (when (not= hit nil-sentinel) hit)
            (let [val (f k)]
              (tset cache key (if (= val nil) nil-sentinel val))
              val))))))

(fn merge-hl [base overlay]
  "Merge two highlight tables into a new table, preferring `overlay`."
  (if (and base overlay)
      (let [copy (accumulate [acc {} k v (pairs base)]
                   (doto acc (tset k v)))]
        (accumulate [acc copy k v (pairs overlay)]
          (doto acc (tset k v))))
      (or overlay base)))

(fn sort-with [lt? xs]
  "Return a sorted shallow copy of sequential table `xs`."
  (doto (icollect [_ x (ipairs xs)] x)
    (table.sort lt?)))

(fn parse-args [argv]
  "Parse `[file max-lines width offset]` into an options map, or `nil`."
  (let [file (non-empty (. argv 1))]
    (when file
      (let [max-lines (or (tonumber (. argv 2)) 0)
            max-cols (math.max (* (or (tonumber (. argv 3)) 0) 4) 2048)
            offset (math.max 0 (or (tonumber (. argv 4)) 0))]
        {: file
         : max-lines
         : max-cols
         : offset
         :read-cap (if (> max-lines 0) (+ offset max-lines lookahead-lines) 0)}))))

(fn compute-window [total max-lines offset]
  "Compute 0-indexed `{:start-row :vis-end :parse-end}` slice bounds."
  (let [capped? (> max-lines 0)
        max-start (math.max 0 (- total (if capped? max-lines 1)))
        start-row (math.min offset max-start)
        vis-end (if capped? (math.min total (+ start-row max-lines)) total)
        parse-end (if capped?
                      (math.min total (+ start-row max-lines lookahead-lines))
                      total)]
    {: start-row : vis-end : parse-end}))

(fn resolve-config [env]
  "Resolve runtime paths and Tree-sitter search order from `env`."
  (let [home (or env.HOME "")
        data-home (or (non-empty env.XDG_DATA_HOME) (.. home :/.local/share))
        site (or (non-empty env.NVIM_HIGHLIGHT_SITE) (.. data-home :/nvim/site))
        pack-opt (.. site :/pack/core/opt)
        candidates [(non-empty env.NVIM_HIGHLIGHT_TREESITTER_DIR)
                    (.. pack-opt :/nvim-treesitter)
                    (non-empty env.NVIM_HIGHLIGHT_FALLBACK_TREESITTER)]]
    {: site
     : pack-opt
     :theme (non-empty env.NVIM_HIGHLIGHT_THEME)
     :ts-dirs (faccumulate [acc [] i 1 3]
                (let [dir (. candidates i)]
                  (if dir (doto acc (table.insert dir)) acc)))}))

(fn has-ansi? [lines start-row end-row]
  "Return true when any of the first 50 lines in `(start-row, end-row]` have ANSI."
  (let [stop (math.min end-row (+ start-row lookahead-lines))]
    (faccumulate [found? false i (+ start-row 1) stop &until found?]
      (not= (: (. lines i) :find ansi-pattern) nil))))

(fn format-raw [lines start-row end-row]
  "Join `lines` in `(start-row, end-row]` with a trailing newline."
  (.. (table.concat lines "\n" (+ start-row 1) end-row) "\n"))

(fn rgb->sgr [color fg?]
  "Convert a 24-bit RGB integer into an SGR truecolor parameter."
  (string.format "%d;2;%d;%d;%d" (if fg? 38 48) (math.floor (/ color 65536))
                 (% (math.floor (/ color 256)) 256) (% color 256)))

(fn resolve-colors [{: fg : bg : reverse} normal-fg normal-bg]
  "Resolve `(fg, bg)` omitting `normal-bg` to preserve terminal transparency."
  (let [raw-fg (or fg normal-fg)
        raw-bg (when (not= bg normal-bg) bg)]
    (if reverse (values raw-bg raw-fg) (values raw-fg raw-bg))))

(fn hl->ansi [hl normal-fg normal-bg]
  "Encode a Neovim highlight table as a 24-bit ANSI SGR escape."
  (let [attrs (or hl {})
        (fg bg) (resolve-colors attrs normal-fg normal-bg)
        flags (accumulate [acc :0 _ [k code] (ipairs sgr-flags)]
                (if (. attrs k) (.. acc ";" code) acc))
        with-fg (if fg (.. flags ";" (rgb->sgr fg true)) flags)
        with-bg (if bg (.. with-fg ";" (rgb->sgr bg false)) with-fg)]
    (.. "\027[" with-bg :m)))

(fn pos<? [r1 c1 r2 c2]
  "Lexicographic comparison for 0-indexed `(row, col)` positions."
  (or (< r1 r2) (and (= r1 r2) (< c1 c2))))

(fn range-overlaps? [[sr _ er _] start-row end-row]
  "Return true when 4-tuple node range overlaps `[start-row, end-row)`."
  (and (< sr end-row) (>= er start-row)))

(fn clamp-range [[r1 c1 r2 c2] [a1 b1 _ a2 b2]]
  "Intersect a 4-tuple included region with a Tree-sitter node range."
  (let [(sr sc) (if (pos<? r1 c1 a1 b1) (values a1 b1) (values r1 c1))
        (er ec) (if (pos<? a2 b2 r2 c2) (values a2 b2) (values r2 c2))]
    (when (pos<? sr sc er ec) [sr sc er ec])))

(fn clamped-regions [regions range]
  "Collect non-empty `[sr sc er ec]` intersections of `range` with `regions`."
  (accumulate [acc [] _ region (ipairs regions)]
    (let [bounds (clamp-range region range)]
      (if bounds (doto acc (table.insert bounds)) acc))))

(fn clip-row [lines max-cols [sr sc er ec] r]
  "Clip clamped bounds `[sr sc er ec]` onto 0-indexed row `r`."
  (let [len (math.min (length (. lines (+ r 1))) max-cols)
        c0 (if (= r sr) sc 0)
        c1 (math.min (if (= r er) ec len) len)]
    (when (> c1 c0) [r c0 c1])))

(fn clip-spans [regions range {: lines : start-row : end-row : max-cols}]
  "Clip `range` across `regions` into `[row c0 c1]` triples."
  (accumulate [acc [] _ bounds (ipairs (clamped-regions regions range))]
    (let [[sr _ er _] bounds]
      (faccumulate [out acc r (math.max start-row sr) (math.min (- end-row 1)
                                                                er)]
        (let [span (clip-row lines max-cols bounds r)]
          (if span (doto out (table.insert span)) out))))))

(fn meta-attr [meta id key]
  "Read capture metadata `key` from shared or capture-specific query metadata."
  (or (?. meta key) (?. meta id key)))

(fn hl-capture? [name]
  "Return true when Tree-sitter capture `name` maps to a visible highlight."
  (and name (not= (name:sub 1 1) "_") (not= name :spell) (not= name :nospell)))

(fn collect-concealed-rows [captures start-row end-row]
  "Reduce `captures` into a `{row -> true}` set of `conceal_lines` rows."
  (let [max-r (- end-row 1)]
    (accumulate [rows {} _ cap (ipairs captures)]
      (if (= cap.conceal-lines nil)
          rows
          (let [regions (clamped-regions cap.regions cap.range)]
            (accumulate [acc rows _ [sr _ er ec] (ipairs regions)]
              (let [last (if (and (> er sr) (= ec 0)) (- er 1) er)]
                (faccumulate [out acc r (math.max start-row sr) (math.min max-r
                                                                          last)]
                  (doto out (tset r true))))))))))

(fn collect-row-spans [captures ctx]
  "Reduce `captures` into `{row -> [span ...]}` buckets."
  (accumulate [rows {} seq cap (ipairs captures)]
    (let [{: hl : conceal : prio : range : regions : subtree} cap]
      (if (and (= hl nil) (= conceal nil))
          rows
          (accumulate [acc rows _ [r c0 c1] (ipairs (clip-spans regions range
                                                                ctx))]
            (let [span {:start c0
                        :stop c1
                        : hl
                        : conceal
                        : prio
                        : subtree
                        : seq}
                  bucket (doto (or (. acc r) []) (table.insert span))]
              (doto acc (tset r bucket))))))))

(fn span<? [a b]
  "Order two spans by ascending `(priority, subtree, sequence)`."
  (if (not= a.prio b.prio) (< a.prio b.prio)
      (not= a.subtree b.subtree) (< a.subtree b.subtree)
      (< a.seq b.seq)))

(fn apply-span [cell {: hl : conceal : seq}]
  "Layer `span` on top of `cell`, returning a new column cell."
  (let [prev (or cell {})
        concealed? (not= conceal nil)]
    {:hl (merge-hl prev.hl hl)
     :conceal (if concealed? conceal prev.conceal)
     :conceal-id (if concealed? seq prev.conceal-id)}))

(fn paint-columns [spans]
  "Flatten overlapping `spans` for one line into a 1-indexed `{col -> cell}` map."
  (accumulate [cols {} _ span (ipairs (sort-with span<? spans))]
    (faccumulate [acc cols c (+ span.start 1) span.stop]
      (doto acc
        (tset c (apply-span (. acc c) span))))))

(fn flush-run [out line run-start upto]
  "Append `line[run-start..upto]` onto `out` when a visible run is active."
  (if (and run-start (>= upto run-start))
      (.. out (line:sub run-start upto))
      out))

(fn step-conceal [st line c repl next-cid next-ansi]
  "Advance pure line-render state across a concealed column."
  (let [{: out : ansi : run-start : cid} st
        flushed (flush-run out line run-start (- c 1))
        emit? (and (not= next-cid cid) (not= repl ""))
        prefix (if (and emit? (not= next-ansi ansi)) next-ansi "")]
    {:out (if emit? (.. flushed prefix repl) flushed)
     :ansi (if emit? next-ansi ansi)
     :run-start nil
     :cid next-cid}))

(fn step-visible [{: out : ansi : run-start} line c next-ansi]
  "Advance pure line-render state across a visible column."
  (if (= next-ansi ansi)
      {: out : ansi :run-start (or run-start c) :cid nil}
      {:out (.. (flush-run out line run-start (- c 1)) next-ansi)
       :ansi next-ansi
       :run-start c
       :cid nil}))

(fn render-col [st line c ansi-at conceal-at conceal-ansi]
  "Advance pure line-render state for 1-indexed byte column `c`."
  (case (conceal-at c)
    (where (repl cid) (not= repl nil))
    (step-conceal st line c repl cid (or conceal-ansi (ansi-at c)))
    _ (step-visible st line c (ansi-at c))))

(fn render-line [line len ansi-at conceal-at conceal-ansi]
  "Render the first `len` bytes of `line` with conceallevel=2."
  (if (= len 0)
      "\n"
      (let [init {:out "" :ansi nil :run-start nil :cid nil}
            st (faccumulate [acc init c 1 len]
                 (render-col acc line c ansi-at conceal-at conceal-ansi))]
        (.. (flush-run st.out line st.run-start len) (if st.ansi reset "") "\n"))))

(fn visible-rows [start-row end-row max-lines concealed-set]
  "Collect up to `max-lines` (or all when 0) non-concealed 0-indexed rows."
  (let [limit (if (> max-lines 0) max-lines math.huge)]
    (faccumulate [rows [] r start-row (- end-row 1)
                  &until (>= (length rows) limit)]
      (if (. concealed-set r)
          rows
          (doto rows (table.insert r))))))

(fn cell-conceal [cols col]
  "Return `(conceal, conceal-id)` for `col` when concealed, else `nil`."
  (let [cell (. cols col)]
    (when (and cell (not= cell.conceal nil))
      (values cell.conceal cell.conceal-id))))

(fn render-ts-row [line spans max-cols {: encode : normal-ansi : conceal-ansi}]
  "Render a single line from its Tree-sitter `spans`."
  (let [len (math.min (length line) max-cols)]
    (if (= len 0)
        "\n"
        (not spans)
        (.. normal-ansi (line:sub 1 len) reset "\n")
        (let [cols (paint-columns spans)]
          (render-line line len #(encode (?. cols $1 :hl))
                       #(cell-conceal cols $1) conceal-ansi)))))

(fn render-ts [lines win opts captures palette]
  "Render visible lines in window from extracted Tree-sitter `captures`."
  (let [{: start-row : parse-end} win
        {: max-lines : max-cols} opts
        ctx {: lines : start-row :end-row parse-end : max-cols}
        hidden (collect-concealed-rows captures start-row parse-end)
        row-spans (collect-row-spans captures ctx)
        rows (visible-rows start-row parse-end max-lines hidden)]
    (table.concat (icollect [_ r (ipairs rows)]
                    (render-ts-row (. lines (+ r 1)) (. row-spans r) max-cols
                                   palette)))))

;; ===========================================================================
;; Imperative shell (filesystem, neovim api, stdout — all functions end with !)
;; ===========================================================================

(fn path-exists! [path]
  "Return true when filesystem `path` exists."
  (and path (not= (vim.uv.fs_stat path) nil)))

(fn append-rtp! [path]
  "Append `path` to Neovim's `runtimepath` when it exists."
  (when (path-exists! path)
    (vim.opt.runtimepath:append path)))

(fn source-lua! [path]
  "Execute Lua file `path` via `dofile` when it exists."
  (when (path-exists! path)
    (pcall dofile path)))

(fn read-lines! [path read-cap]
  "Read lines from regular non-empty `path`, capping reads for large files."
  (let [stat (vim.uv.fs_stat path)]
    (when (and stat (= stat.type :file) (> stat.size 0))
      (let [cap (if (> read-cap 0) read-cap default-large-file-lines)
            (ok? lines) (if (<= stat.size max-file-bytes)
                            (pcall vim.fn.readfile path)
                            (pcall vim.fn.readfile path "" cap))]
        (when (and ok? (> (length lines) 0))
          lines)))))

(fn add-pack-colorschemes! [pack-dir]
  "Append plugins under `pack-dir` providing `/colors` to `runtimepath`."
  (case (vim.uv.fs_scandir pack-dir)
    nil nil
    scandir (each [name typ #(vim.uv.fs_scandir_next scandir)]
              (let [dir (.. pack-dir "/" name)]
                (when (and (or (= typ :directory) (= typ :link))
                           (path-exists! (.. dir :/colors)))
                  (vim.opt.runtimepath:append dir))))))

(fn load-treesitter! [dir]
  "Add `dir`'s parsers/queries to `runtimepath` and source its plugin scripts."
  (when (path-exists! dir)
    (when (path-exists! (.. dir :/parser))
      (vim.opt.runtimepath:append dir))
    (append-rtp! (.. dir :/runtime))
    (source-lua! (.. dir :/plugin/filetypes.lua))
    (source-lua! (.. dir :/plugin/query_predicates.lua))
    true))

(fn setup-runtime! [{: site : pack-opt : theme : ts-dirs}]
  "Configure Neovim options, colorschemes, Tree-sitter runtime, and theme."
  (set vim.o.termguicolors true)
  (set vim.wo.conceallevel 2)
  (append-rtp! site)
  (add-pack-colorschemes! pack-opt)
  (accumulate [loaded? false _ dir (ipairs ts-dirs) &until loaded?]
    (load-treesitter! dir))
  (source-lua! theme))

(fn get-hl! [query]
  "Fetch resolved highlight table from namespace 0, or `nil` when empty."
  (let [hl (vim.api.nvim_get_hl 0 query)]
    (when (next hl) hl)))

(fn make-palette! []
  "Build memoized highlight lookup and ANSI encoder from active colorscheme."
  (let [normal (or (get-hl! {:name :Normal :link false}) {})
        conceal-hl (get-hl! {:name :Conceal :link false})
        encode (memoize #(hl->ansi $1 normal.fg normal.bg))]
    {: encode
     :normal-ansi (encode nil)
     :conceal-ansi (and conceal-hl (encode conceal-hl))
     :get-hl-id! (memoize #(when (and $1 (> $1 0))
                             (get-hl! {:id $1 :link false})))}))

(fn get-ts-parser! [file]
  "Return `(ft, parser)` for `file` on buffer 0, where `parser` may be `nil`."
  (let [ft (vim.filetype.match {:filename file :buf 0})
        lang (and ft (or (vim.treesitter.language.get_lang ft) ft))
        (ok? parser) (if lang
                         (pcall vim.treesitter.get_parser 0 lang)
                         (values false nil))]
    (values ft (when ok? parser))))

(fn tree-descriptor! [tstree ltree start-row end-row subtree]
  "Build an active subtree descriptor when `tstree` has highlights in range."
  (let [lang (ltree:lang)
        query (and tstree (vim.treesitter.query.get lang :highlights))
        root (and query (tstree:root))]
    (when (and root (range-overlaps? [(root:range)] start-row end-row))
      {: lang : query : root :regions (tstree:included_ranges false) : subtree})))

(fn active-trees! [parser start-row end-row]
  "Collect descriptors for subtrees overlapping `[start-row, end-row)`."
  (let [trees []]
    (parser:for_each_tree (fn [tstree ltree]
                            (let [tree (tree-descriptor! tstree ltree start-row
                                                         end-row
                                                         (+ (length trees) 1))]
                              (when tree (table.insert trees tree)))))
    trees))

(fn capture-record! [tree id node meta get-hl-id! hl-id!]
  "Extract a pure capture descriptor for one Tree-sitter match, or `nil`."
  (let [{: lang : query : regions : subtree} tree
        name (. query.captures id)
        hl (when (hl-capture? name)
             (get-hl-id! (hl-id! (.. "@" name "." lang))))
        conceal (meta-attr meta id :conceal)
        conceal-lines (meta-attr meta id :conceal_lines)]
    (when (or hl (not= conceal nil) (not= conceal-lines nil))
      {: hl
       : conceal
       : conceal-lines
       : regions
       : subtree
       :prio (or (tonumber (meta-attr meta id :priority)) 100)
       :range (vim.treesitter.get_range node 0 (?. meta id))})))

(fn ts-captures! [parser start-row end-row get-hl-id!]
  "Parse `[0, end-row)` and accumulate active Tree-sitter capture descriptors."
  (parser:parse [0 end-row])
  (let [hl-id! (memoize vim.api.nvim_get_hl_id_by_name)
        trees (active-trees! parser start-row end-row)]
    (accumulate [captures [] _ tree (ipairs trees)]
      (let [{: query : root} tree]
        (accumulate [acc captures id node meta (query:iter_captures root 0
                                                                    start-row
                                                                    end-row)]
          (let [rec (capture-record! tree id node meta get-hl-id! hl-id!)]
            (if rec (doto acc (table.insert rec)) acc)))))))

(fn render-legacy-row! [lnum line max-cols ansi-for-id! conceal-ansi]
  "Render one 1-indexed buffer line via legacy `:syntax`."
  (let [len (math.min (length line) max-cols)
        ansi-at! #(ansi-for-id! (vim.fn.synID lnum $1 true))
        conceal-at! #(let [[is-c repl cid] (vim.fn.synconcealed lnum $1)]
                       (when (= is-c 1) (values repl cid)))]
    (render-line line len ansi-at! conceal-at! conceal-ansi)))

(fn highlight-legacy! [ft lines {: start-row : vis-end} {: max-cols} palette]
  "Fallback highlighter using Vim's legacy regex `:syntax` engine."
  (vim.cmd "syntax on")
  (set vim.bo.syntax ft)
  (when (> start-row 0) (vim.cmd "syntax sync fromstart"))
  (let [{: get-hl-id! : encode : conceal-ansi} palette
        ansi-for-id! (memoize #(encode (get-hl-id! $1)))]
    (table.concat (fcollect [lnum (+ start-row 1) vis-end]
                    (render-legacy-row! lnum (. lines lnum) max-cols
                                        ansi-for-id! conceal-ansi)))))

(fn render-buffer! [file lines window opts]
  "Highlight `lines` for `file` via Tree-sitter, legacy `:syntax`, or raw."
  (setup-runtime! (resolve-config vim.env))
  (vim.api.nvim_buf_set_lines 0 0 -1 false lines)
  (let [palette (make-palette!)
        (ft parser) (get-ts-parser! file)]
    (if parser
        (let [captures (ts-captures! parser window.start-row window.parse-end
                                     palette.get-hl-id!)]
          (render-ts lines window opts captures palette))
        ft
        (highlight-legacy! ft lines window opts palette)
        (format-raw lines window.start-row window.vis-end))))

(fn highlight-file! [{: file : max-lines : offset : read-cap &as opts}]
  "Read and render the file described by `opts`, returning output or `nil`."
  (let [lines (read-lines! file read-cap)]
    (when lines
      (let [win (compute-window (length lines) max-lines offset)]
        (if (has-ansi? lines win.start-row win.vis-end)
            (format-raw lines win.start-row win.vis-end)
            (render-buffer! file lines win opts))))))

(fn main! [argv]
  (case (parse-args argv)
    nil (os.exit 1)
    opts (let [out (highlight-file! opts)]
           (when out (io.write out)))))

(main! arg)
