(* HMMER3 Plan-7 Profile Hidden Markov Models: MSA construction, HMMER3/f
   codec, log-space Viterbi, Forward, Backward, posterior decoding, and
   Baum-Welch EM parameter refinement. *)

(* Implements: BIO_HMM *)
structure BioHmm :> BIO_HMM =
struct
  datatype state =
      StateMatch of int
    | StateInsert of int
    | StateDelete of int
    | StateFlankN
    | StateFlankC
    | StateFlankJ

  datatype score_mode =
      LocalUniHit
    | LocalMultiHit
    | GlocalUniHit

  type viterbi_result = {
    logOddsBits : real,
    path : state vector,
    seqStart : int,
    seqStop : int,
    modelStart : int,
    modelStop : int
  }

  type forward_backward_result = {
    forwardLogOddsBits : real,
    posteriorMatchProbs : real vector
  }

  type profile = {
    name : string,
    acc : string option,
    desc : string option,
    alphabet : BioSeq.alphabet,
    length : int,
    kAlpha : int,
    symbols : char vector,
    background : real vector,
    compo : real vector,
    ins0Emit : real vector,
    node0Trans : real vector, (* 7: B->M1, B->I0, B->D1, I0->M1, I0->I0, D0->M1, D0->D1 *)
    matEmit : real vector,    (* M * kAlpha *)
    insEmit : real vector,    (* M * kAlpha *)
    trans : real vector       (* M * 7: m->m, m->i, m->d, i->m, i->i, d->m, d->d *)
  }

  (* ---- Constants & Error Helpers ---- *)

  val negInf : real = ~1.0e300
  val negInfCut : real = ~1.0e200
  val ln2 : real = Math.ln 2.0

  fun failBio (kind : BioError.kind, code : string, msg : string) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | Subscript => failBio (BioError.Format, "SUBSCRIPT", "index out of bounds in BioHmm")
    | Size => failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds maximum vector/array size")
    | Overflow => failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in BioHmm")
    | _ => failBio (BioError.InvalidArgument, "INTERNAL_ERROR", "unexpected error in BioHmm")

  fun logAdd (a : real, b : real) : real =
    if a <= negInfCut then b
    else if b <= negInfCut then a
    else if a >= b then a + Special.log1p (Math.exp (b - a))
    else b + Special.log1p (Math.exp (a - b))

  fun safeLn (p : real) : real =
    if p <= 0.0 then negInf else Math.ln p

  (* ---- Alphabets & Robinson-Robinson Background ---- *)

  val proteinSymbols : char vector =
    Vector.fromList [
      #"A", #"C", #"D", #"E", #"F", #"G", #"H", #"I", #"K", #"L",
      #"M", #"N", #"P", #"Q", #"R", #"S", #"T", #"V", #"W", #"Y"
    ]

  val proteinBgRaw : real vector =
    Vector.fromList [
      0.0787945, 0.0151600, 0.0535222, 0.0668298, 0.0397062,
      0.0695071, 0.0229198, 0.0590092, 0.0594422, 0.0963728,
      0.0237718, 0.0414386, 0.0482904, 0.0395639, 0.0540978,
      0.0683364, 0.0540687, 0.0673417, 0.0114135, 0.0304133
    ]

  fun normalizeVec (v : real vector) : real vector =
    let
      val s = Vector.foldl (op +) 0.0 v
    in
      if s <= 0.0 then v else Vector.map (fn x => x / s) v
    end

  fun alphaSpec (alpha : BioSeq.alphabet) : int * char vector * real vector =
    case alpha of
      BioSeq.Dna =>
        (4, Vector.fromList [#"A", #"C", #"G", #"T"], Vector.fromList [0.25, 0.25, 0.25, 0.25])
    | BioSeq.Rna =>
        (4, Vector.fromList [#"A", #"C", #"G", #"U"], Vector.fromList [0.25, 0.25, 0.25, 0.25])
    | BioSeq.Protein =>
        (20, proteinSymbols, normalizeVec proteinBgRaw)
    | BioSeq.Custom =>
        failBio (BioError.Alphabet, "UNSUPPORTED_ALPHABET",
                 "BioHmm supports Dna, Rna, and Protein alphabets")

  fun symIndex (alpha : BioSeq.alphabet, c : char) : int =
    let val uc = Ascii.toUpperChar c in
      case alpha of
        BioSeq.Dna =>
          (case uc of #"A" => 0 | #"C" => 1 | #"G" => 2 | #"T" => 3 | _ => ~1)
      | BioSeq.Rna =>
          (case uc of #"A" => 0 | #"C" => 1 | #"G" => 2 | #"U" => 3 | _ => ~1)
      | BioSeq.Protein =>
          (case uc of
             #"A" => 0 | #"C" => 1 | #"D" => 2 | #"E" => 3 | #"F" => 4
           | #"G" => 5 | #"H" => 6 | #"I" => 7 | #"K" => 8 | #"L" => 9
           | #"M" => 10 | #"N" => 11 | #"P" => 12 | #"Q" => 13 | #"R" => 14
           | #"S" => 15 | #"T" => 16 | #"V" => 17 | #"W" => 18 | #"Y" => 19
           | _ => ~1)
      | BioSeq.Custom => ~1
    end

  fun isGapChar (c : char) : bool = c = #"-" orelse c = #"."

  fun ambiguousIndices (alpha : BioSeq.alphabet, c : char) : int list =
    let val uc = Ascii.toUpperChar c in
      case alpha of
        BioSeq.Dna =>
          (case uc of
             #"A" => [0] | #"C" => [1] | #"G" => [2] | #"T" => [3]
           | #"R" => [0, 2] | #"Y" => [1, 3] | #"S" => [1, 2] | #"W" => [0, 3]
           | #"K" => [2, 3] | #"M" => [0, 1] | #"B" => [1, 2, 3] | #"D" => [0, 2, 3]
           | #"H" => [0, 1, 3] | #"V" => [0, 1, 2] | #"N" => [0, 1, 2, 3]
           | _ => [])
      | BioSeq.Rna =>
          (case uc of
             #"A" => [0] | #"C" => [1] | #"G" => [2] | #"U" => [3]
           | #"R" => [0, 2] | #"Y" => [1, 3] | #"S" => [1, 2] | #"W" => [0, 3]
           | #"K" => [2, 3] | #"M" => [0, 1] | #"B" => [1, 2, 3] | #"D" => [0, 2, 3]
           | #"H" => [0, 1, 3] | #"V" => [0, 1, 2] | #"N" => [0, 1, 2, 3]
           | _ => [])
      | BioSeq.Protein =>
          let val idx = symIndex (alpha, uc) in
            if idx >= 0 then [idx]
            else case uc of
              #"B" => [2, 11]      (* D, N *)
            | #"Z" => [3, 13]      (* E, Q *)
            | #"J" => [7, 9]       (* I, L *)
            | #"X" => List.tabulate (20, fn i => i)
            | #"U" => [1]          (* SeCys -> C *)
            | #"O" => [8]          (* Pyl -> K *)
            | _ => []
          end
      | BioSeq.Custom => []
    end

  (* ---- MSA Construction ---- *)

  fun buildFromMsa {name : string, maxGapFrac : real, pseudocount : real} (m : BioMsa.msa) : profile =
    (let
       val () =
         if name = "" then
           failBio (BioError.InvalidArgument, "EMPTY_NAME", "buildFromMsa requires non-empty profile name")
         else ()
       val () =
         if Real.isNan maxGapFrac orelse maxGapFrac < 0.0 orelse maxGapFrac > 1.0 then
           failBio (BioError.InvalidArgument, "INVALID_GAP_FRAC", "maxGapFrac must be in [0.0, 1.0]")
         else ()
       val () =
         if not (Real.isFinite pseudocount) orelse pseudocount < 0.0 then
           failBio (BioError.InvalidArgument, "INVALID_PSEUDOCOUNT", "pseudocount must be finite and >= 0.0")
         else ()
       val alpha = BioMsa.alphabetOf m
       val (kAlpha, symbols, bg) = alphaSpec alpha
       val profs = BioMsa.columnProfiles m
       val nCols = Vector.length profs
       val matchColList =
         let
           fun collect (c, acc) =
             if c >= nCols then List.rev acc
             else
               let val cp = Vector.sub (profs, c) in
                 if #gapFraction cp <= maxGapFrac then collect (c + 1, c :: acc)
                 else collect (c + 1, acc)
               end
         in
           collect (0, [])
         end
       val matchCols = Vector.fromList matchColList
       val nMatch = Vector.length matchCols
       val () =
         if nMatch = 0 then
           failBio (BioError.InvalidArgument, "NO_MATCH_COLUMNS",
                    "no MSA columns survived maxGapFrac threshold")
         else ()

       val rows = BioMsa.rows m
       val nRows = Vector.length rows
       val rowStrs = Vector.tabulate (nRows, fn r => BioSeq.toString (#aligned (Vector.sub (rows, r))))

       fun countRegion (colStart : int, colStop : int) : real vector =
         let
           val arr = Array.array (kAlpha, 0.0)
           fun addCol c =
             if c >= colStop then ()
             else
               let
                 fun addRow r =
                   if r >= nRows then ()
                   else
                     let
                       val ch = String.sub (Vector.sub (rowStrs, r), c)
                       val idxs = if isGapChar ch then [] else ambiguousIndices (alpha, ch)
                     in
                       case idxs of
                         [] => ()
                       | [idx] => Array.update (arr, idx, Array.sub (arr, idx) + 1.0)
                       | many =>
                           let val w = 1.0 / Real.fromInt (List.length many) in
                             List.app (fn idx => Array.update (arr, idx, Array.sub (arr, idx) + w)) many
                           end;
                       addRow (r + 1)
                     end
               in
                 addRow 0;
                 addCol (c + 1)
               end
           val () = addCol colStart
           val total = Array.foldl (op +) 0.0 arr
           val effPseudo = if total <= 0.0 andalso pseudocount <= 0.0 then 1.0 else pseudocount
           val denom = total + effPseudo
         in
           Vector.tabulate (kAlpha, fn a =>
             let val b = Vector.sub (bg, a) in
               if denom <= 0.0 then b
               else (Array.sub (arr, a) + effPseudo * b) / denom
             end)
         end

       val ins0Emit = countRegion (0, Vector.sub (matchCols, 0))
       val matEmitArr = Array.array (nMatch * kAlpha, 0.0)
       val insEmitArr = Array.array (nMatch * kAlpha, 0.0)
       val compoArr = Array.array (kAlpha, 0.0)

       fun fillEmits k =
         if k >= nMatch then ()
         else
           let
             val mc = Vector.sub (matchCols, k)
             val nextMc = if k + 1 < nMatch then Vector.sub (matchCols, k + 1) else nCols
             val me = countRegion (mc, mc + 1)
             val ie =
               if k + 1 = nMatch then bg
               else countRegion (mc + 1, nextMc)
             val base = k * kAlpha
             fun copySym a =
               if a >= kAlpha then ()
               else
                 let val p = Vector.sub (me, a) in
                   Array.update (matEmitArr, base + a, p);
                   Array.update (insEmitArr, base + a, Vector.sub (ie, a));
                   Array.update (compoArr, a, Array.sub (compoArr, a) + p);
                   copySym (a + 1)
                 end
           in
             copySym 0;
             fillEmits (k + 1)
           end
       val () = fillEmits 0
       val compo = normalizeVec (Vector.tabulate (kAlpha, fn a =>
         Array.sub (compoArr, a) / Real.fromInt nMatch))

       (* Transitions *)
       val transArr = Array.array (nMatch * 7, 0.0)
       val tPrior = Real.max (0.05, pseudocount)

       fun countGapsBetween (r : int, c1 : int, c2 : int) : int =
         let
           val s = Vector.sub (rowStrs, r)
           fun go (c, acc) =
             if c >= c2 then acc
             else go (c + 1, if isGapChar (String.sub (s, c)) then acc else acc + 1)
         in
           go (c1 + 1, 0)
         end

       val bM1 = ref (0.95 * tPrior)
       val bD1 = ref (0.05 * tPrior)
       fun countB r =
         if r >= nRows then ()
         else
           let
             val ch = String.sub (Vector.sub (rowStrs, r), Vector.sub (matchCols, 0))
           in
             if isGapChar ch then bD1 := !bD1 + 1.0 else bM1 := !bM1 + 1.0;
             countB (r + 1)
           end
       val () = countB 0
       val bSum = !bM1 + !bD1
       val node0Trans = Vector.fromList [
         !bM1 / bSum, 0.0, !bD1 / bSum,
         0.5, 0.5,
         0.0, 0.0
       ]

       fun fillTrans k =
         if k >= nMatch then ()
         else
           let val base = k * 7 in
             if k = nMatch - 1 then
               (Array.update (transArr, base + 0, 1.0); (* M_M -> E *)
                Array.update (transArr, base + 1, 0.0);
                Array.update (transArr, base + 2, 0.0);
                Array.update (transArr, base + 3, 0.0);
                Array.update (transArr, base + 4, 0.0);
                Array.update (transArr, base + 5, 1.0); (* D_M -> E *)
                Array.update (transArr, base + 6, 0.0))
             else
               let
                 val mc = Vector.sub (matchCols, k)
                 val nextMc = Vector.sub (matchCols, k + 1)
                 val mm = ref (0.90 * tPrior)
                 val mi = ref (0.05 * tPrior)
                 val md = ref (0.05 * tPrior)
                 val im = ref (0.50 * tPrior)
                 val ii = ref (0.50 * tPrior)
                 val dm = ref (0.50 * tPrior)
                 val dd = ref (0.50 * tPrior)
                 fun iterR r =
                   if r >= nRows then ()
                   else
                     let
                       val s = Vector.sub (rowStrs, r)
                       val curIsM = not (isGapChar (String.sub (s, mc)))
                       val nextIsM = not (isGapChar (String.sub (s, nextMc)))
                       val insLen = countGapsBetween (r, mc, nextMc)
                     in
                       (if curIsM then
                          if insLen = 0 then
                            (if nextIsM then mm := !mm + 1.0 else md := !md + 1.0)
                          else
                            (mi := !mi + 1.0;
                             ii := !ii + Real.fromInt (insLen - 1);
                             im := !im + 1.0)
                        else
                          if insLen = 0 andalso not nextIsM then
                            dd := !dd + 1.0
                          else
                            dm := !dm + 1.0);
                       iterR (r + 1)
                     end
                 val () = iterR 0
                 val mSum = !mm + !mi + !md
                 val iSum = !im + !ii
                 val dSum = !dm + !dd
               in
                 Array.update (transArr, base + 0, !mm / mSum);
                 Array.update (transArr, base + 1, !mi / mSum);
                 Array.update (transArr, base + 2, !md / mSum);
                 Array.update (transArr, base + 3, !im / iSum);
                 Array.update (transArr, base + 4, !ii / iSum);
                 Array.update (transArr, base + 5, !dm / dSum);
                 Array.update (transArr, base + 6, !dd / dSum);
                 fillTrans (k + 1)
               end
           end
       val () = fillTrans 0
     in
       {
         name = name,
         acc = NONE,
         desc = NONE,
         alphabet = alpha,
         length = nMatch,
         kAlpha = kAlpha,
         symbols = symbols,
         background = bg,
         compo = compo,
         ins0Emit = ins0Emit,
         node0Trans = node0Trans,
         matEmit = Vector.tabulate (nMatch * kAlpha, fn i => Array.sub (matEmitArr, i)),
         insEmit = Vector.tabulate (nMatch * kAlpha, fn i => Array.sub (insEmitArr, i)),
         trans = Vector.tabulate (nMatch * 7, fn i => Array.sub (transArr, i))
       }
     end)
    handle ex => wrapExn ex

  fun nameOf (p : profile) : string = #name p
  fun alphabetOf (p : profile) : BioSeq.alphabet = #alphabet p
  fun modelLength (p : profile) : int = #length p

  (* ---- HMMER3/f .hmm Parser & Formatter ---- *)

  fun splitTokens (s : string) : string list =
    String.tokens Ascii.isSpace s

  fun parseProbToken (tok : string) : real =
    if tok = "*" then 0.0
    else
      case Real.fromString tok of
        NONE => failBio (BioError.Format, "INVALID_HMM_PROB", "invalid HMMER3 negative log-probability: " ^ tok)
      | SOME x =>
          if Real.isNan x orelse x < 0.0 then
            failBio (BioError.Format, "INVALID_HMM_PROB", "negative or NaN HMMER3 log-probability: " ^ tok)
          else Math.exp (~x)

  fun takeProbs (toks : string list, count : int, context : string) : real vector =
    let
      fun go (0, _, acc) = Vector.fromList (List.rev acc)
        | go (_, [], _) =
            failBio (BioError.Format, "TRUNCATED_HMM_ROW", "expected " ^ Int.toString count ^ " values in " ^ context)
        | go (n, t :: ts, acc) = go (n - 1, ts, parseProbToken t :: acc)
    in
      go (count, toks, [])
    end

  fun normOrKeep (v : real vector, fallback : real vector) : real vector =
    let val s = Vector.foldl (op +) 0.0 v in
      if s <= 0.0 then fallback else Vector.map (fn x => x / s) v
    end

  fun normSliceOrZero (v : real vector, indices : int list) : real vector =
    let
      val arr = Array.tabulate (Vector.length v, fn i => Vector.sub (v, i))
      val s = List.foldl (fn (i, a) => a + Array.sub (arr, i)) 0.0 indices
      val () =
        if s > 0.0 then
          List.app (fn i => Array.update (arr, i, Array.sub (arr, i) / s)) indices
        else ()
    in
      Vector.tabulate (Vector.length v, fn i => Array.sub (arr, i))
    end

  fun checkLineLimit (lim : BioLimits.limits, line : string) : unit =
    case #maxLineBytes lim of
      NONE => ()
    | SOME cap =>
        if String.size line > cap then
          failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                   "HMMER3 line exceeds maxLineBytes (" ^ Int.toString cap ^ ")")
        else ()

  fun checkHeaderLimit (lim : BioLimits.limits, bytes : int) : unit =
    case #maxHeaderBytes lim of
      NONE => ()
    | SOME cap =>
        if IntInf.> (IntInf.fromInt bytes, cap) then
          failBio (BioError.LimitExceeded, "HEADER_LIMIT_EXCEEDED",
                   "HMMER3 header exceeds maxHeaderBytes (" ^ IntInf.toString cap ^ ")")
        else ()

  fun checkRecordLimit (lim : BioLimits.limits, bytes : int) : unit =
    case #maxRecordBytes lim of
      NONE => ()
    | SOME cap =>
        if IntInf.> (IntInf.fromInt bytes, cap) then
          failBio (BioError.LimitExceeded, "RECORD_LIMIT_EXCEEDED",
                   "HMMER3 record exceeds maxRecordBytes (" ^ IntInf.toString cap ^ ")")
        else ()

  fun parseHmmer3 (lim : BioLimits.limits) (text : string) : profile list =
    (let
       val () = BioLimits.validate lim
       val rawLines = String.fields (fn c => c = #"\n") text
       val lines = List.map (fn l =>
         let val n = String.size l in
           if n > 0 andalso String.sub (l, n - 1) = #"\r" then String.substring (l, 0, n - 1)
           else l
         end) rawLines

       fun parseOne (restLines : string list) : (profile * string list) option =
         let
           fun skipBlank [] = []
             | skipBlank (l :: ls) =
                 if Ascii.trim l = "" then skipBlank ls else l :: ls
         in
           case skipBlank restLines of
             [] => NONE
           | hdr :: ls =>
               let
                 val () = checkLineLimit (lim, hdr)
                 val hdrTrim = Ascii.trim hdr
                 val () =
                   if not (Ascii.startsWith {prefix = "HMMER3/", text = hdrTrim}) then
                     failBio (BioError.Format, "INVALID_HMMER3_MAGIC",
                              "expected HMMER3/ header, got: " ^ hdrTrim)
                   else ()
                 val nameOpt = ref (NONE : string option)
                 val accOpt = ref (NONE : string option)
                 val descOpt = ref (NONE : string option)
                 val lengOpt = ref (NONE : int option)
                 val alphOpt = ref (NONE : BioSeq.alphabet option)
                 val headerBytes = ref (String.size hdr + 1)
                 val recordBytes = ref (String.size hdr + 1)
                 val () = checkRecordLimit (lim, !recordBytes)

                 fun readHeader [] =
                       failBio (BioError.Format, "MISSING_HMM_SECTION", "unexpected EOF before HMM section")
                   | readHeader (l :: tail) =
                       let
                         val () = checkLineLimit (lim, l)
                         val () = headerBytes := !headerBytes + String.size l + 1
                         val () = checkHeaderLimit (lim, !headerBytes)
                         val () = recordBytes := !recordBytes + String.size l + 1
                         val () = checkRecordLimit (lim, !recordBytes)
                         val toks = splitTokens l
                       in
                         case toks of
                           [] => readHeader tail
                         | tag :: args =>
                             if tag = "HMM" then (args, tail)
                             else
                               let
                                 val restVal = Ascii.trim (String.extract (Ascii.trim l, String.size tag, NONE))
                               in
                                 (case tag of
                                    "NAME" => nameOpt := SOME restVal
                                  | "ACC" => accOpt := SOME restVal
                                  | "DESC" => descOpt := SOME restVal
                                  | "LENG" =>
                                      let
                                        val parsed =
                                          Int.fromString restVal
                                          handle Overflow =>
                                            failBio (BioError.Format, "INVALID_LENG", "LENG integer overflow: " ^ restVal)
                                      in
                                        case parsed of
                                          SOME n =>
                                            if n <= 0 then
                                              failBio (BioError.Format, "INVALID_LENG", "LENG must be > 0")
                                            else lengOpt := SOME n
                                        | NONE =>
                                            failBio (BioError.Format, "INVALID_LENG", "invalid LENG: " ^ restVal)
                                      end
                                  | "ALPH" =>
                                      let val low = Ascii.toLower restVal in
                                        if low = "amino" then alphOpt := SOME BioSeq.Protein
                                        else if low = "dna" then alphOpt := SOME BioSeq.Dna
                                        else if low = "rna" then alphOpt := SOME BioSeq.Rna
                                        else failBio (BioError.Alphabet, "INVALID_ALPH", "unknown ALPH: " ^ restVal)
                                      end
                                  | "//" =>
                                      failBio (BioError.Format, "PREMATURE_END", "unexpected // before HMM body")
                                  | _ => ());
                                 readHeader tail
                               end
                       end

                 val (hmmHdrToks, afterHmm) = readHeader ls
                 val pName =
                   case !nameOpt of
                     SOME n => if n = "" then failBio (BioError.Format, "EMPTY_NAME", "empty NAME") else n
                   | NONE => failBio (BioError.Format, "MISSING_NAME", "missing NAME in HMMER3 profile")
                 val nMatch =
                   case !lengOpt of
                     SOME n => n
                   | NONE => failBio (BioError.Format, "MISSING_LENG", "missing LENG in HMMER3 profile")
                 val () =
                   case #maxSequenceBytes lim of
                     NONE => ()
                   | SOME cap =>
                       if IntInf.> (IntInf.fromInt nMatch, cap) then
                         failBio (BioError.LimitExceeded, "LENG_LIMIT_EXCEEDED", "HMM LENG exceeds maxSequenceBytes")
                       else ()
                 val alpha =
                   case !alphOpt of
                     SOME a => a
                   | NONE => failBio (BioError.Format, "MISSING_ALPH", "missing ALPH in HMMER3 profile")
                 val (kAlpha, symbols, bg) = alphaSpec alpha
                 val () =
                   if List.length hmmHdrToks <> kAlpha then
                     failBio (BioError.Format, "HMM_ALPH_MISMATCH",
                              "HMM header symbol count does not match alphabet")
                   else
                     ListPair.app (fn (tok, ch) =>
                       if Ascii.toUpper tok <> String.str ch then
                         failBio (BioError.Format, "HMM_SYMBOL_ORDER",
                                  "expected HMM symbol " ^ String.str ch ^ ", got " ^ tok)
                       else ()) (hmmHdrToks, Vector.foldr (op ::) [] symbols)

                 fun nextNonBlank [] =
                       failBio (BioError.Format, "TRUNCATED_HMM", "unexpected EOF in HMM body")
                   | nextNonBlank (l :: tail) =
                       let
                         val () = checkLineLimit (lim, l)
                         val () = recordBytes := !recordBytes + String.size l + 1
                         val () = checkRecordLimit (lim, !recordBytes)
                         val toks = splitTokens l
                       in
                         if List.null toks then nextNonBlank tail else (toks, tail)
                       end

                 (* Transition label line *)
                 val (_, ls1) = nextNonBlank afterHmm

                 (* COMPO line + I_0 line + node 0 trans line *)
                 val (compoToks, ls2) = nextNonBlank ls1
                 val compoRaw =
                   case compoToks of
                     "COMPO" :: rest => takeProbs (rest, kAlpha, "COMPO")
                   | _ => failBio (BioError.Format, "MISSING_COMPO", "expected COMPO line")
                 val compo = normOrKeep (compoRaw, bg)

                 val (ins0Toks, ls3) = nextNonBlank ls2
                 val ins0Emit = normOrKeep (takeProbs (ins0Toks, kAlpha, "I0"), bg)

                 val (tr0Toks, ls4) = nextNonBlank ls3
                 val tr0Raw = takeProbs (tr0Toks, 7, "node 0 transitions")
                 val tr0 = normSliceOrZero (normSliceOrZero (tr0Raw, [0, 1, 2]), [3, 4])

                 val availBodyLines = List.length ls4
                 val () =
                   if nMatch > availBodyLines div 3 then
                     failBio (BioError.Format, "TRUNCATED_HMM",
                              "HMM LENG (" ^ Int.toString nMatch ^ ") exceeds available HMM body lines")
                   else ()

                 val matEmitArr = Array.array (nMatch * kAlpha, 0.0)
                 val insEmitArr = Array.array (nMatch * kAlpha, 0.0)
                 val transArr = Array.array (nMatch * 7, 0.0)

                 fun readNodes (k, curLs) =
                   if k > nMatch then curLs
                   else
                     let
                       val (mToks, lNext1) = nextNonBlank curLs
                       val mVec =
                         case mToks of
                           idxTok :: rest =>
                             let
                               val parsedIdx =
                                 Int.fromString idxTok
                                 handle Overflow =>
                                   failBio (BioError.Format, "INVALID_NODE_INDEX",
                                            "node index integer overflow: " ^ idxTok)
                             in
                               case parsedIdx of
                                 SOME idx =>
                                   if idx <> k then
                                     failBio (BioError.Format, "NODE_INDEX_MISMATCH",
                                              "expected node " ^ Int.toString k ^ ", got " ^ idxTok)
                                   else normOrKeep (takeProbs (rest, kAlpha, "match node " ^ idxTok), bg)
                               | NONE =>
                                   failBio (BioError.Format, "INVALID_NODE_INDEX",
                                            "invalid node index: " ^ idxTok)
                             end
                         | [] => failBio (BioError.Format, "TRUNCATED_HMM", "missing match row")
                       val (iToks, lNext2) = nextNonBlank lNext1
                       val iVec = normOrKeep (takeProbs (iToks, kAlpha, "insert node " ^ Int.toString k), bg)
                       val (tToks, lNext3) = nextNonBlank lNext2
                       val tRaw = takeProbs (tToks, 7, "transitions node " ^ Int.toString k)
                       val tNorm =
                         if k = nMatch then
                           normSliceOrZero (normSliceOrZero (tRaw, [0, 1]), [3, 4])
                         else
                           normSliceOrZero (normSliceOrZero (normSliceOrZero (tRaw, [0, 1, 2]), [3, 4]), [5, 6])
                       val eBase = (k - 1) * kAlpha
                       val tBase = (k - 1) * 7
                       fun copyE a =
                         if a >= kAlpha then ()
                         else (Array.update (matEmitArr, eBase + a, Vector.sub (mVec, a));
                               Array.update (insEmitArr, eBase + a, Vector.sub (iVec, a));
                               copyE (a + 1))
                       fun copyT j =
                         if j >= 7 then ()
                         else (Array.update (transArr, tBase + j, Vector.sub (tNorm, j));
                               copyT (j + 1))
                     in
                       copyE 0;
                       copyT 0;
                       readNodes (k + 1, lNext3)
                     end

                 val afterNodes = readNodes (1, ls4)
                 val (endToks, afterEnd) = nextNonBlank afterNodes
                 val () =
                   case endToks of
                     ["//"] => ()
                   | _ => failBio (BioError.Format, "MISSING_RECORD_END", "expected '//' after node " ^ Int.toString nMatch)

                 val prof : profile = {
                   name = pName,
                   acc = !accOpt,
                   desc = !descOpt,
                   alphabet = alpha,
                   length = nMatch,
                   kAlpha = kAlpha,
                   symbols = symbols,
                   background = bg,
                   compo = compo,
                   ins0Emit = ins0Emit,
                   node0Trans = tr0,
                   matEmit = Vector.tabulate (nMatch * kAlpha, fn i => Array.sub (matEmitArr, i)),
                   insEmit = Vector.tabulate (nMatch * kAlpha, fn i => Array.sub (insEmitArr, i)),
                   trans = Vector.tabulate (nMatch * 7, fn i => Array.sub (transArr, i))
                 }
               in
                 SOME (prof, afterEnd)
               end
         end

       fun parseAll (ls, acc) =
         case parseOne ls of
           NONE => List.rev acc
         | SOME (p, rest) => parseAll (rest, p :: acc)
     in
       parseAll (lines, [])
     end)
    handle ex => wrapExn ex

  fun fmtNegLn (p : real) : string =
    if not (Real.isFinite p) orelse p <= 0.0 then "*"
    else
      let
        val v = if p >= 1.0 then 0.0 else ~(Math.ln p)
      in
        if not (Real.isFinite v) then "*"
        else if v <= 0.0 then "0.00000"
        else Real.fmt (StringCvt.FIX (SOME 5)) v
      end

  fun padLeft (w : int, s : string) : string =
    let val n = String.size s in
      if n >= w then s else CharVector.tabulate (w - n, fn _ => #" ") ^ s
    end

  fun formatHmmer3 (p : profile) : string =
    (let
       val buf = CharBuf.new 4096
       fun line s = (CharBuf.pushString (buf, s); CharBuf.pushChar (buf, #"\n"))
       val alphaName =
         case #alphabet p of
           BioSeq.Protein => "amino"
         | BioSeq.Dna => "dna"
         | BioSeq.Rna => "rna"
         | BioSeq.Custom => "amino"
       val () = line "HMMER3/f [Rune BioHmm 1.0]"
       val () = line ("NAME  " ^ #name p)
       val () = case #acc p of SOME a => line ("ACC   " ^ a) | NONE => ()
       val () = case #desc p of SOME d => line ("DESC  " ^ d) | NONE => ()
       val () = line ("LENG  " ^ Int.toString (#length p))
       val () = line ("ALPH  " ^ alphaName)
       val () = line "RF    no"
       val () = line "MM    no"
       val () = line "CONS  no"
       val () = line "CS    no"
       val () = line "MAP   no"

       val symHeader =
         "HMM          " ^
         String.concatWith "        " (Vector.foldr (fn (c, acc) => String.str c :: acc) [] (#symbols p))
       val () = line symHeader
       val () = line "            m->m     m->i     m->d     i->m     i->i     d->m     d->d"

       fun fmtRow (prefix : string, v : real vector, off : int, count : int) : string =
         let
           fun cols j =
             if j >= count then []
             else padLeft (8, fmtNegLn (Vector.sub (v, off + j))) :: cols (j + 1)
         in
           padLeft (7, prefix) ^ "  " ^ String.concatWith " " (cols 0)
         end

       val kA = #kAlpha p
       val () = line (fmtRow ("COMPO", #compo p, 0, kA))
       val () = line (fmtRow ("", #ins0Emit p, 0, kA))
       val () = line (fmtRow ("", #node0Trans p, 0, 7))

       fun emitNode k =
         if k > #length p then ()
         else
           let
             val eOff = (k - 1) * kA
             val tOff = (k - 1) * 7
           in
             line (fmtRow (Int.toString k, #matEmit p, eOff, kA));
             line (fmtRow ("", #insEmit p, eOff, kA));
             line (fmtRow ("", #trans p, tOff, 7));
             emitNode (k + 1)
           end
       val () = emitNode 1
       val () = line "//"
     in
       CharBuf.toString buf
     end)
    handle ex => wrapExn ex

  (* ---- Plan-7 Sequence Preparation & Log-Space Parameter Cache ---- *)

  type encoded_seq = {
    len : int,
    bgLog : real vector,      (* len *)
    matLog : real vector,     (* len * M *)
    insLog : real vector,     (* len * M *)
    symWeights : real vector  (* len * kAlpha, for Baum-Welch *)
  }

  fun encodeSeq (p : profile, seq : BioSeq.seq) : encoded_seq =
    let
      val sAlpha = BioSeq.alphabetOf seq
      val pAlpha = #alphabet p
      val () =
        if sAlpha <> pAlpha then
          failBio (BioError.Alphabet, "ALPHABET_MISMATCH",
                   "sequence alphabet does not match HMM profile alphabet")
        else ()
      val L = BioSeq.length seq
      val M = #length p
      val kA = #kAlpha p
      val bg = #background p
      val matE = #matEmit p
      val insE = #insEmit p

      val bgLogArr = Array.array (L, 0.0)
      val matLogArr = Array.array (L * M, negInf)
      val insLogArr = Array.array (L * M, negInf)
      val symWArr = Array.array (L * kA, 0.0)

      fun fillPos i =
        if i >= L then ()
        else
          let
            val ch = BioSeq.sub (seq, i)
            val idxs = ambiguousIndices (pAlpha, ch)
          in
            case idxs of
              [] =>
                failBio (BioError.Alphabet, "INVALID_RESIDUE",
                         "invalid or gap symbol '" ^ String.str ch ^ "' at position " ^ Int.toString i)
            | [sym] =>
                let
                  val b = Vector.sub (bg, sym)
                  val () = Array.update (bgLogArr, i, safeLn b)
                  val () = Array.update (symWArr, i * kA + sym, 1.0)
                  fun fillNode k =
                    if k >= M then ()
                    else
                      (Array.update (matLogArr, i * M + k, safeLn (Vector.sub (matE, k * kA + sym)));
                       Array.update (insLogArr, i * M + k, safeLn (Vector.sub (insE, k * kA + sym)));
                       fillNode (k + 1))
                in
                  fillNode 0;
                  fillPos (i + 1)
                end
            | many =>
                let
                  val w = 1.0 / Real.fromInt (List.length many)
                  val bSum = List.foldl (fn (sym, acc) => acc + Vector.sub (bg, sym)) 0.0 many
                  val () = Array.update (bgLogArr, i, safeLn (bSum * w))
                  val () = List.app (fn sym => Array.update (symWArr, i * kA + sym, w)) many
                  fun fillNode k =
                    if k >= M then ()
                    else
                      let
                        val mSum = List.foldl (fn (sym, acc) => acc + Vector.sub (matE, k * kA + sym)) 0.0 many
                        val iSum = List.foldl (fn (sym, acc) => acc + Vector.sub (insE, k * kA + sym)) 0.0 many
                      in
                        Array.update (matLogArr, i * M + k, safeLn (mSum * w));
                        Array.update (insLogArr, i * M + k, safeLn (iSum * w));
                        fillNode (k + 1)
                      end
                in
                  fillNode 0;
                  fillPos (i + 1)
                end
          end
      val () = fillPos 0
    in
      {
        len = L,
        bgLog = Vector.tabulate (L, fn i => Array.sub (bgLogArr, i)),
        matLog = Vector.tabulate (L * M, fn i => Array.sub (matLogArr, i)),
        insLog = Vector.tabulate (L * M, fn i => Array.sub (insLogArr, i)),
        symWeights = Vector.tabulate (L * kA, fn i => Array.sub (symWArr, i))
      }
    end

  type mode_params = {
    isGlocal : bool,
    isMulti : bool,
    logPf : real,         (* N->N, C->C, J->J *)
    logOneMinusPf : real, (* N->B, C->T, J->B *)
    logBM : real vector,  (* M: B -> M_k (0-based) *)
    logBD1 : real,        (* B -> D_1 (glocal only) *)
    logME : real vector,  (* M: M_k -> E *)
    logMM : real vector,  (* M: M_k -> M_{k+1} *)
    logMI : real vector,  (* M: M_k -> I_k *)
    logMD : real vector,  (* M: M_k -> D_{k+1} *)
    logIM : real vector,  (* M: I_k -> M_{k+1} (or E at k=M-1) *)
    logII : real vector,  (* M: I_k -> I_k *)
    logDM : real vector,  (* M: D_k -> M_{k+1} (or E at k=M-1) *)
    logDD : real vector,  (* M: D_k -> D_{k+1} *)
    logEJ : real,
    logEC : real,
    nullLogProb : real
  }

  fun buildModeParams (mode : score_mode, p : profile, es : encoded_seq) : mode_params =
    let
      val L = #len es
      val M = #length p
      val tr = #trans p
      val tr0 = #node0Trans p
      val (isGlocal, isMulti) =
        case mode of
          LocalUniHit => (false, false)
        | LocalMultiHit => (false, true)
        | GlocalUniHit => (true, false)

      val bgEmitSum = Vector.foldl (op +) 0.0 (#bgLog es)
      val nullLogProb =
        if L = 0 then bgEmitSum
        else
          let
            val p1 = Real.fromInt L / Real.fromInt (L + 1)
          in
            bgEmitSum + Real.fromInt L * Math.ln p1 + Math.ln (1.0 - p1)
          end

      val phases = if isMulti then 3 else 2
      val pf = if L = 0 then 0.0 else Real.fromInt L / Real.fromInt (L + phases)
      val logPf = safeLn pf
      val logOneMinusPf = safeLn (1.0 - pf)

      val logBM =
        if isGlocal then
          let
            val b0 = Vector.sub (tr0, 0)
            val b2 = Vector.sub (tr0, 2)
            val s = b0 + b2
            val pM1 = if s > 0.0 then b0 / s else 1.0
          in
            Vector.tabulate (M, fn k => if k = 0 then safeLn pM1 else negInf)
          end
        else
          let val denom = Real.fromInt (M * (M + 1)) in
            Vector.tabulate (M, fn k =>
              safeLn (Real.fromInt (2 * (M - k)) / denom))
          end

      val logBD1 =
        if isGlocal then
          let
            val b0 = Vector.sub (tr0, 0)
            val b2 = Vector.sub (tr0, 2)
            val s = b0 + b2
            val pD1 = if s > 0.0 then b2 / s else 0.0
          in
            safeLn pD1
          end
        else negInf

      val logME = Vector.tabulate (M, fn k =>
        if isGlocal then
          if k = M - 1 then safeLn (Vector.sub (tr, k * 7 + 0)) else negInf
        else
          safeLn (1.0 / Real.fromInt (M - k)))

      val logMM = Vector.tabulate (M, fn k =>
        if k = M - 1 then negInf
        else
          let val pKeep = if isGlocal then 1.0 else 1.0 - (1.0 / Real.fromInt (M - k)) in
            safeLn (pKeep * Vector.sub (tr, k * 7 + 0))
          end)

      val logMI = Vector.tabulate (M, fn k =>
        if isGlocal then safeLn (Vector.sub (tr, k * 7 + 1))
        else
          let val pKeep = 1.0 - (1.0 / Real.fromInt (M - k)) in
            safeLn (pKeep * Vector.sub (tr, k * 7 + 1))
          end)

      val logMD = Vector.tabulate (M, fn k =>
        if k = M - 1 then negInf
        else
          let val pKeep = if isGlocal then 1.0 else 1.0 - (1.0 / Real.fromInt (M - k)) in
            safeLn (pKeep * Vector.sub (tr, k * 7 + 2))
          end)

      val logIM = Vector.tabulate (M, fn k => safeLn (Vector.sub (tr, k * 7 + 3)))
      val logII = Vector.tabulate (M, fn k => safeLn (Vector.sub (tr, k * 7 + 4)))
      val logDM = Vector.tabulate (M, fn k =>
        if not isGlocal andalso k = M - 1 then negInf
        else safeLn (Vector.sub (tr, k * 7 + 5)))
      val logDD = Vector.tabulate (M, fn k =>
        if k = M - 1 then negInf else safeLn (Vector.sub (tr, k * 7 + 6)))

      val (logEJ, logEC) =
        if isMulti then (Math.ln 0.5, Math.ln 0.5) else (negInf, 0.0)
    in
      {
        isGlocal = isGlocal,
        isMulti = isMulti,
        logPf = logPf,
        logOneMinusPf = logOneMinusPf,
        logBM = logBM,
        logBD1 = logBD1,
        logME = logME,
        logMM = logMM,
        logMI = logMI,
        logMD = logMD,
        logIM = logIM,
        logII = logII,
        logDM = logDM,
        logDD = logDD,
        logEJ = logEJ,
        logEC = logEC,
        nullLogProb = nullLogProb
      }
    end

  (* ---- Viterbi ---- *)

  (* Backpointer codes:
     bpM: 0 = FromB, 1 = FromM(k-1), 2 = FromI(k-1), 3 = FromD(k-1)
     bpI: 0 = FromM(k), 1 = FromI(k)
     bpD: 0 = FromB (k=0), 1 = FromM(k-1), 2 = FromD(k-1)
     bpE: k >= 0 => FromM(k), ~1 => FromD(M-1)
     bpJ: 0 = FromJEmit, 1 = FromE
     bpB: 0 = FromN, 1 = FromJ
     bpC: 0 = FromCEmit, 1 = FromE *)

  fun viterbi (mode : score_mode) (p : profile, seq : BioSeq.seq) : viterbi_result =
    (let
       val es = encodeSeq (p, seq)
       val mp = buildModeParams (mode, p, es)
       val L = #len es
       val M = #length p
       val strides = L + 1

       val vN = Array.array (strides, negInf)
       val vB = Array.array (strides, negInf)
       val vE = Array.array (strides, negInf)
       val vJ = Array.array (strides, negInf)
       val vC = Array.array (strides, negInf)
       val vM = Array.array (strides * M, negInf)
       val vI = Array.array (strides * M, negInf)
       val vD = Array.array (strides * M, negInf)

       val bpB = Array.array (strides, ~1)
       val bpE = Array.array (strides, ~2)
       val bpJ = Array.array (strides, ~1)
       val bpC = Array.array (strides, ~1)
       val bpM = Array.array (strides * M, ~1)
       val bpI = Array.array (strides * M, ~1)
       val bpD = Array.array (strides * M, ~1)

       fun runSilent i =
         if #isGlocal mp then
           let
             val bVal = Array.sub (vN, i) + #logOneMinusPf mp
             val () = Array.update (vB, i, bVal)
             val () = Array.update (bpB, i, 0)
             val d1 = bVal + #logBD1 mp
             val () = Array.update (vD, i * M, d1)
             val () = Array.update (bpD, i * M, 0)
             fun fillD k =
               if k >= M then ()
               else
                 let
                   val cM = Array.sub (vM, i * M + (k - 1)) + Vector.sub (#logMD mp, k - 1)
                   val cD = Array.sub (vD, i * M + (k - 1)) + Vector.sub (#logDD mp, k - 1)
                 in
                   if cM >= cD then
                     (Array.update (vD, i * M + k, cM); Array.update (bpD, i * M + k, 1))
                   else
                     (Array.update (vD, i * M + k, cD); Array.update (bpD, i * M + k, 2));
                   fillD (k + 1)
                 end
             val () = fillD 1

             val eFromM = Array.sub (vM, i * M + (M - 1)) + Vector.sub (#logME mp, M - 1)
             val eFromD = Array.sub (vD, i * M + (M - 1)) + Vector.sub (#logDM mp, M - 1)
             val eFromI = Array.sub (vI, i * M + (M - 1)) + Vector.sub (#logIM mp, M - 1)
             val () =
               if eFromM >= eFromD andalso eFromM >= eFromI then
                 (Array.update (vE, i, eFromM); Array.update (bpE, i, M - 1))
               else if eFromD >= eFromI then
                 (Array.update (vE, i, eFromD); Array.update (bpE, i, ~1))
               else
                 (Array.update (vE, i, eFromI); Array.update (bpE, i, ~3))

             val cEmit =
               if i = 0 then negInf
               else Array.sub (vC, i - 1) + #logPf mp + Vector.sub (#bgLog es, i - 1)
             val cFromE = Array.sub (vE, i) + #logEC mp
           in
             if cFromE >= cEmit then
               (Array.update (vC, i, cFromE); Array.update (bpC, i, 1))
             else
               (Array.update (vC, i, cEmit); Array.update (bpC, i, 0))
           end
         else
           let
             fun fillD k =
               if k >= M then ()
               else
                 if k = 0 then
                   (Array.update (vD, i * M, negInf); fillD 1)
                 else
                   let
                     val cM = Array.sub (vM, i * M + (k - 1)) + Vector.sub (#logMD mp, k - 1)
                     val cD = Array.sub (vD, i * M + (k - 1)) + Vector.sub (#logDD mp, k - 1)
                   in
                     if cM >= cD then
                       (Array.update (vD, i * M + k, cM); Array.update (bpD, i * M + k, 1))
                     else
                       (Array.update (vD, i * M + k, cD); Array.update (bpD, i * M + k, 2));
                     fillD (k + 1)
                   end
             val () = fillD 0

             val bestE = ref negInf
             val bestEk = ref ~2
             fun scanE k =
               if k >= M then ()
               else
                 let val cand = Array.sub (vM, i * M + k) + Vector.sub (#logME mp, k) in
                   if cand > !bestE then (bestE := cand; bestEk := k) else ();
                   scanE (k + 1)
                 end
             val () = scanE 0
             val () = (Array.update (vE, i, !bestE); Array.update (bpE, i, !bestEk))

             val jEmit =
               if i = 0 orelse not (#isMulti mp) then negInf
               else Array.sub (vJ, i - 1) + #logPf mp + Vector.sub (#bgLog es, i - 1)
             val jFromE = Array.sub (vE, i) + #logEJ mp
             val () =
               if jFromE >= jEmit then
                 (Array.update (vJ, i, jFromE); Array.update (bpJ, i, 1))
               else
                 (Array.update (vJ, i, jEmit); Array.update (bpJ, i, 0))

             val bFromN = Array.sub (vN, i) + #logOneMinusPf mp
             val bFromJ = Array.sub (vJ, i) + #logOneMinusPf mp
             val () =
               if bFromN >= bFromJ then
                 (Array.update (vB, i, bFromN); Array.update (bpB, i, 0))
               else
                 (Array.update (vB, i, bFromJ); Array.update (bpB, i, 1))

             val cEmit =
               if i = 0 then negInf
               else Array.sub (vC, i - 1) + #logPf mp + Vector.sub (#bgLog es, i - 1)
             val cFromE = Array.sub (vE, i) + #logEC mp
           in
             if cFromE >= cEmit then
               (Array.update (vC, i, cFromE); Array.update (bpC, i, 1))
             else
               (Array.update (vC, i, cEmit); Array.update (bpC, i, 0))
           end

       val () = Array.update (vN, 0, 0.0)
       val () = runSilent 0

       fun step i =
         if i > L then ()
         else
           let
             val bgE = Vector.sub (#bgLog es, i - 1)
             val () = Array.update (vN, i, Array.sub (vN, i - 1) + #logPf mp + bgE)
             val bPrev = Array.sub (vB, i - 1)
             fun fillMI k =
               if k >= M then ()
               else
                 let
                   val mEmit = Vector.sub (#matLog es, (i - 1) * M + k)
                   val iEmit = Vector.sub (#insLog es, (i - 1) * M + k)
                   val cB = bPrev + Vector.sub (#logBM mp, k)
                   val (bestM, bestMTag) =
                     if k = 0 then (cB, 0)
                     else
                       let
                         val cM = Array.sub (vM, (i - 1) * M + (k - 1)) + Vector.sub (#logMM mp, k - 1)
                         val cI = Array.sub (vI, (i - 1) * M + (k - 1)) + Vector.sub (#logIM mp, k - 1)
                         val cD' = Array.sub (vD, (i - 1) * M + (k - 1)) + Vector.sub (#logDM mp, k - 1)
                       in
                         if cB >= cM andalso cB >= cI andalso cB >= cD' then (cB, 0)
                         else if cM >= cI andalso cM >= cD' then (cM, 1)
                         else if cI >= cD' then (cI, 2)
                         else (cD', 3)
                       end
                   val () = Array.update (vM, i * M + k, bestM + mEmit)
                   val () = Array.update (bpM, i * M + k, bestMTag)

                   val ciM = Array.sub (vM, (i - 1) * M + k) + Vector.sub (#logMI mp, k)
                   val ciI = Array.sub (vI, (i - 1) * M + k) + Vector.sub (#logII mp, k)
                 in
                   if ciM >= ciI then
                     (Array.update (vI, i * M + k, ciM + iEmit); Array.update (bpI, i * M + k, 0))
                   else
                     (Array.update (vI, i * M + k, ciI + iEmit); Array.update (bpI, i * M + k, 1));
                   fillMI (k + 1)
                 end
           in
             fillMI 0;
             runSilent i;
             step (i + 1)
           end
       val () = step 1

       val totalLogP = Array.sub (vC, L) + #logOneMinusPf mp
       val logOddsBits =
         if totalLogP <= negInfCut then negInf
         else (totalLogP - #nullLogProb mp) / ln2

       (* Traceback *)
       fun tbC (i, acc) =
         if i < 0 then acc
         else
           case Array.sub (bpC, i) of
             0 => if i = 0 then acc else tbC (i - 1, StateFlankC :: acc)
           | 1 => tbE (i, acc)
           | _ => acc
       and tbE (i, acc) =
         let val tag = Array.sub (bpE, i) in
           if tag >= 0 then tbM (i, tag, acc)
           else if tag = ~1 then tbD (i, M - 1, acc)
           else if tag = ~3 then tbI (i, M - 1, acc)
           else acc
         end
       and tbJ (i, acc) =
         case Array.sub (bpJ, i) of
           0 => if i = 0 then acc else tbJ (i - 1, StateFlankJ :: acc)
         | 1 => tbE (i, acc)
         | _ => acc
       and tbB (i, acc) =
         case Array.sub (bpB, i) of
           0 => tbN (i, acc)
         | 1 => tbJ (i, acc)
         | _ => acc
       and tbN (i, acc) =
         if i <= 0 then acc else tbN (i - 1, StateFlankN :: acc)
       and tbD (i, k, acc) =
         let val acc' = StateDelete (k + 1) :: acc in
           case Array.sub (bpD, i * M + k) of
             0 => tbB (i, acc')
           | 1 => tbM (i, k - 1, acc')
           | 2 => tbD (i, k - 1, acc')
           | _ => acc'
         end
       and tbM (i, k, acc) =
         if i <= 0 then acc
         else
           let val acc' = StateMatch (k + 1) :: acc in
             case Array.sub (bpM, i * M + k) of
               0 => tbB (i - 1, acc')
             | 1 => tbM (i - 1, k - 1, acc')
             | 2 => tbI (i - 1, k - 1, acc')
             | 3 => tbD (i - 1, k - 1, acc')
             | _ => acc'
           end
       and tbI (i, k, acc) =
         if i <= 0 then acc
         else
           let val acc' = StateInsert (k + 1) :: acc in
             case Array.sub (bpI, i * M + k) of
               0 => tbM (i - 1, k, acc')
             | 1 => tbI (i - 1, k, acc')
             | _ => acc'
           end

       val pathList = if totalLogP <= negInfCut then [] else tbC (L, [])
       val path = Vector.fromList pathList

       fun extractBounds ([], _, ss, se, ms, me) =
             (case ss of NONE => (0, 0, 0, 0) | SOME s0 => (s0, se, ms, me))
         | extractBounds (st :: rest, pos, ss, se, ms, me) =
             case st of
               StateMatch k =>
                 extractBounds (rest, pos + 1,
                   SOME (case ss of NONE => pos | SOME s0 => s0), pos + 1,
                   if ms = 0 then k else ms, k)
             | StateInsert k =>
                 extractBounds (rest, pos + 1,
                   SOME (case ss of NONE => pos | SOME s0 => s0), pos + 1,
                   if ms = 0 then k else ms, k)
             | StateDelete k =>
                 extractBounds (rest, pos,
                   SOME (case ss of NONE => pos | SOME s0 => s0), Int.max (se, pos),
                   if ms = 0 then k else ms, k)
             | _ =>
                 extractBounds (rest, pos + 1, ss, se, ms, me)
       val (seqStart, seqStop, modelStart, modelStop) = extractBounds (pathList, 0, NONE, 0, 0, 0)
     in
       {
         logOddsBits = logOddsBits,
         path = path,
         seqStart = seqStart,
         seqStop = seqStop,
         modelStart = modelStart,
         modelStop = modelStop
       }
     end)
    handle ex => wrapExn ex

  (* ---- Forward & Backward DP ---- *)

  type fwd_tables = {
    fN : real array,
    fB : real array,
    fE : real array,
    fJ : real array,
    fC : real array,
    fM : real array,
    fI : real array,
    fD : real array,
    logZ : real
  }

  fun runForward (mp : mode_params, es : encoded_seq, M : int) : fwd_tables =
    let
      val L = #len es
      val strides = L + 1
      val fN = Array.array (strides, negInf)
      val fB = Array.array (strides, negInf)
      val fE = Array.array (strides, negInf)
      val fJ = Array.array (strides, negInf)
      val fC = Array.array (strides, negInf)
      val fM = Array.array (strides * M, negInf)
      val fI = Array.array (strides * M, negInf)
      val fD = Array.array (strides * M, negInf)

      fun silent i =
        if #isGlocal mp then
          let
            val bVal = Array.sub (fN, i) + #logOneMinusPf mp
            val () = Array.update (fB, i, bVal)
            val () = Array.update (fD, i * M, bVal + #logBD1 mp)
            fun fillD k =
              if k >= M then ()
              else
                let
                  val v = logAdd (
                    Array.sub (fM, i * M + (k - 1)) + Vector.sub (#logMD mp, k - 1),
                    Array.sub (fD, i * M + (k - 1)) + Vector.sub (#logDD mp, k - 1))
                in
                  Array.update (fD, i * M + k, v);
                  fillD (k + 1)
                end
            val () = fillD 1
            val eVal = logAdd (
              logAdd (
                Array.sub (fM, i * M + (M - 1)) + Vector.sub (#logME mp, M - 1),
                Array.sub (fD, i * M + (M - 1)) + Vector.sub (#logDM mp, M - 1)),
              Array.sub (fI, i * M + (M - 1)) + Vector.sub (#logIM mp, M - 1))
            val () = Array.update (fE, i, eVal)
            val cEmit =
              if i = 0 then negInf
              else Array.sub (fC, i - 1) + #logPf mp + Vector.sub (#bgLog es, i - 1)
          in
            Array.update (fC, i, logAdd (cEmit, eVal + #logEC mp))
          end
        else
          let
            fun fillD k =
              if k >= M then ()
              else
                if k = 0 then (Array.update (fD, i * M, negInf); fillD 1)
                else
                  let
                    val v = logAdd (
                      Array.sub (fM, i * M + (k - 1)) + Vector.sub (#logMD mp, k - 1),
                      Array.sub (fD, i * M + (k - 1)) + Vector.sub (#logDD mp, k - 1))
                  in
                    Array.update (fD, i * M + k, v);
                    fillD (k + 1)
                  end
            val () = fillD 0
            fun sumE (k, acc) =
              if k >= M then acc
              else sumE (k + 1, logAdd (acc, Array.sub (fM, i * M + k) + Vector.sub (#logME mp, k)))
            val eVal = sumE (0, negInf)
            val () = Array.update (fE, i, eVal)
            val jEmit =
              if i = 0 orelse not (#isMulti mp) then negInf
              else Array.sub (fJ, i - 1) + #logPf mp + Vector.sub (#bgLog es, i - 1)
            val jVal = logAdd (jEmit, eVal + #logEJ mp)
            val () = Array.update (fJ, i, jVal)
            val bVal = logAdd (Array.sub (fN, i) + #logOneMinusPf mp,
                               jVal + #logOneMinusPf mp)
            val () = Array.update (fB, i, bVal)
            val cEmit =
              if i = 0 then negInf
              else Array.sub (fC, i - 1) + #logPf mp + Vector.sub (#bgLog es, i - 1)
          in
            Array.update (fC, i, logAdd (cEmit, eVal + #logEC mp))
          end

      val () = Array.update (fN, 0, 0.0)
      val () = silent 0

      fun step i =
        if i > L then ()
        else
          let
            val bgE = Vector.sub (#bgLog es, i - 1)
            val () = Array.update (fN, i, Array.sub (fN, i - 1) + #logPf mp + bgE)
            val bPrev = Array.sub (fB, i - 1)
            fun fillMI k =
              if k >= M then ()
              else
                let
                  val mEmit = Vector.sub (#matLog es, (i - 1) * M + k)
                  val iEmit = Vector.sub (#insLog es, (i - 1) * M + k)
                  val fromB = bPrev + Vector.sub (#logBM mp, k)
                  val mIn =
                    if k = 0 then fromB
                    else
                      logAdd (
                        logAdd (fromB, Array.sub (fM, (i - 1) * M + (k - 1)) + Vector.sub (#logMM mp, k - 1)),
                        logAdd (Array.sub (fI, (i - 1) * M + (k - 1)) + Vector.sub (#logIM mp, k - 1),
                                Array.sub (fD, (i - 1) * M + (k - 1)) + Vector.sub (#logDM mp, k - 1)))
                  val () = Array.update (fM, i * M + k, mIn + mEmit)
                  val iIn = logAdd (
                    Array.sub (fM, (i - 1) * M + k) + Vector.sub (#logMI mp, k),
                    Array.sub (fI, (i - 1) * M + k) + Vector.sub (#logII mp, k))
                  val () = Array.update (fI, i * M + k, iIn + iEmit)
                in
                  fillMI (k + 1)
                end
          in
            fillMI 0;
            silent i;
            step (i + 1)
          end
      val () = step 1
      val logZ = Array.sub (fC, L) + #logOneMinusPf mp
    in
      {fN = fN, fB = fB, fE = fE, fJ = fJ, fC = fC, fM = fM, fI = fI, fD = fD, logZ = logZ}
    end

  type bwd_tables = {
    bN : real array,
    bB : real array,
    bE : real array,
    bJ : real array,
    bC : real array,
    bM : real array,
    bI : real array,
    bD : real array,
    bMEmit : real array,
    bIEmit : real array
  }

  fun runBackward (mp : mode_params, es : encoded_seq, M : int) : bwd_tables =
    let
      val L = #len es
      val strides = L + 1
      val bN = Array.array (strides, negInf)
      val bB = Array.array (strides, negInf)
      val bE = Array.array (strides, negInf)
      val bJ = Array.array (strides, negInf)
      val bC = Array.array (strides, negInf)
      val bM = Array.array (strides * M, negInf)
      val bI = Array.array (strides * M, negInf)
      val bD = Array.array (strides * M, negInf)
      val bMEmit = Array.array (strides * M, negInf)
      val bIEmit = Array.array (strides * M, negInf)

      fun backStep i =
        if i < 0 then ()
        else
          let
            val hasNext = i < L
            val nextBg = if hasNext then Vector.sub (#bgLog es, i) else negInf
            val cVal =
              if i = L then #logOneMinusPf mp
              else Array.sub (bC, i + 1) + #logPf mp + nextBg
            val () = Array.update (bC, i, cVal)

            (* Emitting M and I for i >= 1 *)
            val () =
              if i >= 1 then ()
              else ()

            (* Note: in reverse topological order at step i:
               First compute bM[i, k] and bI[i, k] AFTER bD[i, k+1] and bE[i] are ready!
               Wait: bD[i, k] only needs bD[i, k+1] and bM_emit[i+1, k+1], NOT bM[i, k]!
               And bE[i] needs bC[i] (and bJ[i] in multi).
               In Local: bB[i] needs bM_emit[i+1, *], then bJ[i] needs bB[i] & bJ[i+1], then bE[i] needs bC[i] & bJ[i].
               In Glocal: bE[i] needs bC[i], then bD[i] needs bE[i] & bM_emit[i+1], then bB[i] needs bD[i,0] & bM_emit[i+1,0].
               In BOTH modes, bD[i] and bE[i] depend only on bC[i] and step i+1, so computing silent backward first gives bD[i] and bE[i], and THEN bM[i] and bI[i] use bD[i], bE[i], and step i+1! *)
            val () =
              if #isGlocal mp then
                let
                  val eVal = cVal + #logEC mp
                  val () = Array.update (bE, i, eVal)
                  val () = Array.update (bD, i * M + (M - 1), eVal + Vector.sub (#logDM mp, M - 1))
                  fun fillD k =
                    if k < 0 then ()
                    else
                      let
                        val toD = Array.sub (bD, i * M + (k + 1)) + Vector.sub (#logDD mp, k)
                        val toM =
                          if hasNext then Array.sub (bMEmit, (i + 1) * M + (k + 1)) + Vector.sub (#logDM mp, k)
                          else negInf
                      in
                        Array.update (bD, i * M + k, logAdd (toD, toM));
                        fillD (k - 1)
                      end
                  val () = fillD (M - 2)
                  val bFromD1 = Array.sub (bD, i * M) + #logBD1 mp
                  val bFromM1 =
                    if hasNext then Array.sub (bMEmit, (i + 1) * M) + Vector.sub (#logBM mp, 0)
                    else negInf
                  val bVal = logAdd (bFromD1, bFromM1)
                  val () = Array.update (bB, i, bVal)
                  val nEmit = if hasNext then Array.sub (bN, i + 1) + #logPf mp + nextBg else negInf
                in
                  Array.update (bN, i, logAdd (bVal + #logOneMinusPf mp, nEmit))
                end
              else
                let
                  fun sumB (k, acc) =
                    if k >= M then acc
                    else sumB (k + 1, logAdd (acc, Array.sub (bMEmit, (i + 1) * M + k) + Vector.sub (#logBM mp, k)))
                  val bVal = if hasNext then sumB (0, negInf) else negInf
                  val () = Array.update (bB, i, bVal)
                  val jEmit =
                    if hasNext andalso #isMulti mp then Array.sub (bJ, i + 1) + #logPf mp + nextBg
                    else negInf
                  val jVal = logAdd (bVal + #logOneMinusPf mp, jEmit)
                  val () = Array.update (bJ, i, jVal)
                  val eVal = logAdd (cVal + #logEC mp, jVal + #logEJ mp)
                  val () = Array.update (bE, i, eVal)
                  val () = Array.update (bD, i * M + (M - 1), negInf)
                  fun fillD k =
                    if k < 0 then ()
                    else
                      let
                        val toD = Array.sub (bD, i * M + (k + 1)) + Vector.sub (#logDD mp, k)
                        val toM =
                          if hasNext then Array.sub (bMEmit, (i + 1) * M + (k + 1)) + Vector.sub (#logDM mp, k)
                          else negInf
                      in
                        Array.update (bD, i * M + k, logAdd (toD, toM));
                        fillD (k - 1)
                      end
                  val () = fillD (M - 2)
                  val nEmit = if hasNext then Array.sub (bN, i + 1) + #logPf mp + nextBg else negInf
                in
                  Array.update (bN, i, logAdd (bVal + #logOneMinusPf mp, nEmit))
                end

            val () =
              if i >= 1 then
                let
                  val eVal = Array.sub (bE, i)
                  fun fillMI k =
                    if k < 0 then ()
                    else
                      let
                        val toE = eVal + Vector.sub (#logME mp, k)
                        val toD =
                          if k < M - 1 then Array.sub (bD, i * M + (k + 1)) + Vector.sub (#logMD mp, k)
                          else negInf
                        val toM =
                          if hasNext andalso k < M - 1 then
                            Array.sub (bMEmit, (i + 1) * M + (k + 1)) + Vector.sub (#logMM mp, k)
                          else negInf
                        val toI =
                          if hasNext then
                            Array.sub (bIEmit, (i + 1) * M + k) + Vector.sub (#logMI mp, k)
                          else negInf
                        val bm = logAdd (logAdd (toE, toD), logAdd (toM, toI))
                        val () = Array.update (bM, i * M + k, bm)
                        val () = Array.update (bMEmit, i * M + k, bm + Vector.sub (#matLog es, (i - 1) * M + k))

                        val iToE =
                          if k = M - 1 andalso #isGlocal mp then eVal + Vector.sub (#logIM mp, k)
                          else negInf
                        val iToM =
                          if hasNext andalso k < M - 1 then
                            Array.sub (bMEmit, (i + 1) * M + (k + 1)) + Vector.sub (#logIM mp, k)
                          else negInf
                        val iToI =
                          if hasNext then
                            Array.sub (bIEmit, (i + 1) * M + k) + Vector.sub (#logII mp, k)
                          else negInf
                        val bi = logAdd (iToE, logAdd (iToM, iToI))
                        val () = Array.update (bI, i * M + k, bi)
                        val () = Array.update (bIEmit, i * M + k, bi + Vector.sub (#insLog es, (i - 1) * M + k))
                      in
                        fillMI (k - 1)
                      end
                in
                  fillMI (M - 1)
                end
              else ()
          in
            backStep (i - 1)
          end
      val () = backStep L
    in
      {bN = bN, bB = bB, bE = bE, bJ = bJ, bC = bC, bM = bM, bI = bI, bD = bD, bMEmit = bMEmit, bIEmit = bIEmit}
    end

  fun forward (mode : score_mode) (p : profile, seq : BioSeq.seq) : real =
    (let
       val es = encodeSeq (p, seq)
       val mp = buildModeParams (mode, p, es)
       val fwd = runForward (mp, es, #length p)
       val logZ = #logZ fwd
     in
       if logZ <= negInfCut then negInf
       else (logZ - #nullLogProb mp) / ln2
     end)
    handle ex => wrapExn ex

  fun forwardBackward (mode : score_mode) (p : profile, seq : BioSeq.seq) : forward_backward_result =
    (let
       val es = encodeSeq (p, seq)
       val mp = buildModeParams (mode, p, es)
       val L = #len es
       val M = #length p
       val fwd = runForward (mp, es, M)
       val bwd = runBackward (mp, es, M)
       val logZ = #logZ fwd
       val bits =
         if logZ <= negInfCut then negInf
         else (logZ - #nullLogProb mp) / ln2
       val post = Vector.tabulate (L, fn t =>
         if logZ <= negInfCut then 0.0
         else
           let
             val i = t + 1
             fun sumK (k, acc) =
               if k >= M then acc
               else
                 let val lp = Array.sub (#fM fwd, i * M + k) + Array.sub (#bM bwd, i * M + k) - logZ in
                   if lp <= negInfCut then sumK (k + 1, acc)
                   else sumK (k + 1, acc + Math.exp lp)
                 end
             val v = sumK (0, 0.0)
           in
             if v < 0.0 then 0.0 else if v > 1.0 then 1.0 else v
           end)
     in
       {forwardLogOddsBits = bits, posteriorMatchProbs = post}
     end)
    handle ex => wrapExn ex

  (* ---- Baum-Welch EM Refinement ---- *)

  fun baumWelch {mode : score_mode, maxIters : int, tol : real}
                (initProf : profile, seqs : BioSeq.seq list)
      : {profile : profile, logLikelihood : real, iterations : int} =
    (let
       val () =
         if maxIters < 0 then
           failBio (BioError.InvalidArgument, "INVALID_MAX_ITERS", "baumWelch requires maxIters >= 0")
         else ()
       val () =
         if not (Real.isFinite tol) orelse tol < 0.0 then
           failBio (BioError.InvalidArgument, "INVALID_TOL", "baumWelch requires finite tol >= 0.0")
         else ()
       val () =
         if List.null seqs then
           failBio (BioError.InvalidArgument, "EMPTY_SEQS", "baumWelch requires at least one sequence")
         else ()

       val M = #length initProf
       val kA = #kAlpha initProf

       fun evalLL (p : profile) : real =
         List.foldl (fn (s, acc) =>
           let
             val es = encodeSeq (p, s)
             val mp = buildModeParams (mode, p, es)
             val fwd = runForward (mp, es, M)
           in
             acc + #logZ fwd
           end) 0.0 seqs

       fun emStep (p : profile) : profile * real =
         let
           val matAcc = Array.array (M * kA, 0.0)
           val insAcc = Array.array (M * kA, 0.0)
           val trAcc = Array.array (M * 7, 0.0)
           val bM1Acc = ref 0.0
           val bD1Acc = ref 0.0

           fun addExp (arr, idx, logProb) =
             if logProb <= negInfCut then ()
             else Array.update (arr, idx, Array.sub (arr, idx) + Math.exp logProb)

           fun accumSeq (s : BioSeq.seq, totalLL : real) : real =
             let
               val es = encodeSeq (p, s)
               val L = #len es
               val mp = buildModeParams (mode, p, es)
               val fwd = runForward (mp, es, M)
               val bwd = runBackward (mp, es, M)
               val logZ = #logZ fwd
             in
               if logZ <= negInfCut then totalLL + logZ
               else
                 let
                   (* Emissions and step transitions *)
                   fun iterI i =
                     if i > L then ()
                     else
                       let
                         (* Emitting states at i >= 1 *)
                         val () =
                           if i >= 1 then
                             let
                               val swBase = (i - 1) * kA
                               fun iterK k =
                                 if k >= M then ()
                                 else
                                   let
                                     val gm = Array.sub (#fM fwd, i * M + k) + Array.sub (#bM bwd, i * M + k) - logZ
                                     val gi = Array.sub (#fI fwd, i * M + k) + Array.sub (#bI bwd, i * M + k) - logZ
                                     val pm = if gm <= negInfCut then 0.0 else Math.exp gm
                                     val pi = if gi <= negInfCut then 0.0 else Math.exp gi
                                     fun addSym a =
                                       if a >= kA then ()
                                       else
                                         let val w = Vector.sub (#symWeights es, swBase + a) in
                                           if w > 0.0 then
                                             (Array.update (matAcc, k * kA + a, Array.sub (matAcc, k * kA + a) + pm * w);
                                              Array.update (insAcc, k * kA + a, Array.sub (insAcc, k * kA + a) + pi * w))
                                           else ();
                                           addSym (a + 1)
                                         end
                                   in
                                     addSym 0;
                                     iterK (k + 1)
                                   end
                             in
                               iterK 0
                             end
                           else ()

                         (* Silent transitions at i: B->M1/D1, M->D, D->D, I_M->E *)
                         val () =
                           if #isGlocal mp then
                             let
                               val fb = Array.sub (#fB fwd, i)
                               val () =
                                 if i < L then
                                   let val pbm1 = fb + Vector.sub (#logBM mp, 0) + Array.sub (#bMEmit bwd, (i + 1) * M) - logZ in
                                     if pbm1 > negInfCut then bM1Acc := !bM1Acc + Math.exp pbm1 else ()
                                   end
                                 else ()
                               val pbd1 = fb + #logBD1 mp + Array.sub (#bD bwd, i * M) - logZ
                               val () = if pbd1 > negInfCut then bD1Acc := !bD1Acc + Math.exp pbd1 else ()
                               val pmE = Array.sub (#fM fwd, i * M + (M - 1)) + Vector.sub (#logME mp, M - 1) + Array.sub (#bE bwd, i) - logZ
                               val () = addExp (trAcc, (M - 1) * 7 + 0, pmE)
                               val pimE = Array.sub (#fI fwd, i * M + (M - 1)) + Vector.sub (#logIM mp, M - 1) + Array.sub (#bE bwd, i) - logZ
                               val () = addExp (trAcc, (M - 1) * 7 + 3, pimE)
                             in
                               ()
                             end
                           else ()

                         fun iterSilentK k =
                           if k >= M - 1 then ()
                           else
                             let
                               val fmk = Array.sub (#fM fwd, i * M + k)
                               val fdk = Array.sub (#fD fwd, i * M + k)
                               val bdk1 = Array.sub (#bD bwd, i * M + (k + 1))
                               val () = addExp (trAcc, k * 7 + 2, fmk + Vector.sub (#logMD mp, k) + bdk1 - logZ)
                               val () = addExp (trAcc, k * 7 + 6, fdk + Vector.sub (#logDD mp, k) + bdk1 - logZ)
                             in
                               iterSilentK (k + 1)
                             end
                         val () = iterSilentK 0

                         (* Emitting core transitions i -> i + 1 *)
                         val () =
                           if i < L then
                             let
                               fun iterEmitK k =
                                 if k >= M then ()
                                 else
                                   let
                                     val fmk = Array.sub (#fM fwd, i * M + k)
                                     val fik = Array.sub (#fI fwd, i * M + k)
                                     val fdk = Array.sub (#fD fwd, i * M + k)
                                     val bi = Array.sub (#bIEmit bwd, (i + 1) * M + k)
                                   in
                                     addExp (trAcc, k * 7 + 1, fmk + Vector.sub (#logMI mp, k) + bi - logZ);
                                     addExp (trAcc, k * 7 + 4, fik + Vector.sub (#logII mp, k) + bi - logZ);
                                     if k < M - 1 then
                                       let val bm = Array.sub (#bMEmit bwd, (i + 1) * M + (k + 1)) in
                                         addExp (trAcc, k * 7 + 0, fmk + Vector.sub (#logMM mp, k) + bm - logZ);
                                         addExp (trAcc, k * 7 + 3, fik + Vector.sub (#logIM mp, k) + bm - logZ);
                                         addExp (trAcc, k * 7 + 5, fdk + Vector.sub (#logDM mp, k) + bm - logZ)
                                       end
                                     else ();
                                     iterEmitK (k + 1)
                                   end
                             in
                               iterEmitK 0
                             end
                           else ()
                       in
                         iterI (i + 1)
                       end
                   val () = iterI 0
                 in
                   totalLL + logZ
                 end
             end

           val curLL = List.foldl accumSeq 0.0 seqs

           val newMat = Array.array (M * kA, 0.0)
           val newIns = Array.array (M * kA, 0.0)
           val newTr = Array.array (M * 7, 0.0)
           val compoArr = Array.array (kA, 0.0)

           fun mStep k =
             if k >= M then ()
             else
               let
                 val eBase = k * kA
                 fun sumSlice (arr, off, len) =
                   let
                     fun go (j, s) = if j >= len then s else go (j + 1, s + Array.sub (arr, off + j))
                   in
                     go (0, 0.0)
                   end
                 val mSum = sumSlice (matAcc, eBase, kA)
                 val iSum = sumSlice (insAcc, eBase, kA)
                 fun updE a =
                   if a >= kA then ()
                   else
                     let
                       val mpVal =
                         if mSum > 1.0e~300 then Array.sub (matAcc, eBase + a) / mSum
                         else Vector.sub (#matEmit p, eBase + a)
                       val ipVal =
                         if iSum > 1.0e~300 then Array.sub (insAcc, eBase + a) / iSum
                         else Vector.sub (#insEmit p, eBase + a)
                     in
                       Array.update (newMat, eBase + a, mpVal);
                       Array.update (newIns, eBase + a, ipVal);
                       Array.update (compoArr, a, Array.sub (compoArr, a) + mpVal);
                       updE (a + 1)
                     end
                 val () = updE 0

                 val tBase = k * 7
                 val oldTr = #trans p
               in
                 (if k = M - 1 then
                    let
                      val mTot = Array.sub (trAcc, tBase + 0) + Array.sub (trAcc, tBase + 1)
                      val () =
                        if mode = GlocalUniHit andalso mTot > 1.0e~300 then
                          (Array.update (newTr, tBase + 0, Array.sub (trAcc, tBase + 0) / mTot);
                           Array.update (newTr, tBase + 1, Array.sub (trAcc, tBase + 1) / mTot))
                        else
                          (Array.update (newTr, tBase + 0, Vector.sub (oldTr, tBase + 0));
                           Array.update (newTr, tBase + 1, Vector.sub (oldTr, tBase + 1)))
                      val iTot = Array.sub (trAcc, tBase + 3) + Array.sub (trAcc, tBase + 4)
                    in
                      Array.update (newTr, tBase + 2, 0.0);
                      if iTot > 1.0e~300 then
                        (Array.update (newTr, tBase + 3, Array.sub (trAcc, tBase + 3) / iTot);
                         Array.update (newTr, tBase + 4, Array.sub (trAcc, tBase + 4) / iTot))
                      else
                        (Array.update (newTr, tBase + 3, Vector.sub (oldTr, tBase + 3));
                         Array.update (newTr, tBase + 4, Vector.sub (oldTr, tBase + 4)));
                      Array.update (newTr, tBase + 5, Vector.sub (oldTr, tBase + 5));
                      Array.update (newTr, tBase + 6, 0.0)
                    end
                  else
                    let
                      val mTot = Array.sub (trAcc, tBase + 0) + Array.sub (trAcc, tBase + 1) + Array.sub (trAcc, tBase + 2)
                      val iTot = Array.sub (trAcc, tBase + 3) + Array.sub (trAcc, tBase + 4)
                      val dTot = Array.sub (trAcc, tBase + 5) + Array.sub (trAcc, tBase + 6)
                    in
                      if mTot > 1.0e~300 then
                        (Array.update (newTr, tBase + 0, Array.sub (trAcc, tBase + 0) / mTot);
                         Array.update (newTr, tBase + 1, Array.sub (trAcc, tBase + 1) / mTot);
                         Array.update (newTr, tBase + 2, Array.sub (trAcc, tBase + 2) / mTot))
                      else
                        (Array.update (newTr, tBase + 0, Vector.sub (oldTr, tBase + 0));
                         Array.update (newTr, tBase + 1, Vector.sub (oldTr, tBase + 1));
                         Array.update (newTr, tBase + 2, Vector.sub (oldTr, tBase + 2)));
                      if iTot > 1.0e~300 then
                        (Array.update (newTr, tBase + 3, Array.sub (trAcc, tBase + 3) / iTot);
                         Array.update (newTr, tBase + 4, Array.sub (trAcc, tBase + 4) / iTot))
                      else
                        (Array.update (newTr, tBase + 3, Vector.sub (oldTr, tBase + 3));
                         Array.update (newTr, tBase + 4, Vector.sub (oldTr, tBase + 4)));
                      if dTot > 1.0e~300 then
                        (Array.update (newTr, tBase + 5, Array.sub (trAcc, tBase + 5) / dTot);
                         Array.update (newTr, tBase + 6, Array.sub (trAcc, tBase + 6) / dTot))
                      else
                        (Array.update (newTr, tBase + 5, Vector.sub (oldTr, tBase + 5));
                         Array.update (newTr, tBase + 6, Vector.sub (oldTr, tBase + 6)))
                    end);
                 mStep (k + 1)
               end
           val () = mStep 0

           val newNode0 =
             if mode = GlocalUniHit then
               let val bTot = !bM1Acc + !bD1Acc in
                 if bTot > 1.0e~300 then
                   Vector.fromList [
                     !bM1Acc / bTot, 0.0, !bD1Acc / bTot,
                     Vector.sub (#node0Trans p, 3), Vector.sub (#node0Trans p, 4), 0.0, 0.0
                   ]
                 else #node0Trans p
               end
             else #node0Trans p

           val newCompo = normalizeVec (Vector.tabulate (kA, fn a =>
             Array.sub (compoArr, a) / Real.fromInt M))

           val nextProf : profile = {
             name = #name p,
             acc = #acc p,
             desc = #desc p,
             alphabet = #alphabet p,
             length = M,
             kAlpha = kA,
             symbols = #symbols p,
             background = #background p,
             compo = newCompo,
             ins0Emit = #ins0Emit p,
             node0Trans = newNode0,
             matEmit = Vector.tabulate (M * kA, fn i => Array.sub (newMat, i)),
             insEmit = Vector.tabulate (M * kA, fn i => Array.sub (newIns, i)),
             trans = Vector.tabulate (M * 7, fn i => Array.sub (newTr, i))
           }
         in
           (nextProf, curLL)
         end

       fun loop (iter : int, curP : profile, prevLLOpt : real option) =
         if iter >= maxIters then
           let val finalLL = evalLL curP in
             {profile = curP, logLikelihood = finalLL, iterations = iter}
           end
         else
           let
             val (nextP, curLL) = emStep curP
           in
             case prevLLOpt of
               SOME prevLL =>
                 if curLL - prevLL <= tol then
                   {profile = curP, logLikelihood = curLL, iterations = iter}
                 else
                   loop (iter + 1, nextP, SOME curLL)
             | NONE =>
                 loop (iter + 1, nextP, SOME curLL)
           end
     in
       loop (0, initProf, NONE)
     end)
    handle ex => wrapExn ex
end
