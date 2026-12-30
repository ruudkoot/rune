(* OGC GML 3.2 Simple Features Profile (Level 0/1) XML geometry and
   FeatureCollection reader/writer (docs/plans/lib/gis.md, M10).

   Implements: GEO_GML *)
structure GeoGml :> GEO_GML =
struct
  structure G = GeoGeom
  structure E = GisError
  structure L = GisLimits

  datatype axis_order_mode =
      AuthorityOrder
    | ForceLonLat

  datatype srs_format =
      UrnOgc
    | HttpOgc
    | ShortEpsg

  type srs_info = {
    crs : Crs.t option,
    srid : int option,
    swapAxes : bool
  }

  type parse_options = {
    limits : L.limits,
    axisOrder : axis_order_mode,
    arcSegments : int,
    arcTolerance : real option
  }

  type write_options = {
    pretty : bool,
    writeXmlDecl : bool,
    axisOrder : axis_order_mode,
    srsFormat : srs_format,
    emitBoundedBy : bool,
    idPrefix : string
  }

  type feature_collection = {
    id : string option,
    srid : int option,
    bounds : G.bbox option,
    features : G.feature list
  }

  val defaultParseOptions : parse_options = {
    limits = L.defaults,
    axisOrder = AuthorityOrder,
    arcSegments = 16,
    arcTolerance = NONE
  }

  val defaultWriteOptions : write_options = {
    pretty = false,
    writeXmlDecl = true,
    axisOrder = AuthorityOrder,
    srsFormat = UrnOgc,
    emitBoundedBy = true,
    idPrefix = "gml"
  }

  val gml32Ns = "http://www.opengis.net/gml/3.2"
  val sfNs = "http://www.opengis.net/sf/2.0"

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)

  (* ---- Numeric formatting and parsing ---- *)

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      failFmt "non-finite floating-point value in GML"
    else
      let
        val clean = if Real.== (x, 0.0) then 0.0 else x
        val s = Real.toString clean
        val n = String.size s
        val mapped =
          CharVector.tabulate (n, fn i =>
            let val c = String.sub (s, i)
            in if c = #"~" then #"-" else c end)
      in
        if String.size mapped >= 2
           andalso String.substring (mapped, String.size mapped - 2, 2) = ".0" then
          String.substring (mapped, 0, String.size mapped - 2)
        else
          mapped
      end

  fun isAllDigits (s : string, i : int, stop : int) : bool =
    i < stop andalso
    let fun loop k = k >= stop orelse (Char.isDigit (String.sub (s, k)) andalso loop (k + 1))
    in loop i end

  fun parseRealStrict (label : string, raw : string) : real =
    let
      val s = Ascii.trim raw
      val n = String.size s
      fun dig i = i < n andalso Char.isDigit (String.sub (s, i))
      fun skipDig i = if dig i then skipDig (i + 1) else i
    in
      if n = 0 then failFmtDet ("empty numeric value", label)
      else
        let
          val (neg, i0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val iIntEnd = skipDig i0
          val hasInt = iIntEnd > i0
          val (hasDot, iFracStart, iFracEnd) =
            if iIntEnd < n andalso String.sub (s, iIntEnd) = #"." then
              (true, iIntEnd + 1, skipDig (iIntEnd + 1))
            else
              (false, iIntEnd, iIntEnd)
          val hasFrac = iFracEnd > iFracStart
        in
          if not hasInt andalso not hasFrac then
            failFmtDet ("malformed numeric value", label ^ ": " ^ s)
          else
            let
              val intPart = if hasInt then String.substring (s, i0, iIntEnd - i0) else "0"
              val fracPart =
                if hasDot then
                  "." ^ (if hasFrac then String.substring (s, iFracStart, iFracEnd - iFracStart) else "0")
                else ""
              val expPart =
                if iFracEnd = n then ""
                else if String.sub (s, iFracEnd) = #"e" orelse String.sub (s, iFracEnd) = #"E" then
                  let
                    val (eNeg, eStart) =
                      if iFracEnd + 1 < n andalso String.sub (s, iFracEnd + 1) = #"-" then (true, iFracEnd + 2)
                      else if iFracEnd + 1 < n andalso String.sub (s, iFracEnd + 1) = #"+" then (false, iFracEnd + 2)
                      else (false, iFracEnd + 1)
                    val eEnd = skipDig eStart
                  in
                    if eEnd > eStart andalso eEnd = n then
                      "e" ^ (if eNeg then "~" else "") ^ String.substring (s, eStart, eEnd - eStart)
                    else failFmtDet ("malformed numeric value", label ^ ": " ^ s)
                  end
                else failFmtDet ("malformed numeric value", label ^ ": " ^ s)
              val smlStr = (if neg then "~" else "") ^ intPart ^ fracPart ^ expPart
            in
              case Real.scan Substring.getc (Substring.full smlStr) of
                SOME (v, rest) =>
                  if Substring.isEmpty rest andalso Real.isFinite v then v
                  else failFmtDet ("non-finite numeric value", label)
              | NONE => failFmtDet ("malformed numeric value", label ^ ": " ^ s)
            end
        end
    end

  fun parsePosIntStrict (label : string, raw : string) : int =
    let
      val s = Ascii.trim raw
    in
      if not (isAllDigits (s, 0, String.size s)) then
        failFmtDet ("malformed integer value", label ^ ": " ^ s)
      else
        (case Int.fromString s of
           SOME v => if v >= 0 then v else failFmtDet ("negative integer value", label)
         | NONE => failFmtDet ("malformed integer value", label ^ ": " ^ s))
        handle Overflow => failFmtDet ("integer overflow", label)
    end

  (* ---- Safe XmlConfig & error mapping ---- *)

  fun xmlConfigFor (lim : L.limits) : XmlConfig.config =
    let
      val () = L.validate lim
      val maxPlatInt =
        case Int.maxInt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)
      val maxB =
        IntInf.toInt (IntInf.min (maxPlatInt, IntInf.max (IntInf.fromInt 0, #maxInputBytes lim)))
      val xmlLim : XmlConfig.limits = {
        maxInputBytes = SOME maxB,
        maxElementDepth = SOME (#maxNestingDepth lim),
        maxEntityDepth = SOME 8,
        maxEntityExpansions = SOME 64,
        maxExpandedBytes = SOME maxB,
        maxAttributes = SOME 256,
        maxTokenBytes = SOME maxB,
        maxDtdStates = SOME 256
      }
    in
      XmlConfig.withResolver XmlConfig.Deny (XmlConfig.withLimits xmlLim XmlConfig.default)
    end

  fun mapXmlExn (XmlPos.XmlError {category, message, ...}) =
        (case category of
           XmlPos.Limit => E.fail (E.LimitExceeded, "GML XML limit exceeded: " ^ message)
         | _ => failFmtDet ("malformed GML XML", message))
    | mapXmlExn ex = raise ex

  (* ---- SRS name parsing, axis order, and formatting ---- *)

  fun parseIntCode s =
    let
      val t = Ascii.trim s
      val n = String.size t
      fun allDigits i = i >= n orelse (Ascii.isDigit (String.sub (t, i)) andalso allDigits (i + 1))
    in
      if n > 0 andalso allDigits 0 then
        (Int.fromString t handle Overflow => NONE)
      else NONE
    end

  fun suffixAfter (prefixes : string list, s : string) : string option =
    let
      val low = Ascii.toLower s
    in
      case List.find (fn p => Ascii.startsWith {prefix = p, text = low}) prefixes of
        NONE => NONE
      | SOME p => SOME (String.extract (s, String.size p, NONE))
    end

  fun parseSrsName (raw : string) : srs_info =
    let
      val s = Ascii.trim raw
      val low = Ascii.toLower s
    in
      if low = "crs:84"
         orelse low = "urn:ogc:def:crs:ogc:1.3:crs84"
         orelse low = "http://www.opengis.net/def/crs/ogc/1.3/crs84"
         orelse low = "https://www.opengis.net/def/crs/ogc/1.3/crs84" then
        {crs = SOME Crs.crs84, srid = SOME 4326, swapAxes = false}
      else
        let
          val epsgPrefixes = [
            "urn:ogc:def:crs:epsg:",
            "urn:x-ogc:def:crs:epsg:",
            "http://www.opengis.net/def/crs/epsg/0/",
            "https://www.opengis.net/def/crs/epsg/0/",
            "http://www.opengis.net/gml/srs/epsg.xml#",
            "https://www.opengis.net/gml/srs/epsg.xml#",
            "epsg:"
          ]
          fun extractCode rest =
            (* For versioned URNs like "6.9:4326" or ":4326", take the segment after the last ':' *)
            let
              val parts = String.fields (fn c => c = #":") rest
            in
              case List.rev parts of
                last :: _ => parseIntCode last
              | [] => NONE
            end
        in
          case suffixAfter (epsgPrefixes, s) of
            SOME rest =>
              (case extractCode rest of
                 SOME code =>
                   let
                     val crsOpt = SOME (Crs.fromEpsg code) handle E.GisError _ => NONE
                     val swap =
                       case crsOpt of
                         SOME c => Crs.isLatLonOrder (Crs.axisOrder c)
                       | NONE => false
                   in
                     {crs = crsOpt, srid = SOME code, swapAxes = swap}
                   end
               | NONE => {crs = NONE, srid = NONE, swapAxes = false})
          | NONE => {crs = NONE, srid = NONE, swapAxes = false}
        end
    end

  fun formatSrsName fmt srid =
    case fmt of
      UrnOgc => "urn:ogc:def:crs:EPSG::" ^ Int.toString srid
    | HttpOgc => "http://www.opengis.net/def/crs/EPSG/0/" ^ Int.toString srid
    | ShortEpsg => "EPSG:" ^ Int.toString srid

  fun shouldSwapForSrid (axisOrder : axis_order_mode, sridOpt : int option) : bool =
    case (axisOrder, sridOpt) of
      (ForceLonLat, _) => false
    | (AuthorityOrder, NONE) => false
    | (AuthorityOrder, SOME code) =>
        let
          val crsOpt = SOME (Crs.fromEpsg code) handle E.GisError _ => NONE
        in
          case crsOpt of
            SOME c => Crs.isLatLonOrder (Crs.axisOrder c)
          | NONE => false
        end

  (* ---- XML helpers ---- *)

  fun localName (elem : Xml.element) : string = #localName (#name elem)

  fun findChildLocal (elem : Xml.element, name : string) : Xml.element option =
    List.find (fn c => localName c = name) (Xml.childElements elem)

  fun findChildrenLocal (elem : Xml.element, name : string) : Xml.element list =
    List.filter (fn c => localName c = name) (Xml.childElements elem)

  fun getAttrLocal (elem : Xml.element, name : string) : string option =
    case Xml.attrVal (elem, name) of
      SOME v => SOME v
    | NONE =>
        Option.map #value
          (List.find (fn a : Xml.attribute => #localName (#name a) = name) (#attributes elem))

  type parse_ctx = {
    limits : L.limits,
    axisOrder : axis_order_mode,
    arcSegments : int,
    arcTolerance : real option,
    srid : int option,
    swapAxes : bool,
    dim : int,
    coordCount : int ref,
    ringCount : int ref,
    partCount : int ref
  }

  fun refineCtx (ctx : parse_ctx, elem : Xml.element) : parse_ctx =
    let
      val (srid', swap') =
        case getAttrLocal (elem, "srsName") of
          NONE => (#srid ctx, #swapAxes ctx)
        | SOME s =>
            let
              val info = parseSrsName s
              val sw =
                case #axisOrder ctx of
                  ForceLonLat => false
                | AuthorityOrder => #swapAxes info
            in
              (#srid info, sw)
            end
      val dim' =
        case getAttrLocal (elem, "srsDimension") of
          NONE => #dim ctx
        | SOME dStr =>
            let
              val d = parsePosIntStrict ("srsDimension", dStr)
            in
              if d = 2 orelse d = 3 orelse d = 4 then d
              else failFmtDet ("unsupported GML srsDimension", dStr)
            end
    in
      {limits = #limits ctx,
       axisOrder = #axisOrder ctx,
       arcSegments = #arcSegments ctx,
       arcTolerance = #arcTolerance ctx,
       srid = srid',
       swapAxes = swap',
       dim = dim',
       coordCount = #coordCount ctx,
       ringCount = #ringCount ctx,
       partCount = #partCount ctx}
    end

  fun mkCoord (swapAxes : bool, dim : int, xs : real list) : G.coord =
    case xs of
      [a, b] =>
        if swapAxes then G.xy (b, a) else G.xy (a, b)
    | [a, b, z] =>
        if swapAxes then G.xyz (b, a, z) else G.xyz (a, b, z)
    | [a, b, z, m] =>
        if swapAxes then G.xyzm (b, a, z, m) else G.xyzm (a, b, z, m)
    | _ => failFmtDet ("invalid coordinate tuple length", Int.toString (List.length xs) ^ " for dim " ^ Int.toString dim)

  fun bumpCoords (ctx : parse_ctx, n : int) =
    let
      val next = !(#coordCount ctx) + n
    in
      L.checkCoords (#limits ctx, next);
      #coordCount ctx := next
    end

  fun bumpRings (ctx : parse_ctx) =
    let
      val next = !(#ringCount ctx) + 1
    in
      L.checkRings (#limits ctx, next);
      #ringCount ctx := next
    end

  fun bumpParts (ctx : parse_ctx) =
    let
      val next = !(#partCount ctx) + 1
    in
      L.checkParts (#limits ctx, next);
      #partCount ctx := next
    end

  fun parsePosElem (ctx : parse_ctx, elem : Xml.element) : G.coord =
    let
      val ctx' = refineCtx (ctx, elem)
      val toks = String.tokens Ascii.isSpace (Xml.textContent elem)
      val nums = List.map (fn t => parseRealStrict ("pos", t)) toks
      val n = List.length nums
      val () =
        if n <> 2 andalso n <> 3 andalso n <> 4 then
          failFmtDet ("invalid <gml:pos> coordinate count", Int.toString n)
        else ()
    in
      bumpCoords (ctx', 1);
      mkCoord (#swapAxes ctx', n, nums)
    end

  fun parsePosListElem (ctx : parse_ctx, elem : Xml.element) : G.coord vector =
    let
      val ctx' = refineCtx (ctx, elem)
      val d = #dim ctx'
      val toks = String.tokens Ascii.isSpace (Xml.textContent elem)
      val total = List.length toks
    in
      if total mod d <> 0 then
        failFmtDet ("<gml:posList> value count is not a multiple of srsDimension",
          Int.toString total ^ " / " ^ Int.toString d)
      else
        let
          val count = total div d
          val () = bumpCoords (ctx', count)
          fun group ([], acc) = List.rev acc
            | group (xs, acc) =
                let
                  val tuple = List.take (xs, d)
                  val rest = List.drop (xs, d)
                  val nums = List.map (fn t => parseRealStrict ("posList", t)) tuple
                in
                  group (rest, mkCoord (#swapAxes ctx', d, nums) :: acc)
                end
        in
          Vector.fromList (group (toks, []))
        end
    end

  fun splitOnStr (sep : string, s : string) : string list =
    if String.size sep = 0 then [s]
    else if String.size sep = 1 then
      let val ch = String.sub (sep, 0)
      in String.fields (fn c => c = ch) s end
    else
      let
        val slen = String.size s
        val seplen = String.size sep
        fun loop (start, i, acc) =
          if i + seplen > slen then
            List.rev (String.extract (s, start, NONE) :: acc)
          else if String.substring (s, i, seplen) = sep then
            loop (i + seplen, i + seplen, String.substring (s, start, i - start) :: acc)
          else
            loop (start, i + 1, acc)
      in
        loop (0, 0, [])
      end

  fun parseCoordinatesElem (ctx : parse_ctx, elem : Xml.element) : G.coord vector =
    let
      val ctx' = refineCtx (ctx, elem)
      val cs = Option.getOpt (getAttrLocal (elem, "cs"), ",")
      val ts = Option.getOpt (getAttrLocal (elem, "ts"), " ")
      val dec = Option.getOpt (getAttrLocal (elem, "decimal"), ".")
      val raw = Ascii.trim (Xml.textContent elem)
      val tuples =
        if String.size raw = 0 then []
        else if ts = " " then String.tokens Ascii.isSpace raw
        else List.filter (fn s => String.size (Ascii.trim s) > 0) (splitOnStr (ts, raw))
      fun fixDecimal s =
        if dec = "." orelse String.size dec <> 1 then s
        else
          let val dc = String.sub (dec, 0)
          in CharVector.map (fn c => if c = dc then #"." else c) s end
      fun parseTuple tok =
        let
          val parts = List.map (fn p => parseRealStrict ("coordinates", fixDecimal p))
            (splitOnStr (cs, Ascii.trim tok))
          val () = bumpCoords (ctx', 1)
        in
          mkCoord (#swapAxes ctx', List.length parts, parts)
        end
    in
      Vector.fromList (List.map parseTuple tuples)
    end

  fun parseCoordSeq (ctx : parse_ctx, elem : Xml.element) : G.coord vector =
    case findChildLocal (elem, "posList") of
      SOME pl => parsePosListElem (ctx, pl)
    | NONE =>
        (case findChildLocal (elem, "coordinates") of
           SOME cs => parseCoordinatesElem (ctx, cs)
         | NONE =>
             let
               val poss = findChildrenLocal (elem, "pos")
             in
               if not (null poss) then
                 Vector.fromList (List.map (fn p => parsePosElem (ctx, p)) poss)
               else
                 let
                   val ptProps = findChildrenLocal (elem, "pointProperty")
                   fun fromPtProp pp =
                     case findChildLocal (pp, "Point") of
                       SOME pt =>
                         (case findChildLocal (pt, "pos") of
                            SOME p => parsePosElem (ctx, p)
                          | NONE => failFmt "GML <pointProperty>/<Point> missing <pos>")
                     | NONE => failFmt "GML <pointProperty> missing <Point>"
                 in
                   if not (null ptProps) then
                     Vector.fromList (List.map fromPtProp ptProps)
                   else
                     Vector.fromList []
                 end
             end)

  fun appendLineCoords (acc : G.coord list, v : G.coord vector) : G.coord list =
    let
      val n = Vector.length v
      fun skipDup (0, a) = a
        | skipDup (_, a) = a
      val startIdx =
        case acc of
          [] => 0
        | last :: _ =>
            if n > 0 andalso G.coordApproxEqual 1.0e~12 (last, Vector.sub (v, 0)) then 1 else 0
      fun loop (i, a) =
        if i >= n then a
        else loop (i + 1, Vector.sub (v, i) :: a)
    in
      skipDup (startIdx, loop (startIdx, acc))
    end

  fun parseCurveSegment (ctx : parse_ctx, seg : Xml.element) : G.coord vector =
    let
      val ctx' = refineCtx (ctx, seg)
      val tag = localName seg
      val pts = parseCoordSeq (ctx', seg)
    in
      case tag of
        "LineStringSegment" => pts
      | "ArcString" =>
          let
            val n = Vector.length pts
          in
            if n < 3 orelse n mod 2 = 0 then
              failFmt "GML <ArcString> requires 2*k + 1 points (k >= 1)"
            else
              let
                fun step (i, acc) =
                  if i + 2 >= n then Vector.fromList (List.rev acc)
                  else
                    let
                      val arcPts = G.linearizeArc {
                        p0 = Vector.sub (pts, i),
                        p1 = Vector.sub (pts, i + 1),
                        p2 = Vector.sub (pts, i + 2),
                        segmentsPerQuadrant = #arcSegments ctx',
                        tolerance = #arcTolerance ctx'
                      }
                      val () = bumpCoords (ctx', Vector.length arcPts)
                    in
                      step (i + 2, appendLineCoords (acc, arcPts))
                    end
              in
                step (0, [])
              end
          end
      | "Arc" =>
          if Vector.length pts <> 3 then
            failFmt "GML <Arc> requires exactly 3 points"
          else
            let
              val arcPts = G.linearizeArc {
                p0 = Vector.sub (pts, 0),
                p1 = Vector.sub (pts, 1),
                p2 = Vector.sub (pts, 2),
                segmentsPerQuadrant = #arcSegments ctx',
                tolerance = #arcTolerance ctx'
              }
              val () = bumpCoords (ctx', Vector.length arcPts)
            in
              arcPts
            end
      | "Circle" =>
          if Vector.length pts <> 3 then
            failFmt "GML <Circle> requires exactly 3 points"
          else
            let
              val p0 = Vector.sub (pts, 0)
              val p1 = Vector.sub (pts, 1)
              val p2 = Vector.sub (pts, 2)
              val arc1 = G.linearizeArc {
                p0 = p0, p1 = p1, p2 = p2,
                segmentsPerQuadrant = #arcSegments ctx',
                tolerance = #arcTolerance ctx'
              }
              val dx1 = #x p1 - #x p0 val dy1 = #y p1 - #y p0
              val dx2 = #x p2 - #x p0 val dy2 = #y p2 - #y p0
              val d = 2.0 * (dx1 * dy2 - dy1 * dx2)
              val out =
                if Real.abs d <= 1.0e~12 then arc1
                else
                  let
                    val a2 = dx1 * dx1 + dy1 * dy1
                    val b2 = dx2 * dx2 + dy2 * dy2
                    val ux = (dy2 * a2 - dy1 * b2) / d
                    val uy = (dx1 * b2 - dx2 * a2) / d
                    val r = Math.sqrt (ux * ux + uy * uy)
                    val center = G.xy (#x p0 + ux, #y p0 + uy)
                    val segs = 4 * #arcSegments ctx'
                    val () = L.checkCoords (#limits ctx', !(#coordCount ctx') + segs + 1)
                  in
                    G.linearizeCircle {center = center, radius = r, segments = segs}
                  end
              val () = bumpCoords (ctx', Vector.length out)
            in
              out
            end
      | _ => failFmtDet ("unsupported GML curve segment", tag)
    end

  fun parseLinearRing (ctx : parse_ctx, elem : Xml.element) : G.coord vector =
    let
      val () = bumpRings ctx
      val ringEl =
        case findChildLocal (elem, "LinearRing") of
          SOME r => r
        | NONE =>
            (case findChildLocal (elem, "Ring") of
               SOME r => r
             | NONE => failFmt "GML polygon boundary missing <LinearRing>")
      val ctx' = refineCtx (ctx, ringEl)
    in
      case localName ringEl of
        "LinearRing" => parseCoordSeq (ctx', ringEl)
      | _ =>
          let
            val curveMembers = findChildrenLocal (ringEl, "curveMember")
            fun fromMember cm =
              case Xml.childElements cm of
                [c] =>
                  (case findChildLocal (c, "segments") of
                     SOME segs =>
                       Vector.fromList (List.rev (List.foldl (fn (s, a) =>
                         appendLineCoords (a, parseCurveSegment (ctx', s))) [] (Xml.childElements segs)))
                   | NONE => parseCoordSeq (ctx', c))
              | _ => failFmt "GML <Ring>/<curveMember> missing curve"
            val coordsRev =
              List.foldl (fn (cm, a) => appendLineCoords (a, fromMember cm)) [] curveMembers
          in
            Vector.fromList (List.rev coordsRev)
          end
    end

  fun parsePolygonElem (ctx : parse_ctx, elem : Xml.element) : {exterior : G.coord vector, holes : G.coord vector vector} =
    let
      val extEl =
        case findChildLocal (elem, "exterior") of
          SOME e => e
        | NONE =>
            (case findChildLocal (elem, "outerBoundaryIs") of
               SOME e => e
             | NONE => failFmt "GML Polygon/PolygonPatch missing <exterior>")
      val exterior = parseLinearRing (ctx, extEl)
      val intEls = findChildrenLocal (elem, "interior") @ findChildrenLocal (elem, "innerBoundaryIs")
      val holes = Vector.fromList (List.map (fn ie => parseLinearRing (ctx, ie)) intEls)
    in
      {exterior = exterior, holes = holes}
    end

  fun inferGeomDim (g : G.geom) : G.dim =
    let
      val t0 = G.make NONE G.XY g
      val pts = G.toPoints t0
    in
      Vector.foldl (fn (c, acc) =>
        case (G.hasZ acc orelse G.hasZ (G.coordDim c),
              G.hasM acc orelse G.hasM (G.coordDim c)) of
          (false, false) => G.XY
        | (true, false) => G.XYZ
        | (false, true) => G.XYM
        | (true, true) => G.XYZM) G.XY pts
    end

  val gmlGeomTags = [
    "Point", "LineString", "Curve", "Polygon", "Surface",
    "MultiPoint", "MultiLineString", "MultiCurve",
    "MultiPolygon", "MultiSurface", "MultiGeometry"
  ]

  fun isGeomTag tag = List.exists (fn t => t = tag) gmlGeomTags

  fun parseGeomElem (ctx : parse_ctx, depth : int) (elem : Xml.element) : G.t =
    let
      val () = L.checkDepth (#limits ctx, depth)
      val () = bumpParts ctx
      val ctx' = refineCtx (ctx, elem)
      val tag = localName elem
      fun wrap payload = G.make (#srid ctx') (inferGeomDim payload) payload
      fun memberElements (singleTag, multiTag) =
        let
          val singles = List.mapPartial (fn m =>
            case Xml.childElements m of
              c :: _ => SOME c
            | [] => failFmtDet ("empty GML member element", singleTag))
            (findChildrenLocal (elem, singleTag))
          val multis =
            List.concat (List.map Xml.childElements (findChildrenLocal (elem, multiTag)))
        in
          singles @ multis
        end
    in
      case tag of
        "Point" =>
          (case findChildLocal (elem, "pos") of
             SOME p => wrap (G.Point (SOME (parsePosElem (ctx', p))))
           | NONE =>
               (case findChildLocal (elem, "coordinates") of
                  SOME cs =>
                    let val v = parseCoordinatesElem (ctx', cs)
                    in
                      if Vector.length v = 0 then wrap (G.Point NONE)
                      else if Vector.length v = 1 then wrap (G.Point (SOME (Vector.sub (v, 0))))
                      else failFmt "GML <Point> has multiple coordinates"
                    end
                | NONE => wrap (G.Point NONE)))
      | "LineString" =>
          wrap (G.LineString (parseCoordSeq (ctx', elem)))
      | "Curve" =>
          let
            val segsEl =
              case findChildLocal (elem, "segments") of
                SOME s => s
              | NONE => failFmt "GML <Curve> missing <segments>"
            val coordsRev =
              List.foldl (fn (seg, acc) => appendLineCoords (acc, parseCurveSegment (ctx', seg)))
                [] (Xml.childElements segsEl)
          in
            wrap (G.LineString (Vector.fromList (List.rev coordsRev)))
          end
      | "Polygon" =>
          if isSome (findChildLocal (elem, "exterior")) orelse isSome (findChildLocal (elem, "outerBoundaryIs")) then
            wrap (G.Polygon (SOME (parsePolygonElem (ctx', elem))))
          else
            wrap (G.Polygon NONE)
      | "Surface" =>
          let
            val patchesEl =
              case findChildLocal (elem, "patches") of
                SOME p => p
              | NONE => failFmt "GML <Surface> missing <patches>"
            val patchEls = findChildrenLocal (patchesEl, "PolygonPatch")
            val polys = Vector.fromList (List.map (fn p => parsePolygonElem (ctx', p)) patchEls)
          in
            if Vector.length polys = 1 then
              wrap (G.Polygon (SOME (Vector.sub (polys, 0))))
            else
              wrap (G.MultiPolygon polys)
          end
      | "MultiPoint" =>
          let
            val kids = memberElements ("pointMember", "pointMembers")
            val pts = List.mapPartial (fn c =>
              case #geom (parseGeomElem (ctx', depth + 1) c) of
                G.Point p => p
              | _ => failFmt "GML <MultiPoint> member is not a Point") kids
          in
            wrap (G.MultiPoint (Vector.fromList pts))
          end
      | "MultiLineString" =>
          let
            val kids = memberElements ("lineStringMember", "lineStringMembers")
            val lines = List.map (fn c =>
              case #geom (parseGeomElem (ctx', depth + 1) c) of
                G.LineString cs => cs
              | _ => failFmt "GML <MultiLineString> member is not a LineString") kids
          in
            wrap (G.MultiLineString (Vector.fromList lines))
          end
      | "MultiCurve" =>
          let
            val kids =
              memberElements ("curveMember", "curveMembers")
              @ memberElements ("lineStringMember", "lineStringMembers")
            val lines = List.map (fn c =>
              case #geom (parseGeomElem (ctx', depth + 1) c) of
                G.LineString cs => cs
              | _ => failFmt "GML <MultiCurve> member is not a Curve/LineString") kids
          in
            wrap (G.MultiLineString (Vector.fromList lines))
          end
      | "MultiPolygon" =>
          let
            val kids = memberElements ("polygonMember", "polygonMembers")
            val polys = List.mapPartial (fn c =>
              case #geom (parseGeomElem (ctx', depth + 1) c) of
                G.Polygon p => p
              | _ => failFmt "GML <MultiPolygon> member is not a Polygon") kids
          in
            wrap (G.MultiPolygon (Vector.fromList polys))
          end
      | "MultiSurface" =>
          let
            val kids =
              memberElements ("surfaceMember", "surfaceMembers")
              @ memberElements ("polygonMember", "polygonMembers")
            fun extractPolys (c, acc) =
              case #geom (parseGeomElem (ctx', depth + 1) c) of
                G.Polygon NONE => acc
              | G.Polygon (SOME p) => p :: acc
              | G.MultiPolygon ps => Vector.foldl (op ::) acc ps
              | _ => failFmt "GML <MultiSurface> member is not a Surface/Polygon"
            val polys = List.rev (List.foldl extractPolys [] kids)
          in
            wrap (G.MultiPolygon (Vector.fromList polys))
          end
      | "MultiGeometry" =>
          let
            val kids = memberElements ("geometryMember", "geometryMembers")
            val geoms = List.map (fn c => parseGeomElem (ctx', depth + 1) c) kids
          in
            wrap (G.GeometryCollection (Vector.map #geom (Vector.fromList geoms)))
          end
      | _ => failFmtDet ("unsupported GML geometry element", tag)
    end

  fun mkInitialCtx (opts : parse_options) : parse_ctx =
    let
      val segs = #arcSegments opts
      val () =
        if segs < 1 then E.fail (E.InvalidConfig, "GML arcSegments must be >= 1")
        else ()
    in
      {limits = #limits opts,
       axisOrder = #axisOrder opts,
       arcSegments = segs,
       arcTolerance = #arcTolerance opts,
       srid = NONE,
       swapAxes = false,
       dim = 2,
       coordCount = ref 0,
       ringCount = ref 0,
       partCount = ref 0}
    end

  fun geomFromXmlElem (opts : parse_options) (elem : Xml.element) : G.t =
    let
      val () = L.validate (#limits opts)
    in
      parseGeomElem (mkInitialCtx opts, 1) elem
    end

  fun parseGeomWith (opts : parse_options) (s : string) : G.t =
    let
      val lim = #limits opts
      val () = L.validate lim
      val () = L.checkInputBytes (lim, IntInf.fromInt (String.size s))
      val cfg = xmlConfigFor lim
      val doc = Xml.parseWith cfg s handle ex => mapXmlExn ex
    in
      geomFromXmlElem opts (#root doc)
    end

  fun parseGeom s = parseGeomWith defaultParseOptions s

  (* ---- FeatureCollection parsing ---- *)

  fun parseEnvelope (ctx : parse_ctx, envEl : Xml.element) : G.bbox * int option =
    let
      val ctx' = refineCtx (ctx, envEl)
      val lowerEl =
        case findChildLocal (envEl, "lowerCorner") of
          SOME e => e
        | NONE => failFmt "GML <Envelope> missing <lowerCorner>"
      val upperEl =
        case findChildLocal (envEl, "upperCorner") of
          SOME e => e
        | NONE => failFmt "GML <Envelope> missing <upperCorner>"
      val lo = parsePosElem (ctx', lowerEl)
      val hi = parsePosElem (ctx', upperEl)
    in
      ({minX = Real.min (#x lo, #x hi),
        minY = Real.min (#y lo, #y hi),
        maxX = Real.max (#x lo, #x hi),
        maxY = Real.max (#y lo, #y hi)},
       #srid ctx')
    end

  fun parseFeatureElem (ctx : parse_ctx) (featEl : Xml.element) : G.feature =
    let
      val () = bumpParts ctx
      val ctx' = refineCtx (ctx, featEl)
      val fid = getAttrLocal (featEl, "id")
      fun inspectChild (c : Xml.element, (geomOpt, propsRev)) =
        let
          val cname = localName c
        in
          if cname = "boundedBy" then
            (geomOpt, propsRev)
          else
            case Xml.childElements c of
              [sub] =>
                if isGeomTag (localName sub) andalso not (isSome geomOpt) then
                  (SOME (parseGeomElem (ctx', 1) sub), propsRev)
                else
                  (geomOpt, (cname, Xml.textContent c) :: propsRev)
            | [] => (geomOpt, (cname, Xml.textContent c) :: propsRev)
            | _ => (geomOpt, (cname, Xml.textContent c) :: propsRev)
        end
      val (geomOpt, propsRev) = List.foldl inspectChild (NONE, []) (Xml.childElements featEl)
    in
      {id = fid,
       geometry = geomOpt,
       props = List.rev propsRev}
    end

  fun parseFeatureCollectionWith (opts : parse_options) (s : string) : feature_collection =
    let
      val lim = #limits opts
      val () = L.validate lim
      val () = L.checkInputBytes (lim, IntInf.fromInt (String.size s))
      val cfg = xmlConfigFor lim
      val doc = Xml.parseWith cfg s handle ex => mapXmlExn ex
      val root = #root doc
      val rName = localName root
      val () =
        if rName = "FeatureCollection" then ()
        else failFmtDet ("expected <FeatureCollection> root element", rName)
      val ctx0 = refineCtx (mkInitialCtx opts, root)
      val fcId = getAttrLocal (root, "id")
      val (boundsOpt, envSrid) =
        case findChildLocal (root, "boundedBy") of
          NONE => (NONE, NONE)
        | SOME bEl =>
            (case findChildLocal (bEl, "Envelope") of
               NONE => (NONE, NONE)
             | SOME env =>
                 let val (bb, sr) = parseEnvelope (ctx0, env)
                 in (SOME bb, sr) end)
      val featEls =
        let
          val m1 = List.mapPartial (fn m =>
            case Xml.childElements m of
              c :: _ => SOME c
            | [] => NONE) (findChildrenLocal (root, "featureMember") @ findChildrenLocal (root, "member"))
          val m2 = List.concat (List.map Xml.childElements (findChildrenLocal (root, "featureMembers")))
        in
          m1 @ m2
        end
      val features = List.map (parseFeatureElem ctx0) featEls
      val srid =
        case #srid ctx0 of
          SOME sr => SOME sr
        | NONE =>
            (case envSrid of
               SOME sr => SOME sr
             | NONE =>
                 (case List.mapPartial #geometry features of
                    g :: _ => #srid g
                  | [] => NONE))
    in
      {id = fcId,
       srid = srid,
       bounds = boundsOpt,
       features = features}
    end

  fun parseFeatureCollection s = parseFeatureCollectionWith defaultParseOptions s

  fun parseFileWith (opts : parse_options) (path : string) : feature_collection =
    let
      val lim = #limits opts
      val () = L.validate lim
      val text = FileIo.readTextBounded (#maxInputBytes lim, path)
        handle FileIo.FileTooLarge _ => E.fail (E.LimitExceeded, "GML file exceeds maxInputBytes")
    in
      parseFeatureCollectionWith opts text
    end

  fun parseFile path = parseFileWith defaultParseOptions path

  (* ---- XML serialization ---- *)

  fun mkGmlNs () = XmlBuild.ns {prefix = SOME "gml", uri = gml32Ns}
  fun mkSfNs () = XmlBuild.ns {prefix = SOME "sf", uri = sfNs}

  fun formatCoordTuple (swapAxes : bool, d : G.dim, c : G.coord) : string =
    let
      val () =
        if not (G.isFiniteCoord c) then failFmt "non-finite coordinate in GML output"
        else ()
      val (a, b) = if swapAxes then (#y c, #x c) else (#x c, #y c)
      val base = fmtReal a ^ " " ^ fmtReal b
    in
      case (G.hasZ d, G.hasM d) of
        (false, false) => base
      | (true, false) => base ^ " " ^ fmtReal (Option.getOpt (#z c, 0.0))
      | (false, true) => base ^ " " ^ fmtReal (Option.getOpt (#m c, 0.0))
      | (true, true) =>
          base ^ " " ^ fmtReal (Option.getOpt (#z c, 0.0)) ^ " " ^ fmtReal (Option.getOpt (#m c, 0.0))
    end

  fun formatPosList (swapAxes : bool, d : G.dim, cs : G.coord vector) : string =
    String.concatWith " " (Vector.foldr (fn (c, acc) => formatCoordTuple (swapAxes, d, c) :: acc) [] cs)

  fun nextGmlId (prefix : string, counter : int ref) : string =
    let
      val n = !counter + 1
      val () = counter := n
    in
      prefix ^ "." ^ Int.toString n
    end

  fun buildRing gml (swapAxes : bool, d : G.dim, cs : G.coord vector) : Xml.node =
    #node gml "LinearRing" []
      [#node gml "posList"
         [XmlBuild.attr ("srsDimension", Int.toString (G.dimComponents d))]
         [XmlBuild.txt (formatPosList (swapAxes, d, cs))]]

  fun buildGeomElem (opts : write_options) (emitNsDecl : bool, idCounter : int ref)
                    (parentSrid : int option) (g : G.t) : Xml.element =
    let
      val gml = mkGmlNs ()
      val sridOpt = case #srid g of SOME s => SOME s | NONE => parentSrid
      val swapAxes = shouldSwapForSrid (#axisOrder opts, sridOpt)
      val dim = #dim g
      val dimAttr = XmlBuild.attr ("srsDimension", Int.toString (G.dimComponents dim))
      val srsAttrs =
        case #srid g of
          SOME s => [XmlBuild.attr ("srsName", formatSrsName (#srsFormat opts) s)]
        | NONE =>
            if emitNsDecl then
              (case parentSrid of
                 SOME s => [XmlBuild.attr ("srsName", formatSrsName (#srsFormat opts) s)]
               | NONE => [])
            else []
      val declAttrs = if emitNsDecl then [#decl gml] else []

      fun mkGeomEl tag extraAttrs children =
        #el gml tag
          (declAttrs
           @ [#attr gml ("id", nextGmlId (#idPrefix opts, idCounter))]
           @ srsAttrs
           @ extraAttrs)
          children

      fun buildPoly {exterior, holes} =
        let
          val extNode = #node gml "exterior" [] [buildRing gml (swapAxes, dim, exterior)]
          val intNodes =
            Vector.foldr (fn (h, acc) => #node gml "interior" [] [buildRing gml (swapAxes, dim, h)] :: acc)
              [] holes
        in
          extNode :: intNodes
        end
    in
      case #geom g of
        G.Point NONE => mkGeomEl "Point" [] []
      | G.Point (SOME c) =>
          mkGeomEl "Point" []
            [#node gml "pos" [dimAttr] [XmlBuild.txt (formatCoordTuple (swapAxes, dim, c))]]
      | G.LineString cs =>
          mkGeomEl "LineString" []
            (if Vector.length cs = 0 then []
             else [#node gml "posList" [dimAttr] [XmlBuild.txt (formatPosList (swapAxes, dim, cs))]])
      | G.Polygon NONE => mkGeomEl "Polygon" [] []
      | G.Polygon (SOME p) => mkGeomEl "Polygon" [] (buildPoly p)
      | G.MultiPoint cs =>
          let
            val members =
              Vector.foldr (fn (c, acc) =>
                let
                  val pt = buildGeomElem opts (false, idCounter) sridOpt (G.make NONE dim (G.Point (SOME c)))
                in
                  #node gml "pointMember" [] [XmlBuild.node pt] :: acc
                end) [] cs
          in
            mkGeomEl "MultiPoint" [] members
          end
      | G.MultiLineString ls =>
          let
            val members =
              Vector.foldr (fn (cs, acc) =>
                let
                  val line = buildGeomElem opts (false, idCounter) sridOpt (G.make NONE dim (G.LineString cs))
                in
                  #node gml "curveMember" [] [XmlBuild.node line] :: acc
                end) [] ls
          in
            mkGeomEl "MultiCurve" [] members
          end
      | G.MultiPolygon ps =>
          let
            val members =
              Vector.foldr (fn (p, acc) =>
                let
                  val poly = buildGeomElem opts (false, idCounter) sridOpt (G.make NONE dim (G.Polygon (SOME p)))
                in
                  #node gml "surfaceMember" [] [XmlBuild.node poly] :: acc
                end) [] ps
          in
            mkGeomEl "MultiSurface" [] members
          end
      | G.GeometryCollection gs =>
          let
            val members =
              Vector.foldr (fn (sub, acc) =>
                let
                  val subDim = inferGeomDim sub
                  val el = buildGeomElem opts (false, idCounter) sridOpt (G.make NONE subDim sub)
                in
                  #node gml "geometryMember" [] [XmlBuild.node el] :: acc
                end) [] gs
          in
            mkGeomEl "MultiGeometry" [] members
          end
    end

  fun toGeomXmlElem (opts : write_options) (g : G.t) : Xml.element =
    buildGeomElem opts (true, ref 0) (#srid g) g

  fun serializeXml (opts : write_options) (doc : Xml.document) : string =
    if #pretty opts then
      Xml.prettyWith
        {indent = 2, writeXmlDecl = #writeXmlDecl opts,
         emptyElementSyntax = true, trimIgnorableWhitespace = true}
        100 doc
    else
      Xml.write
        {writeXmlDecl = #writeXmlDecl opts,
         emptyElementSyntax = true, escapeNonAscii = false}
        doc

  fun toGeomStringWith (opts : write_options) (g : G.t) : string =
    let
      val el = toGeomXmlElem opts g
      val doc = XmlBuild.doc el
    in
      serializeXml opts doc
    end

  fun toGeomString g = toGeomStringWith defaultWriteOptions g

  fun computeCollectionBounds (fc : feature_collection) : G.bbox option =
    case #bounds fc of
      SOME b => SOME b
    | NONE =>
        List.foldl (fn (f : G.feature, acc) =>
          case #geometry f of
            NONE => acc
          | SOME g =>
              (case (acc, G.envelope g) of
                 (NONE, b) => b
               | (a, NONE) => a
               | (SOME a, SOME b) => SOME (G.bboxUnion (a, b)))) NONE (#features fc)

  fun sanitizeXmlTag (s : string) : string =
    if XmlName.isNCName s then s else "prop"

  fun toFeatureCollectionXmlDoc (opts : write_options) (fc : feature_collection) : Xml.document =
    let
      val gml = mkGmlNs ()
      val sf = mkSfNs ()
      val idCounter = ref 0
      val sridOpt = #srid fc
      val swapAxes = shouldSwapForSrid (#axisOrder opts, sridOpt)
      val srsAttrs =
        case sridOpt of
          SOME s => [XmlBuild.attr ("srsName", formatSrsName (#srsFormat opts) s)]
        | NONE => []
      val boundedByNodes =
        if not (#emitBoundedBy opts) then []
        else
          case computeCollectionBounds fc of
            NONE => []
          | SOME bb =>
              let
                val lo = formatCoordTuple (swapAxes, G.XY, G.xy (#minX bb, #minY bb))
                val hi = formatCoordTuple (swapAxes, G.XY, G.xy (#maxX bb, #maxY bb))
              in
                [#node gml "boundedBy" []
                   [#node gml "Envelope" (srsAttrs @ [XmlBuild.attr ("srsDimension", "2")])
                      [#node gml "lowerCorner" [] [XmlBuild.txt lo],
                       #node gml "upperCorner" [] [XmlBuild.txt hi]]]]
              end
      fun buildMember (f : G.feature) : Xml.node =
        let
          val fid =
            case #id f of
              SOME i => i
            | NONE => nextGmlId (#idPrefix opts ^ ".feat", idCounter)
          val geomNodes =
            case #geometry f of
              NONE => []
            | SOME g =>
                let
                  val gSrid = case #srid g of SOME _ => #srid g | NONE => sridOpt
                  val g' = G.withSrid gSrid g
                  val gel = buildGeomElem opts (false, idCounter) sridOpt g'
                in
                  [#node sf "geometry" [] [XmlBuild.node gel]]
                end
          val propNodes =
            List.map (fn (k, v) =>
              #node sf (sanitizeXmlTag k) [] [XmlBuild.txt v]) (#props f)
          val featEl =
            #el sf "Feature" [#attr gml ("id", fid)] (geomNodes @ propNodes)
        in
          #node gml "featureMember" [] [XmlBuild.node featEl]
        end
      val fcId = Option.getOpt (#id fc, "fc.1")
      val root =
        #el gml "FeatureCollection"
          [#decl gml, #decl sf, #attr gml ("id", fcId)]
          (boundedByNodes @ List.map buildMember (#features fc))
    in
      XmlBuild.docWith
        {version = XmlName.V1_0,
         standalone = NONE,
         prolog = [],
         doctype = NONE,
         epilog = []}
        root
    end

  fun toFeatureCollectionStringWith (opts : write_options) (fc : feature_collection) : string =
    serializeXml opts (toFeatureCollectionXmlDoc opts fc)

  fun toFeatureCollectionString fc = toFeatureCollectionStringWith defaultWriteOptions fc

  fun writeFileWith opts path fc = FileIo.writeTextAtomic (path, toFeatureCollectionStringWith opts fc)
  fun writeFile path fc = writeFileWith defaultWriteOptions path fc
end
