(* The classes and instances of HsLint's second inference (the haskell98
   roadmap's M16, D54), and what Typing Haskell in Haskell does with them:
   entailment by superclasses and by instances (7.3), context reduction to
   head normal form (7.4), and the ambiguities, candidates and defaults of
   4.3.4 (11.5.1), with `split` (11.5).

   The environment is the program's: every class and instance a program
   declares or derives is visible in all of it (4.3.2, 5.4). It is set
   once a program's declarations are read, by HsLintEnv. *)
structure HsLintClasses =
struct
  structure T = HsLintTypes
  structure M = HsStringMap

  (* A class of several parameters, or one whose superclasses are not
     each on its variable alone (the haskell2010 roadmap's M22): its
     parameters' kinds, and its superclasses' predicates over `TGen 0` to
     `TGen (n - 1)`, each with its name in a dictionary, `KEY/i`
     (HsClasses.superTag) *)
  type more = {kinds : T.kind list, supers : (T.pred * string) list}

  (* A class: its superclasses, the kind of its variable, and whether it
     is defined in the Prelude or a library of the Report, a standard
     class of 4.3.4; `more` for one of another form than Haskell 98's. *)
  type class = {id : T.id, kind : T.kind, supers : T.id list, std : bool, more : more option}

  (* how an instance may overlap another (GHC's pragmas, M22): Haskell 98's
     overlaps none *)
  datatype overlap = Exclusive | Overlappable | Overlapping | Overlaps | Incoherent

  (* An instance: its head and its context over the generic variables
     0 to arity - 1, where it was declared, whether it was derived, and
     how it may overlap another. *)
  type inst = {head : T.pred, context : T.pred list, arity : int, span : HsSource.span, derived : bool, overlap : overlap}

  val classes : class M.map ref = ref M.empty
  val insts : inst list M.map ref = ref M.empty

  (* the instances added since the instances were set, by `reset` or a
     restore of HsLintEnv's, the latest first: those of the modules read
     since, which a unit's part and its checks read, beside those of the
     units before it, which they do not (build-cache-issues.md, issue 39) *)
  val added : inst list ref = ref []

  (* each instance by its class and its type constructor, `CLASS\tTYCON`:
     one in a program (cls.inst.once), found where an instance is wanted,
     and not by trying every instance of the class, which made a unit after
     n instances of Eq cost as n (build-cache-issues.md, issue 39) *)
  val heads : inst M.map ref = ref M.empty
  fun headKey (c, tc) = T.idKey c ^ "\t" ^ T.idKey tc
  (* An instance of another head than Haskell 98's, a type constructor
     applied to distinct variables, or that may overlap, is found by
     matching (M22): its class is marked in `heads` by the key
     `CLASS\t*`, and its instances are tried, each, where one is wanted. *)
  fun matchKey c = T.idKey c ^ "\t*"
  fun simpleInst ({head = T.IsIn (_, hs), arity, overlap, ...} : inst) =
    overlap = Exclusive andalso
    (case List.map T.spine hs of
       [(T.TCon _, args)] => length args = arity andalso
                             ListPair.all (fn (a, i) => case a of T.TGen j => i = j | _ => false)
                               (args, List.tabulate (arity, fn i => i))
     | _ => false)
  fun headOf (i as {head = T.IsIn (c, hs), ...} : inst) =
    if not (simpleInst i) then matchKey c
    else case List.map T.spine hs of
           [(T.TCon {id, ...}, _)] => headKey (c, id)
         | _ => matchKey c
  fun headsOf (is : inst list M.map) : inst M.map =
    M.foldl (fn (_, is, m) => List.foldl (fn (i, m) => M.insert (m, headOf i, i)) m is)
      M.empty is

  (* the Prelude's `Num`, which makes a class numeric (4.3.4) *)
  val numId : T.id option ref = ref NONE

  fun reset () = (classes := M.empty; insts := M.empty; added := []; heads := M.empty; numId := NONE)

  fun findClass c = M.find (!classes, T.idKey c)
  fun supers c = case findClass c of SOME {supers, ...} => supers | NONE => []
  fun instsOf c = getOpt (M.find (!insts, T.idKey c), [])

  fun addInst (i as {head = T.IsIn (c, _), ...} : inst) =
    (insts := M.insert (!insts, T.idKey c, instsOf c @ [i]); added := i :: !added;
     heads := M.insert (!heads, headOf i, i))

  (* of the instances added, those `take` takes, by class, each class's in
     the order of its instances: what a fold over every class's instances
     meets of them where `take` takes none of those set before *)
  fun addedBy (take : inst -> bool) : inst list M.map =
    List.foldl (fn (i as {head = T.IsIn (c, _), ...} : inst, m) =>
                  if take i then M.insert (m, T.idKey c, getOpt (M.find (m, T.idKey c), []) @ [i]) else m)
      M.empty (List.rev (!added))

  (* every class `c` is a subclass of, `c` among them *)
  fun closure c =
    let
      fun go (c, seen) =
        if List.exists (fn d => T.idEq (c, d)) seen then seen
        else List.foldl go (c :: seen) (supers c)
    in
      List.rev (go (c, []))
    end

  (* `Num` or a subclass of `Num` (4.3.4) *)
  fun isNumeric c =
    case !numId of
      SOME n => List.exists (fn d => T.idEq (d, n)) (closure c)
    | NONE => false

  fun isStd c = case findClass c of SOME {std, ...} => std | NONE => false

  (* ---- entailment (7.3) ---- *)

  fun moreOf c = case findClass c of SOME {more, ...} => more | NONE => NONE

  (* a predicate's direct superclasses' predicates, each with its name in
     a dictionary of the predicate's class (HsClasses.superTag) *)
  fun superPreds (p as T.IsIn (c, ts)) =
    case moreOf c of
      SOME {supers = sps, ...} => List.map (fn (sp, tag) => (T.instPred (Vector.fromList ts) sp, tag)) sps
    | NONE => List.map (fn c' => (T.IsIn (c', ts), T.idKey c')) (supers c)

  fun bySuper p = p :: List.concat (List.map (bySuper o #1) (superPreds p))

  (* the context of the instance that `p` is an instance of, if any *)
  (* 5.4: whether an instance is in scope where the inference is, a chain
     of imports leading from there to its module (R26); HsLintInfer sets
     it, every instance in scope while it does not *)
  val inScope : (inst -> bool) ref = ref (fn _ => true)

  (* where the instance's head is the types: its generic variables' *)
  fun matching ({head = T.IsIn (_, hs), arity, ...} : inst, ts) =
    let val slots = Array.array (arity, NONE)
    in
      if length hs = length ts andalso ListPair.all (fn (h, t) => T.matchGen (slots, h, t)) (hs, ts) then
        SOME (Vector.tabulate (arity, fn i => case Array.sub (slots, i) of SOME u => u | NONE => T.newTVar T.Star))
      else NONE
    end

  (* `unifyApart isRigid (as, bs)`: whether the types unify, the generic
     variables of `as` apart from the variables of both, those `isRigid`
     takes standing for themselves; nothing is bound: each side a copy,
     unified without kinds *)
  fun unifyApart (isRigid : T.tyvar -> bool) (arity, hs : T.ty list, ts : T.ty list) =
    let
      val gens = Vector.tabulate (arity, fn _ => T.newTVar T.Star)
      val copies : (int * T.ty) list ref = ref []
      fun copy t =
        case T.prune t of
          T.TVar v =>
            if isRigid v then T.TCon {id = {qual = "'", name = Int.toString (T.tvId v)}, kind = T.Star}
            else (case List.find (fn (n, _) => n = T.tvId v) (!copies) of
                    SOME (_, u) => u
                  | NONE => let val u = T.newTVar T.Star in copies := (T.tvId v, u) :: !copies; u end)
        | T.TAp (a, b) => T.TAp (copy a, copy b)
        | t' => t'
      fun bind (v as T.TV {link, ...}, t) = if T.occurs (v, t) then raise T.Unify "" else link := SOME t
      fun go (a, b) =
        case (T.prune a, T.prune b) of
          (T.TVar v, T.TVar w) => if T.tvEq (v, w) then () else bind (v, T.TVar w)
        | (T.TVar v, t) => bind (v, t)
        | (t, T.TVar v) => bind (v, t)
        | (T.TAp (f, x), T.TAp (g, y)) => (go (f, g); go (x, y))
        | (T.TCon c, T.TCon d) => if T.idEq (#id c, #id d) then () else raise T.Unify ""
        | _ => raise T.Unify ""
    in
      length hs = length ts andalso
      ((ListPair.app (fn (h, t) => go (copy (T.inst gens h), copy t)) (hs, ts); true) handle T.Unify _ => false)
    end

  (* whether the instance's head and the types unify, every variable a
     variable *)
  fun unifies ({head = T.IsIn (_, hs), arity, ...} : inst, ts) = unifyApart (fn _ => false) (arity, hs, ts)

  (* The givens of the signature checked, and its own variables, which
     stand for themselves (M22): a predicate on another variable that a
     given, or a superclass of one, unifies with is not solved by an
     instance, since the given could be the one once its variables are
     known (GHC's rule; HsInfer's `couldBeGiven`). HsLintInfer sets them. *)
  val givens : T.pred list ref = ref []
  val rigid : (T.tyvar -> bool) ref = ref (fn _ => false)

  (* GHC's rules of overlap (`ghc/docs/users_guide/exts/instances.rst`,
     M22): of the instances in scope whose heads match, the one more
     specific than every other that its pragma, or theirs, lets stand for
     them; none while one that does not match would once the predicate's
     variables are known *)
  datatype found = Found of inst * T.ty vector | Stuck | Several of inst list

  fun findMatching (T.IsIn (c, ts)) =
    let
      val all = List.filter (fn i => !inScope i) (instsOf c)
      val matched = List.mapPartial (fn i => Option.map (fn g => (i, g)) (matching (i, ts))) all
      fun more (a : inst, b : inst) = isSome (matching (b, case #head a of T.IsIn (_, hs) => hs))
                                      andalso not (isSome (matching (a, case #head b of T.IsIn (_, hs) => hs)))
      fun overlapping (i : inst) = case #overlap i of Overlapping => true | Overlaps => true | Incoherent => true | _ => false
      fun overlappable (i : inst) = case #overlap i of Overlappable => true | Overlaps => true | Incoherent => true | _ => false
      fun incoherent (i : inst) = #overlap i = Incoherent
      val kept = List.filter (fn (i, _) => not (List.exists (fn (j, _) => more (j, i) andalso (overlapping j orelse overlappable i))
                                                             matched))
                   matched
      val kept = case List.filter (not o incoherent o #1) kept of
                   [one] => [one]
                 | [] => (case kept of k :: _ => [k] | [] => [])
                 | many => many
      fun wasMatched (j : inst) = List.exists (fn (m, _) => #span m = #span j andalso T.predEq (#head m, #head j)) matched
    in
      case kept of
        [(i, g)] =>
          if not (incoherent i) andalso
             List.exists (fn j => not (wasMatched j) andalso not (incoherent j) andalso unifies (j, ts)) all
          then Stuck
          else Found (i, g)
      | [] => Stuck
      | several => Several (List.map #1 several)
    end

  (* whether the inference is where a predicate no instance holds yet is
     kept, as FlexibleContexts, FlexibleInstances and
     MultiParamTypeClasses have it (M22); HsLintInfer sets it *)
  val deferring : (unit -> bool) ref = ref (fn () => false)

  (* a class whose instances are found by matching *)
  fun isMatching c = isSome (moreOf c) orelse M.member (!heads, matchKey c)
  fun byMatching c = isMatching c orelse !deferring ()

  fun givenBlocks (p as T.IsIn (c, ts)) =
    List.exists (fn v => not (!rigid v)) (T.predTvs [p]) andalso
    List.exists (fn g => List.exists (fn T.IsIn (c', us) => T.idEq (c', c) andalso unifyApart (!rigid) (0, us, ts)) (bySuper g))
      (!givens)

  fun byInst (p as T.IsIn (c, ts)) =
    if byMatching c then
      if givenBlocks p then NONE
      else
        case findMatching p of
          Found ({context, ...}, g) => SOME (List.map (T.instPred g) context)
        | _ => NONE
    else
    let
      fun try [] = NONE
        | try ((i as {context, ...}) :: rest : inst list) =
            if !inScope i then
              case matching (i, ts) of
                SOME g => SOME (List.map (T.instPred g) context)
              | NONE => try rest
            else try rest
    in
      (* every instance's head is a type constructor's (cls.inst.reject.var):
         the one instance of the class at that of `t`, if any *)
      case List.map T.spine ts of
        [(T.TCon {id, ...}, _)] => try (case M.find (!heads, headKey (c, id)) of SOME i => [i] | NONE => [])
      | _ => try (instsOf c)
    end

  (* by a chain of instances at most 200 long (M22: GHC's bound, past
     which UndecidableInstances' contexts may not end; a Haskell 98
     instance's context is smaller than its head) *)
  fun entail ps p =
    let
      fun by d p =
        List.exists (fn q => List.exists (fn r => T.predEq (r, p)) (bySuper q)) ps
        orelse (d < 200 andalso (case byInst p of NONE => false | SOME qs => List.all (by (d + 1)) qs))
    in
      by 0 p
    end

  (* ---- context reduction (7.4) ---- *)

  fun inHnf (T.IsIn (_, ts)) = List.all (fn t => case T.spine t of (T.TVar _, _) => true | _ => false) ts

  (* a predicate that no instance holds of: a static error (4.5.3) *)
  exception NoInstance of T.pred

  (* a predicate of no variable that several instances match, none the
     most specific that may stand for the others (M22): their heads *)
  exception Overlap of T.pred * T.pred list

  (* a predicate a chain of 200 instances reaches, past which its
     reduction may not end (M22) *)
  exception Deep of T.pred

  (* M22: where instances are found by matching, a predicate is reduced
     by the one that matches it, the head of a variable's too, and one
     that none matches yet is kept while it has a variable; the chain of
     instances a reduction meets is at most 200 long (GHC's bound, which
     UndecidableInstances leaves) *)
  val depth = ref 0
  fun toHnf (p as T.IsIn (c, _)) =
    if byMatching c then
      if givenBlocks p then [T.zonkPred p]
      else
      case findMatching p of
        Found ({context, ...}, g) =>
          if !depth >= 200 then raise Deep (T.zonkPred p)
          else (depth := !depth + 1;
                (toHnfs (List.map (T.instPred g) context) before depth := !depth - 1)
                handle e => (depth := !depth - 1; raise e))
      | Several is => if null (T.predTvs [p]) then raise Overlap (T.zonkPred p, List.map #head is) else [T.zonkPred p]
      | Stuck => if null (T.predTvs [p]) then raise NoInstance (T.zonkPred p) else [T.zonkPred p]
    else if inHnf p then [p]
    else case byInst p of
           NONE => raise NoInstance (T.zonkPred p)
         | SOME ps => toHnfs ps
  and toHnfs ps = List.concat (List.map toHnf ps)

  fun simplify ps =
    let
      fun loop (rs, []) = rs
        | loop (rs, p :: ps) = if entail (rs @ ps) p then loop (rs, ps) else loop (p :: rs, ps)
    in
      loop ([], ps)
    end

  fun reduce ps = (depth := 0; simplify (toHnfs (List.map T.zonkPred ps)))

  (* ---- ambiguity and defaults (11.5.1) ---- *)

  (* an ambiguous variable with no default: the variable and its
     predicates *)
  exception Ambiguous of T.tyvar * T.pred list

  fun mentions (v, T.IsIn (_, ts)) = List.exists (fn t => T.occurs (v, t)) ts

  fun ambiguities (vs : T.tyvar list, ps) =
    List.map (fn v => (v, List.filter (fn p => mentions (v, p)) ps))
      (List.filter (fn v => not (List.exists (fn w => T.tvEq (v, w)) vs)) (T.predTvs ps))

  (* the defaults that may resolve an ambiguity (4.3.4): each predicate
     on the variable alone, one class numeric, all standard, and each
     class held by the type *)
  fun candidates (defaults : T.ty list, (v, qs)) =
    let
      val is = List.map (fn T.IsIn (i, _) => i) qs
      val ts = List.map (fn T.IsIn (_, ts) => ts) qs
    in
      if List.all (fn [t] => (case T.prune t of T.TVar w => T.tvEq (v, w) | _ => false) | _ => false) ts
         andalso List.exists isNumeric is andalso List.all isStd is
      then List.filter (fn t' => List.all (fn i => entail [] (T.IsIn (i, [t']))) is) defaults
      else []
    end

  (* `withDefaults (defaults, vs, ps)`: each ambiguity of `ps` with the
     default chosen for it, the first candidate.

     Raises: `Ambiguous` for one with no candidate. *)
  fun withDefaults (defaults, vs, ps) =
    List.map (fn a as (v, qs) =>
                case candidates (defaults, a) of
                  t :: _ => (v, qs, t)
                | [] => raise Ambiguous (v, List.map T.zonkPred qs))
      (ambiguities (vs, ps))

  (* `split (defaults, fs, gs, ps)`: the predicates reduced, then parted
     into those deferred, on fixed variables alone, and those retained,
     less those a default resolves, which are returned with their choice
     (11.5) *)
  fun split (defaults, fs : T.tyvar list, gs : T.tyvar list, ps) =
    let
      val ps' = reduce ps
      fun fixed p = List.all (fn v => List.exists (fn w => T.tvEq (v, w)) fs) (T.predTvs [p])
      val ds = List.filter fixed ps'
      val rs = List.filter (not o fixed) ps'
      val chosen = withDefaults (defaults, fs @ gs, rs)
      fun defaulted p = List.exists (fn (_, qs, _) => List.exists (fn q => T.predEq (p, q)) qs) chosen
    in
      (ds, List.filter (not o defaulted) rs, chosen)
    end
end
