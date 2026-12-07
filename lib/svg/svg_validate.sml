(* Profile-aware SVG 1.1 and SVG 2 static validator (docs/plans/lib/svg.md, M9). *)

(* Implements: SVG_VALIDATE *)
structure SvgValidate : SVG_VALIDATE =
struct
  datatype severity = Error | Warning

  type diagnostic = {
    severity : severity,
    code : string,
    message : string,
    elementId : string option
  }

  (* ---- Small deterministic AVL map keyed by string ---- *)

  datatype 'a smap =
      Empty
    | Node of int * string * 'a * 'a smap * 'a smap

  fun height Empty = 0
    | height (Node (h, _, _, _, _)) = h

  fun mkNode (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
    in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun balance (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, lk, lv, ll, lr) =>
             if height ll >= height lr then
               mkNode (lk, lv, ll, mkNode (k, v, lr, r))
             else
               (case lr of
                  Node (_, lrk, lrv, lrl, lrr) =>
                    mkNode (lrk, lrv, mkNode (lk, lv, ll, lrl), mkNode (k, v, lrr, r))
                | Empty => mkNode (k, v, l, r))
         | Empty => mkNode (k, v, l, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, rk, rv, rl, rr) =>
             if height rr >= height rl then
               mkNode (rk, rv, mkNode (k, v, l, rl), rr)
             else
               (case rl of
                  Node (_, rlk, rlv, rll, rlr) =>
                    mkNode (rlk, rlv, mkNode (k, v, l, rll), mkNode (rk, rv, rlr, rr))
                | Empty => mkNode (k, v, l, r))
         | Empty => mkNode (k, v, l, r))
      else mkNode (k, v, l, r)
    end

  fun mapInsert (m : 'a smap, k : string, v : 'a) : 'a smap =
    case m of
      Empty => Node (1, k, v, Empty, Empty)
    | Node (_, nk, nv, l, r) =>
        (case String.compare (k, nk) of
           LESS => balance (nk, nv, mapInsert (l, k, v), r)
         | GREATER => balance (nk, nv, l, mapInsert (r, k, v))
         | EQUAL => mkNode (k, v, l, r))

  fun mapFind (m : 'a smap, k : string) : 'a option =
    case m of
      Empty => NONE
    | Node (_, nk, nv, l, r) =>
        (case String.compare (k, nk) of
           LESS => mapFind (l, k)
         | GREATER => mapFind (r, k)
         | EQUAL => SOME nv)

  fun mapKeys (m : 'a smap) : string list =
    let
      fun go (Empty, acc) = acc
        | go (Node (_, k, _, l, r), acc) = go (l, k :: go (r, acc))
    in
      go (m, [])
    end

  fun setMem (s : unit smap, k : string) : bool = Option.isSome (mapFind (s, k))
  fun setAdd (s : unit smap, k : string) : unit smap = mapInsert (s, k, ())

  (* ---- Small ASCII / CSS / XML helpers ---- *)

  fun asciiLowerChar (c : char) : char =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun asciiLower (s : string) : string =
    CharVector.tabulate (String.size s, fn i => asciiLowerChar (String.sub (s, i)))

  fun isWsp (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun left i = if i < n andalso isWsp (String.sub (s, i)) then left (i + 1) else i
      fun right i = if i > 0 andalso isWsp (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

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

  fun effectiveStyle (c : Svg.common) : SvgStyle.props =
    if List.null (#inlineStyle c) then #style c
    else SvgStyle.merge (#style c, SvgStyle.fromDeclarations (#inlineStyle c))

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
    | _ => Option.mapPartial #id (nodeCommonOpt n)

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

  fun nodeTagName (n : Svg.node) : string =
    case n of
      Svg.SvgEl _ => "svg"
    | Svg.Group _ => "g"
    | Svg.Defs _ => "defs"
    | Svg.Symbol _ => "symbol"
    | Svg.Use _ => "use"
    | Svg.Switch _ => "switch"
    | Svg.Anchor _ => "a"
    | Svg.Shape {shape = Svg.Rect _, ...} => "rect"
    | Svg.Shape {shape = Svg.Circle _, ...} => "circle"
    | Svg.Shape {shape = Svg.Ellipse _, ...} => "ellipse"
    | Svg.Shape {shape = Svg.Line _, ...} => "line"
    | Svg.Shape {shape = Svg.Polyline _, ...} => "polyline"
    | Svg.Shape {shape = Svg.Polygon _, ...} => "polygon"
    | Svg.Shape {shape = Svg.Path _, ...} => "path"
    | Svg.Text _ => "text"
    | Svg.Image _ => "image"
    | Svg.ForeignObject _ => "foreignObject"
    | Svg.LinearGradient _ => "linearGradient"
    | Svg.RadialGradient _ => "radialGradient"
    | Svg.Pattern _ => "pattern"
    | Svg.ClipPath _ => "clipPath"
    | Svg.Mask _ => "mask"
    | Svg.Marker _ => "marker"
    | Svg.Filter _ => "filter"
    | Svg.StyleSheet _ => "style"
    | Svg.Title _ => "title"
    | Svg.Desc _ => "desc"
    | Svg.Metadata _ => "metadata"
    | Svg.View _ => "view"
    | Svg.Anim _ => "animate"
    | Svg.RawElement e => #localName (#name e)
    | Svg.Comment _ => "#comment"
    | Svg.PI _ => "#pi"

  fun isAllowedClipPathChild (n : Svg.node) : bool =
    case n of
      Svg.Shape _ => true
    | Svg.Text _ => true
    | Svg.Use _ => true
    | Svg.Title _ => true
    | Svg.Desc _ => true
    | Svg.Metadata _ => true
    | Svg.Anim _ => true
    | Svg.Comment _ => true
    | Svg.PI _ => true
    | _ => false

  fun paintHasContext (p : SvgStyle.paint) : bool =
    case p of
      SvgStyle.ContextFill => true
    | SvgStyle.ContextStroke => true
    | SvgStyle.PaintServer {fallback = SOME fb, ...} => paintHasContext fb
    | _ => false

  fun isRemovedSvg11Tag (lname : string) : bool =
    case asciiLower lname of
      "font" => true
    | "glyph" => true
    | "tref" => true
    | "cursor" => true
    | "altglyph" => true
    | _ => false

  fun isPrunedWdTag (lname : string) : bool =
    case asciiLower lname of
      "meshgradient" => true
    | "hatch" => true
    | "solidcolor" => true
    | _ => false

  fun validate (profileArg : Svg.profile) (doc : Svg.document) : diagnostic list =
    let
      val effProfile =
        case profileArg of
          Svg.Auto =>
            (case #profile doc of
               Svg.Svg1_1 => Svg.Svg1_1
             | _ => Svg.Svg2)
        | p => p

      val diagsRev = ref ([] : diagnostic list)
      fun emit (sev : severity, code : string, msg : string, elemId : string option) : unit =
        diagsRev := {severity = sev, code = code, message = msg, elementId = elemId} :: !diagsRev

      (* ---- Pass 1: collect all IDs & flag duplicates ---- *)

      val definedIds = ref (Empty : unit smap)

      fun registerId (idStr : string) : unit =
        if idStr = "" then ()
        else if setMem (!definedIds, idStr) then
          emit (Error, "SVG-DUPLICATE-ID", "duplicate element id \"" ^ idStr ^ "\"", SOME idStr)
        else
          definedIds := setAdd (!definedIds, idStr)

      fun registerCommonId (c : Svg.common) : unit =
        case #id c of
          SOME idStr => registerId idStr
        | NONE => ()

      fun registerXmlElemIds (e : Xml.element) : unit =
        let
          val () = case xmlElemId e of SOME idStr => registerId idStr | NONE => ()
        in
          List.app (fn Xml.Element ce => registerXmlElemIds ce | _ => ()) (#children e)
        end

      fun registerTextChildIds (tc : Svg.text_child) : unit =
        case tc of
          Svg.TextChars _ => ()
        | Svg.TSpan r => (registerCommonId (#common r); List.app registerTextChildIds (#children r))
        | Svg.TextPath r => (registerCommonId (#common r); List.app registerTextChildIds (#children r))
        | Svg.TextAnchor r => (registerCommonId (#common r); List.app registerTextChildIds (#children r))
        | Svg.TextRaw (Xml.Element e) => registerXmlElemIds e
        | Svg.TextRaw _ => ()

      fun registerFilterPrimIds (fp : Svg.filter_primitive) : unit =
        case fp of
          Svg.FeRaw e => registerXmlElemIds e
        | Svg.FeBlend r => registerCommonId (#common r)
        | Svg.FeColorMatrix r => registerCommonId (#common r)
        | Svg.FeComponentTransfer r => registerCommonId (#common r)
        | Svg.FeComposite r => registerCommonId (#common r)
        | Svg.FeConvolveMatrix r => registerCommonId (#common r)
        | Svg.FeDiffuseLighting r => registerCommonId (#common r)
        | Svg.FeDisplacementMap r => registerCommonId (#common r)
        | Svg.FeDropShadow r => registerCommonId (#common r)
        | Svg.FeFlood r => registerCommonId (#common r)
        | Svg.FeGaussianBlur r => registerCommonId (#common r)
        | Svg.FeImage r => registerCommonId (#common r)
        | Svg.FeMerge r => registerCommonId (#common r)
        | Svg.FeMorphology r => registerCommonId (#common r)
        | Svg.FeOffset r => registerCommonId (#common r)
        | Svg.FeSpecularLighting r => registerCommonId (#common r)
        | Svg.FeTile r => registerCommonId (#common r)
        | Svg.FeTurbulence r => registerCommonId (#common r)

      fun collectNodeIds (n : Svg.node) : unit =
        let
          val () =
            case nodeCommonOpt n of
              SOME c => registerCommonId c
            | NONE => ()
          val () =
            case n of
              Svg.LinearGradient r => List.app (fn s => registerCommonId (#common s)) (#stops r)
            | Svg.RadialGradient r => List.app (fn s => registerCommonId (#common s)) (#stops r)
            | Svg.Text r => List.app registerTextChildIds (#children r)
            | Svg.Filter r => List.app registerFilterPrimIds (#primitives r)
            | Svg.Anim a => registerXmlElemIds (#extraXml a)
            | Svg.RawElement e => registerXmlElemIds e
            | _ => ()
        in
          case nodeChildren n of
            SOME kids => List.app collectNodeIds kids
          | NONE => ()
        end

      val () = registerCommonId (#common (#root doc))
      val () = List.app collectNodeIds (#children (#root doc))

      val allIds = !definedIds

      (* ---- Pass 2: dangling refs, ref graph edges, clipPath model, profile checks ---- *)

      val adjMap = ref (Empty : string list smap)

      fun addEdge (src : string, dst : string) : unit =
        let
          val prev = Option.getOpt (mapFind (!adjMap, src), [])
        in
          if List.exists (fn x => x = dst) prev then ()
          else adjMap := mapInsert (!adjMap, src, dst :: prev)
        end

      fun checkLocalRef (elemId : string option, uri : string) : unit =
        case localFragmentOf uri of
          NONE => ()
        | SOME target =>
            if setMem (allIds, target) then ()
            else
              emit (Error, "SVG-DANGLING-REF",
                    "dangling local reference \"#" ^ target ^ "\"", elemId)

      fun checkUrlsInString (elemId : string option, s : string) : unit =
        List.app (fn u => checkLocalRef (elemId, u)) (extractUrlsFromString s)

      fun checkPaint (elemId : string option, p : SvgStyle.paint) : unit =
        let
          val () =
            case p of
              SvgStyle.PaintServer {iri, fallback} =>
                (checkLocalRef (elemId, iri);
                 case fallback of SOME fb => checkPaint (elemId, fb) | NONE => ())
            | _ => ()
        in
          if effProfile = Svg.Svg1_1 andalso paintHasContext p then
            emit (Error, "SVG11-CONTEXT-PAINT",
                  "context-fill/context-stroke is not valid in SVG 1.1", elemId)
          else ()
        end

      fun checkCommon (c : Svg.common) : unit =
        let
          val eid = #id c
          val st = effectiveStyle c
          val () =
            case #fill st of SOME p => checkPaint (eid, p) | NONE => ()
          val () =
            case #stroke st of SOME p => checkPaint (eid, p) | NONE => ()
          val () =
            List.app (fn opt => case opt of SOME s => checkUrlsInString (eid, s) | NONE => ())
              [#clipPath st, #mask st, #filter st, #markerStart st, #markerMid st, #markerEnd st]
          val () =
            List.app (fn d =>
              List.app (fn u => checkLocalRef (eid, u)) (extractUrlsFromCvs (#value d)))
              (#customDecls st @ #inlineStyle c)
          val () =
            List.app (fn a =>
              let
                val () = if isHrefAttr a then checkLocalRef (eid, #value a) else ()
              in
                checkUrlsInString (eid, #value a)
              end) (#extraAttrs c)
          val () =
            if effProfile = Svg.Svg1_1 then
              let
                val () =
                  if Option.isSome (#paintOrder st) then
                    emit (Error, "SVG11-PAINT-ORDER",
                          "paint-order property is not valid in SVG 1.1", eid)
                  else ()
                val () =
                  if #vectorEffect st = SOME SvgStyle.NonScalingStroke then
                    emit (Warning, "SVG11-VECTOR-EFFECT",
                          "vector-effect=\"non-scaling-stroke\" is an SVG 2 / Tiny 1.2 feature", eid)
                  else ()
              in
                ()
              end
            else ()
        in
          ()
        end

      fun checkRawXmlElem (e : Xml.element) : unit =
        let
          val eid = xmlElemId e
          val lname = #localName (#name e)
          val () =
            if effProfile = Svg.Svg2 then
              if isRemovedSvg11Tag lname then
                emit (Warning, "SVG2-REMOVED-11",
                      "element <" ^ lname ^ "> was removed in SVG 2", eid)
              else if isPrunedWdTag lname then
                emit (Warning, "SVG2-PRUNED-WD",
                      "element <" ^ lname ^ "> was pruned from SVG 2 Working Draft", eid)
              else ()
            else ()
          val () =
            List.app (fn a =>
              let
                val () = if isHrefAttr a then checkLocalRef (eid, #value a) else ()
              in
                checkUrlsInString (eid, #value a)
              end) (#attributes e)
        in
          List.app (fn Xml.Element ce => checkRawXmlElem ce | _ => ()) (#children e)
        end

      fun checkTextChild (tc : Svg.text_child) : unit =
        case tc of
          Svg.TextChars _ => ()
        | Svg.TSpan r =>
            (checkCommon (#common r); List.app checkTextChild (#children r))
        | Svg.TextPath r =>
            let
              val eid = #id (#common r)
              val () = checkCommon (#common r)
              val () = case #href r of SOME h => checkLocalRef (eid, h) | NONE => ()
              val () =
                if effProfile = Svg.Svg1_1 andalso Option.isSome (#path r) then
                  emit (Error, "SVG11-TEXTPATH-PATH",
                        "<textPath path=\"...\"> is an SVG 2 feature not valid in SVG 1.1", eid)
                else ()
            in
              List.app checkTextChild (#children r)
            end
        | Svg.TextAnchor r =>
            let
              val eid = #id (#common r)
              val () = checkCommon (#common r)
              val () = case #href r of SOME h => checkLocalRef (eid, h) | NONE => ()
            in
              List.app checkTextChild (#children r)
            end
        | Svg.TextRaw (Xml.Element e) => checkRawXmlElem e
        | Svg.TextRaw _ => ()

      fun checkFilterPrim (filterId : string option) (fp : Svg.filter_primitive) : unit =
        case fp of
          Svg.FeDropShadow r =>
            let
              val eid = case #id (#common r) of SOME s => SOME s | NONE => filterId
              val () = checkCommon (#common r)
            in
              if effProfile = Svg.Svg1_1 then
                emit (Error, "SVG11-FE-DROPSHADOW",
                      "<feDropShadow> is not valid in SVG 1.1", eid)
              else ()
            end
        | Svg.FeImage r =>
            let
              val eid = #id (#common r)
              val () = checkCommon (#common r)
            in
              case #href r of SOME h => checkLocalRef (eid, h) | NONE => ()
            end
        | Svg.FeRaw e => checkRawXmlElem e
        | Svg.FeBlend r => checkCommon (#common r)
        | Svg.FeColorMatrix r => checkCommon (#common r)
        | Svg.FeComponentTransfer r => checkCommon (#common r)
        | Svg.FeComposite r => checkCommon (#common r)
        | Svg.FeConvolveMatrix r => checkCommon (#common r)
        | Svg.FeDiffuseLighting r => checkCommon (#common r)
        | Svg.FeDisplacementMap r => checkCommon (#common r)
        | Svg.FeFlood r => checkCommon (#common r)
        | Svg.FeGaussianBlur r => checkCommon (#common r)
        | Svg.FeMerge r => checkCommon (#common r)
        | Svg.FeMorphology r => checkCommon (#common r)
        | Svg.FeOffset r => checkCommon (#common r)
        | Svg.FeSpecularLighting r => checkCommon (#common r)
        | Svg.FeTile r => checkCommon (#common r)
        | Svg.FeTurbulence r => checkCommon (#common r)

      fun checkNode (ancIds : string list) (n : Svg.node) : unit =
        let
          val ownId = nodeIdOpt n
          val ancIds' =
            case ownId of
              SOME s => if s = "" then ancIds else s :: ancIds
            | NONE => ancIds
          val () =
            case nodeCommonOpt n of
              SOME c => checkCommon c
            | NONE => ()
          val () =
            case n of
              Svg.Use {href, ...} =>
                let
                  val () = checkLocalRef (ownId, href)
                in
                  case localFragmentOf href of
                    SOME target =>
                      List.app (fn src => addEdge (src, target)) ancIds'
                  | NONE => ()
                end
            | Svg.Anchor {href = SOME h, ...} => checkLocalRef (ownId, h)
            | Svg.Image {href = SOME h, ...} => checkLocalRef (ownId, h)
            | Svg.LinearGradient r =>
                let
                  val () =
                    case #href r of
                      SOME h =>
                        (checkLocalRef (ownId, h);
                         case (ownId, localFragmentOf h) of
                           (SOME src, SOME target) => addEdge (src, target)
                         | _ => ())
                    | NONE => ()
                in
                  List.app (fn s => checkCommon (#common s)) (#stops r)
                end
            | Svg.RadialGradient r =>
                let
                  val () =
                    case #href r of
                      SOME h =>
                        (checkLocalRef (ownId, h);
                         case (ownId, localFragmentOf h) of
                           (SOME src, SOME target) => addEdge (src, target)
                         | _ => ())
                    | NONE => ()
                  val () =
                    if effProfile = Svg.Svg1_1 andalso Option.isSome (#fr r) then
                      emit (Error, "SVG11-RADIAL-FR",
                            "<radialGradient fr=\"...\"> is an SVG 2 feature not valid in SVG 1.1",
                            ownId)
                    else ()
                in
                  List.app (fn s => checkCommon (#common s)) (#stops r)
                end
            | Svg.Pattern r =>
                (case #href r of
                   SOME h =>
                     (checkLocalRef (ownId, h);
                      case (ownId, localFragmentOf h) of
                        (SOME src, SOME target) => addEdge (src, target)
                      | _ => ())
                 | NONE => ())
            | Svg.ClipPath {children, ...} =>
                List.app (fn ch =>
                  if isAllowedClipPathChild ch then ()
                  else
                    emit (Error, "SVG-CLIPPATH-CHILD",
                          "disallowed child <" ^ nodeTagName ch ^ "> inside <clipPath>",
                          ownId)) children
            | Svg.Marker {orient = SOME Svg.OrientAutoStartReverse, ...} =>
                if effProfile = Svg.Svg1_1 then
                  emit (Error, "SVG11-MARKER-ORIENT",
                        "marker orient=\"auto-start-reverse\" is not valid in SVG 1.1", ownId)
                else ()
            | Svg.Filter r => List.app (checkFilterPrim ownId) (#primitives r)
            | Svg.Text r => List.app checkTextChild (#children r)
            | Svg.Anim a => checkRawXmlElem (#extraXml a)
            | Svg.RawElement e => checkRawXmlElem e
            | _ => ()
        in
          case nodeChildren n of
            SOME kids => List.app (checkNode ancIds') kids
          | NONE => ()
        end

      val rootAnc =
        case #id (#common (#root doc)) of
          SOME s => if s = "" then [] else [s]
        | NONE => []
      val () = checkCommon (#common (#root doc))
      val () = List.app (checkNode rootAnc) (#children (#root doc))

      (* ---- Pass 3: cycle detection over reference graph ---- *)

      datatype color = Gray | Black
      val state = ref (Empty : color smap)
      val reportedCycles = ref (Empty : unit smap)

      fun dfs (u : string) : unit =
        case mapFind (!state, u) of
          SOME Black => ()
        | SOME Gray => ()
        | NONE =>
            let
              val () = state := mapInsert (!state, u, Gray)
              val neighbors = List.rev (Option.getOpt (mapFind (!adjMap, u), []))
              val () =
                List.app (fn v =>
                  case mapFind (!state, v) of
                    SOME Gray =>
                      let val key = u ^ "->" ^ v
                      in
                        if setMem (!reportedCycles, key) then ()
                        else
                          (reportedCycles := setAdd (!reportedCycles, key);
                           emit (Error, "SVG-REF-CYCLE",
                                 "cyclic reference from \"" ^ u ^ "\" to \"" ^ v ^ "\"",
                                 SOME u))
                      end
                  | SOME Black => ()
                  | NONE => dfs v) neighbors
            in
              state := mapInsert (!state, u, Black)
            end

      val () = List.app dfs (mapKeys (!adjMap))
    in
      List.rev (!diagsRev)
    end

  fun isValid (profile : Svg.profile) (doc : Svg.document) : bool =
    not (List.exists (fn d => #severity d = Error) (validate profile doc))
end
