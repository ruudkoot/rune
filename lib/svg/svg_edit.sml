(* Pure Huet zipper, CSS selector queries, algebraic passes, analytical bounds,
   and security sanitization for lib/svg (docs/plans/lib/svg.md, M9). *)

(* Implements: SVG_EDIT *)
structure SvgEdit :> SVG_EDIT =
struct
  (* ---- Deterministic string map/set & ASCII helpers (via lib/collections & Ascii) ---- *)

  type 'a smap = 'a StringMap.map
  val mapInsert = StringMap.insert
  val mapFind = StringMap.find
  fun setMem (s : unit smap, k : string) : bool = StringMap.member (s, k)
  fun setAdd (s : unit smap, k : string) : unit smap = StringMap.insert (s, k, ())

  val asciiLowerChar = Ascii.toLowerChar
  val asciiLower = Ascii.toLower
  val trimAscii = Ascii.trim

  fun pxLen (v : real) : CssValue.length =
    CssValue.DimLen (v, CssValue.Px)

  fun localFragmentOf (uri : string) : string option =
    let val t = trimAscii uri
    in
      if String.size t > 1 andalso String.sub (t, 0) = #"#" then
        SOME (String.extract (t, 1, NONE))
      else NONE
    end

  fun isIdAttr (a : Xml.attribute) : bool =
    let val q = #name a
    in
      (#uri q = NONE andalso #localName q = "id")
      orelse (#uri q = SOME XmlName.xmlNamespace andalso #localName q = "id")
    end

  fun isHrefAttr (a : Xml.attribute) : bool =
    let val q = #name a
    in
      (#uri q = NONE andalso #localName q = "href")
      orelse (#uri q = SOME XLink.xlinkNamespace andalso #localName q = "href")
    end

  fun xmlElemId (e : Xml.element) : string option =
    case List.find isIdAttr (#attributes e) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun nodeCommonOpt (n : Svg.node) : Svg.common option =
    case n of
      Svg.SvgEl r => SOME (#common r)
    | Svg.Group r => SOME (#common r)
    | Svg.Defs r => SOME (#common r)
    | Svg.Symbol r => SOME (#common r)
    | Svg.Use r => SOME (#common r)
    | Svg.Switch r => SOME (#common r)
    | Svg.Anchor r => SOME (#common r)
    | Svg.Shape r => SOME (#common r)
    | Svg.Text r => SOME (#common r)
    | Svg.Image r => SOME (#common r)
    | Svg.ForeignObject r => SOME (#common r)
    | Svg.LinearGradient r => SOME (#common r)
    | Svg.RadialGradient r => SOME (#common r)
    | Svg.Pattern r => SOME (#common r)
    | Svg.ClipPath r => SOME (#common r)
    | Svg.Mask r => SOME (#common r)
    | Svg.Marker r => SOME (#common r)
    | Svg.Filter r => SOME (#common r)
    | Svg.StyleSheet r => SOME (#common r)
    | Svg.Title r => SOME (#common r)
    | Svg.Desc r => SOME (#common r)
    | Svg.Metadata r => SOME (#common r)
    | Svg.View r => SOME (#common r)
    | Svg.Anim _ => NONE
    | Svg.RawElement _ => NONE
    | Svg.Comment _ => NONE
    | Svg.PI _ => NONE

  fun nodeIdOpt (n : Svg.node) : string option =
    case n of
      Svg.Anim a => xmlElemId (#extraXml a)
    | Svg.RawElement e => xmlElemId e
    | _ =>
        (case nodeCommonOpt n of
           SOME c => #id c
         | NONE => NONE)

  fun nodeChildren (n : Svg.node) : Svg.node list option =
    case n of
      Svg.SvgEl r => SOME (#children r)
    | Svg.Group r => SOME (#children r)
    | Svg.Defs r => SOME (#children r)
    | Svg.Symbol r => SOME (#children r)
    | Svg.Switch r => SOME (#children r)
    | Svg.Anchor r => SOME (#children r)
    | Svg.Shape r => SOME (#children r)
    | Svg.Pattern r => SOME (#children r)
    | Svg.ClipPath r => SOME (#children r)
    | Svg.Mask r => SOME (#children r)
    | Svg.Marker r => SOME (#children r)
    | _ => NONE

  fun withNodeChildren (n : Svg.node, kids : Svg.node list) : Svg.node =
    case n of
      Svg.SvgEl r =>
        Svg.SvgEl {
          x = #x r, y = #y r, width = #width r, height = #height r,
          viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
          common = #common r, children = kids
        }
    | Svg.Group r => Svg.Group {common = #common r, children = kids}
    | Svg.Defs r => Svg.Defs {common = #common r, children = kids}
    | Svg.Symbol r =>
        Svg.Symbol {
          viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
          refX = #refX r, refY = #refY r, width = #width r, height = #height r,
          common = #common r, children = kids
        }
    | Svg.Switch r => Svg.Switch {common = #common r, children = kids}
    | Svg.Anchor r =>
        Svg.Anchor {
          href = #href r, target = #target r, download = #download r,
          rel = #rel r, common = #common r, children = kids
        }
    | Svg.Shape r => Svg.Shape {shape = #shape r, common = #common r, children = kids}
    | Svg.Pattern r =>
        Svg.Pattern {
          x = #x r, y = #y r, width = #width r, height = #height r,
          viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
          patternUnits = #patternUnits r, patternContentUnits = #patternContentUnits r,
          patternTransform = #patternTransform r, href = #href r,
          common = #common r, children = kids
        }
    | Svg.ClipPath r =>
        Svg.ClipPath {clipPathUnits = #clipPathUnits r, common = #common r, children = kids}
    | Svg.Mask r =>
        Svg.Mask {
          x = #x r, y = #y r, width = #width r, height = #height r,
          maskUnits = #maskUnits r, maskContentUnits = #maskContentUnits r,
          maskType = #maskType r, common = #common r, children = kids
        }
    | Svg.Marker r =>
        Svg.Marker {
          viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
          refX = #refX r, refY = #refY r,
          markerWidth = #markerWidth r, markerHeight = #markerHeight r,
          markerUnits = #markerUnits r, orient = #orient r,
          common = #common r, children = kids
        }
    | _ => n

  fun withRootChildren (doc : Svg.document, kids : Svg.node list) : Svg.document =
    let val r = #root doc
    in
      {
        profile = #profile doc,
        baseUri = #baseUri doc,
        prolog = #prolog doc,
        root = {
          width = #width r,
          height = #height r,
          viewBox = #viewBox r,
          preserveAspectRatio = #preserveAspectRatio r,
          namespaces = #namespaces r,
          common = #common r,
          children = kids
        },
        epilog = #epilog doc
      }
    end

  fun withCommon (f : Svg.common -> Svg.common) (n : Svg.node) : Svg.node =
    case n of
      Svg.SvgEl r =>
        Svg.SvgEl {
          x = #x r, y = #y r, width = #width r, height = #height r,
          viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
          common = f (#common r), children = #children r
        }
    | Svg.Group r => Svg.Group {common = f (#common r), children = #children r}
    | Svg.Defs r => Svg.Defs {common = f (#common r), children = #children r}
    | Svg.Symbol r =>
        Svg.Symbol {
          viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
          refX = #refX r, refY = #refY r, width = #width r, height = #height r,
          common = f (#common r), children = #children r
        }
    | Svg.Use r =>
        Svg.Use {
          href = #href r, x = #x r, y = #y r, width = #width r, height = #height r,
          common = f (#common r)
        }
    | Svg.Switch r => Svg.Switch {common = f (#common r), children = #children r}
    | Svg.Anchor r =>
        Svg.Anchor {
          href = #href r, target = #target r, download = #download r,
          rel = #rel r, common = f (#common r), children = #children r
        }
    | Svg.Shape r => Svg.Shape {shape = #shape r, common = f (#common r), children = #children r}
    | Svg.Text r =>
        Svg.Text {
          x = #x r, y = #y r, dx = #dx r, dy = #dy r, rotate = #rotate r,
          textLength = #textLength r, common = f (#common r), children = #children r
        }
    | Svg.Image r =>
        Svg.Image {
          href = #href r, x = #x r, y = #y r, width = #width r, height = #height r,
          preserveAspectRatio = #preserveAspectRatio r, common = f (#common r)
        }
    | Svg.ForeignObject r =>
        Svg.ForeignObject {
          x = #x r, y = #y r, width = #width r, height = #height r,
          common = f (#common r), xmlChildren = #xmlChildren r
        }
    | Svg.LinearGradient r =>
        Svg.LinearGradient {
          x1 = #x1 r, y1 = #y1 r, x2 = #x2 r, y2 = #y2 r,
          gradientUnits = #gradientUnits r, gradientTransform = #gradientTransform r,
          spreadMethod = #spreadMethod r, href = #href r,
          common = f (#common r), stops = #stops r
        }
    | Svg.RadialGradient r =>
        Svg.RadialGradient {
          cx = #cx r, cy = #cy r, r = #r r, fx = #fx r, fy = #fy r, fr = #fr r,
          gradientUnits = #gradientUnits r, gradientTransform = #gradientTransform r,
          spreadMethod = #spreadMethod r, href = #href r,
          common = f (#common r), stops = #stops r
        }
    | Svg.Pattern r =>
        Svg.Pattern {
          x = #x r, y = #y r, width = #width r, height = #height r,
          viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
          patternUnits = #patternUnits r, patternContentUnits = #patternContentUnits r,
          patternTransform = #patternTransform r, href = #href r,
          common = f (#common r), children = #children r
        }
    | Svg.ClipPath r =>
        Svg.ClipPath {clipPathUnits = #clipPathUnits r, common = f (#common r), children = #children r}
    | Svg.Mask r =>
        Svg.Mask {
          x = #x r, y = #y r, width = #width r, height = #height r,
          maskUnits = #maskUnits r, maskContentUnits = #maskContentUnits r,
          maskType = #maskType r, common = f (#common r), children = #children r
        }
    | Svg.Marker r =>
        Svg.Marker {
          viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
          refX = #refX r, refY = #refY r,
          markerWidth = #markerWidth r, markerHeight = #markerHeight r,
          markerUnits = #markerUnits r, orient = #orient r,
          common = f (#common r), children = #children r
        }
    | Svg.Filter r =>
        Svg.Filter {
          x = #x r, y = #y r, width = #width r, height = #height r,
          filterUnits = #filterUnits r, primitiveUnits = #primitiveUnits r,
          common = f (#common r), primitives = #primitives r
        }
    | Svg.StyleSheet r =>
        Svg.StyleSheet {
          media = #media r, cssType = #cssType r, rawText = #rawText r,
          sheet = #sheet r, common = f (#common r)
        }
    | Svg.Title r => Svg.Title {text = #text r, common = f (#common r)}
    | Svg.Desc r => Svg.Desc {text = #text r, common = f (#common r)}
    | Svg.Metadata r => Svg.Metadata {xmlChildren = #xmlChildren r, common = f (#common r)}
    | Svg.View r =>
        Svg.View {
          viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
          common = f (#common r)
        }
    | Svg.Anim _ => n
    | Svg.RawElement _ => n
    | Svg.Comment _ => n
    | Svg.PI _ => n

  fun withFilterPrimCommon (f : Svg.common -> Svg.common) (fp : Svg.filter_primitive)
      : Svg.filter_primitive =
    case fp of
      Svg.FeBlend r => Svg.FeBlend {in1 = #in1 r, in2 = #in2 r, mode = #mode r, result = #result r, common = f (#common r)}
    | Svg.FeColorMatrix r => Svg.FeColorMatrix {in1 = #in1 r, matrixType = #matrixType r, values = #values r, result = #result r, common = f (#common r)}
    | Svg.FeComponentTransfer r => Svg.FeComponentTransfer {in1 = #in1 r, funcs = #funcs r, result = #result r, common = f (#common r)}
    | Svg.FeComposite r => Svg.FeComposite {in1 = #in1 r, in2 = #in2 r, operator = #operator r, k = #k r, result = #result r, common = f (#common r)}
    | Svg.FeConvolveMatrix r => Svg.FeConvolveMatrix {in1 = #in1 r, order = #order r, kernel = #kernel r, result = #result r, common = f (#common r)}
    | Svg.FeDiffuseLighting r => Svg.FeDiffuseLighting {in1 = #in1 r, surfaceScale = #surfaceScale r, diffuseConstant = #diffuseConstant r, light = #light r, result = #result r, common = f (#common r)}
    | Svg.FeDisplacementMap r => Svg.FeDisplacementMap {in1 = #in1 r, in2 = #in2 r, scale = #scale r, xChannel = #xChannel r, yChannel = #yChannel r, result = #result r, common = f (#common r)}
    | Svg.FeDropShadow r => Svg.FeDropShadow {in1 = #in1 r, dx = #dx r, dy = #dy r, stdDeviation = #stdDeviation r, floodColor = #floodColor r, floodOpacity = #floodOpacity r, result = #result r, common = f (#common r)}
    | Svg.FeFlood r => Svg.FeFlood {floodColor = #floodColor r, floodOpacity = #floodOpacity r, result = #result r, common = f (#common r)}
    | Svg.FeGaussianBlur r => Svg.FeGaussianBlur {in1 = #in1 r, stdDeviation = #stdDeviation r, edgeMode = #edgeMode r, result = #result r, common = f (#common r)}
    | Svg.FeImage r => Svg.FeImage {href = #href r, preserveAspectRatio = #preserveAspectRatio r, result = #result r, common = f (#common r)}
    | Svg.FeMerge r => Svg.FeMerge {nodes = #nodes r, result = #result r, common = f (#common r)}
    | Svg.FeMorphology r => Svg.FeMorphology {in1 = #in1 r, operator = #operator r, radius = #radius r, result = #result r, common = f (#common r)}
    | Svg.FeOffset r => Svg.FeOffset {in1 = #in1 r, dx = #dx r, dy = #dy r, result = #result r, common = f (#common r)}
    | Svg.FeSpecularLighting r => Svg.FeSpecularLighting {in1 = #in1 r, surfaceScale = #surfaceScale r, specularConstant = #specularConstant r, specularExponent = #specularExponent r, light = #light r, result = #result r, common = f (#common r)}
    | Svg.FeTile r => Svg.FeTile {in1 = #in1 r, result = #result r, common = f (#common r)}
    | Svg.FeTurbulence r => Svg.FeTurbulence {baseFrequency = #baseFrequency r, numOctaves = #numOctaves r, seed = #seed r, turbType = #turbType r, result = #result r, common = f (#common r)}
    | Svg.FeRaw e => Svg.FeRaw e

  (* ---- URL extraction / rewriting over CSS component values ---- *)

  fun extractUrlsFromCvs (cvs : CssSyntax.component_value list) : string list =
    let
      fun go ([], accRev) = accRev
        | go (cv :: rest, accRev) =
            let
              val acc1 =
                case cv of
                  CssSyntax.Token (CssSyntax.Url u) => u :: accRev
                | CssSyntax.FunctionBlock {name, args} =>
                    if asciiLower name = "url" then
                      let
                        fun findStr [] = accRev
                          | findStr (CssSyntax.Token (CssSyntax.String u) :: _) = u :: accRev
                          | findStr (_ :: rs) = findStr rs
                      in
                        findStr args
                      end
                    else go (args, accRev)
                | CssSyntax.CurlyBlock inner => go (inner, accRev)
                | CssSyntax.ParenBlock inner => go (inner, accRev)
                | CssSyntax.BracketBlock inner => go (inner, accRev)
                | CssSyntax.Token _ => accRev
            in
              go (rest, acc1)
            end
    in
      List.rev (go (cvs, []))
    end

  fun extractUrlsFromString (s : string) : string list =
    if s = "" then []
    else extractUrlsFromCvs (CssSyntax.parseComponentValues s)

  fun mapUrlsInCvs (f : string -> string) (cvs : CssSyntax.component_value list)
      : CssSyntax.component_value list * bool =
    let
      fun go ([], accRev, changed) = (List.rev accRev, changed)
        | go (cv :: rest, accRev, changed) =
            let
              val (cv', ch) =
                case cv of
                  CssSyntax.Token (CssSyntax.Url u) =>
                    let val u' = f u
                    in (CssSyntax.Token (CssSyntax.Url u'), u' <> u) end
                | CssSyntax.FunctionBlock {name, args} =>
                    if asciiLower name = "url" then
                      let
                        fun rwArgs ([], aRev, aCh) = (List.rev aRev, aCh)
                          | rwArgs (CssSyntax.Token (CssSyntax.String u) :: rs, aRev, aCh) =
                              let val u' = f u
                              in rwArgs (rs, CssSyntax.Token (CssSyntax.String u') :: aRev, aCh orelse u' <> u) end
                          | rwArgs (a :: rs, aRev, aCh) = rwArgs (rs, a :: aRev, aCh)
                        val (args', aCh) = rwArgs (args, [], false)
                      in
                        (CssSyntax.FunctionBlock {name = name, args = args'}, aCh)
                      end
                    else
                      let val (args', aCh) = go (args, [], false)
                      in (CssSyntax.FunctionBlock {name = name, args = args'}, aCh) end
                | CssSyntax.CurlyBlock inner =>
                    let val (inner', iCh) = go (inner, [], false)
                    in (CssSyntax.CurlyBlock inner', iCh) end
                | CssSyntax.ParenBlock inner =>
                    let val (inner', iCh) = go (inner, [], false)
                    in (CssSyntax.ParenBlock inner', iCh) end
                | CssSyntax.BracketBlock inner =>
                    let val (inner', iCh) = go (inner, [], false)
                    in (CssSyntax.BracketBlock inner', iCh) end
                | CssSyntax.Token _ => (cv, false)
            in
              go (rest, cv' :: accRev, changed orelse ch)
            end
    in
      go (cvs, [], false)
    end

  fun mapUrlsInString (f : string -> string) (s : string) : string =
    if s = "" then s
    else
      let val (cvs', changed) = mapUrlsInCvs f (CssSyntax.parseComponentValues s)
      in if changed then CssSyntax.formatValues cvs' else s end

  (* ---- 1. Pure Huet Zipper ---- *)

  datatype parent_frame =
      RootFrame of Svg.document
    | NodeFrame of Svg.node

  type step = {
    frame : parent_frame,
    leftRev : Svg.node list,
    right : Svg.node list
  }

  datatype cursor =
      AtRoot of Svg.document
    | AtNode of {focus : Svg.node, trail : step list}

  fun fromDocument (doc : Svg.document) : cursor = AtRoot doc

  fun current (c : cursor) : Svg.node option =
    case c of
      AtRoot _ => NONE
    | AtNode {focus, ...} => SOME focus

  fun up (c : cursor) : cursor option =
    case c of
      AtRoot _ => NONE
    | AtNode {focus, trail} =>
        (case trail of
           [] => NONE
         | {frame = RootFrame doc, leftRev, right} :: _ =>
             SOME (AtRoot (withRootChildren (doc, List.revAppend (leftRev, focus :: right))))
         | {frame = NodeFrame p, leftRev, right} :: rest =>
             SOME (AtNode {
               focus = withNodeChildren (p, List.revAppend (leftRev, focus :: right)),
               trail = rest
             }))

  fun firstChild (c : cursor) : cursor option =
    case c of
      AtRoot doc =>
        (case #children (#root doc) of
           [] => NONE
         | h :: t =>
             SOME (AtNode {focus = h, trail = [{frame = RootFrame doc, leftRev = [], right = t}]}))
    | AtNode {focus, trail} =>
        (case nodeChildren focus of
           SOME (h :: t) =>
             SOME (AtNode {
               focus = h,
               trail = {frame = NodeFrame focus, leftRev = [], right = t} :: trail
             })
         | _ => NONE)

  fun nextSibling (c : cursor) : cursor option =
    case c of
      AtRoot _ => NONE
    | AtNode {focus, trail} =>
        (case trail of
           {frame, leftRev, right = r :: rs} :: rest =>
             SOME (AtNode {
               focus = r,
               trail = {frame = frame, leftRev = focus :: leftRev, right = rs} :: rest
             })
         | _ => NONE)

  fun prevSibling (c : cursor) : cursor option =
    case c of
      AtRoot _ => NONE
    | AtNode {focus, trail} =>
        (case trail of
           {frame, leftRev = l :: ls, right} :: rest =>
             SOME (AtNode {
               focus = l,
               trail = {frame = frame, leftRev = ls, right = focus :: right} :: rest
             })
         | _ => NONE)

  fun replace (node : Svg.node) (c : cursor) : cursor =
    case c of
      AtRoot doc => AtRoot doc
    | AtNode {trail, ...} => AtNode {focus = node, trail = trail}

  fun delete (c : cursor) : cursor =
    case c of
      AtRoot doc => AtRoot doc
    | AtNode {focus = _, trail} =>
        (case trail of
           [] => c
         | {frame, leftRev, right = r :: rs} :: rest =>
             AtNode {focus = r, trail = {frame = frame, leftRev = leftRev, right = rs} :: rest}
         | {frame, leftRev = l :: ls, right = []} :: rest =>
             AtNode {focus = l, trail = {frame = frame, leftRev = ls, right = []} :: rest}
         | {frame = RootFrame doc, leftRev = [], right = []} :: _ =>
             AtRoot (withRootChildren (doc, []))
         | {frame = NodeFrame p, leftRev = [], right = []} :: rest =>
             AtNode {focus = withNodeChildren (p, []), trail = rest})

  fun insertBefore (node : Svg.node) (c : cursor) : cursor =
    case c of
      AtRoot doc => AtRoot doc
    | AtNode {focus, trail} =>
        (case trail of
           [] => c
         | {frame, leftRev, right} :: rest =>
             AtNode {
               focus = focus,
               trail = {frame = frame, leftRev = node :: leftRev, right = right} :: rest
             })

  fun insertAfter (node : Svg.node) (c : cursor) : cursor =
    case c of
      AtRoot doc => AtRoot doc
    | AtNode {focus, trail} =>
        (case trail of
           [] => c
         | {frame, leftRev, right} :: rest =>
             AtNode {
               focus = focus,
               trail = {frame = frame, leftRev = leftRev, right = node :: right} :: rest
             })

  fun toDocument (c : cursor) : Svg.document =
    case c of
      AtRoot doc => doc
    | AtNode _ =>
        (case up c of
           SOME c' => toDocument c'
         | NONE => raise Fail "SvgEdit.toDocument: invalid zipper state")

  (* ---- 2. Queries and Tree Traversals ---- *)

  fun findById (doc : Svg.document, targetId : string) : Svg.node option =
    let
      fun walk [] = NONE
        | walk ([] :: stack) = walk stack
        | walk ((n :: rest) :: stack) =
            if nodeIdOpt n = SOME targetId then SOME n
            else
              case nodeChildren n of
                SOME kids => walk (kids :: rest :: stack)
              | NONE => walk (rest :: stack)
    in
      walk [#children (#root doc)]
    end

  (* Preorder-indexed XML element cursor tree matching XmlCursor / CssCascade element indices. *)
  datatype indexed_cursor =
    IC of {cur : XmlCursor.cursor, idx : int, kids : indexed_cursor list}

  fun indexXmlDoc (xmlDoc : Xml.document) : indexed_cursor =
    let
      val nextIdx = ref 0
      fun build (cur : XmlCursor.cursor) : indexed_cursor =
        let
          val myIdx = !nextIdx
          val () = nextIdx := myIdx + 1
          val childIcs = List.map build (XmlCursor.childElements cur)
        in
          IC {cur = cur, idx = myIdx, kids = childIcs}
        end
    in
      build (XmlCursor.fromDocument xmlDoc)
    end

  val svgMatchEnv : CssSelect.match_env = SvgCss.svgMatchEnv

  fun isNonElemSvgNode (Svg.Comment _) = true
    | isNonElemSvgNode (Svg.PI _) = true
    | isNonElemSvgNode _ = false

  fun select (_ : CssMedia.env) (selStr : string) (doc : Svg.document) : Svg.node list =
    let
      val sels =
        CssSelect.parse selStr
        handle CssSelect.SelectorError msg =>
          raise Svg.SvgError {code = "SVG-SELECTOR", message = msg}
      val xmlDoc = Svg.toXml Svg.defaultWriteConfig doc
      val IC {kids = rootKids, ...} = indexXmlDoc xmlDoc
      val matchesRev = ref ([] : Svg.node list)

      fun walkList ([], _) = ()
        | walkList (n :: nRest, ics) =
            if isNonElemSvgNode n then walkList (nRest, ics)
            else
              (case ics of
                 [] => ()
               | IC {cur, kids = childIcs, ...} :: icRest =>
                   let
                     val () =
                       if XmlCssSelect.matches svgMatchEnv (sels, cur) then
                         matchesRev := n :: !matchesRev
                       else ()
                     val () =
                       case nodeChildren n of
                         SOME kids => walkList (kids, childIcs)
                       | NONE => ()
                   in
                     walkList (nRest, icRest)
                   end)
      val () = walkList (#children (#root doc), rootKids)
    in
      List.rev (!matchesRev)
    end

  fun mapNodeList (f : Svg.node -> Svg.node) (rootNodes : Svg.node list) : Svg.node list =
    let
      fun step (pending : Svg.node list, accRev : Svg.node list,
                stack : (Svg.node * Svg.node list * Svg.node list) list) : Svg.node list =
        case pending of
          [] =>
            let val built = List.rev accRev
            in
              case stack of
                [] => built
              | (parent, parentRest, parentAccRev) :: stackRest =>
                  let val n' = f (withNodeChildren (parent, built))
                  in step (parentRest, n' :: parentAccRev, stackRest) end
            end
        | n :: rest =>
            (case nodeChildren n of
               SOME kids => step (kids, [], (n, rest, accRev) :: stack)
             | NONE => step (rest, f n :: accRev, stack))
    in
      step (rootNodes, [], [])
    end

  fun mapNodes (f : Svg.node -> Svg.node) (doc : Svg.document) : Svg.document =
    withRootChildren (doc, mapNodeList f (#children (#root doc)))

  fun filterList (pred : Svg.node -> bool) (rootNodes : Svg.node list) : Svg.node list =
    let
      fun step (pending : Svg.node list, accRev : Svg.node list,
                stack : (Svg.node * Svg.node list * Svg.node list) list) : Svg.node list =
        case pending of
          [] =>
            let val built = List.rev accRev
            in
              case stack of
                [] => built
              | (parent, parentRest, parentAccRev) :: stackRest =>
                  let val n' = withNodeChildren (parent, built)
                  in step (parentRest, n' :: parentAccRev, stackRest) end
            end
        | n :: rest =>
            if pred n then
              (case nodeChildren n of
                 SOME kids => step (kids, [], (n, rest, accRev) :: stack)
               | NONE => step (rest, n :: accRev, stack))
            else
              step (rest, accRev, stack)
    in
      step (rootNodes, [], [])
    end

  fun filterNodes (pred : Svg.node -> bool) (doc : Svg.document) : Svg.document =
    withRootChildren (doc, filterList pred (#children (#root doc)))

  (* ---- 3. inlineStylesheets ---- *)

  fun containsVarCv (cvs : CssSyntax.component_value list) : bool =
    List.exists (fn cv =>
      case cv of
        CssSyntax.FunctionBlock {name, args} =>
          asciiLower name = "var" orelse containsVarCv args
      | CssSyntax.CurlyBlock xs => containsVarCv xs
      | CssSyntax.ParenBlock xs => containsVarCv xs
      | CssSyntax.BracketBlock xs => containsVarCv xs
      | CssSyntax.Token _ => false) cvs

  fun flattenActiveRules
        (mediaEnv : CssMedia.env)
        (baseMatchEnv : CssSelect.match_env)
        (sheet : CssSheet.t)
      : (CssSelect.match_env * CssSelect.selector_list * CssSyntax.declaration list) list =
    let
      fun updateNs (nsList, prefix, uri) =
        (prefix, uri) :: List.filter (fn (p, _) => p <> prefix) nsList

      fun go (env : CssSelect.match_env, items : CssSheet.t, accRev) =
        case items of
          [] => (env, accRev)
        | item :: rest =>
            (case item of
               CssSheet.NamespaceRule {prefix, uri} =>
                 let
                   val env' : CssSelect.match_env = {
                     namespaces = updateNs (#namespaces env, prefix, uri),
                     targetId = #targetId env,
                     activeStates = #activeStates env
                   }
                 in
                   go (env', rest, accRev)
                 end
             | CssSheet.StyleRule {selectors, declarations} =>
                 go (env, rest, (env, selectors, declarations) :: accRev)
             | CssSheet.MediaRule {query, items = inner} =>
                 if CssMedia.eval mediaEnv query then
                   let val (_, acc1) = go (env, inner, accRev)
                   in go (env, rest, acc1) end
                 else go (env, rest, accRev)
             | CssSheet.SupportsRule {items = inner, ...} =>
                 let val (_, acc1) = go (env, inner, accRev)
                 in go (env, rest, acc1) end
             | _ => go (env, rest, accRev))
      val (_, resRev) = go (baseMatchEnv, sheet, [])
    in
      List.rev resRev
    end

  fun styleSheetMatchesMedia (mediaEnv : CssMedia.env, mediaAttrOpt : string option) : bool =
    case mediaAttrOpt of
      NONE => true
    | SOME m =>
        let val t = trimAscii m
        in t = "" orelse CssMedia.eval mediaEnv (CssMedia.parseString t) end

  fun inlineStylesheets
        ({media, dropStyleElements} : {media : CssMedia.env, dropStyleElements : bool})
        (doc : Svg.document) : Svg.document =
    let
      (* Blank out <style media="..."> whose media query does not match so CssCascade
         ignores them while keeping exact XML element preorder indices identical. *)
      val activeSheetsRev = ref ([] : CssSheet.t list)

      fun prepNode (n : Svg.node) : Svg.node =
        case n of
          Svg.StyleSheet r =>
            let
              val sh =
                if List.null (#sheet r) andalso #rawText r <> "" then
                  CssSheet.parse (#rawText r)
                else #sheet r
            in
              if styleSheetMatchesMedia (media, #media r) then
                (activeSheetsRev := sh :: !activeSheetsRev; n)
              else
                Svg.StyleSheet {
                  media = #media r, cssType = #cssType r,
                  rawText = "", sheet = [], common = #common r
                }
            end
        | _ => n

      val docForCascade = mapNodes prepNode doc
      val activeSheets = List.rev (!activeSheetsRev)
      val flatRules =
        List.concat (List.map (flattenActiveRules media svgMatchEnv) activeSheets)

      val xmlDoc = Svg.toXml Svg.defaultWriteConfig docForCascade
      val cascadeCfg : CssCascade.config = {
        registry = SvgCss.svgRegistry,
        media = media,
        matchEnv = svgMatchEnv,
        userAgentSheets = [],
        authorSheets = [],
        importResolver = NONE,
        presAttrNames = #presAttrNames SvgCss.defaultSvgConfig
      }
      val computedVec = XmlCssCascade.cascadeDocument cascadeCfg xmlDoc
      val rootIc = indexXmlDoc xmlDoc

      fun applyToCommon (cur : XmlCursor.cursor, idx : int, c : Svg.common) : Svg.common =
        if idx >= Vector.length computedVec then c
        else
          let
            val st = Vector.sub (computedVec, idx)
            (* Collect property names from all matching active stylesheet rules. *)
            val propNamesRef = ref ([] : string list)
            val seenRef = ref (StringMap.empty : unit smap)
            fun addPropName p =
              let val lp = asciiLower p
              in
                if String.isPrefix "--" lp orelse setMem (!seenRef, lp) then ()
                else (seenRef := setAdd (!seenRef, lp); propNamesRef := lp :: !propNamesRef)
              end
            val () =
              List.app (fn (rEnv, sels, decls) =>
                if XmlCssSelect.matches rEnv (sels, cur) then
                  List.app (fn d =>
                    let val exp = CssValue.expandShorthand d
                    in List.app (fn ed => addPropName (#name ed)) exp end)
                    decls
                else ())
                flatRules
            (* Also resolve any existing inlineStyle / customDecls property using var(...). *)
            val () =
              List.app (fn d =>
                if containsVarCv (#value d) then addPropName (#name d) else ())
                (#inlineStyle c)
            val () =
              List.app (fn d =>
                if containsVarCv (#value d) then addPropName (#name d) else ())
                (#customDecls (#style c))

            val matchedProps = List.rev (!propNamesRef)
          in
            if List.null matchedProps then c
            else
              let
                fun hasInlineProp pname =
                  List.exists (fn d => asciiLower (#name d) = pname) (#inlineStyle c)

                fun replaceInlineProp (pname, valStr, decls) =
                  let
                    val cvs = CssSyntax.parseComponentValues valStr
                    fun go [] = []
                      | go (d :: rs) =
                          if asciiLower (#name d) = pname then
                            {name = #name d, value = cvs, important = #important d} :: go rs
                          else d :: go rs
                  in
                    go decls
                  end

                fun step (pname, (inlineAcc, presDeclsRev)) =
                  case CssCascade.get (st, pname) of
                    NONE => (inlineAcc, presDeclsRev)
                  | SOME v =>
                      if hasInlineProp pname then
                        (replaceInlineProp (pname, v, inlineAcc), presDeclsRev)
                      else
                        let
                          val decl : CssSyntax.declaration = {
                            name = pname,
                            value = CssSyntax.parseComponentValues v,
                            important = false
                          }
                        in
                          (inlineAcc, decl :: presDeclsRev)
                        end

                val (inline', presDeclsRev) =
                  List.foldl step (#inlineStyle c, []) matchedProps
                val style' =
                  if List.null presDeclsRev then #style c
                  else SvgStyle.merge (#style c, SvgStyle.fromDeclarations (List.rev presDeclsRev))
              in
                {
                  id = #id c, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
                  transform = #transform c, style = style', inlineStyle = inline',
                  ariaLabel = #ariaLabel c, role = #role c, dataAttrs = #dataAttrs c,
                  extraAttrs = #extraAttrs c
                }
              end
          end

      fun rewriteTextChildren ([], _) = []
        | rewriteTextChildren (tc :: rest, ics) =
            case tc of
              Svg.TextChars _ => tc :: rewriteTextChildren (rest, ics)
            | Svg.TextRaw (Xml.Element _) =>
                (case ics of
                   _ :: icRest => tc :: rewriteTextChildren (rest, icRest)
                 | [] => tc :: rewriteTextChildren (rest, []))
            | Svg.TextRaw _ => tc :: rewriteTextChildren (rest, ics)
            | Svg.TSpan r =>
                (case ics of
                   IC {cur, idx, kids = cIcs} :: icRest =>
                     Svg.TSpan {
                       x = #x r, y = #y r, dx = #dx r, dy = #dy r, rotate = #rotate r,
                       common = applyToCommon (cur, idx, #common r),
                       children = rewriteTextChildren (#children r, cIcs)
                     } :: rewriteTextChildren (rest, icRest)
                 | [] => tc :: rewriteTextChildren (rest, []))
            | Svg.TextPath r =>
                (case ics of
                   IC {cur, idx, kids = cIcs} :: icRest =>
                     Svg.TextPath {
                       href = #href r, path = #path r, startOffset = #startOffset r,
                       side = #side r, common = applyToCommon (cur, idx, #common r),
                       children = rewriteTextChildren (#children r, cIcs)
                     } :: rewriteTextChildren (rest, icRest)
                 | [] => tc :: rewriteTextChildren (rest, []))
            | Svg.TextAnchor r =>
                (case ics of
                   IC {cur, idx, kids = cIcs} :: icRest =>
                     Svg.TextAnchor {
                       href = #href r, target = #target r,
                       common = applyToCommon (cur, idx, #common r),
                       children = rewriteTextChildren (#children r, cIcs)
                     } :: rewriteTextChildren (rest, icRest)
                 | [] => tc :: rewriteTextChildren (rest, []))

      fun rewriteStops ([], _) = []
        | rewriteStops (s :: rest, ics) =
            case ics of
              IC {cur, idx, ...} :: icRest =>
                {
                  offset = #offset s, color = #color s, opacity = #opacity s,
                  common = applyToCommon (cur, idx, #common s)
                } :: rewriteStops (rest, icRest)
            | [] => s :: rest

      fun rewritePrims ([], _) = []
        | rewritePrims (fp :: rest, ics) =
            case ics of
              IC {cur, idx, ...} :: icRest =>
                withFilterPrimCommon (fn c => applyToCommon (cur, idx, c)) fp
                :: rewritePrims (rest, icRest)
            | [] => fp :: rest

      fun rewriteNodes ([], _) = []
        | rewriteNodes (n :: rest, ics) =
            if isNonElemSvgNode n then n :: rewriteNodes (rest, ics)
            else
              (case ics of
                 [] => n :: rewriteNodes (rest, [])
               | IC {cur, idx, kids = cIcs} :: icRest =>
                   let
                     val n1 = withCommon (fn c => applyToCommon (cur, idx, c)) n
                     val n2 =
                       case n1 of
                         Svg.Text r =>
                           Svg.Text {
                             x = #x r, y = #y r, dx = #dx r, dy = #dy r,
                             rotate = #rotate r, textLength = #textLength r,
                             common = #common r,
                             children = rewriteTextChildren (#children r, cIcs)
                           }
                       | Svg.LinearGradient r =>
                           Svg.LinearGradient {
                             x1 = #x1 r, y1 = #y1 r, x2 = #x2 r, y2 = #y2 r,
                             gradientUnits = #gradientUnits r,
                             gradientTransform = #gradientTransform r,
                             spreadMethod = #spreadMethod r, href = #href r,
                             common = #common r, stops = rewriteStops (#stops r, cIcs)
                           }
                       | Svg.RadialGradient r =>
                           Svg.RadialGradient {
                             cx = #cx r, cy = #cy r, r = #r r, fx = #fx r, fy = #fy r, fr = #fr r,
                             gradientUnits = #gradientUnits r,
                             gradientTransform = #gradientTransform r,
                             spreadMethod = #spreadMethod r, href = #href r,
                             common = #common r, stops = rewriteStops (#stops r, cIcs)
                           }
                       | Svg.Filter r =>
                           Svg.Filter {
                             x = #x r, y = #y r, width = #width r, height = #height r,
                             filterUnits = #filterUnits r, primitiveUnits = #primitiveUnits r,
                             common = #common r, primitives = rewritePrims (#primitives r, cIcs)
                           }
                       | _ =>
                           (case nodeChildren n1 of
                              SOME kids => withNodeChildren (n1, rewriteNodes (kids, cIcs))
                            | NONE => n1)
                   in
                     n2 :: rewriteNodes (rest, icRest)
                   end)

      val IC {cur = rootCur, idx = rootIdx, kids = rootKids} = rootIc
      val r = #root doc
      val rootCommon' = applyToCommon (rootCur, rootIdx, #common r)
      val rootChildren' = rewriteNodes (#children r, rootKids)
      val doc1 : Svg.document = {
        profile = #profile doc,
        baseUri = #baseUri doc,
        prolog = #prolog doc,
        root = {
          width = #width r, height = #height r, viewBox = #viewBox r,
          preserveAspectRatio = #preserveAspectRatio r,
          namespaces = #namespaces r, common = rootCommon',
          children = rootChildren'
        },
        epilog = #epilog doc
      }
    in
      if dropStyleElements then
        filterNodes (fn Svg.StyleSheet _ => false | _ => true) doc1
      else doc1
    end

  (* ---- 4. shapesToPaths & normalizePaths ---- *)

  fun resolveEnvOf (dpi : real, vw : real, vh : real, fontPx : real, rootFontPx : real, pctBase : real)
      : CssValue.resolve_env = {
    dpi = dpi,
    fontSizePx = fontPx,
    rootFontSizePx = rootFontPx,
    viewportWidthPx = vw,
    viewportHeightPx = vh,
    percentBasePx = pctBase
  }

  fun resolveLen (env : CssValue.resolve_env) (len : CssValue.length) : real =
    Option.getOpt (CssValue.resolveLengthPx env len, 0.0)

  fun resolveLenOpt (env : CssValue.resolve_env, default : real) (opt : CssValue.length option) : real =
    case opt of
      NONE => default
    | SOME l => Option.getOpt (CssValue.resolveLengthPx env l, default)

  fun diagBase (vw : real, vh : real) : real =
    Math.sqrt ((vw * vw + vh * vh) * 0.5)

  fun rootViewport (dpi : real, doc : Svg.document) : real * real =
    let
      val r = #root doc
      val baseEnv = resolveEnvOf (dpi, 800.0, 600.0, 16.0, 16.0, 800.0)
    in
      case #viewBox r of
        SOME vb =>
          (if #width vb > 0.0 then #width vb else 800.0,
           if #height vb > 0.0 then #height vb else 600.0)
      | NONE =>
          let
            val w = resolveLenOpt (baseEnv, 800.0) (#width r)
            val h = resolveLenOpt (resolveEnvOf (dpi, 800.0, 600.0, 16.0, 16.0, 600.0), 600.0) (#height r)
          in
            (if w > 0.0 then w else 800.0, if h > 0.0 then h else 600.0)
          end
    end

  fun shapeToPath (dpi : real, vw : real, vh : real, fontPx : real, rootFontPx : real) (sh : Svg.shape)
      : SvgPath.t =
    let
      val envX = resolveEnvOf (dpi, vw, vh, fontPx, rootFontPx, vw)
      val envY = resolveEnvOf (dpi, vw, vh, fontPx, rootFontPx, vh)
      val envD = resolveEnvOf (dpi, vw, vh, fontPx, rootFontPx, diagBase (vw, vh))
    in
      case sh of
        Svg.Rect {x, y, width, height, rx, ry} =>
          let
            val xv = resolveLenOpt (envX, 0.0) x
            val yv = resolveLenOpt (envY, 0.0) y
            val wv = resolveLen envX width
            val hv = resolveLen envY height
            val (rxv, ryv) =
              case (rx, ry) of
                (NONE, NONE) => (0.0, 0.0)
              | (SOME a, NONE) => let val v = resolveLen envX a in (v, v) end
              | (NONE, SOME b) => let val v = resolveLen envY b in (v, v) end
              | (SOME a, SOME b) => (resolveLen envX a, resolveLen envY b)
            val rx' = if rxv < 0.0 then 0.0 else rxv
            val ry' = if ryv < 0.0 then 0.0 else ryv
          in
            SvgPath.ofRect {x = xv, y = yv, width = wv, height = hv, rx = rx', ry = ry'}
          end
      | Svg.Circle {cx, cy, r} =>
          SvgPath.ofCircle {
            cx = resolveLenOpt (envX, 0.0) cx,
            cy = resolveLenOpt (envY, 0.0) cy,
            r = resolveLen envD r
          }
      | Svg.Ellipse {cx, cy, rx, ry} =>
          SvgPath.ofEllipse {
            cx = resolveLenOpt (envX, 0.0) cx,
            cy = resolveLenOpt (envY, 0.0) cy,
            rx = resolveLen envX rx,
            ry = resolveLen envY ry
          }
      | Svg.Line {x1, y1, x2, y2} =>
          SvgPath.ofLine {
            x1 = resolveLenOpt (envX, 0.0) x1,
            y1 = resolveLenOpt (envY, 0.0) y1,
            x2 = resolveLenOpt (envX, 0.0) x2,
            y2 = resolveLenOpt (envY, 0.0) y2
          }
      | Svg.Polyline pts => SvgPath.ofPolyline pts
      | Svg.Polygon pts => SvgPath.ofPolygon pts
      | Svg.Path {d, ...} => d
    end

  fun shapesToPaths (doc : Svg.document) : Svg.document =
    let
      val (vw, vh) = rootViewport (96.0, doc)
      fun conv (n : Svg.node) : Svg.node =
        case n of
          Svg.Shape {shape = Svg.Path _, ...} => n
        | Svg.Shape {shape, common, children} =>
            Svg.Shape {
              shape = Svg.Path {d = shapeToPath (96.0, vw, vh, 16.0, 16.0) shape, pathLength = NONE},
              common = common,
              children = children
            }
        | _ => n
    in
      mapNodes conv doc
    end

  fun normalizePaths
        ({relative, expandShorthands, arcsToCubics} :
          {relative : bool, expandShorthands : bool, arcsToCubics : bool})
        (doc : Svg.document) : Svg.document =
    let
      fun normPath (d : SvgPath.t) : SvgPath.t =
        let
          val d1 = if expandShorthands then SvgPath.expandShorthands d else d
          val d2 = if arcsToCubics then SvgPath.arcsToCubics d1 else d1
        in
          if relative then SvgPath.toRelative d2 else SvgPath.toAbsolute d2
        end

      fun normTextChild (tc : Svg.text_child) : Svg.text_child =
        case tc of
          Svg.TSpan r =>
            Svg.TSpan {
              x = #x r, y = #y r, dx = #dx r, dy = #dy r, rotate = #rotate r,
              common = #common r, children = List.map normTextChild (#children r)
            }
        | Svg.TextPath r =>
            Svg.TextPath {
              href = #href r, path = Option.map normPath (#path r),
              startOffset = #startOffset r, side = #side r,
              common = #common r, children = List.map normTextChild (#children r)
            }
        | Svg.TextAnchor r =>
            Svg.TextAnchor {
              href = #href r, target = #target r, common = #common r,
              children = List.map normTextChild (#children r)
            }
        | _ => tc

      fun conv (n : Svg.node) : Svg.node =
        case n of
          Svg.Shape {shape = Svg.Path {d, pathLength}, common, children} =>
            Svg.Shape {
              shape = Svg.Path {d = normPath d, pathLength = pathLength},
              common = common,
              children = children
            }
        | Svg.Text r =>
            Svg.Text {
              x = #x r, y = #y r, dx = #dx r, dy = #dy r, rotate = #rotate r,
              textLength = #textLength r, common = #common r,
              children = List.map normTextChild (#children r)
            }
        | _ => n
    in
      mapNodes conv doc
    end

  (* ---- 5. flattenTransforms ---- *)

  fun effectiveStyle (c : Svg.common) : SvgStyle.props =
    if List.null (#inlineStyle c) then #style c
    else SvgStyle.merge (#style c, SvgStyle.fromDeclarations (#inlineStyle c))

  fun isPaintServer (pOpt : SvgStyle.paint option) : bool =
    case pOpt of
      SOME (SvgStyle.PaintServer _) => true
    | _ => false

  fun hasActiveStroke (pOpt : SvgStyle.paint option) : bool =
    case pOpt of
      NONE => false
    | SOME SvgStyle.PaintNone => false
    | SOME _ => true

  fun clearTransform (c : Svg.common) : Svg.common = {
    id = #id c, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
    transform = [], style = #style c, inlineStyle = #inlineStyle c,
    ariaLabel = #ariaLabel c, role = #role c, dataAttrs = #dataAttrs c,
    extraAttrs = #extraAttrs c
  }

  fun isPureTranslation (m : Geom2d.matrix) : bool =
    Real.abs (#a m - 1.0) < 1.0e~12
    andalso Real.abs (#b m) < 1.0e~12
    andalso Real.abs (#c m) < 1.0e~12
    andalso Real.abs (#d m - 1.0) < 1.0e~12

  fun isAxisAlignedScale (m : Geom2d.matrix) : bool =
    Real.abs (#b m) < 1.0e~12
    andalso Real.abs (#c m) < 1.0e~12
    andalso #a m > 0.0
    andalso #d m > 0.0

  fun isIsometric (m : Geom2d.matrix) : bool =
    let
      val c1 = #a m * #a m + #b m * #b m
      val c2 = #c m * #c m + #d m * #d m
      val dot = #a m * #c m + #b m * #d m
    in
      Real.abs (c1 - 1.0) < 1.0e~9
      andalso Real.abs (c2 - 1.0) < 1.0e~9
      andalso Real.abs dot < 1.0e~9
    end

  fun isUniformSimilarity (m : Geom2d.matrix) : real option =
    let
      val c1 = #a m * #a m + #b m * #b m
      val c2 = #c m * #c m + #d m * #d m
      val dot = #a m * #c m + #b m * #d m
    in
      if c1 > 1.0e~12 andalso Real.abs (c1 - c2) < 1.0e~9 andalso Real.abs dot < 1.0e~9 then
        SOME (Math.sqrt c1)
      else NONE
    end

  fun isAbsoluteLength (l : CssValue.length) : bool =
    case l of
      CssValue.ZeroLen => true
    | CssValue.DimLen (_, u) =>
        (case u of
           CssValue.Px => true
         | CssValue.Pt => true
         | CssValue.Pc => true
         | CssValue.Mm => true
         | CssValue.Cm => true
         | CssValue.In => true
         | CssValue.Q => true
         | _ => false)
    | CssValue.CalcLength _ => false

  fun isAbsoluteLengthOpt (NONE) = true
    | isAbsoluteLengthOpt (SOME l) = isAbsoluteLength l

  fun shapeHasAbsoluteLengths (sh : Svg.shape) : bool =
    case sh of
      Svg.Rect {x, y, width, height, rx, ry} =>
        isAbsoluteLengthOpt x andalso isAbsoluteLengthOpt y
        andalso isAbsoluteLength width andalso isAbsoluteLength height
        andalso isAbsoluteLengthOpt rx andalso isAbsoluteLengthOpt ry
    | Svg.Circle {cx, cy, r} =>
        isAbsoluteLengthOpt cx andalso isAbsoluteLengthOpt cy andalso isAbsoluteLength r
    | Svg.Ellipse {cx, cy, rx, ry} =>
        isAbsoluteLengthOpt cx andalso isAbsoluteLengthOpt cy
        andalso isAbsoluteLength rx andalso isAbsoluteLength ry
    | Svg.Line {x1, y1, x2, y2} =>
        isAbsoluteLengthOpt x1 andalso isAbsoluteLengthOpt y1
        andalso isAbsoluteLengthOpt x2 andalso isAbsoluteLengthOpt y2
    | Svg.Polyline _ => true
    | Svg.Polygon _ => true
    | Svg.Path _ => true

  fun hasUnsafeCommonProps (c : Svg.common) : bool =
    let val st = effectiveStyle c
    in
      Option.isSome (#clipPath st)
      orelse Option.isSome (#mask st)
      orelse Option.isSome (#filter st)
      orelse #vectorEffect st = SOME SvgStyle.NonScalingStroke
      orelse isPaintServer (#fill st)
      orelse isPaintServer (#stroke st)
    end

  fun hasAnimChild (kids : Svg.node list) : bool =
    List.exists (fn Svg.Anim _ => true | _ => false) kids

  fun flattenTransforms (doc : Svg.document) : Svg.document =
    let
      val (vw, vh) = rootViewport (96.0, doc)
      val env = resolveEnvOf (96.0, vw, vh, 16.0, 16.0, vw)

      fun applyToShape (m : Geom2d.matrix, sh : Svg.shape) : Svg.shape =
        case sh of
          Svg.Path {d, pathLength} =>
            Svg.Path {d = SvgPath.transform m d, pathLength = pathLength}
        | Svg.Polyline pts =>
            Svg.Polyline (List.map (fn p => Geom2d.applyPoint (m, p)) pts)
        | Svg.Polygon pts =>
            Svg.Polygon (List.map (fn p => Geom2d.applyPoint (m, p)) pts)
        | Svg.Line {x1, y1, x2, y2} =>
            let
              val p1 = Geom2d.applyPoint (m, Geom2d.pt (resolveLenOpt (env, 0.0) x1, resolveLenOpt (env, 0.0) y1))
              val p2 = Geom2d.applyPoint (m, Geom2d.pt (resolveLenOpt (env, 0.0) x2, resolveLenOpt (env, 0.0) y2))
            in
              Svg.Line {
                x1 = SOME (pxLen (#x p1)), y1 = SOME (pxLen (#y p1)),
                x2 = SOME (pxLen (#x p2)), y2 = SOME (pxLen (#y p2))
              }
            end
        | Svg.Rect {x, y, width, height, rx, ry} =>
            if isPureTranslation m then
              Svg.Rect {
                x = SOME (pxLen (resolveLenOpt (env, 0.0) x + #e m)),
                y = SOME (pxLen (resolveLenOpt (env, 0.0) y + #f m)),
                width = width, height = height, rx = rx, ry = ry
              }
            else if isAxisAlignedScale m then
              let
                val (rx', ry') =
                  case (rx, ry) of
                    (NONE, NONE) => (NONE, NONE)
                  | (SOME lx, NONE) =>
                      let val v = resolveLen env lx
                      in (SOME (pxLen (v * #a m)), SOME (pxLen (v * #d m))) end
                  | (NONE, SOME ly) =>
                      let val v = resolveLen env ly
                      in (SOME (pxLen (v * #a m)), SOME (pxLen (v * #d m))) end
                  | (SOME lx, SOME ly) =>
                      (SOME (pxLen (resolveLen env lx * #a m)),
                       SOME (pxLen (resolveLen env ly * #d m)))
              in
                Svg.Rect {
                  x = SOME (pxLen (resolveLenOpt (env, 0.0) x * #a m + #e m)),
                  y = SOME (pxLen (resolveLenOpt (env, 0.0) y * #d m + #f m)),
                  width = pxLen (resolveLen env width * #a m),
                  height = pxLen (resolveLen env height * #d m),
                  rx = rx',
                  ry = ry'
                }
              end
            else
              Svg.Path {
                d = SvgPath.transform m (shapeToPath (96.0, vw, vh, 16.0, 16.0) sh),
                pathLength = NONE
              }
        | Svg.Circle {cx, cy, r} =>
            (case isUniformSimilarity m of
               SOME sc =>
                 let val c' = Geom2d.applyPoint (m, Geom2d.pt (resolveLenOpt (env, 0.0) cx, resolveLenOpt (env, 0.0) cy))
                 in
                   Svg.Circle {
                     cx = SOME (pxLen (#x c')),
                     cy = SOME (pxLen (#y c')),
                     r = pxLen (resolveLen env r * sc)
                   }
                 end
             | NONE =>
                 Svg.Path {
                   d = SvgPath.transform m (shapeToPath (96.0, vw, vh, 16.0, 16.0) sh),
                   pathLength = NONE
                 })
        | Svg.Ellipse {cx, cy, rx, ry} =>
            if isPureTranslation m then
              Svg.Ellipse {
                cx = SOME (pxLen (resolveLenOpt (env, 0.0) cx + #e m)),
                cy = SOME (pxLen (resolveLenOpt (env, 0.0) cy + #f m)),
                rx = rx, ry = ry
              }
            else if isAxisAlignedScale m then
              Svg.Ellipse {
                cx = SOME (pxLen (resolveLenOpt (env, 0.0) cx * #a m + #e m)),
                cy = SOME (pxLen (resolveLenOpt (env, 0.0) cy * #d m + #f m)),
                rx = pxLen (resolveLen env rx * #a m),
                ry = pxLen (resolveLen env ry * #d m)
              }
            else
              Svg.Path {
                d = SvgPath.transform m (shapeToPath (96.0, vw, vh, 16.0, 16.0) sh),
                pathLength = NONE
              }

      fun nextInherited (ancStroke : bool, ancPaintSrv : bool, c : Svg.common) : bool * bool =
        let
          val st = effectiveStyle c
          val stroke' =
            case #stroke st of
              NONE => ancStroke
            | SOME SvgStyle.PaintNone => false
            | SOME _ => true
          val ps' = ancPaintSrv orelse isPaintServer (#fill st) orelse isPaintServer (#stroke st)
        in
          (stroke', ps')
        end

      fun canAbsorb (m : Geom2d.matrix, ancStroke : bool, ancPaintSrv : bool, n : Svg.node) : bool =
        case n of
          Svg.Title _ => true
        | Svg.Desc _ => true
        | Svg.Metadata _ => true
        | Svg.Comment _ => true
        | Svg.PI _ => true
        | Svg.Shape {shape, common, children} =>
            let
              val (effStroke, effPs) = nextInherited (ancStroke, ancPaintSrv, common)
              val ownM = SvgTransform.toMatrix (#transform common)
              val totalM = Geom2d.mul (m, ownM)
              val hasPathLen =
                case shape of Svg.Path {pathLength = SOME _, ...} => true | _ => false
            in
              not (hasUnsafeCommonProps common)
              andalso not effPs
              andalso not hasPathLen
              andalso not (hasAnimChild children)
              andalso shapeHasAbsoluteLengths shape
              andalso (not effStroke orelse isIsometric totalM)
            end
        | Svg.Group {common, children} =>
            let
              val (effStroke, effPs) = nextInherited (ancStroke, ancPaintSrv, common)
              val ownM = SvgTransform.toMatrix (#transform common)
              val totalM = Geom2d.mul (m, ownM)
            in
              not (hasUnsafeCommonProps common)
              andalso not effPs
              andalso not (hasAnimChild children)
              andalso List.all (fn ch => canAbsorb (totalM, effStroke, effPs, ch)) children
            end
        | _ => false

      fun pushNode (mOpt : Geom2d.matrix option, ancStroke : bool, ancPaintSrv : bool, n : Svg.node) : Svg.node =
        case n of
          Svg.Shape {shape, common, children} =>
            let
              val (effStroke, effPs) = nextInherited (ancStroke, ancPaintSrv, common)
              val hasOwnT = not (List.null (#transform common))
              val mCombinedOpt =
                case (mOpt, hasOwnT) of
                  (NONE, false) => NONE
                | (SOME m, false) => SOME m
                | (NONE, true) => SOME (SvgTransform.toMatrix (#transform common))
                | (SOME m, true) => SOME (Geom2d.mul (m, SvgTransform.toMatrix (#transform common)))
            in
              case mCombinedOpt of
                NONE => n
              | SOME totalM =>
                  if canAbsorb (Option.getOpt (mOpt, Geom2d.identity), ancStroke, ancPaintSrv, n) then
                    Svg.Shape {
                      shape = applyToShape (totalM, shape),
                      common = clearTransform common,
                      children = children
                    }
                  else n
            end
        | Svg.Group {common, children} =>
            let
              val (effStroke, effPs) = nextInherited (ancStroke, ancPaintSrv, common)
              val hasOwnT = not (List.null (#transform common))
              val mCombinedOpt =
                case (mOpt, hasOwnT) of
                  (NONE, false) => NONE
                | (SOME m, false) => SOME m
                | (NONE, true) => SOME (SvgTransform.toMatrix (#transform common))
                | (SOME m, true) => SOME (Geom2d.mul (m, SvgTransform.toMatrix (#transform common)))
            in
              case mCombinedOpt of
                NONE =>
                  Svg.Group {
                    common = common,
                    children = List.map (fn ch => pushNode (NONE, effStroke, effPs, ch)) children
                  }
              | SOME totalM =>
                  if not (hasUnsafeCommonProps common)
                     andalso not effPs
                     andalso not (hasAnimChild children)
                     andalso List.all (fn ch => canAbsorb (totalM, effStroke, effPs, ch)) children
                  then
                    Svg.Group {
                      common = clearTransform common,
                      children = List.map (fn ch => pushNode (SOME totalM, effStroke, effPs, ch)) children
                    }
                  else
                    (* Cannot absorb this group's transform; still flatten children independently. *)
                    Svg.Group {
                      common = common,
                      children = List.map (fn ch => pushNode (NONE, effStroke, effPs, ch)) children
                    }
            end
        | Svg.Anchor r =>
            let val (effStroke, effPs) = nextInherited (ancStroke, ancPaintSrv, #common r)
            in
              withNodeChildren (n, List.map (fn ch => pushNode (NONE, effStroke, effPs, ch)) (#children r))
            end
        | Svg.Switch r =>
            let val (effStroke, effPs) = nextInherited (ancStroke, ancPaintSrv, #common r)
            in
              withNodeChildren (n, List.map (fn ch => pushNode (NONE, effStroke, effPs, ch)) (#children r))
            end
        | Svg.SvgEl r =>
            let val (effStroke, effPs) = nextInherited (ancStroke, ancPaintSrv, #common r)
            in
              withNodeChildren (n, List.map (fn ch => pushNode (NONE, effStroke, effPs, ch)) (#children r))
            end
        | _ => n

      val rootC = #common (#root doc)
      val (rStroke, rPs) = nextInherited (false, false, rootC)
    in
      withRootChildren (doc, List.map (fn ch => pushNode (NONE, rStroke, rPs, ch)) (#children (#root doc)))
    end

  (* ---- 6. pruneUnusedDefs ---- *)

  fun collectLocalRefsInUrlStr (s : string, acc : unit smap) : unit smap =
    List.foldl (fn (u, m) =>
      case localFragmentOf u of
        SOME id => setAdd (m, id)
      | NONE => m) acc (extractUrlsFromString s)

  fun collectLocalRefsInPaint (p : SvgStyle.paint, acc : unit smap) : unit smap =
    case p of
      SvgStyle.PaintServer {iri, fallback} =>
        let
          val acc1 =
            case localFragmentOf iri of
              SOME id => setAdd (acc, id)
            | NONE => acc
        in
          case fallback of
            SOME fb => collectLocalRefsInPaint (fb, acc1)
          | NONE => acc1
        end
    | _ => acc

  fun collectLocalRefsInXmlElem (e : Xml.element, acc : unit smap) : unit smap =
    let
      val acc1 =
        List.foldl (fn (a, m) =>
          let
            val m1 =
              if isHrefAttr a then
                (case localFragmentOf (#value a) of
                   SOME id => setAdd (m, id)
                 | NONE => m)
              else m
          in
            collectLocalRefsInUrlStr (#value a, m1)
          end) acc (#attributes e)
    in
      List.foldl (fn (child, m) =>
        case child of
          Xml.Element ce => collectLocalRefsInXmlElem (ce, m)
        | _ => m) acc1 (#children e)
    end

  fun collectLocalRefsInCommon (c : Svg.common, acc : unit smap) : unit smap =
    let
      val st = #style c
      val acc1 = Option.getOpt (Option.map (fn p => collectLocalRefsInPaint (p, acc)) (#fill st), acc)
      val acc2 = Option.getOpt (Option.map (fn p => collectLocalRefsInPaint (p, acc1)) (#stroke st), acc1)
      fun addOptStr (opt, m) =
        case opt of
          NONE => m
        | SOME s => collectLocalRefsInUrlStr (s, m)
      val acc3 =
        addOptStr (#clipPath st,
          addOptStr (#mask st,
            addOptStr (#filter st,
              addOptStr (#markerStart st,
                addOptStr (#markerMid st,
                  addOptStr (#markerEnd st, acc2))))))
      fun addDecls (ds : CssSyntax.declaration list, m) =
        List.foldl (fn (d, m0) =>
          List.foldl (fn (u, m1) =>
            case localFragmentOf u of
              SOME id => setAdd (m1, id)
            | NONE => m1) m0 (extractUrlsFromCvs (#value d))) m ds
      val acc4 = addDecls (#customDecls st, acc3)
      val acc5 = addDecls (#inlineStyle c, acc4)
    in
      List.foldl (fn (a, m) =>
        let
          val m1 =
            if isHrefAttr a then
              (case localFragmentOf (#value a) of
                 SOME id => setAdd (m, id)
               | NONE => m)
            else m
        in
          collectLocalRefsInUrlStr (#value a, m1)
        end) acc5 (#extraAttrs c)
    end

  fun collectLocalRefsInSheet (items : CssSheet.t, acc : unit smap) : unit smap =
    let
      fun addDecls (ds : CssSyntax.declaration list, m) =
        List.foldl (fn (d, m0) =>
          List.foldl (fn (u, m1) =>
            case localFragmentOf u of
              SOME id => setAdd (m1, id)
            | NONE => m1) m0 (extractUrlsFromCvs (#value d))) m ds
    in
      List.foldl (fn (item, m) =>
        case item of
          CssSheet.StyleRule {declarations, ...} => addDecls (declarations, m)
        | CssSheet.MediaRule {items = inner, ...} => collectLocalRefsInSheet (inner, m)
        | CssSheet.SupportsRule {items = inner, ...} => collectLocalRefsInSheet (inner, m)
        | _ => m) acc items
    end

  fun collectLocalRefsInTextChild (tc : Svg.text_child, acc : unit smap) : unit smap =
    case tc of
      Svg.TextChars _ => acc
    | Svg.TSpan r =>
        List.foldl collectLocalRefsInTextChild
          (collectLocalRefsInCommon (#common r, acc)) (#children r)
    | Svg.TextPath r =>
        let
          val m1 = collectLocalRefsInCommon (#common r, acc)
          val m2 =
            case Option.mapPartial localFragmentOf (#href r) of
              SOME id => setAdd (m1, id)
            | NONE => m1
        in
          List.foldl collectLocalRefsInTextChild m2 (#children r)
        end
    | Svg.TextAnchor r =>
        let
          val m1 = collectLocalRefsInCommon (#common r, acc)
          val m2 =
            case Option.mapPartial localFragmentOf (#href r) of
              SOME id => setAdd (m1, id)
            | NONE => m1
        in
          List.foldl collectLocalRefsInTextChild m2 (#children r)
        end
    | Svg.TextRaw (Xml.Element e) => collectLocalRefsInXmlElem (e, acc)
    | Svg.TextRaw _ => acc

  fun collectLocalRefsInFilterPrim (fp : Svg.filter_primitive, acc : unit smap) : unit smap =
    case fp of
      Svg.FeImage r =>
        let
          val m1 = collectLocalRefsInCommon (#common r, acc)
        in
          case Option.mapPartial localFragmentOf (#href r) of
            SOME id => setAdd (m1, id)
          | NONE => m1
        end
    | Svg.FeRaw e => collectLocalRefsInXmlElem (e, acc)
    | Svg.FeBlend r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeColorMatrix r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeComponentTransfer r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeComposite r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeConvolveMatrix r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeDiffuseLighting r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeDisplacementMap r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeDropShadow r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeFlood r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeGaussianBlur r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeMerge r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeMorphology r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeOffset r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeSpecularLighting r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeTile r => collectLocalRefsInCommon (#common r, acc)
    | Svg.FeTurbulence r => collectLocalRefsInCommon (#common r, acc)

  fun collectLocalRefsInNode (skipDefs : bool) (n : Svg.node, acc : unit smap) : unit smap =
    case n of
      Svg.Defs r =>
        if skipDefs then
          (* Keep global <style> sheets nested inside <defs> as reference sources too. *)
          List.foldl (fn (ch, m) =>
            case ch of
              Svg.StyleSheet _ => collectLocalRefsInNode false (ch, m)
            | _ => m) (collectLocalRefsInCommon (#common r, acc)) (#children r)
        else
          List.foldl (collectLocalRefsInNode false)
            (collectLocalRefsInCommon (#common r, acc)) (#children r)
    | _ =>
        let
          val m1 =
            case nodeCommonOpt n of
              SOME c => collectLocalRefsInCommon (c, acc)
            | NONE => acc
          fun addHrefOpt (hOpt, m) =
            case Option.mapPartial localFragmentOf hOpt of
              SOME id => setAdd (m, id)
            | NONE => m
          val m2 =
            case n of
              Svg.Use r => addHrefOpt (SOME (#href r), m1)
            | Svg.Anchor r => addHrefOpt (#href r, m1)
            | Svg.Image r => addHrefOpt (#href r, m1)
            | Svg.LinearGradient r =>
                List.foldl (fn (s, m) => collectLocalRefsInCommon (#common s, m))
                  (addHrefOpt (#href r, m1)) (#stops r)
            | Svg.RadialGradient r =>
                List.foldl (fn (s, m) => collectLocalRefsInCommon (#common s, m))
                  (addHrefOpt (#href r, m1)) (#stops r)
            | Svg.Pattern r => addHrefOpt (#href r, m1)
            | Svg.Text r => List.foldl collectLocalRefsInTextChild m1 (#children r)
            | Svg.Filter r => List.foldl collectLocalRefsInFilterPrim m1 (#primitives r)
            | Svg.StyleSheet r =>
                let
                  val sh =
                    if List.null (#sheet r) andalso #rawText r <> "" then CssSheet.parse (#rawText r)
                    else #sheet r
                in
                  collectLocalRefsInSheet (sh, m1)
                end
            | Svg.Anim a => collectLocalRefsInXmlElem (#extraXml a, m1)
            | Svg.RawElement e => collectLocalRefsInXmlElem (e, m1)
            | _ => m1
        in
          case nodeChildren n of
            SOME kids => List.foldl (collectLocalRefsInNode skipDefs) m2 kids
          | NONE => m2
        end

  fun filterPrimCommonOpt (fp : Svg.filter_primitive) : Svg.common option =
    case fp of
      Svg.FeBlend r => SOME (#common r)
    | Svg.FeColorMatrix r => SOME (#common r)
    | Svg.FeComponentTransfer r => SOME (#common r)
    | Svg.FeComposite r => SOME (#common r)
    | Svg.FeConvolveMatrix r => SOME (#common r)
    | Svg.FeDiffuseLighting r => SOME (#common r)
    | Svg.FeDisplacementMap r => SOME (#common r)
    | Svg.FeDropShadow r => SOME (#common r)
    | Svg.FeFlood r => SOME (#common r)
    | Svg.FeGaussianBlur r => SOME (#common r)
    | Svg.FeImage r => SOME (#common r)
    | Svg.FeMerge r => SOME (#common r)
    | Svg.FeMorphology r => SOME (#common r)
    | Svg.FeOffset r => SOME (#common r)
    | Svg.FeSpecularLighting r => SOME (#common r)
    | Svg.FeTile r => SOME (#common r)
    | Svg.FeTurbulence r => SOME (#common r)
    | Svg.FeRaw _ => NONE

  fun collectDefinedIdsInXmlNodes (rootNodes : Xml.node list, acc0 : string list) : string list =
    let
      fun walk ([], acc) = acc
        | walk ([] :: stack, acc) = walk (stack, acc)
        | walk ((xn :: rest) :: stack, acc) =
            (case xn of
               Xml.Element e =>
                 let
                   val acc1 =
                     case xmlElemId e of
                       SOME id => id :: acc
                     | NONE => acc
                 in
                   walk (#children e :: rest :: stack, acc1)
                 end
             | _ => walk (rest :: stack, acc))
    in
      walk ([rootNodes], acc0)
    end

  fun collectDefinedIdsInXmlElem (e : Xml.element, acc : string list) : string list =
    collectDefinedIdsInXmlNodes ([Xml.Element e], acc)

  fun collectDefinedIdsInFilterPrim (fp : Svg.filter_primitive, acc : string list) : string list =
    let
      val acc1 =
        case filterPrimCommonOpt fp of
          SOME c => (case #id c of SOME id => id :: acc | NONE => acc)
        | NONE => acc
    in
      case fp of
        Svg.FeComponentTransfer r =>
          List.foldl collectDefinedIdsInXmlElem acc1 (#funcs r)
      | Svg.FeDiffuseLighting r =>
          (case #light r of SOME e => collectDefinedIdsInXmlElem (e, acc1) | NONE => acc1)
      | Svg.FeSpecularLighting r =>
          (case #light r of SOME e => collectDefinedIdsInXmlElem (e, acc1) | NONE => acc1)
      | Svg.FeRaw e => collectDefinedIdsInXmlElem (e, acc1)
      | _ => acc1
    end

  fun collectDefinedIdsInNode (rootNode : Svg.node, acc0 : string list) : string list =
    let
      fun walk ([], acc) = acc
        | walk ([] :: stack, acc) = walk (stack, acc)
        | walk ((n :: rest) :: stack, acc) =
            let
              val acc1 =
                case nodeIdOpt n of
                  SOME id => id :: acc
                | NONE => acc
              val acc2 =
                case n of
                  Svg.LinearGradient r =>
                    List.foldl (fn (s, a) => case #id (#common s) of SOME id => id :: a | NONE => a) acc1 (#stops r)
                | Svg.RadialGradient r =>
                    List.foldl (fn (s, a) => case #id (#common s) of SOME id => id :: a | NONE => a) acc1 (#stops r)
                | Svg.Filter r =>
                    List.foldl collectDefinedIdsInFilterPrim acc1 (#primitives r)
                | Svg.RawElement e =>
                    collectDefinedIdsInXmlNodes (#children e, acc1)
                | Svg.Anim a =>
                    collectDefinedIdsInXmlNodes (#children (#extraXml a), acc1)
                | Svg.ForeignObject r =>
                    collectDefinedIdsInXmlNodes (#xmlChildren r, acc1)
                | Svg.Metadata r =>
                    collectDefinedIdsInXmlNodes (#xmlChildren r, acc1)
                | Svg.Text r =>
                    let
                      fun tcIds (tc, a) =
                        case tc of
                          Svg.TSpan t =>
                            List.foldl tcIds (case #id (#common t) of SOME id => id :: a | NONE => a) (#children t)
                        | Svg.TextPath t =>
                            List.foldl tcIds (case #id (#common t) of SOME id => id :: a | NONE => a) (#children t)
                        | Svg.TextAnchor t =>
                            List.foldl tcIds (case #id (#common t) of SOME id => id :: a | NONE => a) (#children t)
                        | Svg.TextRaw xn => collectDefinedIdsInXmlNodes ([xn], a)
                        | _ => a
                    in
                      List.foldl tcIds acc1 (#children r)
                    end
                | _ => acc1
            in
              case nodeChildren n of
                SOME kids => walk (kids :: rest :: stack, acc2)
              | NONE => walk (rest :: stack, acc2)
            end
    in
      walk ([[rootNode]], acc0)
    end

  fun isAlwaysKeptInDefs (n : Svg.node) : bool =
    case n of
      Svg.StyleSheet _ => true
    | Svg.Title _ => true
    | Svg.Desc _ => true
    | Svg.Metadata _ => true
    | Svg.Comment _ => true
    | Svg.PI _ => true
    | _ => false

  fun pruneUnusedDefs (doc : Svg.document) : Svg.document =
    let
      (* 1. Collect all direct children of every <defs> in the document. *)
      val defEntriesRev = ref ([] : (string list * unit smap) list)
      fun scanDefs (n : Svg.node) : unit =
        case n of
          Svg.Defs {children, ...} =>
            List.app (fn ch =>
              let
                val defIds = collectDefinedIdsInNode (ch, [])
                val outRefs = collectLocalRefsInNode false (ch, StringMap.empty)
              in
                defEntriesRev := (defIds, outRefs) :: !defEntriesRev;
                scanDefs ch
              end) children
        | _ =>
            (case nodeChildren n of
               SOME kids => List.app scanDefs kids
             | NONE => ())
      val () = List.app scanDefs (#children (#root doc))
      val defEntries = List.rev (!defEntriesRev)

      (* 2. Seed reachable IDs from everything outside <defs>. *)
      val seed0 = collectLocalRefsInCommon (#common (#root doc), StringMap.empty)
      val seed = List.foldl (collectLocalRefsInNode true) seed0 (#children (#root doc))

      (* 3. Fixed-point reachability across transitive <defs> references. *)
      fun unionSet (src : unit smap, dst : unit smap, changed : bool) : unit smap * bool =
        let
          val u = StringMap.unionWith (fn ((), ()) => ()) (dst, src)
        in
          (u, changed orelse StringMap.size u > StringMap.size dst)
        end

      fun fixpoint (reach : unit smap) : unit smap =
        let
          val (reach', grew) =
            List.foldl (fn ((defIds, outRefs), (acc, ch)) =>
              if List.exists (fn id => setMem (acc, id)) defIds then
                unionSet (outRefs, acc, ch)
              else (acc, ch))
              (reach, false) defEntries
        in
          if grew then fixpoint reach' else reach'
        end

      val reachable = fixpoint seed

      (* 4. Filter <defs> children and drop empty <defs>. *)
      fun pruneList (ns : Svg.node list) : Svg.node list =
        let
          fun go ([], accRev) = List.rev accRev
            | go (n :: rest, accRev) =
                (case n of
                   Svg.Defs {common, children} =>
                     let
                       val kept0 =
                         List.filter (fn ch =>
                           isAlwaysKeptInDefs ch
                           orelse List.exists (fn id => setMem (reachable, id))
                                    (collectDefinedIdsInNode (ch, [])))
                           children
                       val kept = pruneList kept0
                     in
                       if List.null kept then go (rest, accRev)
                       else go (rest, Svg.Defs {common = common, children = kept} :: accRev)
                     end
                 | _ =>
                     let
                       val n' =
                         case nodeChildren n of
                           SOME kids => withNodeChildren (n, pruneList kids)
                         | NONE => n
                     in
                       go (rest, n' :: accRev)
                     end)
        in
          go (ns, [])
        end
    in
      withRootChildren (doc, pruneList (#children (#root doc)))
    end

  (* ---- 7. prefixIds ---- *)

  fun prefixIds (prefix : string) (doc : Svg.document) : Svg.document =
    if prefix = "" then doc
    else
      let
        fun rewriteLocalFrag (uri : string) : string =
          case localFragmentOf uri of
            SOME id => "#" ^ prefix ^ id
          | NONE => uri

        fun rewriteUrlStr (s : string) : string =
          mapUrlsInString rewriteLocalFrag s

        fun rewritePaint (p : SvgStyle.paint) : SvgStyle.paint =
          case p of
            SvgStyle.PaintServer {iri, fallback} =>
              SvgStyle.PaintServer {
                iri = rewriteLocalFrag iri,
                fallback = Option.map rewritePaint fallback
              }
          | _ => p

        fun rewriteDecl (d : CssSyntax.declaration) : CssSyntax.declaration =
          let val (v', _) = mapUrlsInCvs rewriteLocalFrag (#value d)
          in {name = #name d, value = v', important = #important d} end

        fun rewriteStyle (st : SvgStyle.props) : SvgStyle.props = {
          fill = Option.map rewritePaint (#fill st),
          fillRule = #fillRule st,
          fillOpacity = #fillOpacity st,
          stroke = Option.map rewritePaint (#stroke st),
          strokeWidth = #strokeWidth st,
          strokeOpacity = #strokeOpacity st,
          strokeLinecap = #strokeLinecap st,
          strokeLinejoin = #strokeLinejoin st,
          strokeMiterlimit = #strokeMiterlimit st,
          strokeDasharray = #strokeDasharray st,
          strokeDashoffset = #strokeDashoffset st,
          opacity = #opacity st,
          paintOrder = #paintOrder st,
          vectorEffect = #vectorEffect st,
          markerStart = Option.map rewriteUrlStr (#markerStart st),
          markerMid = Option.map rewriteUrlStr (#markerMid st),
          markerEnd = Option.map rewriteUrlStr (#markerEnd st),
          clipPath = Option.map rewriteUrlStr (#clipPath st),
          clipRule = #clipRule st,
          mask = Option.map rewriteUrlStr (#mask st),
          filter = Option.map rewriteUrlStr (#filter st),
          color = #color st,
          colorInterpolation = #colorInterpolation st,
          colorInterpolationFilters = #colorInterpolationFilters st,
          display = #display st,
          visibility = #visibility st,
          overflow = #overflow st,
          mixBlendMode = #mixBlendMode st,
          isolation = #isolation st,
          fontFamily = #fontFamily st,
          fontSize = #fontSize st,
          fontWeight = #fontWeight st,
          fontStyle = #fontStyle st,
          textAnchor = #textAnchor st,
          dominantBaseline = #dominantBaseline st,
          letterSpacing = #letterSpacing st,
          whiteSpace = #whiteSpace st,
          customDecls = List.map rewriteDecl (#customDecls st)
        }

        fun rewriteAttr (a : Xml.attribute) : Xml.attribute =
          let
            val v1 =
              if isIdAttr a andalso #value a <> "" then prefix ^ #value a
              else if isHrefAttr a then rewriteLocalFrag (#value a)
              else rewriteUrlStr (#value a)
          in
            {name = #name a, value = v1, attrType = #attrType a, specified = #specified a}
          end

        fun rewriteXmlElem (e : Xml.element) : Xml.element = {
          name = #name e,
          namespaces = #namespaces e,
          attributes = List.map rewriteAttr (#attributes e),
          children = List.map (fn Xml.Element ce => Xml.Element (rewriteXmlElem ce) | other => other) (#children e)
        }

        fun rewriteCommon (c : Svg.common) : Svg.common = {
          id = Option.map (fn s => prefix ^ s) (#id c),
          classes = #classes c,
          lang = #lang c,
          tabindex = #tabindex c,
          transform = #transform c,
          style = rewriteStyle (#style c),
          inlineStyle = List.map rewriteDecl (#inlineStyle c),
          ariaLabel = #ariaLabel c,
          role = #role c,
          dataAttrs = #dataAttrs c,
          extraAttrs = List.map rewriteAttr (#extraAttrs c)
        }

        fun rewriteSimple (sel : CssSelect.simple_selector) : CssSelect.simple_selector =
          case sel of
            CssSelect.IdSel id => CssSelect.IdSel (prefix ^ id)
          | CssSelect.AttrSel {ns, name = "id", op_ = CssSelect.AttrEq v, case_} =>
              CssSelect.AttrSel {ns = ns, name = "id", op_ = CssSelect.AttrEq (prefix ^ v), case_ = case_}
          | CssSelect.PseudoClass pc => CssSelect.PseudoClass (rewritePseudo pc)
          | _ => sel

        and rewritePseudo (pc : CssSelect.pseudo_class) : CssSelect.pseudo_class =
          case pc of
            CssSelect.PcNthChild (nth, selsOpt) =>
              CssSelect.PcNthChild (nth, Option.map (List.map rewriteComplex) selsOpt)
          | CssSelect.PcNthLastChild (nth, selsOpt) =>
              CssSelect.PcNthLastChild (nth, Option.map (List.map rewriteComplex) selsOpt)
          | CssSelect.PcIs sels => CssSelect.PcIs (List.map rewriteComplex sels)
          | CssSelect.PcWhere sels => CssSelect.PcWhere (List.map rewriteComplex sels)
          | CssSelect.PcNot sels => CssSelect.PcNot (List.map rewriteComplex sels)
          | CssSelect.PcHas items =>
              CssSelect.PcHas (List.map (fn (combOpt, cx) => (combOpt, rewriteComplex cx)) items)
          | _ => pc

        and rewriteComplex (CssSelect.Complex {head, tail}) : CssSelect.complex_selector =
          CssSelect.Complex {
            head = List.map rewriteSimple head,
            tail = List.map (fn (comb, comp) => (comb, List.map rewriteSimple comp)) tail
          }

        fun rewriteSheetItem (item : CssSheet.sheet_item) : CssSheet.sheet_item =
          case item of
            CssSheet.StyleRule {selectors, declarations} =>
              CssSheet.StyleRule {
                selectors = List.map rewriteComplex selectors,
                declarations = List.map rewriteDecl declarations
              }
          | CssSheet.MediaRule {query, items} =>
              CssSheet.MediaRule {query = query, items = List.map rewriteSheetItem items}
          | CssSheet.SupportsRule {condition, items} =>
              CssSheet.SupportsRule {condition = condition, items = List.map rewriteSheetItem items}
          | _ => item

        fun rewriteTextChild (tc : Svg.text_child) : Svg.text_child =
          case tc of
            Svg.TextChars s => Svg.TextChars s
          | Svg.TSpan r =>
              Svg.TSpan {
                x = #x r, y = #y r, dx = #dx r, dy = #dy r, rotate = #rotate r,
                common = rewriteCommon (#common r),
                children = List.map rewriteTextChild (#children r)
              }
          | Svg.TextPath r =>
              Svg.TextPath {
                href = Option.map rewriteLocalFrag (#href r),
                path = #path r, startOffset = #startOffset r, side = #side r,
                common = rewriteCommon (#common r),
                children = List.map rewriteTextChild (#children r)
              }
          | Svg.TextAnchor r =>
              Svg.TextAnchor {
                href = Option.map rewriteLocalFrag (#href r),
                target = #target r, common = rewriteCommon (#common r),
                children = List.map rewriteTextChild (#children r)
              }
          | Svg.TextRaw (Xml.Element e) => Svg.TextRaw (Xml.Element (rewriteXmlElem e))
          | Svg.TextRaw other => Svg.TextRaw other

        fun rewriteFilterPrim (fp : Svg.filter_primitive) : Svg.filter_primitive =
          case fp of
            Svg.FeImage r =>
              Svg.FeImage {
                href = Option.map rewriteLocalFrag (#href r),
                preserveAspectRatio = #preserveAspectRatio r,
                result = #result r,
                common = rewriteCommon (#common r)
              }
          | Svg.FeRaw e => Svg.FeRaw (rewriteXmlElem e)
          | _ => withFilterPrimCommon rewriteCommon fp

        fun rewriteStop (s : Svg.gradient_stop) : Svg.gradient_stop = {
          offset = #offset s, color = #color s, opacity = #opacity s,
          common = rewriteCommon (#common s)
        }

        fun rewriteNode (n : Svg.node) : Svg.node =
          let val n1 = withCommon rewriteCommon n
          in
            case n1 of
              Svg.Use r =>
                Svg.Use {
                  href = rewriteLocalFrag (#href r),
                  x = #x r, y = #y r, width = #width r, height = #height r,
                  common = #common r
                }
            | Svg.Anchor r =>
                Svg.Anchor {
                  href = Option.map rewriteLocalFrag (#href r),
                  target = #target r, download = #download r, rel = #rel r,
                  common = #common r, children = #children r
                }
            | Svg.Image r =>
                Svg.Image {
                  href = Option.map rewriteLocalFrag (#href r),
                  x = #x r, y = #y r, width = #width r, height = #height r,
                  preserveAspectRatio = #preserveAspectRatio r, common = #common r
                }
            | Svg.LinearGradient r =>
                Svg.LinearGradient {
                  x1 = #x1 r, y1 = #y1 r, x2 = #x2 r, y2 = #y2 r,
                  gradientUnits = #gradientUnits r, gradientTransform = #gradientTransform r,
                  spreadMethod = #spreadMethod r,
                  href = Option.map rewriteLocalFrag (#href r),
                  common = #common r, stops = List.map rewriteStop (#stops r)
                }
            | Svg.RadialGradient r =>
                Svg.RadialGradient {
                  cx = #cx r, cy = #cy r, r = #r r, fx = #fx r, fy = #fy r, fr = #fr r,
                  gradientUnits = #gradientUnits r, gradientTransform = #gradientTransform r,
                  spreadMethod = #spreadMethod r,
                  href = Option.map rewriteLocalFrag (#href r),
                  common = #common r, stops = List.map rewriteStop (#stops r)
                }
            | Svg.Pattern r =>
                Svg.Pattern {
                  x = #x r, y = #y r, width = #width r, height = #height r,
                  viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
                  patternUnits = #patternUnits r, patternContentUnits = #patternContentUnits r,
                  patternTransform = #patternTransform r,
                  href = Option.map rewriteLocalFrag (#href r),
                  common = #common r, children = #children r
                }
            | Svg.Text r =>
                Svg.Text {
                  x = #x r, y = #y r, dx = #dx r, dy = #dy r, rotate = #rotate r,
                  textLength = #textLength r, common = #common r,
                  children = List.map rewriteTextChild (#children r)
                }
            | Svg.Filter r =>
                Svg.Filter {
                  x = #x r, y = #y r, width = #width r, height = #height r,
                  filterUnits = #filterUnits r, primitiveUnits = #primitiveUnits r,
                  common = #common r, primitives = List.map rewriteFilterPrim (#primitives r)
                }
            | Svg.StyleSheet r =>
                let
                  val sh0 =
                    if List.null (#sheet r) andalso #rawText r <> "" then CssSheet.parse (#rawText r)
                    else #sheet r
                  val sh' = List.map rewriteSheetItem sh0
                  val raw' = if List.null sh' then #rawText r else CssSheet.toString sh'
                in
                  Svg.StyleSheet {
                    media = #media r, cssType = #cssType r,
                    rawText = raw', sheet = sh', common = #common r
                  }
                end
            | Svg.Anim a =>
                Svg.Anim {
                  kind = #kind a, attributeName = #attributeName a,
                  fromVal = #fromVal a, toVal = #toVal a, values = #values a,
                  dur = #dur a, beginSpec = #beginSpec a,
                  repeatCount = #repeatCount a, fillMode = #fillMode a,
                  extraXml = rewriteXmlElem (#extraXml a)
                }
            | Svg.RawElement e => Svg.RawElement (rewriteXmlElem e)
            | _ => n1
          end

        val r = #root doc
        val doc1 = mapNodes rewriteNode doc
        val r1 = #root doc1
      in
        {
          profile = #profile doc,
          baseUri = #baseUri doc,
          prolog = #prolog doc,
          root = {
            width = #width r, height = #height r, viewBox = #viewBox r,
            preserveAspectRatio = #preserveAspectRatio r,
            namespaces = #namespaces r,
            common = rewriteCommon (#common r),
            children = #children r1
          },
          epilog = #epilog doc
        }
      end

  (* ---- 8. Exact Analytical Bounding Boxes ---- *)

  type text_measurer = {
    text : string,
    fontFamily : string option,
    fontSizePx : real,
    fontWeight : string option,
    anchor : SvgStyle.text_anchor
  } -> Geom2d.box

  type bounds_config = {
    includeStroke : bool,
    dpi : real,
    maxUseExpansion : int,
    maxRefDepth : int,
    textMeasurer : text_measurer option
  }

  val defaultBoundsConfig : bounds_config = {
    includeStroke = false,
    dpi = 96.0,
    maxUseExpansion = 10000,
    maxRefDepth = 64,
    textMeasurer = NONE
  }

  fun heuristicTextMeasurer
        ({text, fontFamily = _, fontSizePx, fontWeight = _, anchor} :
          {text : string, fontFamily : string option, fontSizePx : real,
           fontWeight : string option, anchor : SvgStyle.text_anchor})
      : Geom2d.box =
    let
      val nChars = Real.fromInt (Utf8.size text)
      val w = 0.6 * fontSizePx * nChars
      val ascent = 0.8 * fontSizePx
      val descent = 0.2 * fontSizePx
      val (minX, maxX) =
        case anchor of
          SvgStyle.AnchorStart => (0.0, w)
        | SvgStyle.AnchorMiddle => (~(w * 0.5), w * 0.5)
        | SvgStyle.AnchorEnd => (~w, 0.0)
    in
      {minX = minX, minY = ~ascent, maxX = maxX, maxY = descent}
    end

  fun buildIdIndex (doc : Svg.document) : Svg.node smap =
    let
      fun walk ([], m) = m
        | walk ([] :: stack, m) = walk (stack, m)
        | walk ((n :: rest) :: stack, m) =
            let
              val m1 =
                case nodeIdOpt n of
                  SOME id => (case mapFind (m, id) of SOME _ => m | NONE => mapInsert (m, id, n))
                | NONE => m
            in
              case nodeChildren n of
                SOME kids => walk (kids :: rest :: stack, m1)
              | NONE => walk (rest :: stack, m1)
            end
    in
      walk ([#children (#root doc)], StringMap.empty)
    end

  fun collectTextContent (tcs : Svg.text_child list) : string =
    let
      fun go ([], accRev) = accRev
        | go (tc :: rest, accRev) =
            let
              val acc1 =
                case tc of
                  Svg.TextChars s => s :: accRev
                | Svg.TSpan r => go (#children r, accRev)
                | Svg.TextPath r => go (#children r, accRev)
                | Svg.TextAnchor r => go (#children r, accRev)
                | Svg.TextRaw (Xml.Text s) => s :: accRev
                | Svg.TextRaw _ => accRev
            in
              go (rest, acc1)
            end
    in
      String.concat (List.rev (go (tcs, [])))
    end

  fun isDisplayNone (st : SvgStyle.props) : bool =
    case #display st of
      SOME s => asciiLower (trimAscii s) = "none"
    | NONE => false

  type inh_state = {
    strokeActive : bool,
    strokeWidthPx : real,
    fontFamily : string option,
    fontSizePx : real,
    rootFontSizePx : real,
    fontWeight : string option,
    anchor : SvgStyle.text_anchor,
    vw : real,
    vh : real
  }

  fun updateInh (dpi : real, inh : inh_state, st : SvgStyle.props) : inh_state =
    let
      val diag = diagBase (#vw inh, #vh inh)
      val envFont = resolveEnvOf (dpi, #vw inh, #vh inh, #fontSizePx inh, #rootFontSizePx inh, #fontSizePx inh)
      val fontSizePx' =
        case #fontSize st of
          NONE => #fontSizePx inh
        | SOME l =>
            let val v = resolveLen envFont l
            in if v > 0.0 then v else #fontSizePx inh end
      val envDiag = resolveEnvOf (dpi, #vw inh, #vh inh, fontSizePx', #rootFontSizePx inh, diag)
      val strokeActive' =
        case #stroke st of
          NONE => #strokeActive inh
        | SOME SvgStyle.PaintNone => false
        | SOME _ => true
      val strokeWidthPx' =
        case #strokeWidth st of
          NONE => #strokeWidthPx inh
        | SOME l =>
            let val v = resolveLen envDiag l
            in if v >= 0.0 then v else #strokeWidthPx inh end
    in
      {
        strokeActive = strokeActive',
        strokeWidthPx = strokeWidthPx',
        fontFamily = (case #fontFamily st of SOME f => SOME f | NONE => #fontFamily inh),
        fontSizePx = fontSizePx',
        rootFontSizePx = #rootFontSizePx inh,
        fontWeight = (case #fontWeight st of SOME w => SOME w | NONE => #fontWeight inh),
        anchor = Option.getOpt (#textAnchor st, #anchor inh),
        vw = #vw inh,
        vh = #vh inh
      }
    end

  fun padBBoxXY (dx : real, dy : real, bb : Geom2d.bbox) : Geom2d.bbox =
    case bb of
      Geom2d.EmptyBox => Geom2d.EmptyBox
    | Geom2d.Box b =>
        Geom2d.Box {
          minX = #minX b - dx,
          minY = #minY b - dy,
          maxX = #maxX b + dx,
          maxY = #maxY b + dy
        }

  fun boundsWith (cfg : bounds_config) (doc : Svg.document) : Geom2d.bbox =
    let
      val dpi = #dpi cfg
      val idIndex = buildIdIndex doc
      val useCount = ref 0
      val (rootVw, rootVh) = rootViewport (dpi, doc)
      val rootStyle = effectiveStyle (#common (#root doc))
      val rootFontPx =
        case #fontSize rootStyle of
          SOME l =>
            let val v = resolveLen (resolveEnvOf (dpi, rootVw, rootVh, 16.0, 16.0, 16.0)) l
            in if v > 0.0 then v else 16.0 end
        | NONE => 16.0
      val initInh0 : inh_state = {
        strokeActive = false,
        strokeWidthPx = 1.0,
        fontFamily = NONE,
        fontSizePx = rootFontPx,
        rootFontSizePx = rootFontPx,
        fontWeight = NONE,
        anchor = SvgStyle.AnchorStart,
        vw = rootVw,
        vh = rootVh
      }
      val initInh = updateInh (dpi, initInh0, rootStyle)

      fun withViewport (inh : inh_state, vw' : real, vh' : real) : inh_state = {
        strokeActive = #strokeActive inh,
        strokeWidthPx = #strokeWidthPx inh,
        fontFamily = #fontFamily inh,
        fontSizePx = #fontSizePx inh,
        rootFontSizePx = #rootFontSizePx inh,
        fontWeight = #fontWeight inh,
        anchor = #anchor inh,
        vw = vw',
        vh = vh'
      }

      fun expandStroke (ctm : Geom2d.matrix, inh : inh_state, st : SvgStyle.props, bb : Geom2d.bbox) : Geom2d.bbox =
        if not (#includeStroke cfg) orelse not (#strokeActive inh) orelse #strokeWidthPx inh <= 0.0 then
          bb
        else
          let val hw = 0.5 * #strokeWidthPx inh
          in
            case #vectorEffect st of
              SOME SvgStyle.NonScalingStroke => Geom2d.padBBox hw bb
            | _ =>
                let
                  val dx = hw * Math.sqrt (#a ctm * #a ctm + #c ctm * #c ctm)
                  val dy = hw * Math.sqrt (#b ctm * #b ctm + #d ctm * #d ctm)
                in
                  padBBoxXY (dx, dy, bb)
                end
          end

      fun shapeBounds (ctm : Geom2d.matrix, inh : inh_state, st : SvgStyle.props, sh : Svg.shape) : Geom2d.bbox =
        let
          val raw =
            case sh of
              Svg.Line {x1, y1, x2, y2} =>
                let
                  val envX = resolveEnvOf (dpi, #vw inh, #vh inh, #fontSizePx inh, #rootFontSizePx inh, #vw inh)
                  val envY = resolveEnvOf (dpi, #vw inh, #vh inh, #fontSizePx inh, #rootFontSizePx inh, #vh inh)
                  val p1 = Geom2d.applyPoint (ctm, Geom2d.pt (resolveLenOpt (envX, 0.0) x1, resolveLenOpt (envY, 0.0) y1))
                  val p2 = Geom2d.applyPoint (ctm, Geom2d.pt (resolveLenOpt (envX, 0.0) x2, resolveLenOpt (envY, 0.0) y2))
                in
                  Geom2d.boxFromPoints [p1, p2]
                end
            | Svg.Polyline pts =>
                Geom2d.boxFromPoints (List.map (fn p => Geom2d.applyPoint (ctm, p)) pts)
            | Svg.Polygon pts =>
                Geom2d.boxFromPoints (List.map (fn p => Geom2d.applyPoint (ctm, p)) pts)
            | _ =>
                let
                  val path = shapeToPath (dpi, #vw inh, #vh inh, #fontSizePx inh, #rootFontSizePx inh) sh
                in
                  if List.null path then Geom2d.EmptyBox
                  else SvgPath.bounds (SvgPath.transform ctm path)
                end
        in
          expandStroke (ctm, inh, st, raw)
        end

      fun walkWorklist
            (work : (Geom2d.matrix * inh_state * int * unit smap * Svg.node list) list,
             acc : Geom2d.bbox) : Geom2d.bbox =
        case work of
          [] => acc
        | (_, _, _, _, []) :: stack => walkWorklist (stack, acc)
        | (ctm, inh, depth, activeRefs, n :: rest) :: stack =>
            let
              val tailWork = (ctm, inh, depth, activeRefs, rest) :: stack
            in
              case n of
                Svg.Defs _ => walkWorklist (tailWork, acc)
              | Svg.Symbol _ => walkWorklist (tailWork, acc)
              | Svg.ClipPath _ => walkWorklist (tailWork, acc)
              | Svg.Mask _ => walkWorklist (tailWork, acc)
              | Svg.Marker _ => walkWorklist (tailWork, acc)
              | Svg.Pattern _ => walkWorklist (tailWork, acc)
              | Svg.Filter _ => walkWorklist (tailWork, acc)
              | Svg.LinearGradient _ => walkWorklist (tailWork, acc)
              | Svg.RadialGradient _ => walkWorklist (tailWork, acc)
              | Svg.StyleSheet _ => walkWorklist (tailWork, acc)
              | Svg.Title _ => walkWorklist (tailWork, acc)
              | Svg.Desc _ => walkWorklist (tailWork, acc)
              | Svg.Metadata _ => walkWorklist (tailWork, acc)
              | Svg.View _ => walkWorklist (tailWork, acc)
              | Svg.Anim _ => walkWorklist (tailWork, acc)
              | Svg.RawElement _ => walkWorklist (tailWork, acc)
              | Svg.ForeignObject _ => walkWorklist (tailWork, acc)
              | Svg.Comment _ => walkWorklist (tailWork, acc)
              | Svg.PI _ => walkWorklist (tailWork, acc)
              | Svg.Group {common, children} =>
                  let val st = effectiveStyle common
                  in
                    if isDisplayNone st then walkWorklist (tailWork, acc)
                    else
                      let
                        val ctm1 = Geom2d.mul (ctm, SvgTransform.toMatrix (#transform common))
                        val inh1 = updateInh (dpi, inh, st)
                        val refs1 = case #id common of SOME s => setAdd (activeRefs, s) | NONE => activeRefs
                      in
                        walkWorklist ((ctm1, inh1, depth, refs1, children) :: tailWork, acc)
                      end
                  end
              | Svg.Anchor {common, children, ...} =>
                  let val st = effectiveStyle common
                  in
                    if isDisplayNone st then walkWorklist (tailWork, acc)
                    else
                      let
                        val ctm1 = Geom2d.mul (ctm, SvgTransform.toMatrix (#transform common))
                        val inh1 = updateInh (dpi, inh, st)
                        val refs1 = case #id common of SOME s => setAdd (activeRefs, s) | NONE => activeRefs
                      in
                        walkWorklist ((ctm1, inh1, depth, refs1, children) :: tailWork, acc)
                      end
                  end
              | Svg.Switch {common, children} =>
                  let val st = effectiveStyle common
                  in
                    if isDisplayNone st then walkWorklist (tailWork, acc)
                    else
                      let
                        val ctm1 = Geom2d.mul (ctm, SvgTransform.toMatrix (#transform common))
                        val inh1 = updateInh (dpi, inh, st)
                        val refs1 = case #id common of SOME s => setAdd (activeRefs, s) | NONE => activeRefs
                      in
                        walkWorklist ((ctm1, inh1, depth, refs1, children) :: tailWork, acc)
                      end
                  end
              | Svg.SvgEl {x, y, width, height, viewBox, preserveAspectRatio, common, children} =>
                  let val st = effectiveStyle common
                  in
                    if isDisplayNone st then walkWorklist (tailWork, acc)
                    else
                      let
                        val ctm1 = Geom2d.mul (ctm, SvgTransform.toMatrix (#transform common))
                        val inh1 = updateInh (dpi, inh, st)
                        val refs1 = case #id common of SOME s => setAdd (activeRefs, s) | NONE => activeRefs
                        val envX = resolveEnvOf (dpi, #vw inh1, #vh inh1, #fontSizePx inh1, #rootFontSizePx inh1, #vw inh1)
                        val envY = resolveEnvOf (dpi, #vw inh1, #vh inh1, #fontSizePx inh1, #rootFontSizePx inh1, #vh inh1)
                        val xv = resolveLenOpt (envX, 0.0) x
                        val yv = resolveLenOpt (envY, 0.0) y
                        val wv = resolveLenOpt (envX, #vw inh1) width
                        val hv = resolveLenOpt (envY, #vh inh1) height
                      in
                        if (Option.isSome width andalso (not (Real.isFinite wv) orelse wv <= 0.0))
                           orelse (Option.isSome height andalso (not (Real.isFinite hv) orelse hv <= 0.0))
                        then walkWorklist (tailWork, acc)
                        else
                          case viewBox of
                            SOME vb =>
                              if not (Real.isFinite (#width vb)) orelse not (Real.isFinite (#height vb))
                                 orelse #width vb <= 0.0 orelse #height vb <= 0.0
                              then walkWorklist (tailWork, acc)
                              else
                                let
                                  val par = Option.getOpt (preserveAspectRatio, {align = Geom2d.XMidYMid, meetOrSlice = Geom2d.Meet})
                                  val vbMat =
                                    Geom2d.viewBoxMatrix {
                                      viewBox = Geom2d.boxFromRect {x = #minX vb, y = #minY vb, width = #width vb, height = #height vb},
                                      viewport = Geom2d.boxFromRect {x = xv, y = yv, width = wv, height = hv},
                                      align = #align par,
                                      meetOrSlice = #meetOrSlice par
                                    }
                                  val ctm2 = Geom2d.mul (ctm1, vbMat)
                                  val inh2 = withViewport (inh1, #width vb, #height vb)
                                in
                                  walkWorklist ((ctm2, inh2, depth, refs1, children) :: tailWork, acc)
                                end
                          | NONE =>
                              let
                                val ctm2 = Geom2d.mul (ctm1, Geom2d.translate (xv, yv))
                                val inh2 = withViewport (inh1, wv, hv)
                              in
                                walkWorklist ((ctm2, inh2, depth, refs1, children) :: tailWork, acc)
                              end
                      end
                  end
              | Svg.Shape {shape, common, ...} =>
                  let val st = effectiveStyle common
                  in
                    if isDisplayNone st then walkWorklist (tailWork, acc)
                    else
                      let
                        val ctm1 = Geom2d.mul (ctm, SvgTransform.toMatrix (#transform common))
                        val inh1 = updateInh (dpi, inh, st)
                      in
                        walkWorklist (tailWork, Geom2d.unionBBox (acc, shapeBounds (ctm1, inh1, st, shape)))
                      end
                  end
              | Svg.Image {x, y, width, height, common, ...} =>
                  let val st = effectiveStyle common
                  in
                    if isDisplayNone st then walkWorklist (tailWork, acc)
                    else
                      let
                        val ctm1 = Geom2d.mul (ctm, SvgTransform.toMatrix (#transform common))
                        val inh1 = updateInh (dpi, inh, st)
                        val envX = resolveEnvOf (dpi, #vw inh1, #vh inh1, #fontSizePx inh1, #rootFontSizePx inh1, #vw inh1)
                        val envY = resolveEnvOf (dpi, #vw inh1, #vh inh1, #fontSizePx inh1, #rootFontSizePx inh1, #vh inh1)
                        val xv = resolveLenOpt (envX, 0.0) x
                        val yv = resolveLenOpt (envY, 0.0) y
                        val wv = resolveLenOpt (envX, 0.0) width
                        val hv = resolveLenOpt (envY, 0.0) height
                      in
                        if not (Real.isFinite wv) orelse not (Real.isFinite hv)
                           orelse wv <= 0.0 orelse hv <= 0.0
                        then walkWorklist (tailWork, acc)
                        else
                          let
                            val bb = Geom2d.Box (Geom2d.applyBox (ctm1, Geom2d.boxFromRect {x = xv, y = yv, width = wv, height = hv}))
                          in
                            walkWorklist (tailWork, Geom2d.unionBBox (acc, bb))
                          end
                      end
                  end
              | Svg.Text {x, y, dx, dy, common, children, ...} =>
                  (case #textMeasurer cfg of
                     NONE => walkWorklist (tailWork, acc)
                   | SOME measurer =>
                       let val st = effectiveStyle common
                       in
                         if isDisplayNone st then walkWorklist (tailWork, acc)
                         else
                           let
                             val txt = collectTextContent children
                           in
                             if txt = "" then walkWorklist (tailWork, acc)
                             else
                               let
                                 val ctm1 = Geom2d.mul (ctm, SvgTransform.toMatrix (#transform common))
                                 val inh1 = updateInh (dpi, inh, st)
                                 val envX = resolveEnvOf (dpi, #vw inh1, #vh inh1, #fontSizePx inh1, #rootFontSizePx inh1, #vw inh1)
                                 val envY = resolveEnvOf (dpi, #vw inh1, #vh inh1, #fontSizePx inh1, #rootFontSizePx inh1, #vh inh1)
                                 val x0 = case x of l :: _ => resolveLen envX l | [] => 0.0
                                 val y0 = case y of l :: _ => resolveLen envY l | [] => 0.0
                                 val dx0 = case dx of l :: _ => resolveLen envX l | [] => 0.0
                                 val dy0 = case dy of l :: _ => resolveLen envY l | [] => 0.0
                                 val localBox =
                                   measurer {
                                     text = txt,
                                     fontFamily = #fontFamily inh1,
                                     fontSizePx = #fontSizePx inh1,
                                     fontWeight = #fontWeight inh1,
                                     anchor = #anchor inh1
                                   }
                                 val shifted : Geom2d.box = {
                                   minX = #minX localBox + x0 + dx0,
                                   minY = #minY localBox + y0 + dy0,
                                   maxX = #maxX localBox + x0 + dx0,
                                   maxY = #maxY localBox + y0 + dy0
                                 }
                                 val bb = Geom2d.Box (Geom2d.applyBox (ctm1, shifted))
                               in
                                 walkWorklist (tailWork, Geom2d.unionBBox (acc, bb))
                               end
                           end
                       end)
              | Svg.Use {href, x, y, width, height, common} =>
                  let val st = effectiveStyle common
                  in
                    if isDisplayNone st then walkWorklist (tailWork, acc)
                    else
                      case localFragmentOf href of
                        NONE => walkWorklist (tailWork, acc)
                      | SOME targetId =>
                          let
                            val () = useCount := !useCount + 1
                            val () =
                              if !useCount > #maxUseExpansion cfg orelse depth >= #maxRefDepth cfg then
                                raise Svg.SvgError {
                                  code = "USE-EXPANSION-LIMIT",
                                  message = "<use> expansion limit exceeded"
                                }
                              else ()
                          in
                            if setMem (activeRefs, targetId) then walkWorklist (tailWork, acc)
                            else
                              case mapFind (idIndex, targetId) of
                                NONE => walkWorklist (tailWork, acc)
                              | SOME targetNode =>
                                  let
                                    val ctm1 = Geom2d.mul (ctm, SvgTransform.toMatrix (#transform common))
                                    val inh1 = updateInh (dpi, inh, st)
                                    val envX = resolveEnvOf (dpi, #vw inh1, #vh inh1, #fontSizePx inh1, #rootFontSizePx inh1, #vw inh1)
                                    val envY = resolveEnvOf (dpi, #vw inh1, #vh inh1, #fontSizePx inh1, #rootFontSizePx inh1, #vh inh1)
                                    val xv = resolveLenOpt (envX, 0.0) x
                                    val yv = resolveLenOpt (envY, 0.0) y
                                    val ctmUse = Geom2d.mul (ctm1, Geom2d.translate (xv, yv))
                                    val activeRefs' = setAdd (activeRefs, targetId)
                                  in
                                    case targetNode of
                                      Svg.Symbol {viewBox, preserveAspectRatio, width = symW, height = symH, common = symC, children = symKids, ...} =>
                                        let val symSt = effectiveStyle symC
                                        in
                                          if isDisplayNone symSt then walkWorklist (tailWork, acc)
                                          else
                                            let
                                              val ctmSym0 = Geom2d.mul (ctmUse, SvgTransform.toMatrix (#transform symC))
                                              val inhSym0 = updateInh (dpi, inh1, symSt)
                                              val wOpt =
                                                case width of
                                                  SOME l => SOME (resolveLen envX l)
                                                | NONE => Option.map (resolveLen envX) symW
                                              val hOpt =
                                                case height of
                                                  SOME l => SOME (resolveLen envY l)
                                                | NONE => Option.map (resolveLen envY) symH
                                              val dimDisabled =
                                                (case wOpt of
                                                   SOME w => not (Real.isFinite w) orelse w <= 0.0
                                                 | NONE => false)
                                                orelse
                                                (case hOpt of
                                                   SOME h => not (Real.isFinite h) orelse h <= 0.0
                                                 | NONE => false)
                                            in
                                              if dimDisabled then walkWorklist (tailWork, acc)
                                              else
                                                case viewBox of
                                                  SOME vb =>
                                                    if not (Real.isFinite (#width vb)) orelse not (Real.isFinite (#height vb))
                                                       orelse #width vb <= 0.0 orelse #height vb <= 0.0
                                                    then walkWorklist (tailWork, acc)
                                                    else
                                                      let
                                                        val wv = Option.getOpt (wOpt, #width vb)
                                                        val hv = Option.getOpt (hOpt, #height vb)
                                                        val par = Option.getOpt (preserveAspectRatio, {align = Geom2d.XMidYMid, meetOrSlice = Geom2d.Meet})
                                                        val vbMat =
                                                          Geom2d.viewBoxMatrix {
                                                            viewBox = Geom2d.boxFromRect {x = #minX vb, y = #minY vb, width = #width vb, height = #height vb},
                                                            viewport = Geom2d.boxFromRect {x = 0.0, y = 0.0, width = wv, height = hv},
                                                            align = #align par,
                                                            meetOrSlice = #meetOrSlice par
                                                          }
                                                      in
                                                        walkWorklist (
                                                          (Geom2d.mul (ctmSym0, vbMat),
                                                           withViewport (inhSym0, #width vb, #height vb),
                                                           depth + 1, activeRefs', symKids) :: tailWork,
                                                          acc)
                                                      end
                                                | NONE =>
                                                    let
                                                      val inhSym1 =
                                                        withViewport (inhSym0,
                                                          Option.getOpt (wOpt, #vw inhSym0),
                                                          Option.getOpt (hOpt, #vh inhSym0))
                                                    in
                                                      walkWorklist (
                                                        (ctmSym0, inhSym1, depth + 1, activeRefs', symKids) :: tailWork,
                                                        acc)
                                                    end
                                            end
                                        end
                                    | Svg.SvgEl sr =>
                                        let
                                          val effW = case width of SOME _ => width | NONE => #width sr
                                          val effH = case height of SOME _ => height | NONE => #height sr
                                          val overridden = Svg.SvgEl {
                                            x = #x sr, y = #y sr,
                                            width = effW, height = effH,
                                            viewBox = #viewBox sr,
                                            preserveAspectRatio = #preserveAspectRatio sr,
                                            common = #common sr,
                                            children = #children sr
                                          }
                                        in
                                          walkWorklist (
                                            (ctmUse, inh1, depth + 1, activeRefs', [overridden]) :: tailWork,
                                            acc)
                                        end
                                    | _ =>
                                        walkWorklist (
                                          (ctmUse, inh1, depth + 1, activeRefs', [targetNode]) :: tailWork,
                                          acc)
                                  end
                          end
                  end
            end
    in
      if isDisplayNone rootStyle then Geom2d.EmptyBox
      else
        walkWorklist (
          [(SvgTransform.toMatrix (#transform (#common (#root doc))),
            initInh, 0, StringMap.empty, #children (#root doc))],
          Geom2d.EmptyBox)
    end

  fun bounds (doc : Svg.document) : Geom2d.bbox =
    boundsWith defaultBoundsConfig doc

  fun fitViewBox
        ({padding, config} : {padding : real, config : bounds_config})
        (doc : Svg.document) : Svg.document =
    let
      val () =
        if not (Real.isFinite padding) then
          raise Svg.SvgError {
            code = "NON-FINITE-NUMBER",
            message = "fitViewBox padding must be finite"
          }
        else ()
    in
      case boundsWith config doc of
        Geom2d.EmptyBox => doc
      | Geom2d.Box b =>
          let
            val pb = Geom2d.padBox padding b
            val sz = Geom2d.boxSize pb
            val () =
              if not (Real.isFinite (#minX pb)) orelse not (Real.isFinite (#minY pb))
                 orelse not (Real.isFinite (#width sz)) orelse not (Real.isFinite (#height sz))
              then
                raise Svg.SvgError {
                  code = "NON-FINITE-NUMBER",
                  message = "fitViewBox computed non-finite viewBox"
                }
              else ()
            val r = #root doc
            val vb : Svg.view_box = {
              minX = #minX pb,
              minY = #minY pb,
              width = #width sz,
              height = #height sz
            }
            val w' = if Option.isSome (#width r) then SOME (pxLen (#width sz)) else NONE
            val h' = if Option.isSome (#height r) then SOME (pxLen (#height sz)) else NONE
          in
            {
              profile = #profile doc,
              baseUri = #baseUri doc,
              prolog = #prolog doc,
              root = {
                width = w',
                height = h',
                viewBox = SOME vb,
                preserveAspectRatio = #preserveAspectRatio r,
                namespaces = #namespaces r,
                common = #common r,
                children = #children r
              },
              epilog = #epilog doc
            }
          end
    end

  (* ---- 9. Security Sanitization ---- *)

  type sanitize_config = {
    stripScripts : bool,
    stripEventAttrs : bool,
    stripForeignObject : bool,
    stripExternalRefs : bool,
    maxUseExpansion : int
  }

  val defaultSanitizeConfig : sanitize_config = {
    stripScripts = true,
    stripEventAttrs = true,
    stripForeignObject = true,
    stripExternalRefs = true,
    maxUseExpansion = 10000
  }

  fun stripControlAndSpaces (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if Char.ord c <= 32 then loop (i + 1, acc)
            else loop (i + 1, asciiLowerChar c :: acc)
          end
    in
      loop (0, [])
    end

  fun isDangerousUri (raw : string) : bool =
    let val norm = stripControlAndSpaces raw
    in
      String.isPrefix "javascript:" norm
      orelse String.isPrefix "vbscript:" norm
      orelse String.isPrefix "livescript:" norm
      orelse String.isPrefix "mocha:" norm
      orelse String.isPrefix "jscript:" norm
      orelse String.isPrefix "data:text/html" norm
      orelse String.isPrefix "data:text/javascript" norm
      orelse String.isPrefix "data:text/ecmascript" norm
      orelse String.isPrefix "data:text/xml" norm
      orelse String.isPrefix "data:application/javascript" norm
      orelse String.isPrefix "data:application/x-javascript" norm
      orelse String.isPrefix "data:application/ecmascript" norm
      orelse String.isPrefix "data:application/xhtml+xml" norm
      orelse String.isPrefix "data:application/xml" norm
      orelse String.isPrefix "data:image/svg+xml" norm
    end

  fun isBase64DataChar (c : char) : bool =
    (c >= #"A" andalso c <= #"Z")
    orelse (c >= #"a" andalso c <= #"z")
    orelse (c >= #"0" andalso c <= #"9")
    orelse c = #"+" orelse c = #"/"

  fun isSafeEmbeddedPngDataUri (raw : string) : bool =
    let
      val prefix = "data:image/png;base64,"
      val pLen = String.size prefix
      val n = String.size raw
    in
      n > pLen
      andalso asciiLower (String.substring (raw, 0, pLen)) = prefix
      andalso
        let
          fun checkBody i =
            if i >= n then true
            else
              let val c = String.sub (raw, i)
              in
                if isBase64DataChar c then checkBody (i + 1)
                else if c = #"=" then checkPad i
                else false
              end
          and checkPad i =
            if i = n - 1 then String.sub (raw, i) = #"="
            else if i = n - 2 then String.sub (raw, i) = #"=" andalso String.sub (raw, i + 1) = #"="
            else false
        in
          isBase64DataChar (String.sub (raw, pLen)) andalso checkBody (pLen + 1)
        end
    end

  fun isExternalUri (raw : string) : bool =
    let val t = trimAscii raw
    in t <> "" andalso not (String.isPrefix "#" t) end

  fun isUnsafeUri (stripExternal : bool) (raw : string) : bool =
    isDangerousUri raw orelse (stripExternal andalso isExternalUri raw)

  fun isEventAttrName (lname : string) : bool =
    let val lo = asciiLower lname
    in String.size lo > 2 andalso String.isPrefix "on" lo end

  fun checkUseExpansionBudget (maxExp : int, doc : Svg.document) : unit =
    let
      val () =
        if maxExp < 0 then
          raise Svg.SvgError {
            code = "USE-EXPANSION-LIMIT",
            message = "<use> expansion limit must be non-negative"
          }
        else ()
      val maxRefDepth = 64
      val idIndex = buildIdIndex doc
      val count = ref 0
      val visitedTopRes = ref (StringMap.empty : unit smap)

      fun bumpAndCheck (depth : int) : unit =
        let val () = count := !count + 1
        in
          if !count > maxExp orelse depth >= maxRefDepth then
            raise Svg.SvgError {
              code = "USE-EXPANSION-LIMIT",
              message = "<use> expansion limit exceeded during sanitization"
            }
          else ()
        end

      fun resourceInfo (n : Svg.node) : (Svg.node list * string option) option =
        case n of
          Svg.Pattern {children, href, ...} => SOME (children, href)
        | Svg.Mask {children, ...} => SOME (children, NONE)
        | Svg.ClipPath {children, ...} => SOME (children, NONE)
        | Svg.Marker {children, ...} => SOME (children, NONE)
        | _ => NONE

      fun pushResourceRefIds
            (active : unit smap, depth : int, inRes : bool, refs : unit smap,
             stack : (unit smap * int * bool * Svg.node list) list)
          : (unit smap * int * bool * Svg.node list) list =
        StringMap.foldli
          (fn (rid, (), st) =>
            case mapFind (idIndex, rid) of
              SOME target =>
                (case resourceInfo target of
                   SOME (rkids, hrefOpt) =>
                     let
                       val shouldEnter =
                         if inRes then
                           let val () = bumpAndCheck depth
                           in not (setMem (active, rid)) end
                         else if setMem (!visitedTopRes, rid) then false
                         else (visitedTopRes := setAdd (!visitedTopRes, rid); true)
                     in
                       if not shouldEnter then st
                       else
                         let
                           val active' = setAdd (active, rid)
                           val st1 = (active', depth + 1, true, rkids) :: st
                         in
                           case hrefOpt of
                             SOME h =>
                               (case localFragmentOf h of
                                  SOME pid =>
                                    pushResourceRefIds
                                      (active', depth + 1, true, setAdd (StringMap.empty, pid), st1)
                                | NONE => st1)
                           | NONE => st1
                         end
                     end
                 | NONE => st)
            | NONE => st)
          stack refs

      fun pushCommonResourceRefs
            (active : unit smap, depth : int, inRes : bool, c : Svg.common,
             stack : (unit smap * int * bool * Svg.node list) list)
          : (unit smap * int * bool * Svg.node list) list =
        pushResourceRefIds (active, depth, inRes, collectLocalRefsInCommon (c, StringMap.empty), stack)

      fun walk [] = ()
        | walk ((_, _, _, []) :: stack) = walk stack
        | walk ((active, depth, inRes, n :: rest) :: stack) =
            let
              val tailStack = (active, depth, inRes, rest) :: stack
            in
              case n of
                Svg.Defs {children, ...} =>
                  let
                    val styleKids = List.filter (fn Svg.StyleSheet _ => true | _ => false) children
                  in
                    walk (if List.null styleKids then tailStack
                          else (active, depth, inRes, styleKids) :: tailStack)
                  end
              | Svg.Symbol _ => walk tailStack
              | Svg.Pattern _ => walk tailStack
              | Svg.Mask _ => walk tailStack
              | Svg.ClipPath _ => walk tailStack
              | Svg.Marker _ => walk tailStack
              | Svg.StyleSheet {sheet, rawText, ...} =>
                  let
                    val sh0 =
                      if List.null sheet andalso rawText <> "" then CssSheet.parse rawText
                      else sheet
                    val refs = collectLocalRefsInSheet (sh0, StringMap.empty)
                    val st1 = pushResourceRefIds (active, depth, inRes, refs, tailStack)
                  in
                    walk st1
                  end
              | Svg.Use {href, common, ...} =>
                  let
                    val st1 = pushCommonResourceRefs (active, depth, inRes, common, tailStack)
                  in
                    case localFragmentOf href of
                      NONE => walk st1
                    | SOME tid =>
                        let val () = bumpAndCheck depth
                        in
                          if setMem (active, tid) then walk st1
                          else
                            case mapFind (idIndex, tid) of
                              NONE => walk st1
                            | SOME target =>
                                let val active' = setAdd (active, tid)
                                in
                                  case target of
                                    Svg.Symbol {children, ...} =>
                                      walk ((active', depth + 1, inRes, children) :: st1)
                                  | _ =>
                                      walk ((active', depth + 1, inRes, [target]) :: st1)
                                end
                        end
                  end
              | _ =>
                  let
                    val st1 =
                      case nodeCommonOpt n of
                        SOME c => pushCommonResourceRefs (active, depth, inRes, c, tailStack)
                      | NONE => tailStack
                  in
                    case nodeChildren n of
                      SOME kids =>
                        let
                          val active' =
                            case nodeIdOpt n of
                              SOME s => setAdd (active, s)
                            | NONE => active
                        in
                          walk ((active', depth, inRes, kids) :: st1)
                        end
                    | NONE => walk st1
                  end
            end

      val initStack =
        pushCommonResourceRefs
          (StringMap.empty, 0, false, #common (#root doc),
           [(StringMap.empty, 0, false, #children (#root doc))])
    in
      walk initStack
    end

  fun sanitize (cfg : sanitize_config) (doc : Svg.document) : Svg.document =
    let
      val () = checkUseExpansionBudget (#maxUseExpansion cfg, doc)
      val unsafeUri = isUnsafeUri (#stripExternalRefs cfg)

      fun isDangerousCssProp (name : string) : bool =
        let val lo = asciiLower (trimAscii name)
        in
          lo = "behavior"
          orelse lo = "-moz-binding"
          orelse lo = "-o-link"
          orelse lo = "-o-link-source"
        end

      fun isUrlFnName (lo : string) : bool =
        lo = "url" orelse lo = "src"
        orelse lo = "image" orelse lo = "image-set" orelse lo = "-webkit-image-set"

      fun cvsHasUnsafeCss (strictBadUrl : bool) (rootCvs : CssSyntax.component_value list) : bool =
        let
          fun skipWs (CssSyntax.Token CssSyntax.Whitespace :: rest) = skipWs rest
            | skipWs xs = xs

          fun scanList (inUrlFn : bool, xs : CssSyntax.component_value list) : bool =
            case xs of
              [] => false
            | cv :: rest =>
                let
                  val bad =
                    case cv of
                      CssSyntax.Token (CssSyntax.Url u) => unsafeUri u
                    | CssSyntax.Token (CssSyntax.BadUrl u) =>
                        strictBadUrl orelse unsafeUri u
                    | CssSyntax.Token (CssSyntax.String u) =>
                        inUrlFn andalso unsafeUri u
                    | CssSyntax.Token (CssSyntax.Ident s) =>
                        (case skipWs rest of
                           CssSyntax.Token CssSyntax.Colon :: _ => isDangerousCssProp s
                         | _ => false)
                    | CssSyntax.FunctionBlock {name, args} =>
                        let val lo = asciiLower name
                        in
                          lo = "expression"
                          orelse lo = "-moz-binding"
                          orelse scanList (inUrlFn orelse isUrlFnName lo, args)
                        end
                    | CssSyntax.CurlyBlock inner => scanList (false, inner)
                    | CssSyntax.ParenBlock inner => scanList (inUrlFn, inner)
                    | CssSyntax.BracketBlock inner => scanList (false, inner)
                    | CssSyntax.Token _ => false
                in
                  bad orelse scanList (inUrlFn, rest)
                end
        in
          scanList (false, rootCvs)
        end

      fun strHasUnsafeCss (strictBadUrl : bool) (s : string) : bool =
        s <> "" andalso cvsHasUnsafeCss strictBadUrl (CssSyntax.parseComponentValues s)

      fun declIsUnsafe (d : CssSyntax.declaration) : bool =
        isDangerousCssProp (#name d) orelse cvsHasUnsafeCss true (#value d)

      fun sanitizeUrlProp (opt : string option) : string option =
        case opt of
          NONE => NONE
        | SOME s =>
            if strHasUnsafeCss true s then NONE
            else SOME s

      fun sanitizePaint (p : SvgStyle.paint) : SvgStyle.paint option =
        case p of
          SvgStyle.PaintServer {iri, fallback} =>
            if unsafeUri iri then
              (case fallback of
                 SOME fb => sanitizePaint fb
               | NONE => NONE)
            else
              SOME (SvgStyle.PaintServer {
                iri = iri,
                fallback = Option.mapPartial sanitizePaint fallback
              })
        | _ => SOME p

      fun sanitizeStyle (st : SvgStyle.props) : SvgStyle.props = {
        fill = Option.mapPartial sanitizePaint (#fill st),
        fillRule = #fillRule st,
        fillOpacity = #fillOpacity st,
        stroke = Option.mapPartial sanitizePaint (#stroke st),
        strokeWidth = #strokeWidth st,
        strokeOpacity = #strokeOpacity st,
        strokeLinecap = #strokeLinecap st,
        strokeLinejoin = #strokeLinejoin st,
        strokeMiterlimit = #strokeMiterlimit st,
        strokeDasharray = #strokeDasharray st,
        strokeDashoffset = #strokeDashoffset st,
        opacity = #opacity st,
        paintOrder = #paintOrder st,
        vectorEffect = #vectorEffect st,
        markerStart = sanitizeUrlProp (#markerStart st),
        markerMid = sanitizeUrlProp (#markerMid st),
        markerEnd = sanitizeUrlProp (#markerEnd st),
        clipPath = sanitizeUrlProp (#clipPath st),
        clipRule = #clipRule st,
        mask = sanitizeUrlProp (#mask st),
        filter = sanitizeUrlProp (#filter st),
        color = #color st,
        colorInterpolation = #colorInterpolation st,
        colorInterpolationFilters = #colorInterpolationFilters st,
        display = #display st,
        visibility = #visibility st,
        overflow = #overflow st,
        mixBlendMode = #mixBlendMode st,
        isolation = #isolation st,
        fontFamily = #fontFamily st,
        fontSize = #fontSize st,
        fontWeight = #fontWeight st,
        fontStyle = #fontStyle st,
        textAnchor = #textAnchor st,
        dominantBaseline = #dominantBaseline st,
        letterSpacing = #letterSpacing st,
        whiteSpace = #whiteSpace st,
        customDecls = List.filter (fn d => not (declIsUnsafe d)) (#customDecls st)
      }

      fun keepAttr (a : Xml.attribute) : bool =
        let
          val lname = #localName (#name a)
          val lo = asciiLower lname
          val v = #value a
        in
          if #stripEventAttrs cfg andalso isEventAttrName lname then false
          else if (isHrefAttr a orelse lo = "src" orelse lo = "action" orelse lo = "formaction")
                  andalso unsafeUri v then false
          else if isDangerousUri v then false
          else if strHasUnsafeCss (lo = "style") v then false
          else true
        end

      fun sanitizeCommon (c : Svg.common) : Svg.common = {
        id = #id c,
        classes = #classes c,
        lang = #lang c,
        tabindex = #tabindex c,
        transform = #transform c,
        style = sanitizeStyle (#style c),
        inlineStyle = List.filter (fn d => not (declIsUnsafe d)) (#inlineStyle c),
        ariaLabel = #ariaLabel c,
        role = #role c,
        dataAttrs = #dataAttrs c,
        extraAttrs = List.filter keepAttr (#extraAttrs c)
      }

      fun isDisallowedXmlElem (e : Xml.element) : bool =
        let val lo = asciiLower (#localName (#name e))
        in
          (#stripScripts cfg andalso (lo = "script" orelse lo = "handler"))
          orelse (#stripForeignObject cfg andalso lo = "foreignobject")
        end

      fun extractPseudoAttr (targetName : string, data : string) : string option =
        let
          val n = String.size data
          val want = asciiLower targetName
          fun skipWs i =
            if i < n andalso Ascii.isSpace (String.sub (data, i)) then skipWs (i + 1)
            else i
          fun scanIdent (i, start) =
            if i < n then
              let val c = String.sub (data, i)
              in
                if Ascii.isAlphaNum c orelse c = #"-" orelse c = #"_" orelse c = #":" then
                  scanIdent (i + 1, start)
                else (String.substring (data, start, i - start), i)
              end
            else (String.substring (data, start, i - start), i)
          fun scanQuoted (q : char, i : int, start : int) : (string * int) option =
            if i >= n then NONE
            else if String.sub (data, i) = q then
              SOME (String.substring (data, start, i - start), i + 1)
            else scanQuoted (q, i + 1, start)
          fun loop i =
            let val i0 = skipWs i
            in
              if i0 >= n then NONE
              else
                let val (nm, i1) = scanIdent (i0, i0)
                in
                  if nm = "" then loop (i0 + 1)
                  else
                    let val i2 = skipWs i1
                    in
                      if i2 < n andalso String.sub (data, i2) = #"=" then
                        let val i3 = skipWs (i2 + 1)
                        in
                          if i3 < n andalso (String.sub (data, i3) = #"\"" orelse String.sub (data, i3) = #"'") then
                            let val q = String.sub (data, i3)
                            in
                              case scanQuoted (q, i3 + 1, i3 + 1) of
                                SOME (v, i4) =>
                                  if asciiLower nm = want then SOME v
                                  else loop i4
                              | NONE => NONE
                            end
                          else loop i3
                        end
                      else loop i2
                    end
                end
            end
        in
          loop 0
        end

      fun isUnsafePI ({target, data} : {target : string, data : string}) : bool =
        if asciiLower (trimAscii target) = "xml-stylesheet" then
          (case extractPseudoAttr ("href", data) of
             SOME href => unsafeUri href orelse String.isSubstring "&#" href
           | NONE => #stripExternalRefs cfg orelse isDangerousUri data)
        else false

      fun sanitizeProlog (items : Xml.prolog_item list) : Xml.prolog_item list =
        List.filter (fn Xml.PrologPI pi => not (isUnsafePI pi) | _ => true) items

      fun sanitizeXmlNodes (rootNodes : Xml.node list) : Xml.node list =
        let
          fun step (pending : Xml.node list, accRev : Xml.node list,
                    stack : (Xml.element * Xml.node list * Xml.node list) list) : Xml.node list =
            case pending of
              [] =>
                let val built = List.rev accRev
                in
                  case stack of
                    [] => built
                  | (e, parentRest, parentAccRev) :: stackRest =>
                      let
                        val el' : Xml.element = {
                          name = #name e,
                          namespaces = #namespaces e,
                          attributes = List.filter keepAttr (#attributes e),
                          children = built
                        }
                      in
                        step (parentRest, Xml.Element el' :: parentAccRev, stackRest)
                      end
                end
            | Xml.Element e :: rest =>
                if isDisallowedXmlElem e then step (rest, accRev, stack)
                else step (#children e, [], (e, rest, accRev) :: stack)
            | Xml.PI pi :: rest =>
                if isUnsafePI pi then step (rest, accRev, stack)
                else step (rest, Xml.PI pi :: accRev, stack)
            | other :: rest =>
                step (rest, other :: accRev, stack)
        in
          step (rootNodes, [], [])
        end

      fun sanitizeXmlElem (e : Xml.element) : Xml.element = {
        name = #name e,
        namespaces = #namespaces e,
        attributes = List.filter keepAttr (#attributes e),
        children = sanitizeXmlNodes (#children e)
      }

      fun sanitizeXmlElemOpt (opt : Xml.element option) : Xml.element option =
        case opt of
          NONE => NONE
        | SOME e => if isDisallowedXmlElem e then NONE else SOME (sanitizeXmlElem e)

      fun sanitizeXmlElems (es : Xml.element list) : Xml.element list =
        List.mapPartial (fn e =>
          if isDisallowedXmlElem e then NONE else SOME (sanitizeXmlElem e)) es

      fun sanitizeHrefOpt (opt : string option) : string option =
        case opt of
          NONE => NONE
        | SOME h => if unsafeUri h then NONE else SOME h

      fun sanitizeImageHrefOpt (opt : string option) : string option =
        case opt of
          NONE => NONE
        | SOME h =>
            if isSafeEmbeddedPngDataUri h then SOME h
            else if unsafeUri h then NONE
            else SOME h

      fun sanitizeSheetItems (items : CssSheet.t) : CssSheet.t * bool =
        let
          fun go ([], accRev, ch) = (List.rev accRev, ch)
            | go (item :: rest, accRev, ch) =
                (case item of
                   CssSheet.ImportRule {uri, ...} =>
                     if unsafeUri uri then go (rest, accRev, true)
                     else go (rest, item :: accRev, ch)
                 | CssSheet.NamespaceRule {uri, ...} =>
                     if isDangerousUri uri then go (rest, accRev, true)
                     else go (rest, item :: accRev, ch)
                 | CssSheet.StyleRule {selectors, declarations} =>
                     let
                       val kept = List.filter (fn d => not (declIsUnsafe d)) declarations
                       val changed = List.length kept <> List.length declarations
                     in
                       go (rest, CssSheet.StyleRule {selectors = selectors, declarations = kept} :: accRev, ch orelse changed)
                     end
                 | CssSheet.MediaRule {query, items = inner} =>
                     let val (inner', iCh) = sanitizeSheetItems inner
                     in go (rest, CssSheet.MediaRule {query = query, items = inner'} :: accRev, ch orelse iCh) end
                 | CssSheet.SupportsRule {condition, items = inner} =>
                     if cvsHasUnsafeCss true condition then go (rest, accRev, true)
                     else
                       let val (inner', iCh) = sanitizeSheetItems inner
                       in go (rest, CssSheet.SupportsRule {condition = condition, items = inner'} :: accRev, ch orelse iCh) end
                 | CssSheet.FontFaceRule ff =>
                     let
                       val keptDecls = List.filter (fn d => not (declIsUnsafe d)) (#declarations ff)
                       val keptSrc = List.filter (fn u => not (unsafeUri u)) (#src ff)
                       val changed =
                         List.length keptDecls <> List.length (#declarations ff)
                         orelse List.length keptSrc <> List.length (#src ff)
                     in
                       if changed andalso List.null keptDecls then
                         go (rest, accRev, true)
                       else
                         let
                           val ff' : CssSheet.font_face = {
                             family = #family ff,
                             src = keptSrc,
                             weight = #weight ff,
                             style = #style ff,
                             unicodeRange = #unicodeRange ff,
                             declarations = keptDecls
                           }
                         in
                           go (rest, CssSheet.FontFaceRule ff' :: accRev, ch orelse changed)
                         end
                     end
                 | CssSheet.KeyframesRule {name, blocks} =>
                     let
                       val (blocksRev, kfChanged) =
                         List.foldl (fn ({stops, declarations}, (bAcc, bCh)) =>
                           let
                             val kept = List.filter (fn d => not (declIsUnsafe d)) declarations
                             val c = List.length kept <> List.length declarations
                           in
                             ({stops = stops, declarations = kept} :: bAcc, bCh orelse c)
                           end) ([], false) blocks
                     in
                       go (rest, CssSheet.KeyframesRule {name = name, blocks = List.rev blocksRev} :: accRev, ch orelse kfChanged)
                     end
                 | CssSheet.OtherAtRule {name, prelude, block} =>
                     let
                       val importStrUnsafe =
                         asciiLower name = "import"
                         andalso List.exists
                           (fn CssSyntax.Token (CssSyntax.String u) => unsafeUri u | _ => false)
                           prelude
                       val preludeUnsafe = cvsHasUnsafeCss true prelude
                       val blockUnsafe =
                         case block of
                           SOME blk => cvsHasUnsafeCss true blk
                         | NONE => false
                     in
                       if importStrUnsafe orelse preludeUnsafe orelse blockUnsafe then
                         go (rest, accRev, true)
                       else
                         go (rest, item :: accRev, ch)
                     end)
        in
          go (items, [], false)
        end

      fun stripAttrPrefix (name : string) : string =
        let
          val t = trimAscii name
          val n = String.size t
          fun findColon i =
            if i >= n then t
            else if String.sub (t, i) = #":" then String.extract (t, i + 1, NONE)
            else findColon (i + 1)
        in
          asciiLower (findColon 0)
        end

      fun isUriBearingAttrName (name : string) : bool =
        let val base = stripAttrPrefix name
        in
          base = "href"
          orelse base = "src"
          orelse base = "action"
          orelse base = "formaction"
          orelse base = "data"
          orelse base = "codebase"
          orelse base = "cite"
          orelse base = "poster"
          orelse base = "to"
          orelse base = "from"
          orelse base = "values"
        end

      fun isUnsafeAnim (a : Svg.animation) : bool =
        let
          val attrNameOpt = #attributeName a
          val attrIsEvent =
            case attrNameOpt of
              SOME nm => #stripEventAttrs cfg andalso isEventAttrName (stripAttrPrefix nm)
            | NONE => false
          val attrIsDangerousCss =
            case attrNameOpt of
              SOME nm => isDangerousCssProp (stripAttrPrefix nm)
            | NONE => false
          val attrIsUri =
            case attrNameOpt of
              SOME nm => isUriBearingAttrName nm
            | NONE => false
          val attrIsStyle =
            case attrNameOpt of
              SOME nm => stripAttrPrefix nm = "style"
            | NONE => false
          val vals0 =
            case #values a of
              SOME vs => String.fields (fn c => c = #";") vs
            | NONE => []
          val vals1 = case #toVal a of SOME v => v :: vals0 | NONE => vals0
          val vals = case #fromVal a of SOME v => v :: vals1 | NONE => vals1
          val valUnsafe =
            List.exists (fn raw =>
              let val v = trimAscii raw
              in
                v <> ""
                andalso (
                  (attrIsUri andalso unsafeUri v)
                  orelse isDangerousUri v
                  orelse strHasUnsafeCss attrIsStyle v
                )
              end) vals
        in
          attrIsEvent orelse attrIsDangerousCss orelse valUnsafe
        end

      fun sanitizeTextChildren (tcs : Svg.text_child list) : Svg.text_child list =
        List.mapPartial (fn tc =>
          case tc of
            Svg.TextChars s => SOME (Svg.TextChars s)
          | Svg.TSpan r =>
              SOME (Svg.TSpan {
                x = #x r, y = #y r, dx = #dx r, dy = #dy r, rotate = #rotate r,
                common = sanitizeCommon (#common r),
                children = sanitizeTextChildren (#children r)
              })
          | Svg.TextPath r =>
              SOME (Svg.TextPath {
                href = sanitizeHrefOpt (#href r),
                path = #path r, startOffset = #startOffset r, side = #side r,
                common = sanitizeCommon (#common r),
                children = sanitizeTextChildren (#children r)
              })
          | Svg.TextAnchor r =>
              SOME (Svg.TextAnchor {
                href = sanitizeHrefOpt (#href r),
                target = #target r,
                common = sanitizeCommon (#common r),
                children = sanitizeTextChildren (#children r)
              })
          | Svg.TextRaw (Xml.Element e) =>
              if isDisallowedXmlElem e then NONE
              else SOME (Svg.TextRaw (Xml.Element (sanitizeXmlElem e)))
          | Svg.TextRaw (Xml.PI pi) =>
              if isUnsafePI pi then NONE
              else SOME (Svg.TextRaw (Xml.PI pi))
          | Svg.TextRaw other => SOME (Svg.TextRaw other)) tcs

      fun sanitizeFilterPrims (fps : Svg.filter_primitive list) : Svg.filter_primitive list =
        List.mapPartial (fn fp =>
          case fp of
            Svg.FeImage r =>
              SOME (Svg.FeImage {
                href = sanitizeHrefOpt (#href r),
                preserveAspectRatio = #preserveAspectRatio r,
                result = #result r,
                common = sanitizeCommon (#common r)
              })
          | Svg.FeComponentTransfer r =>
              SOME (Svg.FeComponentTransfer {
                in1 = #in1 r,
                funcs = sanitizeXmlElems (#funcs r),
                result = #result r,
                common = sanitizeCommon (#common r)
              })
          | Svg.FeDiffuseLighting r =>
              SOME (Svg.FeDiffuseLighting {
                in1 = #in1 r,
                surfaceScale = #surfaceScale r,
                diffuseConstant = #diffuseConstant r,
                light = sanitizeXmlElemOpt (#light r),
                result = #result r,
                common = sanitizeCommon (#common r)
              })
          | Svg.FeSpecularLighting r =>
              SOME (Svg.FeSpecularLighting {
                in1 = #in1 r,
                surfaceScale = #surfaceScale r,
                specularConstant = #specularConstant r,
                specularExponent = #specularExponent r,
                light = sanitizeXmlElemOpt (#light r),
                result = #result r,
                common = sanitizeCommon (#common r)
              })
          | Svg.FeRaw e =>
              if isDisallowedXmlElem e then NONE
              else SOME (Svg.FeRaw (sanitizeXmlElem e))
          | _ => SOME (withFilterPrimCommon sanitizeCommon fp)) fps

      fun sanitizeStop (s : Svg.gradient_stop) : Svg.gradient_stop = {
        offset = #offset s, color = #color s, opacity = #opacity s,
        common = sanitizeCommon (#common s)
      }

      datatype san_step =
          SanDrop
        | SanLeaf of Svg.node
        | SanContainer of Svg.node * Svg.node list

      fun sanitizeNodeStep (n : Svg.node) : san_step =
        case n of
          Svg.ForeignObject r =>
            if #stripForeignObject cfg then SanDrop
            else
              SanLeaf (Svg.ForeignObject {
                x = #x r, y = #y r, width = #width r, height = #height r,
                common = sanitizeCommon (#common r),
                xmlChildren = sanitizeXmlNodes (#xmlChildren r)
              })
        | Svg.RawElement e =>
            if isDisallowedXmlElem e then SanDrop
            else SanLeaf (Svg.RawElement (sanitizeXmlElem e))
        | Svg.PI pi =>
            if isUnsafePI pi then SanDrop
            else SanLeaf (Svg.PI pi)
        | Svg.Anim a =>
            if isUnsafeAnim a then SanDrop
            else
              SanLeaf (Svg.Anim {
                kind = #kind a, attributeName = #attributeName a,
                fromVal = #fromVal a, toVal = #toVal a, values = #values a,
                dur = #dur a, beginSpec = #beginSpec a,
                repeatCount = #repeatCount a, fillMode = #fillMode a,
                extraXml = sanitizeXmlElem (#extraXml a)
              })
        | _ =>
            let
              val n1 = withCommon sanitizeCommon n
            in
              case n1 of
                Svg.Use r =>
                  SanLeaf (Svg.Use {
                    href = if unsafeUri (#href r) then "" else #href r,
                    x = #x r, y = #y r, width = #width r, height = #height r,
                    common = #common r
                  })
              | Svg.Anchor r =>
                  SanContainer (Svg.Anchor {
                    href = sanitizeHrefOpt (#href r),
                    target = #target r, download = #download r, rel = #rel r,
                    common = #common r, children = []
                  }, #children r)
              | Svg.Image r =>
                  SanLeaf (Svg.Image {
                    href = sanitizeImageHrefOpt (#href r),
                    x = #x r, y = #y r, width = #width r, height = #height r,
                    preserveAspectRatio = #preserveAspectRatio r, common = #common r
                  })
              | Svg.LinearGradient r =>
                  SanLeaf (Svg.LinearGradient {
                    x1 = #x1 r, y1 = #y1 r, x2 = #x2 r, y2 = #y2 r,
                    gradientUnits = #gradientUnits r, gradientTransform = #gradientTransform r,
                    spreadMethod = #spreadMethod r,
                    href = sanitizeHrefOpt (#href r),
                    common = #common r, stops = List.map sanitizeStop (#stops r)
                  })
              | Svg.RadialGradient r =>
                  SanLeaf (Svg.RadialGradient {
                    cx = #cx r, cy = #cy r, r = #r r, fx = #fx r, fy = #fy r, fr = #fr r,
                    gradientUnits = #gradientUnits r, gradientTransform = #gradientTransform r,
                    spreadMethod = #spreadMethod r,
                    href = sanitizeHrefOpt (#href r),
                    common = #common r, stops = List.map sanitizeStop (#stops r)
                  })
              | Svg.Pattern r =>
                  SanContainer (Svg.Pattern {
                    x = #x r, y = #y r, width = #width r, height = #height r,
                    viewBox = #viewBox r, preserveAspectRatio = #preserveAspectRatio r,
                    patternUnits = #patternUnits r, patternContentUnits = #patternContentUnits r,
                    patternTransform = #patternTransform r,
                    href = sanitizeHrefOpt (#href r),
                    common = #common r, children = []
                  }, #children r)
              | Svg.Text r =>
                  SanLeaf (Svg.Text {
                    x = #x r, y = #y r, dx = #dx r, dy = #dy r, rotate = #rotate r,
                    textLength = #textLength r, common = #common r,
                    children = sanitizeTextChildren (#children r)
                  })
              | Svg.Filter r =>
                  SanLeaf (Svg.Filter {
                    x = #x r, y = #y r, width = #width r, height = #height r,
                    filterUnits = #filterUnits r, primitiveUnits = #primitiveUnits r,
                    common = #common r, primitives = sanitizeFilterPrims (#primitives r)
                  })
              | Svg.StyleSheet r =>
                  let
                    val sh0 =
                      if List.null (#sheet r) andalso #rawText r <> "" then CssSheet.parse (#rawText r)
                      else #sheet r
                    val (sh', changed) = sanitizeSheetItems sh0
                    val rawUnsafe = strHasUnsafeCss true (#rawText r)
                    val raw' =
                      if changed orelse rawUnsafe then CssSheet.toString sh'
                      else #rawText r
                  in
                    SanLeaf (Svg.StyleSheet {
                      media = #media r, cssType = #cssType r,
                      rawText = raw', sheet = sh', common = #common r
                    })
                  end
              | Svg.Metadata r =>
                  SanLeaf (Svg.Metadata {xmlChildren = sanitizeXmlNodes (#xmlChildren r), common = #common r})
              | _ =>
                  (case nodeChildren n1 of
                     SOME kids => SanContainer (n1, kids)
                   | NONE => SanLeaf n1)
            end

      fun sanitizeNodes (rootNodes : Svg.node list) : Svg.node list =
        let
          fun step (pending : Svg.node list, accRev : Svg.node list,
                    stack : (Svg.node * Svg.node list * Svg.node list) list) : Svg.node list =
            case pending of
              [] =>
                let val built = List.rev accRev
                in
                  case stack of
                    [] => built
                  | (shell, parentRest, parentAccRev) :: stackRest =>
                      step (parentRest, withNodeChildren (shell, built) :: parentAccRev, stackRest)
                end
            | n :: rest =>
                (case sanitizeNodeStep n of
                   SanDrop => step (rest, accRev, stack)
                 | SanLeaf n' => step (rest, n' :: accRev, stack)
                 | SanContainer (shell, kids) =>
                     step (kids, [], (shell, rest, accRev) :: stack))
        in
          step (rootNodes, [], [])
        end

      val r = #root doc
    in
      {
        profile = #profile doc,
        baseUri = #baseUri doc,
        prolog = sanitizeProlog (#prolog doc),
        root = {
          width = #width r, height = #height r, viewBox = #viewBox r,
          preserveAspectRatio = #preserveAspectRatio r,
          namespaces = #namespaces r,
          common = sanitizeCommon (#common r),
          children = sanitizeNodes (#children r)
        },
        epilog = sanitizeProlog (#epilog doc)
      }
    end
end
