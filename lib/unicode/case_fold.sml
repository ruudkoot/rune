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
end
