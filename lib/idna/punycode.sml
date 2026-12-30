(* RFC 3492 Punycode (Bootstring) implementation (docs/plans/lib/idna.md, M2).
   All accumulator arithmetic uses checked Word32 capped at 0x7FFFFFFF so
   overflow behavior is identical on 32-bit and 64-bit platforms. Short labels
   use flat loops/arrays with zero extra overhead; large inputs automatically
   switch to O(n log n) Fenwick-tree encoding and AVL order-statistic-tree
   decoding to prevent quadratic CPU DoS (CVE-2024-3651 class). *)

(* Implements: PUNYCODE *)
structure Punycode :> PUNYCODE =
struct
  datatype error_kind =
      InvalidUtf8
    | NonScalarCodePoint
    | InvalidDigit
    | NonAsciiInput
    | TruncatedCodePoint
    | Overflow
    | OutputLimitExceeded

  exception PunycodeError of error_kind * string

  val defaultMaxOutput = 65536

  val baseW : Word32.word = 0w36
  val tminW : Word32.word = 0w1
  val tmaxW : Word32.word = 0w26
  val skewW : Word32.word = 0w38
  val dampW : Word32.word = 0w700
  val initialBiasW : Word32.word = 0w72
  val initialNW : Word32.word = 0w128
  val maxValW : Word32.word = 0wx7FFFFFFF
  val maxScalarW : Word32.word = 0wx10FFFF
  val adaptThreshW : Word32.word = 0w455 (* ((base - tmin) * tmax) div 2 *)
  val baseMinusTminW : Word32.word = 0w35

  fun errorToString k =
    case k of
      InvalidUtf8 => "invalid utf-8 in punycode input"
    | NonScalarCodePoint => "non-scalar unicode code point"
    | InvalidDigit => "invalid punycode digit"
    | NonAsciiInput => "non-ascii byte in punycode input"
    | TruncatedCodePoint => "truncated punycode variable-length integer"
    | Overflow => "punycode integer overflow"
    | OutputLimitExceeded => "punycode decoded output exceeds limit"

  fun fail k = raise PunycodeError (k, errorToString k)

  fun adapt (delta0 : Word32.word, numpoints : Word32.word, firsttime : bool) : Word32.word =
    let
      val d0 = if firsttime then Word32.div (delta0, dampW) else Word32.>> (delta0, 0w1)
      val d1 = Word32.+ (d0, Word32.div (d0, numpoints))
      fun loop (d, k) =
        if Word32.> (d, adaptThreshW) then
          loop (Word32.div (d, baseMinusTminW), Word32.+ (k, baseW))
        else
          Word32.+ (k, Word32.div (Word32.* (Word32.+ (baseMinusTminW, 0w1), d), Word32.+ (d, skewW)))
    in
      loop (d1, 0w0)
    end

  fun encodeDigit (d : int) : char =
    if d < 26 then Char.chr (Char.ord #"a" + d)
    else Char.chr (Char.ord #"0" + (d - 26))

  fun decodeDigit (c : char) : Word32.word option =
    let val b = Char.ord c
    in
      if b >= 0x61 andalso b <= 0x7A then SOME (Word32.fromInt (b - 0x61))
      else if b >= 0x41 andalso b <= 0x5A then SOME (Word32.fromInt (b - 0x41))
      else if b >= 0x30 andalso b <= 0x39 then SOME (Word32.fromInt (b - 0x30 + 26))
      else NONE
    end

  fun threshold (k : Word32.word, bias : Word32.word) : Word32.word =
    if Word32.<= (k, bias) then tminW
    else if Word32.>= (k, Word32.+ (bias, tmaxW)) then tmaxW
    else Word32.- (k, bias)

  fun decodeUtf8Strict (s : string) : int list =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          case Utf8.decode (s, i) of
            NONE => fail InvalidUtf8
          | SOME (cp, len) => loop (i + len, cp :: acc)
    in
      loop (0, [])
    end

  (* ---- O(n log n) helpers for large inputs ---- *)

  fun lowbit (i : int) : int =
    let val w = Word.fromInt i
    in Word.toInt (Word.andb (w, Word.- (0w0, w))) end

  fun mergePairs ([], ys, acc) = List.revAppend (acc, ys)
    | mergePairs (xs, [], acc) = List.revAppend (acc, xs)
    | mergePairs (xs as ((c1, p1) :: xr), ys as ((c2, p2) :: yr), acc) =
        if c1 < c2 orelse (c1 = c2 andalso p1 <= p2) then
          mergePairs (xr, ys, (c1, p1) :: acc)
        else
          mergePairs (xs, yr, (c2, p2) :: acc)

  fun sortPairs (len : int, xs : (int * int) list) : (int * int) list =
    let
      fun go (0, rest) = ([], rest)
        | go (1, x :: rest) = ([x], rest)
        | go (1, []) = ([], [])
        | go (k, rest) =
            let
              val half = k div 2
              val (left, rest1) = go (half, rest)
              val (right, rest2) = go (k - half, rest1)
            in
              (mergePairs (left, right, []), rest2)
            end
    in
      #1 (go (len, xs))
    end

  (* AVL order-statistic tree for O(log n) positional insertion on large decodes. *)
  datatype ost =
      Leaf
    | Node of int * int * ost * int * ost (* height, size, left, value, right *)

  fun ostHeight Leaf = 0
    | ostHeight (Node (h, _, _, _, _)) = h

  fun ostSize Leaf = 0
    | ostSize (Node (_, sz, _, _, _)) = sz

  fun ostMk (l, v, r) =
    Node (1 + Int.max (ostHeight l, ostHeight r), 1 + ostSize l + ostSize r, l, v, r)

  fun ostBalance (l, v, r) =
    let
      val hl = ostHeight l
      val hr = ostHeight r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, _, ll, lv, lr) =>
             if ostHeight ll >= ostHeight lr then
               ostMk (ll, lv, ostMk (lr, v, r))
             else
               (case lr of
                  Node (_, _, lrl, lrv, lrr) =>
                    ostMk (ostMk (ll, lv, lrl), lrv, ostMk (lrr, v, r))
                | Leaf => ostMk (l, v, r))
         | Leaf => ostMk (l, v, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, _, rl, rv, rr) =>
             if ostHeight rr >= ostHeight rl then
               ostMk (ostMk (l, v, rl), rv, rr)
             else
               (case rl of
                  Node (_, _, rll, rlv, rlr) =>
                    ostMk (ostMk (l, v, rll), rlv, ostMk (rlr, rv, rr))
                | Leaf => ostMk (l, v, r))
         | Leaf => ostMk (l, v, r))
      else
        ostMk (l, v, r)
    end

  fun ostInsert (Leaf, _, v) = Node (1, 1, Leaf, v, Leaf)
    | ostInsert (Node (_, _, l, x, r), pos, v) =
        let val lsz = ostSize l
        in
          if pos <= lsz then ostBalance (ostInsert (l, pos, v), x, r)
          else ostBalance (l, x, ostInsert (r, pos - lsz - 1, v))
        end

  fun ostToList t =
    let
      fun go (Leaf, acc) = acc
        | go (Node (_, _, l, v, r), acc) = go (l, v :: go (r, acc))
    in
      go (t, [])
    end

  fun encodeCodes (cs : int list) : string =
    let
      val () = List.app (fn c => if Utf8.isScalar c then () else fail NonScalarCodePoint) cs
      val input = Vector.fromList cs
      val inputLen = Vector.length input
      val outRev = ref ([] : char list)
      fun emit c = outRev := c :: !outRev

      fun emitDelta (q0 : Word32.word, bias : Word32.word) =
        let
          fun loop (q, k) =
            let val t = threshold (k, bias)
            in
              if Word32.< (q, t) then
                emit (encodeDigit (Word32.toInt q))
              else
                let
                  val qt = Word32.- (q, t)
                  val bt = Word32.- (baseW, t)
                  val digit = Word32.+ (t, Word32.mod (qt, bt))
                in
                  emit (encodeDigit (Word32.toInt digit));
                  loop (Word32.div (qt, bt), Word32.+ (k, baseW))
                end
            end
        in
          loop (q0, baseW)
        end
    in
      if inputLen <= 128 then
        let
          (* Direct RFC 3492 section 6.3 fast path for short DNS labels. *)
          fun copyBasic (i, count) =
            if i >= inputLen then count
            else
              let val c = Vector.sub (input, i)
              in
                if c < 128 then (emit (Char.chr c); copyBasic (i + 1, count + 1))
                else copyBasic (i + 1, count)
              end

          val b = copyBasic (0, 0)
          val () = if b > 0 then emit #"-" else ()

          fun minGe (n : int) : int =
            let
              fun loop (i, best) =
                if i >= inputLen then best
                else
                  let val c = Vector.sub (input, i)
                  in
                    if c >= n andalso c < best then loop (i + 1, c)
                    else loop (i + 1, best)
                  end
            in
              loop (0, 0x110000)
            end

          fun outer (h : int, n : int, delta : Word32.word, bias : Word32.word) =
            if h >= inputLen then ()
            else
              let
                val m = minGe n
                val diff = Word32.fromInt (m - n)
                val h1 = Word32.fromInt (h + 1)
                val () =
                  if Word32.> (diff, Word32.div (Word32.- (maxValW, delta), h1)) then
                    fail Overflow
                  else ()
                val delta1 = Word32.+ (delta, Word32.* (diff, h1))
                val n1 = m

                fun inner (i, hCur, dCur, biasCur) =
                  if i >= inputLen then (hCur, dCur, biasCur)
                  else
                    let val c = Vector.sub (input, i)
                    in
                      if c < n1 then
                        if dCur = maxValW then fail Overflow
                        else inner (i + 1, hCur, Word32.+ (dCur, 0w1), biasCur)
                      else if c = n1 then
                        let
                          val () = emitDelta (dCur, biasCur)
                          val nextBias = adapt (dCur, Word32.fromInt (hCur + 1), hCur = b)
                        in
                          inner (i + 1, hCur + 1, 0w0, nextBias)
                        end
                      else
                        inner (i + 1, hCur, dCur, biasCur)
                    end

                val (h2, delta2, bias2) = inner (0, h, delta1, bias)
                val () = if delta2 = maxValW then fail Overflow else ()
              in
                outer (h2, n1 + 1, Word32.+ (delta2, 0w1), bias2)
              end
        in
          outer (b, 128, 0w0, initialBiasW);
          String.implode (List.rev (!outRev))
        end
      else
        let
          (* O(n log n) Fenwick-tree encoder for large inputs (> 128 code points). *)
          val bit = Array.array (inputLen + 1, 0)
          fun bitAdd (idx : int) =
            let
              fun go i =
                if i > inputLen then ()
                else (Array.update (bit, i, Array.sub (bit, i) + 1); go (i + lowbit i))
            in
              go idx
            end
          fun bitSum (idx : int) : int =
            let
              fun go (i, acc) =
                if i <= 0 then acc
                else go (i - lowbit i, acc + Array.sub (bit, i))
            in
              go (idx, 0)
            end

          fun partition (i, bCnt, nonCnt, nonAcc) =
            if i >= inputLen then (bCnt, nonCnt, List.rev nonAcc)
            else
              let val c = Vector.sub (input, i)
              in
                if c < 128 then
                  (emit (Char.chr c);
                   bitAdd (i + 1);
                   partition (i + 1, bCnt + 1, nonCnt, nonAcc))
                else
                  partition (i + 1, bCnt, nonCnt + 1, (c, i) :: nonAcc)
              end

          val (b, nonCnt, nonList) = partition (0, 0, 0, [])
          val () = if b > 0 then emit #"-" else ()
          val sorted = Vector.fromList (sortPairs (nonCnt, nonList))

          fun processGroups (gi : int, h : int, n : int, delta : Word32.word, bias : Word32.word) =
            if gi >= nonCnt then ()
            else
              let
                val (m, _) = Vector.sub (sorted, gi)
                val hStart = h
                val diff = Word32.fromInt (m - n)
                val h1 = Word32.fromInt (h + 1)
                val () =
                  if Word32.> (diff, Word32.div (Word32.- (maxValW, delta), h1)) then
                    fail Overflow
                  else ()
                val delta1 = Word32.+ (delta, Word32.* (diff, h1))

                fun inner (k, hCur, dCur, biasCur, prevCnt) =
                  if k >= nonCnt then (k, hCur, biasCur, prevCnt)
                  else
                    let val (c, pos) = Vector.sub (sorted, k)
                    in
                      if c <> m then (k, hCur, biasCur, prevCnt)
                      else
                        let
                          val curCnt = bitSum pos
                          val stepW = Word32.fromInt (curCnt - prevCnt)
                          val () =
                            if Word32.> (stepW, Word32.- (maxValW, dCur)) then
                              fail Overflow
                            else ()
                          val dEmit = Word32.+ (dCur, stepW)
                          val () = emitDelta (dEmit, biasCur)
                          val nextBias = adapt (dEmit, Word32.fromInt (hCur + 1), hCur = b)
                        in
                          inner (k + 1, hCur + 1, 0w0, nextBias, curCnt)
                        end
                    end

                val (nextGi, h2, bias2, lastCnt) = inner (gi, h, delta1, bias, 0)
                val tailW = Word32.fromInt (hStart - lastCnt)
                val () = if tailW = maxValW then fail Overflow else ()
                fun markGroup k =
                  if k >= nextGi then ()
                  else (bitAdd (#2 (Vector.sub (sorted, k)) + 1); markGroup (k + 1))
                val () = markGroup gi
              in
                processGroups (nextGi, h2, m + 1, Word32.+ (tailW, 0w1), bias2)
              end
        in
          processGroups (0, b, 128, 0w0, initialBiasW);
          String.implode (List.rev (!outRev))
        end
    end

  fun encode s = encodeCodes (decodeUtf8Strict s)

  fun encodeOpt s =
    SOME (encode s) handle PunycodeError _ => NONE

  fun decodeCodesWithLimit (maxCodes : int) (s : string) : int list =
    let
      val limit = if maxCodes < 0 then 0 else maxCodes
      val slen = String.size s

      (* Validate all bytes are 7-bit ASCII and find last '-' delimiter. *)
      fun scanAscii (i, lastDelim) =
        if i >= slen then lastDelim
        else
          let val c = String.sub (s, i)
          in
            if Char.ord c >= 0x80 then fail NonAsciiInput
            else if c = #"-" then scanAscii (i + 1, i)
            else scanAscii (i + 1, lastDelim)
          end

      val delim = scanAscii (0, ~1)
      (* RFC 3492 section 6.3 only emits a delimiter when b > 0; a leading '-'
         at index 0 with zero basic code points (e.g. "-" in "xn---") is invalid. *)
      val () = if delim = 0 then fail InvalidDigit else ()
      val basicLen = if delim < 0 then 0 else delim
      val extStart = if delim < 0 then 0 else delim + 1
      val () = if basicLen > limit then fail OutputLimitExceeded else ()

      fun readVarInt (j : int, i : Word32.word, w : Word32.word, k : Word32.word, bias : Word32.word) =
        if j >= slen then fail TruncatedCodePoint
        else
          case decodeDigit (String.sub (s, j)) of
            NONE => fail InvalidDigit
          | SOME digit =>
              let
                val () =
                  if Word32.> (digit, Word32.div (Word32.- (maxValW, i), w)) then
                    fail Overflow
                  else ()
                val i1 = Word32.+ (i, Word32.* (digit, w))
                val t = threshold (k, bias)
              in
                if Word32.< (digit, t) then (j + 1, i1)
                else
                  let
                    val bt = Word32.- (baseW, t)
                    val () =
                      if Word32.> (w, Word32.div (maxValW, bt)) then fail Overflow
                      else ()
                  in
                    readVarInt (j + 1, i1, Word32.* (w, bt), Word32.+ (k, baseW), bias)
                  end
              end

      fun decodeStep (idx : int, n : Word32.word, i0 : Word32.word, bias : Word32.word, curLen : int) =
        let
          val oldi = i0
          val (nextIdx, i1) = readVarInt (idx, i0, 0w1, baseW, bias)
          val () = if curLen >= limit then fail OutputLimitExceeded else ()
          val outPlus1 = Word32.fromInt (curLen + 1)
          val nextBias = adapt (Word32.- (i1, oldi), outPlus1, oldi = 0w0)
          val inc = Word32.div (i1, outPlus1)
          val () = if Word32.> (inc, Word32.- (maxValW, n)) then fail Overflow else ()
          val n1 = Word32.+ (n, inc)
          val () =
            if Word32.> (n1, maxScalarW) orelse not (Utf8.isScalar (Word32.toInt n1)) then
              fail NonScalarCodePoint
            else ()
          val pos = Word32.toInt (Word32.mod (i1, outPlus1))
          val nextI = Word32.+ (Word32.fromInt pos, 0w1)
        in
          (nextIdx, n1, nextI, nextBias, pos, Word32.toInt n1)
        end
    in
      if slen <= 256 then
        let
          (* Flat array fast path: every extended scalar consumes >= 1 byte,
             so decoded length <= slen <= 256. *)
          val initCap = Int.min (limit, Int.max (16, basicLen + (slen - extStart)))
          val arrRef = ref (Array.array (Int.max (1, initCap), 0))
          val lenRef = ref basicLen

          fun initBasic i =
            if i >= basicLen then ()
            else (Array.update (!arrRef, i, Char.ord (String.sub (s, i))); initBasic (i + 1))
          val () = initBasic 0

          fun ensureCap need =
            let
              val a = !arrRef
              val cap = Array.length a
            in
              if need <= cap then ()
              else
                let
                  val doubled = if cap > limit - cap then limit else cap + cap
                  val newCap = Int.min (limit, Int.max (need, doubled))
                  val na = Array.array (newCap, 0)
                  val curLen = !lenRef
                  fun cp j =
                    if j >= curLen then ()
                    else (Array.update (na, j, Array.sub (a, j)); cp (j + 1))
                in
                  cp 0;
                  arrRef := na
                end
            end

          fun insertAt (pos : int, v : int) =
            let
              val curLen = !lenRef
              val () = ensureCap (curLen + 1)
              val a = !arrRef
              fun shift j =
                if j <= pos then ()
                else (Array.update (a, j, Array.sub (a, j - 1)); shift (j - 1))
            in
              shift curLen;
              Array.update (a, pos, v);
              lenRef := curLen + 1
            end

          fun decodeLoop (idx, n, i0, bias) =
            if idx >= slen then ()
            else
              let
                val (nextIdx, n1, nextI, nextBias, pos, cp) =
                  decodeStep (idx, n, i0, bias, !lenRef)
              in
                insertAt (pos, cp);
                decodeLoop (nextIdx, n1, nextI, nextBias)
              end
        in
          decodeLoop (extStart, initialNW, 0w0, initialBiasW);
          let val a = !arrRef
          in List.tabulate (!lenRef, fn j => Array.sub (a, j)) end
        end
      else
        let
          (* O(n log n) AVL order-statistic-tree path for large inputs (> 256 bytes). *)
          fun buildBasic (lo, hi) =
            if lo >= hi then Leaf
            else
              let val m = lo + (hi - lo) div 2
              in ostMk (buildBasic (lo, m), Char.ord (String.sub (s, m)), buildBasic (m + 1, hi)) end

          val initTree = buildBasic (0, basicLen)

          fun decodeLoop (idx, n, i0, bias, curLen, tree) =
            if idx >= slen then tree
            else
              let
                val (nextIdx, n1, nextI, nextBias, pos, cp) =
                  decodeStep (idx, n, i0, bias, curLen)
              in
                decodeLoop (nextIdx, n1, nextI, nextBias, curLen + 1, ostInsert (tree, pos, cp))
              end
        in
          ostToList (decodeLoop (extStart, initialNW, 0w0, initialBiasW, basicLen, initTree))
        end
    end

  fun decodeCodes s = decodeCodesWithLimit defaultMaxOutput s

  fun decodeWithLimit maxCodes s =
    Utf8.implode (decodeCodesWithLimit maxCodes s)

  fun decode s = decodeWithLimit defaultMaxOutput s

  fun decodeOpt s =
    SOME (decode s) handle PunycodeError _ => NONE
end
