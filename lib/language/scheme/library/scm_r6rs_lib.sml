(* R6RS `(library ...)` and top-level program support for `ScmLibrary`
   (docs/plans/language/scheme.md, D6, D10, M18).

   Implements R6RS §7.1 library syntax and version/sub-version reference
   matching, R6RS `(export (rename (internal external) ...))` and
   `(import (for ... run | expand | (meta N)))` specifications, strict
   `<definition> ... <expression> ...` library body ordering, prohibition
   on mutating (`set!`) imported or exported bindings, built-in `(rnrs ...)`
   fallback exports, and expand-time VM dependency initialization.

   Area: Languages *)
signature SCM_R6RS_LIB =
sig
  (* ---- Exceptions and IR types ---- *)

  (* Raised on malformed R6RS library syntax, version mismatches, immutability
     violations, or invalid library body definition ordering. *)
  exception LibraryError of ScmSource.span * string

  (* Canonical library name components, e.g. `["rnrs", "base"]`. *)
  type lib_name = string list

  (* Exact non-negative integer library version components, e.g. `[6]`. *)
  type version = int list

  (* Sub-version constraint predicate for R6RS version references. *)
  datatype sub_ver_ref =
      SubVerExact of int
    | SubVerGe of int
    | SubVerLe of int
    | SubVerAnd of sub_ver_ref list
    | SubVerOr of sub_ver_ref list
    | SubVerNot of sub_ver_ref

  (* Library version constraint (`VerAny` when omitted; R6RS predicates otherwise). *)
  datatype version_ref =
      VerAny
    | VerExact of int list
    | VerSub of sub_ver_ref list
    | VerAnd of version_ref list
    | VerOr of version_ref list
    | VerNot of version_ref

  (* Export declaration item (`id` or `(rename internal external)`). *)
  datatype export_spec =
      ExportId of {name : string, span : ScmSource.span}
    | ExportRename of {internal : string, external : string, span : ScmSource.span}

  (* Composable phased import set shared with `ScmLibrary`. *)
  datatype import_set =
      ImpLib of {name : lib_name, verRef : version_ref, span : ScmSource.span}
    | ImpOnly of import_set * string list * ScmSource.span
    | ImpExcept of import_set * string list * ScmSource.span
    | ImpPrefix of import_set * string * ScmSource.span
    | ImpRename of import_set * (string * string) list * ScmSource.span
    | ImpFor of import_set * int list * ScmSource.span

  (* Parsed library definition IR shared by R7RS and R6RS. *)
  type library_def = {
    name : lib_name,
    version : version option,
    exports : export_spec list,
    imports : import_set list,
    body : ScmSyntaxObj.stx list,
    isR6rs : bool,
    sourceFile : string,
    span : ScmSource.span
  }

  (* Built-in/pre-registered library descriptor. *)
  type builtin_lib = {
    name : lib_name,
    version : version option,
    exports : ScmExpand.exported_binding list
  }

  (* ---- Formatting and path helpers ---- *)

  (* `validPathPart s` returns `true` iff `s` is safe as a single library path segment. *)
  val validPathPart : string -> bool

  (* `libNameToString name` formats `name` as `"(a b ...)"`. *)
  val libNameToString : lib_name -> string

  (* `libNameEq (a, b)` returns `true` iff `a` and `b` denote the same library name. *)
  val libNameEq : lib_name * lib_name -> bool

  (* `libNameKey name` returns a collision-free canonical string key for `name`. *)
  val libNameKey : lib_name -> string

  (* `versionToString ver` formats `ver` as `"(1 2 ...)"`. *)
  val versionToString : version -> string

  (* ---- Version parsing and matching ---- *)

  (* `parseSubVerRef stx` parses an R6RS `<sub-version reference>`.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseSubVerRef : ScmSyntaxObj.stx -> sub_ver_ref

  (* `parseVersionRef stx` parses an R6RS `<version reference>`.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseVersionRef : ScmSyntaxObj.stx -> version_ref

  (* `versionMatches (verOpt, verRef)` returns `true` iff `verOpt` satisfies `verRef`,
     treating `NONE` identically to `SOME []` per R6RS §7.1. *)
  val versionMatches : version option * version_ref -> bool

  (* ---- Library names, export specs, and import specs ---- *)

  (* `parseLibName stx` parses a library name without a trailing version.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseLibName : ScmSyntaxObj.stx -> lib_name

  (* `parseLibNameAndVersion (allowVer, stx)` parses `(name ... [(ver)])`.

     Raises: `LibraryError` if `stx` is malformed or includes a version when `allowVer = false`. *)
  val parseLibNameAndVersion : bool * ScmSyntaxObj.stx -> lib_name * version option

  (* `parseLibRefWithVer (allowVer, stx)` parses `<library reference>` `(name ... [(ver-ref)])`.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseLibRefWithVer : bool * ScmSyntaxObj.stx -> lib_name * version_ref

  (* `parseImportLevel stx` parses an R6RS `<import level>` (`run`, `expand`, or `(meta N)`).

     Raises: `LibraryError` if `stx` is invalid. *)
  val parseImportLevel : ScmSyntaxObj.stx -> int

  (* `parseR6rsImportSpec (cfg, stx)` parses an R6RS `<import spec>` enforcing that
     `(for ...)` appears only at the outer level.

     Raises: `LibraryError` if `stx` is malformed. *)
  val parseR6rsImportSpec : ScmDialect.config * ScmSyntaxObj.stx -> import_set

  (* `parseR6rsExportSpecs args` parses R6RS `<export spec>` items (`id` or
     `(rename (internal external) ...)`).

     Raises: `LibraryError` if any spec is malformed. *)
  val parseR6rsExportSpecs : ScmSyntaxObj.stx list -> export_spec list

  (* ---- R6RS library parsing and semantic checks ---- *)

  (* `scanR6rsLibraryName stx` returns `SOME name` if `stx` is an R6RS `(library ...)` form. *)
  val scanR6rsLibraryName : ScmSyntaxObj.stx -> lib_name option

  (* `parseR6rsLibrary (cfg, checkAllowed, sourceFile, stx)` parses an R6RS
     `(library (name ... [(ver)]) (export ...) (import ...) body ...)`.

     Raises: `LibraryError` on malformed syntax or standard segregation violations. *)
  val parseR6rsLibrary :
    ScmDialect.config *
    (ScmSource.span * ScmDialect.config * lib_name -> unit) *
    string *
    ScmSyntaxObj.stx -> library_def

  (* `checkR6rsLibraryBodyOrder (env, pubBindings, bodyForms, rawProg)` verifies
     R6RS §7.1 `<definition> ... <expression> ...` ordering for a library body.

     Raises: `LibraryError` if a definition follows an expression. *)
  val checkR6rsLibraryBodyOrder :
    ScmExpand.env *
    (ScmExpand.exported_binding * int) list *
    ScmSyntaxObj.stx list *
    ScmCore.program -> unit

  (* `checkR6rsImmutability args` verifies that no `set!` mutates an imported
     binding (library or top-level program) or an exported binding (library).

     Raises: `LibraryError` on any mutation of an immutable binding. *)
  val checkR6rsImmutability : {
    isLibrary : bool,
    libName : lib_name,
    span : ScmSource.span,
    exportedStamps : (int * string) list,
    rawProg : ScmCore.program,
    exports : ScmExpand.exported_binding list
  } -> unit

  (* ---- Built-in R6RS libraries and expand-time VM initialization ---- *)

  (* `r6rsBuiltinLibs ()` returns fallback `(rnrs ... (6))` and `(rscheme core)`
     descriptors used when on-disk `.sls` files are absent. *)
  val r6rsBuiltinLibs : unit -> builtin_lib list

  (* `initUnitInExpandEnv (prog, env)` initializes compiled library unit `prog`
     into `env`'s expand-time `ScmInterp` VM. *)
  val initUnitInExpandEnv : ScmCore.program * ScmExpand.env -> ScmExpand.env
end

(* Implements: SCM_R6RS_LIB *)
structure ScmR6rsLib :> SCM_R6RS_LIB =
struct
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure Sc = ScmScopes
  structure Stx = ScmSyntaxObj
  structure C = ScmCore
  structure Ex = ScmExpand

  exception LibraryError of S.span * string

  fun fail (sp : S.span, msg : string) : 'a =
    raise LibraryError (sp, msg)

  type lib_name = string list
  type version = int list

  datatype sub_ver_ref =
      SubVerExact of int
    | SubVerGe of int
    | SubVerLe of int
    | SubVerAnd of sub_ver_ref list
    | SubVerOr of sub_ver_ref list
    | SubVerNot of sub_ver_ref

  datatype version_ref =
      VerAny
    | VerExact of int list
    | VerSub of sub_ver_ref list
    | VerAnd of version_ref list
    | VerOr of version_ref list
    | VerNot of version_ref

  datatype export_spec =
      ExportId of {name : string, span : S.span}
    | ExportRename of {internal : string, external : string, span : S.span}

  datatype import_set =
      ImpLib of {name : lib_name, verRef : version_ref, span : S.span}
    | ImpOnly of import_set * string list * S.span
    | ImpExcept of import_set * string list * S.span
    | ImpPrefix of import_set * string * S.span
    | ImpRename of import_set * (string * string) list * S.span
    | ImpFor of import_set * int list * S.span

  type library_def = {
    name : lib_name,
    version : version option,
    exports : export_spec list,
    imports : import_set list,
    body : Stx.stx list,
    isR6rs : bool,
    sourceFile : string,
    span : S.span
  }

  type builtin_lib = {
    name : lib_name,
    version : version option,
    exports : Ex.exported_binding list
  }

  fun validPathPart (p : string) : bool =
    p <> "" andalso p <> "." andalso p <> ".." andalso
    not (CharVector.exists (fn c => c = #"/" orelse c = #"\\" orelse c = #"\000") p)

  fun libNameToString (name : lib_name) : string =
    "(" ^ String.concatWith " " name ^ ")"

  fun libNameEq (a : lib_name, b : lib_name) : bool = a = b

  fun libNameKey (name : lib_name) : string =
    String.concat (List.map (fn part => Int.toString (String.size part) ^ ":" ^ part) name)

  fun versionToString (ver : version) : string =
    "(" ^ String.concatWith " " (List.map Int.toString ver) ^ ")"

  fun subVerMatches (v : int, svr : sub_ver_ref) : bool =
    case svr of
      SubVerExact n => v = n
    | SubVerGe n => v >= n
    | SubVerLe n => v <= n
    | SubVerAnd xs => List.all (fn x => subVerMatches (v, x)) xs
    | SubVerOr xs => List.exists (fn x => subVerMatches (v, x)) xs
    | SubVerNot x => not (subVerMatches (v, x))

  fun prefixSubMatches ([], _) = true
    | prefixSubMatches (_ :: _, []) = false
    | prefixSubMatches (sv :: svs, v :: vs) =
        subVerMatches (v, sv) andalso prefixSubMatches (svs, vs)

  fun versionMatches (verOpt : version option, verRef : version_ref) : bool =
    let
      val v = Option.getOpt (verOpt, [])
    in
      case verRef of
        VerAny => true
      | VerExact target =>
          let
            fun prefixEq ([], _) = true
              | prefixEq (_ :: _, []) = false
              | prefixEq (a :: ar, b :: br) = a = b andalso prefixEq (ar, br)
          in
            prefixEq (target, v)
          end
      | VerSub svs => prefixSubMatches (svs, v)
      | VerAnd refs => List.all (fn r => versionMatches (verOpt, r)) refs
      | VerOr refs => List.exists (fn r => versionMatches (verOpt, r)) refs
      | VerNot r => not (versionMatches (verOpt, r))
    end

  fun parseNonNegInt (s : Stx.stx) : int option =
    case Stx.syntaxToDatum s of
      Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt z))) =>
        if z >= 0 then
          (SOME (IntInf.toInt z) handle Overflow => NONE)
        else NONE
    | _ => NONE

  fun parseLibNamePart (s : Stx.stx) : string option =
    case Stx.identName s of
      SOME id =>
        if validPathPart id then SOME id
        else fail (Stx.syntaxSourceSpan s, "invalid library name component: " ^ id)
    | NONE =>
        (case parseNonNegInt s of
           SOME n => SOME (Int.toString n)
         | NONE => NONE)

  fun parseLibName (stx : Stx.stx) : lib_name =
    let val sp = Stx.syntaxSourceSpan stx in
      case Stx.syntaxList stx of
        SOME [] => fail (sp, "library name cannot be empty")
      | SOME elems =>
          List.map (fn el =>
            case parseLibNamePart el of
              SOME p => p
            | NONE => fail (Stx.syntaxSourceSpan el, "invalid library name component: " ^ Stx.formatStx el)) elems
      | NONE => fail (sp, "library name must be a proper list: " ^ Stx.formatStx stx)
    end

  fun parseVersionList (stx : Stx.stx) : version =
    let val sp = Stx.syntaxSourceSpan stx in
      case Stx.syntaxList stx of
        SOME elems =>
          List.map (fn el =>
            case parseNonNegInt el of
              SOME n => n
            | NONE => fail (Stx.syntaxSourceSpan el, "library version component must be an exact non-negative integer")) elems
      | NONE => fail (sp, "library version must be a proper list")
    end

  fun parseLibNameAndVersion (allowVer : bool, stx : Stx.stx) : lib_name * version option =
    let val sp = Stx.syntaxSourceSpan stx in
      case Stx.syntaxList stx of
        SOME [] => fail (sp, "library name cannot be empty")
      | SOME elems =>
          let
            val revElems = List.rev elems
            val last = hd revElems
            val init = List.rev (tl revElems)
          in
            case Stx.syntaxList last of
              SOME _ =>
                if not allowVer then
                  fail (Stx.syntaxSourceSpan last, "library version is not supported in r7rs-small")
                else if null init then
                  fail (sp, "library name cannot be empty before version")
                else
                  let
                    val parts =
                      List.map (fn el =>
                        case parseLibNamePart el of
                          SOME p => p
                        | NONE => fail (Stx.syntaxSourceSpan el, "invalid library name component: " ^ Stx.formatStx el)) init
                  in
                    (parts, SOME (parseVersionList last))
                  end
            | NONE => (parseLibName stx, NONE)
          end
      | NONE => fail (sp, "library name must be a proper list: " ^ Stx.formatStx stx)
    end

  fun parseSubVerRef (stx : Stx.stx) : sub_ver_ref =
    let val sp = Stx.syntaxSourceSpan stx in
      case parseNonNegInt stx of
        SOME n => SubVerExact n
      | NONE =>
          case Stx.syntaxList stx of
            SOME (opS :: rest) =>
              (case Stx.identName opS of
                 SOME ">=" =>
                   (case rest of [nS] => (case parseNonNegInt nS of SOME n => SubVerGe n | NONE => fail (sp, ">= expects integer"))
                               | _ => fail (sp, ">= expects 1 argument"))
               | SOME "<=" =>
                   (case rest of [nS] => (case parseNonNegInt nS of SOME n => SubVerLe n | NONE => fail (sp, "<= expects integer"))
                               | _ => fail (sp, "<= expects 1 argument"))
               | SOME "and" => SubVerAnd (List.map parseSubVerRef rest)
               | SOME "or" => SubVerOr (List.map parseSubVerRef rest)
               | SOME "not" =>
                   (case rest of [x] => SubVerNot (parseSubVerRef x)
                               | _ => fail (sp, "not expects 1 argument"))
               | _ => fail (sp, "invalid sub-version reference: " ^ Stx.formatStx stx))
          | _ => fail (sp, "invalid sub-version reference: " ^ Stx.formatStx stx)
    end

  fun parseVersionRef (stx : Stx.stx) : version_ref =
    let val sp = Stx.syntaxSourceSpan stx in
      case Stx.syntaxList stx of
        SOME (opS :: rest) =>
          (case Stx.identName opS of
             SOME "and" => VerAnd (List.map parseVersionRef rest)
           | SOME "or" => VerOr (List.map parseVersionRef rest)
           | SOME "not" =>
               (case rest of [x] => VerNot (parseVersionRef x)
                           | _ => fail (sp, "version not expects 1 argument"))
           | _ => VerSub (List.map parseSubVerRef (opS :: rest)))
      | SOME [] => VerSub []
      | NONE => fail (sp, "invalid version reference: " ^ Stx.formatStx stx)
    end

  fun parseLibRefWithVer (allowVer : bool, stx : Stx.stx) : lib_name * version_ref =
    let val sp = Stx.syntaxSourceSpan stx in
      case Stx.syntaxList stx of
        SOME [] => fail (sp, "library reference cannot be empty")
      | SOME elems =>
          let
            val revElems = List.rev elems
            val last = hd revElems
            val init = List.rev (tl revElems)
          in
            case Stx.syntaxList last of
              SOME _ =>
                if not allowVer then
                  fail (Stx.syntaxSourceSpan last, "version references are only supported in r6rs")
                else if null init then
                  fail (sp, "library reference missing name before version reference")
                else
                  let
                    val parts =
                      List.map (fn el =>
                        case parseLibNamePart el of
                          SOME p => p
                        | NONE => fail (Stx.syntaxSourceSpan el, "invalid library name component: " ^ Stx.formatStx el)) init
                  in
                    (parts, parseVersionRef last)
                  end
            | NONE => (parseLibName stx, VerAny)
          end
      | NONE => fail (sp, "library reference must be a proper list")
    end

  fun parseImportLevel (stx : Stx.stx) : int =
    let val sp = Stx.syntaxSourceSpan stx in
      case Stx.identName stx of
        SOME "run" => 0
      | SOME "expand" => 1
      | _ =>
          case Stx.syntaxList stx of
            SOME [kw, nS] =>
              if Stx.identName kw = SOME "meta" then
                case Stx.syntaxToDatum nS of
                  Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt z))) =>
                    (IntInf.toInt z handle Overflow => fail (sp, "meta phase out of range"))
                | _ => fail (sp, "meta expects an exact integer phase")
              else fail (sp, "invalid import level: " ^ Stx.formatStx stx)
          | _ => fail (sp, "invalid import level: " ^ Stx.formatStx stx)
    end

  fun parseR6rsImportSpec (cfg : D.config, stx : Stx.stx) : import_set =
    let
      val isR6 = (#std cfg = D.R6rs)
      fun expectIdent msg s =
        case Stx.identName s of
          SOME id => id
        | NONE => fail (Stx.syntaxSourceSpan s, msg ^ ": expected identifier")

      fun parseSet (allowFor : bool, s : Stx.stx) : import_set =
        let val sp = Stx.syntaxSourceSpan s in
          case Stx.syntaxList s of
            SOME [] => fail (sp, "import set cannot be empty")
          | SOME (head :: rest) =>
              (case Stx.identName head of
                 SOME "only" =>
                   (case rest of
                      sub :: ids =>
                        ImpOnly (parseSet (false, sub), List.map (expectIdent "only") ids, sp)
                    | [] => fail (sp, "import only requires an import set"))
               | SOME "except" =>
                   (case rest of
                      sub :: ids =>
                        ImpExcept (parseSet (false, sub), List.map (expectIdent "except") ids, sp)
                    | [] => fail (sp, "import except requires an import set"))
               | SOME "prefix" =>
                   (case rest of
                      [sub, pfx] =>
                        ImpPrefix (parseSet (false, sub), expectIdent "prefix" pfx, sp)
                    | _ => fail (sp, "import prefix expects an import set and an identifier"))
               | SOME "rename" =>
                   (case rest of
                      sub :: pairs =>
                        let
                          val renames =
                            List.map (fn p =>
                              case Stx.syntaxList p of
                                SOME [a, b] => (expectIdent "rename" a, expectIdent "rename" b)
                              | _ => fail (Stx.syntaxSourceSpan p, "import rename expects (old new) pairs")) pairs
                        in
                          ImpRename (parseSet (false, sub), renames, sp)
                        end
                    | [] => fail (sp, "import rename requires an import set"))
               | SOME "library" =>
                   if not isR6 then
                     fail (sp, "(library ...) import set is only supported in r6rs mode")
                   else
                     (case rest of
                        [libRefS] =>
                          let val (nm, vref) = parseLibRefWithVer (true, libRefS) in
                            ImpLib {name = nm, verRef = vref, span = sp}
                          end
                      | _ => fail (sp, "(library ...) import set expects 1 argument"))
               | SOME "for" =>
                   if not isR6 then
                     fail (sp, "(for ...) phased import set is only supported in r6rs mode")
                   else if not allowFor then
                     fail (sp, "(for ...) cannot be nested inside import set modifiers")
                   else
                     (case rest of
                        sub :: levels =>
                          ImpFor (parseSet (false, sub), List.map parseImportLevel levels, sp)
                      | [] => fail (sp, "(for ...) requires an import set"))
               | _ =>
                   let val (nm, vref) = parseLibRefWithVer (isR6, s) in
                     ImpLib {name = nm, verRef = vref, span = sp}
                   end)
          | NONE => fail (sp, "import set must be a proper list: " ^ Stx.formatStx s)
        end
    in
      parseSet (true, stx)
    end

  fun parseR6rsExportSpecs (args : Stx.stx list) : export_spec list =
    let
      fun oneSpec (spec : Stx.stx) : export_spec list =
        let val sp = Stx.syntaxSourceSpan spec in
          case Stx.identName spec of
            SOME nm => [ExportId {name = nm, span = sp}]
          | NONE =>
              case Stx.syntaxList spec of
                SOME (kw :: pairs) =>
                  if Stx.identName kw = SOME "rename" then
                    List.map (fn pairS =>
                      let val psp = Stx.syntaxSourceSpan pairS in
                        case Stx.syntaxList pairS of
                          SOME [intId, extId] =>
                            (case (Stx.identName intId, Stx.identName extId) of
                               (SOME i, SOME e) => ExportRename {internal = i, external = e, span = psp}
                             | _ => fail (psp, "export rename expects (internal external) identifier pairs"))
                        | _ => fail (psp, "export rename expects (internal external) identifier pairs")
                      end) pairs
                  else fail (sp, "invalid export specification: " ^ Stx.formatStx spec)
              | _ => fail (sp, "invalid export specification: " ^ Stx.formatStx spec)
        end
    in
      List.concat (List.map oneSpec args)
    end

  fun scanR6rsLibraryName (stx : Stx.stx) : lib_name option =
    case Stx.syntaxList stx of
      SOME (kw :: nameS :: _) =>
        if Stx.identName kw = SOME "library" then
          (SOME (#1 (parseLibNameAndVersion (true, nameS))) handle LibraryError _ => NONE)
        else NONE
    | _ => NONE

  fun parseR6rsLibrary
      (cfg : D.config,
       checkAllowed : S.span * D.config * lib_name -> unit,
       sourceFile : string,
       stx : Stx.stx) : library_def =
    let
      val sp = Stx.syntaxSourceSpan stx
      val () =
        if #std cfg = D.R6rs then ()
        else fail (sp, "library form is only supported in r6rs mode")
      val (nameS, exportS, importS, bodyForms) =
        case Stx.syntaxList stx of
          SOME (kw :: nm :: expF :: impF :: body) =>
            if Stx.identName kw = SOME "library" then (nm, expF, impF, body)
            else fail (sp, "expected R6RS library form")
        | _ => fail (sp, "malformed library form: expected (library name (export ...) (import ...) body ...)")
      val (name, verOpt) = parseLibNameAndVersion (true, nameS)
      val () = checkAllowed (Stx.syntaxSourceSpan nameS, cfg, name)
      val exports =
        case Stx.syntaxList exportS of
          SOME (kw :: specs) =>
            if Stx.identName kw = SOME "export" then parseR6rsExportSpecs specs
            else fail (Stx.syntaxSourceSpan exportS, "library: second subform must be (export ...)")
        | _ => fail (Stx.syntaxSourceSpan exportS, "library: malformed export clause")
      val imports =
        case Stx.syntaxList importS of
          SOME (kw :: specs) =>
            if Stx.identName kw = SOME "import" then
              List.map (fn s => parseR6rsImportSpec (cfg, s)) specs
            else fail (Stx.syntaxSourceSpan importS, "library: third subform must be (import ...)")
        | _ => fail (Stx.syntaxSourceSpan importS, "library: malformed import clause")
    in
      {
        name = name,
        version = verOpt,
        exports = exports,
        imports = imports,
        body = bodyForms,
        isR6rs = true,
        sourceFile = sourceFile,
        span = sp
      }
    end

  fun checkR6rsLibraryBodyOrder
      (env : Ex.env,
       pubBindings : (Ex.exported_binding * int) list,
       bodyForms : Stx.stx list,
       rawProg : C.program) : unit =
    let
      val hasUninitLet =
        case #init rawProg of
          C.Let ((_, C.PrimOp ("$uninit", [], _)) :: _, _) => true
        | _ => false
      val () =
        if hasUninitLet then
          fail (case bodyForms of f :: _ => Stx.syntaxSourceSpan f | [] => S.noSpan,
                "definition not allowed after expression in R6RS library body")
        else ()

      val phase0Map : Ex.exported_target StringMap.map =
        List.foldl (fn ((b, sh), m) =>
          if #phase b + sh = 0 then StringMap.insert (m, #name b, #target b)
          else m) StringMap.empty pubBindings

      val seenExpr = ref false
      val localMacros : StringSet.set ref = ref StringSet.empty

      fun recordDefSyntax (args : Stx.stx list) : unit =
        case args of
          id :: _ =>
            (case Stx.identName id of
               SOME nm => localMacros := StringSet.add (!localMacros, nm)
             | NONE => ())
        | [] => ()

      fun checkForm (depth : int, s : Stx.stx) : unit =
        let val fsp = Stx.syntaxSourceSpan s in
          case Stx.syntaxPair s of
            SOME (opS, argsS) =>
              (case Stx.identName opS of
                 SOME nm =>
                   if StringSet.member (!localMacros, nm) then ()
                   else
                     (case StringMap.find (phase0Map, nm) of
                        SOME (Ex.ExpCore "begin") =>
                          (case Stx.syntaxList argsS of
                             SOME subs => List.app (fn sub => checkForm (depth, sub)) subs
                           | NONE => ())
                      | SOME (Ex.ExpCore "define") =>
                          if !seenExpr then
                            fail (fsp, "definition not allowed after expression in R6RS library body")
                          else ()
                      | SOME (Ex.ExpCore "define-syntax") =>
                          if !seenExpr then
                            fail (fsp, "define-syntax not allowed after expression in R6RS library body")
                          else
                            (case Stx.syntaxList argsS of
                               SOME args => recordDefSyntax args
                             | NONE => ())
                      | SOME (Ex.ExpCore "let-syntax") =>
                          (case Stx.syntaxList argsS of
                             SOME (bindsS :: subs) =>
                               let
                                 val prev = !localMacros
                                 val () =
                                   case Stx.syntaxList bindsS of
                                     SOME ps =>
                                       List.app (fn p =>
                                         case Stx.syntaxList p of
                                           SOME (id :: _) =>
                                             (case Stx.identName id of
                                                SOME bnm => localMacros := StringSet.add (!localMacros, bnm)
                                              | NONE => ())
                                         | _ => ()) ps
                                   | NONE => ()
                                 val () = List.app (fn sub => checkForm (depth, sub)) subs
                               in
                                 localMacros := prev
                               end
                           | _ => ())
                      | SOME (Ex.ExpCore "letrec-syntax") =>
                          (case Stx.syntaxList argsS of
                             SOME (bindsS :: subs) =>
                               let
                                 val prev = !localMacros
                                 val () =
                                   case Stx.syntaxList bindsS of
                                     SOME ps =>
                                       List.app (fn p =>
                                         case Stx.syntaxList p of
                                           SOME (id :: _) =>
                                             (case Stx.identName id of
                                                SOME bnm => localMacros := StringSet.add (!localMacros, bnm)
                                              | NONE => ())
                                         | _ => ()) ps
                                   | NONE => ()
                                 val () = List.app (fn sub => checkForm (depth, sub)) subs
                               in
                                 localMacros := prev
                               end
                           | _ => ())
                      | SOME (Ex.ExpMacro _) =>
                          if depth > 64 then ()
                          else
                            let
                              val (s', expanded) = Ex.expand1 (env, s) handle Ex.ExpandError _ => (s, false)
                            in
                              if expanded then checkForm (depth + 1, s')
                              else seenExpr := true
                            end
                      | SOME _ => seenExpr := true
                      | NONE => seenExpr := true)
               | NONE => seenExpr := true)
          | NONE => seenExpr := true
        end
    in
      List.app (fn f => checkForm (0, f)) bodyForms
    end

  fun checkR6rsImmutability {
        isLibrary : bool,
        libName : lib_name,
        span : S.span,
        exportedStamps : (int * string) list,
        rawProg : C.program,
        exports : Ex.exported_binding list
      } : unit =
    let
      val expStampMap : string IntMap.map =
        List.foldl (fn ((st, nm), m) => IntMap.insert (m, st, nm)) IntMap.empty exportedStamps

      fun checkNoSetGlobal (e : C.core_exp) : unit =
        case e of
          C.SetGlobal (lib, _, rhs) =>
            if #libPath lib <> ["$expand"] then
              fail (span, "set!: cannot mutate imported binding \"" ^ #name lib ^ "\"")
            else
              checkNoSetGlobal rhs
        | C.Lam {clauses, ...} => List.app (fn (_, _, b) => checkNoSetGlobal b) clauses
        | C.App (f, args, _) => (checkNoSetGlobal f; List.app checkNoSetGlobal args)
        | C.If (c, t, f) => (checkNoSetGlobal c; checkNoSetGlobal t; checkNoSetGlobal f)
        | C.Begin es => List.app checkNoSetGlobal es
        | C.Let (bs, b) => (List.app (checkNoSetGlobal o #2) bs; checkNoSetGlobal b)
        | C.LetrecStar (bs, b) => (List.app (checkNoSetGlobal o #2) bs; checkNoSetGlobal b)
        | C.PrimOp (_, args, _) => List.app checkNoSetGlobal args
        | C.CallCC (f, _) => checkNoSetGlobal f
        | C.Values es => List.app checkNoSetGlobal es
        | C.CallWithValues (p, c, _) => (checkNoSetGlobal p; checkNoSetGlobal c)
        | C.DynamicWind (b, t, a, _) => (checkNoSetGlobal b; checkNoSetGlobal t; checkNoSetGlobal a)
        | C.WithExnHandler (h, t, _) => (checkNoSetGlobal h; checkNoSetGlobal t)
        | C.Raise (ex, _) => checkNoSetGlobal ex
        | C.RaiseContinuable (ex, _) => checkNoSetGlobal ex
        | C.SetVar (_, rhs) => checkNoSetGlobal rhs
        | C.Lit _ => ()
        | C.Var _ => ()
        | C.Global _ => ()

      fun checkNoSetVarInExp (e : C.core_exp) : unit =
        case e of
          C.SetVar (st, rhs) =>
            (case IntMap.find (expStampMap, st) of
               SOME nm =>
                 fail (span, "set!: cannot mutate exported binding \"" ^ nm ^
                             "\" in library " ^ libNameToString libName)
             | NONE => checkNoSetVarInExp rhs)
        | C.SetGlobal (_, _, rhs) => checkNoSetVarInExp rhs
        | C.Lam {clauses, ...} => List.app (fn (_, _, b) => checkNoSetVarInExp b) clauses
        | C.App (f, args, _) => (checkNoSetVarInExp f; List.app checkNoSetVarInExp args)
        | C.If (c, t, f) => (checkNoSetVarInExp c; checkNoSetVarInExp t; checkNoSetVarInExp f)
        | C.Begin es => List.app checkNoSetVarInExp es
        | C.Let (bs, b) => (List.app (checkNoSetVarInExp o #2) bs; checkNoSetVarInExp b)
        | C.LetrecStar (bs, b) => (List.app (checkNoSetVarInExp o #2) bs; checkNoSetVarInExp b)
        | C.PrimOp (_, args, _) => List.app checkNoSetVarInExp args
        | C.CallCC (f, _) => checkNoSetVarInExp f
        | C.Values es => List.app checkNoSetVarInExp es
        | C.CallWithValues (p, c, _) => (checkNoSetVarInExp p; checkNoSetVarInExp c)
        | C.DynamicWind (b, t, a, _) => (checkNoSetVarInExp b; checkNoSetVarInExp t; checkNoSetVarInExp a)
        | C.WithExnHandler (h, t, _) => (checkNoSetVarInExp h; checkNoSetVarInExp t)
        | C.Raise (ex, _) => checkNoSetVarInExp ex
        | C.RaiseContinuable (ex, _) => checkNoSetVarInExp ex
        | C.Lit _ => ()
        | C.Var _ => ()
        | C.Global _ => ()

      val () = checkNoSetGlobal (#init rawProg)
      val () =
        List.app (fn {name, target, ...} =>
          if name = "\000unit_init" then ()
          else
            case target of
              Ex.ExpMacro {transformer, ...} => checkNoSetGlobal (#init transformer)
            | _ => ()) exports

      val () =
        if isLibrary andalso not (IntMap.isEmpty expStampMap) then
          let
            val () =
              case #init rawProg of
                C.LetrecStar (recBinds, exprSeq) =>
                  (List.app (checkNoSetVarInExp o #2) recBinds;
                   checkNoSetVarInExp exprSeq)
              | C.Let (_, seqExp) =>
                  let
                    val steps = case seqExp of C.Begin xs => xs | x => [x]
                    val seenInit : IntSet.set ref = ref IntSet.empty
                    fun checkStep (C.SetVar (st, rhs)) =
                          (checkNoSetVarInExp rhs;
                           case IntMap.find (expStampMap, st) of
                             SOME nm =>
                               if IntSet.member (!seenInit, st) then
                                 fail (span, "set!: cannot mutate exported binding \"" ^ nm ^
                                             "\" in library " ^ libNameToString libName)
                               else
                                 seenInit := IntSet.add (!seenInit, st)
                           | NONE => ())
                      | checkStep other = checkNoSetVarInExp other
                  in
                    List.app checkStep steps
                  end
              | other => checkNoSetVarInExp other
          in
            List.app (fn {name, target, ...} =>
              if name = "\000unit_init" then ()
              else
                case target of
                  Ex.ExpMacro {transformer, ...} => checkNoSetVarInExp (#init transformer)
                | _ => ()) exports
          end
        else ()
    in
      ()
    end

  val cachedR6rsBuiltins : builtin_lib list option ref = ref NONE

  fun dedupLastExports (bs : Ex.exported_binding list) : Ex.exported_binding list =
    let
      val revSeen : StringSet.set ref = ref StringSet.empty
      fun key (b : Ex.exported_binding) = Int.toString (#phase b) ^ ":" ^ #name b
    in
      List.rev (List.filter (fn b =>
        let val k = key b in
          if StringSet.member (!revSeen, k) then false
          else (revSeen := StringSet.add (!revSeen, k); true)
        end) (List.rev bs))
    end

  fun r6rsBuiltinLibs () : builtin_lib list =
    case !cachedR6rsBuiltins of
      SOME bs => bs
    | NONE =>
        let
          val core0 = dedupLastExports (Ex.r6rsCoreExports ())
          val basePhase1Names = ["syntax-rules", "identifier-syntax", "...", "_", "set!"]
          val base1 : Ex.exported_binding list =
            List.map (fn nm => {name = nm, phase = 1, scopes = Sc.empty, target = Ex.ExpCore nm})
              basePhase1Names
          val baseExports = dedupLastExports (core0 @ base1)
          val scExports0 = dedupLastExports (Ex.r6rsSyntaxCaseExports ())
          val scExports1 : Ex.exported_binding list =
            List.map (fn {name, phase, scopes, target} =>
              {name = name, phase = phase + 1, scopes = scopes, target = target}) scExports0
          val core1 : Ex.exported_binding list =
            List.map (fn {name, phase, scopes, target} =>
              {name = name, phase = phase + 1, scopes = scopes, target = target}) core0
          val ctrlExports : Ex.exported_binding list =
            List.map (fn nm => {name = nm, phase = 0, scopes = Sc.empty, target = Ex.ExpCore nm})
              ["when", "unless", "do", "case-lambda"]
          val rnrsAllExports = dedupLastExports (core0 @ base1 @ core1 @ scExports1)
          val bs : builtin_lib list = [
            {name = ["rnrs", "base"], version = SOME [6], exports = baseExports},
            {name = ["rnrs", "syntax-case"], version = SOME [6], exports = scExports0},
            {name = ["rnrs", "control"], version = SOME [6], exports = ctrlExports},
            {name = ["rnrs"], version = SOME [6], exports = rnrsAllExports},
            {name = ["rscheme", "core"], version = NONE, exports = dedupLastExports (core0 @ scExports0)}
          ]
          val () = cachedR6rsBuiltins := SOME bs
        in
          bs
        end

  fun initUnitInExpandEnv (prog : C.program, env : Ex.env) : Ex.env =
    let
      val isVoid =
        case #init prog of
          C.Lit C.CVoid => null (#globals prog)
        | _ => false
    in
      if isVoid then env
      else
        let
          val maxSt = C.maxStampProg prog + 1
          val maxLm = C.maxLamIdProg prog + 1
          val dummyLam = C.Lam {
            id = maxLm,
            name = NONE,
            span = C.noSpan,
            clauses = [(C.Fixed 1, [maxSt], C.Var maxSt)]
          }
          val initExp =
            case #init prog of
              C.Lit C.CVoid => dummyLam
            | other => C.Begin [other, dummyLam]
          val transProg : C.program = {globals = #globals prog, init = initExp}
          val synth : Ex.exported_binding = {
            name = "\000unit_init",
            phase = ~999999,
            scopes = Sc.empty,
            target = Ex.ExpMacro {
              id = 0,
              isVarTrans = false,
              transformer = transProg,
              scopesUsed = []
            }
          }
        in
          Ex.importBindings (env, [synth], 0)
        end
    end
end
