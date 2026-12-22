(* Frozen SML support layer loader, `ClVal` `Ty.bindDatatypeDirect` ABI binder,
   ABI symbol index, and cross-unit linker for compiled `rlisp` programs
   (`bin/rlisp.support.layer`, optional `bin/rlisp.eval.layer`, and
   `bin/rlisp.stdlib.layer`; docs/plans/language/lisp.md, D7, D11, M7, M8).

   Area: Compiler and languages *)
signature CL_SUPPORT_ABI =
sig
  (* ---- Types and exceptions ---- *)

  (* Raised when a layer manifest, unit file, or target fingerprint is invalid. *)
  exception SupportError of string

  (* Indexed exported runtime symbol from a precompiled `.rbu` layer. *)
  type symbol = {
    name : string,
    key : Link.key,
    arity : int,
    paramReps : int list,
    resultRep : int
  }

  (* Loaded bytecode unit layer for a specific target (`registers` or `stack`). *)
  type layer

  (* `Mid` `Ty.ty` handles bound via `Ty.bindDatatypeDirect` matching `ClVal`. *)
  type cl_types = {
    clOpaqueTy : Ty.ty,
    clRealTy : Ty.ty,
    clFunTy : Ty.ty,
    clTy : Ty.ty
  }

  (* `Mid` `Ty.ty` handles for `ClVal` arrays, data vectors, and helper options. *)
  type cl_array_types = {
    arrTy : Ty.ty,
    arrDataTy : Ty.ty,
    arrElemTy : Ty.ty,
    intOptTy : Ty.ty,
    arrOptTy : Ty.ty,
    realsTy : Ty.ty
  }

  (* ---- Alphabetical constructor tag constants matching `ClVal` ---- *)

  (* `cl_real` constructor tags (`0..4`). *)
  val tagRealBig : int
  val tagRealDoubleFloat : int
  val tagRealFix : int
  val tagRealRatio : int
  val tagRealSingleFloat : int

  (* `cl_fun` constructor tags (`0..6`). *)
  val tagFun0 : int
  val tagFun1 : int
  val tagFun2 : int
  val tagFun3 : int
  val tagFun4 : int
  val tagFunN : int
  val tagFunNamed : int

  (* `cl_array_elem_type` constructor tags (`0..5`). *)
  val tagArrElemBit : int
  val tagArrElemChar : int
  val tagArrElemDFloat : int
  val tagArrElemNil : int
  val tagArrElemT : int
  val tagArrElemU8 : int

  (* `cl_array_data` constructor tags (`0..5`). *)
  val tagArrDataBit : int
  val tagArrDataChar : int
  val tagArrDataDFloat : int
  val tagArrDataNil : int
  val tagArrDataT : int
  val tagArrDataU8 : int

  (* `cl_val` constructor tags (`0..21`). *)
  val tagValArr : int
  val tagValBignum : int
  val tagValChar : int
  val tagValClos : int
  val tagValComplex : int
  val tagValCons : int
  val tagValDFloat : int
  val tagValFixnum : int
  val tagValFun : int
  val tagValHashTab : int
  val tagValNil : int
  val tagValPathname : int
  val tagValPkg : int
  val tagValRandomState : int
  val tagValRat : int
  val tagValReadtable : int
  val tagValRestart : int
  val tagValSFloat : int
  val tagValStream : int
  val tagValStruct : int
  val tagValSym : int
  val tagValUnbound : int

  (* `registerClTypes ()` registers `cl_opaque`, `cl_real`, `cl_fun`, `cl_array`,
     and `cl_val` in Rune's `Ty` table via `Ty.bindDatatypeDirect`. *)
  val registerClTypes : unit -> cl_types

  (* `arrayTypesOf ct` extracts the registered array `Ty.ty` handles from `ct`. *)
  val arrayTypesOf : cl_types -> cl_array_types

  (* ---- Loading and constructing layers ---- *)

  (* `empty tgt` returns an empty layer for target `tgt` (`"registers"` or `"stack"`). *)
  val empty : string -> layer

  (* `fromUnits (fp, us)` indexes preloaded units `us` with instruction-set fingerprint `fp`. *)
  val fromUnits : int * Link.unitCode list -> layer

  (* `loadFiles paths` reads `.rbu` unit files `paths` and verifies matching fingerprints. *)
  val loadFiles : string list -> layer

  (* `loadDir dir` reads the `units` manifest inside `dir` and loads all listed `.rbu` files. *)
  val loadDir : string -> layer

  (* `loadBundle spec` loads required `supportDir` and optional `evalDir`/`stdlibDir`, verifying fingerprint parity. *)
  val loadBundle : {
    supportDir : string,
    evalDir : string option,
    stdlibDir : string option
  } -> {
    support : layer,
    eval : layer option,
    stdlib : layer option
  }

  (* `merge (a, b)` combines two layers sharing the same instruction-set fingerprint. *)
  val merge : layer * layer -> layer

  (* ---- Inspecting symbols and units ---- *)

  (* `target l` returns `"registers"` or `"stack"`. *)
  val target : layer -> string

  (* `fingerprint l` returns the instruction-set fingerprint of `l`. *)
  val fingerprint : layer -> int

  (* `units l` returns the ordered list of `Link.unitCode` modules in `l`. *)
  val units : layer -> Link.unitCode list

  (* `symbols l` returns all exported ABI symbols indexed from `l`. *)
  val symbols : layer -> symbol list

  (* `find (l, name)` looks up exported ABI symbol `name` in `l` (preferring arity 1). *)
  val find : layer * string -> symbol option

  (* `findWithArity (l, name, arity)` looks up exported ABI symbol `name` with `arity`. *)
  val findWithArity : layer * string * int -> symbol option

  (* `findAll (l, name)` returns all exported symbols named `name` in `l`. *)
  val findAll : layer * string -> symbol list

  (* `formatManifest l` formats the deterministic ABI symbol table of `l`. *)
  val formatManifest : layer -> string

  (* `writeManifest (l, path)` writes `formatManifest l` to `path`. *)
  val writeManifest : layer * string -> unit

  (* ---- Linking ---- *)

  (* `linkProgram spec` links support, optional eval/stdlib, and compiled Lisp units via `Link.program`. *)
  val linkProgram : {
    supportUnits : Link.unitCode list,
    evalUnits : Link.unitCode list,
    stdlibUnits : Link.unitCode list,
    lispUnits : Link.unitCode list,
    target : string
  } -> Code.program

  (* `linkWithSupport spec` links all layers and writes a standalone `.rbc` executable to `out`. *)
  val linkWithSupport : {
    supportUnits : Link.unitCode list,
    evalUnits : Link.unitCode list,
    stdlibUnits : Link.unitCode list,
    lispUnits : Link.unitCode list,
    target : string,
    out : string
  } -> unit
end
