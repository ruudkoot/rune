(* Implements: PL_CHR *)
structure PlChr :> PL_CHR =
struct
  structure S = PlSource
  structure A = PlAst

  exception ChrError of {span : S.span, kind : string, message : string}

  datatype rule_kind =
      Simplification
    | Propagation
    | Simpagation

  type constraint_decl = {
    name : string,
    arity : int,
    argSpecs : A.term list option,
    span : S.span
  }

  type rule_head = {
    name : string,
    arity : int,
    args : A.term list,
    kept : bool,
    passive : bool,
    headId : string option,
    span : S.span
  }

  type chr_rule = {
    id : int,
    ruleName : string option,
    kind : rule_kind,
    heads : rule_head list,
    guard : A.term option,
    body : A.term,
    pragmas : A.term list,
    span : S.span
  }

  type options = {
    optimize : bool,
    lateStorage : bool,
    checkGuardBindings : bool,
    debug : bool
  }

  val defaultOptions : options = {
    optimize = true,
    lateStorage = true,
    checkGuardBindings = true,
    debug = false
  }

  type result = {
    items : A.program_item list,
    constraints : constraint_decl list,
    rules : chr_rule list,
    types : A.term list,
    options : options
  }

  fun chrErr (sp, kind, msg) =
    raise ChrError {span = sp, kind = kind, message = msg}

  fun formatError {span, kind, message} =
    S.formatSpan span ^ ": chr_" ^ kind ^ ": " ^ message

  (* Deterministic sorted string set for collision-free variable generation. *)
  datatype str_set =
      SEmpty
    | SNode of string * str_set * str_set

  fun setMember (SEmpty, _) = false
    | setMember (SNode (k, l, r), x) =
        case String.compare (x, k) of
          LESS => setMember (l, x)
        | GREATER => setMember (r, x)
        | EQUAL => true

  fun setInsert (SEmpty, x) = SNode (x, SEmpty, SEmpty)
    | setInsert (SNode (k, l, r), x) =
        case String.compare (x, k) of
          LESS => SNode (k, setInsert (l, x), r)
        | GREATER => SNode (k, l, setInsert (r, x))
        | EQUAL => SNode (k, l, r)

  fun collectVars (term, acc) =
    case term of
      A.Var (name, _) => setInsert (acc, name)
    | A.Anon _ => acc
    | A.Atom _ => acc
    | A.Int _ => acc
    | A.Float _ => acc
    | A.Rat _ => acc
    | A.String _ => acc
    | A.Compound (_, args, _) => List.foldl collectVars acc args
    | A.Dict (tag, kvs, _) =>
        List.foldl (fn ((_, v), s) => collectVars (v, s)) (collectVars (tag, acc)) kvs

  fun makeFreshGen usedSet =
    let
      val counter = ref 0
      fun next (prefix, sp) =
        let
          val n = !counter
          val () = counter := n + 1
          val cand = prefix ^ Int.toString n
        in
          if setMember (usedSet, cand) then next (prefix, sp)
          else A.Var (cand, sp)
        end
    in
      next
    end

  fun isChrDirective goal =
    case goal of
      A.Compound ("chr_constraint", [_], _) => true
    | A.Compound ("chr_type", [_], _) => true
    | A.Compound ("chr_option", [_, _], _) => true
    | _ => false

  fun unwrapNameAndPragma term =
    let
      fun go (t, nameOpt, pragmas) =
        case t of
          A.Compound ("@", [nameTerm, inner], sp) =>
            (case nameOpt of
               SOME _ => chrErr (sp, "syntax_error", "duplicate rule name '@' on CHR rule")
             | NONE =>
                 (case nameTerm of
                    A.Atom (nm, _) => go (inner, SOME nm, pragmas)
                  | _ => chrErr (A.spanOf nameTerm, "type_error", "CHR rule name must be an atom")))
        | A.Compound ("pragma", [inner, pTerm], _) =>
            go (inner, nameOpt, pragmas @ [pTerm])
        | _ => (t, nameOpt, pragmas)
    in
      go (term, NONE, [])
    end

  fun isChrRule term =
    let
      fun strip t =
        case t of
          A.Compound ("@", [_, inner], _) => strip inner
        | A.Compound ("pragma", [inner, _], _) => strip inner
        | _ => t
    in
      case strip term of
        A.Compound ("<=>", [_, _], _) => true
      | A.Compound ("==>", [_, _], _) => true
      | _ => false
    end

  fun parseArity (n : IntInf.int, sp : S.span) : int =
    if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.> (n, IntInf.fromInt 1000000) then
      chrErr (sp, "domain_error", "CHR constraint arity must be a non-negative integer")
    else
      IntInf.toInt n

  fun splitComma term =
    case term of
      A.Compound (",", [a, b], _) => splitComma a @ splitComma b
    | _ => [term]

  fun splitCommaOrList term =
    case term of
      A.Compound (",", [a, b], _) => splitCommaOrList a @ splitCommaOrList b
    | _ =>
        (case A.asList term of
           SOME (elems, NONE) => elems
         | SOME (_, SOME tail) =>
             chrErr (A.spanOf tail, "type_error", "expected proper list in CHR directive")
         | NONE => [term])

  fun parseConstraintDecl term : constraint_decl =
    case term of
      A.Compound ("/", [A.Atom (name, _), A.Int (n, nsp)], sp) =>
        {name = name, arity = parseArity (n, nsp), argSpecs = NONE, span = sp}
    | A.Compound (name, args, sp) =>
        {name = name, arity = List.length args, argSpecs = SOME args, span = sp}
    | A.Atom (name, sp) =>
        {name = name, arity = 0, argSpecs = SOME [], span = sp}
    | _ =>
        chrErr (A.spanOf term, "type_error",
                "expected Name/Arity or constraint template in chr_constraint/1")

  fun applyChrOption (opts : options, optTerm : A.term, valTerm : A.term, sp : S.span) : options =
    case (optTerm, valTerm) of
      (A.Atom ("optimize", _), A.Atom ("full", _)) =>
        {optimize = true, lateStorage = true,
         checkGuardBindings = #checkGuardBindings opts, debug = #debug opts}
    | (A.Atom ("optimize", _), A.Atom ("off", _)) =>
        {optimize = false, lateStorage = false,
         checkGuardBindings = #checkGuardBindings opts, debug = #debug opts}
    | (A.Atom ("late_storage", _), A.Atom ("on", _)) =>
        {optimize = #optimize opts, lateStorage = true,
         checkGuardBindings = #checkGuardBindings opts, debug = #debug opts}
    | (A.Atom ("late_storage", _), A.Atom ("off", _)) =>
        {optimize = #optimize opts, lateStorage = false,
         checkGuardBindings = #checkGuardBindings opts, debug = #debug opts}
    | (A.Atom ("check_guard_bindings", _), A.Atom ("on", _)) =>
        {optimize = #optimize opts, lateStorage = #lateStorage opts,
         checkGuardBindings = true, debug = #debug opts}
    | (A.Atom ("check_guard_bindings", _), A.Atom ("error", _)) =>
        {optimize = #optimize opts, lateStorage = #lateStorage opts,
         checkGuardBindings = true, debug = #debug opts}
    | (A.Atom ("check_guard_bindings", _), A.Atom ("off", _)) =>
        {optimize = #optimize opts, lateStorage = #lateStorage opts,
         checkGuardBindings = false, debug = #debug opts}
    | (A.Atom ("debug", _), A.Atom ("on", _)) =>
        {optimize = #optimize opts, lateStorage = #lateStorage opts,
         checkGuardBindings = #checkGuardBindings opts, debug = true}
    | (A.Atom ("debug", _), A.Atom ("off", _)) =>
        {optimize = #optimize opts, lateStorage = #lateStorage opts,
         checkGuardBindings = #checkGuardBindings opts, debug = false}
    | (A.Atom ("type_definition", _), _) => opts
    | (A.Atom ("toplevel_show_store", _), _) => opts
    | (A.Atom (k, _), _) =>
        chrErr (sp, "domain_error", "unsupported chr_option '" ^ k ^ "' or invalid value")
    | _ =>
        chrErr (sp, "type_error", "chr_option/2 requires an atom option name")

  fun headTermOf ({name, arity, args, span, ...} : rule_head) =
    if arity = 0 then A.Atom (name, span)
    else A.Compound (name, args, span)

  fun parseHeadConstraint (declared : constraint_decl list, kept : bool, term : A.term) : rule_head =
    let
      val (rawHead, headIdOpt) =
        case term of
          A.Compound ("#", [h, A.Var (idv, _)], _) => (h, SOME idv)
        | A.Compound ("#", [h, A.Atom (ida, _)], _) => (h, SOME ida)
        | A.Compound ("#", [A.Var (idv, _), h], _) => (h, SOME idv)
        | _ => (term, NONE)
      val (name, args, sp) =
        case rawHead of
          A.Atom (n, s) => (n, [], s)
        | A.Compound (n, xs, s) => (n, xs, s)
        | _ => chrErr (A.spanOf rawHead, "type_error", "CHR rule head must be a declared constraint")
      val arity = List.length args
      val isDeclared =
        List.exists (fn (d : constraint_decl) => #name d = name andalso #arity d = arity) declared
    in
      if not isDeclared then
        chrErr (sp, "existence_error",
                "undeclared CHR constraint '" ^ name ^ "'/" ^ Int.toString arity ^ " in rule head")
      else
        {name = name,
         arity = arity,
         args = args,
         kept = kept,
         passive = false,
         headId = headIdOpt,
         span = sp}
    end

  fun applyPragmas (heads : rule_head list, pragmaTerms : A.term list, ruleSpan : S.span)
      : rule_head list * A.term list =
    let
      val flatPragmas = List.concat (List.map splitCommaOrList pragmaTerms)
      fun markPassive (targetTerm, hs) =
        let
          fun matchesTarget (idx, h : rule_head) =
            case targetTerm of
              A.Var (v, _) =>
                (case #headId h of SOME id => id = v | NONE => false)
            | A.Atom (a, _) =>
                (case #headId h of
                   SOME id => id = a
                 | NONE => A.equal (headTermOf h, targetTerm))
            | A.Int (n, _) =>
                IntInf.>= (n, IntInf.fromInt 1)
                andalso IntInf.<= (n, IntInf.fromInt (List.length hs))
                andalso IntInf.toInt n = idx
            | _ => A.equal (headTermOf h, targetTerm)
          fun loop (_, [], matched, acc) = (matched, List.rev acc)
            | loop (idx, h :: rest, matched, acc) =
                if matchesTarget (idx, h) then
                  let
                    val h' = {name = #name h, arity = #arity h, args = #args h,
                              kept = #kept h, passive = true, headId = #headId h,
                              span = #span h}
                  in
                    loop (idx + 1, rest, true, h' :: acc)
                  end
                else
                  loop (idx + 1, rest, matched, h :: acc)
          val (matched, hs') = loop (1, hs, false, [])
        in
          if matched then hs'
          else chrErr (A.spanOf targetTerm, "domain_error",
                       "pragma passive(...) does not match any head in rule")
        end

      fun applyOne (p, hs) =
        case p of
          A.Compound ("passive", [target], _) => markPassive (target, hs)
        | A.Atom ("already_in_heads", _) => hs
        | A.Compound ("already_in_head", [_], _) => hs
        | A.Atom ("no_history", _) => hs
        | _ =>
            chrErr (A.spanOf p, "domain_error", "unsupported CHR pragma")

      val heads' = List.foldl applyOne heads flatPragmas
      val () =
        if List.null heads' then
          chrErr (ruleSpan, "syntax_error", "CHR rule must have at least one head")
        else ()
    in
      (heads', flatPragmas)
    end

  fun parseChrRule (ruleId : int, declared : constraint_decl list, term : A.term, sp : S.span)
      : chr_rule =
    let
      val (core, nameOpt, rawPragmas) = unwrapNameAndPragma term
      val (kind, heads, rhs) =
        case core of
          A.Compound ("<=>", [lhs, rhs], _) =>
            (case lhs of
               A.Compound ("\\", [keptTerm, remTerm], _) =>
                 let
                   val keptHeads =
                     List.map (fn h => parseHeadConstraint (declared, true, h)) (splitComma keptTerm)
                   val remHeads =
                     List.map (fn h => parseHeadConstraint (declared, false, h)) (splitComma remTerm)
                 in
                   (Simpagation, keptHeads @ remHeads, rhs)
                 end
             | _ =>
                 let
                   val remHeads =
                     List.map (fn h => parseHeadConstraint (declared, false, h)) (splitComma lhs)
                 in
                   (Simplification, remHeads, rhs)
                 end)
        | A.Compound ("==>", [lhs, rhs], _) =>
            (case lhs of
               A.Compound ("\\", [_, _], bsp) =>
                 chrErr (bsp, "syntax_error", "simpagation '\\' cannot be used with propagation '==>'")
             | _ =>
                 let
                   val keptHeads =
                     List.map (fn h => parseHeadConstraint (declared, true, h)) (splitComma lhs)
                 in
                   (Propagation, keptHeads, rhs)
                 end)
        | _ =>
            chrErr (sp, "syntax_error", "malformed CHR rule")
      val (guardOpt, bodyTerm) =
        case rhs of
          A.Compound ("|", [g, b], _) => (SOME g, b)
        | _ => (NONE, rhs)
      val (heads', pragmas) = applyPragmas (heads, rawPragmas, sp)
    in
      {id = ruleId,
       ruleName = nameOpt,
       kind = kind,
       heads = heads',
       guard = guardOpt,
       body = bodyTerm,
       pragmas = pragmas,
       span = sp}
    end

  (* Helpers for AST construction *)
  fun mkCall (name, args, sp) =
    if List.null args then A.Atom (name, sp)
    else A.Compound (name, args, sp)

  fun mkConjList ([], sp) = A.Atom ("true", sp)
    | mkConjList ([g], _) = g
    | mkConjList (g :: gs, sp) = A.Compound (",", [g, mkConjList (gs, sp)], sp)

  fun mkKeyTerm (name, arity, sp) =
    A.Compound ("/", [A.Atom (name, sp), A.Int (IntInf.fromInt arity, sp)], sp)

  fun mkIfThenElse (cond, thn, els, sp) =
    A.Compound (";", [A.Compound ("->", [cond, thn], sp), els], sp)

  fun occPredName (name, arity, occIdx) =
    "$chr_occ$" ^ name ^ "$" ^ Int.toString arity ^ "$" ^ Int.toString occIdx

  fun storePredName (name, arity) =
    "$chr_store$" ^ name ^ "$" ^ Int.toString arity

  fun joinPredName (name, arity, occIdx, partnerStep) =
    "$chr_join$" ^ name ^ "$" ^ Int.toString arity ^ "$" ^ Int.toString occIdx
    ^ "$" ^ Int.toString partnerStep

  (* One-way head pattern matching (never binds caller variables!).
     `seen` tracks rule variables already bound by earlier head positions. *)
  fun compileMatchPattern (fresh, argVar : A.term, pat : A.term, seen : string list, sp : S.span)
      : A.term list * string list =
    case pat of
      A.Anon _ => ([], seen)
    | A.Var (v, psp) =>
        if List.exists (fn s => s = v) seen then
          ([A.Compound ("==", [argVar, A.Var (v, psp)], sp)], seen)
        else
          ([A.Compound ("=", [A.Var (v, psp), argVar], sp)], seen @ [v])
    | A.Atom _ =>
        ([A.Compound ("==", [argVar, pat], sp)], seen)
    | A.Int _ =>
        ([A.Compound ("==", [argVar, pat], sp)], seen)
    | A.Float _ =>
        ([A.Compound ("==", [argVar, pat], sp)], seen)
    | A.Rat _ =>
        ([A.Compound ("==", [argVar, pat], sp)], seen)
    | A.String _ =>
        ([A.Compound ("==", [argVar, pat], sp)], seen)
    | A.Compound (f, subPats, psp) =>
        let
          val subVars = List.map (fn _ => fresh ("_M", psp)) subPats
          val nonvarGoal = A.Compound ("nonvar", [argVar], sp)
          val structGoal = A.Compound ("=", [argVar, A.Compound (f, subVars, psp)], sp)
          fun step ([], [], s, acc) = (List.rev acc, s)
            | step (sv :: svs, spPat :: spPats, s, acc) =
                let val (gs, s') = compileMatchPattern (fresh, sv, spPat, s, sp) in
                  step (svs, spPats, s', List.revAppend (gs, acc))
                end
            | step _ = ([], seen)
          val (subGoals, seen') = step (subVars, subPats, seen, [])
        in
          (nonvarGoal :: structGoal :: subGoals, seen')
        end
    | A.Dict (tagPat, kvPats, psp) =>
        let
          val tagVar = fresh ("_MD", psp)
          val nonvarGoal = A.Compound ("nonvar", [argVar], sp)
          val kvVars = List.map (fn (k, _) => (k, fresh ("_MV", psp))) kvPats
          val dictGoal = A.Compound ("=", [argVar, A.Dict (tagVar, kvVars, psp)], sp)
          val (tagGoals, seen1) = compileMatchPattern (fresh, tagVar, tagPat, seen, sp)
          fun step ([], [], s, acc) = (List.rev acc, s)
            | step ((_, vv) :: vvs, (_, vp) :: vps, s, acc) =
                let val (gs, s') = compileMatchPattern (fresh, vv, vp, s, sp) in
                  step (vvs, vps, s', List.revAppend (gs, acc))
                end
            | step _ = ([], seen1)
          val (kvGoals, seen2) = step (kvVars, kvPats, seen1, [])
        in
          (nonvarGoal :: dictGoal :: tagGoals @ kvGoals, seen2)
        end

  fun compileMatchArgs (fresh, argVars, pats, seen, sp) =
    let
      fun go ([], [], s, acc) = (List.rev acc, s)
        | go (av :: avs, p :: ps, s, acc) =
            let val (gs, s') = compileMatchPattern (fresh, av, p, s, sp) in
              go (avs, ps, s', List.revAppend (gs, acc))
            end
        | go _ = (List.rev [], seen)
    in
      go (argVars, pats, seen, [])
    end

  (* Build an indexed lookup template for partner `h`: keep ground terms and
     variables already bound in `seen`, replacing unseen variables with `_`. *)
  fun buildLookupTemplate (seen : string list, h : rule_head) : A.term =
    let
      fun subst term =
        case term of
          A.Var (v, sp) =>
            if List.exists (fn s => s = v) seen then term
            else A.Anon sp
        | A.Compound (f, args, sp) => A.Compound (f, List.map subst args, sp)
        | A.Dict (tag, kvs, sp) =>
            A.Dict (subst tag, List.map (fn (k, v) => (k, subst v)) kvs, sp)
        | _ => term
    in
      mkCall (#name h, List.map subst (#args h), #span h)
    end

  fun compileGuardGoals (opts : options, guardOpt : A.term option, allHeadVars : string list, sp : S.span)
      : A.term list =
    case guardOpt of
      NONE => []
    | SOME (A.Atom ("true", _)) => []
    | SOME g =>
        if #checkGuardBindings opts then
          let
            val varsList = A.mkList (List.map (fn v => A.Var (v, sp)) allHeadVars, sp)
          in
            [A.Compound ("$chr_guard", [varsList, g], sp)]
          end
        else
          [g]

  fun mkKillActiveGoal (storedAtOcc : bool, activeIdVar : A.term, sp : S.span) : A.term =
    if storedAtOcc then
      A.Compound ("$chr_store_kill", [activeIdVar], sp)
    else
      mkIfThenElse
        (A.Compound ("==", [activeIdVar, A.Atom ("$chr_none", sp)], sp),
         A.Atom ("true", sp),
         A.Compound ("$chr_store_kill", [activeIdVar], sp),
         sp)

  type occurrence = {
    rule : chr_rule,
    actIdx : int,       (* 0-based index of active head in `rule.heads` *)
    actHead : rule_head
  }

  (* Collect occurrences for constraint `(cName, cArity)` in exact omega_r order:
     rules in textual order, and within each rule right-to-left over non-passive heads. *)
  fun collectOccurrences (rules : chr_rule list, cName : string, cArity : int) : occurrence list =
    let
      fun forRule (r : chr_rule) =
        let
          val indexed =
            let
              fun idx (_, []) = []
                | idx (i, h :: hs) = (i, h) :: idx (i + 1, hs)
            in
              idx (0, #heads r)
            end
          val reversed = List.rev indexed
          fun keep (i, h : rule_head) =
            if not (#passive h) andalso #name h = cName andalso #arity h = cArity then
              SOME {rule = r, actIdx = i, actHead = h}
            else
              NONE
        in
          List.mapPartial keep reversed
        end
    in
      List.concat (List.map forRule rules)
    end

  fun collectRuleVars (r : chr_rule) : str_set =
    let
      val s0 =
        List.foldl (fn (h : rule_head, acc) => List.foldl collectVars acc (#args h)) SEmpty (#heads r)
      val s1 =
        case #guard r of
          NONE => s0
        | SOME g => collectVars (g, s0)
    in
      collectVars (#body r, s1)
    end

  fun ruleIdTerm (r : chr_rule) : A.term =
    let val sp = #span r in
      case #ruleName r of
        NONE => A.Int (IntInf.fromInt (#id r), sp)
      | SOME nm =>
          A.Compound ("$chr_rule", [A.Atom (nm, sp), A.Int (IntInf.fromInt (#id r), sp)], sp)
    end

  fun compileOccurrence
      (opts : options,
       cName : string,
       cArity : int,
       occIdx : int,
       occ : occurrence,
       nextTargetName : string,
       storedAtOcc : bool) : A.program_item list =
    let
      val r = #rule occ
      val sp = #span r
      val actIdx = #actIdx occ
      val actHead = #actHead occ
      val used = collectRuleVars r
      val fresh = makeFreshGen used
      val activeArgVars =
        List.tabulate (cArity, fn i => fresh ("_A" ^ Int.toString (i + 1) ^ "_", sp))
      val activeIdVar = fresh ("_ActiveId_", sp)
      val thisOccName = occPredName (cName, cArity, occIdx)

      val indexedHeads =
        let
          fun idx (_, []) = []
            | idx (i, h :: hs) = (i, h) :: idx (i + 1, hs)
        in
          idx (0, #heads r)
        end

      val partners : (int * rule_head) list =
        List.filter (fn (i, _) => i <> actIdx) indexedHeads

      val needsHistory =
        #kind r = Propagation
        andalso not (List.exists (fn A.Atom ("no_history", _) => true | _ => false) (#pragmas r))

      val fallbackClause =
        A.Clause (
          A.Compound (":-", [
            mkCall (thisOccName, activeArgVars @ [activeIdVar], sp),
            mkCall (nextTargetName, activeArgVars @ [activeIdVar], sp)
          ], sp),
          sp
        )
    in
      if List.null partners then
        (* Single-headed occurrence *)
        let
          val (matchGoals, seenVars) =
            compileMatchArgs (fresh, activeArgVars, #args actHead, [], sp)
          val guardGoals = compileGuardGoals (opts, #guard r, seenVars, sp)
          val histGoals =
            if needsHistory then
              [A.Compound ("$chr_history_check_add",
                           [ruleIdTerm r, A.mkList ([activeIdVar], sp)], sp)]
            else
              []
          val removeGoals =
            if #kept actHead then []
            else [mkKillActiveGoal (storedAtOcc, activeIdVar, sp)]
          val bodyGoals =
            case #body r of
              A.Atom ("true", _) => []
            | b => [b]
          val contGoals =
            if #kept actHead then
              [mkIfThenElse
                 (A.Compound ("$chr_store_alive", [activeIdVar], sp),
                  mkCall (nextTargetName, activeArgVars @ [activeIdVar], sp),
                  A.Atom ("true", sp),
                  sp)]
            else
              []
          val allBody =
            matchGoals @ guardGoals @ histGoals
            @ [A.Atom ("!", sp)]
            @ removeGoals @ bodyGoals @ contGoals
          val fireClause =
            A.Clause (
              A.Compound (":-", [
                mkCall (thisOccName, activeArgVars @ [activeIdVar], sp),
                mkConjList (allBody, sp)
              ], sp),
              sp
            )
        in
          [fireClause, fallbackClause]
        end
      else
        (* Multi-headed occurrence with nested partner join loops *)
        let
          val (actMatchGoals, vars0) =
            compileMatchArgs (fresh, activeArgVars, #args actHead, [], sp)
          val (_, firstPartnerHead) = List.hd partners
          val firstPartnersVar = fresh ("_Ps1_", sp)
          val firstStatusVar = fresh ("_Status_", sp)
          val firstTmpl = buildLookupTemplate (vars0, firstPartnerHead)
          val firstJoinName = joinPredName (cName, cArity, occIdx, 1)
          val vars0Terms = List.map (fn v => A.Var (v, sp)) vars0

          val entryClause =
            A.Clause (
              A.Compound (":-", [
                mkCall (thisOccName, activeArgVars @ [activeIdVar], sp),
                mkConjList (
                  actMatchGoals
                  @ [A.Atom ("!", sp),
                     A.Compound ("$chr_store_lookup",
                                 [mkKeyTerm (#name firstPartnerHead, #arity firstPartnerHead, sp),
                                  firstTmpl,
                                  firstPartnersVar], sp),
                     mkCall (firstJoinName,
                             [firstPartnersVar] @ activeArgVars @ [activeIdVar]
                             @ vars0Terms @ [firstStatusVar], sp),
                     mkIfThenElse
                       (A.Compound ("==", [firstStatusVar, A.Atom ("stop", sp)], sp),
                        A.Atom ("true", sp),
                        mkCall (nextTargetName, activeArgVars @ [activeIdVar], sp),
                        sp)],
                  sp)
              ], sp),
              sp
            )

          fun buildOuterAliveCheck (outerPartners : (int * rule_head * A.term) list,
                                    onAllAlive : A.term,
                                    statusVar : A.term) : A.term =
            if not (#kept actHead) then
              A.Compound ("=", [statusVar, A.Atom ("stop", sp)], sp)
            else
              let
                fun checkPartners [] = onAllAlive
                  | checkPartners ((_, ph, pidVar) :: rest) =
                      if not (#kept ph) then
                        (* This outer partner was removed when the rule fired; unwind to its loop. *)
                        A.Compound ("=", [statusVar, A.Atom ("continue", sp)], sp)
                      else
                        mkIfThenElse
                          (A.Compound ("$chr_store_alive", [pidVar], sp),
                           checkPartners rest,
                           A.Compound ("=", [statusVar, A.Atom ("continue", sp)], sp),
                           sp)
              in
                mkIfThenElse
                  (A.Compound ("$chr_store_alive", [activeIdVar], sp),
                   checkPartners outerPartners,
                   A.Compound ("=", [statusVar, A.Atom ("stop", sp)], sp),
                   sp)
              end

          (* Check liveness of already-picked outer partners after a nested join
             step returned `continue` (meaning the active constraint was NOT killed
             by any fired rule, so `not (#kept actHead)` must NOT abort remaining
             partner iterations or drop the active constraint). *)
          fun buildOuterPartnersAliveCheck
              (outerPartners : (int * rule_head * A.term) list,
               onAllAlive : A.term,
               statusVar : A.term) : A.term =
            case outerPartners of
              [] => onAllAlive
            | (_, _, pidVar) :: rest =>
                mkIfThenElse
                  (A.Compound ("$chr_store_alive", [pidVar], sp),
                   buildOuterPartnersAliveCheck (rest, onAllAlive, statusVar),
                   A.Compound ("=", [statusVar, A.Atom ("continue", sp)], sp),
                   sp)

          (* Build canonical head-order ID list for propagation history *)
          fun buildHistoryIdList (pickedPartners : (int * rule_head * A.term) list) : A.term =
            let
              fun lookupId idx =
                if idx = actIdx then activeIdVar
                else
                  case List.find (fn (pi, _, _) => pi = idx) pickedPartners of
                    SOME (_, _, v) => v
                  | NONE => activeIdVar
              val nHeads = List.length (#heads r)
              val ids = List.tabulate (nHeads, lookupId)
            in
              A.mkList (ids, sp)
            end

          fun compileJoinStep
              (stepIdx : int,
               remaining : (int * rule_head) list,
               outerPicked : (int * rule_head * A.term) list,
               seenVars : string list) : A.program_item list =
            case remaining of
              [] => []
            | (pOrigIdx, pHead) :: morePartners =>
                let
                  val jName = joinPredName (cName, cArity, occIdx, stepIdx)
                  val outerIdVars = List.map #3 outerPicked
                  val seenTerms = List.map (fn v => A.Var (v, sp)) seenVars
                  val fixedArgs = activeArgVars @ [activeIdVar] @ outerIdVars @ seenTerms
                  val statusVar = fresh ("_St_", sp)
                  val restVar = fresh ("_Rest_", sp)
                  val pIdVar = fresh ("_PId_", sp)
                  val pTermVar = fresh ("_PTerm_", sp)

                  val baseClause =
                    A.Clause (
                      A.Compound (":-", [
                        mkCall (jName, [A.mkNil sp] @ fixedArgs @ [statusVar], sp),
                        A.Compound ("=", [statusVar, A.Atom ("continue", sp)], sp)
                      ], sp),
                      sp
                    )

                  val skipClause =
                    A.Clause (
                      A.Compound (":-", [
                        mkCall (jName, [A.mkCons (A.Anon sp, restVar, sp)] @ fixedArgs @ [statusVar], sp),
                        mkCall (jName, [restVar] @ fixedArgs @ [statusVar], sp)
                      ], sp),
                      sp
                    )

                  val distinctGoals =
                    A.Compound ("\\==", [pIdVar, activeIdVar], sp)
                    :: List.map (fn oid => A.Compound ("\\==", [pIdVar, oid], sp)) outerIdVars

                  val (pMatchGoals, seenVars') =
                    if #arity pHead = 0 then
                      ([A.Compound ("==", [pTermVar, A.Atom (#name pHead, sp)], sp)], seenVars)
                    else
                      let
                        val pArgVars = List.tabulate (#arity pHead, fn _ => fresh ("_PA_", sp))
                        val unpackGoals =
                          [A.Compound ("nonvar", [pTermVar], sp),
                           A.Compound ("=", [pTermVar, A.Compound (#name pHead, pArgVars, sp)], sp)]
                        val (argGoals, sv') =
                          compileMatchArgs (fresh, pArgVars, #args pHead, seenVars, sp)
                      in
                        (unpackGoals @ argGoals, sv')
                      end

                  val pickedNow = outerPicked @ [(pOrigIdx, pHead, pIdVar)]
                  val entryPat = A.Compound ("chr_entry", [pIdVar, pTermVar], sp)
                  val listPat = A.mkCons (entryPat, restVar, sp)
                in
                  case morePartners of
                    [] =>
                      (* Innermost partner: check guard & history, fire rule! *)
                      let
                        val guardGoals = compileGuardGoals (opts, #guard r, seenVars', sp)
                        val histGoals =
                          if needsHistory then
                            [A.Compound ("$chr_history_check_add",
                                         [ruleIdTerm r, buildHistoryIdList pickedNow], sp)]
                          else
                            []
                        val killPartnerGoals =
                          List.mapPartial
                            (fn (_, ph, pid) =>
                              if #kept ph then NONE
                              else SOME (A.Compound ("$chr_store_kill", [pid], sp)))
                            pickedNow
                        val killActiveGoals =
                          if #kept actHead then []
                          else [mkKillActiveGoal (storedAtOcc, activeIdVar, sp)]
                        val bodyGoals =
                          case #body r of
                            A.Atom ("true", _) => []
                          | b => [b]
                        val contGoal =
                          buildOuterAliveCheck
                            (outerPicked,
                             mkCall (jName, [restVar] @ fixedArgs @ [statusVar], sp),
                             statusVar)
                        val stepBody =
                          [A.Compound ("$chr_store_alive", [pIdVar], sp)]
                          @ distinctGoals
                          @ pMatchGoals
                          @ guardGoals
                          @ histGoals
                          @ [A.Atom ("!", sp)]
                          @ killPartnerGoals
                          @ killActiveGoals
                          @ bodyGoals
                          @ [contGoal]
                        val matchClause =
                          A.Clause (
                            A.Compound (":-", [
                              mkCall (jName, [listPat] @ fixedArgs @ [statusVar], sp),
                              mkConjList (stepBody, sp)
                            ], sp),
                            sp
                          )
                      in
                        [baseClause, matchClause, skipClause]
                      end
                  | (_, nextPHead) :: _ =>
                      (* Intermediate partner: look up next partner and recurse *)
                      let
                        val nextJoinName = joinPredName (cName, cArity, occIdx, stepIdx + 1)
                        val nextPartnersVar = fresh ("_Ps_", sp)
                        val subStatusVar = fresh ("_SubSt_", sp)
                        val nextTmpl = buildLookupTemplate (seenVars', nextPHead)
                        val nextFixed =
                          activeArgVars @ [activeIdVar]
                          @ (outerIdVars @ [pIdVar])
                          @ List.map (fn v => A.Var (v, sp)) seenVars'
                        val contGoal =
                          mkIfThenElse
                            (A.Compound ("==", [subStatusVar, A.Atom ("stop", sp)], sp),
                             A.Compound ("=", [statusVar, A.Atom ("stop", sp)], sp),
                             buildOuterPartnersAliveCheck
                               (outerPicked,
                                mkCall (jName, [restVar] @ fixedArgs @ [statusVar], sp),
                                statusVar),
                             sp)
                        val stepBody =
                          [A.Compound ("$chr_store_alive", [pIdVar], sp)]
                          @ distinctGoals
                          @ pMatchGoals
                          @ [A.Atom ("!", sp),
                             A.Compound ("$chr_store_lookup",
                                         [mkKeyTerm (#name nextPHead, #arity nextPHead, sp),
                                          nextTmpl,
                                          nextPartnersVar], sp),
                             mkCall (nextJoinName, [nextPartnersVar] @ nextFixed @ [subStatusVar], sp),
                             contGoal]
                        val matchClause =
                          A.Clause (
                            A.Compound (":-", [
                              mkCall (jName, [listPat] @ fixedArgs @ [statusVar], sp),
                              mkConjList (stepBody, sp)
                            ], sp),
                            sp
                          )
                        val nestedClauses =
                          compileJoinStep (stepIdx + 1, morePartners, pickedNow, seenVars')
                      in
                        [baseClause, matchClause, skipClause] @ nestedClauses
                      end
                end

          val joinClauses = compileJoinStep (1, partners, [], vars0)
        in
          [entryClause, fallbackClause] @ joinClauses
        end
    end

  fun compileConstraint (opts : options, decl : constraint_decl, rules : chr_rule list)
      : A.program_item list =
    let
      val cName = #name decl
      val cArity = #arity decl
      val sp = #span decl
      val occs = collectOccurrences (rules, cName, cArity)
      val numOccs = List.length occs
      val argVars = List.tabulate (cArity, fn i => A.Var ("_X" ^ Int.toString (i + 1), sp))
      val termExpr = mkCall (cName, argVars, sp)
      val keyExpr = mkKeyTerm (cName, cArity, sp)
      val idVar = A.Var ("_Id", sp)
      val idInVar = A.Var ("_IdIn", sp)
      val idOutVar = A.Var ("_IdOut", sp)
      val storeStepName = storePredName (cName, cArity)

      (* Find 1-based index of first kept occurrence (where late storage must happen). *)
      val firstKeptIdx : int option =
        let
          fun find (_, []) = NONE
            | find (i, (occ : occurrence) :: rest) =
                if #kept (#actHead occ) then SOME i
                else find (i + 1, rest)
        in
          find (1, occs)
        end

      val useLate = #lateStorage opts

      val storeTransitionClauses : A.program_item list =
        if not useLate then []
        else
          case firstKeptIdx of
            SOME k =>
              let
                val nextOcc = occPredName (cName, cArity, k)
                val body =
                  mkConjList (
                    [mkIfThenElse
                       (A.Compound ("==", [idInVar, A.Atom ("$chr_none", sp)], sp),
                        mkConjList ([
                          A.Compound ("$chr_store_add", [keyExpr, termExpr, idOutVar], sp),
                          A.Compound ("$chr_attach_vars", [termExpr, idOutVar], sp)
                        ], sp),
                        A.Compound ("=", [idOutVar, idInVar], sp),
                        sp),
                     mkCall (nextOcc, argVars @ [idOutVar], sp)],
                    sp)
              in
                [A.Clause (
                   A.Compound (":-", [mkCall (storeStepName, argVars @ [idInVar], sp), body], sp),
                   sp)]
              end
          | NONE => []

      val finalOccName = occPredName (cName, cArity, numOccs + 1)

      val finalClauses : A.program_item list =
        if numOccs = 0 then
          []
        else if useLate andalso not (Option.isSome firstKeptIdx) then
          (* All occurrences were removed; store constraint here if still unstored. *)
          let
            val body =
              mkIfThenElse
                (A.Compound ("==", [idInVar, A.Atom ("$chr_none", sp)], sp),
                 mkConjList ([
                   A.Compound ("$chr_store_add", [keyExpr, termExpr, idOutVar], sp),
                   A.Compound ("$chr_attach_vars", [termExpr, idOutVar], sp)
                 ], sp),
                 A.Atom ("true", sp),
                 sp)
          in
            [A.Clause (
               A.Compound (":-", [mkCall (finalOccName, argVars @ [idInVar], sp), body], sp),
               sp)]
          end
        else
          [A.Clause (mkCall (finalOccName, argVars @ [A.Anon sp], sp), sp)]

      (* User-facing entry point `c(X1, ..., Xn)` *)
      val entryClause : A.program_item =
        if numOccs = 0 then
          A.Clause (
            A.Compound (":-", [
              termExpr,
              mkConjList ([
                A.Compound ("$chr_store_add", [keyExpr, termExpr, idVar], sp),
                A.Compound ("$chr_attach_vars", [termExpr, idVar], sp)
              ], sp)
            ], sp),
            sp)
        else if not useLate then
          A.Clause (
            A.Compound (":-", [
              termExpr,
              mkConjList ([
                A.Compound ("$chr_store_add", [keyExpr, termExpr, idVar], sp),
                A.Compound ("$chr_attach_vars", [termExpr, idVar], sp),
                mkCall (occPredName (cName, cArity, 1), argVars @ [idVar], sp)
              ], sp)
            ], sp),
            sp)
        else
          let
            val entryTarget =
              case firstKeptIdx of
                SOME 1 => storeStepName
              | _ => occPredName (cName, cArity, 1)
          in
            A.Clause (
              A.Compound (":-", [
                termExpr,
                mkCall (entryTarget, argVars @ [A.Atom ("$chr_none", sp)], sp)
              ], sp),
              sp)
          end

      (* Wakeup activation clause `'$chr_activate'('c'/n, c(X1..Xn), Id)` *)
      val activateClause : A.program_item =
        let
          val firstTarget =
            if numOccs = 0 then A.Atom ("true", sp)
            else mkCall (occPredName (cName, cArity, 1), argVars @ [idVar], sp)
        in
          A.Clause (
            A.Compound (":-", [
              A.Compound ("$chr_activate", [keyExpr, termExpr, idVar], sp),
              mkConjList ([
                A.Compound ("$chr_store_alive", [idVar], sp),
                firstTarget
              ], sp)
            ], sp),
            sp)
        end

      fun compileAllOccs (_, []) = []
        | compileAllOccs (i, occ :: rest) =
            let
              val storedAtOcc =
                if not useLate then true
                else
                  case firstKeptIdx of
                    SOME k => i >= k
                  | NONE => false
              val nextTarget =
                if i = numOccs then finalOccName
                else
                  case (useLate, firstKeptIdx) of
                    (true, SOME k) =>
                      if i + 1 = k then storeStepName
                      else occPredName (cName, cArity, i + 1)
                  | _ => occPredName (cName, cArity, i + 1)
              val clauses =
                compileOccurrence (opts, cName, cArity, i, occ, nextTarget, storedAtOcc)
            in
              clauses @ compileAllOccs (i + 1, rest)
            end

      val occClauses = compileAllOccs (1, occs)
    in
      [entryClause, activateClause] @ storeTransitionClauses @ occClauses @ finalClauses
    end

  fun emitIntrospectionAndWakeup (decls : constraint_decl list) : A.program_item list =
    case decls of
      [] => []
    | first :: _ =>
        let
          val sp = #span first
          val idVar = A.Var ("_Id", sp)
          val keyVar = A.Var ("_Key", sp)
          val termVar = A.Var ("_Term", sp)
          val cVar = A.Var ("_C", sp)
          val entriesVar = A.Var ("_Entries", sp)
          val modVar = A.Var ("_Mod", sp)

          val wakeupClause =
            A.Clause (
              A.Compound (":-", [
                A.Compound ("chr_wakeup", [idVar], sp),
                mkConjList ([
                  A.Compound ("$chr_store_get", [idVar, keyVar, termVar], sp),
                  A.Compound ("$chr_activate", [keyVar, termVar, idVar], sp)
                ], sp)
              ], sp),
              sp)

          val findClauses =
            List.map
              (fn (d : constraint_decl) =>
                let
                  val dsp = #span d
                  val key = mkKeyTerm (#name d, #arity d, dsp)
                in
                  A.Clause (
                    A.Compound (":-", [
                      A.Compound ("find_chr_constraint", [cVar], dsp),
                      mkConjList ([
                        A.Compound ("$chr_store_lookup", [key, cVar, entriesVar], dsp),
                        A.Compound ("$chr_member_alive", [entriesVar, cVar], dsp)
                      ], dsp)
                    ], dsp),
                    dsp)
                end)
              decls

          val keyList =
            A.mkList
              (List.map (fn (d : constraint_decl) => mkKeyTerm (#name d, #arity d, #span d)) decls,
               sp)

          val showStoreClause =
            A.Clause (
              A.Compound (":-", [
                A.Compound ("chr_show_store", [modVar], sp),
                A.Compound ("$chr_show_store_keys", [modVar, keyList], sp)
              ], sp),
              sp)
        in
          [wakeupClause] @ findClauses @ [showStoreClause]
        end

  fun dedupDecls (decls : constraint_decl list) : constraint_decl list =
    let
      fun go ([], acc) = List.rev acc
        | go ((d : constraint_decl) :: rest, acc) =
            if List.exists (fn (x : constraint_decl) => #name x = #name d andalso #arity x = #arity d) acc then
              go (rest, acc)
            else
              go (rest, d :: acc)
    in
      go (decls, [])
    end

  fun compileItemsWith (initOpts : options, items : A.program_item list) : result =
    let
      (* Pass 1: collect chr_constraint, chr_type, chr_option directives and raw CHR rules. *)
      fun collect ([], opts, declsRev, typesRev, rawRulesRev, plainRev) =
            (opts, dedupDecls (List.rev declsRev), List.rev typesRev,
             List.rev rawRulesRev, List.rev plainRev)
        | collect (item :: rest, opts, declsRev, typesRev, rawRulesRev, plainRev) =
            case item of
              A.Directive (A.Compound ("chr_constraint", [arg], _), _) =>
                let
                  val parsed = List.map parseConstraintDecl (splitCommaOrList arg)
                in
                  collect (rest, opts, List.revAppend (parsed, declsRev), typesRev, rawRulesRev, plainRev)
                end
            | A.Directive (A.Compound ("chr_type", [arg], _), _) =>
                collect (rest, opts, declsRev, arg :: typesRev, rawRulesRev, plainRev)
            | A.Directive (A.Compound ("chr_option", [optTerm, valTerm], sp), _) =>
                let val opts' = applyChrOption (opts, optTerm, valTerm, sp) in
                  collect (rest, opts', declsRev, typesRev, rawRulesRev, plainRev)
                end
            | A.Clause (term, sp) =>
                if isChrRule term then
                  collect (rest, opts, declsRev, typesRev, (term, sp) :: rawRulesRev, plainRev)
                else
                  collect (rest, opts, declsRev, typesRev, rawRulesRev, item :: plainRev)
            | _ =>
                collect (rest, opts, declsRev, typesRev, rawRulesRev, item :: plainRev)

      val (finalOpts, decls, types, rawRules, plainItems) =
        collect (items, initOpts, [], [], [], [])

      fun parseRules (_, []) = []
        | parseRules (i, (term, sp) :: rest) =
            parseChrRule (i, decls, term, sp) :: parseRules (i + 1, rest)

      val rules = parseRules (1, rawRules)
      val compiledClauses =
        if List.null decls andalso List.null rules then
          []
        else
          List.concat (List.map (fn d => compileConstraint (finalOpts, d, rules)) decls)
          @ emitIntrospectionAndWakeup decls
    in
      {items = plainItems @ compiledClauses,
       constraints = decls,
       rules = rules,
       types = types,
       options = finalOpts}
    end

  fun compileItems items = compileItemsWith (defaultOptions, items)
end
