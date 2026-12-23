(* Typed columnar FITS `TABLE` (ASCII) and `BINTABLE` (binary, including `P`/`Q`
   32-bit/64-bit variable-length heap arrays and `TDIMn` multidimensional cells)
   container with `TSCALn`/`TZEROn`/`TNULLn` metadata and `Pretty` formatting.

   Area: Science and engineering *)
signature FITS_TABLE =
sig
  (* ---- Types ---- *)

  (* FITS 4.0 scalar and array column element types (`TFORMn`). *)
  datatype col_type =
      ColLogical    (* `L`: 1-byte boolean `'T'`/`'F'` (or NUL null). *)
    | ColBit        (* `X`: packed MSB-first bit array. *)
    | ColByte       (* `B`: unsigned 8-bit byte. *)
    | ColInt16      (* `I`: signed 16-bit integer. *)
    | ColInt32      (* `J`: signed 32-bit integer. *)
    | ColInt64      (* `K`: signed 64-bit integer. *)
    | ColAscii      (* `A`: fixed-length ASCII string / character array. *)
    | ColFloat32    (* `E`: IEEE-754 binary32 float. *)
    | ColFloat64    (* `D`: IEEE-754 binary64 float. *)
    | ColComplex32  (* `C`: pair of IEEE-754 binary32 floats. *)
    | ColComplex64  (* `M`: pair of IEEE-754 binary64 floats. *)

  (* Column multiplicity: fixed repeat count (`rT`) or 32-bit `P` / 64-bit `Q` variable-length heap array. *)
  datatype repeat =
      Fixed of int      (* Fixed repeat count `r >= 0` (`1` for scalar). *)
    | VarArray32 of int (* `P`-descriptor 32-bit heap pointer with max-length hint `maxLen`. *)
    | VarArray64 of int (* `Q`-descriptor 64-bit heap pointer with max-length hint `maxLen`. *)

  (* Full FITS 4.0 column schema descriptor (`TTYPEn`, `TFORMn`, `TUNITn`, `TDIMn`, `TSCALn`, `TZEROn`, `TNULLn`, `TDISPn`). *)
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

  (* Typed dynamic FITS cell value for generic row inspection and construction. *)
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

  (* Columnar payload paired with its `column_spec`. *)
  type column = {
    spec : column_spec,
    cells : cell vector
  }

  (* Immutable FITS table (`TABLE` or `BINTABLE`). *)
  type t

  (* ---- Construction & Metadata ---- *)

  (* `empty specs` builds a zero-row FITS table with schema `specs`. *)
  val empty : column_spec list -> t

  (* `fromColumns cols` builds a FITS table from equal-row-count columns. *)
  val fromColumns : column list -> t

  (* `nrows tbl` returns the number of rows (`NAXIS2`). *)
  val nrows : t -> int

  (* `ncols tbl` returns the number of columns (`TFIELDS`). *)
  val ncols : t -> int

  (* `schema tbl` returns the ordered list of `column_spec` descriptors. *)
  val schema : t -> column_spec list

  (* `columnIndex (tbl, name)` looks up the 0-based column index matching `name` (case-insensitive per FITS convention). *)
  val columnIndex : t * string -> int option

  (* `columnSpec (tbl, name)` returns the `column_spec` for column `name`. *)
  val columnSpec : t * string -> column_spec option

  (* ---- Typed Column & Row Accessors ---- *)

  (* `getCell (tbl, row, colName)` reads cell `(row, colName)`. *)
  val getCell : t * int * string -> cell

  (* `getColumn (tbl, colName)` returns the raw `cell vector` of column `colName`. *)
  val getColumn : t * string -> cell vector

  (* `getReals (tbl, colName)` extracts a scalar numeric column as `real option vector` with `TSCALn`/`TZEROn` applied (`NONE` for `TNULLn`/`NaN`). *)
  val getReals : t * string -> real option vector

  (* `getInt64s (tbl, colName)` extracts a scalar integer column as `Int64.int option vector` (`NONE` for `TNULLn`). *)
  val getInt64s : t * string -> Int64.int option vector

  (* `getStrings (tbl, colName)` extracts an `A`-column as trimmed `string vector`. *)
  val getStrings : t * string -> string vector

  (* `getBools (tbl, colName)` extracts a scalar `L`-column as `bool option vector`. *)
  val getBools : t * string -> bool option vector

  (* `sliceRows (tbl, start, len)` extracts contiguous rows `[start .. start + len - 1]`. *)
  val sliceRows : t * int * int -> t

  (* `filterRows pred tbl` keeps only rows where `pred rowIdx` returns `true`. *)
  val filterRows : (int -> bool) -> t -> t

  (* `selectColumns (tbl, names)` projects `tbl` onto the named subset of columns in order. *)
  val selectColumns : t * string list -> t

  (* `appendColumn (tbl, col)` appends a new equal-length column to `tbl`. *)
  val appendColumn : t * column -> t

  (* `formatTform (colType, repeat)` formats a canonical FITS `TFORMn` string (e.g. `"1D"`, `"16A"`, `"1PJ(120)"`). *)
  val formatTform : col_type * repeat -> string

  (* `parseTform text` parses a FITS `BINTABLE` `TFORMn` string into `(colType, repeat)`. *)
  val parseTform : string -> col_type * repeat

  (* `toPretty {maxRows, maxColWidth} tbl` formats `tbl` as an aligned `Pretty.doc`. *)
  val toPretty : {maxRows : int, maxColWidth : int} -> t -> unit Pretty.doc
end
