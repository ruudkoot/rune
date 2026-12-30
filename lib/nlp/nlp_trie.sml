(* Compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and
   linear-time SA-IS suffix array with Kasai LCP (docs/plans/lib/nlp.md, M3).

   Implements: NLP_TRIE *)
structure NlpTrie :> NLP_TRIE =
struct
  structure DaTrie =
  struct
    type t = {
      base : int vector,
      check : int vector,
      count : int
    }

    datatype build_node = Node of {
      value : int option,
      children : (int * build_node) list
    }

    fun dedupLast (sorted : (string * int) list) : (string * int) list =
      let
        fun go ([], acc) = List.rev acc
          | go ([x], acc) = List.rev (x :: acc)
          | go ((k1, v1) :: (rest as (k2, _) :: _), acc) =
              if k1 = k2 then go (rest, acc)
              else go (rest, (k1, v1) :: acc)
      in
        go (sorted, [])
      end

    fun buildRadix (items : (string * int) vector) : build_node =
      let
        val n = Vector.length items
        fun sub (lo : int, hi : int, depth : int) : build_node =
          let
            val (termVal, startIdx) =
              if lo < hi andalso String.size (#1 (Vector.sub (items, lo))) = depth then
                (SOME (#2 (Vector.sub (items, lo))), lo + 1)
              else
                (NONE, lo)
            fun group (i : int, acc : (int * build_node) list) : (int * build_node) list =
              if i >= hi then List.rev acc
              else
                let
                  val ch = Char.ord (String.sub (#1 (Vector.sub (items, i)), depth))
                  fun findEnd j =
                    if j < hi andalso Char.ord (String.sub (#1 (Vector.sub (items, j)), depth)) = ch then
                      findEnd (j + 1)
                    else j
                  val j = findEnd (i + 1)
                  val child = sub (i, j, depth + 1)
                in
                  group (j, (ch + 1, child) :: acc)
                end
          in
            Node {value = termVal, children = group (startIdx, [])}
          end
      in
        sub (0, n, 0)
      end

    fun build (pairs : (string * int) list) : t =
      let
        val () = List.app
          (fn (_, v) =>
            if v < 0 then NlpError.fail (NlpError.Format, "DaTrie value must be non-negative")
            else ())
          pairs
        val sorted = dedupLast (ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) pairs)
        val count = List.length sorted
      in
        if count = 0 then
          {base = Vector.fromList [0], check = Vector.fromList [0], count = 0}
        else
          let
            val root = buildRadix (Vector.fromList sorted)
            val initCap = Int.max (64, count * 4)
            val baseArr = ref (Array.array (initCap, 0))
            val checkArr = ref (Array.array (initCap, ~1))
            val cap = ref initCap
            val maxUsed = ref 0
            val nextCheckPos = ref 1

            fun ensureCap (needed : int) : unit =
              if needed < !cap then ()
              else
                let
                  val oldCap = !cap
                  fun nextCap c = if c > needed then c else nextCap (c * 2)
                  val newCap = nextCap oldCap
                  val nb = Array.array (newCap, 0)
                  val nc = Array.array (newCap, ~1)
                in
                  Array.copy {src = !baseArr, dst = nb, di = 0};
                  Array.copy {src = !checkArr, dst = nc, di = 0};
                  baseArr := nb;
                  checkArr := nc;
                  cap := newCap
                end

            val () = Array.update (!checkArr, 0, 0)

            fun findBase (codes : int list) : int =
              let
                val firstCode = hd codes
                val maxCode = List.foldl Int.max firstCode codes
                val startCand = Int.max (!nextCheckPos, firstCode + 1)
                val startedAtNext = (startCand = !nextCheckPos)
                fun fits b =
                  let
                    val () = ensureCap (b + maxCode)
                    val chk = !checkArr
                    fun allFree [] = true
                      | allFree (c :: cs) =
                          Array.sub (chk, b + c) = ~1 andalso allFree cs
                  in
                    allFree codes
                  end
                fun search (cand, sawFree, nonzero) =
                  let
                    val () = ensureCap cand
                  in
                    if Array.sub (!checkArr, cand) <> ~1 then
                      search (cand + 1, sawFree, nonzero + 1)
                    else
                      let
                        val () =
                          if not sawFree andalso startedAtNext then
                            nextCheckPos := cand
                          else ()
                      in
                        if fits (cand - firstCode) then
                          let
                            val span = cand - startCand + 1
                          in
                            if span > 0 andalso nonzero * 20 >= span * 19 then
                              nextCheckPos := Int.max (!nextCheckPos, cand)
                            else ();
                            cand - firstCode
                          end
                        else
                          search (cand + 1, true, nonzero)
                      end
                  end
              in
                search (startCand, false, 0)
              end

            fun insertNode (nodeIdx : int, Node {value, children}) : unit =
              let
                val codes =
                  (case value of SOME _ => [0] | NONE => [])
                  @ List.map #1 children
              in
                if null codes then ()
                else
                  let
                    val b = findBase codes
                    val () = Array.update (!baseArr, nodeIdx, b)
                    val chk = !checkArr
                    val bs = !baseArr
                    val () =
                      List.app
                        (fn c =>
                          let
                            val t = b + c
                          in
                            Array.update (chk, t, nodeIdx);
                            if t > !maxUsed then maxUsed := t else ()
                          end)
                        codes
                  in
                    (case value of
                       SOME v => Array.update (bs, b, ~1 - v)
                     | NONE => ());
                    List.app (fn (c, child) => insertNode (b + c, child)) children
                  end
              end

            val () = insertNode (0, root)
            val usedLen = !maxUsed + 1
          in
            {
              base = Vector.tabulate (usedLen, fn i => Array.sub (!baseArr, i)),
              check = Vector.tabulate (usedLen, fn i => Array.sub (!checkArr, i)),
              count = count
            }
          end
      end

    fun size (t : t) : int = #count t

    fun lookup (t : t, key : string) : int option =
      let
        val base = #base t
        val check = #check t
        val len = Vector.length base
        val n = String.size key
        fun step (s : int, i : int) : int option =
          if s < 0 orelse s >= len then NONE
          else
            let
              val b = Vector.sub (base, s)
            in
              if b <= 0 then NONE
              else if i >= n then
                if b < len andalso Vector.sub (check, b) = s andalso Vector.sub (base, b) < 0 then
                  SOME (~1 - Vector.sub (base, b))
                else
                  NONE
              else
                let
                  val c = Char.ord (String.sub (key, i)) + 1
                  val nxt = b + c
                in
                  if nxt >= 0 andalso nxt < len andalso Vector.sub (check, nxt) = s then
                    step (nxt, i + 1)
                  else
                    NONE
                end
            end
      in
        if len = 0 then NONE else step (0, 0)
      end

    fun commonPrefixSearch (t : t, text : string, startByte : int) : (int * int) list =
      let
        val n = String.size text
      in
        if startByte < 0 orelse startByte > n then raise Subscript
        else
          let
            val base = #base t
            val check = #check t
            val len = Vector.length base
            fun checkTerm (s : int, i : int, acc : (int * int) list) =
              let
                val b = Vector.sub (base, s)
              in
                if b > 0 andalso b < len andalso Vector.sub (check, b) = s andalso Vector.sub (base, b) < 0 then
                  (i - startByte, ~1 - Vector.sub (base, b)) :: acc
                else
                  acc
              end
            fun walk (s : int, i : int, acc : (int * int) list) : (int * int) list =
              if s < 0 orelse s >= len then List.rev acc
              else
                let
                  val acc' = checkTerm (s, i, acc)
                  val b = Vector.sub (base, s)
                in
                  if b <= 0 orelse i >= n then List.rev acc'
                  else
                    let
                      val c = Char.ord (String.sub (text, i)) + 1
                      val nxt = b + c
                    in
                      if nxt >= 0 andalso nxt < len andalso Vector.sub (check, nxt) = s then
                        walk (nxt, i + 1, acc')
                      else
                        List.rev acc'
                    end
                end
          in
            if len = 0 then [] else walk (0, startByte, [])
          end
      end

    fun serialize (t : t) : Word8Vector.vector =
      let
        val base = #base t
        val check = #check t
        val len = Vector.length base
        val lenW =
          Word32.fromInt (Int32.toInt (Int32.fromInt len))
          handle Overflow =>
            NlpError.fail (NlpError.Format, "DaTrie length exceeds 32-bit binary format")
        val cntW =
          Word32.fromInt (Int32.toInt (Int32.fromInt (#count t)))
          handle Overflow =>
            NlpError.fail (NlpError.Format, "DaTrie count exceeds 32-bit binary format")
        fun toW32 (x : int) : Word32.word =
          Binary.int32ToWord32 (Int32.fromInt x)
          handle Overflow =>
            NlpError.fail (NlpError.Format, "DaTrie entry exceeds 32-bit binary format")
        val buf = ByteBuf.new (12 + len * 8)
      in
        ByteBuf.pushFourcc (buf, "DAT1");
        ByteBuf.pushU32LE (buf, lenW);
        ByteBuf.pushU32LE (buf, cntW);
        Vector.app (fn x => ByteBuf.pushU32LE (buf, toW32 x)) base;
        Vector.app (fn x => ByteBuf.pushU32LE (buf, toW32 x)) check;
        ByteBuf.toVector buf
      end

    fun deserialize (lim : NlpLimits.t) (bytes : Word8Vector.vector) : t =
      let
        val () = NlpLimits.validate lim
        val totalBytes = Word8Vector.length bytes
        val () =
          if totalBytes < 12 then
            NlpError.fail (NlpError.Format, "DaTrie binary truncated")
          else ()
        val () = NlpLimits.checkCap ("maxInputBytes", #maxInputBytes lim, totalBytes)
        val magic = Binary.fourcc (bytes, 0)
        val () =
          if magic <> "DAT1" then
            NlpError.fail (NlpError.Format, "DaTrie invalid magic header")
          else ()
        val lenOpt = Binary.u32ToInt (Binary.getU32LE (bytes, 4))
        val cntOpt = Binary.u32ToInt (Binary.getU32LE (bytes, 8))
        val (len, cnt) =
          case (lenOpt, cntOpt) of
            (SOME l, SOME c) => (l, c)
          | _ => NlpError.fail (NlpError.Format, "DaTrie header size overflow")
        val () =
          if len <= 0 then
            NlpError.fail (NlpError.Format, "DaTrie empty array length")
          else ()
        val () = NlpLimits.checkCap ("maxVocabSize", #maxVocabSize lim, len)
        val () = NlpLimits.checkCap ("maxVocabSize", #maxVocabSize lim, cnt)
        val availSlots = (totalBytes - 12) div 8
        val () =
          if len > availSlots orelse totalBytes <> 12 + len * 8 then
            NlpError.fail (NlpError.Format, "DaTrie binary length mismatch")
          else ()
        val base = Vector.tabulate (len, fn i => Int32.toInt (Binary.getI32LE (bytes, 12 + i * 4)))
        val checkOff = 12 + len * 4
        val check = Vector.tabulate (len, fn i => Int32.toInt (Binary.getI32LE (bytes, checkOff + i * 4)))
        val () =
          if Vector.sub (check, 0) <> 0 orelse Vector.sub (base, 0) < 0 then
            NlpError.fail (NlpError.Format, "DaTrie invalid root slot")
          else ()
        val termCount = ref 0
        val () =
          Vector.appi
            (fn (i, p) =>
              if i = 0 then ()
              else if p = ~1 then ()
              else if p < 0 orelse p >= len then
                NlpError.fail (NlpError.Format, "DaTrie check pointer out of bounds")
              else
                let
                  val bp = Vector.sub (base, p)
                  val code = i - bp
                in
                  if bp <= 0 orelse code < 0 orelse code > 256 then
                    NlpError.fail (NlpError.Format, "DaTrie inconsistent parent base/check")
                  else if code = 0 then
                    if Vector.sub (base, i) >= 0 then
                      NlpError.fail (NlpError.Format, "DaTrie terminal leaf must encode non-negative value")
                    else
                      termCount := !termCount + 1
                  else ()
                end)
            check
        val () =
          if !termCount <> cnt then
            NlpError.fail (NlpError.Format, "DaTrie terminal count mismatch")
          else ()
        (* Verify check pointers form an acyclic tree rooted at 0. *)
        val state = Array.array (len, 0)
        val () = Array.update (state, 0, 2)
        fun verifyRoot i =
          if i >= len then ()
          else if Vector.sub (check, i) = ~1 orelse Array.sub (state, i) = 2 then
            verifyRoot (i + 1)
          else
            let
              fun walk (cur, trail) =
                let
                  val st = Array.sub (state, cur)
                in
                  if st = 2 then
                    List.app (fn u => Array.update (state, u, 2)) trail
                  else if st = 1 then
                    NlpError.fail (NlpError.Format, "DaTrie cycle in check array")
                  else
                    let
                      val p = Vector.sub (check, cur)
                    in
                      if p < 0 orelse p >= len then
                        NlpError.fail (NlpError.Format, "DaTrie invalid check pointer")
                      else
                        (Array.update (state, cur, 1);
                         walk (p, cur :: trail))
                    end
                end
            in
              walk (i, []);
              verifyRoot (i + 1)
            end
        val () = verifyRoot 1
      in
        {base = base, check = check, count = cnt}
      end
  end

  structure AhoCorasick =
  struct
    type match_item = {
      patternId : int,
      startByte : int,
      endByte : int
    }

    datatype trans =
        Sparse of (int * int) vector
      | Dense of int vector

    type t = {
      trans : trans vector,
      fail : int vector,
      dictLink : int vector,
      outputs : (int * int) list vector,
      patCount : int
    }

    fun buildWithIds (pairs : (string * int) list) : t =
      let
        val () = List.app
          (fn (p, _) =>
            if String.size p = 0 then
              NlpError.fail (NlpError.Format, "AhoCorasick pattern must be non-empty")
            else ())
          pairs
        val edges = DynArray.new (64, [])
        val outs = DynArray.new (64, [])
        val () = DynArray.push (edges, [])
        val () = DynArray.push (outs, [])

        fun newState () =
          let
            val idx = DynArray.length edges
          in
            DynArray.push (edges, []);
            DynArray.push (outs, []);
            idx
          end

        fun findEdge ([], _) = ~1
          | findEdge ((c, nxt) :: rest, b) =
              if c = b then nxt else findEdge (rest, b)

        fun insertPattern (pat : string, pid : int) : unit =
          let
            val plen = String.size pat
            fun go (s, i) =
              if i >= plen then
                DynArray.update (outs, s, (pid, plen) :: DynArray.sub (outs, s))
              else
                let
                  val b = Char.ord (String.sub (pat, i))
                  val es = DynArray.sub (edges, s)
                  val nxt = findEdge (es, b)
                in
                  if nxt >= 0 then go (nxt, i + 1)
                  else
                    let
                      val ns = newState ()
                    in
                      DynArray.update (edges, s, (b, ns) :: es);
                      go (ns, i + 1)
                    end
                end
          in
            go (0, 0)
          end

        val () = List.app insertPattern pairs
        val numStates = DynArray.length edges

        val transVec = Vector.tabulate (numStates, fn s =>
          let
            val es = ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) (DynArray.sub (edges, s))
          in
            if s = 0 orelse List.length es >= 8 then
              let
                val arr = Array.array (256, ~1)
              in
                List.app (fn (b, nxt) => Array.update (arr, b, nxt)) es;
                Dense (Array.vector arr)
              end
            else
              Sparse (Vector.fromList es)
          end)

        fun stepRaw (s : int, b : int) : int =
          case Vector.sub (transVec, s) of
            Dense v => Vector.sub (v, b)
          | Sparse v =>
              let
                val n = Vector.length v
                fun scan i =
                  if i >= n then ~1
                  else
                    let
                      val (c, nxt) = Vector.sub (v, i)
                    in
                      if c = b then nxt
                      else if c > b then ~1
                      else scan (i + 1)
                    end
              in
                scan 0
              end

        val outVec = Vector.tabulate (numStates, fn s => List.rev (DynArray.sub (outs, s)))
        val failArr = Array.array (numStates, 0)
        val dictArr = Array.array (numStates, ~1)

        fun initBfs () =
          let
            val q = ref Queue.empty
            val () =
              List.app
                (fn (_, v) =>
                  (Array.update (failArr, v, 0);
                   Array.update (dictArr, v, ~1);
                   q := Queue.enqueue (!q, v)))
                (DynArray.sub (edges, 0))
          in
            while not (Queue.isEmpty (!q)) do
              case Queue.dequeue (!q) of
                NONE => ()
              | SOME (u, q') =>
                  (q := q';
                   List.app
                     (fn (b, v) =>
                       let
                         fun findFail f =
                           let
                             val g = stepRaw (f, b)
                           in
                             if g >= 0 then g
                             else if f = 0 then 0
                             else findFail (Array.sub (failArr, f))
                           end
                         val fv = findFail (Array.sub (failArr, u))
                         val dl =
                           if not (null (Vector.sub (outVec, fv))) then fv
                           else Array.sub (dictArr, fv)
                       in
                         Array.update (failArr, v, fv);
                         Array.update (dictArr, v, dl);
                         q := Queue.enqueue (!q, v)
                       end)
                     (DynArray.sub (edges, u)))
          end

        val () = initBfs ()
      in
        {
          trans = transVec,
          fail = Array.vector failArr,
          dictLink = Array.vector dictArr,
          outputs = outVec,
          patCount = List.length pairs
        }
      end

    fun build (patterns : string list) : t =
      let
        fun loop (_, [], acc) = List.rev acc
          | loop (i, p :: ps, acc) = loop (i + 1, ps, (p, i) :: acc)
      in
        buildWithIds (loop (0, patterns, []))
      end

    fun patternCount (ac : t) : int = #patCount ac

    fun stepGoto (ac : t, s : int, b : int) : int =
      case Vector.sub (#trans ac, s) of
        Dense v => Vector.sub (v, b)
      | Sparse v =>
          let
            val n = Vector.length v
            fun scan i =
              if i >= n then ~1
              else
                let
                  val (c, nxt) = Vector.sub (v, i)
                in
                  if c = b then nxt
                  else if c > b then ~1
                  else scan (i + 1)
                end
          in
            scan 0
          end

    fun advance (ac : t, s : int, b : int) : int =
      let
        val g = stepGoto (ac, s, b)
      in
        if g >= 0 then g
        else if s = 0 then 0
        else advance (ac, Vector.sub (#fail ac, s), b)
      end

    fun searchAll (ac : t, text : string) : match_item list =
      if #patCount ac = 0 then []
      else
        let
          val n = String.size text
          val outs = #outputs ac
          val links = #dictLink ac
          fun collectState (u : int, endByte : int, acc : match_item list) =
            if u < 0 then acc
            else
              let
                val acc' =
                  List.foldl
                    (fn ((pid, plen), a) =>
                      {patternId = pid, startByte = endByte - plen, endByte = endByte} :: a)
                    acc
                    (Vector.sub (outs, u))
              in
                collectState (Vector.sub (links, u), endByte, acc')
              end
          fun scan (i : int, s : int, acc : match_item list) =
            if i >= n then
              ListSort.sort
                (fn (a, b) =>
                  case Int.compare (#endByte a, #endByte b) of
                    EQUAL =>
                      (case Int.compare (#startByte a, #startByte b) of
                         EQUAL => Int.compare (#patternId a, #patternId b)
                       | ord => ord)
                  | ord => ord)
                acc
            else
              let
                val b = Char.ord (String.sub (text, i))
                val s' = advance (ac, s, b)
                val acc' = collectState (s', i + 1, acc)
              in
                scan (i + 1, s', acc')
              end
        in
          scan (0, 0, [])
        end

    fun searchLeftmostLongest (ac : t, text : string) : match_item list =
      let
        val all = searchAll (ac, text)
        val ordered = ListSort.sort
          (fn (a, b) =>
            case Int.compare (#startByte a, #startByte b) of
              EQUAL =>
                (case Int.compare (#endByte b, #endByte a) of
                   EQUAL => Int.compare (#patternId a, #patternId b)
                 | ord => ord)
            | ord => ord)
          all
        fun pick ([], _, acc) = List.rev acc
          | pick (m :: ms, cursor, acc) =
              if #startByte m >= cursor then
                pick (ms, #endByte m, m :: acc)
              else
                pick (ms, cursor, acc)
      in
        pick (ordered, 0, [])
      end
  end

  structure SuffixArray =
  struct
    type t = {
      syms : int vector,
      inner : SuffixArray.t
    }

    fun build (syms : int vector) : t =
      {syms = syms, inner = SuffixArray.buildInt syms}

    fun fromString (s : string) : t =
      {syms = Vector.tabulate (String.size s, fn i => Char.ord (String.sub (s, i))),
       inner = SuffixArray.buildString s}

    fun fromUtf8 (s : string) : t =
      let
        val syms = Vector.fromList (Utf8.explode s)
      in
        {syms = syms, inner = SuffixArray.buildInt syms}
      end

    fun length (idx : t) : int = SuffixArray.length (#inner idx)
    fun sa (idx : t) : int vector = SuffixArray.sa (#inner idx)
    fun lcp (idx : t) : int vector = SuffixArray.lcp (#inner idx)

    fun cmpIntVec (a : int vector, b : int vector) : order =
      let
        val na = Vector.length a
        val nb = Vector.length b
        val lim = Int.min (na, nb)
        fun go i =
          if i >= lim then Int.compare (na, nb)
          else
            case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
              EQUAL => go (i + 1)
            | ord => ord
      in
        go 0
      end

    fun frequentSubstrings
          (idx : t, {minLen, maxLen, minFreq, maxResults}) : (int vector * int) list =
      let
        val () =
          if minLen < 1 orelse maxLen < minLen orelse minFreq < 1 orelse maxResults < 0 then
            NlpError.fail (NlpError.Format, "invalid frequentSubstrings bounds")
          else ()
        val n = Vector.length (#syms idx)
      in
        if n < 2 orelse maxResults = 0 then []
        else
          let
            val syms = #syms idx
            val saVec = sa idx
            val lcpVec = lcp idx

            fun sliceVec (startPos : int, len : int) : int vector =
              Vector.tabulate (len, fn k => Vector.sub (syms, startPos + k))

            fun step (i : int, stack : {lb : int, len : int} list, acc : (int vector * int) list) =
              if i > n then acc
              else
                let
                  val curLcp = if i = n then 0 else Vector.sub (lcpVec, i)
                  fun popStack (lb, stk, out) =
                    case stk of
                      [] => (lb, [], out)
                    | top :: rest =>
                        if #len top > curLcp then
                          let
                            val freq = i - #lb top
                            val parentLen =
                              Int.max (curLcp, case rest of [] => 0 | p :: _ => #len p)
                            val repLen = Int.min (maxLen, #len top)
                            val out' =
                              if freq >= minFreq andalso repLen >= minLen andalso repLen > parentLen then
                                let
                                  val pos = Vector.sub (saVec, #lb top)
                                in
                                  (sliceVec (pos, repLen), freq) :: out
                                end
                              else
                                out
                          in
                            popStack (#lb top, rest, out')
                          end
                        else
                          (lb, stk, out)
                  val (lb', stack', acc') = popStack (i - 1, stack, acc)
                  val stack'' =
                    if curLcp > 0 andalso (null stack' orelse #len (hd stack') < curLcp) then
                      {lb = lb', len = curLcp} :: stack'
                    else
                      stack'
                in
                  step (i + 1, stack'', acc')
                end

            val raw = step (1, [], [])
            val deduped =
              let
                val byVec =
                  ListSort.sort
                    (fn ((v1, f1), (v2, f2)) =>
                      case cmpIntVec (v1, v2) of
                        EQUAL => Int.compare (f2, f1)
                      | ord => ord)
                    raw
                fun uniq ([], acc) = List.rev acc
                  | uniq ([x], acc) = List.rev (x :: acc)
                  | uniq ((v1, f1) :: (v2, f2) :: rest, acc) =
                      if cmpIntVec (v1, v2) = EQUAL then uniq ((v1, f1) :: rest, acc)
                      else uniq ((v2, f2) :: rest, (v1, f1) :: acc)
              in
                uniq (byVec, [])
              end
            val ranked =
              ListSort.sort
                (fn ((v1, f1), (v2, f2)) =>
                  case Int.compare (f2, f1) of
                    EQUAL =>
                      (case Int.compare (Vector.length v2, Vector.length v1) of
                         EQUAL => cmpIntVec (v1, v2)
                       | ord => ord)
                  | ord => ord)
                deduped
          in
            if List.length ranked > maxResults then List.take (ranked, maxResults)
            else ranked
          end
      end

    fun frequentUtf8Substrings
          (s : string, opts : {minLen : int, maxLen : int, minFreq : int, maxResults : int})
          : (string * int) list =
      let
        val idx = fromUtf8 s
        val subs = frequentSubstrings (idx, opts)
      in
        List.map (fn (v, freq) => (Utf8.implode (Vector.foldr op:: [] v), freq)) subs
      end
  end
end
