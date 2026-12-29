(* Pure-SML Multiple Sequence Alignment data model, interchange codecs,
   conservation profiling, consensus calling, and pairwise identity matrix. *)

(* Implements: BIO_MSA *)
structure BioMsa :> BIO_MSA =
struct
  datatype format =
      AlignedFasta
    | PhylipSequential
    | PhylipInterleaved
    | Stockholm
    | Clustal

  type row = {
    id : string,
    description : string option,
    aligned : BioSeq.seq
  }

  type stockholm_meta = {
    gf : (string * string) list,
    gc : (string * string) list,
    gs : (string * string * string) list,
    gr : (string * string * string) list
  }

  type msa = {
    alphabet : BioSeq.alphabet,
    rows : row vector,
    width : int,
    meta : stockholm_meta option
  }

  type column_profile = {
    columnIndex : int,
    counts : (char * int) list,
    gapFraction : real,
    shannonEntropyBits : real,
    informationBits : real,
    consensusChar : char
  }

  (* ---- Error Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string, lineOpt : int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = lineOpt,
      offset = NONE
    }

  fun wrapExn (lineOpt : int option) (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", lineOpt)
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", lineOpt)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "index out of bounds in MSA operation", lineOpt)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds maximum vector size", lineOpt)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in MSA operation", lineOpt)
    | TensorError.TensorError {message, ...} =>
        failBio (BioError.InvalidArgument, "TENSOR_ERROR", message, lineOpt)
    | _ =>
        failBio (BioError.Format, "INTERNAL_ERROR", "unexpected error in BioMsa", lineOpt)

  fun isGapChar (c : char) : bool =
    c = #"-" orelse c = #"."

  fun alphabetCardinality (alpha : BioSeq.alphabet, observedDistinct : int) : int =
    case alpha of
      BioSeq.Dna => 4
    | BioSeq.Rna => 4
    | BioSeq.Protein => 20
    | BioSeq.Custom => if observedDistinct < 2 then 2 else observedDistinct

  (* ---- Construction & Accessors ---- *)

  fun fromRows {alphabet : BioSeq.alphabet, rows : row list, meta : stockholm_meta option} : msa =
    case rows of
      [] => failBio (BioError.Format, "EMPTY_MSA", "MSA must contain at least one row", NONE)
    | first :: rest =>
        let
          val () =
            if #id first = "" then
              failBio (BioError.Format, "EMPTY_ROW_ID", "MSA row id must not be empty", NONE)
            else ()
          val () =
            if BioSeq.alphabetOf (#aligned first) <> alphabet then
              failBio (BioError.Alphabet, "ALPHABET_MISMATCH", "row '" ^ #id first ^ "' alphabet does not match MSA alphabet", NONE)
            else ()
          val width = BioSeq.length (#aligned first)
          fun checkRow (r : row) : unit =
            let
              val () =
                if #id r = "" then
                  failBio (BioError.Format, "EMPTY_ROW_ID", "MSA row id must not be empty", NONE)
                else ()
              val () =
                if BioSeq.alphabetOf (#aligned r) <> alphabet then
                  failBio (BioError.Alphabet, "ALPHABET_MISMATCH", "row '" ^ #id r ^ "' alphabet does not match MSA alphabet", NONE)
                else ()
              val w = BioSeq.length (#aligned r)
            in
              if w <> width then
                failBio (BioError.Format, "UNEQUAL_WIDTH",
                         "row '" ^ #id r ^ "' has length " ^ Int.toString w ^ ", expected " ^ Int.toString width, NONE)
              else ()
            end
          val () = List.app checkRow rest
        in
          {
            alphabet = alphabet,
            rows = Vector.fromList rows,
            width = width,
            meta = meta
          }
        end

  fun alphabetOf (m : msa) : BioSeq.alphabet = #alphabet m
  fun rowCount (m : msa) : int = Vector.length (#rows m)
  fun columnCount (m : msa) : int = #width m
  fun rows (m : msa) : row vector = #rows m
  fun stockholmMeta (m : msa) : stockholm_meta option = #meta m

  fun column (m : msa, colIdx : int) : char vector =
    if colIdx < 0 orelse colIdx >= #width m then raise Subscript
    else
      Vector.map (fn (r : row) => BioSeq.sub (#aligned r, colIdx)) (#rows m)

  fun sliceMeta (NONE, _, _) = NONE
    | sliceMeta (SOME ({gf, gc, gs, gr} : stockholm_meta), width : int, keepIdx : int list) : stockholm_meta option =
        let
          fun sliceAnn (s : string) : string =
            if String.size s = width then
              let
                val buf = CharBuf.new (List.length keepIdx)
              in
                List.app (fn idx => CharBuf.pushChar (buf, String.sub (s, idx))) keepIdx;
                CharBuf.toString buf
              end
            else s
        in
          SOME {
            gf = gf,
            gc = List.map (fn (k, v) => (k, sliceAnn v)) gc,
            gs = gs,
            gr = List.map (fn (seqId, feat, v) => (seqId, feat, sliceAnn v)) gr
          }
        end

  fun sliceColumns (m : msa, start : int, len : int) : msa =
    let
      val w = #width m
    in
      if start < 0 orelse len < 0 orelse start > w orelse len > w - start then
        failBio (BioError.Coordinate, "SLICE_OUT_OF_BOUNDS",
                 "sliceColumns (" ^ Int.toString start ^ ", " ^ Int.toString len ^ ") out of bounds for width " ^ Int.toString w,
                 NONE)
      else
        let
          val newRows =
            Vector.map (fn (r : row) => {
              id = #id r,
              description = #description r,
              aligned = BioSeq.slice (#aligned r, start, len)
            }) (#rows m)
          val newMeta =
            case #meta m of
              NONE => NONE
            | SOME ({gf, gc, gs, gr}) =>
                let
                  fun cutStr s =
                    if String.size s = w then String.substring (s, start, len)
                    else s
                in
                  SOME {
                    gf = gf,
                    gc = List.map (fn (k, v) => (k, cutStr v)) gc,
                    gs = gs,
                    gr = List.map (fn (sid, f, v) => (sid, f, cutStr v)) gr
                  }
                end
        in
          {
            alphabet = #alphabet m,
            rows = newRows,
            width = len,
            meta = newMeta
          }
        end
    end

  fun stripGapColumns {maxGapFraction : real} (m : msa) : msa =
    let
      val () =
        if not (Real.isFinite maxGapFraction) orelse maxGapFraction < 0.0 orelse maxGapFraction > 1.0 then
          failBio (BioError.InvalidArgument, "INVALID_GAP_FRACTION",
                   "maxGapFraction must be in [0.0, 1.0]", NONE)
        else ()
      val nRows = Vector.length (#rows m)
      val w = #width m
      val alpha = #alphabet m
      val rowsVec = #rows m
      fun gatherCols (col : int, acc : int list) : int list =
        if col >= w then List.rev acc
        else
          let
            fun countGaps (rIdx : int, g : int) : int =
              if rIdx >= nRows then g
              else
                let val c = BioSeq.sub (#aligned (Vector.sub (rowsVec, rIdx)), col) in
                  countGaps (rIdx + 1, if isGapChar c then g + 1 else g)
                end
            val gapFrac = Real.fromInt (countGaps (0, 0)) / Real.fromInt nRows
          in
            if gapFrac <= maxGapFraction then gatherCols (col + 1, col :: acc)
            else gatherCols (col + 1, acc)
          end
      val keepCols = gatherCols (0, [])
      val nKeep = List.length keepCols
      val newRows =
        Vector.map (fn (r : row) =>
          let
            val buf = CharBuf.new nKeep
            val seq = #aligned r
            val () = List.app (fn col => CharBuf.pushChar (buf, BioSeq.sub (seq, col))) keepCols
          in
            {
              id = #id r,
              description = #description r,
              aligned = BioSeq.fromString alpha (CharBuf.toString buf)
            }
          end) rowsVec
      val newMeta = sliceMeta (#meta m, w, keepCols)
    in
      {
        alphabet = alpha,
        rows = newRows,
        width = nKeep,
        meta = newMeta
      }
    end

  (* ---- Statistics & Consensus ---- *)

  fun columnProfiles (m : msa) : column_profile vector =
    let
      val nRows = Vector.length (#rows m)
      val w = #width m
      val alpha = #alphabet m
      val rowsVec = #rows m
      val ln2 = Math.ln 2.0
      val countArr = Array.array (256, 0)

      fun profileCol (col : int) : column_profile =
        let
          val () = Array.modify (fn _ => 0) countArr
          fun tally i =
            if i >= nRows then ()
            else
              let
                val c = BioSeq.sub (#aligned (Vector.sub (rowsVec, i)), col)
                val code = Char.ord c
              in
                Array.update (countArr, code, Array.sub (countArr, code) + 1);
                tally (i + 1)
              end
          val () = tally 0
          val gapCount = Array.sub (countArr, Char.ord #"-") + Array.sub (countArr, Char.ord #".")
          val nObs = nRows - gapCount
          val gapFrac = Real.fromInt gapCount / Real.fromInt nRows

          fun gatherCounts (code : int, acc : (char * int) list, distinctNonGap : int,
                            bestChar : char, bestCount : int) =
            if code < 0 then (acc, distinctNonGap, bestChar)
            else
              let val cnt = Array.sub (countArr, code) in
                if cnt = 0 then gatherCounts (code - 1, acc, distinctNonGap, bestChar, bestCount)
                else
                  let
                    val ch = Char.chr code
                    val isG = isGapChar ch
                    val newDist = if isG then distinctNonGap else distinctNonGap + 1
                    val (nbChar, nbCount) =
                      if not isG andalso (cnt > bestCount orelse (cnt = bestCount andalso ch < bestChar)) then
                        (ch, cnt)
                      else (bestChar, bestCount)
                  in
                    gatherCounts (code - 1, (ch, cnt) :: acc, newDist, nbChar, nbCount)
                  end
              end
          val (countsList, distinctNonGap, consChar) = gatherCounts (255, [], 0, #"-", ~1)

          val entropy =
            if nObs = 0 then 0.0
            else
              let
                val nObsR = Real.fromInt nObs
                fun sumH ([], acc) = acc
                  | sumH ((ch, cnt) :: rest, acc) =
                      if isGapChar ch orelse cnt <= 0 then sumH (rest, acc)
                      else
                        let val p = Real.fromInt cnt / nObsR in
                          sumH (rest, acc - p * (Math.ln p / ln2))
                        end
              in
                Real.max (0.0, sumH (countsList, 0.0))
              end

          val card = alphabetCardinality (alpha, distinctNonGap)
          val infoBits =
            if nObs = 0 then 0.0
            else
              let
                val maxBits = Math.ln (Real.fromInt card) / ln2
                val correction = Real.fromInt (card - 1) / (2.0 * ln2 * Real.fromInt nObs)
              in
                Real.max (0.0, maxBits - entropy - correction)
              end
        in
          {
            columnIndex = col,
            counts = countsList,
            gapFraction = gapFrac,
            shannonEntropyBits = entropy,
            informationBits = infoBits,
            consensusChar = consChar
          }
        end
    in
      Vector.tabulate (w, profileCol)
    end

  fun consensus {gapThreshold : real} (m : msa) : BioSeq.seq =
    let
      val () =
        if not (Real.isFinite gapThreshold) orelse gapThreshold < 0.0 orelse gapThreshold > 1.0 then
          failBio (BioError.InvalidArgument, "INVALID_GAP_THRESHOLD",
                   "gapThreshold must be in [0.0, 1.0]", NONE)
        else ()
      val profiles = columnProfiles m
      val w = Vector.length profiles
      val buf = CharBuf.new w
      val () =
        Vector.app (fn (p : column_profile) =>
          if #gapFraction p > gapThreshold orelse isGapChar (#consensusChar p) then
            CharBuf.pushChar (buf, #"-")
          else
            CharBuf.pushChar (buf, #consensusChar p)) profiles
    in
      BioSeq.fromString (#alphabet m) (CharBuf.toString buf)
    end

  fun pairwiseIdentityMatrix (m : msa) : Tensor.f64 =
    let
      val n = Vector.length (#rows m)
      val w = #width m
      val rowsVec = #rows m
      val mat = Array2.array (n, n, 1.0)
      fun pairIdentity (i : int, j : int) : real =
        let
          val si = #aligned (Vector.sub (rowsVec, i))
          val sj = #aligned (Vector.sub (rowsVec, j))
          fun scan (col : int, matches : int, total : int) : real =
            if col >= w then
              if total = 0 then 0.0 else Real.fromInt matches / Real.fromInt total
            else
              let
                val ci = BioSeq.sub (si, col)
                val cj = BioSeq.sub (sj, col)
                val gi = isGapChar ci
                val gj = isGapChar cj
              in
                if gi andalso gj then scan (col + 1, matches, total)
                else if (not gi) andalso (not gj) andalso ci = cj then
                  scan (col + 1, matches + 1, total + 1)
                else
                  scan (col + 1, matches, total + 1)
              end
        in
          scan (0, 0, 0)
        end
      fun fillI i =
        if i >= n then ()
        else
          let
            fun fillJ j =
              if j >= n then ()
              else
                let val v = pairIdentity (i, j) in
                  Array2.update (mat, i, j, v);
                  Array2.update (mat, j, i, v);
                  fillJ (j + 1)
                end
          in
            fillJ (i + 1);
            fillI (i + 1)
          end
      val () = fillI 0
    in
      Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] => Array2.sub (mat, i, j) | _ => 0.0)
    end

  (* ---- Parsing Helpers ---- *)

  fun checkRecordLimit (limits : BioLimits.limits, textLen : int) : unit =
    case #maxRecordBytes limits of
      SOME cap =>
        if IntInf.> (IntInf.fromInt textLen, cap) then
          failBio (BioError.LimitExceeded, "RECORD_BYTES_EXCEEDED",
                   "MSA input length " ^ Int.toString textLen ^ " exceeds maxRecordBytes", NONE)
        else ()
    | NONE => ()

  fun checkSeqLimit (limits : BioLimits.limits, seqLen : int, lineOpt : int option) : unit =
    case #maxSequenceBytes limits of
      SOME cap =>
        if IntInf.> (IntInf.fromInt seqLen, cap) then
          failBio (BioError.LimitExceeded, "SEQUENCE_BYTES_EXCEEDED",
                   "MSA sequence length " ^ Int.toString seqLen ^ " exceeds maxSequenceBytes", lineOpt)
        else ()
    | NONE => ()

  fun splitLinesChecked (limits : BioLimits.limits, text : string) : (int * string) list =
    let
      val n = String.size text
      val maxLine = #maxLineBytes limits
      fun checkLen (len : int, lineNo : int) : unit =
        case maxLine of
          SOME cap =>
            if len > cap then
              failBio (BioError.LimitExceeded, "LINE_BYTES_EXCEEDED",
                       "line length " ^ Int.toString len ^ " exceeds maxLineBytes", SOME lineNo)
            else ()
        | NONE => ()
      fun stripCr (s : string) : string =
        let val m = String.size s in
          if m > 0 andalso String.sub (s, m - 1) = #"\r" then
            String.substring (s, 0, m - 1)
          else s
        end
      fun loop (start : int, i : int, lineNo : int, acc : (int * string) list) =
        if i >= n then
          if start = n then List.rev acc
          else
            let
              val line = stripCr (String.substring (text, start, n - start))
              val () = checkLen (String.size line, lineNo)
            in
              List.rev ((lineNo, line) :: acc)
            end
        else if String.sub (text, i) = #"\n" then
          let
            val line = stripCr (String.substring (text, start, i - start))
            val () = checkLen (String.size line, lineNo)
          in
            loop (i + 1, i + 1, lineNo + 1, (lineNo, line) :: acc)
          end
        else
          loop (start, i + 1, lineNo, acc)
    in
      loop (0, 0, 1, [])
    end

  fun stripAllSpaces (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun go i =
        if i >= n then ()
        else
          let val c = String.sub (s, i) in
            if Ascii.isSpace c then () else CharBuf.pushChar (buf, c);
            go (i + 1)
          end
    in
      go 0;
      CharBuf.toString buf
    end

  fun splitFirstWhitespace (s : string) : string * string =
    let
      val trimmed = Ascii.trimLeft s
      val n = String.size trimmed
      fun findWs i =
        if i >= n then n
        else if Ascii.isSpace (String.sub (trimmed, i)) then i
        else findWs (i + 1)
      val ws = findWs 0
      val head = String.substring (trimmed, 0, ws)
      val tail = if ws >= n then "" else Ascii.trimLeft (String.extract (trimmed, ws, NONE))
    in
      (head, tail)
    end

  fun splitWsTokens (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i =
        if i >= n then n
        else if Ascii.isSpace (String.sub (s, i)) then skipWs (i + 1)
        else i
      fun scanTok (start, i) =
        if i >= n orelse Ascii.isSpace (String.sub (s, i)) then (String.substring (s, start, i - start), i)
        else scanTok (start, i + 1)
      fun loop (i, acc) =
        let val st = skipWs i in
          if st >= n then List.rev acc
          else
            let val (tok, nxt) = scanTok (st, st) in
              loop (nxt, tok :: acc)
            end
        end
    in
      loop (0, [])
    end

  fun parsePosInt (s : string, field : string, lineNo : int) : int =
    let
      val n = String.size s
      val () =
        if n = 0 then failBio (BioError.Format, "INVALID_INTEGER", "empty " ^ field, SOME lineNo)
        else ()
      fun check i =
        if i >= n then ()
        else if Ascii.isDigit (String.sub (s, i)) then check (i + 1)
        else failBio (BioError.Format, "INVALID_INTEGER", "invalid integer for " ^ field ^ ": " ^ s, SOME lineNo)
      val () = check 0
    in
      (case Int.fromString s of
         SOME v => v
       | NONE => failBio (BioError.Format, "INT_OVERFLOW", "integer overflow for " ^ field, SOME lineNo))
      handle Overflow => failBio (BioError.Format, "INT_OVERFLOW", "integer overflow for " ^ field, SOME lineNo)
    end

  fun isAllDigits (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then true
        else if Ascii.isDigit (String.sub (s, i)) then go (i + 1)
        else false
    in
      n > 0 andalso go 0
    end

  (* ---- Format Parsers ---- *)

  fun parseAlignedFasta (alpha : BioSeq.alphabet, limits : BioLimits.limits, lines : (int * string) list) : msa =
    let
      fun finishRow (id : string, desc : string option, buf : CharBuf.t, lineNo : int) : row =
        let
          val s = CharBuf.toString buf
          val () = checkSeqLimit (limits, String.size s, SOME lineNo)
        in
          {
            id = id,
            description = desc,
            aligned = BioSeq.fromString alpha s
          }
        end
      fun loop ([], NONE, acc) = List.rev acc
        | loop ([], SOME (id, desc, buf, lno), acc) =
            List.rev (finishRow (id, desc, buf, lno) :: acc)
        | loop ((lno, raw) :: rest, curOpt, acc) =
            let val t = Ascii.trim raw in
              if t = "" then loop (rest, curOpt, acc)
              else if String.sub (t, 0) = #">" then
                let
                  val headerBody = Ascii.trim (String.extract (t, 1, NONE))
                  val (id, descStr) = splitFirstWhitespace headerBody
                  val () =
                    if id = "" then
                      failBio (BioError.Format, "EMPTY_FASTA_ID", "empty FASTA header id", SOME lno)
                    else ()
                  val descOpt = if Ascii.trim descStr = "" then NONE else SOME (Ascii.trim descStr)
                  val nextAcc =
                    case curOpt of
                      NONE => acc
                    | SOME (pid, pdesc, pbuf, plno) => finishRow (pid, pdesc, pbuf, plno) :: acc
                in
                  loop (rest, SOME (id, descOpt, CharBuf.new 128, lno), nextAcc)
                end
              else if String.sub (t, 0) = #";" andalso not (Option.isSome curOpt) then
                loop (rest, curOpt, acc)
              else
                case curOpt of
                  NONE =>
                    failBio (BioError.Format, "FASTA_NO_HEADER",
                             "sequence data before first '>' header", SOME lno)
                | SOME (_, _, buf, _) =>
                    let
                      val clean = stripAllSpaces t
                      val () = CharBuf.pushString (buf, clean)
                      val () = checkSeqLimit (limits, CharBuf.length buf, SOME lno)
                    in
                      loop (rest, curOpt, acc)
                    end
            end
      val parsedRows = loop (lines, NONE, [])
    in
      fromRows {alphabet = alpha, rows = parsedRows, meta = NONE}
    end

  fun parsePhylipHeader (lines : (int * string) list) : int * int * (int * string) list =
    let
      fun skipBlank [] = failBio (BioError.Format, "EMPTY_PHYLIP", "empty PHYLIP alignment", NONE)
        | skipBlank ((lno, s) :: rest) =
            if Ascii.trim s = "" then skipBlank rest
            else (lno, Ascii.trim s, rest)
      val (hdrLineNo, hdr, rest) = skipBlank lines
      val toks = splitWsTokens hdr
    in
      case toks of
        [ntaxS, ncharS] =>
          let
            val ntax = parsePosInt (ntaxS, "ntax", hdrLineNo)
            val nchar = parsePosInt (ncharS, "nchar", hdrLineNo)
          in
            if ntax <= 0 orelse nchar < 0 then
              failBio (BioError.Format, "INVALID_PHYLIP_HEADER",
                       "invalid PHYLIP header dimensions", SOME hdrLineNo)
            else (ntax, nchar, rest)
          end
      | _ => failBio (BioError.Format, "INVALID_PHYLIP_HEADER",
                      "expected '<ntax> <nchar>' PHYLIP header", SOME hdrLineNo)
    end

  fun splitPhylipTaxonLine (line : string, nchar : int, allowFullLine10 : bool, lineNo : int) : string * string =
    let
      val n = String.size line
      fun firstWs i =
        if i >= n then n
        else if Ascii.isSpace (String.sub (line, i)) then i
        else firstWs (i + 1)
      val w = firstWs 0
    in
      if w = 0 then
        failBio (BioError.Format, "EMPTY_PHYLIP_ID", "PHYLIP taxon line starts with whitespace", SOME lineNo)
      else if w <= 10 then
        let
          val id = String.substring (line, 0, w)
          val rest = if w >= n then "" else stripAllSpaces (String.extract (line, w, NONE))
        in
          (id, rest)
        end
      else if n > 10 then
        let
          val tailFromW = if w >= n then "" else stripAllSpaces (String.extract (line, w, NONE))
          val tailFrom10 = stripAllSpaces (String.extract (line, 10, NONE))
        in
          if w < n andalso String.size tailFromW = nchar then
            (String.substring (line, 0, w), tailFromW)
          else if w = n orelse (allowFullLine10 andalso String.size tailFrom10 = nchar) then
            (Ascii.trim (String.substring (line, 0, 10)), tailFrom10)
          else
            (String.substring (line, 0, w), tailFromW)
        end
      else
        (line, "")
    end

  fun checkPhylipHeaderBounds (ntax : int, nchar : int, textLen : int) : unit =
    let
      val totalNeeded = IntInf.* (IntInf.fromInt ntax, IntInf.fromInt nchar)
    in
      if IntInf.> (totalNeeded, IntInf.fromInt textLen) then
        failBio (BioError.Format, "TRUNCATED_PHYLIP",
                 "PHYLIP header declares " ^ Int.toString ntax ^ " x " ^ Int.toString nchar ^
                 " characters, exceeding input length " ^ Int.toString textLen, NONE)
      else ()
    end

  fun parsePhylipSequential (alpha : BioSeq.alphabet, limits : BioLimits.limits,
                             textLen : int, lines : (int * string) list) : msa =
    let
      val (ntax, nchar, afterHdr) = parsePhylipHeader lines
      val () = checkSeqLimit (limits, nchar, NONE)
      val () = checkPhylipHeaderBounds (ntax, nchar, textLen)
      fun nextNonBlank [] = NONE
        | nextNonBlank ((lno, s) :: rest) =
            if Ascii.trim s = "" then nextNonBlank rest else SOME ((lno, s), rest)

      fun readTaxon (idx : int, rem : (int * string) list, acc : row list) : row list =
        if idx >= ntax then List.rev acc
        else
          case nextNonBlank rem of
            NONE =>
              failBio (BioError.Format, "TRUNCATED_PHYLIP",
                       "expected " ^ Int.toString ntax ^ " taxa in PHYLIP sequential alignment", NONE)
          | SOME ((lno, line), rest0) =>
              let
                val (id, chunk0) = splitPhylipTaxonLine (line, nchar, true, lno)
                val buf = CharBuf.new (Int.min (nchar, 256))
                val () = CharBuf.pushString (buf, chunk0)
                fun gatherSeq (r : (int * string) list, lastLno : int) =
                  if CharBuf.length buf >= nchar then r
                  else
                    case r of
                      [] =>
                        failBio (BioError.Format, "TRUNCATED_PHYLIP_SEQ",
                                 "taxon '" ^ id ^ "' has fewer than " ^ Int.toString nchar ^ " bases", SOME lastLno)
                    | (ln, lnStr) :: rNext =>
                        let val clean = stripAllSpaces lnStr in
                          CharBuf.pushString (buf, clean);
                          if CharBuf.length buf > nchar then
                            failBio (BioError.Format, "PHYLIP_SEQ_TOO_LONG",
                                     "taxon '" ^ id ^ "' exceeds declared " ^ Int.toString nchar ^ " bases", SOME ln)
                          else
                            gatherSeq (rNext, ln)
                        end
                val remAfter = gatherSeq (rest0, lno)
                val seqStr = CharBuf.toString buf
                val () =
                  if String.size seqStr <> nchar then
                    failBio (BioError.Format, "PHYLIP_WIDTH_MISMATCH",
                             "taxon '" ^ id ^ "' length " ^ Int.toString (String.size seqStr) ^ " <> " ^ Int.toString nchar,
                             SOME lno)
                  else ()
                val rowRec : row = {
                  id = id,
                  description = NONE,
                  aligned = BioSeq.fromString alpha seqStr
                }
              in
                readTaxon (idx + 1, remAfter, rowRec :: acc)
              end
      val parsedRows = readTaxon (0, afterHdr, [])
    in
      fromRows {alphabet = alpha, rows = parsedRows, meta = NONE}
    end

  fun parsePhylipInterleaved (alpha : BioSeq.alphabet, limits : BioLimits.limits,
                              textLen : int, lines : (int * string) list) : msa =
    let
      val (ntax, nchar, afterHdr) = parsePhylipHeader lines
      val () = checkSeqLimit (limits, nchar, NONE)
      val () = checkPhylipHeaderBounds (ntax, nchar, textLen)
      val nonBlank =
        List.filter (fn (_, s) => Ascii.trim s <> "") afterHdr
      val nLines = List.length nonBlank
      val () =
        if nLines < ntax then
          failBio (BioError.Format, "TRUNCATED_PHYLIP",
                   "PHYLIP interleaved has fewer lines than ntax", NONE)
        else ()
      val singleBlock = (nLines = ntax)
      val lineVec = Vector.fromList nonBlank
      val ids = Array.array (ntax, "")
      val initCap = Int.min (nchar, 256)
      val bufs = Array.tabulate (ntax, fn _ => CharBuf.new initCap)
      val () =
        let
          fun readFirst i =
            if i >= ntax then ()
            else
              let
                val (lno, line) = Vector.sub (lineVec, i)
                val (id, chunk) = splitPhylipTaxonLine (line, nchar, singleBlock, lno)
                val () = Array.update (ids, i, id)
                val () = CharBuf.pushString (Array.sub (bufs, i), chunk)
              in
                readFirst (i + 1)
              end
        in
          readFirst 0
        end
      fun readBlocks (pos : int) : unit =
        if pos >= nLines then ()
        else if pos + ntax > nLines then
          failBio (BioError.Format, "TRUNCATED_PHYLIP_BLOCK",
                   "incomplete interleaved PHYLIP block", NONE)
        else
          let
            fun step i =
              if i >= ntax then ()
              else
                let
                  val (lno, line) = Vector.sub (lineVec, pos + i)
                  val clean = stripAllSpaces line
                  val buf = Array.sub (bufs, i)
                in
                  CharBuf.pushString (buf, clean);
                  if CharBuf.length buf > nchar then
                    failBio (BioError.Format, "PHYLIP_SEQ_TOO_LONG",
                             "taxon '" ^ Array.sub (ids, i) ^ "' exceeds " ^ Int.toString nchar ^ " bases", SOME lno)
                  else step (i + 1)
                end
          in
            step 0;
            readBlocks (pos + ntax)
          end
      val () = readBlocks ntax
      val parsedRows =
        List.tabulate (ntax, fn i =>
          let
            val id = Array.sub (ids, i)
            val s = CharBuf.toString (Array.sub (bufs, i))
            val () =
              if String.size s <> nchar then
                failBio (BioError.Format, "PHYLIP_WIDTH_MISMATCH",
                         "taxon '" ^ id ^ "' length " ^ Int.toString (String.size s) ^ " <> " ^ Int.toString nchar, NONE)
              else ()
          in
            {id = id, description = NONE, aligned = BioSeq.fromString alpha s}
          end)
    in
      fromRows {alphabet = alpha, rows = parsedRows, meta = NONE}
    end

  fun parseStockholm (alpha : BioSeq.alphabet, limits : BioLimits.limits, lines : (int * string) list) : msa =
    let
      fun findHeader [] =
            failBio (BioError.Format, "MISSING_STOCKHOLM_HEADER", "missing '# STOCKHOLM' header", NONE)
        | findHeader ((lno, s) :: rest) =
            let val t = Ascii.trim s in
              if t = "" then findHeader rest
              else if Ascii.startsWith {prefix = "# STOCKHOLM", text = t} then rest
              else failBio (BioError.Format, "INVALID_STOCKHOLM_HEADER",
                            "expected '# STOCKHOLM 1.0' header", SOME lno)
            end
      val bodyLines = findHeader lines

      val gfRef : (string * string) list ref = ref []
      val gsRef : (string * string * string) list ref = ref []
      val gcOrderRef : string list ref = ref []
      val gcMapRef : CharBuf.t StringMap.map ref = ref StringMap.empty
      val grOrderRef : (string * string) list ref = ref []
      val grMapRef : CharBuf.t StringMap.map ref = ref StringMap.empty
      val seqOrderRef : string list ref = ref []
      val seqMapRef : CharBuf.t StringMap.map ref = ref StringMap.empty
      val sawTerminator = ref false

      fun appendSeq (seqMap : CharBuf.t StringMap.map ref, orderRef : string list ref,
                     key : string, chunk : string, lno : int) : unit =
        case StringMap.find (!seqMap, key) of
          SOME buf =>
            (CharBuf.pushString (buf, chunk);
             checkSeqLimit (limits, CharBuf.length buf, SOME lno))
        | NONE =>
            let
              val buf = CharBuf.new (String.size chunk)
            in
              checkSeqLimit (limits, String.size chunk, SOME lno);
              CharBuf.pushString (buf, chunk);
              seqMap := StringMap.insert (!seqMap, key, buf);
              orderRef := key :: !orderRef
            end

      fun appendGr (seqId : string, feat : string, chunk : string, lno : int) : unit =
        let
          val mapKey = seqId ^ "\000" ^ feat
        in
          case StringMap.find (!grMapRef, mapKey) of
            SOME buf =>
              (CharBuf.pushString (buf, chunk);
               checkSeqLimit (limits, CharBuf.length buf, SOME lno))
          | NONE =>
              let val buf = CharBuf.new (String.size chunk) in
                checkSeqLimit (limits, String.size chunk, SOME lno);
                CharBuf.pushString (buf, chunk);
                grMapRef := StringMap.insert (!grMapRef, mapKey, buf);
                grOrderRef := (seqId, feat) :: !grOrderRef
              end
        end

      fun process [] = ()
        | process ((lno, raw) :: rest) =
            let val t = Ascii.trim raw in
              if t = "" then process rest
              else if t = "//" then sawTerminator := true
              else if Ascii.startsWith {prefix = "#=GF", text = t} then
                let
                  val body = Ascii.trimLeft (String.extract (t, 4, NONE))
                  val (feat, txt) = splitFirstWhitespace body
                in
                  if feat = "" then
                    failBio (BioError.Format, "INVALID_STOCKHOLM_GF", "malformed #=GF line", SOME lno)
                  else
                    (gfRef := (feat, txt) :: !gfRef; process rest)
                end
              else if Ascii.startsWith {prefix = "#=GC", text = t} then
                let
                  val body = Ascii.trimLeft (String.extract (t, 4, NONE))
                  val (feat, txt) = splitFirstWhitespace body
                in
                  if feat = "" then
                    failBio (BioError.Format, "INVALID_STOCKHOLM_GC", "malformed #=GC line", SOME lno)
                  else
                    (appendSeq (gcMapRef, gcOrderRef, feat, stripAllSpaces txt, lno); process rest)
                end
              else if Ascii.startsWith {prefix = "#=GS", text = t} then
                let
                  val body = Ascii.trimLeft (String.extract (t, 4, NONE))
                  val (seqId, rest1) = splitFirstWhitespace body
                  val (feat, txt) = splitFirstWhitespace rest1
                in
                  if seqId = "" orelse feat = "" then
                    failBio (BioError.Format, "INVALID_STOCKHOLM_GS", "malformed #=GS line", SOME lno)
                  else
                    (gsRef := (seqId, feat, txt) :: !gsRef; process rest)
                end
              else if Ascii.startsWith {prefix = "#=GR", text = t} then
                let
                  val body = Ascii.trimLeft (String.extract (t, 4, NONE))
                  val (seqId, rest1) = splitFirstWhitespace body
                  val (feat, txt) = splitFirstWhitespace rest1
                in
                  if seqId = "" orelse feat = "" then
                    failBio (BioError.Format, "INVALID_STOCKHOLM_GR", "malformed #=GR line", SOME lno)
                  else
                    (appendGr (seqId, feat, stripAllSpaces txt, lno); process rest)
                end
              else if String.sub (t, 0) = #"#" then
                process rest
              else
                let
                  val (seqId, seqChunk) = splitFirstWhitespace t
                  val clean = stripAllSpaces seqChunk
                in
                  if seqId = "" then
                    failBio (BioError.Format, "INVALID_STOCKHOLM_ROW", "empty Stockholm sequence id", SOME lno)
                  else
                    (appendSeq (seqMapRef, seqOrderRef, seqId, clean, lno); process rest)
                end
            end
      val () = process bodyLines
      val () =
        if not (!sawTerminator) then
          failBio (BioError.Format, "MISSING_STOCKHOLM_END", "missing '//' Stockholm terminator", NONE)
        else ()
      val seqIds = List.rev (!seqOrderRef)
      val parsedRows =
        List.map (fn id =>
          let
            val s = CharBuf.toString (StringMap.lookup (!seqMapRef, id))
          in
            {id = id, description = NONE, aligned = BioSeq.fromString alpha s}
          end) seqIds
      val gcList =
        List.map (fn feat => (feat, CharBuf.toString (StringMap.lookup (!gcMapRef, feat))))
                 (List.rev (!gcOrderRef))
      val grList =
        List.map (fn (seqId, feat) =>
          (seqId, feat, CharBuf.toString (StringMap.lookup (!grMapRef, seqId ^ "\000" ^ feat))))
                 (List.rev (!grOrderRef))
      val meta : stockholm_meta = {
        gf = List.rev (!gfRef),
        gc = gcList,
        gs = List.rev (!gsRef),
        gr = grList
      }
    in
      fromRows {alphabet = alpha, rows = parsedRows, meta = SOME meta}
    end

  fun parseClustal (alpha : BioSeq.alphabet, limits : BioLimits.limits, lines : (int * string) list) : msa =
    let
      fun findHeader [] =
            failBio (BioError.Format, "MISSING_CLUSTAL_HEADER", "missing 'CLUSTAL' header", NONE)
        | findHeader ((lno, s) :: rest) =
            let val t = Ascii.trim s in
              if t = "" then findHeader rest
              else if Ascii.startsWith {prefix = "CLUSTAL", text = t}
                      orelse Ascii.startsWith {prefix = "MUSCLE", text = t}
                      orelse Ascii.startsWith {prefix = "PROBCONS", text = t}
                      orelse Ascii.startsWith {prefix = "T-COFFEE", text = t} then rest
              else failBio (BioError.Format, "INVALID_CLUSTAL_HEADER",
                            "expected Clustal header line starting with 'CLUSTAL'", SOME lno)
            end
      val bodyLines = findHeader lines
      val seqOrderRef : string list ref = ref []
      val seqMapRef : CharBuf.t StringMap.map ref = ref StringMap.empty

      fun isConservationLine (raw : string) : bool =
        let val n = String.size raw in
          n > 0 andalso Ascii.isSpace (String.sub (raw, 0))
        end

      fun process [] = ()
        | process ((lno, raw) :: rest) =
            let val t = Ascii.trim raw in
              if t = "" orelse isConservationLine raw then process rest
              else
                let val toks = splitWsTokens t in
                  case toks of
                    [id, chunk] =>
                      (case StringMap.find (!seqMapRef, id) of
                         SOME buf =>
                           (CharBuf.pushString (buf, chunk);
                            checkSeqLimit (limits, CharBuf.length buf, SOME lno))
                       | NONE =>
                           let val buf = CharBuf.new (String.size chunk) in
                             checkSeqLimit (limits, String.size chunk, SOME lno);
                             CharBuf.pushString (buf, chunk);
                             seqMapRef := StringMap.insert (!seqMapRef, id, buf);
                             seqOrderRef := id :: !seqOrderRef
                           end;
                       process rest)
                  | [id, chunk, countTok] =>
                      if isAllDigits countTok then
                        (case StringMap.find (!seqMapRef, id) of
                           SOME buf =>
                             (CharBuf.pushString (buf, chunk);
                              checkSeqLimit (limits, CharBuf.length buf, SOME lno))
                         | NONE =>
                             let val buf = CharBuf.new (String.size chunk) in
                               checkSeqLimit (limits, String.size chunk, SOME lno);
                               CharBuf.pushString (buf, chunk);
                               seqMapRef := StringMap.insert (!seqMapRef, id, buf);
                               seqOrderRef := id :: !seqOrderRef
                             end;
                         process rest)
                      else
                        failBio (BioError.Format, "INVALID_CLUSTAL_ROW",
                                 "unexpected trailing token in Clustal row", SOME lno)
                  | _ =>
                      failBio (BioError.Format, "INVALID_CLUSTAL_ROW",
                               "malformed Clustal alignment row", SOME lno)
                end
            end

      val () = process bodyLines
      val parsedRows =
        List.map (fn id =>
          {
            id = id,
            description = NONE,
            aligned = BioSeq.fromString alpha (CharBuf.toString (StringMap.lookup (!seqMapRef, id)))
          }) (List.rev (!seqOrderRef))
    in
      fromRows {alphabet = alpha, rows = parsedRows, meta = NONE}
    end

  fun parse {format : format, alphabet : BioSeq.alphabet, limits : BioLimits.limits} (text : string) : msa =
    let
      val () = BioLimits.validate limits
      val textLen = String.size text
      val () = checkRecordLimit (limits, textLen)
      val lines = splitLinesChecked (limits, text)
    in
      case format of
        AlignedFasta => parseAlignedFasta (alphabet, limits, lines)
      | PhylipSequential => parsePhylipSequential (alphabet, limits, textLen, lines)
      | PhylipInterleaved => parsePhylipInterleaved (alphabet, limits, textLen, lines)
      | Stockholm => parseStockholm (alphabet, limits, lines)
      | Clustal => parseClustal (alphabet, limits, lines)
    end
    handle exn => wrapExn NONE exn

  (* ---- Formatters ---- *)

  fun padRight (width : int, s : string) : string =
    let val n = String.size s in
      if n >= width then s
      else s ^ CharVector.tabulate (width - n, fn _ => #" ")
    end

  fun wrapLines (buf : CharBuf.t, width : int, s : string) : unit =
    let
      val n = String.size s
      fun go i =
        if i >= n then ()
        else
          let val take = Int.min (width, n - i) in
            CharBuf.pushSubstring (buf, Substring.substring (s, i, take));
            CharBuf.pushChar (buf, #"\n");
            go (i + take)
          end
    in
      if n = 0 then CharBuf.pushChar (buf, #"\n")
      else go 0
    end

  fun formatAlignedFasta (m : msa) : string =
    let
      val buf = CharBuf.new 256
      val () =
        Vector.app (fn (r : row) =>
          (CharBuf.pushChar (buf, #">");
           CharBuf.pushString (buf, #id r);
           (case #description r of
              SOME d => (CharBuf.pushChar (buf, #" "); CharBuf.pushString (buf, d))
            | NONE => ());
           CharBuf.pushChar (buf, #"\n");
           wrapLines (buf, 60, BioSeq.toString (#aligned r)))) (#rows m)
    in
      CharBuf.toString buf
    end

  fun formatPhylipId (id : string) : string =
    if String.size id < 10 then padRight (10, id)
    else id ^ " "

  fun formatPhylipSequential (m : msa) : string =
    let
      val buf = CharBuf.new 256
      val () = CharBuf.pushString (buf, " " ^ Int.toString (rowCount m) ^ " " ^ Int.toString (columnCount m) ^ "\n")
      val () =
        Vector.app (fn (r : row) =>
          (CharBuf.pushString (buf, formatPhylipId (#id r));
           CharBuf.pushString (buf, BioSeq.toString (#aligned r));
           CharBuf.pushChar (buf, #"\n"))) (#rows m)
    in
      CharBuf.toString buf
    end

  fun formatPhylipInterleaved (m : msa) : string =
    let
      val buf = CharBuf.new 256
      val w = columnCount m
      val blockW = 60
      val rowsVec = #rows m
      val () = CharBuf.pushString (buf, " " ^ Int.toString (rowCount m) ^ " " ^ Int.toString w ^ "\n")
      val idWidth =
        Vector.foldl (fn (r : row, mx) => Int.max (mx, String.size (#id r) + 1)) 10 rowsVec
      fun emitBlock (pos : int, first : bool) : unit =
        if pos >= w andalso not first then ()
        else
          let
            val take = Int.min (blockW, w - pos)
          in
            Vector.app (fn (r : row) =>
              let val s = BioSeq.toString (#aligned r) in
                if first then CharBuf.pushString (buf, padRight (idWidth, #id r))
                else ();
                if take > 0 then CharBuf.pushSubstring (buf, Substring.substring (s, pos, take)) else ();
                CharBuf.pushChar (buf, #"\n")
              end) rowsVec;
            if pos + take < w then
              (CharBuf.pushChar (buf, #"\n");
               emitBlock (pos + take, false))
            else ()
          end
    in
      emitBlock (0, true);
      CharBuf.toString buf
    end

  fun formatStockholm (m : msa) : string =
    let
      val buf = CharBuf.new 256
      val rowsVec = #rows m
      val maxId =
        Vector.foldl (fn (r : row, mx) => Int.max (mx, String.size (#id r))) 1 rowsVec
      val () = CharBuf.pushString (buf, "# STOCKHOLM 1.0\n")
      val () =
        case #meta m of
          NONE => ()
        | SOME ({gf, gs, ...}) =>
            (List.app (fn (feat, txt) =>
               CharBuf.pushString (buf, "#=GF " ^ feat ^ " " ^ txt ^ "\n")) gf;
             List.app (fn (sid, feat, txt) =>
               CharBuf.pushString (buf, "#=GS " ^ sid ^ " " ^ feat ^ " " ^ txt ^ "\n")) gs)
      val grBySeq =
        case #meta m of
          NONE => []
        | SOME ({gr, ...}) => gr
      val () =
        Vector.app (fn (r : row) =>
          (CharBuf.pushString (buf, padRight (maxId + 2, #id r));
           CharBuf.pushString (buf, BioSeq.toString (#aligned r));
           CharBuf.pushChar (buf, #"\n");
           List.app (fn (sid, feat, txt) =>
             if sid = #id r then
               CharBuf.pushString (buf, "#=GR " ^ sid ^ " " ^ feat ^ " " ^ txt ^ "\n")
             else ()) grBySeq)) rowsVec
      val () =
        case #meta m of
          NONE => ()
        | SOME ({gc, ...}) =>
            List.app (fn (feat, txt) =>
              CharBuf.pushString (buf, "#=GC " ^ padRight (Int.max (1, maxId - 3), feat) ^ " " ^ txt ^ "\n")) gc
      val () = CharBuf.pushString (buf, "//\n")
    in
      CharBuf.toString buf
    end

  fun formatClustal (m : msa) : string =
    let
      val buf = CharBuf.new 256
      val rowsVec = #rows m
      val nRows = Vector.length rowsVec
      val w = columnCount m
      val blockW = 60
      val maxId =
        Vector.foldl (fn (r : row, mx) => Int.max (mx, String.size (#id r))) 1 rowsVec
      val padW = maxId + 4
      val () = CharBuf.pushString (buf, "CLUSTAL W (1.83) multiple sequence alignment\n\n\n")
      fun colMark (col : int) : char =
        let
          val c0 = BioSeq.sub (#aligned (Vector.sub (rowsVec, 0)), col)
          fun allSame i =
            if i >= nRows then true
            else if BioSeq.sub (#aligned (Vector.sub (rowsVec, i)), col) = c0 then allSame (i + 1)
            else false
        in
          if not (isGapChar c0) andalso allSame 1 then #"*" else #" "
        end
      fun emitBlock (pos : int) : unit =
        if pos >= w andalso pos > 0 then ()
        else
          let
            val take = Int.min (blockW, w - pos)
            val () =
              Vector.app (fn (r : row) =>
                let val s = BioSeq.toString (#aligned r) in
                  CharBuf.pushString (buf, padRight (padW, #id r));
                  if take > 0 then CharBuf.pushSubstring (buf, Substring.substring (s, pos, take)) else ();
                  CharBuf.pushChar (buf, #"\n")
                end) rowsVec
            val () = CharBuf.pushString (buf, padRight (padW, ""))
            fun pushMarks k =
              if k >= take then ()
              else (CharBuf.pushChar (buf, colMark (pos + k)); pushMarks (k + 1))
            val () = pushMarks 0
            val () = CharBuf.pushString (buf, "\n\n")
          in
            if pos + take < w then emitBlock (pos + take) else ()
          end
    in
      emitBlock 0;
      CharBuf.toString buf
    end

  fun formatMsa (fmt : format) (m : msa) : string =
    (case fmt of
       AlignedFasta => formatAlignedFasta m
     | PhylipSequential => formatPhylipSequential m
     | PhylipInterleaved => formatPhylipInterleaved m
     | Stockholm => formatStockholm m
     | Clustal => formatClustal m)
    handle exn => wrapExn NONE exn
end
