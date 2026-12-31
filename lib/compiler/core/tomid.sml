(* From Lambda to Mid (docs/ir.md). The translation names every value that
   is not an atom, in the order Lambda evaluates it; makes a join point of
   Lambda (a match's rule, or the rest where a rule fails) one of Mid; gives
   what follows an
   expression that branches a join point with the value as its parameter,
   so that it is not copied into every branch; and splits the top level at
   each `Rest` into a list of definitions.

   Types: Mid is System F (docs/ir.md; the linting roadmap's D17, M5).
   Every binder abstracts over the generic variables of its type that no
   binder around it abstracts over, where the elaborator could have
   generalised them there -- a variable it bound, a function, and a
   variable the translation made for a step that is a value; a
   declaration's globals bind theirs over all of it. A use of a variable
   gives its instance (Lambda's Inst) as the types of the variables it
   abstracts over; a use without one, at the variables themselves. A type
   that then names a variable no binder around it binds has it made unit
   (ground). *)
structure ToMid =
struct
  structure L = Lambda
  structure M = Mid

  fun bug msg = Error.bug ("ToMid: " ^ msg)
  val fresh = Stamp.fresh

  (* The generic variables of a type, each once, in the order they appear. *)
  fun gens (t : Ty.ty) : int list = Ty.gens t

  fun codomain t = case Ty.view t of Ty.Arrow (_, r) => r | _ => bug ("a function of type " ^ Ty.toString t)
  fun domain t = case Ty.view t of Ty.Arrow (d, _) => d | _ => bug ("a function of type " ^ Ty.toString t)

  (* The schemes of the globals, from the elaborator's tables: at the top
     level every generic variable of a type is the global's own. *)
  val globalSchemes : M.scheme IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("ToMid.globalSchemes", globalSchemes)
  (* the schemes of the globals of earlier units that a copy of a function
     marked to be inlined names and their bases type no other way (a copy's
     own, made by the expansion; UnitBasis; functors-units M10) *)
  val importedSchemes : M.scheme StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("ToMid.importedSchemes", importedSchemes, StampTable.copy)
  fun globalScheme (g : int) : M.scheme =
    case IntMap.find (!globalSchemes, g) of
      SOME s => s
    | NONE =>
        let
          val s =
            case StampTable.find (Ty.binders, g) of
              SOME t => let val t = Ty.fromTypes t in (gens t, t) end
            | NONE =>
                if isSome (StampTable.find (Ty.exnArgs, g)) then ([], Ty.exnCon)
                else case (StampTable.find (Ty.records, g), StampTable.find (!importedSchemes, g)) of
                       (SOME t, _) => ([], t)
                     | (NONE, SOME s) => s
                     | (NONE, NONE) => bug ("global g" ^ Int.toString g ^ " has no type")
        in globalSchemes := IntMap.insert (!globalSchemes, g, s); s end

  (* What the translation of an expression is in:
     * scope: the generic variables the binders around it abstract over;
     * env: the scheme of each local variable;
     * place: of the innermost mark around it, the place of a function that
       has no mark of its own (a curried function's second, a primitive
       bound to a name). *)
  type state = {scope : unit IntMap.map, env : M.scheme StampTable.table, place : Source.span option}

  (* one table for the program, since each variable is bound once *)
  fun bindLocal (st : state, x, s) : state = (StampTable.insert (#env st, x, s); st)
  fun inFunction ({scope, env, place} : state, tyvars) : state =
    {scope = List.foldl (fn (a, m) => IntMap.insert (m, a, ())) scope tyvars, env = env, place = place}
  fun at (sp, {scope, env, ...} : state) : state = {scope = scope, env = env, place = SOME sp}

  (* The variables a binder of type t abstracts over. *)
  fun own ({scope, ...} : state, t : Ty.ty) : int list =
    List.filter (fn a => not (IntMap.member (scope, a))) (gens t)

  (* A value: an atom, or one step that makes it. Its type is a forall where
     it is polymorphic as it is, not at types of its own: a slot of a
     structure's record. *)
  datatype value = A of M.atom * Ty.ty | R of M.rhs * Ty.ty

  (* The scheme a variable bound to a polymorphic value has, its forall's,
     by other names than those in scope, which no binder binds again *)
  fun schemeOf ({scope, ...} : state, t : Ty.ty) : M.scheme =
    case Ty.view t of
      Ty.Forall (vs, b) =>
        if List.exists (fn v => IntMap.member (scope, v)) vs then
          let val ws = List.map (fn _ => Ty.freshBound ()) vs
          in (ws, Ty.subst (ListPair.foldl (fn (v, w, s) => IntMap.insert (s, v, Ty.gen w)) IntMap.empty (vs, ws)) b) end
        else (vs, b)
    | _ => ([], t)
  fun isForall t = case Ty.view t of Ty.Forall _ => true | _ => false

  (* Where a value goes:
     * Ret: it is the value of the enclosing expression;
     * To: a jump to a join point with it, whose parameter's type the first
       jump says;
     * Bind: a variable is bound to it, and the rest is made from its type;
     * Then: the rest is made from it. The rest of a Bind or a Then is made
       at most once. *)
  datatype ctx =
      Ret
    | To of M.label * Ty.ty option ref
    | Bind of int * (M.scheme -> M.exp)
    | Then of value -> M.exp

  fun typeOf (A (_, t)) = t
    | typeOf (R (_, t)) = t

  (* A step that is a value, as a value restriction reads it: one whose
     type a scheme may abstract over *)
  fun isValue (r : M.rhs) : bool =
    case r of
      M.Atom _ => true
    | M.Tuple _ => true
    | M.Con _ => true
    | M.Select _ => true
    | M.Decon _ => true
    | M.Prim ("global_read", _, _) => true
    | _ => false

  (* The value as an atom: a step is named first -- abstracting, where it
     is a value (poly), over the variables of its type that no binder
     around it binds, which the use gives as themselves (where nothing
     binds them there either, they are made unit: ground) *)
  fun atomize (st : state, poly : bool, v : value, k : M.atom * Ty.ty -> M.exp) : M.exp =
    case v of
      A (a, t) => k (a, t)
    | R (r, t) =>
        if isForall t then let val x = fresh () in M.Let (x, schemeOf (st, t), r, k (M.Var (x, []), t)) end
        else
        let
          val x = fresh ()
          val tvs = if poly andalso isValue r then own (st, t) else []
        in M.Let (x, (tvs, t), r, k (M.Var (x, List.map Ty.gen tvs), t)) end

  fun mark (sp, e as M.Mark _) = e
    | mark (sp, e) = M.Mark ((sp, []), e)

  (* A test MatchComp makes of a variable's tag (testTag, ifTag): the
     variable and the tag, where the tag fits a host's 31 bits *)
  fun tagTest (c : L.lexp) : (int * int) option =
    case c of
      L.Prim ("poly_eq", _, [L.ConTag (L.Var v), L.Const (Literal.CInt i, _)]) =>
        if IntInf.>= (i, IntInf.fromInt ~1073741824) andalso IntInf.<= (i, IntInf.fromInt 1073741823) then SOME (v, IntInf.toInt i)
        else NONE
    | _ => NONE

  fun program (e : L.lexp) : M.program =
    let
      (* the scheme a local variable is bound with, of the value's type: a
         variable of the program's abstracts over the variables of its type
         no binder around it binds, as the elaborator generalised it, and
         one the translation made does too where it is bound to a value
         (Mid is System F: the linting roadmap's M5, D17) *)
      fun scheme (st, x, t, value) =
        if value orelse isSome (StampTable.find (Ty.binders, x)) then (own (st, t), t) else ([], t)

      (* what a join point of the program's takes: the schemes of its
         parameters, a variable of the program's polymorphic there too (a
         rule's, which several rows of its patterns reach), so that it is of
         a forall's type *)
      val joins : M.scheme list StampTable.table = StampTable.table 64
      (* a jump there, each value abstracted over the variables its
         parameter's scheme does *)
      fun jump (j, xs) : M.exp =
        let
          fun go (a :: xs, ([], _) :: ss, given) = go (xs, ss, a :: given)
            | go (a :: xs, s :: ss, given) = let val y = fresh () in M.Let (y, s, M.Atom a, go (xs, ss, M.Var (y, []) :: given)) end
            | go (_, _, given) = M.Jump (j, List.rev given)
        in go (xs, valOf (StampTable.find (joins, j)), []) end

      fun deliver (ctx : ctx, st : state, v : value) : M.exp =
        case ctx of
          Ret => M.Return (case v of A (a, _) => M.Atom a | R (r, _) => r)
        | To (j, r) =>
            atomize (st, false, v, fn (a, t) => (case !r of NONE => r := SOME t | SOME _ => (); M.Jump (j, [a])))
        | Bind (x, k) =>
            let
              val r = case v of A (a, _) => M.Atom a | R (r, _) => r
              val s = if isForall (typeOf v) then schemeOf (st, typeOf v) else scheme (st, x, typeOf v, isValue r)
            in M.Let (x, s, r, k s) end
        | Then k => k v

      (* An expression that branches: each branch goes to the same place,
         which is a join point where it is the rest of a Bind or a Then; no
         join point where no branch returns. *)
      fun branch (ctx : ctx, f : ctx -> M.exp) : M.exp =
        case ctx of
          Bind (x, k) =>
            let val j = fresh () val r = ref NONE val body = f (To (j, r))
            in case !r of NONE => body | SOME t => M.Join (j, [(x, t)], k ([], t), body) end
        | Then k =>
            let val j = fresh () val x = fresh () val r = ref NONE val body = f (To (j, r))
            in case !r of NONE => body | SOME t => M.Join (j, [(x, t)], k (A (M.Var (x, []), t)), body) end
        | _ => f ctx

      fun varAtom (st : state, x : int, inst : Ty.ty option) : value =
        case StampTable.find (#env st, x) of
          SOME s => use (M.Var, x, s, inst)
        | NONE => bug ("v" ^ Int.toString x ^ " is not in scope")
      and use (make, x, (tyvars, t) : M.scheme, inst) : value =
        case (tyvars, inst) of
          ([], SOME i) =>
            if Ty.isNames i andalso (case Ty.view t of Ty.Arrow _ => true | _ => false)
            (* a functor's function, at the names of an application *)
            then A (make (x, [i]), Ty.realise i t)
            (* a slot of a record's type that abstracts over what the value
               does not name *)
            else if isForall i then R (M.Atom (make (x, [])), i)
            else A (make (x, []), t)
        | ([], NONE) => A (make (x, []), t)
        | (_, NONE) => A (make (x, List.map Ty.gen tyvars), t)
        (* a slot of a record's, a forall: the polymorphic value itself, or
           bound at that one, less general *)
        | (_, SOME i) =>
            if isForall i then
              if Ty.equal (Ty.forall (tyvars, t), i) then A (make (x, []), i)
              else case Ty.instanceAt (Ty.forall (tyvars, t), i) of
                     SOME ts => R (M.Atom (make (x, ts)), i)
                   | NONE => bug ("v" ^ Int.toString x ^ " of type " ^ Ty.toString t ^ " used at " ^ Ty.toString i)
            else
            (case Ty.match (t, i) of
               SOME s => A (make (x, List.map (fn a => case IntMap.find (s, a) of SOME u => u | NONE => Ty.gen a) tyvars), i)
             | NONE => bug ("v" ^ Int.toString x ^ " of type " ^ Ty.toString t ^ " used at " ^ Ty.toString i))
      (* a global: a constant, but one that is set again (Ty.setAgain), whose
         value is what it holds as the program comes there: a step, the
         primitive global_read *)
      and global (g, inst) : value =
        case (use (M.Global, g, globalScheme g, inst), StampTable.find (Ty.setAgain, g)) of
          (A (a, t), SOME ()) => R (M.Prim ("global_read", Ty.arrow (t, t), [a]), t)
        | (v, _) => v

      fun exp (e : L.lexp, st : state, ctx : ctx) : M.exp =
        case e of
          L.Var x => deliver (ctx, st, varAtom (st, x, NONE))
        | L.Global g => deliver (ctx, st, global (g, NONE))
        | L.Inst (L.Var x, t) => deliver (ctx, st, varAtom (st, x, SOME t))
        | L.Inst (L.Global g, t) => deliver (ctx, st, global (g, SOME t))
        | L.Inst _ => bug "an instance of what is no variable"
        | L.Const (c, t) => deliver (ctx, st, A (M.Const (c, t), t))
        | L.Unit => deliver (ctx, st, A (M.Unit, Ty.unit))
        | L.Con0 (tag, t) => deliver (ctx, st, A (M.Con0 (tag, t), t))
        | L.Fn (x, t, b) =>
            (* a function is a value: it abstracts over the variables of its
               type no binder around it binds, which its use gives as
               themselves *)
            let val f = fresh () val tvs = own (st, t)
            in M.Fun ([fundef (NONE, st, f, tvs, x, t, b)], deliver (ctx, bindLocal (st, f, (tvs, t)), A (M.Var (f, List.map Ty.gen tvs), t))) end
        | L.App (f, a) =>
            atom (f, st, fn (fa, ft) => atom (a, st, fn (aa, _) => deliver (ctx, st, R (M.App (fa, [aa]), codomain ft))))
        | L.Let (x, a, b) =>
            (case fnOf a of
               SOME (sp, p, t, body) =>
                 let
                   val s = scheme (st, x, t, true)
                   val st' = bindLocal (st, x, s)
                 in M.Fun ([fundef (sp, st, x, #1 s, p, t, body)], exp (b, st', ctx)) end
             | NONE => exp (a, st, Bind (x, fn s => exp (b, bindLocal (st, x, s), ctx))))
        | L.LetRec (bs, b) =>
            let
              val defs = List.map (fn (x, t, r) => (x, t, own (st, t), r)) bs
              val st' = List.foldl (fn ((x, t, tvs, _), st) => bindLocal (st, x, (tvs, t))) st defs
              fun one (x, t, tvs, r) =
                case fnOf r of
                  SOME (sp, p, _, body) => fundef (sp, st', x, tvs, p, t, body)
                | NONE => bug "a letrec of what is no function"
            in M.Fun (List.map one defs, exp (b, st', ctx)) end
        | L.Seq (a, b) =>
            exp (a, st, Then (fn v =>
                                case v of
                                  A _ => exp (b, st, ctx)
                                | R (r, t) => M.Let (fresh (), ([], t), r, exp (b, st, ctx))))
        | L.SetGlobal (g, a) =>
            atom (a, st, fn (aa, t) => deliver (ctx, st, R (M.SetGlobal (g, instance (aa, t, #2 (globalScheme g))), Ty.unit)))
        | L.Tuple es => atoms (es, st, fn (xs, ts) => deliver (ctx, st, R (M.Tuple xs, Ty.tuple ts)))
        | L.Select (i, a) =>
            atom (a, st, fn (aa, t) =>
                            case Ty.view t of
                              Ty.Tuple ts => deliver (ctx, st, R (M.Select (i, aa), List.nth (ts, i)))
                            | _ => bug ("a field of what has type " ^ Ty.toString t))
        | L.Con (tag, t, a) =>
            atom (a, st, fn (aa, at) =>
                            case openOf (t, tag) of
                              NONE => deliver (ctx, st, R (M.Con (tag, t, aa), t))
                            | SOME (con as {con = f, ...}) => opened (ctx, st, con, M.Con (tag, t, aa), (f, Ty.arrow (at, t)), aa, t))
        | L.Decon (tag, a) =>
            atom (a, st, fn (aa, t) =>
                            case Ty.view t of
                              Ty.Con (stamp, _, args) =>
                                (case Ty.conArg (stamp, args, tag) of
                                   SOME (SOME arg) =>
                                     (case openOf (t, tag) of
                                        NONE => deliver (ctx, st, R (M.Decon (tag, t, aa), arg))
                                      | SOME (con as {decon = f, ...}) =>
                                          opened (ctx, st, con, M.Decon (tag, t, aa), (f, Ty.arrow (t, arg)), aa, arg))
                                 | _ => bug ("constructor " ^ Int.toString tag ^ " of " ^ Ty.toString t))
                            | _ => bug ("a deconstruction of what has type " ^ Ty.toString t))
        | L.ConTag a => atom (a, st, fn (aa, _) => deliver (ctx, st, R (M.ConTag aa, Ty.int)))
        | L.If (c, t, f) =>
            (case tagTest c of
               SOME (v, _) =>
                 (* a test of v's tag, and the tests of it in the else after
                    it: a Case, an arm a tag, and a tag tested again left
                    out, since the else of its first test is where v has
                    another (D8) *)
                 let
                   (* the tags armed so far in a map, not searched for *)
                   fun tests (e, arms, seen) =
                     case e of
                       L.If (c', yes, no) =>
                         (case tagTest c' of
                            SOME (v', tag) =>
                              if v' <> v then (List.rev arms, e)
                              else if IntMap.member (seen, tag) then tests (no, arms, seen)
                              else tests (no, (tag, yes) :: arms, IntMap.insert (seen, tag, ()))
                          | NONE => (List.rev arms, e))
                     | _ => (List.rev arms, e)
                   val (arms, rest) = tests (e, [], IntMap.empty)
                 in
                   atom (L.Var v, st, fn (va, _) =>
                     branch (ctx, fn ctx =>
                       let
                         val arms = List.map (fn (tag, e) => (tag, exp (e, st, ctx))) arms
                       in M.Case (va, arms, SOME (exp (rest, st, ctx))) end))
                 end
             | NONE => atom (c, st, fn (ca, _) => branch (ctx, fn ctx => M.If (ca, exp (t, st, ctx), exp (f, st, ctx)))))
        | L.Switch (x, arms, d) =>
            (* a test of an int's, a char's or a word's value (MatchComp,
               big-adts M9, F3): a Case of it, its arms the values', with a
               default *)
            atom (x, st, fn (xa, _) =>
              branch (ctx, fn ctx =>
                let val arms = List.map (fn (k, e) => (k, exp (e, st, ctx))) arms
                in M.Case (xa, arms, SOME (exp (d, st, ctx))) end))
        | L.Join (j, ps, b, sc) =>
            let
              val ps = List.map (fn (x, t) => (x, scheme (st, x, t, false))) ps
              val () = StampTable.insert (joins, j, List.map #2 ps)
            in
              branch (ctx, fn ctx =>
                             M.Join (j, List.map (fn (x, s) => (x, Ty.forall s)) ps,
                                     exp (b, List.foldl (fn ((x, s), st) => bindLocal (st, x, s)) st ps, ctx), exp (sc, st, ctx)))
            end
        | L.Jump (j, args) => atoms (args, st, fn (xs, _) => jump (j, xs))
        | L.Raise a => atom (a, st, fn (aa, _) => M.Raise aa)
        | L.Handle (a, x, h) =>
            branch (ctx, fn ctx =>
                           M.Handle (exp (a, st, ctx), x, exp (h, bindLocal (st, x, ([], Ty.exn)), ctx)))
        | L.NewExn n => deliver (ctx, st, R (M.NewExn n, Ty.exnCon))
        | L.BuiltinExn k => deliver (ctx, st, R (M.BuiltinExn k, Ty.exnCon))
        | L.MkExn (c, p) =>
            atom (c, st, fn (ca, _) => atom (p, st, fn (pa, _) => deliver (ctx, st, R (M.MkExn (ca, pa), Ty.exn))))
        | L.ExnCon a => atom (a, st, fn (aa, _) => deliver (ctx, st, R (M.ExnCon aa, Ty.exnCon)))
        | L.ExnArg (t, a) => atom (a, st, fn (aa, _) => deliver (ctx, st, R (M.ExnArg (t, aa), t)))
        | L.Prim (p, SOME t, args) => atoms (args, st, fn (xs, _) => deliver (ctx, st, R (M.Prim (p, t, xs), codomain t)))
        | L.Prim (p, NONE, args) =>
            atoms (args, st, fn (xs, ts) =>
                               let
                                 val t =
                                   case (p, List.map (fn t => (t, Ty.view t)) ts) of
                                     ("ref_get", [(r, Ty.Con (_, _, [a]))]) => Ty.arrow (r, a)
                                   | ("poly_eq", [(a, _), _]) => Ty.arrow (Ty.tuple [a, a], Ty.bool)
                                   | ("ptr_eq", [(a, _), _]) => Ty.arrow (Ty.tuple [a, a], Ty.bool)
                                   | _ => bug ("primitive " ^ p ^ " without a type")
                               in deliver (ctx, st, R (M.Prim (p, t, xs), codomain t)) end)
        | L.Mark (sp, a) => mark (sp, exp (a, at (sp, st), ctx))
        | L.Rest _ => bug "the rest of the program inside an expression"

      (* (D4) a constructor whose layout a functor's parameter leaves open,
         made or taken apart as the specification reads it (fast) where its
         descriptor says that it lies so, else by the body's function for it
         (Translate.openFuns). open_fits, the test of a descriptor (an
         imm_eq, Lower), only this makes: the expansion folds it
         (Expand.openTest) *)
      and openOf (t : Ty.ty, tag : int) : Elaborate.openCon option =
        case Ty.view t of
          Ty.Con (stamp, _, _) => if Elaborate.hasOpen stamp then Elaborate.openAt (stamp, tag) else NONE
        | _ => NONE
      and opened (ctx, st, {desc, fields, ...} : Elaborate.openCon, fast : M.rhs, (f, fty), aa : M.atom, res : Ty.ty) : M.exp =
        let
          val call = M.App ((case varAtom (st, f, SOME fty) of A (a, _) => a | R _ => bug "a function of no atom"), [aa])
          val c = fresh ()
          fun test (a, b) =
            M.Let (c, ([], Ty.bool),
                   M.Prim ("open_fits", Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool),
                           [M.Var (desc, []), M.Const (L.CInt (IntInf.fromInt fields), Ty.int)]),
                   M.If (M.Var (c, []), a, b))
        in
          case own (st, res) of
            [] => branch (ctx, fn ctx => test (deliver (ctx, st, R (fast, res)), deliver (ctx, st, R (call, res))))
          (* a value over type variables that no binder around it binds: each
             way gives it abstracted over them, to a join point whose
             parameter is of the forall's type *)
          | tvs =>
              let
                val j = fresh ()
                val y = fresh ()
                fun give r = let val z = fresh () in M.Let (z, (tvs, res), r, M.Jump (j, [M.Var (z, [])])) end
              in
                M.Join (j, [(y, Ty.forall (tvs, res))], deliver (ctx, st, A (M.Var (y, List.map Ty.gen tvs), res)),
                        test (give fast, give call))
              end
        end

      (* a of type t at the type u: a polymorphic value of a variable's at
         the types it has there *)
      and instance (a : M.atom, t : Ty.ty, u : Ty.ty) : M.atom =
        if not (isForall t) then a
        else
          case (a, Ty.instanceAt (t, u)) of
            (M.Var (x, []), SOME ts) => M.Var (x, ts)
          | (M.Global (g, []), SOME ts) => M.Global (g, ts)
          | _ => bug ("a value of type " ^ Ty.toString t ^ " used at " ^ Ty.toString u)

      and atom (e, st, k) = exp (e, st, Then (fn v => atomize (st, true, v, k)))

      and atoms (es, st, k) =
        case es of
          [] => k ([], [])
        | e :: rest => atom (e, st, fn (a, t) => atoms (rest, st, fn (xs, ts) => k (a :: xs, t :: ts)))

      (* A function of Lambda, under its marks: with the innermost, its place. *)
      and fnOf e =
        let
          fun go (e, sp) =
            case e of
              L.Mark (sp, a) => go (a, SOME sp)
            | L.Fn (p, t, body) => SOME (sp, p, t, body)
            | _ => NONE
        in go (e, NONE) end

      (* The function named f under the mark sp, if it is under one,
         abstracting over tyvars, of parameter x and type t; st has f in it
         where f is recursive. *)
      and fundef (sp, st, f, tyvars, x, t, body) : M.fundef =
        let
          val st = case sp of SOME sp => at (sp, st) | NONE => st
          val body = exp (body, bindLocal (inFunction (st, tyvars), x, ([], domain t)), Ret)
        in {name = f, label = IntMap.find (!Translate.funNames, x), place = #place st, tyvars = tyvars, params = [(x, domain t)],
            result = codomain t, body = case sp of SOME sp => mark (sp, body) | NONE => body} end

      val top : state = {scope = IntMap.empty, env = StampTable.table 4096, place = NONE}

      (* ---- the top level ---- *)

      (* A declaration, with the rest of the program in it replaced by (), and
         that rest: the Rest is in tail position of the declaration, which
         every other way out of never returns from. *)
      fun split (e : L.lexp) : L.lexp * L.lexp option =
        case e of
          L.Rest r => (L.Unit, SOME r)
        | L.Seq (a, b) => let val (b', r) = split b in (L.Seq (a, b'), r) end
        | L.Let (x, a, b) => let val (b', r) = split b in (L.Let (x, a, b'), r) end
        | L.LetRec (bs, b) => let val (b', r) = split b in (L.LetRec (bs, b'), r) end
        | L.Mark (sp, a) => let val (a', r) = split a in (L.Mark (sp, a'), r) end
        | L.If (c, t, f) =>
            (case split t of
               (t', SOME r) => (L.If (c, t', f), SOME r)
             | (_, NONE) => let val (f', r) = split f in (L.If (c, t, f'), r) end)
        | L.Switch (x, arms, d) =>
            let
              fun inArms ([], done) = let val (d', r) = split d in (L.Switch (x, List.rev done, d'), r) end
                | inArms ((k, a) :: more, done) =
                    case split a of
                      (a', SOME r) => (L.Switch (x, List.revAppend (done, (k, a') :: more), d), SOME r)
                    | (_, NONE) => inArms (more, (k, a) :: done)
            in inArms (arms, []) end
        | L.Join (j, ps, b, sc) =>
            (case split sc of
               (sc', SOME r) => (L.Join (j, ps, b, sc'), SOME r)
             | (_, NONE) => let val (b', r) = split b in (L.Join (j, ps, b', sc), r) end)
        | _ => (e, NONE)

      (* The globals a declaration sets, wherever in it: a dynamic
         structure's slots are set in the body of a function, an argument
         of the call of RuneDynamic.load, which calls it as the declaration
         runs (Translate) *)
      fun sets (e : L.lexp, acc : int list) : int list =
        let fun all (es, acc) = List.foldl sets acc es
        in
          case e of
            L.SetGlobal (g, a) => sets (a, g :: acc)
          | L.Fn (_, _, b) => sets (b, acc)
          | L.Inst (a, _) => sets (a, acc)
          | L.App (a, b) => all ([a, b], acc)
          | L.Seq (a, b) => all ([a, b], acc)
          | L.Let (_, a, b) => all ([a, b], acc)
          | L.LetRec (bs, b) => sets (b, all (List.map #3 bs, acc))
          | L.Tuple es => all (es, acc)
          | L.Select (_, a) => sets (a, acc)
          | L.Con (_, _, a) => sets (a, acc)
          | L.Decon (_, a) => sets (a, acc)
          | L.ConTag a => sets (a, acc)
          | L.If (c, t, f) => all ([c, t, f], acc)
          | L.Switch (x, arms, d) => all (x :: d :: List.map #2 arms, acc)
          | L.Join (_, _, b, sc) => all ([b, sc], acc)
          | L.Jump (_, es) => all (es, acc)
          | L.Raise a => sets (a, acc)
          | L.Handle (a, _, h) => all ([a, h], acc)
          | L.MkExn (a, b) => all ([a, b], acc)
          | L.ExnCon a => sets (a, acc)
          | L.ExnArg (_, a) => sets (a, acc)
          | L.Prim (_, _, es) => all (es, acc)
          | L.Mark (_, a) => sets (a, acc)
          | _ => acc
        end

      (* The definitions of a declaration: a run of globals set in sequence
         is a function or a value each, consecutive functions one group;
         anything else is done for its effect. *)
      fun defs (d : L.lexp) : M.def list =
        let
          fun run (e, acc) =
            case e of
              L.Seq (L.SetGlobal (g, v), rest) => run (rest, (g, v) :: acc)
            | L.Unit => SOME (List.rev acc)
            | _ => NONE
          fun global (g, v) =
            let
              val s as (tyvars, t) = globalScheme g
              val st = inFunction (top, tyvars)
              (* a polymorphic slot of a record: the step where the slot is
                 of the global's scheme, else bound first *)
              fun slot v =
                case v of
                  R (r, u) =>
                    if not (isForall u) orelse Ty.equal (u, Ty.forall s) then M.Return r
                    else atomize (st, false, v, fn (a, u) => M.Return (M.Atom (instance (a, u, t))))
                | A (a, _) => M.Return (M.Atom a)
            in
              case (fnOf v, v) of
                (SOME (sp, p, _, body), _) => (true, M.Funs [fundef (sp, st, g, tyvars, p, t, body)])
              | (NONE, L.Select _) => (false, M.Val (g, s, exp (v, st, Then slot)))
              | (NONE, _) => (false, M.Val (g, s, exp (v, st, Ret)))
            end
          fun group ([], acc) = List.rev acc
            | group ((true, M.Funs [f]) :: rest, M.Funs fs :: acc) = group (rest, M.Funs (fs @ [f]) :: acc)
            | group ((_, d) :: rest, acc) = group (rest, d :: acc)
        in
          case run (d, []) of
            SOME gs => group (List.map global gs, [])
          | NONE =>
              let
                val gs = List.map (fn g => (g, globalScheme g)) (List.rev (sets (d, [])))
                (* the globals' variables are in scope in the expression that
                   sets them, as a Val's are in its (MidLint: Mid is System F,
                   the linting roadmap's M5): what it binds is not
                   generalised over them again *)
                val tyvars = List.foldl (fn ((_, (vs, _)), acc) =>
                                           List.foldl (fn (a, acc) => if List.exists (fn b => b = a) acc then acc else acc @ [a]) acc vs)
                                        [] gs
              in [M.Do (gs, exp (d, inFunction (top, tyvars), Ret))] end
        end

      (* A type of a definition that names a generic variable no binder
         around it binds -- of a value nothing generalises (`let val [] =
         [] in ... end`, an expression's type left open), or given where a
         use of what abstracts over it needs no particular type (the int
         of `val (f, n) = (fn x => x, 1)`) -- has it made unit, which is
         as good a type as any where nothing fixes it: Mid is System F,
         every type variable bound by a binder around it (the linting
         roadmap's D17, M5) *)
      fun ground (d : M.def) : M.def =
        let
          fun fix (s, t) =
            case Ty.gens t of
              [] => t
            | gs =>
                case List.filter (fn a => not (IntMap.member (s, a))) gs of
                  [] => t
                | out => Ty.subst (List.foldl (fn (a, m) => IntMap.insert (m, a, Ty.unit)) IntMap.empty out) t
        in if M.openTypes d then #1 (M.mapTypesIn fix d) else d end

      fun spine (e : L.lexp, acc : M.def list) : M.def list =
        case e of
          L.Unit => List.rev acc
        | L.Rest r => spine (r, acc)
        | _ =>
            (case split e of
               (d, SOME r) => spine (r, List.revAppend (List.map ground (defs d), acc))
             | (d, NONE) => List.rev (List.revAppend (List.map ground (defs d), acc)))
    in
      globalSchemes := IntMap.empty;
      spine (e, [])
    end
end
