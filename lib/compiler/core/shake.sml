(* Tree shaking (docs/ir.md; docs/plans/middle-end.md, M7): the globals of
   Mid that nothing the program does reaches go, before anything else is
   done to them -- the Basis Library is compiled whole into every program,
   and most of it is never used (89% of tak's code was never called). It
   runs again for what the passes after it leave (sweep).

   What is done for its effect is kept (Do), and so is a global whose value
   is made with one: a call, a primitive that is not removable, a raise, a
   global set. From those, every global they use is reached, and every one
   the definitions of those use. A function of a group that nothing
   reaches goes alone. Before that, a global that is another's alias is
   the other wherever it is used (aliases).

   In a unit, what a unit after it may name is a root too, where Expand has
   said which globals those are (Pass.laterNames): what goes is the copies
   of earlier units' functions (Expand.withInlined) that Simplify has put
   where they were called, or specialised, and the functions that passes
   made and no longer use. Its aliases stay: Expand has followed those of
   its own, and a unit after it names them. *)
structure Shake =
struct
  open Mid

  (* Whether a unit after this one may name a global, which is a root then *)
  fun later (g : var) : bool =
    not (!Pass.whole) andalso (case !Pass.laterNames of SOME named => named g | NONE => true)

  (* Each global an expression names, given to f, those of the functions it
     makes too. *)
  fun appGlobals (f : var -> unit) : exp -> unit =
    let
      fun atom a = case a of Global (g, _) => f g | _ => ()
      fun exp e =
        case e of
          Let (_, _, r, b) => (appAtomsOfRhs atom r; exp b)
        | Fun (fs, b) => (List.app (fn f => exp (#body f)) fs; exp b)
        | Join (_, _, body, s) => (exp body; exp s)
        | JoinRec (_, _, body, s) => (exp body; exp s)
        | Jump (_, xs) => List.app atom xs
        | If (c, t, f) => (atom c; exp t; exp f)
        | Handle (a, _, h) => (exp a; exp h)
        | Raise a => atom a
        | Return r => appAtomsOfRhs atom r
        | Mark (_, a) => exp a
        | Case (a, arms, d) => (atom a; List.app exp (caseExps (arms, d)))
    in exp end

  (* Whether an expression may do more than make its value; making a
     function does nothing. *)
  fun acts (e : exp) : bool =
    let
      fun rhs r =
        case r of
          App _ => true
        | Prim (p, _, _) => not (Prims.removable p)
        | SetGlobal _ => true
        | _ => false
    in
      case e of
        Let (_, _, r, b) => rhs r orelse acts b
      | Fun (_, b) => acts b
      | Join (_, _, body, s) => acts body orelse acts s
      | JoinRec (_, _, body, s) => acts body orelse acts s
      | Jump _ => false
      | If (_, t, f) => acts t orelse acts f
      | Handle (a, _, h) => acts a orelse acts h
      | Raise _ => true
      | Return r => rhs r
      | Mark (_, a) => acts a
      | Case (_, arms, d) => List.exists acts (caseExps (arms, d))
    end

  (* A global bound to another -- `val foldl = foldl` in structure List -- is
     the other at every use, at the types the use gives it, so that what
     knows a function of the top level knows it through the alias too: the
     workers, known calls, inlining (M12). The alias itself then goes, where
     nothing else uses it. An alias of a function of other than one
     parameter -- a twin used as a value (Uncurry, D15 C) -- stays, and so
     does one of a function of one parameter where it is called with more
     (Uncurry makes f x y of two calls): a call through it is a call through
     a closure, which the function's own name would make a known call of
     too few or too many arguments. aliases says how p's are renamed: which
     globals they are, and an expression that names one with the other in
     its place; NONE where p has none, or no fuel is left. *)
  type renaming = {alias : var -> bool, rename : exp -> exp}
  fun aliases (p : program) : renaming option =
    let
      fun global (Return (Atom (Global (h, ts)))) = SOME (h, ts)
        | global (Mark (_, e)) = global e
        | global _ = NONE
      val direct : (int list * var * Ty.ty list) StampTable.table = StampTable.table 256
      (* how many parameters each function has that a global stands for *)
      val arity : int StampTable.table = StampTable.table 256
      val any =
        List.foldl (fn (Val (g, (tvs, _), e), any) =>
                         (case global e of
                            SOME (h, ts) => (StampTable.insert (direct, g, (tvs, h, ts)); StampTable.insert (arity, h, ~1); true)
                          | NONE => any)
                     | (_, any) => any) false p
      val () =
        if any then
          List.app (fn Funs fs =>
                         List.app (fn f => if isSome (StampTable.find (arity, #name f))
                                           then StampTable.insert (arity, #name f, List.length (#params f))
                                           else ()) fs
                     | _ => ()) p
        else ()
      (* a global that is no function of the program takes what it is given *)
      fun takes (h, n) = case StampTable.find (arity, h) of SOME k => k = n orelse k < 0 | NONE => true
      (* followed through aliases of aliases; a cycle, which no program
         makes, is left where it is found *)
      fun resolve (g, us, n) =
        case StampTable.find (direct, g) of
          SOME (tvs, h, ts) =>
            if n > 64 orelse List.length tvs <> List.length us orelse not (takes (h, 1)) then (g, us)
            else
              let val s = ListPair.foldl (fn (tv, u, s) => IntMap.insert (s, tv, u)) IntMap.empty (tvs, us)
              in resolve (h, List.map (Ty.subst s) ts, n + 1) end
        | NONE => (g, us)
      fun atom a = case a of Global (g, us) => Global (resolve (g, us, 0)) | _ => a
      (* what resolve gives in the place of an alias takes one argument, or
         is no function of the program *)
      fun rhs (r as App (_, [_])) = mapRhs atom r
        | rhs (r as App (f as Global (g, us), xs)) =
            if takes (#1 (resolve (g, us, 0)), List.length xs) then mapRhs atom r else App (f, List.map atom xs)
        | rhs r = mapRhs atom r
      fun exp e =
        case e of
          Let (x, sc, r, b) => Let (x, sc, rhs r, exp b)
        | Fun (fs, b) => Fun (List.map fundef fs, exp b)
        | Join (j, ps, jb, sc) => Join (j, ps, exp jb, exp sc)
        | JoinRec (j, ps, jb, sc) => JoinRec (j, ps, exp jb, exp sc)
        | Jump (j, xs) => Jump (j, List.map atom xs)
        | If (a, t, f) => If (atom a, exp t, exp f)
        | Handle (a, x, h) => Handle (exp a, x, exp h)
        | Raise a => Raise (atom a)
        | Return r => Return (rhs r)
        | Mark (sp, a) => Mark (sp, exp a)
        | Case (a, arms, d) => let val a = atom a val (arms, d) = mapCase exp (arms, d) in Case (a, arms, d) end
      and fundef {name, label, tyvars, params, result, body} =
        {name = name, label = label, tyvars = tyvars, params = params, result = result, body = exp body}
    in
      if any andalso Pass.spend () then SOME {alias = fn g => isSome (StampTable.find (direct, g)), rename = exp} else NONE
    end

  (* p without what nothing it does reaches, and, where renaming is given,
     with each alias's other in its place. What a definition names is
     looked at where the definition is reached, and it is made again only
     where it names an alias, so that this costs by what stays
     (ir-and-optimization M4: a set of what each names and a copy of each,
     made of all, were 3.3% of the compiler's compile of itself). *)
  fun reachable (renaming : renaming option) (p : program) : program =
    let
      (* one rewrite, all of it or none: what is kept of a part would use
         what goes of it *)
      val sweeping = Pass.spend ()
      (* each global's definition until it is reached *)
      val waiting : exp StampTable.table = StampTable.table 4096
      val reached : (var * exp) list ref = ref []
      fun reach g =
        case StampTable.find (waiting, g) of
          SOME e => (StampTable.remove (waiting, g); reached := (g, e) :: !reached)
        | NONE => ()
      (* e, whose names are reached, with none of an alias's *)
      fun look e =
        case renaming of
          NONE => (appGlobals reach e; e)
        | SOME {alias, rename} =>
            let
              val names = ref false
              val () = appGlobals (fn g => if alias g then names := true else reach g) e
            in
              if !names then let val e' = rename e in appGlobals reach e'; e' end else e
            end
      (* the definitions that are made again, by name *)
      val made : exp StampTable.table = StampTable.table 64
      fun walk () =
        case !reached of
          [] => ()
        | (g, e) :: rest =>
            (reached := rest;
             case renaming of
               NONE => ignore (look e)
             | SOME {alias, ...} =>
                 (* an alias's own definition stays as it is *)
                 if alias g then appGlobals reach e else StampTable.insert (made, g, look e);
             walk ())
      (* a root is reached from the start: what a unit after this one may
         name, and a value that is made with an effect *)
      fun define (g, e, root) =
        if root orelse not sweeping then reached := (g, e) :: !reached else StampTable.insert (waiting, g, e)
      val () =
        List.app (fn d =>
                     case d of
                       Val (g, _, e) => define (g, e, later g orelse acts e)
                     | Funs fs => List.app (fn f => define (#name f, #body f, later (#name f))) fs
                     | Do _ => ()) p
      val p = List.map (fn Do (gs, e) => Do (gs, look e) | d => d) p
      val () = walk ()
      fun keep g = not (isSome (StampTable.find (waiting, g)))
      fun body (g, e) = getOpt (StampTable.find (made, g), e)
      fun fundef (f as {name, label, tyvars, params, result, body = e} : fundef) =
        case renaming of
          NONE => f
        | SOME _ => {name = name, label = label, tyvars = tyvars, params = params, result = result, body = body (name, e)}
      fun def d =
        case d of
          Val (g, s, e) => if keep g then SOME (Val (g, s, body (g, e))) else NONE
        | Funs fs =>
            (case List.filter (fn f => keep (#name f)) fs of
               [] => NONE
             | fs => SOME (Funs (List.map fundef fs)))
        | Do _ => SOME d
    in
      List.mapPartial def p
    end

  fun program (p : program) : program = reachable (if !Pass.whole then aliases p else NONE) p

  (* What nothing reaches alone, the aliases as they are: again where a pass
     has left much that nothing names (MidPipeline.standardPasses). *)
  fun sweep (p : program) : program = reachable NONE p
end
