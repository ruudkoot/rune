(* Pure-SML UCSC BED (BED3 through BED12), bedGraph, ENCODE narrowPeak, and
   broadPeak streaming and Tabix-indexed reader/writer over 0-based
   half-open BioCoord.region intervals. *)

(* Implements: BIO_BED *)
structure BioBed :> BIO_BED =
struct
  type rgb = {r : int, g : int, b : int}

  type block = {
    relStart : Int64.int,
    size : Int64.int
  }

  type record = {
    region : BioCoord.region,
    name : string option,
    score : real option,
    thickSpan : BioCoord.span option,
    itemRgb : rgb option,
    blocks : block list option,
    extraFields : string list
  }

  type bedgraph_record = {
    region : BioCoord.region,
    value : real
  }

  type narrow_peak = {
    region : BioCoord.region,
    name : string,
    score : int,
    signalValue : real,
    pValue : real,
    qValue : real,
    peakOffset : Int64.int option
  }

  type broad_peak = {
    region : BioCoord.region,
    name : string,
    score : int,
    signalValue : real,
    pValue : real,
    qValue : real
  }

  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  type reader = {
    cfg : read_config,
    ar : BioBgzf.auto_reader,
    lineNo : int ref,
    closed : bool ref
  }

  type writer = {
    sink : ByteSink.sink,
    closed : bool ref
  }

  val defaultReadConfig : read_config = {
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  val zero64 : Int64.int = Int64.fromInt 0

  (* ---- Error & Numeric Formatting Helpers ---- *)

  fun failFormat (code : string, msg : string, lineNo : int option) : 'a =
    BioError.fail {
      kind = BioError.Format,
      code = code,
      message = msg,
      source = NONE,
      line = lineNo,
      offset = NONE
    }

  fun failLimit (code : string, msg : string, lineNo : int option) : 'a =
    BioError.fail {
      kind = BioError.LimitExceeded,
      code = code,
      message = msg,
      source = NONE,
      line = lineNo,
      offset = NONE
    }

  fun failCoord (code : string, msg : string, lineNo : int option) : 'a =
    BioError.fail {
      kind = BioError.Coordinate,
      code = code,
      message = msg,
      source = NONE,
      line = lineNo,
      offset = NONE
    }

  fun wrapIoExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | ByteSink.CapacityExceeded =>
        BioError.fail {
          kind = BioError.LimitExceeded,
          code = "SINK_CAPACITY_EXCEEDED",
          message = "output sink capacity exceeded",
          source = NONE,
          line = NONE,
          offset = NONE
        }
    | ByteBuf.CapacityExceeded =>
        BioError.fail {
          kind = BioError.LimitExceeded,
          code = "BUFFER_CAPACITY_EXCEEDED",
          message = "buffer capacity exceeded",
          source = NONE,
          line = NONE,
          offset = NONE
        }
    | IO.Io {name, function, ...} =>
        BioError.fail {
          kind = BioError.Io,
          code = "IO_ERROR",
          message = "I/O failure in " ^ function ^ " on " ^ name,
          source = SOME name,
          line = NONE,
          offset = NONE
        }
    | Subscript => failFormat ("SUBSCRIPT", "out-of-bounds read while parsing BED", NONE)
    | Overflow => failCoord ("OVERFLOW", "integer overflow while processing BED", NONE)
    | Size => failLimit ("SIZE_EXCEEDED", "vector or string size limit exceeded", NONE)
    | _ => raise exn

  fun tildeToMinus (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun formatInt (n : int) : string = tildeToMinus (Int.toString n)

  fun formatInt64 (n : Int64.int) : string = tildeToMinus (Int64.toString n)

  fun formatReal (x : real) : string =
    if Real.== (x, 0.0) then "0"
    else tildeToMinus (Real.toString x)

  (* ---- Strict Line & Token Parsing Helpers ---- *)

  fun splitLinesBounded (lim : BioLimits.limits, text : string) : (int * string) list =
    let
      val n = String.size text
      val maxLineOpt = #maxLineBytes lim
      fun checkLen (len : int, lineNo : int) : unit =
        case maxLineOpt of
          NONE => ()
        | SOME m =>
            if len > m then
              failLimit ("LINE_LIMIT_EXCEEDED",
                         "line length (" ^ Int.toString len ^
                         ") exceeds maxLineBytes (" ^ Int.toString m ^ ")",
                         SOME lineNo)
            else ()
      fun stripCr (start : int, endPos : int) : string =
        let
          val e =
            if endPos > start andalso String.sub (text, endPos - 1) = #"\r" then endPos - 1
            else endPos
        in
          String.substring (text, start, e - start)
        end
      fun loop (start : int, i : int, lineNo : int, acc : (int * string) list) =
        if i >= n then
          if start = n then List.rev acc
          else
            let
              val s = stripCr (start, n)
              val () = checkLen (String.size s, lineNo)
            in
              List.rev ((lineNo, s) :: acc)
            end
        else if String.sub (text, i) = #"\n" then
          let
            val s = stripCr (start, i)
            val () = checkLen (String.size s, lineNo)
          in
            loop (i + 1, i + 1, lineNo + 1, (lineNo, s) :: acc)
          end
        else
          loop (start, i + 1, lineNo, acc)
    in
      loop (0, 0, 1, [])
    end

  fun checkRecordBytes (lim : BioLimits.limits, line : string, lineNo : int) : unit =
    case #maxRecordBytes lim of
      NONE => ()
    | SOME m =>
        if IntInf.> (IntInf.fromInt (String.size line), m) then
          failLimit ("RECORD_LIMIT_EXCEEDED",
                     "BED record exceeds maxRecordBytes",
                     SOME lineNo)
        else ()

  fun isHeaderOrBlank (mode : BioError.parse_mode, metaCharOpt : char option, line : string) : bool =
    let
      val trimmed = Ascii.trim line
      val blank =
        case mode of
          BioError.Strict => line = ""
        | BioError.Lenient => trimmed = ""
    in
      if blank then true
      else if String.sub (line, 0) = #"#" then true
      else
        (case metaCharOpt of
           SOME mc => String.sub (line, 0) = mc
         | NONE => false)
        orelse line = "track"
      orelse Ascii.startsWith {prefix = "track ", text = line}
      orelse Ascii.startsWith {prefix = "track\t", text = line}
      orelse line = "browser"
      orelse Ascii.startsWith {prefix = "browser ", text = line}
      orelse Ascii.startsWith {prefix = "browser\t", text = line}
    end

  fun splitTabs (line : string) : string list =
    let
      val n = String.size line
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          List.rev (String.substring (line, start, n - start) :: acc)
        else if String.sub (line, i) = #"\t" then
          loop (i + 1, i + 1, String.substring (line, start, i - start) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun splitWhitespace (line : string) : string list =
    let
      val n = String.size line
      fun skipWs i =
        if i < n andalso Ascii.isSpace (String.sub (line, i)) then skipWs (i + 1) else i
      fun findWs i =
        if i < n andalso not (Ascii.isSpace (String.sub (line, i))) then findWs (i + 1) else i
      fun loop (i : int, acc : string list) =
        let val s = skipWs i in
          if s >= n then List.rev acc
          else
            let val e = findWs s in
              loop (e, String.substring (line, s, e - s) :: acc)
            end
        end
    in
      loop (0, [])
    end

  fun splitColumns (mode : BioError.parse_mode, line : string) : string list =
    case mode of
      BioError.Strict => splitTabs line
    | BioError.Lenient =>
        if CharVector.exists (fn c => c = #"\t") line then splitTabs line
        else splitWhitespace line

  fun splitCommasAllowTrailing (s : string) : string list =
    let
      val n = String.size s
      val effLen =
        if n > 0 andalso String.sub (s, n - 1) = #"," then n - 1
        else n
      fun loop (start : int, i : int, acc : string list) =
        if i >= effLen then
          if effLen = 0 then []
          else List.rev (String.substring (s, start, effLen - start) :: acc)
        else if String.sub (s, i) = #"," then
          loop (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun parseSignedDigits (s : string) : bool * string =
    let val n = String.size s in
      if n > 0 andalso String.sub (s, 0) = #"-" then
        (true, String.extract (s, 1, NONE))
      else if n > 0 andalso String.sub (s, 0) = #"+" then
        (false, String.extract (s, 1, NONE))
      else
        (false, s)
    end

  fun allDigits (s : string) : bool =
    let
      val n = String.size s
      fun go i = if i >= n then true else Ascii.isDigit (String.sub (s, i)) andalso go (i + 1)
    in
      n > 0 andalso go 0
    end

  fun parseIntStrict (raw : string, field : string, lineNo : int) : int =
    let
      val s = Ascii.trim raw
      val (neg, magStr) = parseSignedDigits s
    in
      if not (allDigits magStr) then
        failFormat ("INVALID_INT", "invalid integer for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo)
      else
        let
          val norm = if neg then "~" ^ magStr else magStr
        in
          (case Int.fromString norm of
             SOME v => v
           | NONE => failFormat ("INVALID_INT", "invalid integer for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo))
          handle Overflow =>
            failFormat ("INT_OVERFLOW", "integer overflow for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo)
        end
    end

  fun parseInt64Strict (raw : string, field : string, lineNo : int) : Int64.int =
    let
      val s = Ascii.trim raw
      val (neg, magStr) = parseSignedDigits s
    in
      if not (allDigits magStr) then
        failFormat ("INVALID_INT64", "invalid 64-bit integer for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo)
      else
        let
          val norm = if neg then "~" ^ magStr else magStr
        in
          (case Int64.fromString norm of
             SOME v => v
           | NONE => failFormat ("INVALID_INT64", "invalid Int64 for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo))
          handle Overflow =>
            failCoord ("COORD_OVERFLOW", "64-bit integer overflow for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo)
        end
    end

  fun parseStrictRealOpt (s : string) : real option =
    let
      val n = String.size s
      fun scanDigits i =
        if i < n andalso Ascii.isDigit (String.sub (s, i)) then scanDigits (i + 1) else i
    in
      if n = 0 then NONE
      else
        let
          val (neg, i0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val i1 = scanDigits i0
          val hasIntDigits = i1 > i0
          val (hasDot, i2, hasFracDigits, i3) =
            if i1 < n andalso String.sub (s, i1) = #"." then
              let val j = scanDigits (i1 + 1) in
                (true, i1 + 1, j > i1 + 1, j)
              end
            else
              (false, i1, false, i1)
        in
          if not hasIntDigits andalso not hasFracDigits then NONE
          else
            let
              val (expOk, expNeg, expStart, expEnd) =
                if i3 < n andalso (String.sub (s, i3) = #"e" orelse String.sub (s, i3) = #"E") then
                  let
                    val (eneg, e0) =
                      if i3 + 1 < n andalso String.sub (s, i3 + 1) = #"-" then (true, i3 + 2)
                      else if i3 + 1 < n andalso String.sub (s, i3 + 1) = #"+" then (false, i3 + 2)
                      else (false, i3 + 1)
                    val e1 = scanDigits e0
                  in
                    (e1 > e0, eneg, e0, e1)
                  end
                else
                  (true, false, i3, i3)
            in
              if not expOk orelse expEnd <> n then NONE
              else
                let
                  val cb = CharBuf.new (n + 4)
                  val () = if neg then CharBuf.pushChar (cb, #"~") else ()
                  val () =
                    if hasIntDigits then
                      CharBuf.pushSubstring (cb, Substring.substring (s, i0, i1 - i0))
                    else
                      CharBuf.pushChar (cb, #"0")
                  val () =
                    if hasDot then
                      (CharBuf.pushChar (cb, #".");
                       if hasFracDigits then
                         CharBuf.pushSubstring (cb, Substring.substring (s, i2, i3 - i2))
                       else
                         CharBuf.pushChar (cb, #"0"))
                    else ()
                  val () =
                    if expEnd > expStart then
                      (CharBuf.pushChar (cb, #"e");
                       if expNeg then CharBuf.pushChar (cb, #"~") else ();
                       CharBuf.pushSubstring (cb, Substring.substring (s, expStart, expEnd - expStart)))
                    else ()
                in
                  case Real.fromString (CharBuf.toString cb) of
                    SOME v => if Real.isFinite v then SOME v else NONE
                  | NONE => NONE
                end
            end
        end
    end

  fun parseRealStrict (raw : string, field : string, lineNo : int) : real =
    let
      val s = Ascii.trim raw
    in
      if String.size s = 0 then
        failFormat ("INVALID_REAL", "empty real for " ^ field, SOME lineNo)
      else
        case parseStrictRealOpt s of
          SOME v => v
        | NONE =>
            failFormat ("INVALID_REAL", "invalid or non-finite real for " ^ field ^ ": '" ^ raw ^ "'", SOME lineNo)
    end

  fun parseSpanStrict (startStr : string, endStr : string, lineNo : int) : BioCoord.span =
    let
      val s = parseInt64Strict (startStr, "chromStart", lineNo)
      val e = parseInt64Strict (endStr, "chromEnd", lineNo)
    in
      BioCoord.fromZeroHalfOpen {start = s, stop = e}
      handle BioError.BioError info =>
        BioError.fail {
          kind = #kind info,
          code = #code info,
          message = #message info,
          source = #source info,
          line = SOME lineNo,
          offset = #offset info
        }
    end

  fun parseStrandStrict (s : string, lineNo : int) : BioCoord.strand =
    if String.size s <> 1 then
      failCoord ("INVALID_STRAND", "expected '+', '-', or '.' for strand, got '" ^ s ^ "'", SOME lineNo)
    else
      BioCoord.strandFromChar (String.sub (s, 0))
      handle BioError.BioError info =>
        BioError.fail {
          kind = #kind info,
          code = #code info,
          message = #message info,
          source = #source info,
          line = SOME lineNo,
          offset = #offset info
        }

  fun parseRgbStrict (raw : string, lineNo : int) : rgb option =
    if raw = "." then NONE
    else if raw = "0" then SOME {r = 0, g = 0, b = 0}
    else
      case splitCommasAllowTrailing raw of
        [rs, gs, bs] =>
          let
            val r = parseIntStrict (rs, "itemRgb.r", lineNo)
            val g = parseIntStrict (gs, "itemRgb.g", lineNo)
            val b = parseIntStrict (bs, "itemRgb.b", lineNo)
          in
            if r < 0 orelse r > 255 orelse g < 0 orelse g > 255 orelse b < 0 orelse b > 255 then
              failFormat ("INVALID_RGB", "itemRgb components must be in 0..255, got '" ^ raw ^ "'", SOME lineNo)
            else
              SOME {r = r, g = g, b = b}
          end
      | _ =>
          failFormat ("INVALID_RGB", "expected R,G,B or '0' for itemRgb, got '" ^ raw ^ "'", SOME lineNo)

  fun parseBlocksStrict (mode : BioError.parse_mode, regLen : Int64.int,
                         cntStr : string, sizesStr : string, startsStr : string,
                         lineNo : int) : block list =
    let
      val cnt = parseIntStrict (cntStr, "blockCount", lineNo)
      val () =
        if cnt < 0 orelse (mode = BioError.Strict andalso cnt = 0) then
          failFormat ("INVALID_BLOCK_COUNT", "invalid BED12 blockCount: " ^ Int.toString cnt, SOME lineNo)
        else ()
      val sizeToks = splitCommasAllowTrailing sizesStr
      val startToks = splitCommasAllowTrailing startsStr
      val () =
        if List.length sizeToks <> cnt orelse List.length startToks <> cnt then
          failFormat ("BLOCK_COUNT_MISMATCH",
                      "BED12 blockCount (" ^ Int.toString cnt ^
                      ") does not match blockSizes/blockStarts lengths",
                      SOME lineNo)
        else ()
      fun build ([], [], _, acc) = List.rev acc
        | build (szS :: szs, stS :: sts, prevEnd : Int64.int, acc) =
            let
              val sz = parseInt64Strict (szS, "blockSize", lineNo)
              val st = parseInt64Strict (stS, "blockStart", lineNo)
              val () =
                if Int64.< (st, zero64) then
                  failCoord ("NEGATIVE_BLOCK_START", "BED12 blockStart must be >= 0", SOME lineNo)
                else if Int64.< (sz, zero64) orelse (mode = BioError.Strict andalso sz = zero64) then
                  failCoord ("INVALID_BLOCK_SIZE", "BED12 blockSize must be positive", SOME lineNo)
                else if Int64.> (st, regLen) orelse Int64.> (sz, Int64.- (regLen, st)) then
                  failCoord ("BLOCK_OUT_OF_BOUNDS",
                             "BED12 block [" ^ Int64.toString st ^ ", +" ^ Int64.toString sz ^
                             ") exceeds record length " ^ Int64.toString regLen,
                             SOME lineNo)
                else if mode = BioError.Strict andalso Int64.< (st, prevEnd) then
                  failFormat ("OVERLAPPING_BLOCKS",
                              "BED12 blocks must be sorted and non-overlapping in Strict mode",
                              SOME lineNo)
                else ()
              val nextEnd = Int64.+ (st, sz)
            in
              build (szs, sts, nextEnd, {relStart = st, size = sz} :: acc)
            end
        | build _ = failFormat ("BLOCK_COUNT_MISMATCH", "mismatched BED12 block lists", SOME lineNo)
    in
      build (sizeToks, startToks, zero64, [])
    end

  (* ---- BED3-12 Parsing & Formatting ---- *)

  fun parseRecordLine (cfg : read_config, line : string, lineNo : int) : record =
    let
      val () = checkRecordBytes (#limits cfg, line, lineNo)
      val cols = splitColumns (#mode cfg, line)
    in
      case cols of
        chrom :: startStr :: endStr :: rest =>
          let
            val () =
              if chrom = "" then
                failCoord ("EMPTY_CHROM", "BED chromosome name must not be empty", SOME lineNo)
              else if #mode cfg = BioError.Strict andalso CharVector.exists Ascii.isSpace chrom then
                failCoord ("INVALID_CHROM", "BED chromosome name must not contain whitespace: '" ^ chrom ^ "'", SOME lineNo)
              else ()
            val span = parseSpanStrict (startStr, endStr, lineNo)
            val {start = regStart, stop = regStop} = BioCoord.toZeroHalfOpen span
            val regLen = BioCoord.spanLength span
            val (nameOpt, rest4) =
              case rest of
                [] => (NONE, [])
              | nCol :: r4 =>
                  if nCol = "." then (NONE, r4)
                  else if nCol = "" then
                    (case #mode cfg of
                       BioError.Strict => failFormat ("EMPTY_BED_NAME", "empty BED name column", SOME lineNo)
                     | BioError.Lenient => (NONE, r4))
                  else (SOME nCol, r4)
            val (scoreOpt, rest5) =
              case rest4 of
                [] => (NONE, [])
              | scCol :: r5 =>
                  if scCol = "." then (NONE, r5)
                  else (SOME (parseRealStrict (scCol, "score", lineNo)), r5)
            val (strand, rest6) =
              case rest5 of
                [] => (BioCoord.Unstranded, [])
              | stCol :: r6 => (parseStrandStrict (stCol, lineNo), r6)
            val region = BioCoord.makeRegion {chrom = chrom, span = span, strand = strand}
            val (thickOpt, rest8) =
              case rest6 of
                [] => (NONE, [])
              | [_] => failFormat ("TRUNCATED_BED_THICK", "BED column 7 (thickStart) without column 8 (thickEnd)", SOME lineNo)
              | tsCol :: teCol :: r8 =>
                  if tsCol = "." andalso teCol = "." andalso #mode cfg = BioError.Lenient then (NONE, r8)
                  else
                    let
                      val ts = parseInt64Strict (tsCol, "thickStart", lineNo)
                      val te = parseInt64Strict (teCol, "thickEnd", lineNo)
                      val tSpan = BioCoord.fromZeroHalfOpen {start = ts, stop = te}
                        handle BioError.BioError info =>
                          BioError.fail {
                            kind = #kind info,
                            code = #code info,
                            message = #message info,
                            source = #source info,
                            line = SOME lineNo,
                            offset = #offset info
                          }
                      val () =
                        if #mode cfg = BioError.Strict
                           andalso ts <> te
                           andalso (Int64.< (ts, regStart) orelse Int64.> (te, regStop)) then
                          failCoord ("THICK_OUT_OF_BOUNDS",
                                     "BED thickSpan must lie within [chromStart, chromEnd)",
                                     SOME lineNo)
                        else ()
                    in
                      (SOME tSpan, r8)
                    end
            val (rgbOpt, rest9) =
              case rest8 of
                [] => (NONE, [])
              | rgbCol :: r9 => (parseRgbStrict (rgbCol, lineNo), r9)
            val (blocksOpt, extra) =
              case rest9 of
                [] => (NONE, [])
              | [_] => failFormat ("TRUNCATED_BED12", "BED12 requires blockCount, blockSizes, and blockStarts", SOME lineNo)
              | [_, _] => failFormat ("TRUNCATED_BED12", "BED12 requires blockCount, blockSizes, and blockStarts", SOME lineNo)
              | cntCol :: szCol :: stCol :: r12 =>
                  (SOME (parseBlocksStrict (#mode cfg, regLen, cntCol, szCol, stCol, lineNo)), r12)
          in
            {region = region,
             name = nameOpt,
             score = scoreOpt,
             thickSpan = thickOpt,
             itemRgb = rgbOpt,
             blocks = blocksOpt,
             extraFields = extra}
          end
      | _ =>
          failFormat ("INVALID_BED_COLUMNS",
                      "BED record requires at least 3 columns, got " ^ Int.toString (List.length cols),
                      SOME lineNo)
    end

  fun parse (cfg : read_config) (text : string) : record list =
    let
      val () = BioLimits.validate (#limits cfg)
      val lines = splitLinesBounded (#limits cfg, text)
      fun step ((lineNo, line), acc) =
        if isHeaderOrBlank (#mode cfg, NONE, line) then acc
        else parseRecordLine (cfg, line, lineNo) :: acc
    in
      List.rev (List.foldl step [] lines)
    end

  fun formatRecordLine (item : record) : string =
    let
      val reg = #region item
      val chrom = BioCoord.regionChrom reg
      val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
      val strand = BioCoord.regionStrand reg
      val hasExtra = not (null (#extraFields item))
      val hasBlocks = Option.isSome (#blocks item)
      val hasRgb = Option.isSome (#itemRgb item)
      val hasThick = Option.isSome (#thickSpan item)
      val hasStrand = strand <> BioCoord.Unstranded
      val hasScore = Option.isSome (#score item)
      val hasName = Option.isSome (#name item)
      val cols =
        if hasExtra orelse hasBlocks then 12
        else if hasRgb then 9
        else if hasThick then 8
        else if hasStrand then 6
        else if hasScore then 5
        else if hasName then 4
        else 3
      val cb = CharBuf.new 64
      fun pushTab s = (CharBuf.pushChar (cb, #"\t"); CharBuf.pushString (cb, s))
      val () =
        (CharBuf.pushString (cb, chrom);
         pushTab (formatInt64 start);
         pushTab (formatInt64 stop))
      val () =
        if cols >= 4 then
          pushTab (case #name item of SOME s => s | NONE => ".")
        else ()
      val () =
        if cols >= 5 then
          pushTab (case #score item of SOME sc => formatReal sc | NONE => ".")
        else ()
      val () =
        if cols >= 6 then
          pushTab (Char.toString (BioCoord.strandToChar strand))
        else ()
      val () =
        if cols >= 8 then
          let
            val {start = ts, stop = te} =
              case #thickSpan item of
                SOME sp => BioCoord.toZeroHalfOpen sp
              | NONE => {start = start, stop = start}
          in
            pushTab (formatInt64 ts);
            pushTab (formatInt64 te)
          end
        else ()
      val () =
        if cols >= 9 then
          let
            val rgbStr =
              case #itemRgb item of
                SOME {r, g, b} => formatInt r ^ "," ^ formatInt g ^ "," ^ formatInt b
              | NONE => "0,0,0"
          in
            pushTab rgbStr
          end
        else ()
      val () =
        if cols >= 12 then
          let
            val blks =
              case #blocks item of
                SOME bs => bs
              | NONE => [{relStart = zero64, size = Int64.- (stop, start)}]
            val cnt = List.length blks
            val sizesStr = String.concatWith "," (List.map (fn b => formatInt64 (#size b)) blks)
            val startsStr = String.concatWith "," (List.map (fn b => formatInt64 (#relStart b)) blks)
          in
            pushTab (formatInt cnt);
            pushTab sizesStr;
            pushTab startsStr
          end
        else ()
      val () = List.app pushTab (#extraFields item)
      val () = CharBuf.pushChar (cb, #"\n")
    in
      CharBuf.toString cb
    end

  fun format (recs : record list) : string =
    let
      val cb = CharBuf.new (List.length recs * 48)
    in
      List.app (fn r => CharBuf.pushString (cb, formatRecordLine r)) recs;
      CharBuf.toString cb
    end

  (* ---- Streaming Reader & Writer ---- *)

  fun openReader (cfg : read_config) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate (#limits cfg)
      val ar = BioBgzf.openAutoReader (#limits cfg) src
    in
      {cfg = cfg,
       ar = ar,
       lineNo = ref 0,
       closed = ref false}
    end
    handle exn => wrapIoExn exn

  fun nextRecord (r : reader) : record option =
    if !(#closed r) then
      BioError.fail {
        kind = BioError.Io,
        code = "READER_CLOSED",
        message = "BED reader is closed",
        source = NONE,
        line = NONE,
        offset = NONE
      }
    else
      let
        fun loop () =
          case BioBgzf.autoReadLine (#ar r) of
            NONE => NONE
          | SOME line =>
              let
                val () = #lineNo r := !(#lineNo r) + 1
                val ln = !(#lineNo r)
              in
                if isHeaderOrBlank (#mode (#cfg r), NONE, line) then loop ()
                else SOME (parseRecordLine (#cfg r, line, ln))
              end
      in
        loop ()
      end
      handle exn => wrapIoExn exn

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       BioBgzf.autoClose (#ar r))
      handle exn => wrapIoExn exn

  fun openWriter (sink : ByteSink.sink) : writer =
    {sink = sink, closed = ref false}

  fun writeRecord (w : writer, item : record) : unit =
    if !(#closed w) then
      BioError.fail {
        kind = BioError.Io,
        code = "WRITER_CLOSED",
        message = "BED writer is closed",
        source = NONE,
        line = NONE,
        offset = NONE
      }
    else
      (ByteSink.writeString (#sink w, formatRecordLine item)
       handle exn => wrapIoExn exn)

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       ByteSink.flush (#sink w);
       ByteSink.close (#sink w))
      handle exn => wrapIoExn exn

  (* ---- bedGraph, narrowPeak & broadPeak ---- *)

  fun parseBedGraph (cfg : read_config) (text : string) : bedgraph_record list =
    let
      val () = BioLimits.validate (#limits cfg)
      val lines = splitLinesBounded (#limits cfg, text)
      fun parseLine (lineNo : int, line : string) : bedgraph_record =
        let
          val () = checkRecordBytes (#limits cfg, line, lineNo)
          val cols = splitColumns (#mode cfg, line)
        in
          case cols of
            [chrom, startStr, endStr, valStr] =>
              let
                val () =
                  if chrom = "" then
                    failCoord ("EMPTY_CHROM", "bedGraph chromosome name must not be empty", SOME lineNo)
                  else if #mode cfg = BioError.Strict andalso CharVector.exists Ascii.isSpace chrom then
                    failCoord ("INVALID_CHROM", "bedGraph chromosome name must not contain whitespace: '" ^ chrom ^ "'", SOME lineNo)
                  else ()
                val span = parseSpanStrict (startStr, endStr, lineNo)
                val v = parseRealStrict (valStr, "bedGraph.value", lineNo)
                val reg = BioCoord.makeRegion {chrom = chrom, span = span, strand = BioCoord.Unstranded}
              in
                {region = reg, value = v}
              end
          | _ =>
              failFormat ("INVALID_BEDGRAPH_COLUMNS",
                          "bedGraph record requires 4 columns, got " ^ Int.toString (List.length cols),
                          SOME lineNo)
        end
      fun step ((lineNo, line), acc) =
        if isHeaderOrBlank (#mode cfg, NONE, line) then acc
        else parseLine (lineNo, line) :: acc
    in
      List.rev (List.foldl step [] lines)
    end

  fun formatBedGraph (recs : bedgraph_record list) : string =
    let
      val cb = CharBuf.new (List.length recs * 32)
      fun pushOne ({region, value} : bedgraph_record) =
        let val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan region) in
          CharBuf.pushString (cb, BioCoord.regionChrom region);
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatInt64 start);
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatInt64 stop);
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatReal value);
          CharBuf.pushChar (cb, #"\n")
        end
    in
      List.app pushOne recs;
      CharBuf.toString cb
    end

  fun parseNarrowPeak (cfg : read_config) (text : string) : narrow_peak list =
    let
      val () = BioLimits.validate (#limits cfg)
      val lines = splitLinesBounded (#limits cfg, text)
      fun parseLine (lineNo : int, line : string) : narrow_peak =
        let
          val () = checkRecordBytes (#limits cfg, line, lineNo)
          val cols = splitColumns (#mode cfg, line)
        in
          case cols of
            [chrom, startStr, endStr, name, scoreStr, strandStr, sigStr, pStr, qStr, peakStr] =>
              let
                val () =
                  if chrom = "" then
                    failCoord ("EMPTY_CHROM", "narrowPeak chromosome name must not be empty", SOME lineNo)
                  else if #mode cfg = BioError.Strict andalso CharVector.exists Ascii.isSpace chrom then
                    failCoord ("INVALID_CHROM", "narrowPeak chromosome name must not contain whitespace: '" ^ chrom ^ "'", SOME lineNo)
                  else ()
                val span = parseSpanStrict (startStr, endStr, lineNo)
                val regLen = BioCoord.spanLength span
                val score = parseIntStrict (scoreStr, "narrowPeak.score", lineNo)
                val () =
                  if #mode cfg = BioError.Strict andalso score < 0 then
                    failFormat ("INVALID_PEAK_SCORE", "narrowPeak score must be >= 0", SOME lineNo)
                  else ()
                val strand = parseStrandStrict (strandStr, lineNo)
                val signalValue = parseRealStrict (sigStr, "narrowPeak.signalValue", lineNo)
                val pValue = parseRealStrict (pStr, "narrowPeak.pValue", lineNo)
                val qValue = parseRealStrict (qStr, "narrowPeak.qValue", lineNo)
                val peakRaw = parseInt64Strict (peakStr, "narrowPeak.peak", lineNo)
                val peakOffset =
                  if peakRaw = Int64.fromInt ~1 then NONE
                  else if Int64.< (peakRaw, zero64) then
                    failCoord ("INVALID_PEAK_OFFSET",
                               "narrowPeak peak offset must be >= 0 or -1, got " ^ Int64.toString peakRaw,
                               SOME lineNo)
                  else if #mode cfg = BioError.Strict andalso Int64.>= (peakRaw, regLen) then
                    failCoord ("PEAK_OUT_OF_BOUNDS",
                               "narrowPeak peak offset (" ^ Int64.toString peakRaw ^
                               ") >= interval length (" ^ Int64.toString regLen ^ ")",
                               SOME lineNo)
                  else SOME peakRaw
                val region = BioCoord.makeRegion {chrom = chrom, span = span, strand = strand}
              in
                {region = region,
                 name = name,
                 score = score,
                 signalValue = signalValue,
                 pValue = pValue,
                 qValue = qValue,
                 peakOffset = peakOffset}
              end
          | _ =>
              failFormat ("INVALID_NARROWPEAK_COLUMNS",
                          "narrowPeak record requires 10 columns, got " ^ Int.toString (List.length cols),
                          SOME lineNo)
        end
      fun step ((lineNo, line), acc) =
        if isHeaderOrBlank (#mode cfg, NONE, line) then acc
        else parseLine (lineNo, line) :: acc
    in
      List.rev (List.foldl step [] lines)
    end

  fun formatNarrowPeak (recs : narrow_peak list) : string =
    let
      val cb = CharBuf.new (List.length recs * 64)
      fun pushOne (p : narrow_peak) =
        let val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region p)) in
          CharBuf.pushString (cb, BioCoord.regionChrom (#region p));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatInt64 start);
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatInt64 stop);
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, #name p);
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatInt (#score p));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushChar (cb, BioCoord.strandToChar (BioCoord.regionStrand (#region p)));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatReal (#signalValue p));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatReal (#pValue p));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatReal (#qValue p));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, case #peakOffset p of SOME off => formatInt64 off | NONE => "-1");
          CharBuf.pushChar (cb, #"\n")
        end
    in
      List.app pushOne recs;
      CharBuf.toString cb
    end

  fun parseBroadPeak (cfg : read_config) (text : string) : broad_peak list =
    let
      val () = BioLimits.validate (#limits cfg)
      val lines = splitLinesBounded (#limits cfg, text)
      fun parseLine (lineNo : int, line : string) : broad_peak =
        let
          val () = checkRecordBytes (#limits cfg, line, lineNo)
          val cols = splitColumns (#mode cfg, line)
        in
          case cols of
            [chrom, startStr, endStr, name, scoreStr, strandStr, sigStr, pStr, qStr] =>
              let
                val () =
                  if chrom = "" then
                    failCoord ("EMPTY_CHROM", "broadPeak chromosome name must not be empty", SOME lineNo)
                  else if #mode cfg = BioError.Strict andalso CharVector.exists Ascii.isSpace chrom then
                    failCoord ("INVALID_CHROM", "broadPeak chromosome name must not contain whitespace: '" ^ chrom ^ "'", SOME lineNo)
                  else ()
                val span = parseSpanStrict (startStr, endStr, lineNo)
                val score = parseIntStrict (scoreStr, "broadPeak.score", lineNo)
                val () =
                  if #mode cfg = BioError.Strict andalso score < 0 then
                    failFormat ("INVALID_PEAK_SCORE", "broadPeak score must be >= 0", SOME lineNo)
                  else ()
                val strand = parseStrandStrict (strandStr, lineNo)
                val signalValue = parseRealStrict (sigStr, "broadPeak.signalValue", lineNo)
                val pValue = parseRealStrict (pStr, "broadPeak.pValue", lineNo)
                val qValue = parseRealStrict (qStr, "broadPeak.qValue", lineNo)
                val region = BioCoord.makeRegion {chrom = chrom, span = span, strand = strand}
              in
                {region = region,
                 name = name,
                 score = score,
                 signalValue = signalValue,
                 pValue = pValue,
                 qValue = qValue}
              end
          | _ =>
              failFormat ("INVALID_BROADPEAK_COLUMNS",
                          "broadPeak record requires 9 columns, got " ^ Int.toString (List.length cols),
                          SOME lineNo)
        end
      fun step ((lineNo, line), acc) =
        if isHeaderOrBlank (#mode cfg, NONE, line) then acc
        else parseLine (lineNo, line) :: acc
    in
      List.rev (List.foldl step [] lines)
    end

  fun formatBroadPeak (recs : broad_peak list) : string =
    let
      val cb = CharBuf.new (List.length recs * 56)
      fun pushOne (p : broad_peak) =
        let val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region p)) in
          CharBuf.pushString (cb, BioCoord.regionChrom (#region p));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatInt64 start);
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatInt64 stop);
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, #name p);
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatInt (#score p));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushChar (cb, BioCoord.strandToChar (BioCoord.regionStrand (#region p)));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatReal (#signalValue p));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatReal (#pValue p));
          CharBuf.pushChar (cb, #"\t");
          CharBuf.pushString (cb, formatReal (#qValue p));
          CharBuf.pushChar (cb, #"\n")
        end
    in
      List.app pushOne recs;
      CharBuf.toString cb
    end

  (* ---- BED12 Expansion, Tabix Query & BioInterval Bridge ---- *)

  fun expandBlocks (item : record) : BioCoord.region list =
    case #blocks item of
      NONE => [#region item]
    | SOME blks =>
        let
          val reg = #region item
          val chrom = BioCoord.regionChrom reg
          val strand = BioCoord.regionStrand reg
          val {start = recStart, stop = recStop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
          val recLen = Int64.- (recStop, recStart)
          fun expandOne ({relStart, size} : block) : BioCoord.region =
            if Int64.< (relStart, zero64) orelse Int64.< (size, zero64) then
              failCoord ("NEGATIVE_BLOCK", "BED12 block relStart and size must be >= 0", NONE)
            else if Int64.> (relStart, recLen) orelse Int64.> (size, Int64.- (recLen, relStart)) then
              failCoord ("BLOCK_OUT_OF_BOUNDS", "BED12 block extends beyond parent record", NONE)
            else
              let
                val s = Int64.+ (recStart, relStart)
                val e = Int64.+ (s, size)
              in
                BioCoord.makeRegion {
                  chrom = chrom,
                  span = BioCoord.fromZeroHalfOpen {start = s, stop = e},
                  strand = strand
                }
              end
        in
          List.map expandOne blks
        end

  fun toEntries (recs : record list) : record BioInterval.entry list =
    List.map (fn r => {region = #region r, data = r}) recs

  fun queryTabix (cfg : read_config)
                 {source : ByteSource.source, index : BioIndex.tbi, region : BioCoord.region}
      : record list =
    let
      val () = BioLimits.validate (#limits cfg)
      val chrom = BioCoord.regionChrom region
      val span = BioCoord.regionSpan region
      val chunks = BioIndex.queryTbi (index, chrom, span)
    in
      if null chunks then []
      else
        let
          val bgzf = BioBgzf.openReader (#limits cfg) source
          val metaOpt = SOME (#metaChar index)
          val acc = ref ([] : record list)
          val lineNo = ref 0
          fun readChunk ({start, stop} : BioIndex.chunk) : unit =
            let
              val () = BioBgzf.seekVoffset (bgzf, start)
              fun loop () =
                if BioBgzf.compareVoffset (BioBgzf.currentVoffset bgzf, stop) <> LESS then ()
                else
                  case BioBgzf.readLine bgzf of
                    NONE => ()
                  | SOME line =>
                      let
                        val () = lineNo := !lineNo + 1
                      in
                        if isHeaderOrBlank (#mode cfg, metaOpt, line) then loop ()
                        else
                          let
                            val recItem = parseRecordLine (cfg, line, !lineNo)
                          in
                            if BioCoord.regionOverlaps {strandAware = false} (#region recItem, region) then
                              acc := recItem :: !acc
                            else ();
                            loop ()
                          end
                      end
            in
              loop ()
            end
        in
          (List.app readChunk chunks;
           BioBgzf.closeReader bgzf;
           List.rev (!acc))
          handle exn => (BioBgzf.closeReader bgzf handle _ => (); raise exn)
        end
    end
    handle exn => wrapIoExn exn
end
