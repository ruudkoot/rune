(* Implements: HS_CPP *)
structure HsCpp : HS_CPP =
struct
  fun skip p s i = if i < size s andalso p (String.sub (s, i)) then skip p s (i + 1) else i
  fun white c = Char.isSpace c
  fun start c = Char.isAlpha c orelse c = #"_" orelse ord c >= 128
  fun continues c = Char.isAlphaNum c orelse c = #"_" orelse c = #"'" orelse ord c >= 128
  fun symbol c = Char.contains "!#$%&*+./<=>?@\\^|-~:" c

  fun reader () =
    let
      (* the depth of the nested comment a line starts in, and whether it
         starts in a string's gap *)
      val depth = ref 0
      val gap = ref false
      fun pieces s =
        let
          val n = size s
          fun at i = String.sub (s, i)
          fun starts (w, i) = i + size w <= n andalso String.substring (s, i, size w) = w
          fun text (i, j) = Cpp.Text (String.substring (s, i, j - i))
          (* a nested comment from i at depth d: where it ends, or the line's
             end with the depth left *)
          fun comment (i, d) =
            if i >= n then (depth := d; n)
            else if starts ("{-", i) then comment (i + 2, d + 1)
            else if starts ("-}", i) then (if d = 1 then (depth := 0; i + 2) else comment (i + 2, d - 1))
            else comment (i + 1, d)
          (* a string from i, inside it: where it ends, after its closing
             quote, or the line's end, a gap left open *)
          fun string i =
            if i >= n then n
            else if at i = #"\"" then i + 1
            else if at i = #"\\" then
              if i + 1 < n andalso white (at (i + 1)) then gapFrom (i + 1)
              else if i + 1 >= n then (gap := true; n)
              else string (i + 2)
            else string (i + 1)
          and gapFrom i =
            let val j = skip white s i
            in if j >= n then (gap := true; n)
               else if at j = #"\\" then string (j + 1)
               else j end
          (* a character literal from i, its closing quote's next, as
             Haskell's lexer would read one *)
          fun char i =
            if i > 0 andalso continues (at (i - 1)) then NONE
            else if i + 2 < n andalso at (i + 1) <> #"\\" andalso at (i + 2) = #"'" then SOME (i + 3)
            else if i + 1 < n andalso at (i + 1) = #"\\" then
              let fun go j = if j < n andalso j - i <= 12 andalso at j <> #"'" then go (j + 1) else j
                  val j = go (i + 3)
              in if j < n andalso at j = #"'" then SOME (j + 1) else NONE end
            else NONE
          fun code (i, from, acc) =
            let fun flush () = if i > from then Cpp.Code (String.substring (s, from, i - from)) :: acc else acc
            in
              if i >= n then rev (flush ())
              else if starts ("{-#", i) then code (i + 3, from, acc)
              else if starts ("{-", i) then let val j = comment (i + 2, 1) in code (j, j, text (i, j) :: flush ()) end
              else if at i = #"\"" then let val j = string (i + 1) in code (j, j, text (i, j) :: flush ()) end
              else if at i = #"'" then
                (case char i of
                   SOME j => code (j, j, text (i, j) :: flush ())
                 | NONE => code (i + 1, from, acc))
              else if symbol (at i) andalso (i = 0 orelse not (symbol (at (i - 1)))) then
                let val j = skip symbol s i
                in if j - i >= 2 andalso CharVector.all (fn c => c = #"-") (String.substring (s, i, j - i))
                   then rev (text (i, n) :: flush ())
                   else code (j, from, acc) end
              else if start (at i) then code (skip continues s i, from, acc)
              else code (i + 1, from, acc)
            end
        in
          if !gap then
            (gap := false;
             let val j = gapFrom 0
             in if j >= n then [text (0, n)] else text (0, j) :: code (j, j, []) end)
          else if !depth > 0 then
            let val j = comment (0, !depth)
            in if j >= n then [text (0, n)] else text (0, j) :: code (j, j, []) end
          else code (0, 0, [])
        end
    in {pieces = pieces, start = start, continues = continues} end

  fun run {file, text, predefined, resolve} =
    Cpp.run {source = {file = file, text = text}, predefined = predefined, reader = reader, resolve = resolve,
             call = fn (name, _) => if String.isPrefix "MIN_VERSION_" name then SOME 0 else NONE,
             width = 64, maxDepth = 32, maxExpansions = 100000}

  (* where line `line` of `s` starts, from 1 (`size s` past its last) *)
  fun lineStart (s, line) =
    let fun go (i, l) = if l >= line orelse i >= size s then i
                        else go (i + 1, if String.sub (s, i) = #"\n" then l + 1 else l)
    in go (0, 1) end

  fun program {file, bytes, root} =
    let
      val source = if HsLiterate.isLiterate file then HsLiterate.unlitWith HsLiterate.Kept (file, bytes) else bytes
      fun place ({file = f, line, column} : Cpp.location) =
        if f = file then (Int.min (lineStart (source, line) + column - 1, size source), "")
        else (0, ", in " ^ f ^ ":" ^ Int.toString line ^ ":" ^ Int.toString column ^ ", a file the module includes")
      val {text, lines, warnings, ...} =
        run {file = file, text = source, predefined = [], resolve = Cpp.confined root}
        handle Cpp.Error (loc, msg) =>
          let val (at, where') = place loc
          in raise HsSource.Error ({file = file, start = at, stop = at}, msg ^ where') end
      (* each line's number in the file: an included line the line before's *)
      val numbers =
        let
          val n = Vector.length lines
          val out = Array.array (n, 1)
          fun go (k, prev) =
            if k >= n then ()
            else
              let val {file = f, line, ...} = Vector.sub (lines, k)
                  val v = if f = file then line else prev
              in Array.update (out, k, v); go (k + 1, v) end
        in go (0, 1); Array.vector out end
      (* a #warning at its line of the text *)
      fun warning (loc as {file = f, line, ...} : Cpp.location, msg) =
        let
          val k = getOpt (Option.map #1 (Vector.findi (fn (_, l) => l = loc) lines), 0)
          val also = if f = file then "" else ", in " ^ f ^ ":" ^ Int.toString line
        in {at = lineStart (text, k + 1), msg = "#warning " ^ msg ^ also} end
    in
      {text = HsSource.preprocessed {file = file, bytes = text, lines = numbers}, warnings = List.map warning warnings}
    end
end
