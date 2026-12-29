(* Streaming and in-memory linguistic corpus codecs for CoNLL-U v2, CoNLL-2003 BIO,
   Penn Treebank S-expressions, JSONL, TSV, and Princeton WordNet databases
   (docs/plans/lib/nlp.md, M12).

   Implements: NLP_CORPUS *)
structure NlpCorpus :> NLP_CORPUS =
struct
  datatype conllu_id =
      WordId of int
    | MultiwordId of int * int
    | EmptyId of int * int

  type conllu_token = {
    id : conllu_id,
    form : string,
    lemma : string option,
    upos : string option,
    xpos : string option,
    feats : (string * string) list,
    head : int option,
    deprel : string option,
    deps : (string * string) list,
    misc : (string * string) list
  }

  type conllu_sentence = {
    comments : string list,
    sentId : string option,
    text : string option,
    tokens : conllu_token vector
  }

  type conll2003_token = {
    form : string,
    pos : string,
    chunk : string,
    ner : string
  }

  datatype wn_pos =
      WnNoun
    | WnVerb
    | WnAdj
    | WnAdv

  type wn_pointer = {
    symbol : string,
    targetOffset : int,
    targetPos : wn_pos
  }

  type wn_synset = {
    offset : int,
    pos : wn_pos,
    words : string list,
    pointers : wn_pointer list,
    gloss : string
  }

  type wn_pos_store = {
    synsets : wn_synset IntMap.map,
    index : int list StringMap.map,
    exc : string list StringMap.map
  }

  type wordnet = {
    noun : wn_pos_store,
    verb : wn_pos_store,
    adj : wn_pos_store,
    adv : wn_pos_store
  }

  (* ---- Common bounded I/O and string helpers ---- *)

  fun lineCap (lim : NlpLimits.t) : int =
    Int.min (#maxInputBytes lim, 1048576)

  fun stripCr (s : string) : string =
    let val n = String.size s
    in
      if n > 0 andalso String.sub (s, n - 1) = #"\r" then
        String.substring (s, 0, n - 1)
      else
        s
    end

  fun isSpaceChar (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun findLo i =
        if i < n andalso isSpaceChar (String.sub (s, i)) then findLo (i + 1) else i
      fun findHi j =
        if j > 0 andalso isSpaceChar (String.sub (s, j - 1)) then findHi (j - 1) else j
      val lo = findLo 0
      val hi = findHi n
    in
      if hi <= lo then "" else String.substring (s, lo, hi - lo)
    end

  fun isBlankLine (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then true
        else if isSpaceChar (String.sub (s, i)) then loop (i + 1)
        else false
    in
      loop 0
    end

  fun startsWith (prefix : string, s : string) : bool =
    let
      val pn = String.size prefix
      val sn = String.size s
    in
      sn >= pn andalso String.substring (s, 0, pn) = prefix
    end

  fun makeFileLinePuller (lim : NlpLimits.t, path : string) : (unit -> string option) * (unit -> unit) =
    let
      val maxLine = lineCap lim
      val ins =
        TextIO.openIn path
        handle IO.Io {name, cause, ...} =>
          NlpError.fail (NlpError.Format, "cannot open file '" ^ name ^ "': " ^ General.exnMessage cause)
      val closed = ref false
      val chunk = ref ""
      val pos = ref 0
      val eof = ref false
      val buf = CharBuf.newBounded {initial = 256, maxLen = maxLine}

      fun closeFn () =
        if !closed then ()
        else (closed := true; TextIO.closeIn ins handle _ => ())

      fun refill () =
        let val s = TextIO.inputN (ins, 8192)
        in
          if String.size s = 0 then (eof := true; false)
          else (chunk := s; pos := 0; true)
        end

      fun nextLine () =
        if !closed then NONE
        else
          let
            val _ = CharBuf.clear buf
            fun scan (sawAny : bool) =
              if !pos >= String.size (!chunk) then
                if !eof orelse not (refill ()) then
                  if sawAny then SOME (stripCr (CharBuf.toString buf)) else NONE
                else
                  scan sawAny
              else
                let
                  val s = !chunk
                  val n = String.size s
                  val start = !pos
                  fun findNl i =
                    if i >= n then (i, false)
                    else if String.sub (s, i) = #"\n" then (i, true)
                    else findNl (i + 1)
                  val (stop, foundNl) = findNl start
                  val segLen = stop - start
                in
                  if CharBuf.length buf + segLen > maxLine then
                    NlpError.fail (
                      NlpError.LimitExceeded,
                      "line length exceeds cap " ^ Int.toString maxLine
                    )
                  else ();
                  CharBuf.pushSubstring (buf, Substring.substring (s, start, segLen));
                  if foundNl then (
                    pos := stop + 1;
                    SOME (stripCr (CharBuf.toString buf))
                  ) else (
                    pos := n;
                    scan true
                  )
                end
          in
            scan false
          end
    in
      (nextLine, closeFn)
    end

  fun makeStringLinePuller (lim : NlpLimits.t, input : string) : unit -> string option =
    let
      val maxLine = lineCap lim
      val n = String.size input
      val pos = ref 0
    in
      fn () =>
        let val start = !pos
        in
          if start >= n then NONE
          else
            let
              fun findNl i =
                if i >= n then (i, false)
                else if String.sub (input, i) = #"\n" then (i, true)
                else findNl (i + 1)
              val (stop, foundNl) = findNl start
              val len = stop - start
            in
              if len > maxLine then
                NlpError.fail (
                  NlpError.LimitExceeded,
                  "line length " ^ Int.toString len ^ " exceeds cap " ^ Int.toString maxLine
                )
              else ();
              pos := (if foundNl then stop + 1 else n);
              SOME (stripCr (String.substring (input, start, len)))
            end
        end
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
        NlpError.fail (NlpError.Format, "invalid non-negative integer for " ^ what ^ ": '" ^ s ^ "'")
      else
        case Int.fromString s of
          SOME v => v
        | NONE =>
            NlpError.fail (NlpError.LimitExceeded, what ^ " integer out of range: '" ^ s ^ "'")
    end
    handle Overflow =>
      NlpError.fail (NlpError.LimitExceeded, what ^ " integer overflow: '" ^ s ^ "'")

  (* ---- CoNLL-U v2 ---- *)

  fun conlluIdToString (id : conllu_id) : string =
    case id of
      WordId i => Int.toString i
    | MultiwordId (lo, hi) => Int.toString lo ^ "-" ^ Int.toString hi
    | EmptyId (maj, min) => Int.toString maj ^ "." ^ Int.toString min

  fun parseConlluId (s : string) : conllu_id =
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
              NlpError.fail (NlpError.Format, "invalid CoNLL-U MWT range '" ^ s ^ "'")
            else
              MultiwordId (lo, hi)
          end
      | NONE =>
          (case findChar #"." 0 of
             SOME k =>
               let
                 val maj = parseExactInt ("empty node major", String.substring (s, 0, k))
                 val min = parseExactInt ("empty node minor", String.substring (s, k + 1, n - k - 1))
               in
                 if maj < 0 orelse min < 1 then
                   NlpError.fail (NlpError.Format, "invalid CoNLL-U empty node id '" ^ s ^ "'")
                 else
                   EmptyId (maj, min)
               end
           | NONE =>
               let val i = parseExactInt ("CoNLL-U token id", s)
               in
                 if i < 1 then
                   NlpError.fail (NlpError.Format, "CoNLL-U token id must be >= 1: '" ^ s ^ "'")
                 else
                   WordId i
               end)
    end

  fun parseOptCol (s : string) : string option =
    if s = "_" then NONE else SOME s

  fun parseKvListBounded (lim : NlpLimits.t, what : string, sep : char, kvSep : char, s : string)
      : (string * string) list =
    if s = "_" then []
    else
      let
        val cap = Int.min (#maxTokens lim, 1024)
        val n = String.size s
        fun splitPair seg =
          let
            val m = String.size seg
            fun findEq i =
              if i >= m then NONE
              else if String.sub (seg, i) = kvSep then SOME i
              else findEq (i + 1)
          in
            case findEq 0 of
              SOME k =>
                (String.substring (seg, 0, k), String.substring (seg, k + 1, m - k - 1))
            | NONE =>
                if kvSep = #":" then
                  NlpError.fail (NlpError.Format, "invalid CoNLL-U " ^ what ^ " entry '" ^ seg ^ "'")
                else
                  (seg, "")
          end
        fun scan (i, count, acc) =
          if i > n then List.rev acc
          else
            let
              fun findPipe j =
                if j >= n then j
                else if String.sub (s, j) = sep then j
                else findPipe (j + 1)
              val stop = findPipe i
              val seg = String.substring (s, i, stop - i)
              val count' = count + 1
            in
              if count' > cap then
                NlpError.fail (
                  NlpError.LimitExceeded,
                  "CoNLL-U " ^ what ^ " count exceeds cap " ^ Int.toString cap
                )
              else if seg = "" then
                NlpError.fail (NlpError.Format, "empty entry in CoNLL-U " ^ what)
              else
                scan (stop + 1, count', splitPair seg :: acc)
            end
      in
        scan (0, 0, [])
      end

  fun splitTabsExact (what : string, line : string, expected : int) : string list =
    let
      val cols = String.fields (fn c => c = #"\t") line
    in
      if List.length cols <> expected then
        NlpError.fail (
          NlpError.Format,
          what ^ " expected " ^ Int.toString expected ^ " tab-separated columns, got "
          ^ Int.toString (List.length cols)
        )
      else
        cols
    end

  fun parseConlluToken (lim : NlpLimits.t, line : string) : conllu_token =
    case splitTabsExact ("CoNLL-U", line, 10) of
      [idS, form, lemmaS, uposS, xposS, featsS, headS, deprelS, depsS, miscS] =>
        let
          val id = parseConlluId idS
          val headOpt =
            if headS = "_" then NONE
            else
              let val h = parseExactInt ("HEAD", headS)
              in
                NlpLimits.checkCap ("CoNLL-U HEAD", #maxTokens lim, h);
                SOME h
              end
          val lemma =
            if lemmaS = "_" then NONE else SOME lemmaS
          val upos = parseOptCol uposS
          val xpos = parseOptCol xposS
          val feats = parseKvListBounded (lim, "FEATS", #"|", #"=", featsS)
          val deprel = parseOptCol deprelS
          val deps = parseKvListBounded (lim, "DEPS", #"|", #":", depsS)
          val misc = parseKvListBounded (lim, "MISC", #"|", #"=", miscS)
        in
          {
            id = id,
            form = form,
            lemma = lemma,
            upos = upos,
            xpos = xpos,
            feats = feats,
            head = headOpt,
            deprel = deprel,
            deps = deps,
            misc = misc
          }
        end
    | _ => NlpError.fail (NlpError.Format, "invalid CoNLL-U token line")

  fun parseCommentLine (line : string, sentId : string option, textOpt : string option)
      : string option * string option =
    let
      val body = trim (String.substring (line, 1, String.size line - 1))
    in
      if startsWith ("sent_id =", body) then
        (SOME (trim (String.substring (body, 9, String.size body - 9))), textOpt)
      else if startsWith ("sent_id=", body) then
        (SOME (trim (String.substring (body, 8, String.size body - 8))), textOpt)
      else if startsWith ("text =", body) then
        let val rest = String.substring (body, 6, String.size body - 6)
        in
          if String.size rest > 0 andalso String.sub (rest, 0) = #" " then
            (sentId, SOME (String.substring (rest, 1, String.size rest - 1)))
          else
            (sentId, SOME rest)
        end
      else if startsWith ("text=", body) then
        (sentId, SOME (String.substring (body, 5, String.size body - 5)))
      else
        (sentId, textOpt)
    end

  fun finalizeConlluSentence
      (lim : NlpLimits.t,
       commentsRev : string list,
       sentId : string option,
       textOpt : string option,
       toksRev : conllu_token list,
       maxWordId : int) : conllu_sentence =
    let
      val toks = Vector.fromList (List.rev toksRev)
      val _ =
        Vector.app (fn (tok : conllu_token) =>
          case #head tok of
            NONE => ()
          | SOME h =>
              if h > maxWordId then
                if h > Int.max (maxWordId, 10000) then
                  NlpError.fail (
                    NlpError.LimitExceeded,
                    "CoNLL-U HEAD " ^ Int.toString h ^ " exceeds sentence token count "
                    ^ Int.toString maxWordId
                  )
                else
                  NlpError.fail (
                    NlpError.Format,
                    "CoNLL-U HEAD " ^ Int.toString h ^ " out of sentence bounds [0, "
                    ^ Int.toString maxWordId ^ "]"
                  )
              else ())
          toks
    in
      {
        comments = List.rev commentsRev,
        sentId = sentId,
        text = textOpt,
        tokens = toks
      }
    end

  fun streamConlluLines (lim : NlpLimits.t) (nextLine : unit -> string option)
      (onSentence : conllu_sentence -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val maxLine = lineCap lim
      val maxToks = #maxTokens lim
      val maxComments = Int.min (#maxTokens lim, 4096)

      fun loop (commentsRev, nComments, sentId, textOpt, toksRev, nToks, maxWordId) =
        case nextLine () of
          NONE =>
            if nToks > 0 orelse nComments > 0 then
              onSentence (finalizeConlluSentence (lim, commentsRev, sentId, textOpt, toksRev, maxWordId))
            else
              ()
        | SOME line =>
            let
              val _ = NlpLimits.checkCap ("lineBytes", maxLine, String.size line)
            in
              if isBlankLine line then
                (if nToks > 0 orelse nComments > 0 then
                   onSentence (finalizeConlluSentence (lim, commentsRev, sentId, textOpt, toksRev, maxWordId))
                 else
                   ();
                 loop ([], 0, NONE, NONE, [], 0, 0))
              else if String.size line > 0 andalso String.sub (line, 0) = #"#" then
                let
                  val nComments' = nComments + 1
                  val _ = NlpLimits.checkCap ("comments", maxComments, nComments')
                  val (sid', txt') = parseCommentLine (line, sentId, textOpt)
                in
                  loop (line :: commentsRev, nComments', sid', txt', toksRev, nToks, maxWordId)
                end
              else
                let
                  val nToks' = nToks + 1
                  val _ = NlpLimits.checkCap ("tokens", maxToks, nToks')
                  val tok = parseConlluToken (lim, line)
                  val maxWordId' =
                    case #id tok of
                      WordId w => Int.max (maxWordId, w)
                    | _ => maxWordId
                in
                  loop (commentsRev, nComments, sentId, textOpt, tok :: toksRev, nToks', maxWordId')
                end
            end
    in
      loop ([], 0, NONE, NONE, [], 0, 0)
    end

  fun streamConlluFile (lim : NlpLimits.t) (path : string) (onSentence : conllu_sentence -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val (nextLine, closeFn) = makeFileLinePuller (lim, path)
    in
      (streamConlluLines lim nextLine onSentence before closeFn ())
      handle e => (closeFn (); raise e)
    end

  fun parseConlluString (lim : NlpLimits.t) (text : string) : conllu_sentence list =
    let
      val () = NlpLimits.validate lim
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes lim, String.size text)
      val acc = ref []
      val pull = makeStringLinePuller (lim, text)
    in
      streamConlluLines lim pull (fn s => acc := s :: !acc);
      List.rev (!acc)
    end

  fun formatKvList (sep : string, kvSep : string, xs : (string * string) list) : string =
    case xs of
      [] => "_"
    | _ =>
        String.concatWith sep (List.map (fn (k, v) =>
          if v = "" andalso kvSep = "=" then k else k ^ kvSep ^ v) xs)

  fun formatOptStr (opt : string option) : string =
    case opt of NONE => "_" | SOME s => s

  fun formatOptInt (opt : int option) : string =
    case opt of NONE => "_" | SOME i => Int.toString i

  fun toConlluString (sents : conllu_sentence list) : string =
    let
      val buf = CharBuf.new 256
      fun pushLine s = (CharBuf.pushString (buf, s); CharBuf.pushChar (buf, #"\n"))
      fun emitSent (s : conllu_sentence) =
        let
          val hasSentIdComment =
            List.exists (fn c => startsWith ("# sent_id", c)) (#comments s)
          val hasTextComment =
            List.exists (fn c => startsWith ("# text", c)) (#comments s)
        in
          List.app pushLine (#comments s);
          (case (#sentId s, hasSentIdComment) of
             (SOME sid, false) => pushLine ("# sent_id = " ^ sid)
           | _ => ());
          (case (#text s, hasTextComment) of
             (SOME t, false) => pushLine ("# text = " ^ t)
           | _ => ());
          Vector.app (fn (tok : conllu_token) =>
            let
              val cols = [
                conlluIdToString (#id tok),
                #form tok,
                formatOptStr (#lemma tok),
                formatOptStr (#upos tok),
                formatOptStr (#xpos tok),
                formatKvList ("|", "=", #feats tok),
                formatOptInt (#head tok),
                formatOptStr (#deprel tok),
                formatKvList ("|", ":", #deps tok),
                formatKvList ("|", "=", #misc tok)
              ]
            in
              pushLine (String.concatWith "\t" cols)
            end) (#tokens s);
          CharBuf.pushChar (buf, #"\n")
        end
    in
      List.app emitSent sents;
      CharBuf.toString buf
    end

  fun hasSpaceAfterNo (misc : (string * string) list) : bool =
    List.exists (fn (k, v) => k = "SpaceAfter" andalso v = "No") misc

  fun findSubstrFrom (hay : string, needle : string, start : int) : int option =
    let
      val hn = String.size hay
      val nn = String.size needle
      fun matchAt i j =
        if j >= nn then true
        else if String.sub (hay, i + j) = String.sub (needle, j) then matchAt i (j + 1)
        else false
      fun scan i =
        if i + nn > hn then NONE
        else if matchAt i 0 then SOME i
        else scan (i + 1)
    in
      if nn = 0 then SOME (Int.min (start, hn))
      else scan (Int.max (0, start))
    end

  fun conlluToDoc (sent : conllu_sentence) : NlpDoc.t =
    let
      val ctoks = #tokens sent
      val cn = Vector.length ctoks
      (* Collect MWT ranges: list of (lo, hi, form, spaceAfter) *)
      val mwts =
        Vector.foldr (fn (ct : conllu_token, acc) =>
          case #id ct of
            MultiwordId (lo, hi) => (lo, hi, #form ct, not (hasSpaceAfterNo (#misc ct))) :: acc
          | _ => acc) [] ctoks

      val wordToks =
        Vector.foldr (fn (ct : conllu_token, acc) =>
          case #id ct of
            WordId w => (w, ct) :: acc
          | _ => acc) [] ctoks

      val maxWordId =
        List.foldl (fn ((w, _), m) => Int.max (w, m)) 0 wordToks

      (* Map each word id covered by an MWT to its MWT record in O(n log n). *)
      val mwtByWordId : (int * int * string * bool) IntMap.map =
        List.foldl (fn (mwt as (lo, hi, _, _), m) =>
          let
            val hiBound = Int.min (hi, maxWordId)
            fun addRange (w, acc) =
              if w > hiBound then acc
              else addRange (w + 1, IntMap.insert (acc, w, mwt))
          in
            addRange (lo, m)
          end) IntMap.empty mwts

      fun findMwtFor (wid : int) = IntMap.find (mwtByWordId, wid)

      val rawText =
        case #text sent of
          SOME t => t
        | NONE =>
            let
              val buf = CharBuf.new 64
              fun build (i, activeMwtEnd) =
                if i >= cn then ()
                else
                  let val ct = Vector.sub (ctoks, i)
                  in
                    case #id ct of
                      EmptyId _ => build (i + 1, activeMwtEnd)
                    | MultiwordId (_, hi) =>
                        (CharBuf.pushString (buf, #form ct);
                         if not (hasSpaceAfterNo (#misc ct)) andalso hi < maxWordId then
                           CharBuf.pushChar (buf, #" ")
                         else ();
                         build (i + 1, Int.max (activeMwtEnd, hi)))
                    | WordId w =>
                        if w <= activeMwtEnd then
                          build (i + 1, activeMwtEnd)
                        else
                          (CharBuf.pushString (buf, #form ct);
                           if not (hasSpaceAfterNo (#misc ct)) andalso w < maxWordId then
                             CharBuf.pushChar (buf, #" ")
                           else ();
                           build (i + 1, activeMwtEnd))
                  end
            in
              build (0, 0);
              CharBuf.toString buf
            end

      val textLen = String.size rawText
      val cursor = ref 0
      val mwtCache = ref (IntMap.empty : (int * int) IntMap.map)

      fun findMwtSpan (lo, _, mwtForm) =
        case IntMap.find (!mwtCache, lo) of
          SOME sp => sp
        | NONE =>
            let
              val (s, e) =
                case findSubstrFrom (rawText, mwtForm, !cursor) of
                  SOME idx => (idx, idx + String.size mwtForm)
                | NONE => (Int.min (!cursor, textLen), Int.min (!cursor, textLen))
            in
              cursor := e;
              mwtCache := IntMap.insert (!mwtCache, lo, (s, e));
              (s, e)
            end

      val docTokList =
        List.map (fn (wid, ct : conllu_token) =>
          let
            val (spStart, spEnd, spaceAfter) =
              case findMwtFor wid of
                SOME (lo, hi, mwtForm, mwtSpaceAfter) =>
                  let val (ms, me) = findMwtSpan (lo, hi, mwtForm)
                  in (ms, me, if wid = hi then mwtSpaceAfter else false) end
              | NONE =>
                  let
                    val (s, e) =
                      case findSubstrFrom (rawText, #form ct, !cursor) of
                        SOME idx => (idx, idx + String.size (#form ct))
                      | NONE => (Int.min (!cursor, textLen), Int.min (!cursor, textLen))
                  in
                    cursor := e;
                    (s, e, not (hasSpaceAfterNo (#misc ct)))
                  end
          in
            {
              id = wid,
              form = #form ct,
              span = NlpSpan.byteSpan (spStart, spEnd),
              lemma = #lemma ct,
              upos = #upos ct,
              xpos = #xpos ct,
              feats = #feats ct,
              head = #head ct,
              deprel = #deprel ct,
              spaceAfter = spaceAfter
            } : NlpDoc.token
          end) wordToks

      val tokVec = Vector.fromList docTokList
      val nDocToks = Vector.length tokVec
      val sentVec =
        if nDocToks = 0 then Vector.fromList []
        else
          let
            val loB = #startByte (#span (Vector.sub (tokVec, 0)))
            val hiB = #endByte (#span (Vector.sub (tokVec, nDocToks - 1)))
          in
            Vector.fromList [{
              startToken = 0,
              endToken = nDocToks,
              span = NlpSpan.byteSpan (loB, Int.max (loB, hiB))
            }]
          end
      val doc0 = NlpDoc.fromTokens {text = rawText, tokens = tokVec, sentences = sentVec}
    in
      case #sentId sent of
        SOME sid => NlpDoc.withProp ("sent_id", sid) doc0
      | NONE => doc0
    end

  fun docToConllu (doc : NlpDoc.t) : conllu_sentence list =
    let
      val toks = NlpDoc.tokens doc
      val sents = NlpDoc.sentences doc
      val raw = NlpDoc.text doc
      val docSid = NlpDoc.prop (doc, "sent_id")
      fun convertSlice (lo, hi, sentTextOpt, sidOpt) : conllu_sentence =
        let
          val ctoks =
            Vector.tabulate (hi - lo, fn i =>
              let
                val t = Vector.sub (toks, lo + i)
                val misc = if #spaceAfter t then [] else [("SpaceAfter", "No")]
                val deps =
                  case (#head t, #deprel t) of
                    (SOME h, SOME r) => [(Int.toString h, r)]
                  | _ => []
              in
                {
                  id = WordId (i + 1),
                  form = #form t,
                  lemma = #lemma t,
                  upos = #upos t,
                  xpos = #xpos t,
                  feats = #feats t,
                  head = #head t,
                  deprel = #deprel t,
                  deps = deps,
                  misc = misc
                }
              end)
        in
          {
            comments = [],
            sentId = sidOpt,
            text = sentTextOpt,
            tokens = ctoks
          }
        end
    in
      if Vector.length sents = 0 then
        if Vector.length toks = 0 then []
        else [convertSlice (0, Vector.length toks, SOME raw, docSid)]
      else
        List.tabulate (Vector.length sents, fn idx =>
          let
            val s = Vector.sub (sents, idx)
            val txt = NlpSpan.slice (raw, #span s)
            val sid =
              case docSid of
                NONE => NONE
              | SOME base =>
                  if Vector.length sents = 1 then SOME base
                  else SOME (base ^ "#" ^ Int.toString idx)
          in
            convertSlice (#startToken s, #endToken s, SOME txt, sid)
          end)
    end

  (* ---- CoNLL-2003 BIO ---- *)

  fun splitWsCols (s : string) : string list =
    String.tokens (fn c => c = #" " orelse c = #"\t") s

  fun parseConll2003Token (line : string) : conll2003_token =
    case splitWsCols line of
      [form, pos, chunk, ner] => {form = form, pos = pos, chunk = chunk, ner = ner}
    | [form, ner] => {form = form, pos = "_", chunk = "_", ner = ner}
    | cols =>
        NlpError.fail (
          NlpError.Format,
          "CoNLL-2003 expected 2 or 4 columns, got " ^ Int.toString (List.length cols)
        )

  fun streamConll2003Lines (lim : NlpLimits.t) (nextLine : unit -> string option)
      (onSentence : conll2003_token vector -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val maxLine = lineCap lim
      val maxToks = #maxTokens lim
      fun loop (toksRev, nToks) =
        case nextLine () of
          NONE =>
            if nToks > 0 then onSentence (Vector.fromList (List.rev toksRev)) else ()
        | SOME line =>
            let val _ = NlpLimits.checkCap ("lineBytes", maxLine, String.size line)
            in
              if isBlankLine line then
                (if nToks > 0 then onSentence (Vector.fromList (List.rev toksRev)) else ();
                 loop ([], 0))
              else if startsWith ("-DOCSTART-", trim line) then
                (if nToks > 0 then onSentence (Vector.fromList (List.rev toksRev)) else ();
                 loop ([], 0))
              else
                let
                  val nToks' = nToks + 1
                  val _ = NlpLimits.checkCap ("tokens", maxToks, nToks')
                  val tok = parseConll2003Token line
                in
                  loop (tok :: toksRev, nToks')
                end
            end
    in
      loop ([], 0)
    end

  fun streamConll2003File (lim : NlpLimits.t) (path : string)
      (onSentence : conll2003_token vector -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val (nextLine, closeFn) = makeFileLinePuller (lim, path)
    in
      (streamConll2003Lines lim nextLine onSentence before closeFn ())
      handle e => (closeFn (); raise e)
    end

  fun parseConll2003String (lim : NlpLimits.t) (text : string) : conll2003_token vector list =
    let
      val () = NlpLimits.validate lim
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes lim, String.size text)
      val acc = ref []
      val pull = makeStringLinePuller (lim, text)
    in
      streamConll2003Lines lim pull (fn s => acc := s :: !acc);
      List.rev (!acc)
    end

  fun toConll2003String (sents : conll2003_token vector list) : string =
    let
      val buf = CharBuf.new 128
      fun emitSent (sv : conll2003_token vector) = (
        Vector.app (fn (t : conll2003_token) => (
          CharBuf.pushString (buf, #form t);
          CharBuf.pushChar (buf, #" ");
          CharBuf.pushString (buf, #pos t);
          CharBuf.pushChar (buf, #" ");
          CharBuf.pushString (buf, #chunk t);
          CharBuf.pushChar (buf, #" ");
          CharBuf.pushString (buf, #ner t);
          CharBuf.pushChar (buf, #"\n")
        )) sv;
        CharBuf.pushChar (buf, #"\n")
      )
    in
      List.app emitSent sents;
      CharBuf.toString buf
    end

  fun conll2003ToDoc (sent : conll2003_token vector) : NlpDoc.t =
    let
      val n = Vector.length sent
      val buf = CharBuf.new (n * 6)
      fun buildToks (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val ct = Vector.sub (sent, i)
            val _ = if i > 0 then CharBuf.pushChar (buf, #" ") else ()
            val startB = CharBuf.length buf
            val _ = CharBuf.pushString (buf, #form ct)
            val endB = CharBuf.length buf
            val xposOpt = if #pos ct = "_" then NONE else SOME (#pos ct)
            val tok : NlpDoc.token = {
              id = i + 1,
              form = #form ct,
              span = NlpSpan.byteSpan (startB, endB),
              lemma = NONE,
              upos = NONE,
              xpos = xposOpt,
              feats = [],
              head = NONE,
              deprel = NONE,
              spaceAfter = i + 1 < n
            }
          in
            buildToks (i + 1, tok :: acc)
          end
      val tokVec = Vector.fromList (buildToks (0, []))
      val raw = CharBuf.toString buf
      val sentVec =
        if n = 0 then Vector.fromList []
        else Vector.fromList [{
          startToken = 0,
          endToken = n,
          span = NlpSpan.byteSpan (0, String.size raw)
        }]
      val nerTags = Vector.map #ner sent
      val spans = NlpTag.decodeEntities NlpTag.BIO nerTags
      val ents =
        Vector.fromList (List.map (fn (sp : NlpTag.entity_span) =>
          let
            val loB = #startByte (#span (Vector.sub (tokVec, #startToken sp)))
            val hiB = #endByte (#span (Vector.sub (tokVec, #endToken sp - 1)))
          in
            {
              label = #label sp,
              startToken = #startToken sp,
              endToken = #endToken sp,
              span = NlpSpan.byteSpan (loB, hiB),
              score = 1.0
            } : NlpDoc.entity
          end) spans)
    in
      NlpDoc.withEntities ents
        (NlpDoc.fromTokens {text = raw, tokens = tokVec, sentences = sentVec})
    end

  (* ---- Penn Treebank S-expressions ---- *)

  fun streamPtbChars (lim : NlpLimits.t) (nextChunk : unit -> string option)
      (onTree : NlpParse.tree -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val maxBytes = #maxInputBytes lim
      val maxDepth = Int.min (256, Int.max (64, #maxChartLen lim))
      val buf = CharBuf.newBounded {initial = 256, maxLen = maxBytes}
      val depth = ref 0
      val inString = ref false
      val escaped = ref false
      val inComment = ref false

      fun feedChar (c : char) =
        if !inComment then
          if c = #"\n" then inComment := false else ()
        else if !depth = 0 then
          if isSpaceChar c then ()
          else if c = #";" then inComment := true
          else if c = #"(" then (
            depth := 1;
            inString := false;
            escaped := false;
            CharBuf.clear buf;
            CharBuf.pushChar (buf, c)
          ) else
            NlpError.fail (
              NlpError.Syntax,
              "unexpected character '" ^ String.str c ^ "' outside S-expression in PTB corpus"
            )
        else (
          (CharBuf.pushChar (buf, c)
           handle CharBuf.CapacityExceeded =>
             NlpError.fail (
               NlpError.LimitExceeded,
               "PTB tree size exceeds maxInputBytes " ^ Int.toString maxBytes
             ));
          if !inString then
            if !escaped then escaped := false
            else if c = #"\\" then escaped := true
            else if c = #"\"" then inString := false
            else ()
          else
            if c = #"\"" then inString := true
            else if c = #"(" then
              let val d = !depth + 1
              in
                if d > maxDepth then
                  NlpError.fail (
                    NlpError.LimitExceeded,
                    "PTB S-expression nesting depth " ^ Int.toString d
                    ^ " exceeds limit " ^ Int.toString maxDepth
                  )
                else ();
                depth := d
              end
            else if c = #")" then
              let val d = !depth - 1
              in
                depth := d;
                if d = 0 then (
                  onTree (NlpParse.treeFromSexpr lim (CharBuf.toString buf));
                  CharBuf.clear buf
                ) else ()
              end
            else ()
        )

      fun loop () =
        case nextChunk () of
          NONE =>
            if !depth > 0 then
              NlpError.fail (NlpError.Syntax, "unclosed '(' at end of PTB corpus")
            else
              ()
        | SOME s =>
            let
              val n = String.size s
              fun scan i = if i >= n then () else (feedChar (String.sub (s, i)); scan (i + 1))
            in
              scan 0;
              loop ()
            end
    in
      loop ()
    end

  fun parsePtbCorpus (lim : NlpLimits.t) (text : string) : NlpParse.tree list =
    let
      val () = NlpLimits.validate lim
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes lim, String.size text)
      val done = ref false
      val acc = ref []
      fun nextChunk () =
        if !done then NONE
        else (done := true; SOME text)
    in
      streamPtbChars lim nextChunk (fn t => acc := t :: !acc);
      List.rev (!acc)
    end

  fun streamPtbFile (lim : NlpLimits.t) (path : string) (onTree : NlpParse.tree -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val ins =
        TextIO.openIn path
        handle IO.Io {name, cause, ...} =>
          NlpError.fail (NlpError.Format, "cannot open PTB file '" ^ name ^ "': " ^ General.exnMessage cause)
      fun nextChunk () =
        let val s = TextIO.inputN (ins, 8192)
        in if String.size s = 0 then NONE else SOME s end
    in
      (streamPtbChars lim nextChunk onTree before (TextIO.closeIn ins handle _ => ()))
      handle e => (TextIO.closeIn ins handle _ => (); raise e)
    end

  (* ---- JSONL & TSV ---- *)

  fun streamJsonlLines (lim : NlpLimits.t) (nextLine : unit -> string option)
      (onValue : Json.value -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val maxLine = lineCap lim
      fun loop () =
        case nextLine () of
          NONE => ()
        | SOME line =>
            let val _ = NlpLimits.checkCap ("lineBytes", maxLine, String.size line)
            in
              if isBlankLine line then loop ()
              else
                let
                  val v =
                    Json.parse line
                    handle JsonPos.JsonError err =>
                      NlpError.fail (NlpError.Format, "invalid JSONL line: " ^ #message err)
                in
                  onValue v;
                  loop ()
                end
            end
    in
      loop ()
    end

  fun streamJsonlFile (lim : NlpLimits.t) (path : string) (onValue : Json.value -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val (nextLine, closeFn) = makeFileLinePuller (lim, path)
    in
      (streamJsonlLines lim nextLine onValue before closeFn ())
      handle e => (closeFn (); raise e)
    end

  fun streamTsvLines (lim : NlpLimits.t) ({hasHeader} : {hasHeader : bool})
      (nextLine : unit -> string option) (onRow : string list -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val maxLine = lineCap lim
      fun loop (needSkipHeader : bool) =
        case nextLine () of
          NONE => ()
        | SOME line =>
            let val _ = NlpLimits.checkCap ("lineBytes", maxLine, String.size line)
            in
              if isBlankLine line then loop needSkipHeader
              else if needSkipHeader then loop false
              else (
                onRow (String.fields (fn c => c = #"\t") line);
                loop false
              )
            end
    in
      loop hasHeader
    end

  fun streamTsvFile (lim : NlpLimits.t) (opts : {hasHeader : bool}) (path : string)
      (onRow : string list -> unit) : unit =
    let
      val () = NlpLimits.validate lim
      val (nextLine, closeFn) = makeFileLinePuller (lim, path)
    in
      (streamTsvLines lim opts nextLine onRow before closeFn ())
      handle e => (closeFn (); raise e)
    end

  (* ---- Princeton WordNet Reader ---- *)

  fun asciiLower (s : string) : string =
    String.map (fn c =>
      if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c) s

  fun normalizeWnLemma (s : string) : string =
    String.map (fn c =>
      if c = #" " then #"_"
      else if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32)
      else c) s

  fun stripWnAdjMarker (s : string) : string =
    let
      val n = String.size s
      fun stripSuffix suf =
        let val sn = String.size suf
        in
          if n > sn andalso String.substring (s, n - sn, sn) = suf then
            SOME (String.substring (s, 0, n - sn))
          else
            NONE
        end
    in
      case stripSuffix "(p)" of
        SOME r => r
      | NONE =>
          (case stripSuffix "(a)" of
             SOME r => r
           | NONE =>
               (case stripSuffix "(ip)" of
                  SOME r => r
                | NONE => s))
    end

  fun parseHexInt (what : string, s : string) : int =
    let
      val n = String.size s
      fun hexVal c =
        if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
        else if c >= #"a" andalso c <= #"f" then 10 + Char.ord c - Char.ord #"a"
        else if c >= #"A" andalso c <= #"F" then 10 + Char.ord c - Char.ord #"A"
        else NlpError.fail (NlpError.Format, "invalid hex digit in " ^ what ^ ": '" ^ s ^ "'")
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc * 16 + hexVal (String.sub (s, i)))
    in
      if n = 0 then NlpError.fail (NlpError.Format, "empty hex integer in " ^ what)
      else loop (0, 0)
    end
    handle Overflow =>
      NlpError.fail (NlpError.LimitExceeded, what ^ " hex integer overflow")

  fun parseWnPosCode (s : string) : wn_pos =
    case asciiLower s of
      "n" => WnNoun
    | "noun" => WnNoun
    | "v" => WnVerb
    | "verb" => WnVerb
    | "a" => WnAdj
    | "s" => WnAdj
    | "adj" => WnAdj
    | "r" => WnAdv
    | "adv" => WnAdv
    | _ => NlpError.fail (NlpError.Format, "invalid WordNet POS code '" ^ s ^ "'")

  fun isWnHeaderLine (line : string) : bool =
    startsWith ("  ", line) orelse isBlankLine line

  fun parseWnDataLine (line : string) : wn_synset =
    let
      val (mainPart, glossPart) =
        let
          val n = String.size line
          fun findBar i =
            if i >= n then NONE
            else if String.sub (line, i) = #"|" then SOME i
            else findBar (i + 1)
        in
          case findBar 0 of
            SOME k =>
              (String.substring (line, 0, k),
               trim (String.substring (line, k + 1, n - k - 1)))
          | NONE => (line, "")
        end
      val toks = Vector.fromList (String.tokens isSpaceChar mainPart)
      val nt = Vector.length toks
      fun tokAt idx =
        if idx < nt then Vector.sub (toks, idx)
        else NlpError.fail (NlpError.Format, "truncated WordNet data line")
      val offset = parseExactInt ("WordNet offset", tokAt 0)
      val _ = tokAt 1 (* lex_filenum *)
      val pos = parseWnPosCode (tokAt 2)
      val wCnt = parseHexInt ("WordNet w_cnt", tokAt 3)
      fun readWords (i, idx, acc) =
        if i >= wCnt then (List.rev acc, idx)
        else
          let
            val rawW = stripWnAdjMarker (tokAt idx)
            val _ = tokAt (idx + 1) (* lex_id *)
          in
            readWords (i + 1, idx + 2, rawW :: acc)
          end
      val (words, idxAfterWords) = readWords (0, 4, [])
      val pCnt = parseExactInt ("WordNet p_cnt", tokAt idxAfterWords)
      fun readPtrs (i, idx, acc) =
        if i >= pCnt then List.rev acc
        else
          let
            val sym = tokAt idx
            val tgtOff = parseExactInt ("WordNet ptr offset", tokAt (idx + 1))
            val tgtPos = parseWnPosCode (tokAt (idx + 2))
            val _ = tokAt (idx + 3) (* source/target *)
          in
            readPtrs (i + 1, idx + 4, {symbol = sym, targetOffset = tgtOff, targetPos = tgtPos} :: acc)
          end
      val pointers = readPtrs (0, idxAfterWords + 1, [])
    in
      {
        offset = offset,
        pos = pos,
        words = words,
        pointers = pointers,
        gloss = glossPart
      }
    end

  fun parseWnIndexLine (line : string) : (string * int list) =
    let
      val toks = Vector.fromList (String.tokens isSpaceChar line)
      val nt = Vector.length toks
      fun tokAt idx =
        if idx < nt then Vector.sub (toks, idx)
        else NlpError.fail (NlpError.Format, "truncated WordNet index line")
      val lemma = normalizeWnLemma (tokAt 0)
      val _ = parseWnPosCode (tokAt 1)
      val synCnt = parseExactInt ("WordNet synset_cnt", tokAt 2)
      val pCnt = parseExactInt ("WordNet p_cnt", tokAt 3)
      val offStart = 4 + pCnt + 2
      fun readOffsets (i, acc) =
        if i >= synCnt then List.rev acc
        else readOffsets (i + 1, parseExactInt ("WordNet index offset", tokAt (offStart + i)) :: acc)
    in
      (lemma, readOffsets (0, []))
    end

  fun buildPosStore (lim : NlpLimits.t, indexStr : string, dataStr : string, excStr : string) : wn_pos_store =
    let
      val maxVocab = #maxVocabSize lim
      val synMapRef = ref IntMap.empty
      val dataIdxRevRef = ref StringMap.empty
      val idxMapRef = ref StringMap.empty
      val excMapRef = ref StringMap.empty
      val countRef = ref 0

      fun bump () =
        let val c = !countRef + 1
        in
          countRef := c;
          NlpLimits.checkCap ("WordNet entries", maxVocab, c)
        end

      val dataPull = makeStringLinePuller (lim, dataStr)
      fun loadData () =
        case dataPull () of
          NONE => ()
        | SOME line =>
            (if isWnHeaderLine line then ()
             else
               let
                 val _ = bump ()
                 val syn = parseWnDataLine line
               in
                 synMapRef := IntMap.insert (!synMapRef, #offset syn, syn);
                 List.app (fn w =>
                   let val key = normalizeWnLemma w
                   in
                     dataIdxRevRef :=
                       StringMap.insertWith (fn (old, new) => new @ old)
                         (!dataIdxRevRef, key, [#offset syn])
                   end) (#words syn)
               end;
             loadData ())

      val idxPull = makeStringLinePuller (lim, indexStr)
      fun loadIndex () =
        case idxPull () of
          NONE => ()
        | SOME line =>
            (if isWnHeaderLine line then ()
             else
               let
                 val _ = bump ()
                 val (lemma, offs) = parseWnIndexLine line
               in
                 idxMapRef := StringMap.insert (!idxMapRef, lemma, offs)
               end;
             loadIndex ())

      val excPull = makeStringLinePuller (lim, excStr)
      fun loadExc () =
        case excPull () of
          NONE => ()
        | SOME line =>
            (if isBlankLine line then ()
             else
               case String.tokens isSpaceChar line of
                 inflected :: bases =>
                   let val key = normalizeWnLemma inflected
                   in
                     excMapRef := StringMap.insert (!excMapRef, key, List.map normalizeWnLemma bases)
                   end
               | [] => ();
             loadExc ())
    in
      loadData ();
      idxMapRef := StringMap.map List.rev (!dataIdxRevRef);
      loadIndex ();
      loadExc ();
      {synsets = !synMapRef, index = !idxMapRef, exc = !excMapRef}
    end

  fun loadWordNetStrings (lim : NlpLimits.t) (files : {
      nounIndex : string, nounData : string, nounExc : string,
      verbIndex : string, verbData : string, verbExc : string,
      adjIndex : string, adjData : string, adjExc : string,
      advIndex : string, advData : string, advExc : string
    }) : wordnet =
    let
      val () = NlpLimits.validate lim
      val totalBytes =
        String.size (#nounIndex files) + String.size (#nounData files) + String.size (#nounExc files)
        + String.size (#verbIndex files) + String.size (#verbData files) + String.size (#verbExc files)
        + String.size (#adjIndex files) + String.size (#adjData files) + String.size (#adjExc files)
        + String.size (#advIndex files) + String.size (#advData files) + String.size (#advExc files)
      val () = NlpLimits.checkCap ("WordNet totalBytes", #maxDecompressedBytes lim, totalBytes)
    in
      {
        noun = buildPosStore (lim, #nounIndex files, #nounData files, #nounExc files),
        verb = buildPosStore (lim, #verbIndex files, #verbData files, #verbExc files),
        adj = buildPosStore (lim, #adjIndex files, #adjData files, #adjExc files),
        adv = buildPosStore (lim, #advIndex files, #advData files, #advExc files)
      }
    end

  fun readOptionalWnFile (lim : NlpLimits.t, budgetLeft : int ref, path : string) : string * bool =
    if not ((OS.FileSys.access (path, [OS.FileSys.A_READ])) handle _ => false) then
      ("", false)
    else
      let
        val content =
          FileIo.readTextBounded (IntInf.fromInt (!budgetLeft), path)
          handle FileIo.FileTooLarge {limit, ...} =>
            NlpError.fail (
              NlpError.LimitExceeded,
              "WordNet file '" ^ path ^ "' exceeds remaining byte budget " ^ IntInf.toString limit
            )
               | IO.Io {name, cause, ...} =>
            NlpError.fail (NlpError.Format, "cannot read WordNet file '" ^ name ^ "': " ^ General.exnMessage cause)
      in
        budgetLeft := !budgetLeft - String.size content;
        (content, true)
      end

  fun loadWordNetDir (lim : NlpLimits.t) (dir : string) : wordnet =
    let
      val () = NlpLimits.validate lim
      val isDir = (OS.FileSys.isDir dir) handle _ => false
      val _ =
        if not isDir then
          NlpError.fail (NlpError.Format, "WordNet directory not found: '" ^ dir ^ "'")
        else ()
      val budget = ref (#maxDecompressedBytes lim)
      fun rd name = readOptionalWnFile (lim, budget, OS.Path.joinDirFile {dir = dir, file = name})
      val (nounIdx, h1) = rd "index.noun"
      val (nounDat, h2) = rd "data.noun"
      val (nounExc, _) = rd "noun.exc"
      val (verbIdx, h3) = rd "index.verb"
      val (verbDat, h4) = rd "data.verb"
      val (verbExc, _) = rd "verb.exc"
      val (adjIdx, h5) = rd "index.adj"
      val (adjDat, h6) = rd "data.adj"
      val (adjExc, _) = rd "adj.exc"
      val (advIdx, h7) = rd "index.adv"
      val (advDat, h8) = rd "data.adv"
      val (advExc, _) = rd "adv.exc"
    in
      if not (h1 orelse h2 orelse h3 orelse h4 orelse h5 orelse h6 orelse h7 orelse h8) then
        NlpError.fail (NlpError.Format, "no WordNet index.* or data.* files found in '" ^ dir ^ "'")
      else
        loadWordNetStrings lim {
          nounIndex = nounIdx, nounData = nounDat, nounExc = nounExc,
          verbIndex = verbIdx, verbData = verbDat, verbExc = verbExc,
          adjIndex = adjIdx, adjData = adjDat, adjExc = adjExc,
          advIndex = advIdx, advData = advDat, advExc = advExc
        }
    end

  fun posStore (wn : wordnet, pos : wn_pos) : wn_pos_store =
    case pos of
      WnNoun => #noun wn
    | WnVerb => #verb wn
    | WnAdj => #adj wn
    | WnAdv => #adv wn

  fun wordnetLookup (wn : wordnet) (pos : wn_pos, word : string) : wn_synset list =
    let
      val store = posStore (wn, pos)
      val key = normalizeWnLemma word
    in
      case StringMap.find (#index store, key) of
        NONE => []
      | SOME offs =>
          List.mapPartial (fn off => IntMap.find (#synsets store, off)) offs
    end

  fun wordnetExceptions (wn : wordnet) (pos : wn_pos, form : string) : string list =
    let
      val store = posStore (wn, pos)
      val key = normalizeWnLemma form
    in
      case StringMap.find (#exc store, key) of
        NONE => []
      | SOME bases => bases
    end

  fun followPointers (wn : wordnet, syms : string list, syn : wn_synset) : wn_synset list =
    List.mapPartial (fn (p : wn_pointer) =>
      if List.exists (fn s => s = #symbol p) syms then
        IntMap.find (#synsets (posStore (wn, #targetPos p)), #targetOffset p)
      else
        NONE) (#pointers syn)

  fun hypernyms (wn : wordnet) (syn : wn_synset) : wn_synset list =
    followPointers (wn, ["@", "@i"], syn)

  fun hyponyms (wn : wordnet) (syn : wn_synset) : wn_synset list =
    followPointers (wn, ["~", "~i"], syn)

  fun toMorphyLookup (wn : wordnet) : {lookup : string * string -> bool} =
    let
      fun hasInPos (pos : wn_pos, key : string) : bool =
        let val store = posStore (wn, pos)
        in StringMap.member (#index store, key) end
      fun lookupFn (posStr : string, word : string) : bool =
        let val key = normalizeWnLemma word
        in
          case asciiLower posStr of
            "n" => hasInPos (WnNoun, key)
          | "noun" => hasInPos (WnNoun, key)
          | "v" => hasInPos (WnVerb, key)
          | "verb" => hasInPos (WnVerb, key)
          | "a" => hasInPos (WnAdj, key)
          | "s" => hasInPos (WnAdj, key)
          | "adj" => hasInPos (WnAdj, key)
          | "r" => hasInPos (WnAdv, key)
          | "adv" => hasInPos (WnAdv, key)
          | "" =>
              hasInPos (WnNoun, key) orelse hasInPos (WnVerb, key)
              orelse hasInPos (WnAdj, key) orelse hasInPos (WnAdv, key)
          | _ => false
        end
    in
      {lookup = lookupFn}
    end
end
