(* Canonical cross-variant table snapshots, deterministic canonical sorting,
   ULP/relative float tolerances, JSON/text dump, and parity assertions. *)
structure ParityHarness =
struct
  datatype cell =
      CNull
    | CInt of IntInf.int
    | CReal of real
    | CBool of bool
    | CStr of string
    | CDate of int

  type table = {
    variant : string,
    workload : string,
    ordered : bool,
    columns : (string * string) list,
    rows : cell list list
  }

  type tol = {
    relTol : real,
    absTol : real
  }

  val defaultTol : tol = {
    relTol = 1.0E~9,
    absTol = 1.0E~12
  }

  exception ParityMismatch of string

  fun cellTag (c : cell) : int =
    case c of
      CNull => 0
    | CBool _ => 1
    | CInt _ => 2
    | CReal _ => 3
    | CDate _ => 4
    | CStr _ => 5

  fun compareCell (a : cell, b : cell) : order =
    case Int.compare (cellTag a, cellTag b) of
      EQUAL =>
        (case (a, b) of
           (CNull, CNull) => EQUAL
         | (CBool x, CBool y) => #compare OrdHash.bool (x, y)
         | (CInt x, CInt y) => IntInf.compare (x, y)
         | (CReal x, CReal y) => #compare OrdHash.realTotal (x, y)
         | (CDate x, CDate y) => Int.compare (x, y)
         | (CStr x, CStr y) => String.compare (x, y)
         | _ => EQUAL)
    | ord => ord

  fun compareRow (r1 : cell list, r2 : cell list) : order =
    case (r1, r2) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xs, y :: ys) =>
        case compareCell (x, y) of
          EQUAL => compareRow (xs, ys)
        | ord => ord

  fun canonicalize (t : table) : table =
    if #ordered t then t
    else
      {variant = #variant t,
       workload = #workload t,
       ordered = false,
       columns = #columns t,
       rows = ListSort.sort compareRow (#rows t)}

  fun realEqualWithTol ({relTol, absTol} : tol) (x : real, y : real) : bool =
    if Real.isNan x andalso Real.isNan y then true
    else if Real.isNan x orelse Real.isNan y then false
    else if not (Real.isFinite x) orelse not (Real.isFinite y) then
      #compare OrdHash.realTotal (x, y) = EQUAL
    else
      let
        val diff = Real.abs (x - y)
        val scale = Real.max (Real.abs x, Real.abs y)
      in
        diff <= Real.max (absTol, relTol * scale)
      end

  fun cellEqualWithTol (t : tol) (a : cell, b : cell) : bool =
    case (a, b) of
      (CNull, CNull) => true
    | (CBool x, CBool y) => x = y
    | (CInt x, CInt y) => x = y
    | (CReal x, CReal y) => realEqualWithTol t (x, y)
    | (CInt x, CReal y) => realEqualWithTol t (Real.fromLargeInt x, y)
    | (CReal x, CInt y) => realEqualWithTol t (x, Real.fromLargeInt y)
    | (CDate x, CDate y) => x = y
    | (CStr x, CStr y) => x = y
    | _ => false

  fun showCell (c : cell) : string =
    case c of
      CNull => "NULL"
    | CBool b => Bool.toString b
    | CInt n => IntInf.toString n
    | CReal r => #show OrdHash.realTotal r
    | CDate rd => CalendarFormat.toIsoDate (CivilDate.fromRataDie rd)
    | CStr s => "\"" ^ String.toString s ^ "\""

  fun compareTables (t : tol) (rawA : table, rawB : table) : {equal : bool, diff : string option} =
    let
      val a = canonicalize rawA
      val b = canonicalize rawB
      val colNamesA = List.map #1 (#columns a)
      val colNamesB = List.map #1 (#columns b)
    in
      if colNamesA <> colNamesB then
        {equal = false,
         diff = SOME ("column mismatch between " ^ #variant a ^ " and " ^ #variant b
                      ^ ": [" ^ String.concatWith ", " colNamesA ^ "] vs ["
                      ^ String.concatWith ", " colNamesB ^ "]")}
      else if List.length (#rows a) <> List.length (#rows b) then
        {equal = false,
         diff = SOME ("row count mismatch between " ^ #variant a ^ " ("
                      ^ Int.toString (List.length (#rows a)) ^ ") and " ^ #variant b
                      ^ " (" ^ Int.toString (List.length (#rows b)) ^ ")")}
      else
        let
          fun checkRows (_, [], []) = NONE
            | checkRows (ri, r1 :: rs1, r2 :: rs2) =
                if List.length r1 <> List.length r2 then
                  SOME ("row " ^ Int.toString ri ^ " arity mismatch")
                else
                  let
                    fun checkCols (_, [], []) = NONE
                      | checkCols (ci, c1 :: cs1, c2 :: cs2) =
                          if cellEqualWithTol t (c1, c2) then checkCols (ci + 1, cs1, cs2)
                          else
                            SOME ("row " ^ Int.toString ri ^ ", col " ^ Int.toString ci
                                  ^ " (" ^ List.nth (colNamesA, ci) ^ "): "
                                  ^ #variant a ^ "=" ^ showCell c1 ^ " vs "
                                  ^ #variant b ^ "=" ^ showCell c2)
                      | checkCols _ = SOME "arity mismatch"
                  in
                    case checkCols (0, r1, r2) of
                      NONE => checkRows (ri + 1, rs1, rs2)
                    | err => err
                  end
            | checkRows _ = SOME "row count mismatch"
        in
          case checkRows (0, #rows a, #rows b) of
            NONE => {equal = true, diff = NONE}
          | SOME msg => {equal = false, diff = SOME msg}
        end
    end

  fun assertParity (t : tol) (tables : table list) : unit =
    case tables of
      [] => ()
    | [_] => ()
    | base :: rest =>
        List.app (fn other =>
          case compareTables t (base, other) of
            {equal = true, ...} => ()
          | {equal = false, diff = SOME msg} =>
              raise ParityMismatch ("[" ^ #workload base ^ "] " ^ msg)
          | {equal = false, diff = NONE} =>
              raise ParityMismatch ("[" ^ #workload base ^ "] parity mismatch")) rest

  fun realToJsonNumber (r : real) : string =
    let
      val v = if Real.== (r, 0.0) then 0.0 else r
      val raw = Real.toString v
    in
      String.map (fn #"~" => #"-" | c => c) raw
    end

  fun cellToJson (c : cell) : Json.value =
    case c of
      CNull => Json.Null
    | CBool b => Json.Bool b
    | CInt n => Json.intInf n
    | CReal r =>
        if Real.isNan r then Json.Object [("special", Json.String "NaN")]
        else if not (Real.isFinite r) then
          Json.Object [("special", Json.String (if r > 0.0 then "Inf" else "-Inf"))]
        else Json.Number (realToJsonNumber r)
    | CDate rd => Json.Object [("date", Json.String (CalendarFormat.toIsoDate (CivilDate.fromRataDie rd)))]
    | CStr s => Json.String s

  fun cellFromJson (tyHint : string) (v : Json.value) : cell =
    case v of
      Json.Null => CNull
    | Json.Bool b => CBool b
    | Json.String s =>
        if tyHint = "date" then CDate (CivilDate.toRataDie (CalendarFormat.fromIsoDate s))
        else CStr s
    | Json.Number s =>
        (case Json.toIntInf v of
           SOME n => if tyHint = "real" then CReal (Real.fromLargeInt n) else CInt n
         | NONE =>
             case Real.fromString s of
               SOME r => CReal r
             | NONE => raise Fail ("ParityHarness: invalid JSON number " ^ s))
    | Json.Object _ =>
        (case Json.member ("special", v) of
           SOME (Json.String "NaN") => CReal (0.0 / 0.0)
         | SOME (Json.String "Inf") => CReal (1.0 / 0.0)
         | SOME (Json.String "-Inf") => CReal (~1.0 / 0.0)
         | _ =>
             case Json.member ("date", v) of
               SOME (Json.String iso) => CDate (CivilDate.toRataDie (CalendarFormat.fromIsoDate iso))
             | _ => raise Fail "ParityHarness: unsupported JSON object cell")
    | Json.Array _ => raise Fail "ParityHarness: unexpected JSON array cell"

  fun toJson (t : table) : Json.value =
    let
      val c = canonicalize t
    in
      Json.Object [
        ("variant", Json.String (#variant c)),
        ("workload", Json.String (#workload c)),
        ("ordered", Json.Bool (#ordered c)),
        ("columns", Json.Array (List.map (fn (n, ty) => Json.Array [Json.String n, Json.String ty]) (#columns c))),
        ("rows", Json.Array (List.map (fn r => Json.Array (List.map cellToJson r)) (#rows c)))
      ]
    end

  fun toJsonString (t : table) : string =
    Json.encode (toJson t)

  fun fromJson (v : Json.value) : table =
    let
      fun getStr k =
        case Json.member (k, v) of
          SOME (Json.String s) => s
        | _ => ""
      val ordered =
        case Json.member ("ordered", v) of
          SOME (Json.Bool b) => b
        | _ => false
      val cols =
        case Json.member ("columns", v) of
          SOME (Json.Array xs) =>
            List.map (fn Json.Array [Json.String n, Json.String ty] => (n, ty)
                       | _ => raise Fail "ParityHarness: invalid column") xs
        | _ => raise Fail "ParityHarness: missing columns"
      val colTypes = List.map #2 cols
      val rows =
        case Json.member ("rows", v) of
          SOME (Json.Array rs) =>
            List.map (fn Json.Array cs => ListPair.map (fn (ty, c) => cellFromJson ty c) (colTypes, cs)
                       | _ => raise Fail "ParityHarness: invalid row") rs
        | _ => raise Fail "ParityHarness: missing rows"
    in
      {variant = getStr "variant",
       workload = getStr "workload",
       ordered = ordered,
       columns = cols,
       rows = rows}
    end

  fun toTableFmtInput (t : table) : TableFmt.input =
    let
      val c = canonicalize t
      fun cellOpt CNull = NONE
        | cellOpt x = SOME (showCell x)
    in
      {title = SOME (#variant c ^ " / " ^ #workload c),
       columns = List.map (fn (n, ty) =>
         {name = n, ty = ty, align = TableFmt.alignForType ty}) (#columns c),
       fds = [],
       keySummary = NONE,
       nrows = SOME (List.length (#rows c)),
       rows = List.map (List.map cellOpt) (#rows c)}
    end

  fun toText (t : table) : string =
    TableFmt.formatString TableFmt.asciiConfig (toTableFmtInput t)
end
