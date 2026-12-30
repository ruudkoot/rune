(* Unified SAMv1 alignment data model, bit-flags, CIGAR algebra, typed
   auxiliary tags, and streaming SAM text reader/writer. *)

(* Implements: BIO_SAM *)
structure BioSam :> BIO_SAM =
struct
  datatype sort_order = datatype BioPileup.sort_order

  type ref_seq = BioPileup.ref_seq
  type read_group = BioPileup.read_group
  type program = BioPileup.program
  type header = BioPileup.sam_header

  datatype cigar_op = datatype BioAlign.cigar_op
  datatype aux_array = datatype BioPileup.aux_array
  datatype aux_value = datatype BioPileup.aux_value

  type aux_tag = BioPileup.aux_tag
  type record = BioPileup.sam_record

  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  type reader = {
    cfg : read_config,
    hdr : header,
    refMap : int StringMap.map,
    auto : BioBgzf.auto_reader,
    pendingLine : string option ref,
    lineNo : int ref,
    eof : bool ref,
    closed : bool ref
  }

  type writer = {
    hdr : header,
    sink : ByteSink.sink,
    closed : bool ref
  }

  (* ---- Flag Bit Constants & Predicates ---- *)

  val flagPaired        : Word16.word = 0wx0001
  val flagProperPair    : Word16.word = 0wx0002
  val flagUnmapped      : Word16.word = 0wx0004
  val flagMateUnmapped  : Word16.word = 0wx0008
  val flagReverse       : Word16.word = 0wx0010
  val flagMateReverse   : Word16.word = 0wx0020
  val flagRead1         : Word16.word = 0wx0040
  val flagRead2         : Word16.word = 0wx0080
  val flagSecondary     : Word16.word = 0wx0100
  val flagQcFail        : Word16.word = 0wx0200
  val flagDuplicate     : Word16.word = 0wx0400
  val flagSupplementary : Word16.word = 0wx0800

  fun hasFlag (flags : Word16.word, bit : Word16.word) : bool =
    Word16.andb (flags, bit) = bit

  fun isMapped (item : record) : bool =
    not (hasFlag (#flag item, flagUnmapped))
    andalso Option.isSome (#refId item)
    andalso Option.isSome (#pos item)

  fun isReverse (item : record) : bool =
    hasFlag (#flag item, flagReverse)

  (* ---- Error & Limit Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string,
               lineOpt : int option, offOpt : IntInf.int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = lineOpt,
      offset = offOpt
    }

  fun attachLine (lineNo : int) (exn : exn) : 'a =
    case exn of
      BioError.BioError {kind, code, message, source, line = NONE, offset} =>
        BioError.fail {kind = kind, code = code, message = message,
                       source = source, line = SOME lineNo, offset = offset}
    | BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then BioError.Checksum
            else BioError.Codec
        in
          failBio (kind, code, message, SOME lineNo, SOME (IntInf.fromInt byteOffset))
        end
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", SOME lineNo, NONE)
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED", "line buffer capacity exceeded", SOME lineNo, NONE)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "sink capacity exceeded", SOME lineNo, NONE)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, SOME lineNo, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access while parsing SAM", SOME lineNo, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow while processing SAM", SOME lineNo, NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds vector size limit", SOME lineNo, NONE)
    | _ => raise exn

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then BioError.Checksum
            else BioError.Codec
        in
          failBio (kind, code, message, NONE, SOME (IntInf.fromInt byteOffset))
        end
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", NONE, NONE)
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED", "line buffer capacity exceeded", NONE, NONE)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "sink capacity exceeded", NONE, NONE)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, NONE, NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds access in SAM", NONE, NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in SAM", NONE, NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds vector size limit", NONE, NONE)
    | _ => raise exn

  val hostMaxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt Word8Vector.maxLen

  val hostMaxInt64 : Int64.int =
    case Int.maxInt of
      SOME m => Int64.fromInt m
    | NONE => Int64.fromInt Word8Vector.maxLen

  val vecMaxLen64 : Int64.int = Int64.fromInt Word8Vector.maxLen

  (* ---- Numeric Formatting & Parsing (ASCII `-`, never SML `~`) ---- *)

  fun tildeToMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun fmtInt (n : int) : string = tildeToMinus (Int.toString n)
  fun fmtInt32 (n : Int32.int) : string = tildeToMinus (Int32.toString n)
  fun fmtInt64 (n : Int64.int) : string = tildeToMinus (Int64.toString n)
  fun fmtWord32 (w : Word32.word) : string = Word32.fmt StringCvt.DEC w
  fun fmtReal (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      tildeToMinus (Real.fmt (StringCvt.GEN (SOME 7)) x)

  fun parseSignedInf (s : string, field : string, lineOpt : int option) : IntInf.int =
    let
      val n = String.size s
      val () =
        if n = 0 then
          failBio (BioError.Format, "EMPTY_INTEGER", "empty integer for " ^ field, lineOpt, NONE)
        else ()
      val (neg, start) =
        case String.sub (s, 0) of
          #"-" => (true, 1)
        | #"+" => (false, 1)
        | _ => (false, 0)
      fun checkDigits i =
        if i >= n then ()
        else if Ascii.isDigit (String.sub (s, i)) then checkDigits (i + 1)
        else
          failBio (BioError.Format, "INVALID_INTEGER",
                   "invalid integer for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)
      val () =
        if start >= n then
          failBio (BioError.Format, "INVALID_INTEGER",
                   "invalid integer for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)
        else checkDigits start
      val magStr = String.extract (s, start, NONE)
    in
      case IntInf.fromString magStr of
        SOME mag => if neg then IntInf.~ mag else mag
      | NONE => failBio (BioError.Format, "INVALID_INTEGER",
                         "invalid integer for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)
    end

  fun parseIntRange (s : string, lo : int, hi : int, field : string, lineOpt : int option) : int =
    let
      val v = parseSignedInf (s, field, lineOpt)
    in
      if IntInf.< (v, IntInf.fromInt lo) orelse IntInf.> (v, IntInf.fromInt hi) then
        failBio (BioError.Format, "INT_OUT_OF_RANGE",
                 field ^ " value " ^ IntInf.toString v ^ " outside [" ^
                 fmtInt lo ^ ", " ^ fmtInt hi ^ "]",
                 lineOpt, NONE)
      else
        IntInf.toInt v
    end

  fun parseInt64 (s : string, field : string, lineOpt : int option) : Int64.int =
    let
      val v = parseSignedInf (s, field, lineOpt)
    in
      Int64.fromLarge v
      handle Overflow =>
        failBio (BioError.Coordinate, "INT64_OVERFLOW",
                 field ^ " overflows 64-bit signed integer: '" ^ s ^ "'", lineOpt, NONE)
    end

  fun parseSamReal (s : string, field : string, lineOpt : int option) : real =
    let
      val n = String.size s
      fun badFloat () =
        failBio (BioError.Format, "INVALID_FLOAT",
                 "invalid float for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)
      val () =
        if n = 0 then
          failBio (BioError.Format, "EMPTY_FLOAT", "empty float for " ^ field, lineOpt, NONE)
        else ()
      val (neg, i1) =
        case String.sub (s, 0) of
          #"-" => (true, 1)
        | #"+" => (false, 1)
        | _ => (false, 0)
      fun scanDigits i =
        if i < n andalso Ascii.isDigit (String.sub (s, i)) then scanDigits (i + 1)
        else i
      val i2 = scanDigits i1
      val hasInt = i2 > i1
      val hasDot = i2 < n andalso String.sub (s, i2) = #"."
      val i3 = if hasDot then scanDigits (i2 + 1) else i2
      val hasFrac = hasDot andalso i3 > i2 + 1
      val () = if not (hasInt orelse hasFrac) then badFloat () else ()
      val hasExp =
        i3 < n andalso (String.sub (s, i3) = #"e" orelse String.sub (s, i3) = #"E")
      val (expNeg, expDigStart, i4) =
        if hasExp then
          let
            val e1 = i3 + 1
            val (en, e2) =
              if e1 < n andalso String.sub (s, e1) = #"-" then (true, e1 + 1)
              else if e1 < n andalso String.sub (s, e1) = #"+" then (false, e1 + 1)
              else (false, e1)
            val e3 = scanDigits e2
            val () = if e3 = e2 then badFloat () else ()
          in
            (en, e2, e3)
          end
        else
          (false, i3, i3)
      val () = if i4 <> n then badFloat () else ()
      val cb = CharBuf.new (n + 3)
      val () = if neg then CharBuf.pushChar (cb, #"~") else ()
      val () =
        if hasInt then CharBuf.pushString (cb, String.substring (s, i1, i2 - i1))
        else CharBuf.pushChar (cb, #"0")
      val () =
        if hasDot then
          (CharBuf.pushChar (cb, #".");
           if hasFrac then CharBuf.pushString (cb, String.substring (s, i2 + 1, i3 - (i2 + 1)))
           else CharBuf.pushChar (cb, #"0"))
        else ()
      val () =
        if hasExp then
          (CharBuf.pushChar (cb, #"e");
           if expNeg then CharBuf.pushChar (cb, #"~") else ();
           CharBuf.pushString (cb, String.substring (s, expDigStart, n - expDigStart)))
        else ()
      val norm = CharBuf.toString cb
    in
      case Real.fromString norm of
        SOME r =>
          if Real.isFinite r then r
          else
            failBio (BioError.Format, "NON_FINITE_FLOAT",
                     "non-finite float for " ^ field ^ ": '" ^ s ^ "'", lineOpt, NONE)
      | NONE => badFloat ()
    end

  (* ---- String Splitting Helpers ---- *)

  fun splitChar (c : char, s : string) : string list =
    let
      val n = String.size s
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          List.rev (String.substring (s, start, n - start) :: acc)
        else if String.sub (s, i) = c then
          loop (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun splitLinesCrlf (text : string) : string list =
    let
      val n = String.size text
      fun stripCr (s : string) : string =
        let val m = String.size s in
          if m > 0 andalso String.sub (s, m - 1) = #"\r" then
            String.substring (s, 0, m - 1)
          else s
        end
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          if start = n then List.rev acc
          else List.rev (stripCr (String.substring (text, start, n - start)) :: acc)
        else if String.sub (text, i) = #"\n" then
          loop (i + 1, i + 1, stripCr (String.substring (text, start, i - start)) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  (* ---- CIGAR & Alignment Geometry ---- *)

  fun parseCigar (s : string) : cigar_op list =
    if s = "*" then []
    else if s = "" then
      failBio (BioError.Format, "EMPTY_CIGAR", "empty CIGAR string (use \"*\" for unavailable)", NONE, NONE)
    else
      let
        val n = String.size s
        fun parseAt (i : int, acc : cigar_op list) : cigar_op list =
          if i >= n then List.rev acc
          else
            let
              fun scanDigits (j : int, lenInf : IntInf.int) : int * int =
                if j >= n then
                  failBio (BioError.Format, "TRUNCATED_CIGAR",
                           "CIGAR length missing operator at end of '" ^ s ^ "'", NONE, NONE)
                else
                  let val c = String.sub (s, j) in
                    if Ascii.isDigit c then
                      let
                        val d = Char.ord c - Char.ord #"0"
                        val nextLen = IntInf.+ (IntInf.* (lenInf, IntInf.fromInt 10), IntInf.fromInt d)
                        val () =
                          if IntInf.> (nextLen, hostMaxIntInf) then
                            failBio (BioError.LimitExceeded, "CIGAR_LEN_OVERFLOW",
                                     "CIGAR operation length overflows host Int.int", NONE, NONE)
                          else ()
                      in
                        scanDigits (j + 1, nextLen)
                      end
                    else if j = i then
                      failBio (BioError.Format, "INVALID_CIGAR",
                               "missing length before CIGAR operator '" ^ Char.toString c ^ "'", NONE, NONE)
                    else
                      (IntInf.toInt lenInf, j)
                  end
              val (opLen, opPos) = scanDigits (i, IntInf.fromInt 0)
              val () =
                if opLen <= 0 then
                  failBio (BioError.Format, "NON_POSITIVE_CIGAR_LEN",
                           "CIGAR operation length must be positive, got " ^ fmtInt opLen, NONE, NONE)
                else ()
              val opChar = String.sub (s, opPos)
              val cigarOp =
                case opChar of
                  #"M" => Match opLen
                | #"I" => Ins opLen
                | #"D" => Del opLen
                | #"N" => RefSkip opLen
                | #"S" => SoftClip opLen
                | #"H" => HardClip opLen
                | #"P" => Pad opLen
                | #"=" => SeqMatch opLen
                | #"X" => SeqDiff opLen
                | _ =>
                    failBio (BioError.Format, "INVALID_CIGAR_OP",
                             "invalid CIGAR operator '" ^ Char.toString opChar ^ "'", NONE, NONE)
            in
              parseAt (opPos + 1, cigarOp :: acc)
            end
      in
        parseAt (0, [])
      end

  fun formatCigar (ops : cigar_op list) : string =
    case ops of
      [] => "*"
    | _ =>
        let
          val cb = CharBuf.new 32
          fun emit (len : int, ch : char) : unit =
            (CharBuf.pushString (cb, fmtInt len);
             CharBuf.pushChar (cb, ch))
          fun go [] = ()
            | go (cigarOp :: rest) =
                (case cigarOp of
                   Match n => emit (n, #"M")
                 | Ins n => emit (n, #"I")
                 | Del n => emit (n, #"D")
                 | RefSkip n => emit (n, #"N")
                 | SoftClip n => emit (n, #"S")
                 | HardClip n => emit (n, #"H")
                 | Pad n => emit (n, #"P")
                 | SeqMatch n => emit (n, #"=")
                 | SeqDiff n => emit (n, #"X");
                 go rest)
        in
          go ops;
          CharBuf.toString cb
        end

  fun cigarRefLength (ops : cigar_op list) : Int64.int =
    let
      fun addOp (cigarOp : cigar_op, acc : Int64.int) : Int64.int =
        let
          val n =
            case cigarOp of
              Match k => Int64.fromInt k
            | Del k => Int64.fromInt k
            | RefSkip k => Int64.fromInt k
            | SeqMatch k => Int64.fromInt k
            | SeqDiff k => Int64.fromInt k
            | _ => Int64.fromInt 0
        in
          Int64.+ (acc, n)
          handle Overflow =>
            failBio (BioError.Coordinate, "CIGAR_REF_OVERFLOW",
                     "CIGAR reference length overflows Int64", NONE, NONE)
        end
    in
      List.foldl addOp (Int64.fromInt 0) ops
    end

  fun cigarQueryLength (ops : cigar_op list) : int =
    let
      fun addOp (cigarOp : cigar_op, acc : Int64.int) : Int64.int =
        let
          val n =
            case cigarOp of
              Match k => Int64.fromInt k
            | Ins k => Int64.fromInt k
            | SoftClip k => Int64.fromInt k
            | SeqMatch k => Int64.fromInt k
            | SeqDiff k => Int64.fromInt k
            | _ => Int64.fromInt 0
          val next =
            Int64.+ (acc, n)
            handle Overflow =>
              failBio (BioError.LimitExceeded, "CIGAR_QUERY_OVERFLOW",
                       "CIGAR query length overflows Int64", NONE, NONE)
        in
          if Int64.> (next, hostMaxInt64) orelse Int64.> (next, vecMaxLen64) then
            failBio (BioError.LimitExceeded, "CIGAR_QUERY_LIMIT",
                     "CIGAR query length (" ^ fmtInt64 next ^ ") exceeds 31-bit/vector limit",
                     NONE, NONE)
          else
            next
        end
      val total = List.foldl addOp (Int64.fromInt 0) ops
    in
      Int64.toInt total
      handle Overflow =>
        failBio (BioError.LimitExceeded, "CIGAR_QUERY_LIMIT",
                 "CIGAR query length exceeds host Int.int", NONE, NONE)
    end

  fun recordRegion (hdr : header, item : record) : BioCoord.region option =
    if not (isMapped item) then NONE
    else
      case (#refId item, #pos item) of
        (SOME rid, SOME p) =>
          let
            val refs = #refSeqs hdr
          in
            if rid < 0 orelse rid >= Vector.length refs then NONE
            else
              let
                val chrom = #name (Vector.sub (refs, rid))
                val start0 = BioCoord.posToZero p
                val rlen = cigarRefLength (#cigar item)
                val stop0 =
                  Int64.+ (start0, rlen)
                  handle Overflow =>
                    failBio (BioError.Coordinate, "REGION_OVERFLOW",
                             "mapped record end coordinate overflows Int64", NONE, NONE)
                val sp = BioCoord.fromZeroHalfOpen {start = start0, stop = stop0}
                val strand = if isReverse item then BioCoord.Minus else BioCoord.Plus
              in
                SOME (BioCoord.makeRegion {chrom = chrom, span = sp, strand = strand})
              end
          end
      | _ => NONE

  fun findAux (item : record, tag : string) : aux_value option =
    let
      fun go [] = NONE
        | go ((k, v) :: rest) = if k = tag then SOME v else go rest
    in
      go (#aux item)
    end

  (* ---- Header Parsing & Formatting ---- *)

  val defaultReadConfig : read_config = {
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  val emptyHeader : header = {
    version = "1.6",
    sortOrder = SortUnknown,
    groupOrder = NONE,
    refSeqs = Vector.fromList [],
    readGroups = [],
    programs = [],
    comments = []
  }

  fun findRefId (hdr : header, name : string) : int option =
    let
      val refs = #refSeqs hdr
      val n = Vector.length refs
      fun go i =
        if i >= n then NONE
        else if #name (Vector.sub (refs, i)) = name then SOME i
        else go (i + 1)
    in
      go 0
    end

  fun parseHeaderTagField (field : string, lineNo : int) : string * string =
    let
      val n = String.size field
    in
      if n < 3 orelse String.sub (field, 2) <> #":" then
        failBio (BioError.Format, "INVALID_SAM_HEADER_TAG",
                 "expected TAG:VALUE in SAM header field '" ^ field ^ "'", SOME lineNo, NONE)
      else
        (String.substring (field, 0, 2), String.extract (field, 3, NONE))
    end

  fun parseSortOrder (s : string, mode : BioError.parse_mode, lineNo : int) : sort_order =
    case s of
      "unknown" => SortUnknown
    | "unsorted" => SortUnsorted
    | "queryname" => SortQueryname
    | "coordinate" => SortCoordinate
    | _ =>
        case mode of
          BioError.Lenient => SortUnknown
        | BioError.Strict =>
            failBio (BioError.Format, "INVALID_SAM_SORT_ORDER",
                     "invalid @HD SO sort order '" ^ s ^ "'", SOME lineNo, NONE)

  fun formatSortOrder (so : sort_order) : string =
    case so of
      SortUnknown => "unknown"
    | SortUnsorted => "unsorted"
    | SortQueryname => "queryname"
    | SortCoordinate => "coordinate"

  fun parseHeader (cfg : read_config) (text : string) : header =
    let
      val () = BioLimits.validate (#limits cfg)
      val () =
        case #maxHeaderBytes (#limits cfg) of
          NONE => ()
        | SOME cap =>
            if IntInf.> (IntInf.fromInt (String.size text), cap) then
              failBio (BioError.LimitExceeded, "HEADER_LIMIT_EXCEEDED",
                       "SAM header exceeds maxHeaderBytes (" ^ IntInf.toString cap ^ ")",
                       NONE, NONE)
            else ()
      val mode = #mode cfg
      val maxLineOpt = #maxLineBytes (#limits cfg)
      val lines = splitLinesCrlf text
      val versionRef = ref "1.6"
      val sortOrderRef = ref SortUnknown
      val groupOrderRef = ref (NONE : string option)
      val sawHdRef = ref false
      val refSeqsRev = ref ([] : ref_seq list)
      val seenRefNames = ref StringSet.empty
      val readGroupsRev = ref ([] : read_group list)
      val programsRev = ref ([] : program list)
      val commentsRev = ref ([] : string list)

      fun parseTags (fields : string list, lineNo : int) : (string * string) list =
        List.map (fn f => parseHeaderTagField (f, lineNo)) fields

      fun processLine (line : string, lineNo : int) : unit =
        let
          val () =
            case maxLineOpt of
              NONE => ()
            | SOME m =>
                if String.size line > m then
                  failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                           "SAM header line exceeds maxLineBytes (" ^ Int.toString m ^ ")",
                           SOME lineNo, NONE)
                else ()
        in
        if line = "" then
          case mode of
            BioError.Lenient => ()
          | BioError.Strict =>
              failBio (BioError.Format, "EMPTY_SAM_HEADER_LINE",
                       "empty line inside SAM header", SOME lineNo, NONE)
        else if String.size line < 3 orelse String.sub (line, 0) <> #"@" then
          failBio (BioError.Format, "INVALID_SAM_HEADER_LINE",
                   "SAM header line must start with '@'", SOME lineNo, NONE)
        else
          let
            val recType = String.substring (line, 0, 3)
          in
            if recType = "@CO" then
              if String.size line = 3 then
                commentsRev := "" :: !commentsRev
              else if String.sub (line, 3) = #"\t" then
                commentsRev := String.extract (line, 4, NONE) :: !commentsRev
              else
                failBio (BioError.Format, "INVALID_SAM_CO_LINE",
                         "expected tab after @CO in SAM header", SOME lineNo, NONE)
            else
              let
                val fields = splitChar (#"\t", line)
              in
                case fields of
                  "@HD" :: tagStrs =>
                    let
                      val () =
                        if !sawHdRef andalso mode = BioError.Strict then
                          failBio (BioError.Format, "DUPLICATE_SAM_HD",
                                   "duplicate @HD line in SAM header", SOME lineNo, NONE)
                        else if mode = BioError.Strict andalso
                                (not (null (!refSeqsRev)) orelse not (null (!readGroupsRev))
                                 orelse not (null (!programsRev)) orelse not (null (!commentsRev))) then
                          failBio (BioError.Format, "MISPLACED_SAM_HD",
                                   "@HD header line must appear first in SAM header", SOME lineNo, NONE)
                        else sawHdRef := true
                      val tags = parseTags (tagStrs, lineNo)
                      val sawVn = ref false
                      val () = List.app (fn (k, v) =>
                        if k = "VN" then
                          (if v = "" andalso mode = BioError.Strict then
                             failBio (BioError.Format, "EMPTY_SAM_VERSION",
                                      "empty @HD VN value", SOME lineNo, NONE)
                           else ();
                           sawVn := true;
                           versionRef := v)
                        else if k = "SO" then
                          sortOrderRef := parseSortOrder (v, mode, lineNo)
                        else if k = "GO" then
                          groupOrderRef := SOME v
                        else ()) tags
                      val () =
                        if not (!sawVn) andalso mode = BioError.Strict then
                          failBio (BioError.Format, "MISSING_SAM_VERSION",
                                   "@HD header line missing required VN tag", SOME lineNo, NONE)
                        else ()
                    in
                      ()
                    end
                | "@SQ" :: tagStrs =>
                    let
                      val tags = parseTags (tagStrs, lineNo)
                      val nameOpt = ref (NONE : string option)
                      val lenOpt = ref (NONE : Int64.int option)
                      val md5Opt = ref (NONE : string option)
                      val uriOpt = ref (NONE : string option)
                      val extraRev = ref ([] : (string * string) list)
                      val () = List.app (fn (k, v) =>
                        if k = "SN" then nameOpt := SOME v
                        else if k = "LN" then
                          let val ln = parseInt64 (v, "@SQ LN", SOME lineNo) in
                            if Int64.<= (ln, Int64.fromInt 0) andalso mode = BioError.Strict then
                              failBio (BioError.Format, "INVALID_SQ_LENGTH",
                                       "@SQ LN must be positive, got " ^ fmtInt64 ln,
                                       SOME lineNo, NONE)
                            else if Int64.< (ln, Int64.fromInt 0) then
                              failBio (BioError.Format, "INVALID_SQ_LENGTH",
                                       "@SQ LN must be non-negative, got " ^ fmtInt64 ln,
                                       SOME lineNo, NONE)
                            else lenOpt := SOME ln
                          end
                        else if k = "M5" then md5Opt := SOME v
                        else if k = "UR" then uriOpt := SOME v
                        else extraRev := (k, v) :: !extraRev) tags
                    in
                      case (!nameOpt, !lenOpt) of
                        (SOME sn, SOME ln) =>
                          let
                            val () =
                              if sn = "" then
                                failBio (BioError.Format, "EMPTY_SQ_NAME",
                                         "@SQ SN must not be empty", SOME lineNo, NONE)
                              else if StringSet.member (!seenRefNames, sn) andalso mode = BioError.Strict then
                                failBio (BioError.Format, "DUPLICATE_SQ_NAME",
                                         "duplicate @SQ SN '" ^ sn ^ "'", SOME lineNo, NONE)
                              else
                                seenRefNames := StringSet.add (!seenRefNames, sn)
                          in
                            refSeqsRev := {
                              name = sn,
                              length = ln,
                              md5 = !md5Opt,
                              uri = !uriOpt,
                              extra = List.rev (!extraRev)
                            } :: !refSeqsRev
                          end
                      | _ =>
                          failBio (BioError.Format, "MISSING_SQ_FIELDS",
                                   "@SQ line missing required SN or LN tag", SOME lineNo, NONE)
                    end
                | "@RG" :: tagStrs =>
                    let
                      val tags = parseTags (tagStrs, lineNo)
                      val idOpt = ref (NONE : string option)
                      val restRev = ref ([] : (string * string) list)
                      val () = List.app (fn (k, v) =>
                        if k = "ID" then idOpt := SOME v
                        else restRev := (k, v) :: !restRev) tags
                    in
                      case !idOpt of
                        SOME id =>
                          if id = "" then
                            failBio (BioError.Format, "EMPTY_RG_ID",
                                     "@RG ID must not be empty", SOME lineNo, NONE)
                          else
                            readGroupsRev := {id = id, tags = List.rev (!restRev)} :: !readGroupsRev
                      | NONE =>
                          failBio (BioError.Format, "MISSING_RG_ID",
                                   "@RG line missing required ID tag", SOME lineNo, NONE)
                    end
                | "@PG" :: tagStrs =>
                    let
                      val tags = parseTags (tagStrs, lineNo)
                      val idOpt = ref (NONE : string option)
                      val restRev = ref ([] : (string * string) list)
                      val () = List.app (fn (k, v) =>
                        if k = "ID" then idOpt := SOME v
                        else restRev := (k, v) :: !restRev) tags
                    in
                      case !idOpt of
                        SOME id =>
                          if id = "" then
                            failBio (BioError.Format, "EMPTY_PG_ID",
                                     "@PG ID must not be empty", SOME lineNo, NONE)
                          else
                            programsRev := {id = id, tags = List.rev (!restRev)} :: !programsRev
                      | NONE =>
                          failBio (BioError.Format, "MISSING_PG_ID",
                                   "@PG line missing required ID tag", SOME lineNo, NONE)
                    end
                | _ =>
                    failBio (BioError.Format, "UNKNOWN_SAM_HEADER_TYPE",
                             "unsupported SAM header record type '" ^ recType ^ "'", SOME lineNo, NONE)
              end
          end
        end

      fun loop ([], _) = ()
        | loop (l :: ls, ln) = (processLine (l, ln); loop (ls, ln + 1))

      val () = loop (lines, 1)
    in
      {version = !versionRef,
       sortOrder = !sortOrderRef,
       groupOrder = !groupOrderRef,
       refSeqs = Vector.fromList (List.rev (!refSeqsRev)),
       readGroups = List.rev (!readGroupsRev),
       programs = List.rev (!programsRev),
       comments = List.rev (!commentsRev)}
    end

  fun formatHeader (hdr : header) : string =
    let
      val cb = CharBuf.new 256
      val ver = if #version hdr = "" then "1.6" else #version hdr
      val () =
        (CharBuf.pushString (cb, "@HD\tVN:");
         CharBuf.pushString (cb, ver);
         if #sortOrder hdr <> SortUnknown then
           (CharBuf.pushString (cb, "\tSO:");
            CharBuf.pushString (cb, formatSortOrder (#sortOrder hdr)))
         else ();
         case #groupOrder hdr of
           SOME go =>
             (CharBuf.pushString (cb, "\tGO:");
              CharBuf.pushString (cb, go))
         | NONE => ();
         CharBuf.pushChar (cb, #"\n"))

      val refs = #refSeqs hdr
      val nRefs = Vector.length refs
      fun pushExtraTags [] = ()
        | pushExtraTags ((k, v) :: rest) =
            (CharBuf.pushChar (cb, #"\t");
             CharBuf.pushString (cb, k);
             CharBuf.pushChar (cb, #":");
             CharBuf.pushString (cb, v);
             pushExtraTags rest)

      fun pushSqs i =
        if i >= nRefs then ()
        else
          let val r = Vector.sub (refs, i) in
            CharBuf.pushString (cb, "@SQ\tSN:");
            CharBuf.pushString (cb, #name r);
            CharBuf.pushString (cb, "\tLN:");
            CharBuf.pushString (cb, fmtInt64 (#length r));
            (case #md5 r of
               SOME m => (CharBuf.pushString (cb, "\tM5:"); CharBuf.pushString (cb, m))
             | NONE => ());
            (case #uri r of
               SOME u => (CharBuf.pushString (cb, "\tUR:"); CharBuf.pushString (cb, u))
             | NONE => ());
            pushExtraTags (#extra r);
            CharBuf.pushChar (cb, #"\n");
            pushSqs (i + 1)
          end
      val () = pushSqs 0

      fun pushTagsSkippingId [] = ()
        | pushTagsSkippingId ((k, v) :: rest) =
            (if k = "ID" then ()
             else
               (CharBuf.pushChar (cb, #"\t");
                CharBuf.pushString (cb, k);
                CharBuf.pushChar (cb, #":");
                CharBuf.pushString (cb, v));
             pushTagsSkippingId rest)

      val () = List.app (fn (rg : read_group) =>
        (CharBuf.pushString (cb, "@RG\tID:");
         CharBuf.pushString (cb, #id rg);
         pushTagsSkippingId (#tags rg);
         CharBuf.pushChar (cb, #"\n"))) (#readGroups hdr)

      val () = List.app (fn (pg : program) =>
        (CharBuf.pushString (cb, "@PG\tID:");
         CharBuf.pushString (cb, #id pg);
         pushTagsSkippingId (#tags pg);
         CharBuf.pushChar (cb, #"\n"))) (#programs hdr)

      val () = List.app (fn c =>
        (CharBuf.pushString (cb, "@CO\t");
         CharBuf.pushString (cb, c);
         CharBuf.pushChar (cb, #"\n"))) (#comments hdr)
    in
      CharBuf.toString cb
    end

  (* ---- Auxiliary Tag Parsing & Formatting ---- *)

  val int32MinInf : IntInf.int = IntInf.fromLarge (Int32.toLarge (valOf Int32.minInt))
  val int32MaxInf : IntInf.int = IntInf.fromLarge (Int32.toLarge (valOf Int32.maxInt))
  val uint32MaxInf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)

  fun isValidTagName (tag : string) : bool =
    String.size tag = 2 andalso
    Ascii.isAlpha (String.sub (tag, 0)) andalso
    Ascii.isAlphaNum (String.sub (tag, 1))

  fun parseAuxArray (valStr : string, lineNo : int) : aux_array =
    if String.size valStr = 0 then
      failBio (BioError.Format, "EMPTY_AUX_ARRAY", "empty SAM B: array tag", SOME lineNo, NONE)
    else
      let
        val subType = String.sub (valStr, 0)
        val parts =
          if String.size valStr = 1 then []
          else if String.sub (valStr, 1) <> #"," then
            failBio (BioError.Format, "INVALID_AUX_ARRAY",
                     "expected comma after B:" ^ Char.toString subType, SOME lineNo, NONE)
          else
            splitChar (#",", String.extract (valStr, 2, NONE))
      in
        case subType of
          #"c" =>
            ArrI8 (Vector.fromList (List.map (fn x => parseIntRange (x, ~128, 127, "B:c", SOME lineNo)) parts))
        | #"C" =>
            ArrU8 (Word8Vector.fromList (List.map (fn x => Word8.fromInt (parseIntRange (x, 0, 255, "B:C", SOME lineNo))) parts))
        | #"s" =>
            ArrI16 (Vector.fromList (List.map (fn x => parseIntRange (x, ~32768, 32767, "B:s", SOME lineNo)) parts))
        | #"S" =>
            ArrU16 (Vector.fromList (List.map (fn x => parseIntRange (x, 0, 65535, "B:S", SOME lineNo)) parts))
        | #"i" =>
            ArrI32 (Vector.fromList (List.map (fn x =>
              let val v = parseSignedInf (x, "B:i", SOME lineNo) in
                if IntInf.< (v, int32MinInf) orelse IntInf.> (v, int32MaxInf) then
                  failBio (BioError.Format, "AUX_INT_OUT_OF_RANGE",
                           "B:i element outside 32-bit signed range: " ^ x, SOME lineNo, NONE)
                else Int32.fromLarge v
              end) parts))
        | #"I" =>
            ArrU32 (Vector.fromList (List.map (fn x =>
              let val v = parseSignedInf (x, "B:I", SOME lineNo) in
                if IntInf.< (v, IntInf.fromInt 0) orelse IntInf.> (v, uint32MaxInf) then
                  failBio (BioError.Format, "AUX_INT_OUT_OF_RANGE",
                           "B:I element outside 32-bit unsigned range: " ^ x, SOME lineNo, NONE)
                else Word32.fromLargeInt v
              end) parts))
        | #"f" =>
            ArrF32 (Vector.fromList (List.map (fn x => parseSamReal (x, "B:f", SOME lineNo)) parts))
        | _ =>
            failBio (BioError.Format, "INVALID_AUX_ARRAY_TYPE",
                     "unsupported B: array subtype '" ^ Char.toString subType ^ "'", SOME lineNo, NONE)
      end

  fun parseAuxField (field : string, mode : BioError.parse_mode, lineNo : int) : aux_tag =
    let
      val n = String.size field
    in
      if n < 5 orelse String.sub (field, 2) <> #":" orelse String.sub (field, 4) <> #":" then
        failBio (BioError.Format, "INVALID_SAM_AUX_TAG",
                 "expected TAG:TYPE:VALUE in SAM auxiliary field '" ^ field ^ "'", SOME lineNo, NONE)
      else
        let
          val tag = String.substring (field, 0, 2)
          val () =
            if mode = BioError.Strict andalso not (isValidTagName tag) then
              failBio (BioError.Format, "INVALID_SAM_AUX_NAME",
                       "invalid SAM auxiliary tag name '" ^ tag ^ "'", SOME lineNo, NONE)
            else ()
          val ty = String.sub (field, 3)
          val valStr = String.extract (field, 5, NONE)
          val value =
            case ty of
              #"A" =>
                if String.size valStr <> 1 then
                  failBio (BioError.Format, "INVALID_AUX_CHAR",
                           "SAM A: tag must have length 1, got '" ^ valStr ^ "'", SOME lineNo, NONE)
                else
                  let
                    val ch = String.sub (valStr, 0)
                    val ord = Char.ord ch
                  in
                    if ord < 33 orelse ord > 126 then
                      failBio (BioError.Format, "INVALID_AUX_CHAR",
                               "SAM A: tag char out of printable ASCII range", SOME lineNo, NONE)
                    else AuxChar ch
                  end
            | #"i" =>
                let val v = parseSignedInf (valStr, tag ^ ":i", SOME lineNo) in
                  if mode = BioError.Strict andalso
                     (IntInf.< (v, int32MinInf) orelse IntInf.> (v, uint32MaxInf)) then
                    failBio (BioError.Format, "AUX_INT_OUT_OF_RANGE",
                             "SAM i: tag value " ^ valStr ^ " outside [-2^31, 2^32-1]",
                             SOME lineNo, NONE)
                  else
                    AuxInt (Int64.fromLarge v
                            handle Overflow =>
                              failBio (BioError.Format, "AUX_INT_OVERFLOW",
                                       "SAM i: tag overflows Int64", SOME lineNo, NONE))
                end
            | #"f" => AuxFloat (parseSamReal (valStr, tag ^ ":f", SOME lineNo))
            | #"Z" =>
                (if mode = BioError.Strict then
                   let
                     val vn = String.size valStr
                     fun checkPrintable i =
                       if i >= vn then ()
                       else
                         let val c = Char.ord (String.sub (valStr, i)) in
                           if c < 32 orelse c > 126 then
                             failBio (BioError.Format, "INVALID_AUX_STRING",
                                      "SAM Z: tag contains non-printable character", SOME lineNo, NONE)
                           else checkPrintable (i + 1)
                         end
                   in
                     checkPrintable 0
                   end
                 else ();
                 AuxString valStr)
            | #"H" =>
                (case Hex.decode valStr of
                   SOME bv => AuxHex bv
                 | NONE =>
                     failBio (BioError.Format, "INVALID_AUX_HEX",
                              "malformed hexadecimal string in " ^ tag ^ ":H tag", SOME lineNo, NONE))
            | #"B" => AuxArray (parseAuxArray (valStr, lineNo))
            | _ =>
                failBio (BioError.Format, "INVALID_SAM_AUX_TYPE",
                         "unsupported SAM auxiliary tag type '" ^ Char.toString ty ^ "'",
                         SOME lineNo, NONE)
        in
          (tag, value)
        end
    end

  fun pushAuxTag (cb : CharBuf.t, (tag, value) : aux_tag) : unit =
    let
      fun pushVec (prefix : string, v : 'a vector, fmt : 'a -> string) : unit =
        let
          val n = Vector.length v
          fun go i =
            if i >= n then ()
            else
              (CharBuf.pushChar (cb, #",");
               CharBuf.pushString (cb, fmt (Vector.sub (v, i)));
               go (i + 1))
        in
          CharBuf.pushString (cb, prefix);
          go 0
        end
    in
      CharBuf.pushString (cb, tag);
      CharBuf.pushChar (cb, #":");
      case value of
        AuxChar ch =>
          (CharBuf.pushString (cb, "A:");
           CharBuf.pushChar (cb, ch))
      | AuxInt n =>
          (CharBuf.pushString (cb, "i:");
           CharBuf.pushString (cb, fmtInt64 n))
      | AuxFloat x =>
          (CharBuf.pushString (cb, "f:");
           CharBuf.pushString (cb, fmtReal x))
      | AuxString s =>
          (CharBuf.pushString (cb, "Z:");
           CharBuf.pushString (cb, s))
      | AuxHex bv =>
          (CharBuf.pushString (cb, "H:");
           CharBuf.pushString (cb, Hex.encodeUpper bv))
      | AuxArray arr =>
          (CharBuf.pushString (cb, "B:");
           case arr of
             ArrI8 v => pushVec ("c", v, fmtInt)
           | ArrU8 v =>
               let
                 val n = Word8Vector.length v
                 fun go i =
                   if i >= n then ()
                   else
                     (CharBuf.pushChar (cb, #",");
                      CharBuf.pushString (cb, fmtInt (Word8.toInt (Word8Vector.sub (v, i))));
                      go (i + 1))
               in
                 CharBuf.pushChar (cb, #"C");
                 go 0
               end
           | ArrI16 v => pushVec ("s", v, fmtInt)
           | ArrU16 v => pushVec ("S", v, fmtInt)
           | ArrI32 v => pushVec ("i", v, fmtInt32)
           | ArrU32 v => pushVec ("I", v, fmtWord32)
           | ArrF32 v => pushVec ("f", v, fmtReal))
    end

  (* ---- Streaming SAM Reader ---- *)

  fun buildRefMap (hdr : header) : int StringMap.map =
    let
      val refs = #refSeqs hdr
      val n = Vector.length refs
      fun go (i, m) =
        if i >= n then m
        else
          let val r = Vector.sub (refs, i) in
            go (i + 1, StringMap.insertIfAbsent (m, #name r, i))
          end
    in
      go (0, StringMap.empty)
    end

  fun openReader (cfg : read_config) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate (#limits cfg)
      val auto =
        BioBgzf.openAutoReader (#limits cfg) src
        handle exn => wrapExn exn
      val maxHdr = #maxHeaderBytes (#limits cfg)
      val hdrBuf = CharBuf.new 256
      val hdrBytes = ref (IntInf.fromInt 0)
      val lineNo = ref 0
      val pending = ref (NONE : string option)
      val eofRef = ref false
      fun readHdrLines () : unit =
        case (BioBgzf.autoReadLine auto
              handle exn => attachLine (!lineNo + 1) exn) of
          NONE => eofRef := true
        | SOME line =>
            let
              val ln = !lineNo + 1
              val () = lineNo := ln
            in
              if String.size line > 0 andalso String.sub (line, 0) = #"@" then
                let
                  val nextBytes = IntInf.+ (!hdrBytes, IntInf.fromInt (String.size line + 1))
                  val () =
                    case maxHdr of
                      NONE => ()
                    | SOME cap =>
                        if IntInf.> (nextBytes, cap) then
                          failBio (BioError.LimitExceeded, "HEADER_LIMIT_EXCEEDED",
                                   "SAM header exceeds maxHeaderBytes (" ^ IntInf.toString cap ^ ")",
                                   SOME ln, NONE)
                        else ()
                in
                  hdrBytes := nextBytes;
                  CharBuf.pushString (hdrBuf, line);
                  CharBuf.pushChar (hdrBuf, #"\n");
                  readHdrLines ()
                end
              else if line = "" andalso #mode cfg = BioError.Lenient then
                readHdrLines ()
              else
                pending := SOME line
            end
      val () = readHdrLines ()
      val hdr =
        if CharBuf.isEmpty hdrBuf then emptyHeader
        else parseHeader cfg (CharBuf.toString hdrBuf)
    in
      {cfg = cfg,
       hdr = hdr,
       refMap = buildRefMap hdr,
       auto = auto,
       pendingLine = pending,
       lineNo = lineNo,
       eof = eofRef,
       closed = ref false}
    end

  fun headerOf (r : reader) : header = #hdr r

  fun parseRecordLine (r : reader, line : string, lineNo : int) : record =
    let
      val lim = #limits (#cfg r)
      val mode = #mode (#cfg r)
      val () =
        case #maxRecordBytes lim of
          NONE => ()
        | SOME cap =>
            if IntInf.> (IntInf.fromInt (String.size line), cap) then
              failBio (BioError.LimitExceeded, "RECORD_LIMIT_EXCEEDED",
                       "SAM record line exceeds maxRecordBytes", SOME lineNo, NONE)
            else ()
      val fields = splitChar (#"\t", line)
    in
      case fields of
        qname :: flagStr :: rname :: posStr :: mapqStr :: cigarStr ::
        rnext :: pnextStr :: tlenStr :: seqStr :: qualStr :: auxFields =>
          let
            val () =
              if qname = "" then
                failBio (BioError.Format, "EMPTY_QNAME", "SAM QNAME must not be empty", SOME lineNo, NONE)
              else if mode = BioError.Strict then
                let
                  val qn = String.size qname
                  val () =
                    if qn > 254 then
                      failBio (BioError.Format, "QNAME_TOO_LONG",
                               "SAM QNAME exceeds 254 bytes", SOME lineNo, NONE)
                    else ()
                  fun checkQnameChar i =
                    if i >= qn then ()
                    else
                      let val code = Char.ord (String.sub (qname, i)) in
                        if code < 33 orelse code > 126 orelse code = 64 then
                          failBio (BioError.Format, "INVALID_QNAME_CHAR",
                                   "SAM QNAME contains invalid character", SOME lineNo, NONE)
                        else checkQnameChar (i + 1)
                      end
                in
                  checkQnameChar 0
                end
              else ()
            val flagInt = parseIntRange (flagStr, 0, 65535, "FLAG", SOME lineNo)
            val flag = Word16.fromInt flagInt
            val refId =
              if rname = "*" then NONE
              else
                case StringMap.find (#refMap r, rname) of
                  SOME rid => SOME rid
                | NONE =>
                    failBio (BioError.Format, "UNKNOWN_RNAME",
                             "reference name '" ^ rname ^ "' not found in @SQ header",
                             SOME lineNo, NONE)
            val pos =
              let val p = parseInt64 (posStr, "POS", SOME lineNo) in
                if p = Int64.fromInt 0 then NONE
                else SOME (BioCoord.posFromOne p)
              end
            val mapq =
              let val q = parseIntRange (mapqStr, 0, 255, "MAPQ", SOME lineNo) in
                if q = 255 then NONE else SOME q
              end
            val cigar = parseCigar cigarStr
            val mateRefId =
              if rnext = "*" then NONE
              else if rnext = "=" then
                (case (mode, refId) of
                   (BioError.Strict, NONE) =>
                     failBio (BioError.Format, "INVALID_RNEXT",
                              "SAM RNEXT '=' is invalid when RNAME is '*'", SOME lineNo, NONE)
                 | _ => refId)
              else
                case StringMap.find (#refMap r, rnext) of
                  SOME rid => SOME rid
                | NONE =>
                    failBio (BioError.Format, "UNKNOWN_RNEXT",
                             "mate reference name '" ^ rnext ^ "' not found in @SQ header",
                             SOME lineNo, NONE)
            val matePos =
              let val p = parseInt64 (pnextStr, "PNEXT", SOME lineNo) in
                if p = Int64.fromInt 0 then NONE
                else SOME (BioCoord.posFromOne p)
              end
            val tlen = parseInt64 (tlenStr, "TLEN", SOME lineNo)
            val () =
              case #maxSequenceBytes lim of
                NONE => ()
              | SOME cap =>
                  if seqStr <> "*" andalso IntInf.> (IntInf.fromInt (String.size seqStr), cap) then
                    failBio (BioError.LimitExceeded, "SEQUENCE_LIMIT_EXCEEDED",
                             "SAM SEQ exceeds maxSequenceBytes", SOME lineNo, NONE)
                  else ()
            val seq =
              if seqStr = "*" then NONE
              else SOME (BioSeq.fromString BioSeq.Dna seqStr)
            val qual =
              if qualStr = "*" then NONE
              else SOME (BioSeq.qualFromString BioSeq.Phred33 qualStr)
            val () =
              case (seq, qual) of
                (SOME s, SOME q) =>
                  if BioSeq.length s <> BioSeq.qualLength q then
                    failBio (BioError.Format, "SAM_SEQ_QUAL_MISMATCH",
                             "SAM SEQ length (" ^ fmtInt (BioSeq.length s) ^
                             ") <> QUAL length (" ^ fmtInt (BioSeq.qualLength q) ^ ")",
                             SOME lineNo, NONE)
                  else ()
              | (NONE, SOME _) =>
                  if mode = BioError.Strict then
                    failBio (BioError.Format, "SAM_QUAL_WITHOUT_SEQ",
                             "SAM QUAL must be '*' when SEQ is '*'", SOME lineNo, NONE)
                  else ()
              | _ => ()
            val () =
              case (mode, cigar, seq) of
                (BioError.Strict, _ :: _, SOME s) =>
                  let val qlen = cigarQueryLength cigar in
                    if qlen <> BioSeq.length s then
                      failBio (BioError.Format, "SAM_CIGAR_SEQ_MISMATCH",
                               "CIGAR query length (" ^ fmtInt qlen ^
                               ") <> SEQ length (" ^ fmtInt (BioSeq.length s) ^ ")",
                               SOME lineNo, NONE)
                    else ()
                  end
              | _ => ()
            fun parseAuxList ([], _, _, acc) = List.rev acc
              | parseAuxList (f :: fs, cnt, seenTags, acc) =
                  let
                    val nextCnt = cnt + 1
                    val () =
                      case #maxAuxTags lim of
                        NONE => ()
                      | SOME cap =>
                          if nextCnt > cap then
                            failBio (BioError.LimitExceeded, "AUX_TAG_LIMIT_EXCEEDED",
                                     "SAM auxiliary tag count exceeds maxAuxTags (" ^ fmtInt cap ^ ")",
                                     SOME lineNo, NONE)
                          else ()
                    val parsed as (tagName, _) = parseAuxField (f, mode, lineNo)
                    val () =
                      if mode = BioError.Strict andalso StringSet.member (seenTags, tagName) then
                        failBio (BioError.Format, "DUPLICATE_SAM_AUX_TAG",
                                 "duplicate SAM auxiliary tag '" ^ tagName ^ "'",
                                 SOME lineNo, NONE)
                      else ()
                  in
                    parseAuxList (fs, nextCnt, StringSet.add (seenTags, tagName), parsed :: acc)
                  end
            val aux = parseAuxList (auxFields, 0, StringSet.empty, [])
          in
            {qname = qname,
             flag = flag,
             refId = refId,
             pos = pos,
             mapq = mapq,
             cigar = cigar,
             mateRefId = mateRefId,
             matePos = matePos,
             tlen = tlen,
             seq = seq,
             qual = qual,
             aux = aux}
          end
      | _ =>
          failBio (BioError.Format, "INVALID_SAM_COLUMNS",
                   "expected at least 11 tab-separated SAM alignment fields",
                   SOME lineNo, NONE)
    end
    handle exn => attachLine lineNo exn

  fun nextRecord (r : reader) : record option =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "SAM reader is closed", NONE, NONE)
    else
      case !(#pendingLine r) of
        SOME line =>
          (#pendingLine r := NONE;
           SOME (parseRecordLine (r, line, !(#lineNo r))))
      | NONE =>
          if !(#eof r) then NONE
          else
            let
              fun loop () =
                case (BioBgzf.autoReadLine (#auto r)
                      handle exn => attachLine (!(#lineNo r) + 1) exn) of
                  NONE => (#eof r := true; NONE)
                | SOME line =>
                    let
                      val ln = !(#lineNo r) + 1
                      val () = #lineNo r := ln
                    in
                      if line = "" then
                        case #mode (#cfg r) of
                          BioError.Lenient => loop ()
                        | BioError.Strict =>
                            failBio (BioError.Format, "EMPTY_SAM_LINE",
                                     "unexpected empty line in SAM alignment body", SOME ln, NONE)
                      else
                        SOME (parseRecordLine (r, line, ln))
                    end
            in
              loop ()
            end

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       #pendingLine r := NONE;
       BioBgzf.autoClose (#auto r)
       handle exn => wrapExn exn)

  (* ---- Streaming SAM Writer ---- *)

  fun openWriter (hdr : header, sink : ByteSink.sink) : writer =
    (ByteSink.writeString (sink, formatHeader hdr);
     {hdr = hdr, sink = sink, closed = ref false})
    handle exn => wrapExn exn

  fun resolveRefName (hdr : header, rid : int) : string =
    let
      val refs = #refSeqs hdr
    in
      if rid < 0 orelse rid >= Vector.length refs then
        failBio (BioError.Coordinate, "INVALID_REF_ID",
                 "reference index " ^ fmtInt rid ^ " out of bounds for SAM header",
                 NONE, NONE)
      else
        #name (Vector.sub (refs, rid))
    end

  fun writeRecord (w : writer, item : record) : unit =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "SAM writer is closed", NONE, NONE)
    else
      let
        val hdr = #hdr w
        val () =
          let
            val qn = #qname item
            val qlen = String.size qn
            fun hasBad i =
              if i >= qlen then false
              else
                let val c = String.sub (qn, i) in
                  c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\000"
                  orelse hasBad (i + 1)
                end
          in
            if qlen = 0 orelse hasBad 0 then
              failBio (BioError.Format, "INVALID_QNAME",
                       "invalid SAM QNAME for writeRecord", NONE, NONE)
            else ()
          end
        val cb = CharBuf.new 128
        val rname =
          case #refId item of
            NONE => "*"
          | SOME rid => resolveRefName (hdr, rid)
        val posStr =
          case #pos item of
            NONE => "0"
          | SOME p => fmtInt64 (BioCoord.posToOne p)
        val mapqStr =
          case #mapq item of
            NONE => "255"
          | SOME q =>
              if q < 0 orelse q > 254 then
                failBio (BioError.Format, "INVALID_MAPQ",
                         "SAM MAPQ must be in 0..254, got " ^ fmtInt q, NONE, NONE)
              else fmtInt q
        val rnext =
          case (#refId item, #mateRefId item) of
            (_, NONE) => "*"
          | (SOME rid, SOME mrid) =>
              if rid = mrid then "=" else resolveRefName (hdr, mrid)
          | (NONE, SOME mrid) => resolveRefName (hdr, mrid)
        val pnextStr =
          case #matePos item of
            NONE => "0"
          | SOME p => fmtInt64 (BioCoord.posToOne p)
        val seqStr =
          case #seq item of
            NONE => "*"
          | SOME s => BioSeq.toString s
        val qualStr =
          case #qual item of
            NONE => "*"
          | SOME q => BioSeq.qualToString BioSeq.Phred33 q
      in
        CharBuf.pushString (cb, #qname item);
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, fmtInt (Word16.toInt (#flag item)));
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, rname);
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, posStr);
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, mapqStr);
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, formatCigar (#cigar item));
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, rnext);
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, pnextStr);
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, fmtInt64 (#tlen item));
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, seqStr);
        CharBuf.pushChar (cb, #"\t");
        CharBuf.pushString (cb, qualStr);
        List.app (fn tag => (CharBuf.pushChar (cb, #"\t"); pushAuxTag (cb, tag))) (#aux item);
        CharBuf.pushChar (cb, #"\n");
        ByteSink.writeString (#sink w, CharBuf.toString cb)
      end
      handle exn => wrapExn exn

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       (ByteSink.flush (#sink w);
        ByteSink.close (#sink w))
       handle exn => wrapExn exn)
end
