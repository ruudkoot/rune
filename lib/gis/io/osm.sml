(* OpenStreetMap .osm.pbf and .osm XML streaming reader, writer, and geometry
   assembler (docs/plans/lib/gis.md, M11).

   Implements: OSM *)
structure Osm :> OSM =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure PW = GisProtoWire
  structure IdMap = OrdMapFn (struct type ord_key = IntInf.int val compare = IntInf.compare end)

  datatype format = Pbf | OsmXml
  datatype compression = Raw | Zlib | Lz4 | Zstd
  datatype member_type = NodeMember | WayMember | RelationMember

  type info = {
    version : int option,
    timestamp : DateTime.instant option,
    changeset : IntInf.int option,
    uid : int option,
    user : string option,
    visible : bool option
  }

  type node = {
    id : IntInf.int,
    lat : real,
    lon : real,
    tags : (string * string) list,
    info : info option
  }

  type way = {
    id : IntInf.int,
    refs : IntInf.int vector,
    tags : (string * string) list,
    info : info option
  }

  type relation_member = {
    memberType : member_type,
    refId : IntInf.int,
    role : string
  }

  type relation = {
    id : IntInf.int,
    members : relation_member list,
    tags : (string * string) list,
    info : info option
  }

  type changeset = {
    id : IntInf.int,
    uid : int option,
    user : string option,
    createdAt : DateTime.instant option,
    closedAt : DateTime.instant option,
    openFlag : bool option,
    minLat : real option,
    minLon : real option,
    maxLat : real option,
    maxLon : real option,
    numChanges : int option,
    commentsCount : int option,
    tags : (string * string) list
  }

  type header_bbox = {
    left : real,
    right : real,
    top : real,
    bottom : real
  }

  type header = {
    bbox : header_bbox option,
    requiredFeatures : string list,
    optionalFeatures : string list,
    writingProgram : string option,
    source : string option,
    osmosisReplicationTimestamp : IntInf.int option,
    osmosisReplicationSeqNum : IntInf.int option,
    osmosisReplicationBaseUrl : string option
  }

  datatype element =
      NodeElem of node
    | WayElem of way
    | RelationElem of relation
    | ChangesetElem of changeset

  type document = {
    header : header option,
    nodes : node list,
    ways : way list,
    relations : relation list,
    changesets : changeset list
  }

  type read_options = {
    limits : L.limits,
    includeInfo : bool
  }

  type pbf_write_options = {
    compression : compression,
    useDenseNodes : bool,
    granularity : int,
    dateGranularity : int,
    blockSize : int
  }

  type xml_write_options = {
    pretty : bool,
    writeXmlDecl : bool,
    generator : string
  }

  val defaultReadOptions : read_options = {
    limits = L.defaults,
    includeInfo = true
  }

  val defaultPbfWriteOptions : pbf_write_options = {
    compression = Zlib,
    useDenseNodes = true,
    granularity = 100,
    dateGranularity = 1000,
    blockSize = 8000
  }

  val defaultXmlWriteOptions : xml_write_options = {
    pretty = false,
    writeXmlDecl = true,
    generator = "RuneGis/1.0"
  }

  val empty : document = {
    header = NONE,
    nodes = [],
    ways = [],
    relations = [],
    changesets = []
  }

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failLim msg = E.fail (E.LimitExceeded, msg)

  fun mapCompressErr (Deflate.CompressError {code, message, ...}) =
    if code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" orelse code = "LZ4-BLOCK-LIMIT" then failLim message
    else failFmt message
    | mapCompressErr ex = raise ex

  val maxPlatIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)

  fun clampInt (x : IntInf.int) : int =
    if IntInf.<= (x, IntInf.fromInt 0) then 0
    else if IntInf.>= (x, maxPlatIntInf) then IntInf.toInt maxPlatIntInf
    else IntInf.toInt x

  fun fmtIntInf (n : IntInf.int) : string =
    String.map (fn #"~" => #"-" | c => c) (IntInf.toString n)

  fun fmtInt (n : int) : string =
    String.map (fn #"~" => #"-" | c => c) (Int.toString n)

  fun checkLatLon (lat : real, lon : real) =
    if not (Real.isFinite lat andalso Real.isFinite lon) then
      failFmt "OSM coordinate must be finite"
    else if lat < ~90.0 orelse lat > 90.0 then
      failFmt ("OSM latitude out of [-90, 90]: " ^ Real.toString lat)
    else if lon < ~180.0 orelse lon > 180.0 then
      failFmt ("OSM longitude out of [-180, 180]: " ^ Real.toString lon)
    else ()

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      failFmt "non-finite floating-point value in OSM"
    else
      let
        val clean = if Real.abs x < 1.0e~12 then 0.0 else x
        val s = Real.fmt (StringCvt.FIX (SOME 7)) clean
        val fixed = String.map (fn #"~" => #"-" | c => c) s
        val sz = String.size fixed
        fun trim i =
          if i > 0 andalso String.sub (fixed, i - 1) = #"0" then trim (i - 1)
          else if i > 0 andalso String.sub (fixed, i - 1) = #"." then i - 1
          else i
        val out = String.substring (fixed, 0, trim sz)
      in
        if out = "-0" orelse out = "" then "0" else out
      end

  fun isAllDigits (s : string, i : int, stop : int) : bool =
    i < stop andalso
    let fun loop k = k >= stop orelse (Char.isDigit (String.sub (s, k)) andalso loop (k + 1))
    in loop i end

  fun parseRealStr (name : string, raw : string) : real =
    let
      val s = Ascii.trim raw
      val n = String.size s
      fun dig i = i < n andalso Char.isDigit (String.sub (s, i))
      fun skipDig i = if dig i then skipDig (i + 1) else i
    in
      if n = 0 then failFmt ("empty OSM real for " ^ name)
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
            failFmt ("invalid OSM real for " ^ name ^ ": " ^ s)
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
                    else failFmt ("invalid OSM real for " ^ name ^ ": " ^ s)
                  end
                else failFmt ("invalid OSM real for " ^ name ^ ": " ^ s)
              val s1 = (if neg then "~" else "") ^ intPart ^ fracPart ^ expPart
            in
              case Real.scan Substring.getc (Substring.full s1) of
                SOME (r, rest) =>
                  if Substring.isEmpty rest andalso Real.isFinite r then r
                  else failFmt ("non-finite OSM real for " ^ name)
              | NONE => failFmt ("invalid OSM real for " ^ name ^ ": " ^ s)
            end
        end
    end

  fun parseIntInfStr (name : string, raw : string) : IntInf.int =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n = 0 then failFmt ("empty OSM integer for " ^ name)
      else
        let
          val (neg, start) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if not (isAllDigits (s, start, n)) then
            failFmt ("invalid OSM integer for " ^ name ^ ": " ^ s)
          else
            let
              val digits = String.extract (s, start, NONE)
              val s1 = if neg then "~" ^ digits else digits
            in
              case IntInf.fromString s1 of
                SOME v => v
              | NONE => failFmt ("invalid OSM integer for " ^ name ^ ": " ^ s)
            end
        end
    end

  fun parseIntStr (name : string, raw : string) : int =
    let
      val v = parseIntInfStr (name, raw)
    in
      IntInf.toInt v
      handle Overflow => failFmt ("OSM integer overflow for " ^ name)
    end

  fun parseIsoTime (s : string) : DateTime.instant =
    CalendarFormat.fromRfc3339
      {leapMode = DateTime.ClampTo59_999999999, leapTable = DateTime.defaultIersLeapTable}
      s
    handle CivilDate.CalendarError msg => failFmt ("invalid OSM timestamp: " ^ msg)

  (* ---- PBF Decoding ---- *)

  val maxBlobHeaderBytes = 65536
  val maxBlobSpecBytes = 33554432

  fun parseBlobHeader (lim : L.limits, cur : PW.cursor) : string * int =
    let
      fun loop (c, typOpt, sizeOpt) =
        case PW.readTag lim c of
          NONE =>
            (case (typOpt, sizeOpt) of
               (SOME t, SOME sz) => (t, sz)
             | _ => failFmt "OSM BlobHeader missing required type or datasize")
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid wire type for BlobHeader.type"
            else
              let val (t, c2) = PW.readString lim c1
              in loop (c2, SOME t, sizeOpt) end
        | SOME (2, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid wire type for BlobHeader.indexdata"
            else
              let val (_, c2) = PW.readSubCursor lim c1
              in loop (c2, typOpt, sizeOpt) end
        | SOME (3, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid wire type for BlobHeader.datasize"
            else
              let
                val (sz, c2) = PW.readSigned32Int c1
                val _ =
                  if sz < 0 orelse sz > maxBlobSpecBytes then
                    failLim ("OSM BlobHeader datasize out of bounds: " ^ Int.toString sz)
                  else if IntInf.fromInt sz > #maxInputBytes lim then
                    failLim ("OSM BlobHeader datasize exceeds maxInputBytes: " ^ Int.toString sz)
                  else ()
              in
                loop (c2, typOpt, SOME sz)
              end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 1, wt, c1), typOpt, sizeOpt)
    in
      loop (cur, NONE, NONE)
    end

  fun decodeBlobPayload (lim : L.limits, blobBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val cur = PW.fromVector lim blobBytes
      fun loop (c, rawOpt, rawSizeOpt, zlibOpt, lz4Opt, zstdOpt) =
        case PW.readTag lim c of
          NONE => (rawOpt, rawSizeOpt, zlibOpt, lz4Opt, zstdOpt)
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid wire type for Blob.raw"
            else
              let val (v, c2) = PW.readBytes lim c1
              in loop (c2, SOME v, rawSizeOpt, zlibOpt, lz4Opt, zstdOpt) end
        | SOME (2, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid wire type for Blob.raw_size"
            else
              let
                val (sz, c2) = PW.readSigned32Int c1
                val _ =
                  if sz < 0 orelse sz > maxBlobSpecBytes then
                    failLim ("OSM Blob raw_size out of bounds: " ^ Int.toString sz)
                  else if IntInf.fromInt sz > #maxInputBytes lim then
                    failLim ("OSM Blob raw_size exceeds maxInputBytes: " ^ Int.toString sz)
                  else ()
              in
                loop (c2, rawOpt, SOME sz, zlibOpt, lz4Opt, zstdOpt)
              end
        | SOME (3, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid wire type for Blob.zlib_data"
            else
              let val (v, c2) = PW.readBytes lim c1
              in loop (c2, rawOpt, rawSizeOpt, SOME v, lz4Opt, zstdOpt) end
        | SOME (4, _, _) => failFmt "unsupported OSM PBF LZMA blob compression"
        | SOME (5, _, _) => failFmt "unsupported obsolete OSM PBF bzip2 blob compression"
        | SOME (6, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid wire type for Blob.lz4_data"
            else
              let val (v, c2) = PW.readBytes lim c1
              in loop (c2, rawOpt, rawSizeOpt, zlibOpt, SOME v, zstdOpt) end
        | SOME (7, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid wire type for Blob.zstd_data"
            else
              let val (v, c2) = PW.readBytes lim c1
              in loop (c2, rawOpt, rawSizeOpt, zlibOpt, lz4Opt, SOME v) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 1, wt, c1), rawOpt, rawSizeOpt, zlibOpt, lz4Opt, zstdOpt)
      val (rawOpt, rawSizeOpt, zlibOpt, lz4Opt, zstdOpt) =
        loop (cur, NONE, NONE, NONE, NONE, NONE)
      val maxPlatInt =
        case Int.maxInt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)
      fun clampInt x =
        IntInf.toInt (IntInf.min (maxPlatInt, IntInf.max (IntInf.fromInt 0, x)))
      val cap =
        case rawSizeOpt of
          SOME r => IntInf.min (IntInf.fromInt r, #maxInputBytes lim)
        | NONE => #maxInputBytes lim
      val capInt = clampInt cap
      val out =
        case (rawOpt, zlibOpt, lz4Opt, zstdOpt) of
          (SOME v, _, _, _) =>
            (L.checkInputBytes (lim, IntInf.fromInt (Word8Vector.length v)); v)
        | (_, SOME zv, _, _) =>
            (Zlib.decompressWith (SOME cap) zv
             handle ex => mapCompressErr ex)
        | (_, _, SOME lv, _) =>
            (if Lz4.isLz4 lv then
               Lz4.decompressWith
                 {maxOutput = SOME cap,
                  maxBlockSize = SOME capInt,
                  verifyChecksums = true} lv
             else
               Lz4.decompressBlock {data = lv, maxOutput = SOME capInt}
             handle ex => mapCompressErr ex)
        | (_, _, _, SOME sv) =>
            (Zstd.decompressWith
               {maxOutput = SOME cap,
                maxWindowBytes = SOME cap,
                multiFrame = true} sv
             handle ex => mapCompressErr ex)
        | (NONE, NONE, NONE, NONE) =>
            failFmt "OSM Blob contains no data payload"
      val _ =
        case rawSizeOpt of
          SOME r =>
            if Word8Vector.length out <> r then
              failFmt "OSM Blob decompressed length does not match raw_size"
            else ()
        | NONE => ()
    in
      out
    end

  fun parseHeaderBBox (lim : L.limits, cur : PW.cursor) : header_bbox =
    let
      fun loop (c, l, r, t, b) =
        case PW.readTag lim c of
          NONE =>
            (case (l, r, t, b) of
               (SOME lv, SOME rv, SOME tv, SOME bv) =>
                 (checkLatLon (bv, lv);
                  checkLatLon (tv, rv);
                  if bv > tv then failFmt "OSM HeaderBBox bottom exceeds top" else ();
                  {left = lv, right = rv, top = tv, bottom = bv})
             | _ => failFmt "OSM HeaderBBox missing bounds")
        | SOME (1, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid HeaderBBox.left"
            else let val (v, c2) = PW.readSint64 c1 in loop (c2, SOME (1.0e~9 * Real.fromLargeInt v), r, t, b) end
        | SOME (2, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid HeaderBBox.right"
            else let val (v, c2) = PW.readSint64 c1 in loop (c2, l, SOME (1.0e~9 * Real.fromLargeInt v), t, b) end
        | SOME (3, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid HeaderBBox.top"
            else let val (v, c2) = PW.readSint64 c1 in loop (c2, l, r, SOME (1.0e~9 * Real.fromLargeInt v), b) end
        | SOME (4, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid HeaderBBox.bottom"
            else let val (v, c2) = PW.readSint64 c1 in loop (c2, l, r, t, SOME (1.0e~9 * Real.fromLargeInt v)) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 2, wt, c1), l, r, t, b)
    in
      loop (cur, NONE, NONE, NONE, NONE)
    end

  fun parseHeaderBlock (lim : L.limits, payload : Word8Vector.vector) : header =
    let
      val cur = PW.fromVector lim payload
      fun loop (c, bbox, reqs, opts, wp, src, repTs, repSeq, repUrl) =
        case PW.readTag lim c of
          NONE =>
            {bbox = bbox,
             requiredFeatures = List.rev reqs,
             optionalFeatures = List.rev opts,
             writingProgram = wp,
             source = src,
             osmosisReplicationTimestamp = repTs,
             osmosisReplicationSeqNum = repSeq,
             osmosisReplicationBaseUrl = repUrl}
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid HeaderBlock.bbox"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val bb = parseHeaderBBox (lim, sub)
              in
                loop (c2, SOME bb, reqs, opts, wp, src, repTs, repSeq, repUrl)
              end
        | SOME (4, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid HeaderBlock.required_features"
            else
              let val (s, c2) = PW.readString lim c1
              in loop (c2, bbox, s :: reqs, opts, wp, src, repTs, repSeq, repUrl) end
        | SOME (5, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid HeaderBlock.optional_features"
            else
              let val (s, c2) = PW.readString lim c1
              in loop (c2, bbox, reqs, s :: opts, wp, src, repTs, repSeq, repUrl) end
        | SOME (16, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid HeaderBlock.writingprogram"
            else
              let val (s, c2) = PW.readString lim c1
              in loop (c2, bbox, reqs, opts, SOME s, src, repTs, repSeq, repUrl) end
        | SOME (17, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid HeaderBlock.source"
            else
              let val (s, c2) = PW.readString lim c1
              in loop (c2, bbox, reqs, opts, wp, SOME s, repTs, repSeq, repUrl) end
        | SOME (32, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid HeaderBlock.osmosis_replication_timestamp"
            else
              let val (v, c2) = PW.readSigned64 c1
              in loop (c2, bbox, reqs, opts, wp, src, SOME v, repSeq, repUrl) end
        | SOME (33, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid HeaderBlock.osmosis_replication_sequence_number"
            else
              let val (v, c2) = PW.readSigned64 c1
              in loop (c2, bbox, reqs, opts, wp, src, repTs, SOME v, repUrl) end
        | SOME (34, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid HeaderBlock.osmosis_replication_base_url"
            else
              let val (s, c2) = PW.readString lim c1
              in loop (c2, bbox, reqs, opts, wp, src, repTs, repSeq, SOME s) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 1, wt, c1), bbox, reqs, opts, wp, src, repTs, repSeq, repUrl)
    in
      loop (cur, NONE, [], [], NONE, NONE, NONE, NONE, NONE)
    end

  fun lookupStr (st : string vector, idx : int) : string =
    if idx < 0 orelse idx >= Vector.length st then
      failFmt ("OSM stringtable index out of bounds: " ^ Int.toString idx)
    else Vector.sub (st, idx)

  fun pairTags (st : string vector, ks : int list, vs : int list) : (string * string) list =
    let
      fun go ([], [], acc) = List.rev acc
        | go (k :: kr, v :: vr, acc) =
            go (kr, vr, (lookupStr (st, k), lookupStr (st, v)) :: acc)
        | go _ = failFmt "OSM primitive keys/vals array length mismatch"
    in
      go (ks, vs, [])
    end

  fun instantFromUnits (t : IntInf.int, dateGran : int) : DateTime.instant =
    DateTime.instantFromEpochMillis (t * IntInf.fromInt dateGran)
    handle CivilDate.CalendarError msg => failFmt ("OSM PBF timestamp out of range: " ^ msg)

  fun parseInfo (lim : L.limits, st : string vector, dateGran : int, cur : PW.cursor) : info =
    let
      fun loop (c, ver, ts, cs, uid, usid, vis) =
        case PW.readTag lim c of
          NONE =>
            {version = ver,
             timestamp = Option.map (fn t => instantFromUnits (t, dateGran)) ts,
             changeset = cs,
             uid = uid,
             user = Option.map (fn idx => lookupStr (st, idx)) usid,
             visible = vis}
        | SOME (1, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Info.version"
            else let val (v, c2) = PW.readSigned32Int c1 in loop (c2, SOME v, ts, cs, uid, usid, vis) end
        | SOME (2, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Info.timestamp"
            else let val (v, c2) = PW.readSigned64 c1 in loop (c2, ver, SOME v, cs, uid, usid, vis) end
        | SOME (3, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Info.changeset"
            else let val (v, c2) = PW.readSigned64 c1 in loop (c2, ver, ts, SOME v, uid, usid, vis) end
        | SOME (4, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Info.uid"
            else let val (v, c2) = PW.readSigned32Int c1 in loop (c2, ver, ts, cs, SOME v, usid, vis) end
        | SOME (5, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Info.user_sid"
            else let val (v, c2) = PW.readVarintInt c1 in loop (c2, ver, ts, cs, uid, SOME v, vis) end
        | SOME (6, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Info.visible"
            else let val (v, c2) = PW.readBool c1 in loop (c2, ver, ts, cs, uid, usid, SOME v) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 3, wt, c1), ver, ts, cs, uid, usid, vis)
    in
      loop (cur, NONE, NONE, NONE, NONE, NONE, NONE)
    end

  fun parseStringTable (lim : L.limits, cur : PW.cursor) : string vector =
    let
      val maxEntries = clampInt (IntInf.fromInt (Int.max (#maxCoords lim, #maxParts lim)) * IntInf.fromInt 2 + IntInf.fromInt 256)
      fun loop (c, count, acc) =
        case PW.readTag lim c of
          NONE => Vector.fromList (List.rev acc)
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid StringTable.s"
            else if count >= maxEntries then failLim "OSM StringTable entries exceed limit"
            else
              let val (s, c2) = PW.readString lim c1
              in loop (c2, count + 1, s :: acc) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 2, wt, c1), count, acc)
    in
      loop (cur, 0, [])
    end

  fun parsePbfNode (opts : read_options, st, gran, dateGran, latOff, lonOff, cur : PW.cursor) : node =
    let
      val lim = #limits opts
      val maxT = Int.max (#maxParts lim, 256)
      fun loop (c, idOpt, ks, kCnt, vs, vCnt, infoOpt, latOpt, lonOpt) =
        case PW.readTag lim c of
          NONE =>
            (case (idOpt, latOpt, lonOpt) of
               (SOME id, SOME rawLat, SOME rawLon) =>
                 let
                   val lat = 1.0e~9 * Real.fromLargeInt (latOff + IntInf.fromInt gran * rawLat)
                   val lon = 1.0e~9 * Real.fromLargeInt (lonOff + IntInf.fromInt gran * rawLon)
                   val _ = checkLatLon (lat, lon)
                 in
                   {id = id, lat = lat, lon = lon,
                    tags = pairTags (st, List.rev ks, List.rev vs),
                    info = if #includeInfo opts then infoOpt else NONE}
                 end
             | _ => failFmt "OSM PBF Node missing id, lat, or lon")
        | SOME (1, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Node.id"
            else let val (v, c2) = PW.readSint64 c1 in loop (c2, SOME v, ks, kCnt, vs, vCnt, infoOpt, latOpt, lonOpt) end
        | SOME (2, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxT - kCnt
                val _ = if rem <= 0 then failLim "OSM Node keys count exceeds limit" else ()
                val (xs, c2) = PW.readPackedU32Ints (lim, rem, c1)
              in loop (c2, idOpt, List.revAppend (xs, ks), kCnt + length xs, vs, vCnt, infoOpt, latOpt, lonOpt) end
            else if wt = PW.wireVarint then
              if kCnt >= maxT then failLim "OSM Node keys count exceeds limit"
              else
                let val (x, c2) = PW.readVarintInt c1
                in loop (c2, idOpt, x :: ks, kCnt + 1, vs, vCnt, infoOpt, latOpt, lonOpt) end
            else failFmt "invalid Node.keys"
        | SOME (3, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxT - vCnt
                val _ = if rem <= 0 then failLim "OSM Node vals count exceeds limit" else ()
                val (xs, c2) = PW.readPackedU32Ints (lim, rem, c1)
              in loop (c2, idOpt, ks, kCnt, List.revAppend (xs, vs), vCnt + length xs, infoOpt, latOpt, lonOpt) end
            else if wt = PW.wireVarint then
              if vCnt >= maxT then failLim "OSM Node vals count exceeds limit"
              else
                let val (x, c2) = PW.readVarintInt c1
                in loop (c2, idOpt, ks, kCnt, x :: vs, vCnt + 1, infoOpt, latOpt, lonOpt) end
            else failFmt "invalid Node.vals"
        | SOME (4, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid Node.info"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val inf = if #includeInfo opts then SOME (parseInfo (lim, st, dateGran, sub)) else NONE
              in
                loop (c2, idOpt, ks, kCnt, vs, vCnt, inf, latOpt, lonOpt)
              end
        | SOME (8, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Node.lat"
            else let val (v, c2) = PW.readSint64 c1 in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, SOME v, lonOpt) end
        | SOME (9, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Node.lon"
            else let val (v, c2) = PW.readSint64 c1 in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, latOpt, SOME v) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 3, wt, c1), idOpt, ks, kCnt, vs, vCnt, infoOpt, latOpt, lonOpt)
    in
      loop (cur, NONE, [], 0, [], 0, NONE, NONE, NONE)
    end

  fun safeIntFromInf (name : string) (x : IntInf.int) : int =
    IntInf.toInt x
    handle Overflow => failFmt ("OSM integer overflow in " ^ name)

  fun parseDenseInfo (lim : L.limits, cur : PW.cursor) =
    let
      val maxN = #maxCoords lim
      fun loop (c, versRev, vCnt, tssRev, tCnt, cssRev, cCnt, uidsRev, uCnt, usidsRev, sCnt, vissRev, bCnt) =
        case PW.readTag lim c of
          NONE => (List.rev versRev, List.rev tssRev, List.rev cssRev,
                   List.rev uidsRev, List.rev usidsRev, List.rev vissRev)
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseInfo.version"
            else
              let
                val rem = maxN - vCnt
                val _ = if rem <= 0 then failLim "OSM DenseInfo.version exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedSignedInts (lim, rem, c1)
              in loop (c2, List.revAppend (xs, versRev), vCnt + length xs, tssRev, tCnt, cssRev, cCnt, uidsRev, uCnt, usidsRev, sCnt, vissRev, bCnt) end
        | SOME (2, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseInfo.timestamp"
            else
              let
                val rem = maxN - tCnt
                val _ = if rem <= 0 then failLim "OSM DenseInfo.timestamp exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedSints (lim, rem, c1)
              in loop (c2, versRev, vCnt, List.revAppend (xs, tssRev), tCnt + length xs, cssRev, cCnt, uidsRev, uCnt, usidsRev, sCnt, vissRev, bCnt) end
        | SOME (3, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseInfo.changeset"
            else
              let
                val rem = maxN - cCnt
                val _ = if rem <= 0 then failLim "OSM DenseInfo.changeset exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedSints (lim, rem, c1)
              in loop (c2, versRev, vCnt, tssRev, tCnt, List.revAppend (xs, cssRev), cCnt + length xs, uidsRev, uCnt, usidsRev, sCnt, vissRev, bCnt) end
        | SOME (4, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseInfo.uid"
            else
              let
                val rem = maxN - uCnt
                val _ = if rem <= 0 then failLim "OSM DenseInfo.uid exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedSints (lim, rem, c1)
              in loop (c2, versRev, vCnt, tssRev, tCnt, cssRev, cCnt, List.revAppend (xs, uidsRev), uCnt + length xs, usidsRev, sCnt, vissRev, bCnt) end
        | SOME (5, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseInfo.user_sid"
            else
              let
                val rem = maxN - sCnt
                val _ = if rem <= 0 then failLim "OSM DenseInfo.user_sid exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedSints (lim, rem, c1)
              in loop (c2, versRev, vCnt, tssRev, tCnt, cssRev, cCnt, uidsRev, uCnt, List.revAppend (xs, usidsRev), sCnt + length xs, vissRev, bCnt) end
        | SOME (6, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseInfo.visible"
            else
              let
                val rem = maxN - bCnt
                val _ = if rem <= 0 then failLim "OSM DenseInfo.visible exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedBools (lim, rem, c1)
              in loop (c2, versRev, vCnt, tssRev, tCnt, cssRev, cCnt, uidsRev, uCnt, usidsRev, sCnt, List.revAppend (xs, vissRev), bCnt + length xs) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 4, wt, c1), versRev, vCnt, tssRev, tCnt, cssRev, cCnt, uidsRev, uCnt, usidsRev, sCnt, vissRev, bCnt)
    in
      loop (cur, [], 0, [], 0, [], 0, [], 0, [], 0, [], 0)
    end

  fun parseDenseNodes (opts : read_options, st, gran, dateGran, latOff, lonOff, cur : PW.cursor) : element list =
    let
      val lim = #limits opts
      val maxN = #maxCoords lim
      val maxKv = clampInt (IntInf.fromInt maxN * IntInf.fromInt 2 + IntInf.fromInt 4096)
      fun loop (c, idsRev, idCnt, dinfoOpt, latsRev, latCnt, lonsRev, lonCnt, kvsRev, kvCnt) =
        case PW.readTag lim c of
          NONE => (List.rev idsRev, dinfoOpt, List.rev latsRev, List.rev lonsRev, List.rev kvsRev)
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseNodes.id"
            else
              let
                val rem = maxN - idCnt
                val _ = if rem <= 0 then failLim "OSM DenseNodes.id exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedSints (lim, rem, c1)
              in loop (c2, List.revAppend (xs, idsRev), idCnt + length xs, dinfoOpt, latsRev, latCnt, lonsRev, lonCnt, kvsRev, kvCnt) end
        | SOME (5, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseNodes.denseinfo"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val di = if #includeInfo opts then SOME (parseDenseInfo (lim, sub)) else NONE
              in
                loop (c2, idsRev, idCnt, di, latsRev, latCnt, lonsRev, lonCnt, kvsRev, kvCnt)
              end
        | SOME (8, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseNodes.lat"
            else
              let
                val rem = maxN - latCnt
                val _ = if rem <= 0 then failLim "OSM DenseNodes.lat exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedSints (lim, rem, c1)
              in loop (c2, idsRev, idCnt, dinfoOpt, List.revAppend (xs, latsRev), latCnt + length xs, lonsRev, lonCnt, kvsRev, kvCnt) end
        | SOME (9, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseNodes.lon"
            else
              let
                val rem = maxN - lonCnt
                val _ = if rem <= 0 then failLim "OSM DenseNodes.lon exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedSints (lim, rem, c1)
              in loop (c2, idsRev, idCnt, dinfoOpt, latsRev, latCnt, List.revAppend (xs, lonsRev), lonCnt + length xs, kvsRev, kvCnt) end
        | SOME (10, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid DenseNodes.keys_vals"
            else
              let
                val rem = maxKv - kvCnt
                val _ = if rem <= 0 then failLim "OSM DenseNodes.keys_vals exceeds limit" else ()
                val (xs, c2) = PW.readPackedSignedInts (lim, rem, c1)
              in loop (c2, idsRev, idCnt, dinfoOpt, latsRev, latCnt, lonsRev, lonCnt, List.revAppend (xs, kvsRev), kvCnt + length xs) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 3, wt, c1), idsRev, idCnt, dinfoOpt, latsRev, latCnt, lonsRev, lonCnt, kvsRev, kvCnt)
      val (ids, dinfoOpt, lats, lons, kvs) = loop (cur, [], 0, NONE, [], 0, [], 0, [], 0)
      fun takeNodeTags ([], []) = ([], [])
        | takeNodeTags ([], _ :: _) = failFmt "OSM DenseNodes keys_vals missing 0 separator"
        | takeNodeTags (0 :: rest, acc) = (List.rev acc, rest)
        | takeNodeTags (k :: v :: rest, acc) =
            takeNodeTags (rest, (lookupStr (st, k), lookupStr (st, v)) :: acc)
        | takeNodeTags ([_], _) = failFmt "OSM DenseNodes keys_vals truncated before 0 separator"
      fun build ([], [], [], _, _, _, _, _, _, _, _, acc) = List.rev acc
        | build (idD :: idR, latD :: latR, lonD :: lonR, kvList,
                 prevId, prevLat, prevLon,
                 (vers, tss, css, uids, usids, viss),
                 prevTs, prevCs, (prevUid : IntInf.int, prevUsid : IntInf.int), acc) =
            let
              val nid = prevId + idD
              val nlatRaw = prevLat + latD
              val nlonRaw = prevLon + lonD
              val lat = 1.0e~9 * Real.fromLargeInt (latOff + IntInf.fromInt gran * nlatRaw)
              val lon = 1.0e~9 * Real.fromLargeInt (lonOff + IntInf.fromInt gran * nlonRaw)
              val _ = checkLatLon (lat, lon)
              val (tags, kvNext) =
                case kvList of
                  [] => ([], [])
                | _ => takeNodeTags (kvList, [])
              val (verOpt, versR) = case vers of v :: r => (SOME v, r) | [] => (NONE, [])
              val (tsVal, tsR) = case tss of t :: r => (SOME (prevTs + t), r) | [] => (NONE, [])
              val (csVal, csR) = case css of c :: r => (SOME (prevCs + c), r) | [] => (NONE, [])
              val (uidValInf, uidR) = case uids of u :: r => (SOME (prevUid + u), r) | [] => (NONE, [])
              val (usidValInf, usidR) = case usids of s :: r => (SOME (prevUsid + s), r) | [] => (NONE, [])
              val (visOpt, visR) = case viss of b :: r => (SOME b, r) | [] => (NONE, [])
              val uidVal = Option.map (safeIntFromInf "uid") uidValInf
              val usidVal = Option.map (safeIntFromInf "user_sid") usidValInf
              val hasAnyInfo =
                isSome verOpt orelse isSome tsVal orelse isSome csVal
                orelse isSome uidVal orelse isSome usidVal orelse isSome visOpt
              val infoOpt =
                if #includeInfo opts andalso hasAnyInfo then
                  SOME {
                    version = verOpt,
                    timestamp = Option.map (fn t => instantFromUnits (t, dateGran)) tsVal,
                    changeset = csVal,
                    uid = uidVal,
                    user = Option.map (fn s => lookupStr (st, s)) usidVal,
                    visible = visOpt
                  }
                else NONE
              val node : node = {id = nid, lat = lat, lon = lon, tags = tags, info = infoOpt}
            in
              build (idR, latR, lonR, kvNext,
                     nid, nlatRaw, nlonRaw,
                     (versR, tsR, csR, uidR, usidR, visR),
                     Option.getOpt (tsVal, prevTs),
                     Option.getOpt (csVal, prevCs),
                     (Option.getOpt (uidValInf, prevUid), Option.getOpt (usidValInf, prevUsid)),
                     NodeElem node :: acc)
            end
        | build _ = failFmt "OSM DenseNodes id/lat/lon array length mismatch"
      val di =
        case dinfoOpt of
          SOME x => x
        | NONE => ([], [], [], [], [], [])
    in
      build (ids, lats, lons, kvs,
             IntInf.fromInt 0, IntInf.fromInt 0, IntInf.fromInt 0,
             di, IntInf.fromInt 0, IntInf.fromInt 0, (IntInf.fromInt 0, IntInf.fromInt 0), [])
    end

  fun parsePbfWay (opts : read_options, st, dateGran, cur : PW.cursor) : way =
    let
      val lim = #limits opts
      val maxN = #maxCoords lim
      val maxT = Int.max (#maxParts lim, 256)
      fun deltaDecode (xs : IntInf.int list) : IntInf.int vector =
        let
          fun go ([], _, acc) = Vector.fromList (List.rev acc)
            | go (d :: rest, prev, acc) =
                let val curVal = prev + d
                in go (rest, curVal, curVal :: acc) end
        in
          go (xs, IntInf.fromInt 0, [])
        end
      fun loop (c, idOpt, ks, kCnt, vs, vCnt, infoOpt, refsRev, refCnt) =
        case PW.readTag lim c of
          NONE =>
            (case idOpt of
               SOME id =>
                 {id = id,
                  refs = deltaDecode (List.rev refsRev),
                  tags = pairTags (st, List.rev ks, List.rev vs),
                  info = if #includeInfo opts then infoOpt else NONE}
             | NONE => failFmt "OSM PBF Way missing id")
        | SOME (1, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Way.id"
            else let val (v, c2) = PW.readSigned64 c1 in loop (c2, SOME v, ks, kCnt, vs, vCnt, infoOpt, refsRev, refCnt) end
        | SOME (2, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxT - kCnt
                val _ = if rem <= 0 then failLim "OSM Way keys count exceeds limit" else ()
                val (xs, c2) = PW.readPackedU32Ints (lim, rem, c1)
              in loop (c2, idOpt, List.revAppend (xs, ks), kCnt + length xs, vs, vCnt, infoOpt, refsRev, refCnt) end
            else if wt = PW.wireVarint then
              if kCnt >= maxT then failLim "OSM Way keys count exceeds limit"
              else
                let val (x, c2) = PW.readVarintInt c1
                in loop (c2, idOpt, x :: ks, kCnt + 1, vs, vCnt, infoOpt, refsRev, refCnt) end
            else failFmt "invalid Way.keys"
        | SOME (3, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxT - vCnt
                val _ = if rem <= 0 then failLim "OSM Way vals count exceeds limit" else ()
                val (xs, c2) = PW.readPackedU32Ints (lim, rem, c1)
              in loop (c2, idOpt, ks, kCnt, List.revAppend (xs, vs), vCnt + length xs, infoOpt, refsRev, refCnt) end
            else if wt = PW.wireVarint then
              if vCnt >= maxT then failLim "OSM Way vals count exceeds limit"
              else
                let val (x, c2) = PW.readVarintInt c1
                in loop (c2, idOpt, ks, kCnt, x :: vs, vCnt + 1, infoOpt, refsRev, refCnt) end
            else failFmt "invalid Way.vals"
        | SOME (4, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid Way.info"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val inf = if #includeInfo opts then SOME (parseInfo (lim, st, dateGran, sub)) else NONE
              in
                loop (c2, idOpt, ks, kCnt, vs, vCnt, inf, refsRev, refCnt)
              end
        | SOME (8, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxN - refCnt
                val _ = if rem <= 0 then failLim "OSM Way refs count exceeds maxCoords" else ()
                val (xs, c2) = PW.readPackedSints (lim, rem, c1)
              in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, List.revAppend (xs, refsRev), refCnt + length xs) end
            else if wt = PW.wireVarint then
              if refCnt >= maxN then failLim "OSM Way refs count exceeds maxCoords"
              else
                let val (x, c2) = PW.readSint64 c1
                in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, x :: refsRev, refCnt + 1) end
            else failFmt "invalid Way.refs"
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 3, wt, c1), idOpt, ks, kCnt, vs, vCnt, infoOpt, refsRev, refCnt)
    in
      loop (cur, NONE, [], 0, [], 0, NONE, [], 0)
    end

  fun parsePbfRelation (opts : read_options, st, dateGran, cur : PW.cursor) : relation =
    let
      val lim = #limits opts
      val maxM = #maxParts lim
      val maxT = Int.max (#maxParts lim, 256)
      fun decodeMemType 0 = NodeMember
        | decodeMemType 1 = WayMember
        | decodeMemType 2 = RelationMember
        | decodeMemType t = failFmt ("unknown OSM Relation member type: " ^ Int.toString t)
      fun buildMembers ([], [], [], _, acc) = List.rev acc
        | buildMembers (r :: rs, d :: ds, t :: ts, prev, acc) =
            let
              val mid = prev + d
              val mem : relation_member = {
                memberType = decodeMemType t,
                refId = mid,
                role = lookupStr (st, r)
              }
            in
              buildMembers (rs, ds, ts, mid, mem :: acc)
            end
        | buildMembers _ = failFmt "OSM Relation roles_sid/memids/types length mismatch"
      fun loop (c, idOpt, ks, kCnt, vs, vCnt, infoOpt, rolesRev, rCnt, memidsRev, mCnt, typesRev, tCnt) =
        case PW.readTag lim c of
          NONE =>
            (case idOpt of
               SOME id =>
                 {id = id,
                  members = buildMembers (List.rev rolesRev, List.rev memidsRev, List.rev typesRev, IntInf.fromInt 0, []),
                  tags = pairTags (st, List.rev ks, List.rev vs),
                  info = if #includeInfo opts then infoOpt else NONE}
             | NONE => failFmt "OSM PBF Relation missing id")
        | SOME (1, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid Relation.id"
            else let val (v, c2) = PW.readSigned64 c1 in loop (c2, SOME v, ks, kCnt, vs, vCnt, infoOpt, rolesRev, rCnt, memidsRev, mCnt, typesRev, tCnt) end
        | SOME (2, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxT - kCnt
                val _ = if rem <= 0 then failLim "OSM Relation keys count exceeds limit" else ()
                val (xs, c2) = PW.readPackedU32Ints (lim, rem, c1)
              in loop (c2, idOpt, List.revAppend (xs, ks), kCnt + length xs, vs, vCnt, infoOpt, rolesRev, rCnt, memidsRev, mCnt, typesRev, tCnt) end
            else if wt = PW.wireVarint then
              if kCnt >= maxT then failLim "OSM Relation keys count exceeds limit"
              else
                let val (x, c2) = PW.readVarintInt c1
                in loop (c2, idOpt, x :: ks, kCnt + 1, vs, vCnt, infoOpt, rolesRev, rCnt, memidsRev, mCnt, typesRev, tCnt) end
            else failFmt "invalid Relation.keys"
        | SOME (3, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxT - vCnt
                val _ = if rem <= 0 then failLim "OSM Relation vals count exceeds limit" else ()
                val (xs, c2) = PW.readPackedU32Ints (lim, rem, c1)
              in loop (c2, idOpt, ks, kCnt, List.revAppend (xs, vs), vCnt + length xs, infoOpt, rolesRev, rCnt, memidsRev, mCnt, typesRev, tCnt) end
            else if wt = PW.wireVarint then
              if vCnt >= maxT then failLim "OSM Relation vals count exceeds limit"
              else
                let val (x, c2) = PW.readVarintInt c1
                in loop (c2, idOpt, ks, kCnt, x :: vs, vCnt + 1, infoOpt, rolesRev, rCnt, memidsRev, mCnt, typesRev, tCnt) end
            else failFmt "invalid Relation.vals"
        | SOME (4, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid Relation.info"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val inf = if #includeInfo opts then SOME (parseInfo (lim, st, dateGran, sub)) else NONE
              in
                loop (c2, idOpt, ks, kCnt, vs, vCnt, inf, rolesRev, rCnt, memidsRev, mCnt, typesRev, tCnt)
              end
        | SOME (8, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxM - rCnt
                val _ = if rem <= 0 then failLim "OSM Relation roles count exceeds maxParts" else ()
                val (xs, c2) = PW.readPackedSignedInts (lim, rem, c1)
              in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, List.revAppend (xs, rolesRev), rCnt + length xs, memidsRev, mCnt, typesRev, tCnt) end
            else if wt = PW.wireVarint then
              if rCnt >= maxM then failLim "OSM Relation roles count exceeds maxParts"
              else
                let val (x, c2) = PW.readSigned32Int c1
                in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, x :: rolesRev, rCnt + 1, memidsRev, mCnt, typesRev, tCnt) end
            else failFmt "invalid Relation.roles_sid"
        | SOME (9, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxM - mCnt
                val _ = if rem <= 0 then failLim "OSM Relation memids count exceeds maxParts" else ()
                val (xs, c2) = PW.readPackedSints (lim, rem, c1)
              in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, rolesRev, rCnt, List.revAppend (xs, memidsRev), mCnt + length xs, typesRev, tCnt) end
            else if wt = PW.wireVarint then
              if mCnt >= maxM then failLim "OSM Relation memids count exceeds maxParts"
              else
                let val (x, c2) = PW.readSint64 c1
                in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, rolesRev, rCnt, x :: memidsRev, mCnt + 1, typesRev, tCnt) end
            else failFmt "invalid Relation.memids"
        | SOME (10, wt, c1) =>
            if wt = PW.wireBytes then
              let
                val rem = maxM - tCnt
                val _ = if rem <= 0 then failLim "OSM Relation types count exceeds maxParts" else ()
                val (xs, c2) = PW.readPackedU32Ints (lim, rem, c1)
              in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, rolesRev, rCnt, memidsRev, mCnt, List.revAppend (xs, typesRev), tCnt + length xs) end
            else if wt = PW.wireVarint then
              if tCnt >= maxM then failLim "OSM Relation types count exceeds maxParts"
              else
                let val (x, c2) = PW.readVarintInt c1
                in loop (c2, idOpt, ks, kCnt, vs, vCnt, infoOpt, rolesRev, rCnt, memidsRev, mCnt, x :: typesRev, tCnt + 1) end
            else failFmt "invalid Relation.types"
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 3, wt, c1), idOpt, ks, kCnt, vs, vCnt, infoOpt, rolesRev, rCnt, memidsRev, mCnt, typesRev, tCnt)
    in
      loop (cur, NONE, [], 0, [], 0, NONE, [], 0, [], 0, [], 0)
    end

  fun parsePbfChangeset (lim : L.limits, cur : PW.cursor) : changeset =
    let
      fun loop (c, idOpt) =
        case PW.readTag lim c of
          NONE =>
            (case idOpt of
               SOME id =>
                 {id = id, uid = NONE, user = NONE, createdAt = NONE, closedAt = NONE,
                  openFlag = NONE, minLat = NONE, minLon = NONE, maxLat = NONE, maxLon = NONE,
                  numChanges = NONE, commentsCount = NONE, tags = []}
             | NONE => failFmt "OSM PBF ChangeSet missing id")
        | SOME (1, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid ChangeSet.id"
            else let val (v, c2) = PW.readSigned64 c1 in loop (c2, SOME v) end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 3, wt, c1), idOpt)
    in
      loop (cur, NONE)
    end

  fun parsePrimitiveGroup (opts : read_options, st, gran, dateGran, latOff, lonOff, cur : PW.cursor) : element list =
    let
      val lim = #limits opts
      fun loop (c, acc) =
        case PW.readTag lim c of
          NONE => List.rev acc
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid PrimitiveGroup.nodes"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val elem = NodeElem (parsePbfNode (opts, st, gran, dateGran, latOff, lonOff, sub))
              in
                loop (c2, elem :: acc)
              end
        | SOME (2, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid PrimitiveGroup.dense"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val elems = parseDenseNodes (opts, st, gran, dateGran, latOff, lonOff, sub)
              in
                loop (c2, List.revAppend (elems, acc))
              end
        | SOME (3, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid PrimitiveGroup.ways"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val elem = WayElem (parsePbfWay (opts, st, dateGran, sub))
              in
                loop (c2, elem :: acc)
              end
        | SOME (4, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid PrimitiveGroup.relations"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val elem = RelationElem (parsePbfRelation (opts, st, dateGran, sub))
              in
                loop (c2, elem :: acc)
              end
        | SOME (5, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid PrimitiveGroup.changesets"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val elem = ChangesetElem (parsePbfChangeset (lim, sub))
              in
                loop (c2, elem :: acc)
              end
        | SOME (_, wt, c1) =>
            loop (PW.skipField (lim, 2, wt, c1), acc)
    in
      loop (cur, [])
    end

  fun parsePrimitiveBlock (opts : read_options, payload : Word8Vector.vector) : element list =
    let
      val lim = #limits opts
      val cur = PW.fromVector lim payload
      fun collect (c, stOpt, groupsRev, gran, dateGran, latOff, lonOff) =
        case PW.readTag lim c of
          NONE => (stOpt, List.rev groupsRev, gran, dateGran, latOff, lonOff)
        | SOME (1, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid PrimitiveBlock.stringtable"
            else
              let
                val (sub, c2) = PW.readSubCursor lim c1
                val st = parseStringTable (lim, sub)
              in
                collect (c2, SOME st, groupsRev, gran, dateGran, latOff, lonOff)
              end
        | SOME (2, wt, c1) =>
            if wt <> PW.wireBytes then failFmt "invalid PrimitiveBlock.primitivegroup"
            else
              let val (sub, c2) = PW.readSubCursor lim c1
              in collect (c2, stOpt, sub :: groupsRev, gran, dateGran, latOff, lonOff) end
        | SOME (17, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid PrimitiveBlock.granularity"
            else
              let
                val (g, c2) = PW.readSigned32Int c1
                val _ = if g <= 0 then failFmt "OSM PrimitiveBlock granularity must be positive" else ()
              in
                collect (c2, stOpt, groupsRev, g, dateGran, latOff, lonOff)
              end
        | SOME (18, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid PrimitiveBlock.date_granularity"
            else
              let
                val (dg, c2) = PW.readSigned32Int c1
                val _ = if dg <= 0 then failFmt "OSM PrimitiveBlock date_granularity must be positive" else ()
              in
                collect (c2, stOpt, groupsRev, gran, dg, latOff, lonOff)
              end
        | SOME (19, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid PrimitiveBlock.lat_offset"
            else
              let val (v, c2) = PW.readSigned64 c1
              in collect (c2, stOpt, groupsRev, gran, dateGran, v, lonOff) end
        | SOME (20, wt, c1) =>
            if wt <> PW.wireVarint then failFmt "invalid PrimitiveBlock.lon_offset"
            else
              let val (v, c2) = PW.readSigned64 c1
              in collect (c2, stOpt, groupsRev, gran, dateGran, latOff, v) end
        | SOME (_, wt, c1) =>
            collect (PW.skipField (lim, 1, wt, c1), stOpt, groupsRev, gran, dateGran, latOff, lonOff)
      val (stOpt, groups, gran, dateGran, latOff, lonOff) =
        collect (cur, NONE, [], 100, 1000, IntInf.fromInt 0, IntInf.fromInt 0)
      val st = Option.getOpt (stOpt, Vector.fromList [])
    in
      List.concat (List.map (fn grp => parsePrimitiveGroup (opts, st, gran, dateGran, latOff, lonOff, grp)) groups)
    end

  (* ---- PBF Encoding ---- *)

  fun makeStringTable (strs : string list) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
      val () = List.app (fn s => PW.writeFieldString (buf, 1, s)) strs
    in
      ByteBuf.toVector buf
    end

  fun encodeInfo (dateGran : int, inf : info, lookupSid : string -> int) : ByteBuf.t =
    let
      val b = ByteBuf.new 32
      val () = Option.app (fn v => PW.writeFieldInt (b, 1, v)) (#version inf)
      val () = Option.app (fn ts =>
        let
          val ms = DateTime.instantToEpochMillis ts
          val units = IntInf.quot (ms, IntInf.fromInt dateGran)
        in
          PW.writeFieldSigned64 (b, 2, units)
        end) (#timestamp inf)
      val () = Option.app (fn cs => PW.writeFieldSigned64 (b, 3, cs)) (#changeset inf)
      val () = Option.app (fn u => PW.writeFieldInt (b, 4, u)) (#uid inf)
      val () = Option.app (fn u => PW.writeFieldInt (b, 5, lookupSid u)) (#user inf)
      val () = Option.app (fn vis => PW.writeFieldBool (b, 6, vis)) (#visible inf)
    in
      b
    end

  fun encodePrimitiveBlock (opts : pbf_write_options, elems : element list) : Word8Vector.vector =
    let
      val gran = if #granularity opts > 0 then #granularity opts else 100
      val dateGran = if #dateGranularity opts > 0 then #dateGranularity opts else 1000
      val strMap : int StringMap.map ref = ref (StringMap.singleton ("", 0))
      val strsRev : string list ref = ref [""]
      val nextSid = ref 1
      fun intern (s : string) : int =
        case StringMap.find (!strMap, s) of
          SOME idx => idx
        | NONE =>
            let val idx = !nextSid
            in
              nextSid := idx + 1;
              strMap := StringMap.insert (!strMap, s, idx);
              strsRev := s :: !strsRev;
              idx
            end
      fun internTags (tags : (string * string) list) : int list * int list =
        let
          fun go ([], ks, vs) = (List.rev ks, List.rev vs)
            | go ((k, v) :: rest, ks, vs) = go (rest, intern k :: ks, intern v :: vs)
        in
          go (tags, [], [])
        end
      fun writePackedU32 (buf : ByteBuf.t, fieldNum : int, xs : int list) : unit =
        if null xs then ()
        else
          let
            val sub = ByteBuf.new (length xs * 2)
            val () = List.app (fn x => PW.writeVarintInt (sub, x)) xs
          in
            PW.writeFieldBuf (buf, fieldNum, sub)
          end
      fun writePackedSigned32 (buf : ByteBuf.t, fieldNum : int, xs : int list) : unit =
        if null xs then ()
        else
          let
            val sub = ByteBuf.new (length xs * 2)
            val () = List.app (fn x => PW.writeSigned64 (sub, IntInf.fromInt x)) xs
          in
            PW.writeFieldBuf (buf, fieldNum, sub)
          end
      fun writePackedSint64 (buf : ByteBuf.t, fieldNum : int, xs : IntInf.int list) : unit =
        if null xs then ()
        else
          let
            val sub = ByteBuf.new (length xs * 3)
            val () = List.app (fn x => PW.writeSint64 (sub, x)) xs
          in
            PW.writeFieldBuf (buf, fieldNum, sub)
          end
      fun writePackedSint32 (buf : ByteBuf.t, fieldNum : int, xs : int list) : unit =
        if null xs then ()
        else
          let
            val sub = ByteBuf.new (length xs * 2)
            val () = List.app (fn x => PW.writeSint64 (sub, IntInf.fromInt x)) xs
          in
            PW.writeFieldBuf (buf, fieldNum, sub)
          end
      fun writePackedBools (buf : ByteBuf.t, fieldNum : int, xs : bool list) : unit =
        if null xs then ()
        else
          let
            val sub = ByteBuf.new (length xs)
            val () = List.app (fn b => ByteBuf.pushIntByte (sub, if b then 1 else 0)) xs
          in
            PW.writeFieldBuf (buf, fieldNum, sub)
          end
      fun toRawCoord (deg : real) : IntInf.int =
        let
          val nano = Real.toLargeInt IEEEReal.TO_NEAREST (deg * 1.0e9)
        in
          IntInf.quot (nano, IntInf.fromInt gran)
        end
      val nodes = List.mapPartial (fn NodeElem n => SOME n | _ => NONE) elems
      val ways = List.mapPartial (fn WayElem w => SOME w | _ => NONE) elems
      val rels = List.mapPartial (fn RelationElem r => SOME r | _ => NONE) elems
      val css = List.mapPartial (fn ChangesetElem c => SOME c | _ => NONE) elems

      val groupsBuf = ByteBuf.new 256

      (* Nodes group *)
      val () =
        if null nodes then ()
        else if #useDenseNodes opts then
          let
            val hasInfo = List.exists (fn n => isSome (#info n)) nodes
            val hasTags = List.exists (fn n => not (null (#tags n))) nodes
            fun encodeAll ([], _, _, _, _, _, _, ids, lats, lons, kvs, vers, tss, cssL, uids, usids, viss) =
                  (List.rev ids, List.rev lats, List.rev lons, List.rev kvs,
                   List.rev vers, List.rev tss, List.rev cssL, List.rev uids, List.rev usids, List.rev viss)
              | encodeAll (n :: rest, pId, pLat, pLon, pTs, pCs, (pUid, pUsid),
                           ids, lats, lons, kvs, vers, tss, cssL, uids, usids, viss) =
                  let
                    val _ = checkLatLon (#lat n, #lon n)
                    val rLat = toRawCoord (#lat n)
                    val rLon = toRawCoord (#lon n)
                    val dId = #id n - pId
                    val dLat = rLat - pLat
                    val dLon = rLon - pLon
                    val kvs' =
                      if not hasTags then kvs
                      else
                        let
                          val (ks, vs) = internTags (#tags n)
                          fun pushPairs ([], [], acc) = 0 :: acc
                            | pushPairs (k :: kr, v :: vr, acc) = pushPairs (kr, vr, v :: k :: acc)
                            | pushPairs (_, _, acc) = 0 :: acc
                        in
                          pushPairs (ks, vs, kvs)
                        end
                  in
                    if not hasInfo then
                      encodeAll (rest, #id n, rLat, rLon, pTs, pCs, (pUid, pUsid),
                                 dId :: ids, dLat :: lats, dLon :: lons, kvs',
                                 vers, tss, cssL, uids, usids, viss)
                    else
                      let
                        val inf = case #info n of SOME i => i | NONE =>
                          {version = NONE, timestamp = NONE, changeset = NONE, uid = NONE, user = NONE, visible = NONE}
                        val ver = Option.getOpt (#version inf, 1)
                        val tsUnits =
                          case #timestamp inf of
                            SOME t => IntInf.quot (DateTime.instantToEpochMillis t, IntInf.fromInt dateGran)
                          | NONE => IntInf.fromInt 0
                        val csVal = Option.getOpt (#changeset inf, IntInf.fromInt 0)
                        val uidVal = Option.getOpt (#uid inf, 0)
                        val usidVal = case #user inf of SOME u => intern u | NONE => 0
                        val visVal = Option.getOpt (#visible inf, true)
                      in
                        encodeAll (rest, #id n, rLat, rLon, tsUnits, csVal, (uidVal, usidVal),
                                   dId :: ids, dLat :: lats, dLon :: lons, kvs',
                                   ver :: vers, (tsUnits - pTs) :: tss, (csVal - pCs) :: cssL,
                                   (uidVal - pUid) :: uids, (usidVal - pUsid) :: usids, visVal :: viss)
                      end
                  end
            val (ids, lats, lons, kvs, vers, tss, cssL, uids, usids, viss) =
              encodeAll (nodes, IntInf.fromInt 0, IntInf.fromInt 0, IntInf.fromInt 0,
                         IntInf.fromInt 0, IntInf.fromInt 0, (0, 0),
                         [], [], [], [], [], [], [], [], [], [])
            val denseBuf = ByteBuf.new 256
            val () = writePackedSint64 (denseBuf, 1, ids)
            val () =
              if hasInfo then
                let
                  val diBuf = ByteBuf.new 128
                  val () = writePackedSigned32 (diBuf, 1, vers)
                  val () = writePackedSint64 (diBuf, 2, tss)
                  val () = writePackedSint64 (diBuf, 3, cssL)
                  val () = writePackedSint32 (diBuf, 4, uids)
                  val () = writePackedSint32 (diBuf, 5, usids)
                  val () = writePackedBools (diBuf, 6, viss)
                in
                  PW.writeFieldBuf (denseBuf, 5, diBuf)
                end
              else ()
            val () = writePackedSint64 (denseBuf, 8, lats)
            val () = writePackedSint64 (denseBuf, 9, lons)
            val () = writePackedSigned32 (denseBuf, 10, kvs)
            val grpBuf = ByteBuf.new (ByteBuf.length denseBuf + 16)
            val () = PW.writeFieldBuf (grpBuf, 2, denseBuf)
          in
            PW.writeFieldBuf (groupsBuf, 2, grpBuf)
          end
        else
          let
            val grpBuf = ByteBuf.new 256
            val () = List.app (fn n =>
              let
                val _ = checkLatLon (#lat n, #lon n)
                val nb = ByteBuf.new 64
                val (ks, vs) = internTags (#tags n)
                val () = PW.writeFieldSint64 (nb, 1, #id n)
                val () = writePackedU32 (nb, 2, ks)
                val () = writePackedU32 (nb, 3, vs)
                val () = Option.app (fn inf =>
                  PW.writeFieldBuf (nb, 4, encodeInfo (dateGran, inf, intern))) (#info n)
                val () = PW.writeFieldSint64 (nb, 8, toRawCoord (#lat n))
                val () = PW.writeFieldSint64 (nb, 9, toRawCoord (#lon n))
              in
                PW.writeFieldBuf (grpBuf, 1, nb)
              end) nodes
          in
            PW.writeFieldBuf (groupsBuf, 2, grpBuf)
          end

      (* Ways group *)
      val () =
        if null ways then ()
        else
          let
            val grpBuf = ByteBuf.new 256
            val () = List.app (fn w =>
              let
                val wb = ByteBuf.new 64
                val (ks, vs) = internTags (#tags w)
                val () = PW.writeFieldSigned64 (wb, 1, #id w)
                val () = writePackedU32 (wb, 2, ks)
                val () = writePackedU32 (wb, 3, vs)
                val () = Option.app (fn inf =>
                  PW.writeFieldBuf (wb, 4, encodeInfo (dateGran, inf, intern))) (#info w)
                val (deltasRev, _) = Vector.foldl (fn (r, (acc, prev)) => ((r - prev) :: acc, r)) ([], IntInf.fromInt 0) (#refs w)
                val () = writePackedSint64 (wb, 8, List.rev deltasRev)
              in
                PW.writeFieldBuf (grpBuf, 3, wb)
              end) ways
          in
            PW.writeFieldBuf (groupsBuf, 2, grpBuf)
          end

      (* Relations group *)
      val () =
        if null rels then ()
        else
          let
            val grpBuf = ByteBuf.new 256
            fun memTypeCode NodeMember = 0
              | memTypeCode WayMember = 1
              | memTypeCode RelationMember = 2
            val () = List.app (fn r =>
              let
                val rb = ByteBuf.new 64
                val (ks, vs) = internTags (#tags r)
                val () = PW.writeFieldSigned64 (rb, 1, #id r)
                val () = writePackedU32 (rb, 2, ks)
                val () = writePackedU32 (rb, 3, vs)
                val () = Option.app (fn inf =>
                  PW.writeFieldBuf (rb, 4, encodeInfo (dateGran, inf, intern))) (#info r)
                fun encMems ([], _, rs, ms, ts) = (List.rev rs, List.rev ms, List.rev ts)
                  | encMems (m :: rest, prev, rs, ms, ts) =
                      encMems (rest, #refId m,
                               intern (#role m) :: rs,
                               (#refId m - prev) :: ms,
                               memTypeCode (#memberType m) :: ts)
                val (roles, memids, types) = encMems (#members r, IntInf.fromInt 0, [], [], [])
                val () = writePackedSigned32 (rb, 8, roles)
                val () = writePackedSint64 (rb, 9, memids)
                val () = writePackedU32 (rb, 10, types)
              in
                PW.writeFieldBuf (grpBuf, 4, rb)
              end) rels
          in
            PW.writeFieldBuf (groupsBuf, 2, grpBuf)
          end

      (* Changesets group *)
      val () =
        if null css then ()
        else
          let
            val grpBuf = ByteBuf.new 64
            val () = List.app (fn cs =>
              let val cb = ByteBuf.new 16
              in PW.writeFieldSigned64 (cb, 1, #id cs); PW.writeFieldBuf (grpBuf, 5, cb) end) css
          in
            PW.writeFieldBuf (groupsBuf, 2, grpBuf)
          end

      val stBytes = makeStringTable (List.rev (!strsRev))
      val pb = ByteBuf.new (Word8Vector.length stBytes + ByteBuf.length groupsBuf + 32)
      val () = PW.writeFieldBytes (pb, 1, stBytes)
      val () = ByteBuf.pushSlice (pb, ByteBuf.toSlice groupsBuf)
      val () = if gran <> 100 then PW.writeFieldInt (pb, 17, gran) else ()
      val () = if dateGran <> 1000 then PW.writeFieldInt (pb, 18, dateGran) else ()
    in
      ByteBuf.toVector pb
    end

  fun encodeHeaderBlock (hdr : header) : Word8Vector.vector =
    let
      val hb = ByteBuf.new 128
      val () = Option.app (fn bb =>
        let
          val _ = checkLatLon (#bottom bb, #left bb)
          val _ = checkLatLon (#top bb, #right bb)
          val _ = if #bottom bb > #top bb then failFmt "OSM HeaderBBox bottom exceeds top" else ()
          val b = ByteBuf.new 40
          fun toNano deg = Real.toLargeInt IEEEReal.TO_NEAREST (deg * 1.0e9)
        in
          PW.writeFieldSint64 (b, 1, toNano (#left bb));
          PW.writeFieldSint64 (b, 2, toNano (#right bb));
          PW.writeFieldSint64 (b, 3, toNano (#top bb));
          PW.writeFieldSint64 (b, 4, toNano (#bottom bb));
          PW.writeFieldBuf (hb, 1, b)
        end) (#bbox hdr)
      val () = List.app (fn s => PW.writeFieldString (hb, 4, s)) (#requiredFeatures hdr)
      val () = List.app (fn s => PW.writeFieldString (hb, 5, s)) (#optionalFeatures hdr)
      val () = Option.app (fn s => PW.writeFieldString (hb, 16, s)) (#writingProgram hdr)
      val () = Option.app (fn s => PW.writeFieldString (hb, 17, s)) (#source hdr)
      val () = Option.app (fn v => PW.writeFieldSigned64 (hb, 32, v)) (#osmosisReplicationTimestamp hdr)
      val () = Option.app (fn v => PW.writeFieldSigned64 (hb, 33, v)) (#osmosisReplicationSeqNum hdr)
      val () = Option.app (fn s => PW.writeFieldString (hb, 34, s)) (#osmosisReplicationBaseUrl hdr)
    in
      ByteBuf.toVector hb
    end

  fun writeFileBlock (sink : ByteSink.sink, comp : compression, blockType : string, rawPayload : Word8Vector.vector) : unit =
    let
      val rawLen = Word8Vector.length rawPayload
      val blobBuf = ByteBuf.new (rawLen + 32)
      val () =
        case comp of
          Raw => PW.writeFieldBytes (blobBuf, 1, rawPayload)
        | Zlib =>
            (PW.writeFieldInt (blobBuf, 2, rawLen);
             PW.writeFieldBytes (blobBuf, 3, Zlib.compress Deflate.Default rawPayload))
        | Lz4 =>
            (PW.writeFieldInt (blobBuf, 2, rawLen);
             PW.writeFieldBytes (blobBuf, 6, Lz4.compressBlock rawPayload))
        | Zstd =>
            (PW.writeFieldInt (blobBuf, 2, rawLen);
             PW.writeFieldBytes (blobBuf, 7, Zstd.compress Deflate.Default rawPayload))
      val blobBytes = ByteBuf.toVector blobBuf
      val hdrBuf = ByteBuf.new 32
      val () = PW.writeFieldString (hdrBuf, 1, blockType)
      val () = PW.writeFieldInt (hdrBuf, 3, Word8Vector.length blobBytes)
      val hdrBytes = ByteBuf.toVector hdrBuf
      val lenArr = Word8Array.array (4, 0w0)
      val () = Binary.setU32BE (lenArr, 0, Word32.fromInt (Word8Vector.length hdrBytes))
    in
      ByteSink.writeBytes (sink, Word8Array.vector lenArr);
      ByteSink.writeBytes (sink, hdrBytes);
      ByteSink.writeBytes (sink, blobBytes)
    end

  (* ---- XML Parsing & Encoding ---- *)

  fun sourceChunkRefill (src : ByteSource.source) : unit -> Word8VectorSlice.slice option =
    let
      val total = ByteSource.size src
      val pos = ref (IntInf.fromInt 0)
      val chunkSize = 16384
    in
      fn () =>
        if !pos >= total then NONE
        else
          let
            val rem = total - !pos
            val want = if rem > IntInf.fromInt chunkSize then chunkSize else IntInf.toInt rem
            val bytes = ByteSource.readAt (src, !pos, want)
          in
            if Word8Vector.length bytes = 0 then NONE
            else (pos := !pos + IntInf.fromInt (Word8Vector.length bytes);
                  SOME (Word8VectorSlice.full bytes))
          end
    end

  fun mapXmlError (err as {category, ...} : XmlPos.error) =
    case category of
      XmlPos.Limit => failLim (XmlPos.formatError err)
    | _ => failFmt (XmlPos.formatError err)

  fun makeXmlConfig (lim : L.limits) (boundedInput : bool) : XmlConfig.config =
    let
      val _ = L.validate lim
      val maxPlatInt =
        case Int.maxInt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)
      val maxB =
        IntInf.toInt (IntInf.min (maxPlatInt, IntInf.max (IntInf.fromInt 0, #maxInputBytes lim)))
      val xlim : XmlConfig.limits = {
        maxInputBytes = if boundedInput then SOME maxB else NONE,
        maxElementDepth = SOME (#maxNestingDepth lim),
        maxEntityDepth = SOME 8,
        maxEntityExpansions = SOME 1024,
        maxExpandedBytes = SOME maxB,
        maxAttributes = SOME 256,
        maxTokenBytes = SOME maxB,
        maxDtdStates = SOME 1024
      }
    in
      XmlConfig.withLimits xlim
        (XmlConfig.withResolver XmlConfig.Deny
          (XmlConfig.withReportComments false
            (XmlConfig.withReportPIs false
              (XmlConfig.withReportDtd false XmlConfig.default))))
    end

  fun findAttr (attrs : XmlStream.raw_attr list, k : string) : string option =
    case List.find (fn a => #localName (#name a) = k) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun reqAttr (attrs : XmlStream.raw_attr list, elemName : string, k : string) : string =
    case findAttr (attrs, k) of
      SOME v => v
    | NONE => failFmt ("OSM XML <" ^ elemName ^ "> missing attribute \"" ^ k ^ "\"")

  fun parseOptBool (name : string, s : string) : bool =
    case s of
      "true" => true
    | "false" => false
    | _ => failFmt ("invalid OSM boolean for " ^ name ^ ": " ^ s)

  fun parseInfoFromAttrs (opts : read_options, attrs : XmlStream.raw_attr list) : info option =
    if not (#includeInfo opts) then NONE
    else
      let
        val ver = Option.map (fn s => parseIntStr ("version", s)) (findAttr (attrs, "version"))
        val ts = Option.map parseIsoTime (findAttr (attrs, "timestamp"))
        val cs = Option.map (fn s => parseIntInfStr ("changeset", s)) (findAttr (attrs, "changeset"))
        val uid = Option.map (fn s => parseIntStr ("uid", s)) (findAttr (attrs, "uid"))
        val user = findAttr (attrs, "user")
        val vis = Option.map (fn s => parseOptBool ("visible", s)) (findAttr (attrs, "visible"))
      in
        if isSome ver orelse isSome ts orelse isSome cs
           orelse isSome uid orelse isSome user orelse isSome vis
        then SOME {version = ver, timestamp = ts, changeset = cs, uid = uid, user = user, visible = vis}
        else NONE
      end

  datatype xml_state =
      XmlRootPending
    | XmlTop
    | XmlInNode of {
        id : IntInf.int, lat : real, lon : real, info : info option,
        tags : (string * string) list, tagCnt : int, childDepth : int
      }
    | XmlInWay of {
        id : IntInf.int, info : info option,
        refs : IntInf.int list, refCnt : int, tags : (string * string) list, tagCnt : int, childDepth : int
      }
    | XmlInRel of {
        id : IntInf.int, info : info option,
        members : relation_member list, memCnt : int, tags : (string * string) list, tagCnt : int, childDepth : int
      }
    | XmlInChangeset of {
        id : IntInf.int, uid : int option, user : string option,
        createdAt : DateTime.instant option, closedAt : DateTime.instant option,
        openFlag : bool option, minLat : real option, minLon : real option,
        maxLat : real option, maxLon : real option, numChanges : int option,
        commentsCount : int option, tags : (string * string) list, tagCnt : int, childDepth : int
      }
    | XmlDone

  fun readXmlHeader (xr : XmlStream.reader) : header option * xml_state =
    let
      fun next () =
        XmlStream.next xr
        handle XmlPos.XmlError e => mapXmlError e
      fun seekRoot () =
        case next () of
          NONE => failFmt "empty OSM XML document"
        | SOME (XmlStream.XmlDecl _, _) => seekRoot ()
        | SOME (XmlStream.StartElement {name, attributes, empty, ...}, _) =>
            if #localName name <> "osm" then
              failFmt ("expected root <osm>, got <" ^ #localName name ^ ">")
            else
              let
                val gen = findAttr (attributes, "generator")
                val hdr : header = {
                  bbox = NONE,
                  requiredFeatures = [],
                  optionalFeatures = [],
                  writingProgram = gen,
                  source = NONE,
                  osmosisReplicationTimestamp = NONE,
                  osmosisReplicationSeqNum = NONE,
                  osmosisReplicationBaseUrl = NONE
                }
              in
                if empty then (SOME hdr, XmlDone)
                else (SOME hdr, XmlTop)
              end
        | SOME _ => seekRoot ()
    in
      seekRoot ()
    end

  (* ---- Streaming Reader & Writer ---- *)

  datatype reader_impl =
      PbfReader of {
        lim : L.limits,
        opts : read_options,
        src : ByteSource.source,
        offset : IntInf.int ref,
        total : IntInf.int,
        queue : element list ref,
        eof : bool ref
      }
    | XmlReader of {
        lim : L.limits,
        opts : read_options,
        xr : XmlStream.reader,
        state : xml_state ref,
        hdrRef : header option ref
      }

  datatype stream_reader = StreamReader of {
    impl : reader_impl,
    hdr : header option,
    closed : bool ref
  }

  fun readNextPbfBlock (lim : L.limits, src : ByteSource.source, offset : IntInf.int ref, total : IntInf.int) :
      (string * Word8Vector.vector) option =
    if !offset >= total then NONE
    else if total - !offset < IntInf.fromInt 4 then
      failFmt "truncated OSM PBF FileBlock header length"
    else
      let
        val lenBytes = ByteSource.readExact (src, !offset, 4)
        val hdrLenW = Binary.getU32BE (lenBytes, 0)
        val hdrLen =
          case Binary.u32ToInt hdrLenW of
            SOME n => n
          | NONE => failLim "OSM PBF BlobHeader length overflows int"
        val _ =
          if hdrLen <= 0 orelse hdrLen > maxBlobHeaderBytes orelse IntInf.fromInt hdrLen > #maxInputBytes lim then
            failLim ("OSM PBF BlobHeader length out of bounds: " ^ Int.toString hdrLen)
          else ()
        val hdrOff = !offset + IntInf.fromInt 4
        val _ =
          if hdrOff + IntInf.fromInt hdrLen > total then
            failFmt "truncated OSM PBF BlobHeader"
          else ()
        val hdrBytes = ByteSource.readExact (src, hdrOff, hdrLen)
        val (blockType, datasize) = parseBlobHeader (lim, PW.fromVector lim hdrBytes)
        val blobOff = hdrOff + IntInf.fromInt hdrLen
        val _ =
          if blobOff + IntInf.fromInt datasize > total then
            failFmt "truncated OSM PBF Blob payload"
          else ()
        val blobBytes = ByteSource.readExact (src, blobOff, datasize)
        val _ = offset := blobOff + IntInf.fromInt datasize
        val payload = decodeBlobPayload (lim, blobBytes)
      in
        SOME (blockType, payload)
      end

  fun openReader {format, options = opts} (src : ByteSource.source) : stream_reader =
    let
      val lim = #limits opts
      val _ = L.validate lim
    in
      case format of
        Pbf =>
          let
            val total = ByteSource.size src
            val offset = ref (IntInf.fromInt 0)
            val queue = ref []
            val eof = ref false
            val hdrOpt =
              case readNextPbfBlock (lim, src, offset, total) of
                NONE => (eof := true; NONE)
              | SOME ("OSMHeader", payload) => SOME (parseHeaderBlock (lim, payload))
              | SOME ("OSMData", payload) =>
                  (queue := parsePrimitiveBlock (opts, payload); NONE)
              | SOME (other, _) =>
                  failFmt ("unexpected OSM PBF FileBlock type: " ^ other)
          in
            StreamReader {
              impl = PbfReader {lim = lim, opts = opts, src = src, offset = offset,
                                total = total, queue = queue, eof = eof},
              hdr = hdrOpt,
              closed = ref false
            }
          end
      | OsmXml =>
          let
            val cfg = makeXmlConfig lim false
            val xr = XmlStream.fromChunks cfg (sourceChunkRefill src)
            val (hdrOpt, st0) = readXmlHeader xr
            val hdrRef = ref hdrOpt
          in
            StreamReader {
              impl = XmlReader {lim = lim, opts = opts, xr = xr, state = ref st0, hdrRef = hdrRef},
              hdr = hdrOpt,
              closed = ref false
            }
          end
    end

  fun readerHeader (StreamReader {impl, hdr, ...}) : header option =
    case impl of
      XmlReader {hdrRef, ...} => !hdrRef
    | PbfReader _ => hdr

  fun closeReader (StreamReader {closed, ...}) = closed := true

  fun nextXmlElement (lim : L.limits, opts : read_options, xr : XmlStream.reader,
                      state : xml_state ref, hdrRef : header option ref) : element option =
    let
      fun nextEv () =
        XmlStream.next xr
        handle XmlPos.XmlError e => mapXmlError e
      fun step () =
        case !state of
          XmlDone => NONE
        | XmlRootPending => failFmt "internal OSM XML state error"
        | XmlTop =>
            (case nextEv () of
               NONE => failFmt "unexpected EOF inside <osm>"
             | SOME (XmlStream.EndElement name, _) =>
                 if #localName name = "osm" then (state := XmlDone; NONE)
                 else failFmt ("mismatched closing tag </" ^ #localName name ^ ">")
             | SOME (XmlStream.StartElement {name, attributes, ...}, _) =>
                 let val ln = #localName name in
                   if ln = "bounds" then
                     let
                       val bottom = parseRealStr ("minlat", reqAttr (attributes, "bounds", "minlat"))
                       val left = parseRealStr ("minlon", reqAttr (attributes, "bounds", "minlon"))
                       val top = parseRealStr ("maxlat", reqAttr (attributes, "bounds", "maxlat"))
                       val right = parseRealStr ("maxlon", reqAttr (attributes, "bounds", "maxlon"))
                       val _ = checkLatLon (bottom, left)
                       val _ = checkLatLon (top, right)
                       val _ = if bottom > top then failFmt "OSM XML <bounds> minlat exceeds maxlat" else ()
                       val b : header_bbox = {
                         bottom = bottom,
                         left = left,
                         top = top,
                         right = right
                       }
                       val _ =
                         hdrRef :=
                           (case !hdrRef of
                              SOME h => SOME {bbox = SOME b, requiredFeatures = #requiredFeatures h,
                                              optionalFeatures = #optionalFeatures h,
                                              writingProgram = #writingProgram h,
                                              source = #source h,
                                              osmosisReplicationTimestamp = #osmosisReplicationTimestamp h,
                                              osmosisReplicationSeqNum = #osmosisReplicationSeqNum h,
                                              osmosisReplicationBaseUrl = #osmosisReplicationBaseUrl h}
                            | NONE => NONE)
                       fun skipBounds d =
                         case nextEv () of
                           NONE => failFmt "unexpected EOF inside <bounds>"
                         | SOME (XmlStream.EndElement _, _) => if d = 0 then () else skipBounds (d - 1)
                         | SOME (XmlStream.StartElement _, _) => skipBounds (d + 1)
                         | SOME _ => skipBounds d
                     in
                       skipBounds 0;
                       step ()
                     end
                   else if ln = "node" then
                     let
                       val id = parseIntInfStr ("id", reqAttr (attributes, "node", "id"))
                       val lat = parseRealStr ("lat", reqAttr (attributes, "node", "lat"))
                       val lon = parseRealStr ("lon", reqAttr (attributes, "node", "lon"))
                       val _ = checkLatLon (lat, lon)
                       val info = parseInfoFromAttrs (opts, attributes)
                     in
                       state := XmlInNode {id = id, lat = lat, lon = lon, info = info, tags = [], tagCnt = 0, childDepth = 0};
                       step ()
                     end
                   else if ln = "way" then
                     let
                       val id = parseIntInfStr ("id", reqAttr (attributes, "way", "id"))
                       val info = parseInfoFromAttrs (opts, attributes)
                     in
                       state := XmlInWay {id = id, info = info, refs = [], refCnt = 0, tags = [], tagCnt = 0, childDepth = 0};
                       step ()
                     end
                   else if ln = "relation" then
                     let
                       val id = parseIntInfStr ("id", reqAttr (attributes, "relation", "id"))
                       val info = parseInfoFromAttrs (opts, attributes)
                     in
                       state := XmlInRel {id = id, info = info, members = [], memCnt = 0, tags = [], tagCnt = 0, childDepth = 0};
                       step ()
                     end
                   else if ln = "changeset" then
                     let
                       val id = parseIntInfStr ("id", reqAttr (attributes, "changeset", "id"))
                       val uid = Option.map (fn s => parseIntStr ("uid", s)) (findAttr (attributes, "uid"))
                       val user = findAttr (attributes, "user")
                       val createdAt = Option.map parseIsoTime (findAttr (attributes, "created_at"))
                       val closedAt = Option.map parseIsoTime (findAttr (attributes, "closed_at"))
                       val openFlag = Option.map (fn s => parseOptBool ("open", s)) (findAttr (attributes, "open"))
                       val minLat = Option.map (fn s => parseRealStr ("min_lat", s)) (findAttr (attributes, "min_lat"))
                       val minLon = Option.map (fn s => parseRealStr ("min_lon", s)) (findAttr (attributes, "min_lon"))
                       val maxLat = Option.map (fn s => parseRealStr ("max_lat", s)) (findAttr (attributes, "max_lat"))
                       val maxLon = Option.map (fn s => parseRealStr ("max_lon", s)) (findAttr (attributes, "max_lon"))
                       val numChanges = Option.map (fn s => parseIntStr ("num_changes", s)) (findAttr (attributes, "num_changes"))
                       val commentsCount = Option.map (fn s => parseIntStr ("comments_count", s)) (findAttr (attributes, "comments_count"))
                     in
                       state := XmlInChangeset {
                         id = id, uid = uid, user = user, createdAt = createdAt, closedAt = closedAt,
                         openFlag = openFlag, minLat = minLat, minLon = minLon, maxLat = maxLat, maxLon = maxLon,
                         numChanges = numChanges, commentsCount = commentsCount, tags = [], tagCnt = 0, childDepth = 0
                       };
                       step ()
                     end
                   else if ln = "note" orelse ln = "meta" then
                     let
                       fun skipElem d =
                         case nextEv () of
                           NONE => failFmt ("unexpected EOF inside <" ^ ln ^ ">")
                         | SOME (XmlStream.EndElement _, _) => if d = 0 then () else skipElem (d - 1)
                         | SOME (XmlStream.StartElement _, _) => skipElem (d + 1)
                         | SOME _ => skipElem d
                     in
                       skipElem 0;
                       step ()
                     end
                   else failFmt ("unexpected element <" ^ ln ^ "> inside <osm>")
                 end
             | SOME _ => step ())
        | XmlInNode {id, lat, lon, info, tags, tagCnt, childDepth} =>
            (case nextEv () of
               NONE => failFmt "unexpected EOF inside <node>"
             | SOME (XmlStream.EndElement _, _) =>
                 if childDepth > 0 then
                   (state := XmlInNode {id = id, lat = lat, lon = lon, info = info, tags = tags, tagCnt = tagCnt, childDepth = childDepth - 1};
                    step ())
                 else
                   (state := XmlTop;
                    SOME (NodeElem {id = id, lat = lat, lon = lon, tags = List.rev tags, info = info}))
             | SOME (XmlStream.StartElement {name, attributes, ...}, _) =>
                 if childDepth = 0 andalso #localName name = "tag" then
                   let
                     val nextT = tagCnt + 1
                     val _ = L.checkParts (lim, nextT)
                     val k = reqAttr (attributes, "tag", "k")
                     val v = reqAttr (attributes, "tag", "v")
                   in
                     state := XmlInNode {id = id, lat = lat, lon = lon, info = info, tags = (k, v) :: tags, tagCnt = nextT, childDepth = 1};
                     step ()
                   end
                 else
                   (state := XmlInNode {id = id, lat = lat, lon = lon, info = info, tags = tags, tagCnt = tagCnt,
                                        childDepth = childDepth + 1};
                    step ())
             | SOME _ => step ())
        | XmlInWay {id, info, refs, refCnt, tags, tagCnt, childDepth} =>
            (case nextEv () of
               NONE => failFmt "unexpected EOF inside <way>"
             | SOME (XmlStream.EndElement _, _) =>
                 if childDepth > 0 then
                   (state := XmlInWay {id = id, info = info, refs = refs, refCnt = refCnt, tags = tags, tagCnt = tagCnt, childDepth = childDepth - 1};
                    step ())
                 else
                   (state := XmlTop;
                    SOME (WayElem {id = id, refs = Vector.fromList (List.rev refs), tags = List.rev tags, info = info}))
             | SOME (XmlStream.StartElement {name, attributes, ...}, _) =>
                 let val ln = #localName name in
                   if childDepth = 0 andalso ln = "nd" then
                     let
                       val nextR = refCnt + 1
                       val _ = L.checkCoords (lim, nextR)
                       val r = parseIntInfStr ("ref", reqAttr (attributes, "nd", "ref"))
                     in
                       state := XmlInWay {id = id, info = info, refs = r :: refs, refCnt = nextR, tags = tags, tagCnt = tagCnt, childDepth = 1};
                       step ()
                     end
                   else if childDepth = 0 andalso ln = "tag" then
                     let
                       val nextT = tagCnt + 1
                       val _ = L.checkParts (lim, nextT)
                       val k = reqAttr (attributes, "tag", "k")
                       val v = reqAttr (attributes, "tag", "v")
                     in
                       state := XmlInWay {id = id, info = info, refs = refs, refCnt = refCnt, tags = (k, v) :: tags, tagCnt = nextT, childDepth = 1};
                       step ()
                     end
                   else
                     (state := XmlInWay {id = id, info = info, refs = refs, refCnt = refCnt, tags = tags, tagCnt = tagCnt,
                                         childDepth = childDepth + 1};
                      step ())
                 end
             | SOME _ => step ())
        | XmlInRel {id, info, members, memCnt, tags, tagCnt, childDepth} =>
            (case nextEv () of
               NONE => failFmt "unexpected EOF inside <relation>"
             | SOME (XmlStream.EndElement _, _) =>
                 if childDepth > 0 then
                   (state := XmlInRel {id = id, info = info, members = members, memCnt = memCnt, tags = tags, tagCnt = tagCnt, childDepth = childDepth - 1};
                    step ())
                 else
                   (state := XmlTop;
                    SOME (RelationElem {id = id, members = List.rev members, tags = List.rev tags, info = info}))
             | SOME (XmlStream.StartElement {name, attributes, ...}, _) =>
                 let val ln = #localName name in
                   if childDepth = 0 andalso ln = "member" then
                     let
                       val nextM = memCnt + 1
                       val _ = L.checkParts (lim, nextM)
                       val mt =
                         case reqAttr (attributes, "member", "type") of
                           "node" => NodeMember
                         | "way" => WayMember
                         | "relation" => RelationMember
                         | other => failFmt ("invalid OSM member type: " ^ other)
                       val r = parseIntInfStr ("ref", reqAttr (attributes, "member", "ref"))
                       val role = Option.getOpt (findAttr (attributes, "role"), "")
                       val m : relation_member = {memberType = mt, refId = r, role = role}
                     in
                       state := XmlInRel {id = id, info = info, members = m :: members, memCnt = nextM, tags = tags, tagCnt = tagCnt, childDepth = 1};
                       step ()
                     end
                   else if childDepth = 0 andalso ln = "tag" then
                     let
                       val nextT = tagCnt + 1
                       val _ = L.checkParts (lim, nextT)
                       val k = reqAttr (attributes, "tag", "k")
                       val v = reqAttr (attributes, "tag", "v")
                     in
                       state := XmlInRel {id = id, info = info, members = members, memCnt = memCnt, tags = (k, v) :: tags, tagCnt = nextT, childDepth = 1};
                       step ()
                     end
                   else
                     (state := XmlInRel {id = id, info = info, members = members, memCnt = memCnt, tags = tags, tagCnt = tagCnt,
                                         childDepth = childDepth + 1};
                      step ())
                 end
             | SOME _ => step ())
        | XmlInChangeset {id, uid, user, createdAt, closedAt, openFlag,
                          minLat, minLon, maxLat, maxLon, numChanges, commentsCount, tags, tagCnt, childDepth} =>
            (case nextEv () of
               NONE => failFmt "unexpected EOF inside <changeset>"
             | SOME (XmlStream.EndElement _, _) =>
                 if childDepth > 0 then
                   (state := XmlInChangeset {id = id, uid = uid, user = user, createdAt = createdAt,
                                             closedAt = closedAt, openFlag = openFlag,
                                             minLat = minLat, minLon = minLon, maxLat = maxLat, maxLon = maxLon,
                                             numChanges = numChanges, commentsCount = commentsCount,
                                             tags = tags, tagCnt = tagCnt, childDepth = childDepth - 1};
                    step ())
                 else
                   (state := XmlTop;
                    SOME (ChangesetElem {
                      id = id, uid = uid, user = user, createdAt = createdAt, closedAt = closedAt,
                      openFlag = openFlag, minLat = minLat, minLon = minLon, maxLat = maxLat, maxLon = maxLon,
                      numChanges = numChanges, commentsCount = commentsCount, tags = List.rev tags
                    }))
             | SOME (XmlStream.StartElement {name, attributes, ...}, _) =>
                 if childDepth = 0 andalso #localName name = "tag" then
                   let
                     val nextT = tagCnt + 1
                     val _ = L.checkParts (lim, nextT)
                     val k = reqAttr (attributes, "tag", "k")
                     val v = reqAttr (attributes, "tag", "v")
                   in
                     state := XmlInChangeset {id = id, uid = uid, user = user, createdAt = createdAt,
                                              closedAt = closedAt, openFlag = openFlag,
                                              minLat = minLat, minLon = minLon, maxLat = maxLat, maxLon = maxLon,
                                              numChanges = numChanges, commentsCount = commentsCount,
                                              tags = (k, v) :: tags, tagCnt = nextT, childDepth = 1};
                     step ()
                   end
                 else
                   (state := XmlInChangeset {id = id, uid = uid, user = user, createdAt = createdAt,
                                             closedAt = closedAt, openFlag = openFlag,
                                             minLat = minLat, minLon = minLon, maxLat = maxLat, maxLon = maxLon,
                                             numChanges = numChanges, commentsCount = commentsCount,
                                             tags = tags, tagCnt = tagCnt, childDepth = childDepth + 1};
                    step ())
             | SOME _ => step ())
    in
      step ()
    end

  fun nextElement (StreamReader {impl, closed, ...}) : element option =
    if !closed then failFmt "Osm stream_reader is closed"
    else
      case impl of
        PbfReader {lim, opts, src, offset, total, queue, eof} =>
          let
            fun pull () =
              case !queue of
                e :: rest => (queue := rest; SOME e)
              | [] =>
                  if !eof then NONE
                  else
                    (case readNextPbfBlock (lim, src, offset, total) of
                       NONE => (eof := true; NONE)
                     | SOME ("OSMData", payload) =>
                         (queue := parsePrimitiveBlock (opts, payload); pull ())
                     | SOME ("OSMHeader", _) =>
                         failFmt "unexpected secondary OSMHeader FileBlock"
                     | SOME (other, _) =>
                         failFmt ("unexpected OSM PBF FileBlock type: " ^ other))
          in
            pull ()
          end
      | XmlReader {lim, opts, xr, state, hdrRef} =>
          nextXmlElement (lim, opts, xr, state, hdrRef)

  fun foldElements spec src f init =
    let
      val r = openReader spec src
      fun loop acc =
        case nextElement r of
          NONE => (closeReader r; acc)
        | SOME e => loop (f (e, acc))
    in
      loop init
      handle ex => (closeReader r; raise ex)
    end

  fun appElements spec src f =
    foldElements spec src (fn (e, ()) => f e) ()

  (* ---- Streaming Writer ---- *)

  datatype writer_impl =
      PbfWriter of {
        opts : pbf_write_options,
        sink : ByteSink.sink,
        buf : element list ref,
        count : int ref
      }
    | XmlWriter of {
        opts : xml_write_options,
        sink : ByteSink.sink,
        xw : XmlStream.writer,
        indentLevel : int ref
      }

  datatype stream_writer = StreamWriter of {
    impl : writer_impl,
    closed : bool ref
  }

  fun openPbfWriter (opts : pbf_write_options) (hdrOpt : header option) (sink : ByteSink.sink) : stream_writer =
    let
      val baseHdr : header =
        case hdrOpt of
          SOME h => h
        | NONE =>
            {bbox = NONE,
             requiredFeatures =
               if #useDenseNodes opts then ["OsmSchema-V0.6", "DenseNodes"]
               else ["OsmSchema-V0.6"],
             optionalFeatures = [],
             writingProgram = SOME "RuneGis/1.0",
             source = NONE,
             osmosisReplicationTimestamp = NONE,
             osmosisReplicationSeqNum = NONE,
             osmosisReplicationBaseUrl = NONE}
      val hdrBytes = encodeHeaderBlock baseHdr
      val () = writeFileBlock (sink, #compression opts, "OSMHeader", hdrBytes)
    in
      StreamWriter {
        impl = PbfWriter {opts = opts, sink = sink, buf = ref [], count = ref 0},
        closed = ref false
      }
    end

  fun mkAttr (k : string, v : string) : XmlStream.raw_attr = {
    name = {uri = NONE, localName = k, prefix = NONE},
    value = v,
    attrType = XmlDtd.CData,
    specified = true
  }

  fun infoToAttrs (infOpt : info option) : XmlStream.raw_attr list =
    case infOpt of
      NONE => []
    | SOME inf =>
        let
          fun addOpt (k, NONE, acc) = acc
            | addOpt (k, SOME v, acc) = mkAttr (k, v) :: acc
          val a0 = []
          val a1 = addOpt ("visible", Option.map (fn true => "true" | false => "false") (#visible inf), a0)
          val a2 = addOpt ("user", #user inf, a1)
          val a3 = addOpt ("uid", Option.map fmtInt (#uid inf), a2)
          val a4 = addOpt ("changeset", Option.map fmtIntInf (#changeset inf), a3)
          val a5 = addOpt ("timestamp", Option.map CalendarFormat.toRfc3339Utc (#timestamp inf), a4)
          val a6 = addOpt ("version", Option.map fmtInt (#version inf), a5)
        in
          a6
        end

  fun xmlName s = {uri = NONE, localName = s, prefix = NONE}

  fun emitXmlIndent (xw : XmlStream.writer, pretty : bool, level : int) =
    if pretty then
      XmlStream.writeEvent (xw, XmlStream.Characters {
        text = "\n" ^ CharVector.tabulate (level * 2, fn _ => #" "),
        ignorable = true,
        cdata = false
      })
    else ()

  fun emitXmlTag (xw, pretty, level, k, v) =
    (emitXmlIndent (xw, pretty, level);
     XmlStream.writeEvent (xw, XmlStream.StartElement {
       name = xmlName "tag",
       namespaces = [],
       attributes = [mkAttr ("k", k), mkAttr ("v", v)],
       empty = true
     });
     XmlStream.writeEvent (xw, XmlStream.EndElement (xmlName "tag")))

  fun openXmlWriter (opts : xml_write_options) (hdrOpt : header option) (sink : ByteSink.sink) : stream_writer =
    let
      val wopts : XmlStream.write_options = {
        version = XmlName.V1_0,
        writeXmlDecl = #writeXmlDecl opts,
        encoding = Encoding.Utf8,
        emptyElementSyntax = true
      }
      val xw = XmlStream.writerToByteSink wopts (fn sl => ByteSink.writeSlice (sink, sl))
      val () =
        if #writeXmlDecl opts then
          (XmlStream.writeEvent (xw, XmlStream.XmlDecl {
             version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE
           });
           if #pretty opts then ByteSink.writeString (sink, "\n") else ())
        else ()
      val gen =
        case hdrOpt of
          SOME {writingProgram = SOME wp, ...} => wp
        | _ => #generator opts
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = xmlName "osm",
        namespaces = [],
        attributes = [mkAttr ("version", "0.6"), mkAttr ("generator", gen)],
        empty = false
      })
      val () =
        case hdrOpt of
          SOME {bbox = SOME bb, ...} =>
            (checkLatLon (#bottom bb, #left bb);
             checkLatLon (#top bb, #right bb);
             if #bottom bb > #top bb then failFmt "OSM XML <bounds> minlat exceeds maxlat" else ();
             emitXmlIndent (xw, #pretty opts, 1);
             XmlStream.writeEvent (xw, XmlStream.StartElement {
               name = xmlName "bounds",
               namespaces = [],
               attributes = [
                 mkAttr ("minlat", fmtReal (#bottom bb)),
                 mkAttr ("minlon", fmtReal (#left bb)),
                 mkAttr ("maxlat", fmtReal (#top bb)),
                 mkAttr ("maxlon", fmtReal (#right bb))
               ],
               empty = true
             });
             XmlStream.writeEvent (xw, XmlStream.EndElement (xmlName "bounds")))
        | _ => ()
    in
      StreamWriter {
        impl = XmlWriter {opts = opts, sink = sink, xw = xw, indentLevel = ref 1},
        closed = ref false
      }
    end

  fun writeXmlElem (opts : xml_write_options, xw : XmlStream.writer, elem : element) : unit =
    let
      val pretty = #pretty opts
      fun emitTags (tags : (string * string) list) =
        List.app (fn (k, v) => emitXmlTag (xw, pretty, 2, k, v)) tags
    in
      emitXmlIndent (xw, pretty, 1);
      case elem of
        NodeElem n =>
          let
            val _ = checkLatLon (#lat n, #lon n)
            val attrs =
              [mkAttr ("id", fmtIntInf (#id n)),
               mkAttr ("lat", fmtReal (#lat n)),
               mkAttr ("lon", fmtReal (#lon n))]
              @ infoToAttrs (#info n)
            val empty = null (#tags n)
          in
            XmlStream.writeEvent (xw, XmlStream.StartElement {
              name = xmlName "node", namespaces = [], attributes = attrs, empty = empty
            });
            if empty then () else (emitTags (#tags n); emitXmlIndent (xw, pretty, 1));
            XmlStream.writeEvent (xw, XmlStream.EndElement (xmlName "node"))
          end
      | WayElem w =>
          let
            val attrs = [mkAttr ("id", fmtIntInf (#id w))] @ infoToAttrs (#info w)
            val empty = Vector.length (#refs w) = 0 andalso null (#tags w)
          in
            XmlStream.writeEvent (xw, XmlStream.StartElement {
              name = xmlName "way", namespaces = [], attributes = attrs, empty = empty
            });
            if empty then ()
            else
              (Vector.app (fn r =>
                 (emitXmlIndent (xw, pretty, 2);
                  XmlStream.writeEvent (xw, XmlStream.StartElement {
                    name = xmlName "nd",
                    namespaces = [],
                    attributes = [mkAttr ("ref", fmtIntInf r)],
                    empty = true
                  });
                  XmlStream.writeEvent (xw, XmlStream.EndElement (xmlName "nd")))) (#refs w);
               emitTags (#tags w);
               emitXmlIndent (xw, pretty, 1));
            XmlStream.writeEvent (xw, XmlStream.EndElement (xmlName "way"))
          end
      | RelationElem r =>
          let
            val attrs = [mkAttr ("id", fmtIntInf (#id r))] @ infoToAttrs (#info r)
            val empty = null (#members r) andalso null (#tags r)
            fun memStr NodeMember = "node"
              | memStr WayMember = "way"
              | memStr RelationMember = "relation"
          in
            XmlStream.writeEvent (xw, XmlStream.StartElement {
              name = xmlName "relation", namespaces = [], attributes = attrs, empty = empty
            });
            if empty then ()
            else
              (List.app (fn m =>
                 (emitXmlIndent (xw, pretty, 2);
                  XmlStream.writeEvent (xw, XmlStream.StartElement {
                    name = xmlName "member",
                    namespaces = [],
                    attributes = [
                      mkAttr ("type", memStr (#memberType m)),
                      mkAttr ("ref", fmtIntInf (#refId m)),
                      mkAttr ("role", #role m)
                    ],
                    empty = true
                  });
                  XmlStream.writeEvent (xw, XmlStream.EndElement (xmlName "member")))) (#members r);
               emitTags (#tags r);
               emitXmlIndent (xw, pretty, 1));
            XmlStream.writeEvent (xw, XmlStream.EndElement (xmlName "relation"))
          end
      | ChangesetElem cs =>
          let
            fun addOpt (k, NONE, acc) = acc
              | addOpt (k, SOME v, acc) = mkAttr (k, v) :: acc
            val attrs =
              [mkAttr ("id", fmtIntInf (#id cs))]
              @ addOpt ("uid", Option.map fmtInt (#uid cs),
                addOpt ("user", #user cs,
                addOpt ("created_at", Option.map CalendarFormat.toRfc3339Utc (#createdAt cs),
                addOpt ("closed_at", Option.map CalendarFormat.toRfc3339Utc (#closedAt cs),
                addOpt ("open", Option.map (fn true => "true" | false => "false") (#openFlag cs),
                addOpt ("min_lat", Option.map fmtReal (#minLat cs),
                addOpt ("min_lon", Option.map fmtReal (#minLon cs),
                addOpt ("max_lat", Option.map fmtReal (#maxLat cs),
                addOpt ("max_lon", Option.map fmtReal (#maxLon cs),
                addOpt ("num_changes", Option.map fmtInt (#numChanges cs),
                addOpt ("comments_count", Option.map fmtInt (#commentsCount cs), [])))))))))))
            val empty = null (#tags cs)
          in
            XmlStream.writeEvent (xw, XmlStream.StartElement {
              name = xmlName "changeset", namespaces = [], attributes = attrs, empty = empty
            });
            if empty then () else (emitTags (#tags cs); emitXmlIndent (xw, pretty, 1));
            XmlStream.writeEvent (xw, XmlStream.EndElement (xmlName "changeset"))
          end
    end

  fun flushPbfBlock (opts : pbf_write_options, sink : ByteSink.sink, buf : element list ref, count : int ref) =
    if null (!buf) then ()
    else
      let
        val elems = List.rev (!buf)
        val raw = encodePrimitiveBlock (opts, elems)
        val () = writeFileBlock (sink, #compression opts, "OSMData", raw)
      in
        buf := [];
        count := 0
      end

  fun writeElement (StreamWriter {impl, closed}, elem) =
    if !closed then failFmt "Osm stream_writer is closed"
    else
      case impl of
        PbfWriter {opts, sink, buf, count} =>
          let
            val maxBlk = if #blockSize opts > 0 then #blockSize opts else 8000
          in
            buf := elem :: !buf;
            count := !count + 1;
            if !count >= maxBlk then flushPbfBlock (opts, sink, buf, count) else ()
          end
      | XmlWriter {opts, xw, ...} =>
          writeXmlElem (opts, xw, elem)

  fun closeWriter (StreamWriter {impl, closed}) =
    if !closed then ()
    else
      (case impl of
         PbfWriter {opts, sink, buf, count} =>
           (flushPbfBlock (opts, sink, buf, count); ByteSink.flush sink)
       | XmlWriter {opts, sink, xw, ...} =>
           (if #pretty opts then
              XmlStream.writeEvent (xw, XmlStream.Characters {text = "\n", ignorable = true, cdata = false})
            else ();
            XmlStream.writeEvent (xw, XmlStream.EndElement (xmlName "osm"));
            XmlStream.finishWriter xw;
            ByteSink.flush sink);
       closed := true)

  (* ---- Whole-document codecs ---- *)

  fun readFromSource (fmt : format, opts : read_options, src : ByteSource.source) : document =
    let
      val lim = #limits opts
      val r = openReader {format = fmt, options = opts} src
      val nodeCnt = ref 0
      val partCnt = ref 0
      fun loop (ns, ws, rs, css) =
        case nextElement r of
          NONE =>
            (closeReader r;
             {header = readerHeader r,
              nodes = List.rev ns,
              ways = List.rev ws,
              relations = List.rev rs,
              changesets = List.rev css})
        | SOME (NodeElem n) =>
            (nodeCnt := !nodeCnt + 1;
             L.checkCoords (lim, !nodeCnt);
             loop (n :: ns, ws, rs, css))
        | SOME (WayElem w) =>
            (partCnt := !partCnt + 1;
             L.checkParts (lim, !partCnt);
             loop (ns, w :: ws, rs, css))
        | SOME (RelationElem rel) =>
            (partCnt := !partCnt + 1;
             L.checkParts (lim, !partCnt);
             loop (ns, ws, rel :: rs, css))
        | SOME (ChangesetElem cs) =>
            (partCnt := !partCnt + 1;
             L.checkParts (lim, !partCnt);
             loop (ns, ws, rs, cs :: css))
    in
      loop ([], [], [], [])
      handle ex => (closeReader r; raise ex)
    end

  fun decodePbfWith opts bytes =
    let
      val _ = L.checkInputBytes (#limits opts, IntInf.fromInt (Word8Vector.length bytes))
      val src = ByteSource.fromBytes bytes
    in
      readFromSource (Pbf, opts, src)
    end

  fun decodePbf bytes = decodePbfWith defaultReadOptions bytes

  fun decodeXmlWith opts xml =
    let
      val _ = L.checkInputBytes (#limits opts, IntInf.fromInt (String.size xml))
      val src = ByteSource.fromBytes (Byte.stringToBytes xml)
    in
      readFromSource (OsmXml, opts, src)
    end

  fun decodeXml xml = decodeXmlWith defaultReadOptions xml

  fun encodeToSink (openFn : header option -> ByteSink.sink -> stream_writer, sink : ByteSink.sink, doc : document) =
    let
      val w = openFn (#header doc) sink
      val () = List.app (fn n => writeElement (w, NodeElem n)) (#nodes doc)
      val () = List.app (fn wy => writeElement (w, WayElem wy)) (#ways doc)
      val () = List.app (fn rl => writeElement (w, RelationElem rl)) (#relations doc)
      val () = List.app (fn cs => writeElement (w, ChangesetElem cs)) (#changesets doc)
      val () = closeWriter w
    in
      ()
    end

  fun encodePbfWith opts doc =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val () = encodeToSink (openPbfWriter opts, sink, doc)
    in
      finish ()
    end

  fun encodePbf doc = encodePbfWith defaultPbfWriteOptions doc

  fun encodeXmlWith opts doc =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val () = encodeToSink (openXmlWriter opts, sink, doc)
    in
      Byte.bytesToString (finish ())
    end

  fun encodeXml doc = encodeXmlWith defaultXmlWriteOptions doc

  fun readFileWith (fmt, opts) path =
    let
      val _ = L.validate (#limits opts)
      val src = ByteSource.fromFile path
    in
      (L.checkInputBytes (#limits opts, ByteSource.size src);
       readFromSource (fmt, opts, src))
      before ByteSource.close src
      handle ex => (ByteSource.close src; raise ex)
    end

  fun readFile fmt path = readFileWith (fmt, defaultReadOptions) path

  fun writePbfFile opts path doc =
    FileIo.withAtomicFile path (fn sink => encodeToSink (openPbfWriter opts, sink, doc))

  fun writeXmlFile opts path doc =
    FileIo.withAtomicFile path (fn sink => encodeToSink (openXmlWriter opts, sink, doc))

  (* ---- Geometry Assembly ---- *)

  fun resolveWayCoords (lookupNode : IntInf.int -> (real * real) option) (w : way) : (IntInf.int * G.coord) list =
    let
      val n = Vector.length (#refs w)
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          let val nid = Vector.sub (#refs w, i)
          in
            case lookupNode nid of
              SOME (lon, lat) => loop (i + 1, (nid, G.xy (lon, lat)) :: acc)
            | NONE => loop (i + 1, acc)
          end
    in
      loop (0, [])
    end

  fun wayToLineString lookupNode way =
    let
      val pts = List.map #2 (resolveWayCoords lookupNode way)
    in
      if length pts < 2 then NONE
      else SOME (G.make (SOME 4326) G.XY (G.LineString (Vector.fromList pts)))
    end

  fun closeRingCoords (cs : G.coord list) : G.coord vector option =
    case cs of
      [] => NONE
    | c0 :: _ =>
        let
          val last = List.last cs
          val closed =
            if G.coordEqual (c0, last) then cs
            else cs @ [c0]
        in
          if length closed < 4 then NONE
          else SOME (Vector.fromList closed)
        end

  fun wayToPolygon lookupNode way =
    let
      val n = Vector.length (#refs way)
    in
      if n < 4 then NONE
      else if Vector.sub (#refs way, 0) <> Vector.sub (#refs way, n - 1) then NONE
      else
        let
          val pts = List.map #2 (resolveWayCoords lookupNode way)
        in
          case closeRingCoords pts of
            NONE => NONE
          | SOME ring =>
              let val g = G.make (SOME 4326) G.XY (G.Polygon (SOME {exterior = ring, holes = Vector.fromList []}))
              in SOME (G.normalize g) end
        end
    end

  (* Stitch open/closed way node sequences into closed coordinate rings. *)
  fun stitchRings (segs : (IntInf.int * G.coord) list list) : G.coord vector list =
    let
      fun isClosed [] = false
        | isClosed [_] = false
        | isClosed (x :: rest) = #1 x = #1 (List.last (x :: rest))
      fun popMatching (targetId : IntInf.int, xs : (IntInf.int * G.coord) list list) :
          ((IntInf.int * G.coord) list * (IntInf.int * G.coord) list list) option =
        let
          fun go (_, []) = NONE
            | go (seenRev, s :: rest) =
                case s of
                  (hId, _) :: (_ :: _) =>
                    let val tId = #1 (List.last s) in
                      if hId = targetId then SOME (s, List.revAppend (seenRev, rest))
                      else if tId = targetId then SOME (List.rev s, List.revAppend (seenRev, rest))
                      else go (s :: seenRev, rest)
                    end
                | _ => go (seenRev, rest)
        in
          go ([], xs)
        end
      (* Maintain chain as two halves (front, backRev) so extending either end is O(len(seg)). *)
      fun extendChain (headId : IntInf.int, tailId : IntInf.int,
                       front : (IntInf.int * G.coord) list,
                       backRev : (IntInf.int * G.coord) list,
                       pool : (IntInf.int * G.coord) list list) =
        if headId = tailId then (front @ List.rev backRev, pool)
        else
          case popMatching (tailId, pool) of
            SOME (_ :: (sRest as _ :: _), pool') =>
              let
                val backRev' = List.revAppend (sRest, backRev)
                val newTail = #1 (hd backRev')
              in
                extendChain (headId, newTail, front, backRev', pool')
              end
          | _ =>
              case popMatching (headId, pool) of
                SOME (_ :: (sRest as _ :: _), pool') =>
                  let
                    val front' = List.revAppend (sRest, front)
                    val newHead = #1 (hd front')
                  in
                    extendChain (newHead, tailId, front', backRev, pool')
                  end
              | _ => (front @ List.rev backRev, pool)
      fun buildAll ([], acc) = List.rev acc
        | buildAll (s :: rest, acc) =
            if length s < 2 then buildAll (rest, acc)
            else if isClosed s then
              (case closeRingCoords (List.map #2 s) of
                 SOME ring => buildAll (rest, ring :: acc)
               | NONE => buildAll (rest, acc))
            else
              let
                val headId = #1 (hd s)
                val tailId = #1 (List.last s)
                val (chain, rest') = extendChain (headId, tailId, s, [], rest)
              in
                if isClosed chain then
                  (case closeRingCoords (List.map #2 chain) of
                     SOME ring => buildAll (rest', ring :: acc)
                   | NONE => buildAll (rest', acc))
                else
                  buildAll (rest', acc)
              end
    in
      buildAll (segs, [])
    end

  fun ringSignedArea (ring : G.coord vector) : real =
    let
      val n = Vector.length ring
      fun loop (i, acc) =
        if i >= n - 1 then acc * 0.5
        else
          let
            val p = Vector.sub (ring, i)
            val q = Vector.sub (ring, i + 1)
          in
            loop (i + 1, acc + (#x p * #y q - #x q * #y p))
          end
    in
      if n < 4 then 0.0 else loop (0, 0.0)
    end

  fun pointInRing (pt : G.coord, ring : G.coord vector) : bool =
    let
      val n = Vector.length ring
      val px = #x pt
      val py = #y pt
      fun loop (i, inside) =
        if i >= n - 1 then inside
        else
          let
            val a = Vector.sub (ring, i)
            val b = Vector.sub (ring, i + 1)
            val ay = #y a
            val by = #y b
            val cross = (ay > py) <> (by > py)
          in
            if cross then
              let val xInt = #x a + (py - ay) * (#x b - #x a) / (by - ay)
              in loop (i + 1, if px < xInt then not inside else inside) end
            else loop (i + 1, inside)
          end
    in
      if n < 4 then false else loop (0, false)
    end

  fun ringSamplePoint (ring : G.coord vector) : G.coord =
    let
      val poly = G.make (SOME 4326) G.XY (G.Polygon (SOME {exterior = ring, holes = Vector.fromList []}))
    in
      case GeoTopo.pointOnSurface poly of
        SOME c => c
      | NONE => Vector.sub (ring, 0)
    end

  fun relationToMultiPolygon (lookupNode, lookupWay) (rel : relation) : GeoGeom.t option =
    let
      val outerSegs = ref []
      val innerSegs = ref []
      val fallbackSegs = ref []
      val () = List.app (fn m =>
        case #memberType m of
          WayMember =>
            (case lookupWay (#refId m) of
               SOME w =>
                 let val seg = resolveWayCoords lookupNode w in
                   if length seg < 2 then ()
                   else if #role m = "outer" then outerSegs := seg :: !outerSegs
                   else if #role m = "inner" then innerSegs := seg :: !innerSegs
                   else if #role m = "" then fallbackSegs := seg :: !fallbackSegs
                   else ()
                 end
             | NONE => ())
        | _ => ()) (#members rel)
      val outersInput =
        if null (!outerSegs) then List.rev (!fallbackSegs) else List.rev (!outerSegs)
      val outerRings = stitchRings outersInput
      val innerRings = stitchRings (List.rev (!innerSegs))
    in
      if null outerRings then NONE
      else
        let
          val outerVec = Vector.fromList outerRings
          val nOuters = Vector.length outerVec
          val indexedOuters =
            List.tabulate (nOuters, fn i =>
              let val r = Vector.sub (outerVec, i)
              in (i, r, Real.abs (ringSignedArea r)) end)
          val holesArr = Array.array (nOuters, [])
          val () = List.app (fn hole =>
            let
              val holeArea = Real.abs (ringSignedArea hole)
              val sample = ringSamplePoint hole
              val enclosing =
                List.filter (fn (_, oring, outerArea) =>
                  holeArea < outerArea andalso pointInRing (sample, oring)) indexedOuters
              val sorted =
                ListSort.sort (fn ((_, _, a1), (_, _, a2)) => Real.compare (a1, a2)) enclosing
            in
              case sorted of
                (idx, _, _) :: _ => Array.update (holesArr, idx, hole :: Array.sub (holesArr, idx))
              | [] => ()
            end) innerRings
          val polys =
            Vector.tabulate (nOuters, fn i =>
              {exterior = Vector.sub (outerVec, i),
               holes = Vector.fromList (List.rev (Array.sub (holesArr, i)))})
          val geom =
            if Vector.length polys = 1 then
              G.Polygon (SOME (Vector.sub (polys, 0)))
            else
              G.MultiPolygon polys
        in
          SOME (G.normalize (G.make (SOME 4326) G.XY geom))
        end
    end

  fun isAreaWay (tags : (string * string) list) : bool =
    let
      fun find k = List.find (fn (tk, _) => tk = k) tags
    in
      case find "area" of
        SOME (_, "no") => false
      | SOME (_, "yes") => true
      | _ =>
          List.exists (fn (k, v) =>
            k = "building" orelse k = "landuse" orelse k = "leisure"
            orelse k = "amenity" orelse k = "natural" orelse k = "boundary"
            orelse (k = "waterway" andalso v = "riverbank")) tags
    end

  fun isMultipolygonRel (tags : (string * string) list) : bool =
    List.exists (fn (k, v) => k = "type" andalso (v = "multipolygon" orelse v = "boundary")) tags

  fun assembleFeatures (doc : document) : G.feature list =
    let
      val nodeMap =
        List.foldl (fn (n, m) => IdMap.insert (m, #id n, (#lon n, #lat n))) IdMap.empty (#nodes doc)
      val wayMap =
        List.foldl (fn (w, m) => IdMap.insert (m, #id w, w)) IdMap.empty (#ways doc)
      fun lookupNode id = IdMap.find (nodeMap, id)
      fun lookupWay id = IdMap.find (wayMap, id)
      val nodeFeats =
        List.mapPartial (fn n =>
          if null (#tags n) then NONE
          else SOME {
            id = SOME ("node/" ^ fmtIntInf (#id n)),
            geometry = SOME (G.make (SOME 4326) G.XY (G.Point (SOME (G.xy (#lon n, #lat n))))),
            props = #tags n
          }) (#nodes doc)
      val mpWayMap =
        List.foldl (fn (r, m) =>
          if not (isMultipolygonRel (#tags r)) then m
          else
            List.foldl (fn (mem, m2) =>
              case #memberType mem of
                WayMember => IdMap.insert (m2, #refId mem, ())
              | _ => m2) m (#members r)) IdMap.empty (#relations doc)
      val wayFeats =
        List.mapPartial (fn w =>
          if null (#tags w) andalso IdMap.member (mpWayMap, #id w) then NONE
          else
            let
              val gOpt =
                if isAreaWay (#tags w) then
                  case wayToPolygon lookupNode w of
                    SOME p => SOME p
                  | NONE => wayToLineString lookupNode w
                else wayToLineString lookupNode w
            in
              case gOpt of
                NONE => NONE
              | SOME g => SOME {
                  id = SOME ("way/" ^ fmtIntInf (#id w)),
                  geometry = SOME g,
                  props = #tags w
                }
            end) (#ways doc)
      val relFeats =
        List.mapPartial (fn r =>
          if not (isMultipolygonRel (#tags r)) then NONE
          else
            case relationToMultiPolygon (lookupNode, lookupWay) r of
              NONE => NONE
            | SOME g => SOME {
                id = SOME ("relation/" ^ fmtIntInf (#id r)),
                geometry = SOME g,
                props = #tags r
              }) (#relations doc)
    in
      nodeFeats @ wayFeats @ relFeats
    end
end
