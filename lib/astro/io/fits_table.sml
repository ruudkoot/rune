(* Typed columnar FITS `TABLE` (ASCII) and `BINTABLE` (binary, including `P`/`Q`
   32-bit/64-bit variable-length heap arrays and `TDIMn` multidimensional cells)
   container with `TSCALn`/`TZEROn`/`TNULLn` metadata and `Pretty` formatting.

   Implements: FITS_TABLE *)
structure FitsTable :> FITS_TABLE =
struct
  datatype col_type =
      ColLogical
    | ColBit
    | ColByte
    | ColInt16
    | ColInt32
    | ColInt64
    | ColAscii
    | ColFloat32
    | ColFloat64
    | ColComplex32
    | ColComplex64

  datatype repeat =
      Fixed of int
    | VarArray32 of int
    | VarArray64 of int

  type column_spec = {
    name : string,
    colType : col_type,
    repeat : repeat,
    tdim : int list option,
    unit : string option,
    tscale : real option,
    tzero : real option,
    tnull : Int64.int option,
    tdisp : string option,
    comment : string option
  }

  datatype cell =
      NullCell
    | LogicalCell of bool vector
    | BitCell of bool vector
    | ByteCell of Word8Vector.vector
    | Int16Cell of int vector
    | Int32Cell of Int32.int vector
    | Int64Cell of Int64.int vector
    | AsciiCell of string
    | Float32Cell of real vector
    | Float64Cell of real vector
    | Complex32Cell of Complex.t vector
    | Complex64Cell of Complex.t vector

  type column = {
    spec : column_spec,
    cells : cell vector
  }

  type t = {
    nrows : int,
    cols : column vector,
    byName : int StringMap.map
  }

  fun fail (code, ctx, msg) =
    raise AstroError.Error {
      code = code,
      context = ctx,
      message = msg
    }

  fun trimTrailingSpaces s =
    let
      val n = String.size s
      fun findEnd i =
        if i <= 0 then 0
        else if String.sub (s, i - 1) = #" " then findEnd (i - 1)
        else i
      val e = findEnd n
    in
      if e = n then s else String.substring (s, 0, e)
    end

  fun trimAscii s =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun findStart i =
        if i >= n then n
        else if isWs (String.sub (s, i)) then findStart (i + 1)
        else i
      val st = findStart 0
      fun findEnd i =
        if i <= st then st
        else if isWs (String.sub (s, i - 1)) then findEnd (i - 1)
        else i
      val en = findEnd n
    in
      String.substring (s, st, en - st)
    end

  fun normColName name =
    String.map Char.toUpper (trimTrailingSpaces name)

  fun validateSpec (ctx, spec : column_spec) =
    let
      val () =
        case #repeat spec of
          Fixed r =>
            if r < 0 then fail (AstroError.InvalidArgument, ctx, "Fixed repeat count must be >= 0") else ()
        | VarArray32 m =>
            if m < 0 then fail (AstroError.InvalidArgument, ctx, "VarArray32 maxLen must be >= 0") else ()
        | VarArray64 m =>
            if m < 0 then fail (AstroError.InvalidArgument, ctx, "VarArray64 maxLen must be >= 0") else ()
      val () =
        case #tdim spec of
          NONE => ()
        | SOME dims =>
            if List.exists (fn d => d <= 0) dims then
              fail (AstroError.InvalidArgument, ctx, "TDIM dimensions must be positive")
            else ()
      val () =
        case #tscale spec of
          SOME s =>
            if not (Real.isFinite s) then
              fail (AstroError.InvalidArgument, ctx, "tscale must be finite")
            else ()
        | NONE => ()
      val () =
        case #tzero spec of
          SOME z =>
            if not (Real.isFinite z) then
              fail (AstroError.InvalidArgument, ctx, "tzero must be finite")
            else ()
        | NONE => ()
    in
      ()
    end

  fun cellMatchesType (ct : col_type, c : cell) : bool =
    case c of
      NullCell => true
    | LogicalCell _ => ct = ColLogical
    | BitCell _ => ct = ColBit
    | ByteCell _ => ct = ColByte
    | Int16Cell _ => ct = ColInt16
    | Int32Cell _ => ct = ColInt32
    | Int64Cell _ => ct = ColInt64
    | AsciiCell _ => ct = ColAscii
    | Float32Cell _ => ct = ColFloat32
    | Float64Cell _ => ct = ColFloat64
    | Complex32Cell _ => ct = ColComplex32
    | Complex64Cell _ => ct = ColComplex64

  fun buildNameMap (cols : column vector) : int StringMap.map =
    Vector.foldli (fn (i, col, m) =>
      StringMap.insertIfAbsent (m, normColName (#name (#spec col)), i))
      StringMap.empty cols

  fun empty (specs : column_spec list) : t =
    let
      val ctx = "FitsTable.empty"
      val colsList = List.map (fn sp => (
        validateSpec (ctx, sp);
        {spec = sp, cells = Vector.fromList []}
      )) specs
      val cols = Vector.fromList colsList
    in
      {
        nrows = 0,
        cols = cols,
        byName = buildNameMap cols
      }
    end

  fun fromColumns (colsList : column list) : t =
    let
      val ctx = "FitsTable.fromColumns"
    in
      case colsList of
        [] => {nrows = 0, cols = Vector.fromList [], byName = StringMap.empty}
      | c0 :: _ =>
          let
            val n = Vector.length (#cells c0)
            fun checkCol (col : column) =
              let
                val sp = #spec col
                val () = validateSpec (ctx, sp)
                val cells = #cells col
                val () =
                  if Vector.length cells <> n then
                    fail (AstroError.InvalidArgument, ctx,
                          "column '" ^ #name sp ^ "' row count mismatch")
                  else ()
                val ct = #colType sp
                val () = Vector.app (fn cell =>
                  if cellMatchesType (ct, cell) then ()
                  else fail (AstroError.InvalidArgument, ctx,
                             "cell type mismatch in column '" ^ #name sp ^ "'")) cells
              in
                ()
              end
            val () = List.app checkCol colsList
            val cols = Vector.fromList colsList
          in
            {
              nrows = n,
              cols = cols,
              byName = buildNameMap cols
            }
          end
    end

  fun nrows (tbl : t) = #nrows tbl
  fun ncols (tbl : t) = Vector.length (#cols tbl)
  fun schema (tbl : t) = Vector.foldr (fn (c, acc) => #spec c :: acc) [] (#cols tbl)

  fun columnIndex (tbl : t, name : string) : int option =
    StringMap.find (#byName tbl, normColName name)

  fun columnSpec (tbl : t, name : string) : column_spec option =
    case columnIndex (tbl, name) of
      NONE => NONE
    | SOME i => SOME (#spec (Vector.sub (#cols tbl, i)))

  fun lookupCol (ctx, tbl : t, colName : string) : column =
    case columnIndex (tbl, colName) of
      NONE => fail (AstroError.MissingData, ctx, "column '" ^ colName ^ "' not found")
    | SOME idx => Vector.sub (#cols tbl, idx)

  fun getCell (tbl : t, row : int, colName : string) : cell =
    let
      val ctx = "FitsTable.getCell"
      val col = lookupCol (ctx, tbl, colName)
    in
      if row < 0 orelse row >= #nrows tbl then
        fail (AstroError.OutOfRange, ctx, "row index out of bounds")
      else
        Vector.sub (#cells col, row)
    end

  fun getColumn (tbl : t, colName : string) : cell vector =
    #cells (lookupCol ("FitsTable.getColumn", tbl, colName))

  fun getReals (tbl : t, colName : string) : real option vector =
    let
      val ctx = "FitsTable.getReals"
      val col = lookupCol (ctx, tbl, colName)
      val sp = #spec col
      val () =
        case #repeat sp of
          Fixed 1 => ()
        | _ => fail (AstroError.InvalidArgument, ctx, "column '" ^ colName ^ "' is not scalar (Fixed 1)")
      val scale = getOpt (#tscale sp, 1.0)
      val zero = getOpt (#tzero sp, 0.0)
      val tnullOpt = #tnull sp
      fun scaleInt64 (raw : Int64.int) : real option =
        case tnullOpt of
          SOME tn => if tn = raw then NONE else SOME (zero + scale * Real.fromLargeInt (Int64.toLarge raw))
        | NONE => SOME (zero + scale * Real.fromLargeInt (Int64.toLarge raw))
      fun scaleReal (v : real) : real option =
        if Real.isNan v then NONE
        else
          let val phys = zero + scale * v
          in if Real.isNan phys then NONE else SOME phys end
      fun checkVecLen (len : int) =
        if len = 1 then ()
        else fail (AstroError.InvalidArgument, ctx, "cell in scalar column '" ^ colName ^ "' does not have length 1")
      fun extract cell =
        case cell of
          NullCell => NONE
        | ByteCell v =>
            (checkVecLen (Word8Vector.length v);
             scaleInt64 (Int64.fromInt (Word8.toInt (Word8Vector.sub (v, 0)))))
        | Int16Cell v =>
            (checkVecLen (Vector.length v);
             scaleInt64 (Int64.fromInt (Vector.sub (v, 0))))
        | Int32Cell v =>
            (checkVecLen (Vector.length v);
             scaleInt64 (Int64.fromLarge (Int32.toLarge (Vector.sub (v, 0)))))
        | Int64Cell v =>
            (checkVecLen (Vector.length v);
             scaleInt64 (Vector.sub (v, 0)))
        | Float32Cell v =>
            (checkVecLen (Vector.length v);
             scaleReal (Vector.sub (v, 0)))
        | Float64Cell v =>
            (checkVecLen (Vector.length v);
             scaleReal (Vector.sub (v, 0)))
        | _ => fail (AstroError.InvalidArgument, ctx, "column '" ^ colName ^ "' is not numeric")
      val () =
        case #colType sp of
          ColByte => ()
        | ColInt16 => ()
        | ColInt32 => ()
        | ColInt64 => ()
        | ColFloat32 => ()
        | ColFloat64 => ()
        | _ => fail (AstroError.InvalidArgument, ctx, "column '" ^ colName ^ "' is not numeric")
    in
      Vector.map extract (#cells col)
    end

  fun getInt64s (tbl : t, colName : string) : Int64.int option vector =
    let
      val ctx = "FitsTable.getInt64s"
      val col = lookupCol (ctx, tbl, colName)
      val sp = #spec col
      val () =
        case #repeat sp of
          Fixed 1 => ()
        | _ => fail (AstroError.InvalidArgument, ctx, "column '" ^ colName ^ "' is not scalar (Fixed 1)")
      val tnullOpt = #tnull sp
      fun wrap (raw : Int64.int) : Int64.int option =
        case tnullOpt of
          SOME tn => if tn = raw then NONE else SOME raw
        | NONE => SOME raw
      fun checkVecLen len =
        if len = 1 then ()
        else fail (AstroError.InvalidArgument, ctx, "cell in scalar column '" ^ colName ^ "' does not have length 1")
      fun extract cell =
        case cell of
          NullCell => NONE
        | ByteCell v =>
            (checkVecLen (Word8Vector.length v);
             wrap (Int64.fromInt (Word8.toInt (Word8Vector.sub (v, 0)))))
        | Int16Cell v =>
            (checkVecLen (Vector.length v);
             wrap (Int64.fromInt (Vector.sub (v, 0))))
        | Int32Cell v =>
            (checkVecLen (Vector.length v);
             wrap (Int64.fromLarge (Int32.toLarge (Vector.sub (v, 0)))))
        | Int64Cell v =>
            (checkVecLen (Vector.length v);
             wrap (Vector.sub (v, 0)))
        | _ => fail (AstroError.InvalidArgument, ctx, "column '" ^ colName ^ "' is not integer")
      val () =
        case #colType sp of
          ColByte => ()
        | ColInt16 => ()
        | ColInt32 => ()
        | ColInt64 => ()
        | _ => fail (AstroError.InvalidArgument, ctx, "column '" ^ colName ^ "' is not integer")
    in
      Vector.map extract (#cells col)
    end

  fun trimFitsString s =
    let
      val n = String.size s
      fun findNul i =
        if i >= n then n
        else if String.sub (s, i) = #"\000" then i
        else findNul (i + 1)
      val nulEnd = findNul 0
      fun findSpace i =
        if i <= 0 then 0
        else if String.sub (s, i - 1) = #" " then findSpace (i - 1)
        else i
      val e = findSpace nulEnd
    in
      if e = n then s else String.substring (s, 0, e)
    end

  fun getStrings (tbl : t, colName : string) : string vector =
    let
      val ctx = "FitsTable.getStrings"
      val col = lookupCol (ctx, tbl, colName)
      val sp = #spec col
      val () =
        if #colType sp <> ColAscii then
          fail (AstroError.InvalidArgument, ctx, "column '" ^ colName ^ "' is not ColAscii")
        else ()
      fun extract cell =
        case cell of
          NullCell => ""
        | AsciiCell s => trimFitsString s
        | _ => fail (AstroError.InvalidArgument, ctx, "cell in column '" ^ colName ^ "' is not AsciiCell")
    in
      Vector.map extract (#cells col)
    end

  fun getBools (tbl : t, colName : string) : bool option vector =
    let
      val ctx = "FitsTable.getBools"
      val col = lookupCol (ctx, tbl, colName)
      val sp = #spec col
      val () =
        if #colType sp <> ColLogical then
          fail (AstroError.InvalidArgument, ctx, "column '" ^ colName ^ "' is not ColLogical")
        else
          case #repeat sp of
            Fixed 1 => ()
          | _ => fail (AstroError.InvalidArgument, ctx, "column '" ^ colName ^ "' is not scalar (Fixed 1)")
      fun extract cell =
        case cell of
          NullCell => NONE
        | LogicalCell v =>
            if Vector.length v = 1 then SOME (Vector.sub (v, 0))
            else fail (AstroError.InvalidArgument, ctx, "cell in scalar column '" ^ colName ^ "' does not have length 1")
        | _ => fail (AstroError.InvalidArgument, ctx, "cell in column '" ^ colName ^ "' is not LogicalCell")
    in
      Vector.map extract (#cells col)
    end

  fun sliceRows (tbl : t, start : int, len : int) : t =
    let
      val ctx = "FitsTable.sliceRows"
      val nr = #nrows tbl
      val () =
        if start < 0 orelse len < 0 orelse len > nr orelse start > nr - len then
          fail (AstroError.OutOfRange, ctx, "row slice out of bounds")
        else ()
      val cols' = Vector.map (fn c => {
        spec = #spec c,
        cells = VectorSlice.vector (VectorSlice.slice (#cells c, start, SOME len))
      }) (#cols tbl)
    in
      {
        nrows = len,
        cols = cols',
        byName = #byName tbl
      }
    end

  fun filterRows (pred : int -> bool) (tbl : t) : t =
    let
      val nr = #nrows tbl
      fun collect (i, acc) =
        if i >= nr then List.rev acc
        else if pred i then collect (i + 1, i :: acc)
        else collect (i + 1, acc)
      val keepIdx = Vector.fromList (collect (0, []))
      val nr' = Vector.length keepIdx
      val cols' = Vector.map (fn c =>
        let
          val src = #cells c
        in
          {
            spec = #spec c,
            cells = Vector.tabulate (nr', fn k => Vector.sub (src, Vector.sub (keepIdx, k)))
          }
        end) (#cols tbl)
    in
      {
        nrows = nr',
        cols = cols',
        byName = #byName tbl
      }
    end

  fun selectColumns (tbl : t, names : string list) : t =
    let
      val ctx = "FitsTable.selectColumns"
      val selected = List.map (fn nm => lookupCol (ctx, tbl, nm)) names
      val cols' = Vector.fromList selected
    in
      {
        nrows = #nrows tbl,
        cols = cols',
        byName = buildNameMap cols'
      }
    end

  fun appendColumn (tbl : t, col : column) : t =
    let
      val ctx = "FitsTable.appendColumn"
      val sp = #spec col
      val () = validateSpec (ctx, sp)
      val cells = #cells col
      val () =
        if Vector.length cells <> #nrows tbl then
          fail (AstroError.InvalidArgument, ctx, "appended column row count does not match table")
        else ()
      val ct = #colType sp
      val () = Vector.app (fn cell =>
        if cellMatchesType (ct, cell) then ()
        else fail (AstroError.InvalidArgument, ctx,
                   "cell type mismatch in appended column '" ^ #name sp ^ "'")) cells
      val nc = Vector.length (#cols tbl)
      val cols' = Vector.tabulate (nc + 1, fn i =>
        if i < nc then Vector.sub (#cols tbl, i) else col)
      val byName' = StringMap.insertIfAbsent (#byName tbl, normColName (#name sp), nc)
    in
      {
        nrows = #nrows tbl,
        cols = cols',
        byName = byName'
      }
    end

  (* ---- TFORMn Formatting & Parsing ---- *)

  fun typeChar ct =
    case ct of
      ColLogical => "L"
    | ColBit => "X"
    | ColByte => "B"
    | ColInt16 => "I"
    | ColInt32 => "J"
    | ColInt64 => "K"
    | ColAscii => "A"
    | ColFloat32 => "E"
    | ColFloat64 => "D"
    | ColComplex32 => "C"
    | ColComplex64 => "M"

  fun parseTypeChar c =
    case Char.toUpper c of
      #"L" => SOME ColLogical
    | #"X" => SOME ColBit
    | #"B" => SOME ColByte
    | #"I" => SOME ColInt16
    | #"J" => SOME ColInt32
    | #"K" => SOME ColInt64
    | #"A" => SOME ColAscii
    | #"E" => SOME ColFloat32
    | #"D" => SOME ColFloat64
    | #"C" => SOME ColComplex32
    | #"M" => SOME ColComplex64
    | _ => NONE

  fun formatTform (ct : col_type, rep : repeat) : string =
    let
      val ctx = "FitsTable.formatTform"
      val tc = typeChar ct
    in
      case rep of
        Fixed r =>
          if r < 0 then fail (AstroError.InvalidArgument, ctx, "repeat count must be >= 0")
          else Int.toString r ^ tc
      | VarArray32 m =>
          if m < 0 then fail (AstroError.InvalidArgument, ctx, "maxLen must be >= 0")
          else "1P" ^ tc ^ "(" ^ Int.toString m ^ ")"
      | VarArray64 m =>
          if m < 0 then fail (AstroError.InvalidArgument, ctx, "maxLen must be >= 0")
          else "1Q" ^ tc ^ "(" ^ Int.toString m ^ ")"
    end

  fun parseUint (s : string, start : int, stop : int) : int option =
    if start >= stop then NONE
    else
      let
        fun loop (i, acc) =
          if i >= stop then SOME acc
          else
            let
              val c = String.sub (s, i)
            in
              if c >= #"0" andalso c <= #"9" then
                let
                  val d = Char.ord c - Char.ord #"0"
                  val acc' = acc * 10 + d
                in
                  loop (i + 1, acc')
                end
                handle Overflow => NONE
              else NONE
            end
      in
        loop (start, 0)
      end

  fun parseTform (text : string) : col_type * repeat =
    let
      val ctx = "FitsTable.parseTform"
      val s = trimAscii text
      val n = String.size s
      val () =
        if n = 0 then fail (AstroError.FormatError, ctx, "empty TFORM string")
        else ()
      fun scanDigits i =
        if i < n andalso Char.isDigit (String.sub (s, i)) then scanDigits (i + 1)
        else i
      val dEnd = scanDigits 0
      val repCount =
        if dEnd = 0 then 1
        else
          case parseUint (s, 0, dEnd) of
            SOME r => r
          | NONE => fail (AstroError.FormatError, ctx, "invalid repeat count in TFORM '" ^ s ^ "'")
      val () =
        if dEnd >= n then fail (AstroError.FormatError, ctx, "missing type code in TFORM '" ^ s ^ "'")
        else ()
      val codeChar = Char.toUpper (String.sub (s, dEnd))
    in
      if codeChar = #"P" orelse codeChar = #"Q" then
        let
          val () =
            if repCount > 1 then
              fail (AstroError.FormatError, ctx, "variable-length TFORM repeat count must be 0 or 1")
            else ()
          val tcIdx = dEnd + 1
          val () =
            if tcIdx >= n then fail (AstroError.FormatError, ctx, "missing element type in TFORM '" ^ s ^ "'")
            else ()
          val ct =
            case parseTypeChar (String.sub (s, tcIdx)) of
              SOME t => t
            | NONE => fail (AstroError.FormatError, ctx, "unknown element type in TFORM '" ^ s ^ "'")
          val restStart = tcIdx + 1
          val maxLen =
            if restStart = n then 0
            else if String.sub (s, restStart) = #"("
                    andalso String.sub (s, n - 1) = #")"
                    andalso n - 1 > restStart + 1
            then
              case parseUint (s, restStart + 1, n - 1) of
                SOME m => m
              | NONE => fail (AstroError.FormatError, ctx, "invalid maxLen in TFORM '" ^ s ^ "'")
            else
              fail (AstroError.FormatError, ctx, "malformed trailing annotation in TFORM '" ^ s ^ "'")
        in
          (ct, if codeChar = #"P" then VarArray32 maxLen else VarArray64 maxLen)
        end
      else
        let
          val ct =
            case parseTypeChar codeChar of
              SOME t => t
            | NONE => fail (AstroError.FormatError, ctx, "unknown type code in TFORM '" ^ s ^ "'")
          val () =
            if dEnd + 1 = n then ()
            else if codeChar = #"A" then
              (* FITS 4.0 Section 7.3.3.1 substring array convention rAw (w >= 1) *)
              (case parseUint (s, dEnd + 1, n) of
                 SOME w =>
                   if w >= 1 then ()
                   else fail (AstroError.FormatError, ctx, "substring width in TFORM '" ^ s ^ "' must be >= 1")
               | NONE => fail (AstroError.FormatError, ctx, "unexpected trailing characters in TFORM '" ^ s ^ "'"))
            else
              fail (AstroError.FormatError, ctx, "unexpected trailing characters in TFORM '" ^ s ^ "'")
        in
          (ct, Fixed repCount)
        end
    end

  (* ---- Pretty Formatting ---- *)

  fun fmtReal x =
    if Real.isNan x then "NaN"
    else if not (Real.isFinite x) then (if x > 0.0 then "Inf" else "-Inf")
    else Real.fmt (StringCvt.GEN (SOME 6)) x

  fun fmtComplex (z : Complex.t) =
    fmtReal (#re z) ^ (if #im z < 0.0 then "" else "+") ^ fmtReal (#im z) ^ "i"

  fun fmtBool b = if b then "T" else "F"

  fun fmtVector (len : int, subFn : int -> string) : string =
    if len = 0 then "[]"
    else if len = 1 then subFn 0
    else
      let
        val showN = Int.min (len, 3)
        fun loop (i, acc) =
          if i >= showN then List.rev acc
          else loop (i + 1, subFn i :: acc)
        val items = String.concatWith ", " (loop (0, []))
        val tail = if len > showN then ", ..." else ""
      in
        "[" ^ items ^ tail ^ "]"
      end

  fun formatCell (c : cell) : string =
    case c of
      NullCell => "NULL"
    | LogicalCell v => fmtVector (Vector.length v, fn i => fmtBool (Vector.sub (v, i)))
    | BitCell v =>
        let
          val n = Vector.length v
          val showN = Int.min (n, 16)
          val bits = CharVector.tabulate (showN, fn i => if Vector.sub (v, i) then #"1" else #"0")
        in
          if n > showN then bits ^ "..." else bits
        end
    | ByteCell v => fmtVector (Word8Vector.length v, fn i => Int.toString (Word8.toInt (Word8Vector.sub (v, i))))
    | Int16Cell v => fmtVector (Vector.length v, fn i => Int.toString (Vector.sub (v, i)))
    | Int32Cell v => fmtVector (Vector.length v, fn i => Int32.toString (Vector.sub (v, i)))
    | Int64Cell v => fmtVector (Vector.length v, fn i => Int64.toString (Vector.sub (v, i)))
    | AsciiCell s => trimFitsString s
    | Float32Cell v => fmtVector (Vector.length v, fn i => fmtReal (Vector.sub (v, i)))
    | Float64Cell v => fmtVector (Vector.length v, fn i => fmtReal (Vector.sub (v, i)))
    | Complex32Cell v => fmtVector (Vector.length v, fn i => fmtComplex (Vector.sub (v, i)))
    | Complex64Cell v => fmtVector (Vector.length v, fn i => fmtComplex (Vector.sub (v, i)))

  fun truncateText (maxW : int, s : string) : string =
    let
      val n = String.size s
    in
      if n <= maxW then s
      else if maxW >= 4 then String.substring (s, 0, maxW - 3) ^ "..."
      else String.substring (s, 0, maxW)
    end

  fun padRight (w : int, s : string) : string =
    let
      val n = String.size s
    in
      if n >= w then s
      else s ^ CharVector.tabulate (w - n, fn _ => #" ")
    end

  fun toPretty {maxRows, maxColWidth} (tbl : t) : unit Pretty.doc =
    let
      val ctx = "FitsTable.toPretty"
      val () =
        if maxRows < 0 orelse maxColWidth < 1 then
          fail (AstroError.InvalidArgument, ctx, "maxRows must be >= 0 and maxColWidth >= 1")
        else ()
      val nc = ncols tbl
      val nr = nrows tbl
    in
      if nc = 0 then
        Pretty.text ("(empty FITS table: 0 columns, " ^ Int.toString nr ^ " rows)")
      else
        let
          val showRows = Int.min (nr, maxRows)
          val headers = Vector.tabulate (nc, fn c =>
            truncateText (maxColWidth, #name (#spec (Vector.sub (#cols tbl, c)))))
          val grid = Array.tabulate (showRows, fn r =>
            Vector.tabulate (nc, fn c =>
              truncateText (maxColWidth, formatCell (Vector.sub (#cells (Vector.sub (#cols tbl, c)), r)))))
          val widths = Vector.tabulate (nc, fn c =>
            let
              val hLen = String.size (Vector.sub (headers, c))
              fun maxRow (r, best) =
                if r >= showRows then best
                else
                  let
                    val w = String.size (Vector.sub (Array.sub (grid, r), c))
                  in
                    maxRow (r + 1, Int.max (best, w))
                  end
            in
              maxRow (0, hLen)
            end)
          fun renderRow (cells : string vector) : string =
            String.concatWith " | " (List.tabulate (nc, fn c =>
              padRight (Vector.sub (widths, c), Vector.sub (cells, c))))
          val headerLine = Pretty.text (renderRow headers)
          val sepLine = Pretty.text (String.concatWith "-+-" (List.tabulate (nc, fn c =>
            CharVector.tabulate (Vector.sub (widths, c), fn _ => #"-"))))
          val rowDocs = List.tabulate (showRows, fn r =>
            Pretty.concat [Pretty.hardline, Pretty.text (renderRow (Array.sub (grid, r)))])
          val footerDocs =
            if nr > showRows then
              [Pretty.hardline,
               Pretty.text ("... (" ^ Int.toString (nr - showRows) ^ " more rows, " ^
                            Int.toString nr ^ " total)")]
            else []
        in
          Pretty.concat (headerLine :: Pretty.hardline :: sepLine :: (rowDocs @ footerDocs))
        end
    end
end
