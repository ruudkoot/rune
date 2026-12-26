(* Unified spellchecking over SymSpell, BK-tree, Hunspell dictionaries, and
   NlpDoc.t documents (docs/plans/lib/nlp.md, M9).

   Implements: SPELLCHECK *)
structure Spellcheck :> SPELLCHECK =
struct
  (* ---- SymSpell ---- *)

  type symspell = {
    maxEditDistance : int,
    prefixLength : int,
    terms : (string * int) vector,
    exact : int StringTable.table,
    deletes : int list StringTable.table
  }

  type symspell_hit = {
    term : string,
    distance : int,
    frequency : int
  }

  fun scalarSlices (s : string) : string vector =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val (_, w) = Utf8.next (s, i)
          in go (i + w, String.substring (s, i, w) :: acc) end
    in
      go (0, [])
    end

  fun prefixSlices (v : string vector, maxLen : int) : string vector =
    let
      val n = Vector.length v
    in
      if n <= maxLen then v
      else Vector.tabulate (maxLen, fn i => Vector.sub (v, i))
    end

  fun sliceVecToString (v : string vector) : string =
    let
      val n = Vector.length v
      val buf = CharBuf.new n
      fun go i =
        if i >= n then CharBuf.toString buf
        else (CharBuf.pushString (buf, Vector.sub (v, i)); go (i + 1))
    in
      go 0
    end

  fun deleteAt (v : string vector, skipIdx : int) : string vector =
    let
      val n = Vector.length v
    in
      Vector.tabulate (n - 1, fn i =>
        if i < skipIdx then Vector.sub (v, i) else Vector.sub (v, i + 1))
    end

  fun generateDeletes (prefixVec : string vector, maxDist : int) : string list =
    let
      val seen = StringTable.new 16
      val pStr = sliceVecToString prefixVec
      val () = StringTable.insert (seen, pStr, ())
      val resultRev = ref [pStr]
      fun bfs (queue : (string vector * int) list) : unit =
        case queue of
          [] => ()
        | (cur, d) :: rest =>
            if d >= maxDist orelse Vector.length cur = 0 then bfs rest
            else
              let
                val len = Vector.length cur
                fun gen (i, qAcc) =
                  if i >= len then qAcc
                  else
                    let
                      val sub = deleteAt (cur, i)
                      val subStr = sliceVecToString sub
                    in
                      if StringTable.member (seen, subStr) then gen (i + 1, qAcc)
                      else
                        (StringTable.insert (seen, subStr, ());
                         resultRev := subStr :: !resultRev;
                         gen (i + 1, (sub, d + 1) :: qAcc))
                    end
                val nextItems = gen (0, [])
              in
                bfs (rest @ List.rev nextItems)
              end
    in
      bfs [(prefixVec, 0)];
      List.rev (!resultRev)
    end

  fun buildSymSpell {maxEditDistance : int, prefixLength : int} (entries : (string * int) list) : symspell =
    if maxEditDistance < 0 then
      NlpError.fail (NlpError.Format, "SymSpell maxEditDistance must be >= 0")
    else if prefixLength < 1 then
      NlpError.fail (NlpError.Format, "SymSpell prefixLength must be >= 1")
    else
      let
        (* Deduplicate keeping highest frequency *)
        val dedup =
          List.foldl (fn ((term, freq), m) =>
            case StringMap.find (m, term) of
              SOME oldF => StringMap.insert (m, term, Int.max (oldF, freq))
            | NONE => StringMap.insert (m, term, freq)) StringMap.empty entries
        val dedupList = StringMap.toList dedup
        val nTerms = List.length dedupList
        val terms = Vector.fromList dedupList
        val exact = StringTable.new (Int.max (16, nTerms))
        val deletes = StringTable.new (Int.max (32, nTerms * 2))
        val () = Vector.appi (fn (tid, (term, _)) =>
          let
            val () = StringTable.insert (exact, term, tid)
            val pVec = prefixSlices (scalarSlices term, prefixLength)
            val delKeys = generateDeletes (pVec, maxEditDistance)
          in
            List.app (fn dk =>
              let
                val prev = case StringTable.find (deletes, dk) of SOME xs => xs | NONE => []
              in
                StringTable.insert (deletes, dk, tid :: prev)
              end) delKeys
          end) terms
      in
        {
          maxEditDistance = maxEditDistance,
          prefixLength = prefixLength,
          terms = terms,
          exact = exact,
          deletes = deletes
        }
      end

  fun lookupSymSpell (ss : symspell) {maxEditDistance : int, maxSuggestions : int} (query : string) : symspell_hit list =
    if maxEditDistance < 0 orelse maxEditDistance > #maxEditDistance ss then
      NlpError.fail (
        NlpError.Format,
        "lookupSymSpell maxEditDistance " ^ Int.toString maxEditDistance
        ^ " out of built range [0, " ^ Int.toString (#maxEditDistance ss) ^ "]"
      )
    else if maxSuggestions <= 0 then []
    else
      let
        val exactTbl = #exact ss
        val terms = #terms ss
      in
        case StringTable.find (exactTbl, query) of
          SOME tid =>
            if maxEditDistance = 0 orelse maxSuggestions = 1 then
              let val (t, f) = Vector.sub (terms, tid)
              in [{term = t, distance = 0, frequency = f}] end
            else
              let
                (* Still find other close matches if maxSuggestions > 1 *)
                val delTbl = #deletes ss
                val qPrefix = prefixSlices (scalarSlices query, #prefixLength ss)
                val qDeletes = generateDeletes (qPrefix, maxEditDistance)
                val seenIds = ref (IntSet.singleton tid)
                val (t0, f0) = Vector.sub (terms, tid)
                val hitsRev = ref [{term = t0, distance = 0, frequency = f0}]
                fun considerId id =
                  if IntSet.member (!seenIds, id) then ()
                  else
                    let
                      val _ = seenIds := IntSet.add (!seenIds, id)
                      val (cand, freq) = Vector.sub (terms, id)
                      val dist = NlpSimilarity.damerauLevenshtein (query, cand)
                    in
                      if dist <= maxEditDistance then
                        hitsRev := {term = cand, distance = dist, frequency = freq} :: !hitsRev
                      else ()
                    end
                val () = List.app (fn dk =>
                  case StringTable.find (delTbl, dk) of
                    NONE => ()
                  | SOME ids => List.app considerId ids) qDeletes
                val sorted =
                  ListSort.sort (fn (a, b) =>
                    case Int.compare (#distance a, #distance b) of
                      EQUAL =>
                        (case Int.compare (#frequency b, #frequency a) of
                           EQUAL => String.compare (#term a, #term b)
                         | ord => ord)
                    | ord => ord) (!hitsRev)
              in
                if List.length sorted > maxSuggestions then List.take (sorted, maxSuggestions)
                else sorted
              end
        | NONE =>
            let
              val delTbl = #deletes ss
              val qPrefix = prefixSlices (scalarSlices query, #prefixLength ss)
              val qDeletes = generateDeletes (qPrefix, maxEditDistance)
              val seenIds = ref IntSet.empty
              val hitsRev : symspell_hit list ref = ref []
              fun considerId id =
                if IntSet.member (!seenIds, id) then ()
                else
                  let
                    val _ = seenIds := IntSet.add (!seenIds, id)
                    val (cand, freq) = Vector.sub (terms, id)
                    val dist = NlpSimilarity.damerauLevenshtein (query, cand)
                  in
                    if dist <= maxEditDistance then
                      hitsRev := {term = cand, distance = dist, frequency = freq} :: !hitsRev
                    else ()
                  end
              val () = List.app (fn dk =>
                case StringTable.find (delTbl, dk) of
                  NONE => ()
                | SOME ids => List.app considerId ids) qDeletes
              val sorted =
                ListSort.sort (fn (a, b) =>
                  case Int.compare (#distance a, #distance b) of
                    EQUAL =>
                      (case Int.compare (#frequency b, #frequency a) of
                         EQUAL => String.compare (#term a, #term b)
                       | ord => ord)
                  | ord => ord) (!hitsRev)
            in
              if List.length sorted > maxSuggestions then List.take (sorted, maxSuggestions)
              else sorted
            end
      end

  (* ---- BK-tree ---- *)

  datatype metric = Levenshtein | DamerauLevenshtein | Osa

  datatype bk_node = BkNode of {
    term : string,
    children : bk_node IntMap.map
  }

  type bktree = {
    metric : metric,
    root : bk_node option
  }

  type bktree_hit = {
    term : string,
    distance : int
  }

  fun metricDist (m : metric) (a : string, b : string) : int =
    case m of
      Levenshtein => NlpSimilarity.levenshtein (a, b)
    | DamerauLevenshtein => NlpSimilarity.damerauLevenshtein (a, b)
    | Osa => NlpSimilarity.osa (a, b)

  fun insertBk (distFn : string * string -> int) (nodeOpt : bk_node option, w : string) : bk_node option =
    case nodeOpt of
      NONE => SOME (BkNode {term = w, children = IntMap.empty})
    | SOME (BkNode {term, children}) =>
        let
          val d = distFn (w, term)
        in
          if d = 0 then SOME (BkNode {term = term, children = children})
          else
            let
              val childOpt = IntMap.find (children, d)
              val child' =
                case insertBk distFn (childOpt, w) of
                  SOME c => c
                | NONE => BkNode {term = w, children = IntMap.empty}
            in
              SOME (BkNode {term = term, children = IntMap.insert (children, d, child')})
            end
        end

  fun buildBkTree (m : metric) (words : string list) : bktree =
    let
      val distFn = metricDist m
      val root = List.foldl (fn (w, acc) => insertBk distFn (acc, w)) NONE words
    in
      {metric = m, root = root}
    end

  fun lookupBkTree (bk : bktree) {maxDistance : int, maxSuggestions : int} (query : string) : bktree_hit list =
    if maxDistance < 0 then
      NlpError.fail (NlpError.Format, "lookupBkTree maxDistance must be >= 0")
    else if maxSuggestions <= 0 then []
    else
      case #root bk of
        NONE => []
      | SOME rootNode =>
          let
            val distFn = metricDist (#metric bk)
            (* OSA can violate triangle inequality by 1 on cyclic transpositions *)
            val slack = case #metric bk of Osa => 1 | _ => 0
            val hitsRev : bktree_hit list ref = ref []
            fun search (BkNode {term, children}) =
              let
                val d = distFn (query, term)
                val () = if d <= maxDistance then hitsRev := {term = term, distance = d} :: !hitsRev else ()
                val lo = d - maxDistance - slack
                val hi = d + maxDistance + slack
              in
                IntMap.foldRange (fn (_, child, ()) => search child) () (lo, hi + 1) children
              end
            val () = search rootNode
            val sorted =
              ListSort.sort (fn (a, b) =>
                case Int.compare (#distance a, #distance b) of
                  EQUAL => String.compare (#term a, #term b)
                | ord => ord) (!hitsRev)
          in
            if List.length sorted > maxSuggestions then List.take (sorted, maxSuggestions)
            else sorted
          end

  (* ---- Unified checker ---- *)

  datatype backend =
      HunspellBackend of Hunspell.dict * StringSet.set
    | SymSpellBackend of symspell * StringSet.set

  type checker = backend

  type diagnostic = {
    span : NlpSpan.byte_span,
    token : string,
    suggestions : string list
  }

  fun fromHunspell (d : Hunspell.dict) : checker =
    HunspellBackend (d, StringSet.empty)

  fun fromFrequencyList opts (entries : (string * int) list) : checker =
    SymSpellBackend (buildSymSpell opts entries, StringSet.empty)

  fun addUserWords (words : string list) (chk : checker) : checker =
    case chk of
      HunspellBackend (d, uset) =>
        let
          val d' = List.foldl (fn (w, acc) => Hunspell.addWord (acc, w)) d words
          val uset' = List.foldl (fn (w, s) => StringSet.add (s, w)) uset words
        in
          HunspellBackend (d', uset')
        end
    | SymSpellBackend (ss, uset) =>
        let
          val uset' = List.foldl (fn (w, s) => StringSet.add (s, w)) uset words
        in
          SymSpellBackend (ss, uset')
        end

  fun isCapitalizedOrUpper (s : string) : bool =
    if s = "" then false
    else
      let
        val (cp, _) = Utf8.next (s, 0)
        val cat = CodePoint.category cp
      in
        cat = CodePoint.UppercaseLetter orelse cat = CodePoint.TitlecaseLetter
      end

  fun check (chk : checker) (word : string) : bool =
    if word = "" then true
    else
      case chk of
        HunspellBackend (d, uset) =>
          StringSet.member (uset, word) orelse Hunspell.check d word
      | SymSpellBackend (ss, uset) =>
          StringSet.member (uset, word)
          orelse StringTable.member (#exact ss, word)
          orelse
          (isCapitalizedOrUpper word andalso
           let val lo = CaseFold.toLowerString word
           in
             StringSet.member (uset, lo) orelse StringTable.member (#exact ss, lo)
           end)

  fun dedupPreserve (xs : string list) : string list =
    let
      val seen = StringTable.new (Int.max (8, List.length xs))
      fun go ([], acc) = List.rev acc
        | go (x :: rest, acc) =
            if StringTable.member (seen, x) then go (rest, acc)
            else (StringTable.insert (seen, x, ()); go (rest, x :: acc))
    in
      go (xs, [])
    end

  fun suggest (chk : checker) {maxSuggestions : int} (word : string) : string list =
    if maxSuggestions <= 0 orelse word = "" then []
    else
      case chk of
        HunspellBackend (d, _) =>
          Hunspell.suggest d {maxSuggestions = maxSuggestions} word
      | SymSpellBackend (ss, uset) =>
          let
            val maxEd = #maxEditDistance ss
            val symHits = lookupSymSpell ss {maxEditDistance = maxEd, maxSuggestions = maxSuggestions} word
            val lowerHits =
              if isCapitalizedOrUpper word then
                lookupSymSpell ss {maxEditDistance = maxEd, maxSuggestions = maxSuggestions}
                  (CaseFold.toLowerString word)
              else []
            val userHits =
              StringSet.foldl (fn (u, acc) =>
                let val dist = NlpSimilarity.damerauLevenshtein (word, u)
                in
                  if dist <= maxEd then (dist, u) :: acc else acc
                end) [] uset
            val userSorted =
              List.map #2 (ListSort.sort (fn ((d1, s1), (d2, s2)) =>
                case Int.compare (d1, d2) of
                  EQUAL => String.compare (s1, s2)
                | ord => ord) userHits)
            val combined =
              dedupPreserve (
                List.map #term symHits
                @ userSorted
                @ List.map #term lowerHits
              )
          in
            if List.length combined > maxSuggestions then List.take (combined, maxSuggestions)
            else combined
          end

  fun hasUnicodeLetter (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then false
        else
          let
            val (cp, w) = Utf8.next (s, i)
          in
            if CodePoint.major (CodePoint.category cp) = CodePoint.Letter then true
            else go (i + w)
          end
    in
      go 0
    end

  fun checkDoc (chk : checker) {maxSuggestions : int} (doc : NlpDoc.t) : diagnostic list =
    let
      val toks = NlpDoc.tokens doc
      val rawItems : (NlpSpan.byte_span * string) list =
        if Vector.length toks > 0 then
          Vector.foldr (fn (tok, acc) => (#span tok, #form tok) :: acc) [] toks
        else
          List.map (fn (lo, hi, form) => (NlpSpan.byteSpan (lo, hi), form))
            (WordBreak.words (NlpDoc.text doc))
      fun step ((sp, form), acc) =
        if not (hasUnicodeLetter form) then acc
        else if check chk form then acc
        else
          {
            span = sp,
            token = form,
            suggestions = suggest chk {maxSuggestions = maxSuggestions} form
          } :: acc
    in
      List.rev (List.foldl step [] rawItems)
    end
end
