(* Calls made known (ir-and-optimization M3; D2 A, D13 B, D14 A; E8): two
   passes on Mid that need no analysis of the whole program, each a rule
   of what one compile sees.

   * `mono`, before Simplify: a polymorphic definition of the top level
     that tests equality at one of its type variables, or uses one that
     does at a type that names one of its own, or that takes a parameter of
     a function type, is copied at the closed types it is used at -- types
     that name no type variable of a scheme -- and each such use is a use
     of its copy, one copy for each definition and types. The copies'
     bodies are rewritten so in turn, so that what a copy uses at its own
     types is a copy too. In a copy Simplify's `equality` sees the type of
     an `=` (life's, at int * int), and its specialisation the closed types
     it copies a function at (zebra's List.find and the predicates given
     it): E8 took life 39.8% and zebra 41.9% fewer instructions so. Only
     those are copied, not every polymorphic definition, as MLton does:
     one copy at a type is shared by the uses that give it different local
     functions, which Simplify had put in place apart (E8: count-graphs
     13.5% slower). A definition is copied at most `budget` percent of
     the times it is used before the pass (MidOptions' copyBudget), so
     that copies of copies stop -- a function of a nest of pairs, which
     rhc's polymorphic recursion makes, copied at ever larger pairs --
     and the copies together add at most the program's size (or 1,024
     nodes); a use past either stays a use of the polymorphic
     definition. The original
     stays, for its uses at type variables; Shake removes it where none
     is left.
   * `valfun`, after Lift: a global whose value is a function of the top
     level -- `val FF = XX F` once Simplify has put XX's outer function in
     its place and Lift has made the function that left a function of the
     top level -- is that function wherever it is used, so that its calls
     are known calls (md5's 64 calls of FF to II; R11's known functions
     through partial applications bound to globals), for the Simplify
     that follows it from -O2 (MidPipeline).

   Every rewrite asks Pass.spend: a use made a use of a copy, or of the
   function a global names. Neither deletes a definition: the originals
   stay where a later unit may name them (Pass.whole). *)
structure Mono =
struct
  open Mid

  (* the copies of a definition at most, in percent of its uses *)
  type options = {budget : int}

  (* A polymorphic definition of the top level: a function, in the group
     at place i of the program, or a value, at place i *)
  datatype poly = PFun of int * fundef | PVal of int * scheme * exp

  fun tyvarsOf (PFun (_, f)) = #tyvars f
    | tyvarsOf (PVal (_, (tvs, _), _)) = tvs
  fun bodyOf (PFun (_, f)) = #body f
    | bodyOf (PVal (_, _, e)) = e

  (* whether t names no type variable of a scheme *)
  fun closed (t : Ty.ty) : bool = List.null (Ty.gens t)
  (* whether t names one of vs *)
  fun mentions (vs : int list) (t : Ty.ty) : bool =
    List.exists (fn g => List.exists (fn v => v = g) vs) (Ty.gens t)

  (* Each atom of e given to f, those of the functions made in e too. *)
  fun appAtoms (f : atom -> unit) (e : exp) : unit =
    fold {rhs = fn (r, ()) => appAtomsOfRhs f r, atom = fn (a, ()) => f a, jump = fn (_, ()) => (),
          fundef = fn (g, ()) => appAtoms f (#body g)} () e

  fun appDefAtoms (f : atom -> unit) (d : def) : unit =
    case d of
      Val (_, _, e) => appAtoms f e
    | Funs fs => List.app (fn g => appAtoms f (#body g)) fs
    | Do (_, e) => appAtoms f e

  (* d with every step what rhs makes of it, and every atom outside the
     steps what f makes of it *)
  fun mapDefWith (f : atom -> atom, rhs : rhs -> rhs) (d : def) : def =
    let val exp = Simplify.mapExpWith (f, fn t => t, rhs)
    in
      case d of
        Val (g, sc, e) => Val (g, sc, exp e)
      | Funs fs => Funs (List.map (fn {name, label, tyvars, params, result, body} =>
                                     {name = name, label = label, tyvars = tyvars, params = params, result = result,
                                      body = exp body}) fs)
      | Do (gs, e) => Do (gs, exp e)
    end

  (* d with every atom what f makes of it *)
  fun mapDef (f : atom -> atom) : def -> def = mapDefWith (f, mapRhs f)

  (* a functor's function (Simplify.functorFun), which the expansion
     copies, not this *)
  fun functorFun ({label, ...} : fundef) : bool =
    case label of SOME n => String.isPrefix "functor " n | NONE => false

  (* the polymorphic definitions of a program's top level, by name *)
  fun polymorphic (defs : def vector) : poly StampTable.table =
    let val polys : poly StampTable.table = StampTable.table 256
    in
      Vector.appi (fn (i, d) =>
                     case d of
                       Funs fs =>
                         List.app (fn f => if null (#tyvars f) orelse functorFun f then ()
                                           else StampTable.insert (polys, #name f, PFun (i, f))) fs
                     | Val (g, sc as (tvs, _), e) => if null tvs then () else StampTable.insert (polys, g, PVal (i, sc, e))
                     | Do _ => ()) defs;
      polys
    end

  (* the equality's among them: those that test it at one of their type
     variables, and, to a fixpoint, those that use one of those at a type
     that names one of theirs *)
  fun testEquality (polys : poly StampTable.table) : unit StampTable.table =
    let
      val equal : unit StampTable.table = StampTable.table 64
      val direct = ref []
      val callers : int list StampTable.table = StampTable.table 64
      fun scan (g, pd) =
        let
          val vs = tyvarsOf pd
          fun atom a =
            case a of
              Global (h, ts) =>
                if h <> g andalso isSome (StampTable.find (polys, h)) andalso List.exists (mentions vs) ts
                then StampTable.insert (callers, h, g :: getOpt (StampTable.find (callers, h), []))
                else ()
            | _ => ()
          fun rhs r =
            ((case r of
                Prim ("poly_eq", t, _) => if mentions vs t then direct := g :: !direct else ()
              | _ => ());
             appAtomsOfRhs atom r)
        in appRhs rhs (bodyOf pd) end
      val () = StampTable.app scan polys
      fun mark g =
        if isSome (StampTable.find (equal, g)) then ()
        else (StampTable.insert (equal, g, ()); List.app mark (getOpt (StampTable.find (callers, g), [])))
    in List.app mark (!direct); equal end

  fun program ({budget} : options) (p : program) : program =
    let
      val defs = Vector.fromList p
      val n = Vector.length defs
      val polys = polymorphic defs
      (* the uses of each, in the program as it is given: what its budget
         is made of *)
      val uses : int StampTable.table = StampTable.table 256
      val () =
        Vector.app (appDefAtoms (fn Global (g, _) => (case StampTable.find (polys, g) of
                                                         SOME _ => StampTable.bump (uses, g)
                                                       | NONE => ())
                                  | _ => ())) defs
      val equal = testEquality polys
      (* what is copied: those of equality, and the functions with a
         parameter of a function type (E8's `eqho`; `eq` alone, `ho`
         alone and every polymorphic definition, MLton's, measured
         less, ir-and-optimization M3) *)
      fun higherOrder pd =
        case pd of
          PFun (_, f) => List.exists (fn (_, t) => case Ty.view t of Ty.Arrow _ => true | _ => false) (#params f)
        | PVal _ => false
      fun wanted (g, pd) = isSome (StampTable.find (equal, g)) orelse higherOrder pd
      (* the copies made, by definition and types; how many of each; the
         copies to make, each its definition, name and types; and the
         copies made of each place of the program *)
      val memo : var StringMap.map ref = ref StringMap.empty
      val made : int StampTable.table = StampTable.table 64
      val queue : (poly * var * Ty.ty list) list ref = ref []
      val newFuns : fundef list Array.array = Array.array (n, [])
      val newVals : def list Array.array = Array.array (n, [])
      (* what the copies may grow the program by, in all, beside each
         definition's budget: its size, or 1,024 nodes in a small one *)
      val room = ref (Int.max (Mid.size p, 1024))
      fun key (g, ts) = String.concatWith ":" (Int.toString g :: List.map (Int.toString o Ty.id) ts)
      (* a copy more of g within its budget: k copies made, of u uses,
         100 (k + 1) <= u * budget, asked as the ceiling of 100 (k + 1) /
         budget against u, so that no product grows with u or the budget
         (a 31-bit int, R41): each copy takes a node of room at least,
         so k stays under the room it starts with *)
      fun allowed g =
        let
          val k = getOpt (StampTable.find (made, g), 0)
          val u = getOpt (StampTable.find (uses, g), 0)
        in !room > 0 andalso budget > 0 andalso (100 * (k + 1) + budget - 1) div budget <= u end
      fun instance (g, ts) : var option =
        case StampTable.find (polys, g) of
          NONE => NONE
        | SOME pd =>
            if null ts orelse List.length ts <> List.length (tyvarsOf pd) orelse not (List.all closed ts)
               orelse not (wanted (g, pd))
            then NONE
            else
              case StringMap.find (!memo, key (g, ts)) of
                SOME g' => if Pass.spend () then SOME g' else NONE
              | NONE =>
                  if not (allowed g) orelse not (Pass.spend ()) then NONE
                  else
                    let val g' = Stamp.fresh ()
                    in
                      memo := StringMap.insert (!memo, key (g, ts), g');
                      StampTable.insert (made, g, getOpt (StampTable.find (made, g), 0) + 1);
                      room := !room - sizeOfExp (bodyOf pd);
                      queue := (pd, g', ts) :: !queue;
                      SOME g'
                    end
      fun atom a =
        case a of
          Global (g, ts as _ :: _) => (case instance (g, ts) of SOME g' => Global (g', []) | NONE => a)
        | _ => a
      val rewrite = Simplify.mapExp (atom, fn t => t)
      (* the copy named g' of pd at ts: its body at those types, its binders
         bound afresh, and rewritten in turn *)
      fun copyOf (pd, g', ts) =
        let
          val inst = ListPair.foldl (fn (v, t, s) => IntMap.insert (s, v, t)) IntMap.empty (tyvarsOf pd, ts)
          val sub = Ty.subst inst
        in
          case pd of
            PFun (i, {label, params, result, body, ...}) =>
              let
                val ps = List.map (fn (x, t) => (x, Stamp.fresh (), sub t)) params
                val renamed = List.foldl (fn ((x, y, _), s) => IntMap.insert (s, x, y)) IntMap.empty ps
                val body' = rewrite (Simplify.copyAt (renamed, sub, Simplify.substTypes inst body))
              in
                Array.update (newFuns, i,
                              {name = g', label = label, tyvars = [], params = List.map (fn (_, y, t) => (y, t)) ps,
                               result = sub result, body = body'} :: Array.sub (newFuns, i))
              end
          | PVal (i, (_, t), e) =>
              let val e' = rewrite (Simplify.copyAt (IntMap.empty, sub, Simplify.substTypes inst e))
              in Array.update (newVals, i, Val (g', ([], sub t), e') :: Array.sub (newVals, i)) end
        end
      (* the copies in the order they were asked for, those their bodies
         ask for after them, so that a budget goes to the first uses *)
      fun drain () =
        case List.rev (!queue) of
          [] => ()
        | asked => (queue := []; List.app copyOf asked; drain ())
      val rewritten = Vector.map (mapDef atom) defs
      val () = drain ()
    in
      (* a function's copies in its group, where the group's members that
         call it at their types find them; a value's after it *)
      List.concat
        (List.tabulate (n, fn i =>
                          case Vector.sub (rewritten, i) of
                            Funs fs => [Funs (fs @ List.rev (Array.sub (newFuns, i)))]
                          | d as Val _ => d :: List.rev (Array.sub (newVals, i))
                          | d => [d]))
    end

  (* What a global names, where its value is a function of the top level,
     at the types it is used at: the function at its types. This is Shake's
     rule for aliases (shake.sml) where Simplify runs again after it, and
     like it, it leaves an alias of a function of other than one parameter
     alone, since the function's own name would make a call through the
     alias a known call of too few or too many arguments; and it follows
     only aliases of the program's own functions, which is all `--units`
     lets it see the parameters of. *)
  fun valfun (p : program) : program =
    let
      val funs : unit StampTable.table = StampTable.table 1024
      val () =
        List.app (fn Funs fs => List.app (fn f => if List.length (#params f) = 1 then StampTable.insert (funs, #name f, ()) else ()) fs
                   | _ => ()) p
      (* each global whose value is such a function: the variables it
         abstracts over and the function at its types *)
      val aliases : (int list * var * Ty.ty list) StampTable.table = StampTable.table 64
      fun target e =
        case e of
          Mark (_, e) => target e
        | Return (Atom (Global (f, ts))) => if isSome (StampTable.find (funs, f)) then SOME (f, ts) else NONE
        | _ => NONE
      fun atom a =
        case a of
          Global (g, us) =>
            (case StampTable.find (aliases, g) of
               SOME (tvs, f, ts) =>
                 if List.length us = List.length tvs andalso Pass.spend () then
                   let val inst = ListPair.foldl (fn (v, t, s) => IntMap.insert (s, v, t)) IntMap.empty (tvs, us)
                   in Global (f, List.map (Ty.subst inst) ts) end
                 else a
             | NONE => a)
        | _ => a
      (* a call of other than one argument is of the alias still *)
      fun rhs (r as App (_, [_])) = mapRhs atom r
        | rhs (App (f, xs)) = App (f, List.map atom xs)
        | rhs r = mapRhs atom r
      fun def d =
        let val d = mapDefWith (atom, rhs) d
        in
          case d of
            Val (g, (tvs, _), e) =>
              (case target e of
                 SOME (f, ts) => StampTable.insert (aliases, g, (tvs, f, ts))
               | NONE => ())
          | _ => ();
          d
        end
    in List.map def p end
end
