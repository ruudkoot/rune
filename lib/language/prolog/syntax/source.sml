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

  type text = {file : string, bytes : string, table : LineTable.t}

  fun text {file, bytes} : text =
    {file = file, bytes = bytes, table = LineTable.build bytes}

  fun file (t : text) = #file t
  fun bytes (t : text) = #bytes t

  fun position ({table, ...} : text, offset) =
    let val (line, column) = LineTable.utf8Col (table, offset) in
      {line = line, column = column}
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
