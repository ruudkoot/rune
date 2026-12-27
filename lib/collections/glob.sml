(* Linear-time O(n * m) worst-case glob pattern matching supporting `*`, `?`,
   and `[...]` / `[!...]` / `[^...]` character classes.

   Implements: GLOB *)
structure Glob :> GLOB =
struct
  datatype part =
      Char of char
    | One
    | Run
    | Class of bool * (char * char) list

  fun compile (g : string) : part vector =
    let
      val n = String.size g
      fun findLastClose (k, minIdx) =
        if k < minIdx then ~1
        else if String.sub (g, k) = #"]" then k
        else findLastClose (k - 1, minIdx)
      fun parseClass i =
        let
          fun go (k, acc) =
            if k >= n then NONE
            else if String.sub (g, k) = #"]" andalso k > i then SOME (List.rev acc, k + 1)
            else if k + 2 < n andalso String.sub (g, k + 1) = #"-" andalso String.sub (g, k + 2) <> #"]" then
              go (k + 3, (String.sub (g, k), String.sub (g, k + 2)) :: acc)
            else
              go (k + 1, (String.sub (g, k), String.sub (g, k)) :: acc)
        in
          go (i, [])
        end
      fun go (i, lastClose, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          case String.sub (g, i) of
            #"*" =>
              (case acc of
                 Run :: _ => go (i + 1, lastClose, acc)
               | _ => go (i + 1, lastClose, Run :: acc))
          | #"?" => go (i + 1, lastClose, One :: acc)
          | #"[" =>
              let
                val lc = if lastClose = ~2 then findLastClose (n - 1, i + 2) else lastClose
                val neg =
                  i + 1 < n
                  andalso (String.sub (g, i + 1) = #"!" orelse String.sub (g, i + 1) = #"^")
                val start = if neg then i + 2 else i + 1
              in
                if start < lc then
                  (case parseClass start of
                     SOME (ranges, k) => go (k, lc, Class (neg, ranges) :: acc)
                   | NONE => go (i + 1, lc, Char #"[" :: acc))
                else
                  go (i + 1, lc, Char #"[" :: acc)
              end
          | c => go (i + 1, lastClose, Char c :: acc)
    in
      go (0, ~2, [])
    end

  fun asciiLower (c : char) : char =
    if c >= #"A" andalso c <= #"Z" then
      Char.chr (Char.ord c + 32)
    else c

  fun flipAsciiCase (c : char) : char =
    if c >= #"A" andalso c <= #"Z" then
      Char.chr (Char.ord c + 32)
    else if c >= #"a" andalso c <= #"z" then
      Char.chr (Char.ord c - 32)
    else c

  fun matchParts (ps : part vector, s : string, caseInsensitive : bool) : bool =
    let
      val n = Vector.length ps
      val m = String.size s
      fun inRange x (a, b) =
        if caseInsensitive then
          let
            val x' = flipAsciiCase x
          in
            (a <= x andalso x <= b) orelse (a <= x' andalso x' <= b)
          end
        else
          a <= x andalso x <= b
      fun one (Char c, x) =
            if caseInsensitive then asciiLower c = asciiLower x else c = x
        | one (One, _) = true
        | one (Class (neg, ranges), x) =
            neg <> List.exists (inRange x) ranges
        | one (Run, _) = false
      fun allRuns k =
        k = n orelse (Vector.sub (ps, k) = Run andalso allRuns (k + 1))
      fun go (i, j, star) =
        if j = m then
          allRuns i
        else if i < n andalso one (Vector.sub (ps, i), String.sub (s, j)) then
          go (i + 1, j + 1, star)
        else if i < n andalso Vector.sub (ps, i) = Run then
          go (i + 1, j, SOME (i + 1, j))
        else
          case star of
            SOME (si, sj) => go (si, sj + 1, SOME (si, sj + 1))
          | NONE => false
    in
      go (0, 0, NONE)
    end

  fun matches (pattern, text) =
    matchParts (compile pattern, text, false)

  fun matchesCaseInsensitive (pattern, text) =
    matchParts (compile pattern, text, true)

  (* ---- UTF-8 codepoint glob matching (0-dep Table 3-7 UTF-8 decoder) ---- *)

  datatype cp_part =
      CpChar of int
    | CpOne
    | CpRun
    | CpClass of bool * (int * int) list

  type compiled_utf8 = cp_part vector

  fun isAsciiStr (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else if Char.ord (String.sub (s, i)) >= 128 then false
        else lp (i + 1)
    in
      lp 0
    end

  fun utf8Shape b =
    if b < 0x80 then SOME (0, 0, 0, b)
    else if b >= 0xC2 andalso b <= 0xDF then SOME (1, 0x80, 0xBF, b - 0xC0)
    else if b = 0xE0 then SOME (2, 0xA0, 0xBF, 0)
    else if b = 0xED then SOME (2, 0x80, 0x9F, 0xD)
    else if b >= 0xE1 andalso b <= 0xEF then SOME (2, 0x80, 0xBF, b - 0xE0)
    else if b = 0xF0 then SOME (3, 0x90, 0xBF, 0)
    else if b >= 0xF1 andalso b <= 0xF3 then SOME (3, 0x80, 0xBF, b - 0xF0)
    else if b = 0xF4 then SOME (3, 0x80, 0x8F, 4)
    else NONE

  fun decodeUtf8 (s : string) : int vector =
    let
      val n = String.size s
      fun at j = Char.ord (String.sub (s, j))
      fun step i =
        case utf8Shape (at i) of
          NONE => (0xFFFD, 1)
        | SOME (0, _, _, c) => (c, 1)
        | SOME (k, lo, hi, lead) =>
            let
              fun go (j, cp) =
                if j = k then (cp, k + 1)
                else if i + 1 + j >= n then (0xFFFD, 1 + j)
                else
                  let
                    val b = at (i + 1 + j)
                    val (l, h) = if j = 0 then (lo, hi) else (0x80, 0xBF)
                  in
                    if b < l orelse b > h then (0xFFFD, 1 + j)
                    else go (j + 1, cp * 64 + (b - 0x80))
                  end
            in
              go (0, lead)
            end
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else let val (cp, k) = step i in collect (i + k, cp :: acc) end
    in
      collect (0, [])
    end

  fun compileUtf8 (pattern : string) : compiled_utf8 =
    let
      val g = decodeUtf8 pattern
      val n = Vector.length g
      fun findLastClose (k, minIdx) =
        if k < minIdx then ~1
        else if Vector.sub (g, k) = 93 then k
        else findLastClose (k - 1, minIdx)
      fun parseClass i =
        let
          fun go (k, acc) =
            if k >= n then NONE
            else if Vector.sub (g, k) = 93 andalso k > i then SOME (List.rev acc, k + 1)
            else if k + 2 < n andalso Vector.sub (g, k + 1) = 45 andalso Vector.sub (g, k + 2) <> 93 then
              go (k + 3, (Vector.sub (g, k), Vector.sub (g, k + 2)) :: acc)
            else
              go (k + 1, (Vector.sub (g, k), Vector.sub (g, k)) :: acc)
        in
          go (i, [])
        end
      fun go (i, lastClose, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          case Vector.sub (g, i) of
            42 =>
              (case acc of
                 CpRun :: _ => go (i + 1, lastClose, acc)
               | _ => go (i + 1, lastClose, CpRun :: acc))
          | 63 => go (i + 1, lastClose, CpOne :: acc)
          | 91 =>
              let
                val lc = if lastClose = ~2 then findLastClose (n - 1, i + 2) else lastClose
                val neg =
                  i + 1 < n
                  andalso (Vector.sub (g, i + 1) = 33 orelse Vector.sub (g, i + 1) = 94)
                val start = if neg then i + 2 else i + 1
              in
                if start < lc then
                  (case parseClass start of
                     SOME (ranges, k) => go (k, lc, CpClass (neg, ranges) :: acc)
                   | NONE => go (i + 1, lc, CpChar 91 :: acc))
                else
                  go (i + 1, lc, CpChar 91 :: acc)
              end
          | c => go (i + 1, lastClose, CpChar c :: acc)
    in
      go (0, ~2, [])
    end

  fun matchCpSeq (ps : compiled_utf8, m : int, getCp : int -> int) : bool =
    let
      val n = Vector.length ps
      fun inRange x (a, b) = a <= x andalso x <= b
      fun one (CpChar c, x) = c = x
        | one (CpOne, _) = true
        | one (CpClass (neg, ranges), x) = neg <> List.exists (inRange x) ranges
        | one (CpRun, _) = false
      fun allRuns k =
        k = n orelse (case Vector.sub (ps, k) of CpRun => allRuns (k + 1) | _ => false)
      fun isRunAt k =
        case Vector.sub (ps, k) of CpRun => true | _ => false
      fun go (i, j, star) =
        if j = m then
          allRuns i
        else if i < n andalso one (Vector.sub (ps, i), getCp j) then
          go (i + 1, j + 1, star)
        else if i < n andalso isRunAt i then
          go (i + 1, j, SOME (i + 1, j))
        else
          case star of
            SOME (si, sj) => go (si, sj + 1, SOME (si, sj + 1))
          | NONE => false
    in
      go (0, 0, NONE)
    end

  fun matchesCompiledUtf8 (ps : compiled_utf8, text : string) : bool =
    if isAsciiStr text then
      matchCpSeq (ps, String.size text, fn j => Char.ord (String.sub (text, j)))
    else
      let val cps = decodeUtf8 text
      in matchCpSeq (ps, Vector.length cps, fn j => Vector.sub (cps, j)) end

  fun matchesUtf8 (pattern, text) =
    if isAsciiStr pattern andalso isAsciiStr text then
      matches (pattern, text)
    else
      matchesCompiledUtf8 (compileUtf8 pattern, text)
end
