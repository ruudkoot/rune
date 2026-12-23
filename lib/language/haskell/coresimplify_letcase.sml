(* A let taken apart at once, made a case (the ir-and-optimization roadmap's
   E12): where the body of a let is a case of the let's variable,

     let x : t = e in case x of b { alts }   is   case e of b { alts }

   so that no suspension is built for e, nor entered, nor updated: e's value
   is demanded before anything else the let is around is done, and what e
   does, raise or loop included, it does at the same moment in both. The
   two are one case, not the case of e around the case of x: the simplifier
   takes a case of a case, and of a constructor e ends in, apart, and the
   function they are in is no larger than it was, which decides whether the
   next simplification inlines it (a bind of a state monad, nofib's infer).

   Where the alternatives name x too, it is the case's binder in each, a let
   of an atom at the let's own type, as core-cheap makes, which the
   simplifier puts in where the type allows it. Whether they do is looked
   for in their first nodes and no further, so that the pass takes time
   linear in the program; past those it is taken that they do, and a let
   that nothing uses is dropped by the simplifier, or by Mid's.

   An expression that is a value, an atom among them, is left a let: it has
   no suspension, and the simplifier knows what it is.

   A let that the simplifier finds used once is put into the case already
   (its inline-once); what is left for this is a let whose variable the
   alternatives use, or that was used twice until the last round.

   The pass is core-let-case, from rhc's -O1 (R61). It runs before the last
   simplification, which takes apart what it makes, and again after it, for
   the lets that one's inlining brings to a case; at -O1, where that one
   does not run, the second finds none. *)
structure CoreSimplifyLetCase =
struct
  open Core
  structure B = CoreSimplifyBase

  (* how many nodes and atoms of a case's alternatives are looked through
     for the let's variable *)
  val searched = 200

  (* whether an expression of es names x, or has more nodes than are looked
     through *)
  fun mayName (x : string, es : exp list) : bool =
    let
      exception Yes
      val left = ref searched
      fun step () = (left := !left - 1; if !left < 0 then raise Yes else ())
      fun atom a = (step (); case a of Var y => if y = x then raise Yes else () | Lit _ => ())
      fun exp e =
        (step ();
         case e of
           Atom a => atom a
         | App (f, args) => (exp f; List.app (fn ValArg a => atom a | TyArg _ => ()) args)
         | Lam (_, b) => exp b
         | Let (_, _, r, b) => (exp r; exp b)
         | LetRec (bs, b) => (List.app (fn (_, _, r) => exp r) bs; exp b)
         | Case (s, _, alts) => (exp s; List.app (exp o B.altRhs) alts)
         | Con (_, _, xs) => List.app atom xs
         | Prim (_, _, xs) => List.app atom xs
         | UTuple xs => List.app atom xs
         | Cast (e, _) => exp e)
    in (List.app exp es; false) handle Yes => true end

  fun program (p : program) : program =
    let
      fun exp e =
        case e of
          Let (x, t, r, body) =>
            (case body of
               Case (Atom (Var y), b, alts) =>
                 if y = x andalso not (B.isValue r) andalso B.tick "let-case" then
                   let
                     (* the case's binder, and x where an alternative may
                        name it *)
                     val named = mayName (x, List.map B.altRhs alts)
                     val b' = if named andalso b = "_" then B.fresh x else b
                     fun within r = if named then Let (x, t, Atom (Var b'), exp r) else exp r
                   in Case (exp r, b', List.map (alt within) alts) end
                 else Let (x, t, exp r, exp body)
             | _ => Let (x, t, exp r, exp body))
        | App (f, args) => App (exp f, args)
        | Lam (bs, b) => Lam (bs, exp b)
        | LetRec (bs, b) => LetRec (List.map (fn (x, t, r) => (x, t, exp r)) bs, exp b)
        | Case (s, b, alts) => Case (exp s, b, List.map (alt exp) alts)
        | Cast (e, t) => Cast (exp e, t)
        | Atom _ => e
        | Con _ => e
        | Prim _ => e
        | UTuple _ => e
      and alt f a =
        case a of
          AltCon (c, xs, r) => AltCon (c, xs, f r)
        | AltConEx (c, ts, xs, r) => AltConEx (c, ts, xs, f r)
        | AltLit (l, r) => AltLit (l, f r)
        | AltUTuple (xs, r) => AltUTuple (xs, f r)
        | AltDefault r => AltDefault (f r)
    in List.map (fn Val (x, t, e) => Val (x, t, exp e) | d => d) p end
end
