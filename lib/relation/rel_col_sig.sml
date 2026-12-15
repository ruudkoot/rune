(* Open extensible generative typed-column witnesses and unboxed columnar
   vector stores with packed validity bitmaps.

   Area: Databases *)
signature REL_COL =
sig
  (* ---- Types & Exceptions ---- *)

  (* Runtime storage tag identifying built-in unboxed representations vs. open custom ADTs. *)
  datatype col_kind =
      KInt                      (* Unboxed 63-bit immediate `int vector`. *)
    | KInt64                    (* 64-bit `Int64.int vector`. *)
    | KReal                     (* Native VM unboxed `RealVector.vector`. *)
    | KBool                     (* Packed 1-bit-per-row `Word8Vector.vector`. *)
    | KString                   (* Dictionary-encoded or flat `string vector`. *)
    | KDate                     (* Unboxed Rata Die `int vector` (`CivilDate.t`). *)
    | KInstant                  (* UTC instant column (`DateTime.instant`). *)
    | KRational                 (* Exact rational column (`Rational.t`). *)
    | KList of col_kind         (* Nested list column for `explode`/`collect`. *)
    | KCustom of string         (* Arbitrary user SML '97 type via generative whole-vector store. *)

  (* Typed column witness binding a column name, storage kind, and `OrdHash` dictionary to SML type `'a`. *)
  type 'a col

  (* Existentially erased column witness for heterogeneous schema lists. *)
  type any_col

  (* Immutable columnar vector with optional packed `Word8Vector` validity bitmap. *)
  type col_data

  (* Raised when extracting a column with an incompatible typed `'a col` handle. *)
  exception TypeMismatch of string

  (* Raised when reading a null cell via a non-optional accessor (`get`, `toVector`, `toList`). *)
  exception NullValue of string

  (* ---- Built-In & Custom Column Witnesses ---- *)

  (* `int name` creates an unboxed `int` column witness named `name`. *)
  val int : string -> int col

  (* `int64 name` creates an `Int64.int` column witness named `name`. *)
  val int64 : string -> Int64.int col

  (* `real name` creates a native unboxed `RealVector` `real` column witness named `name`. *)
  val real : string -> real col

  (* `bool name` creates a bit-packed `bool` column witness named `name`. *)
  val bool : string -> bool col

  (* `string name` creates a dictionary-capable `string` column witness named `name`. *)
  val string : string -> string col

  (* `date name` creates a Rata Die unboxed `CivilDate.t` column witness named `name`. *)
  val date : string -> CivilDate.t col

  (* `instant name` creates a `DateTime.instant` column witness named `name`. *)
  val instant : string -> DateTime.instant col

  (* `rational name` creates an exact `Rational.t` column witness named `name`. *)
  val rational : string -> Rational.t col

  (* `listOf (name, elemCol)` creates a nested `'a list` column witness named `name`. *)
  val listOf : string * 'a col -> 'a list col

  (* `custom {name, ordHash}` creates an open generative witness for any SML '97 type `'a` (including non-`eqtype` ADTs). *)
  val custom : {name : string, ordHash : 'a OrdHash.t} -> 'a col

  (* `customTyped {name, typeName, ordHash}` creates a custom witness displaying `typeName` in schemas and `Pretty` tables. *)
  val customTyped : {name : string, typeName : string, ordHash : 'a OrdHash.t} -> 'a col

  (* ---- Witness Metadata & Renaming ---- *)

  (* `rename (c, newName)` returns a witness with the same type prism and `newName`. *)
  val rename : 'a col * string -> 'a col

  (* `renameAny (c, newName)` renames an erased witness `c` to `newName`. *)
  val renameAny : any_col * string -> any_col

  (* `any c` erases `'a col` to `any_col`. *)
  val any : 'a col -> any_col

  (* `name c` returns the column name of `c`. *)
  val name : 'a col -> string

  (* `anyName c` returns the column name of `c`. *)
  val anyName : any_col -> string

  (* `kind c` returns the runtime storage kind of `c`. *)
  val kind : 'a col -> col_kind

  (* `anyKind c` returns the runtime storage kind of `c`. *)
  val anyKind : any_col -> col_kind

  (* `kindToString k` formats `k` for table headers and diagnostics. *)
  val kindToString : col_kind -> string

  (* `ordHash c` returns the `'a OrdHash.t` dictionary carried by `c`. *)
  val ordHash : 'a col -> 'a OrdHash.t

  (* `prismId c` returns the canonical (built-in) or generative (custom) type-prism identifier of `c`. *)
  val prismId : 'a col -> int

  (* `anyPrismId c` returns the type-prism identifier of erased witness `c`. *)
  val anyPrismId : any_col -> int

  (* ---- Building & Reading Column Data ---- *)

  (* `tabulate c n f` builds a non-null `col_data` of length `n` with row `i` equal to `f i`. *)
  val tabulate : 'a col -> int -> (int -> 'a) -> col_data

  (* `tabulateOpt c n f` builds a nullable `col_data` of length `n` from `f i`. *)
  val tabulateOpt : 'a col -> int -> (int -> 'a option) -> col_data

  (* `fromVector c v` builds a non-null `col_data` from vector `v`. *)
  val fromVector : 'a col -> 'a vector -> col_data

  (* `fromOptVector c v` builds a nullable `col_data` from option vector `v`. *)
  val fromOptVector : 'a col -> 'a option vector -> col_data

  (* `fromList c xs` builds a non-null `col_data` from list `xs`. *)
  val fromList : 'a col -> 'a list -> col_data

  (* `fromOptList c xs` builds a nullable `col_data` from option list `xs`. *)
  val fromOptList : 'a col -> 'a option list -> col_data

  (* `fromRealVector c v` builds a zero-copy unboxed `real` column directly from `RealVector.vector`. *)
  val fromRealVector : real col -> RealVector.vector -> col_data

  (* `dataName d` returns the column name of `d`. *)
  val dataName : col_data -> string

  (* `dataKind d` returns the storage kind of `d`. *)
  val dataKind : col_data -> col_kind

  (* `dataLen d` returns the row count of `d`. *)
  val dataLen : col_data -> int

  (* `isNullAt (d, i)` is `true` iff row `i` of `d` is missing. *)
  val isNullAt : col_data * int -> bool

  (* `hasNulls d` is `true` iff `d` contains at least one missing cell. *)
  val hasNulls : col_data -> bool

  (* `nullCount d` returns the number of missing cells in `d`. *)
  val nullCount : col_data -> int

  (* `get c (d, i)` extracts the non-null value at row `i` of `d`.

     Raises: `TypeMismatch` if `c` does not match `d`; `NullValue` if row `i` is null; `Subscript` if out of bounds. *)
  val get : 'a col -> col_data * int -> 'a

  (* `getOpt c (d, i)` extracts `SOME v` or `NONE` at row `i` of `d`.

     Raises: `TypeMismatch` if `c` does not match `d`; `Subscript` if out of bounds. *)
  val getOpt : 'a col -> col_data * int -> 'a option

  (* `toVector c d` materializes all non-null cells of `d` as an `'a vector`.

     Raises: `TypeMismatch` or `NullValue`. *)
  val toVector : 'a col -> col_data -> 'a vector

  (* `toRealVector c d` returns the unboxed `RealVector.vector` backing non-null `real` column `d`.

     Raises: `TypeMismatch` or `NullValue`. *)
  val toRealVector : real col -> col_data -> RealVector.vector

  (* `toOptVector c d` materializes all cells of `d` as an `'a option vector`.

     Raises: `TypeMismatch`. *)
  val toOptVector : 'a col -> col_data -> 'a option vector

  (* `toList c d` materializes all non-null cells of `d` as an `'a list`.

     Raises: `TypeMismatch` or `NullValue`. *)
  val toList : 'a col -> col_data -> 'a list

  (* `toOptList c d` materializes all cells of `d` as an `'a option list`.

     Raises: `TypeMismatch`. *)
  val toOptList : 'a col -> col_data -> 'a option list

  (* `showAt (d, i)` formats cell `i` of `d` (returning `"NULL"` when missing). *)
  val showAt : col_data * int -> string

  (* `showOptAt (d, i)` returns `SOME s` for non-null cell `i` or `NONE` when missing. *)
  val showOptAt : col_data * int -> string option
end
