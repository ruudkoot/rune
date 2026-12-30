(* Bidirectional columnar DataFrame bridges between lib/nlp, lib/nlp/speech,
   and lib/relation (Rel.t) (docs/plans/lib/nlp.md, M17).

   Implements: NLP_REL *)
structure NlpRel :> NLP_REL =
struct
  (* ---- Shared Typed Column Witnesses ---- *)

  val colDocId : int RelCol.col = RelCol.int "doc_id"
  val colSentId : int RelCol.col = RelCol.int "sent_id"
  val colTokenId : int RelCol.col = RelCol.int "token_id"
  val colForm : string RelCol.col = RelCol.string "form"
  val colLemma : string RelCol.col = RelCol.string "lemma"
  val colUpos : string RelCol.col = RelCol.string "upos"
  val colXpos : string RelCol.col = RelCol.string "xpos"
  val colFeats : string RelCol.col = RelCol.string "feats"
  val colHead : int RelCol.col = RelCol.int "head"
  val colDeprel : string RelCol.col = RelCol.string "deprel"
  val colStartByte : int RelCol.col = RelCol.int "start_byte"
  val colEndByte : int RelCol.col = RelCol.int "end_byte"
  val colLabel : string RelCol.col = RelCol.string "label"
  val colScore : real RelCol.col = RelCol.real "score"
  val colTerm : string RelCol.col = RelCol.string "term"
  val colNgram : string RelCol.col = RelCol.string "ngram"
  val colCount : int RelCol.col = RelCol.int "count"
  val colTfidf : real RelCol.col = RelCol.real "tfidf"
  val colLang : string RelCol.col = RelCol.string "lang"
  val colScript : string RelCol.col = RelCol.string "script"
  val colValid : bool RelCol.col = RelCol.bool "valid"
  val colSuggestions : string RelCol.col = RelCol.string "suggestions"
  val colSegmentId : int RelCol.col = RelCol.int "segment_id"
  val colStartSec : real RelCol.col = RelCol.real "start_sec"
  val colEndSec : real RelCol.col = RelCol.real "end_sec"
  val colSpeaker : string RelCol.col = RelCol.string "speaker"
  val colText : string RelCol.col = RelCol.string "text"

  (* Internal auxiliary witnesses *)
  val colSpaceAfter : bool RelCol.col = RelCol.bool "space_after"
  val colSentKey : string RelCol.col = RelCol.string "sent_key"
  val colConlluId : string RelCol.col = RelCol.string "conllu_id"
  val colDeps : string RelCol.col = RelCol.string "deps"
  val colMisc : string RelCol.col = RelCol.string "misc"
  val colStartToken : int RelCol.col = RelCol.int "start_token"
  val colEndToken : int RelCol.col = RelCol.int "end_token"
  val colIso639_3 : string RelCol.col = RelCol.string "iso639_3"

  (* ---- Error Wrapping & Formatting Helpers ---- *)

  fun failFmt (msg : string) : 'a =
    NlpError.fail (NlpError.Format, msg)

  fun wrapExn (exn : exn) : 'a =
    case exn of
      NlpError.Error _ => raise exn
    | SpeechError.Error {code = SpeechError.LimitExceeded, message} =>
        NlpError.fail (NlpError.LimitExceeded, message)
    | SpeechError.Error {message, ...} =>
        failFmt message
    | Rel.ColumnNotFound msg => failFmt ("missing column: " ^ msg)
    | Rel.LengthMismatch msg => failFmt ("column length mismatch: " ^ msg)
    | Rel.KeyConflict msg => failFmt ("key conflict: " ^ msg)
    | Rel.NaNKey msg => failFmt ("NaN key: " ^ msg)
    | Rel.SchemaError msg => failFmt ("schema error: " ^ msg)
    | Rel.ExecError msg => failFmt ("execution error: " ^ msg)
    | RelCol.TypeMismatch msg => failFmt ("column type mismatch: " ^ msg)
    | RelCol.NullValue msg => failFmt ("unexpected null value in column: " ^ msg)
    | Overflow => failFmt "integer overflow in NlpRel"
    | Subscript => failFmt "index out of bounds in NlpRel"
    | Size => NlpError.fail (NlpError.LimitExceeded, "vector size limit exceeded in NlpRel")
    | _ => raise exn

  fun formatKv (sep : string, kvSep : string, xs : (string * string) list) : string =
    case xs of
      [] => "_"
    | _ =>
        String.concatWith sep (List.map (fn (k, v) =>
          if v = "" andalso kvSep = "=" then k else k ^ kvSep ^ v) xs)

  fun parseKvList (what : string, sep : char, kvSep : char, s : string) : (string * string) list =
    if s = "" orelse s = "_" then []
    else
      let
        val segs = String.fields (fn c => c = sep) s
        fun splitPair seg =
          if seg = "" then
            failFmt ("empty entry in " ^ what ^ ": '" ^ s ^ "'")
          else
            let
              val m = String.size seg
              fun findSep i =
                if i >= m then NONE
                else if String.sub (seg, i) = kvSep then SOME i
                else findSep (i + 1)
            in
              case findSep 0 of
                SOME k =>
                  if k = 0 then
                    failFmt ("empty key in " ^ what ^ " entry '" ^ seg ^ "'")
                  else if kvSep = #":" andalso k + 1 >= m then
                    failFmt ("empty value in " ^ what ^ " entry '" ^ seg ^ "'")
                  else
                    (String.substring (seg, 0, k), String.substring (seg, k + 1, m - k - 1))
              | NONE =>
                  if kvSep = #":" then
                    failFmt ("invalid " ^ what ^ " entry '" ^ seg ^ "'")
                  else
                    (seg, "")
            end
      in
        List.map splitPair segs
      end

  fun parseExactInt (what : string, s : string) : int =
    let
      val n = String.size s
      fun allDigits i =
        if i >= n then n > 0
        else
          let val c = String.sub (s, i)
          in c >= #"0" andalso c <= #"9" andalso allDigits (i + 1) end
    in
      if not (allDigits 0) then
        failFmt ("invalid non-negative integer for " ^ what ^ ": '" ^ s ^ "'")
      else
        case Int.fromString s of
          SOME v => v
        | NONE => failFmt (what ^ " integer out of range: '" ^ s ^ "'")
    end

  fun parseConlluId (s : string) : NlpCorpus.conllu_id =
    let
      val n = String.size s
      fun findChar ch i =
        if i >= n then NONE
        else if String.sub (s, i) = ch then SOME i
        else findChar ch (i + 1)
    in
      case findChar #"-" 0 of
        SOME k =>
          let
            val lo = parseExactInt ("MWT start", String.substring (s, 0, k))
            val hi = parseExactInt ("MWT end", String.substring (s, k + 1, n - k - 1))
          in
            if lo < 1 orelse hi < lo then
              failFmt ("invalid CoNLL-U MWT id '" ^ s ^ "'")
            else
              NlpCorpus.MultiwordId (lo, hi)
          end
      | NONE =>
          (case findChar #"." 0 of
             SOME k =>
               let
                 val maj = parseExactInt ("empty node major", String.substring (s, 0, k))
                 val min = parseExactInt ("empty node minor", String.substring (s, k + 1, n - k - 1))
               in
                 if maj < 0 orelse min < 1 then
                   failFmt ("invalid CoNLL-U empty node id '" ^ s ^ "'")
                 else
                   NlpCorpus.EmptyId (maj, min)
               end
           | NONE =>
               let val i = parseExactInt ("CoNLL-U token id", s)
               in
                 if i < 1 then failFmt ("CoNLL-U token id must be >= 1: '" ^ s ^ "'")
                 else NlpCorpus.WordId i
               end)
    end

  fun hasSpaceAfterNo (misc : (string * string) list) : bool =
    List.exists (fn (k, v) => k = "SpaceAfter" andalso v = "No") misc

  fun optStringVec (r : Rel.t, c : string RelCol.col, n : int) : string option vector =
    if Rel.hasCol (r, RelCol.name c) then Rel.getColOpt c r
    else Vector.tabulate (n, fn _ => NONE)

  fun optIntVec (r : Rel.t, c : int RelCol.col, n : int) : int option vector =
    if Rel.hasCol (r, RelCol.name c) then Rel.getColOpt c r
    else Vector.tabulate (n, fn _ => NONE)

  fun optRealVec (r : Rel.t, c : real RelCol.col, n : int) : real option vector =
    if Rel.hasCol (r, RelCol.name c) then Rel.getColOpt c r
    else Vector.tabulate (n, fn _ => NONE)

  fun requireColNonNull (r : Rel.t, c : 'a RelCol.col) : 'a vector =
    let val nm = RelCol.name c
    in
      if not (Rel.hasCol (r, nm)) then
        failFmt ("relation missing required column '" ^ nm ^ "'")
      else
        Rel.getCol c r
    end

  (* ---- Document & CoNLL-U Bidirectional Bridges ---- *)

  fun tokensToRel (doc : NlpDoc.t) : Rel.t =
    let
      val toks = NlpDoc.tokens doc
      val sents = NlpDoc.sentences doc
      val nToks = Vector.length toks
      val sentIds = Array.array (nToks, 0)
      val () = Vector.appi (fn (si, s : NlpDoc.sentence) =>
        let
          val lo = Int.max (0, #startToken s)
          val hi = Int.min (nToks, #endToken s)
          fun fill i =
            if i >= hi then ()
            else (Array.update (sentIds, i, si); fill (i + 1))
        in
          fill lo
        end) sents
    in
      Rel.fromColumns [
        RelCol.tabulate colSentId nToks (fn i => Array.sub (sentIds, i)),
        RelCol.tabulate colTokenId nToks (fn i => #id (Vector.sub (toks, i))),
        RelCol.tabulate colForm nToks (fn i => #form (Vector.sub (toks, i))),
        RelCol.tabulateOpt colLemma nToks (fn i => #lemma (Vector.sub (toks, i))),
        RelCol.tabulateOpt colUpos nToks (fn i => #upos (Vector.sub (toks, i))),
        RelCol.tabulateOpt colXpos nToks (fn i => #xpos (Vector.sub (toks, i))),
        RelCol.tabulate colFeats nToks (fn i => formatKv ("|", "=", #feats (Vector.sub (toks, i)))),
        RelCol.tabulateOpt colHead nToks (fn i => #head (Vector.sub (toks, i))),
        RelCol.tabulateOpt colDeprel nToks (fn i => #deprel (Vector.sub (toks, i))),
        RelCol.tabulate colStartByte nToks (fn i => #startByte (#span (Vector.sub (toks, i)))),
        RelCol.tabulate colEndByte nToks (fn i => #endByte (#span (Vector.sub (toks, i)))),
        RelCol.tabulate colSpaceAfter nToks (fn i => #spaceAfter (Vector.sub (toks, i)))
      ]
    end
    handle exn => wrapExn exn

  fun relToDoc (rel : Rel.t) : NlpDoc.t =
    let
      val r = Rel.materialize rel
      val n = Rel.nrows r
      val forms = requireColNonNull (r, colForm)
      val hasSentId = Rel.hasCol (r, RelCol.name colSentId)
      val sentIds =
        if hasSentId then Rel.getCol colSentId r
        else Vector.tabulate (n, fn _ => 0)
      val tokenIdOpts = optIntVec (r, colTokenId, n)
      val conlluIdOpts = optStringVec (r, colConlluId, n)
      val lemmas = optStringVec (r, colLemma, n)
      val uposs = optStringVec (r, colUpos, n)
      val xposs = optStringVec (r, colXpos, n)
      val featOpts = optStringVec (r, colFeats, n)
      val heads = optIntVec (r, colHead, n)
      val deprels = optStringVec (r, colDeprel, n)
      val miscOpts = optStringVec (r, colMisc, n)
      val hasStartByte = Rel.hasCol (r, RelCol.name colStartByte)
      val hasEndByte = Rel.hasCol (r, RelCol.name colEndByte)
      val () =
        if hasStartByte <> hasEndByte then
          failFmt "relation must provide both 'start_byte' and 'end_byte' columns or neither"
        else ()
      val startBytes =
        if hasStartByte then SOME (Rel.getCol colStartByte r) else NONE
      val endBytes =
        if hasEndByte then SOME (Rel.getCol colEndByte r) else NONE
      val spaceAfters =
        if Rel.hasCol (r, RelCol.name colSpaceAfter) then
          SOME (Rel.getCol colSpaceAfter r)
        else NONE
    in
      if n = 0 then NlpDoc.empty ""
      else
        let
          (* Validate span columns up front if present *)
          val () =
            case (startBytes, endBytes) of
              (SOME sbs, SOME ebs) =>
                let
                  fun chk i =
                    if i >= n then ()
                    else
                      let
                        val sb = Vector.sub (sbs, i)
                        val eb = Vector.sub (ebs, i)
                      in
                        if sb < 0 orelse eb < sb then
                          failFmt ("invalid byte span [" ^ Int.toString sb ^ ", " ^ Int.toString eb ^ ") at row " ^ Int.toString i)
                        else chk (i + 1)
                      end
                in
                  chk 0
                end
            | _ => ()

          val () = Vector.appi (fn (i, sid) =>
            if sid < 0 then failFmt ("negative sent_id at row " ^ Int.toString i)
            else ()) sentIds

          val () = Vector.appi (fn (i, tidOpt) =>
            case tidOpt of
              SOME t =>
                if t < 1 then failFmt ("token_id must be >= 1 at row " ^ Int.toString i)
                else ()
            | NONE => ()) tokenIdOpts

          (* Filter out CoNLL-U MWT/Empty rows when conllu_id is present *)
          fun isWordRow i =
            case Vector.sub (conlluIdOpts, i) of
              NONE => true
            | SOME cidStr =>
                (case parseConlluId cidStr of
                   NlpCorpus.WordId _ => true
                 | _ => false)

          val activeIndices =
            let
              fun collect (i, acc) =
                if i < 0 then acc
                else if isWordRow i then collect (i - 1, i :: acc)
                else collect (i - 1, acc)
            in
              collect (n - 1, [])
            end

          fun keySortKey i =
            let
              val sid = Vector.sub (sentIds, i)
              val tid =
                case Vector.sub (tokenIdOpts, i) of
                  SOME t => t
                | NONE => i + 1
            in
              (sid, tid, i)
            end

          val sorted =
            if hasSentId orelse Rel.hasCol (r, RelCol.name colTokenId) then
              ListSort.sort (fn (i, j) =>
                let
                  val (s1, t1, o1) = keySortKey i
                  val (s2, t2, o2) = keySortKey j
                in
                  case Int.compare (s1, s2) of
                    EQUAL =>
                      (case Int.compare (t1, t2) of
                         EQUAL => Int.compare (o1, o2)
                       | ord => ord)
                  | ord => ord
                end) activeIndices
            else activeIndices

          val canPreserveSpans =
            case (startBytes, endBytes) of
              (SOME sbs, SOME ebs) =>
                let
                  val maxDocBytes = #maxInputBytes NlpLimits.defaults
                  fun checkSeq ([], _) = true
                    | checkSeq (i :: rest, prevEnd) =
                        let
                          val sb = Vector.sub (sbs, i)
                          val eb = Vector.sub (ebs, i)
                          val form = Vector.sub (forms, i)
                        in
                          if sb >= prevEnd andalso eb - sb = String.size form then
                            if eb > maxDocBytes then
                              NlpError.fail (NlpError.LimitExceeded,
                                "preserved byte span end (" ^ Int.toString eb
                                ^ ") exceeds maxInputBytes (" ^ Int.toString maxDocBytes ^ ")")
                            else
                              checkSeq (rest, eb)
                          else false
                        end
                in
                  checkSeq (sorted, 0)
                end
            | _ => false

          fun spaceAfterAt i =
            case spaceAfters of
              SOME vec => Vector.sub (vec, i)
            | NONE =>
                (case Vector.sub (miscOpts, i) of
                   NONE => true
                 | SOME ms =>
                     not (hasSpaceAfterNo (parseKvList ("MISC", #"|", #"=", ms))))

          fun featsAt i =
            case Vector.sub (featOpts, i) of
              NONE => []
            | SOME fs => parseKvList ("FEATS", #"|", #"=", fs)

          fun headAt i =
            case Vector.sub (heads, i) of
              NONE => NONE
            | SOME h =>
                if h < 0 then failFmt ("negative head at row " ^ Int.toString i)
                else SOME h

          val buf = CharBuf.new (Int.min (n, 131072) * 8)

          fun buildPreserved ([], _, _, tokAcc) = List.rev tokAcc
            | buildPreserved (i :: rest, prevEnd, posInSent, tokAcc) =
                let
                  val sbs = valOf startBytes
                  val ebs = valOf endBytes
                  val sb = Vector.sub (sbs, i)
                  val eb = Vector.sub (ebs, i)
                  val form = Vector.sub (forms, i)
                  fun pushSpaces k =
                    if k <= 0 then ()
                    else (CharBuf.pushChar (buf, #" "); pushSpaces (k - 1))
                  val () = pushSpaces (sb - prevEnd)
                  val () = CharBuf.pushString (buf, form)
                  val sid = Vector.sub (sentIds, i)
                  val nextPos =
                    case rest of
                      j :: _ => if Vector.sub (sentIds, j) = sid then posInSent + 1 else 1
                    | [] => 1
                  val tid =
                    case Vector.sub (tokenIdOpts, i) of
                      SOME t => t
                    | NONE => posInSent
                  val tok : NlpDoc.token = {
                    id = tid,
                    form = form,
                    span = NlpSpan.byteSpan (sb, eb),
                    lemma = Vector.sub (lemmas, i),
                    upos = Vector.sub (uposs, i),
                    xpos = Vector.sub (xposs, i),
                    feats = featsAt i,
                    head = headAt i,
                    deprel = Vector.sub (deprels, i),
                    spaceAfter = spaceAfterAt i
                  }
                in
                  buildPreserved (rest, eb, nextPos, (sid, tok) :: tokAcc)
                end

          fun buildSynthesized ([], _, _, tokAcc) = List.rev tokAcc
            | buildSynthesized (i :: rest, offset, posInSent, tokAcc) =
                let
                  val form = Vector.sub (forms, i)
                  val sa = spaceAfterAt i
                  val sb = offset
                  val eb = sb + String.size form
                  val () = CharBuf.pushString (buf, form)
                  val hasMore = not (List.null rest)
                  val nextOff =
                    if hasMore andalso sa then
                      (CharBuf.pushChar (buf, #" "); eb + 1)
                    else eb
                  val sid = Vector.sub (sentIds, i)
                  val nextPos =
                    case rest of
                      j :: _ => if Vector.sub (sentIds, j) = sid then posInSent + 1 else 1
                    | [] => 1
                  val tid =
                    case Vector.sub (tokenIdOpts, i) of
                      SOME t => t
                    | NONE => posInSent
                  val tok : NlpDoc.token = {
                    id = tid,
                    form = form,
                    span = NlpSpan.byteSpan (sb, eb),
                    lemma = Vector.sub (lemmas, i),
                    upos = Vector.sub (uposs, i),
                    xpos = Vector.sub (xposs, i),
                    feats = featsAt i,
                    head = headAt i,
                    deprel = Vector.sub (deprels, i),
                    spaceAfter = sa
                  }
                in
                  buildSynthesized (rest, nextOff, nextPos, (sid, tok) :: tokAcc)
                end

          val paired =
            if canPreserveSpans then buildPreserved (sorted, 0, 1, [])
            else buildSynthesized (sorted, 0, 1, [])

          val rawText = CharBuf.toString buf
          val tokVec = Vector.fromList (List.map #2 paired)

          fun buildSentences ([], idx, sentStart, _, acc) =
                if sentStart < idx then
                  let
                    val loB = #startByte (#span (Vector.sub (tokVec, sentStart)))
                    val hiB = #endByte (#span (Vector.sub (tokVec, idx - 1)))
                    val s : NlpDoc.sentence = {
                      startToken = sentStart,
                      endToken = idx,
                      span = NlpSpan.byteSpan (loB, hiB)
                    }
                  in
                    Vector.fromList (List.rev (s :: acc))
                  end
                else Vector.fromList (List.rev acc)
            | buildSentences ((sid, _) :: rest, idx, sentStart, curSid, acc) =
                if sid = curSid then
                  buildSentences (rest, idx + 1, sentStart, curSid, acc)
                else
                  let
                    val loB = #startByte (#span (Vector.sub (tokVec, sentStart)))
                    val hiB = #endByte (#span (Vector.sub (tokVec, idx - 1)))
                    val s : NlpDoc.sentence = {
                      startToken = sentStart,
                      endToken = idx,
                      span = NlpSpan.byteSpan (loB, hiB)
                    }
                  in
                    buildSentences (rest, idx + 1, idx, sid, s :: acc)
                  end

          val sentVec =
            case paired of
              [] => Vector.fromList []
            | (sid0, _) :: _ => buildSentences (paired, 0, 0, sid0, [])
        in
          NlpDoc.fromTokens {
            text = rawText,
            tokens = tokVec,
            sentences = sentVec
          }
        end
    end
    handle exn => wrapExn exn

  fun conlluToRel (sents : NlpCorpus.conllu_sentence list) : Rel.t =
    let
      val est = List.foldl (fn (s : NlpCorpus.conllu_sentence, acc) =>
        acc + Vector.length (#tokens s)) 0 sents
      val cap = Int.max (1, est)
      val sentIds = DynArray.new (cap, 0)
      val sentKeys = DynArray.new (cap, NONE : string option)
      val texts = DynArray.new (cap, NONE : string option)
      val tokenIds = DynArray.new (cap, NONE : int option)
      val conlluIds = DynArray.new (cap, "")
      val forms = DynArray.new (cap, "")
      val lemmas = DynArray.new (cap, NONE : string option)
      val uposs = DynArray.new (cap, NONE : string option)
      val xposs = DynArray.new (cap, NONE : string option)
      val featss = DynArray.new (cap, "_")
      val heads = DynArray.new (cap, NONE : int option)
      val deprels = DynArray.new (cap, NONE : string option)
      val depss = DynArray.new (cap, "_")
      val miscs = DynArray.new (cap, "_")

      fun pushSent (_, []) = ()
        | pushSent (si, (s : NlpCorpus.conllu_sentence) :: rest) =
            (Vector.app (fn (tok : NlpCorpus.conllu_token) =>
              let
                val tidOpt =
                  case #id tok of
                    NlpCorpus.WordId i => SOME i
                  | _ => NONE
              in
                DynArray.push (sentIds, si);
                DynArray.push (sentKeys, #sentId s);
                DynArray.push (texts, #text s);
                DynArray.push (tokenIds, tidOpt);
                DynArray.push (conlluIds, NlpCorpus.conlluIdToString (#id tok));
                DynArray.push (forms, #form tok);
                DynArray.push (lemmas, #lemma tok);
                DynArray.push (uposs, #upos tok);
                DynArray.push (xposs, #xpos tok);
                DynArray.push (featss, formatKv ("|", "=", #feats tok));
                DynArray.push (heads, #head tok);
                DynArray.push (deprels, #deprel tok);
                DynArray.push (depss, formatKv ("|", ":", #deps tok));
                DynArray.push (miscs, formatKv ("|", "=", #misc tok))
              end) (#tokens s);
             pushSent (si + 1, rest))
    in
      pushSent (0, sents);
      Rel.fromColumns [
        RelCol.fromVector colSentId (DynArray.toVector sentIds),
        RelCol.fromOptVector colSentKey (DynArray.toVector sentKeys),
        RelCol.fromOptVector colText (DynArray.toVector texts),
        RelCol.fromOptVector colTokenId (DynArray.toVector tokenIds),
        RelCol.fromVector colConlluId (DynArray.toVector conlluIds),
        RelCol.fromVector colForm (DynArray.toVector forms),
        RelCol.fromOptVector colLemma (DynArray.toVector lemmas),
        RelCol.fromOptVector colUpos (DynArray.toVector uposs),
        RelCol.fromOptVector colXpos (DynArray.toVector xposs),
        RelCol.fromVector colFeats (DynArray.toVector featss),
        RelCol.fromOptVector colHead (DynArray.toVector heads),
        RelCol.fromOptVector colDeprel (DynArray.toVector deprels),
        RelCol.fromVector colDeps (DynArray.toVector depss),
        RelCol.fromVector colMisc (DynArray.toVector miscs)
      ]
    end
    handle exn => wrapExn exn

  fun relToConllu (rel : Rel.t) : NlpCorpus.conllu_sentence list =
    let
      val r = Rel.materialize rel
      val n = Rel.nrows r
      val forms = requireColNonNull (r, colForm)
      val hasSentId = Rel.hasCol (r, RelCol.name colSentId)
      val sentIds =
        if hasSentId then Rel.getCol colSentId r
        else Vector.tabulate (n, fn _ => 0)
      val sentKeys = optStringVec (r, colSentKey, n)
      val texts = optStringVec (r, colText, n)
      val conlluIds = optStringVec (r, colConlluId, n)
      val tokenIds = optIntVec (r, colTokenId, n)
      val lemmas = optStringVec (r, colLemma, n)
      val uposs = optStringVec (r, colUpos, n)
      val xposs = optStringVec (r, colXpos, n)
      val featOpts = optStringVec (r, colFeats, n)
      val heads = optIntVec (r, colHead, n)
      val deprels = optStringVec (r, colDeprel, n)
      val depOpts = optStringVec (r, colDeps, n)
      val miscOpts = optStringVec (r, colMisc, n)
      val spaceAfters =
        if Rel.hasCol (r, RelCol.name colSpaceAfter) then
          SOME (Rel.getCol colSpaceAfter r)
        else NONE
    in
      if n = 0 then []
      else
        let

          val () = Vector.appi (fn (i, sid) =>
            if sid < 0 then failFmt ("negative sent_id at row " ^ Int.toString i)
            else ()) sentIds

          (* Group row indices by sentId preserving row order *)
          val grouped =
            let
              fun ins (i, m) =
                let
                  val sid = Vector.sub (sentIds, i)
                  val prev = Option.getOpt (IntMap.find (m, sid), [])
                in
                  IntMap.insert (m, sid, i :: prev)
                end
              fun loop (i, m) =
                if i >= n then m
                else loop (i + 1, ins (i, m))
            in
              IntMap.foldri (fn (sid, idxsRev, acc) => (sid, List.rev idxsRev) :: acc)
                [] (loop (0, IntMap.empty))
            end

          fun firstSome [] = NONE
            | firstSome (NONE :: xs) = firstSome xs
            | firstSome (SOME v :: _) = SOME v

          fun buildSentence (_, idxs : int list) : NlpCorpus.conllu_sentence =
            let
              val sidOpt = firstSome (List.map (fn i => Vector.sub (sentKeys, i)) idxs)
              val txtOpt = firstSome (List.map (fn i => Vector.sub (texts, i)) idxs)
              fun buildTok (posInSent, i) : NlpCorpus.conllu_token =
                let
                  val cid =
                    case Vector.sub (conlluIds, i) of
                      SOME s => parseConlluId s
                    | NONE =>
                        (case Vector.sub (tokenIds, i) of
                           SOME tid =>
                             if tid < 1 then failFmt ("token_id must be >= 1, got " ^ Int.toString tid)
                             else NlpCorpus.WordId tid
                         | NONE => NlpCorpus.WordId (posInSent + 1))
                  val hOpt =
                    case Vector.sub (heads, i) of
                      NONE => NONE
                    | SOME h =>
                        if h < 0 then failFmt ("negative head at row " ^ Int.toString i)
                        else SOME h
                  val feats =
                    case Vector.sub (featOpts, i) of
                      NONE => []
                    | SOME fs => parseKvList ("FEATS", #"|", #"=", fs)
                  val deps =
                    case Vector.sub (depOpts, i) of
                      NONE => []
                    | SOME ds => parseKvList ("DEPS", #"|", #":", ds)
                  val misc =
                    case Vector.sub (miscOpts, i) of
                      SOME ms => parseKvList ("MISC", #"|", #"=", ms)
                    | NONE =>
                        (case spaceAfters of
                           SOME vec =>
                             if Vector.sub (vec, i) then [] else [("SpaceAfter", "No")]
                         | NONE => [])
                in
                  {
                    id = cid,
                    form = Vector.sub (forms, i),
                    lemma = Vector.sub (lemmas, i),
                    upos = Vector.sub (uposs, i),
                    xpos = Vector.sub (xposs, i),
                    feats = feats,
                    head = hOpt,
                    deprel = Vector.sub (deprels, i),
                    deps = deps,
                    misc = misc
                  }
                end
              val tokList =
                let
                  fun mapPos (_, [], acc) = List.rev acc
                    | mapPos (k, i :: rest, acc) = mapPos (k + 1, rest, buildTok (k, i) :: acc)
                in
                  mapPos (0, idxs, [])
                end
            in
              {
                comments = [],
                sentId = sidOpt,
                text = txtOpt,
                tokens = Vector.fromList tokList
              }
            end
        in
          List.map buildSentence grouped
        end
    end
    handle exn => wrapExn exn

  (* ---- Linguistic Annotation, Statistics & Diagnostics Bridges ---- *)

  fun entitiesToRel (doc : NlpDoc.t) : Rel.t =
    let
      val ents = NlpDoc.entities doc
      val sents = NlpDoc.sentences doc
      val raw = NlpDoc.text doc
      val nEnts = Vector.length ents
      val nSents = Vector.length sents
      val sentsOrdered =
        let
          fun chk i =
            if i >= nSents - 1 then true
            else
              let
                val s1 = Vector.sub (sents, i)
                val s2 = Vector.sub (sents, i + 1)
              in
                #endToken s1 <= #startToken s2 andalso chk (i + 1)
              end
        in
          chk 0
        end
      fun sentForToken tokIdx =
        if nSents = 0 then 0
        else if sentsOrdered then
          let
            fun bsearch (lo, hi) =
              if lo > hi then 0
              else
                let
                  val mid = lo + (hi - lo) div 2
                  val s = Vector.sub (sents, mid)
                in
                  if tokIdx < #startToken s then bsearch (lo, mid - 1)
                  else if tokIdx >= #endToken s then bsearch (mid + 1, hi)
                  else mid
                end
          in
            bsearch (0, nSents - 1)
          end
        else
          let
            fun find i =
              if i >= nSents then 0
              else
                let val s = Vector.sub (sents, i)
                in
                  if tokIdx >= #startToken s andalso tokIdx < #endToken s then i
                  else find (i + 1)
                end
          in
            find 0
          end
    in
      Rel.fromColumns [
        RelCol.tabulate colSentId nEnts (fn i => sentForToken (#startToken (Vector.sub (ents, i)))),
        RelCol.tabulate colLabel nEnts (fn i => #label (Vector.sub (ents, i))),
        RelCol.tabulate colText nEnts (fn i => NlpSpan.slice (raw, #span (Vector.sub (ents, i)))),
        RelCol.tabulate colStartByte nEnts (fn i => #startByte (#span (Vector.sub (ents, i)))),
        RelCol.tabulate colEndByte nEnts (fn i => #endByte (#span (Vector.sub (ents, i)))),
        RelCol.tabulate colStartToken nEnts (fn i => #startToken (Vector.sub (ents, i))),
        RelCol.tabulate colEndToken nEnts (fn i => #endToken (Vector.sub (ents, i))),
        RelCol.tabulate colScore nEnts (fn i => #score (Vector.sub (ents, i)))
      ]
    end
    handle exn => wrapExn exn

  fun tfidfToRel (model : NlpStats.tfidf_model, mat : NlpStats.csr_matrix) : Rel.t =
    let
      val vocab = NlpStats.tfidfVocab model
      val terms = NlpStats.vocabTerms vocab
      val vSize = NlpStats.vocabSize vocab
      val () =
        if #rows mat < 0 then
          failFmt ("TF-IDF matrix has negative row count: " ^ Int.toString (#rows mat))
        else if #cols mat <> vSize then
          failFmt ("TF-IDF matrix column count (" ^ Int.toString (#cols mat)
                   ^ ") does not match vocabulary size (" ^ Int.toString vSize ^ ")")
        else ()
      val nnz = RealVector.length (#values mat)
      val cap = Int.max (1, nnz)
      val docIds = DynArray.new (cap, 0)
      val termVec = DynArray.new (cap, "")
      val counts = DynArray.new (cap, 0)
      val tfidfs = DynArray.new (cap, 0.0)
      val nRows = #rows mat
      fun loopDoc d =
        if d >= nRows then ()
        else
          (List.app (fn (tid, w) =>
            if tid < 0 orelse tid >= vSize then
              failFmt ("TF-IDF term index out of bounds: " ^ Int.toString tid)
            else (
              DynArray.push (docIds, d);
              DynArray.push (termVec, Vector.sub (terms, tid));
              DynArray.push (counts, NlpStats.vocabDf (vocab, tid));
              DynArray.push (tfidfs, w)
            )) (NlpStats.csrRow (mat, d));
           loopDoc (d + 1))
    in
      loopDoc 0;
      Rel.fromColumns [
        RelCol.fromVector colDocId (DynArray.toVector docIds),
        RelCol.fromVector colTerm (DynArray.toVector termVec),
        RelCol.fromVector colCount (DynArray.toVector counts),
        RelCol.fromVector colTfidf (DynArray.toVector tfidfs)
      ]
    end
    handle exn => wrapExn exn

  fun ngramsToRel (n : int) (tokens : string list) : Rel.t =
    let
      val grams = NlpStats.ngrams n tokens
      val countsMap = List.foldl (fn (g, m) =>
        let val key = String.concatWith " " g
        in StringMap.insertWith (fn (a, b) => a + b) (m, key, 1) end)
        StringMap.empty grams
      val pairs = StringMap.foldli (fn (k, c, acc) => (k, c) :: acc) [] countsMap
      val sorted =
        ListSort.sort (fn ((k1, c1), (k2, c2)) =>
          case Int.compare (c2, c1) of
            EQUAL => String.compare (k1, k2)
          | ord => ord) pairs
      val m = List.length sorted
      val v = Vector.fromList sorted
    in
      Rel.fromColumns [
        RelCol.tabulate colNgram m (fn i => #1 (Vector.sub (v, i))),
        RelCol.tabulate colCount m (fn i => #2 (Vector.sub (v, i)))
      ]
    end
    handle exn => wrapExn exn

  fun langDetectToRel (preds : LangDetect.prediction list) : Rel.t =
    let
      val v = Vector.fromList preds
      val n = Vector.length v
    in
      Rel.fromColumns [
        RelCol.tabulate colLang n (fn i => #iso639_1 (Vector.sub (v, i))),
        RelCol.tabulate colIso639_3 n (fn i => #iso639_3 (Vector.sub (v, i))),
        RelCol.tabulate colScript n (fn i => #script (Vector.sub (v, i))),
        RelCol.tabulate colScore n (fn i => #confidence (Vector.sub (v, i))),
        RelCol.tabulate colValid n (fn i => #reliable (Vector.sub (v, i)))
      ]
    end
    handle exn => wrapExn exn

  fun hunspellToRel (dict : Hunspell.dict) ({maxSuggestions} : {maxSuggestions : int}) (words : string list) : Rel.t =
    let
      val () =
        if maxSuggestions < 0 then
          failFmt ("hunspellToRel requires maxSuggestions >= 0, got " ^ Int.toString maxSuggestions)
        else ()
      val v = Vector.fromList words
      val n = Vector.length v
      val valids = Array.array (n, false)
      val lemmas = Array.array (n, NONE : string option)
      val sugs = Array.array (n, "")
      fun eval i =
        if i >= n then ()
        else
          let
            val w = Vector.sub (v, i)
            val ok = Hunspell.check dict w
            val lemmaOpt =
              case Hunspell.stem dict w of
                [] => NONE
              | s :: _ => SOME s
            val sugList =
              if ok orelse maxSuggestions = 0 then []
              else Hunspell.suggest dict {maxSuggestions = maxSuggestions} w
          in
            Array.update (valids, i, ok);
            Array.update (lemmas, i, lemmaOpt);
            Array.update (sugs, i, String.concatWith ", " sugList);
            eval (i + 1)
          end
    in
      eval 0;
      Rel.fromColumns [
        RelCol.fromVector colForm v,
        RelCol.tabulate colValid n (fn i => Array.sub (valids, i)),
        RelCol.tabulateOpt colLemma n (fn i => Array.sub (lemmas, i)),
        RelCol.tabulate colSuggestions n (fn i => Array.sub (sugs, i))
      ]
    end
    handle exn => wrapExn exn

  (* ---- Speech Transcript Bidirectional Bridges ---- *)

  fun transcriptToRel (tr : SpeechTranscript.t) : Rel.t =
    let
      val segs = SpeechTranscript.segments tr
      val v = Vector.fromList segs
      val n = Vector.length v
      val langOpt = SpeechTranscript.language tr
    in
      Rel.fromColumns [
        RelCol.tabulate colSegmentId n (fn i => #id (Vector.sub (v, i))),
        RelCol.tabulate colStartSec n (fn i => #startSec (Vector.sub (v, i))),
        RelCol.tabulate colEndSec n (fn i => #endSec (Vector.sub (v, i))),
        RelCol.tabulateOpt colSpeaker n (fn i => #speaker (Vector.sub (v, i))),
        RelCol.tabulate colText n (fn i => #text (Vector.sub (v, i))),
        RelCol.tabulateOpt colScore n (fn i => #confidence (Vector.sub (v, i))),
        RelCol.tabulateOpt colLang n (fn _ => langOpt)
      ]
    end
    handle exn => wrapExn exn

  fun relToTranscript (rel : Rel.t) : SpeechTranscript.t =
    let
      val r = Rel.materialize rel
      val n = Rel.nrows r
      val starts = requireColNonNull (r, colStartSec)
      val ends = requireColNonNull (r, colEndSec)
      val texts = requireColNonNull (r, colText)
      val hasSegId = Rel.hasCol (r, RelCol.name colSegmentId)
      val segIds =
        if hasSegId then Rel.getCol colSegmentId r
        else Vector.tabulate (n, fn i => i)
      val speakers = optStringVec (r, colSpeaker, n)
      val scores = optRealVec (r, colScore, n)
      val langs = optStringVec (r, colLang, n)
    in
      if n = 0 then SpeechTranscript.empty
      else
        let

          val indices = List.tabulate (n, fn i => i)
          val ordered =
            if hasSegId then
              ListSort.sort (fn (i, j) =>
                case Int.compare (Vector.sub (segIds, i), Vector.sub (segIds, j)) of
                  EQUAL => Int.compare (i, j)
                | ord => ord) indices
            else indices

          val langOpt =
            let
              fun find [] = NONE
                | find (i :: rest) =
                    case Vector.sub (langs, i) of
                      SOME l => SOME l
                    | NONE => find rest
            in
              find ordered
            end

          val segs : SpeechTranscript.segment list =
            List.map (fn i =>
              {
                id = Vector.sub (segIds, i),
                startSec = Vector.sub (starts, i),
                endSec = Vector.sub (ends, i),
                text = Vector.sub (texts, i),
                speaker = Vector.sub (speakers, i),
                confidence = Vector.sub (scores, i),
                words = []
              }) ordered
        in
          SpeechTranscript.fromSegments {language = langOpt, segments = segs}
        end
    end
    handle exn => wrapExn exn
end
