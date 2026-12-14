(* Implements: PL_SOURCE *)
structure PlSource :> PL_SOURCE =
struct
  type span = {file : string, start : int, stop : int, line : int, column : int}

  val noSpan : span = {file = "", start = 0, stop = 0, line = 0, column = 0}

  fun isNoSpan ({file, start, stop, line, column} : span) =
    file = "" andalso start = 0 andalso stop = 0 andalso line = 0 andalso column = 0

  fun make (sp : span) : span = sp

  fun join (a : span, b : span) : span =
    if isNoSpan a then b
    else if isNoSpan b then a
    else if #start a <= #start b then
      {file = #file a, start = #start a, stop = Int.max (#stop a, #stop b),
       line = #line a, column = #column a}
    else
      {file = #file b, start = #start b, stop = Int.max (#stop a, #stop b),
       line = #line b, column = #column b}

  type text = {file : string, bytes : string, lines : int vector}

  fun text {file, bytes} : text =
    let
      val n = String.size bytes
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val c = String.sub (bytes, i) in
            if c = #"\n" then go (i + 1, (i + 1) :: acc)
            else if c = #"\r" then
              if i + 1 < n andalso String.sub (bytes, i + 1) = #"\n" then
                go (i + 2, (i + 2) :: acc)
              else
                go (i + 1, (i + 1) :: acc)
            else go (i + 1, acc)
          end
    in
      {file = file, bytes = bytes, lines = go (0, [0])}
    end

  fun file (t : text) = #file t
  fun bytes (t : text) = #bytes t

  fun characters (s, from, to) =
    let
      fun go (i, k) =
        if i >= to then k
        else if Char.ord (String.sub (s, i)) < 128 then go (i + 1, k + 1)
        else
          case Utf8.decode (s, i) of
            SOME (_, w) => go (i + w, k + 1)
          | NONE => go (i + 1, k + 1)
    in
      go (from, 0)
    end

  fun position ({bytes, lines, ...} : text, offset) =
    let
      val offset = Int.max (0, Int.min (offset, String.size bytes))
      fun search (lo, hi) =
        if lo >= hi then lo
        else
          let val mid = (lo + hi + 1) div 2 in
            if Vector.sub (lines, mid) <= offset then search (mid, hi)
            else search (lo, mid - 1)
          end
      val line = search (0, Vector.length lines - 1)
    in
      {line = line + 1, column = characters (bytes, Vector.sub (lines, line), offset) + 1}
    end

  fun spanOf (t : text, start, stop) : span =
    let val {line, column} = position (t, start) in
      {file = #file t, start = start, stop = stop, line = line, column = column}
    end

  fun hex c = "\\u{" ^ Int.fmt StringCvt.HEX c ^ "}"

  fun escapeName name =
    String.translate
      (fn c => if Char.ord c < 32 orelse Char.ord c = 127 then hex (Char.ord c) else String.str c)
      name

  fun formatSpan ({file, line, column, ...} : span) =
    String.concat [escapeName file, ":", Int.toString line, ":", Int.toString column]

  exception SyntaxError of {span : span, kind : string, message : string}

  fun formatError {span, kind, message} =
    String.concat [formatSpan span, ": syntax_error(", kind, "): ", message]
end
