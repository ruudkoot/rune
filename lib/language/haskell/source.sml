(* Implements: HS_SOURCE *)
structure HsSource :> HS_SOURCE =
struct
  type span = {file : string, start : int, stop : int}

  val noSpan : span = {file = "", start = 0, stop = 0}

  fun join (a : span, b : span) : span =
    {file = #file a, start = Int.min (#start a, #start b), stop = Int.max (#stop a, #stop b)}

  (* precomputed line starts via LineTable, and each line's number where a
     preprocessor moved lines (none where it did not: line k is line k + 1) *)
  type text = {file : string, bytes : string, table : LineTable.t, numbers : int vector}

  fun preprocessed {file, bytes, lines = numbers} : text =
    {file = file, bytes = bytes, table = LineTable.build bytes, numbers = numbers}

  fun text {file, bytes} = preprocessed {file = file, bytes = bytes, lines = Vector.fromList []}

  fun file (t : text) = #file t
  fun bytes (t : text) = #bytes t

  fun position ({table, numbers, ...} : text, offset) =
    let
      val (line, column) = LineTable.utf8Col (table, offset)
      val n = Vector.length numbers
    in
      {line = if n = 0 then line else Vector.sub (numbers, Int.min (line - 1, n - 1)),
       column = column}
    end

  exception Error of span * string

  fun message (t : text, {start, ...} : span, msg) =
    let val {line, column} = position (t, start)
    in
      String.concat [LineTable.escapeFileName (#file t), ":", Int.toString line, ":", Int.toString column, ": error: ", msg]
    end
end
