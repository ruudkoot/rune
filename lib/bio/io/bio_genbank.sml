(* Pure-SML GenBank (.gb/.gbk) and EMBL (.embl) flat-file reader/writer
   supporting the full INSDC Feature Table location grammar, qualifiers,
   bibliographic references, and GFF3/coordinate bridges. *)

(* Implements: BIO_GENBANK *)
structure BioGenBank :> BIO_GENBANK =
struct
  datatype format =
      GenBank
    | Embl

  datatype topology =
      Linear
    | Circular

  datatype endpoint =
      Exact of Int64.int
    | Before of Int64.int
    | After of Int64.int

  datatype location =
      Span of {
        accession : string option,
        start : endpoint,
        stop : endpoint,
        betweenBases : bool
      }
    | Complement of location
    | Join of location list
    | Order of location list

  type feature = {
    key : string,
    location : location,
    qualifiers : (string * string option) list
  }

  type reference = {
    number : int,
    span : string option,
    authors : string option,
    title : string option,
    journal : string option,
    pubmed : string option
  }

  type record = {
    locus : string,
    moleculeType : string,
    topology : topology,
    division : string,
    date : string option,
    definition : string,
    accession : string,
    version : string option,
    keywords : string list,
    organism : string option,
    taxonomy : string list,
    references : reference list,
    comments : string list,
    features : feature list,
    seq : BioSeq.seq
  }

  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  val defaultReadConfig : read_config = {
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  val zero64 : Int64.int = Int64.fromInt 0
  val one64 : Int64.int = Int64.fromInt 1

  (* ---- Error & Numeric Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string, lineOpt : int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = lineOpt,
      offset = NONE
    }

  fun failFormat (code : string, msg : string, lineOpt : int option) : 'a =
    failBio (BioError.Format, code, msg, lineOpt)

  fun failLimit (code : string, msg : string, lineOpt : int option) : 'a =
    failBio (BioError.LimitExceeded, code, msg, lineOpt)

  fun failCoord (code : string, msg : string, lineOpt : int option) : 'a =
    failBio (BioError.Coordinate, code, msg, lineOpt)

  fun attachLine (lineNo : int) (exn : exn) : 'a =
    case exn of
      BioError.BioError {kind, code, message, source, line = NONE, offset} =>
        BioError.fail {kind = kind, code = code, message = message, source = source, line = SOME lineNo, offset = offset}
    | BioError.BioError _ => raise exn
    | ByteBuf.CapacityExceeded => failLimit ("CAPACITY_EXCEEDED", "buffer capacity exceeded", SOME lineNo)
    | CharBuf.CapacityExceeded => failLimit ("LINE_LIMIT_EXCEEDED", "line buffer capacity exceeded", SOME lineNo)
    | Subscript => failFormat ("SUBSCRIPT", "out-of-bounds read while parsing GenBank/EMBL", SOME lineNo)
    | Overflow => failCoord ("OVERFLOW", "integer overflow while processing GenBank/EMBL", SOME lineNo)
    | Size => failLimit ("SIZE_EXCEEDED", "vector or string size limit exceeded", SOME lineNo)
    | _ => raise exn

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | ByteBuf.CapacityExceeded => failLimit ("CAPACITY_EXCEEDED", "buffer capacity exceeded", NONE)
    | CharBuf.CapacityExceeded => failLimit ("LINE_LIMIT_EXCEEDED", "line buffer capacity exceeded", NONE)
    | Subscript => failFormat ("SUBSCRIPT", "out-of-bounds read in GenBank/EMBL", NONE)
    | Overflow => failCoord ("OVERFLOW", "integer overflow in GenBank/EMBL", NONE)
    | Size => failLimit ("SIZE_EXCEEDED", "vector or string size limit exceeded", NONE)
    | _ => raise exn

  fun tildeToMinus (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun formatInt (n : int) : string = tildeToMinus (Int.toString n)
  fun formatInt64 (n : Int64.int) : string = tildeToMinus (Int64.toString n)

  val hostMaxInt : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt Word8Vector.maxLen

  val vecMaxLenInf : IntInf.int = IntInf.fromInt Word8Vector.maxLen

  fun checkSeqByteLimit (lim : BioLimits.limits, totalBytes : IntInf.int, lineOpt : int option) : unit =
    let
      val () =
        case #maxSequenceBytes lim of
          NONE => ()
        | SOME cap =>
            if IntInf.> (totalBytes, cap) then
              failLimit ("SEQUENCE_LIMIT_EXCEEDED",
                         "sequence length (" ^ IntInf.toString totalBytes ^
                         ") exceeds maxSequenceBytes (" ^ IntInf.toString cap ^ ")",
                         lineOpt)
            else ()
      val () =
        if IntInf.> (totalBytes, hostMaxInt) orelse IntInf.> (totalBytes, vecMaxLenInf) then
          failLimit ("SEQUENCE_HOST_LIMIT_EXCEEDED",
                     "sequence length exceeds vector capacity",
                     lineOpt)
        else ()
    in
      ()
    end

  (* ---- INSDC Feature Table Location Grammar ---- *)

  fun endpointValue (Exact v) = v
    | endpointValue (Before v) = v
    | endpointValue (After v) = v

  fun parseLocationWithLimits (lim : BioLimits.limits, raw : string) : location =
    let
      val n = String.size raw
      val maxDepthOpt = #maxTreeDepth lim

      fun skipWs (i : int) : int =
        if i < n andalso Ascii.isSpace (String.sub (raw, i)) then skipWs (i + 1) else i

      fun checkDepth (depth : int) : unit =
        case maxDepthOpt of
          NONE => ()
        | SOME maxD =>
            if depth > maxD then
              failLimit ("LOCATION_DEPTH_EXCEEDED",
                         "INSDC location nesting depth (" ^ Int.toString depth ^
                         ") exceeds maxTreeDepth (" ^ Int.toString maxD ^ ")",
                         NONE)
            else ()

      fun parseDigits64 (i : int) : Int64.int * int =
        let
          fun findEnd j =
            if j < n andalso Ascii.isDigit (String.sub (raw, j)) then findEnd (j + 1) else j
          val e = findEnd i
        in
          if e = i then
            failFormat ("INVALID_LOCATION_NUMBER",
                        "expected 1-based base coordinate in location '" ^ raw ^ "'",
                        NONE)
          else
            let
              val ds = String.substring (raw, i, e - i)
              val v =
                (case Int64.fromString ds of
                   SOME x => x
                 | NONE => failFormat ("INVALID_LOCATION_NUMBER", "invalid coordinate '" ^ ds ^ "'", NONE))
                handle Overflow => failCoord ("COORD_OVERFLOW", "coordinate overflows Int64: '" ^ ds ^ "'", NONE)
            in
              if Int64.< (v, one64) then
                failCoord ("INVALID_ONE_BASED_POS",
                           "INSDC location coordinate must be >= 1, got " ^ Int64.toString v,
                           NONE)
              else (v, e)
            end
        end

      fun parseEndpoint (isStart : bool, i0 : int) : endpoint * int =
        let
          val i = skipWs i0
        in
          if i >= n then
            failFormat ("TRUNCATED_LOCATION", "unexpected end of location '" ^ raw ^ "'", NONE)
          else
            let val c = String.sub (raw, i) in
              if c = #"<" then
                let val (v, j) = parseDigits64 (i + 1)
                    val z = if isStart then Int64.- (v, one64) else v
                in (Before z, j) end
              else if c = #">" then
                let val (v, j) = parseDigits64 (i + 1)
                    val z = if isStart then Int64.- (v, one64) else v
                in (After z, j) end
              else
                let val (v, j) = parseDigits64 i
                    val z = if isStart then Int64.- (v, one64) else v
                in (Exact z, j) end
            end
        end

      fun mapEndpointToEnd (ep : endpoint) : endpoint =
        case ep of
          Exact v => Exact (Int64.+ (v, one64))
        | Before v => Before (Int64.+ (v, one64))
        | After v => After (Int64.+ (v, one64))

      fun attachAccession (acc : string, loc : location) : location =
        case loc of
          Span {accession = NONE, start, stop, betweenBases} =>
            Span {accession = SOME acc, start = start, stop = stop, betweenBases = betweenBases}
        | Span {accession = SOME innerAcc, ...} =>
            failFormat ("NESTED_ACCESSION",
                        "nested remote accession '" ^ acc ^ ":" ^ innerAcc ^ "' in '" ^ raw ^ "'",
                        NONE)
        | Complement inner => Complement (attachAccession (acc, inner))
        | Join xs => Join (List.map (fn l => attachAccession (acc, l)) xs)
        | Order xs => Order (List.map (fn l => attachAccession (acc, l)) xs)

      fun isAccChar (c : char) : bool =
        Ascii.isAlphaNum c orelse c = #"_" orelse c = #"." orelse c = #"-"

      fun isIdentChar (c : char) : bool =
        Ascii.isAlpha c orelse c = #"_" orelse c = #"-"

      fun parseExpr (depth : int, i0 : int) : location * int =
        let
          val () = checkDepth depth
          val i = skipWs i0
        in
          if i >= n then
            failFormat ("TRUNCATED_LOCATION", "unexpected end of location '" ^ raw ^ "'", NONE)
          else
            let
              (* Check for remote accession prefix `acc:rest` *)
              fun findColonBeforeDelim j =
                if j >= n then NONE
                else
                  let val c = String.sub (raw, j) in
                    if c = #":" then SOME j
                    else if isAccChar c then findColonBeforeDelim (j + 1)
                    else NONE
                  end
            in
              case findColonBeforeDelim i of
                SOME colonIdx =>
                  let
                    val acc = String.substring (raw, i, colonIdx - i)
                    val () =
                      if acc = "" then
                        failFormat ("EMPTY_ACCESSION", "empty remote accession before ':' in '" ^ raw ^ "'", NONE)
                      else ()
                    val (inner, nextIdx) = parseExpr (depth + 1, colonIdx + 1)
                  in
                    (attachAccession (acc, inner), nextIdx)
                  end
              | NONE =>
                  let val c = String.sub (raw, i) in
                    if isIdentChar c then
                      let
                        fun findIdentEnd j =
                          if j < n andalso (Ascii.isAlphaNum (String.sub (raw, j)) orelse String.sub (raw, j) = #"_" orelse String.sub (raw, j) = #"-") then
                            findIdentEnd (j + 1)
                          else j
                        val e = findIdentEnd i
                        val opName = Ascii.toLower (String.substring (raw, i, e - i))
                        val j0 = skipWs e
                        val () =
                          if j0 >= n orelse String.sub (raw, j0) <> #"(" then
                            failFormat ("EXPECTED_LPAREN",
                                        "expected '(' after location operator '" ^ opName ^ "' in '" ^ raw ^ "'",
                                        NONE)
                          else ()
                        fun parseArgList (k : int, acc : location list) : location list * int =
                          let
                            val (arg, k1) = parseExpr (depth + 1, k)
                            val k2 = skipWs k1
                          in
                            if k2 >= n then
                              failFormat ("UNTERMINATED_LOCATION_OP",
                                          "missing ')' for '" ^ opName ^ "' in '" ^ raw ^ "'",
                                          NONE)
                            else if String.sub (raw, k2) = #"," then
                              parseArgList (k2 + 1, arg :: acc)
                            else if String.sub (raw, k2) = #")" then
                              (List.rev (arg :: acc), k2 + 1)
                            else
                              failFormat ("EXPECTED_COMMA_OR_RPAREN",
                                          "expected ',' or ')' in '" ^ opName ^ "' in '" ^ raw ^ "'",
                                          NONE)
                          end
                        val (args, afterParen) = parseArgList (j0 + 1, [])
                      in
                        case opName of
                          "complement" =>
                            (case args of
                               [single] => (Complement single, afterParen)
                             | _ => failFormat ("INVALID_COMPLEMENT_ARITY",
                                                "complement(...) expects exactly 1 argument", NONE))
                        | "join" => (Join args, afterParen)
                        | "order" => (Order args, afterParen)
                        | _ => failFormat ("UNKNOWN_LOCATION_OP",
                                           "unsupported INSDC location operator '" ^ opName ^ "'", NONE)
                      end
                    else
                      let
                        val (epStart, j1) = parseEndpoint (true, i)
                        val j2 = skipWs j1
                      in
                        if j2 + 1 < n andalso String.sub (raw, j2) = #"." andalso String.sub (raw, j2 + 1) = #"." then
                          let
                            val (epStop, j3) = parseEndpoint (false, j2 + 2)
                            val sVal = endpointValue epStart
                            val eVal = endpointValue epStop
                            val () =
                              if Int64.< (eVal, Int64.+ (sVal, one64)) then
                                failCoord ("INVERTED_LOCATION_SPAN",
                                           "INSDC span stop < start in '" ^ raw ^ "'", NONE)
                              else ()
                          in
                            (Span {accession = NONE, start = epStart, stop = epStop, betweenBases = false}, j3)
                          end
                        else if j2 < n andalso String.sub (raw, j2) = #"^" then
                          let
                            val (epStop, j3) = parseEndpoint (false, j2 + 1)
                          in
                            (Span {accession = NONE, start = epStart, stop = epStop, betweenBases = true}, j3)
                          end
                        else
                          (Span {accession = NONE, start = epStart, stop = mapEndpointToEnd epStart, betweenBases = false}, j2)
                      end
                  end
            end
        end

      val trimmed = Ascii.trim raw
    in
      if trimmed = "" then
        failFormat ("EMPTY_LOCATION", "empty INSDC location string", NONE)
      else
        let
          val (loc, endIdx) = parseExpr (1, 0)
          val rem = skipWs endIdx
        in
          if rem < n then
            failFormat ("TRAILING_LOCATION_TEXT",
                        "unexpected trailing text in location '" ^ raw ^ "' at offset " ^ Int.toString rem,
                        NONE)
          else loc
        end
    end

  fun parseLocation (s : string) : location =
    parseLocationWithLimits (BioLimits.defaultLimits, s)
    handle exn => wrapExn exn

  fun formatEndpoint (isStart : bool, ep : endpoint) : string =
    let
      fun fmtVal v =
        if isStart then formatInt64 (Int64.+ (v, one64))
        else formatInt64 v
    in
      case ep of
        Exact v => fmtVal v
      | Before v => "<" ^ fmtVal v
      | After v => ">" ^ fmtVal v
    end

  fun formatLocation (loc : location) : string =
    case loc of
      Span {accession, start, stop, betweenBases} =>
        let
          val prefix = case accession of NONE => "" | SOME a => a ^ ":"
        in
          if betweenBases then
            prefix ^ formatEndpoint (true, start) ^ "^" ^ formatEndpoint (false, stop)
          else
            case (start, stop) of
              (Exact s, Exact e) =>
                if e = Int64.+ (s, one64) then prefix ^ formatInt64 e
                else prefix ^ formatEndpoint (true, start) ^ ".." ^ formatEndpoint (false, stop)
            | _ => prefix ^ formatEndpoint (true, start) ^ ".." ^ formatEndpoint (false, stop)
        end
    | Complement inner => "complement(" ^ formatLocation inner ^ ")"
    | Join xs => "join(" ^ String.concatWith "," (List.map formatLocation xs) ^ ")"
    | Order xs => "order(" ^ String.concatWith "," (List.map formatLocation xs) ^ ")"

  fun flipStrand (BioCoord.Plus) = BioCoord.Minus
    | flipStrand (BioCoord.Minus) = BioCoord.Plus
    | flipStrand (BioCoord.Unstranded) = BioCoord.Unstranded

  fun locationSpans (loc : location) : (BioCoord.span * BioCoord.strand) list =
    case loc of
      Span {accession = SOME _, ...} => []
    | Span {accession = NONE, start, stop, betweenBases} =>
        if betweenBases then
          let
            val p = Int64.+ (endpointValue start, one64)
          in
            [(BioCoord.pointZero p, BioCoord.Plus)]
          end
        else
          let
            val s = endpointValue start
            val e = endpointValue stop
          in
            [(BioCoord.fromZeroHalfOpen {start = s, stop = e}, BioCoord.Plus)]
          end
    | Complement inner =>
        List.rev (List.map (fn (sp, st) => (sp, flipStrand st)) (locationSpans inner))
    | Join xs => List.concat (List.map locationSpans xs)
    | Order xs => List.concat (List.map locationSpans xs)

  fun extractFeatureSeq (entry : record, feat : feature) : BioSeq.seq =
    let
      val seq = #seq entry
      val alpha = BioSeq.alphabetOf seq
      val seqLen = Int64.fromInt (BioSeq.length seq)
      fun eval (loc : location) : BioSeq.seq =
        case loc of
          Span {accession = SOME acc, ...} =>
            failBio (BioError.ReferenceMismatch, "REMOTE_ACCESSION",
                     "cannot extract sequence for remote accession '" ^ acc ^ "'", NONE)
        | Span {accession = NONE, start, stop, betweenBases} =>
            if betweenBases then BioSeq.slice (seq, 0, 0)
            else
              let
                val s64 = endpointValue start
                val e64 = endpointValue stop
                val () =
                  if Int64.< (s64, zero64) orelse Int64.< (e64, s64) orelse Int64.> (e64, seqLen) then
                    failCoord ("FEATURE_OUT_OF_BOUNDS",
                               "feature span [" ^ Int64.toString s64 ^ ", " ^ Int64.toString e64 ^
                               ") exceeds sequence length " ^ Int64.toString seqLen,
                               NONE)
                  else ()
                val s = Int64.toInt s64
                val len = Int64.toInt (Int64.- (e64, s64))
              in
                BioSeq.slice (seq, s, len)
              end
        | Complement inner => BioSeq.reverseComplement (eval inner)
        | Join xs => BioSeq.concat (alpha, List.map eval xs)
        | Order xs => BioSeq.concat (alpha, List.map eval xs)
    in
      eval (#location feat)
    end
    handle exn => wrapExn exn

  (* ---- Shared Line & Text Helpers ---- *)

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

  fun splitWhitespace (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i = if i < n andalso Ascii.isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun findWs i = if i < n andalso not (Ascii.isSpace (String.sub (s, i))) then findWs (i + 1) else i
      fun loop (i : int, acc : string list) =
        let val st = skipWs i in
          if st >= n then List.rev acc
          else
            let val en = findWs st in
              loop (en, String.substring (s, st, en - st) :: acc)
            end
        end
    in
      loop (0, [])
    end

  fun splitSemicolons (s : string) : string list =
    let
      val n = String.size s
      fun loop (start : int, i : int, acc : string list) =
        if i >= n then
          List.rev (String.substring (s, start, n - start) :: acc)
        else if String.sub (s, i) = #";" then
          loop (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else
          loop (start, i + 1, acc)
    in
      loop (0, 0, [])
    end

  fun stripTrailingDot (s : string) : string =
    let
      val t = Ascii.trim s
      val n = String.size t
    in
      if n > 0 andalso String.sub (t, n - 1) = #"." then
        Ascii.trimRight (String.substring (t, 0, n - 1))
      else t
    end

  fun parseSemiList (s : string) : string list =
    let
      val t = stripTrailingDot s
    in
      if t = "" orelse t = "." then []
      else
        List.filter (fn x => x <> "") (List.map Ascii.trim (splitSemicolons t))
    end

  fun isAllDigits (s : string) : bool =
    let
      val n = String.size s
      fun go i = if i >= n then true else Ascii.isDigit (String.sub (s, i)) andalso go (i + 1)
    in
      n > 0 andalso go 0
    end

  fun inferAlphabet (molType : string, rawSeq : string) : BioSeq.alphabet =
    let
      val m = Ascii.toLower molType
    in
      if String.isSubstring "protein" m orelse m = "prt" orelse m = "aa" then
        BioSeq.Protein
      else
        let
          val hasU = CharVector.exists (fn c => c = #"u" orelse c = #"U") rawSeq
          val hasT = CharVector.exists (fn c => c = #"t" orelse c = #"T") rawSeq
        in
          if hasU andalso not hasT then BioSeq.Rna else BioSeq.Dna
        end
    end

  fun buildSeq (lim : BioLimits.limits, molType : string, rawSeq : string, lineNo : int) : BioSeq.seq =
    let
      val alpha = inferAlphabet (molType, rawSeq)
      val () = checkSeqByteLimit (lim, IntInf.fromInt (String.size rawSeq), SOME lineNo)
    in
      BioSeq.fromString alpha rawSeq
      handle exn => attachLine lineNo exn
    end

  fun stripSeqNonBases (buf : CharBuf.t, lim : BioLimits.limits, s : string, lineNo : int) : unit =
    let
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i) in
            if Ascii.isSpace c orelse Ascii.isDigit c then loop (i + 1)
            else
              (CharBuf.pushChar (buf, c);
               checkSeqByteLimit (lim, IntInf.fromInt (CharBuf.length buf), SOME lineNo);
               loop (i + 1))
          end
    in
      loop 0
    end

  (* ---- Shared INSDC Feature Table Parser ---- *)

  (* Each feature line passed in is already stripped of any EMBL "FT" prefix,
     so key starts at index 5 (or first non-space < 21) and location/qualifiers at col >= 21. *)
  fun parseFeatureBlock (mode : BioError.parse_mode, lim : BioLimits.limits, featLines : (int * string) list) : feature list =
    let
      (* Group raw feature lines into individual feature text chunks *)
      fun isNewFeatureLine (s : string) : bool =
        let val n = String.size s in
          n > 5 andalso not (Ascii.isSpace (String.sub (s, 5)))
        end

      fun splitKeyRest (s : string, lineNo : int) : string * string =
        let
          val n = String.size s
          val kEnd =
            let
              fun findSpace i =
                if i >= n orelse Ascii.isSpace (String.sub (s, i)) then i
                else findSpace (i + 1)
            in
              findSpace 5
            end
          val key = Ascii.trim (String.substring (s, 5, kEnd - 5))
          val () =
            if key = "" then failFormat ("EMPTY_FEATURE_KEY", "empty INSDC feature key", SOME lineNo)
            else ()
          val rest =
            if n <= kEnd then ""
            else Ascii.trim (String.extract (s, kEnd, NONE))
        in
          (key, rest)
        end

      fun extractQualCont (s : string) : string =
        Ascii.trim s

      (* Parse list of (lineNo, text) belonging to a single feature into `feature` *)
      fun parseOneFeature (key : string, firstLoc : string, firstLineNo : int,
                           conts : (int * string) list) : feature =
        let
          val locBuf = CharBuf.new 64
          val () = CharBuf.pushString (locBuf, firstLoc)
          val qualsRev = ref ([] : (string * string option) list)

          (* Qualifier accumulation state *)
          val inQual = ref false
          val curQualKey = ref ""
          val curQualVal = CharBuf.new 64
          val curQualQuoted = ref false
          val curQualHasVal = ref false

          fun finishQual () =
            if not (!inQual) then ()
            else
              let
                val vOpt =
                  if !curQualHasVal then SOME (CharBuf.toString curQualVal)
                  else NONE
              in
                qualsRev := (!curQualKey, vOpt) :: !qualsRev;
                inQual := false;
                CharBuf.clear curQualVal
              end

          (* Process a quoted segment starting after opening quote; returns true if closing quote found *)
          fun consumeQuotedSegment (txt : string, startIdx : int, isTranslation : bool,
                                    needSpace : bool, lineNo : int) : bool =
            let
              val tn = String.size txt
              val startsWithClosingQuote =
                startIdx < tn andalso String.sub (txt, startIdx) = #"\""
                andalso not (startIdx + 1 < tn andalso String.sub (txt, startIdx + 1) = #"\"")
              val () =
                if needSpace andalso not isTranslation andalso not startsWithClosingQuote
                   andalso CharBuf.length curQualVal > 0 andalso startIdx < tn then
                  CharBuf.pushChar (curQualVal, #" ")
                else ()
              fun go i =
                if i >= tn then false
                else
                  let val c = String.sub (txt, i) in
                    if c = #"\"" then
                      if i + 1 < tn andalso String.sub (txt, i + 1) = #"\"" then
                        (CharBuf.pushChar (curQualVal, #"\""); go (i + 2))
                      else
                        let
                          val rem = Ascii.trim (String.extract (txt, i + 1, NONE))
                        in
                          if mode = BioError.Strict andalso rem <> "" then
                            failFormat ("TRAILING_QUALIFIER_TEXT",
                                        "unexpected trailing text after closing quote in qualifier /" ^ !curQualKey,
                                        SOME lineNo)
                          else true
                        end
                    else
                      (CharBuf.pushChar (curQualVal, c); go (i + 1))
                  end
            in
              go startIdx
            end

          fun processCont ((ln, rawLine) : int * string) : unit =
            let
              val t = extractQualCont rawLine
            in
              if !inQual andalso !curQualQuoted then
                let
                  val isTrans = (Ascii.toLower (!curQualKey) = "translation")
                  val closed = consumeQuotedSegment (t, 0, isTrans, true, ln)
                in
                  if closed then curQualQuoted := false else ()
                end
              else if String.size t > 0 andalso String.sub (t, 0) = #"/" then
                let
                  val () = finishQual ()
                  val body = String.extract (t, 1, NONE)
                  val bn = String.size body
                  fun findEq i =
                    if i >= bn then NONE
                    else if String.sub (body, i) = #"=" then SOME i
                    else findEq (i + 1)
                in
                  case findEq 0 of
                    NONE =>
                      let val qk = Ascii.trim body in
                        if qk = "" then failFormat ("EMPTY_QUALIFIER", "empty feature qualifier", SOME ln)
                        else
                          (inQual := true;
                           curQualKey := qk;
                           curQualHasVal := false;
                           curQualQuoted := false;
                           CharBuf.clear curQualVal)
                      end
                  | SOME eqIdx =>
                      let
                        val qk = Ascii.trim (String.substring (body, 0, eqIdx))
                        val qv = Ascii.trimLeft (String.extract (body, eqIdx + 1, NONE))
                        val () =
                          if qk = "" then failFormat ("EMPTY_QUALIFIER", "empty feature qualifier key", SOME ln)
                          else ()
                      in
                        inQual := true;
                        curQualKey := qk;
                        curQualHasVal := true;
                        CharBuf.clear curQualVal;
                        if String.size qv > 0 andalso String.sub (qv, 0) = #"\"" then
                          let
                            val isTrans = (Ascii.toLower qk = "translation")
                            val closed = consumeQuotedSegment (qv, 1, isTrans, false, ln)
                          in
                            curQualQuoted := not closed
                          end
                        else
                          (CharBuf.pushString (curQualVal, qv);
                           curQualQuoted := false)
                      end
                end
              else if not (!inQual) then
                CharBuf.pushString (locBuf, t)
              else
                let val isTrans = (Ascii.toLower (!curQualKey) = "translation") in
                  if not isTrans andalso CharBuf.length curQualVal > 0 andalso t <> "" then
                    CharBuf.pushChar (curQualVal, #" ")
                  else ();
                  CharBuf.pushString (curQualVal, t)
                end
            end

          val () = List.app processCont conts
          val () =
            if !inQual andalso !curQualQuoted then
              failFormat ("UNTERMINATED_QUALIFIER",
                          "unterminated quoted qualifier /" ^ !curQualKey,
                          SOME firstLineNo)
            else ()
          val () = finishQual ()
          val loc =
            parseLocationWithLimits (lim, CharBuf.toString locBuf)
            handle exn => attachLine firstLineNo exn
        in
          {key = key, location = loc, qualifiers = List.rev (!qualsRev)}
        end

      fun groupLines ([], curOpt, acc) =
            (case curOpt of
               NONE => List.rev acc
             | SOME (k, fl, ln, contsRev) =>
                 List.rev (parseOneFeature (k, fl, ln, List.rev contsRev) :: acc))
        | groupLines ((ln, line) :: rest, curOpt, acc) =
            if Ascii.trim line = "" then groupLines (rest, curOpt, acc)
            else if isNewFeatureLine line then
              let
                val acc' =
                  case curOpt of
                    NONE => acc
                  | SOME (k, fl, ln0, contsRev) =>
                      parseOneFeature (k, fl, ln0, List.rev contsRev) :: acc
                val (k, fl) = splitKeyRest (line, ln)
              in
                groupLines (rest, SOME (k, fl, ln, []), acc')
              end
            else
              case curOpt of
                NONE =>
                  failFormat ("ORPHAN_FEATURE_CONTINUATION",
                              "feature continuation line before any feature key",
                              SOME ln)
              | SOME (k, fl, ln0, contsRev) =>
                  groupLines (rest, SOME (k, fl, ln0, (ln, line) :: contsRev), acc)
    in
      groupLines (featLines, NONE, [])
    end

  (* ---- GenBank Parser ---- *)

  fun parseLocusLine (line : string, lineNo : int)
      : {locus : string, declaredLen : IntInf.int option, molType : string, topo : topology,
         divCode : string, date : string option} =
    let
      val toks = splitWhitespace (String.extract (line, 5, NONE))
    in
      case toks of
        [] => failFormat ("MALFORMED_LOCUS", "LOCUS line missing locus name", SOME lineNo)
      | locus :: rest =>
          let
            (* Capture optional length + bp/aa/rc *)
            val (declaredLen, rest1) =
              case rest of
                lenTok :: unitTok :: r =>
                  if isAllDigits lenTok
                     andalso (unitTok = "bp" orelse unitTok = "aa" orelse unitTok = "rc") then
                    (IntInf.fromString lenTok, r)
                  else if isAllDigits lenTok then
                    (IntInf.fromString lenTok, unitTok :: r)
                  else (NONE, rest)
              | [lenTok] =>
                  if isAllDigits lenTok then (IntInf.fromString lenTok, [])
                  else (NONE, rest)
              | _ => (NONE, rest)

            fun isDateTok (t : string) : bool =
              String.size t >= 9 andalso CharVector.exists (fn c => c = #"-") t
              andalso Ascii.isDigit (String.sub (t, 0))

            fun isTopoTok (t : string) : topology option =
              let val lc = Ascii.toLower t in
                if lc = "linear" then SOME Linear
                else if lc = "circular" then SOME Circular
                else NONE
              end

            val revRest = List.rev rest1
            val (dateOpt, revNoDate) =
              case revRest of
                d :: r => if isDateTok d then (SOME d, r) else (NONE, revRest)
              | [] => (NONE, [])
            val rem = List.rev revNoDate

            fun scanTokens ([], molOpt, topoOpt, divOpt) =
                  (case molOpt of SOME m => m | NONE => "DNA",
                   case topoOpt of SOME t => t | NONE => Linear,
                   case divOpt of SOME d => d | NONE => "UNA")
              | scanTokens (t :: ts, molOpt, topoOpt, divOpt) =
                  case isTopoTok t of
                    SOME tp => scanTokens (ts, molOpt, SOME tp, divOpt)
                  | NONE =>
                      if not (Option.isSome molOpt) then
                        scanTokens (ts, SOME t, topoOpt, divOpt)
                      else if String.size t = 3 andalso not (Option.isSome divOpt) then
                        scanTokens (ts, molOpt, topoOpt, SOME t)
                      else
                        scanTokens (ts, molOpt, topoOpt, divOpt)

            val (molType, topo, divCode) = scanTokens (rem, NONE, NONE, NONE)
          in
            {locus = locus, declaredLen = declaredLen, molType = molType, topo = topo,
             divCode = divCode, date = dateOpt}
          end
    end

  fun parseAsciiPosInt (s : string, code : string, label : string, lineNo : int) : int =
    if not (isAllDigits s) then
      failFormat (code, "invalid " ^ label ^ ": '" ^ s ^ "'", SOME lineNo)
    else
      (case Int.fromString s of
         SOME k => k
       | NONE => failFormat (code, "invalid " ^ label ^ ": '" ^ s ^ "'", SOME lineNo))
      handle Overflow =>
        failFormat (code, label ^ " overflows int: '" ^ s ^ "'", SOME lineNo)

  fun parseGenBankRecord (cfg : read_config, lines : (int * string) list) : record =
    let
      val lim = #limits cfg
      val locus = ref ""
      val declaredLen = ref (NONE : IntInf.int option)
      val sawOrigin = ref false
      val molType = ref "DNA"
      val topology = ref Linear
      val division = ref "UNA"
      val date = ref (NONE : string option)
      val defBuf = CharBuf.new 64
      val accession = ref ""
      val version = ref (NONE : string option)
      val kwBuf = CharBuf.new 32
      val organism = ref (NONE : string option)
      val taxBuf = CharBuf.new 64
      val refsRev = ref ([] : reference list)
      val commentsRev = ref ([] : string list)
      val featLinesRev = ref ([] : (int * string) list)
      val seqBuf = CharBuf.new 256

      val section = ref ""
      val curCommentBuf = CharBuf.new 64
      val curRef : {
        num : int,
        span : string option,
        authors : string option,
        title : string option,
        journal : string option,
        pubmed : string option,
        subSec : string,
        subBuf : CharBuf.t
      } option ref = ref NONE

      fun flushComment () =
        if !section = "COMMENT" then
          let val c = Ascii.trim (CharBuf.toString curCommentBuf) in
            if c <> "" then commentsRev := c :: !commentsRev else ();
            CharBuf.clear curCommentBuf
          end
        else ()

      fun flushRefSub () =
        case !curRef of
          NONE => ()
        | SOME r =>
            let
              val txt = Ascii.trim (CharBuf.toString (#subBuf r))
              val () = CharBuf.clear (#subBuf r)
              val r' =
                case (#subSec r, txt) of
                  (_, "") => r
                | ("AUTHORS", s) => {num = #num r, span = #span r, authors = SOME s, title = #title r, journal = #journal r, pubmed = #pubmed r, subSec = "", subBuf = #subBuf r}
                | ("TITLE", s) => {num = #num r, span = #span r, authors = #authors r, title = SOME s, journal = #journal r, pubmed = #pubmed r, subSec = "", subBuf = #subBuf r}
                | ("JOURNAL", s) => {num = #num r, span = #span r, authors = #authors r, title = #title r, journal = SOME s, pubmed = #pubmed r, subSec = "", subBuf = #subBuf r}
                | ("PUBMED", s) => {num = #num r, span = #span r, authors = #authors r, title = #title r, journal = #journal r, pubmed = SOME s, subSec = "", subBuf = #subBuf r}
                | _ => {num = #num r, span = #span r, authors = #authors r, title = #title r, journal = #journal r, pubmed = #pubmed r, subSec = "", subBuf = #subBuf r}
            in
              curRef := SOME r'
            end

      fun flushRef () =
        (flushRefSub ();
         case !curRef of
           NONE => ()
         | SOME r =>
             (refsRev := {
                number = #num r,
                span = #span r,
                authors = #authors r,
                title = #title r,
                journal = #journal r,
                pubmed = #pubmed r
              } :: !refsRev;
              curRef := NONE))

      fun appendSpaced (buf : CharBuf.t, s : string) : unit =
        let val t = Ascii.trim s in
          if t = "" then ()
          else
            (if CharBuf.length buf > 0 then CharBuf.pushChar (buf, #" ") else ();
             CharBuf.pushString (buf, t))
        end

      fun parseRefHeader (rest : string, lineNo : int) : int * string option =
        let
          val t = Ascii.trim rest
          val tn = String.size t
          fun findParen i =
            if i >= tn then NONE
            else if String.sub (t, i) = #"(" then SOME i
            else findParen (i + 1)
        in
          case findParen 0 of
            NONE =>
              let val numStr = case splitWhitespace t of x :: _ => x | [] => "1" in
                (parseAsciiPosInt (numStr, "INVALID_REFERENCE_NUM", "REFERENCE number", lineNo), NONE)
              end
          | SOME pIdx =>
              let
                val numStr = Ascii.trim (String.substring (t, 0, pIdx))
                val num = parseAsciiPosInt (numStr, "INVALID_REFERENCE_NUM", "REFERENCE number", lineNo)
                val inner = Ascii.trim (String.extract (t, pIdx + 1, NONE))
                val inLen = String.size inner
                val spanStr =
                  if inLen > 0 andalso String.sub (inner, inLen - 1) = #")" then
                    Ascii.trim (String.substring (inner, 0, inLen - 1))
                  else inner
              in
                (num, if spanStr = "" then NONE else SOME spanStr)
              end
        end

      fun lineKeyword (line : string) : string option =
        let val n = String.size line in
          if n = 0 orelse Ascii.isSpace (String.sub (line, 0)) then NONE
          else
            let
              fun findSp i =
                if i >= n orelse Ascii.isSpace (String.sub (line, i)) then i else findSp (i + 1)
              val e = findSp 0
            in
              SOME (String.substring (line, 0, e))
            end
        end

      fun restFrom12 (line : string) : string =
        let val n = String.size line in
          if n <= 12 then Ascii.trim line
          else Ascii.trim (String.extract (line, 12, NONE))
        end

      val firstLineNo = case lines of (ln, _) :: _ => ln | [] => 1

      fun processLine ((lineNo, line) : int * string) : unit =
        if !section = "ORIGIN" then
          stripSeqNonBases (seqBuf, lim, line, lineNo)
        else
          case lineKeyword line of
            SOME kw =>
              (flushComment ();
               if kw <> "REFERENCE" then flushRef () else ();
               section := kw;
               if kw = "LOCUS" then
                 let val info = parseLocusLine (line, lineNo) in
                   locus := #locus info;
                   declaredLen := #declaredLen info;
                   molType := #molType info;
                   topology := #topo info;
                   division := #divCode info;
                   date := #date info
                 end
               else if kw = "DEFINITION" then
                 appendSpaced (defBuf, String.extract (line, 10, NONE))
               else if kw = "ACCESSION" then
                 (case splitWhitespace (String.extract (line, 9, NONE)) of
                    a :: _ => if !accession = "" then accession := a else ()
                  | [] => ())
               else if kw = "VERSION" then
                 (case splitWhitespace (String.extract (line, 7, NONE)) of
                    v :: _ => version := SOME v
                  | [] => ())
               else if kw = "KEYWORDS" then
                 appendSpaced (kwBuf, String.extract (line, 8, NONE))
               else if kw = "COMMENT" then
                 appendSpaced (curCommentBuf, String.extract (line, 7, NONE))
               else if kw = "REFERENCE" then
                 let
                   val () = flushRef ()
                   val (num, sp) = parseRefHeader (String.extract (line, 9, NONE), lineNo)
                 in
                   curRef := SOME {
                     num = num, span = sp, authors = NONE, title = NONE,
                     journal = NONE, pubmed = NONE, subSec = "", subBuf = CharBuf.new 64
                   }
                 end
               else if kw = "ORIGIN" then sawOrigin := true
               else ())
          | NONE =>
              if !section = "DEFINITION" then
                appendSpaced (defBuf, line)
              else if !section = "KEYWORDS" then
                appendSpaced (kwBuf, line)
              else if !section = "SOURCE" then
                let val t = Ascii.trim line in
                  if Ascii.startsWith {prefix = "ORGANISM", text = t} then
                    let val org = Ascii.trim (String.extract (t, 8, NONE)) in
                      organism := (if org = "" then NONE else SOME org);
                      section := "ORGANISM"
                    end
                  else ()
                end
              else if !section = "ORGANISM" then
                appendSpaced (taxBuf, line)
              else if !section = "COMMENT" then
                appendSpaced (curCommentBuf, line)
              else if !section = "REFERENCE" then
                let val t = Ascii.trim line in
                  case !curRef of
                    NONE => ()
                  | SOME r =>
                      if Ascii.startsWith {prefix = "AUTHORS", text = t} then
                        (flushRefSub ();
                         CharBuf.pushString (#subBuf r, Ascii.trim (String.extract (t, 7, NONE)));
                         curRef := SOME {num = #num r, span = #span r, authors = #authors r, title = #title r,
                                         journal = #journal r, pubmed = #pubmed r, subSec = "AUTHORS", subBuf = #subBuf r})
                      else if Ascii.startsWith {prefix = "TITLE", text = t} then
                        (flushRefSub ();
                         CharBuf.pushString (#subBuf r, Ascii.trim (String.extract (t, 5, NONE)));
                         curRef := SOME {num = #num r, span = #span r, authors = #authors r, title = #title r,
                                         journal = #journal r, pubmed = #pubmed r, subSec = "TITLE", subBuf = #subBuf r})
                      else if Ascii.startsWith {prefix = "JOURNAL", text = t} then
                        (flushRefSub ();
                         CharBuf.pushString (#subBuf r, Ascii.trim (String.extract (t, 7, NONE)));
                         curRef := SOME {num = #num r, span = #span r, authors = #authors r, title = #title r,
                                         journal = #journal r, pubmed = #pubmed r, subSec = "JOURNAL", subBuf = #subBuf r})
                      else if Ascii.startsWith {prefix = "PUBMED", text = t} then
                        (flushRefSub ();
                         CharBuf.pushString (#subBuf r, Ascii.trim (String.extract (t, 6, NONE)));
                         curRef := SOME {num = #num r, span = #span r, authors = #authors r, title = #title r,
                                         journal = #journal r, pubmed = #pubmed r, subSec = "PUBMED", subBuf = #subBuf r})
                      else if Ascii.startsWith {prefix = "REMARK", text = t}
                              orelse Ascii.startsWith {prefix = "CONSRTM", text = t}
                              orelse Ascii.startsWith {prefix = "MEDLINE", text = t} then
                        (flushRefSub ();
                         curRef := SOME {num = #num r, span = #span r, authors = #authors r, title = #title r,
                                         journal = #journal r, pubmed = #pubmed r, subSec = "", subBuf = #subBuf r})
                      else if #subSec r <> "" then
                        appendSpaced (#subBuf r, restFrom12 line)
                      else ()
                end
              else if !section = "FEATURES" then
                featLinesRev := (lineNo, line) :: !featLinesRev
              else ()

      val () = List.app processLine lines
      val () = flushComment ()
      val () = flushRef ()
      val () =
        if !locus = "" then
          failFormat ("MISSING_LOCUS", "GenBank record missing LOCUS header", SOME firstLineNo)
        else ()
      val accFinal = if !accession = "" then !locus else !accession
      val feats = parseFeatureBlock (#mode cfg, lim, List.rev (!featLinesRev))
      val seq = buildSeq (lim, !molType, CharBuf.toString seqBuf, firstLineNo)
      val () =
        if #mode cfg = BioError.Strict andalso !sawOrigin then
          case !declaredLen of
            SOME expLen =>
              let val actualLen = IntInf.fromInt (BioSeq.length seq) in
                if actualLen <> expLen then
                  failFormat ("SEQUENCE_LENGTH_MISMATCH",
                              "GenBank ORIGIN length (" ^ IntInf.toString actualLen ^
                              ") does not match LOCUS length (" ^ IntInf.toString expLen ^ ")",
                              SOME firstLineNo)
                else ()
              end
          | NONE => ()
        else ()
    in
      {
        locus = !locus,
        moleculeType = !molType,
        topology = !topology,
        division = !division,
        date = !date,
        definition = CharBuf.toString defBuf,
        accession = accFinal,
        version = !version,
        keywords = parseSemiList (CharBuf.toString kwBuf),
        organism = !organism,
        taxonomy = parseSemiList (CharBuf.toString taxBuf),
        references = List.rev (!refsRev),
        comments = List.rev (!commentsRev),
        features = feats,
        seq = seq
      }
    end

  (* ---- EMBL Parser ---- *)

  fun parseEmblIdLine (body : string, lineNo : int)
      : {locus : string, version : string option, molType : string, topo : topology, divCode : string} =
    let
      val parts = List.filter (fn x => x <> "") (List.map Ascii.trim (splitSemicolons body))
    in
      case parts of
        [] => failFormat ("MALFORMED_EMBL_ID", "EMBL ID line missing identifier", SOME lineNo)
      | p0 :: rest =>
          let
            val locus =
              case splitWhitespace p0 of
                tok :: _ => tok
              | [] => failFormat ("MALFORMED_EMBL_ID", "empty EMBL ID", SOME lineNo)
            val isModern =
              case rest of
                p1 :: _ => Ascii.startsWith {prefix = "SV ", text = p1}
              | [] => false
          in
            if isModern then
              let
                val (svOpt, topo, mol, divCode) =
                  case rest of
                    svPart :: topoPart :: molPart :: _ :: divPart :: _ =>
                      let
                        val svNum = Ascii.trim (String.extract (svPart, 3, NONE))
                        val ver = if svNum = "" then NONE else SOME (locus ^ "." ^ svNum)
                        val tp = if Ascii.toLower topoPart = "circular" then Circular else Linear
                      in
                        (ver, tp, molPart, divPart)
                      end
                  | svPart :: topoPart :: molPart :: _ =>
                      let
                        val svNum = Ascii.trim (String.extract (svPart, 3, NONE))
                        val ver = if svNum = "" then NONE else SOME (locus ^ "." ^ svNum)
                        val tp = if Ascii.toLower topoPart = "circular" then Circular else Linear
                      in
                        (ver, tp, molPart, "UNA")
                      end
                  | _ => (NONE, Linear, "DNA", "UNA")
              in
                {locus = locus, version = svOpt, molType = mol, topo = topo, divCode = divCode}
              end
            else
              let
                val (topo, mol, divCode) =
                  case rest of
                    molPart :: divPart :: _ =>
                      let
                        val lc = Ascii.toLower p0
                        val tp = if String.isSubstring "circular" lc then Circular else Linear
                      in
                        (tp, molPart, divPart)
                      end
                  | [molPart] => (Linear, molPart, "UNA")
                  | [] => (Linear, "DNA", "UNA")
              in
                {locus = locus, version = NONE, molType = mol, topo = topo, divCode = divCode}
              end
          end
    end

  fun parseEmblRecord (cfg : read_config, lines : (int * string) list) : record =
    let
      val lim = #limits cfg
      val locus = ref ""
      val declaredLen = ref (NONE : IntInf.int option)
      val molType = ref "DNA"
      val topology = ref Linear
      val division = ref "UNA"
      val date = ref (NONE : string option)
      val defBuf = CharBuf.new 64
      val accession = ref ""
      val version = ref (NONE : string option)
      val kwBuf = CharBuf.new 32
      val organism = ref (NONE : string option)
      val taxBuf = CharBuf.new 64
      val refsRev = ref ([] : reference list)
      val commentsRev = ref ([] : string list)
      val curCommentBuf = CharBuf.new 64
      val featLinesRev = ref ([] : (int * string) list)
      val seqBuf = CharBuf.new 256
      val inSeq = ref false

      val curRefNum = ref (NONE : int option)
      val curRefSpan = ref (NONE : string option)
      val curRefPubmed = ref (NONE : string option)
      val curRefAuthors = CharBuf.new 32
      val curRefTitle = CharBuf.new 32
      val curRefJournal = CharBuf.new 32

      fun appendSpaced (buf : CharBuf.t, s : string) : unit =
        let val t = Ascii.trim s in
          if t = "" then ()
          else
            (if CharBuf.length buf > 0 then CharBuf.pushChar (buf, #" ") else ();
             CharBuf.pushString (buf, t))
        end

      fun flushComment () =
        let val c = Ascii.trim (CharBuf.toString curCommentBuf) in
          if c <> "" then commentsRev := c :: !commentsRev else ();
          CharBuf.clear curCommentBuf
        end

      fun stripEmblTitle (s : string) : string =
        let
          val t0 = Ascii.trim s
          val t1 =
            let val n = String.size t0 in
              if n > 0 andalso String.sub (t0, n - 1) = #";" then
                Ascii.trimRight (String.substring (t0, 0, n - 1))
              else t0
            end
          val n1 = String.size t1
        in
          if n1 >= 2 andalso String.sub (t1, 0) = #"\"" andalso String.sub (t1, n1 - 1) = #"\"" then
            String.substring (t1, 1, n1 - 2)
          else t1
        end

      fun flushRef () =
        case !curRefNum of
          NONE => ()
        | SOME num =>
            let
              val aStr = Ascii.trim (CharBuf.toString curRefAuthors)
              val tStr = stripEmblTitle (CharBuf.toString curRefTitle)
              val jStr = Ascii.trim (CharBuf.toString curRefJournal)
            in
              refsRev := {
                number = num,
                span = !curRefSpan,
                authors = if aStr = "" then NONE else SOME aStr,
                title = if tStr = "" then NONE else SOME tStr,
                journal = if jStr = "" then NONE else SOME jStr,
                pubmed = !curRefPubmed
              } :: !refsRev;
              curRefNum := NONE;
              curRefSpan := NONE;
              curRefPubmed := NONE;
              CharBuf.clear curRefAuthors;
              CharBuf.clear curRefTitle;
              CharBuf.clear curRefJournal
            end

      val firstLineNo = case lines of (ln, _) :: _ => ln | [] => 1

      fun processLine ((lineNo, line) : int * string) : unit =
        if !inSeq then
          stripSeqNonBases (seqBuf, lim, line, lineNo)
        else if String.size line < 2 then ()
        else
          let
            val tag = String.substring (line, 0, 2)
            val body =
              if String.size line <= 5 then ""
              else String.extract (line, 5, NONE)
          in
            if tag = "XX" then
              flushComment ()
            else if tag = "ID" then
              let val info = parseEmblIdLine (body, lineNo) in
                locus := #locus info;
                version := #version info;
                molType := #molType info;
                topology := #topo info;
                division := #divCode info
              end
            else if tag = "AC" then
              (if !accession = "" then
                 case parseSemiList body of
                   a :: _ => accession := a
                 | [] => ()
               else ())
            else if tag = "SV" then
              let val v = Ascii.trim body in
                if v <> "" then version := SOME v else ()
              end
            else if tag = "DT" then
              (if not (Option.isSome (!date)) then
                 case splitWhitespace body of
                   d :: _ => date := SOME d
                 | [] => ()
               else ())
            else if tag = "DE" then
              appendSpaced (defBuf, body)
            else if tag = "KW" then
              appendSpaced (kwBuf, body)
            else if tag = "OS" then
              let val oStr = Ascii.trim body in
                if oStr <> "" andalso not (Option.isSome (!organism)) then organism := SOME oStr else ()
              end
            else if tag = "OC" then
              appendSpaced (taxBuf, body)
            else if tag = "RN" then
              let
                val () = flushRef ()
                val t = Ascii.trim body
                val inner =
                  let val n = String.size t in
                    if n >= 2 andalso String.sub (t, 0) = #"[" andalso String.sub (t, n - 1) = #"]" then
                      String.substring (t, 1, n - 2)
                    else t
                  end
                val num = parseAsciiPosInt (inner, "INVALID_EMBL_RN", "EMBL RN number", lineNo)
              in
                curRefNum := SOME num
              end
            else if tag = "RP" then
              let val s = Ascii.trim body in
                if s <> "" then curRefSpan := SOME s else ()
              end
            else if tag = "RX" then
              let val parts = parseSemiList body in
                case parts of
                  db :: id :: _ =>
                    if Ascii.toUpper db = "PUBMED" then curRefPubmed := SOME id else ()
                | _ => ()
              end
            else if tag = "RA" then
              appendSpaced (curRefAuthors, body)
            else if tag = "RT" then
              appendSpaced (curRefTitle, body)
            else if tag = "RL" then
              appendSpaced (curRefJournal, body)
            else if tag = "CC" then
              appendSpaced (curCommentBuf, body)
            else if tag = "FH" then ()
            else if tag = "FT" then
              (* FT   <rest> -> normalize into 5 spaces + rest so it matches GenBank feature columns *)
              featLinesRev := (lineNo, "     " ^ body) :: !featLinesRev
            else if tag = "SQ" then
              (flushComment ();
               flushRef ();
               (case splitWhitespace body of
                  _ :: lenTok :: _ =>
                    if isAllDigits lenTok then declaredLen := IntInf.fromString lenTok else ()
                | _ => ());
               inSeq := true)
            else ()
          end

      val () = List.app processLine lines
      val () = flushComment ()
      val () = flushRef ()
      val () =
        if !locus = "" then
          failFormat ("MISSING_EMBL_ID", "EMBL record missing ID header", SOME firstLineNo)
        else ()
      val accFinal = if !accession = "" then !locus else !accession
      val feats = parseFeatureBlock (#mode cfg, lim, List.rev (!featLinesRev))
      val seq = buildSeq (lim, !molType, CharBuf.toString seqBuf, firstLineNo)
      val () =
        if #mode cfg = BioError.Strict andalso !inSeq then
          case !declaredLen of
            SOME expLen =>
              let val actualLen = IntInf.fromInt (BioSeq.length seq) in
                if actualLen <> expLen then
                  failFormat ("SEQUENCE_LENGTH_MISMATCH",
                              "EMBL SQ sequence length (" ^ IntInf.toString actualLen ^
                              ") does not match declared length (" ^ IntInf.toString expLen ^ ")",
                              SOME firstLineNo)
                else ()
              end
          | NONE => ()
        else ()
    in
      {
        locus = !locus,
        moleculeType = !molType,
        topology = !topology,
        division = !division,
        date = !date,
        definition = CharBuf.toString defBuf,
        accession = accFinal,
        version = !version,
        keywords = parseSemiList (CharBuf.toString kwBuf),
        organism = !organism,
        taxonomy = parseSemiList (CharBuf.toString taxBuf),
        references = List.rev (!refsRev),
        comments = List.rev (!commentsRev),
        features = feats,
        seq = seq
      }
    end

  fun parse (cfg : read_config) (fmt : format) (text : string) : record list =
    let
      val () = BioLimits.validate (#limits cfg)
      val lines = splitLinesBounded (#limits cfg, text)
      val maxRecOpt = #maxRecordBytes (#limits cfg)

      fun checkRecBytes (curBytes : IntInf.int, lineNo : int) : unit =
        case maxRecOpt of
          NONE => ()
        | SOME cap =>
            if IntInf.> (curBytes, cap) then
              failLimit ("RECORD_LIMIT_EXCEEDED",
                         "GenBank/EMBL record exceeds maxRecordBytes",
                         SOME lineNo)
            else ()

      fun splitRecords ([], curRev, _, acc) =
            let val cur = List.rev curRev in
              if null cur then List.rev acc
              else
                case #mode cfg of
                  BioError.Strict =>
                    failFormat ("MISSING_RECORD_TERMINATOR",
                                "GenBank/EMBL record missing '//' terminator",
                                SOME (#1 (hd cur)))
                | BioError.Lenient => List.rev (cur :: acc)
            end
        | splitRecords ((ln, line) :: rest, curRev, curBytes, acc) =
            let
              val trimmed = Ascii.trim line
            in
              if trimmed = "//" then
                let val cur = List.rev curRev in
                  if null cur then splitRecords (rest, [], IntInf.fromInt 0, acc)
                  else splitRecords (rest, [], IntInf.fromInt 0, cur :: acc)
                end
              else if null curRev andalso trimmed = "" then
                splitRecords (rest, curRev, curBytes, acc)
              else
                let
                  val nextBytes = IntInf.+ (curBytes, IntInf.fromInt (String.size line + 1))
                  val () = checkRecBytes (nextBytes, ln)
                in
                  splitRecords (rest, (ln, line) :: curRev, nextBytes, acc)
                end
            end

      val recBlocks = splitRecords (lines, [], IntInf.fromInt 0, [])
    in
      case fmt of
        GenBank => List.map (fn blk => parseGenBankRecord (cfg, blk)) recBlocks
      | Embl => List.map (fn blk => parseEmblRecord (cfg, blk)) recBlocks
    end
    handle exn => wrapExn exn

  (* ---- Canonical Formatters ---- *)

  fun padRight (s : string, width : int) : string =
    let val n = String.size s in
      if n >= width then s
      else s ^ CharVector.tabulate (width - n, fn _ => #" ")
    end

  fun padLeft (s : string, width : int) : string =
    let val n = String.size s in
      if n >= width then s
      else CharVector.tabulate (width - n, fn _ => #" ") ^ s
    end

  fun escapeInsdcQuotes (prefix : string, s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new n
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i) in
            if c = #"\"" then (CharBuf.pushString (cb, "\"\""); loop (i + 1))
            else if c = #"\r" then
              (CharBuf.pushString (cb, "\n" ^ prefix);
               if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then loop (i + 2)
               else loop (i + 1))
            else if c = #"\n" then
              (CharBuf.pushString (cb, "\n" ^ prefix); loop (i + 1))
            else (CharBuf.pushChar (cb, c); loop (i + 1))
          end
    in
      loop 0;
      CharBuf.toString cb
    end

  fun formatQualLine (prefix : string, (k, vOpt) : string * string option) : string =
    case vOpt of
      NONE => prefix ^ "/" ^ k ^ "\n"
    | SOME v => prefix ^ "/" ^ k ^ "=\"" ^ escapeInsdcQuotes (prefix, v) ^ "\"\n"

  fun padFeatureKey (k : string) : string =
    if String.size k >= 16 then k ^ " "
    else padRight (k, 16)

  fun formatFeaturesGenBank (cb : CharBuf.t, feats : feature list) : unit =
    let
      val indent21 = "                     "
      fun pushFeat (f : feature) : unit =
        let
          val keyPad = "     " ^ padFeatureKey (#key f)
          val locStr = formatLocation (#location f)
        in
          CharBuf.pushString (cb, keyPad ^ locStr ^ "\n");
          List.app (fn q => CharBuf.pushString (cb, formatQualLine (indent21, q))) (#qualifiers f)
        end
    in
      CharBuf.pushString (cb, "FEATURES             Location/Qualifiers\n");
      List.app pushFeat feats
    end

  fun formatFeaturesEmbl (cb : CharBuf.t, feats : feature list) : unit =
    let
      val indentFt = "FT                   "
      fun pushFeat (f : feature) : unit =
        let
          val keyPad = "FT   " ^ padFeatureKey (#key f)
          val locStr = formatLocation (#location f)
        in
          CharBuf.pushString (cb, keyPad ^ locStr ^ "\n");
          List.app (fn q => CharBuf.pushString (cb, formatQualLine (indentFt, q))) (#qualifiers f)
        end
    in
      CharBuf.pushString (cb, "FH   Key             Location/Qualifiers\n");
      CharBuf.pushString (cb, "FH\n");
      List.app pushFeat feats
    end

  fun formatOriginGenBank (cb : CharBuf.t, seq : BioSeq.seq) : unit =
    let
      val s = Ascii.toLower (BioSeq.toString seq)
      val n = String.size s
      fun loop pos =
        if pos >= n then ()
        else
          let
            val lineEnd = Int.min (n, pos + 60)
            val numStr = padLeft (Int.toString (pos + 1), 9)
            fun pushChunks i =
              if i >= lineEnd then ()
              else
                let val take = Int.min (10, lineEnd - i) in
                  CharBuf.pushChar (cb, #" ");
                  CharBuf.pushSubstring (cb, Substring.substring (s, i, take));
                  pushChunks (i + take)
                end
          in
            CharBuf.pushString (cb, numStr);
            pushChunks pos;
            CharBuf.pushChar (cb, #"\n");
            loop lineEnd
          end
    in
      CharBuf.pushString (cb, "ORIGIN\n");
      loop 0
    end

  fun formatSqEmbl (cb : CharBuf.t, seq : BioSeq.seq) : unit =
    let
      val s = Ascii.toLower (BioSeq.toString seq)
      val n = String.size s
      fun loop pos =
        if pos >= n then ()
        else
          let
            val lineEnd = Int.min (n, pos + 60)
            fun pushChunks i =
              if i >= lineEnd then ()
              else
                let val take = Int.min (10, lineEnd - i) in
                  CharBuf.pushSubstring (cb, Substring.substring (s, i, take));
                  CharBuf.pushChar (cb, #" ");
                  pushChunks (i + take)
                end
            val used = lineEnd - pos + ((lineEnd - pos + 9) div 10)
            val padCount = Int.max (1, 68 - used)
          in
            CharBuf.pushString (cb, "     ");
            pushChunks pos;
            CharBuf.pushString (cb, CharVector.tabulate (padCount, fn _ => #" "));
            CharBuf.pushString (cb, Int.toString lineEnd ^ "\n");
            loop lineEnd
          end
    in
      CharBuf.pushString (cb, "SQ   Sequence " ^ Int.toString n ^ " BP;\n");
      loop 0
    end

  fun formatOneGenBank (r : record) : string =
    let
      val cb = CharBuf.new 512
      val seqLen = BioSeq.length (#seq r)
      val unitStr =
        if BioSeq.alphabetOf (#seq r) = BioSeq.Protein then "aa" else "bp"
      val topoStr = case #topology r of Linear => "linear" | Circular => "circular"
      val datePart = case #date r of SOME d => " " ^ d | NONE => ""
      val kwStr =
        case #keywords r of
          [] => "."
        | ks => String.concatWith "; " ks ^ "."
      val () =
        (CharBuf.pushString (cb, "LOCUS       " ^ padRight (#locus r, 16) ^ " " ^
                                 padLeft (Int.toString seqLen, 7) ^ " " ^ unitStr ^ "    " ^
                                 padRight (#moleculeType r, 7) ^ " " ^ padRight (topoStr, 8) ^ " " ^
                                 #division r ^ datePart ^ "\n");
         CharBuf.pushString (cb, "DEFINITION  " ^ #definition r ^ "\n");
         CharBuf.pushString (cb, "ACCESSION   " ^ #accession r ^ "\n");
         (case #version r of
            SOME v => CharBuf.pushString (cb, "VERSION     " ^ v ^ "\n")
          | NONE => ());
         CharBuf.pushString (cb, "KEYWORDS    " ^ kwStr ^ "\n");
         (case (#organism r, #taxonomy r) of
            (NONE, []) => ()
          | (orgOpt, tax) =>
              let val org = case orgOpt of SOME oStr => oStr | NONE => "." in
                CharBuf.pushString (cb, "SOURCE      " ^ org ^ "\n");
                CharBuf.pushString (cb, "  ORGANISM  " ^ org ^ "\n");
                if null tax then ()
                else CharBuf.pushString (cb, "            " ^ String.concatWith "; " tax ^ ".\n")
              end);
         List.app (fn refRec =>
           let
             val spPart =
               case #span refRec of
                 SOME s => "  (" ^ s ^ ")"
               | NONE => ""
           in
             CharBuf.pushString (cb, "REFERENCE   " ^ formatInt (#number refRec) ^ spPart ^ "\n");
             (case #authors refRec of SOME a => CharBuf.pushString (cb, "  AUTHORS   " ^ a ^ "\n") | NONE => ());
             (case #title refRec of SOME t => CharBuf.pushString (cb, "  TITLE     " ^ t ^ "\n") | NONE => ());
             (case #journal refRec of SOME j => CharBuf.pushString (cb, "  JOURNAL   " ^ j ^ "\n") | NONE => ());
             (case #pubmed refRec of SOME p => CharBuf.pushString (cb, "   PUBMED   " ^ p ^ "\n") | NONE => ())
           end) (#references r);
         List.app (fn c => CharBuf.pushString (cb, "COMMENT     " ^ c ^ "\n")) (#comments r);
         formatFeaturesGenBank (cb, #features r);
         formatOriginGenBank (cb, #seq r);
         CharBuf.pushString (cb, "//\n"))
    in
      CharBuf.toString cb
    end

  fun formatOneEmbl (r : record) : string =
    let
      val cb = CharBuf.new 512
      val seqLen = BioSeq.length (#seq r)
      val topoStr = case #topology r of Linear => "linear" | Circular => "circular"
      val svNum =
        case #version r of
          SOME v =>
            let
              val vn = String.size v
              fun findDot i =
                if i < 0 then "1"
                else if String.sub (v, i) = #"." then String.extract (v, i + 1, NONE)
                else findDot (i - 1)
            in
              findDot (vn - 1)
            end
        | NONE => "1"
      val kwStr =
        case #keywords r of
          [] => "."
        | ks => String.concatWith "; " ks ^ "."
      val () =
        (CharBuf.pushString (cb, "ID   " ^ #locus r ^ "; SV " ^ svNum ^ "; " ^ topoStr ^
                                 "; " ^ #moleculeType r ^ "; STD; " ^ #division r ^ "; " ^
                                 Int.toString seqLen ^ " BP.\n");
         CharBuf.pushString (cb, "XX\n");
         CharBuf.pushString (cb, "AC   " ^ #accession r ^ ";\n");
         (case #date r of
            SOME d => CharBuf.pushString (cb, "DT   " ^ d ^ "\n")
          | NONE => ());
         CharBuf.pushString (cb, "DE   " ^ #definition r ^ "\n");
         CharBuf.pushString (cb, "KW   " ^ kwStr ^ "\n");
         (case #organism r of
            SOME org => CharBuf.pushString (cb, "OS   " ^ org ^ "\n")
          | NONE => ());
         (if null (#taxonomy r) then ()
          else CharBuf.pushString (cb, "OC   " ^ String.concatWith "; " (#taxonomy r) ^ ".\n"));
         List.app (fn refRec =>
           (CharBuf.pushString (cb, "RN   [" ^ formatInt (#number refRec) ^ "]\n");
            (case #span refRec of SOME s => CharBuf.pushString (cb, "RP   " ^ s ^ "\n") | NONE => ());
            (case #pubmed refRec of SOME p => CharBuf.pushString (cb, "RX   PUBMED; " ^ p ^ ".\n") | NONE => ());
            (case #authors refRec of SOME a => CharBuf.pushString (cb, "RA   " ^ a ^ "\n") | NONE => ());
            (case #title refRec of SOME t => CharBuf.pushString (cb, "RT   \"" ^ t ^ "\";\n") | NONE => ());
            (case #journal refRec of SOME j => CharBuf.pushString (cb, "RL   " ^ j ^ "\n") | NONE => ()))) (#references r);
         List.app (fn c => CharBuf.pushString (cb, "CC   " ^ c ^ "\n")) (#comments r);
         CharBuf.pushString (cb, "XX\n");
         formatFeaturesEmbl (cb, #features r);
         CharBuf.pushString (cb, "XX\n");
         formatSqEmbl (cb, #seq r);
         CharBuf.pushString (cb, "//\n"))
    in
      CharBuf.toString cb
    end

  fun formatRecords (fmt : format) (recs : record list) : string =
    let
      val fmtOne = case fmt of GenBank => formatOneGenBank | Embl => formatOneEmbl
    in
      String.concat (List.map fmtOne recs)
    end

  (* ---- GFF3 Projection ---- *)

  fun groupQualifiers (quals : (string * string option) list) : (string * string list) list =
    let
      fun step ((k, vOpt), (orderRev, m)) =
        let
          val v = case vOpt of SOME s => s | NONE => "true"
        in
          case StringMap.find (m, k) of
            NONE => (k :: orderRev, StringMap.insert (m, k, [v]))
          | SOME prevRev => (orderRev, StringMap.insert (m, k, v :: prevRev))
        end
      val (orderRev, m) = List.foldl step ([], StringMap.empty) quals
    in
      List.map (fn k => (k, List.rev (valOf (StringMap.find (m, k))))) (List.rev orderRev)
    end

  fun extractPhaseFromQuals (quals : (string * string option) list) : int option =
    case List.find (fn (k, _) => k = "codon_start") quals of
      SOME (_, SOME "1") => SOME 0
    | SOME (_, SOME "2") => SOME 1
    | SOME (_, SOME "3") => SOME 2
    | _ => NONE

  fun toGff3 (entry : record) : BioGff.record list =
    let
      val chrom = if #accession entry <> "" then #accession entry else #locus entry
      fun projectFeat (feat : feature) : BioGff.record list =
        let
          val spans = locationSpans (#location feat)
          val attrs = groupQualifiers (#qualifiers feat)
          val phase = extractPhaseFromQuals (#qualifiers feat)
          fun mkRec (sp, st) : BioGff.record = {
            region = BioCoord.makeRegion {chrom = chrom, span = sp, strand = st},
            source = "INSDC",
            featureType = #key feat,
            score = NONE,
            phase = phase,
            attributes = attrs
          }
        in
          List.map mkRec spans
        end
    in
      List.concat (List.map projectFeat (#features entry))
    end
    handle exn => wrapExn exn
end
