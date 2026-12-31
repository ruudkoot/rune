(* Elaboration: type inference for the Core language with namespace-only
   structures. Fills the annotation slots in the AST for the translator. *)
structure Elaborate =
struct
  open Ast Types Env

  val freshStamp = Stamp.fresh

  val allowPrim = ref false
  val () = CompilerState.cellRoot ("Elaborate.allowPrim", allowPrim)
  (* the unit's build annotation allowAddress, which lets the raw-address
     family through (docs/ffi/addresses.md, The interpreter's door): set by
     the driver for that unit alone *)
  val allowAddress = ref false
  val () = CompilerState.cellRoot ("Elaborate.allowAddress", allowAddress)

  (* What AstLint reads beside the witnesses (elab/astlint.sml; the linting
     roadmap's D5), kept only where it will run (lintRecords, which the
     driver sets at --lint=2 and above): each declaration at top level that elaborated, with the environment it
     was elaborated in and what it added; and by node id, the environment
     an ascription, a functor's application, a dynamic module or an export
     gave, and by a functor binding's id its parameter's, as its body sees
     it. forgetLintRecords drops them once AstLint has read them. *)
  val lintRecords = ref false
  val () = CompilerState.cellRoot ("Elaborate.lintRecords", lintRecords)
  val tops : {dec : dec, env : env, delta : env} list ref = ref []
  val () = CompilerState.cellRoot ("Elaborate.tops", tops)
  val moduleResults : env StampTable.table = StampTable.table 64
  val () = CompilerState.tableRoot ("Elaborate.moduleResults", moduleResults)
  val functorParams : env StampTable.table = StampTable.table 16
  val () = CompilerState.tableRoot ("Elaborate.functorParams", functorParams)
  (* The fresh names the module language chose (the roadmap's M13, D5 A),
     as schemes, not stamps (E6: one stamp carries several schemes after an
     ascription): by a signature expression's id what it gave (rule 65's T,
     rule 78's representatives among it) and the type counter before it;
     by the id of an opaque ascription, an application, a dynamic module or
     an export the type counter before the names it made (rules 53, 54); by
     an application's id the names it made for the body's (rule 54's T') *)
  val sigRecords : {first : int, sigma : SigMatch.sigma} StampTable.table = StampTable.table 64
  val () = CompilerState.tableRoot ("Elaborate.sigRecords", sigRecords)
  val freshFrom : int StampTable.table = StampTable.table 64
  val () = CompilerState.tableRoot ("Elaborate.freshFrom", freshFrom)
  val appliedNames : (tycon * tycon) list StampTable.table = StampTable.table 16
  val () = CompilerState.tableRoot ("Elaborate.appliedNames", appliedNames)
  fun noteModule (table, id : int, x : 'a) : 'a =
    (if !lintRecords andalso id >= 0 then StampTable.insert (table, id, x) else (); x)

  (* Signatures and functors are components of the basis, not of
     environments (Section 5.1); both are declared at top level only. *)
  val sigs : SigMatch.sigma StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Elaborate.sigs", sigs)

  (* A functor's signature (Section 5.1, (T)(E, (T')E')): its parameter's,
     and the summary of its body that its declaration left -- the
     environment E' the body gave against the parameter and the type names
     T' the body made that E' names. The values and exceptions of E' are
     named by placeholders (placeholder), which name nothing of a unit.
     Every application is typed by it alone (rule 54). A type variable the
     body leaves free refuses the declaration (rule 89), and so does a
     flexible record it leaves; one of the basis's that a later declaration
     of the topdec may determine the summary shares. *)
  type summary = {generated : tycon list, hidden : tycon list, result : env}

  datatype funinfo =
      FunInfo of {param : string option, paramSig : SigMatch.sigma, summary : summary, binding : Env.origin,
                  code : int}   (* the global of its function *)
  val funs : funinfo StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Elaborate.funs", funs)

  (* The structures and functors that the Basis Library keeps for itself, by
     their names (LibraryScope.keep). They do what no program may:
     RuneDynamic.cast gives a value whatever type is asked. Only a source that
     may write _prim names one; a program's own structure or functor of such a
     name is another, and is the program's. *)
  val kept : {strs : env StringMap.map, funs : funinfo StringMap.map} ref = ref {strs = StringMap.empty, funs = StringMap.empty}
  val () = CompilerState.cellRoot ("Elaborate.kept", kept)
  (* by a functor binding's id, for AstLint: the functor's signature, and
     the type counter where its body began, from which T' is the names E'
     has (generatedDeep) *)
  val functorRecords : {sigma : SigMatch.sigma, summary : summary, lo : int} StampTable.table = StampTable.table 16
  val () = CompilerState.tableRoot ("Elaborate.functorRecords", functorRecords)
  fun forgetLintRecords () =
    (tops := [];
     StampTable.removeRange (moduleResults, 0, !Ast.nextId); StampTable.removeRange (functorParams, 0, !Ast.nextId);
     StampTable.removeRange (sigRecords, 0, !Ast.nextId); StampTable.removeRange (freshFrom, 0, !Ast.nextId);
     StampTable.removeRange (appliedNames, 0, !Ast.nextId); StampTable.removeRange (functorRecords, 0, !Ast.nextId))

  (* A functor's body is elaborated once, at its declaration, and compiled
     there to a function of its argument's record to its result's
     (FunCode); every application is typed by the summary alone (rule 54)
     and compiled to a call, which the expansion may give a copy of the
     body for (Expand; docs/ir.md, Functors compiled once). *)

  (* The functors to inline (docs/build.md, Inline functors),
     by name (a build file's `inline functor`): each is still
     compiled to a function, and its unit's basis keeps the function's Mid
     too (UnitBasis.funcode), so that a unit that applies it expands it
     there (Expand) and depends on its body. markedFunctions: the functions
     of the functors declared marked; inlinedFunctions: those whose Mid the
     session has, from their units' bases *)
  val inlineFunctors : unit StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Elaborate.inlineFunctors", inlineFunctors)
  val markedFunctions : unit StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Elaborate.markedFunctions", markedFunctions, StampTable.copy)
  val inlinedFunctions : unit StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Elaborate.inlinedFunctions", inlinedFunctions, StampTable.copy)

  (* The functions to inline across units (docs/build.md, Inline
     functions; functors-units M10), by the long names their units declare
     them by (a library's `inline val`): a unit's basis keeps such a
     function's Mid (UnitBasis), and a unit after it that names it has a
     copy of it (Expand), which Simplify puts where it is called or not by
     its own rules. markedValues: the globals of the ones the unit being
     compiled declares (markValues) *)
  val inlineValues : unit StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Elaborate.inlineValues", inlineValues)
  val markedValues : unit StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Elaborate.markedValues", markedValues, StampTable.copy)
  val markedList : int list ref = ref []
  val () = CompilerState.cellRoot ("Elaborate.markedList", markedList)

  (* the globals of the marked values a unit's declarations, delta, bind,
     in the order of their names *)
  fun markValues (delta : Env.env) : unit =
    markedList :=
      List.rev
        (StringMap.foldli (fn (name, (), acc) =>
                             let
                               val path = String.fields (fn c => c = #".") name
                               val strs = List.take (path, List.length path - 1)
                             in
                               case Env.findStr' (delta, strs) of
                                 SOME e => (case StringMap.find (Env.vals e, List.last path) of
                                              SOME (Env.Val {stamp, global = true, ...}) =>
                                                (StampTable.insert (!markedValues, stamp, ()); stamp :: acc)
                                            | _ => acc)
                               | NONE => acc
                             end)
                          [] (!inlineValues))

  (* Whether code is made of what is elaborated: not under --typecheck-only
     and --serve, nor in the analyses of the compiler library, which only
     check (docs/plans/functors-units.md, D15) *)
  val makesCode = ref true
  val () = CompilerState.cellRoot ("Elaborate.makesCode", makesCode)

  (* Whether a top-level declaration that fails to elaborate is reported
     (Error.report), undone and skipped, and the next one elaborated, so
     that a compile reports every independent error before it fails; the
     driver turns it on for the program, and the REPL will. *)
  val recover = ref false
  val () = CompilerState.cellRoot ("Elaborate.recover", recover)

  (* Dynamic modules (docs/units.md, Dynamic modules; the incremental
     roadmap's M9, D17 and D18): the fingerprint of a signature's ABI, which
     UnitBasis gives (the hash of UnitBasis.fpSigma) *)
  val sigFingerprint : (SigMatch.sigma -> string) ref = ref (fn _ => "")
  val () = CompilerState.cellRoot ("Elaborate.sigFingerprint", sigFingerprint)
  (* and of a virtual or dynamic functor's ABI (the build-system roadmap's
     D22): its parameter's signature, its result's, and what no signature
     says, the ABI's version, its calling convention and the records'
     slots (functorShape), which UnitBasis gives *)
  val functorFingerprint : (SigMatch.sigma * SigMatch.sigma * string -> string) ref = ref (fn _ => "")
  val () = CompilerState.cellRoot ("Elaborate.functorFingerprint", functorFingerprint)
  (* where the program loads a dynamic module, which only a program built in
     units can (Main): the first such declaration *)
  val dynamicAt : Source.span option ref = ref NONE
  val () = CompilerState.cellRoot ("Elaborate.dynamicAt", dynamicAt)

  (* The signatures and functors declared since UnitBasis.begin, newest
     first: what a unit's basis holds of them (lib/compiler/driver/unitbasis.sml) *)
  val insertedSigs : string list ref = ref []
  val () = CompilerState.cellRoot ("Elaborate.insertedSigs", insertedSigs)
  val insertedFuns : string list ref = ref []
  val () = CompilerState.cellRoot ("Elaborate.insertedFuns", insertedFuns)

  (* The constructors of every datatype declared so far, with their schemes,
     by the stamp of its type name, in or out of scope: what the REPL's
     printers match a value of the datatype with (src/repl/show.sml). *)
  val dataCons : (string * valstatus) list IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Elaborate.dataCons", dataCons)

  (* overloaded operator variables and flexible records awaiting resolution *)
  (* each with the id and the span of the node that is overloaded at it,
     where its default is recorded (Witness.defaults) *)
  val pendingOverloads : (tvar ref * int * span) list ref = ref []
  val () = CompilerState.cellRoot ("Elaborate.pendingOverloads", pendingOverloads)
  val pendingFlex : (tvar ref * span) list ref = ref []
  val () = CompilerState.cellRoot ("Elaborate.pendingFlex", pendingFlex)
  (* the declarations of the topdec so far, whose free variables are checked
     where it ends (rules 87 to 89; elabTop), or of the program so far under
     --free-tyvars=later and later-monotype, with there the result of each
     functor (SOME its name) whose body left one free *)
  val pendingClosed : (env * span * string option) list ref = ref []
  val () = CompilerState.cellRoot ("Elaborate.pendingClosed", pendingClosed)

  (* How large the context is that must determine a flexible record's
     labels (Section 4.11 leaves it open; docs/language.md, --flex-records):
     the binding that would generalise it (SML/NJ, Hamlet), the declaration
     at structure level it is in (MLKit), the top-level declaration -- to a
     `;` or the end of the file -- with no flexible record generalised
     (Moscow ML) or with one generalised and determined at each use
     (Poly/ML and MLton, the default), or the whole program (the unit, with
     --units) *)
  datatype flexMode = FlexBinding | FlexDeclaration | FlexTopdecMono | FlexTopdec | FlexProgram
  val flexRecords = ref FlexTopdec
  val () = CompilerState.cellRoot ("Elaborate.flexRecords", flexRecords)
  fun flexModeName m =
    case m of
      FlexBinding => "binding" | FlexDeclaration => "declaration" | FlexTopdecMono => "topdec-monomorphic"
    | FlexTopdec => "topdec" | FlexProgram => "program"
  fun flexModeOf name =
    List.find (fn m => flexModeName m = name) [FlexBinding, FlexDeclaration, FlexTopdecMono, FlexTopdec, FlexProgram]

  (* How large the context is that must determine an overloaded identifier
     or constant, where it is defaulted (Appendix E: no larger than the
     smallest enclosing structure-level declaration; docs/language.md,
     --overloading): the innermost value declaration (HaMLet), the
     declaration at structure level (SML/NJ, MLKit: the bound, and the
     default), the declaration at top level -- a whole structure, local or
     functor -- (Moscow ML, and Rune before the option), or the topdec, to a
     `;` or the end of the file (MLton, Poly/ML). A functor's body, compiled
     once, is settled where it ends in every mode *)
  datatype overloadMode = OverBinding | OverDeclaration | OverToplevel | OverTopdec
  val overloading = ref OverDeclaration
  val () = CompilerState.cellRoot ("Elaborate.overloading", overloading)
  fun overloadModeName m =
    case m of
      OverBinding => "binding" | OverDeclaration => "declaration" | OverToplevel => "toplevel" | OverTopdec => "topdec"
  fun overloadModeOf name =
    List.find (fn m => overloadModeName m = name) [OverBinding, OverDeclaration, OverToplevel, OverTopdec]

  (* What becomes of a type variable a declaration leaves free in the basis
     (rules 87-89; Appendix G.8 allows an error or a monotype;
     docs/language.md, --free-tyvars): an error where the topdec ends
     (HaMLet, and Rune before the option: the default), a new type there
     (Poly/ML), a new type where each value declaration at structure level
     ends (SML/NJ's dummy types), or whatever a later use in the program --
     the unit, with --units; a REPL's input -- makes of it, and an error
     (MLKit, Moscow ML) or a new type (MLton) where none does *)
  datatype freeMode = FreeRefuse | FreeMonotype | FreeDummy | FreeLater | FreeLaterMonotype
  val freeTyvars = ref FreeRefuse
  val () = CompilerState.cellRoot ("Elaborate.freeTyvars", freeTyvars)
  fun freeModeName m =
    case m of
      FreeRefuse => "refuse" | FreeMonotype => "monotype" | FreeDummy => "dummy" | FreeLater => "later"
    | FreeLaterMonotype => "later-monotype"
  fun freeModeOf name =
    List.find (fn m => freeModeName m = name) [FreeRefuse, FreeMonotype, FreeDummy, FreeLater, FreeLaterMonotype]
  (* whether the free type variables wait for the end of what is elaborated
     together (a program, a unit, a REPL's input) *)
  fun freeLater () = case !freeTyvars of FreeLater => true | FreeLaterMonotype => true | _ => false

  (* Exhaustiveness and redundancy reports are deferred to the end of the
     top-level declaration, when flexible record patterns have their types.
     They are switched off while a functor body is re-elaborated for an
     application, since the body was reported on when the functor was declared. *)
  val pendingChecks : (unit -> unit) list ref = ref []
  val () = CompilerState.cellRoot ("Elaborate.pendingChecks", pendingChecks)
  val reportMatches = ref true
  val () = CompilerState.cellRoot ("Elaborate.reportMatches", reportMatches)
  fun deferCheck (f : unit -> unit) = if !reportMatches then pendingChecks := f :: !pendingChecks else ()

  fun err (sp, msg) = Error.error (sp, msg)

  fun keptBack (what, name, sp) =
    err (sp, what ^ " " ^ name ^ " is the Basis Library's own: only a file compiled with --allow-prim may name it")
  (* path is that of a long name, from its first structure *)
  fun keptStr (env, path, sp) =
    case path of
      s :: _ =>
        if !allowPrim then ()
        else (case StringMap.find (#strs (!kept), s) of
                SOME own => (case StringMap.find (strs env, s) of
                               SOME found => if sameStr (found, own) then keptBack ("structure", s, sp) else ()
                             | NONE => ())
              | NONE => ())
    | [] => ()
  fun keptFun (funid, code, sp) =
    if !allowPrim then ()
    else case StringMap.find (#funs (!kept), funid) of
           SOME (FunInfo {code = own, ...}) => if code = own then keptBack ("functor", funid, sp) else ()
         | NONE => ()
  (* An error after which the declaration is elaborated all the same, so
     that what it binds is bound and no use of it errs again: reported
     where errors are (recover), and the compile fails once the front end
     is done; else raised, as any error *)
  fun errOn (sp, msg) = if !recover then Error.report (sp, msg) else err (sp, msg)

  fun unifyAt (sp, t1, t2, context) =
    let
      fun mismatch e =
        let
          val printer = newPrinter ()
          val s1 = toStringWith printer t1
          val s2 = toStringWith printer t2
        in
          err (sp, context ^ ": type mismatch between " ^ s1 ^ " and " ^ s2 ^ " (" ^ Unify.reasonWith printer e ^ ")")
        end
    in
      Unify.unify (t1, t2)
      handle e as Unify.Unify _ => mismatch e
           | e as Unify.Tycons _ => mismatch e
    end

  (* int and word constants awaiting the resolution of their type, for the
     check that the type can represent them *)
  val pendingLiterals : (scon * ty * Source.span) list ref = ref []
  val () = CompilerState.cellRoot ("Elaborate.pendingLiterals", pendingLiterals)

  fun power2 (n : int) : IntInf.int = IntInf.pow (IntInf.fromInt 2, n)

  (* Reuse immutable limits for common literal widths, not acceptance
     decisions. The bounded cache cannot grow with user-defined widths. *)
  local
    val one = IntInf.fromInt 1
    val zero = IntInf.fromInt 0
    val known : (IntInf.int * IntInf.int) option array = Array.array (130, NONE)
    val () = CompilerState.arrayRoot ("Elaborate.known", known)
  in
    fun literalBounds (signed, n) =
      let
        fun calculate () =
          if signed then
            let val half = power2 (n - 1)
            in (IntInf.~ half, IntInf.- (half, one)) end
          else (zero, IntInf.- (power2 n, one))
      in
        if n < 0 orelse n >= 65 then calculate ()
        else let val index = n + n + (if signed then 0 else 1)
             in case Array.sub (known, index) of
                  SOME limits => limits
                | NONE => let val limits = calculate ()
                          in Array.update (known, index, SOME limits); limits end
             end
      end
  end

  fun checkLiteral (sc, t, sp) =
    let
      fun check (what, v, lo, hi) =
        if IntInf.< (v, lo) orelse IntInf.> (v, hi)
        then err (sp, what ^ " constant " ^ Ast.sconToString sc ^ " is out of range for the type " ^ toString t)
        else ()
      fun bounded (what, v, signed, n) =
        let val (lo, hi) = literalBounds (signed, n)
        in check (what, v, lo, hi) end
      (* a raw character above 127 read under --unicode, which means its
         code point (D6): an error at an 8-bit type, whose constant says
         by an escape whether it means the character or its bytes *)
      fun raw (what, c) =
        let
          fun ddd b = "\\" ^ StringCvt.padLeft #"0" 3 (Int.toString b)
          val utf8 = String.concat (List.map (ddd o Char.ord) (String.explode (Utf8.encode c)))
        in
          err (sp, "raw character " ^ Lexer.codePoint c ^ " in a " ^ what ^ " constant of type " ^ toString t ^ ": "
                   ^ (if c <= 255 then "write " ^ ddd c ^ " for the character"
                                       ^ (if what = "string" then ", or " ^ utf8 ^ " for its UTF-8" else "")
                      else if what = "string" then "write " ^ utf8 ^ " for its UTF-8, or give the constant a wide type"
                      else "give the constant a wide type"))
        end
    in
      case prune t of
        TCon (c, _) =>
          (case (sc, Overload.literalOf c) of
             (SInt v, SOME (Overload.Bits n)) =>
               bounded ("integer", v, true, n)
           | (SWord v, SOME (Overload.Bits n)) =>
               bounded ("word", v, false, n)
           | (SChar (_, SOME r), SOME (Overload.Bits _)) => raw ("character", r)
           | (SChar (v, NONE), SOME (Overload.Bits n)) =>
               bounded ("character", IntInf.fromInt v, false, n)
           | (SWideString (_, SOME r), SOME (Overload.Bits _)) => raw ("string", r)
           | (SWideString (cs, NONE), SOME (Overload.Bits n)) =>
               (case cs of [] => ()
                | _ => let val (lo, hi) = literalBounds (false, n)
                       in List.app (fn v => check ("string", IntInf.fromInt v, lo, hi)) cs end)
           | _ => ())
      | _ => ()
    end

  fun registerOverloads (t, node : int, sp : span) =
    case prune t of
      TVar r => (case !r of Unbound {kind = KOverload _, ...} => pendingOverloads := (r, node, sp) :: !pendingOverloads | _ => ())
    | TCon (_, args) => List.app (fn a => registerOverloads (a, node, sp)) args
    | TRecord fields => List.app (fn (_, a) => registerOverloads (a, node, sp)) fields
    | TArrow (a, b) => (registerOverloads (a, node, sp); registerOverloads (b, node, sp))

  (* The types that an int or a word constant, or an operator of the
     classes Int and Word, defaults to when its declaration leaves it open:
     int and word (Appendix E), or Int64.int and Word64.word in the
     program's own files under --default-type (main.sml). *)
  val intDefault = ref intTy
  val () = CompilerState.cellRoot ("Elaborate.intDefault", intDefault)
  val wordDefault = ref wordTy
  val () = CompilerState.cellRoot ("Elaborate.wordDefault", wordDefault)

  (* The overloaded variables and the constants of the context that ends
     here, each variable that its context left open defaulted -- the one it
     was unified with, where it was: an inner context defaults what its own
     phrases are overloaded at, as HaMLet does (--overloading=binding) --
     and each constant checked against its type; each node that was
     overloaded at a variable defaulted here has the default recorded
     (Witness.defaults) *)
  fun resolvePending () =
    ((case !pendingOverloads of
        [] => ()
      | pending =>
          let
            val open' = List.filter (fn (r, _, _) =>
                                       case prune (TVar r) of
                                         TVar (ref (Unbound {kind = KOverload _, ...})) => true
                                       | _ => false) pending
          in
            List.app (fn (r, _, _) =>
                        case prune (TVar r) of
                          TVar (r' as ref (Unbound {kind = KOverload names, ...})) =>
                            let
                              val default =
                                if List.exists (fn n => n = "int") names then
                                  (case prune (!intDefault) of
                                     TCon (c, []) => if sameTycon (c, int64Tycon) then defaultInt64Ty () else !intDefault
                                   | _ => !intDefault)
                                else if List.exists (fn n => n = "real") names then realTy
                                else if List.exists (fn n => n = "word") names then
                                  (case prune (!wordDefault) of
                                     TCon (c, []) => if sameTycon (c, word64Tycon) then defaultWord64Ty () else !wordDefault
                                   | _ => !wordDefault)
                                else if List.exists (fn n => n = "char") names then charTy
                                else if List.exists (fn n => n = "string") names then stringTy
                                else Error.bug "resolvePending: empty overload class"
                            in Unify.unify (TVar r', default) end
                        | _ => ()) open';
            (* each node once: the entries of a node overloaded at one
               variable twice (+ at 'a * 'a -> 'a) are next to each other *)
            ignore (List.foldl (fn ((r, node, sp), last) =>
                                  if node = last then last else (Witness.default (node, sp, TVar r); node))
                               ~2 open');
            pendingOverloads := []
          end);
     List.app checkLiteral (List.rev (!pendingLiterals));
     pendingLiterals := [])

  (* A context of overloading inside another: a value declaration under
     --overloading=binding, and a functor's body, which is compiled once.
     What the contexts around it wait for is put aside while it is
     elaborated, and its own are resolved where it ends *)
  fun overloadContext (f : unit -> 'a) : 'a =
    let
      val outer = (!pendingOverloads, !pendingLiterals)
      val () = (pendingOverloads := []; pendingLiterals := [])
      val result = f ()
    in
      resolvePending ();
      pendingOverloads := #1 outer;
      pendingLiterals := #2 outer;
      result
    end

  (* The depth of the abstypes at structure level whose bodies are being
     elaborated: a value declaration in one is not a declaration at
     structure level (--overloading=declaration, --free-tyvars=dummy), the
     abstype is, as SML/NJ and MLKit have it *)
  val abstypeDepth = ref 0
  val () = CompilerState.cellRoot ("Elaborate.abstypeDepth", abstypeDepth)

  (* Section 4.11: the program context must determine every flexible record.
     Checked once the whole program is elaborated, together with the deferred
     match reports (which need the records' labels); with --units, at the
     end of each unit, which is then settled before the next is compiled
     (docs/units.md). *)
  (* whether a flexible record noted is still open. Two that unify are bound
     to a third that stands for both (Unify), which nobody noted: a noted
     variable is as open as what it is bound to *)
  fun flexOpen (r : tvar ref) : bool =
    case prune (TVar r) of
      TVar (ref (Unbound {kind = KFlex _, ...})) => true
    | _ => false

  (* every flexible record so far determined, or an error at the first that
     is not: where the context --flex-records names ends *)
  fun settleFlex () =
    (List.app (fn (r, sp) =>
                 if flexOpen r
                 then err (sp, "unresolved flexible record: cannot determine the full set of fields")
                 else ()) (List.rev (!pendingFlex));
     pendingFlex := [])

  fun finish () =
    let
      val () = ElabStats.reset ()
      val () = settleFlex ()
      val () = List.app (fn f => f ()) (List.rev (!pendingChecks))
      val () = pendingChecks := []
      (* no type can change any more: the witnesses may be read *)
      val () = SourceTy.settled := true
    in
      (* --pass-stats=elab: the checks deferred to here, a line of their own *)
      if !ElabStats.on then ElabStats.emit ("-", "deferred", "", 0) else ()
    end

  (* A binding's type generalised (rule 15's Clos): under
     --flex-records=binding a flexible record it would generalise is an
     error there; under topdec-monomorphic it is not generalised, nor are
     the variables of its fields, and the uses after it determine it *)
  fun flexAbove (level : int, t : ty) : bool =
    case prune t of
      TVar (ref (Unbound {kind = KFlex _, level = l, ...})) => l > level andalso l <> genericLevel
    | TVar _ => false
    | TCon (_, args) => List.exists (fn a => flexAbove (level, a)) args
    | TRecord fields => List.exists (fn (_, a) => flexAbove (level, a)) fields
    | TArrow (a, b) => flexAbove (level, a) orelse flexAbove (level, b)
  fun lowerFlex (level : int, t : ty) : unit =
    case prune t of
      t' as TVar (ref (Unbound {kind = KFlex _, level = l, ...})) =>
        if l > level andalso l <> genericLevel then Unify.lowerLevels (level, t') else ()
    | TVar _ => ()
    | TCon (_, args) => List.app (fn a => lowerFlex (level, a)) args
    | TRecord fields => List.app (fn (_, a) => lowerFlex (level, a)) fields
    | TArrow (a, b) => (lowerFlex (level, a); lowerFlex (level, b))
  fun generalizeBinding (level : int, t : ty, sp : span) : unit = generalizeNoting (fn _ => ()) (level, t, sp)
  (* the same, each variable generalised given to note *)
  and generalizeNoting (note : tvar ref -> unit) (level : int, t : ty, sp : span) : unit =
    case !flexRecords of
      FlexBinding =>
        (if flexAbove (level, t) then err (sp, "unresolved flexible record: cannot determine the full set of fields")
         else ();
         Unify.generalizeWith note (level, t))
    | FlexTopdecMono => (lowerFlex (level, t); Unify.generalizeWith note (level, t))
    | _ => Unify.generalizeWith note (level, t)

  (* The type variables of a binding's type that Clos may generalise, before
     it does (those above the declaration's level, not generic), each once;
     and those of them it did, after: Witness.generalised. Taken so for a
     binding of a declaration of several (... and ...), where the
     declaration's first generalisation marks the variables it shares with
     the others generic; one alone notes them as it generalises
     (generalised) *)
  fun candidates (level : int, t : ty) : tvar ref list =
    let
      val found : tvar ref list ref = ref []
      fun go t =
        case prune t of
          TVar (r as ref (Unbound {level = l, kind, ...})) =>
            (if l > level andalso l <> genericLevel andalso not (List.exists (fn r' => r' = r) (!found))
             then found := r :: !found else ();
             case kind of KFlex (fields, _) => List.app (fn (_, a) => go a) fields | _ => ())
        | TVar _ => ()
        | TCon (_, args) => List.app go args
        | TRecord fields => List.app (fn (_, a) => go a) fields
        | TArrow (a, b) => (go a; go b)
    in go t; List.rev (!found) end
  fun generalisedOf (vs : tvar ref list) : tvar ref list =
    List.filter (fn ref (Unbound {level, ...}) => level = genericLevel | _ => false) vs
  fun noteGeneralised (node : int, sp : span, vs : tvar ref list) : unit =
    case generalisedOf vs of [] => () | gs => Witness.generalisation (node, sp, gs)
  (* a binding alone generalised (sp where an error is reported), what it
     generalised recorded at its node *)
  fun generalised (level : int, t : ty, sp : span, node : int, nodeSpan : span) : unit =
    let val acc : tvar ref list ref = ref []
    in
      generalizeNoting (fn r => acc := r :: !acc) (level, t, sp);
      case !acc of [] => () | rs => Witness.generalisation (node, nodeSpan, List.rev rs)
    end
  (* the bindings of one declaration generalised, all of it elaborated and
     its expansive bindings' types lowered: of each its type, the span an
     error is reported at, its node and the node's span; its candidates
     taken before the declaration's first generalisation *)
  fun generaliseAll (level : int, bindings : (ty * span * int * span) list) : unit =
    case bindings of
      [(t, sp, node, nodeSpan)] => generalised (level, t, sp, node, nodeSpan)
    | _ =>
        let val vss = List.map (fn (t, _, _, _) => candidates (level, t)) bindings
        in
          List.app (fn (t, sp, _, _) => generalizeBinding (level, t, sp)) bindings;
          ListPair.app (fn ((_, _, node, nodeSpan), vs) => noteGeneralised (node, nodeSpan, vs)) (bindings, vss)
        end

  (* Section 2.9 and 3.5: identifiers that no binding or description may
     (re)bind, and =, which Section 2.4 lets no program bind again. *)
  val reservedVids = ["true", "false", "nil", "::", "ref", "="]
  fun checkBindable (name, sp, allowIt : bool) =
    if List.exists (fn r => r = name) reservedVids orelse (not allowIt andalso name = "it") then
      err (sp, "'" ^ name ^ "' cannot be rebound")
    else ()

  fun checkDupLabels (fields : (string * 'a * span) list, sp) =
    let
      (* the first that comes again *)
      val (_, twice) =
        List.foldr (fn ((l, _, _), (after, twice)) =>
                       if StringMap.member (after, l) then (after, SOME l) else (StringMap.insert (after, l, ()), twice))
                   (StringMap.empty, NONE) fields
    in case twice of SOME l => err (sp, "duplicate record label '" ^ l ^ "'") | NONE => () end

  (* The type of a special constant. An int, word or real constant is
     overloaded over the types of its kind (Appendix E: the classes Int, Word
     and Real) and defaults to int, word or real; its type is left in the slot
     for Translate. *)
  fun sconTy (level, sc, slot : ty option ref, sp, node : int) =
    let
      fun overloaded kind =
        let val t = freshTvar (level, KOverload [kind], false)
        in
          registerOverloads (t, node, sp);
          pendingLiterals := (sc, t, sp) :: !pendingLiterals;
          slot := SOME t;
          t
        end
    in
      case sc of
        SInt _ => overloaded "int"
      | SWord _ => overloaded "word"
      | SReal _ => overloaded "real"
      | SString _ => overloaded "string"
      | SWideString _ => overloaded "string"
      | SChar _ => overloaded "char"
    end

  type scope = ty StringMap.map ref

  (* --- explicit type variables (Section 4.6) --- *)
  fun addTyvar (v, acc) = if List.exists (fn w => w = v) acc then acc else v :: acc

  fun tyvarsOfTy (t : Ast.ty, acc : string list) : string list =
    case t of
      TyVar (v, _, _) => addTyvar (v, acc)
    | TyRecord (fields, _, _) => List.foldl (fn ((_, t, _), acc) => tyvarsOfTy (t, acc)) acc fields
    | TyTuple (ts, _, _) => List.foldl tyvarsOfTy acc ts
    | TyCon (args, _, _, _) => List.foldl tyvarsOfTy acc args
    | TyArrow (a, b, _, _) => tyvarsOfTy (b, tyvarsOfTy (a, acc))

  (* those of vs that a tyvarseq does not bind, before acc *)
  fun addFree (vs, bound, acc) =
    List.foldr addTyvar acc (List.filter (fn v => not (List.exists (fn w => w = v) bound)) vs)

  (* The type variables occurring unguarded in a value declaration: those
     in it that are not inside a smaller value declaration. Variables bound
     by the tyvarseq of a type or datatype binding do not count. *)
  fun unguardedExp (e : exp, acc) : string list =
    case e of
      EScon _ => acc
    | EVar _ => acc
    | ERecord (fields, _, _) => List.foldl (fn ((_, e, _), acc) => unguardedExp (e, acc)) acc fields
    | ETuple (es, _, _) => List.foldl unguardedExp acc es
    | ESelect _ => acc
    | EList (es, _, _, _) => List.foldl unguardedExp acc es
    | ESeq (es, _, _) => List.foldl unguardedExp acc es
    | ELet (decs, e, _, _) => unguardedExp (e, List.foldl unguardedDec acc decs)
    | EApp (f, a, _, _) => unguardedExp (a, unguardedExp (f, acc))
    | ETyped (e, t, _, _) => tyvarsOfTy (t, unguardedExp (e, acc))
    | EAndalso (a, b, _, _) => unguardedExp (b, unguardedExp (a, acc))
    | EOrelse (a, b, _, _) => unguardedExp (b, unguardedExp (a, acc))
    | EHandle (e, rules, _, _) => unguardedRules (rules, unguardedExp (e, acc))
    | ERaise (e, _, _) => unguardedExp (e, acc)
    | EIf (a, b, c, _, _) => unguardedExp (c, unguardedExp (b, unguardedExp (a, acc)))
    | EWhile (a, b, _, _) => unguardedExp (b, unguardedExp (a, acc))
    | ECase (e, rules, _, _) => unguardedRules (rules, unguardedExp (e, acc))
    | EFn (rules, _, _, _) => unguardedRules (rules, acc)
    | EPrim (_, t, _, _, _) => tyvarsOfTy (t, acc)

  and unguardedRules (rules : mrule list, acc) =
    List.foldl (fn ((p, e), acc) => unguardedExp (e, unguardedPat (p, acc))) acc rules

  and unguardedPat (p : pat, acc) : string list =
    case p of
      PRecord (fields, _, _, _, _) => List.foldl (fn ((_, p, _), acc) => unguardedPat (p, acc)) acc fields
    | PTuple (ps, _, _) => List.foldl unguardedPat acc ps
    | PList (ps, _, _) => List.foldl unguardedPat acc ps
    | PApp (_, _, p, _, _) => unguardedPat (p, acc)
    | PTyped (p, t, _, _) => tyvarsOfTy (t, unguardedPat (p, acc))
    | PLayered (_, tyopt, p, _, _, _) =>
        unguardedPat (p, case tyopt of SOME t => tyvarsOfTy (t, acc) | NONE => acc)
    | POr (ps, _, _) => List.foldl unguardedPat acc ps
    | _ => acc

  (* declarations nested in an expression *)
  and unguardedDec (d : dec, acc) : string list =
    case d of
      DVal _ => acc                          (* a smaller value declaration guards its variables *)
    | DValRec _ => acc
    | DFun _ => acc
    | DType (tbs, _, _) =>
        List.foldl (fn (tb : typbind, acc) => addFree (tyvarsOfTy (#ty tb, []), List.map #1 (#tyvars tb), acc)) acc tbs
    | DDatatype (dbs, tbs, _, _) =>
        List.foldl (fn (db : datbind, acc) =>
                       addFree (List.foldl (fn ((_, SOME t, _), a) => tyvarsOfTy (t, a) | ((_, NONE, _), a) => a) [] (#cons db),
                                List.map #1 (#tyvars db), acc))
                   (unguardedDec (DType (tbs, Source.noSpan, noId), acc)) dbs
    | DException (ebs, _, _) =>
        List.foldl (fn (ExnDecl (_, SOME t, _, _, _), acc) => tyvarsOfTy (t, acc) | (_, acc) => acc) acc ebs
    | DLocal (d1, d2, _, _) => List.foldl unguardedDec (List.foldl unguardedDec acc d1) d2
    | DAbstype (dbs, tbs, decs, _, _) =>
        List.foldl unguardedDec (unguardedDec (DDatatype (dbs, tbs, Source.noSpan, noId), acc)) decs
    | _ => acc

  (* the unguarded variables of a value declaration itself *)
  fun unguardedValDec (d : dec) : string list =
    case d of
      DVal (_, binds, _, _) => List.foldl (fn ((p, e), acc) => unguardedExp (e, unguardedPat (p, acc))) [] binds
    | DValRec (_, plain, recs, _, _) =>
        List.foldl (fn ((p, e), acc) => unguardedExp (e, unguardedPat (p, acc))) [] (plain @ recs)
    | DFun (_, fs, _, _) =>
        List.foldl (fn (f : fundef, acc) =>
                       List.foldl (fn ({pats, resty, body, ...}, acc) =>
                                      unguardedExp (body, List.foldl unguardedPat
                                                                    (case resty of SOME t => tyvarsOfTy (t, acc) | NONE => acc)
                                                                    pats))
                                  acc (#clauses f)) [] fs
    | _ => []

  (* Rule 15: the scope of a value declaration binds its explicit type
     variables and those implicitly scoped at it, as rigid variables. *)
  fun valScope (outer : scope, explicit : tyvarseq, d : dec, level, sp) : scope * string list =
    let
      val explicit = List.map #1 explicit
      val () = List.app (fn v =>
                            if StringMap.member (!outer, v) then err (sp, "explicit type variable " ^ v ^ " is already in scope")
                            else ()) explicit
      val implicit = List.filter (fn v => not (StringMap.member (!outer, v)) andalso not (List.exists (fn w => w = v) explicit))
                                 (List.rev (unguardedValDec d))
      val scoped = explicit @ implicit
      val m = List.foldl (fn (v, m) => StringMap.insert (m, v, freshTvar (level, KRigid v, String.isPrefix "''" v))) (!outer) scoped
      val () = case scoped of
                 [] => ()
               | _ => Witness.scope (idOfDec d, sp, List.map (fn v => (v, valOf (StringMap.find (m, v)))) scoped)
    in (ref m, scoped) end

  (* Rule 15's side condition: the scoped variables must have been generalised.
     A variable that was unified with a type of the enclosing context has
     been lowered to the context's level; an unused one still sits at the
     declaration's own level, which is fine. *)
  fun checkGeneralised (scope : scope, scoped : string list, level, sp) =
    List.app (fn v =>
                 case StringMap.find (!scope, v) of
                   SOME t =>
                     (case prune t of
                        TVar (ref (Unbound {level = l, ...})) =>
                          if l > level then ()
                          else err (sp, "explicit type variable " ^ v ^ " cannot be generalised")
                      | _ => err (sp, "explicit type variable " ^ v ^ " cannot be generalised"))
                 | NONE => ()) scoped

  (* A scope for the type variables of a type expression in a specification,
     which are implicitly quantified (rule 79). *)
  fun specScope (t : Ast.ty, level) : scope =
    ref (List.foldl (fn (v, m) => StringMap.insert (m, v, freshTvar (level, KPlain, String.isPrefix "''" v)))
                    StringMap.empty (tyvarsOfTy (t, [])))

  (* ------------------------------------------------------------------ *)
  (* Functors' summaries (rule 54)                                        *)

  (* the types an environment holds, each given to f *)
  fun appEnvTypes (f : ty -> unit) (Env {vals, tys, strs,...}) : unit =
    let
      fun value v =
        case v of
          Val {scheme, ...} => f scheme | Con {scheme, ...} => f scheme | Prim {scheme, ...} => f scheme
        | ConAsVal {scheme, ...} => f scheme | Exn {ty = t, ...} => f t | ExnAsVal {ty = t, ...} => f t
      fun tystr (TyStr {fcn, cons}) =
        ((case fcn of TName c => f (TCon (c, [])) | TAbbrev (_, t) => f t); List.app (fn (_, v) => value v) cons)
    in
      StringMap.app value vals; StringMap.app tystr tys; StringMap.app (appEnvTypes f) strs
    end

  (* A type variable that unification may still bind: one not generalised,
     and not a flexible record's *)
  fun isFree (r : tvar ref) : bool =
    case !r of
      Unbound {kind = KFlex _, ...} => false
    | Unbound {level, ...} => level <> genericLevel
    | _ => false

  (* The type variables the declarations of the topdec so far leave free,
     which a declaration after them may still determine (rules 87 to 89):
     the basis a functor's body is checked in shares them with it, and with
     every application, so they are no body's own *)
  fun basisTyvars () : tvar ref list =
    let
      val found : tvar ref list ref = ref []
      fun ty t =
        case prune t of
          TVar r => if isFree r andalso not (List.exists (fn r' => r' = r) (!found)) then found := r :: !found else ()
        | TCon (_, args) => List.app ty args
        | TRecord fields => List.app (fn (_, a) => ty a) fields
        | TArrow (a, b) => (ty a; ty b)
    in List.app (fn (e, _, _) => appEnvTypes ty e) (!pendingClosed); !found end

  (* Whether a summary may stand for every application: no type variable of
     it that unification may still bind -- one not generalised, or a
     flexible record -- which each copy would have of its own; but those of
     the basis (shared), which every copy shares *)
  fun closedEnv (e : env, shared : tvar ref list) : bool =
    let
      exception Open
      fun ty t =
        case prune t of
          TVar (ref (Unbound {kind = KFlex _, ...})) => raise Open
        | TVar r => if isFree r andalso not (List.exists (fn r' => r' = r) shared) then raise Open else ()
        | TCon (_, args) => List.app ty args
        | TRecord fields => List.app (fn (_, a) => ty a) fields
        | TArrow (a, b) => (ty a; ty b)
    in (appEnvTypes ty e; true) handle Open => false end

  (* The first value of a functor's result, by its long name, whose type
     keeps a type variable that the body left free and the basis does not
     share (rule 89, which the end of no top-level declaration can meet:
     nothing after the body reaches the variable) *)
  fun bodyTyvar (e : env, shared : tvar ref list) : (string * ty) option =
    let
      exception Found of string * ty
      fun free t =
        case prune t of
          TVar r => isFree r andalso not (List.exists (fn r' => r' = r) shared)
        | TCon (_, args) => List.exists free args
        | TRecord fields => List.exists (fn (_, a) => free a) fields
        | TArrow (a, b) => free a orelse free b
      fun walk (prefix, Env {vals, strs, ...}) =
        (StringMap.appi (fn (n, Val {scheme, ...}) => if free scheme then raise Found (prefix ^ n, scheme) else ()
                          | _ => ()) vals;
         StringMap.appi (fn (n, s) => walk (prefix ^ n ^ ".", s)) strs)
    in (walk ("", e); NONE) handle Found f => SOME f end

  (* Rules 87-89: a top-level declaration may not leave free type variables
     in the basis, e.g. val r = ref nil. Not an overloaded variable, which
     the end of its context defaults (--overloading), nor a flexible record,
     which the end of its context settles (--flex-records) *)
  fun freeTyvar (t : ty) : ty option =
    case prune t of
      t as TVar (ref (Unbound {level, kind, ...})) =>
        (case kind of KFlex _ => NONE | KOverload _ => NONE | _ => if level = genericLevel then NONE else SOME t)
    | TVar _ => NONE
    | TCon (_, args) => List.foldl (fn (a, NONE) => freeTyvar a | (_, r) => r) NONE args
    | TRecord fields => List.foldl (fn ((_, a), NONE) => freeTyvar a | (_, r) => r) NONE fields
    | TArrow (a, b) => (case freeTyvar a of NONE => freeTyvar b | r => r)

  (* the free type variables of a type, each once, in the order met *)
  fun freeVarsOf (t : ty) : tvar ref list =
    let
      val found : tvar ref list ref = ref []
      fun ty t =
        case freeTyvar t of
          NONE => ()
        | SOME _ =>
            case prune t of
              TVar r => if List.exists (fn r' => r' = r) (!found) then () else found := r :: !found
            | TCon (_, args) => List.app ty args
            | TRecord fields => List.app (fn (_, a) => ty a) fields
            | TArrow (a, b) => (ty a; ty b)
    in ty t; List.rev (!found) end

  (* where a free type variable is found: a top-level declaration's value,
     or one of the result of the functor named *)
  fun ofValue (n : string, functor' : string option) : string =
    "the type of " ^ n ^ (case functor' of SOME f => " in the result of functor " ^ f | NONE => "")

  (* --free-tyvars=refuse: an error at the first value whose type keeps a
     free type variable *)
  fun checkClosed (delta : env, sp) : unit =
    (StringMap.appi (fn (n, v) =>
                        let val scheme = case v of Val {scheme, ...} => scheme | _ => unitTy
                        in
                          case freeTyvar scheme of
                            NONE => ()
                          | SOME _ =>
                              err (sp, "the type of " ^ n ^ ", " ^ toString scheme
                                       ^ ", contains a type variable that cannot be generalised "
                                       ^ "(a top-level declaration may not have free type variables)")
                        end) (vals delta);
     StringMap.app (fn e => checkClosed (e, sp)) (strs delta))

  (* --free-tyvars=later: the same where what is elaborated together ends,
     past every use that could have determined the variable *)
  fun checkLater (delta : env, sp, functor' : string option) : unit =
    (StringMap.appi (fn (n, Val {scheme, ...}) =>
                        (case freeTyvar scheme of
                           NONE => ()
                         | SOME _ =>
                             err (sp, ofValue (n, functor') ^ ", " ^ toString scheme
                                      ^ ", contains a type variable that nothing after it determines "
                                      ^ "(the program may not have free type variables)"))
                      | _ => ()) (vals delta);
     StringMap.app (fn e => checkLater (e, sp, functor')) (strs delta))

  (* --free-tyvars=monotype, dummy and later-monotype: each free type
     variable of a value's type made a new type, ?.X1, ?.X2, ... in the order
     the check meets them (count), of no arity, admitting equality where
     the variable does, which no value has and no other type equals; with
     a warning that says so *)
  fun newTypes (count : int ref, keep : tvar ref list, delta : env, sp, functor' : string option) : unit =
    (StringMap.appi (fn (n, Val {scheme, ...}) =>
                        (case List.filter (fn r => not (List.exists (fn r' => r' = r) keep)) (freeVarsOf scheme) of
                           [] => ()
                         | rs =>
                             let
                               val was = toString scheme
                               fun make r =
                                 case !r of
                                   Unbound {eq, ...} =>
                                     (count := !count + 1;
                                      r := Bound (TCon (freshTycon ("?.X" ^ Int.toString (!count), 0, eq), [])))
                                 | Bound _ => ()
                             in
                               List.app make rs;
                               Error.warn (sp, ofValue (n, functor') ^ ", " ^ was
                                               ^ ", contains a type variable that cannot be generalised: it is made a new type, "
                                               ^ toString scheme ^ " (--free-tyvars=" ^ freeModeName (!freeTyvars) ^ ")")
                             end)
                      | _ => ()) (vals delta);
     StringMap.app (fn e => newTypes (count, keep, e, sp, functor')) (strs delta))

  (* the free type variables of the values of an environment, each once *)
  fun envFreeVars (e : env) : tvar ref list =
    let
      val found : tvar ref list ref = ref []
      fun walk (Env {vals, strs, ...}) =
        (StringMap.app (fn Val {scheme, ...} =>
                             List.app (fn r => if List.exists (fn r' => r' = r) (!found) then () else found := r :: !found)
                                      (freeVarsOf scheme)
                         | _ => ()) vals;
         StringMap.app walk strs)
    in walk e; List.rev (!found) end

  (* The free type variables of the declarations given, in order, treated as
     --free-tyvars says where its context for them ends *)
  fun closeAt (entries : (env * span * string option) list) : unit =
    case !freeTyvars of
      FreeRefuse => List.app (fn (e, sp, _) => checkClosed (e, sp)) entries
    | FreeLater => List.app checkLater entries
    | _ => let val count = ref 0 in List.app (fn (e, sp, f) => newTypes (count, [], e, sp, f)) entries end

  (* The values and exceptions of an environment renamed by f, a stamp to
     a stamp, each once *)
  fun restamp (f : int -> int) (Env {vals, tys, strs,origins}) : env =
    let
      fun exn (info : exninfo) : exninfo =
        {name = #name info, stamp = f (#stamp info), isGlobal = #isGlobal info, hasArg = #hasArg info,
         builtin = #builtin info}
      fun value v =
        case v of
          Val {scheme, stamp, global} => Val {scheme = scheme, stamp = f stamp, global = global}
        | Exn {ty, info} => if isSome (#builtin info) then v else Exn {ty = ty, info = exn info}
        | ExnAsVal {ty, info} => if isSome (#builtin info) then v else ExnAsVal {ty = ty, info = exn info}
        | other => other
    in Env {vals = StringMap.map value vals, tys = tys, strs = StringMap.map (restamp f) strs,origins=origins} end

  (* The placeholders a summary names its values and exceptions by: one
     for each, in the order of the environment, under every stamp a unit
     can have, so that writing a summary into a unit's basis adds no name
     of the unit's own (lib/compiler/driver/unitbasis.sml) *)
  val placeholderBase = ~1000000
  fun placeholders (e : env) : env =
    let
      val given : int IntMap.map ref = ref IntMap.empty
      val next = ref placeholderBase
      fun f s =
        case IntMap.find (!given, s) of
          SOME p => p
        | NONE => let val p = !next in next := p - 1; given := IntMap.insert (!given, s, p); p end
    in restamp f e end

  (* What an application typed from a summary alone gives in place of the
     placeholders, in a compile that makes no code (makesCode): a fresh
     stamp for each exception, which each application makes anew (rule
     154), and the placeholders of values as they are, which name nothing
     that is translated *)
  fun freshExceptions (e : env) : env =
    let
      val given : int IntMap.map ref = ref IntMap.empty
      val exns : unit IntMap.map ref = ref IntMap.empty
      fun note (Env {vals, strs, ...}) =
        (StringMap.app (fn Exn {info, ...} => exns := IntMap.insert (!exns, #stamp info, ())
                         | ExnAsVal {info, ...} => exns := IntMap.insert (!exns, #stamp info, ())
                         | _ => ()) vals;
         StringMap.app note strs)
      val () = note e
      fun f s =
        if not (IntMap.member (!exns, s)) then s
        else
          case IntMap.find (!given, s) of
            SOME p => p
          | NONE => let val p = freshStamp () in given := IntMap.insert (!given, s, p); p end
      (* its values the top level's, as a call's result makes them where
         code is made (_overload names one) *)
      fun top (Env {vals, tys, strs, origins}) =
        Env {vals = StringMap.map (fn Val {scheme, stamp, ...} => Val {scheme = scheme, stamp = stamp, global = true}
                                    | v => v) vals,
             tys = tys, strs = StringMap.map top strs, origins = origins}
    in top (restamp f e) end

  (* ------------------------------------------------------------------ *)
  (* Functors compiled once (docs/ir.md, Functors compiled once) *)

  (* Whether what is elaborated is a functor's body: its declarations bind
     local variables of the function the body is compiled to, not globals *)
  val inBody = ref false
  val () = CompilerState.cellRoot ("Elaborate.inBody", inBody)
  fun globalAt (top : bool) : bool = top andalso not (!inBody)

  (* A structure's record at run time (D3): a tuple of its slots, each
     cast to unit -- its values, exceptions (their constructors), and the
     constructors, exceptions and primitives a value specification gave as
     values, by name; then each substructure's record, by name, a record of
     its own; at least two. A structure has one where it reaches a
     functor: an argument, made where it is passed, unless one of the same
     slots is in reach (shared); the parameter, the function's argument; a
     result, the body's, from which the application's variables are set.
     A reach is where a record is in reach: the variable that holds one,
     and the substructures to go through, each by its place in the record
     and the number of slots of its own *)
  datatype record = Record of {vals : (string * valstatus) list, descs : desc list, strs : (string * record) list,
                               id : int option, shared : reach option}
  (* A parameter's record holds, after its values, a descriptor for each
     constructor of a datatype it specifies that the argument may lay out
     otherwise than the specification reads it (D4, openConstructors): the
     number of fields of the argument's constructor, 0 where it boxes its
     argument. An argument's gives it, a
     constant, or the descriptor of the body it is made in where the
     argument's datatype is that body's parameter's; the parameter's are
     the function's variables *)
  (* DescLayout: the layout of the argument's datatype, by its stamp, name
     and arity, and the constructor's tag: worked out where the program is
     lowered (Lower, the primitive open_layout), from the layout the
     datatype has then -- the one the expansion may have given it since
     (the review of M6, finding 2) *)
  and desc = DescLayout of {stamp : int, name : string, arity : int, tag : int} | DescVar of int
  withtype reach = {var : int, global : bool, path : (int * int) list}

  fun slotsOf (Record {vals, descs, strs, ...}) : int = List.length vals + List.length descs + List.length strs
  (* a record of n slots: each slot of the erased type (anyTy), what the
     slot's value is cast to, then units to make two, which the record's
     tuple pads with *)
  fun recordTyOf (n : int) : ty = tupleTy (List.tabulate (Int.max (n, 2), fn i => if i < n then anyTy else unitTy))
  fun recordTy (r : record) : ty = recordTyOf (slotsOf r)

  (* the values of an environment that are slots: all but the
     constructors, which are the datatype's, the same in every instance *)
  fun valSlots (Env {vals, ...}) : (string * valstatus) list =
    List.filter (fn (_, Con _) => false | _ => true) (StringMap.toList vals)

  (* The records of one top-level declaration, each with a number of what
     its slots hold (id): its own slots' variables and descriptors, and its
     substructures' numbers -- the same number for the same slots; NONE for
     one with a slot of no variable (a constructor given as a value), which
     is never shared. They are found by the variable of their first slot,
     and compared slot by slot. And the records in reach, by their numbers.
     Both while one top-level declaration is elaborated, which is compiled
     as a whole in every mode, so that whether one is shared does not
     depend on what is compiled with it (elabTop empties them) *)
  val records : (int * int list * desc list * int list) list IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Elaborate.records", records)
  val nextRecordId = ref 0
  val () = CompilerState.cellRoot ("Elaborate.nextRecordId", nextRecordId)
  val () = Pass.counter nextRecordId
  val inReach : reach IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Elaborate.inReach", inReach)
  fun forgetRecords () = (records := IntMap.empty; nextRecordId := 0; inReach := IntMap.empty)

  exception Unshared
  fun mkRecord (vals : (string * valstatus) list, descs : desc list, strs : (string * record) list, shared : reach option)
      : record =
    let
      (* a variable's stamp, an exception's negated (below every value's) *)
      fun slot (_, v) =
        case v of
          Val {stamp, ...} => stamp
        | Exn {info, ...} => if isSome (#builtin info) then raise Unshared else ~2 - #stamp info
        | _ => raise Unshared
      fun sub (_, Record {id = SOME i, ...}) = i
        | sub _ = raise Unshared
      val id =
        let
          val ss = List.map slot vals
          val cs = List.map sub strs
          val key = case (ss, cs) of (x :: _, _) => x | ([], c :: _) => ~2 - c | ([], []) => ~1
          val same = List.find (fn (_, ss', ds', cs') => ss' = ss andalso ds' = descs andalso cs' = cs)
                               (getOpt (IntMap.find (!records, key), []))
        in
          case same of
            SOME (i, _, _, _) => SOME i
          | NONE =>
              let val i = !nextRecordId
              in
                nextRecordId := i + 1;
                records := IntMap.insert (!records, key, (i, ss, descs, cs) :: getOpt (IntMap.find (!records, key), []));
                SOME i
              end
        end
        handle Unshared => NONE
    in Record {vals = vals, descs = descs, strs = strs, id = id, shared = shared} end

  fun recordOf (e : env) : record =
    mkRecord (valSlots e, [], List.map (fn (n, s) => (n, recordOf s)) (StringMap.toList (strs e)), NONE)

  (* the record of an environment, each of its substructures' one in reach
     where there is one, and itself: a body's result, which gives back what
     a structure it has holds without making its record again (a parameter
     that it opens, an application's result) *)
  fun recordInReach (e : env) : record =
    let
      val vals = valSlots e
      val strs = List.map (fn (n, s) => (n, recordInReach s)) (StringMap.toList (strs e))
      val r as Record {id, ...} = mkRecord (vals, [], strs, NONE)
    in
      case Option.mapPartial (fn i => IntMap.find (!inReach, i)) id of
        SOME h => Record {vals = vals, descs = [], strs = strs, id = id, shared = SOME h}
      | NONE => r
    end

  (* r is in reach by h, and so is each of its substructures', where none
     of the same slots is already *)
  fun register (Record {vals, descs, strs, id, ...}, h : reach) : unit =
    ((case id of
        SOME i => if IntMap.member (!inReach, i) then () else inReach := IntMap.insert (!inReach, i, h)
      | NONE => ());
     ignore (List.foldl (fn ((_, sub), i) =>
                           (register (sub, {var = #var h, global = #global h, path = #path h @ [(i, slotsOf sub)]}); i + 1))
                        (List.length vals + List.length descs) strs))

  (* The record an argument makes, its environment thinned to the
     parameter's signature (specE, as SigMatch.match realised it), with
     the descriptors given: one in reach where there is one. Each slot is
     the argument's own -- a variable at its own scheme, which is cast to
     unit -- as SigMatch.mergeInfo would give it but for the
     specification's type, which is the argument's realised and would only
     be kept (all but a primitive's, whose type at the specification picks
     it) *)
  fun argRecordOf (specE : env, actual : env, descs : desc list) : record =
    let
      fun get (m, n) = case StringMap.find (m, n) of SOME x => x | NONE => Error.bug ("argRecordOf: missing " ^ n)
      fun slot (n, sv) =
        case (sv, get (vals actual, n)) of
          (Con _, _) => NONE
        | (Val {scheme, ...}, Prim {name, ...}) => SOME (n, Prim {scheme = scheme, name = name})
        | (Val _, Con {scheme, info}) => SOME (n, ConAsVal {scheme = scheme, info = info})
        | (Val _, Exn {ty, info}) => SOME (n, ExnAsVal {ty = ty, info = info})
        | (_, v) => SOME (n, v)
      val vals = List.mapPartial slot (StringMap.toList (Env.vals specE))
      val strs = List.map (fn (n, s) => (n, argRecordOf (s, get (Env.strs actual, n), []))) (StringMap.toList (Env.strs specE))
      val r as Record {id, ...} = mkRecord (vals, descs, strs, NONE)
    in
      case Option.mapPartial (fn i => IntMap.find (!inReach, i)) id of
        SOME h => Record {vals = vals, descs = descs, strs = strs, id = id, shared = SOME h}
      | NONE => r
    end

  (* What Translate makes of a functor's declaration and of an
     application, by the place of the one and the other (spanKey): the
     function's global, the variable of its argument, the parameter's
     record, which its variables are set from, and the body's, its result;
     the function an application calls, the record it gives it, the
     variable of what it returns, and the record of that, which the
     application's variables are set from *)
  (* a constructor whose layout the parameter leaves open, in the body:
     the parameter's datatype and the tag, the variable of its descriptor,
     the functions that make and take apart such a constructor by it (con,
     decon), the datatype at its parameters and the constructor's argument *)
  type openCon = {tycon : int, tag : int, fields : int, desc : int, con : int, decon : int, dataTy : ty, argTy : ty, used : bool ref}
  type functorCode = {func : int, param : int, paramRecord : record, result : record, opens : openCon list}
  (* an application's: the function, the argument's record (and the
     variable it is in reach by), the result's variable, whether a global,
     and its record; and what the expansion (Expand) substitutes in a copy
     of the body: the parameter's type names realised, and the body's
     datatypes by the application's instances (Translate.functorTypes) *)
  type callCode = {func : int, arg : record, argVar : int option, result : int, global : bool, record : record,
                   bound : (tycon * tyfcn) list, made : (tycon * tycon) list}
  fun spanKey ({file, start, stop} : Source.span) : string =
    file ^ "\000" ^ Int.toString start ^ "\000" ^ Int.toString stop
  val bodies : functorCode StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Elaborate.bodies", bodies)
  val calls : callCode StringMap.map ref = ref StringMap.empty
  val () = CompilerState.cellRoot ("Elaborate.calls", calls)
  fun bodyAt (sp : Source.span) : functorCode option = StringMap.find (!bodies, spanKey sp)
  fun callAt (sp : Source.span) : callCode option = StringMap.find (!calls, spanKey sp)

  (* A datatype two specifications of a signature give, whose first one the
     tables hold (specDatatypes): what is built or taken apart through a
     later one is typed as the tables are, by the first's constructors. Their
     arguments are each specification's types, and where the first names one
     of the signature's own names and a later one another -- MLton's
     amd64.Register.t and mlton.live.amd64.Register.t, which no equation
     shares -- every argument that matches makes them one type, its
     datatype's constructor taking one argument: the later's name is the
     first's in the code's types (Ty.realizations, which Ty.convert and
     Ty.shapeOf read), the two datatypes so made one by their constructors in
     turn. Elaboration keeps them apart, as the Definition does. Names of
     one arity alone; where one is not the signature's own the other is made
     it; nothing else is made one. In either mode, so that a layout read
     through them is the same *)
  fun identify (own : tycon -> bool, firsts : (string * valstatus) list IntMap.map,
                pairs : ((string * valstatus) list * (string * valstatus) list) list) : unit =
    let
      val named : tycon IntMap.map ref = ref IntMap.empty
      fun resolve (c : tycon) = case IntMap.find (!named, #stamp c) of SOME c' => resolve c' | NONE => c
      fun free (c : tycon) = own c andalso not (isSome (StampTable.find (Ty.realizations, #stamp c)))
      val work = ref pairs
      fun name (y : tycon, x : tycon) =
        (named := IntMap.insert (!named, #stamp y, x);
         case (IntMap.find (firsts, #stamp x), IntMap.find (firsts, #stamp y)) of
           (SOME cx, SOME cy) => work := (cx, cy) :: !work
         | _ => ())
      fun same (a : ty, b : ty) : unit =
        case (prune a, prune b) of
          (TCon (x, xs), TCon (y, ys)) =>
            let val (x, y) = (resolve x, resolve y)
            in
              if #stamp x = #stamp y orelse #arity x <> #arity y then ()
              else if free y then name (y, x)
              else if free x then name (x, y)
              else ();
              if List.length xs = List.length ys then ListPair.app same (xs, ys) else ()
            end
        | (TRecord fs, TRecord gs) =>
            if List.map #1 fs = List.map #1 gs then ListPair.app (fn ((_, a), (_, b)) => same (a, b)) (fs, gs) else ()
        | (TArrow (a1, b1), TArrow (a2, b2)) => (same (a1, a2); same (b1, b2))
        | _ => ()
      fun argOf (Con {scheme, ...}) = (case prune scheme of TArrow (a, _) => SOME a | _ => NONE)
        | argOf _ = NONE
      fun pair (first, later) =
        let
          (* each name's first constructor in first *)
          val byName = List.foldl (fn ((m, f), t) => if StringMap.member (t, m) then t else StringMap.insert (t, m, f))
                                  StringMap.empty first
        in
          List.app (fn (n, v) =>
                       case (StringMap.find (byName, n), argOf v) of
                         (SOME f, SOME b) => (case argOf f of SOME a => same (a, b) | NONE => ())
                       | _ => ()) later
        end
      fun loop () = case !work of [] => () | p :: rest => (work := rest; pair p; loop ())
    in
      loop ();
      IntMap.appi (fn (s, c) => Ty.bindRealization (s, TName (resolve c))) (!named)
    end

  (* The datatypes a signature specifies that the compiler's tables do not
     have, under the names an instance of the signature gave them (rule
     65): their constructors from the specification's, with their schemes
     and tags -- what a functor's body is compiled against, and a dynamic
     module's program (StrDynamic). Where no code is made only what elaboration
     reads of them, the constructors, which a unit's static layer holds as
     a compile's does (UnitBasis.staticTycon).
     A name two specifications give is entered once, from the first in the
     order of the names, whether code is made or not: sharing joins two
     structures that each specify the datatype, and their constructors'
     types may name types the sharing leaves apart (MLton's
     amd64-allocate-registers.sig shares a structure with a view of it
     that has Operand but not Register). Taken from the last where no code
     was made, the analysis wrote other bytes than the compile. The names a
     later one's constructors take are the first's in the code's types
     (identify) *)
  fun specDatatypes (code : bool, isNew : tycon -> bool, e : env) : int list =
    let
      val specified : int list ref = ref []
      (* each name's first specification's constructors, and each later one
         with the first's *)
      val seen : (string * valstatus) list IntMap.map ref = ref IntMap.empty
      val later : ((string * valstatus) list * (string * valstatus) list) list ref = ref []
      fun datatypes (Env {tys, strs, ...}) =
        (StringMap.app (fn TyStr {fcn = TName c, cons = cs as _ :: _} =>
                           if not (isNew c) then ()
                           else if IntMap.member (!seen, #stamp c) then later := (valOf (IntMap.find (!seen, #stamp c)), cs) :: !later
                           else
                             let
                               val () = (specified := #stamp c :: !specified; seen := IntMap.insert (!seen, #stamp c, cs))
                               fun result t = case prune t of TArrow (_, r) => prune r | r => r
                               val params = case cs of
                                              (_, Con {scheme, ...}) :: _ =>
                                                (case result scheme of
                                                   TCon (_, args) => List.mapPartial (fn a => case prune a of
                                                                                                TVar (ref (Unbound {id, ...})) => SOME id
                                                                                              | _ => NONE) args
                                                 | _ => [])
                                            | _ => []
                               val cons = List.mapPartial (fn (n, Con {scheme, info}) =>
                                                                SOME (#tag info, n, case prune scheme of TArrow (a, _) => SOME a | _ => NONE)
                                                            | _ => NONE) cs
                               val sorted = Types.sortBy (fn ((t, _, _), (u, _, _)) => t < u) cons
                             in
                               if code then Ty.bindDatatype (#stamp c, {params = params, cons = sorted}) else ();
                               dataCons := IntMap.insert (!dataCons, #stamp c, cs)
                             end
                         | _ => ()) tys;
         StringMap.app datatypes strs)
    in datatypes e; identify (isNew, !seen, List.rev (!later)); !specified end

  (* The parameter's values and exceptions as local variables of the
     function the body is compiled to, fresh ones *)
  fun localParam (Env {vals, tys, strs, origins}) : env =
    let
      fun value v =
        case v of
          Val {scheme, ...} =>
            let val s = freshStamp () in Ty.bindVar (s, scheme); Val {scheme = scheme, stamp = s, global = false} end
        | Exn {ty, info} =>
            if isSome (#builtin info) then v
            else
              let
                val s = freshStamp ()
                val () = Ty.bindExn (s, case prune ty of TArrow (a, _) => SOME a | _ => NONE)
              in Exn {ty = ty, info = {name = #name info, stamp = s, isGlobal = false, hasArg = #hasArg info, builtin = NONE}} end
        | other => other
    in Env {vals = StringMap.map value vals, tys = tys, strs = StringMap.map localParam strs, origins = origins} end

  (* An application's result: the summary's values and exceptions given
     fresh variables -- globals at the top level, locals in a body -- which
     the call's result sets; an exception a value specification gave as a
     value is a value then *)
  fun freshSlots (g : bool, Env {vals, tys, strs, origins}) : env =
    let
      fun bindVal (scheme : ty) : valstatus =
        let val s = freshStamp () in Ty.bindVar (s, scheme); Val {scheme = scheme, stamp = s, global = g} end
      fun value v =
        case v of
          Val {scheme, ...} => bindVal scheme
        | ExnAsVal {ty, ...} => bindVal ty
        | Exn {ty, info} =>
            if isSome (#builtin info) then v
            else
              let
                val s = freshStamp ()
                val () = Ty.bindExn (s, case prune ty of TArrow (a, _) => SOME a | _ => NONE)
              in Exn {ty = ty, info = {name = #name info, stamp = s, isGlobal = g, hasArg = #hasArg info, builtin = NONE}} end
        | other => other
    in Env {vals = StringMap.map value vals, tys = tys, strs = StringMap.map (fn e => freshSlots (g, e)) strs, origins = origins} end

  (* The type names made from lo on that an environment names directly
     (the static layer's generated names), and the additional names made
     from lo on reachable only through their opaque realisations
     (Ty.realizations, the ABI layer's hidden names): splitting the two
     keeps the static layer independent of ABI realisations while letting
     an application make every body-generated name fresh. *)
  fun generatedSplit (lo : int, e : env) : tycon list * tycon list =
    let
      val direct : tycon IntMap.map ref = ref IntMap.empty
      fun shallowName (c : tycon) =
        if #stamp c < lo orelse IntMap.member (!direct, #stamp c) then ()
        else direct := IntMap.insert (!direct, #stamp c, c)
      fun shallowTy t =
        case prune t of
          TVar _ => ()
        | TCon (c, args) => (shallowName c; List.app shallowTy args)
        | TRecord fields => List.app (fn (_, a) => shallowTy a) fields
        | TArrow (a, b) => (shallowTy a; shallowTy b)
      val () = appEnvTypes shallowTy e
      val gen = IntMap.values (!direct)
      val extra : tycon IntMap.map ref = ref IntMap.empty
      fun deepName (c : tycon) =
        if #stamp c < lo orelse IntMap.member (!direct, #stamp c) orelse IntMap.member (!extra, #stamp c) then ()
        else (extra := IntMap.insert (!extra, #stamp c, c); follow (#stamp c))
      and follow s =
        case StampTable.find (Ty.realizations, s) of
          SOME (TName c') => deepName c'
        | SOME (TAbbrev (_, t)) => deepTy t
        | NONE => ()
      and deepTy t =
        case prune t of
          TVar _ => ()
        | TCon (c, args) => (deepName c; List.app deepTy args)
        | TRecord fields => List.app (fn (_, a) => deepTy a) fields
        | TArrow (a, b) => (deepTy a; deepTy b)
      val () = List.app (fn c => follow (#stamp c)) gen
    in (gen, IntMap.values (!extra)) end

  (* A name an application's summary made fresh (c'), in place of the
     body's (c): a datatype's constructors with the types the application
     realised (phi), and the layout the body gave them (D5); an opaque
     name's realisation, realised *)
  fun instance (phi : realisation, c : tycon, c' : tycon) : unit =
    ((case IntMap.find (!Ty.datatypes, #stamp c) of
        SOME info =>
          (Ty.bindInfo (#stamp c', Ty.mapArgs (fn Ty.FromElab x => Ty.FromElab (realize (phi, x)) | d => d) info);
           Ty.pinLayout (#stamp c', Ty.elabLayout (#stamp c)))
      | NONE =>
          (* all a static layer read alone says of how it lies *)
          Option.app (fn l => Ty.pinLayout (#stamp c', l)) (IntMap.find (!Ty.pinned, #stamp c)));
     (case StampTable.find (Ty.realizations, #stamp c) of
        SOME f => Ty.bindRealization (#stamp c', realizeFcn (phi, f))
      | NONE => ());
     (case IntMap.find (!dataCons, #stamp c) of
        SOME cs => dataCons := IntMap.insert (!dataCons, #stamp c',
                                              List.map (fn (n, Con {scheme, info}) => (n, Con {scheme = realize (phi, scheme), info = info})
                                                         | x => x) cs)
      | NONE => ()))

  (* The constructors whose layout a parameter's signature leaves open
     (D4), of the datatypes it specifies: one whose argument is one of its
     abstract types, which the argument may realise as a tuple, laid out
     flat where the specification reads it boxed; and one whose argument is
     a tuple, which it reads flat, and which boxes it where the argument's
     datatype is one that a functor declared with a type of its parameter's
     in that place (D5: instance). In the order of the signature's types,
     then its structures', by name, each datatype's by tag: the datatype,
     the tag, the constructor's scheme and the number of fields the
     specification reads, 0 where it reads the argument boxed *)
  fun constructorsRead ({bound, env = pe, ...} : SigMatch.sigma) : (tycon * int * ty * int) list =
    let
      val boundSet = List.foldl (fn (b : tycon, m) => IntMap.insert (m, #stamp b, ())) IntMap.empty bound
      fun isBound (c : tycon) = IntMap.member (boundSet, #stamp c)
      (* the datatypes the signature itself specifies: not Ty.datatypes, which
         only a compile that makes code fills with them (specDatatypes), so
         that a compile that makes none judges as one that makes it *)
      fun specified (Env {tys, strs, ...}, m) =
        StringMap.foldl specified
          (StringMap.foldl (fn (TyStr {fcn = TName c, cons = _ :: _}, m) => IntMap.insert (m, #stamp c, ()) | (_, m) => m) m tys)
          strs
      val datatypes = specified (pe, IntMap.empty)
      fun isDatatype (c : tycon) = IntMap.member (datatypes, #stamp c)
      fun opens (c, cs) =
        List.mapPartial (fn (_, Con {scheme, info}) =>
                              (case prune scheme of
                                 TArrow (arg, _) =>
                                   let fun of' fields = SOME (#tag info, (c, #tag info, scheme, fields))
                                   in
                                     case (prune arg, Ty.shapeOf arg) of
                                       (_, SOME n) => of' n
                                     | (TCon (u, _), NONE) => if isBound u andalso not (isDatatype u) then of' 0 else NONE
                                     | _ => NONE
                                   end
                               | _ => NONE)
                          | _ => NONE) cs
      fun byTag l = Types.sortBy (fn ((t, _), (u, _)) => t < u) l
      (* a datatype two specifications give (sharing a structure with a view
         of it) is the first's, in the order of the names, as specDatatypes
         enters it: the constructors the code's tables hold, one function
         for each, of the type they give its argument. A constructor of each
         made each its descriptor and its functions, which the body's code
         took the last's of, of another type than its tables' *)
      fun go (Env {tys, strs, ...}, (seen, acc)) =
        let
          val (seen, acc) =
            List.foldl (fn ((_, TyStr {fcn = TName c, cons = cs as _ :: _}), (seen, acc)) =>
                             if isBound c andalso not (IntMap.member (seen, #stamp c))
                             then (IntMap.insert (seen, #stamp c, ()), List.revAppend (List.map #2 (byTag (opens (c, cs))), acc))
                             else (seen, acc)
                         | (_, x) => x)
                       (seen, acc) (StringMap.toList tys)
        in List.foldl (fn ((_, e), x) => go (e, x)) (seen, acc) (StringMap.toList strs) end
    in List.rev (#2 (go (pe, (IntMap.empty, [])))) end
  (* All but one read flat of a tag past those a descriptor's functions can
     build: an argument that boxes that one is refused (descriptors), and
     one that is read boxed is where the functor is declared *)
  fun isOpenCon (_ : tycon, tag : int, _ : ty, fields : int) : bool = tag < Ty.flatTags orelse fields = 0
  val openConstructors : SigMatch.sigma -> (tycon * int * ty * int) list = List.filter isOpenCon o constructorsRead

  (* What a virtual or dynamic functor's ABI is that its signatures do not
     say (D22), in its fingerprint with them: the ABI's version; the
     calling convention, a function of the parameter's record to the
     result's, which the unit that implements the functor exports as the
     one slot of a record; and the records, the parameter's and the
     result's, as the code makes them -- each slot by name, in order, a
     value's or an exception's (valSlots), each descriptor of an open
     constructor (openConstructors), then each substructure's record. A
     program and a module compiled by two compilers that make them
     otherwise are two ABIs, refused at link or load *)
  val functorAbiVersion = "functor ABI 2"
  val functorConvention = "the function of the parameter's record to the result's, the one slot of the record exported"
  fun recordShape (e : env, descs : string list) : string =
    "(" ^ String.concatWith " " (List.map #1 (valSlots e) @ descs
                                 @ List.map (fn (n, s) => n ^ " " ^ recordShape (s, [])) (StringMap.toList (strs e))) ^ ")"
  fun functorShape (param : SigMatch.sigma, result : SigMatch.sigma) : string =
    String.concatWith "\000"
      [functorAbiVersion, functorConvention,
       recordShape (#env param, List.map (fn (c, tag, _, _) => "#" ^ #name c ^ "." ^ Int.toString tag) (openConstructors param)),
       recordShape (#env result, [])]
  (* the type of a virtual or dynamic functor's function: of a record of the
     parameter's slots, its descriptors' and its structures', to one of the
     result's *)
  fun functorTy (param : SigMatch.sigma, result : env) : ty =
    TArrow (recordTyOf (List.length (valSlots (#env param)) + List.length (openConstructors param)
                        + StringMap.size (strs (#env param))),
            recordTyOf (List.length (valSlots result) + StringMap.size (strs result)))

  (* How the constructors of a datatype lie, by tag (Ty.elabLayout): what
     its specification's constructors give, an abstract type's argument
     boxed, or what the datatype that matched it was fixed to *)
  fun consLayout (cs : (string * valstatus) list) : (int * int option) list =
    let
      val ls = List.mapPartial (fn (_, Con {scheme, info}) =>
                                     SOME (#tag info, case prune scheme of TArrow (a, _) => Ty.shapeOf a | _ => NONE)
                                 | _ => NONE) cs
    in Types.sortBy (fn ((t, _), (u, _)) => t < u) ls end
  (* An implementation exported (_export) whose datatype the signature
     specifies lies as the specification says: a program compiled against
     the signature alone lays it out from what the specification's types
     say, a constructor whose argument is an abstract type boxed, and takes
     apart what the module makes so. One laid out otherwise, an argument
     the implementation realises as a tuple, is refused *)
  fun checkExportedLayouts (sp : Source.span, spec : env, actual : env) : unit =
    let
      fun go (path, Env {tys, strs, ...}, Env {tys = tys', strs = strs', ...}) =
        (StringMap.appi (fn (n, TyStr {cons = cs as _ :: _, ...}) =>
                            (case StringMap.find (tys', n) of
                               SOME (TyStr {fcn = TName c, cons = cs' as _ :: _}) =>
                                 let
                                   val wanted = consLayout cs
                                   (* the layout of the datatype that matched: fixed, or
                                      what its realised types give *)
                                   val given = case Ty.pinnedLayout (#stamp c) of SOME l => l | NONE => consLayout cs'
                                 in
                                   case List.find (fn ((t, a), (_, b)) => a <> b) (ListPair.zip (wanted, given)) of
                                     SOME ((t, a), (_, b)) =>
                                       let
                                         fun lies NONE = "boxed" | lies (SOME k) = "in " ^ Int.toString k ^ " fields"
                                         val con = case List.find (fn (_, Con {info, ...}) => #tag info = t | _ => false) cs of
                                                     SOME (name, _) => name
                                                   | NONE => Int.toString t
                                       in
                                         err (sp, "_export: the constructor " ^ con ^ " of " ^ path ^ n ^ " lies " ^ lies b
                                                  ^ " in the implementation, where a program compiled against the signature "
                                                  ^ "alone lays it " ^ lies a
                                                  ^ (if isSome a then "" else " (its argument's type is abstract there)"))
                                       end
                                   | NONE => ()
                                 end
                             | _ => ())
                          | _ => ()) tys;
         StringMap.appi (fn (n, e) => case StringMap.find (strs', n) of
                                        SOME e' => go (path ^ n ^ ".", e, e')
                                      | NONE => ()) strs)
    in go ("", spec, actual) end

  (* the open constructors of the bodies elaborated, by the stamp of the
     parameter's datatype, then by tag (the latest entered of a tag): what
     Translate and ToMid build and take apart such a constructor by *)
  val opened : openCon IntMap.map IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Elaborate.opened", opened)
  fun openAt (stamp : int, tag : int) : openCon option =
    case IntMap.find (!opened, stamp) of
      SOME byTag => IntMap.find (byTag, tag)
    | NONE => NONE
  fun hasOpen (stamp : int) : bool = IntMap.member (!opened, stamp)
  (* a constructor of the scheme given used: its body makes the functions
     for it, where it is open (Translate.openFuns) *)
  (* what the code of a unit's functors and applications was made from,
     forgotten once the unit is compiled (Pipeline.unitOf): no later unit's
     code reads it, and it holds their environments and types *)
  fun forgetUnitCode () : unit =
    (bodies := StringMap.empty; calls := StringMap.empty; opened := IntMap.empty)

  fun noteOpen (scheme : ty, info : Ast.coninfo) : unit =
    if IntMap.isEmpty (!opened) orelse not (#hasArg info) then ()
    else
      case prune (case prune scheme of TArrow (_, r) => r | r => r) of
        TCon (c, _) => (case openAt (#stamp c, #tag info) of SOME {used, ...} => used := true | NONE => ())
      | _ => ()

  (* An argument's descriptors for a parameter's open constructors: its
     datatype's layout of each (phi), or, where its datatype is the
     parameter's of the body the application is in, that body's
     descriptor *)
  (* how a functor's parameter reads its constructors (constructorsRead), by
     the global of its function, worked out once: its parameter's signature
     does not change *)
  val openMemo : (tycon * int * ty * int) list StampTable.table ref = ref (StampTable.table 64)
  val () = CompilerState.refRoot ("Elaborate.openMemo", openMemo, StampTable.copy)
  (* how a datatype's constructors lie, as the code's tables say
     (Ty.elabLayout); where no code is made a datatype a functor's parameter
     specifies is not in them (specDatatypes), so from the constructors
     elaboration entered of it, which say the same: an application in the
     body to the parameter's datatype is checked as a compile checks it *)
  fun layoutAt (stamp : int) : (int * int option) list =
    case (Ty.elabLayout stamp, !makesCode) of
      ([], false) =>
        (case IntMap.find (!dataCons, stamp) of
           SOME cs => List.mapPartial (fn (_, Con {scheme, info}) =>
                                            SOME (#tag info, case prune scheme of TArrow (a, _) => Ty.shapeOf a | _ => NONE)
                                        | _ => NONE) cs
         | NONE => [])
    | (l, _) => l
  fun descriptors (code : int, paramSig : SigMatch.sigma, phi : realisation, sp : Source.span) : desc list =
    let
      (* each datatype's layout by tag (the first of a tag), made once for
         the application rather than searched for each constructor *)
      val layouts : int option IntMap.map IntMap.map ref = ref IntMap.empty
      fun layoutOfTag (stamp : int, tag : int) : int option option =
        let
          val byTag =
            case IntMap.find (!layouts, stamp) of
              SOME byTag => byTag
            | NONE =>
                let val byTag = List.foldl (fn ((t, n), m) => if IntMap.member (m, t) then m else IntMap.insert (m, t, n))
                                           IntMap.empty (layoutAt stamp)
                in layouts := IntMap.insert (!layouts, stamp, byTag); byTag end
        in IntMap.find (byTag, tag) end
      fun one (con as (c, tag, _, fields)) =
        let
          (* the argument's datatype, not a name an opaque ascription gave it *)
          val a = case Option.mapPartial fcnIsName (IntMap.find (phi, #stamp c)) of
                    SOME a => Ty.behind a
                  | NONE => Error.bug ("a datatype of a parameter realised by no type name: " ^ #name c)
          val outer = openAt (#stamp a, tag)
          val given = case outer of
                        SOME {fields, ...} => fields
                      | NONE => (case layoutOfTag (#stamp a, tag) of SOME (SOME n) => n | _ => 0)
        in
          if fields = 0 andalso given > Ty.maxFlat then
            err (sp, "the argument lays out a constructor of " ^ #name c ^ " in " ^ Int.toString given
                     ^ " fields, more than the " ^ Int.toString Ty.maxFlat ^ " a descriptor may give")
          else if not (isOpenCon con) then
            if given = fields then NONE
            else err (sp, "the argument boxes the argument of constructor " ^ Int.toString tag ^ " of " ^ #name c
                          ^ ", which is past what a descriptor can build")
          else SOME (case outer of
                       SOME {desc, ...} => DescVar desc
                     | NONE => DescLayout {stamp = #stamp a, name = #name a, arity = #arity a, tag = tag})
        end
    in
      List.mapPartial one
        (case StampTable.find (!openMemo, code) of
           SOME l => l
         | NONE => let val l = constructorsRead paramSig in StampTable.insert (!openMemo, code, l); l end)
    end

  (* ------------------------------------------------------------------ *)
  (* Types                                                                *)
  fun elabTy (env, scope : scope, level, t : Ast.ty) : ty =
    case t of
      TyVar (v, sp, _) =>
        (case StringMap.find (!scope, v) of
           SOME t => t
         | NONE => err (sp, "unbound type variable " ^ v))
    | TyRecord (fields, sp, _) =>
        (checkDupLabels (fields, sp);
         TRecord (sortFields (List.map (fn (l, t, _) => (l, elabTy (env, scope, level, t))) fields)))
    | TyTuple (ts, _, _) => tupleTy (List.map (fn t => elabTy (env, scope, level, t)) ts)
    | TyCon (args, longid, sp, _) =>
        let
          val args' = List.map (fn t => elabTy (env, scope, level, t)) args
          val () =
            case longid of
              ([], name) =>
                if String.isPrefix "_" name andalso not (!allowPrim)
                then err (sp, "_prim is only allowed when compiling with --allow-prim")
                else ()
            | _ => ()
        in
          (Env.noteUse (env,"t",longid,sp);keptStr (env, #1 longid, sp);case findTy (env, longid) of
            NONE => err (sp, "unbound type constructor: " ^ longidToString longid)
          | SOME (TyStr {fcn, ...}) =>
              if List.length args' <> fcnArity fcn then
                err (sp, "type constructor " ^ longidToString longid ^ " expects " ^ Int.toString (fcnArity fcn)
                         ^ " argument(s) but got " ^ Int.toString (List.length args'))
              else applyFcn (fcn, args'))
        end
    | TyArrow (a, b, _, _) => TArrow (elabTy (env, scope, level, a), elabTy (env, scope, level, b))

  (* A generic parameter variable for type abbreviations and datatypes. *)
  fun paramVar (name : string) : int * ty =
    let val t = freshTvar (genericLevel, KPlain, String.isPrefix "''" name)
    in
      case t of
        TVar (ref (Unbound {id, ...})) => (id, t)
      | _ => Error.bug "paramVar"
    end

  (* ------------------------------------------------------------------ *)
  (* Patterns                                                             *)
  fun bindingsToEnv (bindings : (string * valstatus) list) =
    List.foldl (fn ((n, v), e) => bindVal (e, n, v)) Env.empty bindings

  fun lookupCon (env, longid, sp) =
    (keptStr (env, #1 longid, sp);case findVal (env, longid) of
      SOME (Con c) => (Env.noteUse (env,"v",longid,sp);SOME (Con c))
    | SOME (Exn e) => (Env.noteUse (env,"v",longid,sp);SOME (Exn e))
    | SOME _ => NONE                       (* values, including constructors that lost their status *)
    | NONE =>
        (case longid of
           ([], _) => NONE
         | _ => err (sp, "unbound constructor: " ^ longidToString longid)))

  fun elabPat (env, level, scope, isGlobal, p : pat, bound : (string * span) list ref)
      : ty * (string * valstatus) list =
    let
      (* An alternative of an or-pattern after the first binds the variables
         of the first, to the same stamps and types: shares holds their
         bindings, the innermost or-pattern's first, with the names the
         alternative has bound so far. *)
      val shares : ((string * (int * ty * (string * valstatus))) list * string list ref) list ref = ref []
      fun bindVar (name, sp) =
        case !shares of
          (share, seen) :: _ =>
            (checkBindable (name, sp, true);
             if List.exists (fn n => n = name) (!seen) then err (sp, "duplicate variable '" ^ name ^ "' in pattern")
             else seen := name :: !seen;
             case List.find (fn (n, _) => n = name) share of
               SOME (_, b) => b
             | NONE => err (sp, "variable '" ^ name ^ "' is not bound by the first alternative of the or-pattern"))
        | [] =>
            (checkBindable (name, sp, true);
             if List.exists (fn (n, _) => n = name) (!bound) then
               err (sp, "duplicate variable '" ^ name ^ "' in pattern")
             else bound := (name, sp) :: !bound;
             let
               val stamp = freshStamp ()
               val t = fresh level
             in
               Ty.bindVar (stamp, t); Ty.nameVar (stamp, name, t); Env.noteStamp (stamp,name,sp);
               (stamp, t, (name, Val {scheme = t, stamp = stamp, global = isGlobal}))
             end)
      fun elab p =
        case p of
          PWild (sp, n) => let val t = fresh level in Witness.nodeType (n, sp, t); (t, []) end
        | PScon (sc, slot, sp, n) => (sconTy (level, sc, slot, sp, n), [])
        | PVar (longid as (path, name), slot, sp, n) =>
            (case lookupCon (env, longid, sp) of
               SOME (Con {scheme, info}) =>
                 if #hasArg info then err (sp, "constructor " ^ name ^ " expects an argument")
                 else
                   let val t = Unify.instantiate (level, scheme)
                   in slot := SOME (PICon info); Witness.instance (n, sp, t); (t, []) end
             | SOME (Exn {ty, info}) =>
                 if #hasArg info then err (sp, "exception constructor " ^ name ^ " expects an argument")
                 else (slot := SOME (PIExn info); (ty, []))
             | _ =>
                 (case path of
                    [] => let val (stamp, t, b) = bindVar (name, sp)
                          in slot := SOME (PIVar (stamp, isGlobal)); (t, [b]) end
                  | _ => err (sp, longidToString longid ^ " is not a constructor")))
        | PRecord (fields, flex, slot, sp, _) =>
            let
              val () = checkDupLabels (fields, sp)
              val results = List.map (fn (l, p, _) => let val (t, bs) = elab p in ((l, t), bs) end) fields
              val ftys = sortFields (List.map #1 results)
              val bindings = List.concat (List.map #2 results)
            in
              if flex then
                let val r = freshFlex (level, ftys, false)
                in
                  case r of
                    TVar rr => pendingFlex := (rr, sp) :: !pendingFlex
                  | _ => ();
                  slot := SOME r;
                  (r, bindings)
                end
              else (TRecord ftys, bindings)
            end
        | PTuple ([], _, _) => (unitTy, [])
        | PTuple (ps, _, _) =>
            let val results = List.map elab ps
            in (tupleTy (List.map #1 results), List.concat (List.map #2 results)) end
        | PList (ps, sp, n) =>
            let
              val a = fresh level
              val results = List.map (fn p => let val (t, bs) = elab p
                                              in unifyAt (spanOfPat p, a, t, "list pattern element"); bs end) ps
              (* [] is a constructor whose instance nothing else records *)
              val () = case ps of [] => Witness.nodeType (n, sp, listTy a) | _ => ()
            in (listTy a, List.concat results) end
        | PApp (longid, slot, arg, sp, n) =>
            let
              val conTy =
                case lookupCon (env, longid, sp) of
                  SOME (Con {scheme, info}) =>
                    if not (#hasArg info) then err (sp, "constructor " ^ #name info ^ " takes no argument")
                    else
                      let val t = Unify.instantiate (level, scheme)
                      in noteOpen (scheme, info); slot := SOME (PICon info); Witness.instance (n, sp, t); t end
                | SOME (Exn {ty, info}) =>
                    if not (#hasArg info) then err (sp, "exception constructor " ^ #name info ^ " takes no argument")
                    else (slot := SOME (PIExn info); ty)
                | _ => err (sp, longidToString longid ^ " is not a constructor")
              val (targ, bs) = elab arg
            in
              case conTy of
                TArrow (dom, cod) => (unifyAt (spanOfPat arg, dom, targ, "constructor argument"); (cod, bs))
              | _ => Error.bug "constructor with argument has non-arrow type"
            end
        | PTyped (p, t, sp, _) =>
            let
              val (tp, bs) = elab p
              val ta = elabTy (env, scope, level, t)
            in unifyAt (sp, ta, tp, "pattern type annotation"); (ta, bs) end
        | PLayered (name, tyopt, p, slot, sp, _) =>
            let
              val (stamp, tv, b) = bindVar (name, sp)
              (* rule 43: an identifier of value status, or of none *)
              val () = case findVal (env, ([], name)) of
                         SOME (Con _) => err (sp, "constructor " ^ name ^ " cannot be bound by a layered pattern")
                       | SOME (Exn _) => err (sp, "exception constructor " ^ name ^ " cannot be bound by a layered pattern")
                       | _ => ()
              val () = slot := SOME (PIVar (stamp, isGlobal))
              val (tp, bs) = elab p
              val () = unifyAt (sp, tv, tp, "layered pattern")
              val () = case tyopt of
                         NONE => ()
                       | SOME t => unifyAt (sp, elabTy (env, scope, level, t), tv, "pattern type annotation")
            in (tv, b :: bs) end
        | POr (p1 :: rest, _, _) =>
            let
              val (t1, bs1) = elab p1
              val share = List.mapPartial (fn (name, st as Val {scheme, stamp, ...}) => SOME (name, (stamp, scheme, (name, st)))
                                            | _ => NONE) bs1
              fun alt p =
                let
                  val seen = ref []
                  val () = shares := (share, seen) :: !shares
                  val (t, _) = elab p
                  val () = shares := List.tl (!shares)
                in
                  case List.find (fn (n, _) => not (List.exists (fn m => m = n) (!seen))) share of
                    SOME (n, _) => err (spanOfPat p, "variable '" ^ n ^ "' is not bound by every alternative of the or-pattern")
                  | NONE => unifyAt (spanOfPat p, t1, t, "or-pattern alternative")
                end
            in List.app alt rest; (t1, bs1) end
        | POr ([], _, _) => Error.bug "an or-pattern of no alternative"
    in
      elab p
    end

  (* ------------------------------------------------------------------ *)
  (* Expressions                                                          *)
  (* What names the function of an application, where it is an identifier
     alone or in parentheses with a type, nested any number of times:
     4.7's conexp where it names a constructor or an exception --
     `(SOME : 'a -> 'a option) nil`, `((op :: : t) : t) (x, xs)`. The
     parser keeps no parentheses, so a typed expression in the function's
     place had them *)
  fun conexp (EVar (_, slot, _, _)) = !slot
    | conexp (ETyped (e, _, _, _)) = conexp e
    | conexp _ = NONE

  fun nonexpansive e =
    case e of
      EScon _ => true
    | EVar _ => true
    | EFn _ => true
    | EPrim _ => true
    | ESelect _ => true
    | ETuple (es, _, _) => List.all nonexpansive es
    | ERecord (fs, _, _) => List.all (fn (_, e, _) => nonexpansive e) fs
    | EList (es, _, _, _) => List.all nonexpansive es
    | ETyped (e, _, _, _) => nonexpansive e
    | EApp (f, a, _, _) =>
        (case conexp f of
           SOME (VCon (info, _)) => not (#isRef info) andalso nonexpansive a
         | SOME (VExn _) => nonexpansive a
         | _ => false)                     (* a constructor that lost its status is an ordinary variable *)
    | _ => false

  fun elabExp (env, level, scope : scope, e : exp) : ty =
    (Env.noteExpression (e,env);case e of
      EScon (sc, slot, sp, n) => sconTy (level, sc, slot, sp, n)
    | EVar (longid, slot, sp, n) =>
        (Env.noteUse (env,"v",longid,sp);keptStr (env, #1 longid, sp);case findVal (env, longid) of
           NONE => err (sp, "unbound variable or constructor: " ^ longidToString longid)
         | SOME (Val {scheme, stamp, global}) =>
             let val t = Unify.instantiate (level, scheme)
             in slot := SOME (if global then VGlobal (stamp, t) else VLocal (stamp, t)); t end
         | SOME (Con {scheme, info}) =>
             let val t = Unify.instantiate (level, scheme) in noteOpen (scheme, info); slot := SOME (VCon (info, t)); t end
         | SOME (Exn {ty, info}) => (slot := SOME (VExn (info, ty)); ty)
         | SOME (Prim {scheme, name}) =>
             let val t = Unify.instantiate (level, scheme)
             in registerOverloads (t, n, sp); slot := SOME (VBuiltin (name, t)); t end
         | SOME (ConAsVal {scheme, info}) =>
             let val t = Unify.instantiate (level, scheme) in noteOpen (scheme, info); slot := SOME (VConVal (info, t)); t end
         | SOME (ExnAsVal {ty, info}) => (slot := SOME (VExnVal (info, ty)); ty))
    | ERecord (fields, sp, _) =>
        (checkDupLabels (fields, sp);
         TRecord (sortFields (List.map (fn (l, e, _) => (l, elabExp (env, level, scope, e))) fields)))
    | ETuple ([], _, _) => unitTy
    | ETuple (es, _, _) => tupleTy (List.map (fn e => elabExp (env, level, scope, e)) es)
    | ESelect (lab, slot, sp, _) =>
        let
          val a = fresh level
          val r = freshFlex (level, [(lab, a)], false)
        in
          case r of TVar rr => pendingFlex := (rr, sp) :: !pendingFlex | _ => ();
          slot := SOME r;
          TArrow (r, a)
        end
    | EList (es, slot, _, _) =>
        let val a = fresh level
        in
          List.app (fn e => unifyAt (spanOfExp e, a, elabExp (env, level, scope, e), "list element")) es;
          slot := SOME (listTy a);
          listTy a
        end
    | ESeq (es, _, _) =>
        List.foldl (fn (e, _) => elabExp (env, level, scope, e)) unitTy es
    | ELet (decs, body, sp, _) =>
        let
          fun inside () =
            let val delta = elabDecs (env, level, false, scope, decs)
            in elabExp (plus (env, delta), level, scope, body) end
          (* a let inside sees to its own names *)
          fun declares d =
            case d of
              DDatatype _ => true
            | DAbstype _ => true
            | DLocal (a, b, _, _) => List.exists declares a orelse List.exists declares b
            | _ => false
        in
          if not (List.exists declares decs) then inside ()
          else
            let
              val first = !tyconCounter
              val (result, bound) = Unify.bindingOuter inside
            in
              Types.noEscape (first, sp, result);
              List.app (fn r => Types.noEscape (first, sp, TVar r)) bound;
              result
            end
        end
    | EApp (f, a, sp, _) =>
        let
          val tf = elabExp (env, level, scope, f)
          val ta = elabExp (env, level, scope, a)
        in
          case prune tf of
            TArrow (dom, cod) => (unifyAt (spanOfExp a, dom, ta, "function argument"); cod)
          | _ =>
            let val r = fresh level
            in unifyAt (sp, tf, TArrow (ta, r), "function application"); r end
        end
    | ETyped (e, t, sp, _) =>
        let
          val te = elabExp (env, level, scope, e)
          val ta = elabTy (env, scope, level, t)
        in unifyAt (sp, ta, te, "type annotation"); ta end
    | EAndalso (a, b, _, _) =>
        (unifyAt (spanOfExp a, boolTy, elabExp (env, level, scope, a), "operand of andalso");
         unifyAt (spanOfExp b, boolTy, elabExp (env, level, scope, b), "operand of andalso");
         boolTy)
    | EOrelse (a, b, _, _) =>
        (unifyAt (spanOfExp a, boolTy, elabExp (env, level, scope, a), "operand of orelse");
         unifyAt (spanOfExp b, boolTy, elabExp (env, level, scope, b), "operand of orelse");
         boolTy)
    | EHandle (e, rules, sp, _) =>
        let val te = elabExp (env, level, scope, e)
        in elabMatch (env, level, scope, rules, exnTy, te, false, sp); te end
    | ERaise (e, sp, n) =>
        let
          val () = unifyAt (spanOfExp e, exnTy, elabExp (env, level, scope, e), "argument of raise")
          val t = fresh level
        in Witness.nodeType (n, sp, t); t end
    | EIf (c, t, e, _, _) =>
        let
          val () = unifyAt (spanOfExp c, boolTy, elabExp (env, level, scope, c), "condition of if")
          val tt = elabExp (env, level, scope, t)
          val te = elabExp (env, level, scope, e)
        in unifyAt (spanOfExp e, tt, te, "branches of if"); tt end
    | EWhile (c, b, _, _) =>
        (unifyAt (spanOfExp c, boolTy, elabExp (env, level, scope, c), "condition of while");
         ignore (elabExp (env, level, scope, b));
         unitTy)
    | ECase (e, rules, sp, _) =>
        let
          val te = elabExp (env, level, scope, e)
          val res = fresh level
        in elabMatch (env, level, scope, rules, te, res, true, sp); res end
    | EFn (rules, slot, sp, _) =>
        let
          val arg = fresh level
          val res = fresh level
        in elabMatch (env, level, scope, rules, arg, res, true, sp); slot := SOME (TArrow (arg, res)); TArrow (arg, res) end
    | EPrim (name, t, slot, sp, _) =>
        if not (!allowPrim) then err (sp, "_prim is only allowed when compiling with --allow-prim")
        else
          (case Prims.find name of
             NONE => err (sp, "unknown primitive '" ^ name ^ "'")
           (* the raw-address family is rhc's Core's alone, which names it in
              Mid text: no SML program reaches it, --allow-prim or not, but
              a unit annotated allowAddress, rhc's door for its interpreter
              (docs/ffi/addresses.md) *)
           | SOME _ =>
               if Prims.address name andalso not (!allowAddress) then
                 err (sp, "primitive '" ^ name ^ "' takes a raw address, which only rhc's Core names")
               else let val ty = elabTy (env, scope, level, t) in slot := SOME ty; ty end))

  (* Section 4.11: a fn match must be exhaustive, every match irredundant. *)
  and elabMatch (env, level, scope, rules : mrule list, argTy, resTy, exhaustive : bool, sp) =
    (List.app (fn (p, e) =>
                 let
                   val bound = ref []
                   val (tp, bindings) = elabPat (env, level, scope, false, p, bound)
                   val () = unifyAt (spanOfPat p, argTy, tp, "pattern")
                   val env' = plus (env, bindingsToEnv bindings)
                   val te = elabExp (env', level, scope, e)
                 in unifyAt (spanOfExp e, resTy, te, "result of match rule") end) rules;
     deferCheck (fn () => Exhaust.checkMatch (List.map #1 rules, sp, exhaustive)))

  (* ------------------------------------------------------------------ *)
  (* Declarations. Return the environment delta.                          *)
  and elabDecs (env, level, top, scope, decs : dec list) : env =
    let
      fun go ([], _, delta, _) = delta
        | go (d :: rest, env, delta, from) =
          let val span=spanOfDec d
              val ()=Env.noteScope ({file= #file span,start=from,stop= #stop span},env)
              val d' = elabDec (env, level, top, scope, d)
          in go (rest, plus (env, d'), plus (delta, d'), #stop span) end
    in go (decs, env, Env.empty,case decs of [] => 0 | d::_ => #start (spanOfDec d)) end

  (* A declaration, and the contexts its kind of declaration ends: a value
     declaration's, for overloading under --overloading=binding (at any
     depth) and declaration (at structure level), and for its free type
     variables under --free-tyvars=dummy (at structure level, as SML/NJ's
     dummy types); an abstype at structure level is one declaration there *)
  and elabDec (args as (_, _, top, _, d) : env * int * bool * scope * dec) : env =
    let
      fun ends (delta : env) : env =
        (if top andalso !abstypeDepth = 0 then
           ((case !overloading of OverDeclaration => resolvePending () | _ => ());
            case !freeTyvars of FreeDummy => newTypes (ref 0, [], delta, spanOfDec d, NONE) | _ => ())
         else ();
         delta)
      fun value () = ends (case !overloading of OverBinding => overloadContext (fn () => elabDecIn args) | _ => elabDecIn args)
    in
      case d of
        DVal _ => value ()
      | DValRec _ => value ()
      | DFun _ => value ()
      | DAbstype _ =>
          if top then
            let
              val saved = !abstypeDepth
              val () = abstypeDepth := saved + 1
              val delta = elabDecIn args handle e => (abstypeDepth := saved; raise e)
            in abstypeDepth := saved; ends delta end
          else elabDecIn args
      | _ => elabDecIn args
    end

  (* Rule 25: the bindings pat = exp of a value declaration in scope, what
     they bind and those of them to generalise (generaliseAll). The type of
     an expansive one is lowered here, before any binding of the declaration
     is generalised: they may share an explicit type variable *)
  and plainBindings (env, level, top, scope, binds) =
    let
      val each =
        List.map (fn (p, e) =>
                     let
                       val te = elabExp (env, level + 1, scope, e)
                       val bound = ref []
                       val (tp, bindings) = elabPat (env, level + 1, scope, globalAt top, p, bound)
                       val () = unifyAt (spanOfPat p, tp, te, "val binding")
                       val closes = nonexpansive e
                       val () = if closes then () else Unify.lowerLevels (level, tp)
                       (* 4.11: reported except for components of a top-level declaration *)
                       val () = if top then () else deferCheck (fn () => Exhaust.checkBinding (p, spanOfPat p))
                     in (bindings, if closes then [(tp, spanOfPat p, idOfPat p, spanOfPat p)] else []) end) binds
    in (List.concat (List.map #1 each), List.concat (List.map #2 each)) end

  and elabDecIn (env, level, top, outerScope : scope, d : dec) : env =
    case d of
      DVal (tvs, binds, sp, _) =>
        let
          val (scope, scoped) = valScope (outerScope, tvs, d, level + 1, sp)
          val (flat, closing) = plainBindings (env, level, top, scope, binds)
          val () = generaliseAll (level, closing)
          fun checkDups [] = ()
            | checkDups ((n, _) :: rest) =
              if List.exists (fn (m, _) => m = n) rest then err (sp, "duplicate variable '" ^ n ^ "' in val declaration")
              else checkDups rest
        in
          checkDups flat; checkGeneralised (scope, scoped, level, sp);
          if top andalso !flexRecords = FlexDeclaration then settleFlex () else ();
          bindingsToEnv flat
        end
    | DValRec (tvs, plain, recs, sp, _) =>
        let
          val (scope, scoped) = valScope (outerScope, tvs, d, level + 1, sp)
          (* rules 25 and 26: the plain bindings see nothing of the
             declaration, the recursive ones each other alone *)
          val (plainVars, closing) = plainBindings (env, level, top, scope, plain)
          fun isFn (EFn _) = true
            | isFn (ETyped (e, _, _, _)) = isFn e
            | isFn _ = false
          (* every variable of a binding's pattern is bound to the same function *)
          val prepared =
            List.map (fn (p, e) =>
                         let
                           val (vars, tys) =
                             case recBindVars p of
                               SOME r => r
                             | NONE => err (spanOfPat p, "val rec requires a variable on the left-hand side")
                           val () = if isFn e then () else err (spanOfExp e, "val rec right-hand side must be a function expression")
                           val tv = fresh (level + 1)
                           val bindings =
                             List.map (fn (name, slot, psp) =>
                                          let val stamp = freshStamp ()
                                          in
                                            checkBindable (name, psp, true);
                                            Ty.bindVar (stamp, tv);
                                            Ty.nameVar (stamp, name, tv);Env.noteStamp (stamp,name,psp);
                                            slot := SOME (PIVar (stamp, globalAt top));
                                            (name, Val {scheme = tv, stamp = stamp, global = globalAt top})
                                          end) vars
                         in (bindings, tv, tys, e, spanOfPat p, idOfPat p) end) recs
          val recVars = List.concat (List.map #1 prepared)
          val allBindings = plainVars @ recVars
          fun checkDups [] = ()
            | checkDups ((n, _) :: rest) =
              if List.exists (fn (m, _) => m = n) rest then err (sp, "duplicate variable '" ^ n ^ "' in val rec declaration")
              else checkDups rest
          val () = checkDups allBindings
          val env' = plus (env, bindingsToEnv recVars)
        in
          List.app (fn (_, tv, tys, e, psp, _) =>
                       let
                         val () = List.app (fn t => unifyAt (psp, elabTy (env, scope, level + 1, t), tv, "val rec type annotation")) tys
                         val te = elabExp (env', level + 1, scope, e)
                       in unifyAt (spanOfExp e, tv, te, "val rec binding") end) prepared;
          generaliseAll (level, closing @ List.map (fn (_, tv, _, _, psp, node) => (tv, psp, node, psp)) prepared);
          checkGeneralised (scope, scoped, level, sp);
          if top andalso !flexRecords = FlexDeclaration then settleFlex () else ();
          bindingsToEnv allBindings
        end
    | DFun (tvs, fundefs, sp, _) =>
        let
          val (scope, scoped) = valScope (outerScope, tvs, d, level + 1, sp)
          val prepared =
            List.map (fn (f : fundef) =>
                         let
                           val () = checkBindable (#name f, #span f, true)
                           val stamp = freshStamp ()
                           val tv = fresh (level + 1)
                           val () = Ty.bindVar (stamp, tv)
                           val () = Ty.nameVar (stamp, #name f, tv)
                           val () = Env.noteFunction (stamp,f)
                           val () = #info f := SOME (PIVar (stamp, globalAt top))
                         in (#name f, Val {scheme = tv, stamp = stamp, global = globalAt top}, tv, f) end) fundefs
          fun checkDups [] = ()
            | checkDups ((n, _, _, _) :: rest) =
              if List.exists (fn (m, _, _, _) => m = n) rest then err (sp, "duplicate function name '" ^ n ^ "'")
              else checkDups rest
          val () = checkDups prepared
          val env' = plus (env, bindingsToEnv (List.map (fn (n, v, _, _) => (n, v)) prepared))
        in
          List.app (fn (name, _, tv, f : fundef) =>
                      (List.app (fn {pats, resty, body, ...} =>
                                    let
                                      val bound = ref []
                                      val results = List.map (fn p => elabPat (env', level + 1, scope, false, p, bound)) pats
                                      val argTys = List.map #1 results
                                      val bindings = List.concat (List.map #2 results)
                                      val env'' = plus (env', bindingsToEnv bindings)
                                      val tbody = elabExp (env'', level + 1, scope, body)
                                      val () = case resty of
                                                 NONE => ()
                                               | SOME t => unifyAt (spanOfExp body, elabTy (env, scope, level + 1, t), tbody, "function result type annotation")
                                      val clauseTy = List.foldr TArrow tbody argTys
                                    in unifyAt (#span f, tv, clauseTy, "clauses of function " ^ name) end)
                                (#clauses f);
                       deferCheck (fn () =>
                         Exhaust.checkClauses (List.map #pats (#clauses f),
                                               List.map (fn (c : clause) => spanOfPat (List.hd (#pats c))) (#clauses f),
                                               #span f)))) prepared;
          generaliseAll (level, List.map (fn (_, _, tv, f : fundef) => (tv, sp, #id f, #span f)) prepared);
          checkGeneralised (scope, scoped, level, sp);
          if top andalso !flexRecords = FlexDeclaration then settleFlex () else ();
          bindingsToEnv (List.map (fn (n, v, _, _) => (n, v)) prepared)
        end
    | DType (typbinds, _, _) =>
        List.foldl (fn (tb : typbind, delta) =>
                       let
                         val () = if StringMap.member (tys delta, #name tb) then
                                    err (#span tb, "duplicate type constructor '" ^ #name tb ^ "' in one declaration") else ()
                         val params = List.map (paramVar o #1) (#tyvars tb)
                         val scope = ref (List.foldl (fn ((v, t), m) => StringMap.insert (m, v, t)) (!outerScope)
                                                     (ListPair.zip (List.map #1 (#tyvars tb), List.map #2 params)))
                         val body = elabTy (env, scope, level, #ty tb)
                       in bindTyAt (delta, #name tb, TyStr {fcn = TAbbrev (List.map #1 params, body), cons = []},#span tb) end)
                   Env.empty typbinds
    | DDatatype (datbinds, typbinds, sp, _) =>
        let
          (* the first datbind whose name a later one or a typbind declares
             again is refused: by each name's last place among the
             datbinds, and the names of the typbinds *)
          val typNames = List.foldl (fn (tb : typbind, s) => StringMap.insert (s, #name tb, ())) StringMap.empty typbinds
          val lastAt = #1 (List.foldl (fn (db : datbind, (m, i)) => (StringMap.insert (m, #name db, i), i + 1))
                                      (StringMap.empty, 0) datbinds)
          val _ = List.foldl (fn (db : datbind, i) =>
                                if StringMap.find (lastAt, #name db) <> SOME i orelse StringMap.member (typNames, #name db) then
                                  err (#span db, "duplicate type constructor '" ^ #name db ^ "' in one declaration")
                                else i + 1)
                             0 datbinds
          (* Fresh type names, provisionally admitting equality; the maximal
             attributes are computed below (Section 4.9, rule 17). *)
          val tycons = List.map (fn (db : datbind) => (db, freshTycon (#name db, List.length (#tyvars db), true))) datbinds
          val env1 = List.foldl (fn ((db, tc), e) => bindTyAt (e, #name db, TyStr {fcn = TName tc, cons = []},#span db)) env tycons
          val abbrevs = elabDec (env1, level, top, outerScope, DType (typbinds, sp, idOfDec d))
          val env2 = plus (env1, abbrevs)
          fun elabDatbind ((db : datbind, tc), (delta, groups)) =
            let
              val params = List.map (paramVar o #1) (#tyvars db)
              val scope = ref (List.foldl (fn ((v, t), m) => StringMap.insert (m, v, t)) (!outerScope)
                                          (ListPair.zip (List.map #1 (#tyvars db), List.map #2 params)))
              val resTy = TCon (tc, List.map #2 params)
              val ncons = List.length (#cons db)
              (* the tags: by the constructors' names (Types.tagNames), as
                 every specification numbers them, past 65,536 those with an
                 argument first (Types.tagNamesWith), a name's tag its first
                 place among them; the siblings, in that order, each with
                 whether a constructor of its name has an argument. No more
                 constructors with an argument than an object's header tells
                 apart, nor nullary ones than an immediate's tag: refused,
                 the constructors bound all the same (errOn) *)
              val nboxed = List.foldl (fn ((_, a, _), n) => if isSome a then n + 1 else n) 0 (#cons db)
              val () =
                if nboxed > Types.maxBoxedTag + 1 then
                  errOn (#span db, "datatype " ^ #name db ^ " has " ^ Int.toString nboxed ^ " constructors with an argument: at most "
                                   ^ Int.toString (Types.maxBoxedTag + 1)
                                   ^ " can be told apart (a constructor's tag is 16 bits in its object)")
                else if ncons - 1 > Types.maxImmediateTag then
                  errOn (#span db, "datatype " ^ #name db ^ " has " ^ Int.toString ncons ^ " constructors: a constructor's tag is at most "
                                   ^ Int.toString Types.maxImmediateTag)
                else ()
              val order = Types.tagNamesWith (List.map (fn (c, a, _) => (c, isSome a)) (#cons db))
              val tags = #1 (List.foldl (fn (n, (m, i)) => (if StringMap.member (m, n) then m else StringMap.insert (m, n, i), i + 1))
                                        (StringMap.empty, 0) order)
              fun tagOf c = getOpt (StringMap.find (tags, c), 0)
              val withArg = List.foldl (fn ((c, a, _), s) => if isSome a then StringMap.insert (s, c, ()) else s)
                                       StringMap.empty (#cons db)
              (* one list for the datatype, which each of its constructors
                 shares, and which they alone carry with its stamp: one stamp,
                 one list of siblings, which a unit's basis writes the list
                 once by and --lint=2 checks there (Ast.coninfo; big-adts D6 C) *)
              val siblings = List.map (fn n => (n, StringMap.member (withArg, n))) order
              val conArgs : (int * string * ty option) list ref = ref []
              val cons =
                List.foldl (fn ((cname, argOpt, csp), (acc, seen, args)) =>
                               let
                                 val () = checkBindable (cname, csp, false)
                                 (* one name for one constructor of the whole
                                    declaration: Section 2.9 *)
                                 val () = if StringMap.member (seen, cname) orelse StringMap.member (vals delta, cname) then
                                            err (csp, "duplicate constructor '" ^ cname ^ "'") else ()
                                 val tag = tagOf cname
                                 val (scheme, args) =
                                   case argOpt of
                                     NONE => (conArgs := (tag, cname, NONE) :: !conArgs; (resTy, args))
                                   | SOME t => let val ta = elabTy (env2, scope, level, t)
                                               in conArgs := (tag, cname, SOME ta) :: !conArgs; (TArrow (ta, resTy), ta :: args) end
                                 val info = {name = cname, tag = tag, hasArg = isSome argOpt, ncons = ncons, isRef = false,
                                             stamp = #stamp tc, siblings = siblings}
                               in ((cname, Con {scheme = scheme, info = info}) :: acc, StringMap.insert (seen, cname, ()), args) end)
                           ([], StringMap.empty, []) (#cons db)
              val args = #3 cons
              val cons = List.rev (#1 cons)
              (* by tag *)
              val sortedArgs = Types.sortBy (fn ((t, _, _), (u, _, _)) => t < u) (!conArgs)
              val () = Ty.bindDatatype (#stamp tc, {params = List.map #1 params, cons = sortedArgs})
              val () = dataCons := IntMap.insert (!dataCons, #stamp tc, cons)
              val delta = bindTyAt (delta, #name db, TyStr {fcn = TName tc, cons = cons},#span db)
              (* cons in the declaration's order, each name once: each
                 constructor's span is its own *)
            in (ListPair.foldl (fn ((n, v), (_, _, csp), d) => if !Env.tracking then bindValAt (d, n, v, csp) else bindVal (d, n, v))
                               delta (cons, #cons db), (tc, args) :: groups) end
          val (delta, groups) = List.foldl elabDatbind (Env.empty, []) tycons
          (* Maximise equality: a datatype of the group admits equality iff
             every constructor argument does under the current assumption.
             Its parameters are taken to (Section 4.9); a type variable in
             scope of an enclosing declaration does only as ''a. *)
          fun admitsUnder (assume : bool IntMap.map) (t : ty) : bool =
            case prune t of
              TVar (ref (Unbound {kind = KRigid _, eq, ...})) => eq
            | TVar _ => true
            | TCon (c, args) =>
                (case IntMap.find (assume, #stamp c) of
                   SOME b => b andalso List.all (admitsUnder assume) args
                 | NONE =>
                     sameTycon (c, refTycon) orelse sameTycon (c, arrayTycon)
                     orelse (#eq c andalso List.all (admitsUnder assume) args))
            | TRecord fields => List.all (fn (_, a) => admitsUnder assume a) fields
            | TArrow _ => false
          fun iterate assume =
            let
              val assume' =
                List.foldl (fn ((tc : tycon, args), m) => IntMap.insert (m, #stamp tc, List.all (admitsUnder assume) args))
                           IntMap.empty groups
            in if IntMap.values assume' = IntMap.values assume then assume else iterate assume' end
          val final = iterate (List.foldl (fn ((tc : tycon, _), m) => IntMap.insert (m, #stamp tc, true)) IntMap.empty groups)
          val () =
            let val made = List.map (fn (tc : tycon, _) => withEq (tc, IntMap.lookup (final, #stamp tc))) (List.rev groups)
            in
              List.app (fn (c : tycon) => SourceTy.setEquality (#stamp c, #eq c)) made;
              Witness.names (idOfDec d, sp, made)
            end
          val phi =
            List.foldl (fn ((tc : tycon, _), m) =>
                           IntMap.insert (m, #stamp tc, TName (withEq (tc, IntMap.lookup (final, #stamp tc)))))
                       IntMap.empty groups
        in
          realizeEnv (phi, plus (abbrevs, delta))
        end
    | DDatatypeRepl (name, longid, sp, _) =>
        (keptStr (env, #1 longid, sp);case findTy (env, longid) of
           SOME (ts as TyStr {cons, ...}) =>
             List.foldl (fn ((n, v), d) => Env.putOrigin (bindVal (d,n,v),"v",n,
               Env.originOf (env,"v",(#1 longid,n)))) (bindTyAt (Env.empty,name,ts,sp)) cons
         | NONE => err (sp, "unbound type constructor: " ^ longidToString longid))
    | DAbstype (datbinds, typbinds, decs, sp, _) =>
        let
          (* rule 19: the datatypes are visible with their constructors in the
             body only; outside they are abstract and do not admit equality *)
          val delta1 = elabDec (env, level, top, outerScope, DDatatype (datbinds, typbinds, sp, idOfDec d))
          val delta2 = elabDecs (plus (env, delta1), level, top, outerScope, decs)
          val phi =
            StringMap.foldli (fn (_, TyStr {fcn = TName c, cons = _ :: _}, m) => IntMap.insert (m, #stamp c, TName (withEq (c, false)))
                               | (_, _, m) => m) IntMap.empty (tys delta1)
          val absTys = Env {origins=Env.origins delta1,vals = StringMap.empty,
                            tys = StringMap.map (fn TyStr {fcn, ...} => TyStr {fcn = realizeFcn (phi, fcn), cons = []}) (tys delta1),
                            strs = StringMap.empty}
          (* what a name admits by its stamp, for whatever reads the
             types after the abstype (SourceTy.admitsEq): no equality,
             Rune's reading of rule 19's Abs, the same names outside *)
          val () = IntMap.appi (fn (stamp, _) => SourceTy.setEquality (stamp, false)) phi
        in plus (absTys, realizeEnv (phi, delta2)) end
    | DException (exbinds, _, _) =>
        List.foldl (fn (eb, delta) =>
                       case eb of
                         ExnDecl (name, tyopt, slot, sp, _) =>
                           let
                             val () = checkBindable (name, sp, false)
                             val () = if StringMap.member (vals delta, name) then
                                        err (sp, "duplicate exception constructor '" ^ name ^ "' in one declaration") else ()
                             val stamp = freshStamp ()
                             val scope = ref (!outerScope)
                             val arg = Option.map (fn t => elabTy (env, scope, level + 1, t)) tyopt
                             val ty = case arg of
                                        NONE => exnTy
                                      | SOME ta => TArrow (ta, exnTy)
                             val () = Ty.bindExn (stamp, arg)
                             val info = {name = name, stamp = stamp, isGlobal = globalAt top, hasArg = isSome tyopt, builtin = NONE}
                           in slot := SOME (PIExn info); bindValAt (delta, name, Exn {ty = ty, info = info},sp) end
                       | ExnRepl (name, longid, slot, sp, _) =>
                           (checkBindable (name, sp, false);
                            if StringMap.member (vals delta, name) then
                              err (sp, "duplicate exception constructor '" ^ name ^ "' in one declaration") else ();
                            keptStr (env, #1 longid, sp);
                            case findVal (env, longid) of
                              SOME (Exn {ty, info}) => (slot := SOME (PIExn info); bindValAt (delta, name, Exn {ty = ty, info = info},sp))
                            | SOME _ => err (sp, longidToString longid ^ " is not an exception constructor")
                            | NONE => err (sp, "unbound exception constructor: " ^ longidToString longid)))
                   Env.empty exbinds
    | DLocal (d1, d2, _, _) =>
        let val delta1 = elabDecs (env, level, top, outerScope, d1)
        in elabDecs (plus (env, delta1), level, top, outerScope, d2) end
    | DOpen (ids, sp, _) =>
        List.foldl (fn ((path, name), delta) =>
                       (keptStr (env, path @ [name], sp);
                        case findStr (env, path @ [name]) of
                          SOME e => plus (delta, e)
                        | NONE => err (sp, "unbound structure: " ^ longidToString (path, name)))) Env.empty ids
    | DInfix _ => Env.empty
    | DInfixr _ => Env.empty
    | DNonfix _ => Env.empty
    | DOverload {kind, strid, literal, span = sp, ...} =>
        (* Register <strid>.<kind> as an overloading type whose operators are
           the values of the structure. A structure that only renames a
           registered type (structure Int64 = Int) needs no registration. *)
        let
          val () = if !allowPrim then () else err (sp, "_overload is only allowed when compiling with --allow-prim")
          val name = String.concatWith "." strid
          val () = if List.exists (fn k => k = kind) ["int", "word", "real", "char", "string"] then ()
                   else err (sp, "_overload: unknown kind " ^ kind)
          val str = case Env.findStr (env, strid) of
                      SOME e => e
                    | NONE => err (sp, "unbound structure: " ^ name)
          val tycon = case Env.findTy (str, ([], kind)) of
                        SOME tystr =>
                          (case Env.tyStrName tystr of
                             SOME c => c
                           | NONE => err (sp, "_overload: " ^ name ^ "." ^ kind ^ " is not a type name"))
                      | NONE => err (sp, "_overload: structure " ^ name ^ " has no type " ^ kind)
          fun global what longid =
            case Env.findVal (env, longid) of
              SOME (Val {stamp, global = true, ...}) => stamp
            | _ => err (sp, "_overload: " ^ what ^ " is not a top-level value")
          fun operator opname = (opname, Overload.Global (global (name ^ "." ^ opname) (strid, opname)))
          val lit = case literal of
                      OvBits n => Overload.Bits n
                    | OvVia (path, f) => Overload.Via (global (String.concatWith "." (path @ [f])) (path, f))
        in
          case Overload.kindOf tycon of
            SOME _ => ()
          | NONE =>
              if kind = "int" andalso Types.isInt64Stamp (#stamp tycon) andalso literal = OvBits 64 then
                Overload.registerInt64 tycon
              else if kind = "word" andalso Types.isWord64Stamp (#stamp tycon) andalso literal = OvBits 64 then
                Overload.registerWord64 tycon
              else Overload.register (tycon, kind, List.map operator (Overload.operators kind), lit);
          Env.empty
        end
    | DStructure (binds, _, _) =>
        (* all bindings of one declaration are elaborated in the same environment (rule 61) *)
        List.foldl (fn (b : strbind, delta) => bindStrAt (delta, #name b, elabStrexp (env, level, top, outerScope, #strexp b),#span b))
                   Env.empty binds
    | DSignature (binds, _, _) =>
        (* all bindings are elaborated in the same basis (rule 67) *)
        let val elaborated = List.map (fn (b : sigbind) => (#name b, let val sg=elabSigexp (env,#sigexp b)
          in {bound= #bound sg,env= #env sg,origin=Env.originAt ("signature",#name b,#span b)}:SigMatch.sigma end)) binds
        in
          List.app (fn (n, sg) => (sigs := StringMap.insert (!sigs, n, sg); insertedSigs := n :: !insertedSigs;
            if !Env.tracking then (case Env.primary (#origin sg) of Env.Named {span,...} =>
              Env.emit ("def-g",([],n),span,#origin sg) | _ => ()) else ())) elaborated;
          Env.empty
        end
    | DFunctor (binds, _, _) =>
        let
          (* rule 89: no free type variable enters the basis. One the body
             leaves free (`val r = ref []`, which the value restriction does
             not generalise) would be in the functor's signature, the same in
             every application (rule 54), and no declaration after the body
             can determine it: the declaration is refused, as the
             Definition's Appendix G allows and HaMLet and MLKit do. The
             basis's own, which a declaration later in the topdec may
             determine, the summary shares. Whether the body's result has a
             summary: none where a flexible record is left, which refuses
             the declaration too (refuse, below). That is --free-tyvars=refuse;
             under monotype (Poly/ML) the body's variable is made a new type
             here, under dummy it was where its declaration ended, and under
             later and later-monotype (Moscow ML, MLton) every application
             shares it, as the basis's, until the end of what is elaborated
             together *)
          fun closure (b : funbind, result : env) : bool =
            let
              val closed = closedEnv (result, [])
              val shared = if closed then [] else basisTyvars ()
              val shared =
                case if closed then NONE else bodyTyvar (result, shared) of
                  SOME (n, t) =>
                    (case !freeTyvars of
                       FreeRefuse =>
                         err (#span b, "the type of " ^ n ^ " in the result of functor " ^ #name b ^ ", " ^ toString t
                                        ^ ", contains a type variable that cannot be generalised "
                                        ^ "(a functor's result may not have free type variables)")
                     | _ =>
                         if freeLater () then
                           (pendingClosed := (result, #span b, SOME (#name b)) :: !pendingClosed;
                            shared @ List.filter (fn r => not (List.exists (fn r' => r' = r) shared)) (envFreeVars result))
                         else (newTypes (ref 0, shared, result, #span b, SOME (#name b)); shared))
                | NONE => shared
            in closed orelse closedEnv (result, shared) end
          (* the body elaborated once, its annotations kept for its code,
             its declarations local to the function it is compiled to,
             which takes the parameter's record (functorCode) *)
          fun function (b : funbind) =
            let
              (* what the body has in reach -- its parameter, what it binds --
                 is out of reach where it ends: not for a functor after it in
                 the same `and`, which would name another function's
                 parameter by a record of the same slots, as of no slots *)
              val outside = (!records, !inReach)
              val sigma = elabSigexp (env, #paramSig b)
              (* what only the code needs (the function, its records, the
                 parameter's datatypes in the code's tables): not in a
                 compile that makes no code (makesCode; D15) *)
              val code = !makesCode
              val boundSet = List.foldl (fn (c : tycon, m) => IntMap.insert (m, #stamp c, ())) IntMap.empty (#bound sigma)
              val _ = specDatatypes (code, fn c => IntMap.member (boundSet, #stamp c), #env sigma)
              val pEnv = if code then localParam (#env sigma) else #env sigma
              val _ = noteModule (functorParams, #id b, pEnv)
              val bodyEnv = case #param b of
                              SOME x => bindStrAt (env, x, pEnv, #span b)
                            | NONE => plus (env, pEnv)
              val param = freshStamp ()
              val opens =
                List.map (fn (c, tag, scheme, fields) =>
                            let
                              val (argTy, dataTy) = case prune scheme of
                                                      TArrow (a, r) => (a, r)
                                                    | _ => Error.bug "an open constructor of no argument"
                              val () = if tag >= Ty.flatTags then err (#span b, "constructor "
                                                                                 ^ Int.toString tag ^ " of " ^ #name c
                                                                                 ^ " is past what a descriptor can build")
                                       else ()
                              val o' = {tycon = #stamp c, tag = tag, fields = fields, desc = freshStamp (), con = freshStamp (),
                                        decon = freshStamp (), dataTy = dataTy, argTy = argTy, used = ref false}
                            in
                              if code then
                                (opened := IntMap.insert (!opened, #stamp c,
                                                          IntMap.insert (getOpt (IntMap.find (!opened, #stamp c), IntMap.empty), tag, o'));
                                 Ty.markOpen (#stamp c))
                              else ();
                              o'
                            end)
                         (openConstructors sigma)
              val paramRecord = if not code then Record {vals = [], descs = [], strs = [], id = NONE, shared = NONE}
                                else case recordOf pEnv of
                                       Record {vals, strs, ...} =>
                                         mkRecord (vals, List.map (fn (o' : openCon) => DescVar (#desc o')) opens, strs, NONE)
              val () = if code then register (paramRecord, {var = param, global = false, path = []}) else ()
              val lo = !tyconCounter
              val saved = !inBody
              val flexBefore = List.length (!pendingFlex)
              val () = inBody := true
              (* _export functor F (X : A) : B = strexp: the body ascribed
                 to B opaquely, as _export structure's is, and each datatype
                 B specifies lying as B says (checkExportedLayouts); B is
                 in the fingerprint the unit exports the function with *)
              val exported : SigMatch.sigma option ref = ref NONE
              fun body () =
                case #body b of
                  StrExport (_, resultSig, inner, _, sp, n) =>
                    let
                      val sigmaB = elabSigexp (bodyEnv, resultSig)
                      val e = elabStrexp (bodyEnv, level, top, outerScope, inner)
                      val _ = noteModule (freshFrom, n, !tyconCounter)
                      val ascribed = ElabStats.during ElabStats.Match (fn () => SigMatch.ascribe (sigmaB, e, true, sp))
                    in
                      checkExportedLayouts (sp, #env sigmaB, ascribed);
                      exported := SOME sigmaB;
                      noteModule (moduleResults, n, ascribed)
                    end
                | body => elabStrexp (bodyEnv, level, top, outerScope, body)
              (* its overloading settled where it ends, in every mode: the
                 function compiled once is typed there (--overloading) *)
              val result =
                overloadContext (fn () => ElabStats.within ElabStats.FunDecl body)
                handle e => (inBody := saved; raise e)
              val () = inBody := saved
              (* a result that keeps a flexible record of the body's, which
                 the body compiled once must determine, is refused here, one
                 of rule 89's two answers (D8): no program around it can
                 determine the function's types *)
              fun refuse () =
                let
                  val mine = List.take (!pendingFlex, Int.max (0, List.length (!pendingFlex) - flexBefore))
                  val open' = List.find (fn (r, _) => flexOpen r) (List.rev mine)
                in
                  case open' of
                    SOME (_, sp) => err (sp, "unresolved flexible record: cannot determine the full set of fields")
                  | NONE => err (#span b, "the result of functor " ^ #name b ^ " has a type its body does not determine")
                end
              val summary =
                if closure (b, result) then
                  let val (gen, hid) = generatedSplit (lo, result)
                  in {generated = gen, hidden = hid, result = placeholders result} end
                else refuse ()
              val _ = noteModule (functorRecords, #id b, {sigma = sigma, summary = summary, lo = lo})
              val func = freshStamp ()
              val () =
                if not code then ()
                else
                  let
                    val () = if StringMap.member (!inlineFunctors, #name b) then StampTable.insert (!markedFunctions, func, ()) else ()
                    val resultRecord = recordInReach result
                    val () = let fun note (Record {vals, strs, ...}) =
                                   (List.app (fn (_, ConAsVal {scheme, info}) => noteOpen (scheme, info) | _ => ()) vals;
                                    List.app (fn (_, r) => note r) strs)
                             in note resultRecord end
                    val () = Ty.bindVar (func, TArrow (recordTy paramRecord, recordTy resultRecord))
                  in
                    bodies := StringMap.insert (!bodies, spanKey (#span b),
                                                {func = func, param = param, paramRecord = paramRecord, result = resultRecord,
                                                 opens = opens})
                  end
              val () = (records := #1 outside; inReach := #2 outside)
              (* an exported functor's function, the one slot of the record
                 its unit exports, with the fingerprint of its ABI *)
              val () =
                case (#body b, !exported) of
                  (StrExport (_, _, _, slot, sp, _), SOME sigmaB) =>
                    slot := SOME {fingerprint = !functorFingerprint (sigma, sigmaB, functorShape (sigma, sigmaB)),
                                  slots = DynRecord ([(func, functorTy (sigma, result), false)], []),
                                  via = dynamicVia (env, "export", sp), temp = 0, reloadable = false}
                | _ => ()
            in
              (#name b, FunInfo {param = #param b, paramSig = sigma, binding = Env.originAt ("functor", #name b, #span b),
                                 summary = summary, code = func})
            end
          (* functor F = _virtual (X : A) : B and functor F = _dynamic "path"
             (X : A) : B: a functor of A's and B's signature with nothing
             behind it, whose function is a global the declaration sets --
             from the function the program's _export functor F gives, or the
             unit at path's -- where the fingerprints of the two ABIs agree
             (D22). Its applications are calls of that function, as of any
             functor's of an earlier unit, and nothing of an implementation
             reaches them *)
          fun boundary (b : funbind, from, resultSig, slot, sp, n) =
            let
              val () = case from of
                         DynamicFile _ => if isSome (!dynamicAt) then () else dynamicAt := SOME sp
                       | _ => ()
              val () = if StringMap.member (!inlineFunctors, #name b)
                       then err (#span b, "functor " ^ #name b ^ " is " ^ (case from of DynamicFile _ => "dynamic" | _ => "virtual")
                                          ^ ": it has no body for its applications to copy (inline functor)")
                       else ()
              val sigma = elabSigexp (env, #paramSig b)
              val code = !makesCode
              (* the parameter's datatypes entered as a body's are, so that
                 both ABIs' fingerprints read the same tables *)
              val boundSet = List.foldl (fn (c : tycon, m) => IntMap.insert (m, #stamp c, ())) IntMap.empty (#bound sigma)
              val _ = specDatatypes (code, fn c => IntMap.member (boundSet, #stamp c), #env sigma)
              val pEnv = #env sigma
              val _ = noteModule (functorParams, #id b, pEnv)
              val bodyEnv = case #param b of
                              SOME x => bindStrAt (env, x, pEnv, #span b)
                            | NONE => plus (env, pEnv)
              val lo = !tyconCounter
              (* the result, an instance of B: its own names fresh, as an
                 opaque ascription gives them, each datatype it specifies
                 given its constructors under its fresh name, which an
                 application's instance takes (instance) *)
              val sigmaB = elabSigexp (bodyEnv, resultSig)
              val _ = noteModule (freshFrom, n, !tyconCounter)
              val fresh = List.map (fn c => (c, freshTycon (#name c, #arity c, #eq c))) (#bound sigmaB)
              val phi = List.foldl (fn ((c, c'), m) => IntMap.insert (m, #stamp c, TName c')) IntMap.empty fresh
              val result = realizeEnv (phi, #env sigmaB)
              val _ = specDatatypes (code, fn c => List.exists (fn (_, c') => #stamp c' = #stamp c) fresh, result)
              val _ = noteModule (moduleResults, n, result)
              val (gen, hid) = generatedSplit (lo, result)
              val summary = {generated = gen, hidden = hid, result = placeholders result}
              val _ = noteModule (functorRecords, #id b, {sigma = sigma, summary = summary, lo = lo})
              val func = slotStamp from
              val fty = functorTy (sigma, result)
              val temp = freshStamp ()
              val () = if code then (Ty.bindVar (func, fty); Ty.bindVar (temp, recordTyOf 1)) else ()
              val via = dynamicVia (env, case from of DynamicFile _ => "load" | _ => "take", sp)
            in
              (* loaded again (Dynamic.reload), the function is the new
                 module's: an application after it is of the new code, and
                 one before keeps its own types and slots *)
              slot := SOME {fingerprint = !functorFingerprint (sigma, sigmaB, functorShape (sigma, sigmaB)),
                            slots = DynRecord ([(func, fty, false)], []), via = via, temp = temp, reloadable = true};
              (#name b, FunInfo {param = #param b, paramSig = sigma, binding = Env.originAt ("functor", #name b, #span b),
                                 summary = summary, code = func})
            end
          fun declaration (b : funbind) =
            case #body b of
              StrDynamic (DynamicFunctor from, resultSig, slot, sp, n) => boundary (b, from, resultSig, slot, sp, n)
            | _ => function b
          val elaborated =
            (if !ElabStats.on then ElabStats.count ElabStats.FunDecls else (); List.map declaration binds)
        in
          List.app (fn (n, f as FunInfo {binding,...}) => (funs := StringMap.insert (!funs, n, f); insertedFuns := n :: !insertedFuns;
            if !Env.tracking then (case Env.primary binding of Env.Named {span,...} =>
              Env.emit ("def-f",([],n),span,binding) | _ => ()) else ())) elaborated;
          Env.empty
        end

  (* a fresh global for a slot of what a _virtual or a _dynamic gives, which
     a module of a file sets again at each Dynamic.reload *)
  and slotStamp (from : dynamicFrom) : int =
    let val s = freshStamp ()
    in case from of DynamicFile _ => StampTable.insert (Ty.setAgain, s, ()) | _ => (); s end

  (* RuneDynamic.load, .take or .export, which a dynamic module's boundary calls *)
  and dynamicVia (env, name, sp) : int =
    case findVal (env, (["RuneDynamic"], name)) of
      SOME (Val {stamp, ...}) => stamp
    | _ => err (sp, "a dynamic module needs RuneDynamic." ^ name ^ " of the Basis Library")

  (* ------------------------------------------------------------------ *)
  (* Structure expressions.                                               *)
  and elabStrexp (env, level, top, scope : scope, se : strexp) : env =
    case se of
      StrStruct (decs, _, _) => elabDecs (env, level, top, scope, decs)
    | StrId ((path, sname), sp, _) =>
        ((Env.noteUse (env,"s",(path,sname),sp);keptStr (env, path @ [sname], sp);case findStr (env, path @ [sname]) of
           SOME e => e
         | NONE => err (sp, "unbound structure: " ^ longidToString (path, sname))))
    | StrAscribe (se, sigexp, opaque, sp, n) =>
        let
          val e = elabStrexp (env, level, top, scope, se)
          val sigma = elabSigexp (env, sigexp)
          val _ = noteModule (freshFrom, n, !tyconCounter)
        in noteModule (moduleResults, n, ElabStats.during ElabStats.Match (fn () => SigMatch.ascribe (sigma, e, opaque, sp))) end
    | StrApp (funid, arg, sp, n) =>
        (Usage.use ("fun", funid);
         case StringMap.find (!funs, funid) of
           NONE => err (sp, "unbound functor: " ^ funid)
         | SOME (FunInfo {paramSig, summary, binding, code, ...}) =>
             let val () = keptFun (funid, code, sp)
                 val ()=if !Env.tracking then Env.emit ("f",([],funid),sp,binding) else ()
               (* rule 54: match the argument, then type the application by
                  the functor's signature *)
               val argEnv = elabStrexp (env, level, top, scope, arg)
               (* typed by the summary alone (rule 54), the names it made
                  fresh, its values and exceptions fresh variables, which
                  the call's result sets (callCode) *)
               fun call () =
                 let
                   val func = code
                   (* a functor inlined where it is applied: the unit depends on
                      its body (UnitBasis.fingerprint, "inl") *)
                   val () = if isSome (StampTable.find (!inlinedFunctions, func)) then Usage.use ("inl", funid) else ()
                   val {generated, hidden, result} = summary
                   val (phi, specE) = ElabStats.during ElabStats.Match (fn () => SigMatch.match (paramSig, argEnv, sp))
                   val descs = descriptors (code, paramSig, phi, sp)
                   val _ = noteModule (freshFrom, n, !tyconCounter)
                   val freshGen = noteModule (appliedNames, n, List.map (fn c => (c, freshTycon (#name c, #arity c, #eq c))) generated)
                   val freshHidden = List.map (fn c => (c, freshTycon (#name c, #arity c, #eq c))) hidden
                   val fresh = freshGen @ freshHidden
                   val bound = List.map (fn (c : tycon) => (c, case IntMap.find (phi, #stamp c) of
                                                                SOME f => f
                                                              | NONE => TName c)) (#bound paramSig)
                   val phi = List.foldl (fn ((c, c'), m) => IntMap.insert (m, #stamp c, TName c')) phi fresh
                   val () = List.app (fn (c, c') => instance (phi, c, c')) fresh
                   val g = globalAt top
                   val res = freshSlots (g, realizeEnv (phi, result))
                   val r = freshStamp ()
                   val record = recordOf res
                   val () = Ty.bindVar (r, recordTy record)
                   val arg = argRecordOf (specE, argEnv, descs)
                   (* a record made in a body, in reach for what comes after *)
                   val argVar = case arg of
                                  Record {shared = NONE, id = SOME _, ...} =>
                                    if g then NONE
                                    else let val v = freshStamp () in register (arg, {var = v, global = false, path = []}); SOME v end
                                | _ => NONE
                   val () = register (record, {var = r, global = g, path = []})
                 in
                   calls := StringMap.insert (!calls, spanKey sp, {func = func, arg = arg, argVar = argVar, result = r, global = g,
                                                                   record = record, bound = bound,
                                                                   made = List.filter (fn (c, _) => IntMap.member (!Ty.datatypes, #stamp c))
                                                                                      fresh});
                   res
                 end
               (* where no code is made (--typecheck-only, --serve, the
                  library's analyses; D15): the summary realised alone, the
                  parameter's names by the argument's types and the body's
                  by fresh ones, and the argument's layouts checked as a
                  compile checks them *)
               fun typed () =
                 let
                   val {generated, hidden, result} = summary
                   val (phi, _) = ElabStats.during ElabStats.Match (fn () => SigMatch.match (paramSig, argEnv, sp))
                   val _ = descriptors (code, paramSig, phi, sp)
                   val _ = noteModule (freshFrom, n, !tyconCounter)
                   val freshGen = noteModule (appliedNames, n, List.map (fn c => (c, freshTycon (#name c, #arity c, #eq c))) generated)
                   val freshHidden = List.map (fn c => (c, freshTycon (#name c, #arity c, #eq c))) hidden
                   val fresh = freshGen @ freshHidden
                   val phi = List.foldl (fn ((c, c'), m) => IntMap.insert (m, #stamp c, TName c')) phi fresh
                   (* the names made fresh as a compile makes them, with their
                      constructors, layouts and realisations, which what
                      names them reads *)
                   val () = List.app (fn (c, c') => instance (phi, c, c')) fresh
                 in freshExceptions (realizeEnv (phi, result)) end
             in
               (* --pass-stats=elab: the match and the call are the application's *)
               noteModule (moduleResults, n, ElabStats.application (!makesCode) (if !makesCode then call else typed))
             end)
    | StrLet (decs, body, _, _) =>
        let val delta = elabDecs (env, level, top, scope, decs)
        in elabStrexp (plus (env, delta), level, top, scope, body) end
    | StrDynamic (from, sigexp, slot, sp, n) =>
        (* a structure the program loads when it runs (D18): an instance
           of the signature with nothing behind it -- fresh abstract types,
           as an opaque ascription gives -- and a fresh global per value
           and exception, its slot, set from what the module exports *)
        let
          (* a loaded unit names the program's units by their identities;
             a virtual module's implementation is part of the program *)
          val () = if !inBody then err (sp, "a dynamic module in a functor's body is not supported")
                   else ()
          val () = case from of
                     DynamicFile _ => if isSome (!dynamicAt) then () else dynamicAt := SOME sp
                   | DynamicVirtual _ => ()
                   | DynamicFunctor _ => Error.bug "a dynamic functor's body elaborated as a structure"
          val sigma = elabSigexp (env, sigexp)
          val _ = noteModule (freshFrom, n, !tyconCounter)
          (* the signature's names made fresh (rule 65), and each datatype it
             specifies given its constructors under its fresh name -- from the
             specification's constructors, their schemes and tags -- which no
             structure's datatype realises here *)
          val fresh = List.map (fn c => (c, freshTycon (#name c, #arity c, #eq c))) (#bound sigma)
          val phi = List.foldl (fn ((c, c'), m) => IntMap.insert (m, #stamp c, TName c')) IntMap.empty fresh
          val inst = realizeEnv (phi, #env sigma)
          val specified = specDatatypes (true, fn c => List.exists (fn (_, c') => #stamp c' = #stamp c) fresh, inst)
          val via = dynamicVia (env, case from of DynamicFile _ => "load" | _ => "take", sp)
          (* each structure a record (DynRecord): its values and exceptions
             by name, then its substructures' records by name *)
          fun restamp (Env {vals, tys, strs,origins}) : env * dynamicRecord =
            let
              val slots : (int * ty * bool) list ref = ref []
              fun slotOf v =
                case v of
                  Val {scheme, ...} =>
                    let val s = slotStamp from
                    in Ty.bindVar (s, scheme); slots := (s, scheme, false) :: !slots;
                       Val {scheme = scheme, stamp = s, global = true}
                    end
                | Exn {ty = t, info} =>
                    let
                      val s = slotStamp from
                      val arg = case prune t of TArrow (a, _) => SOME a | _ => NONE
                    in
                      Ty.bindExn (s, arg); slots := (s, t, true) :: !slots;
                      Exn {ty = t, info = {name = #name info, stamp = s, isGlobal = true, hasArg = #hasArg info, builtin = NONE}}
                    end
                | other => other
              val vals' = List.foldl (fn ((n, v), m) => StringMap.insert (m, n, slotOf v)) StringMap.empty
                                     (StringMap.toList vals)
              val subs = List.map (fn (n, e) => (n, restamp e)) (StringMap.toList strs)
              val strs' = List.foldl (fn ((n, (e, _)), m) => StringMap.insert (m, n, e)) StringMap.empty subs
            in (Env {vals = vals', tys = tys, strs = strs',origins=origins}, DynRecord (List.rev (!slots), List.map (#2 o #2) subs)) end
          val (e, slots) = restamp inst
          val temp = freshStamp ()
          val () = Ty.bindVar (temp, case slots of DynRecord (vs, ss) => recordTyOf (length vs + length ss))
          (* a module may be loaded again (Dynamic.reload) where the
             signature has no abstract type: a value the program holds of
             one could be of another representation in the new module *)
          val reloadable = List.all (fn (_, c') => List.exists (fn s => s = #stamp c') specified) fresh
        in
          slot := SOME {fingerprint = !sigFingerprint sigma, slots = slots, via = via, temp = temp, reloadable = reloadable};
          noteModule (moduleResults, n, e)
        end
    | StrExport (_, sigexp, body, slot, sp, n) =>
        (* a dynamic module's implementation (D17): its body elaborated,
           its datatypes numbered by their constructors' names as the
           signature's are, ascribed to the signature opaquely, and its
           values and exceptions, in the ABI's order, what it exports *)
        let
          val sigma = elabSigexp (env, sigexp)
          val e = elabStrexp (env, level, top, scope, body)
          val _ = noteModule (freshFrom, n, !tyconCounter)
          val ascribed = ElabStats.during ElabStats.Match (fn () => SigMatch.ascribe (sigma, e, true, sp))
          val () = checkExportedLayouts (sp, #env sigma, ascribed)
          val via = dynamicVia (env, "export", sp)
          (* each structure a record, as _dynamic reads it (DynRecord) *)
          fun collect (Env {vals, strs, ...}) : dynamicRecord =
            DynRecord (List.mapPartial (fn (n, v) =>
                                          case v of
                                            Val {stamp, scheme, ...} => SOME (stamp, scheme, false)
                                          | Exn {ty = t, info} => SOME (#stamp info, t, true)
                                          | ConAsVal _ => err (sp, "_export: a constructor given as the value " ^ n ^ " is not supported")
                                          | ExnAsVal _ => err (sp, "_export: an exception given as the value " ^ n ^ " is not supported")
                                          | _ => NONE)
                                       (StringMap.toList vals),
                       List.map (fn (_, e) => collect e) (StringMap.toList strs))
        in
          slot := SOME {fingerprint = !sigFingerprint sigma, slots = collect ascribed, via = via, temp = 0, reloadable = false};
          noteModule (moduleResults, n, ascribed)
        end

  (* ------------------------------------------------------------------ *)
  (* Signature expressions and specifications (rules 62-84).             *)
  and elabSigexp (env, se : sigexp) : SigMatch.sigma =
    let
      val first = !tyconCounter
      val sigma = elabSigexp' (env, se)
      val id = case se of SigId (_, _, n) => n | SigSig (_, _, n) => n | SigWhere (_, _, _, n) => n
    in #sigma (noteModule (sigRecords, id, {first = first, sigma = sigma})) end
  and elabSigexp' (env, se : sigexp) : SigMatch.sigma =
    case se of
      SigId (n, sp, _) =>
        (Usage.use ("sig", n);
         case StringMap.find (!sigs, n) of
           SOME sg => (if !Env.tracking then Env.emit ("g",([],n),sp,#origin sg) else ();
             ElabStats.during ElabStats.Inst (fn () => SigMatch.instantiate sg))
         | NONE => err (sp, "unbound signature: " ^ n))
    | SigSig (specs, sp, _) => elabSpecs (env, specs)
    | SigWhere (_, _, sp, _) =>
        (* the clauses of a chain of where's, the innermost first, realised
           at once (SigMatch.whereStep) *)
        let
          fun chain (SigWhere (se, clauses, _, _), acc) = chain (se, clauses @ acc)
            | chain (se, acc) = (se, acc)
          val (base, clauses) = chain (se, [])
          val sigma = elabSigexp (env, base)
          fun clause ((tvs, longid, ty, csp), phi) =
            let
              val params = List.map paramVar tvs
              val scope = ref (StringMap.fromList (ListPair.zip (tvs, List.map #2 params)))
              val body = elabTy (env, scope, 0, ty)
            in SigMatch.whereStep (sigma, phi, longid, TAbbrev (List.map #1 params, body), csp) end
        in
          ElabStats.during ElabStats.Where (fn () => SigMatch.whereFinish (sigma, List.foldl clause IntMap.empty clauses, sp))
        end

  and elabSpecs (env, specs : spec list) : SigMatch.sigma =
    let
      (* rule 77: later specifications see the earlier ones, in env plus the
         signature so far, which each specification extends by what it
         specifies (which names nothing the signature has) and a run of
         sharing realises *)
      val current = ref env
      (* the signature so far keeps its bound names latest first, so that a
         specification adds its own without copying the others: put in
         their order where they are read, by a run of sharing and at the
         end *)
      fun flip ({bound, env, origin} : SigMatch.sigma) : SigMatch.sigma = {bound = List.rev bound, env = env, origin = origin}
      fun add (sigma : SigMatch.sigma, bound', delta, sp) : SigMatch.sigma =
        let val sigma' = {bound = List.revAppend (bound', #bound sigma), env = plusDisjoint (#env sigma, delta, sp),origin= #origin sigma}
        in current := plus (!current, delta); sigma' end
      fun cur (_ : SigMatch.sigma) = !current
      fun one (spec, sigma) =
        case spec of
          SpecVal (descs, _, _) =>
            List.foldl (fn ((n, ty, dsp), sigma) =>
                           let
                             val () = checkBindable (n, dsp, true)
                             val scope = specScope (ty, 1)
                             val t = elabTy (cur sigma, scope, 1, ty)
                             val () = Unify.generalize (0, t)              (* rule 79: implicitly closed *)
                           in add (sigma, [], bindValAt (Env.empty, n, Val {scheme = t, stamp = freshStamp (), global = true},dsp), dsp) end)
                       sigma descs
        | SpecType (descs, _, _) =>
            List.foldl (fn ((tvs, n, dsp), sigma) =>
                           let val tc = freshTycon (n, List.length tvs, false)
                           in add (sigma, [tc], bindTyAt (Env.empty, n, TyStr {fcn = TName tc, cons = []},dsp), dsp) end)
                       sigma descs
        | SpecEqtype (descs, _, _) =>
            List.foldl (fn ((tvs, n, dsp), sigma) =>
                           let val tc = freshTycon (n, List.length tvs, true)
                           in add (sigma, [tc], bindTyAt (Env.empty, n, TyStr {fcn = TName tc, cons = []},dsp), dsp) end)
                       sigma descs
        | SpecDatatype (dbs, sp, n) =>
            let
              val delta = elabDec (cur sigma, 0, true, ref StringMap.empty, DDatatype (dbs, [], sp, n))
              val names = StringMap.foldri (fn (_, TyStr {fcn = TName c, ...}, acc) => c :: acc | (_, _, acc) => acc) [] (tys delta)
            in add (sigma, names, delta, sp) end
        | SpecDatatypeRepl (n, longid, sp, i) =>
            add (sigma, [], elabDec (cur sigma, 0, true, ref StringMap.empty, DDatatypeRepl (n, longid, sp, i)), sp)
        | SpecException (descs, _, _) =>
            List.foldl (fn ((n, tyopt, dsp), sigma) =>
                           let
                             val () = checkBindable (n, dsp, false)
                             val scope = ref StringMap.empty
                             val ty = case tyopt of
                                        NONE => exnTy
                                      | SOME t => TArrow (elabTy (cur sigma, scope, 0, t), exnTy)
                             val info = {name = n, stamp = freshStamp (), isGlobal = true, hasArg = isSome tyopt, builtin = NONE}
                           in add (sigma, [], bindValAt (Env.empty, n, Exn {ty = ty, info = info},dsp), dsp) end)
                       sigma descs
        | SpecStructure (descs, _, _) =>
            (* all descriptions of one specification are elaborated in the same basis (rule 84) *)
            let val elaborated = List.map (fn (n, sg, dsp) => (n, elabSigexp (cur sigma, sg), dsp)) descs
            in
              List.foldl (fn ((n, sg : SigMatch.sigma, dsp), sigma) =>
                             add (sigma, #bound sg, bindStrAt (Env.empty, n, #env sg,dsp), dsp)) sigma elaborated
            end
        | SpecInclude (sg, sp, _) =>
            let val sg' = elabSigexp (cur sigma, sg)
            in add (sigma, #bound sg', #env sg', sp) end
        | SpecSharingType _ => Error.bug "elabSpecs: sharing outside a run"
        | SpecSharing _ => Error.bug "elabSpecs: sharing outside a run"
      fun equation (SpecSharingType (ids, sp, _)) = SOME (SigMatch.ShareTypes (ids, sp))
        | equation (SpecSharing (ids, sp, _)) = SOME (SigMatch.ShareStructures (ids, sp))
        | equation _ = NONE
      (* a run of sharing specifications, realised at once (SigMatch.shareRun) *)
      fun run (acc, rest) =
        case rest of
          spec :: more => (case equation spec of SOME e => run (e :: acc, more) | NONE => (List.rev acc, rest))
        | [] => (List.rev acc, rest)
      fun loop (sigma, []) = sigma
        | loop (sigma, spec :: rest) =
          case equation spec of
            NONE => loop (one (spec, sigma), rest)
          | SOME e =>
              let
                val (eqns, rest') = run ([e], rest)
                val sigma' = ElabStats.during ElabStats.Share (fn () => SigMatch.shareRun (flip sigma, eqns))
              in current := plus (env, #env sigma'); loop (flip sigma', rest') end
    in
      ElabStats.during ElabStats.Specs (fn () => flip (loop ({bound = [], env = Env.empty,origin=Env.Unknown}, specs)))
    end

  (* ------------------------------------------------------------------ *)
  (* Elaborate top-level declarations, extending env in place. *)
  (* What a top-level declaration may change of the elaborator's state
     besides the environment it extends, which elabTop changes only once
     the declaration has elaborated: put back after a declaration that
     fails, so that the next is elaborated as if it had not been there
     (recover; docs/units.md, Errors). The tables that are keyed by stamps
     (Ty.binders and the like) only grow, and no stamp is made twice, so
     what a failed declaration put in them names nothing after it. *)

  type snapshot = {sigs : SigMatch.sigma StringMap.map, funs : funinfo StringMap.map,
                   datatypes : Ty.datatypeInfo IntMap.map, overloads : Overload.entry IntMap.map,
                   dataCons : (string * valstatus) list IntMap.map,
                   sealedInt64 : int option, sealedWord64 : int option, sealedIntInf : int option,
                   pendingFlex : (tvar ref * span) list, pendingChecks : (unit -> unit) list,
                   pendingClosed : (env * span * string option) list,
                   pendingOverloads : (tvar ref * int * span) list, pendingLiterals : (scon * ty * Source.span) list,
                   witnesses : int}
  fun snapshot () : snapshot =
    {sigs = !sigs, funs = !funs, datatypes = !Ty.datatypes, overloads = !Overload.table, dataCons = !dataCons,
     sealedInt64 = !Types.sealedInt64, sealedWord64 = !Types.sealedWord64, sealedIntInf = !Types.sealedIntInf,
     pendingFlex = !pendingFlex, pendingChecks = !pendingChecks, pendingClosed = !pendingClosed,
     pendingOverloads = !pendingOverloads, pendingLiterals = !pendingLiterals, witnesses = Witness.mark ()}
  (* also the declarations whose free variables wait for the topdec's end:
     the one that failed is not checked again at each end after it; and
     the overloading the declarations before it leave to the topdec's end
     (--overloading=topdec), none in the other modes; and what the
     elaborator recorded of the nodes since (Witness) *)
  fun restore ({sigs = s, funs = f, datatypes = d, overloads = ov, dataCons = dc,
                sealedInt64 = si64, sealedWord64 = sw64, sealedIntInf = sii,
                pendingFlex = pf, pendingChecks = pc,
                pendingClosed = pcl, pendingOverloads = po, pendingLiterals = pl, witnesses = w} : snapshot) =
    (sigs := s; funs := f; Ty.datatypes := d; Ty.extras := Ty.Unknown; Overload.table := ov; dataCons := dc;
     Types.sealedInt64 := si64; Types.sealedWord64 := sw64; Types.sealedIntInf := sii;
     pendingOverloads := po; pendingLiterals := pl; pendingFlex := pf; pendingChecks := pc; pendingClosed := pcl;
     Witness.dropSince w)

  (* The cells of a type that lead to a variable a later declaration of its
     topdec may still determine -- one not generalised, or a flexible
     record's -- each with what it holds: what a declaration that fails
     bound of them is put back with the rest of the state *)
  fun openCells (t : ty, acc : (tvar ref * tvar) list) : (tvar ref * tvar) list =
    (step ();
     case t of
       TVar r =>
         if List.exists (fn (r', _) => r' = r) acc then acc
         else
           (case !r of
              v as Bound t' =>
                (* one that leads to an open variable, met here or before *)
                (case prune t' of
                   TVar (ref (Unbound {level, kind, ...})) =>
                     if level = genericLevel andalso (case kind of KFlex _ => false | _ => true) then acc
                     else openCells (t', (r, v) :: acc)
                 | _ => openCells (t', acc))
            | v as Unbound {kind = KFlex (fields, _), ...} => List.foldl (fn ((_, a), acc) => openCells (a, acc)) ((r, v) :: acc) fields
            | v as Unbound {level, ...} => if level = genericLevel then acc else (r, v) :: acc)
     | TCon (_, args) => List.foldl openCells acc args
     | TRecord fields => List.foldl (fn ((_, a), acc) => openCells (a, acc)) acc fields
     | TArrow (a, b) => openCells (b, openCells (a, acc)))
  fun openCellsOf (delta : env, acc) : (tvar ref * tvar) list =
    StringMap.foldl (fn (e, acc) => openCellsOf (e, acc))
                    (StringMap.foldl (fn (Val {scheme, ...}, acc) => openCells (scheme, acc) | (_, acc) => acc) acc (vals delta))
                    (strs delta)

  (* What the last elabTop added to the environment, its declarations' in
     one: what the REPL echoes of a declaration (src/repl/session.sml). *)
  val lastDelta : env ref = ref Env.empty
  val () = CompilerState.cellRoot ("Elaborate.lastDelta", lastDelta)

  (* --pass-stats=elab: the line of a top-level declaration elaborated *)
  fun stats (d : dec) : unit =
    let
      val (kind, name) =
        case d of
          DSignature ({name, ...} :: _, _, _) => ("signature", name)
        | DFunctor ({name, ...} :: _, _, _) => ("functor", name)
        | DStructure ({name, ...} :: _, _, _) => ("structure", name)
        | _ => ("core", "")
    in ElabStats.emit (Source.describe (spanOfDec d), kind, name, !Types.workLimit - !Types.workLeft) end

  fun elabTop (env : env ref, decs : dec list) : unit =
    let
      val scopeEnd=ref 0
      (* of the declarations of the topdec so far, where failures are recovered from *)
      val cells : (tvar ref * tvar) list ref = ref []
    in (lastDelta := Env.empty;
     (* types change again until finish *)
     SourceTy.settled := false;
     (* a type of a message is named as the top level names it *)
     Types.qualifier := (fn c => Env.qualifiedName (!env, c));
     List.app (fn d =>
                let
                  val span=spanOfDec d
                  val ()=Env.noteScope ({file= #file span,start= !scopeEnd,stop= #stop span},!env)
                  val ()=scopeEnd:= #stop span
                  val saved = if !recover then SOME (snapshot ()) else NONE
                  val () = ElabStats.reset ()
                  fun go () =
                    let
                      val () = forgetRecords ()
                      val () = Types.startWork (spanOfDec d)
                      val () = Unify.flexHook := (fn r => pendingFlex := (r, spanOfDec d) :: !pendingFlex)
                      val prior = !env
                      val delta = elabDec (prior, 0, true, ref StringMap.empty, d)
                      val ends = Parser.endsTopdec (spanOfDec d)
                      (* the modes that settle flexible records where a
                         top-level declaration ends *)
                      val flexByTopdec = case !flexRecords of FlexDeclaration => false | FlexProgram => false | _ => true
                    in (* overloading, where a top-level declaration ends,
                          or the topdec (--overloading=topdec) *)
                       (case !overloading of OverTopdec => if ends then resolvePending () else () | _ => resolvePending ());
                       (* rules 87-89 where the topdec ends, as the
                          Definition does: a variable a later declaration
                          of the same topdec determines is not free (val r
                          = ref nil); or where what is elaborated together
                          ends (--free-tyvars=later, later-monotype) *)
                       pendingClosed := (delta, spanOfDec d, NONE) :: !pendingClosed;
                       env := plus (!env, delta);
                       lastDelta := plus (!lastDelta, delta);
                       if ends then
                         ((if flexByTopdec then settleFlex () else ());
                          if freeLater () then () else (closeAt (List.rev (!pendingClosed)); pendingClosed := []))
                       else ();
                       if isSome saved then
                         cells := openCellsOf (delta, List.foldl (fn ((r, _), acc) => openCells (TVar r, acc)) [] (!cells))
                       else ();
                       if !ElabStats.on then stats d else ();
                       Witness.elaborated (idOfDec d, spanOfDec d, true);
                       if !lintRecords then tops := {dec = d, env = prior, delta = delta} :: !tops else ();
                       Types.stopWork () end
                in
                  case saved of
                    NONE => go ()
                  | SOME s =>
                      go () handle Error.CompileError e =>
                        (Types.stopWork (); restore s; List.app (fn (r, v) => r := v) (!cells); Witness.elaborated (idOfDec d, spanOfDec d, false);
                         Error.report e;
                         if Parser.endsTopdec (spanOfDec d) then
                           ((* a failure where the topdec ends came from its
                               checks, all made; and what the declarations
                               before it left to the end is settled *)
                            if freeLater () then () else pendingClosed := [];
                            resolvePending () handle Error.CompileError e' => Error.report e';
                            pendingOverloads := []; pendingLiterals := [])
                         else ())
                end) decs;
     (* what is elaborated together ends a topdec (a file, a REPL's unit) *)
     resolvePending ();
     closeAt (List.rev (!pendingClosed));
     pendingClosed := []) end

  fun elabProgram (decs : dec list) : env =
    let val env = ref Env.initial
    in elabTop (env, decs); finish (); !env end
end
