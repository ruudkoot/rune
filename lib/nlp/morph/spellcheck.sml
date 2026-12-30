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
    scalarLens : int vector,
    exact : int StringTable.table,
    deletes : int list StringTable.table
  }

  type symspell_hit = {
    term : string,
    distance : int,
    frequency : int
  }

  val maxDeletesPerWord = 65536
  val maxTotalDeletes = 2000000

  fun toScalarVec (s : string) : int vector =
    let
      val n = String.size s
      fun isAscii i =
        if i >= n then true
        else if Char.ord (String.sub (s, i)) < 128 then isAscii (i + 1)
        else false
    in
      if isAscii 0 then
        Vector.tabulate (n, fn i => Char.ord (String.sub (s, i)))
      else
        Vector.fromList (Utf8.explode s)
    end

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

  fun boundedDamerauLevenshtein (va : int vector, vb : int vector, maxDist : int) : int option =
    if maxDist < 0 then NONE
    else
      let
        val m0 = Vector.length va
        val n0 = Vector.length vb
      in
        if Int.abs (m0 - n0) > maxDist then NONE
        else
          let
            fun findPref p =
              if p < m0 andalso p < n0 andalso Vector.sub (va, p) = Vector.sub (vb, p) then
                findPref (p + 1)
              else p
            val pref = findPref 0
            fun findEnd (mi, ni) =
              if mi > pref andalso ni > pref andalso Vector.sub (va, mi - 1) = Vector.sub (vb, ni - 1) then
                findEnd (mi - 1, ni - 1)
              else (mi, ni)
            val (mEnd, nEnd) = findEnd (m0, n0)
            val m = mEnd - pref
            val n = nEnd - pref
          in
            if m = 0 then (if n <= maxDist then SOME n else NONE)
            else if n = 0 then (if m <= maxDist then SOME m else NONE)
            else if maxDist = 0 then NONE
            else
              let
                val effD = Int.min (maxDist, Int.max (m, n))
              in
                if effD > 128 then
                  let
                    val aStr = Utf8.implode (List.tabulate (m, fn i => Vector.sub (va, pref + i)))
                    val bStr = Utf8.implode (List.tabulate (n, fn j => Vector.sub (vb, pref + j)))
                    val d = NlpSimilarity.damerauLevenshtein (aStr, bStr)
                  in
                    if d <= maxDist then SOME d else NONE
                  end
                else
                  let
                    val inf = effD + 1
                    val rows = effD + 2
                    val width = 2 * effD + 1
                    val buf = Array.array (rows * width, inf)
                    fun getH (r, c) =
                      if r < 0 orelse c < 0 then inf
                      else
                        let val diff = c - r
                        in
                          if diff < ~effD orelse diff > effD then inf
                          else Array.sub (buf, (r mod rows) * width + (diff + effD))
                        end
                    fun setH (r, c, v) =
                      let val diff = c - r
                      in
                        if diff >= ~effD andalso diff <= effD then
                          Array.update (buf, (r mod rows) * width + (diff + effD), v)
                        else ()
                      end
                    fun initRow0 c =
                      if c > Int.min (n, effD) then ()
                      else (setH (0, c, c); initRow0 (c + 1))
                    val () = initRow0 0
                    val da = ref (IntMap.empty : int IntMap.map)
                    fun rowLoop i =
                      if i > m then
                        let val ans = getH (m, n)
                        in if ans <= maxDist then SOME ans else NONE end
                      else
                        let
                          val base = (i mod rows) * width
                          fun clearSlot idx =
                            if idx >= width then ()
                            else (Array.update (buf, base + idx, inf); clearSlot (idx + 1))
                          val () = clearSlot 0
                          val () = if i <= effD then setH (i, 0, i) else ()
                          val ca = Vector.sub (va, pref + i - 1)
                          val jLo = Int.max (1, i - effD)
                          val jHi = Int.min (n, i + effD)
                          fun initDb (jj, acc) =
                            if jj >= jLo then acc
                            else
                              let val nextAcc = if ca = Vector.sub (vb, pref + jj - 1) then jj else acc
                              in initDb (jj + 1, nextAcc) end
                          val db0 = initDb (Int.max (1, jLo - effD), 0)
                          fun colLoop (j, db, rowMin) =
                            if j > jHi then rowMin
                            else
                              let
                                val cb = Vector.sub (vb, pref + j - 1)
                                val k = case IntMap.find (!da, cb) of SOME v => v | NONE => 0
                                val l = db
                                val (cost, db') = if ca = cb then (0, j) else (1, db)
                                val v0 = Int.min (
                                  getH (i - 1, j - 1) + cost,
                                  Int.min (getH (i, j - 1) + 1, getH (i - 1, j) + 1)
                                )
                                val v1 =
                                  if k > 0 andalso l > 0 andalso (i - k) <= effD andalso (j - l) <= effD then
                                    let val tr = getH (k - 1, l - 1) + (i - k - 1) + 1 + (j - l - 1)
                                    in Int.min (v0, tr) end
                                  else v0
                                val v = Int.min (v1, inf)
                                val () = setH (i, j, v)
                              in
                                colLoop (j + 1, db', Int.min (rowMin, v))
                              end
                          val rowMin = colLoop (jLo, db0, inf)
                        in
                          if rowMin > effD then NONE
                          else
                            (da := IntMap.insert (!da, ca, i);
                             rowLoop (i + 1))
                        end
                  in
                    rowLoop 1
                  end
              end
          end
      end

  fun generateDeletes (prefixVec : string vector, maxDist : int, remainingBudget : int) : string list =
    let
      val len = Vector.length prefixVec
      val lim = Int.min (maxDeletesPerWord, remainingBudget)
      val seen = StringTable.new 16
      val resultRev : string list ref = ref []
      val count = ref 0
      val skip = Array.array (len, false)

      fun emitCurrent () =
        let
          val buf = CharBuf.new len
          fun go i =
            if i >= len then CharBuf.toString buf
            else
              (if not (Array.sub (skip, i)) then CharBuf.pushString (buf, Vector.sub (prefixVec, i)) else ();
               go (i + 1))
          val s = go 0
        in
          if StringTable.member (seen, s) then ()
          else
            (count := !count + 1;
             if !count > lim then
               NlpError.fail (
                 NlpError.LimitExceeded,
                 "SymSpell delete expansion exceeded cap (" ^ Int.toString lim ^ ")"
               )
             else
               (StringTable.insert (seen, s, ());
                resultRev := s :: !resultRev))
        end

      fun dfs (startIdx : int, depth : int) : unit =
        if depth >= maxDist orelse startIdx >= len then ()
        else
          let
            fun loop i =
              if i >= len then ()
              else
                (Array.update (skip, i, true);
                 emitCurrent ();
                 dfs (i + 1, depth + 1);
                 Array.update (skip, i, false);
                 loop (i + 1))
          in
            loop startIdx
          end
    in
      emitCurrent ();
      if maxDist > 0 then dfs (0, 0) else ();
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
        val scalarLensArr = Array.array (nTerms, 0)
        val exact = StringTable.new (Int.max (16, nTerms))
        val deletes = StringTable.new (Int.max (32, nTerms * 2))
        val totalDeletes = ref 0
        val () = Vector.appi (fn (tid, (term, _)) =>
          let
            val () = StringTable.insert (exact, term, tid)
            val slices = scalarSlices term
            val () = Array.update (scalarLensArr, tid, Vector.length slices)
            val pVec = prefixSlices (slices, prefixLength)
            val rem = maxTotalDeletes - !totalDeletes
            val delKeys = generateDeletes (pVec, maxEditDistance, rem)
            val () = totalDeletes := !totalDeletes + List.length delKeys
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
          scalarLens = Array.vector scalarLensArr,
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
        val scalarLens = #scalarLens ss
        val exactOpt = StringTable.find (exactTbl, query)
      in
        case exactOpt of
          SOME tid =>
            if maxEditDistance = 0 orelse maxSuggestions = 1 then
              let val (t, f) = Vector.sub (terms, tid)
              in [{term = t, distance = 0, frequency = f}] end
            else
              let
                val delTbl = #deletes ss
                val qSlices = scalarSlices query
                val qLen = Vector.length qSlices
                val qVec = toScalarVec query
                val qPrefix = prefixSlices (qSlices, #prefixLength ss)
                val qDeletes = generateDeletes (qPrefix, maxEditDistance, maxDeletesPerWord)
                val seenIds = ref (IntSet.singleton tid)
                val (t0, f0) = Vector.sub (terms, tid)
                val hitsRev = ref [{term = t0, distance = 0, frequency = f0}]
                fun considerId id =
                  if IntSet.member (!seenIds, id) then ()
                  else
                    let
                      val _ = seenIds := IntSet.add (!seenIds, id)
                      val cLen = Vector.sub (scalarLens, id)
                    in
                      if Int.abs (qLen - cLen) > maxEditDistance then ()
                      else
                        let
                          val (cand, freq) = Vector.sub (terms, id)
                        in
                          case boundedDamerauLevenshtein (qVec, toScalarVec cand, maxEditDistance) of
                            SOME dist =>
                              hitsRev := {term = cand, distance = dist, frequency = freq} :: !hitsRev
                          | NONE => ()
                        end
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
            if maxEditDistance = 0 then []
            else
              let
                val delTbl = #deletes ss
                val qSlices = scalarSlices query
                val qLen = Vector.length qSlices
                val qVec = toScalarVec query
                val qPrefix = prefixSlices (qSlices, #prefixLength ss)
                val qDeletes = generateDeletes (qPrefix, maxEditDistance, maxDeletesPerWord)
                val seenIds = ref IntSet.empty
                val hitsRev : symspell_hit list ref = ref []
                fun considerId id =
                  if IntSet.member (!seenIds, id) then ()
                  else
                    let
                      val _ = seenIds := IntSet.add (!seenIds, id)
                      val cLen = Vector.sub (scalarLens, id)
                    in
                      if Int.abs (qLen - cLen) > maxEditDistance then ()
                      else
                        let
                          val (cand, freq) = Vector.sub (terms, id)
                        in
                          case boundedDamerauLevenshtein (qVec, toScalarVec cand, maxEditDistance) of
                            SOME dist =>
                              hitsRev := {term = cand, distance = dist, frequency = freq} :: !hitsRev
                          | NONE => ()
                        end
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

  (* For Osa (which does not satisfy the triangle inequality), key the BK-tree by
     Levenshtein distance L: since L is a true metric and OSA <= L <= 2*OSA,
     every term with OSA(q, t) <= k satisfies L(q, t) <= 2*k, guaranteeing zero
     false negatives during BK-tree pruning. *)
  fun treeDist (m : metric) (a : string, b : string) : int =
    case m of
      Levenshtein => NlpSimilarity.levenshtein (a, b)
    | DamerauLevenshtein => NlpSimilarity.damerauLevenshtein (a, b)
    | Osa => NlpSimilarity.levenshtein (a, b)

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
      val distFn = treeDist m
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
            val m = #metric bk
            val distFn = treeDist m
            val safeCap = 536870911
            val searchRadius =
              case m of
                Osa => if maxDistance > safeCap div 2 then safeCap else maxDistance * 2
              | _ => Int.min (maxDistance, safeCap)
            val hitsRev : bktree_hit list ref = ref []
            fun search (BkNode {term, children}) =
              let
                val d = distFn (query, term)
                val () =
                  case m of
                    Osa =>
                      if d <= searchRadius then
                        let val dOsa = NlpSimilarity.osa (query, term)
                        in
                          if dOsa <= maxDistance then
                            hitsRev := {term = term, distance = dOsa} :: !hitsRev
                          else ()
                        end
                      else ()
                  | _ =>
                      if d <= maxDistance then
                        hitsRev := {term = term, distance = d} :: !hitsRev
                      else ()
                val lo = d - searchRadius
                val hiExcl =
                  if d > safeCap - searchRadius then safeCap + 1
                  else d + searchRadius + 1
              in
                IntMap.foldRange (fn (_, child, ()) => search child) () (lo, hiExcl) children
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

  fun toInitCap (s : string) : string =
    if s = "" then s
    else
      let
        val (cp, w) = Utf8.next (s, 0)
        val hi = CaseFold.toUpperString (Utf8.encode cp)
        val rest = CaseFold.toLowerString (String.extract (s, w, NONE))
      in
        hi ^ rest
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
           let
             val lo = CaseFold.toLowerString word
             val ic = toInitCap word
           in
             StringSet.member (uset, lo)
             orelse StringTable.member (#exact ss, lo)
             orelse StringSet.member (uset, ic)
             orelse StringTable.member (#exact ss, ic)
           end)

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
            val isCap = isCapitalizedOrUpper word
            val loWord = if isCap then CaseFold.toLowerString word else word
            val lowerHits =
              if isCap andalso loWord <> word then
                lookupSymSpell ss {maxEditDistance = maxEd, maxSuggestions = maxSuggestions} loWord
              else []
            val wVec = toScalarVec word
            val loVec = if isCap andalso loWord <> word then toScalarVec loWord else wVec
            val merged : (int * int) StringMap.map ref = ref StringMap.empty
            fun mergeCand (term : string, dist : int, freq : int) : unit =
              case StringMap.find (!merged, term) of
                NONE => merged := StringMap.insert (!merged, term, (dist, freq))
              | SOME (oldD, oldF) =>
                  if dist < oldD orelse (dist = oldD andalso freq > oldF) then
                    merged := StringMap.insert (!merged, term, (dist, freq))
                  else ()
            val () = List.app (fn h => mergeCand (#term h, #distance h, #frequency h)) symHits
            val () = List.app (fn h => mergeCand (#term h, #distance h, #frequency h)) lowerHits
            val () = StringSet.app (fn u =>
              let
                val uVec = toScalarVec u
                val d1 = boundedDamerauLevenshtein (wVec, uVec, maxEd)
                val d2 =
                  if isCap andalso loWord <> word then
                    boundedDamerauLevenshtein (loVec, uVec, maxEd)
                  else NONE
                val best =
                  case (d1, d2) of
                    (SOME a, SOME b) => SOME (Int.min (a, b))
                  | (SOME a, NONE) => SOME a
                  | (NONE, SOME b) => SOME b
                  | (NONE, NONE) => NONE
              in
                case best of
                  SOME dist => mergeCand (u, dist, 1)
                | NONE => ()
              end) uset
            val allList =
              StringMap.foldri (fn (term, (dist, freq), acc) => (dist, freq, term) :: acc) [] (!merged)
            val sorted =
              List.map #3 (ListSort.sort (fn ((d1, f1, s1), (d2, f2, s2)) =>
                case Int.compare (d1, d2) of
                  EQUAL =>
                    (case Int.compare (f2, f1) of
                       EQUAL => String.compare (s1, s2)
                     | ord => ord)
                | ord => ord) allList)
          in
            if List.length sorted > maxSuggestions then List.take (sorted, maxSuggestions)
            else sorted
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
