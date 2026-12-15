(* Implements: HS_MATCH *)
structure HsMatch :> HS_MATCH =
struct
  structure A = HsAst
  structure C = HsDsCore
  structure V = HsDsEnv
  structure E = HsEvidence

  datatype order = Report | Sestoft

  val order = ref Report

  type occurrence = Core.atom * Core.ty

  type viewer = V.env * A.exp -> C.texp

  val viewExp : viewer ref = ref (fn _ => raise Fail "HsMatch: no desugarer of a view's expression")

  (* ---- Selectors (the roadmap's D17, C: Wadler's rule) ---- *)

  (* a pattern binding and a lazy pattern of two variables or more take the
     tuple form: the tuple of the variables' components bound once, and
     each variable its selector, which the collector reduces once the
     tuple is evaluated (Wadler 1987); one of fewer, rule (d) *)
  fun tupleForm n = n >= 2

  (* a tuple of variables alone, `(x, y)`: its value is the tuple of the
     components already, which the selectors take apart with no match *)
  fun plainTuple (A.P (_, A.PTuple ps)) = List.all (fn A.P (_, A.PVar _) => true | _ => false) ps
    | plainTuple (A.P (_, A.PParen p)) = plainTuple p
    | plainTuple (A.P (_, A.PSig (p, _))) = plainTuple p
    | plainTuple _ = false

  (* the selector of the i-th of the variables `vs` (Core names and types)
     from `t`, the tuple of their components: its i-th field *)
  fun selector (t : string, tupleTy : Core.ty, vs : (string * Core.ty) list, i : int) : C.texp =
    C.caseCon (Core.Var t, tupleTy, [(HsTypes.tupleCon (length vs), fn fields => C.var (List.nth (fields, i)))], NONE)

  (* each selector `x` (of type `xt`) of field `i` of the value `a` of type
     `t` marked one for the collector (sel_mark, thunk_selector), after the
     selectors are made and before what they scope over *)
  fun markFields (a : Core.atom, t : Core.ty, fs : (int * string * Core.ty) list, (body, bt) : C.texp) : C.texp =
    if null fs then (body, bt)
    else
      let
        val w = C.fresh "w"
        fun mark ((i, x, xt), b) =
          Core.Case (Core.Prim ("sel_mark", [xt, t], [Core.Var x, a, Core.Lit (Core.LInt (IntInf.fromInt i)), Core.Var w]),
                     "_", [Core.AltDefault b])
      in
        (Core.Case (Core.Prim ("real_world", [], []), w, [Core.AltDefault (List.foldr mark body fs)]), bt)
      end

  (* the same, for the selectors `body` names: one nothing names Mid drops,
     unless a mark names it *)
  fun markNamed (a, t, fs, body as (e, _)) = markFields (a, t, List.filter (fn (_, x, _) => C.mentions (x, e)) fs, body)

  (* each selector of the tuple t marked one for the collector: field i of
     t the i-th of `vs` *)
  fun marks (t, tupleTy, vs, body) =
    markNamed (Core.Var t, tupleTy, ListPair.map (fn (i, (x, xt)) => (i, x, xt)) (List.tabulate (length vs, fn i => i), vs), body)

  type clause = A.pat list * (V.env * C.texp -> C.texp)

  fun nameText (A.Name (_, {name, ...})) = name
  fun nameSpan (A.Name ({span, ...}, _)) = span

  fun conPat (c, ps) = A.P (A.noAnn, A.PCon (c, ps))
  fun builtinName n = A.Name (A.noAnn, {qual = "", name = n})

  (* a list pattern as the constructors it abbreviates *)
  fun listPat ps =
    List.foldr (fn (p, rest) => conPat (builtinName ":", [p, rest])) (conPat (builtinName "[]", [])) ps

  fun charPat c = A.P (A.noAnn, A.PLit (A.Lit (A.noAnn, A.LChar (c, ""))))

  fun variables (A.P (_, x)) =
    case x of
      A.PVar v => [v]
    | A.PCon (_, ps) => List.concat (List.map variables ps)
    | A.PRec (_, fs) => List.concat (List.map (fn (_, p) => variables p) fs)
    | A.PTuple ps => List.concat (List.map variables ps)
    | A.PList ps => List.concat (List.map variables ps)
    | A.PParen p => variables p
    | A.PSig (p, _) => variables p
    | A.PAs (v, p) => v :: variables p
    | A.PLazy p => variables p
    | A.PBang p => variables p
    | A.PView (_, p) => variables p
    | A.PNPlusK (v, _) => [v]
    | A.PSeq items => List.concat (List.map (fn A.PA p => variables p | _ => []) items)
    | A.PJux ps => List.concat (List.map variables ps)
    | _ => []

  fun lazy (A.P (_, x)) =
    case x of
      A.PVar _ => true
    | A.PWild => true
    | A.PLazy _ => true
    | A.PParen p => lazy p
    | A.PSig (p, _) => lazy p
    | A.PAs (_, p) => lazy p
    | _ => false

  (* a constructor's fields, as a case binds them, matched *)
  fun occurrences fields = List.map (fn (x, t) => (Core.Var x, t)) fields

  (* ---- One variable, a field of a value (D17's C for one variable) ---- *)

  (* whether the constructor of key k is the one constructor of a data type *)
  fun onlyConstructor k =
    case C.conInfo (V.conName k) of
      SOME {tycon, ...} => (case C.tycon tycon of SOME (_, C.DataS [_]) => true | _ => false)
    | NONE => false

  (* the field a pattern of one variable takes it from: a tuple or a
     constructor of a data type of one constructor, each of whose patterns
     is `_` but one, the variable (each maybe in parentheses or lazy, which
     changes nothing of a variable or `_`); SOME (the constructor's name in
     Core, the field's index) *)
  fun oneField (A.P (_, x)) =
    let
      fun leaf (A.P (_, y)) =
        case y of
          A.PVar _ => SOME true
        | A.PWild => SOME false
        | A.PParen p => leaf p
        | A.PSig (p, _) => leaf p
        | A.PLazy p => leaf p
        | _ => NONE
      (* the index of the one variable of ps, every other `_` *)
      fun at ps =
        let
          val leaves = List.map leaf ps
          val vars = List.filter (fn (_, l) => l = SOME true) (ListPair.zip (List.tabulate (length ps, fn i => i), leaves))
        in
          if List.all isSome leaves then (case vars of [(i, _)] => SOME i | _ => NONE) else NONE
        end
      fun constructor (c, ps) =
        let val k = V.valueKey c
        in if onlyConstructor k then Option.map (fn i => (V.conName k, i)) (at ps) else NONE end
    in
      case x of
        A.PParen p => oneField p
      | A.PSig (p, _) => oneField p
      | A.PTuple ps => Option.map (fn i => (HsTypes.tupleCon (length ps), i)) (at ps)
      | A.PCon (c, ps) => constructor (c, ps)
      | A.PSeq [A.PA l, A.PO (A.ConOp c), A.PA r] => constructor (c, [l, r])
      | _ => NONE
    end

  (* the selector of field i of the value `a`, of type `t`, made by the
     constructor k: a case of that one constructor *)
  fun field (a : Core.atom, t : Core.ty, k : string, i : int) : C.texp =
    C.caseCon (a, t, [(k, fn fields => C.var (List.nth (fields, i)))], NONE)

  (* the type of a pattern's variable, by its binder's record *)
  fun varType (env, v) =
    case V.bindOf (nameSpan v) of
      SOME (HsEvidence.Mono t) => V.ty env t
    | SOME (HsEvidence.Binding {scheme, ...}) => #1 (V.scheme env scheme)
    | _ => raise Fail ("HsMatch: no record of the binder " ^ nameText v)

  (* whether the constructor of key k is a newtype's *)
  fun newtypeOf k =
    case C.conInfo (V.conName k) of
      SOME {tycon, ...} => (case C.tycon tycon of SOME (_, C.NewS _) => true | _ => false)
    | NONE => false

  (* whether matching a pattern forces the value it matches, so that a bang
     on it (BangPatterns' `!p`) adds nothing: a data type's constructor,
     which a case tests, or another bang *)
  fun forces (A.P (_, x)) =
    case x of
      A.PParen p => forces p
    | A.PSig (p, _) => forces p
    | A.PAs (_, p) => forces p
    | A.PBang _ => true
    | A.PTuple _ => true
    | A.PList _ => true
    | A.PSeq [A.PA _, A.PO (A.ConOp c), A.PA _] => not (newtypeOf (V.valueKey c))
    | A.PCon (c, _) => not (newtypeOf (V.valueKey c))
    | A.PRec (c, _) => not (newtypeOf (V.valueKey c))
    | _ => false

  (* the value `a` evaluated before `body` (BangPatterns' `!p`), where it
     is a variable not known evaluated *)
  fun evaluated ((a, t) : occurrence, (body, bt) : C.texp) : C.texp =
    case (a, t) of
      (Core.Var _, Core.TEval _) => (body, bt)
    | (Core.Var _, _) => (Core.Case (Core.Atom a, "_", [Core.AltDefault body]), C.lazyTy bt)
    | _ => (body, bt)

  (* ---- The Report's order ---- *)

  (* a pattern on a value of a polytype that takes it apart (RankNTypes,
     the haskell2010 roadmap's M26): matched against the instance the
     checker made of it, "patinst" at the pattern *)
  fun instanceAt span = List.filter (fn E.Use _ => true | _ => false) (V.records ("patinst", span))

  fun pattern (env, occ as (a, t), p as A.P ({span, ...}, x), success, failure) : C.texp =
    case instanceAt span of
      [] => pattern0 (env, occ, p, success, failure)
    | uses =>
        C.atom (List.foldl (fn (E.Use {tys, dicts}, f) => V.instantiate env (f, tys, dicts) | (_, f) => f) (Core.Atom a, t) uses,
                fn occ' => pattern0 (env, occ', p, success, failure))

  and pattern0 (env, occ as (a, t), p as A.P ({span, ...}, x), success, failure) : C.texp =
    case x of
      A.PVar v => success (V.bind (env, nameText v, a, t))
    | A.PWild => success env
    | A.PParen q => pattern (env, occ, q, success, failure)
    | A.PSig (q, _) => pattern (env, occ, q, success, failure)
    | A.PAs (v, q) => pattern (V.bind (env, nameText v, a, t), occ, q, success, failure)
    | A.PBang q =>
        (* BangPatterns' `!p`: the value evaluated, then matched against p *)
        if forces q then pattern (env, occ, q, success, failure)
        else evaluated (occ, pattern (env, occ, q, success, failure))
    | A.PView (e, q) =>
        (* ViewPatterns' `(e -> p)`: e applied to the value, in the scope of
           what the patterns before it bind, and its result matched *)
        C.atom (C.appAtoms (!viewExp (env, e), [(Core.Atom a, t)]), fn occ' => pattern (env, occ', q, success, failure))
    | A.POr ps =>
        (* OrPatterns' `(p1; ...; pn)`: whether one alternative matches,
           tried in order, each falling to the next; then what follows,
           made once, and no alternative tried again where it falls *)
        let
          val boolTy = Core.TCon "Bool"
          fun matched [] = C.con ("False", [], [])
            | matched (p :: rest) =
                let val f = C.fresh "or"
                in
                  C.let_ (f, boolTy, matched rest,
                          pattern (env, occ, p, fn _ => C.con ("True", [], []), (Core.Atom (Core.Var f), boolTy)))
                end
        in
          C.ifBool (matched ps, success env, failure)
        end
    | A.PLazy q =>
        if lazy q then pattern (env, occ, q, success, failure)
        else if tupleForm (length (variables q)) then
          (* the tuple of the variables' components, made once when one is
             forced, and each variable its selector, marked (D17's C) *)
          let
            val vars = variables q
            val n = length vars
            val vts = List.map (fn v => varType (env, v)) vars
            val tup = HsTypes.tupleCon n
            val tupleTy = Core.apply (Core.TCon tup, vts)
            val t = C.fresh "tup"
            val names = List.map (fn _ => C.fresh "s") vars
            fun found env' v =
              case V.lookup (env', nameText v) of
                SOME (a', t') => (Core.Atom a', t')
              | NONE => raise Fail "HsMatch: a variable of a lazy pattern"
            val m = C.atom (C.fail ("exn_pattern", "irrefutable pattern failed", tupleTy),
                            fn (fa, ft) => pattern (env, occ, q, fn env' => C.con (tup, vts, List.map (found env') vars),
                                                    (Core.Atom fa, ft)))
            val vs = ListPair.zip (names, vts)
            val env' = ListPair.foldl (fn (v, (x, xt), e) => V.bind (e, nameText v, Core.Var x, xt)) env (vars, vs)
            fun selectors tv =
              List.foldr (fn ((y, yt, e), b) => C.let_ (y, yt, e, b))
                         (marks (tv, tupleTy, vs, success env'))
                         (List.tabulate (n, fn i => let val (y, yt) = List.nth (vs, i) in (y, yt, selector (tv, tupleTy, vs, i)) end))
          in
            case (plainTuple q, #1 occ) of
              (true, Core.Var x) => selectors x
            | _ => C.let_ (t, tupleTy, m, selectors t)
          end
        else if (case (oneField q, #1 occ) of (SOME _, Core.Var _) => true | _ => false) then
          (* one variable, a field of a value a variable holds, which may be
             evaluated elsewhere: its selector, marked (D17's C) *)
          let
            val (k, i) = valOf (oneField q)
            val v = hd (variables q)
            val vt = varType (env, v)
            val x = C.fresh "z"
            val ot = C.lazyTy (#2 occ)
          in
            C.let_ (x, vt, field (#1 occ, ot, k, i),
                    markNamed (#1 occ, ot, [(i, x, vt)], success (V.bind (env, nameText v, Core.Var x, vt))))
          end
        else
          (* rule (d): each variable a match of its own, made when forced *)
          let
            fun bindVar (v, k) =
              let
                val vt = varType (env, v)
                val x = C.fresh "z"
                fun found env' =
                  case V.lookup (env', nameText v) of
                    SOME (a', t') => (Core.Atom a', t')
                  | NONE => raise Fail "HsMatch: a variable of a lazy pattern"
                val m = C.atom (C.fail ("exn_pattern", "irrefutable pattern failed", vt),
                                fn (fa, ft) => pattern (env, occ, q, found, (Core.Atom fa, ft)))
              in
                C.let_ (x, vt, m, k (Core.Var x, vt))
              end
            fun go ([], env') = success env'
              | go (v :: rest, env') = bindVar (v, fn (xa, xt) => go (rest, V.bind (env', nameText v, xa, xt)))
          in
            go (variables q, env)
          end
    | A.PTuple ps => pattern (env, occ, conPat (builtinName (HsTypes.tupleCon (length ps)), ps), success, failure)
    | A.PList ps => pattern (env, occ, listPat ps, success, failure)
    | A.PSeq [A.PA l, A.PO (A.ConOp c), A.PA r] => pattern (env, occ, conPat (c, [l, r]), success, failure)
    | A.PCon (c, ps) =>
        let val k = V.valueKey c
        in
          if newtypeOf k then
            (* rules (k), (l): a newtype's pattern forces nothing *)
            case C.unfold t of
              SOME rep => C.atom (C.cast ((Core.Atom a, t), rep),
                                  fn occ' => pattern (env, occ', hd ps, success, failure))
            | NONE => raise Fail ("HsMatch: a newtype's pattern on " ^ CoreText.showTy t)
          else
          case V.records ("conpat", nameSpan c) of
            HsEvidence.Binding {scheme = {vars = ts, ctx, ...}, params = ds} :: _ =>
              (* M25: an existential constructor: its hidden types bound by the
                 checker's names for them, its context's dictionaries by the
                 pattern's parameters, then its fields *)
              C.caseConEx (a, t, [(V.conName k, ts, fn fields =>
                                    let
                                      val env' = V.bindTypes (env, List.map (fn x => (x, Core.Star)) ts)
                                      val (dfs, vfs) = (List.take (fields, length ds), List.drop (fields, length ds))
                                      val env'' = ListPair.foldl (fn (d, (f, ft), e) => V.bind (e, d, Core.Var f, ft)) env' (ds, dfs)
                                    in
                                      patterns (env'', occurrences vfs, ps, success, failure)
                                    end)], SOME failure)
          | _ =>
            (* rule (g): the constructor tested, its fields left to right *)
            C.caseCon (a, t, [(V.conName k, fn fields => patterns (env, occurrences fields, ps, success, failure))], SOME failure)
        end
    | A.PRec (c, fs) =>
        let
          val k = V.valueKey c
          val names = V.fieldsOf k
          fun index f =
            let
              val fk = V.valueKey f
              fun go (i, n :: rest) = if n = fk then i else go (i + 1, rest)
                | go (_, []) = raise Fail ("HsMatch: no field " ^ nameText f ^ " of " ^ nameText c)
            in
              go (0, names)
            end
          (* rules (m), (n), (o): the fields in the pattern's order *)
          fun matchFields (env, fields) =
            patterns (env, List.map (fn (f, _) => List.nth (occurrences fields, index f)) fs, List.map #2 fs, success, failure)
        in
          if newtypeOf k then
            case (C.unfold t, fs) of
              (SOME rep, [(_, q)]) => C.atom (C.cast ((Core.Atom a, t), rep), fn occ' => pattern (env, occ', q, success, failure))
            | (SOME _, _) => success env
            | (NONE, _) => raise Fail ("HsMatch: a newtype's pattern on " ^ CoreText.showTy t)
          else
          case V.records ("conpat", nameSpan c) of
            HsEvidence.Binding {scheme = {vars = ts, ...}, params = ds} :: _ =>
              (* M25: `K {}` of an existential constructor, as `K _ ... _`;
                 its fields' names count its dictionaries' (HsDesugar) *)
              C.caseConEx (a, t, [(V.conName k, ts, fn fields =>
                                    let
                                      val env' = V.bindTypes (env, List.map (fn x => (x, Core.Star)) ts)
                                      val env'' = ListPair.foldl (fn (d, (f, ft), e) => V.bind (e, d, Core.Var f, ft)) env'
                                                    (ds, List.take (fields, length ds))
                                    in
                                      matchFields (env'', fields)
                                    end)], SOME failure)
          | _ => C.caseCon (a, t, [(V.conName k, fn fields => matchFields (env, fields))], SOME failure)
        end
    | A.PLit (A.Lit (_, A.LChar (c, _))) =>
        let val (s, st) = success env
        in
          (Core.Case (Core.Atom a, C.fresh "c", [Core.AltLit (Core.LChar c, s), Core.AltDefault (#1 failure)]), C.lazyTy st)
        end
    | A.PLit (A.Lit ({span = ls, ...}, l as A.LString (cs, _))) =>
        if isSome (V.overloadedString ("patlit", ls)) then equals (env, occ, ls, l, false, success, failure)
        else pattern (env, occ, listPat (List.map charPat cs), success, failure)
    | A.PLit (A.Lit ({span = ls, ...}, l)) =>
        (case V.negativeZero l of
           SOME unsigned => equals (env, occ, ls, unsigned, true, success, failure)
         | NONE => equals (env, occ, ls, l, false, success, failure))
    | A.PNegLit (A.Lit (_, l)) => equals (env, occ, span, l, true, success, failure)
    | A.PNPlusK (v, A.Lit (_, A.LInt (k, _))) =>
        (* rule (s): v >= k, and n bound to v - k *)
        let
          val (hty, dicts) = V.overloadedOf ("npk", span)
          val integral = case dicts of (_, d) :: _ => d | [] => raise Fail "HsMatch: an n+k pattern with no dictionary"
          val cls = case dicts of (c, _) :: _ => c | [] => ""
          val ord = V.superDict env (integral, cls, V.prelude ("t", "Ord"))
          val num = V.superDict env (integral, cls, V.prelude ("t", "Num"))
          val ct = V.ty env hty
          val lit = V.integerLit env (k, hty, num)
          val test = C.appAtoms (V.method env (V.prelude ("v", ">="), [ct], [V.dict env ord]), [(Core.Atom a, t), lit])
          val n = C.fresh "n"
          val minus = C.appAtoms (V.method env (V.prelude ("v", "-"), [ct], [V.dict env num]), [(Core.Atom a, t), lit])
        in
          C.ifBool (test, C.let_ (n, ct, minus, success (V.bind (env, nameText v, Core.Var n, ct))), failure)
        end
    | A.PNPlusK _ => raise Fail "HsMatch: an n+k pattern whose k is no integer"
    | A.PSeq _ => raise Fail "HsMatch: a sequence of patterns fixity did not resolve"
    | A.PJux _ => raise Fail "HsMatch: juxtaposed patterns"
    | A.PPun => raise Fail "HsMatch: a field's pun, which the renamer rewrites (HsRename)"
    | A.PRecWild => raise Fail "HsMatch: a record's `..`, which the renamer rewrites (HsRename)"

  (* rule (h): a numeric literal, compared by == at its type; and
     OverloadedStrings' string literal at a type not String (M22c) *)
  and equals (env, (a, t), span, l, negative, success, failure) =
    let
      val (hty, dicts) = V.overloadedOf ("patlit", span)
      fun dictOfKey (name, key) =
        case List.find (fn (c, _) => c = key) dicts of
          SOME (_, d) => d
        | NONE => raise Fail ("HsMatch: a literal pattern with no " ^ name ^ " dictionary")
      fun dictOf name = dictOfKey (name, V.prelude ("t", name))
      val ct = V.ty env hty
      val eq = dictOf "Eq"
      val value =
        case l of
          A.LInt (i, _) =>
            let val num = dictOf "Num"
            in
              if negative then C.appAtoms (V.method env (V.prelude ("v", "negate"), [ct], [V.dict env num]),
                                           [V.integerLit env (i, hty, num)])
              else V.integerLit env (i, hty, num)
            end
        | A.LFloat text =>
            let
              val frac = dictOf "Fractional"
              val num = V.superDict env (frac, V.prelude ("t", "Fractional"), V.prelude ("t", "Num"))
              val r = V.rationalLit env (text, hty, frac)
            in
              if negative then C.appAtoms (V.method env (V.prelude ("v", "negate"), [ct], [V.dict env num]), [r]) else r
            end
        | A.LString (cs, _) =>
            V.fromStringLit env (cs, hty, dictOfKey ("IsString", V.libraryEntity ("t", "Data.String", "IsString")))
        | _ => raise Fail "HsMatch: a literal pattern of no number"
      val test = C.appAtoms (V.method env (V.prelude ("v", "=="), [ct], [V.dict env eq]), [(Core.Atom a, t), value])
    in
      C.ifBool (test, success env, failure)
    end

  and patterns (env, occs, ps, success, failure) =
    case (occs, ps) of
      ([], []) => success env
    | (oc :: ocs, p :: rest) => pattern (env, oc, p, fn env' => patterns (env', ocs, rest, success, failure), failure)
    | _ => raise Fail "HsMatch: patterns and what they match differ in number"

  (* the constructor a clause's first pattern tests, and its patterns of
     the fields, where it is a data type's constructor applied to variables
     and `_` alone (no literal, lazy or nested pattern there) *)
  fun plainCon (A.P ({span, ...}, x)) =
    if not (null (instanceAt span)) then NONE else
    let
      fun plain (A.P (_, y)) = case y of A.PVar _ => true | A.PWild => true | A.PParen p => plain p | _ => false
      (* M25: an existential constructor's pattern binds its hidden types
         and dictionaries (pattern), so it stands in no run *)
      fun con (c, ps) =
        if not (newtypeOf (V.valueKey c)) andalso null (C.existentialsOf (V.conName (V.valueKey c))) andalso List.all plain ps
        then SOME (c, ps)
        else NONE
    in
      case x of
        A.PParen p => plainCon p
      | A.PCon (c, ps) => con (c, ps)
      | A.PSeq [A.PA l, A.PO (A.ConOp c), A.PA r] => con (c, [l, r])
      | A.PList [] => con (builtinName "[]", [])
      | _ => NONE
    end

  (* the run of clauses at the head of rows whose first patterns are each
     plainCon, each constructor once, and the clauses after it *)
  fun runOf rows =
    let
      fun go ([], _, acc) = (List.rev acc, [])
        | go (all as (r as (p :: _, _)) :: more, seen, acc) =
            (case plainCon p of
               SOME (c, _) =>
                 let val k = V.conName (V.valueKey c)
                 in if HsStringMap.member (seen, k) then (List.rev acc, all) else go (more, HsStringMap.insert (seen, k, ()), r :: acc) end
             | NONE => (List.rev acc, all))
        | go (all, _, acc) = (List.rev acc, all)
    in go (rows, HsStringMap.empty, []) end

  (* Each clause is made before what follows it, so that the type of the
     match is its right-hand side's; what follows is bound by a lazy `let`
     to the variable the clause falls to, and left out where the clause
     cannot fall. The variable's type is not read while the clause is
     made: a test's first alternative is the one that matches.

     A run of two clauses or more whose first patterns are constructors
     applied to variables, each constructor once (runOf), is one case of an
     alternative a clause (D42, A of (a)): each matches the rest of its
     clause as the clause does, and falls to what follows the run. So the
     Report's order holds: a clause of the run fails where its constructor
     is not the value's, and every other clause of the run then fails on
     the value its first pattern already forced, forcing nothing more. *)
  fun report (env, occs, rows, failure) =
    let
      fun first rows =
        case (runOf rows, occs) of
          ((run as _ :: _ :: _, after), occ :: rest) => group (occ, rest, run, after)
        | _ => (case rows of
                  [] => raise Fail "HsMatch: a match of no clause"
                | r :: more => row (r, more))
      and next (rows, t) = case rows of [] => failure t | _ => first rows
      and row ((ps, rhs), rest) =
        let
          val f = C.fresh "fail"
          val fl = (Core.Atom (Core.Var f), C.unitTy)
          val (e, t) = patterns (env, occs, ps, fn env' => rhs (env', fl), fl)
        in
          if C.mentions (f, e) then C.let_ (f, t, next (rest, t), (e, t)) else (e, t)
        end
      and group ((a, t), occs', run, after) =
        let
          val f = C.fresh "fail"
          val fl = (Core.Atom (Core.Var f), C.unitTy)
          val alts =
            List.map (fn (p :: ps, rhs) =>
                        let val (c, fs) = valOf (plainCon p)
                        in
                          (V.conName (V.valueKey c),
                           fn fields => patterns (env, occurrences fields @ occs', fs @ ps, fn env' => rhs (env', fl), fl))
                        end
                       | ([], _) => raise Fail "HsMatch: a clause of no pattern in a run")
                     run
          val (e, t') = C.caseCon (a, t, alts, SOME fl)
        in
          if C.mentions (f, e) then C.let_ (f, t', next (after, t'), (e, t')) else (e, t')
        end
    in
      first rows
    end

  (* ---- Sestoft's order ---- *)

  (* what the tests made so far say of an occurrence: its constructor and
     fields, or the constructors it is not, a set *)
  datatype knowledge = Pos of string * occurrence list | Neg of unit HsStringMap.map

  (* a pattern the tree takes apart: variables, wildcards, `x@p`, a data
     type's constructors, and bangs on them *)
  fun treeable (A.P ({span, ...}, x)) =
    if not (null (instanceAt span)) then false else
    case x of
      A.PVar _ => true
    | A.PWild => true
    | A.PParen p => treeable p
    | A.PBang p => treeable p
    | A.PSig (p, _) => treeable p
    | A.PAs (_, p) => treeable p
    | A.PTuple ps => List.all treeable ps
    | A.PList ps => List.all treeable ps
    | A.PCon (c, ps) => not (newtypeOf (V.valueKey c)) andalso null (C.existentialsOf (V.conName (V.valueKey c)))
                        andalso List.all treeable ps   (* M25: an existential's in the Report's order *)
    | A.PSeq [A.PA l, A.PO (A.ConOp c), A.PA r] => treeable (conPat (c, [l, r]))
    | _ => false

  val guardTests = ref true

  val takes = treeable

  type arm = (A.name * A.pat) list * (V.env * C.texp -> C.texp)

  fun varName (Core.Var x) = x
    | varName (Core.Lit _) = ""

  (* The tree is made twice: first to count the leaves of each clause, then
     for good. A clause with one leaf has its right-hand side made there; one
     with several has it bound once outside the tree, a function of its
     variables and of what its guards fall to, so that none is copied. What
     a clause falls to is bound once its type is known, as in the Report's
     order; the match that fails at the end, once the match's is.

     The tree's rows are the clauses, but that a clause with arms (D14's C)
     is a row for each arm, of the clause's patterns, the arm's tests and
     its right-hand side: once an arm's tests fail, or its right-hand side
     falls, the next row is its clause's next arm, whose patterns the tree
     knows to match, so that it tests nothing again but what the arm
     tested, and that only where it is unknown. An arm is reached where
     the one before it falls too, so the leaves of what an arm with a next
     falls to are counted as well. *)
  fun sestoft (env, occs, clauses, failure) =
    let
      (* each row: its patterns, its tests, the patterns whose variables are
         in its scope (the clause's, then its tests'), its right-hand side,
         and whether its clause has an arm after it *)
      fun row (ps, tests, rhs, next) = {ps = ps, tests = tests, scope = ps @ List.map #2 tests, rhs = rhs, next = next}
      fun armRows (ps, arms) =
        case arms of
          [] => []
        | (tests, r) :: more => row (ps, tests, r, not (null more)) :: armRows (ps, more)
      val rows =
        List.concat
          (List.map (fn ((ps, rhs), SOME (arms as _ :: _)) =>
                          if !guardTests andalso List.all treeable ps then armRows (ps, arms) else [row (ps, [], rhs, false)]
                      | ((ps, rhs), _) => [row (ps, [], rhs, false)])
             clauses)
      val rowAt = Vector.fromList rows
      val indexed = ListPair.zip (List.tabulate (length rows, fn i => i), rows)
      (* the constructor at the head of a pattern, where it has one the
         tree tests (a data type's, a newtype's not) *)
      fun headCon (A.P (_, x)) =
        case x of
          A.PParen q => headCon q
        | A.PSig (q, _) => headCon q
        | A.PAs (_, q) => headCon q
        | A.PBang q => headCon q
        | A.PTuple ps => headCon (conPat (builtinName (HsTypes.tupleCon (length ps)), ps))
        | A.PList ps => headCon (listPat ps)
        | A.PSeq [A.PA l, A.PO (A.ConOp c), A.PA r] => headCon (conPat (c, [l, r]))
        | A.PLit (A.Lit ({span = ls, ...}, A.LString (cs, _))) =>
            if isSome (V.overloadedString ("patlit", ls)) then NONE else headCon (listPat (List.map charPat cs))
        | A.PCon (c, _) => if newtypeOf (V.valueKey c) then NONE else SOME (V.conName (V.valueKey c))
        | _ => NONE
      (* A row whose first pattern has a constructor other than the one the
         tree knows the first occurrence to be is passed over at once, by
         `work` where the tree takes the row apart and by `refuted` where it
         does not, which look at that column first. So that N rows of N
         constructors in the first column are not each passed over again
         on each constructor's path (N^2: the haskell2010 roadmap's M31),
         the rows are found by their first column's constructor: each row's
         suffix of the rows, the rows of each constructor and the next row
         of none, made once *)
      val nrows = length rows
      val firstKey = case occs of (a, _) :: _ => SOME (varName a) | [] => NONE
      val heads =
        Vector.fromList (List.map (fn {ps = p :: _, ...} => if lazy p then NONE else headCon p | _ => NONE) rows)
      val suffixAt =
        let fun go (l, acc) = case l of [] => Vector.fromList (List.rev ([] :: acc)) | _ :: r => go (r, l :: acc)
        in go (indexed, []) end
      val rowsOf =
        HsStringMap.foldl (fn (k, is, m) => HsStringMap.insert (m, k, Vector.fromList is)) HsStringMap.empty
          (Vector.foldri (fn (i, SOME k, m) => HsStringMap.insert (m, k, i :: getOpt (HsStringMap.find (m, k), []))
                           | (_, NONE, m) => m)
                         HsStringMap.empty heads)
      val nextNone =
        let val a = Array.array (nrows + 1, nrows)
        in
          Vector.foldri (fn (i, h, next) => let val next = case h of NONE => i | SOME _ => next
                                            in Array.update (a, i, next); next end) nrows heads;
          a
        end
      (* the first of the sorted v past i, or nrows *)
      fun after (v, i) =
        let
          fun go (lo, hi) =
            if lo >= hi then (if lo < Vector.length v then Vector.sub (v, lo) else nrows)
            else let val mid = (lo + hi) div 2 in if Vector.sub (v, mid) > i then go (lo, mid) else go (mid + 1, hi) end
        in go (0, Vector.length v) end
      (* where the rows from row i on go on, the first known to be k' and
         row i's first column another constructor: the next row whose first
         column is k' or none *)
      fun passed (know, i) =
        case (firstKey, Vector.sub (heads, i)) of
          (SOME key, SOME k) =>
            (case HsStringMap.find (know, key) of
               SOME (Pos (k', _)) =>
                 if k = k' then NONE
                 else
                   let val same = case HsStringMap.find (rowsOf, k') of SOME v => after (v, i) | NONE => nrows
                   in SOME (Int.min (same, Array.sub (nextNone, i + 1))) end
             | _ => NONE)
        | _ => NONE
      (* `tree (leaf, fails)`: the tree, a row `i` matched being
         `leaf (i, var, rest)`, `var` what each variable is bound to and
         `rest` what follows the row, and a match that fails `fails ()` *)
      fun tree (leaf, fails) =
        let
          (* a clause the tests made already refute: left to right, the
             columns before are variables, and the first that is not has a
             constructor the tree knows its occurrence not to be, so that
             the Report's order, which forces nothing before it, fails
             there. A clause the tree does not take apart, compiled in the
             Report's order, is left out where it cannot match, and not
             made again on every path of the tree (D34: lexLitChar's
             literal clauses on the path where the list is known to be
             empty) *)
          fun refuted (know, ps) =
            let
              fun go ([], _) = false
                | go (_, []) = false
                | go (((a, _) : occurrence) :: os, p :: rest) =
                    if lazy p then go (os, rest)
                    else
                      case headCon p of
                        NONE => false
                      | SOME k =>
                          case HsStringMap.find (know, varName a) of
                            SOME (Pos (k', _)) => k <> k'
                          | SOME (Neg ks) => HsStringMap.member (ks, k)
                          | NONE => false
            in go (occs, ps) end
          fun compile (know, rows) =
            case rows of
              (i, _) :: _ =>
                (case passed (know, i) of
                   SOME j => clause (know, Vector.sub (suffixAt, j))
                 | NONE => clause (know, rows))
            | [] => fails ()
          and clause (know, rows) =
            case rows of
              [] => fails ()
            | (i, {ps, tests, ...}) :: rest =>
                if List.all treeable ps then work (know, ListPair.zip (occs, ps), tests, [], i, rest)
                else if refuted (know, ps) then compile (know, rest)
                else
                  (* the Report's order for this clause, what was known forgotten *)
                  let
                    val f = C.fresh "fail"
                    val fl = (Core.Atom (Core.Var f), C.unitTy)
                    val (e, t) =
                      patterns (env, occs, ps,
                                fn env' => leaf (i, fn x => valOf (V.lookup (env', x)), fn () => fl), fl)
                  in
                    if C.mentions (f, e) then C.let_ (f, t, compile (know, rest), (e, t)) else (e, t)
                  end
          (* `todo` the occurrences to match against their patterns, then
             `tests` those of an arm, each once those before it have
             matched, its variable's occurrence by `bound` *)
          and work (know, todo, tests, bound, i, rest) =
            case (todo, tests) of
              ([], []) =>
                leaf (i, fn x => case List.find (fn (n, _) => n = x) bound of
                                   SOME (_, occ) => occ
                                 | NONE => raise Fail "HsMatch: a variable the tree did not bind",
                      fn () => compile (know, rest))
            | ([], (v, p) :: more) =>
                (case List.find (fn (n, _) => n = nameText v) bound of
                   SOME (_, occ) => work (know, [(occ, p)], more, bound, i, rest)
                 | NONE => raise Fail "HsMatch: a test of a variable the tree did not bind")
            | (((a, t), A.P (_, x)) :: more, _) =>
                case x of
                  A.PVar v => work (know, more, tests, (nameText v, (a, t)) :: bound, i, rest)
                | A.PWild => work (know, more, tests, bound, i, rest)
                | A.PParen q => work (know, ((a, t), q) :: more, tests, bound, i, rest)
                | A.PSig (q, _) => work (know, ((a, t), q) :: more, tests, bound, i, rest)
                | A.PAs (v, q) => work (know, ((a, t), q) :: more, tests, (nameText v, (a, t)) :: bound, i, rest)
                | A.PBang q =>
                    (* the occurrence evaluated, unless a test on this path
                       has done so or q's will, and known so after *)
                    let val key = varName a
                    in
                      if forces q orelse key = "" orelse isSome (HsStringMap.find (know, key)) then
                        work (know, ((a, t), q) :: more, tests, bound, i, rest)
                      else
                        evaluated ((a, t), work (HsStringMap.insert (know, key, Neg HsStringMap.empty),
                                                 ((a, t), q) :: more, tests, bound, i, rest))
                    end
                | A.PTuple ps =>
                    work (know, ((a, t), conPat (builtinName (HsTypes.tupleCon (length ps)), ps)) :: more, tests, bound, i, rest)
                | A.PList ps => work (know, ((a, t), listPat ps) :: more, tests, bound, i, rest)
                | A.PSeq [A.PA l, A.PO (A.ConOp c), A.PA r] => work (know, ((a, t), conPat (c, [l, r])) :: more, tests, bound, i, rest)
                | A.PCon (c, ps) =>
                    let
                      val k = V.conName (V.valueKey c)
                      val key = varName a
                      fun matched (know', fields) = work (know', ListPair.zip (fields, ps) @ more, tests, bound, i, rest)
                    in
                      case HsStringMap.find (know, key) of
                        SOME (Pos (k', fields)) => if k = k' then matched (know, fields) else compile (know, rest)
                      | known =>
                          let val nots = case known of SOME (Neg ks) => ks | _ => HsStringMap.empty
                          in
                            if HsStringMap.member (nots, k) then compile (know, rest)
                            else
                              C.caseCon (a, t,
                                         [(k, fn fields =>
                                                let val fs = occurrences fields
                                                in matched (HsStringMap.insert (know, key, Pos (k, fs)), fs) end)],
                                         SOME (compile (HsStringMap.insert (know, key, Neg (HsStringMap.insert (nots, k, ()))), rest)))
                          end
                    end
                | _ => raise Fail "HsMatch: a pattern the tree does not take apart"
        in
          compile (HsStringMap.empty, indexed)
        end

      (* the leaves of each row, counted *)
      val counts = Array.array (length rows, 0)
      val _ = tree (fn (i, _, rest) => (Array.update (counts, i, Array.sub (counts, i) + 1);
                                        if #next (Vector.sub (rowAt, i)) then ignore (rest ()) else ();
                                        C.unitVal ()),
                    C.unitVal)

      val result : Core.ty option ref = ref NONE
      fun typed t = case !result of NONE => result := SOME (C.lazyTy t) | SOME _ => ()
      (* a row's right-hand side in the scope of its variables, bound by
         `var`, and what its guards fall to *)
      fun made ({scope, rhs, ...} : {ps : A.pat list, tests : (A.name * A.pat) list, scope : A.pat list,
                                      rhs : V.env * C.texp -> C.texp, next : bool}, var) =
        let
          val vars = List.concat (List.map variables scope)
          val env' = List.foldl (fn (v, e) => let val (a, t) = var v in V.bind (e, nameText v, a, t) end) env vars
          val fl = C.fresh "fail"
          val (body, bt) = rhs (env', (Core.Atom (Core.Var fl), C.unitTy))
        in
          typed bt; (fl, (body, bt))
        end
      (* each row of several leaves, a function bound outside the tree *)
      val lifted =
        List.map
          (fn (i, row as {scope, ...}) =>
             if Array.sub (counts, i) <= 1 then NONE
             else
               let
                 val vars = List.concat (List.map variables scope)
                 val vtys = List.map (fn v => varType (env, v)) vars
                 val names = List.map (fn _ => C.fresh "v") vars
                 val (fl, (body, bt)) =
                   made (row, fn v => let val (n, t) = valOf (List.find (fn (w, _) => nameText w = nameText v) (ListPair.zip (vars, ListPair.zip (names, vtys))))
                                      in (Core.Var (#1 t), #2 t) end handle Option => raise Fail "HsMatch: a clause's variable")
                 val falls = C.mentions (fl, body)
                 val binders = ListPair.map Core.ValBinder (names, vtys) @ (if falls then [Core.ValBinder (fl, C.lazyTy bt)] else [])
               in
                 SOME {name = C.fresh "rhs", value = C.lam (binders, (body, bt)), vars = vars, falls = falls}
               end)
          indexed
      val ff = C.fresh "fail"
      (* a row's, by its number *)
      val liftedAt = Vector.fromList lifted
      fun leaf (i, var, rest) =
        case Vector.sub (liftedAt, i) of
          SOME {name, value, vars, falls} =>
            let
              val f = C.var (name, #2 value)
              val args = List.map (fn v => let val (a, t) = var (nameText v) in (Core.Atom a, t) end) vars
              val r = valOf (!result)
            in
              if falls then
                let val x = C.fresh "fail"
                in C.let_ (x, r, rest (), C.appAtoms (f, args @ [C.var (x, r)])) end
              else C.appAtoms (f, args)
            end
        | NONE =>
            let val (fl, (body, bt)) = made (Vector.sub (rowAt, i), fn v => var (nameText v))
            in if C.mentions (fl, body) then C.let_ (fl, C.lazyTy bt, rest (), (body, bt)) else (body, bt) end
      val (body, _) = tree (leaf, fn () => (Core.Atom (Core.Var ff), C.unitTy))
      val r =
        case !result of
          SOME r => r
        | NONE =>
            (* no clause can match: the first's type, made only for it *)
            (case rows of
               first :: _ => #2 (#2 (made (first, fn v => (Core.Var (C.fresh "unreached"), varType (env, v)))))
             | [] => raise Fail "HsMatch: a match of no clause")
      val r = C.lazyTy r
      (* The match that fails at the end, bound at the head of the tree, is
         a suspension made at every entry of the match, and one that
         captures nothing where it is a raise of a literal, so copied apart,
         where the Report's order makes it only once every clause has
         fallen (D34, the figures of M23). Where it is an atom or such a
         raise it is written at each leaf that fails instead: a run reaches
         one leaf, so none is made twice, and none is made at all until it
         is reached. *)
      val (fe, _) = failure r
      fun small e =
        case e of
          Core.Atom _ => true
        | Core.App (Core.Atom (Core.Var _), args) => List.all (fn Core.TyArg _ => true | Core.ValArg (Core.Lit _) => true | _ => false) args
        | _ => false
      fun leaves e =
        case e of
          Core.Atom (Core.Var x) => if x = ff then fe else e
        | Core.Atom _ => e
        | Core.App (g, args) => Core.App (leaves g, args)
        | Core.Lam (bs, b) => Core.Lam (bs, leaves b)
        | Core.Let (x, t, a, b) => Core.Let (x, t, leaves a, leaves b)
        | Core.LetRec (bs, b) => Core.LetRec (List.map (fn (x, t, a) => (x, t, leaves a)) bs, leaves b)
        | Core.Case (sc, x, alts) =>
            Core.Case (leaves sc, x,
                       List.map (fn Core.AltCon (k, fs, b) => Core.AltCon (k, fs, leaves b)
                                  | Core.AltConEx (k, ts, fs, b) => Core.AltConEx (k, ts, fs, leaves b)
                                  | Core.AltLit (l, b) => Core.AltLit (l, leaves b)
                                  | Core.AltUTuple (xs, b) => Core.AltUTuple (xs, leaves b)
                                  | Core.AltDefault b => Core.AltDefault (leaves b)) alts)
        | Core.Cast (b, t) => Core.Cast (leaves b, t)
        | Core.Con _ => e
        | Core.Prim _ => e
        | Core.UTuple _ => e
      val whole =
        if not (C.mentions (ff, body)) then (body, r)
        else
          let val written = if small fe then leaves body else body
          in if C.mentions (ff, written) then C.let_ (ff, r, (fe, r), (body, r)) else (written, r) end
    in
      List.foldr (fn (SOME {name, value, ...}, b) => C.let_ (name, #2 value, value, b) | (NONE, b) => b) whole lifted
    end

  (* whether a pattern takes apart an existential constructor (M25), whose
     dictionaries and types the Report's order binds for the right-hand
     side: such clauses go by the Report's order *)
  fun existential (A.P (_, x)) =
    case x of
      A.PCon (c, ps) => not (null (C.existentialsOf (V.conName (V.valueKey c)))) orelse List.exists existential ps
    | A.PRec (c, fs) => not (null (C.existentialsOf (V.conName (V.valueKey c)))) orelse List.exists (existential o #2) fs
    | A.PParen p => existential p
    | A.PAs (_, p) => existential p
    | A.PLazy p => existential p
    | A.PBang p => existential p
    | A.PView (_, p) => existential p
    | A.POr ps => List.exists existential ps
    | A.PSig (p, _) => existential p
    | A.PTuple ps => List.exists existential ps
    | A.PList ps => List.exists existential ps
    | A.PSeq items =>
        List.exists (fn A.PA p => existential p
                      | A.PO (A.ConOp c) => not (null (C.existentialsOf (V.conName (V.valueKey c))))
                      | _ => false) items
    | _ => false

  fun guarded (env, occs, rows, failure) =
    case !order of
      Report => report (env, occs, List.map #1 rows, failure)
    | Sestoft =>
        if List.exists (fn ((ps, _), _) => List.exists existential ps) rows then report (env, occs, List.map #1 rows, failure)
        else sestoft (env, occs, rows, failure)

  fun clauses (env, occs, rows, failure) = guarded (env, occs, List.map (fn r => (r, NONE)) rows, failure)
end
