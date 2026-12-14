(* RFC 4180 CSV/TSV parser, streaming reader, serializer, and schema inference. *)
structure Csv :> CSV =
struct
  type config = {
    delim : char,
    quote : char,
    hasHeader : bool,
    missingTokens : string list
  }

  datatype inferred_type = TInt | TReal | TDate | TBool | TString

  type col_schema = {
    name : string,
    ty : inferred_type,
    nullable : bool
  }

  type table = {
    headers : string list,
    rows : string list list
  }

  exception CsvError of string

  val defaultConfig : config = {
    delim = #",",
    quote = #"\"",
    hasHeader = true,
    missingTokens = ["", "NA", "NULL", "NaN"]
  }

  val tsvConfig : config = {
    delim = #"\t",
    quote = #"\"",
    hasHeader = true,
    missingTokens = ["", "NA", "NULL", "NaN"]
  }

  fun typeToString (t : inferred_type) : string =
    case t of
      TInt => "int"
    | TReal => "real"
    | TDate => "date"
    | TBool => "bool"
    | TString => "string"

  (* Incremental RFC 4180 state machine fed by string chunks. *)
  datatype state =
      FieldStart
    | Unquoted
    | Quoted
    | QuoteEnd
    | AfterCR

  fun foldChunks (cfg : config) (nextChunk : unit -> string option)
                 (onRow : string list * 'a -> 'a) (init : 'a) : 'a =
    let
      val delim = #delim cfg
      val quote = #quote cfg
      val buf = CharBuf.new 64
      val curRow : string list ref = ref []
      val accRef : 'a ref = ref init
      val st : state ref = ref FieldStart
      val rowNum : int ref = ref 1

      fun finishField () =
        let
          val s = CharBuf.contents buf
        in
          CharBuf.clear buf;
          curRow := s :: !curRow
        end

      fun finishRow () =
        let
          val row = List.rev (!curRow)
        in
          curRow := [];
          rowNum := !rowNum + 1;
          accRef := onRow (row, !accRef)
        end

      fun feedChar (c : char) =
        case !st of
          AfterCR =>
            if c = #"\n" then
              (finishField (); finishRow (); st := FieldStart)
            else
              (finishField (); finishRow (); st := FieldStart; feedChar c)
        | FieldStart =>
            if c = quote then
              st := Quoted
            else if c = delim then
              (finishField (); st := FieldStart)
            else if c = #"\r" then
              st := AfterCR
            else if c = #"\n" then
              (finishField (); finishRow (); st := FieldStart)
            else
              (CharBuf.pushChar (buf, c); st := Unquoted)
        | Unquoted =>
            if c = delim then
              (finishField (); st := FieldStart)
            else if c = #"\r" then
              st := AfterCR
            else if c = #"\n" then
              (finishField (); finishRow (); st := FieldStart)
            else if c = quote then
              raise CsvError ("unexpected quote in unquoted field at row " ^ Int.toString (!rowNum))
            else
              CharBuf.pushChar (buf, c)
        | Quoted =>
            if c = quote then
              st := QuoteEnd
            else
              CharBuf.pushChar (buf, c)
        | QuoteEnd =>
            if c = quote then
              (CharBuf.pushChar (buf, quote); st := Quoted)
            else if c = delim then
              (finishField (); st := FieldStart)
            else if c = #"\r" then
              st := AfterCR
            else if c = #"\n" then
              (finishField (); finishRow (); st := FieldStart)
            else
              raise CsvError ("unexpected character after closing quote at row " ^ Int.toString (!rowNum))

      fun feedString (s : string) =
        let
          val n = String.size s
          fun go i =
            if i >= n then ()
            else (feedChar (String.sub (s, i)); go (i + 1))
        in
          go 0
        end

      fun loop () =
        case nextChunk () of
          SOME chunk => (feedString chunk; loop ())
        | NONE =>
            case !st of
              FieldStart =>
                (* Trailing newline leaves FieldStart with empty curRow and empty buf. *)
                if List.null (!curRow) andalso CharBuf.length buf = 0 then ()
                else (finishField (); finishRow ())
            | Unquoted => (finishField (); finishRow ())
            | QuoteEnd => (finishField (); finishRow ())
            | AfterCR => (finishField (); finishRow ())
            | Quoted =>
                raise CsvError ("unterminated quoted field at row " ^ Int.toString (!rowNum))
    in
      loop ();
      !accRef
    end

  fun parseString (cfg : config) (input : string) : table =
    let
      val fed = ref false
      fun nextChunk () =
        if !fed then NONE
        else (fed := true; if String.size input = 0 then NONE else SOME input)
      val revRows = foldChunks cfg nextChunk (fn (r, acc) => r :: acc) []
      val allRows = List.rev revRows
    in
      if #hasHeader cfg then
        case allRows of
          [] => {headers = [], rows = []}
        | h :: rs => {headers = h, rows = rs}
      else
        {headers = [], rows = allRows}
    end

  fun foldFile (cfg : config) (path : string) (f : string list * 'a -> 'a) (init : 'a) : string list * 'a =
    let
      val ins = TextIO.openIn path
      val headersRef : string list ref = ref []
      val sawHeader = ref (not (#hasHeader cfg))
      fun nextChunk () = TextIO.inputLine ins
      fun onRow (row, acc) =
        if not (!sawHeader) then
          (sawHeader := true; headersRef := row; acc)
        else
          f (row, acc)
      val res =
        foldChunks cfg nextChunk onRow init
        handle e => (TextIO.closeIn ins; raise e)
    in
      TextIO.closeIn ins;
      (!headersRef, res)
    end

  fun streamFile (cfg : config) (path : string) (f : string list -> unit) : string list =
    let
      val (headers, ()) = foldFile cfg path (fn (row, ()) => f row) ()
    in
      headers
    end

  fun parseFile (cfg : config) (path : string) : table =
    let
      val (headers, revRows) = foldFile cfg path (fn (r, acc) => r :: acc) []
    in
      {headers = headers, rows = List.rev revRows}
    end

  fun escapeField (cfg : config) (s : string) : string =
    let
      val delim = #delim cfg
      val quote = #quote cfg
      val n = String.size s
      fun needsQuote i =
        if i >= n then false
        else
          let
            val c = String.sub (s, i)
          in
            c = delim orelse c = quote orelse c = #"\n" orelse c = #"\r"
            orelse needsQuote (i + 1)
          end
    in
      if not (needsQuote 0) then s
      else
        let
          val b = CharBuf.new 64
          fun go i =
            if i >= n then ()
            else
              let
                val c = String.sub (s, i)
              in
                if c = quote then (CharBuf.pushChar (b, quote); CharBuf.pushChar (b, quote))
                else CharBuf.pushChar (b, c);
                go (i + 1)
              end
        in
          CharBuf.pushChar (b, quote);
          go 0;
          CharBuf.pushChar (b, quote);
          CharBuf.contents b
        end
    end

  fun writeString (cfg : config) (tbl : table) : string =
    let
      val delimStr = String.str (#delim cfg)
      val b = CharBuf.new 256
      fun writeRow row =
        let
          fun go [] = ()
            | go [x] = CharBuf.pushString (b, escapeField cfg x)
            | go (x :: rest) =
                (CharBuf.pushString (b, escapeField cfg x);
                 CharBuf.pushString (b, delimStr);
                 go rest)
        in
          go row;
          CharBuf.pushChar (b, #"\n")
        end
    in
      if #hasHeader cfg andalso not (List.null (#headers tbl)) then
        writeRow (#headers tbl)
      else ();
      List.app writeRow (#rows tbl);
      CharBuf.contents b
    end

  fun writeFile (cfg : config) (path : string) (tbl : table) : unit =
    let
      val out = TextIO.openOut path
      val text = writeString cfg tbl
    in
      (TextIO.output (out, text); TextIO.closeOut out)
      handle e => (TextIO.closeOut out; raise e)
    end

  (* ---- Schema Inference ---- *)

  fun isDigit c = c >= #"0" andalso c <= #"9"

  fun isIntToken (s : string) : bool =
    let
      val n = String.size s
    in
      if n = 0 then false
      else
        let
          val start =
            let val c0 = String.sub (s, 0)
            in if c0 = #"+" orelse c0 = #"-" orelse c0 = #"~" then 1 else 0 end
          fun allDigits i =
            if i >= n then true
            else isDigit (String.sub (s, i)) andalso allDigits (i + 1)
        in
          start < n andalso allDigits start
        end
    end

  fun isRealToken (s : string) : bool =
    let
      val n = String.size s
      fun scanSign i =
        if i < n andalso (String.sub (s, i) = #"+" orelse String.sub (s, i) = #"-" orelse String.sub (s, i) = #"~")
        then i + 1 else i
      fun scanDigits i =
        if i < n andalso isDigit (String.sub (s, i)) then scanDigits (i + 1) else i
      val i0 = scanSign 0
      val i1 = scanDigits i0
      val hasIntDigits = i1 > i0
      val (i2, hasFracDigits) =
        if i1 < n andalso String.sub (s, i1) = #"." then
          let val j = scanDigits (i1 + 1)
          in (j, j > i1 + 1) end
        else (i1, false)
      val i3 =
        if (hasIntDigits orelse hasFracDigits)
           andalso i2 < n
           andalso (String.sub (s, i2) = #"e" orelse String.sub (s, i2) = #"E")
        then
          let
            val k0 = scanSign (i2 + 1)
            val k1 = scanDigits k0
          in
            if k1 > k0 then k1 else ~1
          end
        else i2
    in
      (hasIntDigits orelse hasFracDigits) andalso i3 = n
      andalso (case Real.fromString s of SOME _ => true | NONE => false)
    end

  fun isDateToken (s : string) : bool =
    if String.size s < 8 then false
    else
      (ignore (CalendarFormat.fromIsoDate s); true)
      handle CivilDate.CalendarError _ => false

  fun isBoolToken (s : string) : bool =
    s = "true" orelse s = "false"
    orelse s = "TRUE" orelse s = "FALSE"
    orelse s = "True" orelse s = "False"

  fun inferToken (s : string) : inferred_type =
    if isIntToken s then TInt
    else if isRealToken s then TReal
    else if isDateToken s then TDate
    else if isBoolToken s then TBool
    else TString

  fun joinType (a : inferred_type, b : inferred_type) : inferred_type =
    if a = b then a
    else
      case (a, b) of
        (TInt, TReal) => TReal
      | (TReal, TInt) => TReal
      | _ => TString

  fun isMissing (cfg : config) (s : string) : bool =
    List.exists (fn tok => tok = s) (#missingTokens cfg)

  fun inferSchema (cfg : config) (tbl : table) : col_schema list =
    let
      val headers = #headers tbl
      val rows = #rows tbl
      val ncols =
        if not (List.null headers) then List.length headers
        else List.foldl (fn (r, m) => Int.max (List.length r, m)) 0 rows
      val names =
        if List.length headers = ncols then headers
        else List.tabulate (ncols, fn i =>
          if i < List.length headers then List.nth (headers, i)
          else "col_" ^ Int.toString i)
      val tyArr : inferred_type option Array.array = Array.array (ncols, NONE)
      val nullArr : bool Array.array = Array.array (ncols, false)

      fun visitRow (row : string list) =
        let
          fun go (_, []) = ()
            | go (i, v :: rest) =
                if i >= ncols then ()
                else
                  (if isMissing cfg v then
                     Array.update (nullArr, i, true)
                   else
                     let
                       val t = inferToken v
                       val t' =
                         case Array.sub (tyArr, i) of
                           NONE => t
                         | SOME prev => joinType (prev, t)
                     in
                       Array.update (tyArr, i, SOME t')
                     end;
                   go (i + 1, rest))
        in
          go (0, row);
          let
            val rlen = List.length row
            fun markShort i =
              if i >= ncols then ()
              else (Array.update (nullArr, i, true); markShort (i + 1))
          in
            if rlen < ncols then markShort rlen else ()
          end
        end
    in
      List.app visitRow rows;
      List.tabulate (ncols, fn i =>
        {name = List.nth (names, i),
         ty = case Array.sub (tyArr, i) of SOME t => t | NONE => TString,
         nullable = Array.sub (nullArr, i)})
    end
end
