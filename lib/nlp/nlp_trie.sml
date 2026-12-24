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
            val minFree = ref 1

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

            fun advanceMinFree () : unit =
              let
                val c = !cap
                val chk = !checkArr
              in
                while !minFree < c andalso Array.sub (chk, !minFree) <> ~1 do
                  minFree := !minFree + 1
              end

            fun findBase (codes : int list) : int =
              let
                val firstCode = hd codes
                val maxCode = List.foldl Int.max firstCode codes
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
                fun search cand =
                  let
                    val () = ensureCap cand
                  in
                    if Array.sub (!checkArr, cand) = ~1 andalso fits (cand - firstCode) then
                      cand - firstCode
                    else
                      search (cand + 1)
                  end
              in
                advanceMinFree ();
                search (Int.max (!minFree, firstCode + 1))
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
        val buf = ByteBuf.new (12 + len * 8)
      in
        ByteBuf.pushFourcc (buf, "DAT1");
        ByteBuf.pushU32LE (buf, Word32.fromInt len);
        ByteBuf.pushU32LE (buf, Word32.fromInt (#count t));
        Vector.app (fn x => ByteBuf.pushU32LE (buf, Binary.int32ToWord32 (Int32.fromInt x))) base;
        Vector.app (fn x => ByteBuf.pushU32LE (buf, Binary.int32ToWord32 (Int32.fromInt x))) check;
        ByteBuf.toVector buf
      end

    fun deserialize (lim : NlpLimits.t) (bytes : Word8Vector.vector) : t =
      let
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
      saVec : int vector,
      lcpVec : int vector
    }

    (* Linear-time SA-IS on T[0..m-1] over alphabet [0..alpha-1] with unique sentinel T[m-1] = 0. *)
    fun sais (tVec : int vector, alpha : int) : int vector =
      let
        val m = Vector.length tVec
      in
        if m = 0 then Vector.fromList []
        else if m = 1 then Vector.fromList [0]
        else if m = 2 then Vector.fromList [1, 0]
        else
          let
            val isS = Array.array (m, false)
            val () = Array.update (isS, m - 1, true)
            fun classify i =
              if i < 0 then ()
              else
                let
                  val cur = Vector.sub (tVec, i)
                  val nxt = Vector.sub (tVec, i + 1)
                  val s =
                    if cur < nxt then true
                    else if cur > nxt then false
                    else Array.sub (isS, i + 1)
                in
                  Array.update (isS, i, s);
                  classify (i - 1)
                end
            val () = classify (m - 2)

            fun isLMS i = i > 0 andalso Array.sub (isS, i) andalso not (Array.sub (isS, i - 1))

            val bktSize = Array.array (alpha, 0)
            val () = Vector.app (fn c => Array.update (bktSize, c, Array.sub (bktSize, c) + 1)) tVec
            val bkt = Array.array (alpha, 0)

            fun setHeads () =
              let
                fun go (c, sum) =
                  if c >= alpha then ()
                  else (Array.update (bkt, c, sum); go (c + 1, sum + Array.sub (bktSize, c)))
              in
                go (0, 0)
              end

            fun setTails () =
              let
                fun go (c, sum) =
                  if c >= alpha then ()
                  else
                    let
                      val sum' = sum + Array.sub (bktSize, c)
                    in
                      Array.update (bkt, c, sum' - 1);
                      go (c + 1, sum')
                    end
              in
                go (0, 0)
              end

            fun induceSort (saArr : int array) : unit =
              let
                fun scanL i =
                  if i >= m then ()
                  else
                    let
                      val p = Array.sub (saArr, i)
                    in
                      if p > 0 andalso not (Array.sub (isS, p - 1)) then
                        let
                          val j = p - 1
                          val ch = Vector.sub (tVec, j)
                          val pos = Array.sub (bkt, ch)
                        in
                          Array.update (saArr, pos, j);
                          Array.update (bkt, ch, pos + 1)
                        end
                      else ();
                      scanL (i + 1)
                    end
                fun scanR i =
                  if i < 0 then ()
                  else
                    let
                      val p = Array.sub (saArr, i)
                    in
                      if p > 0 andalso Array.sub (isS, p - 1) then
                        let
                          val j = p - 1
                          val ch = Vector.sub (tVec, j)
                          val pos = Array.sub (bkt, ch)
                        in
                          Array.update (saArr, pos, j);
                          Array.update (bkt, ch, pos - 1)
                        end
                      else ();
                      scanR (i - 1)
                    end
              in
                setHeads ();
                scanL 0;
                setTails ();
                scanR (m - 1)
              end

            val saArr = Array.array (m, ~1)
            val () = setTails ()
            fun placeLms i =
              if i >= m then ()
              else
                (if isLMS i then
                   let
                     val ch = Vector.sub (tVec, i)
                     val pos = Array.sub (bkt, ch)
                   in
                     Array.update (saArr, pos, i);
                     Array.update (bkt, ch, pos - 1)
                   end
                 else ();
                 placeLms (i + 1))
            val () = placeLms 1
            val () = induceSort saArr

            (* Collect LMS indices in original order and sorted order. *)
            fun collectOrig (i, acc) =
              if i >= m then Vector.fromList (List.rev acc)
              else collectOrig (i + 1, if isLMS i then i :: acc else acc)
            val lmsOrig = collectOrig (1, [])
            val nLms = Vector.length lmsOrig

            fun lmsSubstringsEqual (a : int, b : int) : bool =
              let
                fun cmp d =
                  let
                    val ca = Vector.sub (tVec, a + d)
                    val cb = Vector.sub (tVec, b + d)
                  in
                    if ca <> cb then false
                    else if d > 0 andalso isLMS (a + d) andalso isLMS (b + d) then true
                    else if isLMS (a + d) <> isLMS (b + d) then false
                    else cmp (d + 1)
                  end
              in
                cmp 0
              end

            val names = Array.array (m, ~1)
            fun nameSorted (i, prev, curName) =
              if i >= m then curName
              else
                let
                  val pos = Array.sub (saArr, i)
                in
                  if not (isLMS pos) then nameSorted (i + 1, prev, curName)
                  else if prev < 0 then
                    (Array.update (names, pos, 0); nameSorted (i + 1, pos, 0))
                  else
                    let
                      val name' = if lmsSubstringsEqual (prev, pos) then curName else curName + 1
                    in
                      Array.update (names, pos, name');
                      nameSorted (i + 1, pos, name')
                    end
                end
            val maxName = nameSorted (0, ~1, 0)
            val t1 = Vector.tabulate (nLms, fn k => Array.sub (names, Vector.sub (lmsOrig, k)))

            val sa1 =
              if maxName + 1 < nLms then
                sais (t1, maxName + 1)
              else
                let
                  val direct = Array.array (nLms, 0)
                  fun fill k =
                    if k >= nLms then Array.vector direct
                    else (Array.update (direct, Vector.sub (t1, k), k); fill (k + 1))
                in
                  fill 0
                end

            val () = Array.modify (fn _ => ~1) saArr
            val () = setTails ()
            fun placeSortedLms k =
              if k < 0 then ()
              else
                let
                  val pos = Vector.sub (lmsOrig, Vector.sub (sa1, k))
                  val ch = Vector.sub (tVec, pos)
                  val slot = Array.sub (bkt, ch)
                in
                  Array.update (saArr, slot, pos);
                  Array.update (bkt, ch, slot - 1);
                  placeSortedLms (k - 1)
                end
            val () = placeSortedLms (nLms - 1)
            val () = induceSort saArr
          in
            Array.vector saArr
          end
      end

    fun kasaiLcp (syms : int vector, saVec : int vector) : int vector =
      let
        val n = Vector.length syms
      in
        if n = 0 then Vector.fromList []
        else
          let
            val rank = Array.array (n, 0)
            val () = Vector.appi (fn (i, s) => Array.update (rank, s, i)) saVec
            val lcpArr = Array.array (n, 0)
            fun loop (i : int, k : int) =
              if i >= n then ()
              else
                let
                  val r = Array.sub (rank, i)
                in
                  if r = 0 then loop (i + 1, 0)
                  else
                    let
                      val j = Vector.sub (saVec, r - 1)
                      fun matchLen d =
                        if i + d < n andalso j + d < n
                           andalso Vector.sub (syms, i + d) = Vector.sub (syms, j + d)
                        then matchLen (d + 1)
                        else d
                      val k' = matchLen k
                    in
                      Array.update (lcpArr, r, k');
                      loop (i + 1, if k' > 0 then k' - 1 else 0)
                    end
                end
          in
            loop (0, 0);
            Array.vector lcpArr
          end
      end

    fun build (syms : int vector) : t =
      let
        val n = Vector.length syms
      in
        if n = 0 then
          {syms = syms, saVec = Vector.fromList [], lcpVec = Vector.fromList []}
        else
          let
            val (minVal, maxVal) =
              Vector.foldl (fn (x, (lo, hi)) => (Int.min (lo, x), Int.max (hi, x)))
                (Vector.sub (syms, 0), Vector.sub (syms, 0))
                syms
            val (normSyms, alpha) =
              if minVal >= 0 andalso maxVal <= 65535 then
                (Vector.tabulate (n + 1, fn i => if i = n then 0 else Vector.sub (syms, i) + 1),
                 maxVal + 2)
              else
                let
                  val uniq = VectorSort.sortUnique Int.compare syms
                  val uLen = Vector.length uniq
                  fun rankOf x =
                    case BinarySearch.find Int.compare (uniq, x) of
                      SOME r => r + 1
                    | NONE => 1
                in
                  (Vector.tabulate (n + 1, fn i => if i = n then 0 else rankOf (Vector.sub (syms, i))),
                   uLen + 1)
                end
            val fullSa = sais (normSyms, alpha)
            val saVec = Vector.tabulate (n, fn i => Vector.sub (fullSa, i + 1))
            val lcpVec = kasaiLcp (syms, saVec)
          in
            {syms = syms, saVec = saVec, lcpVec = lcpVec}
          end
      end

    fun fromString (s : string) : t =
      build (Vector.tabulate (String.size s, fn i => Char.ord (String.sub (s, i))))

    fun fromUtf8 (s : string) : t =
      build (Vector.fromList (Utf8.explode s))

    fun length (idx : t) : int = Vector.length (#syms idx)
    fun sa (idx : t) : int vector = #saVec idx
    fun lcp (idx : t) : int vector = #lcpVec idx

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
            val saVec = #saVec idx
            val lcpVec = #lcpVec idx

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
                  | uniq ((v1, f1) :: (rest as (v2, _) :: _), acc) =
                      if cmpIntVec (v1, v2) = EQUAL then uniq (rest, acc)
                      else uniq (rest, (v1, f1) :: acc)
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
