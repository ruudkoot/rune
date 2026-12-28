(* I/O, FITS, XML, and JSON boundary adapters for `lib/astro`.

   Implements: ASTRO_IO *)
structure AstroIo :> ASTRO_IO =
struct
  val pi = AstroConst.pi
  val twoPi = AstroConst.twoPi
  val degToRad = AstroConst.degToRad
  val radToDeg = AstroConst.radToDeg
  val arcminToRad = AstroConst.degToRad / 60.0
  val radToArcmin = 60.0 * AstroConst.radToDeg

  fun fail (code, ctx, msg) =
    raise AstroError.Error {
      code = code,
      context = ctx,
      message = msg
    }

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun formatErr (ctx, msg) = fail (AstroError.FormatError, ctx, msg)
  fun limitErr (ctx, msg) = fail (AstroError.LimitExceeded, ctx, msg)
  fun checksumErr (ctx, msg) = fail (AstroError.ChecksumMismatch, ctx, msg)
  fun missingErr (ctx, msg) = fail (AstroError.MissingData, ctx, msg)
  fun outOfRangeErr (ctx, msg) = fail (AstroError.OutOfRange, ctx, msg)
  fun ioErr (ctx, msg) = fail (AstroError.IoError, ctx, msg)

  fun ensureFinite (ctx, name, x) =
    if Real.isFinite x then x
    else invalidArg (ctx, name ^ " must be finite")

  fun trimStr s =
    let
      val n = size s
      fun left i = if i < n andalso Ascii.isSpace (String.sub (s, i)) then left (i + 1) else i
      fun right j = if j > 0 andalso Ascii.isSpace (String.sub (s, j - 1)) then right (j - 1) else j
      val i = left 0
      val j = right n
    in
      if i >= j then "" else String.substring (s, i, j - i)
    end

  fun parseRealStrict (ctx, field, s) =
    let
      val t = trimStr s
      val n = size t
    in
      if n = 0 then formatErr (ctx, "empty numeric field " ^ field)
      else
        let
          fun isDig c = c >= #"0" andalso c <= #"9"
          fun scanDigs i = if i < n andalso isDig (String.sub (t, i)) then scanDigs (i + 1) else i
          val (neg, i0) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"~" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val i1 = scanDigs i0
          val intDigs = i1 - i0
          val (hasDot, i2, fracDigs) =
            if i1 < n andalso String.sub (t, i1) = #"." then
              let val j = scanDigs (i1 + 1) in (true, j, j - (i1 + 1)) end
            else (false, i1, 0)
          val () =
            if intDigs = 0 andalso fracDigs = 0 then
              formatErr (ctx, "invalid real in " ^ field ^ ": " ^ t)
            else ()
          val intPart = if intDigs = 0 then "0" else String.substring (t, i0, intDigs)
          val fracPart =
            if hasDot then
              if fracDigs = 0 then ".0" else "." ^ String.substring (t, i1 + 1, fracDigs)
            else ""
          val expPart =
            if i2 = n then ""
            else
              let val ec = String.sub (t, i2) in
                if ec = #"e" orelse ec = #"E" orelse ec = #"d" orelse ec = #"D" then
                  let
                    val (eNeg, e0) =
                      if i2 + 1 < n andalso (String.sub (t, i2 + 1) = #"-" orelse String.sub (t, i2 + 1) = #"~") then (true, i2 + 2)
                      else if i2 + 1 < n andalso String.sub (t, i2 + 1) = #"+" then (false, i2 + 2)
                      else (false, i2 + 1)
                    val e1 = scanDigs e0
                  in
                    if e1 > e0 andalso e1 = n then
                      "e" ^ (if eNeg then "~" else "") ^ String.substring (t, e0, e1 - e0)
                    else formatErr (ctx, "invalid real in " ^ field ^ ": " ^ t)
                  end
                else formatErr (ctx, "invalid real in " ^ field ^ ": " ^ t)
              end
          val sml = (if neg then "~" else "") ^ intPart ^ fracPart ^ expPart
        in
          case Real.fromString sml of
            SOME r => if Real.isFinite r then r else formatErr (ctx, "non-finite " ^ field)
          | NONE => formatErr (ctx, "invalid real in " ^ field ^ ": " ^ t)
        end
    end

  fun parseIntStrict (ctx, field, s) =
    let
      val t = trimStr s
      val n = size t
    in
      if n = 0 then formatErr (ctx, "empty integer field " ^ field)
      else
        let
          val (neg, start) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"~" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val () =
            if start >= n then formatErr (ctx, "invalid integer in " ^ field ^ ": " ^ t)
            else ()
          fun checkDigs i =
            if i >= n then ()
            else
              let val c = String.sub (t, i) in
                if c >= #"0" andalso c <= #"9" then checkDigs (i + 1)
                else formatErr (ctx, "invalid integer in " ^ field ^ ": " ^ t)
              end
          val () = checkDigs start
          val sml = (if neg then "~" else "") ^ String.extract (t, start, NONE)
        in
          (case Int.fromString sml of
             SOME v => v
           | NONE => formatErr (ctx, "integer out of range in " ^ field ^ ": " ^ t))
          handle Overflow => formatErr (ctx, "integer out of range in " ^ field ^ ": " ^ t)
        end
    end

  fun intInfFitsInt (n : IntInf.int) : bool =
    let
      val loOk = case Int.minInt of NONE => true | SOME m => IntInf.<= (Int.toLarge m, n)
      val hiOk = case Int.maxInt of NONE => true | SOME m => IntInf.<= (n, Int.toLarge m)
    in
      loOk andalso hiOk
    end

  fun int64ToIntChecked (ctx : string, label : string, x : Int64.int) : int =
    Int64.toInt x
    handle Overflow => outOfRangeErr (ctx, label ^ " overflows Int.int")

  (* ---- IERS EOP ByteSource Parsers ---- *)

  fun readSourceLines (ctx, lim : AstroLimits.t, src : ByteSource.source) : string list =
    let
      val _ = AstroLimits.validate lim
      val totalSize = ByteSource.size src
        handle IO.Io {name, ...} => ioErr (ctx, "ByteSource.size failed: " ^ name)
      val _ =
        if totalSize > #maxFileBytes lim then
          limitErr (ctx, "file size exceeds maxFileBytes")
        else ()
      val chunkSize = 65536
      fun stripCr rawLine =
        if size rawLine > 0 andalso String.sub (rawLine, size rawLine - 1) = #"\r"
        then String.substring (rawLine, 0, size rawLine - 1)
        else rawLine
      fun loop (offset : IntInf.int, carryPartsRev : string list, accRev : string list) : string list =
        if offset >= totalSize then
          let
            val finalAcc =
              case carryPartsRev of
                [] => accRev
              | _ =>
                  let val tail = String.concat (List.rev carryPartsRev)
                  in if tail = "" then accRev else stripCr tail :: accRev end
          in
            List.rev finalAcc
          end
        else
          let
            val rem = totalSize - offset
            val toRead = if rem < IntInf.fromInt chunkSize then IntInf.toInt rem else chunkSize
            val bytes = ByteSource.readExact (src, offset, toRead)
              handle IO.Io {name, ...} => ioErr (ctx, "ByteSource.readExact failed: " ^ name)
                   | Subscript => ioErr (ctx, "ByteSource.readExact subscript error")
            val chunkStr = Byte.bytesToString bytes
            val n = size chunkStr
            fun scanLines (start, i, curCarryRev, linesAcc) =
              if i >= n then
                let
                  val nextCarryRev =
                    if start < n then String.extract (chunkStr, start, NONE) :: curCarryRev
                    else curCarryRev
                in
                  (nextCarryRev, linesAcc)
                end
              else if String.sub (chunkStr, i) = #"\n" then
                let
                  val seg = String.substring (chunkStr, start, i - start)
                  val rawLine =
                    case curCarryRev of
                      [] => seg
                    | _ => String.concat (List.rev (seg :: curCarryRev))
                  val line = stripCr rawLine
                in
                  scanLines (i + 1, i + 1, [], line :: linesAcc)
                end
              else scanLines (start, i + 1, curCarryRev, linesAcc)
            val (nextCarryRev, nextAcc) = scanLines (0, 0, carryPartsRev, accRev)
          in
            loop (offset + IntInf.fromInt toRead, nextCarryRev, nextAcc)
          end
    in
      loop (0, [], [])
    end

  fun parseIersFinals2000A (lim : AstroLimits.t) (src : ByteSource.source) : AstroTime.eop_table =
    let
      val lines = readSourceLines ("AstroIo.parseIersFinals2000A", lim, src)
    in
      AstroTime.parseIersFinals2000ALines lim (fn emit => List.app emit lines)
    end

  fun parseIersEopc04 (lim : AstroLimits.t) (src : ByteSource.source) : AstroTime.eop_table =
    let
      val lines = readSourceLines ("AstroIo.parseIersEopc04", lim, src)
    in
      AstroTime.parseIersEopc04Lines lim (fn emit => List.app emit lines)
    end

  (* ---- CCSDS OMM XML & JSON Parsers ---- *)

  fun xmlLocalEq (elem : Xml.element, target : string) : bool =
    String.map Char.toUpper (#localName (#name elem)) = target

  fun xmlFindChildLocal (elem : Xml.element, localUpper : string) : Xml.element option =
    let
      fun search [] = NONE
        | search (c :: cs) =
            if xmlLocalEq (c, localUpper) then SOME c else search cs
    in
      search (Xml.childElements elem)
    end

  fun xmlFindDescendant (elem : Xml.element, localUpper : string) : Xml.element option =
    case xmlFindChildLocal (elem, localUpper) of
      SOME c => SOME c
    | NONE =>
        let
          fun search [] = NONE
            | search (c :: cs) =
                case xmlFindDescendant (c, localUpper) of
                  SOME found => SOME found
                | NONE => search cs
        in
          search (Xml.childElements elem)
        end

  fun xmlFieldOpt (elem : Xml.element, name : string) : string option =
    case xmlFindDescendant (elem, name) of
      SOME c =>
        let val s = trimStr (Xml.textContent c) in
          if s = "" then NONE else SOME s
        end
    | NONE => NONE

  fun xmlFieldReq (ctx : string, elem : Xml.element, name : string) : string =
    case xmlFieldOpt (elem, name) of
      SOME s => s
    | NONE => missingErr (ctx, "missing OMM XML element <" ^ name ^ ">")

  fun parseSingleOmmXml (ctx, ommElem : Xml.element) : AstroOrbit.gp_elements =
    let
      val objName = xmlFieldOpt (ommElem, "OBJECT_NAME")
      val intl = case xmlFieldOpt (ommElem, "OBJECT_ID") of SOME s => s | NONE => ""
      val epochStr = xmlFieldReq (ctx, ommElem, "EPOCH")
      val epoch = AstroTime.fromIsoUtc epochStr
        handle AstroError.Error {message, ...} => formatErr (ctx, "invalid OMM EPOCH: " ^ message)
      val mm = parseRealStrict (ctx, "MEAN_MOTION", xmlFieldReq (ctx, ommElem, "MEAN_MOTION"))
      val ecc = parseRealStrict (ctx, "ECCENTRICITY", xmlFieldReq (ctx, ommElem, "ECCENTRICITY"))
      val inc = parseRealStrict (ctx, "INCLINATION", xmlFieldReq (ctx, ommElem, "INCLINATION"))
      val raan = parseRealStrict (ctx, "RA_OF_ASC_NODE", xmlFieldReq (ctx, ommElem, "RA_OF_ASC_NODE"))
      val argp = parseRealStrict (ctx, "ARG_OF_PERICENTER", xmlFieldReq (ctx, ommElem, "ARG_OF_PERICENTER"))
      val ma = parseRealStrict (ctx, "MEAN_ANOMALY", xmlFieldReq (ctx, ommElem, "MEAN_ANOMALY"))

      val ephemType = case xmlFieldOpt (ommElem, "EPHEMERIS_TYPE") of
        SOME s => parseIntStrict (ctx, "EPHEMERIS_TYPE", s)
      | NONE => 0
      val clsChar = case xmlFieldOpt (ommElem, "CLASSIFICATION_TYPE") of
        SOME s => if size s >= 1 then String.sub (s, 0) else #"U"
      | NONE => #"U"
      val noradId = case xmlFieldOpt (ommElem, "NORAD_CAT_ID") of
        SOME s => parseIntStrict (ctx, "NORAD_CAT_ID", s)
      | NONE => 0
      val elsetNo = case xmlFieldOpt (ommElem, "ELEMENT_SET_NO") of
        SOME s => parseIntStrict (ctx, "ELEMENT_SET_NO", s)
      | NONE => 999
      val revAtEpoch = case xmlFieldOpt (ommElem, "REV_AT_EPOCH") of
        SOME s => parseIntStrict (ctx, "REV_AT_EPOCH", s)
      | NONE => 0
      val bstar = case xmlFieldOpt (ommElem, "BSTAR") of
        SOME s => parseRealStrict (ctx, "BSTAR", s)
      | NONE => 0.0
      val ndot = case xmlFieldOpt (ommElem, "MEAN_MOTION_DOT") of
        SOME s => parseRealStrict (ctx, "MEAN_MOTION_DOT", s)
      | NONE => 0.0
      val nddot = case xmlFieldOpt (ommElem, "MEAN_MOTION_DDOT") of
        SOME s => parseRealStrict (ctx, "MEAN_MOTION_DDOT", s)
      | NONE => 0.0
    in
      {
        objectName = objName,
        noradId = noradId,
        classification = clsChar,
        intlDesignator = intl,
        epoch = epoch,
        meanMotionDot = ndot,
        meanMotionDdot = nddot,
        bstar = bstar,
        ephemerisType = ephemType,
        elementSetNo = elsetNo,
        inclinationDeg = inc,
        raanDeg = raan,
        eccentricity = ecc,
        argPeriapsisDeg = argp,
        meanAnomalyDeg = ma,
        meanMotionRevDay = mm,
        revAtEpoch = revAtEpoch
      }
    end

  fun parseOmmXml (doc : Xml.document) : AstroOrbit.gp_elements list =
    let
      val ctx = "AstroIo.parseOmmXml"
      val root = #root doc
      fun collectOmm (elem, acc) =
        if xmlLocalEq (elem, "OMM") then elem :: acc
        else List.foldl collectOmm acc (Xml.childElements elem)
      val ommElems = List.rev (collectOmm (root, []))
    in
      case ommElems of
        [] => formatErr (ctx, "no <omm> elements found in XML document")
      | _ => List.map (fn e => parseSingleOmmXml (ctx, e)) ommElems
    end

  fun jsonRealOpt (ctx, field, obj, key) =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (Json.Number s) => SOME (parseRealStrict (ctx, field, s))
    | SOME (Json.String s) => SOME (parseRealStrict (ctx, field, s))
    | SOME _ => formatErr (ctx, "expected numeric JSON field " ^ key)

  fun jsonRealReq (ctx, obj, key) =
    case jsonRealOpt (ctx, key, obj, key) of
      SOME r => r
    | NONE => missingErr (ctx, "missing OMM JSON field " ^ key)

  fun jsonIntOpt (ctx, obj, key) =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (v as Json.Number s) =>
        (case Json.toInt v of
          SOME i => SOME i
        | NONE =>
            let
              val r = parseRealStrict (ctx, key, s)
            in
              if Real.!= (Real.realTrunc r, r) orelse Real.abs r > 4.5e15 then
                formatErr (ctx, "expected integer JSON field " ^ key ^ ": " ^ s)
              else
                SOME (Real.round r
                      handle Overflow => formatErr (ctx, "integer JSON field out of range " ^ key ^ ": " ^ s))
            end)
    | SOME (Json.String s) => SOME (parseIntStrict (ctx, key, s))
    | SOME _ => formatErr (ctx, "expected integer JSON field " ^ key)

  fun jsonStrOpt (ctx, obj, key) =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (Json.String s) =>
        let val t = trimStr s in if t = "" then NONE else SOME t end
    | SOME _ => formatErr (ctx, "expected string JSON field " ^ key)

  fun parseSingleOmmJson (ctx, obj : Json.value) : AstroOrbit.gp_elements =
    let
      val _ =
        case obj of
          Json.Object _ => ()
        | _ => formatErr (ctx, "OMM JSON entry must be an object")
      val objName = jsonStrOpt (ctx, obj, "OBJECT_NAME")
      val intl = case jsonStrOpt (ctx, obj, "OBJECT_ID") of SOME s => s | NONE => ""
      val epochStr = case jsonStrOpt (ctx, obj, "EPOCH") of
        SOME s => s
      | NONE => missingErr (ctx, "missing OMM JSON field EPOCH")
      val epoch = AstroTime.fromIsoUtc epochStr
        handle AstroError.Error {message, ...} => formatErr (ctx, "invalid OMM EPOCH: " ^ message)
      val mm = jsonRealReq (ctx, obj, "MEAN_MOTION")
      val ecc = jsonRealReq (ctx, obj, "ECCENTRICITY")
      val inc = jsonRealReq (ctx, obj, "INCLINATION")
      val raan = jsonRealReq (ctx, obj, "RA_OF_ASC_NODE")
      val argp = jsonRealReq (ctx, obj, "ARG_OF_PERICENTER")
      val ma = jsonRealReq (ctx, obj, "MEAN_ANOMALY")
      val ephemType = Option.getOpt (jsonIntOpt (ctx, obj, "EPHEMERIS_TYPE"), 0)
      val clsChar = case jsonStrOpt (ctx, obj, "CLASSIFICATION_TYPE") of
        SOME s => String.sub (s, 0)
      | NONE => #"U"
      val noradId = Option.getOpt (jsonIntOpt (ctx, obj, "NORAD_CAT_ID"), 0)
      val elsetNo = Option.getOpt (jsonIntOpt (ctx, obj, "ELEMENT_SET_NO"), 999)
      val revAtEpoch = Option.getOpt (jsonIntOpt (ctx, obj, "REV_AT_EPOCH"), 0)
      val bstar = Option.getOpt (jsonRealOpt (ctx, "BSTAR", obj, "BSTAR"), 0.0)
      val ndot = Option.getOpt (jsonRealOpt (ctx, "MEAN_MOTION_DOT", obj, "MEAN_MOTION_DOT"), 0.0)
      val nddot = Option.getOpt (jsonRealOpt (ctx, "MEAN_MOTION_DDOT", obj, "MEAN_MOTION_DDOT"), 0.0)
    in
      {
        objectName = objName,
        noradId = noradId,
        classification = clsChar,
        intlDesignator = intl,
        epoch = epoch,
        meanMotionDot = ndot,
        meanMotionDdot = nddot,
        bstar = bstar,
        ephemerisType = ephemType,
        elementSetNo = elsetNo,
        inclinationDeg = inc,
        raanDeg = raan,
        eccentricity = ecc,
        argPeriapsisDeg = argp,
        meanAnomalyDeg = ma,
        meanMotionRevDay = mm,
        revAtEpoch = revAtEpoch
      }
    end

  fun parseOmmJson (v : Json.value) : AstroOrbit.gp_elements list =
    let
      val ctx = "AstroIo.parseOmmJson"
    in
      case v of
        Json.Object _ => [parseSingleOmmJson (ctx, v)]
      | Json.Array xs => List.map (fn item => parseSingleOmmJson (ctx, item)) xs
      | _ => formatErr (ctx, "expected JSON object or array for OMM")
    end

  (* ---- FITS WCS Adapters ---- *)

  fun fitsCardsToWcsCards (hdr : Fits.header) : Wcs.header_card list =
    List.foldr (fn (c, acc) =>
      case c of
        Fits.KeyCard {keyword, value, ...} =>
          (case value of
             Fits.ValLogical b => (keyword, Wcs.HdrLogical b) :: acc
           | Fits.ValInt n => (keyword, Wcs.HdrInt n) :: acc
           | Fits.ValReal r => (keyword, Wcs.HdrReal r) :: acc
           | Fits.ValString s => (keyword, Wcs.HdrString s) :: acc
           | _ => acc)
      | _ => acc) [] (Fits.headerCards hdr)

  fun resolveTabFromDoc (ctx : string, docOpt : Fits.document option) {extName : string, extVer : int option} : Wcs.tab_table option =
    case docOpt of
      NONE => NONE
    | SOME doc =>
        let
          val hduOpt =
            case extVer of
              SOME v =>
                (case Fits.findHduVersion (doc, extName, v) of
                   SOME (_, h) => SOME h
                 | NONE => Option.map #2 (Fits.findHdu (doc, extName)))
            | NONE => Option.map #2 (Fits.findHdu (doc, extName))
        in
          case hduOpt of
            NONE => NONE
          | SOME hdu =>
              (case #data hdu of
                 Fits.TableData tbl =>
                   let
                     fun cellToReals (colName, c) =
                       case c of
                         FitsTable.Float64Cell v => v
                       | FitsTable.Float32Cell v => v
                       | FitsTable.Int16Cell v => Vector.map Real.fromInt v
                       | FitsTable.Int32Cell v => Vector.map (Real.fromLargeInt o Int32.toLarge) v
                       | FitsTable.Int64Cell v => Vector.map (Real.fromLargeInt o Int64.toLarge) v
                       | FitsTable.ByteCell v => Vector.tabulate (Word8Vector.length v, fn i => Real.fromInt (Word8.toInt (Word8Vector.sub (v, i))))
                       | _ => formatErr (ctx, "unsupported WCS table column cell type in '" ^ colName ^ "'")
                     fun extractCol (sp : FitsTable.column_spec, acc) =
                       let
                         val colName = #name sp
                         val colCells = FitsTable.getColumn (tbl, colName)
                       in
                         if Vector.length colCells = 0 then acc
                         else
                           let
                             val vecOpt =
                               SOME (
                                 if Vector.length colCells = 1 then
                                   cellToReals (colName, Vector.sub (colCells, 0))
                                 else
                                   Vector.tabulate (Vector.length colCells, fn r =>
                                     let val v = cellToReals (colName, Vector.sub (colCells, r))
                                     in
                                       if Vector.length v >= 1 then Vector.sub (v, 0)
                                       else formatErr (ctx, "empty cell in WCS table column '" ^ colName ^ "'")
                                     end)
                               )
                               handle AstroError.Error {code = AstroError.FormatError, ...} => NONE
                           in
                             case vecOpt of
                               SOME vec => (colName, vec) :: acc
                             | NONE => acc
                           end
                       end
                     val cols = List.rev (List.foldl extractCol [] (FitsTable.schema tbl))
                   in
                     SOME {columns = cols}
                   end
               | _ => formatErr (ctx, "WCS extension '" ^ extName ^ "' is not a FITS table"))
        end

  fun wcsFromFitsHeader {header : Fits.header, alt : char option, docOpt : Fits.document option} : Wcs.t =
    let
      val ctx = "AstroIo.wcsFromFitsHeader"
    in
      Wcs.fromHeaderCards {
        cards = fitsCardsToWcsCards header,
        alt = alt,
        resolveTab = resolveTabFromDoc (ctx, docOpt)
      }
    end

  fun wcsToFitsHeader {wcs : Wcs.t, alt : char option} : Fits.header =
    let
      val cards = Wcs.toHeaderCards {wcs = wcs, alt = alt}
    in
      List.foldl (fn ((k, v), h) =>
        let
          val fv =
            case v of
              Wcs.HdrLogical b => Fits.ValLogical b
            | Wcs.HdrInt n => Fits.ValInt n
            | Wcs.HdrReal r => Fits.ValReal r
            | Wcs.HdrString s => Fits.ValString s
        in
          Fits.setCard (h, k, fv, NONE)
        end) Fits.emptyHeader cards
    end

  (* ---- IVOA MOC 2.0 JSON & FITS Codecs ---- *)

  val maxSmocOrder : int = 29

  fun npixAtOrder (ord : int) : Word64.word =
    Word64.* (0w12, Word64.<< (0w1, Word.fromInt (2 * ord)))

  fun parseNonNegIntInf (ctx : string, s : string) : IntInf.int =
    if s = "" then formatErr (ctx, "empty integer token in SMOC JSON")
    else
      let
        val n = String.size s
        fun checkDigits i =
          if i >= n then ()
          else
            let val c = String.sub (s, i)
            in
              if c >= #"0" andalso c <= #"9" then checkDigits (i + 1)
              else formatErr (ctx, "invalid non-negative integer token '" ^ s ^ "'")
            end
        val () = checkDigits 0
      in
        case IntInf.fromString s of
          SOME v => v
        | NONE => formatErr (ctx, "unparseable integer token '" ^ s ^ "'")
      end

  fun smocFromJson (lim : AstroLimits.t) (v : Json.value) : AstroMoc.smoc =
    let
      val ctx = "AstroIo.smocFromJson"
      val () = AstroLimits.validate lim
      val maxRanges = #maxMocRanges lim
      val members =
        case Json.toObject v of
          SOME ms => ms
        | NONE => formatErr (ctx, "SMOC JSON must be an object mapping orders to pixel arrays")
      val totalCount = List.foldl (fn ((_, arrVal), acc) =>
        case Json.toArray arrVal of
          SOME xs => acc + List.length xs
        | NONE => formatErr (ctx, "SMOC JSON order entry must be an array")) 0 members
      val () =
        if totalCount > maxRanges then
          limitErr (ctx, "SMOC JSON pixel count exceeds limits.maxMocRanges")
        else ()
      val acc : (int * Word64.word) list ref = ref []
      val () = List.app (fn (ordStr, arrVal) =>
        let
          val ordInf = parseNonNegIntInf (ctx, ordStr)
          val () =
            if ordInf > IntInf.fromInt maxSmocOrder then
              outOfRangeErr (ctx, "SMOC JSON order exceeds 29")
            else ()
          val ord = IntInf.toInt ordInf
          val npixOrdInf = Word64.toLargeInt (npixAtOrder ord)
          val xs = Option.valOf (Json.toArray arrVal)
        in
          List.app (fn elem =>
            case Json.toIntInf elem of
              SOME pInf =>
                if pInf < 0 orelse pInf >= npixOrdInf then
                  outOfRangeErr (ctx, "SMOC JSON pixel index out of range for order")
                else
                  acc := (ord, Word64.fromLargeInt pInf) :: (!acc)
            | NONE => formatErr (ctx, "SMOC JSON pixel must be an integer")) xs
        end) members
    in
      AstroMoc.smocFromCells {maxOrder = maxSmocOrder, cells = Vector.fromList (!acc)}
    end

  fun uniqToCell (u : Word64.word) : int * Word64.word =
    let
      (* UNIQ = 4 * 4^order + ipix => find order such that 4*4^order <= u < 16*4^order *)
      fun findOrd (ord, base) =
        let val nextBase = Word64.* (base, 0w4)
        in
          if Word64.< (u, nextBase) orelse ord >= 29 then
            (ord, Word64.- (u, base))
          else
            findOrd (ord + 1, nextBase)
        end
    in
      findOrd (0, 0w4)
    end

  fun smocToJson (m : AstroMoc.smoc) : Json.value =
    let
      val uniqs = AstroMoc.smocToUniqs m
      val cells = Vector.foldr (fn (u, acc) => uniqToCell u :: acc) [] uniqs
      fun cmpOrderPix ((o1 : int, p1 : Word64.word), (o2, p2)) =
        case Int.compare (o1, o2) of
          EQUAL => Word64.compare (p1, p2)
        | ord => ord
      val sorted = ListSort.sort cmpOrderPix cells
      fun groupByOrd ([], curOpt, acc) =
            (case curOpt of
               NONE => List.rev acc
             | SOME (ord, pixsRev) => List.rev ((Int.toString ord, Json.Array (List.rev pixsRev)) :: acc))
        | groupByOrd ((ord, p) :: rest, NONE, acc) =
            groupByOrd (rest, SOME (ord, [Json.intInf (Word64.toLargeInt p)]), acc)
        | groupByOrd ((ord, p) :: rest, SOME (cOrd, pixsRev), acc) =
            let
              val j = Json.intInf (Word64.toLargeInt p)
            in
              if ord = cOrd then
                groupByOrd (rest, SOME (cOrd, j :: pixsRev), acc)
              else
                groupByOrd (rest, SOME (ord, [j]), (Int.toString cOrd, Json.Array (List.rev pixsRev)) :: acc)
            end
    in
      Json.Object (groupByOrd (sorted, NONE, []))
    end

  fun smocFromFits (hdu : Fits.hdu) : AstroMoc.smoc =
    let
      val ctx = "AstroIo.smocFromFits"
      val tbl =
        case #data hdu of
          Fits.TableData t => t
        | _ => formatErr (ctx, "SMOC FITS HDU must be a BINTABLE")
      val colName =
        case FitsTable.columnIndex (tbl, "NUNIQ") of
          SOME _ => "NUNIQ"
        | NONE =>
            (case FitsTable.columnIndex (tbl, "UNIQ") of
               SOME _ => "UNIQ"
             | NONE => missingErr (ctx, "missing NUNIQ column in SMOC FITS table"))
      val raw = FitsTable.getInt64s (tbl, colName)
      val uniqs = Vector.map (fn opt =>
        case opt of
          NONE => formatErr (ctx, "null value in SMOC NUNIQ column")
        | SOME u =>
            if u < 4 then formatErr (ctx, "invalid NUNIQ value < 4 in SMOC FITS table")
            else Word64.fromLargeInt (Int64.toLarge u)) raw
    in
      AstroMoc.smocFromUniqs AstroLimits.default uniqs
    end

  fun smocToFits (m : AstroMoc.smoc) : Fits.hdu =
    let
      val uniqs = AstroMoc.smocToUniqs m
      val maxOrd = AstroMoc.smocMaxOrder m
      val useInt32 = maxOrd <= 13
      val sp : FitsTable.column_spec = {
        name = "NUNIQ",
        colType = if useInt32 then FitsTable.ColInt32 else FitsTable.ColInt64,
        repeat = FitsTable.Fixed 1,
        tdim = NONE,
        unit = NONE,
        tscale = NONE,
        tzero = NONE,
        tnull = NONE,
        tdisp = NONE,
        comment = SOME "HEALPix NUNIQ index"
      }
      val cells = Vector.map (fn u =>
        let
          val iv = Word64.toLargeInt u
        in
          if useInt32 then
            FitsTable.Int32Cell (Vector.fromList [Int32.fromLarge iv])
          else
            FitsTable.Int64Cell (Vector.fromList [Int64.fromLarge iv])
        end) uniqs
      val tbl = FitsTable.fromColumns [{spec = sp, cells = cells}]
      val h0 = Fits.emptyHeader
      val h1 = Fits.setCard (h0, "PIXTYPE", Fits.ValString "HEALPIX", SOME "HEALPix pixelization")
      val h2 = Fits.setCard (h1, "ORDERING", Fits.ValString "NUNIQ", SOME "NUNIQ coding")
      val h3 = Fits.setCard (h2, "COORDSYS", Fits.ValString "C", SOME "ICRS equatorial")
      val h4 = Fits.setCard (h3, "MOCORDER", Fits.ValInt (IntInf.fromInt maxOrd), SOME "Maximum MOC order")
      val h5 = Fits.setCard (h4, "MOCDIM", Fits.ValString "SPACE", SOME "IVOA MOC 2.0 spatial coverage")
      val h6 = Fits.setCard (h5, "MOCVERS", Fits.ValString "2.0", SOME "IVOA MOC version")
    in
      Fits.binTableHdu (SOME "MOC", h6, tbl)
    end

  (* ---- Photometry FITS Conversions ---- *)

  fun fitsArrayToImage2d (arr : FitsArray.t) : AstroPhot.image2d =
    let
      val ctx = "AstroIo.fitsArrayToImage2d"
    in
      case FitsArray.shape arr of
        [w, h] =>
          if w < 1 orelse h < 1 then
            invalidArg (ctx, "2D image dimensions must be >= 1")
          else
            {width = w, height = h, data = FitsArray.toPhysicalReals arr}
      | _ => invalidArg (ctx, "expected a 2D FitsArray.t")
    end

  fun image2dToFitsArray (img : AstroPhot.image2d) : FitsArray.t =
    FitsArray.fromRealVector {shape = [#width img, #height img], bitpix = FitsArray.F64} (#data img)

  fun segMapToFitsArray (seg : AstroPhot.seg_map) : FitsArray.t =
    let
      val ctx = "AstroIo.segMapToFitsArray"
      val w = #width seg
      val h = #height seg
      val data = #data seg
      val () =
        if w < 1 orelse h < 1 then
          invalidArg (ctx, "segmentation map dimensions must be >= 1")
        else if IntInf.* (IntInf.fromInt w, IntInf.fromInt h) <> IntInf.fromInt (Vector.length data) then
          invalidArg (ctx, "segmentation map data length does not match width * height")
        else ()
    in
      FitsArray.Buffer.withBuffer
        {bitpix = FitsArray.I32, shape = [w, h], scaling = FitsArray.unitScaling}
        (fn buf =>
          let
            fun loopY y =
              if y >= h then ()
              else
                let
                  val rowOff = y * w
                  fun loopX x =
                    if x >= w then ()
                    else (
                      FitsArray.Buffer.setRawInt64 (buf, [x, y], Int64.fromInt (Vector.sub (data, rowOff + x)));
                      loopX (x + 1)
                    )
                in
                  loopX 0;
                  loopY (y + 1)
                end
          in
            loopY 0
          end)
    end

  fun makeColSpec (name : string, ct : FitsTable.col_type, unitOpt : string option) : FitsTable.column_spec = {
    name = name,
    colType = ct,
    repeat = FitsTable.Fixed 1,
    tdim = NONE,
    unit = unitOpt,
    tscale = NONE,
    tzero = NONE,
    tnull = NONE,
    tdisp = NONE,
    comment = NONE
  }

  fun sourcesToFitsTable (srcs : AstroPhot.source vector) : FitsTable.t =
    let
      fun i32Col (name, unitOpt, proj) = {
        spec = makeColSpec (name, FitsTable.ColInt32, unitOpt),
        cells = Vector.map (fn s => FitsTable.Int32Cell (Vector.fromList [Int32.fromInt (proj s)])) srcs
      }
      fun i64Col (name, unitOpt, proj) = {
        spec = makeColSpec (name, FitsTable.ColInt64, unitOpt),
        cells = Vector.map (fn s => FitsTable.Int64Cell (Vector.fromList [proj s])) srcs
      }
      fun f64Col (name, unitOpt, proj) = {
        spec = makeColSpec (name, FitsTable.ColFloat64, unitOpt),
        cells = Vector.map (fn s => FitsTable.Float64Cell (Vector.fromList [proj s])) srcs
      }
    in
      FitsTable.fromColumns [
        i32Col ("id",          NONE,        #id),
        f64Col ("x",           SOME "pix",  #x),
        f64Col ("y",           SOME "pix",  #y),
        f64Col ("flux",        NONE,        #flux),
        f64Col ("peak",        NONE,        #peak),
        f64Col ("fwhm",        SOME "pix",  #fwhm),
        f64Col ("semi_major",  SOME "pix",  #semiMajor),
        f64Col ("semi_minor",  SOME "pix",  #semiMinor),
        f64Col ("theta_rad",   SOME "rad",  #thetaRad),
        f64Col ("kron_radius", NONE,        #kronRadius),
        f64Col ("sharpness",   NONE,        #sharpness),
        f64Col ("roundness",   NONE,        #roundness),
        i32Col ("npix",        NONE,        #npix),
        i64Col ("flags",       NONE,        fn s => Int64.fromLarge (Word32.toLargeInt (#flags s)))
      ]
    end

  (* ---- Plate-Solving Quad-Index FITS Codecs ---- *)

  fun radecToUnit (raDeg : real, decDeg : real) : real * real * real =
    let
      val ra = raDeg * degToRad
      val dec = decDeg * degToRad
      val cd = Math.cos dec
    in
      (cd * Math.cos ra, cd * Math.sin ra, Math.sin dec)
    end

  fun unitToRadec (x : real, y : real, z : real) : real * real =
    let
      val r = Math.sqrt (x * x + y * y + z * z)
    in
      if r <= 1.0e~30 then (0.0, 0.0)
      else
        let
          val zn = if z / r < ~1.0 then ~1.0 else if z / r > 1.0 then 1.0 else z / r
          val decDeg = Math.asin zn * radToDeg
          val raRad0 = Math.atan2 (y, x)
          val raRad = if raRad0 < 0.0 then raRad0 + twoPi else raRad0
        in
          (raRad * radToDeg, decDeg)
        end
    end

  fun unitSepRad (x1, y1, z1, x2, y2, z2) : real =
    let
      val dx = x1 - x2
      val dy = y1 - y2
      val dz = z1 - z2
      val d2 = dx * dx + dy * dy + dz * dz
      val halfD = 0.5 * Math.sqrt (Real.max (0.0, d2))
      val s = if halfD < 0.0 then 0.0 else if halfD > 1.0 then 1.0 else halfD
    in
      2.0 * Math.asin s
    end

  fun isPowerOf2Pos (n : int) : bool =
    n >= 1 andalso n <= 536870912 andalso Word64.andb (Word64.fromInt n, Word64.- (Word64.fromInt n, 0w1)) = 0w0

  fun computeIndexHash (name : string, nside : int, scaleLo : real, scaleHi : real,
                        stars : AstroSolve.catalog_star vector, quads : AstroSolve.raw_quad vector) : Word64.word =
    let
      val st0 = Xxh64.init 0wx415354524F534F4C (* "ASTROSOL" *)
      val buf = ByteBuf.new 4096
      fun flush st =
        if ByteBuf.length buf = 0 then st
        else
          let val st' = Xxh64.update (st, ByteBuf.toVector buf) in
            ByteBuf.clear buf;
            st'
          end
      val () = ByteBuf.pushString (buf, name)
      val () = ByteBuf.pushU32BE (buf, Word32.fromInt nside)
      val () = ByteBuf.pushF64BE (buf, scaleLo)
      val () = ByteBuf.pushF64BE (buf, scaleHi)
      val st1 = Vector.foldl (fn (s : AstroSolve.catalog_star, st) =>
        let
          val st' = if ByteBuf.length buf >= 4064 then flush st else st
        in
          ByteBuf.pushU64BEW (buf, Word64.fromLargeInt (Int64.toLarge (#id s)));
          ByteBuf.pushF64BE (buf, #raDeg s);
          ByteBuf.pushF64BE (buf, #decDeg s);
          ByteBuf.pushF64BE (buf, #mag s);
          st'
        end) st0 stars
      val st2 = Vector.foldl (fn (q : AstroSolve.raw_quad, st) =>
        let
          val st' = if ByteBuf.length buf >= 4048 then flush st else st
        in
          ByteBuf.pushU32BE (buf, Word32.fromInt (#iA q));
          ByteBuf.pushU32BE (buf, Word32.fromInt (#iB q));
          ByteBuf.pushU32BE (buf, Word32.fromInt (#iC q));
          ByteBuf.pushU32BE (buf, Word32.fromInt (#iD q));
          ByteBuf.pushF64BE (buf, #c0 q);
          ByteBuf.pushF64BE (buf, #c1 q);
          ByteBuf.pushF64BE (buf, #c2 q);
          ByteBuf.pushF64BE (buf, #c3 q);
          st'
        end) st1 quads
      val st3 = flush st2
    in
      Xxh64.finish st3
    end

  fun mkSimpleColSpec (name : string, ct : FitsTable.col_type, rep : FitsTable.repeat) : FitsTable.column_spec = {
    name = name,
    colType = ct,
    repeat = rep,
    tdim = NONE,
    unit = NONE,
    tscale = NONE,
    tzero = NONE,
    tnull = NONE,
    tdisp = NONE,
    comment = NONE
  }

  fun writeQuadIndex (idx : AstroSolve.quad_index, sink : ByteSink.sink) : unit =
    let
      val info = AstroSolve.indexInfo idx
      val stars = AstroSolve.indexStars idx
      val quads = AstroSolve.indexQuads idx
      val hash64 = computeIndexHash (
        #name info, #healpixNside info, #scaleLoArcmin info, #scaleHiArcmin info,
        stars, quads)
      val hashHex = Word64.fmt StringCvt.HEX hash64
      val primHdr = Fits.headerFromCards [
        Fits.KeyCard {keyword = "FORMAT", value = Fits.ValString "rune-quad-v1", comment = SOME "Rune geometric quad index"},
        Fits.KeyCard {keyword = "INDEXID", value = Fits.ValString (#name info), comment = SOME "Index name"},
        Fits.KeyCard {keyword = "NSIDE", value = Fits.ValInt (IntInf.fromInt (#healpixNside info)), comment = SOME "HEALPix Nside"},
        Fits.KeyCard {keyword = "SCALELO", value = Fits.ValReal (#scaleLoArcmin info), comment = SOME "Minimum quad scale (arcmin)"},
        Fits.KeyCard {keyword = "SCALEHI", value = Fits.ValReal (#scaleHiArcmin info), comment = SOME "Maximum quad scale (arcmin)"},
        Fits.KeyCard {keyword = "QUADHASH", value = Fits.ValString hashHex, comment = SOME "Xxh64 index integrity hash"}
      ]
      val primHdu = Fits.primaryHdu (primHdr, NONE)

      val starsTbl = FitsTable.fromColumns [
        {spec = mkSimpleColSpec ("ID", FitsTable.ColInt64, FitsTable.Fixed 1),
         cells = Vector.map (fn (s : AstroSolve.catalog_star) => FitsTable.Int64Cell (Vector.fromList [#id s])) stars},
        {spec = mkSimpleColSpec ("RA", FitsTable.ColFloat64, FitsTable.Fixed 1),
         cells = Vector.map (fn (s : AstroSolve.catalog_star) => FitsTable.Float64Cell (Vector.fromList [#raDeg s])) stars},
        {spec = mkSimpleColSpec ("DEC", FitsTable.ColFloat64, FitsTable.Fixed 1),
         cells = Vector.map (fn (s : AstroSolve.catalog_star) => FitsTable.Float64Cell (Vector.fromList [#decDeg s])) stars},
        {spec = mkSimpleColSpec ("MAG", FitsTable.ColFloat64, FitsTable.Fixed 1),
         cells = Vector.map (fn (s : AstroSolve.catalog_star) => FitsTable.Float64Cell (Vector.fromList [#mag s])) stars}
      ]
      val starsHdu = Fits.binTableHdu (SOME "STARS", Fits.emptyHeader, starsTbl)

      val quadsTbl = FitsTable.fromColumns [
        {spec = mkSimpleColSpec ("STARS", FitsTable.ColInt32, FitsTable.Fixed 4),
         cells = Vector.map (fn (q : AstroSolve.raw_quad) =>
           FitsTable.Int32Cell (Vector.fromList [
             Int32.fromInt (#iA q), Int32.fromInt (#iB q),
             Int32.fromInt (#iC q), Int32.fromInt (#iD q)
           ])) quads},
        {spec = mkSimpleColSpec ("CODE", FitsTable.ColFloat64, FitsTable.Fixed 4),
         cells = Vector.map (fn (q : AstroSolve.raw_quad) =>
           FitsTable.Float64Cell (Vector.fromList [#c0 q, #c1 q, #c2 q, #c3 q])) quads}
      ]
      val quadsHdu = Fits.binTableHdu (SOME "QUADS", Fits.emptyHeader, quadsTbl)

      val doc = Vector.fromList [primHdu, starsHdu, quadsHdu]
      val wOpts : Fits.write_options = {writeChecksums = true, gzipOutput = false}
    in
      Fits.writeSink wOpts (doc, sink)
    end

  fun summaryUpperExtname (s : Fits.hdu_summary) : string option =
    case #extname s of
      SOME nm => SOME (String.map Char.toUpper nm)
    | NONE => NONE

  fun findSummaryExt (summaries : Fits.hdu_summary vector, name : string) : Fits.hdu_summary option =
    let
      val target = String.map Char.toUpper name
      val n = Vector.length summaries
      fun loop i =
        if i >= n then NONE
        else
          let val s = Vector.sub (summaries, i)
          in
            case summaryUpperExtname s of
              SOME nm => if nm = target then SOME s else loop (i + 1)
            | NONE => loop (i + 1)
          end
    in
      loop 0
    end

  fun checkSummaryTableLimits (ctx : string, lim : AstroLimits.t, s : Fits.hdu_summary, isStarTable : bool) : unit =
    let
      val hdr = #header s
      val () =
        if #dataBytes s > #maxFileBytes lim then
          limitErr (ctx, "HDU data size exceeds limits.maxFileBytes")
        else ()
      val naxis2Opt = Fits.getInt64 (hdr, "NAXIS2")
      val naxis1Opt = Fits.getInt64 (hdr, "NAXIS1")
      val () =
        case naxis2Opt of
          NONE => ()
        | SOME r =>
            if r < 0 then formatErr (ctx, "negative NAXIS2")
            else if Int64.toLarge r > IntInf.fromInt (#maxTableRows lim) then
              limitErr (ctx, "NAXIS2 exceeds limits.maxTableRows")
            else if isStarTable andalso Int64.toLarge r > IntInf.fromInt (#maxSources lim) then
              limitErr (ctx, "star table rows exceed limits.maxSources")
            else ()
      val () =
        case (naxis1Opt, naxis2Opt) of
          (SOME r1, SOME r2) =>
            if r1 < 0 orelse r2 < 0 then formatErr (ctx, "negative NAXIS1/NAXIS2")
            else if IntInf.* (Int64.toLarge r1, Int64.toLarge r2) > #maxFileBytes lim then
              limitErr (ctx, "table byte count exceeds limits.maxFileBytes")
            else ()
        | _ => ()
    in
      ()
    end

  fun readQuadIndex (lim : AstroLimits.t) (src : ByteSource.source) : AstroSolve.quad_index =
    let
      val ctx = "AstroIo.readQuadIndex"
      val () = AstroLimits.validate lim
      val opts : Fits.read_options = {
        limits = lim,
        strict = false,
        verifyChecksums = true,
        autoGunzip = true,
        decompressTiles = true
      }
      val summaries = Fits.inspectSource opts src
      val () =
        if Vector.length summaries = 0 then
          formatErr (ctx, "empty FITS file")
        else ()
      val primSummary = Vector.sub (summaries, 0)
      val primHdr = #header primSummary
      val fmt =
        case Fits.getString (primHdr, "FORMAT") of
          SOME f => f
        | NONE => formatErr (ctx, "missing FORMAT keyword in primary header")
      val () =
        if fmt <> "rune-quad-v1" then
          formatErr (ctx, "unsupported quad index format '" ^ fmt ^ "'")
        else ()
      val idxName =
        case Fits.getString (primHdr, "INDEXID") of
          SOME s => s
        | NONE =>
            (case Fits.getInt (primHdr, "INDEXID") of
               SOME k => Int.toString k
             | NONE => "unnamed")
      val nside =
        case Fits.getInt (primHdr, "NSIDE") of
          SOME n =>
            if isPowerOf2Pos n then n
            else formatErr (ctx, "invalid HEALPix NSIDE")
        | NONE => formatErr (ctx, "missing NSIDE keyword")
      val scaleLo =
        case Fits.getReal (primHdr, "SCALELO") of
          SOME r => if Real.isFinite r andalso r > 0.0 then r else formatErr (ctx, "invalid SCALELO")
        | NONE => formatErr (ctx, "missing SCALELO")
      val scaleHi =
        case Fits.getReal (primHdr, "SCALEHI") of
          SOME r => if Real.isFinite r andalso r > scaleLo then r else formatErr (ctx, "invalid SCALEHI")
        | NONE => formatErr (ctx, "missing SCALEHI")

      val starsSummary =
        case findSummaryExt (summaries, "STARS") of
          SOME s => s
        | NONE => formatErr (ctx, "missing STARS extension")
      val quadsSummary =
        case findSummaryExt (summaries, "QUADS") of
          SOME s => s
        | NONE => formatErr (ctx, "missing QUADS extension")

      val () = checkSummaryTableLimits (ctx, lim, starsSummary, true)
      val () = checkSummaryTableLimits (ctx, lim, quadsSummary, false)

      val starsTbl =
        case #data (Fits.readHduFromSource opts (src, starsSummary)) of
          Fits.TableData t => t
        | _ => formatErr (ctx, "STARS extension is not a table")
      val quadsTbl =
        case #data (Fits.readHduFromSource opts (src, quadsSummary)) of
          Fits.TableData t => t
        | _ => formatErr (ctx, "QUADS extension is not a table")

      val nStars = FitsTable.nrows starsTbl
      val () =
        if nStars > #maxSources lim then
          limitErr (ctx, "star count exceeds limits.maxSources")
        else ()
      val idVec = FitsTable.getInt64s (starsTbl, "ID")
      val raVec = FitsTable.getReals (starsTbl, "RA")
      val decVec = FitsTable.getReals (starsTbl, "DEC")
      val magVec = FitsTable.getReals (starsTbl, "MAG")
      val stars = Vector.tabulate (nStars, fn i =>
        let
          val idv =
            case Vector.sub (idVec, i) of
              SOME v => v
            | NONE => formatErr (ctx, "null star ID")
          val rav =
            case Vector.sub (raVec, i) of
              SOME v => if Real.isFinite v then v else formatErr (ctx, "non-finite RA")
            | NONE => formatErr (ctx, "null RA")
          val decv =
            case Vector.sub (decVec, i) of
              SOME v => if Real.isFinite v andalso v >= ~90.0 andalso v <= 90.0 then v
                        else formatErr (ctx, "invalid DEC")
            | NONE => formatErr (ctx, "null DEC")
          val magv =
            case Vector.sub (magVec, i) of
              SOME v => if Real.isFinite v then v else formatErr (ctx, "non-finite MAG")
            | NONE => formatErr (ctx, "null MAG")
        in
          {id = idv, raDeg = rav, decDeg = decv, mag = magv}
        end)

      val ux = Vector.tabulate (nStars, fn i => #1 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uy = Vector.tabulate (nStars, fn i => #2 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uz = Vector.tabulate (nStars, fn i => #3 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))

      val nQuads = FitsTable.nrows quadsTbl
      val starCol = FitsTable.getColumn (quadsTbl, "STARS")
      val codeCol = FitsTable.getColumn (quadsTbl, "CODE")

      fun extractQuadRow i : AstroSolve.raw_quad =
        let
          val (iA, iB, iC, iD) =
            case Vector.sub (starCol, i) of
              FitsTable.Int32Cell v =>
                if Vector.length v = 4 then
                  (Int32.toInt (Vector.sub (v, 0)), Int32.toInt (Vector.sub (v, 1)),
                   Int32.toInt (Vector.sub (v, 2)), Int32.toInt (Vector.sub (v, 3)))
                else formatErr (ctx, "STARS cell must have length 4")
            | FitsTable.Int64Cell v =>
                if Vector.length v = 4 then
                  (int64ToIntChecked (ctx, "quad star index", Vector.sub (v, 0)),
                   int64ToIntChecked (ctx, "quad star index", Vector.sub (v, 1)),
                   int64ToIntChecked (ctx, "quad star index", Vector.sub (v, 2)),
                   int64ToIntChecked (ctx, "quad star index", Vector.sub (v, 3)))
                else formatErr (ctx, "STARS cell must have length 4")
            | _ => formatErr (ctx, "invalid STARS column type in QUADS")
          val () =
            if iA < 0 orelse iA >= nStars orelse iB < 0 orelse iB >= nStars
               orelse iC < 0 orelse iC >= nStars orelse iD < 0 orelse iD >= nStars then
              outOfRangeErr (ctx, "quad star index out of bounds")
            else if iA = iB orelse iA = iC orelse iA = iD orelse iB = iC orelse iB = iD orelse iC = iD then
              formatErr (ctx, "duplicate star index in quad")
            else ()
          val (c0, c1, c2, c3) =
            case Vector.sub (codeCol, i) of
              FitsTable.Float64Cell v =>
                if Vector.length v = 4 then
                  (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3))
                else formatErr (ctx, "CODE cell must have length 4")
            | FitsTable.Float32Cell v =>
                if Vector.length v = 4 then
                  (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3))
                else formatErr (ctx, "CODE cell must have length 4")
            | _ => formatErr (ctx, "invalid CODE column type in QUADS")
          val () =
            if not (Real.isFinite c0 andalso Real.isFinite c1 andalso Real.isFinite c2 andalso Real.isFinite c3) then
              formatErr (ctx, "non-finite quad code")
            else ()
          val abSep = unitSepRad (
            Vector.sub (ux, iA), Vector.sub (uy, iA), Vector.sub (uz, iA),
            Vector.sub (ux, iB), Vector.sub (uy, iB), Vector.sub (uz, iB))
          val msx = Vector.sub (ux, iA) + Vector.sub (ux, iB)
          val msy = Vector.sub (uy, iA) + Vector.sub (uy, iB)
          val msz = Vector.sub (uz, iA) + Vector.sub (uz, iB)
          val msn = Math.sqrt (msx * msx + msy * msy + msz * msz)
          val (mx, my, mz) = if msn > 1.0e~12 then (msx / msn, msy / msn, msz / msn) else (1.0, 0.0, 0.0)
        in
          {
            iA = iA, iB = iB, iC = iC, iD = iD,
            c0 = c0, c1 = c1, c2 = c2, c3 = c3,
            scaleRad = abSep,
            mx = mx, my = my, mz = mz
          }
        end

      val quads = Vector.tabulate (nQuads, extractQuadRow)
      val () =
        case Fits.getString (primHdr, "QUADHASH") of
          NONE => ()
        | SOME expectedHex =>
            let
              val actual = computeIndexHash (idxName, nside, scaleLo, scaleHi, stars, quads)
              val actualHex = Word64.fmt StringCvt.HEX actual
            in
              if String.map Char.toUpper actualHex <> String.map Char.toUpper expectedHex then
                checksumErr (ctx, "QUADHASH mismatch on index '" ^ idxName ^ "'")
              else ()
            end
    in
      AstroSolve.fromRawIndex {
        info = {
          name = idxName,
          format = fmt,
          healpixNside = nside,
          scaleLoArcmin = scaleLo,
          scaleHiArcmin = scaleHi,
          starCount = nStars,
          quadCount = nQuads
        },
        stars = stars,
        quads = quads
      }
    end

  fun readAstrometryNetIndex (lim : AstroLimits.t) (src : ByteSource.source) : AstroSolve.quad_index =
    let
      val ctx = "AstroIo.readAstrometryNetIndex"
      val () = AstroLimits.validate lim
      val opts : Fits.read_options = {
        limits = lim,
        strict = false,
        verifyChecksums = false,
        autoGunzip = true,
        decompressTiles = true
      }
      val summaries = Fits.inspectSource opts src
      val nHdus = Vector.length summaries
      val () =
        if nHdus = 0 then formatErr (ctx, "empty FITS file")
        else if nHdus > #maxHdus lim then limitErr (ctx, "HDU count exceeds limits.maxHdus")
        else ()

      fun preValidateSummary (s : Fits.hdu_summary) =
        let
          val hdr = #header s
          val ext = summaryUpperExtname s
          val isKdtree =
            case ext of
              SOME nm =>
                String.isPrefix "KDTREE" nm orelse nm = "STARS" orelse nm = "TAGALONG"
            | NONE => false
          val isQuadOrCode =
            case ext of
              SOME nm => nm = "QUADS" orelse nm = "CODES"
            | NONE => false
          val () =
            if #dataBytes s > #maxFileBytes lim then
              limitErr (ctx, "HDU payload exceeds limits.maxFileBytes")
            else ()
          fun optHeaderIntInf key =
            case Fits.getCard (hdr, key) of
              SOME (Fits.ValInt n, _) => SOME n
            | _ => NONE
          val naxisInf = getOpt (optHeaderIntInf "NAXIS", 0)
          val () =
            if naxisInf < 0 orelse naxisInf > IntInf.fromInt (#maxAxes lim) then
              limitErr (ctx, "NAXIS out of limits")
            else ()
          val naxis1Inf = getOpt (optHeaderIntInf "NAXIS1", 0)
          val naxis2Inf = getOpt (optHeaderIntInf "NAXIS2", 0)
          val () =
            if naxisInf >= 2 andalso (naxis1Inf < 0 orelse naxis2Inf < 0) then
              formatErr (ctx, "negative NAXIS1/NAXIS2")
            else ()
          val elemCount = IntInf.* (naxis1Inf, naxis2Inf)
          val () =
            if elemCount > #maxFileBytes lim then
              limitErr (ctx, "HDU byte size exceeds limits.maxFileBytes")
            else ()
          val () =
            case optHeaderIntInf "PCOUNT" of
              SOME pc =>
                if pc < 0 then formatErr (ctx, "negative PCOUNT")
                else if pc > #maxHeapBytes lim then
                  limitErr (ctx, "PCOUNT exceeds limits.maxHeapBytes")
                else ()
            | NONE => ()
          val () =
            case optHeaderIntInf "TFIELDS" of
              SOME tf =>
                if tf < 0 orelse tf > IntInf.fromInt (#maxTableCols lim) then
                  limitErr (ctx, "TFIELDS exceeds limits.maxTableCols")
                else ()
            | NONE => ()
          val () =
            case optHeaderIntInf "KDT_NDIM" of
              SOME nd =>
                if nd <= 0 then formatErr (ctx, "KDT_NDIM must be positive")
                else if nd > 16 then limitErr (ctx, "KDT_NDIM exceeds supported dimension bound")
                else ()
            | NONE =>
                (case optHeaderIntInf "NDIM" of
                   SOME nd =>
                     if nd <= 0 then formatErr (ctx, "NDIM must be positive")
                     else if nd > 16 then limitErr (ctx, "NDIM exceeds supported dimension bound")
                     else ()
                 | NONE => ())
          val () =
            case optHeaderIntInf "KDT_NDAT" of
              SOME ndat =>
                if ndat < 0 then formatErr (ctx, "negative KDT_NDAT")
                else if ndat > IntInf.fromInt (#maxSources lim) then
                  limitErr (ctx, "KDT_NDAT exceeds limits.maxSources")
                else ()
            | NONE =>
                (case optHeaderIntInf "NDATA" of
                   SOME ndat =>
                     if ndat < 0 then formatErr (ctx, "negative NDATA")
                     else if ndat > IntInf.fromInt (#maxSources lim) then
                       limitErr (ctx, "NDATA exceeds limits.maxSources")
                     else ()
                 | NONE => ())
          val () =
            case optHeaderIntInf "KDT_NNOD" of
              SOME nnod =>
                if nnod < 0 then formatErr (ctx, "negative KDT_NNOD")
                else if nnod > IntInf.* (2, IntInf.fromInt (#maxSources lim)) then
                  limitErr (ctx, "KDT_NNOD exceeds limits.maxSources bound")
                else ()
            | NONE =>
                (case optHeaderIntInf "NNODES" of
                   SOME nnod =>
                     if nnod < 0 then formatErr (ctx, "negative NNODES")
                     else if nnod > IntInf.* (2, IntInf.fromInt (#maxSources lim)) then
                       limitErr (ctx, "NNODES exceeds limits.maxSources bound")
                     else ()
                 | NONE => ())
          val () =
            if isKdtree then (
              if naxis2Inf > IntInf.fromInt (#maxSources lim) then
                limitErr (ctx, "KDTREE/STARS row count exceeds limits.maxSources")
              else if naxis2Inf > IntInf.fromInt (#maxTableRows lim) then
                limitErr (ctx, "KDTREE/STARS row count exceeds limits.maxTableRows")
              else ()
            ) else if isQuadOrCode then (
              if naxis2Inf > IntInf.fromInt (#maxTableRows lim) then
                limitErr (ctx, "QUADS/CODES row count exceeds limits.maxTableRows")
              else ()
            ) else ()
          val () =
            if isKdtree then
              case Fits.getString (hdr, "TFORM1") of
                SOME tf =>
                  let val (_, rep) = FitsTable.parseTform tf
                  in
                    case rep of
                      FitsTable.Fixed r =>
                        if r > 64 andalso IntInf.* (IntInf.fromInt r, naxis2Inf) > #maxElements lim then
                          limitErr (ctx, "KDTREE TFORM1 element count exceeds limits.maxElements")
                        else ()
                    | _ => ()
                  end
              | NONE => ()
            else ()
        in
          ()
        end

      val () = Vector.app preValidateSummary summaries

      fun findAllExt (name : string) : Fits.hdu_summary list =
        let
          val target = String.map Char.toUpper name
          fun loop (i, acc) =
            if i >= nHdus then List.rev acc
            else
              let val s = Vector.sub (summaries, i)
              in
                case summaryUpperExtname s of
                  SOME nm => if nm = target then loop (i + 1, s :: acc) else loop (i + 1, acc)
                | NONE => loop (i + 1, acc)
              end
        in
          loop (0, [])
        end

      fun headerCardInAny (key : string) : Fits.card_value option =
        let
          fun loop i =
            if i >= nHdus then NONE
            else
              case Fits.getCard (#header (Vector.sub (summaries, i)), key) of
                SOME (v, _) => SOME v
              | NONE => loop (i + 1)
        in
          loop 0
        end

      fun anyHeaderString key =
        case headerCardInAny key of
          SOME (Fits.ValString s) => SOME s
        | _ => NONE

      fun anyHeaderInt key =
        case headerCardInAny key of
          SOME (Fits.ValInt n) => if intInfFitsInt n then SOME (IntInf.toInt n) else NONE
        | _ => NONE

      fun anyHeaderReal key =
        case headerCardInAny key of
          SOME (Fits.ValReal r) => SOME r
        | SOME (Fits.ValInt n) => SOME (Real.fromLargeInt n)
        | _ => NONE

      fun extractFloatVectors (h : Fits.hdu, expectedCols : int, colNames : string list) : real vector vector =
        case #data h of
          Fits.TableData tbl =>
            let
              val nr = FitsTable.nrows tbl
              val nc = FitsTable.ncols tbl
              fun findCol [] = NONE
                | findCol (nm :: rest) =
                    case FitsTable.columnIndex (tbl, nm) of
                      SOME _ => SOME nm
                    | NONE => findCol rest
              val targetColOpt =
                case findCol colNames of
                  SOME nm => SOME nm
                | NONE =>
                    if nc = 1 then
                      (case FitsTable.schema tbl of sp :: _ => SOME (#name sp) | [] => NONE)
                    else NONE
            in
              case targetColOpt of
                SOME nm =>
                  let
                    val col = FitsTable.getColumn (tbl, nm)
                  in
                    Vector.tabulate (nr, fn r =>
                      case Vector.sub (col, r) of
                        FitsTable.Float64Cell v => v
                      | FitsTable.Float32Cell v => v
                      | FitsTable.Int32Cell v => Vector.map (fn x => Real.fromLargeInt (Int32.toLarge x)) v
                      | FitsTable.Int16Cell v => Vector.map Real.fromInt v
                      | _ => formatErr (ctx, "unexpected vector column type in '" ^ nm ^ "'"))
                  end
              | NONE =>
                  if nc >= expectedCols then
                    let
                      val specs = FitsTable.schema tbl
                      val cols = List.take (specs, expectedCols)
                      val realsCols = List.map (fn sp => FitsTable.getReals (tbl, #name sp)) cols
                    in
                      Vector.tabulate (nr, fn r =>
                        Vector.fromList (List.map (fn rv =>
                          case Vector.sub (rv, r) of
                            SOME x => x
                          | NONE => formatErr (ctx, "null numeric entry in astrometry.net table")) realsCols))
                    end
                  else formatErr (ctx, "missing expected vector column")
            end
        | Fits.ImageData arr =>
            (case FitsArray.shape arr of
               [w, hRows] =>
                 if w <> expectedCols then
                   formatErr (ctx, "IMAGE width does not match expected dimension")
                 else
                   Vector.tabulate (hRows, fn r =>
                     Vector.tabulate (w, fn c => FitsArray.getPhysical2d (arr, c, r)))
             | _ => formatErr (ctx, "expected 2D IMAGE for astrometry.net table"))
        | _ => formatErr (ctx, "HDU has no table or image payload")

      fun extractIntVectors (h : Fits.hdu, expectedCols : int, colNames : string list) : int vector vector =
        case #data h of
          Fits.TableData tbl =>
            let
              val nr = FitsTable.nrows tbl
              val nc = FitsTable.ncols tbl
              fun findCol [] = NONE
                | findCol (nm :: rest) =
                    case FitsTable.columnIndex (tbl, nm) of
                      SOME _ => SOME nm
                    | NONE => findCol rest
              val targetColOpt =
                case findCol colNames of
                  SOME nm => SOME nm
                | NONE =>
                    if nc = 1 then
                      (case FitsTable.schema tbl of sp :: _ => SOME (#name sp) | [] => NONE)
                    else NONE
            in
              case targetColOpt of
                SOME nm =>
                  let
                    val col = FitsTable.getColumn (tbl, nm)
                  in
                    Vector.tabulate (nr, fn r =>
                      case Vector.sub (col, r) of
                        FitsTable.Int32Cell v => Vector.map Int32.toInt v
                      | FitsTable.Int64Cell v => Vector.map (fn x => int64ToIntChecked (ctx, nm, x)) v
                      | FitsTable.Int16Cell v => v
                      | FitsTable.ByteCell v => Vector.tabulate (Word8Vector.length v, fn k => Word8.toInt (Word8Vector.sub (v, k)))
                      | _ => formatErr (ctx, "unexpected integer vector column type in '" ^ nm ^ "'"))
                  end
              | NONE =>
                  if nc >= expectedCols then
                    let
                      val specs = FitsTable.schema tbl
                      val cols = List.take (specs, expectedCols)
                      val intCols = List.map (fn sp => FitsTable.getInt64s (tbl, #name sp)) cols
                    in
                      Vector.tabulate (nr, fn r =>
                        Vector.fromList (List.map (fn iv =>
                          case Vector.sub (iv, r) of
                            SOME x => int64ToIntChecked (ctx, "astrometry.net integer", x)
                          | NONE => formatErr (ctx, "null integer entry in astrometry.net table")) intCols))
                    end
                  else formatErr (ctx, "missing expected integer column")
            end
        | Fits.ImageData arr =>
            (case FitsArray.shape arr of
               [w, hRows] =>
                 if w <> expectedCols then
                   formatErr (ctx, "IMAGE width does not match expected columns")
                 else
                   Vector.tabulate (hRows, fn r =>
                     Vector.tabulate (w, fn c =>
                       int64ToIntChecked (ctx, "astrometry.net image integer", FitsArray.getRawInt64 (arr, [c, r]))))
             | _ => formatErr (ctx, "expected 2D IMAGE for integer array"))
        | _ => formatErr (ctx, "HDU has no table or image payload")

      fun validateAuxKdExt (s : Fits.hdu_summary) : unit =
        let
          val h = Fits.readHduFromSource opts (src, s)
          val ext = getOpt (summaryUpperExtname s, "")
        in
          case #data h of
            Fits.TableData tbl =>
              let
                val nr = FitsTable.nrows tbl
                val () =
                  if IntInf.fromInt nr > IntInf.* (2, IntInf.fromInt (#maxSources lim)) then
                    limitErr (ctx, ext ^ " rows exceed limits.maxSources")
                  else ()
              in
                case FitsTable.schema tbl of
                  sp :: _ =>
                    let
                      val col = FitsTable.getColumn (tbl, #name sp)
                      fun checkFiniteVec v =
                        Vector.app (fn x =>
                          if Real.isFinite x then ()
                          else formatErr (ctx, "non-finite value in " ^ ext)) v
                    in
                      if ext = "KDTREE_SPLIT" orelse ext = "KDTREE_BB" then
                        Vector.app (fn cell =>
                          case cell of
                            FitsTable.Float64Cell v => checkFiniteVec v
                          | FitsTable.Float32Cell v => checkFiniteVec v
                          | _ => ()) col
                      else if ext = "KDTREE_LR" then
                        Vector.app (fn cell =>
                          case cell of
                            FitsTable.Int32Cell v =>
                              Vector.app (fn x =>
                                if Int32.toInt x < ~1 then formatErr (ctx, "invalid negative index in KDTREE_LR")
                                else ()) v
                          | FitsTable.Int64Cell v =>
                              Vector.app (fn x =>
                                if x < ~1 then formatErr (ctx, "invalid negative index in KDTREE_LR")
                                else ()) v
                          | _ => ()) col
                      else ()
                    end
                | [] => ()
              end
          | Fits.ImageData arr =>
              if IntInf.fromInt (FitsArray.length arr) > IntInf.* (4, IntInf.fromInt (#maxSources lim)) then
                limitErr (ctx, ext ^ " size exceeds limits.maxSources")
              else ()
          | _ => ()
        end

      val () = List.app validateAuxKdExt (findAllExt "KDTREE_LR")
      val () = List.app validateAuxKdExt (findAllExt "KDTREE_SPLIT")
      val () = List.app validateAuxKdExt (findAllExt "KDTREE_BB")

      val kdtreeDataSums = findAllExt "KDTREE_DATA"
      fun isStarKdSummary (s : Fits.hdu_summary) =
        let val hdr = #header s
        in
          case Fits.getString (hdr, "KDT_NAME") of
            SOME nm => String.map Char.toUpper nm = "STARS"
          | NONE =>
              (case Fits.getInt (hdr, "KDT_NDIM") of
                 SOME 3 => true
               | _ => Fits.getInt (hdr, "NDIM") = SOME 3)
        end
      fun isCodeKdSummary (s : Fits.hdu_summary) =
        let val hdr = #header s
        in
          case Fits.getString (hdr, "KDT_NAME") of
            SOME nm => String.map Char.toUpper nm = "CODES"
          | NONE =>
              (case Fits.getInt (hdr, "KDT_NDIM") of
                 SOME 4 => true
               | _ => Fits.getInt (hdr, "NDIM") = SOME 4)
        end

      val tagalongMagOpt : real vector option =
        case findAllExt "TAGALONG" of
          s :: _ =>
            (case #data (Fits.readHduFromSource opts (src, s)) of
               Fits.TableData tbl =>
                 (case FitsTable.columnIndex (tbl, "MAG") of
                    SOME _ =>
                      SOME (Vector.map (fn x => getOpt (x, 0.0)) (FitsTable.getReals (tbl, "MAG")))
                  | NONE => NONE)
             | _ => NONE)
        | [] => NONE

      val stars : AstroSolve.catalog_star vector =
        case findAllExt "STARS" of
          s :: _ =>
            (case #data (Fits.readHduFromSource opts (src, s)) of
               Fits.TableData tbl =>
                 let
                   val nr = FitsTable.nrows tbl
                   val () = if nr > #maxSources lim then limitErr (ctx, "STARS exceeds maxSources") else ()
                 in
                   case (FitsTable.columnIndex (tbl, "RA"), FitsTable.columnIndex (tbl, "DEC")) of
                     (SOME _, SOME _) =>
                       let
                         val ras = FitsTable.getReals (tbl, "RA")
                         val decs = FitsTable.getReals (tbl, "DEC")
                         val magsOpt =
                           case FitsTable.columnIndex (tbl, "MAG") of
                             SOME _ => SOME (FitsTable.getReals (tbl, "MAG"))
                           | NONE => NONE
                         val idsOpt =
                           case FitsTable.columnIndex (tbl, "ID") of
                             SOME _ => SOME (FitsTable.getInt64s (tbl, "ID"))
                           | NONE => NONE
                       in
                         Vector.tabulate (nr, fn i =>
                           let
                             val ra = case Vector.sub (ras, i) of SOME x => x | NONE => formatErr (ctx, "null RA in STARS")
                             val dec = case Vector.sub (decs, i) of SOME x => x | NONE => formatErr (ctx, "null DEC in STARS")
                             val _ = ensureFinite (ctx, "RA", ra)
                             val _ = ensureFinite (ctx, "DEC", dec)
                             val () = if dec < ~90.0 orelse dec > 90.0 then formatErr (ctx, "DEC out of range in STARS") else ()
                             val mag =
                               case magsOpt of
                                 SOME mv => getOpt (Vector.sub (mv, i), 0.0)
                               | NONE =>
                                   (case tagalongMagOpt of
                                      SOME tmv => if i < Vector.length tmv then Vector.sub (tmv, i) else 0.0
                                    | NONE => 0.0)
                             val idv =
                               case idsOpt of
                                 SOME iv => getOpt (Vector.sub (iv, i), Int64.fromInt i)
                               | NONE => Int64.fromInt i
                           in
                             {id = idv, raDeg = ra, decDeg = dec, mag = mag}
                           end)
                       end
                   | _ =>
                       let
                         val vecs = extractFloatVectors ({kind = Fits.BinTableExt, header = #header s, data = Fits.TableData tbl}, 3, ["DATA", "XYZ", "POS"])
                       in
                         Vector.tabulate (Vector.length vecs, fn i =>
                           let
                             val v = Vector.sub (vecs, i)
                             val _ = if Vector.length v <> 3 then formatErr (ctx, "expected 3D star vector") else ()
                             val (ra, dec) = unitToRadec (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2))
                             val mag =
                               case tagalongMagOpt of
                                 SOME tmv => if i < Vector.length tmv then Vector.sub (tmv, i) else 0.0
                               | NONE => 0.0
                           in
                             {id = Int64.fromInt i, raDeg = ra, decDeg = dec, mag = mag}
                           end)
                       end
                 end
             | Fits.ImageData arr =>
                 let
                   val vecs = extractFloatVectors ({kind = Fits.ImageExt, header = #header s, data = Fits.ImageData arr}, 3, [])
                   val () =
                     if Vector.length vecs > #maxSources lim then
                       limitErr (ctx, "STARS image rows exceed maxSources")
                     else ()
                 in
                   Vector.tabulate (Vector.length vecs, fn i =>
                     let
                       val v = Vector.sub (vecs, i)
                       val x = Vector.sub (v, 0)
                       val y = Vector.sub (v, 1)
                       val z = Vector.sub (v, 2)
                       val () =
                         if Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z then ()
                         else formatErr (ctx, "non-finite star coordinate in STARS image")
                       val (ra, dec) = unitToRadec (x, y, z)
                     in
                       {id = Int64.fromInt i, raDeg = ra, decDeg = dec, mag = 0.0}
                     end)
                 end
             | _ => formatErr (ctx, "unsupported STARS extension type"))
        | [] =>
            (case List.find isStarKdSummary kdtreeDataSums of
               SOME s =>
                 let
                   val hdr = #header s
                   val h = Fits.readHduFromSource opts (src, s)
                   val vecs = extractFloatVectors (h, 3, ["DATA", "KDTREE_DATA", "XYZ"])
                   val n = Vector.length vecs
                   val () = if n > #maxSources lim then limitErr (ctx, "KDTREE_DATA stars exceed maxSources") else ()
                   fun optScale dimIdx =
                     let
                       val k = Int.toString dimIdx
                       val mn = getOpt (Fits.getReal (hdr, "KDT_MIN" ^ k), 0.0)
                       val sc = getOpt (Fits.getReal (hdr, "KDT_SCA" ^ k), 1.0)
                       val () =
                         if Real.isFinite mn andalso Real.isFinite sc then ()
                         else formatErr (ctx, "non-finite KDT quantization parameter")
                     in
                       (mn, sc)
                     end
                   val hasQuant = isSome (Fits.getReal (hdr, "KDT_SCA0"))
                   val (mn0, sc0) = optScale 0
                   val (mn1, sc1) = optScale 1
                   val (mn2, sc2) = optScale 2
                 in
                   Vector.tabulate (n, fn i =>
                     let
                       val v = Vector.sub (vecs, i)
                       val _ = if Vector.length v <> 3 then formatErr (ctx, "KDTREE_DATA star vector must have 3 dims") else ()
                       val x0 = Vector.sub (v, 0)
                       val y0 = Vector.sub (v, 1)
                       val z0 = Vector.sub (v, 2)
                       val _ =
                         if Real.isFinite x0 andalso Real.isFinite y0 andalso Real.isFinite z0 then ()
                         else formatErr (ctx, "non-finite star coordinate in KDTREE_DATA")
                       val (x, y, z) =
                         if hasQuant then (mn0 + sc0 * x0, mn1 + sc1 * y0, mn2 + sc2 * z0)
                         else (x0, y0, z0)
                       val () =
                         if Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z then ()
                         else formatErr (ctx, "non-finite dequantized star coordinate in KDTREE_DATA")
                       val (ra, dec) = unitToRadec (x, y, z)
                       val mag =
                         case tagalongMagOpt of
                           SOME tmv => if i < Vector.length tmv then Vector.sub (tmv, i) else 0.0
                         | NONE => 0.0
                     in
                       {id = Int64.fromInt i, raDeg = ra, decDeg = dec, mag = mag}
                     end)
                 end
             | NONE => formatErr (ctx, "missing STARS and 3D KDTREE_DATA extensions"))

      val nStars = Vector.length stars
      val ux = Vector.tabulate (nStars, fn i => #1 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uy = Vector.tabulate (nStars, fn i => #2 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uz = Vector.tabulate (nStars, fn i => #3 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))

      val quadIdxVecs : int vector vector =
        case findAllExt "QUADS" of
          s :: _ =>
            let val h = Fits.readHduFromSource opts (src, s)
            in extractIntVectors (h, 4, ["STARS", "QUAD", "QUADS", "INDICES"]) end
        | [] => formatErr (ctx, "missing QUADS extension")

      val nQuads = Vector.length quadIdxVecs

      val codeVecsOpt : real vector vector option =
        case findAllExt "CODES" of
          s :: _ =>
            let
              val h = Fits.readHduFromSource opts (src, s)
              val vecs = extractFloatVectors (h, 4, ["CODE", "CODES", "DATA"])
            in
              if Vector.length vecs <> nQuads then
                formatErr (ctx, "CODES row count does not match QUADS row count")
              else SOME vecs
            end
        | [] =>
            (case List.find isCodeKdSummary kdtreeDataSums of
               SOME s =>
                 let
                   val hdr = #header s
                   val h = Fits.readHduFromSource opts (src, s)
                   val rawVecs = extractFloatVectors (h, 4, ["DATA", "KDTREE_DATA", "CODE", "CODES"])
                   val vecs =
                     if isSome (Fits.getReal (hdr, "KDT_SCA0")) then
                       let
                         fun optScale dimIdx =
                           let
                             val k = Int.toString dimIdx
                             val mn = getOpt (Fits.getReal (hdr, "KDT_MIN" ^ k), 0.0)
                             val sc = getOpt (Fits.getReal (hdr, "KDT_SCA" ^ k), 1.0)
                             val () =
                               if Real.isFinite mn andalso Real.isFinite sc then ()
                               else formatErr (ctx, "non-finite 4D KDT quantization parameter")
                           in (mn, sc) end
                         val (mn0, sc0) = optScale 0
                         val (mn1, sc1) = optScale 1
                         val (mn2, sc2) = optScale 2
                         val (mn3, sc3) = optScale 3
                       in
                         Vector.map (fn v =>
                           if Vector.length v <> 4 then formatErr (ctx, "4D KDTREE_DATA row must have 4 coordinates")
                           else Vector.fromList [
                             mn0 + sc0 * Vector.sub (v, 0),
                             mn1 + sc1 * Vector.sub (v, 1),
                             mn2 + sc2 * Vector.sub (v, 2),
                             mn3 + sc3 * Vector.sub (v, 3)
                           ]) rawVecs
                       end
                     else rawVecs
                 in
                   if Vector.length vecs <> nQuads then
                     formatErr (ctx, "4D KDTREE_DATA row count does not match QUADS row count")
                   else
                     (case findAllExt "KDTREE_PERM" of
                        ps :: _ =>
                          let
                            val ph = Fits.readHduFromSource opts (src, ps)
                            val pVecs = extractIntVectors (ph, 1, ["PERM", "DATA", "KDTREE_PERM"])
                          in
                            if Vector.length pVecs = nQuads then
                              let
                                val out = Array.array (nQuads, Vector.fromList [0.0, 0.0, 0.0, 0.0])
                                val seen = Array.array (nQuads, false)
                                fun loop i =
                                  if i >= nQuads then ()
                                  else
                                    let
                                      val pv = Vector.sub (pVecs, i)
                                      val qid = if Vector.length pv >= 1 then Vector.sub (pv, 0) else ~1
                                    in
                                      if qid < 0 orelse qid >= nQuads then
                                        formatErr (ctx, "KDTREE_PERM index out of range")
                                      else if Array.sub (seen, qid) then
                                        formatErr (ctx, "duplicate index in KDTREE_PERM")
                                      else (
                                        Array.update (seen, qid, true);
                                        Array.update (out, qid, Vector.sub (vecs, i))
                                      );
                                      loop (i + 1)
                                    end
                              in
                                loop 0;
                                SOME (Array.vector out)
                              end
                            else SOME vecs
                          end
                      | [] => SOME vecs)
                 end
             | NONE => NONE)

      val quads : AstroSolve.raw_quad vector = Vector.tabulate (nQuads, fn i =>
        let
          val qv = Vector.sub (quadIdxVecs, i)
          val () = if Vector.length qv <> 4 then formatErr (ctx, "QUADS row must have 4 star indices") else ()
          val iA = Vector.sub (qv, 0)
          val iB = Vector.sub (qv, 1)
          val iC = Vector.sub (qv, 2)
          val iD = Vector.sub (qv, 3)
          val () =
            if iA < 0 orelse iA >= nStars orelse iB < 0 orelse iB >= nStars
               orelse iC < 0 orelse iC >= nStars orelse iD < 0 orelse iD >= nStars then
              outOfRangeErr (ctx, "QUADS star index out of range")
            else if iA = iB orelse iA = iC orelse iA = iD orelse iB = iC orelse iB = iD orelse iC = iD then
              formatErr (ctx, "duplicate star index in QUADS")
            else ()
          val (c0, c1, c2, c3) =
            case codeVecsOpt of
              SOME cv =>
                let
                  val row = Vector.sub (cv, i)
                  val () = if Vector.length row <> 4 then formatErr (ctx, "CODES row must have 4 coordinates") else ()
                  val x0 = Vector.sub (row, 0)
                  val x1 = Vector.sub (row, 1)
                  val x2 = Vector.sub (row, 2)
                  val x3 = Vector.sub (row, 3)
                  val () =
                    if Real.isFinite x0 andalso Real.isFinite x1 andalso Real.isFinite x2 andalso Real.isFinite x3 then ()
                    else formatErr (ctx, "non-finite code in CODES")
                in
                  (x0, x1, x2, x3)
                end
            | NONE =>
                (case AstroSolve.makeSkyQuadCode {
                        ux = ux, uy = uy, uz = uz,
                        s0 = iA, s1 = iB, s2 = iC, s3 = iD,
                        scaleLoRad = 0.0, scaleHiRad = pi
                      } of
                   SOME q => (#c0 q, #c1 q, #c2 q, #c3 q)
                 | NONE => formatErr (ctx, "cannot derive code from degenerate QUADS entry"))
          val abSep = unitSepRad (
            Vector.sub (ux, iA), Vector.sub (uy, iA), Vector.sub (uz, iA),
            Vector.sub (ux, iB), Vector.sub (uy, iB), Vector.sub (uz, iB))
          val msx = Vector.sub (ux, iA) + Vector.sub (ux, iB)
          val msy = Vector.sub (uy, iA) + Vector.sub (uy, iB)
          val msz = Vector.sub (uz, iA) + Vector.sub (uz, iB)
          val msn = Math.sqrt (msx * msx + msy * msy + msz * msz)
          val (mx, my, mz) = if msn > 1.0e~12 then (msx / msn, msy / msn, msz / msn) else (1.0, 0.0, 0.0)
        in
          {
            iA = iA, iB = iB, iC = iC, iD = iD,
            c0 = c0, c1 = c1, c2 = c2, c3 = c3,
            scaleRad = abSep,
            mx = mx, my = my, mz = mz
          }
        end)

      val (minQScaleRad, maxQScaleRad) =
        if nQuads = 0 then (1.0 * arcminToRad, 60.0 * arcminToRad)
        else
          Vector.foldl (fn (q : AstroSolve.raw_quad, (lo, hi)) =>
            (Real.min (lo, #scaleRad q), Real.max (hi, #scaleRad q)))
            (pi, 0.0) quads

      val scaleLoArcmin =
        case anyHeaderReal "SCALELO" of
          SOME r => if Real.isFinite r andalso r > 0.0 then r else minQScaleRad * radToArcmin
        | NONE =>
            (case anyHeaderReal "SCALEL" of
               SOME r => if Real.isFinite r andalso r > 0.0 then r / 60.0 else minQScaleRad * radToArcmin
             | NONE => minQScaleRad * radToArcmin)
      val fallbackHi = Real.max (scaleLoArcmin + 1.0e~3, maxQScaleRad * radToArcmin)
      val scaleHiArcmin =
        case anyHeaderReal "SCALEHI" of
          SOME r => if Real.isFinite r andalso r > scaleLoArcmin then r else fallbackHi
        | NONE =>
            (case anyHeaderReal "SCALEU" of
               SOME r => if Real.isFinite r andalso r / 60.0 > scaleLoArcmin then r / 60.0 else fallbackHi
             | NONE => fallbackHi)

      val nside =
        case anyHeaderInt "HPNSIDE" of
          SOME n => if isPowerOf2Pos n then n else 1
        | NONE =>
            (case anyHeaderInt "NSIDE" of
               SOME n => if isPowerOf2Pos n then n else 1
             | NONE => 1)

      val name =
        case anyHeaderString "INDEXNAM" of
          SOME s => s
        | NONE =>
            (case anyHeaderString "AN_FILE" of
               SOME s => s
             | NONE =>
                 (case anyHeaderInt "INDEXID" of
                    SOME k => "index-" ^ Int.toString k
                  | NONE => "astrometry.net"))
    in
      AstroSolve.fromRawIndex {
        info = {
          name = name,
          format = "astrometry.net",
          healpixNside = nside,
          scaleLoArcmin = scaleLoArcmin,
          scaleHiArcmin = scaleHiArcmin,
          starCount = nStars,
          quadCount = nQuads
        },
        stars = stars,
        quads = quads
      }
    end

  fun catalogFromFitsTable {table : FitsTable.t,
                            raCol : string,
                            decCol : string,
                            magCol : string,
                            idColOpt : string option} : AstroSolve.catalog_star vector =
    let
      val n = FitsTable.nrows table
      val ras = FitsTable.getReals (table, raCol)
      val decs = FitsTable.getReals (table, decCol)
      val mags = FitsTable.getReals (table, magCol)
      val idsOpt = Option.map (fn col => FitsTable.getInt64s (table, col)) idColOpt
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          case (Vector.sub (ras, i), Vector.sub (decs, i)) of
            (SOME ra, SOME dec) =>
              if Real.isFinite ra andalso Real.isFinite dec andalso dec >= ~90.0 andalso dec <= 90.0 then
                let
                  val mag =
                    case Vector.sub (mags, i) of
                      SOME m => if Real.isFinite m then m else 99.0
                    | NONE => 99.0
                  val idv =
                    case idsOpt of
                      SOME iv => getOpt (Vector.sub (iv, i), Int64.fromInt i)
                    | NONE => Int64.fromInt i
                  val s : AstroSolve.catalog_star = {id = idv, raDeg = ra, decDeg = dec, mag = mag}
                in
                  collect (i + 1, s :: acc)
                end
              else collect (i + 1, acc)
          | _ => collect (i + 1, acc)
    in
      collect (0, [])
    end
end
