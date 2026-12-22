(* Unified STAR / CIF 1.1 and CIF 2.0 parser, AST, emitter, and typed lookup
   helpers with pre-allocation resource limits.

   Area: Science and engineering

   See also: `CHEM_ERROR`, `CHEM_LIMITS` *)
signature CHEM_CIF =
sig
  (* A CIF 1.1 or CIF 2.0 data value. *)
  datatype value =
      VUnknown                         (* Unquoted `?`, meaning unknown value. *)
    | VInapplicable                    (* Unquoted `.`, meaning inapplicable value. *)
    | VScalar of string                (* Scalar string, number, quoted text, or semicolon block. *)
    | VList of value list              (* CIF 2.0 `[...]` sequence value. *)
    | VTable of (string * value) list  (* CIF 2.0 `{...}` key-value table. *)

  (* Tabular `loop_` block storing column tag names and row values. *)
  type loop_table = {
    tags : string list,
    rows : value list list
  }

  (* A single tag-value pair or `loop_` table inside a data block or save frame. *)
  datatype item =
      TagItem of string * value
    | LoopItem of loop_table

  (* A named `save_<name> ... save_` frame nested inside a data block. *)
  type save_frame = {
    name : string,
    items : item list
  }

  (* A `data_<name>` block holding top-level items and save frames. *)
  type block = {
    name : string,
    items : item list,
    saveFrames : save_frame list
  }

  (* A parsed CIF document with detected version (`"1.1"` or `"2.0"`) and data blocks. *)
  type cif_doc = {
    version : string,
    blocks : block list
  }

  (* `parse s` parses a CIF 1.1 or CIF 2.0 document `s` using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on syntax, structural, or resource-limit violations.

     Example: `List.length (#blocks (parse "data_demo\n_cell.length_a 5.43\n")) = 1` *)
  val parse : string -> cif_doc

  (* `parseWith lim s` parses a CIF 1.1 or CIF 2.0 document `s` enforcing limits `lim`.

     Raises: `ChemError.Error` on syntax, structural, or exceeded `lim`.

     Example: `#version (parseWith ChemLimits.strict "#\\#CIF_2.0\ndata_x\n_a [1 2]\n") = "2.0"` *)
  val parseWith : ChemLimits.limits -> string -> cif_doc

  (* `toString doc` formats `doc` as valid CIF 1.1 or CIF 2.0 text with proper quoting.

     Raises: `ChemError.Error` if a `loop_table` has inconsistent row widths or empty tags.

     Example: `case getString (hd (#blocks (parse (toString (parse "data_a\n_x 'hi there'\n")))), "_x") of SOME "hi there" => true | _ => false` *)
  val toString : cif_doc -> string

  (* `findBlock (doc, name)` returns the first block in `doc` matching `name` case-insensitively.

     Example: `Option.isSome (findBlock (parse "data_1CRN\n_a 1\n", "1crn"))` *)
  val findBlock : cif_doc * string -> block option

  (* `getTag (blk, tag)` looks up `TagItem` matching `tag` case-insensitively in `blk`.

     Example: `getTag (hd (#blocks (parse "data_x\n_Cell.Length_A 10.0\n")), "_cell.length_a") = SOME (VScalar "10.0")` *)
  val getTag : block * string -> value option

  (* `getString (blk, tag)` looks up `tag` in `blk` and extracts a scalar string if applicable.

     Example: `getString (hd (#blocks (parse "data_x\n_title 'hello'\n")), "_title") = SOME "hello"` *)
  val getString : block * string -> string option

  (* `getReal (blk, tag)` looks up `tag` in `blk` and parses a real, stripping any `(su)` suffix.

     Example: `case getReal (hd (#blocks (parse "data_x\n_a 5.4307(2)\n")), "_a") of SOME r => Real.abs (r - 5.4307) < 1e~6 | NONE => false` *)
  val getReal : block * string -> real option

  (* `getInt (blk, tag)` looks up `tag` in `blk` and parses a 31-bit-safe integer if valid.

     Example: `getInt (hd (#blocks (parse "data_x\n_z 4\n")), "_z") = SOME 4` *)
  val getInt : block * string -> int option

  (* `findLoop (blk, tagOrPrefix)` finds the first `loop_` in `blk` matching `tagOrPrefix` case-insensitively.

     Matches exact tag names first, then falls back to tag-prefix matching.

     Example: `Option.isSome (findLoop (hd (#blocks (parse "data_x\nloop_\n_atom_site.id\n_atom_site.label\n1 CA\n")), "_atom_site."))` *)
  val findLoop : block * string -> loop_table option

  (* `loopColumnIndex (tbl, tag)` returns the 0-based column index of `tag` in `tbl`, ignoring case.

     Example: `case findLoop (hd (#blocks (parse "data_x\nloop_\n_a\n_b\n1 2\n")), "_a") of SOME t => loopColumnIndex (t, "_B") = SOME 1 | NONE => false` *)
  val loopColumnIndex : loop_table * string -> int option

  (* `valueToString v` extracts the string from `VScalar`, returning `NONE` for `?`, `.`, lists, or tables.

     Example: `valueToString VUnknown = NONE andalso valueToString (VScalar "abc") = SOME "abc"` *)
  val valueToString : value -> string option

  (* `valueToReal v` parses a `VScalar` real number, stripping standard uncertainty `(digits)`.

     Example: `case valueToReal (VScalar "5.4307(2)") of SOME r => Real.abs (r - 5.4307) < 1e~6 | NONE => false` *)
  val valueToReal : value -> real option

  (* `valueToInt v` parses a `VScalar` integer, returning `NONE` on non-integers or overflow.

     Example: `valueToInt (VScalar "-42") = SOME ~42 andalso valueToInt VInapplicable = NONE` *)
  val valueToInt : value -> int option
end
