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
      fun go i =
        if i >= n then []
        else
          case String.sub (g, i) of
            #"*" => Run :: go (i + 1)
          | #"?" => One :: go (i + 1)
          | #"[" =>
              let
                val neg =
                  i + 1 < n
                  andalso (String.sub (g, i + 1) = #"!" orelse String.sub (g, i + 1) = #"^")
              in
                case parseClass (if neg then i + 2 else i + 1) of
                  SOME (ranges, k) => Class (neg, ranges) :: go k
                | NONE => Char #"[" :: go (i + 1)
              end
          | c => Char c :: go (i + 1)
    in
      Vector.fromList (go 0)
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
end
