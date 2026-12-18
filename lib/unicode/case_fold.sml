(* Full Unicode case folding (CaseFolding.txt C+S+F) and full case
   conversions (SpecialCasing.txt unconditional + Final_Sigma) over the
   lazy tables of lib/unicode/case_fold_data.sml. *)

(* Implements: UNICODE_CASE_FOLD *)
structure CaseFold :> UNICODE_CASE_FOLD =
struct
  structure D = UnicodeCaseFoldData

  val version = D.version

  fun isAscii s = CharVector.all (fn c => Char.ord c < 0x80) s

  fun asciiFoldByte ch =
    let val c = Char.ord ch
    in if c >= 0x41 andalso c <= 0x5A then Char.chr (c + 32) else ch end

  fun asciiUpperByte ch =
    let val c = Char.ord ch
    in if c >= 0x61 andalso c <= 0x7A then Char.chr (c - 32) else ch end

  fun isCasedAscii c =
    (c >= 0x41 andalso c <= 0x5A) orelse (c >= 0x61 andalso c <= 0x7A)

  fun isCaseIgnorableAscii c =
    c = 0x27 orelse c = 0x2E orelse c = 0x3A orelse c = 0x5E orelse c = 0x60

  (* binary search in a vector of sorted pairs (lo, hi) *)
  fun inPairs (v : int vector) c =
    let
      fun go (lo, hi) =
        if lo >= hi then false
        else
          let val m = (lo + hi) div 2
          in
            if c < Vector.sub (v, 2 * m) then go (lo, m)
            else if c > Vector.sub (v, 2 * m + 1) then go (m + 1, hi)
            else true
          end
    in
      go (0, Vector.length v div 2)
    end

  fun isCased c =
    if c < 0x80 then isCasedAscii c
    else inPairs (D.cased ()) c

  fun isCaseIgnorable c =
    if c < 0x80 then isCaseIgnorableAscii c
    else inPairs (D.caseIgnorable ()) c

  (* binary search in a vector of quadruples (lo, hi, step, d) *)
  fun lookupRun (v : int vector) c =
    let
      fun go (lo, hi) =
        if lo >= hi then c
        else
          let val m = (lo + hi) div 2
          in
            if c < Vector.sub (v, 4 * m) then go (lo, m)
            else if c > Vector.sub (v, 4 * m + 1) then go (m + 1, hi)
            else if (c - Vector.sub (v, 4 * m)) mod Vector.sub (v, 4 * m + 2) = 0 then
              c + Vector.sub (v, 4 * m + 3)
            else c
          end
    in
      go (0, Vector.length v div 4)
    end

  (* binary search in a vector of quadruples (cp, c1, c2, c3) *)
  fun lookupMulti (v : int vector) c =
    let
      fun go (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val m = (lo + hi) div 2
            val k = Vector.sub (v, 4 * m)
          in
            if c < k then go (lo, m)
            else if c > k then go (m + 1, hi)
            else
              let
                val c1 = Vector.sub (v, 4 * m + 1)
                val c2 = Vector.sub (v, 4 * m + 2)
                val c3 = Vector.sub (v, 4 * m + 3)
              in
                if c2 = 0 then SOME [c1]
                else if c3 = 0 then SOME [c1, c2]
                else SOME [c1, c2, c3]
              end
          end
    in
      go (0, Vector.length v div 4)
    end

  fun foldCodePoint c =
    if c < 0x80 then (if c >= 0x41 andalso c <= 0x5A then c + 32 else c)
    else lookupRun (D.simpleFold ()) c

  fun foldCodePointFull c =
    if c < 0x80 then [if c >= 0x41 andalso c <= 0x5A then c + 32 else c]
    else
      case lookupMulti (D.fullFold ()) c of
        SOME ms => ms
      | NONE => [lookupRun (D.simpleFold ()) c]

  fun checked c = if Utf8.isScalar c then c else raise Chr

  fun pushList ([], acc) = acc
    | pushList (x :: xs, acc) = pushList (xs, x :: acc)

  fun hasCasedAfter (cs : int vector, i, n) =
    if i >= n then false
    else
      let val x = Vector.sub (cs, i)
      in
        if isCased x then true
        else if isCaseIgnorable x then hasCasedAfter (cs, i + 1, n)
        else false
      end

  fun lowerOne (cs, i, n, seenCased, c) =
    if c < 0x80 then [if c >= 0x41 andalso c <= 0x5A then c + 32 else c]
    else if c = 0x03A3 then
      if seenCased andalso not (hasCasedAfter (cs, i + 1, n)) then [0x03C2]
      else [0x03C3]
    else
      case lookupMulti (D.specialLower ()) c of
        SOME ms => ms
      | NONE => [CodePoint.toLower c]

  fun upperOne c =
    if c < 0x80 then [if c >= 0x61 andalso c <= 0x7A then c - 32 else c]
    else
      case lookupMulti (D.specialUpper ()) c of
        SOME ms => ms
      | NONE => [CodePoint.toUpper c]

  fun titleOne c =
    if c < 0x80 then [if c >= 0x61 andalso c <= 0x7A then c - 32 else c]
    else
      case lookupMulti (D.specialTitle ()) c of
        SOME ms => ms
      | NONE => [CodePoint.toTitle c]

  fun checkAll (cs : int vector) =
    let
      val n = Vector.length cs
      fun go i = if i >= n then () else (ignore (checked (Vector.sub (cs, i))); go (i + 1))
    in
      go 0
    end

  fun foldCodes cs =
    let
      val () = checkAll cs
      val n = Vector.length cs
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else go (i + 1, pushList (foldCodePointFull (Vector.sub (cs, i)), acc))
    in
      go (0, [])
    end

  fun toUpperCodes cs =
    let
      val () = checkAll cs
      val n = Vector.length cs
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else go (i + 1, pushList (upperOne (Vector.sub (cs, i)), acc))
    in
      go (0, [])
    end

  fun toLowerCodes cs =
    let
      val () = checkAll cs
      val n = Vector.length cs
      fun go (i, seenCased, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let
            val c = Vector.sub (cs, i)
            val mapped = lowerOne (cs, i, n, seenCased, c)
            val nextSeen = isCased c orelse (seenCased andalso isCaseIgnorable c)
          in
            go (i + 1, nextSeen, pushList (mapped, acc))
          end
    in
      go (0, false, [])
    end

  fun toTitleCodes cs =
    let
      val () = checkAll cs
      val n = Vector.length cs
      fun go (i, inWord, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val c = Vector.sub (cs, i)
          in
            if isCased c then
              let
                val mapped = if inWord then lowerOne (cs, i, n, true, c) else titleOne c
              in
                go (i + 1, true, pushList (mapped, acc))
              end
            else
              go (i + 1, inWord andalso isCaseIgnorable c, c :: acc)
          end
    in
      go (0, false, [])
    end

  fun decodeString s = Vector.fromList (Utf8.explode s)
  fun encodeVector v = Utf8.implode (Vector.foldr (op ::) [] v)

  fun foldString s =
    if isAscii s then String.map asciiFoldByte s
    else encodeVector (foldCodes (decodeString s))

  fun toUpperString s =
    if isAscii s then String.map asciiUpperByte s
    else encodeVector (toUpperCodes (decodeString s))

  fun toLowerString s =
    if isAscii s then String.map asciiFoldByte s
    else encodeVector (toLowerCodes (decodeString s))

  fun toTitleString s =
    if isAscii s then
      let
        val n = String.size s
        fun go (i, inWord, acc) =
          if i >= n then String.implode (List.rev acc)
          else
            let
              val ch = String.sub (s, i)
              val c = Char.ord ch
            in
              if isCasedAscii c then
                go (i + 1, true, (if inWord then asciiFoldByte ch else asciiUpperByte ch) :: acc)
              else
                go (i + 1, inWord andalso isCaseIgnorableAscii c, ch :: acc)
            end
      in
        go (0, false, [])
      end
    else encodeVector (toTitleCodes (decodeString s))

  fun compareCI (a, b) =
    if isAscii a andalso isAscii b then
      let
        val na = String.size a
        val nb = String.size b
        val n = Int.min (na, nb)
        fun go i =
          if i >= n then Int.compare (na, nb)
          else
            case Char.compare (asciiFoldByte (String.sub (a, i)), asciiFoldByte (String.sub (b, i))) of
              EQUAL => go (i + 1)
            | ord => ord
      in
        go 0
      end
    else String.compare (foldString a, foldString b)

  fun equalCI (a, b) = compareCI (a, b) = EQUAL

  (* ---- Simple case-folding equivalence classes (CaseFolding.txt C + S) ---- *)

  fun once (build : unit -> 'a) : unit -> 'a =
    let val made = ref NONE
    in fn () => case !made of SOME v => v | NONE => let val v = build () in made := SOME v; v end end

  fun sortBy (lessEq : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            if lessEq (x, y) then x :: merge (xs, y :: ys)
            else y :: merge (x :: xs, ys)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let
              fun split ([], a, b) = (a, b)
                | split ([x], a, b) = (x :: a, b)
                | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
              val (a, b) = split (ys, [], [])
            in
              merge (sort a, sort b)
            end
    in
      sort xs
    end

  fun dedupSorted [] = []
    | dedupSorted [x] = [x]
    | dedupSorted (x :: (rest as y :: _)) = if x = y then dedupSorted rest else x :: dedupSorted rest

  val equivTable : unit -> (int * int list) vector = once (fn () =>
    let
      val runs = D.simpleFold ()
      val nRuns = Vector.length runs div 4
      fun expandRun (lo, hi, step, d, acc) =
        if lo > hi then acc
        else expandRun (lo + step, hi, step, d, (lo + d, lo) :: acc)
      fun collectRuns (i, acc) =
        if i >= nRuns then acc
        else
          let
            val lo = Vector.sub (runs, 4 * i)
            val hi = Vector.sub (runs, 4 * i + 1)
            val step = Vector.sub (runs, 4 * i + 2)
            val d = Vector.sub (runs, 4 * i + 3)
          in
            collectRuns (i + 1, expandRun (lo, hi, step, d, acc))
          end
      val pairs = sortBy (fn ((d1, s1), (d2, s2)) =>
        d1 < d2 orelse (d1 = d2 andalso s1 <= s2)) (collectRuns (0, []))
      fun group ([], acc) = List.rev acc
        | group ((dst, src) :: rest, acc) =
            let
              fun takeSame ([], ms) = ([], ms)
                | takeSame ((d, s) :: xs, ms) =
                    if d = dst then takeSame (xs, s :: ms)
                    else ((d, s) :: xs, ms)
              val (rem, ms) = takeSame (rest, [src])
              val members = dedupSorted (sortBy (op <=) (dst :: ms))
            in
              group (rem, (dst, members) :: acc)
            end
    in
      Vector.fromList (group (pairs, []))
    end)

  val allCaseMembers : unit -> (int * int) vector = once (fn () =>
    let
      val eqs = equivTable ()
      val n = Vector.length eqs
      fun collect (i, acc) =
        if i >= n then acc
        else
          let
            val (dst, ms) = Vector.sub (eqs, i)
            val acc' = List.foldl (fn (m, a) => (m, dst) :: a) acc ms
          in
            collect (i + 1, acc')
          end
    in
      Vector.fromList (sortBy (fn ((m1, _), (m2, _)) => m1 <= m2) (collect (0, [])))
    end)

  fun lookupEquivByCanon (canon : int) : int list option =
    let
      val tbl = equivTable ()
      fun go (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val m = (lo + hi) div 2
            val (k, ms) = Vector.sub (tbl, m)
          in
            if canon < k then go (lo, m)
            else if canon > k then go (m + 1, hi)
            else SOME ms
          end
    in
      go (0, Vector.length tbl)
    end

  fun equivClass (cp : int) : int list =
    if cp < 0 orelse cp > 0x10FFFF then [cp]
    else
      case lookupEquivByCanon (foldCodePoint cp) of
        SOME ms => ms
      | NONE => [cp]

  fun hasCaseVariants (cp : int) : bool =
    if cp < 0 orelse cp > 0x10FFFF then false
    else Option.isSome (lookupEquivByCanon (foldCodePoint cp))

  fun normalizeRanges (rs : (int * int) list) : (int * int) list =
    let
      val sorted = sortBy (fn ((a1, b1), (a2, b2)) =>
        a1 < a2 orelse (a1 = a2 andalso b1 <= b2)) rs
      fun merge ([], acc) = List.rev acc
        | merge ((lo, hi) :: rest, []) = merge (rest, [(lo, hi)])
        | merge ((lo, hi) :: rest, (plo, phi) :: acc) =
            if lo <= phi + 1 then merge (rest, (plo, Int.max (phi, hi)) :: acc)
            else merge (rest, (lo, hi) :: (plo, phi) :: acc)
    in
      merge (sorted, [])
    end

  fun lowerBoundMembers (tbl : (int * int) vector, target : int) : int =
    let
      fun go (lo, hi) =
        if lo >= hi then lo
        else
          let
            val m = (lo + hi) div 2
            val (k, _) = Vector.sub (tbl, m)
          in
            if k < target then go (m + 1, hi)
            else go (lo, m)
          end
    in
      go (0, Vector.length tbl)
    end

  fun expandCaseRanges (rs : (int * int) list) : (int * int) list =
    let
      val norm = normalizeRanges rs
      val members = allCaseMembers ()
      val n = Vector.length members
      fun addForRange ((lo, hi), acc) =
        let
          fun scan (i, a) =
            if i >= n then a
            else
              let val (m, canon) = Vector.sub (members, i)
              in
                if m > hi then a
                else
                  let
                    val a' =
                      case lookupEquivByCanon canon of
                        SOME ms => List.foldl (fn (c, x) => (c, c) :: x) a ms
                      | NONE => a
                  in
                    scan (i + 1, a')
                  end
              end
        in
          scan (lowerBoundMembers (members, lo), acc)
        end
      val extra = List.foldl addForRange norm norm
    in
      normalizeRanges extra
    end
end
