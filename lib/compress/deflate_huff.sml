(* Internal RFC 1951 Huffman tables, canonical code construction, 9-bit
   two-level decode tables, and length-limited Package-Merge code-length
   builder for lib/compress. Not exported in library.build. *)
structure DeflateHuff =
struct
  val primaryBits = 9
  val primarySize = 512
  val primaryMask = 511

  val lenBase : int vector = Vector.fromList [
    3, 4, 5, 6, 7, 8, 9, 10,
    11, 13, 15, 17, 19, 23, 27, 31,
    35, 43, 51, 59, 67, 83, 99, 115,
    131, 163, 195, 227, 258
  ]

  val lenExtra : int vector = Vector.fromList [
    0, 0, 0, 0, 0, 0, 0, 0,
    1, 1, 1, 1, 2, 2, 2, 2,
    3, 3, 3, 3, 4, 4, 4, 4,
    5, 5, 5, 5, 0
  ]

  val distBase : int vector = Vector.fromList [
    1, 2, 3, 4, 5, 7, 9, 13,
    17, 25, 33, 49, 65, 97, 129, 193,
    257, 385, 513, 769, 1025, 1537, 2049, 3073,
    4097, 6145, 8193, 12289, 16385, 24577
  ]

  val distExtra : int vector = Vector.fromList [
    0, 0, 0, 0, 1, 1, 2, 2,
    3, 3, 4, 4, 5, 5, 6, 6,
    7, 7, 8, 8, 9, 9, 10, 10,
    11, 11, 12, 12, 13, 13
  ]

  val codeLenOrder : int vector = Vector.fromList [
    16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15
  ]

  fun pow2 n = Word.toInt (Word.<< (0w1, Word.fromInt n))

  val rev8 : int vector =
    Vector.tabulate (256, fn x =>
      let
        fun go (0, _, acc) = acc
          | go (k, v, acc) = go (k - 1, v div 2, acc * 2 + (v mod 2))
      in
        go (8, x, 0)
      end)

  fun reverseBits (code, nbits) =
    let
      val lo = code mod 256
      val hi = code div 256
      val r16 = Vector.sub (rev8, lo) * 256 + Vector.sub (rev8, hi)
      val shift = Word.fromInt (16 - nbits)
    in
      Word.toInt (Word.>> (Word.fromInt r16, shift))
    end

  val lenToSym : int vector =
    let
      val arr = Array.array (259, 0)
      fun fillIdx idx =
        if idx >= 29 then ()
        else
          let
            val base = Vector.sub (lenBase, idx)
            val span = pow2 (Vector.sub (lenExtra, idx))
            val sym = 257 + idx
            fun fillK k =
              if k >= span then ()
              else
                let val l = base + k
                in
                  if l <= 258 then Array.update (arr, l, sym) else ();
                  fillK (k + 1)
                end
          in
            fillK 0;
            fillIdx (idx + 1)
          end
      val () = fillIdx 0
      val () = Array.update (arr, 258, 285)
    in
      Array.vector arr
    end

  val (distSmallSym, distLargeSym) : int vector * int vector =
    let
      val small = Array.array (257, 0)
      val large = Array.array (256, 0)
      fun fillIdx idx =
        if idx >= 30 then ()
        else
          let
            val base = Vector.sub (distBase, idx)
            val span = pow2 (Vector.sub (distExtra, idx))
          in
            if idx < 16 then
              let
                fun loop k =
                  if k >= span then ()
                  else (Array.update (small, base + k, idx); loop (k + 1))
              in
                loop 0
              end
            else
              let
                val startSlot = (base - 1) div 128
                val slots = span div 128
                fun loop k =
                  if k >= slots then ()
                  else (Array.update (large, startSlot + k, idx); loop (k + 1))
              in
                loop 0
              end;
            fillIdx (idx + 1)
          end
      val () = fillIdx 0
    in
      (Array.vector small, Array.vector large)
    end

  fun distToSym d =
    if d <= 256 then Vector.sub (distSmallSym, d)
    else Vector.sub (distLargeSym, (d - 1) div 128)

  datatype table_err =
      Oversubscribed
    | Incomplete
    | EmptyTree
    | InvalidLength

  datatype 'a huff_result = Ok of 'a | Err of table_err

  type decode_table = {
    primary : int vector,
    sub : int vector,
    empty : bool
  }

  val emptyPrimary : int vector = Vector.tabulate (primarySize, fn _ => 0)
  val emptySub : int vector = Vector.fromList []

  fun buildDecodeTable {lens : int array, start : int, count : int, maxBits : int,
                        allowEmpty : bool, allowIncompleteSingle : bool} : decode_table huff_result =
    let
      val blCount = Array.array (maxBits + 1, 0)
      fun scan (i, maxLen, nonZero) =
        if i >= count then Ok (maxLen, nonZero)
        else
          let val l = Array.sub (lens, start + i)
          in
            if l < 0 orelse l > maxBits then Err InvalidLength
            else if l = 0 then scan (i + 1, maxLen, nonZero)
            else
              (Array.update (blCount, l, Array.sub (blCount, l) + 1);
               scan (i + 1, if l > maxLen then l else maxLen, nonZero + 1))
          end
    in
      case scan (0, 0, 0) of
        Err e => Err e
      | Ok (maxLen, nonZero) =>
          if nonZero = 0 then
            if allowEmpty then
              Ok {primary = emptyPrimary, sub = emptySub, empty = true}
            else
              Err EmptyTree
          else
            let
              fun checkKraft (b, left) =
                if b > maxLen then left
                else
                  let val left' = left * 2 - Array.sub (blCount, b)
                  in
                    if left' < 0 then left'
                    else checkKraft (b + 1, left')
                  end
              val left = checkKraft (1, 1)
            in
              if left < 0 then Err Oversubscribed
              else if left > 0 andalso not (allowIncompleteSingle andalso maxLen = 1) then
                Err Incomplete
              else
                let
                  val nextCode = Array.array (maxBits + 1, 0)
                  fun fillNext (b, code) =
                    if b > maxLen then ()
                    else
                      let val code' = (code + Array.sub (blCount, b - 1)) * 2
                      in
                        Array.update (nextCode, b, code');
                        fillNext (b + 1, code')
                      end
                  val () = fillNext (1, 0)

                  val revCodes = Array.array (count, 0)
                  val subMaxBits = Array.array (primarySize, 0)
                  fun pass1 i =
                    if i >= count then ()
                    else
                      let val l = Array.sub (lens, start + i)
                      in
                        if l > 0 then
                          let
                            val c = Array.sub (nextCode, l)
                            val () = Array.update (nextCode, l, c + 1)
                            val rc = reverseBits (c, l)
                            val () = Array.update (revCodes, i, rc)
                          in
                            if l > primaryBits then
                              let
                                val pfx = rc mod primarySize
                                val need = l - primaryBits
                              in
                                if need > Array.sub (subMaxBits, pfx) then
                                  Array.update (subMaxBits, pfx, need)
                                else ()
                              end
                            else ()
                          end
                        else ();
                        pass1 (i + 1)
                      end
                  val () = pass1 0

                  val prim = Array.array (primarySize, 0)
                  val subOffsets = Array.array (primarySize, 0)
                  fun allocSubs (pfx, off) =
                    if pfx >= primarySize then off
                    else
                      let val sb = Array.sub (subMaxBits, pfx)
                      in
                        if sb > 0 then
                          (Array.update (subOffsets, pfx, off);
                           Array.update (prim, pfx, ~((off * 16 + sb) + 1));
                           allocSubs (pfx + 1, off + pow2 sb))
                        else
                          allocSubs (pfx + 1, off)
                      end
                  val subTotal = allocSubs (0, 0)
                  val sub = Array.array (subTotal, 0)

                  fun pass2 i =
                    if i >= count then ()
                    else
                      let val l = Array.sub (lens, start + i)
                      in
                        if l > 0 then
                          let
                            val rc = Array.sub (revCodes, i)
                            val entry = i * 16 + l
                          in
                            if l <= primaryBits then
                              let
                                val step = pow2 l
                                fun fill idx =
                                  if idx >= primarySize then ()
                                  else (Array.update (prim, idx, entry); fill (idx + step))
                              in
                                fill rc
                              end
                            else
                              let
                                val pfx = rc mod primarySize
                                val sb = Array.sub (subMaxBits, pfx)
                                val subLim = Array.sub (subOffsets, pfx) + pow2 sb
                                val baseOff = Array.sub (subOffsets, pfx)
                                val subStart = rc div primarySize
                                val step = pow2 (l - primaryBits)
                                fun fill idx =
                                  if idx >= subLim then ()
                                  else (Array.update (sub, idx, entry); fill (idx + step))
                              in
                                fill (baseOff + subStart)
                              end
                          end
                        else ();
                        pass2 (i + 1)
                      end
                  val () = pass2 0
                in
                  Ok {primary = Array.vector prim, sub = Array.vector sub, empty = false}
                end
            end
    end

  fun buildEncodeCodes (lens : int array, maxBits : int) : int array =
    let
      val n = Array.length lens
      val blCount = Array.array (maxBits + 1, 0)
      fun countLoop i =
        if i >= n then ()
        else
          let val l = Array.sub (lens, i)
          in
            if l > 0 then Array.update (blCount, l, Array.sub (blCount, l) + 1) else ();
            countLoop (i + 1)
          end
      val () = countLoop 0

      val nextCode = Array.array (maxBits + 1, 0)
      fun nextLoop (b, code) =
        if b > maxBits then ()
        else
          let val code' = (code + Array.sub (blCount, b - 1)) * 2
          in
            Array.update (nextCode, b, code');
            nextLoop (b + 1, code')
          end
      val () = nextLoop (1, 0)

      val codes = Array.array (n, 0)
      fun assign i =
        if i >= n then ()
        else
          let val l = Array.sub (lens, i)
          in
            if l > 0 then
              let
                val c = Array.sub (nextCode, l)
                val () = Array.update (nextCode, l, c + 1)
              in
                Array.update (codes, i, reverseBits (c, l))
              end
            else ();
            assign (i + 1)
          end
      val () = assign 0
    in
      codes
    end

  (* Length-limited optimal prefix code lengths via Larmore-Hirschberg
     Package-Merge algorithm. Guarantees 1 <= len[s] <= maxBits for all
     symbols with freq[s] > 0 and exact Kraft sum = 1 when >= 2 active. *)
  datatype coin =
      Leaf of int
    | Pkg of coin * coin

  fun mergeCoins ([], ys) = ys
    | mergeCoins (xs, []) = xs
    | mergeCoins (xs as ((wx, cx) :: xr), ys as ((wy, cy) :: yr)) =
        if wx <= wy then (wx, cx) :: mergeCoins (xr, ys)
        else (wy, cy) :: mergeCoins (xs, yr)

  fun sortLeaves xs =
    let
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: r, a, b) = split (r, x :: a, y :: b)
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (xs as ((fx, sx) :: xr), ys as ((fy, sy) :: yr)) =
            if fx < fy orelse (fx = fy andalso sx <= sy) then
              (fx, sx) :: merge (xr, ys)
            else
              (fy, sy) :: merge (xs, yr)
      fun msort [] = []
        | msort [x] = [x]
        | msort l =
            let val (a, b) = split (l, [], [])
            in merge (msort a, msort b) end
    in
      msort xs
    end

  fun pairCoins [] = []
    | pairCoins [_] = []
    | pairCoins ((w1, c1) :: (w2, c2) :: r) =
        (w1 + w2, Pkg (c1, c2)) :: pairCoins r

  fun buildCodeLengths (freqs : int array, maxBits : int) : int array =
    let
      val n = Array.length freqs
      val lens = Array.array (n, 0)
      fun collect (i, acc) =
        if i < 0 then acc
        else
          let val f = Array.sub (freqs, i)
          in
            if f > 0 then collect (i - 1, (f, i) :: acc)
            else collect (i - 1, acc)
          end
      val active = collect (n - 1, [])
    in
      case active of
        [] => lens
      | [(_, s)] => (Array.update (lens, s, 1); lens)
      | _ =>
          let
            val sorted = sortLeaves active
            val k = List.length sorted
            val leaves = List.map (fn (f, s) => (f, Leaf s)) sorted
            fun buildLevel (lvl, curr) =
              if lvl >= maxBits then curr
              else
                let val pkgs = pairCoins curr
                in buildLevel (lvl + 1, mergeCoins (leaves, pkgs)) end
            val finalCoins = buildLevel (1, leaves)
            fun bump (Leaf s) = Array.update (lens, s, Array.sub (lens, s) + 1)
              | bump (Pkg (a, b)) = (bump a; bump b)
            fun takeAndBump (0, _) = ()
              | takeAndBump (_, []) = ()
              | takeAndBump (m, (_, c) :: r) = (bump c; takeAndBump (m - 1, r))
            val () = takeAndBump (2 * k - 2, finalCoins)
          in
            lens
          end
    end

  val fixedLitLensArr : int array =
    Array.tabulate (288, fn i =>
      if i <= 143 then 8
      else if i <= 255 then 9
      else if i <= 279 then 7
      else 8)

  val fixedDistLensArr : int array = Array.tabulate (32, fn _ => 5)

  val fixedLitLens : int vector = Array.vector fixedLitLensArr
  val fixedLitCodes : int vector = Array.vector (buildEncodeCodes (fixedLitLensArr, 15))
  val fixedDistLens : int vector = Array.vector fixedDistLensArr
  val fixedDistCodes : int vector = Array.vector (buildEncodeCodes (fixedDistLensArr, 15))

  val fixedLitTable : decode_table =
    case buildDecodeTable {lens = fixedLitLensArr, start = 0, count = 288, maxBits = 15,
                           allowEmpty = false, allowIncompleteSingle = false} of
      Ok t => t
    | Err _ => raise Fail "DeflateHuff: invalid fixed literal table"

  val fixedDistTable : decode_table =
    case buildDecodeTable {lens = fixedDistLensArr, start = 0, count = 32, maxBits = 15,
                           allowEmpty = false, allowIncompleteSingle = false} of
      Ok t => t
    | Err _ => raise Fail "DeflateHuff: invalid fixed distance table"
end
