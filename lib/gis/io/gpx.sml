(* GPX 1.0 and 1.1 reader, writer, and GeoGeom converter (docs/plans/lib/gis.md, M10).

   Implements: GPX *)
structure Gpx :> GPX =
struct
  structure G = GeoGeom
  structure E = GisError
  structure L = GisLimits

  datatype version = V1_0 | V1_1

  type bounds = {
    minLat : real,
    minLon : real,
    maxLat : real,
    maxLon : real
  }

  type link = {
    href : string,
    text : string option,
    linkType : string option
  }

  type person = {
    name : string option,
    email : string option,
    link : link option
  }

  type copyright = {
    author : string,
    year : int option,
    license : string option
  }

  type metadata = {
    name : string option,
    desc : string option,
    author : person option,
    copyright : copyright option,
    links : link list,
    time : DateTime.instant option,
    keywords : string option,
    bounds : bounds option,
    extensions : Xml.element list
  }

  type waypoint = {
    lat : real,
    lon : real,
    ele : real option,
    time : DateTime.instant option,
    magVar : real option,
    geoidHeight : real option,
    name : string option,
    cmt : string option,
    desc : string option,
    src : string option,
    links : link list,
    sym : string option,
    wptType : string option,
    fix : string option,
    sat : int option,
    hdop : real option,
    vdop : real option,
    pdop : real option,
    ageOfDgpsData : real option,
    dgpsId : int option,
    extensions : Xml.element list
  }

  type route = {
    name : string option,
    cmt : string option,
    desc : string option,
    src : string option,
    links : link list,
    number : int option,
    rteType : string option,
    extensions : Xml.element list,
    points : waypoint list
  }

  type track_segment = {
    points : waypoint list,
    extensions : Xml.element list
  }

  type track = {
    name : string option,
    cmt : string option,
    desc : string option,
    src : string option,
    links : link list,
    number : int option,
    trkType : string option,
    extensions : Xml.element list,
    segments : track_segment list
  }

  type t = {
    version : version,
    creator : string,
    metadata : metadata option,
    waypoints : waypoint list,
    routes : route list,
    tracks : track list,
    extensions : Xml.element list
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

  val gpx10Ns = "http://www.topografix.com/GPX/1/0"
  val gpx11Ns = "http://www.topografix.com/GPX/1/1"

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)

  fun makeWaypoint (lat, lon) : waypoint = {
    lat = lat,
    lon = lon,
    ele = NONE,
    time = NONE,
    magVar = NONE,
    geoidHeight = NONE,
    name = NONE,
    cmt = NONE,
    desc = NONE,
    src = NONE,
    links = [],
    sym = NONE,
    wptType = NONE,
    fix = NONE,
    sat = NONE,
    hdop = NONE,
    vdop = NONE,
    pdop = NONE,
    ageOfDgpsData = NONE,
    dgpsId = NONE,
    extensions = []
  }

  fun empty creator : t = {
    version = V1_1,
    creator = creator,
    metadata = NONE,
    waypoints = [],
    routes = [],
    tracks = [],
    extensions = []
  }

  (* ---- Numeric and timestamp helpers ---- *)

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      failFmt "non-finite floating-point value in GPX"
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

  fun parseIntStrict (label : string, raw : string) : int =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n = 0 then failFmtDet ("empty integer value", label)
      else
        let
          val (neg, start) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if not (isAllDigits (s, start, n)) then
            failFmtDet ("malformed integer value", label ^ ": " ^ s)
          else
            let
              val digits = String.extract (s, start, NONE)
              val smlStr = if neg then "~" ^ digits else digits
            in
              case Int.fromString smlStr of
                SOME v => v
              | NONE => failFmtDet ("malformed integer value", label ^ ": " ^ s)
            end
        end
        handle Overflow => failFmtDet ("integer overflow", label)
    end

  fun validateLatLon (lat, lon) =
    if not (Real.isFinite lat) orelse not (Real.isFinite lon) then
      failFmt "non-finite GPX coordinate"
    else if lat < ~90.0 orelse lat > 90.0 then
      failFmtDet ("GPX latitude out of [-90, 90]", fmtReal lat)
    else if lon < ~180.0 orelse lon > 180.0 then
      failFmtDet ("GPX longitude out of [-180, 180]", fmtReal lon)
    else ()

  fun parseTimestamp (raw : string) : DateTime.instant =
    let
      val s = Ascii.trim raw
    in
      CalendarFormat.fromRfc3339
        {leapMode = DateTime.ClampTo59_999999999,
         leapTable = DateTime.defaultIersLeapTable}
        s
      handle CivilDate.CalendarError _ =>
        (let
           val p = CalendarFormat.fromIsoPlain DateTime.ClampTo59_999999999 s
         in
           DateTime.instantFromUtcPlain p
         end
         handle CivilDate.CalendarError msg =>
           failFmtDet ("invalid GPX ISO-8601 timestamp", s ^ " (" ^ msg ^ ")"))
    end

  fun formatTimestamp (inst : DateTime.instant) : string =
    CalendarFormat.toRfc3339Utc inst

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
           XmlPos.Limit => E.fail (E.LimitExceeded, "GPX XML limit exceeded: " ^ message)
         | _ => failFmtDet ("malformed GPX XML", message))
    | mapXmlExn ex = raise ex

  (* ---- XML tree inspection helpers ---- *)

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
    case findChildLocal (elem, name) of
      NONE => NONE
    | SOME c => SOME (parseRealStrict (name, Xml.textContent c))

  fun childIntOpt (elem : Xml.element, name : string) : int option =
    case findChildLocal (elem, name) of
      NONE => NONE
    | SOME c => SOME (parseIntStrict (name, Xml.textContent c))

  fun childTimeOpt (elem : Xml.element, name : string) : DateTime.instant option =
    case findChildLocal (elem, name) of
      NONE => NONE
    | SOME c => SOME (parseTimestamp (Xml.textContent c))

  fun parseExtensions (elem : Xml.element) : Xml.element list =
    case findChildLocal (elem, "extensions") of
      NONE => []
    | SOME ext => Xml.childElements ext

  fun parseLink (elem : Xml.element) : link =
    let
      val href =
        case Xml.attrVal (elem, "href") of
          SOME h => h
        | NONE => failFmt "GPX <link> missing required href attribute"
    in
      {href = href,
       text = childTextOpt (elem, "text"),
       linkType = childTextOpt (elem, "type")}
    end

  fun parseLinks (elem : Xml.element, ver : version) : link list =
    let
      val v11Links = List.map parseLink (findChildrenLocal (elem, "link"))
    in
      case (ver, findChildLocal (elem, "url")) of
        (V1_0, SOME urlEl) =>
          let
            val href = Xml.textContent urlEl
            val text = childTextOpt (elem, "urlname")
          in
            {href = href, text = text, linkType = NONE} :: v11Links
          end
      | _ => v11Links
    end

  fun parsePerson (elem : Xml.element) : person =
    {name = childTextOpt (elem, "name"),
     email =
       (case findChildLocal (elem, "email") of
          NONE => NONE
        | SOME em =>
            (case (Xml.attrVal (em, "id"), Xml.attrVal (em, "domain")) of
               (SOME id, SOME dom) => SOME (id ^ "@" ^ dom)
             | _ => SOME (Xml.textContent em))),
     link = Option.map parseLink (findChildLocal (elem, "link"))}

  fun parseCopyright (elem : Xml.element) : copyright =
    let
      val author =
        case Xml.attrVal (elem, "author") of
          SOME a => a
        | NONE => failFmt "GPX <copyright> missing author attribute"
    in
      {author = author,
       year = childIntOpt (elem, "year"),
       license = childTextOpt (elem, "license")}
    end

  fun parseBounds (elem : Xml.element) : bounds =
    let
      fun reqAttr k =
        case Xml.attrVal (elem, k) of
          SOME v => parseRealStrict (k, v)
        | NONE => failFmtDet ("GPX <bounds> missing attribute", k)
      val minLat = reqAttr "minlat"
      val minLon = reqAttr "minlon"
      val maxLat = reqAttr "maxlat"
      val maxLon = reqAttr "maxlon"
    in
      validateLatLon (minLat, minLon);
      validateLatLon (maxLat, maxLon);
      if minLat > maxLat then failFmt "GPX <bounds> minlat exceeds maxlat" else ();
      {minLat = minLat, minLon = minLon, maxLat = maxLat, maxLon = maxLon}
    end

  fun parseMetadata11 (elem : Xml.element) : metadata =
    {name = childTextOpt (elem, "name"),
     desc = childTextOpt (elem, "desc"),
     author = Option.map parsePerson (findChildLocal (elem, "author")),
     copyright = Option.map parseCopyright (findChildLocal (elem, "copyright")),
     links = List.map parseLink (findChildrenLocal (elem, "link")),
     time = childTimeOpt (elem, "time"),
     keywords = childTextOpt (elem, "keywords"),
     bounds = Option.map parseBounds (findChildLocal (elem, "bounds")),
     extensions = parseExtensions elem}

  fun parseMetadata10 (root : Xml.element) : metadata option =
    let
      val name = childTextOpt (root, "name")
      val desc = childTextOpt (root, "desc")
      val authorName = childTextOpt (root, "author")
      val email = childTextOpt (root, "email")
      val url = childTextOpt (root, "url")
      val urlname = childTextOpt (root, "urlname")
      val time = childTimeOpt (root, "time")
      val keywords = childTextOpt (root, "keywords")
      val bounds = Option.map parseBounds (findChildLocal (root, "bounds"))
      val link =
        case url of
          SOME u => SOME {href = u, text = urlname, linkType = NONE}
        | NONE => NONE
      val author =
        if isSome authorName orelse isSome email orelse isSome link then
          SOME {name = authorName, email = email, link = link}
        else NONE
    in
      if isSome name orelse isSome desc orelse isSome author orelse isSome time
         orelse isSome keywords orelse isSome bounds then
        SOME {
          name = name,
          desc = desc,
          author = author,
          copyright = NONE,
          links = [],
          time = time,
          keywords = keywords,
          bounds = bounds,
          extensions = []
        }
      else NONE
    end

  fun parseWaypoint (lim : L.limits, coordCount : int ref, ver : version) (elem : Xml.element) : waypoint =
    let
      val next = !coordCount + 1
      val () = L.checkCoords (lim, next)
      val () = coordCount := next
      val lat =
        case Xml.attrVal (elem, "lat") of
          SOME s => parseRealStrict ("lat", s)
        | NONE => failFmt "GPX point missing lat attribute"
      val lon =
        case Xml.attrVal (elem, "lon") of
          SOME s => parseRealStrict ("lon", s)
        | NONE => failFmt "GPX point missing lon attribute"
      val () = validateLatLon (lat, lon)
    in
      {lat = lat,
       lon = lon,
       ele = childRealOpt (elem, "ele"),
       time = childTimeOpt (elem, "time"),
       magVar = childRealOpt (elem, "magvar"),
       geoidHeight = childRealOpt (elem, "geoidheight"),
       name = childTextOpt (elem, "name"),
       cmt = childTextOpt (elem, "cmt"),
       desc = childTextOpt (elem, "desc"),
       src = childTextOpt (elem, "src"),
       links = parseLinks (elem, ver),
       sym = childTextOpt (elem, "sym"),
       wptType = childTextOpt (elem, "type"),
       fix = childTextOpt (elem, "fix"),
       sat = childIntOpt (elem, "sat"),
       hdop = childRealOpt (elem, "hdop"),
       vdop = childRealOpt (elem, "vdop"),
       pdop = childRealOpt (elem, "pdop"),
       ageOfDgpsData = childRealOpt (elem, "ageofdgpsdata"),
       dgpsId = childIntOpt (elem, "dgpsid"),
       extensions = parseExtensions elem}
    end

  fun parseRoute (lim : L.limits, coordCount : int ref, partCount : int ref, ver : version) (elem : Xml.element) : route =
    let
      val nextP = !partCount + 1
      val () = L.checkParts (lim, nextP)
      val () = partCount := nextP
      val pts = List.map (parseWaypoint (lim, coordCount, ver)) (findChildrenLocal (elem, "rtept"))
    in
      {name = childTextOpt (elem, "name"),
       cmt = childTextOpt (elem, "cmt"),
       desc = childTextOpt (elem, "desc"),
       src = childTextOpt (elem, "src"),
       links = parseLinks (elem, ver),
       number = childIntOpt (elem, "number"),
       rteType = childTextOpt (elem, "type"),
       extensions = parseExtensions elem,
       points = pts}
    end

  fun parseTrackSeg (lim : L.limits, coordCount : int ref, partCount : int ref, ver : version) (elem : Xml.element) : track_segment =
    let
      val nextP = !partCount + 1
      val () = L.checkParts (lim, nextP)
      val () = partCount := nextP
      val pts = List.map (parseWaypoint (lim, coordCount, ver)) (findChildrenLocal (elem, "trkpt"))
    in
      {points = pts,
       extensions = parseExtensions elem}
    end

  fun parseTrack (lim : L.limits, coordCount : int ref, partCount : int ref, ver : version) (elem : Xml.element) : track =
    let
      val nextP = !partCount + 1
      val () = L.checkParts (lim, nextP)
      val () = partCount := nextP
      val segs = List.map (parseTrackSeg (lim, coordCount, partCount, ver)) (findChildrenLocal (elem, "trkseg"))
    in
      {name = childTextOpt (elem, "name"),
       cmt = childTextOpt (elem, "cmt"),
       desc = childTextOpt (elem, "desc"),
       src = childTextOpt (elem, "src"),
       links = parseLinks (elem, ver),
       number = childIntOpt (elem, "number"),
       trkType = childTextOpt (elem, "type"),
       extensions = parseExtensions elem,
       segments = segs}
    end

  fun fromXmlDoc (opts : parse_options) (doc : Xml.document) : t =
    let
      val lim = #limits opts
      val () = L.validate lim
      val root = #root doc
      val rName = localName root
      val () = if rName = "gpx" then () else failFmtDet ("expected <gpx> root element", rName)
      val uri = #uri (#name root)
      val verAttr = Xml.attrVal (root, "version")
      val version =
        case verAttr of
          SOME "1.0" => V1_0
        | SOME "1.1" => V1_1
        | SOME other => failFmtDet ("unsupported GPX version", other)
        | NONE =>
            (case uri of
               SOME u =>
                 if u = gpx10Ns then V1_0
                 else if u = gpx11Ns then V1_1
                 else V1_1
             | NONE => V1_1)
      val creator =
        case Xml.attrVal (root, "creator") of
          SOME c => c
        | NONE => ""
      val coordCount = ref 0
      val partCount = ref 0
      val metadata =
        case findChildLocal (root, "metadata") of
          SOME m => SOME (parseMetadata11 m)
        | NONE => if version = V1_0 then parseMetadata10 root else NONE
      val wpts = List.map (parseWaypoint (lim, coordCount, version)) (findChildrenLocal (root, "wpt"))
      val rtes = List.map (parseRoute (lim, coordCount, partCount, version)) (findChildrenLocal (root, "rte"))
      val trks = List.map (parseTrack (lim, coordCount, partCount, version)) (findChildrenLocal (root, "trk"))
      val exts = parseExtensions root
    in
      {version = version,
       creator = creator,
       metadata = metadata,
       waypoints = wpts,
       routes = rtes,
       tracks = trks,
       extensions = exts}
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
        handle FileIo.FileTooLarge _ => E.fail (E.LimitExceeded, "GPX file exceeds maxInputBytes")
    in
      parseWith opts text
    end

  fun parseFile path = parseFileWith defaultParseOptions path

  (* ---- XML serialization ---- *)

  fun mkNs (ver : version) =
    let
      val uri = case ver of V1_0 => gpx10Ns | V1_1 => gpx11Ns
    in
      XmlBuild.ns {prefix = NONE, uri = uri}
    end

  fun optEl (g : {decl : XmlBuild.attr_item, qname : string -> XmlName.qname,
                   el : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.element,
                   node : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.node,
                   attr : string * string -> XmlBuild.attr_item}) name NONE = []
    | optEl g name (SOME v) = [#node g name [] [XmlBuild.txt v]]

  fun optRealEl g name NONE = []
    | optRealEl g name (SOME v) = [#node g name [] [XmlBuild.txt (fmtReal v)]]

  fun optIntEl g name NONE = []
    | optIntEl g name (SOME v) = [#node g name [] [XmlBuild.intText v]]

  fun optTimeEl g name NONE = []
    | optTimeEl g name (SOME t) = [#node g name [] [XmlBuild.txt (formatTimestamp t)]]

  fun buildLink g ({href, text, linkType} : link) : Xml.node =
    #node g "link" [XmlBuild.attr ("href", href)]
      (optEl g "text" text @ optEl g "type" linkType)

  fun buildLinks g (ver : version) (links : link list) : Xml.node list =
    case (ver, links) of
      (V1_0, {href, text, ...} :: rest) =>
        [#node g "url" [] [XmlBuild.txt href]]
        @ optEl g "urlname" text
        @ List.map (buildLink g) rest
    | _ => List.map (buildLink g) links

  fun buildExtensions g ([] : Xml.element list) : Xml.node list = []
    | buildExtensions g xs = [#node g "extensions" [] (List.map XmlBuild.node xs)]

  fun buildBounds g ({minLat, minLon, maxLat, maxLon} : bounds) : Xml.node =
    let
      val () = validateLatLon (minLat, minLon)
      val () = validateLatLon (maxLat, maxLon)
    in
      #node g "bounds"
        [XmlBuild.attr ("minlat", fmtReal minLat),
         XmlBuild.attr ("minlon", fmtReal minLon),
         XmlBuild.attr ("maxlat", fmtReal maxLat),
         XmlBuild.attr ("maxlon", fmtReal maxLon)]
        []
    end

  fun buildPerson g ({name, email, link} : person) : Xml.node =
    let
      val emailNode =
        case email of
          NONE => []
        | SOME em =>
            (case String.fields (fn c => c = #"@") em of
               [id, dom] =>
                 if String.size id > 0 andalso String.size dom > 0 then
                   [#node g "email" [XmlBuild.attr ("id", id), XmlBuild.attr ("domain", dom)] []]
                 else
                   [#node g "email" [] [XmlBuild.txt em]]
             | _ => [#node g "email" [] [XmlBuild.txt em]])
    in
      #node g "author" []
        (optEl g "name" name
         @ emailNode
         @ (case link of NONE => [] | SOME l => [buildLink g l]))
    end

  fun buildCopyright g ({author, year, license} : copyright) : Xml.node =
    #node g "copyright" [XmlBuild.attr ("author", author)]
      (optIntEl g "year" year @ optEl g "license" license)

  fun buildMetadata11 g (m : metadata) : Xml.node =
    #node g "metadata" []
      (optEl g "name" (#name m)
       @ optEl g "desc" (#desc m)
       @ (case #author m of NONE => [] | SOME p => [buildPerson g p])
       @ (case #copyright m of NONE => [] | SOME c => [buildCopyright g c])
       @ List.map (buildLink g) (#links m)
       @ optTimeEl g "time" (#time m)
       @ optEl g "keywords" (#keywords m)
       @ (case #bounds m of NONE => [] | SOME b => [buildBounds g b])
       @ buildExtensions g (#extensions m))

  fun buildMetadata10Nodes g (m : metadata) : Xml.node list =
    let
      val authorNodes =
        case #author m of
          NONE => []
        | SOME p =>
            optEl g "author" (#name p)
            @ optEl g "email" (#email p)
            @ (case #link p of
                 NONE => []
               | SOME l => [#node g "url" [] [XmlBuild.txt (#href l)]] @ optEl g "urlname" (#text l))
    in
      optEl g "name" (#name m)
      @ optEl g "desc" (#desc m)
      @ authorNodes
      @ optTimeEl g "time" (#time m)
      @ optEl g "keywords" (#keywords m)
      @ (case #bounds m of NONE => [] | SOME b => [buildBounds g b])
    end

  fun buildWaypoint g (ver : version) (tag : string) (w : waypoint) : Xml.node =
    let
      val () = validateLatLon (#lat w, #lon w)
    in
      #node g tag
        [XmlBuild.attr ("lat", fmtReal (#lat w)),
         XmlBuild.attr ("lon", fmtReal (#lon w))]
        (optRealEl g "ele" (#ele w)
         @ optTimeEl g "time" (#time w)
         @ optRealEl g "magvar" (#magVar w)
         @ optRealEl g "geoidheight" (#geoidHeight w)
         @ optEl g "name" (#name w)
         @ optEl g "cmt" (#cmt w)
         @ optEl g "desc" (#desc w)
         @ optEl g "src" (#src w)
         @ buildLinks g ver (#links w)
         @ optEl g "sym" (#sym w)
         @ optEl g "type" (#wptType w)
         @ optEl g "fix" (#fix w)
         @ optIntEl g "sat" (#sat w)
         @ optRealEl g "hdop" (#hdop w)
         @ optRealEl g "vdop" (#vdop w)
         @ optRealEl g "pdop" (#pdop w)
         @ optRealEl g "ageofdgpsdata" (#ageOfDgpsData w)
         @ optIntEl g "dgpsid" (#dgpsId w)
         @ buildExtensions g (#extensions w))
    end

  fun buildRoute g (ver : version) (r : route) : Xml.node =
    #node g "rte" []
      (optEl g "name" (#name r)
       @ optEl g "cmt" (#cmt r)
       @ optEl g "desc" (#desc r)
       @ optEl g "src" (#src r)
       @ buildLinks g ver (#links r)
       @ optIntEl g "number" (#number r)
       @ optEl g "type" (#rteType r)
       @ buildExtensions g (#extensions r)
       @ List.map (buildWaypoint g ver "rtept") (#points r))

  fun buildTrackSeg g (ver : version) (seg : track_segment) : Xml.node =
    #node g "trkseg" []
      (List.map (buildWaypoint g ver "trkpt") (#points seg)
       @ buildExtensions g (#extensions seg))

  fun buildTrack g (ver : version) (trk : track) : Xml.node =
    #node g "trk" []
      (optEl g "name" (#name trk)
       @ optEl g "cmt" (#cmt trk)
       @ optEl g "desc" (#desc trk)
       @ optEl g "src" (#src trk)
       @ buildLinks g ver (#links trk)
       @ optIntEl g "number" (#number trk)
       @ optEl g "type" (#trkType trk)
       @ buildExtensions g (#extensions trk)
       @ List.map (buildTrackSeg g ver) (#segments trk))

  fun toXmlDoc (opts : write_options) (gpx : t) : Xml.document =
    let
      val ver = #version gpx
      val verStr = case ver of V1_0 => "1.0" | V1_1 => "1.1"
      val g = mkNs ver
      val metaNodes =
        case (#metadata gpx, ver) of
          (NONE, _) => []
        | (SOME m, V1_1) => [buildMetadata11 g m]
        | (SOME m, V1_0) => buildMetadata10Nodes g m
      val root =
        #el g "gpx"
          [#decl g,
           XmlBuild.attr ("version", verStr),
           XmlBuild.attr ("creator", #creator gpx)]
          (metaNodes
           @ List.map (buildWaypoint g ver "wpt") (#waypoints gpx)
           @ List.map (buildRoute g ver) (#routes gpx)
           @ List.map (buildTrack g ver) (#tracks gpx)
           @ buildExtensions g (#extensions gpx))
    in
      XmlBuild.docWith
        {version = XmlName.V1_0,
         standalone = NONE,
         prolog = [],
         doctype = NONE,
         epilog = []}
        root
    end

  fun toStringWith (opts : write_options) (gpx : t) : string =
    let
      val doc = toXmlDoc opts gpx
    in
      if #pretty opts then
        let
          val pcfg : Xml.pretty_config = {
            indent = 2,
            writeXmlDecl = #writeXmlDecl opts,
            emptyElementSyntax = true,
            trimIgnorableWhitespace = true
          }
        in
          Xml.prettyWith pcfg 100 doc
        end
      else
        let
          val wcfg : Xml.write_config = {
            writeXmlDecl = #writeXmlDecl opts,
            emptyElementSyntax = true,
            escapeNonAscii = false
          }
        in
          Xml.write wcfg doc
        end
    end

  fun toString gpx = toStringWith defaultWriteOptions gpx

  fun writeFileWith opts path gpx = FileIo.writeTextAtomic (path, toStringWith opts gpx)
  fun writeFile path gpx = writeFileWith defaultWriteOptions path gpx

  (* ---- GeoGeom conversions ---- *)

  fun waypointToCoord (w : waypoint) : G.coord =
    let
      val mOpt =
        case #time w of
          NONE => NONE
        | SOME t => SOME (Real.fromLargeInt (DateTime.instantToEpochMillis t) / 1000.0)
    in
      {x = #lon w, y = #lat w, z = #ele w, m = mOpt}
    end

  fun waypointToGeom (w : waypoint) : G.t =
    G.withSrid (SOME 4326) (G.point (waypointToCoord w))

  fun routeToGeom (r : route) : G.t =
    let
      val cs = Vector.fromList (List.map waypointToCoord (#points r))
    in
      G.withSrid (SOME 4326) (G.lineString cs)
    end

  fun trackToGeom (trk : track) : G.t =
    case #segments trk of
      [seg] =>
        let
          val cs = Vector.fromList (List.map waypointToCoord (#points seg))
        in
          G.withSrid (SOME 4326) (G.lineString cs)
        end
    | segs =>
        let
          val ls = Vector.fromList (List.map (fn s => Vector.fromList (List.map waypointToCoord (#points s))) segs)
        in
          G.withSrid (SOME 4326) (G.multiLineString ls)
        end

  fun toGeoGeom (gpx : t) : G.t =
    let
      val wGeoms = List.map waypointToGeom (#waypoints gpx)
      val rGeoms = List.map routeToGeom (#routes gpx)
      val tGeoms = List.map trackToGeom (#tracks gpx)
      val all = wGeoms @ rGeoms @ tGeoms
    in
      case all of
        [] => G.make (SOME 4326) G.XY (G.GeometryCollection (Vector.fromList []))
      | [single] => single
      | _ => G.withSrid (SOME 4326) (G.geometryCollection (Vector.fromList all))
    end

  fun coordToWaypoint (c : G.coord) : waypoint =
    let
      val lon = #x c
      val lat = #y c
      val () = validateLatLon (lat, lon)
      val timeOpt =
        case #m c of
          NONE => NONE
        | SOME secs =>
            let val scaled = secs * 1000.0 in
              if not (Real.isFinite secs) orelse not (Real.isFinite scaled) then
                failFmt "non-finite M timestamp in GeoGeom coordinate"
              else
                let
                  val ms =
                    Real.toLargeInt IEEEReal.TO_NEAREST scaled
                    handle Overflow => failFmt "M timestamp out of range in GeoGeom coordinate"
                in
                  SOME (DateTime.instantFromEpochMillis ms
                    handle CivilDate.CalendarError msg => failFmtDet ("invalid M timestamp", msg))
                end
            end
    in
      {lat = lat,
       lon = lon,
       ele = #z c,
       time = timeOpt,
       magVar = NONE,
       geoidHeight = NONE,
       name = NONE,
       cmt = NONE,
       desc = NONE,
       src = NONE,
       links = [],
       sym = NONE,
       wptType = NONE,
       fix = NONE,
       sat = NONE,
       hdop = NONE,
       vdop = NONE,
       pdop = NONE,
       ageOfDgpsData = NONE,
       dgpsId = NONE,
       extensions = []}
    end

  fun appendGeom (nameOpt : string option, g : G.geom, wAcc, rAcc, tAcc) =
    case g of
      G.Point NONE => (wAcc, rAcc, tAcc)
    | G.Point (SOME c) =>
        let
          val w = coordToWaypoint c
          val w' = {
            lat = #lat w, lon = #lon w, ele = #ele w, time = #time w,
            magVar = #magVar w, geoidHeight = #geoidHeight w,
            name = nameOpt, cmt = #cmt w, desc = #desc w, src = #src w,
            links = #links w, sym = #sym w, wptType = #wptType w,
            fix = #fix w, sat = #sat w, hdop = #hdop w, vdop = #vdop w,
            pdop = #pdop w, ageOfDgpsData = #ageOfDgpsData w, dgpsId = #dgpsId w,
            extensions = #extensions w
          }
        in
          (w' :: wAcc, rAcc, tAcc)
        end
    | G.MultiPoint cs =>
        let
          val ws = Vector.foldl (fn (c, acc) => coordToWaypoint c :: acc) wAcc cs
        in
          (ws, rAcc, tAcc)
        end
    | G.LineString cs =>
        let
          val pts = Vector.foldr (fn (c, acc) => coordToWaypoint c :: acc) [] cs
          val trk : track = {
            name = nameOpt, cmt = NONE, desc = NONE, src = NONE, links = [],
            number = NONE, trkType = NONE, extensions = [],
            segments = [{points = pts, extensions = []}]
          }
        in
          (wAcc, rAcc, trk :: tAcc)
        end
    | G.MultiLineString ls =>
        let
          val segs = Vector.foldr (fn (cs, acc) =>
            {points = Vector.foldr (fn (c, a) => coordToWaypoint c :: a) [] cs,
             extensions = []} :: acc) [] ls
          val trk : track = {
            name = nameOpt, cmt = NONE, desc = NONE, src = NONE, links = [],
            number = NONE, trkType = NONE, extensions = [], segments = segs
          }
        in
          (wAcc, rAcc, trk :: tAcc)
        end
    | G.Polygon NONE => (wAcc, rAcc, tAcc)
    | G.Polygon (SOME {exterior, ...}) =>
        let
          val pts = Vector.foldr (fn (c, acc) => coordToWaypoint c :: acc) [] exterior
          val trk : track = {
            name = nameOpt, cmt = NONE, desc = NONE, src = NONE, links = [],
            number = NONE, trkType = NONE, extensions = [],
            segments = [{points = pts, extensions = []}]
          }
        in
          (wAcc, rAcc, trk :: tAcc)
        end
    | G.MultiPolygon ps =>
        let
          val segs = Vector.foldr (fn ({exterior, ...}, acc) =>
            {points = Vector.foldr (fn (c, a) => coordToWaypoint c :: a) [] exterior,
             extensions = []} :: acc) [] ps
          val trk : track = {
            name = nameOpt, cmt = NONE, desc = NONE, src = NONE, links = [],
            number = NONE, trkType = NONE, extensions = [], segments = segs
          }
        in
          (wAcc, rAcc, trk :: tAcc)
        end
    | G.GeometryCollection gs =>
        Vector.foldl (fn (sub, (wa, ra, ta)) => appendGeom (nameOpt, sub, wa, ra, ta))
          (wAcc, rAcc, tAcc) gs

  fun fromGeoGeom {creator, name} (g : G.t) : t =
    let
      val (wRev, rRev, tRev) = appendGeom (name, #geom g, [], [], [])
      val meta =
        case name of
          NONE => NONE
        | SOME n =>
            SOME {name = SOME n, desc = NONE, author = NONE, copyright = NONE,
                  links = [], time = NONE, keywords = NONE, bounds = NONE, extensions = []}
    in
      {version = V1_1,
       creator = creator,
       metadata = meta,
       waypoints = List.rev wRev,
       routes = List.rev rRev,
       tracks = List.rev tRev,
       extensions = []}
    end

  fun optProp (k, NONE, acc) = acc
    | optProp (k, SOME v, acc) = (k, v) :: acc

  fun toFeatures (gpx : t) : G.feature list =
    let
      val wFeats = List.map (fn w : waypoint =>
        let
          val props =
            optProp ("name", #name w,
            optProp ("desc", #desc w,
            optProp ("cmt", #cmt w,
            optProp ("sym", #sym w,
            optProp ("type", #wptType w, [("gpx_kind", "wpt")])))))
        in
          {id = #name w, geometry = SOME (waypointToGeom w), props = props}
        end) (#waypoints gpx)
      val rFeats = List.map (fn r : route =>
        let
          val props =
            optProp ("name", #name r,
            optProp ("desc", #desc r,
            optProp ("cmt", #cmt r,
            optProp ("type", #rteType r, [("gpx_kind", "rte")]))))
        in
          {id = #name r, geometry = SOME (routeToGeom r), props = props}
        end) (#routes gpx)
      val tFeats = List.map (fn trk : track =>
        let
          val props =
            optProp ("name", #name trk,
            optProp ("desc", #desc trk,
            optProp ("cmt", #cmt trk,
            optProp ("type", #trkType trk, [("gpx_kind", "trk")]))))
        in
          {id = #name trk, geometry = SOME (trackToGeom trk), props = props}
        end) (#tracks gpx)
    in
      wFeats @ rFeats @ tFeats
    end

  fun findProp (k, props : (string * string) list) : string option =
    Option.map #2 (List.find (fn (pk, _) => pk = k) props)

  fun fromFeatures {creator} (fs : G.feature list) : t =
    let
      fun step (f : G.feature, (wAcc, rAcc, tAcc)) =
        case #geometry f of
          NONE => (wAcc, rAcc, tAcc)
        | SOME g =>
            let
              val nameOpt =
                case findProp ("name", #props f) of
                  SOME n => SOME n
                | NONE => #id f
              val kindOpt = findProp ("gpx_kind", #props f)
            in
              case (kindOpt, #geom g) of
                (SOME "rte", G.LineString cs) =>
                  let
                    val pts = Vector.foldr (fn (c, acc) => coordToWaypoint c :: acc) [] cs
                    val r : route = {
                      name = nameOpt, cmt = findProp ("cmt", #props f),
                      desc = findProp ("desc", #props f), src = NONE, links = [],
                      number = NONE, rteType = findProp ("type", #props f),
                      extensions = [], points = pts
                    }
                  in
                    (wAcc, r :: rAcc, tAcc)
                  end
              | _ => appendGeom (nameOpt, #geom g, wAcc, rAcc, tAcc)
            end
      val (wRev, rRev, tRev) = List.foldl step ([], [], []) fs
    in
      {version = V1_1,
       creator = creator,
       metadata = NONE,
       waypoints = List.rev wRev,
       routes = List.rev rRev,
       tracks = List.rev tRev,
       extensions = []}
    end
end
