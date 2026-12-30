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

  (* ---- Deterministic string map/set & ASCII helpers (via lib/collections & Ascii) ---- *)

  type 'a smap = 'a StringMap.map
  val mapInsert = StringMap.insert
  val mapFind = StringMap.find
  val mapKeys = StringMap.keys
  fun setMem (s : unit smap, k : string) : bool = StringMap.member (s, k)
  fun setAdd (s : unit smap, k : string) : unit smap = StringMap.insert (s, k, ())

  val asciiLower = Ascii.toLower
  val trimAscii = Ascii.trim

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

      val definedIds = ref (StringMap.empty : unit smap)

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

      fun registerXmlNodesIds (rootNodes : Xml.node list) : unit =
        let
          fun walk [] = ()
            | walk ([] :: stack) = walk stack
            | walk ((xn :: rest) :: stack) =
                (case xn of
                   Xml.Element e =>
                     let val () = case xmlElemId e of SOME idStr => registerId idStr | NONE => ()
                     in walk (#children e :: rest :: stack) end
                 | _ => walk (rest :: stack))
        in
          walk [rootNodes]
        end

      fun registerXmlElemIds (e : Xml.element) : unit =
        registerXmlNodesIds [Xml.Element e]

      fun registerTextChildrenIds (rootTcs : Svg.text_child list) : unit =
        let
          fun walk [] = ()
            | walk ([] :: stack) = walk stack
            | walk ((tc :: rest) :: stack) =
                (case tc of
                   Svg.TextChars _ => walk (rest :: stack)
                 | Svg.TSpan r =>
                     (registerCommonId (#common r); walk (#children r :: rest :: stack))
                 | Svg.TextPath r =>
                     (registerCommonId (#common r); walk (#children r :: rest :: stack))
                 | Svg.TextAnchor r =>
                     (registerCommonId (#common r); walk (#children r :: rest :: stack))
                 | Svg.TextRaw (Xml.Element e) =>
                     (registerXmlElemIds e; walk (rest :: stack))
                 | Svg.TextRaw _ => walk (rest :: stack))
        in
          walk [rootTcs]
        end

      fun registerFilterPrimIds (fp : Svg.filter_primitive) : unit =
        case fp of
          Svg.FeRaw e => registerXmlElemIds e
        | Svg.FeBlend r => registerCommonId (#common r)
        | Svg.FeColorMatrix r => registerCommonId (#common r)
        | Svg.FeComponentTransfer r =>
            (registerCommonId (#common r);
             List.app registerXmlElemIds (#funcs r))
        | Svg.FeComposite r => registerCommonId (#common r)
        | Svg.FeConvolveMatrix r => registerCommonId (#common r)
        | Svg.FeDiffuseLighting r =>
            (registerCommonId (#common r);
             case #light r of SOME e => registerXmlElemIds e | NONE => ())
        | Svg.FeDisplacementMap r => registerCommonId (#common r)
        | Svg.FeDropShadow r => registerCommonId (#common r)
        | Svg.FeFlood r => registerCommonId (#common r)
        | Svg.FeGaussianBlur r => registerCommonId (#common r)
        | Svg.FeImage r => registerCommonId (#common r)
        | Svg.FeMerge r => registerCommonId (#common r)
        | Svg.FeMorphology r => registerCommonId (#common r)
        | Svg.FeOffset r => registerCommonId (#common r)
        | Svg.FeSpecularLighting r =>
            (registerCommonId (#common r);
             case #light r of SOME e => registerXmlElemIds e | NONE => ())
        | Svg.FeTile r => registerCommonId (#common r)
        | Svg.FeTurbulence r => registerCommonId (#common r)

      fun collectNodesIds (rootNodes : Svg.node list) : unit =
        let
          fun walk [] = ()
            | walk ([] :: stack) = walk stack
            | walk ((n :: rest) :: stack) =
                let
                  val () =
                    case nodeCommonOpt n of
                      SOME c => registerCommonId c
                    | NONE => ()
                  val () =
                    case n of
                      Svg.LinearGradient r => List.app (fn s => registerCommonId (#common s)) (#stops r)
                    | Svg.RadialGradient r => List.app (fn s => registerCommonId (#common s)) (#stops r)
                    | Svg.Text r => registerTextChildrenIds (#children r)
                    | Svg.Filter r => List.app registerFilterPrimIds (#primitives r)
                    | Svg.Anim a => registerXmlElemIds (#extraXml a)
                    | Svg.RawElement e => registerXmlElemIds e
                    | Svg.ForeignObject r => registerXmlNodesIds (#xmlChildren r)
                    | Svg.Metadata r => registerXmlNodesIds (#xmlChildren r)
                    | _ => ()
                in
                  case nodeChildren n of
                    SOME kids => walk (kids :: rest :: stack)
                  | NONE => walk (rest :: stack)
                end
        in
          walk [rootNodes]
        end

      val () = registerCommonId (#common (#root doc))
      val () = collectNodesIds (#children (#root doc))

      val allIds = !definedIds

      (* ---- Pass 2: dangling refs, ref graph edges, viewBox, clipPath model, profile checks ---- *)

      val adjMap = ref (StringMap.empty : string list smap)

      fun addEdge (src : string, dst : string) : unit =
        let
          val prev = Option.getOpt (mapFind (!adjMap, src), [])
        in
          if List.exists (fn x => x = dst) prev then ()
          else adjMap := mapInsert (!adjMap, src, dst :: prev)
        end

      fun addEdgeOpt (srcOpt : string option, dst : string) : unit =
        case srcOpt of
          SOME src => if src = "" then () else addEdge (src, dst)
        | NONE => ()

      fun checkViewBox (elemId : string option, vbOpt : Svg.view_box option) : unit =
        case vbOpt of
          NONE => ()
        | SOME {minX, minY, width, height} =>
            if not (Real.isFinite minX) orelse not (Real.isFinite minY)
               orelse not (Real.isFinite width) orelse not (Real.isFinite height)
            then
              emit (Error, "SVG-VIEWBOX", "viewBox contains non-finite number", elemId)
            else if width < 0.0 orelse height < 0.0 then
              emit (Error, "SVG-VIEWBOX", "viewBox width and height must be non-negative", elemId)
            else ()

      fun checkLocalRef (elemId : string option, uri : string) : unit =
        case localFragmentOf uri of
          NONE => ()
        | SOME target =>
            if setMem (allIds, target) then ()
            else
              emit (Error, "SVG-DANGLING-REF",
                    "dangling local reference \"#" ^ target ^ "\"", elemId)

      fun checkLocalRefWithEdge (elemId : string option, srcIdOpt : string option, uri : string) : unit =
        case localFragmentOf uri of
          NONE => ()
        | SOME target =>
            (if setMem (allIds, target) then ()
             else
               emit (Error, "SVG-DANGLING-REF",
                     "dangling local reference \"#" ^ target ^ "\"", elemId);
             addEdgeOpt (srcIdOpt, target))

      fun checkUrlsInString (elemId : string option, s : string) : unit =
        List.app (fn u => checkLocalRef (elemId, u)) (extractUrlsFromString s)

      fun checkUrlsInStringWithEdge (elemId : string option, srcIdOpt : string option, s : string) : unit =
        List.app (fn u => checkLocalRefWithEdge (elemId, srcIdOpt, u)) (extractUrlsFromString s)

      fun checkPaint (elemId : string option, srcIdOpt : string option, p : SvgStyle.paint) : unit =
        let
          val () =
            case p of
              SvgStyle.PaintServer {iri, fallback} =>
                (checkLocalRefWithEdge (elemId, srcIdOpt, iri);
                 case fallback of SOME fb => checkPaint (elemId, srcIdOpt, fb) | NONE => ())
            | _ => ()
        in
          if effProfile = Svg.Svg1_1 andalso paintHasContext p then
            emit (Error, "SVG11-CONTEXT-PAINT",
                  "context-fill/context-stroke is not valid in SVG 1.1", elemId)
          else ()
        end

      fun checkCommon (srcIdOpt : string option, c : Svg.common) : unit =
        let
          val eid = #id c
          val st = effectiveStyle c
          val () =
            case #fill st of SOME p => checkPaint (eid, srcIdOpt, p) | NONE => ()
          val () =
            case #stroke st of SOME p => checkPaint (eid, srcIdOpt, p) | NONE => ()
          val () =
            List.app (fn opt => case opt of SOME s => checkUrlsInStringWithEdge (eid, srcIdOpt, s) | NONE => ())
              [#clipPath st, #mask st, #filter st, #markerStart st, #markerMid st, #markerEnd st]
          val () =
            List.app (fn d =>
              List.app (fn u => checkLocalRefWithEdge (eid, srcIdOpt, u)) (extractUrlsFromCvs (#value d)))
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

      fun checkRawXmlNodes (rootNodes : Xml.node list) : unit =
        let
          fun walk [] = ()
            | walk ([] :: stack) = walk stack
            | walk ((xn :: rest) :: stack) =
                (case xn of
                   Xml.Element e =>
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
                       walk (#children e :: rest :: stack)
                     end
                 | _ => walk (rest :: stack))
        in
          walk [rootNodes]
        end

      fun checkRawXmlElem (e : Xml.element) : unit =
        checkRawXmlNodes [Xml.Element e]

      fun checkTextChildren (initSrcOpt : string option, rootTcs : Svg.text_child list) : unit =
        let
          fun nextSrc (parentSrcOpt : string option, c : Svg.common) : string option =
            case #id c of
              SOME s =>
                if s = "" then parentSrcOpt
                else (addEdgeOpt (parentSrcOpt, s); SOME s)
            | NONE => parentSrcOpt

          fun walk [] = ()
            | walk ((_, []) :: stack) = walk stack
            | walk ((srcOpt, tc :: rest) :: stack) =
                (case tc of
                   Svg.TextChars _ => walk ((srcOpt, rest) :: stack)
                 | Svg.TSpan r =>
                     let
                       val s' = nextSrc (srcOpt, #common r)
                       val () = checkCommon (s', #common r)
                     in
                       walk ((s', #children r) :: (srcOpt, rest) :: stack)
                     end
                 | Svg.TextPath r =>
                     let
                       val eid = #id (#common r)
                       val s' = nextSrc (srcOpt, #common r)
                       val () = checkCommon (s', #common r)
                       val () =
                         case #href r of
                           SOME h => checkLocalRefWithEdge (eid, s', h)
                         | NONE => ()
                       val () =
                         if effProfile = Svg.Svg1_1 andalso Option.isSome (#path r) then
                           emit (Error, "SVG11-TEXTPATH-PATH",
                                 "<textPath path=\"...\"> is an SVG 2 feature not valid in SVG 1.1", eid)
                         else ()
                     in
                       walk ((s', #children r) :: (srcOpt, rest) :: stack)
                     end
                 | Svg.TextAnchor r =>
                     let
                       val eid = #id (#common r)
                       val s' = nextSrc (srcOpt, #common r)
                       val () = checkCommon (s', #common r)
                       val () = case #href r of SOME h => checkLocalRef (eid, h) | NONE => ()
                     in
                       walk ((s', #children r) :: (srcOpt, rest) :: stack)
                     end
                 | Svg.TextRaw (Xml.Element e) =>
                     (checkRawXmlElem e; walk ((srcOpt, rest) :: stack))
                 | Svg.TextRaw _ => walk ((srcOpt, rest) :: stack))
        in
          walk [(initSrcOpt, rootTcs)]
        end

      fun checkFilterPrim (filterId : string option) (fp : Svg.filter_primitive) : unit =
        let
          fun primSrc (c : Svg.common) : string option =
            case #id c of
              SOME s =>
                if s = "" then filterId
                else (addEdgeOpt (filterId, s); SOME s)
            | NONE => filterId
        in
          case fp of
            Svg.FeDropShadow r =>
              let
                val eid = case #id (#common r) of SOME s => SOME s | NONE => filterId
                val () = checkCommon (primSrc (#common r), #common r)
              in
                if effProfile = Svg.Svg1_1 then
                  emit (Error, "SVG11-FE-DROPSHADOW",
                        "<feDropShadow> is not valid in SVG 1.1", eid)
                else ()
              end
          | Svg.FeImage r =>
              let
                val eid = #id (#common r)
                val s' = primSrc (#common r)
                val () = checkCommon (s', #common r)
              in
                case #href r of
                  SOME h => checkLocalRefWithEdge (eid, s', h)
                | NONE => ()
              end
          | Svg.FeRaw e => checkRawXmlElem e
          | Svg.FeBlend r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeColorMatrix r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeComponentTransfer r =>
              (checkCommon (primSrc (#common r), #common r);
               List.app checkRawXmlElem (#funcs r))
          | Svg.FeComposite r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeConvolveMatrix r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeDiffuseLighting r =>
              (checkCommon (primSrc (#common r), #common r);
               case #light r of SOME e => checkRawXmlElem e | NONE => ())
          | Svg.FeDisplacementMap r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeFlood r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeGaussianBlur r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeMerge r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeMorphology r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeOffset r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeSpecularLighting r =>
              (checkCommon (primSrc (#common r), #common r);
               case #light r of SOME e => checkRawXmlElem e | NONE => ())
          | Svg.FeTile r => checkCommon (primSrc (#common r), #common r)
          | Svg.FeTurbulence r => checkCommon (primSrc (#common r), #common r)
        end

      fun isDefResourceNode (n : Svg.node) : bool =
        case n of
          Svg.Defs _ => true
        | Svg.Symbol _ => true
        | Svg.Pattern _ => true
        | Svg.ClipPath _ => true
        | Svg.Mask _ => true
        | Svg.Marker _ => true
        | Svg.Filter _ => true
        | Svg.LinearGradient _ => true
        | Svg.RadialGradient _ => true
        | _ => false

      fun checkNodes (rootParent : string option, rootNodes : Svg.node list) : unit =
        let
          fun walk [] = ()
            | walk ((_, []) :: stack) = walk stack
            | walk ((parentId, n :: rest) :: stack) =
                let
                  val ownId =
                    case nodeIdOpt n of
                      SOME s => if s = "" then NONE else SOME s
                    | NONE => NONE
                  val isDefRes = isDefResourceNode n
                  val () =
                    if not isDefRes then
                      case ownId of
                        SOME me => addEdgeOpt (parentId, me)
                      | NONE => ()
                    else ()
                  val srcId =
                    if isDefRes then ownId
                    else (case ownId of SOME _ => ownId | NONE => parentId)
                  val childParentId =
                    case n of
                      Svg.Defs _ => NONE
                    | _ => srcId
                  val () =
                    case nodeCommonOpt n of
                      SOME c => checkCommon (srcId, c)
                    | NONE => ()
                  val () =
                    case n of
                      Svg.SvgEl r => checkViewBox (ownId, #viewBox r)
                    | Svg.Symbol r => checkViewBox (ownId, #viewBox r)
                    | Svg.View r => checkViewBox (ownId, #viewBox r)
                    | Svg.Use {href, ...} =>
                        checkLocalRefWithEdge (ownId, srcId, href)
                    | Svg.Anchor {href = SOME h, ...} => checkLocalRef (ownId, h)
                    | Svg.Image {href = SOME h, ...} => checkLocalRef (ownId, h)
                    | Svg.LinearGradient r =>
                        let
                          val () =
                            case #href r of
                              SOME h => checkLocalRefWithEdge (ownId, srcId, h)
                            | NONE => ()
                        in
                          List.app (fn s => checkCommon (srcId, #common s)) (#stops r)
                        end
                    | Svg.RadialGradient r =>
                        let
                          val () =
                            case #href r of
                              SOME h => checkLocalRefWithEdge (ownId, srcId, h)
                            | NONE => ()
                          val () =
                            if effProfile = Svg.Svg1_1 andalso Option.isSome (#fr r) then
                              emit (Error, "SVG11-RADIAL-FR",
                                    "<radialGradient fr=\"...\"> is an SVG 2 feature not valid in SVG 1.1",
                                    ownId)
                            else ()
                        in
                          List.app (fn s => checkCommon (srcId, #common s)) (#stops r)
                        end
                    | Svg.Pattern r =>
                        let
                          val () = checkViewBox (ownId, #viewBox r)
                        in
                          case #href r of
                            SOME h => checkLocalRefWithEdge (ownId, srcId, h)
                          | NONE => ()
                        end
                    | Svg.ClipPath {children, ...} =>
                        List.app (fn ch =>
                          if isAllowedClipPathChild ch then ()
                          else
                            emit (Error, "SVG-CLIPPATH-CHILD",
                                  "disallowed child <" ^ nodeTagName ch ^ "> inside <clipPath>",
                                  ownId)) children
                    | Svg.Marker r =>
                        let
                          val () = checkViewBox (ownId, #viewBox r)
                        in
                          if effProfile = Svg.Svg1_1 then
                            (case #orient r of
                               SOME Svg.OrientAutoStartReverse =>
                                 emit (Error, "SVG11-MARKER-ORIENT",
                                       "marker orient=\"auto-start-reverse\" is not valid in SVG 1.1", ownId)
                             | _ => ())
                          else ()
                        end
                    | Svg.Filter r => List.app (checkFilterPrim srcId) (#primitives r)
                    | Svg.Text r => checkTextChildren (srcId, #children r)
                    | Svg.Anim a => checkRawXmlElem (#extraXml a)
                    | Svg.RawElement e => checkRawXmlElem e
                    | Svg.ForeignObject r => checkRawXmlNodes (#xmlChildren r)
                    | Svg.Metadata r => checkRawXmlNodes (#xmlChildren r)
                    | _ => ()
                in
                  case nodeChildren n of
                    SOME kids => walk ((childParentId, kids) :: (parentId, rest) :: stack)
                  | NONE => walk ((parentId, rest) :: stack)
                end
        in
          walk [(rootParent, rootNodes)]
        end

      val rootId =
        case #id (#common (#root doc)) of
          SOME s => if s = "" then NONE else SOME s
        | NONE => NONE
      val () = checkViewBox (rootId, #viewBox (#root doc))
      val () = checkCommon (rootId, #common (#root doc))
      val () = checkNodes (rootId, #children (#root doc))

      (* ---- Pass 3: iterative cycle detection over reference graph ---- *)

      datatype color = Gray | Black
      val state = ref (StringMap.empty : color smap)
      val reportedCycles = ref (StringMap.empty : unit smap)

      fun dfs (start : string) : unit =
        case mapFind (!state, start) of
          SOME _ => ()
        | NONE =>
            let
              val () = state := mapInsert (!state, start, Gray)
              val initNeighbors = List.rev (Option.getOpt (mapFind (!adjMap, start), []))
              fun loop [] = ()
                | loop ((u, []) :: rest) =
                    (state := mapInsert (!state, u, Black);
                     loop rest)
                | loop ((u, v :: vs) :: rest) =
                    (case mapFind (!state, v) of
                       SOME Gray =>
                         let val key = u ^ "->" ^ v
                         in
                           if setMem (!reportedCycles, key) then ()
                           else
                             (reportedCycles := setAdd (!reportedCycles, key);
                              emit (Error, "SVG-REF-CYCLE",
                                    "cyclic reference from \"" ^ u ^ "\" to \"" ^ v ^ "\"",
                                    SOME u));
                           loop ((u, vs) :: rest)
                         end
                     | SOME Black =>
                         loop ((u, vs) :: rest)
                     | NONE =>
                         let
                           val () = state := mapInsert (!state, v, Gray)
                           val vNeighbors = List.rev (Option.getOpt (mapFind (!adjMap, v), []))
                         in
                           loop ((v, vNeighbors) :: (u, vs) :: rest)
                         end)
            in
              loop [(start, initNeighbors)]
            end

      val () = List.app dfs (mapKeys (!adjMap))
    in
      List.rev (!diagsRev)
    end

  fun isValid (profile : Svg.profile) (doc : Svg.document) : bool =
    not (List.exists (fn d => #severity d = Error) (validate profile doc))
end
