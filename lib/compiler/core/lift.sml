(* Lambda lifting (docs/ir.md; docs/plans/middle-end.md, M8): a group of
   local functions none of which escapes -- each is only ever called, by
   name -- becomes a group of the top level. What the functions captured
   they are given instead, as parameters before their own, and every call
   passes it; so no closure of them is made, and every call of them is a
   known call (Lower's CallK), which the workers pass then flattens further.
   A group that captures nothing is lifted too, escaping or not: where it is
   used as a value it is the global, whose closure is made once, when the
   program starts, not each time the group was (a static closure, item 12
   of performance.md).

   * What a group is given is what is free in it, but that a function of
     another group lifted is what that one is given: a call of it must pass
     that on. Every one must abstract over no type variables; one whose
     type is a forall (rank-N types: D37 (b) of the haskell2010 roadmap)
     is given as a parameter of that type. One at a scheme could be given
     so too, as a forall, but is not: its group stays where it is, as
     before Mid had rank-N types.
   * A lifted function abstracts over the type variables of the functions
     around it that its definition names free -- not those a scheme or a
     function inside it binds -- and those of a lifted function it calls,
     before its own, and every call gives them as themselves -- the call is
     inside those functions too (Mid is System F: the linting roadmap's M5).
   * It is named as the local function was (its label), for
     traces. *)
structure Lift =
struct
  open Mid

  val freshStamp = Stamp.fresh

  (* ---- what an expression names ---- *)

  (* What is free in each group of functions and the type variables it
     names, by its first member, worked out once: a group inside another is
     not walked again for the one around it. *)
  val groupFree : unit IntMap.map StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Lift.groupFree", groupFree, StampTable.copy)
  val groupGens : unit IntMap.map StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Lift.groupGens", groupGens, StampTable.copy)

  fun memo (t : unit IntMap.map StampTable.table ref, fs : fundef list, compute : unit -> unit IntMap.map) =
    case fs of
      f :: _ =>
        (case StampTable.find (!t, #name f) of
           SOME s => s
         | NONE => let val s = compute () in StampTable.insert (!t, #name f, s); s end)
    | [] => IntMap.empty

  (* The variables free in e, bound left out, added to acc. *)
  fun free (e : exp, bound0 : unit IntMap.map, acc : unit IntMap.map) : unit IntMap.map =
    let
      (* what is bound, in one table for the walk: each variable is bound
         once, so one bound in a branch is used in no other *)
      val bound : unit StampTable.table = StampTable.table 64
      val () = IntMap.appi (fn (x, ()) => StampTable.insert (bound, x, ())) bound0
      fun isBound x = isSome (StampTable.find (bound, x))
      fun bind x = StampTable.insert (bound, x, ())
      fun atom (a, acc) =
        case a of
          Var (x, _) => if isBound x then acc else IntMap.insert (acc, x, ())
        | _ => acc
      fun go (e, acc) =
        case e of
          Let (x, _, r, b) => let val acc = foldAtomsOfRhs atom acc r in bind x; go (b, acc) end
        | Fun (fs, b) =>
            let
              val inGroup = groupFreeOf fs
              val acc = IntMap.foldli (fn (x, (), acc) => if isBound x then acc else IntMap.insert (acc, x, ()))
                                      acc inGroup
            in List.app (fn f => bind (#name f)) fs; go (b, acc) end
        | Join (_, ps, body, s) => (List.app (fn (x, _) => bind x) ps; go (s, go (body, acc)))
        | JoinRec (_, ps, body, s) => (List.app (fn (x, _) => bind x) ps; go (s, go (body, acc)))
        | Jump (_, xs) => List.foldl atom acc xs
        | If (c, t, f) => go (f, go (t, atom (c, acc)))
        | Handle (a, x, h) => let val acc = go (a, acc) in bind x; go (h, acc) end
        | Raise a => atom (a, acc)
        | Return r => foldAtomsOfRhs atom acc r
        | Mark (_, a) => go (a, acc)
        | Case (a, arms, d) => List.foldl go (atom (a, acc)) (caseExps (arms, d))
    in
      go (e, acc)
    end
  and freeFun (f : fundef, bound, acc) =
    free (#body f, List.foldl (fn ((x, _), m) => IntMap.insert (m, x, ())) bound (#params f), acc)

  (* what is free in a group, its members' names left out *)
  and groupFreeOf (fs : fundef list) : unit IntMap.map =
    memo (groupFree, fs, fn () =>
            let val names = List.foldl (fn (f, m) => IntMap.insert (m, #name f, ())) IntMap.empty fs
            in List.foldl (fn (f, acc) => freeFun (f, names, acc)) IntMap.empty fs end)

  (* The generic type variables a type names, added to acc. *)
  fun gensOfTy (t : Ty.ty, acc : unit IntMap.map) : unit IntMap.map =
    List.foldl (fn (i, acc) => IntMap.insert (acc, i, ())) acc (Ty.gens t)

  (* ... and those an expression names free: not those a scheme in it binds,
     over its own type and step, nor those a function in it abstracts over
     (Mid is System F: the linting roadmap's M5, D17) *)
  fun gensOf (e : exp, acc : unit IntMap.map) : unit IntMap.map =
    let
      fun atom (a, acc) =
        case a of
          Var (_, ts) => List.foldl gensOfTy acc ts
        | Global (_, ts) => List.foldl gensOfTy acc ts
        | Const (_, t) => gensOfTy (t, acc)
        | Con0 (_, t) => gensOfTy (t, acc)
        | Unit => acc
      fun rhs (r, acc) = List.foldl gensOfTy (foldAtomsOfRhs atom acc r) (typesOfRhs r)
      fun without (tvs, m) = List.foldl (fn (a, m) => IntMap.remove (m, a)) m tvs
    in
      case e of
        Let (_, ([], t), r, b) => gensOf (b, rhs (r, gensOfTy (t, acc)))
      | Let (_, (tvs, t), r, b) =>
          gensOf (b, IntMap.unionWith #1 (acc, without (tvs, rhs (r, gensOfTy (t, IntMap.empty)))))
      | Fun (fs, b) => gensOf (b, IntMap.unionWith #1 (acc, groupGensOf fs))
      | Join (_, ps, body, s) => gensOf (s, gensOf (body, List.foldl (fn ((_, t), acc) => gensOfTy (t, acc)) acc ps))
      | JoinRec (_, ps, body, s) => gensOf (s, gensOf (body, List.foldl (fn ((_, t), acc) => gensOfTy (t, acc)) acc ps))
      | Jump (_, xs) => List.foldl atom acc xs
      | If (c, t, f) => gensOf (f, gensOf (t, atom (c, acc)))
      | Handle (a, _, h) => gensOf (h, gensOf (a, acc))
      | Raise a => atom (a, acc)
      | Return r => rhs (r, acc)
      | Mark (_, a) => gensOf (a, acc)
      | Case (a, arms, d) => List.foldl gensOf (atom (a, acc)) (caseExps (arms, d))
    end
  and gensOfFun (f : fundef, acc) =
    let
      val own = gensOf (#body f, gensOfTy (#result f, List.foldl (fn ((_, t), acc) => gensOfTy (t, acc)) IntMap.empty (#params f)))
      val free = List.foldl (fn (a, m) => IntMap.remove (m, a)) own (#tyvars f)
    in IntMap.unionWith #1 (acc, free) end
  (* the variables a group names free, its members' own left out *)
  and groupGensOf (fs : fundef list) : unit IntMap.map =
    memo (groupGens, fs, fn () => List.foldl gensOfFun IntMap.empty fs)

  (* Whether e makes a local function: a definition that does not has
     nothing to lift, and is neither scanned nor rewritten. *)
  fun hasFun (e : exp) : bool =
    case e of
      Let (_, _, _, b) => hasFun b
    | Fun _ => true
    | Join (_, _, body, s) => hasFun body orelse hasFun s
    | JoinRec (_, _, body, s) => hasFun body orelse hasFun s
    | If (_, t, f) => hasFun t orelse hasFun f
    | Handle (a, _, h) => hasFun a orelse hasFun h
    | Mark (_, a) => hasFun a
    | Case (_, arms, d) => List.exists hasFun (caseExps (arms, d))
    | Jump _ => false
    | Raise _ => false
    | Return _ => false

  fun defHasFun (d : def) : bool =
    case d of
      Val (_, _, e) => hasFun e
    | Funs fs => List.exists (fn f => hasFun (#body f)) fs
    | Do (_, e) => hasFun e

  (* ---- GHC's rule (ir-and-optimization M1, D15 A) ---- *)

  (* e's positions in the frame of a function, called from those frames in
     tail position, as the inliner frames a function put at such a call
     (Simplify.inlinedFrom) *)
  fun framedAt (frame : frame, outer : frame list) (e : exp) : exp =
    let
      fun go e =
        case e of
          Let (x, s, r, b) => Let (x, s, r, go b)
        | Fun (fs, b) => Fun (fs, go b)
        | Join (j, ps, body, sc) => Join (j, ps, go body, go sc)
        | JoinRec (j, ps, body, sc) => JoinRec (j, ps, go body, go sc)
        | If (c, t, f) => If (c, go t, go f)
        | Handle (a, x, h) => Handle (go a, x, go h)
        | Mark ((sp, frames), a) => Mark ((sp, frames @ frame :: outer), go a)
        | Case (a, arms, d) => let val (arms, d) = mapCase go (arms, d) in Case (a, arms, d) end
        | Jump _ => e
        | Raise _ => e
        | Return _ => e
    in go e end

  (* A local function alone in its group, abstracting over no type
     variables and made outside any handler's region of a function's body,
     each use of which is a saturated call in tail position of that body,
     outside its handlers' regions, becomes a join point there, its calls
     jumps: GHC's rule, before Lift lifts it. Simplify's inline-once and its
     rule A take a function called once, and a loop of the top level. A
     call from a handler's region runs in that handler, which a jump out of
     it would leave; one from another function, or from its own body,
     returns to another continuation; a definition's value is no function's
     result (Simplify.simplifyDef). Its positions are in its frame, called
     in tail position from where its calls were, which must be one place.
     A function that calls itself stays one: Lift lifts it, and Workers,
     Refs and specialise then take its parameters, which they do not take
     of a join point's (a loop over a ref, imp-for; one given a known
     function, peek). *)
  fun contify (p : program) : program =
    let
      (* by each local function that may become one, by its name: the
         function whose body made it, and how many parameters it has; those
         a use rules out; the frames around its calls *)
      val made : (var * int) StampTable.table = StampTable.table 256
      val bad : unit StampTable.table = StampTable.table 256
      val outerOf : frame list StampTable.table = StampTable.table 256
      val called = ref false
      fun rule g = StampTable.insert (bad, g, ())
      fun use a = case a of Var (x, _) => if isSome (StampTable.find (made, x)) then rule x else () | _ => ()
      fun call (g, ts, args, cont, frames) =
        case StampTable.find (made, g) of
          NONE => ()
        | SOME (home, n) =>
            if not (null ts) orelse List.length args <> n orelse cont <> home then rule g
            else
              case StampTable.find (outerOf, g) of
                NONE => (called := true; StampTable.insert (outerOf, g, frames))
              | SOME fr => if fr = frames then () else rule g
      (* e, of the body of the function cont (~1: a definition's), in a
         handler's region or not, in frames *)
      fun walk (e, cont, region, frames) =
        case e of
          Let (_, _, r, b) => (appAtomsOfRhs use r; walk (b, cont, region, frames))
        | Fun (fs, b) =>
            ((case fs of
                [f] => if cont >= 0 andalso not region andalso null (#tyvars f)
                       then StampTable.insert (made, #name f, (cont, List.length (#params f))) else ()
              | _ => ());
             List.app (fn f => walk (#body f, #name f, false, [])) fs;
             walk (b, cont, region, frames))
        | Join (_, _, body, s) => (walk (body, cont, region, frames); walk (s, cont, region, frames))
        | JoinRec (_, _, body, s) => (walk (body, cont, region, frames); walk (s, cont, region, frames))
        | Jump (_, xs) => List.app use xs
        | If (c, t, f) => (use c; walk (t, cont, region, frames); walk (f, cont, region, frames))
        | Handle (a, _, h) => (walk (a, cont, true, frames); walk (h, cont, region, frames))
        | Raise a => use a
        | Return (App (g as Var (f, ts), args)) =>
            (List.app use args; if region then use g else call (f, ts, args, cont, frames))
        | Return r => appAtomsOfRhs use r
        | Mark ((_, fr), a) => walk (a, cont, region, fr)
        | Case (a, arms, d) => (use a; List.app (fn e => walk (e, cont, region, frames)) (caseExps (arms, d)))
      val withFun = List.map (fn d => (d, defHasFun d)) p
      val () = List.app (fn (Val (_, _, e), true) => walk (e, ~1, false, [])
                          | (Funs fs, true) => List.app (fn f => walk (#body f, #name f, false, [])) fs
                          | (Do (_, e), true) => walk (e, ~1, false, [])
                          | _ => ()) withFun
      (* the label of each that becomes one, chosen where it is made *)
      val labels : label StampTable.table = StampTable.table 64
      fun chosen g =
        isSome (StampTable.find (made, g)) andalso not (isSome (StampTable.find (bad, g)))
        andalso isSome (StampTable.find (outerOf, g)) andalso Pass.spend ()
      fun exp e =
        case e of
          Let (x, s, r, b) => Let (x, s, r, exp b)
        | Fun ([f as {name, label, params, body, ...}], b) =>
            if chosen name then
              let
                val l = freshStamp ()
                val () = StampTable.insert (labels, name, l)
                val body = framedAt ({name = getOpt (label, "fn"), site = NONE}, valOf (StampTable.find (outerOf, name)))
                                    (exp body)
              in Join (l, params, body, exp b) end
            else Fun ([fundef f], exp b)
        | Fun (fs, b) => Fun (List.map fundef fs, exp b)
        | Join (j, ps, body, sc) => Join (j, ps, exp body, exp sc)
        | JoinRec (j, ps, body, sc) => JoinRec (j, ps, exp body, exp sc)
        | If (c, t, f) => If (c, exp t, exp f)
        | Handle (a, x, h) => Handle (exp a, x, exp h)
        | Return (App (Var (f, _), args)) =>
            (case StampTable.find (labels, f) of SOME l => Jump (l, args) | NONE => e)
        | Mark (sp, a) => Mark (sp, exp a)
        | Case (a, arms, d) => let val (arms, d) = mapCase exp (arms, d) in Case (a, arms, d) end
        | Jump _ => e
        | Raise _ => e
        | Return _ => e
      and fundef (f : fundef) : fundef = withBody (f, exp (#body f))
      fun def d =
        case d of
          Val (g, s, e) => Val (g, s, exp e)
        | Funs fs => Funs (List.map fundef fs)
        | Do (gs, e) => Do (gs, exp e)
    in
      if not (!called) then p
      else List.map (fn (d, true) => def d | (d, false) => d) withFun
    end

  (* ---- the program ---- *)

  fun program (target : Target.t) (p : program) : program =
    let
      val p = contify p
      val () = (groupFree := StampTable.table 256; groupGens := StampTable.table 256)
      (* every binder's scheme, and how each variable is used: in all, and
         as the function of a call *)
      val schemes : scheme StampTable.table = StampTable.table 4096
      val allUses : int StampTable.table = StampTable.table 4096
      val calls : int StampTable.table = StampTable.table 4096
      (* counted only for local functions, whose names come before their
         uses; how many parameters each has *)
      val funs : int StampTable.table = StampTable.table 1024
      fun bump (t, x) =
        if isSome (StampTable.find (funs, x)) then StampTable.bump (t, x)
        else ()
      fun useAtom a = case a of Var (x, _) => bump (allUses, x) | _ => ()
      (* a call of a local function; one of more arguments than it has
         parameters, a call of what its result is too, is none of a function
         of the top level: a function called so stays where it is *)
      val beyond : unit StampTable.table = StampTable.table 16
      fun call r =
        case r of
          App (Var (f, _), args) =>
            (case StampTable.find (funs, f) of
               SOME n => if List.length args = n then StampTable.bump (calls, f) else StampTable.insert (beyond, f, ())
             | NONE => ())
        | _ => ()
      (* the type of a function as a value, as one that another captures is
         given to it: the curried arrow of its parameters (MidLint) *)
      fun closureTy ({params, result, ...} : fundef) : Ty.ty = List.foldr (fn ((_, t), res) => Ty.arrow (t, res)) result params
      fun scan e =
        case e of
          Let (x, s, r, b) =>
            (StampTable.insert (schemes, x, s);
             appAtomsOfRhs useAtom r;
             call r;
             scan b)
        | Fun (fs, b) => (List.app (fn f => StampTable.insert (funs, #name f, List.length (#params f))) fs;
                          List.app scanFun fs; scan b)
        | Join (_, ps, body, s) => (List.app (fn (x, t) => StampTable.insert (schemes, x, ([], t))) ps; scan body; scan s)
        | JoinRec (_, ps, body, s) => (List.app (fn (x, t) => StampTable.insert (schemes, x, ([], t))) ps; scan body; scan s)
        | Jump (_, xs) => List.app useAtom xs
        | If (c, t, f) => (useAtom c; scan t; scan f)
        | Handle (a, x, h) => (StampTable.insert (schemes, x, ([], Ty.exn)); scan a; scan h)
        | Raise a => useAtom a
        | Return r =>
            (appAtomsOfRhs useAtom r; call r)
        | Mark (_, a) => scan a
        | Case (a, arms, d) => (useAtom a; List.app scan (caseExps (arms, d)))
      and scanFun (f : fundef) =
        (StampTable.insert (schemes, #name f, (#tyvars f, closureTy f));
         List.app (fn (x, t) => StampTable.insert (schemes, x, ([], t))) (#params f);
         scan (#body f))
      (* only the definitions that make local functions: a variable is bound
         in the definition it is used in *)
      val withFun = List.map (fn d => (d, defHasFun d)) p
      val () = List.app (fn (Val (_, _, e), true) => scan e
                          | (Funs fs, true) => List.app scanFun fs
                          | (Do (_, e), true) => scan e
                          | _ => ()) withFun
      fun count (t, x) = case StampTable.find (t, x) of SOME n => n | NONE => 0
      fun onlyCalled x = count (allUses, x) = count (calls, x)

      (* The groups lifted, by each member's name: the global it becomes,
         what the group is given (the variables, in order), and the type
         variables around it that it abstracts over. Found outside in, so
         that a group's is known before any group inside its scope asks. *)
      type lifted = {global : var, extra : var list, outer : int list}
      val lifted : lifted StampTable.table = StampTable.table 256
      val found = ref 0
      fun monomorphic x = case StampTable.find (schemes, x) of SOME ([], _) => true | _ => false
      fun find e =
        case e of
          Let (_, _, _, b) => find b
        | Fun (fs, b) =>
            (let
                 val fv = groupFreeOf fs
                 (* a function of a group lifted before is what it is given *)
                 val extra =
                   IntMap.foldli (fn (x, (), acc) =>
                                    case StampTable.find (lifted, x) of
                                      SOME {extra, ...} => List.foldl (fn (y, acc) => IntMap.insert (acc, y, ())) acc extra
                                    | NONE => IntMap.insert (acc, x, ()))
                                 IntMap.empty fv
                 val extra = IntMap.keys extra
               in
                 if (null extra orelse List.all (fn f => onlyCalled (#name f)) fs) andalso List.all monomorphic extra
                    andalso not (List.exists (fn f => isSome (StampTable.find (beyond, #name f))) fs)
                    andalso List.all (fn f => List.length extra + List.length (#params f) <= #maxArgs target) fs
                    andalso Pass.spend () then
                   let
                     val own = List.foldl (fn (f, m) => List.foldl (fn (a, m) => IntMap.insert (m, a, ())) m (#tyvars f))
                                          IntMap.empty fs
                     (* the type variables around it that it names, those
                        of what it captures, and those a group lifted before
                        that it calls is given *)
                     val gens = groupGensOf fs
                     val gens = List.foldl (fn (x, acc) => case StampTable.find (schemes, x) of
                                                             SOME (_, t) => gensOfTy (t, acc)
                                                           | NONE => acc) gens extra
                     val gens = IntMap.foldli (fn (x, (), acc) =>
                                                 case StampTable.find (lifted, x) of
                                                   SOME {outer, ...} => List.foldl (fn (a, acc) => IntMap.insert (acc, a, ())) acc outer
                                                 | NONE => acc)
                                              gens fv
                     val outer = List.filter (fn a => not (IntMap.member (own, a))) (IntMap.keys gens)
                   in
                     List.app (fn f => StampTable.insert (lifted, #name f, {global = freshStamp (), extra = extra, outer = outer}))
                              fs;
                     found := !found + 1
                   end
                 else ()
               end;
             List.app (fn f => find (#body f)) fs;
             find b)
        | Join (_, _, body, s) => (find body; find s)
        | JoinRec (_, _, body, s) => (find body; find s)
        | If (_, t, f) => (find t; find f)
        | Handle (a, _, h) => (find a; find h)
        | Mark (_, a) => find a
        | Case (_, arms, d) => List.app find (caseExps (arms, d))
        | Jump _ => ()
        | Raise _ => ()
        | Return _ => ()
      (* each definition, and whether it lifts anything *)
      val marked =
        List.map (fn (d, false) => (d, false)
                   | (d, true) =>
                       let val was = !found
                       in
                         case d of
                           Val (_, _, e) => find e
                         | Funs fs => List.app (fn f => find (#body f)) fs
                         | Do (_, e) => find e;
                         (d, !found > was)
                       end) withFun
      (* nothing after asks what a group captures (docs/ir.md, What a
         compile keeps) *)
      val () = (groupFree := StampTable.table 1; groupGens := StampTable.table 1)

      (* ---- the rewriting ---- *)

      (* the groups taken out of the definition being rewritten *)
      val out : fundef list list ref = ref []

      (* a call of a lifted function: its global, at the variables around it
         and its own, given what it is given and its arguments *)
      fun call (f, ts, args) =
        case StampTable.find (lifted, f) of
          SOME {global, extra, outer} =>
            SOME (App (Global (global, List.map Ty.gen outer @ ts), List.map (fn x => Var (x, [])) extra @ args))
        | NONE => NONE
      (* a lifted function that is given nothing, as a value: the global *)
      fun atom a =
        case a of
          Var (f, ts) =>
            (case StampTable.find (lifted, f) of
               SOME {global, extra = [], outer} => Global (global, List.map Ty.gen outer @ ts)
             | _ => a)
        | _ => a
      fun rhs r =
        case r of
          App (Var (f, ts), args) =>
            (case call (f, ts, List.map atom args) of SOME r' => r' | NONE => App (Var (f, ts), List.map atom args))
        | _ => mapRhs atom r

      (* e with each atom's variable renamed where s says *)
      fun rename (s : var IntMap.map) (e : exp) : exp =
        let
          fun atom a = case a of Var (x, ts) => (case IntMap.find (s, x) of SOME y => Var (y, ts) | NONE => a) | _ => a
          val r' = mapRhs atom
          fun go e =
            case e of
              Let (x, sc, r, b) => Let (x, sc, r' r, go b)
            | Fun (fs, b) =>
                Fun (List.map (fn f => withBody (f, go (#body f))) fs, go b)
            | Join (j, ps, body, sc) => Join (j, ps, go body, go sc)
            | JoinRec (j, ps, body, sc) => JoinRec (j, ps, go body, go sc)
            | Jump (j, xs) => Jump (j, List.map atom xs)
            | If (c, t, f) => If (atom c, go t, go f)
            | Handle (a, x, h) => Handle (go a, x, go h)
            | Raise a => Raise (atom a)
            | Return r => Return (r' r)
            | Mark (sp, a) => Mark (sp, go a)
            | Case (a, arms, d) => let val a = atom a val (arms, d) = mapCase go (arms, d) in Case (a, arms, d) end
        in go e end

      fun exp e =
        case e of
          Let (x, s, r, b) => Let (x, s, rhs r, exp b)
        | Fun (fs, b) =>
            (case fs of
               f :: _ =>
                 if isSome (StampTable.find (lifted, #name f)) then (out := List.map lift fs :: !out; exp b)
                 else Fun (List.map fundef fs, exp b)
             | [] => exp b)
        | Join (j, ps, body, sc) => Join (j, ps, exp body, exp sc)
        | JoinRec (j, ps, body, sc) => JoinRec (j, ps, exp body, exp sc)
        | Jump (j, xs) => Jump (j, List.map atom xs)
        | If (c, t, f) => If (atom c, exp t, exp f)
        | Handle (a, x, h) => Handle (exp a, x, exp h)
        | Raise a => Raise (atom a)
        | Return r => Return (rhs r)
        | Mark (sp, a) => Mark (sp, exp a)
        | Case (a, arms, d) => let val a = atom a val (arms, d) = mapCase exp (arms, d) in Case (a, arms, d) end
      and fundef (f : fundef) : fundef = withBody (f, exp (#body f))

      (* a member of a lifted group, as a function of the top level: what it
         is given its first parameters, renamed in its body *)
      and lift ({name, label, place, tyvars, params, result, body} : fundef) : fundef =
        let
          val {global, extra, outer} = valOf (StampTable.find (lifted, name))
          val fresh = List.map (fn x => (x, freshStamp ())) extra
          (* an exception it captured, a parameter now: its argument under the
             parameter's name (Ty.copyExn), for MidLint's check of MkExn *)
          val () = List.app (fn (x, y) => Ty.copyExn (x, y, fn t => t)) fresh
          val s = List.foldl (fn ((x, y), m) => IntMap.insert (m, x, y)) IntMap.empty fresh
          val ps = List.map (fn (x, y) => (y, case StampTable.find (schemes, x) of SOME (_, t) => t | NONE => Ty.unit)) fresh
        in
          {name = global, label = label, place = place, tyvars = outer @ tyvars, params = ps @ params, result = result,
           body = rename s (exp body)}
        end

      fun def d =
        let
          val () = out := []
          val d' =
            case d of
              Val (g, s, e) => Val (g, s, exp e)
            | Funs fs => Funs (List.map fundef fs)
            | Do (gs, e) => Do (gs, exp e)
        in
          List.rev (d' :: List.map Funs (!out))
        end
    in
      if !found = 0 then p else List.concat (List.map (fn (d, true) => def d | (d, false) => [d]) marked)
    end
end
