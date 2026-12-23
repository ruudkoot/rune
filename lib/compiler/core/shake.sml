(* Tree shaking (docs/ir.md; docs/plans/middle-end.md, M7): the globals of
   Mid that nothing the program does reaches go, before anything else is
   done to them -- the Basis Library is compiled whole into every program,
   and most of it is never used (89% of tak's code was never called).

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

  (* The globals an expression uses but for those that are roots themselves
     (later), added to acc, and whether it may do more than make its
     value. *)
  fun scan (e : exp, acc : unit IntMap.map, effect : bool) : unit IntMap.map * bool =
    let
      fun atom (a, acc) = case a of Global (g, _) => if later g then acc else IntMap.insert (acc, g, ()) | _ => acc
      fun atoms (xs, acc) = List.foldl atom acc xs
      fun rhs (r, (acc, eff)) =
        case r of
          Atom a => (atom (a, acc), eff)
        | App (f, xs) => (atoms (f :: xs, acc), true)
        | Prim (p, _, xs) => (atoms (xs, acc), eff orelse not (Prims.removable p))
        | Tuple xs => (atoms (xs, acc), eff)
        | Select (_, a) => (atom (a, acc), eff)
        | Con (_, _, a) => (atom (a, acc), eff)
        | Decon (_, _, a) => (atom (a, acc), eff)
        | ConTag a => (atom (a, acc), eff)
        | MkExn (c, a) => (atoms ([c, a], acc), eff)
        | ExnCon a => (atom (a, acc), eff)
        | ExnArg (_, a) => (atom (a, acc), eff)
        | SetGlobal (_, a) => (atom (a, acc), true)
        | NewExn _ => (acc, eff)
        | BuiltinExn _ => (acc, eff)
      fun exp (e, st) =
        case e of
          Let (_, _, r, b) => exp (b, rhs (r, st))
        | Fun (fs, b) =>
            (* making a function does nothing; what it uses is used *)
            exp (b, List.foldl (fn (f, (acc, eff)) => (#1 (scan (#body f, acc, false)), eff)) st fs)
        | Join (_, _, body, s) => exp (s, exp (body, st))
        | JoinRec (_, _, body, s) => exp (s, exp (body, st))
        | Jump (_, xs) => (atoms (xs, #1 st), #2 st)
        | If (c, t, f) => exp (f, exp (t, (atom (c, #1 st), #2 st)))
        | Handle (a, _, h) => exp (h, exp (a, st))
        | Raise a => (atom (a, #1 st), true)
        | Return r => rhs (r, st)
        | Mark (_, a) => exp (a, st)
        | Case (a, arms, d) => List.foldl exp (atom (a, #1 st), #2 st) (caseExps (arms, d))
    in exp (e, (acc, effect)) end

  (* A global bound to another -- `val foldl = foldl` in structure List -- is
     the other at every use, at the types the use gives it, so that what
     knows a function of the top level knows it through the alias too: the
     workers, known calls, inlining (M12). The alias itself then goes, where
     nothing else uses it. An alias of a function of other than one
     parameter -- a twin used as a value (Uncurry, D15 C) -- stays, and so
     does one of a function of one parameter where it is called with more
     (Uncurry makes f x y of two calls): a call through it is a call through
     a closure, which the function's own name would make a known call of
     too few or too many arguments. *)
  fun aliases (p : program) : program =
    let
      fun global (Return (Atom (Global (h, ts)))) = SOME (h, ts)
        | global (Mark (_, e)) = global e
        | global _ = NONE
      val direct =
        List.foldl (fn (Val (g, (tvs, _), e), m) =>
                         (case global e of SOME (h, ts) => IntMap.insert (m, g, (tvs, h, ts)) | NONE => m)
                     | (_, m) => m) IntMap.empty p
      (* how many parameters each function has that a global stands for *)
      val named = IntMap.foldl (fn ((_, h, _), s) => IntMap.insert (s, h, ())) IntMap.empty direct
      val arity =
        List.foldl (fn (Funs fs, m) =>
                         List.foldl (fn (f, m) => if IntMap.member (named, #name f)
                                                  then IntMap.insert (m, #name f, List.length (#params f))
                                                  else m) m fs
                     | (_, m) => m) IntMap.empty p
      fun takes (h, n) = case IntMap.find (arity, h) of SOME k => k = n | NONE => true
      (* followed through aliases of aliases; a cycle, which no program
         makes, is left where it is found *)
      fun resolve (g, us, n) =
        case IntMap.find (direct, g) of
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
      if IntMap.isEmpty direct orelse not (Pass.spend ()) then p
      else
        List.map (fn Val (g, s, e) => Val (g, s, if IntMap.member (direct, g) then e else exp e)
                   | Funs fs => Funs (List.map fundef fs)
                   | Do (gs, e) => Do (gs, exp e)) p
    end

  fun program (p : program) : program =
    let
      val p = if !Pass.whole then aliases p else p
      (* what each global's definition uses, where nothing else makes it a
         root *)
      val defs : unit IntMap.map IntMap.map ref = ref IntMap.empty
      fun define (g, used) = defs := IntMap.insert (!defs, g, used)
      fun uses (used, roots) = IntMap.foldli (fn (k, (), acc) => k :: acc) roots used
      (* the roots, as a list with repeats: a union of sets for each
         definition would be quadratic in them *)
      val roots =
        List.foldl
          (fn (d, roots) =>
             case d of
               Val (g, _, e) =>
                 let val (used, eff) = scan (e, IntMap.empty, false)
                 in if eff orelse later g then uses (used, roots) else (define (g, used); roots) end
             | Funs fs =>
                 List.foldl (fn (f, roots) =>
                               let val (used, _) = scan (#body f, IntMap.empty, false)
                               in if later (#name f) then uses (used, roots) else (define (#name f, used); roots) end) roots fs
             | Do (_, e) => uses (#1 (scan (e, IntMap.empty, true)), roots))
          [] p
      (* everything the roots reach *)
      val live : unit StampTable.table = StampTable.table 4096
      fun reach [] = ()
        | reach (g :: rest) =
            if isSome (StampTable.find (live, g)) then reach rest
            else
              let val used = case IntMap.find (!defs, g) of SOME u => IntMap.keys u | NONE => []
              in StampTable.insert (live, g, ()); reach (used @ rest) end
      val () = reach roots
      fun keep g = later g orelse isSome (StampTable.find (live, g))
      fun def d =
        case d of
          Val (g, _, e) => if keep g orelse #2 (scan (e, IntMap.empty, false)) then SOME d else NONE
        | Funs fs =>
            (case List.filter (fn f => keep (#name f)) fs of
               [] => NONE
             | fs' => SOME (Funs fs'))
        | Do _ => SOME d
    in
      (* one rewrite, all of it or none: what is kept of a part would use
         what goes of it *)
      if Pass.spend () then List.mapPartial def p else p
    end
end
