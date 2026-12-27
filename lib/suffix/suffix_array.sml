(* Linear-time O(n) SA-IS suffix array construction, Kasai O(n) LCP array,
   and Burrows-Wheeler Transform with LF-mapping inversion.

   Implements: SUFFIX_ARRAY *)
structure SuffixArray :> SUFFIX_ARRAY =
struct
  type t = {
    n : int,
    saVec : int vector,
    lcpVec : int vector
  }

  (* ---- SA-IS Suffix Array (O(n)) ----
     Input invariant: `t` has length `n`, `t[n - 1] = 0` is the unique sentinel
     strictly smaller than all `t[0 .. n - 2]`, and `0 <= t[i] < kAlpha`. *)

  fun saisCore (t : int vector, n : int, kAlpha : int) : int array =
    if n <= 0 then Array.fromList []
    else if n = 1 then Array.fromList [0]
    else if n = 2 then Array.fromList [1, 0]
    else
      let
        val isS = Array.array (n, false)
        val () = Array.update (isS, n - 1, true)
        fun fillType i =
          if i < 0 then ()
          else
            let
              val ti = Vector.sub (t, i)
              val tip1 = Vector.sub (t, i + 1)
              val s =
                if ti < tip1 then true
                else if ti > tip1 then false
                else Array.sub (isS, i + 1)
            in
              Array.update (isS, i, s);
              fillType (i - 1)
            end
        val () = fillType (n - 2)

        fun isLms i =
          i > 0 andalso Array.sub (isS, i) andalso not (Array.sub (isS, i - 1))

        val bktCnt = Array.array (kAlpha, 0)
        fun countChars i =
          if i >= n then ()
          else
            let val c = Vector.sub (t, i) in
              Array.update (bktCnt, c, Array.sub (bktCnt, c) + 1);
              countChars (i + 1)
            end
        val () = countChars 0

        fun getBuckets (findEnds : bool) : int array =
          let
            val bkt = Array.array (kAlpha, 0)
            fun loop (c, sum) =
              if c >= kAlpha then ()
              else
                let val cnt = Array.sub (bktCnt, c) in
                  if findEnds then
                    let val sum' = sum + cnt in
                      Array.update (bkt, c, sum' - 1);
                      loop (c + 1, sum')
                    end
                  else
                    (Array.update (bkt, c, sum);
                     loop (c + 1, sum + cnt))
                end
          in
            loop (0, 0);
            bkt
          end

        fun induceSort (sa : int array) : unit =
          let
            val bktL = getBuckets false
            fun passL i =
              if i >= n then ()
              else
                let val j = Array.sub (sa, i) - 1 in
                  if j >= 0 andalso not (Array.sub (isS, j)) then
                    let
                      val c = Vector.sub (t, j)
                      val pos = Array.sub (bktL, c)
                    in
                      Array.update (sa, pos, j);
                      Array.update (bktL, c, pos + 1);
                      passL (i + 1)
                    end
                  else passL (i + 1)
                end
            val () = passL 0
            val bktS = getBuckets true
            fun passS i =
              if i < 0 then ()
              else
                let val j = Array.sub (sa, i) - 1 in
                  if j >= 0 andalso Array.sub (isS, j) then
                    let
                      val c = Vector.sub (t, j)
                      val pos = Array.sub (bktS, c)
                    in
                      Array.update (sa, pos, j);
                      Array.update (bktS, c, pos - 1);
                      passS (i - 1)
                    end
                  else passS (i - 1)
                end
          in
            passS (n - 1)
          end

        val sa = Array.array (n, ~1)
        val bktInit = getBuckets true
        fun placeLms i =
          if i >= n then ()
          else
            (if isLms i then
               let
                 val c = Vector.sub (t, i)
                 val pos = Array.sub (bktInit, c)
               in
                 Array.update (sa, pos, i);
                 Array.update (bktInit, c, pos - 1)
               end
             else ();
             placeLms (i + 1))
        val () = placeLms 1
        val () = induceSort sa

        fun lmsEqual (p1 : int, p2 : int) : bool =
          let
            fun cmp d =
              let
                val c1 = Vector.sub (t, p1 + d)
                val c2 = Vector.sub (t, p2 + d)
                val s1 = Array.sub (isS, p1 + d)
                val s2 = Array.sub (isS, p2 + d)
              in
                if c1 <> c2 orelse s1 <> s2 then false
                else if d > 0 andalso (isLms (p1 + d) orelse isLms (p2 + d)) then
                  isLms (p1 + d) andalso isLms (p2 + d)
                else cmp (d + 1)
              end
          in
            cmp 0
          end

        val lmsNames = Array.array (n, ~1)
        fun nameLoop (i, prev, curName) =
          if i >= n then curName + 1
          else
            let val pos = Array.sub (sa, i) in
              if isLms pos then
                if prev < 0 then
                  (Array.update (lmsNames, pos, 0);
                   nameLoop (i + 1, pos, 0))
                else if lmsEqual (prev, pos) then
                  (Array.update (lmsNames, pos, curName);
                   nameLoop (i + 1, pos, curName))
                else
                  let val nextName = curName + 1 in
                    Array.update (lmsNames, pos, nextName);
                    nameLoop (i + 1, pos, nextName)
                  end
              else nameLoop (i + 1, prev, curName)
            end
        val k1 = nameLoop (0, ~1, ~1)

        val lmsPosList = DynArray.new (Int.max (4, n div 4), 0)
        val s1List = DynArray.new (Int.max (4, n div 4), 0)
        fun collectLms i =
          if i >= n then ()
          else
            (if isLms i then
               (DynArray.push (lmsPosList, i);
                DynArray.push (s1List, Array.sub (lmsNames, i)))
             else ();
             collectLms (i + 1))
        val () = collectLms 1

        val n1 = DynArray.length s1List
        val s1 = DynArray.toVector s1List
        val sa1 =
          if k1 < n1 then saisCore (s1, n1, k1)
          else
            let
              val arr = Array.array (n1, 0)
              fun fill j =
                if j >= n1 then ()
                else (Array.update (arr, Vector.sub (s1, j), j); fill (j + 1))
            in
              fill 0;
              arr
            end

        fun resetSa i =
          if i >= n then ()
          else (Array.update (sa, i, ~1); resetSa (i + 1))
        val () = resetSa 0

        val bktFinal = getBuckets true
        fun placeSorted j =
          if j < 0 then ()
          else
            let
              val lmsIdx = Array.sub (sa1, j)
              val pos = DynArray.sub (lmsPosList, lmsIdx)
              val c = Vector.sub (t, pos)
              val slot = Array.sub (bktFinal, c)
            in
              Array.update (sa, slot, pos);
              Array.update (bktFinal, c, slot - 1);
              placeSorted (j - 1)
            end
        val () = placeSorted (n1 - 1)
        val () = induceSort sa
      in
        sa
      end

  (* ---- Kasai O(n) LCP Construction ---- *)

  fun kasaiInt (syms : int vector, saVec : int vector) : int vector =
    let
      val n = Vector.length syms
    in
      if n = 0 then Vector.fromList []
      else
        let
          val rankArr = Array.array (n, 0)
          fun buildRank r =
            if r >= n then ()
            else (Array.update (rankArr, Vector.sub (saVec, r), r); buildRank (r + 1))
          val () = buildRank 0
          val lcpArr = Array.array (n, 0)
          fun kasai (i, k) =
            if i >= n then ()
            else
              let val r = Array.sub (rankArr, i) in
                if r = 0 then kasai (i + 1, 0)
                else
                  let
                    val j = Vector.sub (saVec, r - 1)
                    fun extend k' =
                      if i + k' < n andalso j + k' < n andalso
                         Vector.sub (syms, i + k') = Vector.sub (syms, j + k')
                      then extend (k' + 1)
                      else k'
                    val k' = extend k
                  in
                    Array.update (lcpArr, r, k');
                    kasai (i + 1, if k' > 0 then k' - 1 else 0)
                  end
              end
          val () = kasai (0, 0)
        in
          Array.vector lcpArr
        end
    end

  fun lcpArrayBytes (bytes : Word8Vector.vector, saVec : int vector) : int vector =
    let
      val n = Word8Vector.length bytes
      val m = Vector.length saVec
    in
      if m <> n then raise Size
      else if n = 0 then Vector.fromList []
      else
        let
          val rankArr = Array.array (n, ~1)
          fun buildRank r =
            if r >= n then ()
            else
              let val p = Vector.sub (saVec, r) in
                if p < 0 orelse p >= n orelse Array.sub (rankArr, p) >= 0 then
                  raise Domain
                else
                  (Array.update (rankArr, p, r); buildRank (r + 1))
              end
          val () = buildRank 0
          val lcpArr = Array.array (n, 0)
          fun kasai (i, k) =
            if i >= n then ()
            else
              let val r = Array.sub (rankArr, i) in
                if r = 0 then kasai (i + 1, 0)
                else
                  let
                    val j = Vector.sub (saVec, r - 1)
                    fun extend k' =
                      if i + k' < n andalso j + k' < n andalso
                         Word8Vector.sub (bytes, i + k') = Word8Vector.sub (bytes, j + k')
                      then extend (k' + 1)
                      else k'
                    val k' = extend k
                  in
                    Array.update (lcpArr, r, k');
                    kasai (i + 1, if k' > 0 then k' - 1 else 0)
                  end
              end
          val () = kasai (0, 0)
        in
          Array.vector lcpArr
        end
    end

  (* ---- Suffix Array Constructors & Accessors ---- *)

  fun buildInt (syms : int vector) : t =
    let
      val n = Vector.length syms
    in
      if n = 0 then
        {n = 0, saVec = Vector.fromList [], lcpVec = Vector.fromList []}
      else if n = 1 then
        {n = 1, saVec = Vector.fromList [0], lcpVec = Vector.fromList [0]}
      else
        let
          val s0 = Vector.sub (syms, 0)
          val (minVal, maxVal) =
            Vector.foldl (fn (x, (lo, hi)) => (Int.min (lo, x), Int.max (hi, x)))
              (s0, s0)
              syms
          val (normSyms, kAlpha) =
            if minVal >= 0 andalso (maxVal <= 255 orelse (maxVal <= 65535 andalso maxVal <= n)) then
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
          val fullSa = saisCore (normSyms, n + 1, kAlpha)
          val saVec = Vector.tabulate (n, fn i => Array.sub (fullSa, i + 1))
          val lcpVec = kasaiInt (syms, saVec)
        in
          {n = n, saVec = saVec, lcpVec = lcpVec}
        end
    end

  fun suffixArrayBytes (bytes : Word8Vector.vector) : int vector =
    let
      val n = Word8Vector.length bytes
    in
      if n = 0 then Vector.fromList []
      else if n = 1 then Vector.fromList [0]
      else
        let
          val t = Vector.tabulate (n + 1, fn i =>
            if i = n then 0 else Word8.toInt (Word8Vector.sub (bytes, i)) + 1)
          val fullSa = saisCore (t, n + 1, 257)
        in
          Vector.tabulate (n, fn i => Array.sub (fullSa, i + 1))
        end
    end

  fun buildBytes (bytes : Word8Vector.vector) : t =
    let
      val n = Word8Vector.length bytes
    in
      if n = 0 then
        {n = 0, saVec = Vector.fromList [], lcpVec = Vector.fromList []}
      else if n = 1 then
        {n = 1, saVec = Vector.fromList [0], lcpVec = Vector.fromList [0]}
      else
        let
          val saVec = suffixArrayBytes bytes
          val lcpVec = lcpArrayBytes (bytes, saVec)
        in
          {n = n, saVec = saVec, lcpVec = lcpVec}
        end
    end

  fun buildString (s : string) : t =
    buildBytes (Word8Vector.tabulate (String.size s, fn i => Word8.fromInt (Char.ord (String.sub (s, i)))))

  fun buildUtf8 (s : string) : t =
    buildInt (Vector.fromList (Utf8.explode s))

  fun length (idx : t) : int = #n idx
  fun sa (idx : t) : int vector = #saVec idx
  fun lcp (idx : t) : int vector = #lcpVec idx

  fun rank (idx : t) : int vector =
    let
      val n = #n idx
      val saVec = #saVec idx
      val isa = Array.array (n, 0)
      fun fill i =
        if i >= n then ()
        else (Array.update (isa, Vector.sub (saVec, i), i); fill (i + 1))
    in
      fill 0;
      Array.vector isa
    end

  (* ---- BWT & LF-Mapping Inversion ---- *)

  fun smallestPeriod (s : Word8Vector.vector) : int =
    let
      val n = Word8Vector.length s
    in
      if n <= 1 then n
      else
        let
          val pi = Array.array (n, 0)
          fun compute (i, j) =
            if i >= n then ()
            else
              let
                val bi = Word8Vector.sub (s, i)
                fun fallback k =
                  if k > 0 andalso Word8Vector.sub (s, k) <> bi then
                    fallback (Array.sub (pi, k - 1))
                  else k
                val j' = fallback j
                val j'' = if Word8Vector.sub (s, j') = bi then j' + 1 else j'
              in
                Array.update (pi, i, j'');
                compute (i + 1, j'')
              end
          val () = compute (1, 0)
          val p = n - Array.sub (pi, n - 1)
        in
          if n mod p = 0 then p else n
        end
    end

  fun bwt (bytes : Word8Vector.vector) : {bwt : Word8Vector.vector, primaryIndex : int} =
    let
      val n = Word8Vector.length bytes
    in
      if n = 0 then {bwt = Word8Vector.fromList [], primaryIndex = 0}
      else if n = 1 then {bwt = bytes, primaryIndex = 0}
      else
        let
          val p = smallestPeriod bytes
          val rep = n div p
          val dbl = Vector.tabulate (2 * p + 1, fn i =>
            if i = 2 * p then 0
            else Word8.toInt (Word8Vector.sub (bytes, i mod p)) + 1)
          val sa = saisCore (dbl, 2 * p + 1, 257)
          val out = Word8Array.array (n, 0w0)
          val outPos = ref 0
          val prim = ref ~1
          fun scan i =
            if i > 2 * p then ()
            else
              let val start = Array.sub (sa, i) in
                if start < p then
                  let
                    val prevByte = Word8Vector.sub (bytes, (start + p - 1) mod p)
                    fun emit r =
                      if r >= rep then ()
                      else
                        let val idx = !outPos in
                          if start = 0 andalso !prim < 0 then prim := idx else ();
                          Word8Array.update (out, idx, prevByte);
                          outPos := idx + 1;
                          emit (r + 1)
                        end
                  in
                    emit 0;
                    scan (i + 1)
                  end
                else scan (i + 1)
              end
          val () = scan 1
        in
          {bwt = Word8Array.vector out, primaryIndex = !prim}
        end
    end

  fun invertBwt {bwt = bv : Word8Vector.vector, primaryIndex : int} : Word8Vector.vector =
    let
      val n = Word8Vector.length bv
    in
      if n = 0 then
        if primaryIndex = 0 then Word8Vector.fromList []
        else raise Domain
      else if primaryIndex < 0 orelse primaryIndex >= n then
        raise Domain
      else
        let
          val counts = Array.array (256, 0)
          fun cnt i =
            if i >= n then ()
            else
              let val b = Word8.toInt (Word8Vector.sub (bv, i)) in
                Array.update (counts, b, Array.sub (counts, b) + 1);
                cnt (i + 1)
              end
          val () = cnt 0
          val cTab = Array.array (256, 0)
          fun buildC (c, sum) =
            if c >= 256 then ()
            else
              (Array.update (cTab, c, sum);
               buildC (c + 1, sum + Array.sub (counts, c)))
          val () = buildC (0, 0)
          val lf = Array.array (n, 0)
          fun buildLf i =
            if i >= n then ()
            else
              let
                val b = Word8.toInt (Word8Vector.sub (bv, i))
                val pos = Array.sub (cTab, b)
              in
                Array.update (lf, i, pos);
                Array.update (cTab, b, pos + 1);
                buildLf (i + 1)
              end
          val () = buildLf 0
          val out = Word8Array.array (n, 0w0)
          fun step (k, idx) =
            if k < 0 then ()
            else
              (Word8Array.update (out, k, Word8Vector.sub (bv, idx));
               step (k - 1, Array.sub (lf, idx)))
          val () = step (n - 1, primaryIndex)
        in
          Word8Array.vector out
        end
    end
end
