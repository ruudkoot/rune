(* Pure Huet zipper navigation, CSS selector querying, algebraic SVG
   transformations, analytical vector bounding boxes, and XSS/amplification
   sanitization over `Svg.document`.

   Provides O(1) pure tree navigation (`cursor`), CSS Selectors Level 3/4
   querying (`select`), stylesheet inlining via `CssCascade`, shape-to-path and
   path normalization, safe transform flattening, dead-`<defs>` pruning,
   collision-free multi-figure `prefixIds`, exact transformed curve bounding
   boxes with `<use>` DAG amplification guards and optional `text_measurer`,
   and security sanitization for untrusted SVGs.

   Area: Graphics *)
signature SVG_EDIT =
sig
  (* ---- Pure Huet zipper over an Svg.document child tree ---- *)

  (* An immutable Huet zipper cursor positioned at either the document root or a descendant `Svg.node`. *)
  type cursor

  (* `fromDocument doc` constructs a cursor positioned at the root `<svg>` of `doc`.

     Example: `not (Option.isSome (current (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} []))))` *)
  val fromDocument : Svg.document -> cursor

  (* `current c` returns `SOME node` when `c` focuses on a child `Svg.node`, or `NONE` at the document root.

     Example: `Option.isSome (Option.mapPartial current (firstChild (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 5.0, height = 5.0}]))))` *)
  val current : cursor -> Svg.node option

  (* `up c` moves `c` to its parent container or document root, returning `NONE` if already at the root.

     Example: `not (Option.isSome (up (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} []))))` *)
  val up : cursor -> cursor option

  (* `firstChild c` moves `c` to the first child node of the focused container or root, or `NONE` if childless.

     Example: `Option.isSome (firstChild (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "T"])))` *)
  val firstChild : cursor -> cursor option

  (* `nextSibling c` moves `c` to the immediately following sibling node, or `NONE` if none exists.

     Example: `Option.isSome (Option.mapPartial nextSibling (firstChild (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A", SvgBuild.desc "B"]))))` *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves `c` to the immediately preceding sibling node, or `NONE` if none exists.

     Example: `not (Option.isSome (Option.mapPartial prevSibling (firstChild (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"])))))` *)
  val prevSibling : cursor -> cursor option

  (* `replace node c` replaces the currently focused `Svg.node` with `node`, leaving root cursors unchanged.

     Example: `let val d = SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "Old"] val c = valOf (firstChild (fromDocument d)) in case #children (#root (toDocument (replace (SvgBuild.title "New") c))) of [Svg.Title {text = "New", ...}] => true | _ => false end` *)
  val replace : Svg.node -> cursor -> cursor

  (* `delete c` removes the focused `Svg.node` and moves focus to its next sibling, previous sibling, or parent.

     Example: `let val d = SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"] in List.null (#children (#root (toDocument (delete (valOf (firstChild (fromDocument d))))))) end` *)
  val delete : cursor -> cursor

  (* `insertBefore node c` inserts `node` immediately before the focused `Svg.node`, keeping focus on the same node.

     Example: `let val d = SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "B"] val c = insertBefore (SvgBuild.title "A") (valOf (firstChild (fromDocument d))) in List.length (#children (#root (toDocument c))) = 2 end` *)
  val insertBefore : Svg.node -> cursor -> cursor

  (* `insertAfter node c` inserts `node` immediately after the focused `Svg.node`, keeping focus on the same node.

     Example: `let val d = SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"] val c = insertAfter (SvgBuild.title "B") (valOf (firstChild (fromDocument d))) in List.length (#children (#root (toDocument c))) = 2 end` *)
  val insertAfter : Svg.node -> cursor -> cursor

  (* `toDocument c` zips `c` back to the root and returns the reconstructed `Svg.document`.

     Example: `List.length (#children (#root (toDocument (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"]))))) = 1` *)
  val toDocument : cursor -> Svg.document

  (* ---- Queries and tree traversals ---- *)

  (* `findById (doc, targetId)` returns the first node in `doc` carrying `id = targetId` in preorder, or `NONE`.

     Example: `Option.isSome (findById (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.rect [SvgBuild.id "r1"] {x = 0.0, y = 0.0, width = 4.0, height = 4.0}], "r1"))` *)
  val findById : Svg.document * string -> Svg.node option

  (* `select media selector doc` evaluates CSS selector `selector` against `doc` under `media` and returns matching nodes in preorder.

     Raises: `Svg.SvgError` with code `"SVG-SELECTOR"` if `selector` is syntactically invalid.

     Example: `List.length (select CssMedia.defaultEnv "g > rect.hi" (SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.g [] [SvgBuild.rect [SvgBuild.cls "hi"] {x = 0.0, y = 0.0, width = 5.0, height = 5.0}]])) = 1` *)
  val select : CssMedia.env -> string -> Svg.document -> Svg.node list

  (* `mapNodes f doc` applies `f` bottom-up to every `Svg.node` in `doc`.

     Example: `List.length (#children (#root (mapNodes (fn n => n) (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"])))) = 1` *)
  val mapNodes : (Svg.node -> Svg.node) -> Svg.document -> Svg.document

  (* `filterNodes pred doc` recursively keeps only nodes in `doc` satisfying `pred`.

     Example: `List.null (#children (#root (filterNodes (fn Svg.Comment _ => false | _ => true) (SvgBuild.doc {width = 10.0, height = 10.0} [Svg.Comment "drop"]))))` *)
  val filterNodes : (Svg.node -> bool) -> Svg.document -> Svg.document

  (* ---- Algebraic SVG transformations and composition passes ---- *)

  (* `inlineStylesheets {media, dropStyleElements} doc` cascades `<style>` rules under `media` onto matched elements.

     Resolves specificity, `@media`, `!important`, shorthands, and `--*`/`var(...)`
     via `CssCascade`, preserving higher-precedence `inlineStyle` declarations
     and optionally removing `<style>` nodes when `dropStyleElements = true`.

     Example: `let val d = Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><style>rect { fill: #ff0000; }</style><rect width=\"10\" height=\"10\"/></svg>" val d' = inlineStylesheets {media = CssMedia.defaultEnv, dropStyleElements = true} d in List.length (#children (#root d')) = 1 end` *)
  val inlineStylesheets : {media : CssMedia.env, dropStyleElements : bool} -> Svg.document -> Svg.document

  (* `shapesToPaths doc` converts every `Rect`, `Circle`, `Ellipse`, `Line`, `Polyline`, and `Polygon` shape in `doc` to `Path`.

     Example: `case #children (#root (shapesToPaths (SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.circle [] {cx = 5.0, cy = 5.0, r = 4.0}]))) of [Svg.Shape {shape = Svg.Path _, ...}] => true | _ => false` *)
  val shapesToPaths : Svg.document -> Svg.document

  (* `normalizePaths {relative, expandShorthands, arcsToCubics} doc` rewrites every `Path` command list in `doc` according to the requested normalizations.

     Example: `let val d = shapesToPaths (SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.circle [] {cx = 5.0, cy = 5.0, r = 4.0}]) val d' = normalizePaths {relative = false, expandShorthands = true, arcsToCubics = true} d in case #children (#root d') of [Svg.Shape {shape = Svg.Path {d = cmds, ...}, ...}] => List.all (fn SvgPath.ArcTo _ => false | _ => true) cmds | _ => false end` *)
  val normalizePaths :
    {relative : bool, expandShorthands : bool, arcsToCubics : bool} ->
    Svg.document -> Svg.document

  (* `flattenTransforms doc` pushes safe affine transforms from `<g>` and shapes into geometry and clears absorbed `transform` attributes.

     Leaves transforms intact whenever pushing them would alter `clip-path`,
     `mask`, `filter`, `vector-effect="non-scaling-stroke"`, paint servers,
     non-isometric strokes, animations, or non-geometric children.

     Example: `let val d = SvgBuild.doc {width = 50.0, height = 50.0} [SvgBuild.g [SvgBuild.translate (10.0, 20.0)] [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 5.0, height = 5.0}]] in case #children (#root (flattenTransforms d)) of [Svg.Group {common, ...}] => List.null (#transform common) | _ => false end` *)
  val flattenTransforms : Svg.document -> Svg.document

  (* `pruneUnusedDefs doc` removes `<defs>` entries not transitively referenced from outside `<defs>`, dropping empty `<defs>` containers.

     Example: `let val d = SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.defs [SvgBuild.clipRect {id = "unused", x = 0.0, y = 0.0, width = 5.0, height = 5.0}], SvgBuild.rect [] {x = 0.0, y = 0.0, width = 10.0, height = 10.0}] in List.length (#children (#root (pruneUnusedDefs d))) = 1 end` *)
  val pruneUnusedDefs : Svg.document -> Svg.document

  (* `prefixIds prefix doc` prefixes every `id` in `doc` with `prefix` and rewrites all local `#id`, `url(#id)`, and `<style>` `#id` references.

     Example: `let val d = SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.rect [SvgBuild.id "r1"] {x = 0.0, y = 0.0, width = 5.0, height = 5.0}] in Option.isSome (findById (prefixIds "figA-" d, "figA-r1")) end` *)
  val prefixIds : string -> Svg.document -> Svg.document

  (* ---- Analytical vector bounding boxes ---- *)

  (* Pluggable callback measuring the local bounding box of a `<text>` element around anchor `(0, 0)`. *)
  type text_measurer = {
    text : string,
    fontFamily : string option,
    fontSizePx : real,
    fontWeight : string option,
    anchor : SvgStyle.text_anchor
  } -> Geom2d.box

  (* Configuration controlling stroke expansion, DPI, `<use>` DAG safety limits, and optional text measurement. *)
  type bounds_config = {
    includeStroke : bool,
    dpi : real,
    maxUseExpansion : int,
    maxRefDepth : int,
    textMeasurer : text_measurer option
  }

  (* Default bounding-box configuration: geometry only (`includeStroke = false`), 96 dpi, `maxUseExpansion = 10000`, `maxRefDepth = 64`, `textMeasurer = NONE`.

     Example: `not (#includeStroke defaultBoundsConfig) andalso #maxUseExpansion defaultBoundsConfig = 10000` *)
  val defaultBoundsConfig : bounds_config

  (* `heuristicTextMeasurer info` estimates a monospace-proportioned bounding box for `<text>` relative to its anchor point.

     Uses width `0.6 * fontSizePx * chars`, ascent `0.8 * fontSizePx`, and
     descent `0.2 * fontSizePx`, shifted horizontally according to `#anchor info`.

     Example: `let val b = heuristicTextMeasurer {text = "ABCD", fontFamily = NONE, fontSizePx = 10.0, fontWeight = NONE, anchor = SvgStyle.AnchorStart} in Real.abs (#maxX b - 24.0) < 1.0e~9 end` *)
  val heuristicTextMeasurer : text_measurer

  (* `bounds doc` computes the exact analytical tight bounding box of rendered vector geometry in `doc` using `defaultBoundsConfig`.

     Raises: `Svg.SvgError` with code `"USE-EXPANSION-LIMIT"` if `<use>` instantiation exceeds `defaultBoundsConfig` limits.

     Example: `case bounds (SvgBuild.doc {width = 100.0, height = 100.0} [SvgBuild.circle [SvgBuild.rotate 45.0] {cx = 0.0, cy = 0.0, r = 10.0}]) of Geom2d.Box b => Real.abs (#maxX b - 10.0) < 1.0e~9 | Geom2d.EmptyBox => false` *)
  val bounds : Svg.document -> Geom2d.bbox

  (* `boundsWith cfg doc` computes the exact analytical tight bounding box of rendered elements in `doc` under `cfg`.

     Transforms curves analytically before taking tight extrema, resolves nested
     `<svg>` `viewBox` matrices and `<use>` instances with cycle breaking,
     ignores non-rendered definitions and `display="none"` subtrees, and
     enforces `#maxUseExpansion cfg` and `#maxRefDepth cfg`.

     Raises: `Svg.SvgError` with code `"USE-EXPANSION-LIMIT"` when `<use>` expansion exceeds `#maxUseExpansion cfg` or `#maxRefDepth cfg`.

     Example: `case boundsWith {includeStroke = true, dpi = 96.0, maxUseExpansion = 10000, maxRefDepth = 64, textMeasurer = NONE} (SvgBuild.doc {width = 50.0, height = 50.0} [SvgBuild.rect [SvgBuild.strokeColor Color.black, SvgBuild.strokeWidth 4.0] {x = 10.0, y = 10.0, width = 10.0, height = 10.0}]) of Geom2d.Box b => Real.abs (#minX b - 8.0) < 1.0e~9 andalso Real.abs (#maxX b - 22.0) < 1.0e~9 | Geom2d.EmptyBox => false` *)
  val boundsWith : bounds_config -> Svg.document -> Geom2d.bbox

  (* `fitViewBox {padding, config} doc` computes `boundsWith config doc`, expands it by `padding`, and updates the root `viewBox` (and `width`/`height` if previously set).

     Example: `case #viewBox (#root (fitViewBox {padding = 5.0, config = defaultBoundsConfig} (SvgBuild.doc {width = 200.0, height = 200.0} [SvgBuild.rect [] {x = 10.0, y = 20.0, width = 30.0, height = 40.0}]))) of SOME vb => Real.abs (#minX vb - 5.0) < 1.0e~9 andalso Real.abs (#width vb - 40.0) < 1.0e~9 | NONE => false` *)
  val fitViewBox : {padding : real, config : bounds_config} -> Svg.document -> Svg.document

  (* ---- Security sanitization for untrusted SVGs ---- *)

  (* Configuration controlling removal of scripts, event handlers, `<foreignObject>`, external URIs, and `<use>` amplification bombs. *)
  type sanitize_config = {
    stripScripts : bool,
    stripEventAttrs : bool,
    stripForeignObject : bool,
    stripExternalRefs : bool,
    maxUseExpansion : int
  }

  (* Default sanitization configuration: strips scripts, `on*` event attributes, `<foreignObject>`, and external refs, with `maxUseExpansion = 10000`.

     Example: `#stripScripts defaultSanitizeConfig andalso #stripEventAttrs defaultSanitizeConfig andalso #maxUseExpansion defaultSanitizeConfig = 10000` *)
  val defaultSanitizeConfig : sanitize_config

  (* `sanitize cfg doc` returns a sanitized copy of `doc` stripped of active content and unsafe URIs per `cfg`.

     Raises: `Svg.SvgError` with code `"USE-EXPANSION-LIMIT"` if `<use>` expansion in `doc` exceeds `#maxUseExpansion cfg`.

     Example: `let val d = Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\" onload=\"evil()\"><script>alert(1)</script><rect width=\"10\" height=\"10\"/></svg>" val clean = sanitize defaultSanitizeConfig d in List.length (#children (#root clean)) = 1 andalso List.null (#extraAttrs (#common (#root clean))) end` *)
  val sanitize : sanitize_config -> Svg.document -> Svg.document
end
