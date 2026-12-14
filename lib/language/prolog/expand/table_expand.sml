(* Implements: PL_TABLE_EXPAND *)
structure PlTableExpand :> PL_TABLE_EXPAND =
struct
  structure S = PlSource
  structure A = PlAst

  exception TableError of {span : S.span, kind : string, message : string}

  type pred_ref = {
    module : string option,
    name : string,
    arity : int
  }

  datatype arg_mode =
      ModeIndex
    | ModeOut
    | ModeMin
    | ModeMax
    | ModeSum
    | ModeFirst
    | ModeLast
    | ModeLattice of pred_ref
    | ModePo of pred_ref

  type table_spec = {
    module : string option,
    name : string,
    arity : int,
    modes : arg_mode list option,
    incremental : bool,
    monotonic : bool,
    span : S.span
  }

  type incr_dynamic_spec = {
    module : string option,
    name : string,
    arity : int,
    incremental : bool,
    monotonic : bool,
    span : S.span
  }

  type result = {
    items : A.program_item list,
    tabled : table_spec list,
    incrementalDynamics : incr_dynamic_spec list
  }

  fun tableErr (sp, kind, msg) =
    raise TableError {span = sp, kind = kind, message = msg}

  fun formatError {span, kind, message} =
    S.formatSpan span ^ ": table_" ^ kind ^ ": " ^ message

  fun workerName name = "$tabled_worker$" ^ name

  fun parseArity (n : IntInf.int, sp : S.span) : int =
    if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.> (n, IntInf.fromInt 1000000) then
      tableErr (sp, "domain_error", "predicate arity must be a non-negative integer")
    else
      IntInf.toInt n

  fun splitCommaOrList term =
    case term of
      A.Compound (",", [a, b], _) => splitCommaOrList a @ splitCommaOrList b
    | _ =>
        (case A.asList term of
           SOME (elems, NONE) => elems
         | SOME (_, SOME tail) =>
             tableErr (A.spanOf tail, "type_error", "expected proper list in directive")
         | NONE => [term])

  fun splitModule (modOpt, term) =
    case term of
      A.Compound (":", [A.Atom (m, _), inner], _) => splitModule (SOME m, inner)
    | A.Compound (":", [bad, _], _) =>
        tableErr (A.spanOf bad, "type_error", "module qualifier must be an atom")
    | _ => (modOpt, term)

  fun parsePredRef (expectedArityOpt : int option, term : A.term) : pred_ref =
    let
      val (modOpt, inner) = splitModule (NONE, term)
    in
      case inner of
        A.Compound ("/", [A.Atom (name, _), A.Int (n, nsp)], sp) =>
          let val ar = parseArity (n, nsp) in
            case expectedArityOpt of
              SOME req =>
                if ar = req then {module = modOpt, name = name, arity = ar}
                else tableErr (sp, "domain_error",
                               "expected arity " ^ Int.toString req ^ " for '" ^ name
                               ^ "', got " ^ Int.toString ar)
            | NONE => {module = modOpt, name = name, arity = ar}
          end
      | A.Atom (name, sp) =>
          (case expectedArityOpt of
             SOME req => {module = modOpt, name = name, arity = req}
           | NONE => tableErr (sp, "type_error", "expected predicate indicator Name/Arity"))
      | _ =>
          tableErr (A.spanOf inner, "type_error", "expected predicate indicator Name/Arity")
    end

  fun parseArgMode term =
    case term of
      A.Anon _ => ModeIndex
    | A.Atom ("+", _) => ModeIndex
    | A.Atom ("index", _) => ModeIndex
    | A.Atom ("-", _) => ModeOut
    | A.Atom ("min", _) => ModeMin
    | A.Atom ("max", _) => ModeMax
    | A.Atom ("sum", _) => ModeSum
    | A.Atom ("first", _) => ModeFirst
    | A.Atom ("last", _) => ModeLast
    | A.Compound ("lattice", [p], _) => ModeLattice (parsePredRef (SOME 3, p))
    | A.Compound ("po", [p], _) => ModePo (parsePredRef (SOME 2, p))
    | A.Var (v, sp) =>
        tableErr (sp, "domain_error", "named variable '" ^ v ^ "' is not a valid table mode (use '_' or '+')")
    | _ =>
        tableErr (A.spanOf term, "domain_error", "invalid answer-subsumption mode specifier")

  type table_opts = {incremental : bool, monotonic : bool}

  val defaultOpts : table_opts = {incremental = false, monotonic = false}

  fun parseTableOpts (optTerm, base : table_opts) : table_opts =
    let
      val parts = splitCommaOrList optTerm
      fun step (t, acc : table_opts) =
        case t of
          A.Atom ("variant", _) => acc
        | A.Atom ("incremental", _) => {incremental = true, monotonic = #monotonic acc}
        | A.Atom ("monotonic", _) => {incremental = #incremental acc, monotonic = true}
        | A.Atom ("private", _) => acc
        | A.Atom ("shared", _) => acc
        | A.Atom ("subsumptive", sp) =>
            tableErr (sp, "not_supported",
                      "subsumptive tabling is not yet supported (deferred per D14)")
        | _ =>
            tableErr (A.spanOf t, "domain_error", "unknown or unsupported tabling option")
    in
      List.foldl step base parts
    end

  fun parseTableTarget (modOpt : string option, opts : table_opts, term : A.term, fallbackSpan : S.span)
      : table_spec list =
    case term of
      A.Compound ("as", [target, optTerm], sp) =>
        let val opts' = parseTableOpts (optTerm, opts) in
          parseTableTarget (modOpt, opts', target, sp)
        end
    | A.Compound (",", [a, b], sp) =>
        parseTableTarget (modOpt, opts, a, sp) @ parseTableTarget (modOpt, opts, b, sp)
    | A.Compound (":", [A.Atom (m, _), inner], sp) =>
        parseTableTarget (SOME m, opts, inner, sp)
    | A.Compound (":", [bad, _], _) =>
        tableErr (A.spanOf bad, "type_error", "module qualifier in table directive must be an atom")
    | A.Compound ("/", [A.Atom (name, _), A.Int (n, nsp)], sp) =>
        let val ar = parseArity (n, nsp) in
          [{module = modOpt,
            name = name,
            arity = ar,
            modes = NONE,
            incremental = #incremental opts,
            monotonic = #monotonic opts,
            span = sp}]
        end
    | A.Compound ("//", [A.Atom (name, _), A.Int (n, nsp)], sp) =>
        let val ar = parseArity (n, nsp) + 2 in
          [{module = modOpt,
            name = name,
            arity = ar,
            modes = NONE,
            incremental = #incremental opts,
            monotonic = #monotonic opts,
            span = sp}]
        end
    | A.Atom ("[]", _) => []
    | A.Compound (".", _, _) =>
        (case A.asList term of
           SOME (elems, NONE) =>
             List.concat (List.map (fn e => parseTableTarget (modOpt, opts, e, fallbackSpan)) elems)
         | _ =>
             tableErr (A.spanOf term, "type_error", "expected proper list in table directive"))
    | A.Compound (name, args, sp) =>
        let
          val modes = List.map parseArgMode args
        in
          [{module = modOpt,
            name = name,
            arity = List.length args,
            modes = SOME modes,
            incremental = #incremental opts,
            monotonic = #monotonic opts,
            span = sp}]
        end
    | _ =>
        tableErr (A.spanOf term, "type_error",
                  "expected Name/Arity or mode-directed predicate specification in table directive")

  fun parseTableDirective (arg, sp) =
    let val specs = parseTableTarget (NONE, defaultOpts, arg, sp) in
      if List.null specs then
        tableErr (sp, "domain_error", "empty table directive")
      else
        specs
    end

  fun parseDynOpts (optTerm, base : table_opts) : table_opts =
    let
      val parts = splitCommaOrList optTerm
      fun step (t, acc : table_opts) =
        case t of
          A.Atom ("incremental", _) => {incremental = true, monotonic = #monotonic acc}
        | A.Atom ("monotonic", _) => {incremental = #incremental acc, monotonic = true}
        | A.Atom ("multifile", _) => acc
        | A.Atom ("discontiguous", _) => acc
        | A.Atom ("volatile", _) => acc
        | A.Atom ("thread_local", _) => acc
        | _ =>
            tableErr (A.spanOf t, "domain_error", "unknown dynamic predicate option")
    in
      List.foldl step base parts
    end

  fun hasAsAnnotation term =
    case term of
      A.Compound ("as", [_, _], _) => true
    | A.Compound (",", [a, b], _) => hasAsAnnotation a orelse hasAsAnnotation b
    | A.Compound (":", [_, inner], _) => hasAsAnnotation inner
    | A.Compound (".", _, _) =>
        (case A.asList term of
           SOME (elems, NONE) => List.exists hasAsAnnotation elems
         | _ => false)
    | _ => false

  type parsed_dyn_entry = {
    module : string option,
    name : string,
    arity : int,
    incremental : bool,
    monotonic : bool,
    span : S.span
  }

  fun parseDynTarget (modOpt, opts : table_opts, term) : parsed_dyn_entry list =
    case term of
      A.Compound ("as", [target, optTerm], _) =>
        let val opts' = parseDynOpts (optTerm, opts) in
          parseDynTarget (modOpt, opts', target)
        end
    | A.Compound (",", [a, b], _) =>
        parseDynTarget (modOpt, opts, a) @ parseDynTarget (modOpt, opts, b)
    | A.Compound (":", [A.Atom (m, _), inner], _) =>
        parseDynTarget (SOME m, opts, inner)
    | A.Compound (":", [bad, _], _) =>
        tableErr (A.spanOf bad, "type_error", "module qualifier in dynamic directive must be an atom")
    | A.Compound ("/", [A.Atom (name, _), A.Int (n, nsp)], sp) =>
        let val ar = parseArity (n, nsp) in
          [{module = modOpt,
            name = name,
            arity = ar,
            incremental = #incremental opts,
            monotonic = #monotonic opts,
            span = sp}]
        end
    | A.Compound ("//", [A.Atom (name, _), A.Int (n, nsp)], sp) =>
        let val ar = parseArity (n, nsp) + 2 in
          [{module = modOpt,
            name = name,
            arity = ar,
            incremental = #incremental opts,
            monotonic = #monotonic opts,
            span = sp}]
        end
    | A.Atom ("[]", _) => []
    | A.Compound (".", _, _) =>
        (case A.asList term of
           SOME (elems, NONE) =>
             List.concat (List.map (fn e => parseDynTarget (modOpt, opts, e)) elems)
         | _ =>
             tableErr (A.spanOf term, "type_error", "expected proper list in dynamic directive"))
    | _ =>
        tableErr (A.spanOf term, "type_error", "expected predicate indicator Name/Arity in dynamic directive")

  fun parseIncrDynamicDirective (arg, _) =
    if not (hasAsAnnotation arg) then NONE
    else
      let
        val entries = parseDynTarget (NONE, defaultOpts, arg)
        val annotated = List.filter (fn e => #incremental e orelse #monotonic e) entries
      in
        SOME annotated
      end

  fun predRefToTerm ({module, name, arity} : pred_ref, sp) =
    let
      val pi = A.Compound ("/", [A.Atom (name, sp), A.Int (IntInf.fromInt arity, sp)], sp)
    in
      case module of
        NONE => pi
      | SOME m => A.Compound (":", [A.Atom (m, sp), pi], sp)
    end

  fun argModeToTerm (m, sp) =
    case m of
      ModeIndex => A.Atom ("index", sp)
    | ModeOut => A.Atom ("out", sp)
    | ModeMin => A.Atom ("min", sp)
    | ModeMax => A.Atom ("max", sp)
    | ModeSum => A.Atom ("sum", sp)
    | ModeFirst => A.Atom ("first", sp)
    | ModeLast => A.Atom ("last", sp)
    | ModeLattice pr => A.Compound ("lattice", [predRefToTerm (pr, sp)], sp)
    | ModePo pr => A.Compound ("po", [predRefToTerm (pr, sp)], sp)

  fun specToTerm ({modes, incremental, monotonic, span, ...} : table_spec) =
    let
      val modesTerm =
        case modes of
          NONE => A.Atom ("none", span)
        | SOME ms => A.Compound ("modes", [A.mkList (List.map (fn m => argModeToTerm (m, span)) ms, span)], span)
      val opts =
        [A.Atom ("variant", span)]
        @ (if incremental then [A.Atom ("incremental", span)] else [])
        @ (if monotonic then [A.Atom ("monotonic", span)] else [])
    in
      A.Compound ("table_spec",
                  [A.Atom ("variant", span), modesTerm, A.mkList (opts, span)],
                  span)
    end

  fun predRefEqual (a : pred_ref, b : pred_ref) =
    #module a = #module b andalso #name a = #name b andalso #arity a = #arity b

  fun argModeEqual (a, b) =
    case (a, b) of
      (ModeIndex, ModeIndex) => true
    | (ModeOut, ModeOut) => true
    | (ModeMin, ModeMin) => true
    | (ModeMax, ModeMax) => true
    | (ModeSum, ModeSum) => true
    | (ModeFirst, ModeFirst) => true
    | (ModeLast, ModeLast) => true
    | (ModeLattice p1, ModeLattice p2) => predRefEqual (p1, p2)
    | (ModePo p1, ModePo p2) => predRefEqual (p1, p2)
    | _ => false

  fun modesEqual (NONE, NONE) = true
    | modesEqual (SOME xs, SOME ys) =
        List.length xs = List.length ys
        andalso ListPair.all argModeEqual (xs, ys)
    | modesEqual _ = false

  fun specCompatible (a : table_spec, b : table_spec) =
    modesEqual (#modes a, #modes b)
    andalso #incremental a = #incremental b
    andalso #monotonic a = #monotonic b

  fun specKey ({module, name, arity, ...} : table_spec) = (module, name, arity)

  fun findSpec (specs : table_spec list, key) =
    List.find (fn s => specKey s = key) specs

  fun mergeSpec (spec : table_spec, acc : table_spec list) : table_spec list * bool =
    case findSpec (acc, specKey spec) of
      NONE => (acc @ [spec], true)
    | SOME existing =>
        if specCompatible (existing, spec) then (acc, false)
        else
          tableErr (#span spec, "permission_error",
                    "conflicting table directive for '" ^ #name spec ^ "'/"
                    ^ Int.toString (#arity spec))

  fun wrapMod (NONE, t, _) = t
    | wrapMod (SOME m, t, sp) = A.Compound (":", [A.Atom (m, sp), t], sp)

  fun mkPiTerm (modOpt, name, arity, sp) =
    wrapMod (modOpt, A.Compound ("/", [A.Atom (name, sp), A.Int (IntInf.fromInt arity, sp)], sp), sp)

  fun mkWrapperClause (spec : table_spec) : A.program_item =
    let
      val sp = #span spec
      val arity = #arity spec
      val name = #name spec
      val wName = workerName name
      fun mkVars i =
        if i > arity then []
        else A.Var ("_T" ^ Int.toString i, sp) :: mkVars (i + 1)
      val vars = mkVars 1
      val rawCall =
        if arity = 0 then A.Atom (name, sp)
        else A.Compound (name, vars, sp)
      val rawWorker =
        if arity = 0 then A.Atom (wName, sp)
        else A.Compound (wName, vars, sp)
      val callTerm = wrapMod (#module spec, rawCall, sp)
      val workerTerm = wrapMod (#module spec, rawWorker, sp)
      val body = A.Compound ("$table_call", [specToTerm spec, callTerm, workerTerm], sp)
      val clause = A.Compound (":-", [callTerm, body], sp)
    in
      A.Clause (clause, sp)
    end

  fun mkRegisterDirective (spec : table_spec) : A.program_item =
    let
      val sp = #span spec
      val pi = mkPiTerm (#module spec, #name spec, #arity spec, sp)
      val goal = A.Compound ("$table_register", [pi, specToTerm spec], sp)
    in
      A.Directive (goal, sp)
    end

  fun mkIdgDirective (e : parsed_dyn_entry) : A.program_item =
    let
      val sp = #span e
      val pi = mkPiTerm (#module e, #name e, #arity e, sp)
      val flags =
        (if #incremental e then [A.Atom ("incremental", sp)] else [])
        @ (if #monotonic e then [A.Atom ("monotonic", sp)] else [])
      val goal = A.Compound ("$idg_dynamic", [pi, A.mkList (flags, sp)], sp)
    in
      A.Directive (goal, sp)
    end

  fun mkPlainDynamicDirective (e : parsed_dyn_entry) : A.program_item =
    let
      val sp = #span e
      val pi = mkPiTerm (#module e, #name e, #arity e, sp)
    in
      A.Directive (A.Compound ("dynamic", [pi], sp), sp)
    end

  fun headSignature headTerm =
    let val (modOpt, inner) = splitModule (NONE, headTerm) in
      case inner of
        A.Atom (name, sp) => SOME (modOpt, name, 0, [], sp)
      | A.Compound (name, args, sp) => SOME (modOpt, name, List.length args, args, sp)
      | _ => NONE
    end

  fun renameHead (headTerm, newName) =
    case headTerm of
      A.Compound (":", [m, inner], sp) =>
        A.Compound (":", [m, renameHead (inner, newName)], sp)
    | A.Atom (_, sp) => A.Atom (newName, sp)
    | A.Compound (_, args, sp) => A.Compound (newName, args, sp)
    | other => other

  fun rewriteClause (tabledSpecs : table_spec list, item : A.program_item) : A.program_item =
    case item of
      A.Directive _ => item
    | A.Clause (term, sp) =>
        let
          fun matches (modOpt, name, arity) =
            Option.isSome (findSpec (tabledSpecs, (modOpt, name, arity)))
        in
          case term of
            A.Compound (":-", [head, body], csp) =>
              (case headSignature head of
                 SOME (modOpt, name, arity, _, _) =>
                   if matches (modOpt, name, arity) then
                     A.Clause (A.Compound (":-", [renameHead (head, workerName name), body], csp), sp)
                   else item
               | NONE => item)
          | _ =>
              (case headSignature term of
                 SOME (modOpt, name, arity, _, _) =>
                   if matches (modOpt, name, arity) then
                     A.Clause (renameHead (term, workerName name), sp)
                   else item
               | NONE => item)
        end

  fun expandItems items =
    let
      (* Pass 1: collect all table specs and incremental dynamic specs,
         replacing `:- table/1` with registration + wrapper and annotated
         `:- dynamic/1` with plain dynamic + IDG annotations. *)
      fun collectPass ([], specsAcc, dynAcc, outRev) =
            (specsAcc, List.rev dynAcc, List.rev outRev)
        | collectPass (item :: rest, specsAcc, dynAcc, outRev) =
            case item of
              A.Directive (A.Compound ("table", [arg], _), dsp) =>
                let
                  val parsed = parseTableDirective (arg, dsp)
                  fun addOne (spec, (sAcc, oRev)) =
                    let val (sAcc', isNew) = mergeSpec (spec, sAcc) in
                      if isNew then
                        (sAcc', mkWrapperClause spec :: mkRegisterDirective spec :: oRev)
                      else
                        (sAcc', oRev)
                    end
                  val (specsAcc', outRev') = List.foldl addOne (specsAcc, outRev) parsed
                in
                  collectPass (rest, specsAcc', dynAcc, outRev')
                end
            | A.Directive (A.Compound ("dynamic", [arg], _), _) =>
                if hasAsAnnotation arg then
                  let
                    val entries = parseDynTarget (NONE, defaultOpts, arg)
                    fun addDyn (e : parsed_dyn_entry, (dAcc, oRev)) =
                      let
                        val oRev1 = mkPlainDynamicDirective e :: oRev
                      in
                        if #incremental e orelse #monotonic e then
                          (e :: dAcc, mkIdgDirective e :: oRev1)
                        else
                          (dAcc, oRev1)
                      end
                    val (dynAcc', outRev') = List.foldl addDyn (dynAcc, outRev) entries
                  in
                    collectPass (rest, specsAcc, dynAcc', outRev')
                  end
                else
                  collectPass (rest, specsAcc, dynAcc, item :: outRev)
            | _ =>
                collectPass (rest, specsAcc, dynAcc, item :: outRev)

      val (tabledSpecs, incrDynamics, pass1Items) = collectPass (items, [], [], [])

      (* Pass 2: rename original clauses of tabled predicates to their workers,
         leaving freshly emitted wrapper clauses untouched. *)
      fun isWrapperClause item =
        case item of
          A.Clause (A.Compound (":-", [_, A.Compound ("$table_call", [_, _, _], _)], _), _) => true
        | _ => false

      val finalItems =
        List.map
          (fn item =>
            if isWrapperClause item then item
            else rewriteClause (tabledSpecs, item))
          pass1Items
    in
      {items = finalItems,
       tabled = tabledSpecs,
       incrementalDynamics = incrDynamics}
    end
end
