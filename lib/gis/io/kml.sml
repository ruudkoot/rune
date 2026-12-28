(* OGC KML 2.2 and compressed KMZ reader, writer, and GeoGeom converter (docs/plans/lib/gis.md, M10).

   Implements: KML *)
structure Kml :> KML =
struct
  structure G = GeoGeom
  structure E = GisError
  structure L = GisLimits

  type style_line = {
    color : string option,
    width : real option
  }

  type style_poly = {
    color : string option,
    fill : bool option,
    outline : bool option
  }

  type style_icon = {
    color : string option,
    scale : real option,
    href : string option
  }

  type style = {
    id : string option,
    lineStyle : style_line option,
    polyStyle : style_poly option,
    iconStyle : style_icon option
  }

  type style_map = {
    id : string option,
    normalUrl : string option,
    highlightUrl : string option
  }

  datatype altitude_mode =
      ClampToGround
    | RelativeToGround
    | Absolute
    | ClampToSeaFloor
    | RelativeToSeaFloor

  datatype kml_geom =
      KmlPoint of {
        coord : G.coord,
        extrude : bool,
        altitudeMode : altitude_mode option
      }
    | KmlLineString of {
        coords : G.coord vector,
        extrude : bool,
        tessellate : bool,
        altitudeMode : altitude_mode option
      }
    | KmlPolygon of {
        outer : G.coord vector,
        inner : G.coord vector vector,
        extrude : bool,
        tessellate : bool,
        altitudeMode : altitude_mode option
      }
    | KmlMultiGeometry of kml_geom list

  type simple_data = {
    name : string,
    value : string
  }

  type data_entry = {
    name : string,
    displayName : string option,
    value : string
  }

  type extended_data = {
    data : data_entry list,
    schemaData : (string * simple_data list) list
  }

  type placemark = {
    id : string option,
    name : string option,
    description : string option,
    visibility : bool option,
    styleUrl : string option,
    inlineStyle : style option,
    extendedData : extended_data option,
    geometry : kml_geom option
  }

  datatype feature =
      Placemark of placemark
    | Folder of {
        id : string option,
        name : string option,
        description : string option,
        visibility : bool option,
        openFolder : bool option,
        styles : style list,
        styleMaps : style_map list,
        features : feature list
      }
    | Document of {
        id : string option,
        name : string option,
        description : string option,
        styles : style list,
        styleMaps : style_map list,
        features : feature list
      }

  type t = {
    styles : style list,
    styleMaps : style_map list,
    features : feature list
  }

  type parse_options = {
    limits : L.limits
  }

  type write_options = {
    pretty : bool,
    writeXmlDecl : bool
  }

  val defaultParseOptions : parse_options = {
    limits = L.defaults
  }

  val defaultWriteOptions : write_options = {
    pretty = false,
    writeXmlDecl = true
  }

  val empty : t = {
    styles = [],
    styleMaps = [],
    features = []
  }

  val kmlNs = "http://www.opengis.net/kml/2.2"

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)

  (* ---- Numeric formatting and parsing ---- *)

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      failFmt "non-finite floating-point value in KML"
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

  fun validateLonLat (lon, lat) =
    if not (Real.isFinite lon) orelse not (Real.isFinite lat) then
      failFmt "non-finite KML coordinate"
    else if lat < ~90.0 orelse lat > 90.0 then
      failFmtDet ("KML latitude out of [-90, 90]", fmtReal lat)
    else if lon < ~180.0 orelse lon > 180.0 then
      failFmtDet ("KML longitude out of [-180, 180]", fmtReal lon)
    else ()

  fun parseBoolOpt (sOpt : string option) : bool option =
    case sOpt of
      NONE => NONE
    | SOME raw =>
        let
          val s = Ascii.toLower (Ascii.trim raw)
        in
          if s = "1" orelse s = "true" then SOME true
          else if s = "0" orelse s = "false" then SOME false
          else failFmtDet ("invalid KML boolean literal", raw)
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
           XmlPos.Limit => E.fail (E.LimitExceeded, "KML XML limit exceeded: " ^ message)
         | _ => failFmtDet ("malformed KML XML", message))
    | mapXmlExn ex = raise ex

  (* ---- XML tree helpers ---- *)

  fun localName (elem : Xml.element) : string = #localName (#name elem)

  fun findChildLocal (elem : Xml.element, name : string) : Xml.element option =
    List.find (fn c => localName c = name) (Xml.childElements elem)

  fun findChildrenLocal (elem : Xml.element, name : string) : Xml.element list =
    List.filter (fn c => localName c = name) (Xml.childElements elem)

  fun childTextOpt (elem : Xml.element, name : string) : string option =
    case findChildLocal (elem, name) of
      NONE => NONE
    | SOME c => SOME (Xml.textContent c)

  fun childRealOpt (elem : Xml.element, name : string) : real option =
    case childTextOpt (elem, name) of
      NONE => NONE
    | SOME s => SOME (parseRealStrict (name, s))

  fun childBoolOpt (elem : Xml.element, name : string) : bool option =
    parseBoolOpt (childTextOpt (elem, name))

  fun parseAltitudeMode (elem : Xml.element) : altitude_mode option =
    case childTextOpt (elem, "altitudeMode") of
      NONE => NONE
    | SOME raw =>
        (case Ascii.trim raw of
           "clampToGround" => SOME ClampToGround
         | "relativeToGround" => SOME RelativeToGround
         | "absolute" => SOME Absolute
         | "clampToSeaFloor" => SOME ClampToSeaFloor
         | "relativeToSeaFloor" => SOME RelativeToSeaFloor
         | other => failFmtDet ("unsupported KML altitudeMode", other))

  fun formatAltitudeMode m =
    case m of
      ClampToGround => "clampToGround"
    | RelativeToGround => "relativeToGround"
    | Absolute => "absolute"
    | ClampToSeaFloor => "clampToSeaFloor"
    | RelativeToSeaFloor => "relativeToSeaFloor"

  fun parseCoordinates (lim : L.limits, coordCount : int ref) (raw : string) : G.coord vector =
    let
      val tokens = String.tokens Ascii.isSpace raw
      fun parseOne tok =
        let
          val next = !coordCount + 1
          val () = L.checkCoords (lim, next)
          val () = coordCount := next
          val parts = String.fields (fn c => c = #",") tok
        in
          case parts of
            [lonS, latS] =>
              let
                val lon = parseRealStrict ("lon", lonS)
                val lat = parseRealStrict ("lat", latS)
              in
                validateLonLat (lon, lat);
                G.xy (lon, lat)
              end
          | [lonS, latS, altS] =>
              let
                val lon = parseRealStrict ("lon", lonS)
                val lat = parseRealStrict ("lat", latS)
                val alt = parseRealStrict ("alt", altS)
              in
                validateLonLat (lon, lat);
                G.xyz (lon, lat, alt)
              end
          | _ => failFmtDet ("invalid KML coordinate tuple", tok)
        end
    in
      Vector.fromList (List.map parseOne tokens)
    end

  fun parseLinearRingCoords (lim : L.limits, coordCount : int ref, ringCount : int ref) (elem : Xml.element) : G.coord vector =
    let
      val nextR = !ringCount + 1
      val () = L.checkRings (lim, nextR)
      val () = ringCount := nextR
      val ringEl =
        case findChildLocal (elem, "LinearRing") of
          SOME r => r
        | NONE => failFmt "KML boundary missing <LinearRing>"
      val coordsText =
        case childTextOpt (ringEl, "coordinates") of
          SOME s => s
        | NONE => failFmt "KML <LinearRing> missing <coordinates>"
      val cs = parseCoordinates (lim, coordCount) coordsText
    in
      if Vector.length cs < 4 then
        failFmt "KML <LinearRing> must contain at least 4 coordinates"
      else cs
    end

  fun parseStyle (elem : Xml.element) : style =
    let
      val id = Xml.attrVal (elem, "id")
      val lineStyle =
        case findChildLocal (elem, "LineStyle") of
          NONE => NONE
        | SOME ls =>
            SOME {color = childTextOpt (ls, "color"),
                  width = childRealOpt (ls, "width")}
      val polyStyle =
        case findChildLocal (elem, "PolyStyle") of
          NONE => NONE
        | SOME ps =>
            SOME {color = childTextOpt (ps, "color"),
                  fill = childBoolOpt (ps, "fill"),
                  outline = childBoolOpt (ps, "outline")}
      val iconStyle =
        case findChildLocal (elem, "IconStyle") of
          NONE => NONE
        | SOME ic =>
            let
              val href =
                case findChildLocal (ic, "Icon") of
                  NONE => NONE
                | SOME iconEl => childTextOpt (iconEl, "href")
            in
              SOME {color = childTextOpt (ic, "color"),
                    scale = childRealOpt (ic, "scale"),
                    href = href}
            end
    in
      {id = id, lineStyle = lineStyle, polyStyle = polyStyle, iconStyle = iconStyle}
    end

  fun parseStyleMap (elem : Xml.element) : style_map =
    let
      val id = Xml.attrVal (elem, "id")
      val pairs = findChildrenLocal (elem, "Pair")
      fun findUrl keyName =
        case List.find (fn p => Option.map Ascii.trim (childTextOpt (p, "key")) = SOME keyName) pairs of
          NONE => NONE
        | SOME p => Option.map Ascii.trim (childTextOpt (p, "styleUrl"))
    in
      {id = id,
       normalUrl = findUrl "normal",
       highlightUrl = findUrl "highlight"}
    end

  fun parseExtendedData (elem : Xml.element) : extended_data =
    let
      val dataEls = findChildrenLocal (elem, "Data")
      val data =
        List.map (fn d =>
          let
            val name =
              case Xml.attrVal (d, "name") of
                SOME n => n
              | NONE => ""
          in
            {name = name,
             displayName = childTextOpt (d, "displayName"),
             value = Option.getOpt (childTextOpt (d, "value"), "")}
          end) dataEls
      val schemaEls = findChildrenLocal (elem, "SchemaData")
      val schemaData =
        List.map (fn sd =>
          let
            val url = Option.getOpt (Xml.attrVal (sd, "schemaUrl"), "")
            val simples =
              List.map (fn s =>
                {name = Option.getOpt (Xml.attrVal (s, "name"), ""),
                 value = Xml.textContent s})
                (findChildrenLocal (sd, "SimpleData"))
          in
            (url, simples)
          end) schemaEls
    in
      {data = data, schemaData = schemaData}
    end

  fun parseGxCoord (lim : L.limits, coordCount : int ref) (elem : Xml.element) : G.coord =
    let
      val next = !coordCount + 1
      val () = L.checkCoords (lim, next)
      val () = coordCount := next
      val toks = String.tokens Ascii.isSpace (Xml.textContent elem)
    in
      case toks of
        [lonS, latS] =>
          let
            val lon = parseRealStrict ("gx:coord lon", lonS)
            val lat = parseRealStrict ("gx:coord lat", latS)
          in
            validateLonLat (lon, lat);
            G.xy (lon, lat)
          end
      | [lonS, latS, altS] =>
          let
            val lon = parseRealStrict ("gx:coord lon", lonS)
            val lat = parseRealStrict ("gx:coord lat", latS)
            val alt = parseRealStrict ("gx:coord alt", altS)
          in
            validateLonLat (lon, lat);
            G.xyz (lon, lat, alt)
          end
      | _ => failFmt "invalid KML <gx:coord> tuple (expected 2 or 3 space-separated numbers)"
    end

  fun parseGeometry (lim : L.limits, coordCount : int ref, ringCount : int ref, partCount : int ref, depth : int)
                    (elem : Xml.element) : kml_geom =
    let
      val () = L.checkDepth (lim, depth)
      val nextP = !partCount + 1
      val () = L.checkParts (lim, nextP)
      val () = partCount := nextP
      val tag = localName elem
      val extrude = Option.getOpt (childBoolOpt (elem, "extrude"), false)
      val tessellate = Option.getOpt (childBoolOpt (elem, "tessellate"), false)
      val altMode = parseAltitudeMode elem
    in
      case tag of
        "Point" =>
          let
            val coordsText =
              case childTextOpt (elem, "coordinates") of
                SOME s => s
              | NONE => failFmt "KML <Point> missing <coordinates>"
            val cs = parseCoordinates (lim, coordCount) coordsText
          in
            if Vector.length cs <> 1 then
              failFmt "KML <Point> must contain exactly 1 coordinate"
            else
              KmlPoint {coord = Vector.sub (cs, 0), extrude = extrude, altitudeMode = altMode}
          end
      | "LineString" =>
          let
            val coordsText =
              case childTextOpt (elem, "coordinates") of
                SOME s => s
              | NONE => failFmt "KML <LineString> missing <coordinates>"
            val cs = parseCoordinates (lim, coordCount) coordsText
          in
            KmlLineString {coords = cs, extrude = extrude, tessellate = tessellate, altitudeMode = altMode}
          end
      | "Track" =>
          let
            val coordEls = findChildrenLocal (elem, "coord")
            val cs = Vector.fromList (List.map (parseGxCoord (lim, coordCount)) coordEls)
          in
            KmlLineString {coords = cs, extrude = extrude, tessellate = tessellate, altitudeMode = altMode}
          end
      | "MultiTrack" =>
          let
            val tracks = findChildrenLocal (elem, "Track")
          in
            KmlMultiGeometry (List.map (parseGeometry (lim, coordCount, ringCount, partCount, depth + 1)) tracks)
          end
      | "Polygon" =>
          let
            val outer =
              case findChildLocal (elem, "outerBoundaryIs") of
                SOME ob => parseLinearRingCoords (lim, coordCount, ringCount) ob
              | NONE => failFmt "KML <Polygon> missing <outerBoundaryIs>"
            val inners =
              Vector.fromList (List.map (parseLinearRingCoords (lim, coordCount, ringCount))
                (findChildrenLocal (elem, "innerBoundaryIs")))
          in
            KmlPolygon {outer = outer, inner = inners, extrude = extrude, tessellate = tessellate, altitudeMode = altMode}
          end
      | "MultiGeometry" =>
          let
            val geomTags = ["Point", "LineString", "Polygon", "MultiGeometry", "Track", "MultiTrack"]
            val kids =
              List.filter (fn c => List.exists (fn t => localName c = t) geomTags)
                (Xml.childElements elem)
          in
            KmlMultiGeometry (List.map (parseGeometry (lim, coordCount, ringCount, partCount, depth + 1)) kids)
          end
      | _ => failFmtDet ("unsupported KML geometry element", tag)
    end

  fun parsePlacemark (lim : L.limits, coordCount : int ref, ringCount : int ref, partCount : int ref, depth : int)
                     (elem : Xml.element) : placemark =
    let
      val geomTags = ["Point", "LineString", "Polygon", "MultiGeometry", "Track", "MultiTrack"]
      val geomEl = List.find (fn c => List.exists (fn t => localName c = t) geomTags) (Xml.childElements elem)
    in
      {id = Xml.attrVal (elem, "id"),
       name = childTextOpt (elem, "name"),
       description = childTextOpt (elem, "description"),
       visibility = childBoolOpt (elem, "visibility"),
       styleUrl = childTextOpt (elem, "styleUrl"),
       inlineStyle = Option.map parseStyle (findChildLocal (elem, "Style")),
       extendedData = Option.map parseExtendedData (findChildLocal (elem, "ExtendedData")),
       geometry = Option.map (parseGeometry (lim, coordCount, ringCount, partCount, depth + 1)) geomEl}
    end

  fun parseFeature (lim : L.limits, coordCount : int ref, ringCount : int ref, partCount : int ref, depth : int)
                   (elem : Xml.element) : feature option =
    let
      val () = L.checkDepth (lim, depth)
      val tag = localName elem
      fun bumpPart () =
        let val nextP = !partCount + 1 in
          L.checkParts (lim, nextP);
          partCount := nextP
        end
    in
      case tag of
        "Placemark" =>
          (bumpPart ();
           SOME (Placemark (parsePlacemark (lim, coordCount, ringCount, partCount, depth) elem)))
      | "Folder" =>
          let
            val () = bumpPart ()
            val styles = List.map parseStyle (findChildrenLocal (elem, "Style"))
            val styleMaps = List.map parseStyleMap (findChildrenLocal (elem, "StyleMap"))
            val children = List.mapPartial (parseFeature (lim, coordCount, ringCount, partCount, depth + 1)) (Xml.childElements elem)
          in
            SOME (Folder {
              id = Xml.attrVal (elem, "id"),
              name = childTextOpt (elem, "name"),
              description = childTextOpt (elem, "description"),
              visibility = childBoolOpt (elem, "visibility"),
              openFolder = childBoolOpt (elem, "open"),
              styles = styles,
              styleMaps = styleMaps,
              features = children
            })
          end
      | "Document" =>
          let
            val () = bumpPart ()
            val styles = List.map parseStyle (findChildrenLocal (elem, "Style"))
            val styleMaps = List.map parseStyleMap (findChildrenLocal (elem, "StyleMap"))
            val children = List.mapPartial (parseFeature (lim, coordCount, ringCount, partCount, depth + 1)) (Xml.childElements elem)
          in
            SOME (Document {
              id = Xml.attrVal (elem, "id"),
              name = childTextOpt (elem, "name"),
              description = childTextOpt (elem, "description"),
              styles = styles,
              styleMaps = styleMaps,
              features = children
            })
          end
      | _ => NONE
    end

  fun fromXmlDoc (opts : parse_options) (doc : Xml.document) : t =
    let
      val lim = #limits opts
      val () = L.validate lim
      val root = #root doc
      val rName = localName root
      val () = if rName = "kml" then () else failFmtDet ("expected <kml> root element", rName)
      val coordCount = ref 0
      val ringCount = ref 0
      val partCount = ref 0
      val styles = List.map parseStyle (findChildrenLocal (root, "Style"))
      val styleMaps = List.map parseStyleMap (findChildrenLocal (root, "StyleMap"))
      val features = List.mapPartial (parseFeature (lim, coordCount, ringCount, partCount, 1)) (Xml.childElements root)
    in
      {styles = styles, styleMaps = styleMaps, features = features}
    end

  fun parseWith (opts : parse_options) (s : string) : t =
    let
      val lim = #limits opts
      val () = L.validate lim
      val () = L.checkInputBytes (lim, IntInf.fromInt (String.size s))
      val cfg = xmlConfigFor lim
      val doc = Xml.parseWith cfg s handle ex => mapXmlExn ex
    in
      fromXmlDoc opts doc
    end

  fun parse s = parseWith defaultParseOptions s

  fun parseFileWith (opts : parse_options) (path : string) : t =
    let
      val lim = #limits opts
      val () = L.validate lim
      val text = FileIo.readTextBounded (#maxInputBytes lim, path)
        handle FileIo.FileTooLarge _ => E.fail (E.LimitExceeded, "KML file exceeds maxInputBytes")
    in
      parseWith opts text
    end

  fun parseFile path = parseFileWith defaultParseOptions path

  (* ---- XML serialization ---- *)

  fun mkKmlNs () = XmlBuild.ns {prefix = NONE, uri = kmlNs}

  fun optEl g name NONE = []
    | optEl g name (SOME v) = [#node g name [] [XmlBuild.txt v]]

  fun optBoolEl g name NONE = []
    | optBoolEl g name (SOME b) = [#node g name [] [XmlBuild.txt (if b then "1" else "0")]]

  fun optRealEl g name NONE = []
    | optRealEl g name (SOME v) = [#node g name [] [XmlBuild.txt (fmtReal v)]]

  fun optIdAttr NONE = []
    | optIdAttr (SOME id) = [XmlBuild.attr ("id", id)]

  fun formatCoord (c : G.coord) : string =
    let
      val () = validateLonLat (#x c, #y c)
      val xy = fmtReal (#x c) ^ "," ^ fmtReal (#y c)
    in
      case #z c of
        NONE => xy
      | SOME z => xy ^ "," ^ fmtReal z
    end

  fun formatCoords (cs : G.coord vector) : string =
    let
      val strs = Vector.foldr (fn (c, acc) => formatCoord c :: acc) [] cs
    in
      String.concatWith " " strs
    end

  fun buildStyle g (s : style) : Xml.node =
    let
      val lsNodes =
        case #lineStyle s of
          NONE => []
        | SOME ls =>
            [#node g "LineStyle" [] (optEl g "color" (#color ls) @ optRealEl g "width" (#width ls))]
      val psNodes =
        case #polyStyle s of
          NONE => []
        | SOME ps =>
            [#node g "PolyStyle" []
               (optEl g "color" (#color ps) @ optBoolEl g "fill" (#fill ps) @ optBoolEl g "outline" (#outline ps))]
      val isNodes =
        case #iconStyle s of
          NONE => []
        | SOME ic =>
            let
              val iconNode =
                case #href ic of
                  NONE => []
                | SOME h => [#node g "Icon" [] [#node g "href" [] [XmlBuild.txt h]]]
            in
              [#node g "IconStyle" [] (optEl g "color" (#color ic) @ optRealEl g "scale" (#scale ic) @ iconNode)]
            end
    in
      #node g "Style" (optIdAttr (#id s)) (lsNodes @ psNodes @ isNodes)
    end

  fun buildStyleMap g (sm : style_map) : Xml.node =
    let
      fun pairNode key NONE = []
        | pairNode key (SOME u) =
            [#node g "Pair" [] [#node g "key" [] [XmlBuild.txt key], #node g "styleUrl" [] [XmlBuild.txt u]]]
    in
      #node g "StyleMap" (optIdAttr (#id sm))
        (pairNode "normal" (#normalUrl sm) @ pairNode "highlight" (#highlightUrl sm))
    end

  fun buildExtendedData g ({data, schemaData} : extended_data) : Xml.node =
    let
      val dataNodes =
        List.map (fn d : data_entry =>
          #node g "Data" [XmlBuild.attr ("name", #name d)]
            (optEl g "displayName" (#displayName d)
             @ [#node g "value" [] [XmlBuild.txt (#value d)]])) data
      val schemaNodes =
        List.map (fn (url, simples) =>
          let
            val attrs = if String.size url = 0 then [] else [XmlBuild.attr ("schemaUrl", url)]
            val sNodes =
              List.map (fn s : simple_data =>
                #node g "SimpleData" [XmlBuild.attr ("name", #name s)] [XmlBuild.txt (#value s)]) simples
          in
            #node g "SchemaData" attrs sNodes
          end) schemaData
    in
      #node g "ExtendedData" [] (dataNodes @ schemaNodes)
    end

  fun buildFlags g (extrude, tessellateOpt, altMode) : Xml.node list =
    (if extrude then [#node g "extrude" [] [XmlBuild.txt "1"]] else [])
    @ (case tessellateOpt of SOME true => [#node g "tessellate" [] [XmlBuild.txt "1"]] | _ => [])
    @ (case altMode of NONE => [] | SOME m => [#node g "altitudeMode" [] [XmlBuild.txt (formatAltitudeMode m)]])

  fun buildGeometry g (kg : kml_geom) : Xml.node =
    case kg of
      KmlPoint {coord, extrude, altitudeMode} =>
        #node g "Point" []
          (buildFlags g (extrude, NONE, altitudeMode)
           @ [#node g "coordinates" [] [XmlBuild.txt (formatCoord coord)]])
    | KmlLineString {coords, extrude, tessellate, altitudeMode} =>
        #node g "LineString" []
          (buildFlags g (extrude, SOME tessellate, altitudeMode)
           @ [#node g "coordinates" [] [XmlBuild.txt (formatCoords coords)]])
    | KmlPolygon {outer, inner, extrude, tessellate, altitudeMode} =>
        let
          val outerNode =
            #node g "outerBoundaryIs" []
              [#node g "LinearRing" [] [#node g "coordinates" [] [XmlBuild.txt (formatCoords outer)]]]
          val innerNodes =
            Vector.foldr (fn (ring, acc) =>
              #node g "innerBoundaryIs" []
                [#node g "LinearRing" [] [#node g "coordinates" [] [XmlBuild.txt (formatCoords ring)]]] :: acc)
              [] inner
        in
          #node g "Polygon" []
            (buildFlags g (extrude, SOME tessellate, altitudeMode) @ outerNode :: innerNodes)
        end
    | KmlMultiGeometry gs =>
        #node g "MultiGeometry" [] (List.map (buildGeometry g) gs)

  fun buildFeature g (f : feature) : Xml.node =
    case f of
      Placemark pm =>
        #node g "Placemark" (optIdAttr (#id pm))
          (optEl g "name" (#name pm)
           @ optEl g "description" (#description pm)
           @ optBoolEl g "visibility" (#visibility pm)
           @ optEl g "styleUrl" (#styleUrl pm)
           @ (case #inlineStyle pm of NONE => [] | SOME s => [buildStyle g s])
           @ (case #extendedData pm of NONE => [] | SOME ed => [buildExtendedData g ed])
           @ (case #geometry pm of NONE => [] | SOME kg => [buildGeometry g kg]))
    | Folder fd =>
        #node g "Folder" (optIdAttr (#id fd))
          (optEl g "name" (#name fd)
           @ optEl g "description" (#description fd)
           @ optBoolEl g "visibility" (#visibility fd)
           @ optBoolEl g "open" (#openFolder fd)
           @ List.map (buildStyle g) (#styles fd)
           @ List.map (buildStyleMap g) (#styleMaps fd)
           @ List.map (buildFeature g) (#features fd))
    | Document d =>
        #node g "Document" (optIdAttr (#id d))
          (optEl g "name" (#name d)
           @ optEl g "description" (#description d)
           @ List.map (buildStyle g) (#styles d)
           @ List.map (buildStyleMap g) (#styleMaps d)
           @ List.map (buildFeature g) (#features d))

  fun toXmlDoc (_ : write_options) (kml : t) : Xml.document =
    let
      val g = mkKmlNs ()
      val root =
        #el g "kml" [#decl g]
          (List.map (buildStyle g) (#styles kml)
           @ List.map (buildStyleMap g) (#styleMaps kml)
           @ List.map (buildFeature g) (#features kml))
    in
      XmlBuild.docWith
        {version = XmlName.V1_0,
         standalone = NONE,
         prolog = [],
         doctype = NONE,
         epilog = []}
        root
    end

  fun toStringWith (opts : write_options) (kml : t) : string =
    let
      val doc = toXmlDoc opts kml
    in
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
    end

  fun toString kml = toStringWith defaultWriteOptions kml

  fun writeFileWith opts path kml = FileIo.writeTextAtomic (path, toStringWith opts kml)
  fun writeFile path kml = writeFileWith defaultWriteOptions path kml

  (* ---- KMZ (ZIP) reading and writing ---- *)

  fun zipReadOpts (lim : L.limits) : Zip.read_options =
    let
      val maxBytes = #maxInputBytes lim
      val def = Zip.defaultReadOptions
      val zlim : Zip.limits = {
        maxEntries = SOME 256,
        maxEntryUncompressed = SOME maxBytes,
        maxTotalUncompressed = SOME maxBytes,
        maxCompressionRatio = SOME 100,
        ratioMinBytes = IntInf.fromInt 1024,
        maxLzmaDictBytes = #maxLzmaDictBytes (#limits def),
        maxZstdWindowBytes = #maxZstdWindowBytes (#limits def),
        maxExtraBytes = 16384,
        maxCommentBytes = 16384,
        allowOverlappingEntries = false,
        allowDuplicateNames = false,
        allowPrefixBytes = false,
        allowTrailingBytes = false,
        checkLocalCentralConsistency = true,
        iso21320Only = false
      }
    in
      {limits = zlim,
       legacyEncoding = #legacyEncoding def,
       utf8Mode = #utf8Mode def,
       codecs = []}
    end

  fun mapZipExn (Zip.ZipError {kind, message, ...}) =
        (case kind of
           Zip.OutputLimitExceeded => E.fail (E.LimitExceeded, "KMZ output limit exceeded: " ^ message)
         | Zip.RatioLimitExceeded => E.fail (E.LimitExceeded, "KMZ compression ratio limit exceeded: " ^ message)
         | Zip.EntryLimitExceeded => E.fail (E.LimitExceeded, "KMZ entry count limit exceeded: " ^ message)
         | Zip.CodecLimitExceeded => E.fail (E.LimitExceeded, "KMZ codec limit exceeded: " ^ message)
         | _ => failFmtDet ("malformed KMZ archive", message))
    | mapZipExn ex = raise ex

  fun isSafeZipEntryName (name : string) : bool =
    let
      val n = String.size name
    in
      n > 0
      andalso String.sub (name, 0) <> #"/"
      andalso String.sub (name, 0) <> #"\\"
      andalso not (Char.contains name #"\000")
      andalso not (Char.contains name #"\\")
      andalso not (List.exists (fn seg => seg = "..") (String.fields (fn c => c = #"/") name))
    end

  fun findRootKmlEntry (arch : Zip.archive) : Zip.entry =
    let
      val all = Zip.entries arch
      val () = List.app (fn e : Zip.entry =>
        if not (isSafeZipEntryName (#name e)) then
          failFmtDet ("unsafe ZIP entry path in KMZ archive", #name e)
        else ()) all
      val kmls =
        List.filter (fn e : Zip.entry =>
          #kind e = ZipFormat.File
          andalso Ascii.endsWith {suffix = ".kml", text = Ascii.toLower (#name e)}) all
      fun hasSlash s =
        let
          val n = String.size s
          fun loop i = i < n andalso (String.sub (s, i) = #"/" orelse loop (i + 1))
        in
          loop 0
        end
    in
      case List.find (fn e => Ascii.eqIgnoreCase (#name e, "doc.kml")) kmls of
        SOME e => e
      | NONE =>
          (case List.find (fn e => not (hasSlash (#name e))) kmls of
             SOME e => e
           | NONE =>
               (case kmls of
                  e :: _ => e
                | [] => failFmt "KMZ archive contains no .kml entry"))
    end

  fun readKmlFromArchive (opts : parse_options) (arch : Zip.archive) : t =
    let
      val lim = #limits opts
      val entry = findRootKmlEntry arch
      val maxBytes = #maxInputBytes lim
      val () =
        if #uncompressedSize entry > maxBytes then
          E.fail (E.LimitExceeded, "KMZ root .kml entry exceeds maxInputBytes")
        else ()
      val text = Zip.readEntryText (arch, entry) handle ex => mapZipExn ex
    in
      parseWith opts text
    end

  fun fromKmzBytesWith (opts : parse_options) (bytes : Word8Vector.vector) : t =
    let
      val lim = #limits opts
      val () = L.validate lim
      val () = L.checkInputBytes (lim, IntInf.fromInt (Word8Vector.length bytes))
      val ropts = zipReadOpts lim
      val arch = Zip.openBytesWith ropts bytes handle ex => mapZipExn ex
      val res =
        readKmlFromArchive opts arch
        handle ex => (Zip.close arch; raise ex)
    in
      Zip.close arch;
      res
    end

  fun fromKmzBytes bytes = fromKmzBytesWith defaultParseOptions bytes

  fun fromKmzFileWith (opts : parse_options) (path : string) : t =
    let
      val lim = #limits opts
      val () = L.validate lim
      val ropts = zipReadOpts lim
      val arch = Zip.openFileWith ropts path handle ex => mapZipExn ex
      val res =
        readKmlFromArchive opts arch
        handle ex => (Zip.close arch; raise ex)
    in
      Zip.close arch;
      res
    end

  fun fromKmzFile path = fromKmzFileWith defaultParseOptions path

  fun toKmzBytes (kml : t) : Word8Vector.vector =
    let
      val kmlBytes = Byte.stringToBytes (toString kml)
      val spec : Zip.entry_spec = {
        header = Zip.makeEntryHeader "doc.kml",
        data = kmlBytes
      }
    in
      Zip.createBytes Zip.defaultWriteOptions [spec]
    end

  fun toKmzFile (path : string) (kml : t) : unit =
    FileIo.writeBytesAtomic (path, toKmzBytes kml)

  (* ---- GeoGeom conversions ---- *)

  fun kmlGeomToGeoGeom (kg : kml_geom) : G.t =
    case kg of
      KmlPoint {coord, ...} => G.withSrid (SOME 4326) (G.point coord)
    | KmlLineString {coords, ...} => G.withSrid (SOME 4326) (G.lineString coords)
    | KmlPolygon {outer, inner, ...} =>
        G.withSrid (SOME 4326) (G.polygon {exterior = outer, holes = inner})
    | KmlMultiGeometry gs =>
        let
          val parts = List.map kmlGeomToGeoGeom gs
          fun allPoints [] = true
            | allPoints (g :: rest) =
                (case #geom g of G.Point (SOME _) => allPoints rest | _ => false)
          fun allLines [] = true
            | allLines (g :: rest) =
                (case #geom g of G.LineString _ => allLines rest | _ => false)
          fun allPolys [] = true
            | allPolys (g :: rest) =
                (case #geom g of G.Polygon (SOME _) => allPolys rest | _ => false)
        in
          if null parts then
            G.make (SOME 4326) G.XY (G.GeometryCollection (Vector.fromList []))
          else if allPoints parts then
            G.withSrid (SOME 4326) (G.multiPoint (Vector.fromList (List.map (fn g =>
              case #geom g of G.Point (SOME c) => c | _ => failFmt "internal") parts)))
          else if allLines parts then
            G.withSrid (SOME 4326) (G.multiLineString (Vector.fromList (List.map (fn g =>
              case #geom g of G.LineString cs => cs | _ => failFmt "internal") parts)))
          else if allPolys parts then
            G.withSrid (SOME 4326) (G.multiPolygon (Vector.fromList (List.map (fn g =>
              case #geom g of G.Polygon (SOME p) => p | _ => failFmt "internal") parts)))
          else
            G.withSrid (SOME 4326) (G.geometryCollection (Vector.fromList parts))
        end

  fun geoPayloadToKml (g : G.geom) : kml_geom =
    case g of
      G.Point NONE => E.fail (E.InvalidGeometry, "cannot convert empty Point to KML")
    | G.Point (SOME c) => KmlPoint {coord = c, extrude = false, altitudeMode = NONE}
    | G.LineString cs =>
        if Vector.length cs = 0 then
          E.fail (E.InvalidGeometry, "cannot convert empty LineString to KML")
        else
          KmlLineString {coords = cs, extrude = false, tessellate = false, altitudeMode = NONE}
    | G.Polygon NONE => E.fail (E.InvalidGeometry, "cannot convert empty Polygon to KML")
    | G.Polygon (SOME {exterior, holes}) =>
        KmlPolygon {outer = exterior, inner = holes, extrude = false, tessellate = false, altitudeMode = NONE}
    | G.MultiPoint cs =>
        KmlMultiGeometry (Vector.foldr (fn (c, acc) =>
          KmlPoint {coord = c, extrude = false, altitudeMode = NONE} :: acc) [] cs)
    | G.MultiLineString ls =>
        KmlMultiGeometry (Vector.foldr (fn (cs, acc) =>
          KmlLineString {coords = cs, extrude = false, tessellate = false, altitudeMode = NONE} :: acc) [] ls)
    | G.MultiPolygon ps =>
        KmlMultiGeometry (Vector.foldr (fn ({exterior, holes}, acc) =>
          KmlPolygon {outer = exterior, inner = holes, extrude = false, tessellate = false, altitudeMode = NONE} :: acc) [] ps)
    | G.GeometryCollection gs =>
        KmlMultiGeometry (Vector.foldr (fn (sub, acc) => geoPayloadToKml sub :: acc) [] gs)

  fun geoGeomToKmlGeom (g : G.t) : kml_geom = geoPayloadToKml (#geom g)

  fun collectPlacemarks (f : feature, acc : placemark list) : placemark list =
    case f of
      Placemark pm => pm :: acc
    | Folder {features, ...} => List.foldl collectPlacemarks acc features
    | Document {features, ...} => List.foldl collectPlacemarks acc features

  fun allPlacemarks (kml : t) : placemark list =
    List.rev (List.foldl collectPlacemarks [] (#features kml))

  fun toGeoGeom (kml : t) : G.t =
    let
      val pms = allPlacemarks kml
      val gs = List.mapPartial (Option.map kmlGeomToGeoGeom o #geometry) pms
    in
      case gs of
        [] => G.make (SOME 4326) G.XY (G.GeometryCollection (Vector.fromList []))
      | [single] => single
      | _ => G.withSrid (SOME 4326) (G.geometryCollection (Vector.fromList gs))
    end

  fun fromGeoGeom {name} (g : G.t) : t =
    let
      val kg = geoGeomToKmlGeom g
      val pm : placemark = {
        id = NONE,
        name = name,
        description = NONE,
        visibility = NONE,
        styleUrl = NONE,
        inlineStyle = NONE,
        extendedData = NONE,
        geometry = SOME kg
      }
    in
      {styles = [], styleMaps = [], features = [Placemark pm]}
    end

  fun placemarkToFeature (pm : placemark) : G.feature =
    let
      val p0 =
        case #name pm of
          NONE => []
        | SOME n => [("name", n)]
      val p1 =
        case #description pm of
          NONE => p0
        | SOME d => p0 @ [("description", d)]
      val p2 =
        case #extendedData pm of
          NONE => p1
        | SOME ed =>
            let
              val ds = List.map (fn d : data_entry => (#name d, #value d)) (#data ed)
              val ss = List.concat (List.map (fn (_, xs) =>
                List.map (fn s : simple_data => (#name s, #value s)) xs) (#schemaData ed))
            in
              p1 @ ds @ ss
            end
    in
      {id = #id pm,
       geometry = Option.map kmlGeomToGeoGeom (#geometry pm),
       props = p2}
    end

  fun toFeatures (kml : t) : G.feature list =
    List.map placemarkToFeature (allPlacemarks kml)

  fun fromFeatures {name} (fs : G.feature list) : t =
    let
      fun mkPlacemark (f : G.feature) : feature =
        let
          fun findP k = Option.map #2 (List.find (fn (pk, _) => pk = k) (#props f))
          val pName = findP "name"
          val pDesc = findP "description"
          val restProps =
            List.filter (fn (k, _) => k <> "name" andalso k <> "description") (#props f)
          val extData =
            case restProps of
              [] => NONE
            | _ =>
                SOME {
                  data = List.map (fn (k, v) => {name = k, displayName = NONE, value = v}) restProps,
                  schemaData = []
                }
          val kg = Option.map geoGeomToKmlGeom (#geometry f)
        in
          Placemark {
            id = #id f,
            name = pName,
            description = pDesc,
            visibility = NONE,
            styleUrl = NONE,
            inlineStyle = NONE,
            extendedData = extData,
            geometry = kg
          }
        end
      val pms = List.map mkPlacemark fs
      val doc : feature = Document {
        id = NONE,
        name = name,
        description = NONE,
        styles = [],
        styleMaps = [],
        features = pms
      }
    in
      {styles = [], styleMaps = [], features = [doc]}
    end
end
