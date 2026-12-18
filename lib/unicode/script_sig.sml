(* Unicode UAX #24 Script, Script_Extensions, Arabic Joining_Type, and
   Unicode Blocks property lookups and script-run resolution.

   Area: Text and terminals *)
signature SCRIPT =
sig
  (* The version of Unicode whose tables are embedded.

     Example: `Script.version = "18.0.0"` *)
  val version : string

  (* Arabic/Syriac/NKo/etc. `Joining_Type` property values (UAX #44). *)
  datatype joining_type =
      JoinU (* Non_Joining *)
    | JoinC (* Join_Causing *)
    | JoinT (* Transparent *)
    | JoinL (* Left_Joining *)
    | JoinR (* Right_Joining *)
    | JoinD (* Dual_Joining *)

  (* `script cp` returns the raw UAX #24 `Script` property of `cp` as its
     4-character ISO 15924 code (`"Zzzz"` outside `0..0x10FFFF` or Unknown).

     Example: `Script.script 0x41 = "Latn" andalso Script.script 0x0633 = "Arab"` *)
  val script : int -> string

  (* `scriptExtensions cp` returns the sorted list of ISO 15924 4-character
     `Script_Extensions` codes of `cp` (`[script cp]` when no explicit
     extension entry exists).

     Example: `Script.scriptExtensions 0x0640 = ["Adlm", "Arab", "Mand", "Mani", "Ougr", "Phlp", "Rohg", "Sogd", "Syrc"]` *)
  val scriptExtensions : int -> string list

  (* `resolveScripts cps` resolves Common (`Zyyy`), Inherited (`Zinh`), and
     Unknown (`Zzzz`) scripts across a single directional run of code points.

     Brackets are paired according to UAX #9.

     Example: `Script.resolveScripts (Vector.fromList [0x03B1, 0x20, 0x03B2]) = Vector.fromList ["Grek", "Grek", "Grek"]` *)
  val resolveScripts : int vector -> string vector

  (* `joiningType cp` returns the UCD `Joining_Type` of `cp` (`JoinU` outside
     `0..0x10FFFF` or Non_Joining).

     Example: `Script.joiningType 0x0628 = Script.JoinD andalso Script.joiningType 0x61 = Script.JoinU` *)
  val joiningType : int -> joining_type

  (* `block cp` returns `SOME name` with the canonical Blocks.txt block name
     containing `cp`, or `NONE` if `cp` has `No_Block` or is out of range.

     Example: `Script.block 0x41 = SOME "Basic Latin"` *)
  val block : int -> string option

  (* `blockRange name` looks up a Unicode block by name (UAX #44 LM2 matching),
     returning its inclusive `(lo, hi)` code-point range.

     Casing, whitespace, hyphens, and underscores are ignored when matching.

     Example: `Script.blockRange "Latin-1 Supplement" = SOME (0x0080, 0x00FF)` *)
  val blockRange : string -> (int * int) option

  (* `blocks ()` returns the sorted vector of all Unicode blocks as
     `(name, lo, hi)`.

     Example: `Vector.length (Script.blocks ()) > 300` *)
  val blocks : unit -> (string * int * int) vector
end
