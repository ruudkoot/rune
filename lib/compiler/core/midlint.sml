(* What every Mid keeps (docs/ir.md), checked after the stage that made it
   when --lint is given:
   * scope: every variable is used where its binder is in scope, and every
     global is defined once, by a definition of the top level;
   * unique stamps: every binder's stamp is bound once in the program;
   * join points: a jump is to a join point in scope, which is never one of
     a function around the function the jump is in, with an argument for
     each parameter; a recursive one's (JoinRec) is in scope in its body;
   * types: every expression is checked against the type its context wants
     -- a function's result, the join point's, the global's -- and every
     step's type is found from its atoms; a use of a variable gives a type
     for each variable its binder abstracts over, and has the type its
     scheme has at them;
   * type variables in scope (Mid is System F: the linting roadmap's D17,
     M5): a type names only the variables of the binders around it -- a
     Let's scheme over its type and step, a function's over its
     parameters, result and body, a global's over its definition -- and no
     binder binds one again where it is in scope.
   * rank-N types (D37 (b) of the haskell2010 roadmap): a forall is the
     type of a binder -- a Let's, a parameter's, a join point's -- of a
     function's result, of either side of an arrow and of a tuple's
     component, and a variable bound at one is used at its types or at
     none, as the polymorphic value it is; Mid is impredicative, as System
     F and GHC's Core are (D1 of the mid-proposals roadmap), so a type a
     use is given, and a type a type name or a type variable is given, may
     be or have a forall, checked as a forall elsewhere is (no forall in
     it binds a variable in scope or one of a forall around it).
   * calls: a function of other than one parameter (a worker, M8) is
     called with an argument for each; one of two or more is a value only
     as the closure a call of as many arguments enters, of the curried
     arrow of its parameters (D15 C, Uncurry), and a call through a
     closure of two arguments or more is as many calls of one -- of
     anything but a global function of one parameter;
   * constants, primitives, exceptions' payloads and the casts the
     compiler makes, by IrRules (linting roadmap, M4); a Do sets each
     global it lists on every way that returns, a global is set by the Do
     that lists it, by a Do after it or by a function, and one that is set
     again, by another than its own Do, is read by global_read alone;
   * suspensions (docs/ir.md, Suspensions; the haskell98 roadmap's D4 and
     D57): no cast gives what is no suspension of a suspension, which is a
     force forgotten; a function thunk_make is given is named by nothing
     else, so that no copy of it or call of it runs a suspension's code
     twice; and thunk_blackhole and thunk_self_update are said only by the
     own code of a function, which nothing but thunk_make names. Checked
     where the program has a primitive of suspensions, and so not of
     SML's;
   * casts (functors-units.md, D3) of a
     record's slots (functor_cast, which only Translate's records make: a
     program's own unsafe_cast is not checked): each is to any or from
     any (the erased type, D12 of the mid-proposals roadmap), and none
     cast back from any gives another ground type than the variable bound
     to the cast to any was cast from -- what a slot is where its value is
     known, after the expansion (Expand). It sees a cast through a
     variable bound to it, not through an alias or a join point's
     parameter, and a type variable on either side passes. A value of type
     any is made and used only by a cast (IrRules.anyUse), and any is
     given no argument.
   * the value restriction (D9 B of the mid-proposals roadmap), on what the
     front ends hand over only (checkHandedOver: after the stage that makes
     Mid and after the expansion; a pass may make a sound scheme over what
     is no value): a Let or a Val whose scheme abstracts over a variable
     binds a value -- an atom, a tuple, a field, a constructor's value or
     its argument, a tag, an exception's value, constructor or payload --
     or one of the forms the rule sanctions (restricted).
   A breach is a bug of the compiler, raised as Error.Bug. *)
structure MidLint =
struct
  open Mid

  (* The scheme of a global of a unit before this one, which a unit names
     and does not define (not Pass.whole); set where a session of units
     begins (UnitBasis.startSession), since it is ToMid's to say. *)
  val importedScheme : (int -> scheme option) ref = ref (fn _ => NONE)
  val () = CompilerState.cellRoot ("MidLint.importedScheme", importedScheme)
  (* and of a worker of a function of a unit before (Workers.across), which
     no front end declared: its scheme and the types of its parameters *)
  val importedWorker : (int -> (scheme * Ty.ty list) option) ref = ref (fn _ => NONE)
  val () = CompilerState.cellRoot ("MidLint.importedWorker", importedWorker)
  (* the scheme of a global of an earlier unit's, and the parameters' types
     of one of several *)
  fun schemeBefore (g : int) : scheme option =
    if !Pass.whole then NONE else case !importedWorker g of SOME (s, _) => SOME s | NONE => !importedScheme g
  fun paramsBefore (g : int) : Ty.ty list option = if !Pass.whole then NONE else Option.map #2 (!importedWorker g)

  (* the functor bodies a unit's basis decoded (UnitBasis), the last first,
     to be linted at the next unit's passes (Pipeline.functorBodies) *)
  val pendingBodies : fundef list ref = ref []
  val () = CompilerState.cellRoot ("MidLint.pendingBodies", pendingBodies)

  (* The check, with imperative tables (linting roadmap, M2; E2): the
     binders, the globals and the functions of other than one parameter in
     hash tables, and the variables in scope in one table, entered and left
     as the walk goes -- which stamps' being unique, checked as each is
     bound, makes the same as a map per scope. A message is made only for a
     breach. *)
  (* What a program, or a part of one, is checked in: the scheme of a
     global it names and does not define, the parameters' types of a
     function of several parameters it names and does not define, and
     whether it may set such a global. *)
  type surround = {global : int -> scheme option, nary : int -> Ty.ty list option, sets : bool, setter : int -> bool}

  (* The rules of suspensions over the whole of p (the header's): what
     each function's own code says of them, and how often each function is
     named, and named by thunk_make. *)
  fun suspensions (p : program) : unit =
    let
      fun bug msg = Error.bug msg
      fun isThunkPrim n = n = "thunk_blackhole" orelse n = "thunk_self_update"
      (* every atom's name, counted; thunk_make's arguments, counted *)
      val named : int StampTable.table = StampTable.table 64
      val made : int StampTable.table = StampTable.table 16
      fun count (t, x) = StampTable.bump (t, x)
      (* the functions, in the order the walk meets them *)
      val order : var list ref = ref []
      fun make x = count (made, x)
      fun atom a = case a of Var (x, _) => count (named, x) | Global (g, _) => count (named, g) | Const _ => () | Con0 _ => () | Unit => ()
      (* the functions, and of each whether its own code says thunk_blackhole or thunk_self_update *)
      val functions : bool StampTable.table = StampTable.table 64
      (* own: the function whose own code this is, or NONE at the top level;
         a step's atoms are Mid.atomsOfRhs's (docs/ir.md, Walking Mid) *)
      fun rhs (own : var option, r : rhs) =
        (List.app atom (atomsOfRhs r);
         case r of
           Prim (n, _, xs) =>
             ((case (n, xs) of
                 ("thunk_make", [Var (x, _)]) => make x
               | ("thunk_make", [Global (g, _)]) => make g
               | _ => ());
              if not (isThunkPrim n) then ()
              else case own of
                     SOME f => StampTable.insert (functions, f, true)
                   | NONE => bug (n ^ " outside a function: no suspension's code"))
         | Atom _ => ()
         | App _ => ()
         | Tuple _ => ()
         | Select _ => ()
         | Con _ => ()
         | Decon _ => ()
         | ConTag _ => ()
         | NewExn _ => ()
         | BuiltinExn _ => ()
         | MkExn _ => ()
         | ExnCon _ => ()
         | ExnArg _ => ()
         | SetGlobal _ => ())
      (* an expression's parts, by Mid.fold: the functions it makes walked
         as their own code *)
      and exp (own, e : exp) =
        fold {rhs = fn (r, ()) => rhs (own, r), atom = fn (a, ()) => atom a, jump = fn (_, ()) => (),
              fundef = fn (f, ()) => fundef f} () e
      and fundef (f : fundef) =
        (if isSome (StampTable.find (functions, #name f)) then ()
         else (StampTable.insert (functions, #name f, false); order := #name f :: !order);
         exp (SOME (#name f), #body f))
      val () =
        List.app (fn Val (_, _, e) => exp (NONE, e) | Funs fs => List.app fundef fs | Do (_, e) => exp (NONE, e)) p
      fun uses t x = getOpt (StampTable.find (t, x), 0)
    in
      List.app (fn f =>
                  let val says = getOpt (StampTable.find (functions, f), false)
                  in
                    if uses made f > 0 andalso uses named f > uses made f then
                      bug ("v" ^ Int.toString f ^ ", a suspension's code (thunk_make), is named elsewhere too")
                    else if says andalso uses named f > uses made f then
                      bug ("v" ^ Int.toString f ^ " says thunk_blackhole or thunk_self_update, and is named where no thunk_make makes it")
                    else ()
                  end)
               (List.rev (!order))
    end

  fun checkWith ({global = outer, nary = outerNary, sets, setter} : surround) (p : program) : unit =
    let
      fun bug msg = Error.bug msg
      val mayOuter = sets
      (* the globals that another than the Do that lists them sets, a
         function or a Do after it (a Do's rule), those read as constants,
         and the depth of functions the walk is in *)
      val setAgain : unit StampTable.table = StampTable.table 16
      val constant : unit StampTable.table = StampTable.table 256
      val inFun = ref 0
      (* whether the program has a primitive of suspensions (suspensions) *)
      val suspended = ref false
      val bound : unit StampTable.table = StampTable.table 256
      fun bind x =
        case StampTable.find (bound, x) of
          SOME () => bug ("variable v" ^ Int.toString x ^ " is bound twice")
        | NONE => StampTable.insert (bound, x, ())
      (* the type variables in scope (Mid is System F: the linting roadmap's
         D17, M5): a binder's own -- a Let's scheme over its type and its
         step, a function's over its parameters, result and body, a
         global's over its definition -- and an enclosing one's. A type
         names only those, and no binder binds one again. *)
      val tyScope : unit StampTable.table = StampTable.table 64
      fun bindTvs (what : unit -> string, tvs) =
        List.app (fn a => case StampTable.find (tyScope, a) of
                            SOME () => bug (what () ^ " binds 'a" ^ Int.toString a ^ " again, where it is in scope")
                          | NONE => StampTable.insert (tyScope, a, ())) tvs
      fun leaveTvs tvs = List.app (fn a => StampTable.removeRange (tyScope, a, a + 1)) tvs
      fun scoped (what : unit -> string, t : Ty.ty) =
        case Ty.gens t of
          [] => ()
        | gs => List.app (fn a => if isSome (StampTable.find (tyScope, a)) then ()
                                  else bug (what () ^ " names 'a" ^ Int.toString a ^ ", which no binder around it binds: "
                                            ^ Ty.toString t)) gs
      fun expect (what : unit -> string, t, want) =
        if Ty.equal (t, want) then ()
        else bug (what () ^ " has type " ^ Ty.toString t ^ " where " ^ Ty.toString want ^ " is wanted")
      fun the what () = what
      fun isForall t = case Ty.view t of Ty.Forall _ => true | _ => false

      (* The forms of a type only another front end makes (Ty: D4 of the
         haskell98 roadmap), applied as they may be: a forall is the type of
         a binder, of a function's result, of either side of an arrow or of
         a field (polyTy), and binds no variable in scope or twice; an
         application's head is a type variable, applied to as many types
         wherever it is; a type name is given no more arguments than its
         datatype has parameters, and as many where it is a value's type; and
         what a type name, a type variable applied or a use is given may be a
         forall, checked as one (argTy: Mid is impredicative, D1 of the
         mid-proposals roadmap). Each node once as a value's type and once as
         an argument, so that a type of 2^n nodes as a tree is n here: but
         what a forall in it binds is looked at in each scope (again). *)
      val formed : unit StampTable.table = StampTable.table 256
      val formedArg : unit StampTable.table = StampTable.table 64
      val arities : int StampTable.table = StampTable.table 16
      fun params s =
        if s = Ty.arrowStamp orelse s = Ty.lazyArrowStamp then SOME 2
        else if s = #stamp Types.anyTycon then SOME 0
        else Option.map (List.length o #params) (Ty.datatypeOf s)
      fun given (what, t, s, name, args, exact) =
        case params s of
          SOME n =>
            if List.length args > n orelse exact andalso List.length args < n then
              bug (what () ^ " gives type name " ^ name ^ " " ^ Int.toString (List.length args) ^ " arguments, of its "
                   ^ Int.toString n ^ ": " ^ Ty.toString t)
            else ()
        | NONE => ()
      fun arityOf (what, t, a, n) =
        case StampTable.find (arities, a) of
          SOME m => if m = n then ()
                    else bug (what () ^ " applies 'a" ^ Int.toString a ^ " to " ^ Int.toString n ^ " types, and elsewhere to "
                              ^ Int.toString m ^ ": " ^ Ty.toString t)
        | NONE => StampTable.insert (arities, a, n)
      fun bindsAgain (what, t, v) = bug (what () ^ " has a forall that binds 'a" ^ Int.toString v ^ " again: " ^ Ty.toString t)
      fun inScope v = isSome (StampTable.find (tyScope, v))
      fun again (what, t) = Ty.binds (fn v => inScope v andalso bindsAgain (what, t, v)) t
      (* a value's type, no forall at its head: a global's, which is
         polymorphic at a scheme, a constructor's, a primitive's, an
         exception's payload's; a forall may be either side of an arrow and
         a tuple's component *)
      fun valueTy (what, t) =
        if isSome (StampTable.find (formed, Ty.id t)) then ignore (again (what, t))
        else
          (StampTable.insert (formed, Ty.id t, ());
           case Ty.view t of
             Ty.Gen a => arityOf (what, t, a, 0)
           | Ty.Var _ => ()
           | Ty.Con (s, n, args) => (given (what, t, s, n, args, true); List.app (fn a => argTy (what, a)) args)
           | Ty.Tuple ts => List.app (fn u => polyTy (what, u)) ts
           | Ty.Arrow (a, b) => (polyTy (what, a); polyTy (what, b))
           | Ty.ExnCon => ()
           | Ty.App (h, args) =>
               ((case Ty.view h of
                   Ty.Gen a => arityOf (what, t, a, List.length args)
                 | Ty.Var _ => ()
                 | _ => bug (what () ^ " applies what is no type variable: " ^ Ty.toString t));
                List.app (fn a => argTy (what, a)) args)
           | Ty.Forall _ =>
               bug (what () ^ " is polymorphic, " ^ Ty.toString t
                    ^ ", which only a binder's, a parameter's, a result's or a field's type is"))
      (* a type that may be a forall: a binder's, a parameter's, a
         function's result's, either side of an arrow, a field's *)
      and polyTy (what, t) =
        case Ty.view t of
          Ty.Forall _ => forallTy (what, t)
        | _ => valueTy (what, t)
      (* a polymorphic type: its variables bound in its body *)
      and forallTy (what, t) =
        case Ty.view t of
          Ty.Forall (vs, b) =>
            (List.app (fn v => if inScope v orelse List.length (List.filter (fn w => w = v) vs) > 1 then bindsAgain (what, t, v)
                               else ()) vs;
             bindTvs (what, vs); polyTy (what, b); leaveTvs vs)
        | _ => valueTy (what, t)
      (* a type given a type name or a type variable, or at which a use is:
         of a higher kind where it is a type name given fewer arguments, and
         a forall where it is one, since a type variable may stand for a
         polymorphic type (Mid is impredicative, as System F and GHC's Core
         are: D1 of the mid-proposals roadmap) *)
      and argTy (what, t) =
        if isSome (StampTable.find (formedArg, Ty.id t)) then ignore (again (what, t))
        else
          (StampTable.insert (formedArg, Ty.id t, ());
           case Ty.view t of
             Ty.Con (s, n, args) => (given (what, t, s, n, args, false); List.app (fn a => argTy (what, a)) args)
           | Ty.Gen _ => ()
           | Ty.Forall _ => forallTy (what, t)
           | _ => valueTy (what, t))

      (* the functions, global and local, of other than one parameter: the
         types of their parameters *)
      val nary : Ty.ty list StampTable.table = StampTable.table 256
      fun naryOf (f : fundef) =
        case #params f of
          [_] => ()
        | ps => StampTable.insert (nary, #name f, List.map #2 ps)
      fun naryParams x = case StampTable.find (nary, x) of SOME ps => SOME ps | NONE => outerNary x
      fun isNary x = isSome (naryParams x)

      (* the globals, from their definitions *)
      val globals : scheme StampTable.table = StampTable.table 256
      fun define (g, s) =
        case StampTable.find (globals, g) of
          SOME _ => bug ("global g" ^ Int.toString g ^ " is defined twice")
        | NONE => StampTable.insert (globals, g, s)
      fun schemeOf (f : fundef) : scheme = (#tyvars f, funTy f)
      (* the global functions of one parameter: an application of one is a
         known call, of one argument *)
      val unary : unit StampTable.table = StampTable.table 256
      val () =
        List.app (fn Val (g, s, _) => define (g, s)
                   | Funs fs => List.app (fn f => (define (#name f, schemeOf f); naryOf f;
                                                   case #params f of [_] => StampTable.insert (unary, #name f, ()) | _ => ())) fs
                   | Do (gs, _) => List.app define gs) p
      (* the place of the Do that lists each global of one, and that of the
         definition the walk is in: which may be set there *)
      val listed : int StampTable.table = StampTable.table 64
      val _ = List.foldl (fn (d, i) => ((case d of Do (gs, _) => List.app (fn (g, _) => StampTable.insert (listed, g, i)) gs | _ => ()); i + 1)) 0 p
      val current = ref 0
      fun settable g =
        case StampTable.find (listed, g) of
          SOME i => !inFun > 0 orelse i <= !current
        | NONE => mayOuter andalso not (isSome (StampTable.find (globals, g)))

      fun instance (what : unit -> string, (tyvars, t) : scheme, args, poly : bool) =
        let
          val k = List.length args
          val n = List.length tyvars
          fun at (vs, ts) = ListPair.foldl (fn (a, u, s) => IntMap.insert (s, a, u)) IntMap.empty (vs, ts)
          fun wrong m = bug (what () ^ " abstracts over " ^ Int.toString m ^ " variables and is given " ^ Int.toString k ^ " types")
        in
          (* at fewer types than its variables, where a polymorphic value
             may be (a field, a tuple's component or a constructor's
             argument, a Let's step at a scheme of its own, or what goes
             where a forall is wanted: atomFor), the binder at its scheme,
             the first variables given: a forall of the rest -- a function
             Lift took out of one around it is given the outer one's first
             (Lift.program) *)
          if poly andalso k < n then Ty.forall (List.drop (tyvars, k), Ty.subst (at (List.take (tyvars, k), args)) t)
          else if k = n then (if n = 0 then t else Ty.subst (at (tyvars, args)) t)
          else
            (* a binder whose type is a forall (a parameter's, a Let's, a
               join point's: rank-N types) at its scheme's types and then
               the forall's: its body at them *)
            case Ty.view t of
              Ty.Forall (vs, _) =>
                if k = n + List.length vs then
                  valOf (Ty.instantiate (Ty.subst (at (tyvars, List.take (args, n))) t, List.drop (args, n)))
                else wrong (n + List.length vs)
            | _ => wrong n
        end

      (* the variables in scope, each with its scheme: entered where it is
         bound and left where its scope ends *)
      val scope : scheme StampTable.table = StampTable.table 256
      fun enter (x, s) = StampTable.insert (scope, x, s)
      fun leave x = StampTable.removeRange (scope, x, x + 1)

      (* the variables whose value is a cast to any, of the type cast from *)
      val toAny : Ty.ty StampTable.table = StampTable.table 64
      fun ground t =
        case Ty.view t of
          Ty.Gen _ => false
        | Ty.Var _ => false
        | Ty.Con (_, _, args) => List.all ground args
        | Ty.Tuple ts => List.all ground ts
        | Ty.Arrow (a, b) => ground a andalso ground b
        | Ty.ExnCon => true
        | Ty.App _ => false
        | Ty.Forall _ => false
      fun noteCast (x, r) =
        case r of
          Prim ("functor_cast", t, [_]) =>
            (case Ty.view t of
               Ty.Arrow (d, c) => if Ty.isAny c andalso not (Ty.isAny d)
                                  then StampTable.insert (toAny, x, d) else ()
             | _ => ())
        | _ => ()
      fun castBack (t, a) =
        case (Ty.view t, a) of
          (Ty.Arrow (d, c), Var (x, _)) => castFrom (d, c, x)
        | (Ty.Arrow (d, c), Global (x, _)) => castFrom (d, c, x)
        | _ => ()
      and castFrom (d, c, x) =
        if not (Ty.isAny d) then ()
        else
          case StampTable.find (toAny, x) of
            SOME from =>
              if ground from andalso ground c andalso not (Ty.equal (from, c)) then
                bug ("v" ^ Int.toString x ^ ", cast to any from " ^ Ty.toString from ^ ", is cast back to " ^ Ty.toString c)
              else ()
          | NONE => ()

      fun conArg (what, t, tag) =
        case Ty.view t of
          Ty.Con (stamp, _, args) =>
            (case Ty.conArg (stamp, args, tag) of
               SOME a => a
             | NONE => bug (what ^ ": " ^ Ty.toString t ^ " has no constructor " ^ Int.toString tag))
        | _ => bug (what ^ ": " ^ Ty.toString t ^ " is no datatype")

      (* an atom, which must not be a function of other than one parameter:
         such a one is only called (callee) *)
      fun atom (a : atom) : Ty.ty = atomAt (false, a)
      (* an atom where a polymorphic value may be (instance) *)
      and fieldAtom (a : atom) : Ty.ty = atomAt (true, a)
      (* an atom where a value of type want goes: a polymorphic one where
         want is a forall (rank-N types: an argument, a jump's, a result, a
         Let's step) *)
      and atomFor (a : atom, want : Ty.ty) : Ty.ty = atomAt (isForall want, a)
      and atomAt (poly, a : atom) : Ty.ty =
        case a of
          Var (x, _) => if isNary x then naryValue ("v" ^ Int.toString x, x, calleeAt (poly, a)) else calleeAt (poly, a)
        | Global (g, _) => if isNary g then naryValue ("g" ^ Int.toString g, g, calleeAt (poly, a)) else calleeAt (poly, a)
        | _ => calleeAt (poly, a)
      (* a function of two parameters or more as a value (D15 C): the closure
         a call of as many arguments enters, whose type is the curried
         arrow of its parameters, under the forall of a polymorphic field's
         (instance) *)
      and naryValue (what, x, t) =
        case (naryParams x, Ty.view t) of
          (SOME (_ :: _ :: _), Ty.Arrow (d, res)) =>
            (case Ty.view d of
               Ty.Tuple ds => List.foldr (fn (p, acc) => Ty.arrow (p, acc)) res ds
             | _ => bug (what ^ ", a function of other than one parameter, has type " ^ Ty.toString t))
        | (SOME (_ :: _ :: _), Ty.Forall (vs, b)) => Ty.forall (vs, naryValue (what, x, b))
        | _ => bug (what ^ ", a function of other than one parameter, used as a value")

      and callee (a : atom) : Ty.ty = calleeAt (false, a)
      and calleeAt (poly, a : atom) : Ty.ty =
        case a of
          Var (x, args) =>
            (List.app (fn t => (scoped (fn () => "a use of v" ^ Int.toString x, t); argTy (fn () => "a use of v" ^ Int.toString x, t)))
                      args;
             case StampTable.find (scope, x) of
               SOME s => instance (fn () => "v" ^ Int.toString x, s, args, poly)
             | NONE => bug ("variable v" ^ Int.toString x ^ " is not in scope"))
        | Global (g, args) =>
            (StampTable.insert (constant, g, ());
             if isSome (StampTable.find (Ty.setAgain, g)) then bug ("global g" ^ Int.toString g ^ ", which is set again, is read as a constant") else ();
             globalAt (poly, g, args))
        | Const (c, t) => (Option.app bug (IrRules.const (c, t)); t)
        | Con0 (tag, t) =>
            (scoped (the "a nullary constructor", t); valueTy (the "a nullary constructor", t);
             case conArg ("a nullary constructor", t, tag) of
               NONE => t
             | SOME _ => bug ("constructor " ^ Int.toString tag ^ " of " ^ Ty.toString t ^ " is not nullary"))
        | Unit => Ty.unit
      and globalAt (poly, g, args) =
            (List.app (fn t => (scoped (fn () => "a use of g" ^ Int.toString g, t); argTy (fn () => "a use of g" ^ Int.toString g, t)))
                      args;
             case StampTable.find (globals, g) of
               SOME s => instance (fn () => "g" ^ Int.toString g, s, args, poly)
             | NONE =>
                 case outer g of
                   SOME s => instance (fn () => "g" ^ Int.toString g, s, args, poly)
                 | NONE => bug ("global g" ^ Int.toString g ^ " is not defined"))

      fun rhs (r : rhs) : Ty.ty =
        case r of
          Atom a => atom a
        | App (f, args) =>
            let
              val name = case f of Var (x, _) => SOME x | Global (g, _) => SOME g | _ => NONE
              val n = case Option.mapPartial naryParams name of SOME ps => List.length ps | NONE => 1
              val ft = callee f
              fun wrong () = bug ("an application of what has type " ^ Ty.toString ft)
              (* a call through a closure of two arguments or more (D15 C), as
                 many calls of one would be: each argument of the domain of
                 what the one before gives -- but not of a global function of
                 one parameter, whose application is a known call, of one *)
              fun curried () =
                (case f of
                   Global (g, _) =>
                     if isSome (StampTable.find (unary, g))
                     then bug ("g" ^ Int.toString g ^ ", a function of one parameter, given " ^ Int.toString (List.length args)
                               ^ " arguments")
                     else ()
                 | _ => ();
                 List.foldl (fn (a, t) => case Ty.view t of
                                            Ty.Arrow (d, res) => (expect (the "an argument", atomFor (a, d), d); res)
                                          | _ => wrong ()) ft args)
            in
              if n = 1 andalso List.length args >= 2 then curried () else
              case (Ty.view ft, args) of
                (Ty.Arrow (d, res), [a]) =>
                  if n = 1 then (expect (the "an argument", atomFor (a, d), d); res)
                  else bug ("a function of " ^ Int.toString n ^ " parameters given 1 argument")
              | (Ty.Arrow (d, res), _) =>
                  (case Ty.view d of
                     Ty.Tuple ds =>
                       if n = List.length args andalso n = List.length ds then
                         (ListPair.app (fn (a, d) => expect (the "an argument", atomFor (a, d), d)) (args, ds); res)
                       else bug ("a function of " ^ Int.toString n ^ " parameters given " ^ Int.toString (List.length args)
                                 ^ " arguments")
                   | _ => wrong ())
              | _ => wrong ()
            end
        | Prim (p, t, args) =>
            (if String.isPrefix "thunk_" p then suspended := true else ();
             scoped (fn () => "primitive " ^ p, t); valueTy (fn () => "primitive " ^ p, t);
             (case (p, args) of ("functor_cast", [a]) => castBack (t, a) | _ => ());
             (* its description's, and a cast's origin's rule (IrRules.use):
                a record's slot is any, a functor_cast to it or from it *)
             Option.app bug (IrRules.use (p, t));
             (* open_layout's descriptor is a CInt given its datatype, and
                what global_read reads a global *)
             let
               val layout = p = "open_layout"
               val read = p = "global_read"
               fun arg (a, d) =
                 case a of
                   Global (g, ts) => if read then globalAt (false, g, ts) else atomFor (a, d)
                 | _ =>
                     if read then bug "a global_read of what is no global"
                     else case a of Const (Literal.CInt _, t) => if layout then t else atom a | _ => atomFor (a, d)
             in
             case Ty.view t of
               Ty.Arrow (d, res) =>
                 (case (args, Ty.view d) of
                    ([a], _) => expect (fn () => "the argument of " ^ p, arg (a, d), d)
                  | (xs, Ty.Tuple ds) =>
                      if List.length xs = List.length ds then
                        ListPair.app (fn (x, d) => expect (fn () => "an argument of " ^ p, arg (x, d), d)) (xs, ds)
                      else bug ("primitive " ^ p ^ " of type " ^ Ty.toString t ^ " given "
                                ^ Int.toString (List.length xs) ^ " arguments")
                  | _ => bug ("primitive " ^ p ^ " of type " ^ Ty.toString t);
                  res)
             | _ => bug ("primitive " ^ p ^ " of type " ^ Ty.toString t)
             end)
        | Tuple xs => Ty.tuple (List.map fieldAtom xs)
        | Select (i, a) =>
            let val t = atom a
            in
              case Ty.view t of
                Ty.Tuple ts =>
                  if i >= 0 andalso i < List.length ts then List.nth (ts, i)
                  else bug ("field " ^ Int.toString i ^ " of a tuple of " ^ Int.toString (List.length ts))
              | _ => bug ("a field of what has type " ^ Ty.toString t)
            end
        | Con (tag, t, a) =>
            (scoped (the "a constructor", t); valueTy (the "a constructor", t);
             case conArg ("a constructor", t, tag) of
               (* a field, which may be polymorphic, as a tuple's component *)
               SOME arg => (expect (the "the argument of a constructor", fieldAtom a, arg); t)
             | NONE => bug ("constructor " ^ Int.toString tag ^ " of " ^ Ty.toString t ^ " takes no argument"))
        | Decon (tag, t, a) =>
            (scoped (the "a deconstruction", t); valueTy (the "a deconstruction", t);
             expect (the "what a deconstruction takes apart", atom a, t);
             case conArg ("a deconstruction", t, tag) of
               SOME arg => arg
             | NONE => bug ("constructor " ^ Int.toString tag ^ " of " ^ Ty.toString t ^ " has no argument"))
        | ConTag a =>
            let val t = atom a
            in
              case Ty.view t of
                Ty.Con (stamp, _, _) =>
                  if isSome (Ty.datatypeOf stamp) then Ty.int
                  else bug ("the tag of what has type " ^ Ty.toString t ^ ", which is no datatype")
              | _ => bug ("the tag of what has type " ^ Ty.toString t)
            end
        | NewExn _ => Ty.exnCon
        | BuiltinExn _ => Ty.exnCon
        | MkExn (c, p) =>
            (expect (the "an exception constructor", atom c, Ty.exnCon);
             let val t = atom p
             in case c of
                  Var (x, _) => Option.app bug (IrRules.payload (x, t))
                | Global (g, _) => Option.app bug (IrRules.payload (g, t))
                | _ => ()
             end;
             Ty.exn)
        | ExnCon a => (expect (the "an exception", atom a, Ty.exn); Ty.exnCon)
        | ExnArg (t, a) =>
            (scoped (the "an exception's payload", t); valueTy (the "an exception's payload", t);
             expect (the "an exception", atom a, Ty.exn); t)
        | SetGlobal (g, a) =>
            (if !inFun = 0 andalso StampTable.find (listed, g) = SOME (!current) then () else StampTable.insert (setAgain, g, ());
             if settable g then () else bug ("global g" ^ Int.toString g ^ " is set, which no Do before lists");
             case (StampTable.find (globals, g), if mayOuter then outer g else NONE) of
               (SOME (_, t), _) => (expect (fn () => "the value of global g" ^ Int.toString g, atom a, t); Ty.unit)
             | (NONE, SOME (_, t)) => (expect (fn () => "the value of global g" ^ Int.toString g, atom a, t); Ty.unit)
             | (NONE, NONE) => bug ("global g" ^ Int.toString g ^ " is not defined"))

      (* e, where the join points in labels are in scope, wanted to have
         type want *)
      fun exp (labels : Ty.ty list IntMap.map, e : exp, want : Ty.ty) : unit =
        case e of
          Let (x, s as (tvs, t), r, b) =>
            (bindTvs (fn () => "v" ^ Int.toString x, tvs);
             scoped (fn () => "the type of v" ^ Int.toString x, t);
             polyTy (fn () => "the type of v" ^ Int.toString x, t);
             (* a step whose value is polymorphic (a forall: a field's, or a
                variable's at no types) is bound at its scheme, or at its
                own type where that is the forall *)
             let val rt = case (r, tvs) of (Atom a, _ :: _) => fieldAtom a | (Atom a, []) => atomFor (a, t) | _ => rhs r
             in
               case Ty.view rt of
                 Ty.Forall _ => expect (fn () => "the value of v" ^ Int.toString x, rt, Ty.forall (tvs, t))
               | _ => expect (fn () => "the value of v" ^ Int.toString x, rt, t)
             end;
             leaveTvs tvs;
             bind x;
             noteCast (x, r);
             enter (x, s); exp (labels, b, want); leave x)
        | Fun (fs, b) =>
            (List.app (fn f => (bind (#name f); naryOf f; enter (#name f, schemeOf f))) fs;
             List.app fundef fs;
             exp (labels, b, want);
             List.app (fn f => leave (#name f)) fs)
        | Join (j, params, body, sc) =>
            (bind j;
             List.app (fn (x, t) => (bind x; scoped (fn () => "the type of v" ^ Int.toString x, t);
                                     polyTy (fn () => "the type of v" ^ Int.toString x, t))) params;
             List.app (fn (x, t) => enter (x, ([], t))) params;
             exp (labels, body, want);
             List.app (fn (x, _) => leave x) params;
             exp (IntMap.insert (labels, j, List.map #2 params), sc, want))
        (* a loop (mid-proposals M4): its label in scope in its body too, which
           is in tail position as its scope is; its parameters' types are
           what every jump to it gives, from inside or out *)
        | JoinRec (j, params, body, sc) =>
            (bind j;
             List.app (fn (x, t) => (bind x; scoped (fn () => "the type of v" ^ Int.toString x, t);
                                     polyTy (fn () => "the type of v" ^ Int.toString x, t))) params;
             List.app (fn (x, t) => enter (x, ([], t))) params;
             let val labels' = IntMap.insert (labels, j, List.map #2 params)
             in
               exp (labels', body, want);
               List.app (fn (x, _) => leave x) params;
               exp (labels', sc, want)
             end)
        | Jump (j, args) =>
            (case IntMap.find (labels, j) of
               SOME ts =>
                 if List.length ts = List.length args then
                   ListPair.app (fn (a, t) => expect (fn () => "an argument of join point j" ^ Int.toString j, atomFor (a, t), t))
                                (args, ts)
                 else bug ("join point j" ^ Int.toString j ^ " given " ^ Int.toString (List.length args) ^ " arguments")
             | NONE => bug ("join point j" ^ Int.toString j ^ " is not in scope"))
        | If (c, t, f) => (expect (the "a condition", atom c, Ty.bool); exp (labels, t, want); exp (labels, f, want))
        | Handle (a, x, h) =>
            (exp (labels, a, want); bind x; enter (x, ([], Ty.exn)); exp (labels, h, want); leave x)
        | Raise a => expect (the "what is raised", atom a, Ty.exn)
        | Return (Atom a) => expect (the "a result", atomFor (a, want), want)
        | Return r => expect (the "a result", rhs r, want)
        | Mark (_, a) => exp (labels, a, want)
        (* a test of the tag of a datatype's value: each arm a constructor of
           it, once, and a default unless the arms are every constructor;
           its constructors are its tags 0 to n - 1, and each tag's arms
           are counted once (big-adts, M8: a search of the others' for
           each was quadratic in the arms); of an int's, a char's or a
           word's value, each arm a value, once, one that a word or a char is,
           and a default (big-adts M9, F3) *)
        | Case (a, arms, d) =>
            let
              val t = atom a
              (* a datatype's number of tags, ~1 of an int, ~2 of a word, ~3
                 of a char: its datatype found once *)
              val n =
                case Ty.view t of
                  Ty.Con (s, _, _) =>
                    (case Ty.datatypeOf s of
                       SOME {cons, ...} => Vector.length cons
                     | NONE =>
                         if s = #stamp Types.intTycon then ~1
                         else if s = #stamp Types.wordTycon then ~2
                         else if s = #stamp Types.charTycon then ~3
                         else bug ("a case of what has type " ^ Ty.toString t))
                | _ => bug ("a case of what has type " ^ Ty.toString t)
            in
              if n < 0 then
                (List.foldl (fn ((v, e), seen) =>
                               (if IntMap.member (seen, v) then bug ("a case of " ^ Ty.toString t ^ " has two arms of " ^ Int.toString v)
                                else ();
                                if n < ~1 andalso (v < 0 orelse n = ~3 andalso v > 255)
                                then bug ("a case of " ^ Ty.toString t ^ " has an arm of " ^ Int.toString v ^ ", which no "
                                          ^ (if n = ~2 then "word" else "char") ^ " is")
                                else ();
                                exp (labels, e, want);
                                IntMap.insert (seen, v, ())))
                            IntMap.empty arms;
                 case d of
                   SOME e => exp (labels, e, want)
                 | NONE => bug ("a case of " ^ Ty.toString t ^ " with no default"))
              else
              let
              (* how many arms are of a tag: counted in a table where they
                 are many *)
              val countOf =
                if List.length arms <= 8 then (fn tag => List.foldl (fn ((u, _), k) => if u = tag then k + 1 else k) 0 arms)
                else
                  let val counts : int StampTable.table = StampTable.table 16
                  in List.app (fn (tag, _) => StampTable.bump (counts, tag)) arms; fn tag => getOpt (StampTable.find (counts, tag), 0) end
              fun arm (tag, e) =
                (if tag >= 0 andalso tag < n then ()
                 else bug ("a case of " ^ Ty.toString t ^ " has an arm of tag " ^ Int.toString tag ^ ", which it has not");
                 if countOf tag > 1
                 then bug ("a case of " ^ Ty.toString t ^ " has two arms of tag " ^ Int.toString tag) else ();
                 exp (labels, e, want))
            in
              List.app arm arms;
              case d of
                SOME e => exp (labels, e, want)
              | NONE =>
                  (* every arm of a tag of it, and none twice: every tag has
                     one where there are n *)
                  if List.length arms = n then ()
                  else bug ("a case of " ^ Ty.toString t ^ " with no default has no arm of every tag")
            end
            end

      and fundef (f as {tyvars, params, result, body, ...} : fundef) =
        if null params then bug ("function v" ^ Int.toString (#name f) ^ " has no parameter")
        else
          (bindTvs (fn () => "function v" ^ Int.toString (#name f), tyvars);
           List.app (fn (x, t) => (bind x; scoped (fn () => "the type of v" ^ Int.toString x, t);
                                   polyTy (fn () => "the type of v" ^ Int.toString x, t))) params;
           scoped (fn () => "the result of function v" ^ Int.toString (#name f), result);
           polyTy (fn () => "the result of function v" ^ Int.toString (#name f), result);
           List.app (fn (x, t) => enter (x, ([], t))) params;
           inFun := !inFun + 1;
           exp (IntMap.empty, body, result);
           inFun := !inFun - 1;
           List.app (fn (x, _) => leave x) params;
           leaveTvs tyvars)

      (* The globals set on every way through e that returns, NONE where
         none returns (a raise): a Do sets each it lists on every way that
         returns (linting roadmap, M4) -- after simplify, one that always
         raises still lists what it no longer sets. A handler's way may
         leave its body anywhere, so it is the handler's alone. A global a
         function sets is the exception: a dynamic module's slots are set
         by the function the runtime is given, at the load and at each
         reload (Translate, RuneDynamic.take), which Lift may move out of
         the Do *)
      fun meet (NONE, b) = b
        | meet (a, NONE) = a
        | meet (SOME a, SOME b) = SOME (IntMap.filteri (fn (g, _) => IntMap.member (b, g)) a)
      fun sets (joins : unit IntMap.map option IntMap.map, e : exp) : unit IntMap.map option =
        let
          fun step (SetGlobal (g, _), k) = Option.map (fn m => IntMap.insert (m, g, ())) k
            | step (_, k) = k
        in
          case e of
            Let (_, _, r, b) => step (r, sets (joins, b))
          | Fun (_, b) => sets (joins, b)
          | Join (j, _, body, sc) => sets (IntMap.insert (joins, j, sets (joins, body)), sc)
          (* a way round the loop and out sets what a way out of the body
             does, and more: the body's own ways out are what it sets *)
          | JoinRec (j, _, body, sc) => sets (IntMap.insert (joins, j, sets (IntMap.insert (joins, j, NONE), body)), sc)
          | Jump (j, _) => (case IntMap.find (joins, j) of SOME k => k | NONE => SOME IntMap.empty)
          | If (_, t, f) => meet (sets (joins, t), sets (joins, f))
          | Handle (a, _, h) => meet (sets (joins, a), sets (joins, h))
          | Raise _ => NONE
          | Return r => step (r, SOME IntMap.empty)
          | Mark (_, a) => sets (joins, a)
          | Case (_, arms, d) => List.foldl (fn (e, k) => meet (sets (joins, e), k)) NONE (caseExps (arms, d))
        end

      fun valueOf e = case e of Mark (_, e) => valueOf e | Return r => SOME r | _ => NONE
      (* each Do's globals and what it sets on every way, checked once
         every function is seen *)
      val dos : ((var * scheme) list * unit IntMap.map) list ref = ref []
      fun def d =
        case d of
          Val (g, (tvs, t), e) =>
            (bind g;
             bindTvs (fn () => "g" ^ Int.toString g, tvs);
             scoped (fn () => "the type of g" ^ Int.toString g, t);
             valueTy (fn () => "the type of g" ^ Int.toString g, t);
             exp (IntMap.empty, e, t);
             leaveTvs tvs;
             Option.app (fn r => noteCast (g, r)) (valueOf e))
        | Funs fs => List.app (fn f => (bind (#name f); fundef f)) fs
        | Do (gs, e) =>
            let
              (* the type variables of the globals' schemes, each once: one
                 declaration may give two globals its variables *)
              val tvs = List.foldl (fn ((_, (vs, _)), acc) => List.foldl (fn (a, acc) => if List.exists (fn b => b = a) acc then acc else a :: acc) acc vs)
                                   [] gs
            in
             List.app (fn (g, _) => bind g) gs;
             bindTvs (fn () => "a Do", tvs);
             List.app (fn (g, (_, t)) => (scoped (fn () => "the type of g" ^ Int.toString g, t);
                                         valueTy (fn () => "the type of g" ^ Int.toString g, t))) gs;
             exp (IntMap.empty, e, Ty.unit);
             leaveTvs tvs;
             case sets (IntMap.empty, e) of
               NONE => ()
             | SOME set => dos := (gs, set) :: !dos
            end
      (* a global that is set again is read where its value is wanted, by
         global_read: a constant in no other place *)
      fun changing gs =
        case List.find (fn (g, _) => isSome (StampTable.find (constant, g)) andalso isSome (StampTable.find (setAgain, g))) gs of
          SOME (g, _) => bug ("global g" ^ Int.toString g ^ ", which is set again, is read as a constant")
        | NONE => ()
      fun unset (gs, set) =
        case List.find (fn (g, _) => not (IntMap.member (set, g) orelse isSome (StampTable.find (setAgain, g)) orelse setter g)) gs of
          SOME (g, _) => bug ("a Do lists g" ^ Int.toString g ^ ", which a way of it that returns does not set")
        | NONE => ()
      (* A global the top level reads before the definition that gives it
         its value: what a Val's or a Do's expression reads, outside the
         functions it makes, of a global a Val or a Do after it defines, or
         a Val itself; or of a function after it, but for a call of it,
         which reads no global *)
      val place : int StampTable.table = StampTable.table 256
      val functions : unit StampTable.table = StampTable.table 256
      val _ = List.foldl (fn (d, i) =>
                             ((case d of
                                 Val (g, _, _) => StampTable.insert (place, g, i)
                               | Funs fs => List.app (fn f => (StampTable.insert (place, #name f, i);
                                                               StampTable.insert (functions, #name f, ()))) fs
                               | Do (gs, _) => List.app (fn (g, _) => StampTable.insert (place, g, i)) gs);
                              i + 1)) 0 p
      fun early (i, own) =
        let
          fun read g =
            case StampTable.find (place, g) of
              SOME j => if j > i orelse (own andalso j = i)
                        then bug ("global g" ^ Int.toString g ^ " is read at the top level before its definition")
                        else ()
            | NONE => ()
          fun atom a = case a of Global (g, _) => read g | _ => ()
          fun rhs r =
            case r of
              Atom a => atom a
            | App (Global (g, _), args) => (if isSome (StampTable.find (functions, g)) then () else read g; List.app atom args)
            | App (f, args) => (atom f; List.app atom args)
            | Prim (_, _, args) => List.app atom args
            | Tuple args => List.app atom args
            | Select (_, a) => atom a
            | Con (_, _, a) => atom a
            | Decon (_, _, a) => atom a
            | ConTag a => atom a
            | MkExn (a, b) => (atom a; atom b)
            | ExnCon a => atom a
            | ExnArg (_, a) => atom a
            | SetGlobal (_, a) => atom a
            | NewExn _ => ()
            | BuiltinExn _ => ()
          fun exp e =
            case e of
              Let (_, _, r, b) => (rhs r; exp b)
            | Fun (_, b) => exp b
            | Join (_, _, b, sc) => (exp b; exp sc)
            | JoinRec (_, _, b, sc) => (exp b; exp sc)
            | Jump (_, args) => List.app atom args
            | If (a, t, f) => (atom a; exp t; exp f)
            | Handle (a, _, h) => (exp a; exp h)
            | Raise a => atom a
            | Return r => rhs r
            | Mark (_, a) => exp a
            | Case (a, arms, d) => (atom a; List.app exp (caseExps (arms, d)))
        in exp end
    in
      List.app (fn d => (def d; current := !current + 1)) p;
      List.app unset (List.rev (!dos));
      List.app (fn Do (gs, _) => changing gs | _ => ()) p;
      ignore (List.foldl (fn (d, i) =>
                            ((case d of
                                Val (_, _, e) => early (i, true) e
                              | Do (_, e) => early (i, false) e
                              | Funs _ => ());
                             i + 1)) 0 p);
      if !suspended then suspensions p else ()
    end

  (* The value restriction (D9 B of the mid-proposals roadmap; the
     header's): a Let or a Val whose scheme abstracts over a variable binds
     a value, or a step the rule sanctions, each known by its form, not
     trusted:
     * functor_cast, a record's slot (Translate);
     * a call of an open datatype's constructor (Translate.openFuns): a
       function, local or global, every way of whose body that returns
       gives an open_cast's value, which only those functions make -- the
       mark Translate leaves, which the expansion's copies keep;
     * thunk_make, and an unsafe_cast to a suspension (rhc's lazy values);
     * global_read, the value of a global;
     * the call of the local function of unit defined just before it, at
       the Let's variables (rhc's polymorphic results: polyResult and
       polyValue of CoreToMid, M1 of the roadmap).
     A Val's expression is a value where each of its steps is, a function
     made in it aside, and it returns one; no test, join point or raise. *)
  fun restricted (p : program) : unit =
    let
      fun bug msg = Error.bug msg
      (* the open constructors' functions, local (opens) and global
         (openGlobals): every result an open_cast's, and one at least *)
      val opens : unit StampTable.table = StampTable.table 16
      val openGlobals : unit StampTable.table = StampTable.table 16
      fun openShaped (e : exp) : bool =
        let
          fun go e =
            case e of
              Let (_, _, _, b) => go b
            | Fun (_, b) => go b
            | Join (_, _, body, sc) => go body andalso go sc
            | JoinRec (_, _, body, sc) => go body andalso go sc
            | Jump _ => true
            | If (_, t, f) => go t andalso go f
            | Handle (a, _, h) => go a andalso go h
            | Raise _ => true
            | Return (Prim ("open_cast", _, _)) => true
            | Return _ => false
            | Mark (_, a) => go a
            | Case (_, arms, d) => List.all go (caseExps (arms, d))
          fun some e =
            case e of
              Let (_, _, _, b) => some b
            | Fun (_, b) => some b
            | Join (_, _, body, sc) => some body orelse some sc
            | JoinRec (_, _, body, sc) => some body orelse some sc
            | If (_, t, f) => some t orelse some f
            | Handle (a, _, h) => some a orelse some h
            | Return (Prim ("open_cast", _, _)) => true
            | Mark (_, a) => some a
            | Case (_, arms, d) => List.exists some (caseExps (arms, d))
            | _ => false
        in go e andalso some e end
      fun noteOpen (t : unit StampTable.table) (f : fundef) = if openShaped (#body f) then StampTable.insert (t, #name f, ()) else ()
      val () = List.app (fn Funs fs => List.app (noteOpen openGlobals) fs | _ => ()) p
      fun isValue (r : rhs) =
        case r of
          Atom _ => true | Tuple _ => true | Select _ => true | Con _ => true | Decon _ => true | ConTag _ => true
        | MkExn _ => true | ExnCon _ => true | ExnArg _ => true | BuiltinExn _ => true
        | App _ => false | Prim _ => false | NewExn _ => false | SetGlobal _ => false
      fun isSusp t = case Ty.view t of Ty.Con (s, _, _) => s = #stamp Types.suspTycon | _ => false
      (* r, bound at a scheme of tvs, where the function defined just
         before it is prior (M1's encoding) *)
      fun sanctioned (prior : fundef option, tvs : int list, r : rhs) : bool =
        isValue r
        orelse
        (case r of
           Prim ("functor_cast", _, _) => true
         | Prim ("thunk_make", _, _) => true
         | Prim ("global_read", _, _) => true
         | Prim ("unsafe_cast", t, _) => (case Ty.view t of Ty.Arrow (_, c) => isSusp c | _ => false)
         | App (Var (f, targs), args) =>
             isSome (StampTable.find (opens, f))
             orelse
             (case (prior, args) of
                (SOME {name, tyvars, params = [(_, pt)], ...}, [Unit]) =>
                  name = f andalso not (null tvs) andalso Ty.equal (pt, Ty.unit) andalso List.length tyvars = List.length tvs
                  andalso List.length targs = List.length tvs
                  andalso ListPair.all (fn (t, v) => case Ty.view t of Ty.Gen a => a = v | _ => false) (targs, tvs)
              | _ => false)
         | App (Global (f, _), _) => isSome (StampTable.find (openGlobals, f))
         | _ => false)
      fun what (r : rhs) =
        case r of
          App (Var (f, _), _) => "a call of v" ^ Int.toString f
        | App (Global (f, _), _) => "a call of g" ^ Int.toString f
        | App _ => "a call"
        | Prim (n, _, _) => "primitive " ^ n
        | NewExn _ => "a new exception"
        | SetGlobal _ => "a global set"
        | _ => "a value"
      fun refuse (x : string, tvs : int list, msg : string) =
        bug (x ^ ", at a scheme of " ^ Int.toString (List.length tvs) ^ " variables, is bound to " ^ msg
             ^ ", which is no value (the value restriction)")
      (* the Lets of e, prior the function defined just before it where e
         follows a Fun of one *)
      fun exp (prior : fundef option, e : exp) : unit =
        case e of
          Let (x, (tvs, _), r, b) =>
            (if null tvs orelse sanctioned (prior, tvs, r) then () else refuse ("v" ^ Int.toString x, tvs, what r);
             exp (NONE, b))
        | Fun (fs, b) =>
            (List.app (noteOpen opens) fs; List.app (fn f => exp (NONE, #body f)) fs;
             exp (case fs of [f] => SOME f | _ => NONE, b))
        | Join (_, _, body, sc) => (exp (NONE, body); exp (NONE, sc))
        | JoinRec (_, _, body, sc) => (exp (NONE, body); exp (NONE, sc))
        | Jump _ => ()
        | If (_, t, f) => (exp (NONE, t); exp (NONE, f))
        | Handle (a, _, h) => (exp (NONE, a); exp (NONE, h))
        | Raise _ => ()
        | Return _ => ()
        | Mark (_, a) => exp (NONE, a)
        | Case (_, arms, d) => List.app (fn e => exp (NONE, e)) (caseExps (arms, d))
      (* a Val's expression at a scheme of tvs: NONE where it is a value,
         else what is not; a Let's step at its own scheme *)
      fun valueExp (prior : fundef option, tvs, e : exp) : string option =
        case e of
          Let (_, (ltvs, _), r, b) => if sanctioned (prior, ltvs, r) then valueExp (NONE, tvs, b) else SOME (what r)
        | Fun (fs, b) => valueExp (case fs of [f] => SOME f | _ => NONE, tvs, b)
        | Mark (_, a) => valueExp (prior, tvs, a)
        | Return r => if sanctioned (prior, tvs, r) then NONE else SOME (what r)
        | Join _ => SOME "a join point"
        | JoinRec _ => SOME "a join point"
        | Jump _ => SOME "a jump"
        | If _ => SOME "a test"
        | Handle _ => SOME "a handler"
        | Raise _ => SOME "a raise"
        | Case _ => SOME "a case"
    in
      List.app (fn Val (g, (tvs, _), e) =>
                     (exp (NONE, e);
                      if null tvs then ()
                      else Option.app (fn m => refuse ("g" ^ Int.toString g, tvs, m)) (valueExp (NONE, tvs, e)))
                 | Funs fs => List.app (fn f => exp (NONE, #body f)) fs
                 | Do (_, e) => exp (NONE, e)) p
    end

  (* A whole program, or a unit's, whose globals of units before it are
     ToMid's to say (importedScheme); and at level 2 the summaries of its
     functions that a pass made (Effects, ir-and-optimization M4), worked
     out again, none of them purer than its body *)
  fun check (p : program) : unit =
    (checkWith {global = schemeBefore, nary = paramsBefore, sets = false, setter = fn _ => false} p;
     if Pass.linting' 2 then Option.app Error.bug (Effects.check p) else ())

  (* What a front end hands over, after the stage that makes Mid and after
     the expansion (MidPipeline): checked, and held to the value
     restriction (restricted), which a pass after them need not keep *)
  fun checkHandedOver (p : program) : unit = (check p; restricted p)

  (* A part of a program checked in what is around it (Simplify's
     definitions, each as it is made: the linting roadmap, E9): the schemes
     of the globals and the functions of several parameters of the program
     it was taken from, and of the parts checked before it, which `extend`
     adds; a part may set a global of those. *)
  type context = {schemes : scheme StampTable.table, nary : Ty.ty list StampTable.table, setters : unit StampTable.table}
  fun extend ({schemes, nary, setters} : context) (p : program) : unit =
    let
      (* the globals a function sets, for a Do's rule: every SetGlobal in a
         function's body, and outside one in the functions made there *)
      fun rhs r = case r of SetGlobal (g, _) => StampTable.insert (setters, g, ()) | _ => ()
      fun inFun (f : fundef) = appRhs rhs (#body f)
      fun outside e = fold {rhs = fn _ => (), atom = fn _ => (), jump = fn _ => (), fundef = fn (f, ()) => inFun f} () e
      fun fundef (f : fundef) =
        (StampTable.insert (schemes, #name f, (#tyvars f, funTy f));
         case #params f of [_] => () | ps => StampTable.insert (nary, #name f, List.map #2 ps);
         inFun f)
    in
      List.app (fn Val (g, s, e) => (StampTable.insert (schemes, g, s); outside e)
                 | Funs fs => List.app fundef fs
                 | Do (gs, e) => (List.app (fn (g, s) => StampTable.insert (schemes, g, s)) gs; outside e)) p
    end
  fun context (p : program) : context =
    let val c = {schemes = StampTable.table 1024, nary = StampTable.table 64, setters = StampTable.table 16}
    in extend c p; c end
  fun checkIn ({schemes, nary, setters} : context) (part : program) : unit =
    checkWith {global = fn g => case StampTable.find (schemes, g) of
                                  SOME s => SOME s
                                | NONE => schemeBefore g,
               nary = fn x => (case StampTable.find (nary, x) of SOME ts => SOME ts | NONE => paramsBefore x), sets = true, setter = fn g => isSome (StampTable.find (setters, g))} part
end
