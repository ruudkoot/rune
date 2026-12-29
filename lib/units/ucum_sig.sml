(* Unified Code for Units of Measure (UCUM v2.1) parser, validator, formatter,
   canonicalizer, and non-linear special unit evaluator.

   Implements Regenstrief Institute / ISO 11240 UCUM v2.1 over the
   demand-loaded `ucum-essence.xml` table.

   Area: Science and engineering *)
signature UCUM =
sig
  (* UCUM code sensitivity mode. *)
  datatype code_mode =
      CaseSensitive   (* Official UCUM `c/s` case-sensitive syntax (recommended default). *)
    | CaseInsensitive (* Official UCUM `c/i` case-insensitive syntax. *)

  (* Curly-brace annotation preserved alongside a parsed UCUM expression (e.g., `{RBC}`, `{beats}`). *)
  type annotation = {
    text : string,
    position : int
  }

  (* Parsed UCUM expression carrying the resolved `Unit.t`, any `{annotations}`, and optional `[arbitrary]` unit marker. *)
  type parsed = {
    unit : Unit.t,
    annotations : annotation list,
    arbitrary : string option,
    canonicalCode : string
  }

  (* Supported UCUM specification version (`"2.1"`). *)
  val ucumVersion : string

  (* `parse code` parses a case-sensitive UCUM v2.1 unit expression under `UnitLimits.default`. *)
  val parse : string -> parsed

  (* `parseWith {mode, limits} code` parses a UCUM expression using `mode` and DoS `limits`. *)
  val parseWith : {mode : code_mode, limits : UnitLimits.t} -> string -> parsed

  (* `parseQuantity text` parses `"value ucum_code"` into a `Quantity.t` (or raises on affine/special non-linear units). *)
  val parseQuantity : string -> Quantity.t

  (* `validate {mode} code` returns `NONE` when `code` is valid UCUM v2.1, or `SOME detail` on syntax/semantic errors. *)
  val validate : {mode : code_mode} -> string -> UnitError.detail option

  (* `format {mode} u` formats `u` as a UCUM v2.1 expression in `mode`. *)
  val format : {mode : code_mode} -> Unit.t -> string

  (* `formatCanonical u` formats `u` reduced to the seven UCUM canonical base units (`m`, `g`, `s`, `rad`, `K`, `C`, `cd`). *)
  val formatCanonical : Unit.t -> {factor : real, code : string}

  (* `isCommensurable (codeA, codeB)` checks official UCUM commensurability between two UCUM expressions (ignoring annotations and ISO kinds). *)
  val isCommensurable : string * string -> bool

  (* `convert {value, fromCode, toCode}` converts `value` between two commensurable UCUM codes.

     Supports all 21 UCUM special non-linear units (`Cel`, `[degF]`, `[degRe]`, `[pH]`, `B`, `B[SPL]`, `B[V]`, `B[W]`, `Np`, `bit_s`, `[p'diop]`, `%[slope]`, `[mesh_i]`, `[Ch]`, etc.). *)
  val convert : {value : real, fromCode : string, toCode : string} -> real

  (* `isSpecialCode code` returns `true` iff `code` denotes a UCUM non-linear special unit. *)
  val isSpecialCode : string -> bool

  (* `specialUnitIds ()` returns the sorted list of all 21 built-in UCUM special unit codes. *)
  val specialUnitIds : unit -> string list
end
