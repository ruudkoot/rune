(* Unit-tagged columnar DataFrames and unit-aligned relational operations
   bridging `lib/units` and `lib/relation` (`Rel.t`, `RelCol.col`).

   Area: Science and engineering *)
signature UNIT_REL =
sig
  (* Immutable schema mapping column names to their physical `Unit.t`. *)
  type unit_schema

  (* Immutable columnar `Rel.t` paired with its validated `unit_schema`. *)
  type t

  (* ---- Schema Management ---- *)

  (* Empty unit schema with no column unit bindings. *)
  val emptySchema : unit_schema

  (* `bindUnit (colName, u, schema)` associates column `colName` with `u` in `schema`. *)
  val bindUnit : string * Unit.t * unit_schema -> unit_schema

  (* `unbindUnit (colName, schema)` removes any unit binding for `colName`. *)
  val unbindUnit : string * unit_schema -> unit_schema

  (* `lookupUnit (schema, colName)` returns the bound `Unit.t` for `colName`, if any. *)
  val lookupUnit : unit_schema * string -> Unit.t option

  (* `schemaBindings schema` returns all `(colName, unit)` bindings in deterministic sorted order. *)
  val schemaBindings : unit_schema -> (string * Unit.t) list

  (* ---- Construction & Extraction ---- *)

  (* `attach (r, schema)` pairs relation `r` with `schema`, verifying every bound column exists in `r`. *)
  val attach : Rel.t * unit_schema -> t

  (* `rel ur` returns the underlying `Rel.t`. *)
  val rel : t -> Rel.t

  (* `schema ur` returns the `unit_schema` of `ur`. *)
  val schema : t -> unit_schema

  (* `fromQuantityVec (col, qv)` creates a single-column `UnitRel.t` from `qv` bound to `col`. *)
  val fromQuantityVec : real RelCol.col * QuantityVec.t -> t

  (* `toQuantityVec (ur, col)` extracts real column `col` with its bound unit as a `QuantityVec.t`. *)
  val toQuantityVec : t * real RelCol.col -> QuantityVec.t

  (* `toQuantities (ur, col)` extracts real column `col` as a `Quantity.t option vector` preserving nulls. *)
  val toQuantities : t * real RelCol.col -> Quantity.t option vector

  (* ---- Unit-Checked Column Transformations & Joins ---- *)

  (* `convertCol (ur, col, dst)` converts all non-null values in `col` to `dst` and updates `schema ur`. *)
  val convertCol : t * real RelCol.col * Unit.t -> t

  (* `convertColWith policy (ur, col, dst)` converts `col` to `dst` under `policy` (e.g., equivalency context). *)
  val convertColWith : UnitConvert.policy -> t * real RelCol.col * Unit.t -> t

  (* `deriveAdd {ur, left, right, dst}` computes `dst = left + right` (converting `right` to `left`'s unit) and records the unit on `dst`. *)
  val deriveAdd : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t

  (* `deriveSub {ur, left, right, dst}` computes `dst = left - right` with automatic unit conversion. *)
  val deriveSub : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t

  (* `deriveMul {ur, left, right, dst}` computes `dst = left * right` with product unit `Unit.mul (uL, uR)`. *)
  val deriveMul : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t

  (* `deriveDiv {ur, left, right, dst}` computes `dst = left / right` with quotient unit `Unit.divOp (uL, uR)`. *)
  val deriveDiv : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t

  (* `alignJoin {left, right, leftKey, rightKey}` aligns `rightKey` to `leftKey`'s unit before performing an equi-join and merges both schemas. *)
  val alignJoin : {
    left : t,
    right : t,
    leftKey : real RelCol.col,
    rightKey : real RelCol.col
  } -> t

  (* `sumCol (ur, col)` computes the sum of non-null entries in `col` as a `Quantity.t`. *)
  val sumCol : t * real RelCol.col -> Quantity.t

  (* `meanCol (ur, col)` computes the mean of non-null entries in `col` as a `Quantity.t`. *)
  val meanCol : t * real RelCol.col -> Quantity.t

  (* ---- CF / UDUNITS Metadata & Pretty Formatting ---- *)

  (* `fromUdunitsMeta pairs` parses `(colName, udunitsSpec)` metadata pairs into a `unit_schema`. *)
  val fromUdunitsMeta : (string * string) list -> unit_schema

  (* `toUdunitsMeta schema` exports `schema` as `(colName, udunitsSpec)` metadata pairs. *)
  val toUdunitsMeta : unit_schema -> (string * string) list

  (* `pretty {maxRows, fmtConfig} ur` renders `ur` as a `unit Pretty.doc` table showing unit annotations in column headers. *)
  val pretty : {maxRows : int, fmtConfig : UnitFormat.fmt_config} -> t -> unit Pretty.doc
end
