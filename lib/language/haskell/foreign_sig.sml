(* Haskell 2010's foreign declarations as rhc reads them (the Report's
   chapter 8; the haskell2010 roadmap's M15, D27, D28 and D32): the calling
   conventions rhc compiles, an import's entity (8.5.1), and the basic
   foreign types (8.4.2) with the codes RuneForeign passes them by
   (lib/basis/rune_foreign_sig.sml).

   The renamer refuses what rhc does not compile (`read`), with D7's "not
   supported by rhc" where the Report allows an implementation to leave a
   convention or a form out: a `foreign export` (D28), a convention other
   than `ccall`, and `stdcall` on a target without it (D27's (i)). The
   checker and HsLint each hold 8.4.2's rule over the basic types named
   here (D32); the desugarer makes an import's Core over CorePrimFfi.

   Area: Compiler and languages *)
signature HS_FOREIGN =
sig
  (* A calling convention rhc compiles: `ccall`, and `stdcall` where the
     target has it, x86 Windows (8.4.1, 8.5.2; D27's (i)). *)
  datatype convention = CCall | StdCall

  (* An import's entity (8.5.1): a C function or object by its symbol,
     `dynamic` or `wrapper`.

     A static entity is a C function, or with `&` the address of a C
     object, by its symbol, its header named or not; `dynamic` is a call
     of a function pointer; `wrapper`, a function pointer made of a
     Haskell function. *)
  datatype entity =
      Static of {header : string option, symbol : string, address : bool}
    | Dynamic
    | Wrapper

  (* What `read` makes of a declaration: an import rhc compiles, or the
     text of its refusal. *)
  datatype reading = Import of convention * entity | Refused of string

  (* `read {export, convention, entity, var}` reads a foreign declaration
     of the variable `var`.

     `var` is its name as written, `convention` its convention as
     written, and `entity` its entity's string where it has one. An
     import whose entity is left out is the static import of the C
     function named as the variable (8.5.1). The safety, `safe` or
     `unsafe`, changes nothing (D27: a callback runs during the call
     either way). *)
  val read : {export : bool, convention : string, entity : string option, var : string} -> reading

  (* `ofDecl {export, callconv, entity, var}` is `read` of a foreign
     declaration's tree, its entity's string by its code points.

     The renamer, the checker, HsLint and the desugarer read it alike. *)
  val ofDecl : {export : bool, callconv : HsAst.name, entity : HsAst.lit option, var : HsAst.name} -> reading

  (* `abi c` is RuneForeign's ABI of the convention: 0 the target's, 1
     x86 Windows' stdcall. *)
  val abi : convention -> int

  (* A basic foreign type (8.4.2), as a value of it is passed. *)
  datatype basic =
      Integral of {code : int, signed : bool}   (* `Int`, the `IntN` and the `WordN` *)
    | Floating of int                          (* `Float` (9) and `Double` (10) *)
    | Character                                (* `Char`: an unsigned 32 bits, its code point *)
    | Boolean                                  (* `Bool`: a C int, 0 or 1 (8.6's HsBool) *)
    | Pointer                                  (* `Ptr a`, `FunPtr a` and `StablePtr a` *)

  (* `code b` is RuneForeign's type code of `b`: 1 to 8 the integers of 8
     to 64 bits, signed and unsigned in turn, 9 float, 10 double, 11 a
     pointer. *)
  val code : basic -> int

  (* `prelude` is the names of the Prelude's basic types: `Char`, `Int`,
     `Double`, `Float` and `Bool`. `preludeBasic n` is the basic type of
     the Prelude's type `n`. *)
  val prelude : string list
  val preludeBasic : string -> basic option

  (* `libraryBasic (m, n)` is the basic type of the type `n` that the
     library's module `m` defines.

     They are `Ptr` and `FunPtr`, which PreludeRuntime2010 defines and
     Foreign.Ptr exports (M15), `StablePtr`, Foreign.StablePtr's, passed
     as an address too (M16), and the `IntN` and `WordN` of Data.Int and
     Data.Word (M14), `Word64` PreludeRuntime2010's, which Data.Word
     exports. The checker and HsLint pass an integral one only where an
     Int holds it, which `Int64` and `Word64` it does not (64 bits); an
     `&` import's type is a `Ptr` or a `FunPtr`, not a `StablePtr`
     (8.5.1). *)
  val libraryBasic : string * string -> basic option
end
