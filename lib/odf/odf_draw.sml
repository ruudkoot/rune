(* OASIS ODF Part 3 section 10 Drawing Shapes & 3D Scenes bridging lib/svg,
   lib/geom2d, lib/geom3d, and lib/png/jpeg/tiff (docs/plans/lib/odf.md, M9).

   Implements: ODF_DRAW *)
structure OdfDraw :> ODF_DRAW =
struct
  type box_mm = {x : real, y : real, width : real, height : real}

  datatype shape =
      Rect of {name : string option, styleName : string option, box : box_mm, text : string option, raw : Xml.element option}
    | Ellipse of {name : string option, styleName : string option, box : box_mm, text : string option, raw : Xml.element option}
    | Line of {name : string option, x1 : real, y1 : real, x2 : real, y2 : real, raw : Xml.element option}
    | Path of {name : string option, box : box_mm, viewBox : string option, svgD : string, segs : Geom2d.segment list, raw : Xml.element option}
    | CustomShape of {name : string option, box : box_mm, shapeType : string option, text : string option, raw : Xml.element option}
    | Frame of {
        name : string option,
        styleName : string option,
        presentationClass : string option,
        box : box_mm,
        text : string option,
        imageHref : string option,
        objectHref : string option,
        tableXml : Xml.element option,
        raw : Xml.element option
      }
    | Group of {name : string option, children : shape list, raw : Xml.element option}
    | Scene3d of {name : string option, box : box_mm, cameraPos : Geom3d.vec3 option, raw : Xml.element}
    | OtherShape of Xml.element

  val maxShapeDepth = 256
  val maxTextDepth = 64

  fun attrQ (el, ns, loc) = Xml.attrValQ (el, {uri = SOME ns, localName = loc})
  fun lenMm (el, ns, loc) =
    case Option.mapPartial OdfUnit.parseLength (attrQ (el, ns, loc)) of
      SOME l =>
        let val mm = OdfUnit.toMm l
        in if Real.isFinite mm then mm else 0.0 end
    | NONE => 0.0

  fun parseBox (el : Xml.element) : box_mm = {
    x = lenMm (el, OdfNs.nsSvg, "x"),
    y = lenMm (el, OdfNs.nsSvg, "y"),
    width = lenMm (el, OdfNs.nsSvg, "width"),
    height = lenMm (el, OdfNs.nsSvg, "height")
  }

  fun parseNonNegIntCapped (raw : string, maxVal : int) : int option =
    let
      val t = Ascii.trim raw
      val n = String.size t
      fun lp (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (t, i)
          in
            if not (Char.isDigit c) then NONE
            else
              let
                val d = Char.ord c - Char.ord #"0"
                val next =
                  if acc >= maxVal orelse d > maxVal orelse acc > (maxVal - d) div 10 then maxVal
                  else acc * 10 + d
              in lp (i + 1, next) end
          end
    in
      if n = 0 then NONE else lp (0, 0)
    end

  fun parseRealAscii (s : string) : real option =
    let
      val t = Ascii.trim s
      val n = String.size t
      fun scanDigits i =
        if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
      val i0 =
        if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+") then 1 else 0
      val i1 = scanDigits i0
      val hasInt = i1 > i0
      val (hasDot, i2, hasFrac) =
        if i1 < n andalso String.sub (t, i1) = #"." then
          let val j = scanDigits (i1 + 1)
          in (true, j, j > i1 + 1) end
        else (false, i1, false)
      val valid =
        if not (hasInt orelse hasFrac) then false
        else if i2 = n then true
        else if String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E" then
          let
            val e0 =
              if i2 + 1 < n andalso (String.sub (t, i2 + 1) = #"-" orelse String.sub (t, i2 + 1) = #"+") then
                i2 + 2
              else i2 + 1
            val e1 = scanDigits e0
          in e1 > e0 andalso e1 = n end
        else false
    in
      if not valid then NONE
      else
        let
          val buf = CharBuf.new (n + 3)
          val () = if i0 = 1 andalso String.sub (t, 0) = #"-" then CharBuf.pushChar (buf, #"~") else ()
          val () =
            if hasInt then CharBuf.pushString (buf, String.substring (t, i0, i1 - i0))
            else CharBuf.pushChar (buf, #"0")
          val () =
            if hasDot then
              (CharBuf.pushChar (buf, #".");
               if hasFrac then CharBuf.pushString (buf, String.substring (t, i1 + 1, i2 - (i1 + 1)))
               else CharBuf.pushChar (buf, #"0"))
            else ()
          val () =
            if i2 < n then
              let val expStart = i2 + 1
              in
                CharBuf.pushChar (buf, #"e");
                if expStart < n andalso String.sub (t, expStart) = #"-" then
                  (CharBuf.pushChar (buf, #"~"); CharBuf.pushString (buf, String.extract (t, expStart + 1, NONE)))
                else if expStart < n andalso String.sub (t, expStart) = #"+" then
                  CharBuf.pushString (buf, String.extract (t, expStart + 1, NONE))
                else
                  CharBuf.pushString (buf, String.extract (t, expStart, NONE))
              end
            else ()
        in
          case Real.fromString (CharBuf.toString buf) of
            SOME r => if Real.isFinite r then SOME r else NONE
          | NONE => NONE
        end
    end

  fun isXmlWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun collapseWsRun (s : string, prevEndedSpace : bool, buf : CharBuf.t) : bool =
    let
      val n = String.size s
      fun loop (i, inSp) =
        if i >= n then inSp
        else
          let val c = String.sub (s, i)
          in
            if isXmlWs c then
              if inSp then loop (i + 1, true)
              else (CharBuf.pushChar (buf, #" "); loop (i + 1, true))
            else (CharBuf.pushChar (buf, c); loop (i + 1, false))
          end
    in loop (0, prevEndedSpace) end

  fun decodeWsNodes (nodes : Xml.node list) : string =
    let
      val buf = CharBuf.new 64
      val spaceBudget = ref 65536
      fun walk (depth : int, ns : Xml.node list, prevSp : bool) : bool =
        if depth >= maxTextDepth then prevSp
        else
          case ns of
            [] => prevSp
          | Xml.Text s :: rest =>
              walk (depth, rest, collapseWsRun (s, prevSp, buf))
          | Xml.Element el :: rest =>
              let
                val uri = Option.getOpt (#uri (#name el), "")
                val loc = #localName (#name el)
              in
                if uri = OdfNs.nsText andalso loc = "s" then
                  let
                    val cnt =
                      case Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "c"}) of
                        NONE => 1
                      | SOME s => Option.getOpt (parseNonNegIntCapped (s, 4096), 1)
                    val capped = Int.min (cnt, !spaceBudget)
                    val () = spaceBudget := !spaceBudget - capped
                    val () = if capped > 0 then CharBuf.pushString (buf, CharVector.tabulate (capped, fn _ => #" ")) else ()
                  in walk (depth, rest, false) end
                else if uri = OdfNs.nsText andalso loc = "tab" then
                  (CharBuf.pushChar (buf, #"\t"); walk (depth, rest, false))
                else if uri = OdfNs.nsText andalso loc = "line-break" then
                  (CharBuf.pushChar (buf, #"\n"); walk (depth, rest, false))
                else if uri = OdfNs.nsOffice andalso loc = "annotation" then
                  walk (depth, rest, prevSp)
                else if uri = OdfNs.nsText andalso loc = "note" then
                  walk (depth, rest, prevSp)
                else
                  let val endSp = walk (depth + 1, #children el, prevSp)
                  in walk (depth, rest, endSp) end
              end
          | _ :: rest => walk (depth, rest, prevSp)
      val _ = walk (0, nodes, false)
    in CharBuf.toString buf end

  fun collectTextParas (el : Xml.element) : string option =
    let
      val accRev = ref ([] : string list)
      fun walk (depth : int, parent : Xml.element) : unit =
        if depth >= maxTextDepth then ()
        else
          List.app (fn ch =>
            if #uri (#name ch) = SOME OdfNs.nsText then
              case #localName (#name ch) of
                "p" => accRev := decodeWsNodes (#children ch) :: !accRev
              | "h" => accRev := decodeWsNodes (#children ch) :: !accRev
              | "list" => walk (depth + 1, ch)
              | "list-item" => walk (depth + 1, ch)
              | "list-header" => walk (depth + 1, ch)
              | _ => ()
            else ()) (Xml.childElements parent)
      val () = walk (0, el)
      val ps = List.rev (!accRev)
    in
      if null ps then NONE else SOME (String.concatWith "\n" ps)
    end

  fun hasDrivePrefix (seg : string) : bool =
    String.size seg >= 2
    andalso String.sub (seg, 1) = #":"
    andalso Ascii.isAlpha (String.sub (seg, 0))

  fun hasEncodedDanger (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i + 2 >= n then false
        else if String.sub (s, i) = #"%" then
          let
            val c1 = Ascii.toLowerChar (String.sub (s, i + 1))
            val c2 = Ascii.toLowerChar (String.sub (s, i + 2))
          in
            if (c1 = #"2" andalso c2 = #"f")
               orelse (c1 = #"5" andalso c2 = #"c")
               orelse (c1 = #"0" andalso c2 = #"0") then true
            else lp (i + 1)
          end
        else lp (i + 1)
    in lp 0 end

  fun decodePercentSafe (s : string) : string =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else if String.sub (s, i) = #"%" andalso i + 2 < n then
          case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
            (SOME hi, SOME lo) => lp (i + 3, String.str (Char.chr (hi * 16 + lo)) :: acc)
          | _ => lp (i + 1, "%" :: acc)
        else lp (i + 1, String.str (String.sub (s, i)) :: acc)
    in lp (0, []) end

  fun hasTraversalSegment (s : string) : bool =
    List.exists (fn seg => seg = ".." orelse hasDrivePrefix seg) (String.fields (fn c => c = #"/") s)

  fun isSafeHref (raw : string) : bool =
    let
      val t = Ascii.trim raw
      val n = String.size t
      val low = Ascii.toLower t
    in
      if n = 0 then false
      else if CharVector.exists (fn c =>
                let val b = Char.ord c
                in b < 32 orelse b = 127 orelse c = #"\\" end) t then false
      else if String.sub (t, 0) = #"/" then false
      else if String.isPrefix "file:" low orelse String.isPrefix "javascript:" low
              orelse String.isPrefix "vbscript:" low orelse String.isPrefix "vnd.sun.star.script:" low then false
      else if hasEncodedDanger t then false
      else if hasTraversalSegment t orelse hasTraversalSegment (decodePercentSafe t) then false
      else true
    end

  fun sanitizeHref (opt : string option) : string option =
    case opt of
      SOME h => if isSafeHref h then SOME h else NONE
    | NONE => NONE

  fun parseVec3 (raw : string) : Geom3d.vec3 option =
    let
      val cleaned = String.translate (fn #"(" => " " | #")" => " " | c => String.str c) raw
      val toks = String.tokens Char.isSpace cleaned
    in
      case toks of
        [a, b, c] =>
          (case (parseRealAscii a, parseRealAscii b, parseRealAscii c) of
             (SOME x, SOME y, SOME z) => SOME {dx = x, dy = y, dz = z}
           | _ => NONE)
      | _ => NONE
    end

  fun parseShapeElem (depth : int, el : Xml.element) : shape option =
    if depth >= maxShapeDepth then NONE
    else
      let
        val uri = Option.getOpt (#uri (#name el), "")
        val loc = #localName (#name el)
        val nm = attrQ (el, OdfNs.nsDraw, "name")
        val st = attrQ (el, OdfNs.nsDraw, "style-name")
      in
        if uri = OdfNs.nsDraw then
          case loc of
            "rect" => SOME (Rect {name = nm, styleName = st, box = parseBox el, text = collectTextParas el, raw = SOME el})
          | "ellipse" => SOME (Ellipse {name = nm, styleName = st, box = parseBox el, text = collectTextParas el, raw = SOME el})
          | "circle" => SOME (Ellipse {name = nm, styleName = st, box = parseBox el, text = collectTextParas el, raw = SOME el})
          | "line" =>
              SOME (Line {
                name = nm,
                x1 = lenMm (el, OdfNs.nsSvg, "x1"), y1 = lenMm (el, OdfNs.nsSvg, "y1"),
                x2 = lenMm (el, OdfNs.nsSvg, "x2"), y2 = lenMm (el, OdfNs.nsSvg, "y2"),
                raw = SOME el
              })
          | "path" =>
              let
                val dStr = Option.getOpt (attrQ (el, OdfNs.nsSvg, "d"), "")
                val segs =
                  (List.concat (SvgPath.toSubpaths (SvgPath.parse dStr)))
                  handle _ => []
              in
                SOME (Path {name = nm, box = parseBox el, viewBox = attrQ (el, OdfNs.nsSvg, "viewBox"),
                            svgD = dStr, segs = segs, raw = SOME el})
              end
          | "custom-shape" =>
              let
                val stype =
                  Option.mapPartial (fn eg => attrQ (eg, OdfNs.nsDraw, "type"))
                    (Xml.findChild (el, {uri = SOME OdfNs.nsDraw, localName = "enhanced-geometry"}))
              in
                SOME (CustomShape {name = nm, box = parseBox el, shapeType = stype, text = collectTextParas el, raw = SOME el})
              end
          | "frame" =>
              let
                val txt =
                  case Xml.findChild (el, {uri = SOME OdfNs.nsDraw, localName = "text-box"}) of
                    SOME tb => collectTextParas tb
                  | NONE => NONE
                val imgHref =
                  sanitizeHref (Option.mapPartial (fn im => attrQ (im, OdfNs.nsXlink, "href"))
                    (Xml.findChild (el, {uri = SOME OdfNs.nsDraw, localName = "image"})))
                val objHref =
                  sanitizeHref (Option.mapPartial (fn ob => attrQ (ob, OdfNs.nsXlink, "href"))
                    (Xml.findChild (el, {uri = SOME OdfNs.nsDraw, localName = "object"})))
                val tblXml = Xml.findChild (el, {uri = SOME OdfNs.nsTable, localName = "table"})
              in
                SOME (Frame {
                  name = nm, styleName = st,
                  presentationClass = attrQ (el, OdfNs.nsPresentation, "class"),
                  box = parseBox el, text = txt, imageHref = imgHref, objectHref = objHref,
                  tableXml = tblXml, raw = SOME el
                })
              end
          | "g" => SOME (Group {name = nm, children = parseShapesAt (depth + 1, el), raw = SOME el})
          | _ => SOME (OtherShape el)
        else if uri = OdfNs.nsDr3d andalso loc = "scene" then
          SOME (Scene3d {
            name = nm, box = parseBox el,
            cameraPos = Option.mapPartial parseVec3 (attrQ (el, OdfNs.nsDr3d, "vrp")),
            raw = el
          })
        else NONE
      end

  and parseShapesAt (depth : int, container : Xml.element) : shape list =
    if depth >= maxShapeDepth then []
    else List.mapPartial (fn ch => parseShapeElem (depth, ch)) (Xml.childElements container)

  fun parseShapes (container : Xml.element) : shape list =
    parseShapesAt (0, container)

  fun extractShapeTextAt (depth : int, sh : shape) : string =
    if depth >= maxShapeDepth then ""
    else
      case sh of
        Rect {text, ...} => Option.getOpt (text, "")
      | Ellipse {text, ...} => Option.getOpt (text, "")
      | CustomShape {text, ...} => Option.getOpt (text, "")
      | Frame {text, ...} => Option.getOpt (text, "")
      | Group {children, ...} =>
          String.concatWith "\n" (List.filter (fn s => s <> "") (List.map (fn c => extractShapeTextAt (depth + 1, c)) children))
      | OtherShape el =>
          if #uri (#name el) = SOME OdfNs.nsDraw then Option.getOpt (collectTextParas el, "") else ""
      | _ => ""

  fun extractShapeText (sh : shape) : string =
    extractShapeTextAt (0, sh)

  fun probeImageMm (bv : Word8Vector.vector) : {mediaType : string, extension : string, widthMm : real, heightMm : real} option =
    let
      fun pxToMm px = Real.fromInt px * (25.4 / 96.0)
    in
      case ImageProbe.probe bv of
        NONE => NONE
      | SOME info =>
          if #width info <= 0 orelse #height info <= 0 then NONE
          else
            let
              val (mediaType, extension) =
                case #format info of
                  ImageProbe.FormatPng => ("image/png", "png")
                | ImageProbe.FormatJpeg => ("image/jpeg", "jpeg")
                | ImageProbe.FormatTiff => ("image/tiff", "tiff")
            in
              SOME {
                mediaType = mediaType,
                extension = extension,
                widthMm = pxToMm (#width info),
                heightMm = pxToMm (#height info)
              }
            end
    end
end
