(* Implements: HS_DESUGAR *)
structure HsDesugar :> HS_DESUGAR =
struct
  structure A = HsAst
  structure M = StringMap
  structure T = HsTypes
  structure E = HsEvidence
  structure C = HsDsCore
  structure V = HsDsEnv
  structure Mt = HsMatch
  structure Mo = HsModules
  structure K = HsKinds

  fun sccsByOrder (nodes : string list, edges : string -> string list) : string list list =
    if null nodes then []
    else
      let
        val (uniqRev, pos) =
          List.foldl (fn (k, (acc, m)) =>
                        if M.member (m, k) then (acc, m)
                        else (k :: acc, M.insert (m, k, M.size m)))
                     ([], M.empty) nodes
        val vec = Vector.fromList (List.rev uniqRev)
        val n = Vector.length vec
        val (numComp, compOf) =
          DigraphOrder.sccInt (n, fn i => List.mapPartial (fn w => M.find (pos, w)) (edges (Vector.sub (vec, i))))
        val buckets = Array.array (numComp, [])
        fun fill i =
          if i < 0 then ()
          else
            let val c = Array.sub (compOf, i)
            in Array.update (buckets, c, Vector.sub (vec, i) :: Array.sub (buckets, c)); fill (i - 1) end
        val () = fill (n - 1)
      in
        List.tabulate (numComp, fn c => Array.sub (buckets, c))
      end

  type module_ = {id : string, ast : A.module, library : bool}

  val translationNames =
    List.map (fn n => ("v", "Prelude", n))
      ["fromInteger", "fromRational", "negate", "==", ">=", "-", "enumFrom", "enumFromThen", "enumFromTo",
       "enumFromThenTo", ">>=", ">>", "fail", "True", "False"]
    @ [("t", "Prelude", "Bool"), ("v", "Ratio", ":%"), ("t", "Ratio", "Ratio")]

  fun bug msg = raise Fail ("HsDesugar: " ^ msg)

  (* a type that cannot be worked out from the expression alone, and what
     it is of *)
  exception Untyped of string

  fun nameText (A.Name (_, {name, ...})) = name
  fun nameSpan (A.Name ({span, ...}, _)) = span

  val boolTy = Core.TCon "Bool"

  (* the selectors a group's pattern bindings made, to be marked for the
     collector once they are (the roadmap's D17, C; Mt.markFields): each
     the value they take fields of and its type, and each selector's field,
     Core name and type *)
  val pendingMarks : (Core.atom * Core.ty * (int * string * Core.ty) list) list ref = ref []
  (* whether the bindings being defined are a local group's, whose marks the
     group places (bindGroup), and not the top level's *)
  val localGroup = ref false
  val generalisedSelectors = ref false
  fun listTy t = Core.TApp (Core.TCon "[]", t)
  fun elemOf t = case C.lazyTy t of Core.TApp (Core.TCon "[]", e) => e | t' => raise Untyped ("a list of " ^ CoreText.showTy t')
  fun lazyOpt (SOME t) = SOME (C.lazyTy t) | lazyOpt NONE = NONE

  (* types and kinds of the foralls at a type's head *)
  fun peel (Core.TForall (a, k, b)) = let val (ks, body) = peel b in ((a, k) :: ks, body) end
    | peel t = ([], t)

  (* RankNTypes (the haskell2010 roadmap's M26): binders that end in a
     type's, eta-expanded by one parameter where the body is a function,
     since Core to Mid lowers a type lambda inside a function only before
     a value's lambda *)
  fun etaTyped (binders, body as (_, bt) : C.texp) =
    case (List.rev binders, Core.stripEval bt) of
      (Core.TyBinder _ :: _, Core.TFun (p, _)) =>
        let val y = C.fresh "eta"
        in
          (binders @ [Core.ValBinder (y, C.lazyTy p)],
           C.atom (body, fn (f, ft) => C.app ((Core.Atom f, ft), [Core.ValArg (Core.Var y)])))
        end
    | _ => (binders, body)

  (* M26: a value of a polytype that a match makes, a field's or a pattern
     binding's variable: the binders of a lambda that makes it, a type
     lambda over the polytype's variables with the parameter etaTyped
     gives; the type of what the match then gives; and its leaf, the value
     applied to them. Core to Mid lowers a polymorphic value only where it
     is a type lambda. NONE where the type has no forall at its top. *)
  fun polyShape (t : Core.ty) =
    case Core.stripEval t of
      t' as Core.TForall _ =>
        let
          val (ks, inst) = peel t'
          val eta = case Core.stripEval inst of Core.TFun (p, r) => SOME (C.fresh "eta", C.lazyTy p, r) | _ => NONE
          val args = List.map (Core.TyArg o Core.TVar o #1) ks @ (case eta of SOME (y, _, _) => [Core.ValArg (Core.Var y)] | NONE => [])
        in
          SOME {binders = List.map Core.TyBinder ks @ (case eta of SOME (y, p, _) => [Core.ValBinder (y, p)] | NONE => []),
                result = case eta of SOME (_, _, r) => r | NONE => inst,
                leaf = fn (e : C.texp) => C.atom (e, fn (f, ft) => C.app ((Core.Atom f, ft), args))}
        end
    | _ => NONE

  (* ---- Bindings as the checker groups them ---- *)

  datatype binding =
      FunB of {name : A.name, clauses : (A.funlhs * A.rhs) list}
    | PatB of {pat : A.pat, rhs : A.rhs, vars : A.name list}

  fun funName (A.F (_, x)) =
    case x of
      A.FPrefix (v, _) => v
    | A.FInfix (_, A.VarOp v, _) => v
    | A.FInfix (_, A.ConOp v, _) => v
    | A.FParen (l, _) => funName l

  fun funArgs (A.F (_, x)) =
    case x of
      A.FPrefix (_, ps) => ps
    | A.FInfix (p1, _, p2) => [p1, p2]
    | A.FParen (l, ps) => funArgs l @ ps

  fun collect ds =
    let
      (* a function's clauses kept last first, and put in order at the end *)
      fun go ([], acc) =
            List.rev (List.map (fn FunB {name, clauses} => FunB {name = name, clauses = List.rev clauses} | b => b) acc)
        | go (A.D (_, x) :: rest, acc) =
            case x of
              A.DFun (f, r) =>
                let val n = funName f
                in
                  case acc of
                    FunB {name, clauses} :: more =>
                      if V.valueKey name = V.valueKey n then go (rest, FunB {name = name, clauses = (f, r) :: clauses} :: more)
                      else go (rest, FunB {name = n, clauses = [(f, r)]} :: acc)
                  | _ => go (rest, FunB {name = n, clauses = [(f, r)]} :: acc)
                end
            | A.DPat (p, r) => go (rest, PatB {pat = p, rhs = r, vars = Mt.variables p} :: acc)
            | _ => go (rest, acc)
    in
      go (ds, [])
    end

  fun bindingNames b = case b of FunB {name, ...} => [name] | PatB {vars, ...} => vars

  (* the variable of a simple pattern binding: `x = e`, and a strict one,
     `!x = e` (BangPatterns), forced by its group (localBindings) *)
  fun simpleVar (A.P (_, A.PVar v)) = SOME v
    | simpleVar (A.P (_, A.PBang (A.P (_, A.PVar v)))) = SOME v
    | simpleVar _ = NONE

  (* a strict binding, `!p = e`, its `!` maybe in parentheses (GHC's
     isBangedLPat) *)
  fun banged (A.P (_, x)) = case x of A.PBang _ => true | A.PParen p => banged p | _ => false

  (* the variable a right-hand side is, `= y` with no guard and no `where` *)
  fun plainVariable (A.Rhs (_, A.Plain (e, NONE))) =
        let
          fun var (A.E (_, A.EVar y)) = SOME y
            | var (A.E (_, A.EParen e)) = var e
            | var _ = NONE
        in var e end
    | plainVariable _ = NONE

  (* the variables an expression's bindings name, by key *)
  fun freeVars b =
    let
      val out = ref []
      fun n nm = out := V.valueKey nm :: !out
      fun e (A.E (_, x)) =
        case x of
          A.EVar v => n v
        | A.EApp (f, a) => (e f; e a)
        | A.ESeq items => List.app (fn A.EA x => e x | A.EO (A.VarOp v) => n v | _ => ()) items
        | A.ELam (ps, b) => (List.app pt ps; e b)
        | A.ELet (ds, b) => (List.app d ds; e b)
        | A.EIf (a, b, c) => (e a; e b; e c)
        | A.ECase (x, alts) => (e x; List.app (fn A.Alt (_, q, r) => (pt q; rh r)) alts)
        | A.EDo ss => List.app st ss
        | A.ETuple es => List.app e es
        | A.EParen x => e x
        | A.EList es => List.app e es
        | A.EEnum (a, b, c) => (e a; Option.app e b; Option.app e c)
        | A.EComp (x, qs) => (e x; List.app st qs)
        | A.ELeftSec (x, q) => (e x; case q of A.VarOp v => n v | _ => ())
        | A.ERightSec (q, x) => ((case q of A.VarOp v => n v | _ => ()); e x)
        | A.ERecCon (_, fs) => List.app (fn (_, x) => e x) fs
        | A.ERecUpd (x, fs) => (e x; List.app (fn (_, y) => e y) fs)
        | A.ESig (x, _, _) => e x
        | A.ETyApp (x, _) => e x
        | _ => ()
      and st (A.S (_, s)) = case s of A.SBind (q, x) => (pt q; e x) | A.SLet ds => List.app d ds | A.SExp x => e x
      and rh (A.Rhs (_, x)) =
        case x of
          A.Plain (x, w) => (e x; Option.app (List.app d) w)
        | A.Guarded (gs, w) => (List.app (fn A.Guard (_, qs, x) => (List.app st qs; e x)) gs; Option.app (List.app d) w)
      and d (A.D (_, x)) =
        case x of A.DFun (f, r) => (List.app pt (funArgs f); rh r) | A.DPat (q, r) => (pt q; rh r) | _ => ()
      (* a pattern's views' expressions (ViewPatterns) *)
      and pt (A.P (_, x)) =
        case x of
          A.PView (v, q) => (e v; pt q)
        | A.PCon (_, ps) => List.app pt ps
        | A.PRec (_, fs) => List.app (fn (_, q) => pt q) fs
        | A.PTuple ps => List.app pt ps
        | A.PList ps => List.app pt ps
        | A.PParen q => pt q
        | A.PAs (_, q) => pt q
        | A.PLazy q => pt q
        | A.PBang q => pt q
        | A.PSig (q, _) => pt q
        | A.PSeq items => List.app (fn A.PA q => pt q | _ => ()) items
        | A.PJux ps => List.app pt ps
        | A.POr ps => List.app pt ps
        | _ => ()
    in
      (case b of
         FunB {clauses, ...} => List.app (fn (f, r) => (List.app pt (funArgs f); rh r)) clauses
       | PatB {pat = q, rhs = r, ...} => (pt q; rh r));
      !out
    end

  (* ---- State of a program ---- *)

  (* the values of the leaves, primitives that no file holds *)
  val leafKeys : unit M.map ref = ref M.empty
  (* the constructors of each data type, by the Core name of the type *)
  val tyconCons : string list M.map ref = ref M.empty
  (* the methods that have a default, by key *)
  val defaults : unit M.map ref = ref M.empty
  (* the primitives no Core has, for a message *)
  val missing : string list ref = ref []
  (* what the units before this one give it, by name: their values' types
     and their types' declarations, which a unit imports and copies *)
  val importedValues : Core.ty M.map ref = ref M.empty
  val importedTypes : Core.decl M.map ref = ref M.empty
  (* their constructors, each by its type's name *)
  val importedCons : string M.map ref = ref M.empty
  (* the keys tyconCons, leafKeys and defaults were given since a unit
     began (unitOf), the latest first: what it added, found without listing
     all that is known (build-cache-issues.md, issue 39) *)
  val tyconSet : string list ref = ref []
  val leafSet : string list ref = ref []
  val defaultSet : string list ref = ref []
  fun setTyconCons (k, cs) = (tyconCons := M.insert (!tyconCons, k, cs); tyconSet := k :: !tyconSet)
  fun setLeaf k = (leafKeys := M.insert (!leafKeys, k, ()); leafSet := k :: !leafSet)
  fun setDefault k = (defaults := M.insert (!defaults, k, ()); defaultSet := k :: !defaultSet)
  fun markSets () = (tyconSet := []; leafSet := []; defaultSet := [])

  (* the entries of `now` whose keys `set` holds and `old` has not, by key:
     those of `M.toList now` that `old` has not, where every key `now`
     has and `old` has not is in `set` *)
  fun addedOf (old : 'a M.map, now : 'b M.map, set : string list) : (string * 'b) list =
    let val keys = List.foldl (fn (k, s) => if M.member (old, k) then s else M.insert (s, k, ())) M.empty set
    in List.rev (M.foldli (fn (k, (), acc) => case M.find (now, k) of SOME v => (k, v) :: acc | NONE => acc) [] keys) end

  (* what a part of a desugaring leaves the next: the library's, a
     program's (HsDsCore's and HsDsEnv's declarations, and these) *)
  type state = {core : C.saved, env : V.saved, leafKeys : unit M.map, tyconCons : string list M.map,
                defaults : unit M.map, missing : string list, importedValues : Core.ty M.map,
                importedTypes : Core.decl M.map, importedCons : string M.map}

  fun saveState () : state =
    {core = C.save (), env = V.save (), leafKeys = !leafKeys, tyconCons = !tyconCons, defaults = !defaults,
     missing = !missing, importedValues = !importedValues, importedTypes = !importedTypes, importedCons = !importedCons}

  fun restoreState (s : state) =
    (C.restore (#core s); V.restore (#env s); leafKeys := #leafKeys s; tyconCons := #tyconCons s;
     defaults := #defaults s; missing := #missing s; importedValues := #importedValues s;
     importedTypes := #importedTypes s; importedCons := #importedCons s; markSets ())

  (* a value: its name, its type (`NONE` for the one its body has once
     made) and how its body is made *)
  type value_ = string * Core.ty option * (unit -> C.texp)

  (* What a unit's desugaring leaves the units after it (M21): the Core of
     its types and of its values as imports, and what desugaring knows
     beyond Core (HS_DESUGAR) *)
  type interface = {core : Core.program, primTypes : (string * string) list, builtinCons : (string * string) list,
                    fields : (string * string list) list, constructors : (string * string list) list,
                    leaves : string list, defaults : string list, forced : (string * bool list) list}

  (* a unit desugared: its types, its values, each body made where it is
     wanted, and its interface *)
  type made = {types : Core.decl list, values : value_ list, interface : interface}

  type library = {state : state, units : made list}

  (* a body made the first time it is wanted and kept, or what failed in
     its making, raised again *)
  datatype kept = Todo | Made of C.texp | Failed of exn

  fun once (mk : unit -> C.texp) : unit -> C.texp =
    let
      val r = ref Todo
    in
      fn () =>
        case !r of
          Made v => v
        | Failed e => raise e
        | Todo => (let val v = mk () in r := Made v; v end handle e => (r := Failed e; raise e))
    end

  (* ---- Types of patterns ---- *)

  (* the type of the value of a binder, by its record *)
  fun recordType (env, r) =
    case r of
      SOME (E.Mono t) => V.ty env t
    | SOME (E.Binding {scheme, ...}) => #1 (V.scheme env scheme)
    | _ => raise Untyped "a binder with no record"

  fun conType (env, c) =
    let
      val key = V.valueKey c
      val {tys, ...} = V.useOf (nameSpan c)
    in
      case C.conInfo (V.conName key) of
        SOME {tycon, ...} => Core.apply (Core.TCon tycon, List.map (V.ty env) tys)
      | NONE => raise Untyped ("the constructor " ^ key)
    end

  (* a pattern's variable's type: a generalised one's at its variables,
     which a pattern binding's value has in scope *)
  fun varMonoType (env, v) =
    case V.bindOf (nameSpan v) of
      SOME (E.Binding {scheme = {ty, ...}, ...}) => V.ty env ty
    | r => recordType (env, r)

  fun patType env (A.P ({span, ...}, x)) =
    case x of
      A.PVar v => varMonoType (env, v)
    | A.PAs (v, _) => varMonoType (env, v)
    | A.PNPlusK (v, _) => varMonoType (env, v)
    | A.PCon (c, _) => conType (env, c)
    | A.PRec (c, _) => conType (env, c)
    | A.PTuple ps => Core.apply (Core.TCon (T.tupleCon (length ps)), List.map (patType env) ps)
    | A.PList (p :: _) => listTy (patType env p)
    | A.PLit (A.Lit (_, A.LChar _)) => Core.TCon "Char"
    | A.PLit (A.Lit ({span = ls, ...}, A.LString _)) =>
        (case V.overloadedString ("patlit", ls) of SOME (t, _) => V.ty env t | NONE => listTy (Core.TCon "Char"))
    | A.PLit (A.Lit ({span = ls, ...}, _)) => V.ty env (#1 (V.overloadedOf ("patlit", ls)))
    | A.PNegLit _ => V.ty env (#1 (V.overloadedOf ("patlit", span)))
    | A.PLazy p => patType env p
    | A.PBang p => patType env p
    | A.PParen p => patType env p
    | A.PView _ => V.ty env (#1 (V.overloadedOf ("view", span)))
    | A.POr (p :: _) => patType env p
    | A.PSig (p, _) => patType env p
    | A.PSeq [A.PA _, A.PO (A.ConOp c), A.PA _] => conType (env, c)
    | _ => raise Untyped ("a pattern at " ^ #file span ^ ":" ^ Int.toString (#start span))

  (* a primitive as a function of Core: its type lambda and parameters,
     applied *)
  fun primFunction (name, ty) =
    let
      val (ks, body) = peel ty
      fun params (Core.TFun (p, r)) = let val (ps, res) = params r in (p :: ps, res) end
        | params t = ([], t)
      val (ps, res) = params body
      val xs = List.map (fn _ => C.fresh "x") ps
      val call = (Core.Prim (name, List.map (Core.TVar o #1) ks, List.map Core.Var xs), res)
    in
      if null ks andalso null ps then call
      else C.lam (List.map Core.TyBinder ks @ ListPair.map Core.ValBinder (xs, ps), call)
    end

  (* con_tag and tag_con, PreludeRuntime's primitives of a data type's tags
     (D42): where they are used, the primitive itself, so that Core has it
     at the type of the use, whose table Core to Mid makes *)
  fun tagPrimitive key =
    let val n = V.nameOf key
    in
      if (n = "con_tag" orelse n = "tag_con") andalso key = V.libraryEntity ("v", "PreludeRuntime", n) then
        Option.map (fn {ty, ...} => V.toHaskell (primFunction (n, ty), #2 (V.global key))) (CorePrim.find n)
      else NONE
    end

  (* M25: the variables an existential constructor's scheme `s` binds
     beyond its type's `nparams` parameters, in Core's order
     (Core.existentials): as they first occur in its context and then its
     fields, one that neither has left out *)
  fun hiddenInCore (s : T.scheme, nparams) =
    let
      (* a polytype's context and body too (M26), as Core.freeTyVars has them *)
      fun leaves t =
        case T.repr t of
          T.TAp (a, b) => leaves a @ leaves b
        | T.TForall (_, ps, b) => List.concat (List.map leaves (List.concat (List.map #tys ps))) @ leaves b
        | t' => [t']
      fun fields t =
        case T.spine t of
          (T.TCon c, [a, b]) => if c = T.arrowCon then a :: fields b else []
        | _ => []
    in
      List.foldl (fn (t, acc) =>
                    case t of
                      T.TGen i => if i < nparams orelse List.exists (fn j => j = i) acc then acc else acc @ [i]
                    | _ => acc)
        [] (List.concat (List.map leaves (List.concat (List.map #tys (#ctx s)) @ fields (#ty s))))
    end

  (* M25: the types `tys` the checker gives the constructor of the key
     `key` (Core's `cname`) at a use, in Core's order: an existential
     constructor's hidden types the checker has in its `forall`'s order *)
  fun coreTys (key, cname, tys) =
    case (V.valueScheme key, C.conInfo cname) of
      (SOME s, SOME {params, ...}) =>
        if #vars s > length params then
          List.take (tys, length params) @ List.map (fn i => List.nth (tys, i)) (hiddenInCore (s, length params))
        else tys
    | _ => tys

  (* ---- Expressions ---- *)

  (* an expression the checker checked against a polytype (RankNTypes,
     the haskell2010 roadmap's M26), "gen" at it: System F's type lambda
     over the polytype's variables and its context's dictionaries *)
  fun exp (env, want) (e as A.E ({span, ...}, _)) : C.texp =
    let
      fun inner (env, want) =
        if null (V.records ("inst", span)) then exp0 (env, want) e else instantiated (env, e, exp0 (env, NONE) e)
      (* nested, outermost first, as the checker recorded them *)
      fun gens (env, want, r :: rest) = #2 (withSchemeBy (true, env, SOME r, fn (env', mono) => gens (env', SOME mono, rest)))
        | gens (env, want, []) = inner (env, want)
    in
      gens (env, want, List.filter (fn E.Binding _ => true | _ => false) (V.records ("gen", span)))
    end

  and exp0 (env, want) (e as A.E ({span, ...}, x)) : C.texp =
    case x of
      A.EVar n => variable (env, n)
    | A.ECon n => constructor (env, n)
    | A.ELit l => literal (env, l)
    | A.EApp _ => application (env, want, e)
    | A.ESeq [A.EA l, A.EO (A.ConOp c), A.EA r] => conApp (env, c, [l, r])
    | A.ESeq [A.EA l, A.EO (A.VarOp n), A.EA r] => applyTo (env, variable (env, n), [l, r])
    | A.ESeq [A.ENeg, A.EA a] =>
        let
          val (t, ds) = V.overloadedOf ("neg", span)
          val ct = V.ty env t
        in
          C.appAtoms (V.method env (V.prelude ("v", "negate"), [ct], [V.dict env (#2 (hd ds))]), [exp (env, SOME ct) a])
        end
    | A.ESeq _ => bug "a sequence fixity did not resolve"
    | A.ELam (ps, b) =>
        (case want of
           SOME t =>
             let val (ptys, r) = C.params (t, length ps)
             in lambda (env, ptys, SOME r, ps, b) end
         | NONE => lambda (env, List.map (patType env) ps, NONE, ps, b))
    | A.ELet (ds, b) => localBindings (env, ds, fn env' => exp (env', want) b)
    | A.EIf (c, t, f) => C.ifBool (exp (env, SOME boolTy) c, exp (env, want) t, exp (env, want) f)
    | A.ECase (s, alts) => caseOf (env, want, span, s, alts)
    | A.EDo ss => doBlock (env, want, span, ss)
    | A.ETuple es =>
        let
          val wants =
            case want of
              SOME t => (case Core.spine t of (_, args) => if length args = length es then List.map SOME args else List.map (fn _ => NONE) es)
            | NONE => List.map (fn _ => NONE) es
          val xs = ListPair.map (fn (a, w) => exp (env, w) a) (es, wants)
        in
          C.con (T.tupleCon (length es), List.map (C.lazyTy o #2) xs, xs)
        end
    | A.EParen a => exp (env, want) a
    (* `e @t`: the types are the variable's record's (TypeApplications) *)
    | A.ETyApp (a, _) => exp (env, want) a
    | A.EList es =>
        let
          val elemWant = case want of SOME t => (SOME (elemOf t) handle Untyped _ => NONE) | NONE => NONE
          val xs = List.map (exp (env, elemWant)) es
          val et = case (elemWant, xs) of
                     (SOME t, _) => t
                   | (NONE, (_, t) :: _) => C.lazyTy t
                   | (NONE, []) => raise Untyped ("an empty list at " ^ #file span ^ ":" ^ Int.toString (#start span))
          fun build [] = C.con ("[]", [et], [])
            | build (y :: rest) = C.con (":", [et], [y, build rest])
        in
          build xs
        end
    | A.EEnum (a, b, c) =>
        let
          val (t, ds) = V.overloadedOf ("enum", span)
          val ct = V.ty env t
          val (name, args) =
            case (b, c) of
              (NONE, NONE) => ("enumFrom", [a])
            | (SOME b, NONE) => ("enumFromThen", [a, b])
            | (NONE, SOME c) => ("enumFromTo", [a, c])
            | (SOME b, SOME c) => ("enumFromThenTo", [a, b, c])
        in
          C.appAtoms (V.method env (V.prelude ("v", name), [ct], [V.dict env (#2 (hd ds))]), List.map (exp (env, SOME ct)) args)
        end
    | A.EComp (a, qs) =>
        comprehension (env, case want of SOME t => (SOME (elemOf t) handle Untyped _ => NONE) | NONE => NONE, a, qs)
    | A.ELeftSec (a, q) =>
        (* (e op) = \x -> e op x, e bound once outside (3.5) *)
        C.atom (operator (env, q), fn (fa, ft) =>
          let val (ps, _) = C.params (ft, 2)
          in
            C.atom (exp (env, SOME (C.lazyTy (hd ps))) a, fn (va, vt) =>
              let val y = C.fresh "s" val yt = C.lazyTy (List.nth (ps, 1))
              in C.lam ([Core.ValBinder (y, yt)], C.appAtoms ((Core.Atom fa, ft), [(Core.Atom va, vt), C.var (y, yt)])) end)
          end)
    | A.ERightSec (q, a) =>
        (* (op e) = \x -> x op e *)
        C.atom (operator (env, q), fn (fa, ft) =>
          let val (ps, _) = C.params (ft, 2)
          in
            C.atom (exp (env, SOME (C.lazyTy (List.nth (ps, 1)))) a, fn (va, vt) =>
              let val y = C.fresh "s" val yt = C.lazyTy (hd ps)
              in C.lam ([Core.ValBinder (y, yt)], C.appAtoms ((Core.Atom fa, ft), [C.var (y, yt), (Core.Atom va, vt)])) end)
          end)
    | A.ERecCon (c, fs) => recordCon (env, c, fs)
    | A.ERecUpd (a, fs) => recordUpdate (env, span, a, fs)
    | A.ESig (a, _, _) =>
        let
          val {tys, dicts} = V.useOf span
        in
          case V.records ("sig", span) of
            E.Binding {scheme = {vars = [], ctx = [], ty}, ...} :: _ => exp (env, SOME (V.ty env ty)) a
          | (r as E.Binding _) :: _ =>
              let
                val v = C.fresh "sig"
                val (t, body) = withScheme (env, SOME r, fn (env', mono) => exp (env', SOME mono) a)
              in
                C.let_ (v, t, body, V.instantiate env (C.var (v, t), tys, dicts))
              end
          | _ => bug "an expression's signature with no record"
        end
    | _ => bug "an extension's form, which the renamer rewrites (HsRename)"

  and variable (env, n as A.Name ({span, ...}, {qual, name})) =
    let val {tys, dicts} = V.useOf span
    in
      if qual = "" then
        case V.lookup (env, name) of
          SOME (a, t) => V.instantiate env ((Core.Atom a, t), tys, dicts)
        | NONE => constructor (env, n)
      else
        let val key = V.valueKey n
        in
          if M.member (!leafKeys, key) then leaf (env, key, tys)
          else
            case tagPrimitive key of
              SOME f => V.instantiate env (f, tys, dicts)
            | NONE => V.instantiate env (V.global key, tys, dicts)
        end
    end

  (* a value of a leaf, whose Haskell type is forall a. a: at the type of
     its use, by its own type in Haskell's form *)
  and leaf (env, key, tys) =
    let
      val f = V.global key
      val (ks, body) = peel (#2 f)
    in
      if null ks then f
      else
        case (tys, V.matchType (body, List.map #1 ks, case tys of [t] => V.ty env t | _ => C.unitTy)) of
          ([_], SOME args) => C.app (f, List.map Core.TyArg args)
        | _ => bug ("the primitive " ^ V.coreName key ^ " used at a type of no instance of its own")
    end

  and constructor (env, n) =
    let
      val key = V.valueKey n
      val {tys, ...} = V.useOf (nameSpan n)
      val cname = V.conName key
      val ctys = List.map (V.ty env) (coreTys (key, cname, tys))
    in
      case C.conInfo cname of
        SOME {fields = [], ...} => C.con (cname, ctys, [])
      | SOME _ =>
          if null (C.existentialsOf cname) then C.app (V.global key, List.map Core.TyArg ctys)
          else
            (* M25: an existential constructor's context's dictionaries *)
            C.appAtoms (C.app (V.global key, List.map Core.TyArg ctys), List.map (V.dict env) (#dicts (V.useOf (nameSpan n))))
      | NONE => bug ("the constructor " ^ cname ^ " is not declared")
    end

  and operator (env, q) =
    case q of
      A.VarOp n => variable (env, n)
    | A.ConOp n => constructor (env, n)

  (* `negate e` at `t`, of which `num` is the Num dictionary: a negative
     literal of the value zero's (HsDsEnv.negativeZero) *)
  and negated (env, t, num, e) =
    C.appAtoms (V.method env (V.prelude ("v", "negate"), [V.ty env t], [V.dict env num]), [e])

  and literal (env, A.Lit ({span, ...}, l)) =
    case l of
      A.LInt (i, _) =>
        let
          val (t, ds) = V.overloadedOf ("lit", span)
          val num = #2 (hd ds)
        in
          case V.negativeZero l of
            SOME _ => negated (env, t, num, V.integerLit env (i, t, num))
          | NONE => V.integerLit env (i, t, num)
        end
    | A.LFloat text =>
        let
          val (t, ds) = V.overloadedOf ("lit", span)
          val frac = #2 (hd ds)
        in
          case V.negativeZero l of
            SOME (A.LFloat unsigned) =>
              negated (env, t, V.superDict env (frac, V.prelude ("t", "Fractional"), V.prelude ("t", "Num")),
                       V.rationalLit env (unsigned, t, frac))
          | _ => V.rationalLit env (text, t, frac)
        end
    | A.LChar (c, _) => (Core.Atom (Core.Lit (Core.LChar c)), Core.TEval (Core.TCon "Char"))
    | A.LString (cs, _) =>
        (case V.overloadedString ("lit", span) of
           SOME (t, [(_, d)]) => V.fromStringLit env (cs, t, d)
         | _ => V.stringLit cs)

  (* a function applied: its parameters' types are wanted of its arguments *)
  and applyTo (env, f, args) =
    let val (ptys, _) = C.params (#2 f, length args)
    in C.appAtoms (f, ListPair.map (fn (a, p) => exp (env, SOME (C.lazyTy p)) a) (args, ptys)) end

  and application (env, want, e) =
    let
      (* a part whose type the checker instantiated, a polytype that an
         application of a function of higher rank gave (M26), heads what
         is applied to it *)
      fun spine (f as A.E ({span, ...}, x), args) =
        if not (null args) andalso not (null (V.records ("inst", span))) then (f, args)
        else
          case x of
            A.EApp (g, a) => spine (g, a :: args)
          | A.EParen g => spine (g, args)
          | A.ETyApp (g, _) => spine (g, args)
          | _ => (f, args)
      val (head, args) = spine (e, [])
    in
      case head of
        A.E (_, A.ECon c) => conApp (env, c, args)
      | A.E (_, A.ELam (ps, b)) =>
          (* a lambda applied: its parameters' types are its arguments' *)
          let
            val xs = List.map (exp (env, NONE)) args
            val n = Int.min (length ps, length xs)
            val f = lambda (env, List.map (C.lazyTy o #2) (List.take (xs, n)) @ List.map (patType env) (List.drop (ps, n)),
                            NONE, ps, b)
          in
            C.appAtoms (f, xs)
          end
      | _ => applyTo (env, exp (env, NONE) head, args)
    end

  (* an expression's polytype instantiated where the checker recorded it,
     a `forall` at a time (M26) *)
  and instantiated (env, e, f) =
    List.foldl (fn (E.Use {tys, dicts}, f) => V.instantiate env (f, tys, dicts) | (_, f) => f) f
      (V.records ("inst", A.spanOfExp e))

  (* a constructor applied: saturated and with no strict field, the
     constructor itself; a newtype's, a cast; otherwise its function *)
  and conApp (env, c, args) =
    let
      val key = V.valueKey c
      val cname = V.conName key
      val {tys, ...} = V.useOf (nameSpan c)
      val ctys = List.map (V.ty env) (coreTys (key, cname, tys))
    in
      case C.conInfo cname of
        SOME {fields, tycon, ...} =>
          let
            val newtype = case C.tycon tycon of SOME (_, C.NewS _) => true | _ => false
            val fts = C.fieldsAt (cname, ctys)
          in
            if newtype andalso length args = 1 then
              C.cast (exp (env, SOME (hd fts)) (hd args), Core.apply (Core.TCon tycon, ctys))
            else if length args = length fields andalso not (List.exists (fn b => b) (C.forced cname)) then
              C.con (cname, ctys, ListPair.map (fn (a, f) => exp (env, SOME (C.lazyTy f)) a) (args, fts))
            else applyTo (env, constructor (env, c), args)
          end
      | NONE => bug ("the constructor " ^ cname ^ " is not declared")
    end

  and lambda (env, ptys, rwant, ps, b) =
    let
      val names = List.map (fn _ => C.fresh "p") ps
      val ptys = List.map C.lazyTy ptys
      val occs = ListPair.map (fn (n, t) => (Core.Var n, t)) (names, ptys)
      val m = Mt.clauses (env, occs, [(ps, fn (env', _) => exp (env', rwant) b)],
                          fn t => C.fail ("exn_pattern", "no match in a lambda", t))
    in
      C.lam (ListPair.map Core.ValBinder (names, ptys), m)
    end

  (* A `case` of no alternatives (EmptyCase): its scrutinee forced, through
     every newtype at its head, then a match that fails, at the type the
     checker gave the `case` where nothing wants one *)
  and caseOf (env, want, span, s, []) =
      let
        val t =
          case (want, V.records ("case", span)) of
            (SOME t, _) => t
          | (NONE, E.Mono ty :: _) => V.ty env ty
          | (NONE, _) => bug "a case of no alternatives and no type"
      in
        C.forceRep (exp (env, NONE) s, fn () => C.fail ("exn_pattern", "no match in a case", t))
      end
    | caseOf (env, want, _, s, alts) =
      let
        val scrut =
          exp (env, NONE) s
          handle Untyped _ =>
            (case List.mapPartial (fn A.Alt (_, p, _) => (SOME (patType env p) handle Untyped _ => NONE)) alts of
               t :: _ => exp (env, SOME t) s
             | [] => raise Untyped ("a case's scrutinee at " ^ #file (A.spanOfExp s) ^ ":" ^ Int.toString (#start (A.spanOfExp s))))
      in
        C.atom (scrut, fn (a, t) =>
          Mt.guarded (env, [(a, C.lazyTy t)],
                      List.map (fn A.Alt (_, p, r) => (([p], fn (env', fl) => rhs (env', want, r, fl)), arms (want, [p], r))) alts,
                      fn t => C.fail ("exn_pattern", "no match in a case", t)))
      end

  and rhs (env, want, A.Rhs (_, x), fl) =
    case x of
      A.Plain (e, w) => withWhere (env, w, fn env' => exp (env', want) e)
    | A.Guarded (gs, w) => withWhere (env, w, fn env' => guards (env', want, gs, fl))

  (* The arms of a clause's guards, as Sestoft's tree takes them at -O2
     (the haskell2010 roadmap's D14, C; `HsMatch.guarded`): a guard whose
     first qualifiers are `p <- v`, `v` a variable of the clause's
     patterns `ps` or of such a `p` before it and `p` a pattern the tree
     takes apart, an arm of those tests and the rest of the guard; the
     guards between such guards an arm of no test, as `rhs` makes them.
     NONE where no guard is such a guard, or where the clause has a
     `where`: its bindings are made once for all its guards, and an arm
     would make them again, each arm its own, so that what one guard
     forced the next would make again *)
  and arms (want, ps, A.Rhs (_, x)) =
    case x of
      A.Guarded (gs, w) =>
        if isSome w then NONE
        else
          let
            fun varOf (A.E (_, A.EVar n)) = SOME n
              | varOf (A.E (_, A.EParen e)) = varOf e
              | varOf _ = NONE
            (* a guard's tests and its other qualifiers, `known` the variables
               a test may take *)
            fun tests (known, qs) =
              case qs of
                A.S (_, A.SBind (p, x)) :: rest =>
                  (case varOf x of
                     SOME v =>
                       if List.exists (fn k => k = nameText v) known andalso Mt.takes p then
                         let val (ts, qs') = tests (List.map nameText (Mt.variables p) @ known, rest)
                         in ((v, p) :: ts, qs') end
                       else ([], qs)
                   | NONE => ([], qs))
              | _ => ([], qs)
            val known = List.map nameText (List.concat (List.map Mt.variables ps))
            fun arm (ts, gs) = (ts, fn (env', fl) => withWhere (env', w, fn env'' => guards (env'', want, gs, fl)))
            fun plain [] = []
              | plain run = [arm ([], List.rev run)]
            fun go (run, gs) =
              case gs of
                [] => plain run
              | (g as A.Guard (ann, qs, e)) :: more =>
                  case tests (known, qs) of
                    ([], _) => go (g :: run, more)
                  | (ts, qs') => plain run @ arm (ts, [A.Guard (ann, qs', e)]) :: go ([], more)
            val result = go ([], gs)
          in
            if List.exists (fn (ts, _) => not (null ts)) result then SOME result else NONE
          end
    | _ => NONE

  (* A guarded right-hand side, its guards in order, the last falling to
     `fl`, what the clause falls to (an atom where a match made it). A
     guard of one boolean, Haskell 98's only guard, is an `if`, as before.
     Haskell 2010's guard of qualifiers (3.13) is 3.17.3's rules (s) to (v)
     after Erwig and Peyton Jones: its qualifiers left to right, each that
     can fail falling to what the guard falls to, which is bound once, a
     lazy `let` (rule (c)'s `y`), so that none is copied: the guards after
     it, or the clause's own failure *)
  and guards (env, want, gs, fl) =
    case gs of
      [] => fl
    | A.Guard (_, [A.S (_, A.SExp g)], e) :: rest =>
        C.ifBool (exp (env, SOME boolTy) g, exp (env, want) e, guards (env, want, rest, fl))
    | A.Guard (_, qs, e) :: rest =>
        let val body = fn env' => exp (env', want) e
        in
          case (rest, fl) of
            ([], (Core.Atom _, _)) => quals (env, qs, body, fl)
          | _ =>
              let
                val f = C.fresh "fail"
                val (b, t) = quals (env, qs, body, (Core.Atom (Core.Var f), C.unitTy))
              in
                if C.mentions (f, b) then C.let_ (f, t, guards (env, want, rest, fl), (b, t)) else (b, t)
              end
        end

  (* a guard's qualifiers, each in the scope of those before it, then `k`;
     `fl` where one fails: a boolean false, a pattern that does not match
     its value (matched in the Report's way, whatever the order of a
     function's clauses), and `let` never *)
  and quals (env, qs, k, fl) =
    case qs of
      [] => k env
    | A.S (_, A.SExp g) :: rest => C.ifBool (exp (env, SOME boolTy) g, quals (env, rest, k, fl), fl)
    | A.S (_, A.SLet ds) :: rest => localBindings (env, ds, fn env' => quals (env', rest, k, fl))
    | A.S (_, A.SBind (p, x)) :: rest =>
        let val xe = exp (env, NONE) x handle Untyped _ => exp (env, SOME (patType env p)) x
        in C.atom (xe, fn (a, t) => Mt.pattern (env, (a, C.lazyTy t), p, fn env' => quals (env', rest, k, fl), fl)) end

  and withWhere (env, NONE, k) = k env
    | withWhere (env, SOME ds, k) = localBindings (env, ds, k)

  (* 3.14 *)
  and doBlock (env, want, span, ss) =
    let
      val monad =
        case V.records ("do", span) of
          E.Overloaded {ty, dicts = (_, d) :: _} :: _ => SOME (ty, d)
        | _ => NONE
      fun monadOf () = case monad of SOME m => m | NONE => bug "a do with no Monad"
      fun argOf t = case C.lazyTy t of Core.TApp (_, a) => a | t' => bug ("an action of " ^ CoreText.showTy t')
      fun go (env, ss) =
        case ss of
          [A.S (_, A.SExp e)] => exp (env, want) e
        | A.S (_, A.SExp e) :: rest =>
            let
              val (m, d) = monadOf ()
              val cm = V.ty env m
              val x = exp (env, NONE) e
              val y = go (env, rest)
            in
              C.appAtoms (V.method env (V.prelude ("v", ">>"), [cm, argOf (#2 x), argOf (#2 y)], [V.dict env d]), [x, y])
            end
        | A.S (_, A.SBind (p, e)) :: rest =>
            let
              val (m, d) = monadOf ()
              val cm = V.ty env m
              val x = exp (env, NONE) e handle Untyped _ => exp (env, SOME (Core.TApp (cm, patType env p))) e
              val a = argOf (#2 x)
              val y = C.fresh "ok"
              val ok =
                C.lam ([Core.ValBinder (y, a)],
                       Mt.clauses (env, [(Core.Var y, a)], [([p], fn (env', _) => go (env', rest))],
                                   fn t => C.appAtoms (V.method env (V.prelude ("v", "fail"), [cm, argOf t], [V.dict env d]),
                                                       [V.stringLit (List.map Char.ord (explode "pattern match failure in do expression"))])))
              val b = argOf (#2 (C.app (ok, [Core.ValArg (Core.Var y)])))
            in
              C.appAtoms (V.method env (V.prelude ("v", ">>="), [cm, a, b], [V.dict env d]), [x, ok])
            end
        | A.S (_, A.SLet ds) :: rest => localBindings (env, ds, fn env' => go (env', rest))
        | [] => bug "a do whose last statement is no expression"
    in
      go (env, ss)
    end

  (* 3.11, by Wadler's translation (GHC's deListComp): the list is built
     onto a tail, and a generator is a local recursive function over its
     list, with no concatMap. The tail is made at the element type, which
     the inner comprehension gives once it is made, so that nothing is
     desugared twice *)
  and comprehension (env, elemWant, e, qs) =
    onto (env, elemWant, e, qs, fn t => C.con ("[]", [t], []))

  and onto (env, elemWant, e, qs, tail : Core.ty -> C.texp) : C.texp =
    case qs of
      [] =>
        let
          val x = exp (env, elemWant) e
          val t = C.lazyTy (#2 x)
        in
          C.con (":", [t], [x, tail t])
        end
    | A.S (_, A.SExp b) :: rest =>
        let
          val test = exp (env, SOME boolTy) b
          val r = onto (env, elemWant, e, rest, tail)
        in
          C.ifBool (test, r, tail (elemOf (#2 r)))
        end
    | A.S (_, A.SLet ds) :: rest => localBindings (env, ds, fn env' => onto (env', elemWant, e, rest, tail))
    | A.S (_, A.SBind (p, l)) :: rest =>
        (* letrec h = \u1 -> case u1 of [] -> tail
                                       u2 : u3 -> case u2 of p -> rest onto h u3
                                                             _ -> h u3
           in h l *)
        let
          val lx = exp (env, NONE) l handle Untyped _ => exp (env, SOME (listTy (patType env p))) l
          val a = elemOf (#2 lx)
          val la = listTy a
          val h = C.fresh "h"
          val u1 = C.fresh "u"
          val u2 = C.fresh "f"
          val u3 = C.fresh "f"
          fun call (u, t) = C.app (C.var (h, Core.lamTy ([Core.ValBinder (u1, la)], listTy t)), [Core.ValArg (Core.Var u)])
          val (cons, ct) =
            Mt.clauses (env, [(Core.Var u2, a)],
                        [([p], fn (env', _) => onto (env', elemWant, e, rest, fn t => call (u3, t)))],
                        fn t => call (u3, elemOf t))
          val b = elemOf ct
          val body =
            C.lam ([Core.ValBinder (u1, la)],
                   (Core.Case (Core.Atom (Core.Var u1), C.fresh "c",
                               [Core.AltCon ("[]", [], #1 (tail b)), Core.AltCon (":", [u2, u3], cons)]),
                    C.lazyTy ct))
        in
          C.letrec ([(h, #2 body, body)], C.force (lx, fn (v, _) => call (v, b)))
        end

  (* 3.15.2: C {bs}, a field not given undefined *)
  and recordCon (env, c, fs) =
    let
      val key = V.valueKey c
      val cname = V.conName key
      val {tys, ...} = V.useOf (nameSpan c)
      val ctys = List.map (V.ty env) (coreTys (key, cname, tys))
      val fts = C.fieldsAt (cname, ctys)
      val fieldKeys = V.fieldsOf key
      val values =
        ListPair.map
          (fn (fk, ft) =>
             case List.find (fn (f, _) => fk <> "" andalso V.valueKey f = fk) fs of
               SOME (_, e) => exp (env, SOME (C.lazyTy ft)) e
             | NONE => C.fail ("exn_error", "missing field in a record's construction", C.lazyTy ft))
          (fieldKeys, fts)
      val tycon = case C.conInfo cname of SOME {tycon, ...} => tycon | NONE => bug "a record's constructor"
    in
      case C.tycon tycon of
        SOME (_, C.NewS _) => C.cast (hd values, Core.apply (Core.TCon tycon, ctys))
      | _ =>
          if List.exists (fn b => b) (C.forced cname) then C.appAtoms (constructor (env, c), values)
          else C.con (cname, ctys, values)
    end

  (* 3.15.3: e {bs}, of the type the checker gave it, so that a parameter no
     updated field has is the checker's, kept or changed (the haskell2010
     roadmap's D46); where it gave none, of the fields' new values *)
  and recordUpdate (env, span, a, fs) =
    let
      val x = exp (env, NONE) a
      val (tycon, tin) = case C.dataArgs (#2 x) of SOME r => r | NONE => bug "an update of no record"
      val given =
        case V.records ("update", span) of
          E.Mono ty :: _ =>
            (case C.dataArgs (V.ty env ty) of
               SOME (c, ts) => if c = tycon then SOME ts else NONE
             | NONE => NONE)
        | _ => NONE
    in
      case (C.unfold (#2 x), fs) of
        (* a newtype's field updated: the new value cast, since matching the
           old one forces nothing (3.15.3, rules (k), (l)) *)
        (SOME _, [(_, e)]) =>
          let
            val v = exp (env, NONE) e
            val k = case getOpt (M.find (!tyconCons, tycon), []) of k :: _ => k | [] => bug "a newtype's constructor"
            val {params, fields, ...} = valOf (C.conInfo (V.conName k))
            val names = List.map #1 params
            val inField = Core.freeTyVars (hd fields)
            val tout =
              case given of
                SOME ts => ts
              | NONE =>
                  case V.matchType (hd fields, names, C.lazyTy (#2 v)) of
                    SOME ts => ListPair.map (fn ((n, u), w) => if List.exists (fn m => m = n) inField then u else w)
                                            (ListPair.zip (names, ts), tin)
                  | NONE => tin
          in
            C.cast (v, Core.apply (Core.TCon tycon, tout))
          end
      | _ => recordUpdateData (env, x, tycon, tin, given, fs)
    end

  and recordUpdateData (env, x, tycon, tin, given, fs) =
    let
      val updated = List.map (fn (f, _) => V.valueKey f) fs
      val values = List.map (fn (_, e) => exp (env, NONE) e) fs
      val cons = getOpt (M.find (!tyconCons, tycon), [])
      val candidates = List.filter (fn k => List.all (fn u => List.exists (fn f => f = u) (V.fieldsOf k)) updated) cons
      val (params, _) = case C.tycon tycon of SOME p => p | NONE => bug "a record's type"
      val pnames = List.map #1 params
      (* a parameter that a field not updated has keeps its type *)
      fun keptIn k =
        let
          val {fields, ...} = valOf (C.conInfo (V.conName k))
        in
          List.concat (ListPair.map (fn (fk, ft) => if List.exists (fn u => u = fk) updated then [] else Core.freeTyVars ft)
                         (V.fieldsOf k, fields))
        end
      val kept = List.concat (List.map keptIn candidates)
      fun fromUpdates p =
        List.foldl
          (fn ((u, (_, vt)), found) =>
             case found of
               SOME t => SOME t
             | NONE =>
                 case List.find (fn k => List.exists (fn f => f = u) (V.fieldsOf k)) candidates of
                   SOME k =>
                     let
                       val {fields, ...} = valOf (C.conInfo (V.conName k))
                       val i = #2 (valOf (List.find (fn (f, _) => f = u) (ListPair.zip (V.fieldsOf k, List.tabulate (length fields, fn i => i)))))
                     in
                       case V.matchType (List.nth (fields, i), [p], C.lazyTy vt) of
                         SOME [t] => SOME t
                       | _ => NONE
                     end
                 | NONE => NONE)
          NONE (ListPair.zip (updated, values))
      val tout =
        case given of
          SOME ts => ts
        | NONE => ListPair.map (fn (p, t) => if List.exists (fn q => q = p) kept then t else getOpt (fromUpdates p, t)) (pnames, tin)
      val resultTy = Core.apply (Core.TCon tycon, tout)
    in
      C.atom (x, fn (xa, xt) =>
        C.atoms (values, fn vs =>
          C.caseCon (xa, xt,
                     List.map (fn k =>
                                 (V.conName k,
                                  fn fields =>
                                    C.con (V.conName k, tout,
                                           ListPair.map (fn (fk, (f, ft)) =>
                                                           case List.find (fn (u, _) => u = fk) (ListPair.zip (updated, vs)) of
                                                             SOME (_, (va, vt)) => (Core.Atom va, vt)
                                                           | NONE => C.var (f, ft))
                                             (V.fieldsOf k, fields))))
                       candidates,
                     SOME (C.fail ("exn_error", "Update error", resultTy)))))
    end

  (* ---- Bindings ---- *)

  (* a binding's value: a type lambda over its scheme's variables and a
     lambda over its dictionaries, the body made at its monotype *)
  and withScheme (env, r, mk : V.env * Core.ty -> C.texp) : Core.ty * C.texp = withSchemeBy (false, env, r, mk)

  (* the same, its lambda eta-expanded by etaTyped where `eta` (M26: an
     expression checked against a polytype) *)
  and withSchemeBy (eta, env, r, mk : V.env * Core.ty -> C.texp) : Core.ty * C.texp =
    case r of
      SOME (E.Binding {scheme, params}) =>
        let
          val (t, ks) = V.scheme env scheme
          val env1 = V.bindTypes (env, ks)
          val dts = List.map (V.predTy env1) (#ctx scheme)
          val () = if length dts = length params then () else bug "a binding's dictionaries and its context differ"
          val env2 = ListPair.foldl (fn (p, dt, e) => V.bind (e, p, Core.Var p, dt)) env1 (params, dts)
          val mono = V.ty env1 (#ty scheme)
          val body = mk (env2, mono)
          val binders = List.map Core.TyBinder ks @ ListPair.map Core.ValBinder (params, dts)
        in
          (t, C.lam (if eta then etaTyped (binders, body) else (binders, body)))
        end
    | SOME (E.Mono t) => let val ct = V.ty env t in (ct, mk (env, ct)) end
    | _ => bug "a binder with no record"

  (* a function's clauses: one lambda, its parameters matched (4.4.3.1);
     a `forall` among its parameters' types (M26) a type lambda over the
     variables the checker made rigid there, for all the clauses, and a
     lambda over its context's dictionaries, as `gens` records them in
     order ("genat") *)
  and functionBody (env, fty, clauses, what, gens) =
    let
      val k = length (funArgs (#1 (hd clauses)))
      fun walk (env, t, n, gens, acc) =
            let
              (* the polytype "genat" records here: its variables and its
                 dictionaries bound *)
              fun polytype (scheme, params, rest) =
                let
                  val (_, ks) = V.scheme env scheme
                  val env1 = V.bindTypes (env, ks)
                  val dts = List.map (V.predTy env1) (#ctx scheme)
                  val () = if length dts = length params then () else bug "a polytype's dictionaries and its context differ"
                  val env2 = ListPair.foldl (fn (p, dt, e) => V.bind (e, p, Core.Var p, dt)) env1 (params, dts)
                in
                  walk (env2, V.ty env1 (#ty scheme), n, rest,
                        List.revAppend (List.map (fn kb => (NONE, Core.TyBinder kb)) ks
                                        @ ListPair.map (fn (p, dt) => (NONE, Core.ValBinder (p, dt))) (params, dts), acc))
                end
              fun parameter () =
                if n = 0 then (env, List.rev acc, t)
                else
                let
                  val (p, r) = case C.params (t, 1) of ([p], r) => (C.lazyTy p, r) | _ => bug "a parameter"
                  val x = C.fresh "a"
                in
                  walk (env, r, n - 1, gens, (SOME (x, p), Core.ValBinder (x, p)) :: acc)
                end
            in
              case (Core.stripEval t, gens) of
                (Core.TForall _, E.Binding {scheme, params} :: rest) => polytype (scheme, params, rest)
                (* a context with no `forall` of its own (T3692's `Bar a =>
                   a`): Core's function of its dictionaries *)
              | (Core.TFun (d, _), E.Binding {scheme, params} :: rest) =>
                  (case (#2 (V.scheme env scheme), #ctx scheme) of
                     ([], q :: _) => if Core.equalTy (Core.stripEval d, V.predTy env q) then polytype (scheme, params, rest)
                                     else parameter ()
                   | _ => parameter ())
              | _ => parameter ()
            end
      val (env, binders, rty) = walk (env, fty, k, List.filter (fn E.Binding _ => true | _ => false) gens, [])
      val occs = List.mapPartial (fn (SOME (x, p), _) => SOME (Core.Var x, p) | _ => NONE) binders
      val rows =
        List.map (fn (lhs, r) => ((funArgs lhs, fn (env', fl) => rhs (env', SOME rty, r, fl)), arms (SOME rty, funArgs lhs, r)))
          clauses
      val m = Mt.guarded (env, occs, rows, fn t => C.fail ("exn_pattern", "no match in " ^ what, t))
    in
      C.lam (etaTyped (List.map #2 binders, m))
    end

  (* the definitions of a binding: each name of Core it binds, its type,
     `NONE` for the type its value has once made, and how its value is made
     in a scope; with the Haskell names it binds and what they are in
     Core *)
  and definitions (env, b, coreOf) = definitionsWith (env, b, coreOf, fn r => r)

  (* the same, a binder's record changed by `adjust` *)
  and definitionsWith (env, b, coreOf : A.name -> string, adjust : E.record option -> E.record option) =
    case b of
      FunB {name, clauses} =>
        let
          val r = adjust (V.bindOf (nameSpan name))
          val t = recordType (env, r)
          val x = coreOf name
        in
          ([(x, SOME t, fn env' => #2 (withScheme (env', r, fn (env'', mono) => functionBody (env'', mono, clauses, nameText name,
                                                                                                 V.records ("genat", nameSpan name)))))],
           [(name, x, t)])
        end
    | PatB {pat, rhs = r, ...} =>
        case simpleVar pat of
          SOME v =>
            let
              val rec_ = adjust (V.bindOf (nameSpan v))
              val t = recordType (env, rec_)
              val x = coreOf v
            in
              ([(x, SOME t, fn env' => #2 (withScheme (env', rec_, fn (env'', mono) =>
                                                         rhs (env'', SOME mono, r,
                                                              C.fail ("exn_pattern", "unmatched pattern", mono)))))],
               [(v, x, t)])
            end
        | NONE => patternBinding (env, pat, r, coreOf, banged pat)

  (* a pattern binding that is not simple: the value once, and each
     variable a lazy match of the pattern against it (3.12, rule (d)); the
     variables the checker generalised, by a type lambda over the
     variables of all of them, and under NoMonomorphismRestriction a lambda
     over the group's dictionaries, one context for all its variables
     (R21; the haskell2010 roadmap's M27). The value's type is its
     right-hand side's, since a wildcard of the pattern says nothing of it,
     and is known once the value is made, before its variables are. One of
     two variables or
     more and no type variable takes the tuple form instead (the roadmap's
     D17, C): its value the tuple of the variables' components, made once,
     and each variable its selector, marked for the collector, which gives
     a selector's field once the tuple is evaluated (Wadler 1987). A strict
     one, `!p = e` (BangPatterns), takes rule (d)'s form alone, its value
     first: its group matches that value against p before its body
     (localBindings) *)
  and patternBinding (env, pat, r, coreOf, strict) =
    let
      val vars = Mt.variables pat
      val records = List.map (fn v => V.bindOf (nameSpan v)) vars
      (* a variable of a polymorphic field (M26): no tuple holds it, nor a
         field's selector, rule (d) *)
      val polytyped =
        List.exists (fn SOME (E.Binding {scheme = {ty, ...}, ...}) => T.hasForall ty
                      | SOME (E.Mono t) => T.hasForall t
                      | _ => false) records
      val gvars =
        List.foldl (fn (E.Binding {scheme = {vars, ...}, ...}, acc) => acc @ List.filter (fn a => not (List.exists (fn b => b = a) acc)) vars
                     | (_, acc) => acc) [] (List.mapPartial (fn x => x) records)
      (* M27: the group's context and dictionaries, every variable's *)
      val (dctx, dparams) =
        case List.find (fn SOME (E.Binding {params = _ :: _, ...}) => true | _ => false) records of
          SOME (SOME (E.Binding {scheme = {ctx, ...}, params})) => (ctx, params)
        | _ => ([], [])
      (* the value's name, after its first variable's: so that one of the
         top level is named the same whatever was made before it *)
      val tname = case vars of v :: _ => "%pat:" ^ coreOf v | [] => C.fresh "pat"
      val made : Core.ty option ref = ref NONE
      val value : C.texp option ref = ref NONE
      fun valueDef env' =
        case !value of
          SOME v => v
        | NONE => let val v = makeValue env' in value := SOME v; v end
      and makeValue env' =
        let
          val envG = V.bindTypes (env', List.map (fn a => (a, Core.Star)) gvars)
          val dts = List.map (V.predTy envG) dctx
          val envD = ListPair.foldl (fn (p, dt, e) => V.bind (e, p, Core.Var p, dt)) envG (dparams, dts)
          val want = SOME (patType envD pat) handle Untyped _ => NONE
          val f = C.fresh "fail"
          val (body, bt) = rhs (envD, want, r, (Core.Atom (Core.Var f), C.unitTy))
          val pt = C.lazyTy bt
          val value =
            if C.mentions (f, body) then C.let_ (f, pt, C.fail ("exn_pattern", "unmatched pattern", pt), (body, bt))
            else (body, bt)
          val ks = C.inferKinds (gvars, fn _ => NONE, [pt])
          val binders = List.map Core.TyBinder ks @ ListPair.map Core.ValBinder (dparams, dts)
        in
          made := SOME (Core.lamTy (binders, pt));
          C.lam (binders, value)
        end
      fun varDef (v, rec_) =
        let
          val t = recordType (env, rec_)
          val x = coreOf v
          fun mk env' =
            #2 (withScheme (env', rec_, fn (env'', mono) =>
              let
                (* the value made first, where a variable is reached first *)
                val tt = case !made of
                           SOME tt => tt
                         | NONE => (ignore (valueDef env'); valOf (!made))
                val inst = List.map (fn a => V.ty env'' (T.TRigid {id = 0, name = a})) gvars
                (* M27: its own dictionaries, the group's *)
                val dicts = case rec_ of SOME (E.Binding {params, ...}) => params | _ => []
                val value = C.app (C.var (tname, tt), List.map Core.TyArg inst @ List.map (Core.ValArg o Core.Var) dicts)
                (* M26: a variable of a polymorphic field, a type lambda
                   whose match gives the field at its types *)
                val shape = polyShape mono
                val leaf = case shape of SOME {leaf, ...} => leaf | NONE => (fn e => e)
                val failTy = case shape of SOME {result, ...} => result | NONE => mono
                val made =
                  C.atom (value, fn occ =>
                    C.atom (C.fail ("exn_pattern", "irrefutable pattern failed", failTy), fn (fa, ft) =>
                      Mt.pattern (env'', occ, pat,
                                  fn env3 => (case V.lookup (env3, nameText v) of
                                                SOME (a, at) => leaf (Core.Atom a, at)
                                              | NONE => bug "a pattern binding's variable"),
                                  (Core.Atom fa, ft))))
              in
                case shape of SOME {binders, ...} => C.lam (binders, made) | NONE => made
              end))
        in
          ((x, SOME t, mk), (v, x, t))
        end
      val vs = ListPair.map varDef (vars, records)
      fun tupleBinding () =
        let
          val n = length vars
          val vts = List.map (fn rec_ => recordType (env, rec_)) records
          val tup = T.tupleCon n
          val tupleTy = Core.apply (Core.TCon tup, vts)
          val names = List.map coreOf vars
          val sel = ListPair.zip (names, vts)
          fun found env3 v =
            case V.lookup (env3, nameText v) of
              SOME (a, at) => (Core.Atom a, at)
            | NONE => bug "a pattern binding's variable"
          val () = pendingMarks := (Core.Var tname, tupleTy, ListPair.map (fn (i, (x, xt)) => (i, x, xt)) (List.tabulate (n, fn i => i), sel))
                                   :: !pendingMarks
          fun tupleDef env' =
            if Mt.plainTuple pat then valueDef env'
            else
              C.atom (valueDef env', fn occ =>
                C.atom (C.fail ("exn_pattern", "irrefutable pattern failed", tupleTy), fn (fa, ft) =>
                  Mt.pattern (env', occ, pat, fn env3 => C.con (tup, vts, List.map (found env3) vars), (Core.Atom fa, ft))))
        in
          ((tname, SOME tupleTy, tupleDef)
           :: List.tabulate (n, fn i => (List.nth (names, i), SOME (List.nth (vts, i)), fn _ => Mt.selector (tname, tupleTy, sel, i))),
           ListPair.map (fn (v, (x, t)) => (v, x, t)) (vars, sel))
        end
      (* one variable, of a field of the value of a variable y, which may be
         evaluated elsewhere: that field's selector of y, marked for the
         collector (D17's C for one variable); y's monomorphic type the
         field's data type *)
      fun fieldOfVariable () =
        if polytyped then NONE else
        case (vars, records, gvars, Mt.oneField pat, plainVariable r) of
          ([v], [rec_], [], SOME (k, i), SOME y) =>
            (case V.lookup (env, nameText y) of
               SOME (ya as Core.Var _, yt) =>
                 (case (C.dataArgs yt, C.conInfo k) of
                    (SOME (tc, _), SOME {tycon, ...}) =>
                      if tc <> tycon then NONE
                      else
                        let
                          val t = recordType (env, rec_)
                          val x = coreOf v
                          val ot = C.lazyTy yt
                          val () = pendingMarks := (ya, ot, [(i, x, t)]) :: !pendingMarks
                        in
                          SOME ([(x, SOME t, fn _ => Mt.field (ya, ot, k, i))], [(v, x, t)])
                        end
                  | _ => NONE)
             | _ => NONE)
        | _ => NONE
      (* one the checker generalised, of two variables or more, local (D17's
         C for a generalised binding): the tuple of the variables' components
         a type lambda over gvars, one suspension at every type as the value
         is, and each variable its selector at its own types, a case of the
         tuple at them, marked; one of the top level, whose CAFs no mark
         reaches, or overloaded, stays rule (d); and every one without
         --selectors=generalised (generalisedSelectors) *)
      fun generalisedTuple () =
        let
          val n = length vars
          val tup = T.tupleCon n
          val envG = V.bindTypes (env, List.map (fn a => (a, Core.Star)) gvars)
          fun monoOf (SOME (E.Binding {scheme = {ty, ...}, params = []})) = SOME (V.ty envG ty)
            | monoOf (SOME (E.Mono t)) = SOME (V.ty envG t)
            | monoOf _ = NONE
          val monos = List.mapPartial monoOf records
        in
          if length monos <> n then NONE
          else
            let
              val tupleMono = Core.apply (Core.TCon tup, monos)
              val ks = C.inferKinds (gvars, fn _ => NONE, [tupleMono])
              val tupleTy = List.foldr (fn ((a, k), t) => Core.TForall (a, k, t)) tupleMono ks
              val plain = Mt.plainTuple pat
              val tupName = if plain then tname else "%tup:" ^ coreOf (hd vars)
              val names = List.map coreOf vars
              val vts = List.map (fn rec_ => recordType (env, rec_)) records
              val () = pendingMarks := (Core.Var tupName, tupleTy, List.tabulate (n, fn i => (i, List.nth (names, i), List.nth (vts, i))))
                                       :: !pendingMarks
              fun found env3 v =
                case V.lookup (env3, nameText v) of
                  SOME (a, at) => (Core.Atom a, at)
                | NONE => bug "a pattern binding's variable"
              (* the value matched once, at gvars, where the pattern is no
                 tuple of variables, whose value is the tuple already *)
              fun tupleDef env' =
                let
                  val _ = valueDef env'
                  val envT = V.bindTypes (env', ks)
                  val tt = valOf (!made)
                  val at = C.app (C.var (tname, tt), List.map (Core.TyArg o Core.TVar o #1) ks)
                in
                  C.lam (List.map Core.TyBinder ks,
                         C.atom (at, fn occ =>
                           C.atom (C.fail ("exn_pattern", "irrefutable pattern failed", tupleMono), fn (fa, ft) =>
                             Mt.pattern (envT, occ, pat, fn env3 => C.con (tup, monos, List.map (found env3) vars), (Core.Atom fa, ft)))))
                end
              (* the i-th variable: field i of the tuple at its own types, the
                 others' at what rule (d) gives them *)
              fun selectorDef i env' =
                #2 (withScheme (env', List.nth (records, i), fn (env'', _) =>
                  let
                    val inst = List.map (fn (a, _) => V.ty env'' (T.TRigid {id = 0, name = a})) ks
                    val fts = case C.dataArgs (C.instantiate (tupleTy, inst)) of
                                SOME (_, args) => C.fieldsAt (tup, args)
                              | NONE => bug "a generalised binding's tuple"
                    val fnames = List.map (fn _ => C.fresh "f") fts
                  in
                    (Core.Case (Core.App (Core.Atom (Core.Var tupName), List.map Core.TyArg inst), C.fresh "c",
                                [Core.AltCon (tup, fnames, Core.Atom (Core.Var (List.nth (fnames, i))))]),
                     C.lazyTy (List.nth (fts, i)))
                  end))
              val tupleDefs = if plain then [(tname, SOME tupleTy, valueDef)]
                              else [(tname, NONE, valueDef), (tupName, SOME tupleTy, tupleDef)]
            in
              SOME (tupleDefs @ List.tabulate (n, fn i => (List.nth (names, i), SOME (List.nth (vts, i)), selectorDef i)),
                    ListPair.map (fn (v, (x, t)) => (v, x, t)) (vars, ListPair.zip (names, vts)))
            end
        end
    in
      if strict then ((tname, NONE, valueDef) :: List.map #1 vs, List.map #2 vs)
      else if Mt.tupleForm (length vars) andalso null gvars andalso not polytyped then tupleBinding ()
      else
        case (if Mt.tupleForm (length vars) andalso !localGroup andalso !generalisedSelectors andalso not polytyped then generalisedTuple ()
              else NONE) of
          SOME made => made
        | NONE =>
            case fieldOfVariable () of
              SOME made => made
            | NONE => ((tname, NONE, valueDef) :: List.map #1 vs, List.map #2 vs)
    end

  (* a strict binding's value, the Core name x of type t (BangPatterns'
     `!p = e`, SPLIT-STRICT of GHC's guide), matched against p before body:
     one the checker generalised at `()` for each of its types (a type
     argument of another kind, and it is left unforced) *)
  and strictly (env, pat, (x, t), (body, bt)) =
    let
      fun peel (Core.TForall (_, Core.Star, b), n) = peel (b, n + 1)
        | peel (Core.TForall _, _) = NONE
        | peel (_, n) = SOME n
    in
      case peel (C.lazyTy t, 0) of
        NONE => (body, bt)
      | SOME n =>
          let val value = C.var (x, C.lazyTy t)
              val value = if n = 0 then value else C.app (value, List.tabulate (n, fn _ => Core.TyArg C.unitTy))
          in
            C.atom (value, fn occ =>
              C.atom (C.fail ("exn_pattern", "irrefutable pattern failed", C.lazyTy bt), fn (fa, ft) =>
                Mt.pattern (env, occ, pat, fn _ => (body, bt), (Core.Atom fa, ft))))
          end
    end

  (* a group of local declarations (3.12, 4.5.1): by dependency, a `let`
     for each binding that names none of its group, a `letrec` for each
     group that does; a strict binding (BangPatterns' `!p = e`) matched
     before what its group scopes over, and one that binds no variable,
     which no other names, after all of them *)
  and localBindings (env, ds, k) =
    let
      val all = collect ds
      val bs = List.filter (fn b => not (null (bindingNames b))) all
      val nameless = List.filter (fn b as PatB {pat, ...} => null (bindingNames b) andalso banged pat | _ => false) all
      fun strictOf (PatB {pat, ...}, (defs, _)) = if banged pat then SOME (pat, #1 (hd defs)) else NONE
        | strictOf _ = NONE
      (* each strict binding's value matched before body, the first outermost *)
      fun forced (env, strict, values, body) =
        List.foldr (fn ((pat, x), b) =>
                      case List.find (fn (y, _, _) => y = x) values of
                        SOME (_, t, _) => strictly (env, pat, (x, t), b)
                      | NONE => bug "a strict binding's value")
                   body strict
      val byKey = List.foldl (fn (b, m) => List.foldl (fn (n, m) => M.insert (m, V.valueKey n, b)) m (bindingNames b)) M.empty bs
      fun first b = V.valueKey (hd (bindingNames b))
      val keys = List.map first bs
      fun deps key =
        case M.find (byKey, key) of
          SOME b => List.mapPartial (fn v => Option.map first (M.find (byKey, v))) (freeVars b)
        | NONE => []
      val groups = sccsByOrder (keys, deps)
      fun bindGroup (env, g, k) =
        let
          val members = List.map (fn key => valOf (M.find (byKey, key))) g
          val recursive = length g > 1 orelse List.exists (fn d => d = hd g) (deps (hd g))
          val () = pendingMarks := []
          val () = localGroup := true
          val parts = List.map (fn b => definitions (env, b, nameText)) members
          val () = localGroup := false
          val marking = !pendingMarks
          val defs = List.concat (List.map #1 parts)
          val binds = List.concat (List.map #2 parts)
          val envB = List.foldl (fn ((n, x, t), e) => V.bind (e, nameText n, Core.Var x, t)) env binds
          (* a pattern binding's own value is a name of Core's alone *)
          val envR = if recursive then envB else env
          val scope = k envB
          (* in order: a pattern binding's value before its variables *)
          fun made scope = List.map (fn (x, t, mk) => let val e = mk scope in (x, getOpt (t, C.lazyTy (#2 e)), e) end) defs
          val values = made (if recursive then envR else env)
          (* the tuple form's selectors marked before the body (D17's C): those
             the body names, or in a recursive group a value of the group; a
             selector nothing names Mid drops, unless a mark names it *)
          fun named x = C.mentions (x, #1 scope)
                        orelse (recursive andalso List.exists (fn (_, _, (e, _)) => C.mentions (x, e)) values)
          val body = List.foldl (fn ((a, tt, fs), b) => Mt.markFields (a, tt, List.filter (fn (_, x, _) => named x) fs, b))
                                scope marking
          val body = forced (envB, List.mapPartial strictOf (ListPair.zip (members, parts)), values, body)
        in
          if recursive then C.letrec (values, body)
          else List.foldr (fn ((x, t, e), b) => C.let_ (x, t, e, b)) body values
        end
      (* the strict bindings of no variable, each its value and its match *)
      fun unnamed (env, body) =
        List.foldr (fn (b, body) =>
                      let
                        val (defs, _) = definitions (env, b, nameText)
                        val values = List.map (fn (x, t, mk) => let val e = mk env in (x, getOpt (t, C.lazyTy (#2 e)), e) end) defs
                        val body = forced (env, List.mapPartial strictOf [(b, (defs, []))], values, body)
                      in
                        List.foldr (fn ((x, t, e), b) => C.let_ (x, t, e, b)) body values
                      end)
                   body nameless
      fun go ([], env) = if null nameless then k env else unnamed (env, k env)
        | go (g :: gs, env) = bindGroup (env, g, fn env' => go (gs, env'))
    in
      go (groups, env)
    end

  (* a view pattern's expression, HsMatch's (ViewPatterns) *)
  val () = Mt.viewExp := (fn (env, e) => exp (env, NONE) e)

  (* ---- The program ---- *)

  fun isPrimData (name, cs) =
    null cs
    orelse (case cs of
              [A.C (_, A.CPlain (k, []))] => nameText k = "Prim" ^ nameText name
            | _ => false)

  fun primCoreName n = case n of "IOError" => "Exn" | _ => n

  (* a constructor's parts: its name, its fields' strictness and names *)
  fun constrParts (A.C (_, x)) =
    case x of
      A.CPlain (n, args) => (n, List.map (fn (m, _) => m = A.Strict) args, List.map (fn _ => "") args)
    | A.CInfix ((s1, _), n, (s2, _)) => (n, [s1 = A.Strict, s2 = A.Strict], ["", ""])
    | A.CRec (n, fs) =>
        let val each = List.concat (List.map (fn A.Field (_, vs, s, _) => List.map (fn v => (s = A.Strict, V.valueKey v)) vs) fs)
        in (n, List.map #1 each, List.map #2 each) end
    | A.CEx (_, _, k) => constrParts k   (* M25 *)

  (* the arguments of a function's type, and its result *)
  fun arrows t =
    case T.spine t of
      (T.TCon c, [a, b]) => if c = T.arrowCon then let val (args, r) = arrows b in (a :: args, r) end else ([], t)
    | _ => ([], t)

  (* a value of the type `want`, a primitive's of Core or of the runtime
     named `name`, made a function of Haskell's types; one that Core has
     not, an error where it is used *)
  fun primitive (name, want) =
    let
      fun stub why =
        let
          val () = missing := name :: !missing
          val (ks, body) = peel want
        in
          C.lam (List.map Core.TyBinder ks, C.fail ("exn_error", "rhc has no primitive " ^ name ^ why, body))
        end
    in
      (* the runtime's value first: where both have a name, the runtime's
         is the primitive made IO-shaped *)
      case C.valueType name of
        SOME t => (V.toHaskell (C.var (name, t), want) handle Fail msg => stub (": " ^ msg))
      | NONE =>
          case CorePrim.find name of
            SOME {ty, ...} => (V.toHaskell (primFunction (name, ty), want) handle Fail msg => stub (": " ^ msg))
          | NONE => stub ""
    end

  (* the type constructors a type names *)
  fun tycons (t, acc) =
    case t of
      Core.TCon c => c :: acc
    | Core.TApp (f, a) => tycons (f, tycons (a, acc))
    | Core.TFun (a, b) => tycons (a, tycons (b, acc))
    | Core.TForall (_, _, b) => tycons (b, acc)
    | Core.TEval u => tycons (u, acc)
    | Core.TUTuple ts => List.foldl tycons acc ts
    | Core.TVar _ => acc

  (* the types an expression is written with *)
  fun typesOf (e, acc) =
    case e of
      Core.Atom _ => acc
    | Core.App (f, args) => List.foldl (fn (Core.TyArg t, acc) => t :: acc | (_, acc) => acc) (typesOf (f, acc)) args
    | Core.Lam (bs, b) => List.foldl (fn (Core.ValBinder (_, t), acc) => t :: acc | (_, acc) => acc) (typesOf (b, acc)) bs
    | Core.Let (_, t, r, b) => t :: typesOf (r, typesOf (b, acc))
    | Core.LetRec (bs, b) => List.foldl (fn ((_, t, r), acc) => t :: typesOf (r, acc)) (typesOf (b, acc)) bs
    | Core.Case (s, _, alts) =>
        List.foldl (fn (Core.AltCon (_, _, b), acc) => typesOf (b, acc)
                     | (Core.AltConEx (_, _, _, b), acc) => typesOf (b, acc)
                     | (Core.AltLit (_, b), acc) => typesOf (b, acc)
                     | (Core.AltUTuple (_, b), acc) => typesOf (b, acc)
                     | (Core.AltDefault b, acc) => typesOf (b, acc)) (typesOf (s, acc)) alts
    | Core.Con (_, ts, _) => ts @ acc
    | Core.Prim (_, ts, _) => ts @ acc
    | Core.UTuple _ => acc
    | Core.Cast (b, t) => t :: typesOf (b, acc)

  (* the declarations of `types` by name, and their constructors' types *)
  fun typeTable (types : Core.decl list) =
    List.foldl (fn (d as Core.Data (t, _, _), m) => M.insert (m, t, d)
                 | (d as Core.Newtype (t, _, _, _), m) => M.insert (m, t, d)
                 | (_, m) => m) M.empty types
  fun conTable (types : Core.decl list) =
    List.foldl (fn (d, m) => consInto (d, m)) M.empty types
  and consInto (Core.Data (t, _, cs), m) = List.foldl (fn ((c, _), m) => M.insert (m, c, t)) m cs
    | consInto (Core.Newtype (t, _, c, _), m) = M.insert (m, c, t)
    | consInto (_, m) = m

  (* the names of the data types and newtypes the values and `roots` name,
     through the fields of those they name, a name's declaration by
     `typeOf` and a constructor's type by `conOf`; and a tuple no
     declaration has (3.8: of arbitrary length), in the order met *)
  fun reachableBy (typeOf : string -> Core.decl option, conOf : string -> string option, vals : Core.decl list,
                   roots : string list) : unit M.map * Core.decl list =
    let
      val seen = ref M.empty
      val tuples : Core.decl list ref = ref []
      fun visit c =
        if M.member (!seen, c) then ()
        else
          (seen := M.insert (!seen, c, ());
           case typeOf c of
             SOME (Core.Data (_, _, cs)) => List.app visit (List.foldl (fn ((_, fs), acc) => List.foldl tycons acc fs) [] cs)
           | SOME (Core.Newtype (_, _, _, f)) => List.app visit (tycons (f, []))
           | _ => (case C.tupleArity c of SOME n => tuples := C.tupleData n :: !tuples | NONE => ()))
      val () =
        List.app (fn Core.Val (_, t, e) =>
                       (List.app visit (List.foldl tycons [] (t :: typesOf (e, [])));
                        List.app (fn n => case conOf n of
                                            SOME t => visit t
                                          | NONE => if isSome (C.tupleArity n) then visit n else ())
                          (C.names e))
                   | _ => ())
          vals
      val () = List.app visit roots
    in
      (!seen, List.rev (!tuples))
    end

  fun seenIn seen = fn Core.Data (t, _, _) => M.member (seen, t) | Core.Newtype (t, _, _, _) => M.member (seen, t) | _ => true

  (* the data types and newtypes of `types` the values and `roots` name,
     and a tuple no declaration of `types` has, after them *)
  fun reachableTypesFrom (types : Core.decl list, vals : Core.decl list, roots : string list) =
    let
      val table = typeTable types
      val conOf = conTable types
      val (seen, tuples) = reachableBy (fn c => M.find (table, c), fn n => M.find (conOf, n), vals, roots)
    in
      List.filter (seenIn seen) types @ tuples
    end

  fun reachableTypes (types, vals) = reachableTypesFrom (types, vals, [])

  (* a tuple's constructor as a function, of a tuple of no declaration
     (3.8), made where it is reached *)
  fun tupleFunction (x, n) =
    let
      val ps = List.tabulate (n, fn i => "a" ^ Int.toString (i + 1))
      val xs = List.tabulate (n, fn i => "%x" ^ Int.toString (i + 1))
    in
      Core.Val (x, valOf (C.valueType x),
                Core.Lam (List.map (fn a => Core.TyBinder (a, Core.Star)) ps
                          @ ListPair.map (fn (y, a) => Core.ValBinder (y, Core.TVar a)) (xs, ps),
                          Core.Con (x, List.map Core.TVar ps, List.map Core.Var xs)))
    end

  (* what is reached from main and the names `roots`: the values, by name,
     each made when it is first reached, in the order of `vals` *)
  fun reachable (vals : (string * Core.ty option * (unit -> C.texp)) list, roots : string list) =
    let
      val table = List.foldl (fn ((x, t, mk), m) => M.insert (m, x, (t, mk))) M.empty vals
      val made : Core.decl M.map ref = ref M.empty
      (* the tuples' constructors as functions made here *)
      val tuples : string list ref = ref []
      fun visit x =
        if M.member (!made, x) then ()
        else
          case M.find (table, x) of
            SOME (t, mk) =>
              let
                val (e, et) = mk () handle Untyped what => bug ("the type of " ^ what ^ ", in " ^ x)
              in
                made := M.insert (!made, x, Core.Val (x, getOpt (t, C.lazyTy et), e));
                List.app visit (C.names e)
              end
          | NONE =>
              (case C.tupleArity x of
                 SOME n => (made := M.insert (!made, x, tupleFunction (x, n)); tuples := x :: !tuples)
               | NONE => ())
    in
      List.app visit ("main" :: roots);
      List.mapPartial (fn (x, _, _) => M.find (!made, x)) vals @ List.mapPartial (fn x => M.find (!made, x)) (List.rev (!tuples))
    end

  (* ---- The program's declarations ---- *)

  (* the type constructor at the head of an instance's type, by key *)
  fun headKey (A.T (_, x)) =
    case x of
      A.TCon n => SOME (K.keyOf n)
    | A.TApp (f, _) => headKey f
    | A.TParen t => headKey t
    | A.TSig (t, _) => headKey t
    | A.TList _ => SOME T.listCon
    | A.TTuple ts => SOME (T.tupleCon (length ts))
    | A.TFun _ => SOME T.arrowCon
    | A.TVar _ => NONE
    | A.TForall _ => NONE
    (* HsFixity resolved type operators before (TypeOperators) *)
    | A.TSeq _ => NONE

  fun foralls (ks, t) = List.foldr (fn ((a, k), r) => Core.TForall (a, k, r)) t ks

  fun coreKind k =
    case T.defaultKind k of
      T.KFun (a, b) => Core.Arrow (coreKind a, coreKind b)
    | _ => Core.Star

  (* the kind a parameter's signature writes (KindSignatures) *)
  fun astKind (A.K (_, A.KStar)) = Core.Star
    | astKind (A.K (_, A.KFun (a, b))) = Core.Arrow (astKind a, astKind b)
    | astKind (A.K (_, A.KParen k)) = astKind k
    (* Data.Kind's `Type`, which the renamer made `*` before *)
    | astKind (A.K (_, A.KCon _)) = Core.Star

  (* the declarations of a part of the program, the library's (`first`, with
     Core's own types and the leaves') or a program's, after the library's:
     the types they declare and the values they define, in order, and, in a
     program's, main. `ownsInstance home` is whether an instance of the
     module `home` is this part's. *)
  fun part {first : bool, modules : module_ list, derived, leaves, entity, main : string option,
            ownsInstance : string -> bool} : Core.decl list * value_ list =
    let
      val derivedMethods = derived
      val decls = List.concat (List.map (fn {id, ast = A.Module (_, {decls, ...}), library} =>
                                            List.map (fn d => (id, library, d)) decls) modules)
      (* the type constructors the parts before declared *)
      val earlier = !tyconCons
      val types : Core.decl list ref = ref []
      fun emitType d = (C.declare d; types := d :: !types)
      (* each value: its name, its type and how its body is made, its names
         numbered from the first (HsDsCore.canonical), so that it is the
         same whatever was made before it *)
      val values : value_ list ref = ref []
      (* a value whose type is the one its body has once made, `NONE`, is
         known by no other's body *)
      fun valueOpt (x, t, mk) =
        (C.declare (Core.Val (x, getOpt (t, C.unitTy), Core.Atom (Core.Var x)));
         values := (x, t, fn () => let val (e, et) = mk () in (C.canonical e, et) end) :: !values)
      fun value (x, t, mk) = valueOpt (x, SOME t, mk)
      (* what raises the exceptions of a match that fails and of an error *)
      val () = if first then List.app (fn Core.Val (x, t, e) => value (x, t, fn () => (e, t)) | _ => ()) C.raisers else ()

      (* ---- Types ---- *)

      (* Core's own types, which the library declares with no constructor;
         the Prelude's Bool, Core's *)
      val () =
        List.app (fn (_, true, A.D (_, A.DData (_, name, _, cs, _))) =>
                       if isPrimData (name, cs) then V.primType (K.keyOf name, primCoreName (nameText name)) else ()
                   | _ => ())
          decls
      val world = Core.TCon "World"
      fun builtins () =
        let
          val () = V.primType (V.prelude ("t", "Bool"), "Bool")
          val () = V.builtinCon (V.prelude ("v", "True"), "True")
          val () = V.builtinCon (V.prelude ("v", "False"), "False")

          (* IO, a newtype over the state token's function (D25), so that a
             class may be at it *)
          val () = emitType (Core.Newtype ("IO", [("a", Core.Star)], "IO", Core.TFun (world, Core.TUTuple [world, Core.TVar "a"])))

          (* the unit and the list as the runtime has them, and the tuples *)
          val () = emitType (Core.Data ("()", [], [("()", [])]))
          val () = emitType (Core.Data ("[]", [("a", Core.Star)],
                                        [("[]", []), (":", [Core.TVar "a", Core.TApp (Core.TCon "[]", Core.TVar "a")])]))
          val () = V.setFields (":", ["", ""])
          val () = setTyconCons ("[]", ["[]", ":"])
        in
          List.app (fn n =>
                      let
                        val name = T.tupleCon n
                        val ps = List.tabulate (n, fn i => ("a" ^ Int.toString (i + 1), Core.Star))
                      in
                        emitType (Core.Data (name, ps, [(name, List.map (Core.TVar o #1) ps)]));
                        V.setFields (name, List.tabulate (n, fn _ => ""));
                        setTyconCons (name, [name])
                      end)
            (List.tabulate (14, fn i => i + 2))
        end
      val () = if first then builtins () else ()

      (* the program's data types and newtypes: each type, its parameters,
         its constructors (key, Core name, fields) and whether it is a
         newtype. A parameter's kind is the checker's, which 4.6 gives by
         dependency group, from every declaration of the group and from
         contexts (the haskell2010 roadmap's D47); where the checker gives
         none, its signature's, or worked out with the others' from the
         fields *)
      fun paramKinds k = case T.defaultKind k of T.KFun (a, b) => coreKind a :: paramKinds b | _ => []
      val dataDecls =
        List.mapPartial
          (fn (_, _, A.D (_, x)) =>
             let
               val parts =
                 case x of
                   A.DData (_, name, vs, cs, _) => SOME (name, vs, cs, false)
                 | A.DNewtype (_, name, vs, k, _) => SOME (name, vs, [k], true)
                 | _ => NONE
             in
               case parts of
                 NONE => NONE
               | SOME (name, vs, cs, newtype) =>
                   if V.isPrimType (K.keyOf name) then NONE
                   else
                     let
                       val tname = V.tyconName (K.keyOf name)
                       val given = case V.tyconKind (K.keyOf name) of SOME k => paramKinds k | NONE => []
                       val params =
                         if length given = length vs then
                           ListPair.map (fn (b, k) => (nameText (A.binderName b), SOME k)) (vs, given)
                         else List.map (fn b => (nameText (A.binderName b), Option.map astKind (A.binderKind b))) vs
                       val gens = List.map (Core.TVar o #1) params
                       fun one c =
                         let
                           val (n, stricts, fields) = constrParts c
                           val key = V.valueKey n
                           (* M25: an existential constructor's hidden types follow the
                              type's parameters, and its context's dictionaries are its first fields *)
                           val (dts, fts) =
                             case V.valueScheme key of
                               SOME {vars, ty, ctx} =>
                                 if vars > length params then
                                   let val gens' = gens @ List.tabulate (vars - length params, fn i => Core.TVar ("x%" ^ Int.toString (i + 1)))
                                   in
                                     (List.map (fn {cls, tys} => V.dictTy (cls, List.map (V.tyGen (V.empty, gens')) tys)) ctx,
                                      List.map (V.tyGen (V.empty, gens')) (#1 (arrows ty)))
                                   end
                                 else ([], List.map (V.tyGen (V.empty, gens)) (#1 (arrows ty)))
                             | NONE => bug ("the constructor " ^ V.coreName key ^ " has no type")
                         in
                           V.setFields (key, List.map (fn _ => "") dts @ fields);
                           (key, V.conName key, dts @ ListPair.map (fn (s, t) => if s then Core.TEval t else t) (stricts, fts))
                         end
                       val cons = List.map one cs
                     in
                       setTyconCons (tname, List.map #1 cons);
                       SOME (tname, params, cons, newtype)
                     end
             end)
          decls
      fun dataDecl (tname, cons, newtype, ks) =
        if newtype then
          case cons of
            [(_, c, [f])] => Core.Newtype (tname, ks, c, C.lazyTy f)
          | _ => bug ("the newtype " ^ tname)
        else Core.Data (tname, ks, List.map (fn (_, c, fs) => (c, fs)) cons)
      val () = List.app (fn (t, ps, cs, n) => C.declare (dataDecl (t, cs, n, List.map (fn (p, k) => (p, getOpt (k, Core.Star))) ps)))
                 dataDecls
      fun kindRound () =
        List.foldl
          (fn ((t, ps, cs, n), changed) =>
             let
               val ks = C.inferKindsOf (ps, fn _ => NONE, List.concat (List.map (fn (_, _, fs) => List.map C.lazyTy fs) cs))
               val old = case C.tycon t of SOME (p, _) => p | NONE => []
             in
               if old = ks then changed else (C.declare (dataDecl (t, cs, n, ks)); true)
             end)
          false dataDecls
      fun kinds 0 = ()
        | kinds n = if kindRound () then kinds (n - 1) else ()
      val () = kinds 20
      (* a strict field of a newtype's type is lazy in Core, which has no
         evaluated newtype, and its constructor forces its representation
         (C.forced), as GHC's wrapper does *)
      fun relaxed cs =
        List.map (fn (key, c, fs) =>
                    let
                      val fs' = List.map (fn Core.TEval t => if isSome (C.unfold t) then t else Core.TEval t | f => f) fs
                    in
                      if fs' = fs then () else C.setForced (c, List.map Core.isEval fs);
                      (key, c, fs')
                    end)
          cs
      val () =
        List.app (fn (t, _, cs, n) => case C.tycon t of
                                         SOME (ks, _) =>
                                           let val d = dataDecl (t, relaxed cs, n, ks)
                                           (* its parameters named by place in
                                              what the unit gives, not as its
                                              source wrote them, which a unit
                                              that copies it does not read
                                              (issue 40); the bodies made here
                                              read it as written *)
                                           in C.declare d; types := C.canonicalDecl d :: !types end
                                       | NONE => ())
          dataDecls

      (* ---- Classes: their dictionaries' types and selectors ---- *)

      val classInfo =
        List.mapPartial (fn (_, _, A.D (_, A.DClass (_, c, _, _))) =>
                              Option.map (fn i => (K.keyOf c, i)) (HsClasses.findClass (V.classes (), K.keyOf c))
                          | _ => NONE)
          decls
      (* a class's parameters in its dictionaries' type: `c` for one, as
         Haskell 98's, or `c1` to `cn` *)
      fun classParams (kinds : T.kind list) =
        case kinds of
          [k] => [("c", coreKind k)]
        | ks => ListPair.map (fn (i, k) => ("c" ^ Int.toString i, coreKind k)) (List.tabulate (length ks, fn i => i + 1), ks)
      val () =
        List.app (fn (k, {kinds, ...} : HsClasses.class) => C.declare (Core.Data (V.tyconName k, classParams kinds, [])))
          classInfo
      (* a method's type in its class's dictionary: its own scheme, the
         class's parameters `cps` *)
      fun methodField (cps, m) =
        case V.valueScheme m of
          SOME {vars, ctx, ty} =>
            let
              val own = List.tabulate (vars - length cps, fn i => "m" ^ Int.toString (i + 1))
              val gens = List.map Core.TVar (List.map #1 cps @ own)
              val dts = List.map (fn {cls, tys} => V.dictTy (cls, List.map (V.tyGen (V.empty, gens)) tys)) (List.drop (ctx, 1))
              val body = V.tyGen (V.empty, gens) ty
              val ks = C.inferKinds (own, fn a => Option.map #2 (List.find (fn (c, _) => c = a) cps), dts @ [body])
            in
              foralls (ks, List.foldr Core.TFun body dts)
            end
        | NONE => bug ("the method " ^ V.coreName m ^ " has no type")
      val () =
        List.app (fn (k, {kinds, supers, methods, ...} : HsClasses.class) =>
                    let
                      val cps = classParams kinds
                      val cvs = List.map (Core.TVar o #1) cps
                      val fields = List.map (fn {cls, tys} => V.dictTy (cls, List.map (V.tyGen (V.empty, cvs)) tys)) supers
                                   @ List.map (fn m => methodField (cps, m)) methods
                    in
                      emitType (Core.Data (V.tyconName k, cps, [(V.dictCon k, fields)]))
                    end)
          classInfo
      (* a selector: the field `index` of a dictionary of `k`, a class of
         `n` parameters, at the type `ty`, given the types and dictionaries
         of the field's own scheme *)
      fun selector (k, n, name, ty, index, ownDicts) =
        let
          val (ks, body) = peel ty
          val (ps, _) = C.params (body, 1 + ownDicts)
          val xs = List.map (fn _ => C.fresh "d") ps
          fun mk () =
            C.lam (List.map Core.TyBinder ks @ ListPair.map Core.ValBinder (xs, ps),
                   C.caseCon (Core.Var (hd xs), hd ps,
                              [(V.dictCon k, fn fields =>
                                               let val (f, ft) = List.nth (fields, index)
                                               in
                                                 C.appAtoms (C.app (C.var (f, ft), List.map (Core.TyArg o Core.TVar o #1) (List.drop (ks, n))),
                                                             List.map C.var (tl (ListPair.zip (xs, ps))))
                                               end)],
                              NONE))
        in
          value (name, ty, mk)
        end
      val () =
        List.app
          (fn (k, c as {supers, methods, kinds, ...} : HsClasses.class) =>
             let
               val n = length kinds
               val gs = List.tabulate (n, fn i => "g" ^ Int.toString (i + 1))
               val gvs = List.map Core.TVar gs
             in
               List.app (fn (i, sp as {cls = s, tys}) =>
                           selector (k, n, V.superName (k, HsClasses.superTag (c, (i, sp))),
                                     foralls (ListPair.zip (gs, List.map coreKind kinds),
                                              Core.TFun (V.dictTy (k, gvs), V.dictTy (s, List.map (V.tyGen (V.empty, gvs)) tys))),
                                     i, 0))
                 (ListPair.zip (List.tabulate (length supers, fn i => i), supers));
               List.app (fn (i, m) =>
                           let val s = valOf (V.valueScheme m)
                           in selector (k, n, V.coreName m, V.genScheme s, length supers + i, length (#ctx s) - 1) end)
                 (ListPair.zip (List.tabulate (length methods, fn i => i), methods))
             end)
          classInfo

      (* ---- The values' types, before any body is made ---- *)

      fun topName n = V.coreName (V.valueKey n)
      val primElided = entity ("v", "PreludeBuiltin", "primElided")
      (* a binding of the library to primElided: the primitive of its name *)
      fun primBinding (library, b) =
        if not library then NONE
        else
          case b of
            PatB {pat, rhs = A.Rhs (_, A.Plain (A.E (_, A.EVar n), NONE)), ...} =>
              (case simpleVar pat of
                 SOME v => if V.valueKey n = primElided then SOME v else NONE
               | NONE => NONE)
          | _ => NONE
      val topBindings =
        List.concat (List.map (fn {id, ast = A.Module (_, {decls, ...}), library} => List.map (fn b => (library, b)) (collect decls))
                       modules)
      val () =
        List.app (fn (library, b) =>
                    case primBinding (library, b) of
                      SOME v =>
                        let val t = recordType (V.empty, V.bindOf (nameSpan v))
                        in value (topName v, t, fn () => primitive (V.nameOf (V.valueKey v), t)) end
                    | NONE => List.app (fn (x, t, mk) => valueOpt (x, t, fn () => mk V.empty)) (#1 (definitions (V.empty, b, topName))))
          topBindings
      (* a signature of the library with no binding: a primitive *)
      val bound = List.foldl (fn ((_, b), m) => List.foldl (fn (n, m) => M.insert (m, V.valueKey n, ())) m (bindingNames b))
                    M.empty topBindings
      val () =
        List.app (fn (_, true, A.D (_, A.DSig (vs, _, _))) =>
                       List.app (fn v =>
                                   let val key = V.valueKey v
                                   in
                                     if M.member (bound, key) then ()
                                     else
                                       case V.valueScheme key of
                                         SOME s => let val t = V.genScheme s in value (V.coreName key, t, fn () => primitive (V.nameOf key, t)) end
                                       | NONE => ()
                                   end) vs
                   | _ => ())
          decls
      (* a foreign import: its value over CorePrimFfi, and the values of the
         top level it makes, its call's identity (HsDsForeign) *)
      val () =
        List.app (fn (_, _, A.D (_, A.DForeign {export = false, callconv, entity, var = v, ...})) =>
                       (case HsForeign.ofDecl {export = false, callconv = callconv, entity = entity, var = v} of
                          HsForeign.Import (c, e) =>
                            let
                              val t = recordType (V.empty, V.bindOf (nameSpan v))
                              val {exp, values = made} =
                                HsDsForeign.import {name = topName v, var = nameText v, convention = c, entity = e, ty = t}
                                handle HsDsForeign.Refused m => bug m
                            in
                              List.app (fn (x, xt, xe) => value (x, xt, fn () => (xe, xt))) made;
                              value (topName v, t, fn () => (exp, t))
                            end
                        | HsForeign.Refused m => bug m)
                   | _ => ())
          decls
      (* the leaves' values, of their own types as Haskell sees them *)
      val () =
        List.app (fn (id, names) =>
                    List.app (fn n =>
                                let
                                  val key = Mo.key {space = Mo.Value, home = id, name = n}
                                  val t =
                                    case CorePrim.find n of
                                      SOME {ty, ...} => V.haskellForm ty
                                    | NONE => (case C.valueType n of
                                                 SOME ct => V.haskellForm ct
                                               | NONE => Core.TForall ("a", Core.Star, Core.TVar "a"))
                                in
                                  setLeaf key;
                                  value (V.coreName key, t, fn () => primitive (n, t))
                                end)
                      names)
          leaves
      (* the classes' default methods: a default's record has its class's
         dictionary first among its parameters, which its context does not
         name; it is named here *)
      val defaultBindings =
        List.concat (List.map (fn (_, _, A.D (_, A.DClass (_, c, _, SOME body))) => List.map (fn b => (K.keyOf c, b)) (collect body)
                                | _ => [])
                       decls)
      val () =
        List.app (fn (cls, b) =>
                    let
                      fun withClass r =
                        case r of
                          SOME (E.Binding {scheme = {vars = vars as _ :: _, ctx, ty}, params}) =>
                            if length params = length ctx + 1 then
                              let
                                (* the class's variables, first: one, or (M22) several *)
                                val n = case HsClasses.findClass (V.classes (), cls) of SOME {kinds, ...} => length kinds | NONE => 1
                                val cvs = List.take (vars, Int.min (n, length vars))
                              in
                                SOME (E.Binding {scheme = {vars = vars,
                                                           ctx = {cls = cls, tys = List.map (fn v => T.TRigid {id = 0, name = v}) cvs} :: ctx,
                                                           ty = ty},
                                                 params = params})
                              end
                            else r
                        | _ => r
                    in
                      List.app (fn n => setDefault (V.valueKey n)) (bindingNames b);
                      List.app (fn (x, t, mk) => valueOpt (x, t, fn () => mk V.empty))
                        (#1 (definitionsWith (V.empty, b, fn n => V.defaultName (V.valueKey n), withClass)))
                    end)
          defaultBindings

      (* constructors as functions: a strict field forced, the last first
         (4.2.1); a newtype's a cast *)
      val () =
        List.app
          (fn k =>
             case C.conInfo k of
               SOME {tycon, params = univ, fields = fields as _ :: _} =>
                 let
                   val ft = List.map C.lazyTy fields
                   val result = Core.apply (Core.TCon tycon, List.map (Core.TVar o #1) univ)
                   (* M25: and the types an existential constructor hides *)
                   val params = univ @ C.existentialsOf k
                   val ty = foralls (params, List.foldr Core.TFun result ft)
                   val xs = List.map (fn _ => C.fresh "x") ft
                   fun body () =
                     case C.tycon tycon of
                       SOME (_, C.NewS _) => C.cast (C.var (hd xs, hd ft), result)
                     | _ =>
                         let
                           fun go ([], acc) = C.con (k, List.map (Core.TVar o #1) params, List.map C.var acc)
                             | go ((x, (f, b), t) :: rest, acc) =
                                 if Core.isEval f then C.force (C.var (x, t), fn (v, vt) => go (rest, (v, vt) :: acc))
                                 else if b then C.forceRep (C.var (x, t), fn () => go (rest, (x, t) :: acc))
                                 else go (rest, (x, t) :: acc)
                           val triples =
                             ListPair.map (fn ((x, f), t) => (x, f, t)) (ListPair.zip (xs, ListPair.zip (fields, C.forced k)), ft)
                         in
                           go (List.rev triples, [])
                         end
                 in
                   value (k, ty, fn () => C.lam (List.map Core.TyBinder params @ ListPair.map Core.ValBinder (xs, ft), body ()))
                 end
             | _ => ())
          (* this part's data types' *)
          (List.map V.conName (List.concat (List.map #2 (addedOf (earlier, !tyconCons, !tyconSet)))))

      (* fields' selectors (3.15.1): the constructors that have the field,
         and a match that fails for the others *)
      val fieldKeys =
        List.foldl (fn (k, acc) => if k = "" orelse List.exists (fn x => x = k) acc then acc else acc @ [k]) []
          (List.concat (List.map (fn (_, _, cs, _) => List.concat (List.map (fn (key, _, _) => V.fieldsOf key) cs)) dataDecls))
      val () =
        List.app
          (fn fk =>
             case V.valueScheme fk of
               SOME s =>
                 let
                   val ty = V.genScheme s
                   val (ks, body) = peel ty
                   val (ps, _) = C.params (body, 1)
                   val r = C.fresh "r"
                   val tycon = case C.dataArgs (hd ps) of SOME (t, _) => t | NONE => bug "a field of no data type"
                   val holders = List.filter (fn k => List.exists (fn f => f = fk) (V.fieldsOf k)) (getOpt (M.find (!tyconCons, tycon), []))
                   fun index k = #2 (valOf (List.find (fn (f, _) => f = fk) (ListPair.zip (V.fieldsOf k, List.tabulate (length (V.fieldsOf k), fn i => i)))))
                   (* M26: a field of a polytype, a type lambda after the
                      record's parameter, each alternative the field at its
                      types *)
                   val shape = polyShape (C.lazyTy (#2 (C.params (body, 1))))
                   val leaf = case shape of SOME {leaf, ...} => leaf | NONE => (fn e => e)
                   fun mk () =
                     C.lam (List.map Core.TyBinder ks @ [Core.ValBinder (r, hd ps)]
                            @ (case shape of SOME {binders, ...} => binders | NONE => []),
                            case C.unfold (hd ps) of
                              (* a newtype's field: a cast, which forces nothing *)
                              SOME rep => leaf (C.cast (C.var (r, hd ps), rep))
                            | NONE =>
                            C.caseCon (Core.Var r, hd ps,
                                       List.map (fn k => (V.conName k, fn fields => let val (f, t) = List.nth (fields, index k) in leaf (C.var (f, t)) end))
                                         holders,
                                       SOME (C.fail ("exn_pattern", "no match in the field " ^ HsModules.label (V.nameOf fk),
                                                     case shape of
                                                       SOME {result, ...} => result
                                                     | NONE => C.lazyTy (#2 (C.params (body, 1)))))))
                 in
                   value (V.coreName fk, ty, mk)
                 end
             | NONE => ())
          fieldKeys

      (* ---- Instances ---- *)

      (* a unit after the first owns its modules' alone, found by them *)
      val instances =
        if first then List.filter (fn (i : HsClasses.instance) => ownsInstance (#home i)) (HsClasses.instances (V.classes ()))
        else HsClasses.instancesOf (V.classes (), List.map #id modules)
      (* an instance's head, its type constructor at its variables: `->` Core's
         function type *)
      fun headType (tycon, args) =
        case (tycon = T.arrowCon, args) of
          (true, [a, b]) => Core.TFun (a, b)
        | _ => Core.apply (Core.TCon (V.tyconName tycon), args)
      (* an instance's head as its dictionary's types, at its variables
         `args` *)
      fun headTypes (i : HsClasses.instance, args) =
        if #tycon i <> "" then [headType (#tycon i, args)] else List.map (V.tyGen (V.empty, args)) (#head i)
      fun dfunType (i : HsClasses.instance) =
        let
          val names = List.tabulate (#vars i, fn j => "a" ^ Int.toString (j + 1))
          val gens = List.map Core.TVar names
          val head = headTypes (i, gens)
          val dts = List.map (fn {cls, tys} => V.dictTy (cls, List.map (V.tyGen (V.empty, gens)) tys)) (#ctx i)
          val result = V.dictTy (#cls i, head)
          val ks = C.inferKinds (names, fn _ => NONE, dts @ [result])
        in
          foralls (ks, List.foldr Core.TFun result dts)
        end
      (* an instance's declaration: its record, whether it is written (or
         made as written, as deriving will make it, M14), and the bindings
         of its body *)
      fun instanceSource (i : HsClasses.instance) =
        let
          fun written (id, _, A.D ({span, ...}, A.DInstance (_, _, c, ts, body))) =
                if id = #home i andalso K.keyOf c = #cls i andalso
                   (* a head of 98's shape by its constructor; else (M22: one not
                      of 98's shape, or at a synonym) the instance the checker
                      recorded at the declaration *)
                   ((case (#tycon i, ts) of (tc, [t]) => headKey t = SOME tc | _ => false) orelse
                    List.exists (fn E.Instance {inst, ...} => inst = #id i | _ => false) (V.records ("instance", span))) then
                  SOME (V.records ("instance", span), true, collect (getOpt (body, [])))
                else NONE
            | written (id, _, A.D (_, x)) =
                let
                  (* a data type's deriving clauses, and a deriving declaration
                     (StandaloneDeriving): the type they derive for, and the classes *)
                  fun classesOf ds = List.concat (List.map (fn A.Deriv (_, _, _, cs) => List.map #1 cs) ds)
                  val derived =
                    case x of
                      A.DData (_, name, _, _, ds as _ :: _) => SOME (K.keyOf name, classesOf ds)
                    | A.DNewtype (_, name, _, _, ds as _ :: _) => SOME (K.keyOf name, classesOf ds)
                    | A.DDeriving (_, _, c, _, t) => Option.map (fn k => (k, [c])) (headKey t)
                    | _ => NONE
                  (* the data type an instance is derived for: its head's,
                     or with the class's other types (MultiParamTypeClasses)
                     its head's last's, a class then known by the instance
                     the checker recorded at it *)
                  val flex = #tycon i = ""
                  val tycon = if not flex then #tycon i
                              else case T.spine (List.last (#head i)) of (T.TCon k, _) => k | _ => ""
                  fun recorded c = List.exists (fn E.Instance {inst, ...} => inst = #id i | _ => false)
                                     (V.records ("instance", nameSpan c))
                in
                  case derived of
                    SOME (tc, cs) =>
                      if id = #home i andalso tc = tycon then
                        Option.map (fn c => case List.find (fn (_, inst, _) => inst = #id i) derivedMethods of
                                              (* the methods deriving made, desugared as a written instance's *)
                                              SOME (_, _, ds) => (V.records ("instance", nameSpan c), true, collect ds)
                                            | NONE => (V.records ("instance", nameSpan c), false, []))
                          (List.find (fn c => K.keyOf c = #cls i andalso (not flex orelse recorded c)) cs)
                      else NONE
                  | NONE => NONE
                end
        in
          (* a written one first: deriving's, made as written, beside the
             clause that asks for it *)
          case (List.filter #2 (List.mapPartial written decls), List.mapPartial written decls) of
            ((rs, w, bs) :: _, _) => (List.find (fn E.Instance _ => true | _ => false) rs, rs, w, bs)
          | ([], (rs, w, bs) :: _) => (List.find (fn E.Instance _ => true | _ => false) rs, rs, w, bs)
          | ([], []) => (NONE, [], false, [])
        end
      val () =
        List.app
          (fn (i : HsClasses.instance) =>
             let
               val name = V.dfunName (#id i)
               val ty = dfunType i
               fun mk () =
                 let
                   val (ks, body) = peel ty
                   val (dts0, _) = C.params (body, length (#ctx i))
                   val (record, records, isWritten, bindings) = instanceSource i
                   (* GND's and DerivingVia's: the dictionary whose methods
                      the instance's are, the representation's (D37) *)
                   val via = List.find (fn E.Via _ => true | _ => false) records
                   val (vars, params, supers) =
                     case record of
                       SOME (E.Instance {vars, params, supers, ...}) => (vars, params, SOME supers)
                     | _ => (List.map #1 ks, List.map (fn _ => C.fresh "d") dts0, NONE)
                   val tks = ListPair.map (fn (v, (_, k)) => (v, k)) (vars, ks)
                   val subst = ListPair.map (fn ((a, _), v) => (a, Core.TVar v)) (ks, vars)
                   val dts = List.map (fn t => Core.substTy (subst, t)) dts0
                   val env1 = V.bindTypes (V.empty, tks)
                   val env2 = ListPair.foldl (fn (p, t, e) => V.bind (e, p, Core.Var p, t)) env1 (params, dts)
                   val headTys = headTypes (i, List.map (Core.TVar o #1) tks)
                   val dictTy = V.dictTy (#cls i, headTys)
                   val {supers = superClasses, methods, ...} =
                     case HsClasses.findClass (V.classes (), #cls i) of
                       SOME c => c
                     | NONE => bug ("the class of " ^ name)
                   val fields = C.fieldsAt (V.dictCon (#cls i), headTys)
                   val selfName = C.fresh "self"
                   val self = C.var (selfName, dictTy)
                   val selfValue = C.appAtoms (C.app (C.var (name, ty), List.map (Core.TyArg o Core.TVar o #1) tks),
                                               List.map (fn (p, t) => C.var (p, t)) (ListPair.zip (params, dts)))
                   val superValues =
                     case supers of
                       SOME ds => List.map (V.dict env2) ds
                     | NONE => List.map (fn t => C.fail ("exn_error", "no instance of a superclass", t)) (List.take (fields, length superClasses))
                   fun methodValue (m, ft) =
                     case List.find (fn b => List.exists (fn n => V.valueKey n = m) (bindingNames b)) bindings of
                       SOME b =>
                         (case #1 (definitions (env2, b, fn _ => C.fresh "m")) of
                            [(_, _, mkm)] => mkm env2
                          | _ => bug "an instance's method of a pattern")
                     | NONE =>
                         let
                           val (oks, obody) = peel ft
                           (* the field's own dictionaries, after its own types *)
                           val ownCount = length (#ctx (valOf (V.valueScheme m))) - 1
                           val (ownPs, _) = C.params (obody, ownCount)
                         in
                           case List.find (fn E.DefaultMethod {method, ...} => method = m | _ => false) records of
                             SOME (E.DefaultMethod {vars = dvs, params = dps, dicts, ...}) =>
                               (* DefaultSignatures: the default at this instance,
                                  given its own context's dictionaries *)
                               let
                                 val dm = V.defaultName m
                                 val dmTy = valOf (C.valueType dm)
                                 val tks' = ListPair.map (fn (v, (_, k)) => (v, k)) (dvs, oks)
                                 val sub = ListPair.map (fn ((a, _), v) => (a, Core.TVar v)) (oks, dvs)
                                 val ps' = List.map (fn t => Core.substTy (sub, t)) ownPs
                                 val env3 = ListPair.foldl (fn (p, t, e) => V.bind (e, p, Core.Var p, t))
                                                           (V.bindTypes (env2, tks')) (dps, ps')
                               in
                                 C.lam (List.map Core.TyBinder tks' @ ListPair.map Core.ValBinder (dps, ps'),
                                        C.appAtoms (C.app (C.var (dm, dmTy),
                                                           List.map Core.TyArg (headTys @ List.map (Core.TVar o #1) tks')),
                                                    self :: List.map (V.dict env3) dicts))
                               end
                           | _ =>
                           if M.member (!defaults, m) andalso isSome record andalso isWritten then
                             (* the class's default, at this instance (4.3.2) *)
                             let
                               val dm = V.defaultName m
                               val dmTy = valOf (C.valueType dm)
                               val ys = List.map (fn _ => C.fresh "d") ownPs
                             in
                               C.lam (List.map Core.TyBinder oks @ ListPair.map Core.ValBinder (ys, ownPs),
                                      C.appAtoms (C.app (C.var (dm, dmTy), List.map Core.TyArg (headTys @ List.map (Core.TVar o #1) oks)),
                                                  self :: List.map C.var (ListPair.zip (ys, ownPs))))
                             end
                           else
                             C.lam (List.map Core.TyBinder oks,
                                    C.fail ("exn_error", "no method " ^ V.nameOf m ^ " in the instance " ^ HsClasses.showInstance (#id i)
                                                         ^ (if isWritten then "" else ", which deriving is to make (M14)"),
                                            obody))
                         end
                   val methodValues =
                     ListPair.map methodValue (methods, List.drop (fields, length superClasses))
                   (* D37: the representation's dictionary, cast to the
                      instance's type, has the instance's methods but the
                      representation's superclasses, where the instance's
                      superclasses are its own type's, those the checker
                      found. So only a class with none takes it whole;
                      another gets a dictionary of its own, its methods
                      selected from the cast one, each lazily, so that
                      building it does not force the representation's (an
                      instance may be recursive) *)
                   fun reused d =
                     let val whole = C.cast (V.dict env2 d, dictTy)
                     in
                       if null superClasses then whole
                       else
                         let
                           val () = if isSome supers then () else bug ("no superclasses of " ^ name)
                           val from = C.fresh "via"
                           fun selected j =
                             C.caseCon (Core.Var from, dictTy,
                                        [(V.dictCon (#cls i), fn fs => C.var (List.nth (fs, length superClasses + j)))],
                                        NONE)
                         in
                           C.let_ (from, dictTy, whole,
                                   C.con (V.dictCon (#cls i), headTys,
                                          superValues @ List.tabulate (length methods, selected)))
                         end
                     end
                   val dict =
                     case via of
                       SOME (E.Via {dict = d, ...}) => reused d
                     | _ => C.con (V.dictCon (#cls i), headTys, superValues @ methodValues)
                 in
                   C.lam (List.map Core.TyBinder tks @ ListPair.map Core.ValBinder (params, dts),
                          if C.mentions (selfName, #1 dict) then C.let_ (selfName, dictTy, selfValue, dict) else dict)
                 end
             in
               value (name, ty, mk)
             end)
          instances

      (* ---- main ---- *)

      (* main at its type IO t (5): with a context, at the types and
         dictionaries of its use the checker recorded at the node "main";
         without one, a type variable of main's own type that stands for
         the whole, as `undefined`'s does, at IO (), one that stands for
         IO, `m ()`, at IO, and every other at () *)
      fun mainOf main =
        let val mainName = V.coreName main
        in
          case C.valueType mainName of
            SOME mt =>
              let
                val (ks, mbody) = peel mt
                val vars = List.map #1 ks
                val units = List.map (fn v => (v, C.unitTy)) vars
                val target =
                  case Core.stripEval mbody of
                    Core.TApp (_, a) => Core.TApp (Core.TCon "IO", Core.substTy (units, a))
                  | _ => Core.TApp (Core.TCon "IO", C.unitTy)
                val (tys, dicts) =
                  case List.find (fn E.Use _ => true | _ => false) (V.records ("main", HsSource.noSpan)) of
                    SOME (E.Use {tys, dicts}) => (SOME tys, dicts)
                  | _ => (NONE, [])
                val inst =
                  case tys of
                    SOME tys => List.map (V.ty V.empty) tys
                  | NONE =>
                      case V.matchType (mbody, vars, target) of
                        SOME inst => inst
                      | NONE => List.map (fn _ => C.unitTy) ks
                (* the type past the dictionaries' arrows *)
                fun past (t, []) = t
                  | past (t, _ :: ds) = case Core.stripEval t of Core.TFun (_, r) => past (r, ds) | t' => t'
                val io = past (C.instantiate (mt, inst), dicts)
                val t = case io of Core.TApp (Core.TCon "IO", t) => t | _ => bug ("main is of type " ^ CoreText.showTy mbody)
                val rep = Core.TFun (world, Core.TUTuple [world, t])
                val w = C.fresh "w"
              in
                value ("main", rep,
                       fn () => C.lam ([Core.ValBinder (w, world)],
                                       C.app (C.cast (case tys of
                                                        SOME tys => V.instantiate V.empty (C.var (mainName, mt), tys, dicts)
                                                      | NONE => C.app (C.var (mainName, mt), List.map Core.TyArg inst),
                                                      rep),
                                              [Core.ValArg (Core.Var w)])))
              end
          | NONE => bug "the program has no main"
        end
      val () = Option.app mainOf main
    in
      (List.rev (!types), List.rev (!values))
    end

  (* ---- Units: an SCC of modules at a time (M21) ---- *)

  fun idsOf (ms : module_ list) = List.foldl (fn ({id, ...} : module_, m) => M.insert (m, id, ())) M.empty ms
  fun isLibrary (m : module_) = #library m

  (* what a unit's interface tells the units after it, made known *)
  fun learn (i : interface) =
    (List.app (fn d =>
                 (C.declare d;
                  case d of
                    Core.Import (x, t) => importedValues := M.insert (!importedValues, x, t)
                  | Core.Data (t, _, _) => (importedTypes := M.insert (!importedTypes, t, d);
                                            importedCons := consInto (d, !importedCons))
                  | Core.Newtype (t, _, _, _) => (importedTypes := M.insert (!importedTypes, t, d);
                                                  importedCons := consInto (d, !importedCons))
                  | Core.Val _ => ()))
       (#core i);
     V.learn {primTypes = #primTypes i, builtinCons = #builtinCons i, fields = #fields i};
     List.app setTyconCons (#constructors i);
     List.app setLeaf (#leaves i);
     List.app setDefault (#defaults i);
     List.app C.setForced (#forced i))

  (* everything a desugaring knows forgotten, and what it is given made the
     program desugared *)
  fun begin {modules : module_ list, infer, evidence, prelude, entity, runtime} =
    let
      val () = C.reset ()
      val () = leafKeys := M.empty
      val () = tyconCons := M.empty
      val () = defaults := M.empty
      val () = missing := []
      val () = markSets ()
      val () = importedValues := M.empty
      val () = importedTypes := M.empty
      val () = importedCons := M.empty
      val libraryIds = idsOf (List.filter isLibrary modules)
    in
      V.start {infer = infer, evidence = evidence, prelude = prelude, library = fn id => M.member (libraryIds, id),
               entity = entity};
      List.app C.declare runtime
    end

  (* the unit of the modules `ms`, against what the units before it made
     known: its part (the first's with Core's own types and the leaves'
     values), and its interface, what it added to what is known; then what
     is known is what it was and the interface, so that the units after it
     are desugared as from the interface alone. `others` is whether an
     instance of a module of no unit is this one's (the first's). *)
  fun unitOf {first : bool, modules : module_ list, derived, leaves, entity, main : string option,
              others : string -> bool} : made =
    let
      (* what is known before it, and what it adds marked from here *)
      val prior = saveState ()
      val () = (V.mark (); C.markForced (); markSets ())
      val ids = idsOf modules
      val main = case main of SOME k => if M.member (ids, V.homeOf k) then SOME k else NONE | NONE => NONE
      val (types, values) =
        part {first = first, modules = modules, derived = derived, leaves = leaves, entity = entity, main = main,
              ownsInstance = fn h => M.member (ids, h) orelse others h}
      val new = V.addedSince (#env prior)
      val interface =
        (* each value's type with its variables named by place, as a unit
           after it imports it: not by the checker's numbers, which move
           with what this unit took before the value, text the importing
           unit does not read (issue 40) *)
        {core = types @ List.mapPartial (fn (x, SOME t, _) => SOME (Core.Import (x, C.canonicalTy t)) | _ => NONE) values,
         primTypes = #primTypes new,
         builtinCons = #builtinCons new,
         fields = #fields new,
         constructors = addedOf (#tyconCons prior, !tyconCons, !tyconSet),
         leaves = List.map #1 (addedOf (#leafKeys prior, !leafKeys, !leafSet)),
         defaults = List.map #1 (addedOf (#defaults prior, !defaults, !defaultSet)),
         forced = C.forcedSince (#core prior)}
    in
      restoreState prior;
      learn interface;
      {types = types, values = List.map (fn (x, t, mk) => (x, t, once mk)) values, interface = interface}
    end

  (* the units of `groups`, in order, each a list of modules' identities;
     the first, where `first`, with Core's own types and the leaves'
     values *)
  fun unitsOf {first : bool, groups : string list list, modules : module_ list, derived, leaves, entity,
               main : string option} : made list =
    let
      val byId = List.foldl (fn (m : module_, acc) => M.insert (acc, #id m, m)) M.empty modules
      val all = idsOf modules
      fun go (_, [], acc) = List.rev acc
        | go (isFirst, g :: gs, acc) =
            case List.mapPartial (fn id => M.find (byId, id)) g of
              [] => go (isFirst, gs, acc)
            | ms =>
                go (false, gs,
                    unitOf {first = isFirst, modules = ms, derived = derived, leaves = if isFirst then leaves else [],
                            entity = entity, main = main,
                            others = fn h => isFirst andalso not (M.member (all, h))}
                    :: acc)
    in
      go (first, groups, [])
    end

  (* the program the units make: what main and `roots` reach of their
     values, and the types those name *)
  fun linked (units : made list, roots : string list) =
    let val vals = reachable (List.concat (List.map #values units), roots)
    in reachableTypes (List.concat (List.map #types units), vals) @ vals end

  (* the units' groups that are the library's, and the program's *)
  fun groupsOf (modules : module_ list, groups : string list list, library : bool) =
    let val ids = idsOf (List.filter (fn m => isLibrary m = library) modules)
    in List.filter (fn g => List.exists (fn id => M.member (ids, id)) g) groups end

  fun program {modules : module_ list, groups, infer, evidence, derived, prelude, entity, runtime, leaves, main, roots} =
    let
      val () = begin {modules = modules, infer = infer, evidence = evidence, prelude = prelude, entity = entity,
                      runtime = runtime}
    in
      linked (unitsOf {first = true, groups = groups, modules = modules, derived = derived, leaves = leaves,
                       entity = entity, main = SOME main},
              roots)
    end

  (* ---- The library's units, once, and a program's ---- *)

  fun library {modules : module_ list, groups, infer, evidence, derived, prelude, entity, runtime, leaves} : library =
    let
      val () = begin {modules = modules, infer = infer, evidence = evidence, prelude = prelude, entity = entity,
                      runtime = runtime}
      val units = unitsOf {first = true, groups = groupsOf (modules, groups, true), modules = modules, derived = derived,
                           leaves = leaves, entity = entity, main = NONE}
    in
      {state = saveState (), units = units}
    end

  fun prepare (lib : library) =
    (restoreState (#state lib);
     List.app (fn {values, ...} : made => List.app (fn (_, _, mk) => ignore (mk ()) handle _ => ()) values) (#units lib);
     restoreState (#state lib))

  fun programOn (lib : library, {modules : module_ list, groups, infer, evidence, derived, prelude, entity, main}) =
    let
      val () = restoreState (#state lib)
      val libraryIds = idsOf (List.filter isLibrary modules)
      val () = V.continue {infer = infer, evidence = evidence, prelude = prelude, library = fn id => M.member (libraryIds, id),
                           entity = entity}
      val units = unitsOf {first = false, groups = groupsOf (modules, groups, false), modules = modules, derived = derived,
                           leaves = [], entity = entity, main = SOME main}
    in
      linked (#units lib @ units, [])
    end

  (* ---- A unit made whole, for a unit file (B's driver) ---- *)

  (* a unit after `known ()` has made known what the units before it left
     it: `unit`'s and `unitFrom`'s *)
  fun unitAfter ({known : unit -> unit, first : bool, modules : module_ list, infer, evidence, derived, prelude, entity,
                  runtime, leaves, main}) : Core.program * interface =
    let
      val () = begin {modules = modules, infer = infer, evidence = evidence, prelude = prelude, entity = entity,
                      runtime = runtime}
      val () = known ()
      val m = unitOf {first = first, modules = modules, derived = derived, leaves = if first then leaves else [],
                      entity = entity, main = main, others = fn _ => false}
      val own = List.foldl (fn ((x, _, _), s) => M.insert (s, x, ())) M.empty (#values m)
      val vals = List.map (fn (x, t, mk) =>
                             let val (e, et) = mk () handle Untyped what => bug ("the type of " ^ what ^ ", in " ^ x)
                             in Core.Val (x, getOpt (t, C.lazyTy et), e) end)
                   (#values m)
      (* what the values name of the units before, imported, and the tuples'
         constructors as functions they name, made here *)
      val seen = ref own
      val imports = ref []
      val tuples = ref []
      fun visit x =
        if M.member (!seen, x) then ()
        else
          (seen := M.insert (!seen, x, ());
           case M.find (!importedValues, x) of
             SOME t => imports := Core.Import (x, t) :: !imports
           | NONE =>
               case C.tupleArity x of
                 SOME n => if isSome (C.conInfo x) andalso not (M.member (!importedValues, x)) then tuples := tupleFunction (x, n) :: !tuples
                           else ()
               | NONE => ())
      val () = List.app (fn Core.Val (_, _, e) => List.app visit (C.names e) | _ => ()) vals
      val ownVals = vals @ List.rev (!tuples)
      (* its own types, and those of the units before that its values, its
         types and its imports' types name: looked up where they are kept,
         an imported one's first, and in the order of their names after its
         own, as from a list of them all, which listed every type of the
         units before for each unit (build-cache-issues.md, issue 39) *)
      val types =
        let
          val table = typeTable (#types m)
          val conOf = conTable (#types m)
          val (seen, tuples) =
            reachableBy (fn c => case M.find (!importedTypes, c) of SOME d => SOME d | NONE => M.find (table, c),
                         fn n => case M.find (!importedCons, n) of SOME t => SOME t | NONE => M.find (conOf, n),
                         ownVals,
                         List.mapPartial (fn Core.Data (t, _, _) => SOME t | Core.Newtype (t, _, _, _) => SOME t | _ => NONE)
                           (#types m)
                         @ List.foldl (fn (Core.Import (_, t), acc) => tycons (t, acc) | (_, acc) => acc) [] (!imports))
        in
          List.filter (seenIn seen) (#types m)
          @ List.rev (M.foldli (fn (k, (), acc) => case M.find (!importedTypes, k) of SOME d => d :: acc | NONE => acc) [] seen)
          @ tuples
        end
    in
      (types @ List.rev (!imports) @ ownVals, #interface m)
    end

  fun unit {interfaces : interface list, modules : module_ list, infer, evidence, derived, prelude, entity, runtime,
            leaves, main} : Core.program * interface =
    unitAfter {known = fn () => List.app learn interfaces, first = null interfaces, modules = modules, infer = infer,
               evidence = evidence, derived = derived, prelude = prelude, entity = entity, runtime = runtime,
               leaves = leaves, main = main}

  (* ---- A unit after the units before it, each learned once ---- *)

  (* What `unit` learns of the interfaces before a unit, after `begin`: the
     state of HsDsCore and HsDsEnv and of this structure that `learn` makes,
     from Core's own types and the runtime's declarations, which `begin`
     makes; `restoreState` puts it back after `begin`, as `learn` would have
     made it: `learn` neither counts names nor reads the program *)
  type learned = state

  fun learnedNone (runtime : Core.program) : learned =
    (C.reset (); leafKeys := M.empty; tyconCons := M.empty; defaults := M.empty; missing := []; markSets ();
     importedValues := M.empty; importedTypes := M.empty; importedCons := M.empty; V.forget ();
     List.app C.declare runtime;
     saveState ())

  fun learnMore (l : learned, i : interface) : learned = (restoreState l; learn i; saveState ())

  fun unitFrom {learned : learned, first : bool, modules : module_ list, infer, evidence, derived, prelude, entity,
                runtime, leaves, main} : Core.program * interface =
    unitAfter {known = fn () => restoreState learned, first = first, modules = modules, infer = infer,
               evidence = evidence, derived = derived, prelude = prelude, entity = entity, runtime = runtime,
               leaves = leaves, main = main}

  fun missingPrimitives () = List.rev (!missing)
end
