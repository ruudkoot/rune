(* String distance metrics, edit alignment, n-gram similarity, and phonetic
   encodings for lib/nlp (docs/plans/lib/nlp.md, M9).

   Implements: NLP_SIMILARITY *)
structure NlpSimilarity :> NLP_SIMILARITY =
struct
  datatype edit_op =
      Match of string
    | Insert of string
    | Delete of string
    | Substitute of string * string
    | Transpose of string * string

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

  val maxDpCells = 1048576

  fun checkDpCells (name : string, rows : int, cols : int) : unit =
    if rows <= 0 orelse cols <= 0 then ()
    else if rows > maxDpCells div cols then
      NlpError.fail (
        NlpError.LimitExceeded,
        name ^ " DP matrix size (" ^ Int.toString rows ^ "x" ^ Int.toString cols
        ^ ") exceeds cell cap " ^ Int.toString maxDpCells
      )
    else ()

  fun min3 (a : int, b : int, c : int) : int =
    Int.min (a, Int.min (b, c))

  fun min4 (a : int, b : int, c : int, d : int) : int =
    Int.min (Int.min (a, b), Int.min (c, d))

  fun levenshtein (a : string, b : string) : int =
    if a = b then 0
    else
      let
        val va0 = toScalarVec a
        val vb0 = toScalarVec b
        val (va, vb) =
          if Vector.length va0 < Vector.length vb0 then (vb0, va0) else (va0, vb0)
        val m = Vector.length va
        val n = Vector.length vb
      in
        if n = 0 then m
        else
          let
            val prev = Array.tabulate (n + 1, fn j => j)
            val curr = Array.array (n + 1, 0)
            fun rowLoop i =
              if i > m then Array.sub (prev, n)
              else
                let
                  val ca = Vector.sub (va, i - 1)
                  fun colLoop j =
                    if j > n then ()
                    else
                      let
                        val cost = if ca = Vector.sub (vb, j - 1) then 0 else 1
                        val v = min3 (
                          Array.sub (curr, j - 1) + 1,
                          Array.sub (prev, j) + 1,
                          Array.sub (prev, j - 1) + cost
                        )
                      in
                        Array.update (curr, j, v);
                        colLoop (j + 1)
                      end
                in
                  Array.update (curr, 0, i);
                  colLoop 1;
                  Array.copy {src = curr, dst = prev, di = 0};
                  rowLoop (i + 1)
                end
          in
            rowLoop 1
          end
      end

  fun osa (a : string, b : string) : int =
    if a = b then 0
    else
      let
        val va0 = toScalarVec a
        val vb0 = toScalarVec b
        val (va, vb) =
          if Vector.length va0 < Vector.length vb0 then (vb0, va0) else (va0, vb0)
        val m = Vector.length va
        val n = Vector.length vb
      in
        if n = 0 then m
        else
          let
            val prev2 = Array.array (n + 1, 0)
            val prev1 = Array.tabulate (n + 1, fn j => j)
            val curr = Array.array (n + 1, 0)
            fun rowLoop i =
              if i > m then Array.sub (prev1, n)
              else
                let
                  val ca = Vector.sub (va, i - 1)
                  fun colLoop j =
                    if j > n then ()
                    else
                      let
                        val cb = Vector.sub (vb, j - 1)
                        val cost = if ca = cb then 0 else 1
                        val base = min3 (
                          Array.sub (curr, j - 1) + 1,
                          Array.sub (prev1, j) + 1,
                          Array.sub (prev1, j - 1) + cost
                        )
                        val v =
                          if i >= 2 andalso j >= 2
                             andalso ca = Vector.sub (vb, j - 2)
                             andalso Vector.sub (va, i - 2) = cb
                          then Int.min (base, Array.sub (prev2, j - 2) + 1)
                          else base
                      in
                        Array.update (curr, j, v);
                        colLoop (j + 1)
                      end
                in
                  Array.update (curr, 0, i);
                  colLoop 1;
                  Array.copy {src = prev1, dst = prev2, di = 0};
                  Array.copy {src = curr, dst = prev1, di = 0};
                  rowLoop (i + 1)
                end
          in
            rowLoop 1
          end
      end

  fun damerauLevenshtein (a : string, b : string) : int =
    if a = b then 0
    else
      let
        val va = toScalarVec a
        val vb = toScalarVec b
        val m = Vector.length va
        val n = Vector.length vb
      in
        if m = 0 then n
        else if n = 0 then m
        else
          let
            val cols = n + 2
            val () = checkDpCells ("damerauLevenshtein", m + 2, cols)
            val maxDist = m + n
            val h = Array.array ((m + 2) * cols, 0)
            fun idx (r, c) = r * cols + c
            fun getH (r, c) = Array.sub (h, idx (r, c))
            fun setH (r, c, v) = Array.update (h, idx (r, c), v)
            val () = setH (0, 0, maxDist)
            fun initRows i =
              if i > m then ()
              else (setH (i + 1, 0, maxDist); setH (i + 1, 1, i); initRows (i + 1))
            fun initCols j =
              if j > n then ()
              else (setH (0, j + 1, maxDist); setH (1, j + 1, j); initCols (j + 1))
            val da = ref (IntMap.empty : int IntMap.map)
            fun rowLoop i =
              if i > m then getH (m + 1, n + 1)
              else
                let
                  val ca = Vector.sub (va, i - 1)
                  val db = ref 0
                  fun colLoop j =
                    if j > n then ()
                    else
                      let
                        val cb = Vector.sub (vb, j - 1)
                        val k = case IntMap.find (!da, cb) of SOME v => v | NONE => 0
                        val l = !db
                        val cost = if ca = cb then (db := j; 0) else 1
                        val trans = getH (k, l) + (i - k - 1) + 1 + (j - l - 1)
                        val v = min4 (
                          getH (i, j) + cost,
                          getH (i + 1, j) + 1,
                          getH (i, j + 1) + 1,
                          trans
                        )
                      in
                        setH (i + 1, j + 1, v);
                        colLoop (j + 1)
                      end
                in
                  colLoop 1;
                  da := IntMap.insert (!da, ca, i);
                  rowLoop (i + 1)
                end
          in
            initRows 0;
            initCols 0;
            rowLoop 1
          end
      end

  fun editAlignment (a : string, b : string) : edit_op list =
    let
      val va = toScalarVec a
      val vb = toScalarVec b
      val m = Vector.length va
      val n = Vector.length vb
      val cols = n + 1
      val () = checkDpCells ("editAlignment", m + 1, cols)
      val dp = Array.array ((m + 1) * cols, 0)
      fun getD (r, c) = Array.sub (dp, r * cols + c)
      fun setD (r, c, v) = Array.update (dp, r * cols + c, v)
      fun initR i = if i > m then () else (setD (i, 0, i); initR (i + 1))
      fun initC j = if j > n then () else (setD (0, j, j); initC (j + 1))
      fun fillR i =
        if i > m then ()
        else
          let
            val ca = Vector.sub (va, i - 1)
            fun fillC j =
              if j > n then ()
              else
                let
                  val cb = Vector.sub (vb, j - 1)
                  val cost = if ca = cb then 0 else 1
                  val base = min3 (
                    getD (i, j - 1) + 1,
                    getD (i - 1, j) + 1,
                    getD (i - 1, j - 1) + cost
                  )
                  val v =
                    if i >= 2 andalso j >= 2
                       andalso ca = Vector.sub (vb, j - 2)
                       andalso Vector.sub (va, i - 2) = cb
                    then Int.min (base, getD (i - 2, j - 2) + 1)
                    else base
                in
                  setD (i, j, v);
                  fillC (j + 1)
                end
          in
            fillC 1;
            fillR (i + 1)
          end
      fun trace (i, j, acc) =
        if i = 0 andalso j = 0 then acc
        else if i = 0 then
          trace (0, j - 1, Insert (Utf8.encode (Vector.sub (vb, j - 1))) :: acc)
        else if j = 0 then
          trace (i - 1, 0, Delete (Utf8.encode (Vector.sub (va, i - 1))) :: acc)
        else
          let
            val ca = Vector.sub (va, i - 1)
            val cb = Vector.sub (vb, j - 1)
            val cur = getD (i, j)
            val cost = if ca = cb then 0 else 1
          in
            if i >= 2 andalso j >= 2
               andalso ca <> cb
               andalso ca = Vector.sub (vb, j - 2)
               andalso Vector.sub (va, i - 2) = cb
               andalso cur = getD (i - 2, j - 2) + 1
            then
              trace (i - 2, j - 2,
                Transpose (Utf8.encode (Vector.sub (va, i - 2)), Utf8.encode ca) :: acc)
            else if cur = getD (i - 1, j - 1) + cost then
              let
                val opItem =
                  if ca = cb then Match (Utf8.encode ca)
                  else Substitute (Utf8.encode ca, Utf8.encode cb)
              in
                trace (i - 1, j - 1, opItem :: acc)
              end
            else if cur = getD (i - 1, j) + 1 then
              trace (i - 1, j, Delete (Utf8.encode ca) :: acc)
            else
              trace (i, j - 1, Insert (Utf8.encode cb) :: acc)
          end
    in
      initR 0;
      initC 0;
      fillR 1;
      trace (m, n, [])
    end

  fun hamming (a : string, b : string) : int option =
    let
      val va = toScalarVec a
      val vb = toScalarVec b
      val n = Vector.length va
    in
      if n <> Vector.length vb then NONE
      else
        let
          fun loop (i, diff) =
            if i >= n then SOME diff
            else if Vector.sub (va, i) = Vector.sub (vb, i) then loop (i + 1, diff)
            else loop (i + 1, diff + 1)
        in
          loop (0, 0)
        end
    end

  fun jaroVec (va : int vector, vb : int vector) : real =
    let
      val m = Vector.length va
      val n = Vector.length vb
    in
      if m = 0 andalso n = 0 then 1.0
      else if m = 0 orelse n = 0 then 0.0
      else
        let
          val window = Int.max (0, Int.max (m, n) div 2 - 1)
          val matchA = Array.array (m, false)
          val matchB = Array.array (n, false)
          val matches = ref 0
          fun findMatch i =
            if i >= m then ()
            else
              let
                val ca = Vector.sub (va, i)
                val lo = Int.max (0, i - window)
                val hi = Int.min (n - 1, i + window)
                fun scan j =
                  if j > hi then ()
                  else if not (Array.sub (matchB, j)) andalso ca = Vector.sub (vb, j) then
                    (Array.update (matchA, i, true);
                     Array.update (matchB, j, true);
                     matches := !matches + 1)
                  else scan (j + 1)
              in
                scan lo;
                findMatch (i + 1)
              end
          val () = findMatch 0
          val mc = !matches
        in
          if mc = 0 then 0.0
          else
            let
              fun countTrans (i, j, k) =
                if i >= m then k
                else if not (Array.sub (matchA, i)) then countTrans (i + 1, j, k)
                else
                  let
                    fun nextB jj =
                      if Array.sub (matchB, jj) then jj
                      else nextB (jj + 1)
                    val jj = nextB j
                    val k' = if Vector.sub (va, i) <> Vector.sub (vb, jj) then k + 1 else k
                  in
                    countTrans (i + 1, jj + 1, k')
                  end
              val t = Real.fromInt (countTrans (0, 0, 0)) / 2.0
              val mr = Real.fromInt mc
              val lenA = Real.fromInt m
              val lenB = Real.fromInt n
            in
              (mr / lenA + mr / lenB + (mr - t) / mr) / 3.0
            end
        end
    end

  fun jaro (a : string, b : string) : real =
    jaroVec (toScalarVec a, toScalarVec b)

  fun jaroWinklerWith {prefixScale : real, boostThreshold : real} (a : string, b : string) : real =
    if not (Real.isFinite prefixScale) orelse prefixScale < 0.0 orelse prefixScale > 0.25
       orelse Real.isNan boostThreshold
    then
      NlpError.fail (NlpError.Format, "jaroWinkler prefixScale must be in [0.0, 0.25] and boostThreshold non-NaN")
    else
      let
        val va = toScalarVec a
        val vb = toScalarVec b
        val j = jaroVec (va, vb)
      in
        if j < boostThreshold then j
        else
          let
            val maxPref = Int.min (4, Int.min (Vector.length va, Vector.length vb))
            fun prefLen k =
              if k >= maxPref then k
              else if Vector.sub (va, k) = Vector.sub (vb, k) then prefLen (k + 1)
              else k
            val l = prefLen 0
            val jw = j + Real.fromInt l * prefixScale * (1.0 - j)
          in
            if jw > 1.0 then 1.0 else jw
          end
      end

  fun jaroWinkler (a : string, b : string) : real =
    jaroWinklerWith {prefixScale = 0.1, boostThreshold = 0.7} (a, b)

  fun lcsLength (a : string, b : string) : int =
    let
      val va0 = toScalarVec a
      val vb0 = toScalarVec b
      val (va, vb) =
        if Vector.length va0 < Vector.length vb0 then (vb0, va0) else (va0, vb0)
      val m = Vector.length va
      val n = Vector.length vb
    in
      if n = 0 then 0
      else
        let
          val prev = Array.array (n + 1, 0)
          val curr = Array.array (n + 1, 0)
          fun rowLoop i =
            if i > m then Array.sub (prev, n)
            else
              let
                val ca = Vector.sub (va, i - 1)
                fun colLoop j =
                  if j > n then ()
                  else
                    let
                      val v =
                        if ca = Vector.sub (vb, j - 1) then
                          Array.sub (prev, j - 1) + 1
                        else
                          Int.max (Array.sub (prev, j), Array.sub (curr, j - 1))
                    in
                      Array.update (curr, j, v);
                      colLoop (j + 1)
                    end
              in
                colLoop 1;
                Array.copy {src = curr, dst = prev, di = 0};
                rowLoop (i + 1)
              end
        in
          rowLoop 1
        end
    end

  fun extractNgrams (n : int, s : string) : int StringMap.map =
    let
      val v = toScalarVec s
      val len = Vector.length v
      fun gramAt i =
        let
          val buf = CharBuf.new (n * 2)
          fun loop k =
            if k >= n then CharBuf.toString buf
            else (CharBuf.pushString (buf, Utf8.encode (Vector.sub (v, i + k))); loop (k + 1))
        in
          loop 0
        end
      fun loop (i, m) =
        if i + n > len then m
        else
          let
            val g = gramAt i
            val prev = case StringMap.find (m, g) of SOME c => c | NONE => 0
          in
            loop (i + 1, StringMap.insert (m, g, prev + 1))
          end
    in
      if n < 1 then
        NlpError.fail (NlpError.Format, "n-gram size must be >= 1")
      else
        loop (0, StringMap.empty)
    end

  fun ngramCosine (n : int) (a : string, b : string) : real =
    let
      val ma = extractNgrams (n, a)
      val mb = extractNgrams (n, b)
    in
      if StringMap.isEmpty ma andalso StringMap.isEmpty mb then
        if a = b then 1.0 else 0.0
      else if StringMap.isEmpty ma orelse StringMap.isEmpty mb then
        0.0
      else
        let
          val dot = StringMap.foldli (fn (k, ca, acc) =>
            case StringMap.find (mb, k) of
              SOME cb => acc + Real.fromInt ca * Real.fromInt cb
            | NONE => acc) 0.0 ma
          val normA = Math.sqrt (StringMap.foldl (fn (c, acc) =>
            let val r = Real.fromInt c in acc + r * r end) 0.0 ma)
          val normB = Math.sqrt (StringMap.foldl (fn (c, acc) =>
            let val r = Real.fromInt c in acc + r * r end) 0.0 mb)
        in
          if normA <= 0.0 orelse normB <= 0.0 then 0.0
          else
            let val sim = dot / (normA * normB)
            in if sim > 1.0 then 1.0 else if sim < 0.0 then 0.0 else sim end
        end
    end

  fun ngramJaccard (n : int) (a : string, b : string) : real =
    let
      val ma = extractNgrams (n, a)
      val mb = extractNgrams (n, b)
      val sizeA = StringMap.size ma
      val sizeB = StringMap.size mb
    in
      if sizeA = 0 andalso sizeB = 0 then
        if a = b then 1.0 else 0.0
      else if sizeA = 0 orelse sizeB = 0 then
        0.0
      else
        let
          val inter = StringMap.foldli (fn (k, _, acc) =>
            if StringMap.member (mb, k) then acc + 1 else acc) 0 ma
          val union = sizeA + sizeB - inter
        in
          Real.fromInt inter / Real.fromInt union
        end
    end

  fun ngramDice (n : int) (a : string, b : string) : real =
    let
      val ma = extractNgrams (n, a)
      val mb = extractNgrams (n, b)
      val sizeA = StringMap.size ma
      val sizeB = StringMap.size mb
    in
      if sizeA = 0 andalso sizeB = 0 then
        if a = b then 1.0 else 0.0
      else if sizeA = 0 orelse sizeB = 0 then
        0.0
      else
        let
          val inter = StringMap.foldli (fn (k, _, acc) =>
            if StringMap.member (mb, k) then acc + 1 else acc) 0 ma
        in
          2.0 * Real.fromInt inter / Real.fromInt (sizeA + sizeB)
        end
    end

  fun asciiLettersUpper (s : string) : char list =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val c = String.sub (s, i)
          in
            if Ascii.isAlpha c then go (i + 1, Ascii.toUpperChar c :: acc)
            else go (i + 1, acc)
          end
    in
      go (0, [])
    end

  fun soundex (s : string) : string =
    case asciiLettersUpper s of
      [] => ""
    | first :: rest =>
        let
          fun codeOf c =
            case c of
              #"B" => #"1" | #"F" => #"1" | #"P" => #"1" | #"V" => #"1"
            | #"C" => #"2" | #"G" => #"2" | #"J" => #"2" | #"K" => #"2"
            | #"Q" => #"2" | #"S" => #"2" | #"X" => #"2" | #"Z" => #"2"
            | #"D" => #"3" | #"T" => #"3"
            | #"L" => #"4"
            | #"M" => #"5" | #"N" => #"5"
            | #"R" => #"6"
            | #"H" => #"-" | #"W" => #"-"
            | _ => #"0"
          val firstCode = codeOf first
          fun step ([], _, acc) = List.rev acc
            | step (c :: cs, lastDigit, acc) =
                if List.length acc >= 3 then List.rev acc
                else
                  let
                    val d = codeOf c
                  in
                    if d = #"-" then
                      (* H and W are transparent: keep lastDigit *)
                      step (cs, lastDigit, acc)
                    else if d = #"0" then
                      (* Vowels separate identical digits *)
                      step (cs, #"0", acc)
                    else if d = lastDigit then
                      step (cs, lastDigit, acc)
                    else
                      step (cs, d, d :: acc)
                  end
          val digits = step (rest, firstCode, [])
          fun pad ds =
            if List.length ds >= 3 then List.take (ds, 3)
            else pad (ds @ [#"0"])
        in
          String.implode (first :: pad digits)
        end

  fun nysiis (s : string) : string =
    case asciiLettersUpper s of
      [] => ""
    | letters =>
        let
          fun isVowel c =
            c = #"A" orelse c = #"E" orelse c = #"I" orelse c = #"O" orelse c = #"U"
          val step1 =
            case letters of
              #"M" :: #"A" :: #"C" :: r => #"M" :: #"C" :: #"C" :: r
            | #"K" :: #"N" :: r => #"N" :: #"N" :: r
            | #"K" :: r => #"C" :: r
            | #"P" :: #"H" :: r => #"F" :: #"F" :: r
            | #"P" :: #"F" :: r => #"F" :: #"F" :: r
            | #"S" :: #"C" :: #"H" :: r => #"S" :: #"S" :: #"S" :: r
            | _ => letters
          val rev1 = List.rev step1
          val step2 =
            List.rev (
              case rev1 of
                #"E" :: #"E" :: r => #"Y" :: r
              | #"E" :: #"I" :: r => #"Y" :: r
              | #"T" :: #"D" :: r => #"D" :: r
              | #"T" :: #"R" :: r => #"D" :: r
              | #"D" :: #"R" :: r => #"D" :: r
              | #"T" :: #"N" :: r => #"D" :: r
              | #"D" :: #"N" :: r => #"D" :: r
              | _ => rev1
            )
          fun trans ([], _, acc) = List.rev acc
            | trans (c :: cs, prev, acc) =
                let
                  val nextC = case cs of [] => #" " | x :: _ => x
                in
                  case c :: cs of
                    #"E" :: #"V" :: r => trans (r, #"F", #"F" :: #"A" :: acc)
                  | #"Q" :: r => trans (r, #"G", #"G" :: acc)
                  | #"Z" :: r => trans (r, #"S", #"S" :: acc)
                  | #"M" :: r => trans (r, #"N", #"N" :: acc)
                  | #"K" :: #"N" :: r => trans (r, #"N", #"N" :: acc)
                  | #"K" :: r => trans (r, #"C", #"C" :: acc)
                  | #"S" :: #"C" :: #"H" :: r => trans (r, #"S", #"S" :: #"S" :: #"S" :: acc)
                  | #"P" :: #"H" :: r => trans (r, #"F", #"F" :: #"F" :: acc)
                  | #"H" :: r =>
                      if not (isVowel prev) orelse not (isVowel nextC) then
                        trans (r, prev, prev :: acc)
                      else
                        trans (r, c, c :: acc)
                  | #"W" :: r =>
                      if isVowel prev then trans (r, prev, prev :: acc)
                      else trans (r, c, c :: acc)
                  | _ =>
                      if isVowel c then trans (cs, #"A", #"A" :: acc)
                      else trans (cs, c, c :: acc)
                end
          val translated =
            case step2 of
              [] => []
            | x :: xs => x :: trans (xs, x, [])
          fun dedup ([], acc) = List.rev acc
            | dedup ([x], acc) = List.rev (x :: acc)
            | dedup (x :: (rest as y :: _), acc) =
                if x = y then dedup (rest, acc)
                else dedup (rest, x :: acc)
          val deduped = dedup (translated, [])
          val trimmed =
            let
              val r = List.rev deduped
              val r1 = case r of #"S" :: x :: xs => x :: xs | _ => r
              val r2 = case r1 of #"Y" :: #"A" :: x :: xs => #"Y" :: x :: xs | _ => r1
              val r3 = case r2 of #"A" :: x :: xs => x :: xs | _ => r2
            in
              List.rev r3
            end
        in
          String.implode trimmed
        end

  fun metaphone (s : string) : string =
    case asciiLettersUpper s of
      [] => ""
    | raw =>
        let
          fun isVowel c =
            c = #"A" orelse c = #"E" orelse c = #"I" orelse c = #"O" orelse c = #"U"
          fun isFront c = c = #"E" orelse c = #"I" orelse c = #"Y"
          fun dedupKeepC ([], acc) = List.rev acc
            | dedupKeepC ([x], acc) = List.rev (x :: acc)
            | dedupKeepC (x :: (rest as y :: _), acc) =
                if x = y andalso x <> #"C" then dedupKeepC (rest, acc)
                else dedupKeepC (rest, x :: acc)
          val word =
            case dedupKeepC (raw, []) of
              #"K" :: #"N" :: r => #"N" :: r
            | #"G" :: #"N" :: r => #"N" :: r
            | #"P" :: #"N" :: r => #"N" :: r
            | #"A" :: #"E" :: r => #"E" :: r
            | #"W" :: #"R" :: r => #"R" :: r
            | #"W" :: #"H" :: r => #"W" :: r
            | #"X" :: r => #"S" :: r
            | xs => xs
          val v = Vector.fromList word
          val len = Vector.length v
          fun chAt i = if i >= 0 andalso i < len then Vector.sub (v, i) else #" "
          fun step (i, acc) =
            if i >= len then String.implode (List.rev acc)
            else
              let
                val c = chAt i
                val prev = chAt (i - 1)
                val next = chAt (i + 1)
                val next2 = chAt (i + 2)
              in
                case c of
                  #"A" => step (i + 1, if i = 0 then c :: acc else acc)
                | #"E" => step (i + 1, if i = 0 then c :: acc else acc)
                | #"I" => step (i + 1, if i = 0 then c :: acc else acc)
                | #"O" => step (i + 1, if i = 0 then c :: acc else acc)
                | #"U" => step (i + 1, if i = 0 then c :: acc else acc)
                | #"B" =>
                    if i = len - 1 andalso prev = #"M" then step (i + 1, acc)
                    else step (i + 1, #"B" :: acc)
                | #"C" =>
                    if prev = #"S" andalso isFront next then step (i + 1, acc)
                    else if next = #"I" andalso next2 = #"A" then step (i + 1, #"X" :: acc)
                    else if next = #"H" then
                      if prev = #"S" orelse (i = 0 andalso not (isVowel next2)) then
                        step (i + 2, #"K" :: acc)
                      else step (i + 2, #"X" :: acc)
                    else if isFront next then step (i + 1, #"S" :: acc)
                    else step (i + 1, #"K" :: acc)
                | #"D" =>
                    if next = #"G" andalso isFront next2 then step (i + 2, #"J" :: acc)
                    else step (i + 1, #"T" :: acc)
                | #"F" => step (i + 1, #"F" :: acc)
                | #"G" =>
                    if i > 0 andalso next = #"H" andalso not (isVowel next2) then step (i + 2, acc)
                    else if next = #"N" andalso (i + 1 = len - 1 orelse (next2 = #"E" andalso chAt (i + 3) = #"D" andalso i + 3 = len - 1)) then
                      step (i + 1, acc)
                    else if isFront next andalso prev <> #"G" then step (i + 1, #"J" :: acc)
                    else step (i + 1, #"K" :: acc)
                | #"H" =>
                    if isVowel prev andalso not (isVowel next) then step (i + 1, acc)
                    else if isVowel next then step (i + 1, #"H" :: acc)
                    else step (i + 1, acc)
                | #"J" => step (i + 1, #"J" :: acc)
                | #"K" =>
                    if prev = #"C" then step (i + 1, acc)
                    else step (i + 1, #"K" :: acc)
                | #"L" => step (i + 1, #"L" :: acc)
                | #"M" => step (i + 1, #"M" :: acc)
                | #"N" => step (i + 1, #"N" :: acc)
                | #"P" =>
                    if next = #"H" then step (i + 2, #"F" :: acc)
                    else step (i + 1, #"P" :: acc)
                | #"Q" => step (i + 1, #"K" :: acc)
                | #"R" => step (i + 1, #"R" :: acc)
                | #"S" =>
                    if next = #"H" then step (i + 2, #"X" :: acc)
                    else if next = #"I" andalso (next2 = #"O" orelse next2 = #"A") then step (i + 1, #"X" :: acc)
                    else step (i + 1, #"S" :: acc)
                | #"T" =>
                    if next = #"I" andalso (next2 = #"O" orelse next2 = #"A") then step (i + 1, #"X" :: acc)
                    else if next = #"H" then step (i + 2, #"0" :: acc)
                    else if next = #"C" andalso next2 = #"H" then step (i + 1, acc)
                    else step (i + 1, #"T" :: acc)
                | #"V" => step (i + 1, #"F" :: acc)
                | #"W" =>
                    if isVowel next then step (i + 1, #"W" :: acc)
                    else step (i + 1, acc)
                | #"X" => step (i + 1, #"S" :: #"K" :: acc)
                | #"Y" =>
                    if isVowel next then step (i + 1, #"Y" :: acc)
                    else step (i + 1, acc)
                | #"Z" => step (i + 1, #"S" :: acc)
                | _ => step (i + 1, acc)
              end
        in
          step (0, [])
        end

  fun doubleMetaphone (s : string) : string * string =
    let
      val norm =
        let
          val cps = Utf8.explode s
          fun build ([], _, acc) =
                let
                  val trimmed =
                    case acc of
                      #" " :: rest => rest
                    | _ => acc
                in
                  String.implode (List.rev trimmed)
                end
            | build (cp :: rest, prevSpace, acc) =
                if cp = 0xC7 orelse cp = 0xE7 then build (rest, false, #"S" :: acc) (* c-cedilla *)
                else if cp = 0xD1 orelse cp = 0xF1 then build (rest, false, #"N" :: acc) (* n-tilde *)
                else if cp >= 65 andalso cp <= 90 then build (rest, false, Char.chr cp :: acc)
                else if cp >= 97 andalso cp <= 122 then build (rest, false, Char.chr (cp - 32) :: acc)
                else if cp = 32 orelse cp = 9 then
                  if prevSpace then build (rest, true, acc)
                  else build (rest, true, #" " :: acc)
                else build (rest, prevSpace, acc)
        in
          build (cps, true, [])
        end
      val len = String.size norm
    in
      if len = 0 then ("", "")
      else
        let
          val padded = "  " ^ norm ^ "      "
          val last = len - 1
          fun sub i = String.sub (padded, i + 2)
          fun slice (start, n) =
            if start < 0 then ""
            else String.substring (padded, start + 2, n)
          fun matchAt (pos, choices) =
            if pos < 0 then false
            else List.exists (fn pat =>
              let val plen = String.size pat
              in pos + plen <= len + 4 andalso slice (pos, plen) = pat end) choices
          fun isVowelPos pos =
            if pos < 0 orelse pos >= len then false
            else
              case sub pos of
                #"A" => true | #"E" => true | #"I" => true
              | #"O" => true | #"U" => true | #"Y" => true
              | _ => false
          fun isSlavoGermanic () =
            String.isSubstring "W" norm orelse String.isSubstring "K" norm
            orelse String.isSubstring "CZ" norm orelse String.isSubstring "WITZ" norm
          val slavo = isSlavoGermanic ()
          val prim = CharBuf.new 8
          val sec = CharBuf.new 8
          fun addBoth str = (CharBuf.pushString (prim, str); CharBuf.pushString (sec, str))
          fun addAlt (p, a) = (CharBuf.pushString (prim, p); CharBuf.pushString (sec, a))
          val startIdx =
            if matchAt (0, ["GN", "KN", "PN", "WR", "PS"]) then 1
            else 0
          val () =
            if sub 0 = #"X" then (addBoth "S"; ()) else ()
          val initPos = if sub 0 = #"X" then 1 else startIdx
          fun loop pos =
            if pos >= len orelse (CharBuf.length prim >= 4 andalso CharBuf.length sec >= 4) then ()
            else
              let
                val ch = sub pos
                val nextPos =
                  case ch of
                    #"A" => (if pos = 0 then addBoth "A" else (); pos + 1)
                  | #"E" => (if pos = 0 then addBoth "A" else (); pos + 1)
                  | #"I" => (if pos = 0 then addBoth "A" else (); pos + 1)
                  | #"O" => (if pos = 0 then addBoth "A" else (); pos + 1)
                  | #"U" => (if pos = 0 then addBoth "A" else (); pos + 1)
                  | #"Y" => (if pos = 0 then addBoth "A" else (); pos + 1)
                  | #"B" =>
                      (addBoth "P";
                       if sub (pos + 1) = #"B" then pos + 2 else pos + 1)
                  | #"C" =>
                      if pos > 1 andalso not (isVowelPos (pos - 2))
                         andalso matchAt (pos - 1, ["ACH"])
                         andalso sub (pos + 2) <> #"I"
                         andalso (sub (pos + 2) <> #"E" orelse matchAt (pos - 2, ["BACHER", "MACHER"]))
                      then (addBoth "K"; pos + 2)
                      else if pos = 0 andalso matchAt (pos, ["CAESAR"]) then (addBoth "S"; pos + 2)
                      else if matchAt (pos, ["CHIA"]) then (addBoth "K"; pos + 2)
                      else if matchAt (pos, ["CH"]) then
                        if pos > 0 andalso matchAt (pos, ["CHAE"]) then (addAlt ("K", "X"); pos + 2)
                        else if pos = 0 andalso (matchAt (pos + 1, ["HARAC", "HARIS"]) orelse matchAt (pos + 1, ["HOR", "HYM", "HIA", "HEM"]))
                                andalso not (matchAt (0, ["CHORE"]))
                        then (addBoth "K"; pos + 2)
                        else if matchAt (0, ["VAN ", "VON "]) orelse matchAt (0, ["SCH"])
                                orelse matchAt (pos - 2, ["ORCHES", "ARCHIT", "ORCHID"])
                                orelse matchAt (pos + 2, ["T", "S"])
                                orelse ((matchAt (pos - 1, ["A", "O", "U", "E"]) orelse pos = 0)
                                        andalso matchAt (pos + 2, ["L", "R", "N", "M", "B", "H", "F", "V", "W", " "]))
                        then (addBoth "K"; pos + 2)
                        else
                          (if pos > 0 then
                             if matchAt (0, ["MC"]) then addBoth "K"
                             else addAlt ("X", "K")
                           else addBoth "X";
                           pos + 2)
                      else if matchAt (pos, ["CZ"]) andalso not (matchAt (pos - 2, ["WICZ"])) then
                        (addAlt ("S", "X"); pos + 2)
                      else if matchAt (pos + 1, ["CIA"]) then (addBoth "X"; pos + 3)
                      else if matchAt (pos, ["CC"]) andalso not (pos = 1 andalso sub 0 = #"M") then
                        if matchAt (pos + 2, ["I", "E", "H"]) andalso not (matchAt (pos + 2, ["HU"])) then
                          (if (pos = 1 andalso sub (pos - 1) = #"A")
                              orelse matchAt (pos - 1, ["UCCEE", "UCCES"])
                           then addBoth "KS"
                           else addBoth "X";
                           pos + 3)
                        else (addBoth "K"; pos + 2)
                      else if matchAt (pos, ["CK", "CG", "CQ"]) then (addBoth "K"; pos + 2)
                      else if matchAt (pos, ["CI", "CE", "CY"]) then
                        (if matchAt (pos, ["CIO", "CIE", "CIA"]) then addAlt ("S", "X")
                         else addBoth "S";
                         pos + 2)
                      else
                        (addBoth "K";
                         if matchAt (pos + 1, [" C", " Q", " G"]) then pos + 3
                         else if matchAt (pos + 1, ["C", "K", "Q"]) andalso not (matchAt (pos + 1, ["CE", "CI"])) then pos + 2
                         else pos + 1)
                  | #"D" =>
                      if matchAt (pos, ["DG"]) then
                        if matchAt (pos + 2, ["I", "E", "Y"]) then (addBoth "J"; pos + 3)
                        else (addBoth "TK"; pos + 2)
                      else if matchAt (pos, ["DT", "DD"]) then (addBoth "T"; pos + 2)
                      else (addBoth "T"; pos + 1)
                  | #"F" =>
                      (addBoth "F"; if sub (pos + 1) = #"F" then pos + 2 else pos + 1)
                  | #"G" =>
                      if sub (pos + 1) = #"H" then
                        if pos > 0 andalso not (isVowelPos (pos - 1)) then (addBoth "K"; pos + 2)
                        else if pos = 0 then
                          (if sub (pos + 2) = #"I" then addBoth "J" else addBoth "K"; pos + 2)
                        else if (pos > 1 andalso matchAt (pos - 2, ["B", "H", "D"]))
                                orelse (pos > 2 andalso matchAt (pos - 3, ["B", "H", "D"]))
                                orelse (pos > 3 andalso matchAt (pos - 4, ["B", "H"]))
                        then pos + 2
                        else
                          (if pos > 2 andalso sub (pos - 1) = #"U"
                              andalso matchAt (pos - 3, ["C", "G", "L", "R", "T"])
                           then addBoth "F"
                           else if pos > 0 andalso sub (pos - 1) <> #"I" then addBoth "K"
                           else ();
                           pos + 2)
                      else if sub (pos + 1) = #"N" then
                        (if pos = 1 andalso isVowelPos 0 andalso not slavo then addAlt ("KN", "N")
                         else if not (matchAt (pos + 2, ["EY"])) andalso sub (pos + 1) <> #"Y" andalso not slavo then
                           addAlt ("N", "KN")
                         else addBoth "KN";
                         pos + 2)
                      else if matchAt (pos + 1, ["LI"]) andalso not slavo then (addAlt ("KL", "L"); pos + 2)
                      else if pos = 0 andalso (sub (pos + 1) = #"Y"
                              orelse matchAt (pos + 1, ["ES", "EP", "EB", "EL", "EY", "IB", "IL", "IN", "IE", "EI", "ER"]))
                      then (addAlt ("K", "J"); pos + 2)
                      else if (matchAt (pos + 1, ["ER"]) orelse sub (pos + 1) = #"Y")
                              andalso not (matchAt (0, ["DANGER", "RANGER", "MANGER"]))
                              andalso not (matchAt (pos - 1, ["E", "I"]))
                              andalso not (matchAt (pos - 1, ["RGY", "OGY"]))
                      then (addAlt ("K", "J"); pos + 2)
                      else if matchAt (pos + 1, ["E", "I", "Y"]) orelse matchAt (pos - 1, ["AGGI", "OGGI"]) then
                        (if matchAt (0, ["VAN ", "VON "]) orelse matchAt (0, ["SCH"]) orelse matchAt (pos + 1, ["ET"]) then
                           addBoth "K"
                         else if matchAt (pos + 1, ["IER "]) then addBoth "J"
                         else addAlt ("J", "K");
                         if sub (pos + 1) = #"G" then pos + 2 else pos + 1)
                      else
                        (addBoth "K"; if sub (pos + 1) = #"G" then pos + 2 else pos + 1)
                  | #"H" =>
                      if (pos = 0 orelse isVowelPos (pos - 1)) andalso isVowelPos (pos + 1) then
                        (addBoth "H"; pos + 2)
                      else pos + 1
                  | #"J" =>
                      if matchAt (pos, ["JOSE"]) orelse matchAt (0, ["SAN "]) then
                        (if (pos = 0 andalso sub (pos + 4) = #" ") orelse matchAt (0, ["SAN "]) then
                           addBoth "H"
                         else addAlt ("J", "H");
                         pos + 1)
                      else
                        (if pos = 0 andalso not (matchAt (pos, ["JOSE"])) then addAlt ("J", "A")
                         else if isVowelPos (pos - 1) andalso not slavo andalso (sub (pos + 1) = #"A" orelse sub (pos + 1) = #"O") then
                           addAlt ("J", "H")
                         else if pos = last then addAlt ("J", "")
                         else if not (matchAt (pos + 1, ["L", "T", "K", "S", "N", "M", "B", "Z"]))
                                 andalso not (matchAt (pos - 1, ["S", "K", "L"]))
                         then addBoth "J"
                         else ();
                         if sub (pos + 1) = #"J" then pos + 2 else pos + 1)
                  | #"K" =>
                      (addBoth "K"; if sub (pos + 1) = #"K" then pos + 2 else pos + 1)
                  | #"L" =>
                      if sub (pos + 1) = #"L" then
                        (if (pos = len - 3 andalso matchAt (pos - 1, ["ILLO", "ILLA", "ALLE"]))
                            orelse ((matchAt (last - 1, ["AS", "OS"]) orelse matchAt (last, ["A", "O"]))
                                    andalso matchAt (pos - 1, ["ALLE"]))
                         then addAlt ("L", "")
                         else addBoth "L";
                         pos + 2)
                      else (addBoth "L"; pos + 1)
                  | #"M" =>
                      (addBoth "M";
                       if (matchAt (pos - 1, ["UMB"]) andalso (pos + 1 = last orelse matchAt (pos + 2, ["ER"])))
                          orelse sub (pos + 1) = #"M"
                       then pos + 2 else pos + 1)
                  | #"N" =>
                      (addBoth "N"; if sub (pos + 1) = #"N" then pos + 2 else pos + 1)
                  | #"P" =>
                      if sub (pos + 1) = #"H" then (addBoth "F"; pos + 2)
                      else (addBoth "P"; if matchAt (pos + 1, ["P", "B"]) then pos + 2 else pos + 1)
                  | #"Q" =>
                      (addBoth "K"; if sub (pos + 1) = #"Q" then pos + 2 else pos + 1)
                  | #"R" =>
                      (if pos = last andalso not slavo andalso matchAt (pos - 2, ["IE"])
                          andalso not (matchAt (pos - 4, ["ME", "MA"]))
                       then addAlt ("", "R")
                       else addBoth "R";
                       if sub (pos + 1) = #"R" then pos + 2 else pos + 1)
                  | #"S" =>
                      if matchAt (pos - 1, ["ISL", "YSL"]) then pos + 1
                      else if pos = 0 andalso matchAt (pos, ["SUGAR"]) then (addAlt ("X", "S"); pos + 1)
                      else if matchAt (pos, ["SH"]) then
                        (if matchAt (pos + 1, ["HEIM", "HOEK", "HOLM", "HOLZ"]) then addBoth "S"
                         else addBoth "X";
                         pos + 2)
                      else if matchAt (pos, ["SIO", "SIA"]) orelse matchAt (pos, ["SIAN"]) then
                        (if not slavo then addAlt ("S", "X") else addBoth "S";
                         pos + 3)
                      else if (pos = 0 andalso matchAt (pos + 1, ["M", "N", "L", "W"]))
                              orelse sub (pos + 1) = #"Z"
                      then
                        (addAlt ("S", "X");
                         if sub (pos + 1) = #"Z" then pos + 2 else pos + 1)
                      else if matchAt (pos, ["SC"]) then
                        if sub (pos + 2) = #"H" then
                          (if matchAt (pos + 3, ["OO", "ER", "EN", "UY", "ED", "EM"]) then
                             if matchAt (pos + 3, ["ER", "EN"]) then addAlt ("X", "SK")
                             else addBoth "SK"
                           else
                             if pos = 0 andalso not (isVowelPos 3) andalso sub 3 <> #"W" then addAlt ("X", "S")
                             else addBoth "X";
                           pos + 3)
                        else if matchAt (pos + 2, ["I", "E", "Y"]) then (addBoth "S"; pos + 3)
                        else (addBoth "SK"; pos + 3)
                      else
                        (if pos = last andalso matchAt (pos - 2, ["AI", "OI"]) then addAlt ("", "S")
                         else addBoth "S";
                         if matchAt (pos + 1, ["S", "Z"]) then pos + 2 else pos + 1)
                  | #"T" =>
                      if matchAt (pos, ["TION"]) orelse matchAt (pos, ["TIA", "TCH"]) then
                        (addBoth "X"; pos + 3)
                      else if matchAt (pos, ["TH"]) orelse matchAt (pos, ["TTH"]) then
                        (if matchAt (pos + 2, ["OM", "AM"]) orelse matchAt (0, ["VAN ", "VON "]) orelse matchAt (0, ["SCH"]) then
                           addBoth "T"
                         else addAlt ("0", "T");
                         pos + 2)
                      else
                        (addBoth "T"; if matchAt (pos + 1, ["T", "D"]) then pos + 2 else pos + 1)
                  | #"V" =>
                      (addBoth "F"; if sub (pos + 1) = #"V" then pos + 2 else pos + 1)
                  | #"W" =>
                      if matchAt (pos, ["WR"]) then (addBoth "R"; pos + 2)
                      else
                        let
                          val p1 =
                            if pos = 0 andalso (isVowelPos (pos + 1) orelse matchAt (pos, ["WH"])) then
                              (if isVowelPos (pos + 1) then addAlt ("A", "F") else addBoth "A"; true)
                            else false
                        in
                          if (pos = last andalso isVowelPos (pos - 1))
                             orelse matchAt (pos - 1, ["EWSKI", "EWSKY", "OWSKI", "OWSKY"])
                             orelse matchAt (0, ["SCH"])
                          then (addAlt ("", "F"); pos + 1)
                          else if matchAt (pos, ["WICZ", "WITZ"]) then (addAlt ("TS", "FX"); pos + 4)
                          else (ignore p1; pos + 1)
                        end
                  | #"X" =>
                      (if not (pos = last andalso (matchAt (pos - 3, ["IAU", "EAU"]) orelse matchAt (pos - 2, ["AU", "OU"]))) then
                         addBoth "KS"
                       else ();
                       if matchAt (pos + 1, ["C", "X"]) then pos + 2 else pos + 1)
                  | #"Z" =>
                      if sub (pos + 1) = #"H" then (addBoth "J"; pos + 2)
                      else
                        (if matchAt (pos + 1, ["ZO", "ZI", "ZA"]) orelse (slavo andalso pos > 0 andalso sub (pos - 1) <> #"T") then
                           addAlt ("S", "TS")
                         else addBoth "S";
                         if sub (pos + 1) = #"Z" then pos + 2 else pos + 1)
                  | _ => pos + 1
              in
                loop nextPos
              end
          fun clip4 s0 = if String.size s0 > 4 then String.substring (s0, 0, 4) else s0
          val _ = loop initPos
          val p = clip4 (CharBuf.toString prim)
          val a = clip4 (CharBuf.toString sec)
        in
          if p = a then (p, "") else (p, a)
        end
    end
end
