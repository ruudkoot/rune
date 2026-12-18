(* Dual-precision OLAP cell values (`real` fast-path + exact `Rational.t` +
   `Int64.int`/`string`/`bool`/`CivilDate.t`), explicit `Empty` and structured
   `CellError` semantics, MDX Empty arithmetic, Excel/SSAS `FORMAT_STRING`
   rendering, and explicit DoS resource limits.

   Area: Databases *)
signature CUBE_VAL =
sig
  (* ---- Types & Exceptions ---- *)

  (* Structured OLAP/MDX formula evaluation error attached to individual cells. *)
  datatype cell_error =
      DivByZero                (* Division by zero (`#DIV/0!`). *)
    | Cycle of string          (* Cyclic calculated member or cell formula (`#CYCLE!`). *)
    | TypeError of string      (* Incompatible operand type in an MDX expression (`#VALUE!`). *)
    | Overflow                 (* Numeric overflow (`#NUM!`). *)
    | SecurityDenied           (* Cell read blocked by role-based cell security (`#N/A`). *)
    | LimitExceeded of string  (* Explicit resource/DoS budget exceeded (`#LIMIT!`). *)
    | EvalError of string      (* Other MDX evaluation error (`#ERR!`). *)

  (* Dual-precision tagged cell value supporting unboxed `real` analytics and exact `Rational.t` accounting. *)
  datatype cell_val =
      Empty                    (* Missing/empty multidimensional cell. *)
    | VReal of real            (* IEEE-754 binary64 floating-point measure value. *)
    | VRational of Rational.t  (* Exact arbitrary-precision rational value (zero-drift accounting/writeback). *)
    | VInt64 of Int64.int      (* Exact 64-bit signed integer count or key value. *)
    | VBool of bool            (* Boolean value. *)
    | VString of string        (* Text value. *)
    | VDate of CivilDate.t     (* Civil date value (`lib/calendar`). *)
    | VError of cell_error     (* Structured cell-level formula or security error. *)

  (* Compiled Excel/SSAS `FORMAT_STRING` descriptor (positive;negative;zero;empty sections). *)
  type format_spec

  (* Explicit DoS and bounded-memory limits enforced across MDX, MOLAP, XMLA, and writeback. *)
  type limits = {
    maxCells : int,            (* Maximum cells in one `CellSet` (default `1_000_000`). *)
    maxAxisTuples : int,       (* Maximum tuples on a single query axis (default `100_000`). *)
    maxRecursionDepth : int,   (* Maximum MDX formula / `SCOPE` / parent-child recursion depth (default `64`). *)
    maxSetSize : int,          (* Maximum intermediate set cardinality during evaluation (default `250_000`). *)
    maxCuboidBytes : int,      (* Default byte budget for materialized MOLAP/HOLAP cuboids (default `8 * 1024 * 1024`). *)
    maxWritebackLeaves : int,  (* Maximum leaf cells touched by one `UPDATE CUBE` allocation (default `100_000`). *)
    maxSchemaBytes : int,      (* Maximum input size for Mondrian XML / JSON / XMLA payloads (default `16 * 1024 * 1024`). *)
    maxXmlDepth : int          (* Maximum XML/MDX AST nesting depth (default `128`). *)
  }

  (* Raised on invalid `FORMAT_STRING` syntax. *)
  exception FormatError of string

  (* ---- Defaults & Predicates ---- *)

  (* Default resource limits tuned to remain safe within a 16 MiB bounded heap. *)
  val defaultLimits : limits

  (* `isEmpty v` is `true` iff `v` is `Empty`. *)
  val isEmpty : cell_val -> bool

  (* `isError v` is `true` iff `v` is `VError _`. *)
  val isError : cell_val -> bool

  (* `isNumeric v` is `true` for `VReal`, `VRational`, and `VInt64`. *)
  val isNumeric : cell_val -> bool

  (* ---- Conversions & Comparisons ---- *)

  (* `toRealOpt v` converts numeric `v` (`VReal`, `VRational`, `VInt64`) to `SOME r`, or `NONE` for `Empty`/non-numeric/error. *)
  val toRealOpt : cell_val -> real option

  (* `toRationalOpt v` converts `VRational` or `VInt64` (and finite `VReal`) to `SOME q`, or `NONE`. *)
  val toRationalOpt : cell_val -> Rational.t option

  (* `toIntOpt v` extracts an exact `int` from `VInt64` or integral `VRational`, or `NONE`. *)
  val toIntOpt : cell_val -> int option

  (* `toBoolOpt v` coerces `VBool` or non-zero numeric `v` to `SOME b`, or `NONE`. *)
  val toBoolOpt : cell_val -> bool option

  (* `toString v` formats `v` cleanly for plain diagnostics and unformatted display. *)
  val toString : cell_val -> string

  (* `errorTag err` returns the Excel/SSAS error code string (e.g., `"#DIV/0!"`, `"#CYCLE!"`). *)
  val errorTag : cell_error -> string

  (* `compare (a, b)` defines a deterministic total order over `cell_val` (`Empty` first, `VError` last). *)
  val compare : cell_val * cell_val -> order

  (* `equal (a, b)` tests semantic MDX equality (treating numerically equal `VReal`/`VRational`/`VInt64` consistently). *)
  val equal : cell_val * cell_val -> bool

  (* ---- MDX Empty-Propagating Arithmetic ---- *)

  (* `add (a, b)` computes MDX `a + b` (`Empty + x = x`, `Empty + Empty = Empty`; preserves exact `VRational`). *)
  val add : cell_val * cell_val -> cell_val

  (* `sub (a, b)` computes MDX `a - b` (`Empty - x = -x`, `x - Empty = x`, `Empty - Empty = Empty`). *)
  val sub : cell_val * cell_val -> cell_val

  (* `mul (a, b)` computes MDX `a * b` (`Empty * x = Empty`, `x * Empty = Empty`). *)
  val mul : cell_val * cell_val -> cell_val

  (* `divide (a, b)` computes MDX `a / b` (`Empty / x = Empty`, `x / Empty = Empty`, non-empty `x / 0 = VError DivByZero`). *)
  val divide : cell_val * cell_val -> cell_val

  (* `neg a` computes MDX unary negation `-a` (`-Empty = Empty`). *)
  val neg : cell_val -> cell_val

  (* `coalesceEmpty (a, b)` returns `b` if `a = Empty`, otherwise `a`. *)
  val coalesceEmpty : cell_val * cell_val -> cell_val

  (* ---- SSAS / Excel `FORMAT_STRING` ---- *)

  (* `parseFormat pattern` compiles an Excel/SSAS `FORMAT_STRING` (`"#,##0.00;(#,##0.00);\"-\""`, `"Percent"`, `"Currency"`, etc.).

     Raises: `FormatError` if `pattern` is malformed. *)
  val parseFormat : string -> format_spec

  (* `formatVal spec v` formats `v` using compiled `format_spec` `spec`. *)
  val formatVal : format_spec -> cell_val -> string

  (* `formatWithString pattern v` parses `pattern` and formats `v` in one call. *)
  val formatWithString : string -> cell_val -> string
end
