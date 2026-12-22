(* Implements: HS_INFER *)
structure HsInfer :> HS_INFER =
struct
  structure A = HsAst
  structure T = HsTypes
  structure E = HsEvidence
  structure C = HsClasses
  structure K = HsKinds
  structure M = StringMap
  structure Mo = HsModules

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

  fun foldPrefix f init (m, p) =
    let
      fun nextPrefix s =
        let
          fun find i =
            if i < 0 then NONE
            else if Char.ord (String.sub (s, i)) < 255 then
              SOME (String.substring (s, 0, i) ^ String.str (Char.chr (Char.ord (String.sub (s, i)) + 1)))
            else find (i - 1)
        in
          find (String.size s - 1)
        end
    in
      if p = "" then M.foldli f init m
      else
        case nextPrefix p of
          SOME hi => M.foldRange f init (p, hi) m
        | NONE => M.foldli (fn (k, v, acc) => if String.isPrefix p k then f (k, v, acc) else acc) init m
    end

  datatype cycleDefault = PerModule | PerGroup

  type module_ = {id : string, ast : A.module, library : bool, language : HsLanguage.t}

  (* a constructor: its type, its fields by position ("" for none) *)
  type coninfo = {tycon : string, arity : int, fields : string list, strict : bool list}

  (* a field: its type, the constructors it is in, at which position *)
  type fieldinfo = {tycon : string, ty : T.ty, cons : (string * int) list}

  (* a method: its class, and its type with the class's variable `TGen 0`
     and its own context, the class's assertion not among it *)
  type methodinfo = {cls : string, scheme : T.scheme}

  (* `specified` holds the values whose types' variables a type argument
     may name, in their schemes' order (M24) *)
  type env = {values : T.scheme M.map, tycons : K.env, classes : C.env, cons : coninfo M.map,
              fields : fieldinfo M.map, methods : methodinfo M.map, specified : unit M.map}

  fun valueScheme ({values, ...} : env, k) = M.find (values, k)
  fun classes ({classes, ...} : env) = classes
  fun tyconKind ({tycons, ...} : env, k) = Option.map #kind (K.find (tycons, k))

  (* ---- a module's part of the environment (M21's interfaces) ---- *)

  type part = {values : (string * T.scheme) list, tycons : K.tycon list, classes : C.class list,
               instances : C.instance list, cons : (string * coninfo) list, fields : (string * fieldinfo) list,
               methods : (string * methodinfo) list, specified : string list}

  (* the module of an entity's key, `space home TAB name` *)
  fun homeOfKey k =
    case String.fields (fn c => c = #"\t") k of
      [sh, _] => if size sh > 1 then String.extract (sh, 1, NONE) else ""
    | _ => ""

  (* each key of the module `id`'s entities, `t` or `v` and `id` and a TAB
     (HsModules.key), in the order of the keys: its own found where they
     are kept, and not by a fold over the entities of every module before
     it (build-cache-issues.md, issue 39) *)
  fun part (env : env, id : string) : part =
    let
      val prefixes = ["t" ^ id ^ "\t", "v" ^ id ^ "\t"]
      fun own m = List.rev (List.foldl (fn (p, acc) => foldPrefix (fn (k, v, acc) => (k, v) :: acc) acc (m, p)) [] prefixes)
      val values = own (#values env)
    in
      {values = values, tycons = List.map #2 (own (#tycons env)),
       classes = C.classesAt (#classes env, prefixes),
       instances = C.instancesOf (#classes env, [id]),
       cons = own (#cons env), fields = own (#fields env), methods = own (#methods env),
       (* a value of no type variable is marked by none, so that a module's
          interface keeps its bytes where only its edition changes and its
          values have no variable (M24) *)
       specified = List.mapPartial (fn (k, s : T.scheme) =>
                                      if #vars s > 0 andalso M.member (#specified env, k) then SOME k else NONE) values}
    end

  fun extend (env : env, p : part) : env =
    let
      fun add (m, kvs) = List.foldl (fn ((k, v), m) => M.insert (m, k, v)) m kvs
    in
      {values = add (#values env, #values p),
       tycons = List.foldl (fn (t : K.tycon, m) => M.insert (m, #key t, t)) (#tycons env) (#tycons p),
       classes = List.foldl (fn (i, e) => C.addInstance (e, i))
                   (List.foldl (fn (c, e) => C.addClass (e, c)) (#classes env) (#classes p)) (#instances p),
       cons = add (#cons env, #cons p), fields = add (#fields env, #fields p), methods = add (#methods env, #methods p),
       specified = List.foldl (fn (k, m) => M.insert (m, k, ())) (#specified env) (#specified p)}
    end

  (* ---- the built-in constructors ---- *)

  val listScheme : T.scheme = {vars = 1, ctx = [], ty = T.list (T.TGen 0)}
  val consScheme : T.scheme = {vars = 1, ctx = [], ty = T.fn_ (T.TGen 0, T.fn_ (T.list (T.TGen 0), T.list (T.TGen 0)))}

  fun tupleScheme n : T.scheme =
    let val vs = List.tabulate (n, T.TGen)
    in {vars = n, ctx = [], ty = List.foldr T.fn_ (T.tuple vs) vs} end

  fun builtinCon name : T.scheme option =
    if name = "()" then SOME {vars = 0, ctx = [], ty = T.unit}
    else if name = "[]" then SOME listScheme
    else if name = ":" then SOME consScheme
    else if size name >= 3 andalso String.isPrefix "(," name then SOME (tupleScheme (size name - 1))
    else NONE

  fun builtinConInfo name : coninfo option =
    if name = "()" then SOME {tycon = "()", arity = 0, fields = [], strict = []}
    else if name = "[]" then SOME {tycon = "[]", arity = 0, fields = [], strict = []}
    else if name = ":" then SOME {tycon = "[]", arity = 2, fields = ["", ""], strict = [false, false]}
    else if size name >= 3 andalso String.isPrefix "(," name then
      SOME {tycon = name, arity = size name - 1, fields = List.tabulate (size name - 1, fn _ => ""),
            strict = List.tabulate (size name - 1, fn _ => false)}
    else NONE

  fun initial {primitives} : env =
    {values = List.foldl (fn (k, m) => M.insert (m, k, {vars = 1, ctx = [], ty = T.TGen 0})) M.empty primitives,
     tycons = M.empty, classes = C.empty, cons = M.empty, fields = M.empty, methods = M.empty, specified = M.empty}

  (* ---- dictionaries while inference runs ---- *)

  datatype idict =
      IParam of string
    | IInst of string * T.ty list * cell list
    | ISuper of idict * string * string
  and cellv = Pending | Solved of idict
  withtype cell = cellv ref

  (* a predicate wanted, its dictionary's cell, where and why it arose:
     its module, what it arose from (`` `show` `` or "a literal") and the
     binding it arose in *)
  type wanted = {pred : T.pred, cell : cell, span : HsSource.span, home : string, origin : string, binding : string}

  (* ---- the state of a check ---- *)

  exception Fail of HsSource.span * string

  val errors : (HsSource.span * string) list ref = ref []
  fun err (span, msg) = errors := (span, msg) :: !errors

  (* the warnings of the checks, in order, until the driver takes them *)
  val warnings : (HsSource.span * string) list ref = ref []
  fun warn (span, msg) = warnings := !warnings @ [(span, msg)]

  (* an error said once in a unit, the same message elsewhere not again *)
  val said : string list ref = ref []
  fun once (span, msg) = if List.exists (fn m => m = msg) (!said) then () else (said := msg :: !said; err (span, msg))

  val level = ref 0
  val home = ref ""
  val curSpan = ref HsSource.noSpan
  val curBinding = ref ""
  (* where a literal or a variable stands, as a message says it: "the
     argument of `f`" while the argument of an application is a literal or
     a variable *)
  val argOf = ref ""
  fun inBinding () = if !curBinding = "" then "" else " in `" ^ !curBinding ^ "`"
  val wanted : wanted list ref = ref []
  val givens : (T.pred * idict) list ref = ref []
  val rigidLevels : int M.map ref = ref M.empty
  val pendingRecords : (string * (unit -> E.record)) list ref = ref []
  val counter = ref 0
  fun fresh prefix = (counter := !counter + 1; prefix ^ Int.toString (!counter))

  fun renumber n = (if !counter < n then counter := n else (); T.renumber n)
  fun numberFrom n = (counter := n; T.numberFrom n)

  (* the environment of the unit being checked *)
  val genv : env ref = ref (initial {primitives = []})
  val preludeKey : (string * string -> string option) ref = ref (fn _ => NONE)
  val cycle : cycleDefault ref = ref PerModule
  val unitModules : string list ref = ref []
  (* the language of each module of the unit: a binding is checked under
     its own module's *)
  val languages : HsLanguage.t M.map ref = ref M.empty
  fun languageOf h = getOpt (M.find (!languages, h), HsLanguage.ofEdition HsLanguage.Haskell98)
  fun feature (h, f) = HsLanguage.has (languageOf h, f)

  (* Whether the module `h` numbers a signature's variables as GHC orders
     them, left to right over its context and then its type, and says
     which of its values' variables a type argument names (the haskell2010
     roadmap's M24, D9): one whose set is not Haskell 98's own, but for the
     98 roadmap's options of a run (--dotted-names, --cycle-default), with
     which a program of Haskell 98 keeps its bytes. A module of 98
     keeps schemeOf's order, Core's order of its type binders. By the set
     alone, as a unit's key is (D9). *)
  local
    val options = [HsLanguage.HierarchicalModules, HsLanguage.CycleDefaultScc]
    fun core l = List.filter (fn f => not (List.exists (fn g => g = f) options)) (HsLanguage.features l)
    val core98 = core (HsLanguage.ofEdition HsLanguage.Haskell98)
  in
    fun ordered h = core (languageOf h) <> core98
  end

  (* the values of the unit whose variables are specified, its top level's
     and its locals', by key (M24) *)
  val specifiedHere : unit M.map ref = ref M.empty

  (* ScopedTypeVariables' type variables in scope (M24): each name with the
     type it stands for, a rigid variable or, bound by a pattern's
     signature, any type, and its kind; the innermost first *)
  val tyScope : (string * (T.ty * T.kind)) list ref = ref []
  fun scopeFind n = Option.map #2 (List.find (fn (m, _) => m = n) (!tyScope))
  (* the kinds of the names in scope, for a type's kinds checked *)
  fun scopeKinds except =
    List.foldl (fn ((n, (_, k)), m) => if M.member (m, n) orelse except n then m else M.insert (m, n, k)) M.empty (!tyScope)
  (* `scoped f` runs `f` and puts the names in scope back as they were *)
  fun scoped f = let val saved = !tyScope in (f () before tyScope := saved) handle e => (tyScope := saved; raise e) end
  (* a method's own variables and their kinds, by its key, where its
     signature's `forall` binds them over its default (M24) *)
  val methodScopes : (string list * T.kind list) M.map ref = ref M.empty
  (* a refusal of a construct that `wants` would allow in the module `h`:
     its message, and the hint after it (the haskell2010 roadmap's D11) *)
  fun hinted (h, msg, wants) = msg ^ "\n" ^ HsLanguage.hint (languageOf h, wants)
  val defaultsOf : (T.ty list * bool) M.map ref = ref M.empty   (* a module's default list, and whether written *)
  val fixityOfKey : (string -> (A.fixity * int) option) ref = ref (fn _ => NONE)
  val crossFixings : (string * string * HsSource.span * int) list ref = ref []   (* home, fixing module, where, variable *)

  fun record (kind, span, f) = pendingRecords := (E.node (kind, span), f) :: !pendingRecords

  fun prelude (space, name) = !preludeKey (space, name)
  fun preludeTy name = case prelude ("t", name) of SOME k => T.TCon k | NONE => T.TCon ("?" ^ name)
  fun preludeClass name = getOpt (prelude ("t", name), "?" ^ name)

  fun newMeta () = T.newMeta (!level, !home)

  (* the holes (M26): a variable that stands for a type inferred, a
     `case`'s result or a function's own, which may be solved to a type
     with `forall` inside it but not at its top (GHC's inference holes,
     tcInferRho; GHC's T18412); every other variable is solved to a type
     without `forall` alone *)
  val holes : int list ref = ref []

  fun newHole () =
    let val t = newMeta ()
    in (case T.repr t of T.TMeta r => holes := T.metaId r :: !holes | _ => ()); t end

  (* types for a message: unsolved variables named a, b, ... in order *)
  (* a polytype's parts mapped, or searched (M26) *)
  fun mapIn f (vs, ps, b) = T.TForall (vs, List.map (T.mapPred f) ps, f b)
  fun existsIn f (_, ps : T.pred list, b) = List.exists (fn {tys, ...} => List.exists f tys) ps orelse f b

  fun readable (ts : T.ty list) : T.ty list =
    let
      val ms = List.foldl (fn (t, acc) => acc @ List.filter (fn r => not (List.exists (fn r' => r' = r) acc)) (T.metas t)) [] ts
      fun letter i = if i < 26 then str (Char.chr (97 + i)) else "t" ^ Int.toString i
      fun go t =
        case T.repr t of
          T.TMeta r =>
            (case List.find (fn (r', _) => r' = r) (ListPair.zip (ms, List.tabulate (length ms, fn i => i))) of
               SOME (_, i) => T.TCon (letter i)
             | NONE => t)
        | T.TAp (a, b) => T.TAp (go a, go b)
        | T.TForall x => mapIn go x
        | t' => t'
    in
      List.map go ts
    end

  fun showPreds (ps : T.pred list) =
    let
      fun regroup ([], _) = []
        | regroup ({cls, tys} :: rest, ts) = {cls = cls, tys = List.take (ts, length tys)} :: regroup (rest, List.drop (ts, length tys))
    in
      case List.map T.showPred (regroup (ps, readable (List.concat (List.map #tys ps)))) of
        [p] => p
      | qs => "(" ^ String.concatWith ", " qs ^ ")"
    end

  fun showTypes (a, b) = case readable [a, b] of [x, y] => (T.show x, T.show y) | _ => (T.show a, T.show b)

  (* the watch of unification: a rigid variable may not escape to a
     shallower variable, and in a cycle under PerModule a variable a
     restriction left monomorphic at the top level is fixed only by its
     own module's code *)
  fun containsRigidDeeper (t, lvl) =
    case T.repr t of
      T.TRigid {id, ...} => (case M.find (!rigidLevels, Int.toString id) of SOME l => l > lvl | NONE => false)
    | T.TAp (a, b) => containsRigidDeeper (a, lvl) orelse containsRigidDeeper (b, lvl)
    | T.TForall x => existsIn (fn t => containsRigidDeeper (t, lvl)) x
    | _ => false

  exception Escape of T.meta ref * T.ty

  (* a variable solved to a type with `forall` in it: an impredicative
     type, which RankNTypes does not give (M26) *)
  exception Impredicative of T.meta ref * T.ty

  (* M25: the rigid variables that stand for the types existential
     constructors hide, for the messages *)
  val exSkolems : int list ref = ref []
  fun hasExSkolem t =
    case T.repr t of
      T.TRigid {id, ...} => List.exists (fn i => i = id) (!exSkolems)
    | T.TAp (a, b) => hasExSkolem a orelse hasExSkolem b
    | T.TForall (_, ps, b) => List.exists (fn {tys, ...} => List.exists hasExSkolem tys) ps orelse hasExSkolem b
    | _ => false

  (* the binders a restriction left monomorphic, by their variables, with
     the module of the binding that restricts their group (M27's hint) *)
  val monoOwners : (int * string * string) list ref = ref []

  (* set while a pattern binding's variable is given its polytype (M26) *)
  val letPoly = ref false

  fun isHole r = List.exists (fn i => i = T.metaId r) (!holes)

  (* set while a pattern binding's pattern is checked: a variable on a
     polymorphic field there is bound by the binding's own `bind` (M26) *)
  val inPatBinding = ref false

  fun watch (r, t) =
    (if T.hasForall t andalso not (!letPoly) andalso not (isHole r andalso not (T.isForall t)) then raise Impredicative (r, t)
     else ();
     if containsRigidDeeper (t, T.metaLevel r) then raise Escape (r, t) else ();
     if T.metaLevel r = 0 andalso T.metaHome r <> !home andalso length (!unitModules) > 1 then
       (case T.repr t of
          T.TMeta _ => ()
        | _ => crossFixings := (T.metaHome r, !home, !curSpan, T.metaId r) :: !crossFixings)
     else ())

  (* the variables in scope a message names: the monomorphic locals *)
  val relevant : (unit -> string) ref = ref (fn () => "")

  fun unifyAt (span, what) (a, b) =
    T.unify watch (a, b)
    handle T.Mismatch (a', b') =>
             let
               val (x, y) = showTypes (T.zonk a, T.zonk b)
               val (x', y') = showTypes (T.zonk a', T.zonk b')
               val inner = if x' = x andalso y' = y then "" else ", for `" ^ x' ^ "` is not `" ^ y' ^ "`"
             in
               raise Fail (span, what ^ ": the type `" ^ x ^ "` does not match `" ^ y ^ "`" ^ inner ^ !relevant ())
             end
         | T.Occurs _ =>
             let val (x, y) = showTypes (T.zonk a, T.zonk b)
             in raise Fail (span, what ^ ": the type `" ^ x ^ "` would contain itself, as `" ^ y ^ "` (an infinite type)") end
         | Escape (r, t) =>
             if hasExSkolem (T.zonk t) then
               raise Fail (span, what ^ ": the type `" ^ T.show (T.zonk t) ^ "` holds a type an existential constructor hides, " ^
                                 "which would escape its pattern (ExistentialQuantification)")
             else
             (case List.find (fn (id, _, _) => id = T.metaId r) (!monoOwners) of
                SOME (_, owner, h) =>
                  raise Fail (span, hinted (h, what ^ ": the type of `" ^ owner ^ "`, which the monomorphism restriction keeps " ^
                                               "monomorphic (4.5.5), would be `" ^ T.show (T.zonk t) ^ "`, a variable of a signature" ^
                                               ": the binding is less polymorphic than its signature says",
                                            HsLanguage.One "NoMonomorphismRestriction"))
              | NONE =>
                  raise Fail (span, what ^ ": the type `" ^ T.show (T.zonk t) ^ "` holds a variable of a signature, which would escape " ^
                                    "its scope: the binding is less polymorphic than its signature says"))
         | Impredicative (_, t) =>
             raise Fail (span, what ^ ": the type `" ^ (case readable [T.zonk t] of [x] => T.show x | _ => T.show (T.zonk t)) ^
                               "` would stand for a type variable, a type with " ^
                               "`forall` in it where only a type without one may (an impredicative type, ImpredicativeTypes, " ^
                               "which rhc does not support): RankNTypes gives a polytype to an argument, a field or a " ^
                               "variable whose type is written")

  (* a variable of a pattern binding, still its own type variable, given
     the polytype of the field it matches (M26): that variable stands for
     the polytype, as GHC's let-bound variable has it, and is generalised
     as any other; no other variable is solved to one *)
  fun unifyBinder (span, what) (a, b) =
    case (T.repr a, T.isForall (T.zonk b)) of
      (T.TMeta _, true) =>
        (letPoly := true;
         (unifyAt (span, what) (a, b) handle e => (letPoly := false; raise e));
         letPoly := false)
    | _ => unifyAt (span, what) (a, b)

  (* ---- types equal, and the dictionary of a predicate ---- *)

  (* the names of `ns` that stand twice, by `keyOf`, each at its second place *)
  fun twice keyOf ns =
    #2 (List.foldl (fn (n, (seen, dups)) => let val k = keyOf n
                                            in if List.exists (fn x => x = k) seen then (seen, dups @ [n]) else (k :: seen, dups) end)
          ([], []) ns)

  fun eqTy (a, b) =
    case (T.repr a, T.repr b) of
      (T.TCon x, T.TCon y) => x = y
    | (T.TAp (f, x), T.TAp (g, y)) => eqTy (f, g) andalso eqTy (x, y)
    | (T.TMeta r, T.TMeta r') => r = r'
    | (T.TRigid {id, ...}, T.TRigid {id = id', ...}) => id = id'
    | (T.TGen i, T.TGen j) => i = j
    | (T.TForall (vs, ps, t), T.TForall (vs', ps', t')) =>
        length vs = length vs' andalso length ps = length ps' andalso
        let val s = ListPair.map (fn ((v', _), (v, _)) => (#id v', T.TRigid v)) (vs', vs)
        in
          eqTy (t, T.substRigid (s, t')) andalso
          ListPair.all (fn ({cls, tys}, {cls = c', tys = tys'}) =>
                          cls = c' andalso ListPair.allEq eqTy (tys, List.map (fn y => T.substRigid (s, y)) tys'))
            (ps, ps')
        end
    | _ => false

  fun eqTys (a, b) = ListPair.allEq eqTy (a, b)

  (* one predicate: one class at the same arguments *)
  fun samePred (p : T.pred, q : T.pred) = #cls p = #cls q andalso eqTys (#tys p, #tys q)

  (* a predicate's superclasses' assertions at its types, each with the
     name of its dictionary's field (HsClasses.superTag), in the class's
     order *)
  fun superPreds ({cls, tys} : T.pred) : (T.pred * string) list =
    case C.findClass (#classes (!genv), cls) of
      SOME c => ListPair.map (fn (i, s) => (T.mapPred (fn t => T.substGen (tys, t)) s, C.superTag (c, (i, s))))
                  (List.tabulate (length (#supers c), fn i => i), #supers c)
    | NONE => []

  (* `throughSupers (p, (g, d))`: the dictionary of `p` that the
     dictionary `d` of `g` gives, `g` itself or through its superclasses,
     depth first in the classes' order *)
  fun throughSupers (p : T.pred, (g : T.pred, d)) =
    if samePred (g, p) then SOME d
    else
      let
        fun first [] = NONE
          | first ((q, s) :: rest) =
              case throughSupers (p, (q, ISuper (d, #cls g, s))) of
                SOME x => SOME x
              | NONE => first rest
      in
        first (superPreds g)
      end

  (* the given dictionary of a predicate, through superclasses *)
  fun fromGivens (p : T.pred) =
    let
      fun try [] = NONE
        | try (g :: rest) = case throughSupers (p, g) of SOME d => SOME d | NONE => try rest
    in
      try (!givens)
    end

  fun headOf t = #1 (T.spine t)

  (* "no instance of `Num` for `Char`, which `+` needs in `f`"; of a class
     of several parameters, "for `Bool` and `Char`" *)
  fun noInstance ({cls, tys} : T.pred, origin, binding) =
    "no instance of `" ^ T.nameOfKey cls ^ "` for `" ^
    String.concatWith "` and `" (List.map T.show (readable (List.map T.zonk tys))) ^ "`" ^
    (if origin = "" then "" else ", which " ^ origin ^ " needs") ^ (if binding = "" then "" else " in `" ^ binding ^ "`")

  (* 5.4: an instance is in scope in a module only where a chain of
     imports leads from it to the module that declares the instance (R26).
     `reaches (m, n)` is whether one leads from `m` to `n`, `m` itself
     among them; the driver sets it from the graph of the program's
     modules, every instance in scope everywhere where it does not *)
  val reaches : (string * string -> bool) ref = ref (fn _ => true)
  fun setReaches f = reaches := f

  (* 8.4.2: a newtype is a marshallable foreign type only where its
     constructor is in scope. `entityInScope (m, k)` is whether the entity
     of the key `k` is in scope in the module `m`, by any name; the driver
     sets it from the renamer's scopes, every entity in scope everywhere
     where it does not *)
  val entityInScope : (string * string -> bool) ref = ref (fn _ => true)
  fun setInScope f = entityInScope := f

  (* whether the module h's imports reach the module that declares the
     instance i, a read of the program's graph that a store's entry of h's
     unit is judged by (HsUsage.Reaches; build-cache-issues.md, issue 26) *)
  fun inScope (h, i : C.instance) =
    h = "" orelse (HsUsage.read (HsUsage.Reaches {from = h, to = #home i}); !reaches (h, #home i))

  (* an instance at a module: NONE where there is none, or where the
     module's imports do not reach the one that declares it *)
  fun instanceAt (h, cls, tc) =
    case C.findInstance (#classes (!genv), cls, tc) of
      SOME i => if inScope (h, i) then SOME i else NONE
    | NONE => NONE

  fun outOfScope (h, cls, tc) =
    case C.findInstance (#classes (!genv), cls, tc) of
      SOME i => if inScope (h, i) then ""
                else ": the instance " ^ Mo.moduleName (#home i) ^ " declares is not in scope in " ^ Mo.moduleName h ^
                     ", from which no chain of imports leads to it (5.4, R26)"
    | NONE => ""

  (* `byInstance (p, span)`: the instance's dictionary for p, its
     context's predicates as new wanted ones, or NONE where p's type is
     headed by no constructor (a predicate of one argument, as Haskell 98
     finds an instance, by its class and type constructor) *)
  fun byInstance (p as {cls, tys} : T.pred, span, h, origin, binding) : (idict * wanted list) option =
    case List.map T.spine tys of
      [(T.TCon tc, args)] =>
        (case instanceAt (h, cls, tc) of
           SOME {id, vars, ctx, ...} =>
             if vars <> length args then raise Fail (span, noInstance (p, origin, binding))
             else
               let
                 val subs = List.map (fn q => {pred = T.mapPred (fn t => T.substGen (args, t)) q, cell = ref Pending,
                                               span = span, home = h, origin = origin, binding = binding}) ctx
               in
                 SOME (IInst (id, args, List.map #cell subs), subs)
               end
         | NONE => raise Fail (span, noInstance (p, origin, binding) ^ outOfScope (h, cls, tc)))
    | _ => NONE

  (* ---- instances found by matching, and the deferred store (the
     haskell2010 roadmap's M22, D34's A+) ---- *)

  (* `matchHead (slots, template, t)`: the template's `TGen`s bound in
     `slots` so that it is `t`, one way: no variable of `t` is bound *)
  fun matchHead (slots : T.ty option array, template, t) =
    case (template, T.repr t) of
      (T.TGen i, t') =>
        (case Array.sub (slots, i) of
           NONE => (Array.update (slots, i, SOME t'); true)
         | SOME u => eqTy (u, t'))
    | (T.TCon c, T.TCon d) => c = d
    | (T.TAp (f, x), T.TAp (g, y)) => matchHead (slots, f, g) andalso matchHead (slots, x, y)
    | _ => false

  (* the instance's variables at which its head is `tys`, if it is *)
  fun matches (i : C.instance, tys : T.ty list) =
    let val slots = Array.array (#vars i, NONE)
    in
      if ListPair.allEq (fn (h, t) => matchHead (slots, h, t)) (#head i, tys) then
        SOME (List.tabulate (#vars i, fn k => getOpt (Array.sub (slots, k), T.unit)))
      else NONE
    end

  (* `unifies isVar (as, bs)`: whether the types unify, the variables
     those `isVar` says, and the `TGen`s of `as`, which stand apart from
     the variables of `bs`; nothing is solved *)
  fun unifies (isVar : T.ty -> bool) (as_ : T.ty list, bs : T.ty list) =
    let
      (* a variable of either side: the left's `TGen`s, the others *)
      datatype side = L | R
      val binds : ((side * T.ty) * (side * T.ty)) list ref = ref []
      fun var (side, t) = case t of T.TGen _ => side = L | _ => isVar t
      fun same ((s, a), (s', b)) =
        case (a, b) of
          (T.TGen i, T.TGen j) => s = s' andalso i = j
        | (T.TMeta r, T.TMeta r') => r = r'
        | (T.TRigid x, T.TRigid y) => #id x = #id y
        | _ => false
      fun walk (s, t) =
        let val t = T.repr t
        in
          if var (s, t) then case List.find (fn (v, _) => same (v, (s, t))) (!binds) of SOME (_, u) => walk u | NONE => (s, t)
          else (s, t)
        end
      fun occurs (v, x) =
        case walk x of
          (s, T.TAp (a, b)) => occurs (v, (s, a)) orelse occurs (v, (s, b))
        | x' => same (v, x')
      fun go (a, b) =
        let val a = walk a val b = walk b
        in
          if var a then same (a, b) orelse (not (occurs (a, b)) andalso (binds := (a, b) :: !binds; true))
          else if var b then go (b, a)
          else
            case (a, b) of
              ((_, T.TCon c), (_, T.TCon d)) => c = d
            | ((s, T.TAp (f, x)), (s', T.TAp (g, y))) => go ((s, f), (s', g)) andalso go ((s, x), (s', y))
            | ((_, T.TRigid x), (_, T.TRigid y)) => #id x = #id y
            | _ => false
        end
    in
      ListPair.allEq (fn (a, b) => go ((L, a), (R, b))) (as_, bs)
    end

  fun isMeta t = case T.repr t of T.TMeta _ => true | _ => false
  fun isFlexVar t = case T.repr t of T.TMeta _ => true | T.TRigid _ => true | _ => false
  fun hasMetas (p : T.pred) = not (null (T.predMetas p))
  fun hasRigids (p : T.pred) =
    let fun rigid t = case T.repr t of T.TRigid _ => true | T.TAp (a, b) => rigid a orelse rigid b | _ => false
    in List.exists rigid (#tys p) end

  (* whether `a` is more specific than `b`: `b`'s head matches `a`'s, and
     not the other way *)
  fun moreSpecific (a : C.instance, b : C.instance) = isSome (matches (b, #head a)) andalso not (isSome (matches (a, #head b)))
  fun overlapping (i : C.instance) = case #overlap i of C.Overlapping => true | C.Overlaps => true | C.Incoherent => true | _ => false
  fun overlappable (i : C.instance) = case #overlap i of C.Overlappable => true | C.Overlaps => true | C.Incoherent => true | _ => false
  fun incoherent (i : C.instance) = #overlap i = C.Incoherent

  (* what matching finds of a predicate's instance in the module `h`: one,
     at its variables; none yet, where one could match once the
     predicate's variables are known; none; or several, none the most
     specific that may stand for the others (GHC's rules of overlap,
     `ghc/docs/users_guide/exts/instances.rst`) *)
  datatype found = Found of C.instance * T.ty list | NotYet | NoneFound | Several of C.instance list

  fun findMatching (h, {cls, tys} : T.pred) : found =
    let
      val all = List.filter (fn i => inScope (h, i)) (C.ofClass (#classes (!genv), cls))
      val matching = List.mapPartial (fn i => Option.map (fn args => (i, args)) (matches (i, tys))) all
      val kept = List.filter (fn (i, _) => not (List.exists (fn (j, _) => moreSpecific (j, i) andalso (overlapping j orelse overlappable i))
                                                             matching))
                   matching
      val kept = case List.filter (not o incoherent o #1) kept of
                   [one] => [one]
                 | [] => (case kept of k :: _ => [k] | [] => [])
                 | many => many
      fun matched j = List.exists (fn (m, _) => #id m = #id j) matching
    in
      case kept of
        [(i, args)] =>
          (* one that does not match, and would once a variable is known *)
          if not (incoherent i) andalso
             List.exists (fn j => not (matched j) andalso not (incoherent j) andalso unifies isFlexVar (#head j, tys)) all
          then NotYet
          else Found (i, args)
      | [] => if List.exists (fn j => unifies isFlexVar (#head j, tys)) all then NotYet else NoneFound
      | several => Several (List.map #1 several)
    end

  (* the features under which a module's wanted predicates are deferred
     where Haskell 98 refuses them, matched where it looks an instance up by
     its type constructor *)
  fun deferring h =
    let val l = languageOf h
    in
      HsLanguage.has (l, HsLanguage.FlexibleContexts) orelse HsLanguage.has (l, HsLanguage.FlexibleInstances) orelse
      HsLanguage.has (l, HsLanguage.MultiParamTypeClasses)
    end
  fun byMatching (h, cls) = C.byMatching (#classes (!genv), cls) orelse deferring h

  (* the instance of a predicate in the module `h` and its variables, as
     solving finds it, without a message *)
  fun instanceOf (h, p as {cls, tys} : T.pred) : (C.instance * T.ty list) option =
    if byMatching (h, cls) then case findMatching (h, p) of Found x => SOME x | _ => NONE
    else
      case List.map T.spine tys of
        [(T.TCon tc, args)] =>
          (case instanceAt (h, cls, tc) of
             SOME (i as {vars, ...}) => if vars = length args then SOME (i, args) else NONE
           | NONE => NONE)
      | _ => NONE

  (* ---- functional dependencies (the haskell2010 roadmap's M23, D34's
     A+ and D35's (iii)) ---- *)

  (* whether a class with dependencies is in the program checked, which
     improvement waits for: a program without one does no more than it
     did *)
  val dependent = ref false

  (* the library's IsString (M22c), where the program has it: the class of
     OverloadedStrings' literals, Data.String's; improvement waits for it
     too *)
  val stringClass : string option ref = ref NONE

  (* IsString at a list (M22c, the lead's ruling on the roadmap's open
     point, X2): its elements are Char, as base's later `instance (a ~
     Char) => IsString [a]` makes them; the library's instance stays base
     4.3's, at [Char]. The element's type of such a predicate *)
  fun listElement (p : T.pred) =
    case (!stringClass, #tys p) of
      (SOME k, [t]) =>
        if #cls p <> k then NONE
        else
          (case T.repr t of
             T.TAp (l, a) => (case T.repr l of T.TCon c => if c = T.listCon then SOME a else NONE | _ => NONE)
           | _ => NONE)
    | _ => NONE
  val listRule = "`IsString` at a list, whose elements are `Char` (rhc's rule, as base's `instance (a ~ Char) => IsString [a]`)"

  (* a class's dependencies, each the places of the parameters that
     determine and of those they determine *)
  fun fundepsOf cls =
    case C.findClass (#classes (!genv), cls) of
      SOME {fundeps, ...} => fundeps
    | NONE => []

  fun at (tys : T.ty list, is : int list) = List.map (fn i => List.nth (tys, i)) is

  (* a predicate and its superclasses' assertions, through, each once *)
  fun withSupers (p : T.pred) : T.pred list =
    let
      fun go (p, seen) =
        if List.exists (fn q => samePred (q, p)) seen then seen
        else List.foldl (fn ((q, _), seen) => go (q, seen)) (seen @ [p]) (superPreds p)
    in
      go (p, [])
    end

  (* `closeOver (varsOf, same) (have, ps)`: `have` and every variable the
     dependencies of `ps` determine from it, through: a dependency's
     determined arguments' variables, where its determining arguments' are
     all had (Jones 2000, 6.3) *)
  fun closeOver (varsOf, same) (have, ps : T.pred list) =
    let
      fun had v vs = List.exists (fn w => same (v, w)) vs
      fun add (vs, acc) = List.foldl (fn (v, acc) => if had v acc then acc else acc @ [v]) acc vs
      fun vars ts = List.concat (List.map varsOf ts)
      val more =
        List.foldl (fn (p : T.pred, acc) =>
                      List.foldl (fn ((xs, ys), acc) =>
                                    if List.all (fn v => had v acc) (vars (at (#tys p, xs))) then add (vars (at (#tys p, ys)), acc)
                                    else acc)
                        acc (fundepsOf (#cls p)))
          have ps
    in
      if length more = length have then have else closeOver (varsOf, same) (more, ps)
    end

  (* the `TGen`s of a type, in order *)
  fun genIndices t =
    case T.repr t of
      T.TGen i => [i]
    | T.TAp (a, b) => genIndices a @ genIndices b
    | _ => []

  (* Improvement (Jones 2000, 6.2): each wanted predicate's determined
     arguments unified with what determines them: an instance in scope
     whose head's determining arguments match its own, one way, the rest
     of its variables new; a given or a superclass's assertion of one; or
     another wanted predicate or a superclass's assertion of one, whose
     determining arguments are its own. It solves variables and makes no
     evidence. Whether it solved a variable of the predicates; a mismatch
     is said as the unification's *)
  fun improve (ws : wanted list) : bool =
    let
      val changed = ref false
      (* `xs` equated with `ys`: a change where a variable of `was` stands
         for something other than one of `fresh`, the instance's own new
         ones, after it *)
      fun equate (w : wanted, why, was, fresh) (xs, ys) =
        let
          fun isFresh t = case T.repr t of T.TMeta r => List.exists (fn f => f = r) fresh | _ => false
        in
          (ListPair.app (fn (a, b) => if eqTy (a, b) then () else unifyAt (#span w, why) (a, b)) (xs, ys)
           handle Fail e => once e);
          if List.exists (fn r => case !r of T.Link t => not (isFresh t) | T.Free _ => false) was then changed := true else ()
        end
      fun named cls = "`" ^ T.nameOfKey cls ^ "`"
      fun byInstances (w : wanted, p : T.pred) =
        List.app
          (fn (xs, ys) =>
             List.app
               (fn (i : C.instance) =>
                  let val slots = Array.array (#vars i, NONE)
                  in
                    if inScope (#home w, i) andalso
                       ListPair.allEq (fn (h, t) => matchHead (slots, h, t)) (at (#head i, xs), at (#tys p, xs))
                    then
                      let
                        val args = List.tabulate (#vars i, fn k => case Array.sub (slots, k) of SOME t => t | NONE => newMeta ())
                        val fresh = List.concat (List.tabulate (#vars i, fn k => case Array.sub (slots, k) of
                                                                                SOME _ => []
                                                                              | NONE => T.metas (List.nth (args, k))))
                        (* an argument the instance leaves a new variable says nothing *)
                        val (mine, theirs) =
                          ListPair.unzip (List.filter (fn (_, t) => case T.repr t of
                                                                      T.TMeta r => not (List.exists (fn f => f = r) fresh)
                                                                    | _ => true)
                                            (ListPair.zip (at (#tys p, ys), List.map (fn t => T.substGen (args, t)) (at (#head i, ys)))))
                      in
                        equate (w, "the functional dependency of " ^ named (#cls p) ^ " with its instance `" ^
                                   T.showPred {cls = #cls i, tys = #head i} ^ "`", List.concat (List.map T.metas (#tys p)), fresh)
                          (mine, theirs)
                      end
                    else ()
                  end)
               (C.ofClass (#classes (!genv), #cls p)))
          (fundepsOf (#cls p))
      fun byPred (w : wanted, p : T.pred) (q : T.pred, whose) =
        if #cls q <> #cls p then ()
        else
          List.app (fn (xs, ys) =>
                      if eqTys (at (#tys p, xs), at (#tys q, xs)) then
                        equate (w, "the functional dependency of " ^ named (#cls p) ^ " with " ^ whose ^ " `" ^
                                   T.showPred (T.mapPred T.zonk q) ^ "`", List.concat (List.map T.metas (#tys p @ #tys q)), [])
                          (at (#tys p, ys), at (#tys q, ys))
                      else ())
            (fundepsOf (#cls p))
      (* IsString at a list, its elements Char (M22c) *)
      fun stringList (w : wanted, p : T.pred) =
        case listElement p of
          SOME a => equate (w, listRule, T.metas a, []) ([a], [preludeTy "Char"])
        | NONE => ()
      fun zonked p = T.mapPred T.zonk p
      val all = List.concat (List.map (fn w => List.map (fn p => (w, p)) (withSupers (zonked (#pred w)))) ws)
      val given = List.concat (List.map (withSupers o #1) (!givens))
      fun pairs [] = ()
        | pairs ((w, p) :: rest) = (List.app (fn (_, q) => byPred (w, zonked p) (zonked q, "the predicate")) rest; pairs rest)
    in
      List.app (fn (w, p) => byInstances (w, zonked p)) all;
      List.app (fn (w, p) => stringList (w, zonked p)) all;
      List.app (fn (w, p) => List.app (fn g => byPred (w, zonked p) (g, "the context's")) given) all;
      pairs all;
      !changed
    end

  (* Improvement from a given is refused (D34's A+): a context whose
     assertion, with an instance or with another of the context, would
     determine a type of the signature through a functional dependency, an
     equality evidence of System F cannot carry (Karachalias and
     Schrijvers 2017), as GHC refuses it *)
  fun givenImprovement (span, gs : T.pred list) =
    if not (!dependent) then ()
    else
      let
        val all = List.concat (List.map withSupers gs)
        fun refuse (g, other) =
          raise Fail (span, "the context's `" ^ T.showPred g ^ "` and " ^ other ^ " would determine a type of the signature " ^
                            "through the functional dependency of `" ^ T.nameOfKey (#cls g) ^ "`: improvement from a given, " ^
                            "which rhc refuses, as GHC does (D34)")
        fun one (g : T.pred) =
          List.app
            (fn (xs, ys) =>
               (List.app
                  (fn (i : C.instance) =>
                     let val slots = Array.array (#vars i, NONE)
                     in
                       if ListPair.allEq (fn (h, t) => matchHead (slots, h, t)) (at (#head i, xs), at (#tys g, xs)) andalso
                          not (ListPair.allEq (fn (h, t) => matchHead (slots, h, t)) (at (#head i, ys), at (#tys g, ys)))
                       then refuse (g, "the instance `" ^ T.showPred {cls = #cls i, tys = #head i} ^ "`")
                       else ()
                     end)
                  (C.ofClass (#classes (!genv), #cls g));
                List.app (fn g' => if #cls g' = #cls g andalso eqTys (at (#tys g, xs), at (#tys g', xs)) andalso
                                      not (eqTys (at (#tys g, ys), at (#tys g', ys)))
                                   then refuse (g, "`" ^ T.showPred g' ^ "`") else ())
                  all))
            (fundepsOf (#cls g))
      in
        List.app one all
      end

  (* Solving: what can be solved now by instances and givens is; the rest,
     on unification variables, is given back. *)
  fun solveOnce (ws : wanted list) : wanted list =
    let
      fun defer ({cell, span, home, origin, binding, ...} : wanted, p, acc) =
        {pred = p, cell = cell, span = span, home = home, origin = origin, binding = binding} :: acc
      fun one depth (w as {pred, cell, span, home = h, origin, binding} : wanted, acc) =
        let val p = T.mapPred T.zonk pred
        in
          (* IsString at a list has Char elements before any instance is
             looked for, a program's at another list never chosen (M22c) *)
          case listElement p of
            SOME a =>
              if (unifyAt (span, listRule) (a, preludeTy "Char"); true) handle Fail e => (once e; false)
              then solved depth (w, T.mapPred T.zonk p, acc)
              else acc
          | NONE => solved depth (w, p, acc)
        end
      and solved depth (w as {cell, span, home = h, origin, binding, ...} : wanted, p : T.pred, acc) =
          (case fromGivens p of
            SOME d => (cell := Solved d; acc)
          | NONE =>
              if byMatching (h, #cls p) then matched depth (w, p, acc)
              else
              case List.map headOf (#tys p) of
                [T.TCon _] =>
                  ((case byInstance (p, span, h, origin, binding) of
                      SOME (d, subs) => (cell := Solved d; List.foldl (one depth) acc subs)
                    | NONE => acc)
                   handle Fail e => (once e; acc))
              | [T.TRigid _] =>
                  (once (span, noInstance (p, origin, binding) ^
                               (if List.exists hasExSkolem (#tys p) then
                                  ": a type an existential constructor hides, of which nothing is known but the constructor's " ^
                                  "context, which does not give it (ExistentialQuantification)"
                                else ", and the context in scope does not give it: a signature's context must say it"));
                   acc)
              | _ => defer (w, p, acc))
      (* A+: a predicate a given could be once its variables are known, or
         that no instance matches yet, deferred; one of no variable that
         no instance holds refused *)
      and matched depth (w as {cell, span, home = h, origin, binding, ...} : wanted, p : T.pred, acc) =
        let
          fun couldBeGiven (g, _) =
            let
              fun walk q = (#cls q = #cls p andalso unifies isMeta (#tys q, #tys p)) orelse List.exists (walk o #1) (superPreds q)
            in
              walk g
            end
          val metas = hasMetas p
        in
          if metas andalso List.exists couldBeGiven (!givens) then defer (w, p, acc)
          else
            case findMatching (h, p) of
              Found (i, args0) =>
                if depth >= 200 then
                  (once (span, "the instances' contexts do not end: solving `" ^ T.showPred p ^ "` meets a chain of 200 " ^
                               "instances (UndecidableInstances' bound)");
                   acc)
                else
                  let
                    (* a variable of the instance's context that its head has not
                       (M23), which the context's dependencies determine: a new
                       one *)
                    val inHead = List.concat (List.map genIndices (#head i))
                    val args = ListPair.map (fn (k, t) => if List.exists (fn j => j = k) inHead then t else newMeta ())
                                 (List.tabulate (#vars i, fn k => k), args0)
                    val subs = List.map (fn q => {pred = T.mapPred (fn t => T.substGen (args, t)) q, cell = ref Pending,
                                                  span = span, home = h, origin = origin, binding = binding}) (#ctx i)
                  in
                    cell := Solved (IInst (#id i, args, List.map #cell subs));
                    List.foldl (one (depth + 1)) acc subs
                  end
            | NotYet =>
                if metas then defer (w, p, acc)
                else if hasRigids p andalso not (List.exists (fn i => isSome (matches (i, #tys p))) (C.ofClass (#classes (!genv), #cls p)))
                then (once (span, noInstance (p, origin, binding) ^ ", and the context in scope does not give it: a signature's " ^
                                  "context must say it");
                      acc)
                else (once (span, "the instance of `" ^ T.showPred p ^ "`" ^
                                  (if origin = "" then "" else ", which " ^ origin ^ " needs" ^
                                                               (if binding = "" then "" else " in `" ^ binding ^ "`")) ^
                                  ", depends on what its type variables stand for: another instance would match where they " ^
                                  "stand for other types (an incoherent choice, refused)");
                      acc)
            | NoneFound =>
                if metas then defer (w, p, acc)
                else (once (span, noInstance (p, origin, binding) ^
                                  (case List.map T.spine (#tys p) of [(T.TCon tc, _)] => outOfScope (h, #cls p, tc) | _ => ""));
                      acc)
            | Several is =>
                if metas then defer (w, p, acc)
                else (once (span, "the instances " ^
                                  String.concatWith " and " (List.map (fn i => "`" ^ T.showPred {cls = #cls i, tys = #head i} ^ "`") is) ^
                                  " overlap at `" ^ T.showPred p ^ "`" ^
                                  (if origin = "" then "" else ", which " ^ origin ^ " needs" ^
                                                               (if binding = "" then "" else " in `" ^ binding ^ "`")) ^
                                  ", and neither is more specific with a pragma that lets it stand for the other " ^
                                  "(OVERLAPPING, OVERLAPPABLE, OVERLAPS)");
                      acc)
        end
    in
      List.rev (List.foldl (one 0) [] ws)
    end

  (* Solving and improving, again until improvement solves nothing more
     (M23), at most 200 times; without a class with dependencies or the
     library's IsString in the program, solving once *)
  fun solve (ws : wanted list) : wanted list =
    let
      fun go (ws, n) =
        let val ws' = solveOnce ws
        in
          if not (!dependent orelse isSome (!stringClass)) orelse null ws' orelse n >= 200 then ws'
          else if improve ws' then go (ws', n + 1) else ws'
        end
    in
      go (ws, 0)
    end

  (* ---- defaulting (4.3.4, R22) ---- *)

  val standard : (string -> bool) ref = ref (fn _ => false)
  fun isStandard cls = !standard cls

  (* whether a class is the library's IsString (M22c) *)
  fun isLibraryString key = isStandard key andalso String.isSuffix ":Data.String\tIsString" key

  fun isNumeric cls =
    let val num = preludeClass "Num"
    in cls = num orelse List.exists (fn s => s = num) (C.superclasses (#classes (!genv), cls)) end

  (* whether every predicate holds at t, by instances alone, those in
     scope in the module `h` *)
  fun holdsAt (h, preds : T.pred list, t) =
    let
      fun holds depth p =
        depth < 200 andalso
        (case instanceOf (h, p) of
           SOME ({ctx, ...}, args) => List.all (fn q => holds (depth + 1) (T.mapPred (fn t => T.substGen (args, t)) q)) ctx
         | NONE => false)
    in
      List.all (fn {cls, ...} => holds 0 {cls = cls, tys = [t]}) preds
    end

  (* whether a module is under OverloadedStrings (M22c) *)
  fun stringsIn m = HsLanguage.has (languageOf m, HsLanguage.OverloadedStrings)

  (* the default list for a module: under OverloadedStrings with no
     `default` of its own, String after 4.3.4's two (GHC's rule,
     `overloaded_strings.rst`) *)
  fun defaultsFor m =
    case M.find (!defaultsOf, m) of
      SOME (ts, _) => ts
    | NONE => [preludeTy "Integer", preludeTy "Double"] @ (if stringsIn m then [T.list (preludeTy "Char")] else [])

  fun sameDefaults (a, b) = ListPair.allEq eqTy (defaultsFor a, defaultsFor b)

  (* `default (r, ws)` defaults the variable r, whose wanted predicates
     are ws; true where it did *)
  fun default (r, ws : wanted list) : bool =
    let
      val preds = List.map #pred ws
      val simple = List.all (fn {tys, ...} => case List.map T.repr tys of [T.TMeta r'] => r = r' | _ => false) preds
      val classes = List.map #cls preds
      val homes = List.foldl (fn ({home = h, ...} : wanted, acc) => if List.exists (fn x => x = h) acc then acc else acc @ [h]) [] ws
      val span = #span (hd ws)
      val m =
        case !cycle of
          PerGroup => hd (!unitModules)
        | PerModule => hd homes
      val agree =
        case !cycle of
          PerModule => List.all (fn h => sameDefaults (h, hd homes)) homes
        | PerGroup => List.all (fn h => sameDefaults (h, hd (!unitModules))) (!unitModules)
      (* under OverloadedStrings, IsString with the numeric classes (GHC's
         rule, M22c) *)
      fun numeric c = isNumeric c orelse (stringsIn m andalso isLibraryString c)
    in
      if not simple orelse not (List.exists numeric classes) orelse not (List.all isStandard classes) then false
      else if not agree then
        (err (span, "the type variable of `" ^ showPreds preds ^ "` arose in " ^
                    (case !cycle of PerModule => "modules" | PerGroup => "a cycle of modules") ^
                    " whose default declarations differ (" ^
                    String.concatWith ", " (List.map Mo.moduleName (case !cycle of PerModule => homes | PerGroup => !unitModules)) ^
                    "), so it has no one default (D30)" ^
                    (case !cycle of PerGroup => ": under --cycle-default=scc a cycle has one default" | PerModule => ""));
         true)
      else
        case List.find (fn t => holdsAt (m, preds, t)) (defaultsFor m) of
          NONE => false
        | SOME t =>
            let
              val var = "t" ^ Int.toString (T.metaId (ref (!r)))
              val name = "t" ^ Int.toString (T.metaId r)
              val candidates = defaultsFor m
            in
              r := T.Link t;
              List.app (fn w as {cell, pred, span, home = h, origin, binding} =>
                          if byMatching (h, #cls pred) then ignore (solve [w])
                          else
                          case byInstance ({cls = #cls pred, tys = [t]}, span, h, origin, binding) of
                            SOME (d, subs) => (cell := Solved d; ignore (solve subs))
                          | NONE => ())
                ws;
              record ("default", span, fn () => E.Defaulted {var = name, preds = List.map (fn cls => {cls = cls, tys = [t]})
                                                                                   (List.foldl (fn (c, acc) => if List.exists (fn x => x = c) acc then acc else acc @ [c]) [] classes),
                                                             candidates = candidates, module_ = m, choice = t});
              true
            end
    end

  (* group wanted predicates by the variable at their head *)
  fun byHead (ws : wanted list) : (T.meta ref * wanted list) list =
    List.foldl
      (fn (w, acc) =>
         case List.map (T.repr o headOf) (#tys (#pred w)) of
           [T.TMeta r] =>
             (case List.partition (fn (r', _) => r' = r) acc of
                ([(_, l)], rest) => rest @ [(r, l @ [w])]
              | _ => acc @ [(r, [w])])
         | _ => acc)
      [] ws

  (* defaulting what must be: the ambiguous, and at the end of a module *)
  fun defaultAll (ws : wanted list, why) : unit = defaultWith (ws, why, NONE, fn _ => "")

  (* the same, a refusal's message followed by what `after` says of its
     predicates (Rule 2's hint, M27) *)
  and defaultHinted (ws : wanted list, why, after : wanted list -> string) : unit = defaultWith (ws, why, NONE, after)

  (* `defaultWith (ws, why, message, after)`: as defaultAll, with `message`
     for what no default resolves, where it is given, and `after` of the
     predicates after a refusal's message *)
  and defaultWith (ws : wanted list, why, message : (wanted list -> string) option, after : wanted list -> string) : unit =
    let
      (* a predicate of another form than one type a variable heads (of a
         class of several parameters, or deferred at a constructor, the
         roadmap's M22) is not defaulted, nor is a variable it has: left
         over, it is ambiguous *)
      fun simpleForm ({pred, ...} : wanted) = case List.map (T.repr o headOf) (#tys pred) of [T.TMeta _] => true | _ => false
      val others = List.filter (not o simpleForm) ws
      val blocked = List.concat (List.map (fn {pred, ...} => T.predMetas pred) others)
      val () =
        if null (!errors) then
          List.app (fn (w as {pred, span, origin, binding, ...}) =>
                      once (span, "the predicate `" ^ showPreds [pred] ^ "`" ^
                                  (if origin = "" then "" else ", which " ^ origin ^ " needs" ^
                                                               (if binding = "" then "" else " in `" ^ binding ^ "`")) ^
                                  ", is ambiguous" ^ why ^ ": no instance holds it yet, and its type variables are not " ^
                                  "the binding's, so nothing will" ^ after [w]))
            others
        else ()
    in
    List.app
      (fn (r, group) =>
         if not (List.exists (fn r' => r' = r) blocked) andalso default (r, group) then ()
         else if not (null (!errors)) then ()     (* an ambiguity is most often another error's *)
         else
           err (#span (hd group),
                (case message of SOME f => f group | NONE =>
                (case List.foldl (fn ({origin, ...} : wanted, acc) => if origin = "" orelse List.exists (fn o' => o' = origin) acc then acc
                                                                       else acc @ [origin]) [] (List.rev group) of
                   [] => ""
                 | os => "the type of " ^ String.concatWith " and " os ^ " here is ambiguous: ") ^
                "the type variable of `" ^ showPreds (List.map #pred group) ^ "`, of the classes " ^
                String.concatWith " and " (List.foldl (fn ({pred, ...} : wanted, acc) =>
                                                         let val c = "`" ^ T.nameOfKey (#cls pred) ^ "`"
                                                         in if List.exists (fn x => x = c) acc then acc else acc @ [c] end) [] group) ^
                ", is ambiguous" ^ why ^
                (case #binding (hd group) of "" => "" | b => " (in `" ^ b ^ "`)") ^
                ", and no default resolves it (4.3.4: a numeric class among its classes, all of them standard, and a type of " ^
                "the default list an instance of each)") ^ after group))
      (byHead ws)
    end

  (* ---- dictionaries made final ---- *)

  fun finalDict (d : idict) : E.dict =
    case d of
      IParam p => E.DParam p
    | IInst (inst, tys, cells) => E.DInst {inst = inst, tys = List.map T.zonk tys, args = List.map finalCell cells}
    | ISuper (d, c, s) => E.DSuper {dict = finalDict d, cls = c, super = s}
  and finalCell (ref (Solved d)) = finalDict d
    | finalCell (ref Pending) = E.DParam "?"

  (* ---- the environment of names ---- *)

  datatype vbind =
      Mono of T.ty                          (* a binder not generalised *)
    | Poly of T.scheme                      (* a binder generalised *)
    | Rec of T.ty * (HsSource.span * T.ty list ref * cell list ref) list ref
                                            (* a binder of the group being inferred: its uses, made final with it *)

  val locals : vbind M.map ref = ref M.empty
  val unitValues : vbind M.map ref = ref M.empty

  (* M27: the let-bound binders of the modules under MonoLocalBinds, by
     key, each with its module where its type is not closed (GHC's
     NonClosedLet, not type-closed) and "" where it is (`groupsOf`) *)
  val openLets : string M.map ref = ref M.empty

  fun localName k =
    let
      fun go i =
        if i < 0 then k
        else if Char.isDigit (String.sub (k, i)) then go (i - 1)
        else if String.sub (k, i) = #"#" andalso i > 0 andalso i < size k - 1 then String.substring (k, 0, i)
        else k
    in
      go (size k - 1)
    end

  val () =
    relevant :=
      (fn () =>
         let
           val monos = List.mapPartial (fn (k, Mono t) => SOME (localName k, T.zonk t) | _ => NONE) (M.toList (!locals))
           val shown = List.take (monos, Int.min (4, length monos))
         in
           if null shown then ""
           else " (in scope: " ^ String.concatWith ", " (ListPair.map (fn ((n, _), t) => "`" ^ n ^ "`, of type `" ^ T.show t ^ "`")
                                                            (shown, readable (List.map #2 shown))) ^ ")"
         end)

  fun nameKey (A.Name (_, {qual, name})) =
    if qual = "" then name else Mo.key {space = Mo.Value, home = qual, name = name}

  fun nameSpan (A.Name ({span, ...}, _)) = span
  (* a name as the source wrote it: a local's without the renamer's `#n`,
     a field's without its type (HsModules.label) *)
  fun nameText (A.Name (_, {name, ...})) =
    let
      fun go i =
        if i < 0 then name
        else if Char.isDigit (String.sub (name, i)) then go (i - 1)
        else if String.sub (name, i) = #"#" andalso i > 0 andalso i < size name - 1 then String.substring (name, 0, i)
        else Mo.label name
    in
      go (size name - 1)
    end

  (* the type of a use of a variable or a constructor, its evidence recorded *)
  fun useSchemeAt (span, scheme : T.scheme, origin, args : T.ty option list) =
    let
      val (tys, preds, t) = T.instantiate (scheme, !level, !home)
      (* M24: a type argument, the type of the variable it names *)
      val () = ListPair.app (fn (SOME a, v) => T.unify watch (v, a) | (NONE, _) => ()) (args, tys)
      val cells = List.map (fn p => let val c = ref Pending
                                    in wanted := {pred = p, cell = c, span = span, home = !home, origin = origin,
                                                  binding = !curBinding} :: !wanted; c end) preds
    in
      record ("use", span, fn () => E.Use {tys = List.map T.zonk tys, dicts = List.map finalCell cells});
      t
    end
  fun useScheme (span, scheme, origin) = useSchemeAt (span, scheme, origin, [])

  fun lookupValue (n as A.Name ({span, ...}, {qual, name})) : T.ty =
    let
      val k = nameKey n
      val origin = "`" ^ nameText n ^ "`" ^ (if !argOf = "" then "" else ", " ^ !argOf ^ ",")
    in
      case (if qual = "" then M.find (!locals, k) else NONE) of
        SOME b => bindUse (span, b, origin)
      | NONE =>
          case M.find (!unitValues, k) of
            SOME b => bindUse (span, b, origin)
          | NONE =>
              case M.find (#values (!genv), k) of
                SOME s => useScheme (span, s, origin)
              | NONE =>
                  case (if qual = "" then builtinCon name else NONE) of
                    SOME s => useScheme (span, s, origin)
                  | NONE => newMeta ()     (* not in scope: the renamer said so *)
    end
  and bindUse (span, b, origin) =
    case b of
      Mono t => (record ("use", span, fn () => E.Use {tys = [], dicts = []}); t)
    | Poly s => useScheme (span, s, origin)
    | Rec (t, uses) =>
        let val tys = ref [] and cells = ref []
        in
          uses := (span, tys, cells) :: !uses;
          record ("use", span, fn () => E.Use {tys = List.map T.zonk (!tys), dicts = List.map finalCell (!cells)});
          t
        end

  fun conInfo (n as A.Name (_, {qual, name})) : coninfo option =
    let val k = nameKey n
    in
      case M.find (#cons (!genv), k) of
        SOME c => SOME c
      | NONE => if qual = "" then builtinConInfo name else NONE
    end

  (* ---- types written in the program ---- *)

  fun classKindOf key =
    case C.findClass (#classes (!genv), key) of
      SOME {kinds, ...} => SOME kinds
    | NONE => NONE

  (* A signature's type and context as a scheme; with its variables'
     names and kinds, and whether its `forall` binds them over its binding
     or expression (ScopedTypeVariables). Its variables are numbered in
     order of appearance, its type's then its context's, in a module of
     Haskell 98; in a module `ordered`, as GHC orders them (M24): a
     `forall`'s in its order, else left to right over the context and then
     the type. A name in scope stands for its type, not a variable of the
     scheme, unless its `forall` binds it again. *)
  fun signatureOf (ctx0, t0) : {scheme : T.scheme, names : string list, kinds : T.kind list, scoped : bool} =
    let
      val sigSpan = case t0 of A.T ({span, ...}, _) => span
      val (binders, ctx, t) =
        case (ctx0, t0) of
          (NONE, A.T (_, A.TForall (bs, c, t'))) => (SOME (List.map (fn A.Name (_, {name, ...}) => name) bs), c, t')
        | _ => (NONE, ctx0, t0)
      (* RankNTypes (M26): `forall a. C a => forall b. D b => t` is one
         scheme, its variables and contexts in order, as GHC instantiates
         and skolemises such a type whole *)
      fun merge (binders, ctxs, t as A.T (_, x)) =
        case x of
          A.TForall (bs, c, t') =>
            merge (case (binders, bs) of
                     (_, []) => binders
                   | (SOME b0, _) => SOME (b0 @ List.map (fn A.Name (_, {name, ...}) => name) bs)
                   | (NONE, _) => NONE,
                   ctxs @ (case c of SOME c => [c] | NONE => []), t')
        | A.TParen (t' as A.T (_, A.TForall _)) => merge (binders, ctxs, t')
        | _ => (binders, ctxs, t)
      val (binders, ctxs, t) =
        if feature (!home, HsLanguage.RankNTypes) then merge (binders, case ctx of SOME c => [c] | NONE => [], t)
        else (binders, case ctx of SOME c => [c] | NONE => [], t)
      val ctx = case ctxs of [] => NONE | c :: _ => SOME c
      fun mem (n, ns) = List.exists (fn m => m = n) ns
      fun bound n = case binders of SOME bs => mem (n, bs) | NONE => false
      fun outer n = if bound n then NONE else scopeFind n
      val names = K.tyVars t
      val ctxNames = List.foldl (fn (c, acc) => acc @ List.filter (fn n => not (mem (n, acc))) (K.tyVars c)) [] ctxs
      val written =
        if ordered (!home) then ctxNames @ List.filter (fn n => not (mem (n, ctxNames))) names
        else names @ List.filter (fn n => not (mem (n, names))) ctxNames
      val all =
        case binders of
          SOME bs => bs
        | NONE => List.filter (fn n => not (isSome (outer n))) written
      (* ExplicitForAll: a `forall` binds every variable the signature
         names but those in scope *)
      val () =
        case (binders, List.find (fn n => not (bound n) andalso not (isSome (outer n))) written) of
          (SOME _, SOME v) =>
            raise Fail (sigSpan, "the type variable `" ^ v ^ "` is not in scope: a signature with `forall` binds every " ^
                                 "variable it names but those in scope (ExplicitForAll)")
        | _ => ()
      val indexed = ListPair.zip (all, List.tabulate (length all, fn i => i))
      fun indexOf n = Option.map #2 (List.find (fn (m, _) => m = n) indexed)
      fun var n =
        case indexOf n of
          SOME i => T.TGen i
        | NONE => (case outer n of SOME (ty, _) => ty | NONE => T.TGen 0)
      val vars = ref (scopeKinds bound)
      val kenv = {env = #tycons (!genv), classKind = classKindOf, vars = vars}
      val () = List.app (fn c => K.checkContext kenv (SOME c)) ctxs
      val () = K.checkType kenv (t, T.KStar)
      val () = M.foldli (fn (_, k, ()) => ignore (T.defaultKind k)) () (!vars)
      val preds = List.concat (List.map (fn c => K.contextPreds (#tycons (!genv), var) (SOME c)) ctxs)
      (* 4.3.4: a context's variable that the type does not have is
         ambiguous, unless the context's dependencies, or its superclasses',
         determine it from the type's (M23; Jones 2000, 6.3), or
         AllowAmbiguousTypes lifts the rule (M24) *)
      val determined =
        if !dependent then
          List.map (fn i => List.nth (all, i))
            (closeOver (genIndices, op =) (List.mapPartial indexOf names, List.concat (List.map withSupers preds)))
        else names
      val () =
        if feature (!home, HsLanguage.AllowAmbiguousTypes) then ()
        else
          case List.filter (fn n => isSome (indexOf n) andalso not (List.exists (fn m => m = n) determined)) ctxNames of
            [] => ()
          | v :: _ =>
              raise Fail (case ctx of SOME (A.T ({span, ...}, _)) => span | NONE => HsSource.noSpan,
                          hinted (!home,
                                  "the signature's context names `" ^ v ^ "`, which its type does not" ^
                                  (if !dependent then ", nor do the context's functional dependencies determine it from the type's"
                                   else "") ^ ": an ambiguous type (4.3.4)",
                                  HsLanguage.One "AllowAmbiguousTypes"))
    in
      {scheme = {vars = length all, ctx = preds, ty = K.convert (#tycons (!genv), var) t}, names = all,
       kinds = List.map (fn n => case M.find (!vars, n) of SOME k => T.defaultKind k | NONE => T.KStar) all,
       scoped = isSome binders andalso feature (!home, HsLanguage.ScopedTypeVariables)}
    end

  fun schemeOf (ctx, t) : T.scheme * string list = let val {scheme, names, ...} = signatureOf (ctx, t) in (scheme, names) end

  (* rigid variables for a scheme's, at the current level *)
  fun skolemise (names : string list) =
    List.map (fn n =>
                let
                  val () = counter := !counter + 1
                  val r = {id = !counter, name = n ^ "_" ^ Int.toString (!counter)}
                in
                  rigidLevels := M.insert (!rigidLevels, Int.toString (#id r), !level);
                  T.TRigid r
                end)
      names

  fun rigidName t = case T.repr t of T.TRigid {name, ...} => name | t' => T.show t'

  (* ---- patterns ---- *)

  fun litPred (span, kind, ty, classes) =
    let
      val origin =
        (case kind of
           "lit" => "a literal" | "neg" => "a negation" | "enum" => "an enumeration" | "do" => "a `do`"
         | "patlit" => "a literal pattern" | "npk" => "an n+k pattern" | k => k) ^
        (if !argOf = "" then "" else ", " ^ !argOf ^ ",")
      val cells = List.map (fn c => let val cell = ref Pending in wanted := {pred = {cls = c, tys = [ty]}, cell = cell, span = span,
                                                                             home = !home, origin = origin,
                                                                             binding = !curBinding} :: !wanted;
                                                                   (c, cell) end) classes
    in
      record (kind, span, fn () => E.Overloaded {ty = T.zonk ty, dicts = List.map (fn (c, cell) => (c, finalCell cell)) cells})
    end

  (* whether the string literal at `span` is OverloadedStrings' (M22c),
     `fromString "..."`: of a type of IsString's, IsString of Data.String,
     which the module's implicit `import Data.String ()` brings, as a
     numeric literal's is of Num's; a derived instance's literals are
     String's, as GHC's are *)
  fun overloadedStrings (span : HsSource.span) =
    HsLanguage.has (languageOf (!home), HsLanguage.OverloadedStrings) andalso not (String.isPrefix "derived " (#file span))
    andalso isSome (prelude ("t", "IsString"))    (* where the library has it: not 98's, whose lack the graph says *)

  fun litType (A.Lit ({span, ...}, l)) =
    case l of
      A.LInt _ => let val t = newMeta () in litPred (span, "lit", t, [preludeClass "Num"]); t end
    | A.LFloat _ => let val t = newMeta () in litPred (span, "lit", t, [preludeClass "Fractional"]); t end
    | A.LChar _ => preludeTy "Char"
    | A.LString _ =>
        if overloadedStrings span then let val t = newMeta () in litPred (span, "lit", t, [preludeClass "IsString"]); t end
        else T.list (preludeTy "Char")

  (* RankNTypes (the haskell2010 roadmap's M26): a variable given a
     polytype, as a parameter or a field, polymorphic where it is used, as a
     `let`'s is; its binder's type the polytype *)
  fun schemeOfForall t : T.scheme =
    case T.repr t of
      T.TForall (vs, ps, b) =>
        let
          val s = ListPair.map (fn (({id, ...}, _), i) => (id, T.TGen i)) (vs, List.tabulate (length vs, fn i => i))
        in
          {vars = length vs, ctx = List.map (T.mapPred (fn t => T.substRigid (s, t))) ps, ty = T.substRigid (s, b)}
        end
    | t' => {vars = 0, ctx = [], ty = t'}

  (* an expression's type that is a polytype at its top, as an application
     makes one (`f x` where `f :: T -> forall a. ...`): instantiated, the
     instance recorded at the expression with the polytype, for the
     desugarer and HsLint, a record each for each `forall` in turn *)
  fun instantiatedAs (kind, span, t) =
    case T.repr (T.zonk t) of
      pt as T.TForall _ =>
        let
          val (tys, preds, rho) = T.instantiate (schemeOfForall pt, !level, !home)
          val cells = List.map (fn p => let val c = ref Pending
                                        in wanted := {pred = p, cell = c, span = span, home = !home, origin = "an application",
                                                      binding = !curBinding} :: !wanted; c end) preds
        in
          record (kind, span, fn () => E.Use {tys = List.map T.zonk tys, dicts = List.map finalCell cells});
          record (kind, span, fn () => E.Mono (T.zonk pt));
          instantiatedAs (kind, span, rho)
        end
    | _ => t

  fun instantiated (span, t) = instantiatedAs ("inst", span, t)

  (* the type of a view pattern's expression (ViewPatterns): `exp`'s, set
     below, the variables the patterns before it bind in scope *)
  val viewType : (A.exp -> T.ty) ref = ref (fn _ => raise General.Fail "HsInfer: no checker of a view's expression")

  (* whether a pattern has a view pattern in it (ViewPatterns) *)
  fun hasView (A.P (_, x)) =
    case x of
      A.PView _ => true
    | A.PCon (_, ps) => List.exists hasView ps
    | A.PRec (_, fs) => List.exists (fn (_, q) => hasView q) fs
    | A.PTuple ps => List.exists hasView ps
    | A.PList ps => List.exists hasView ps
    | A.PParen q => hasView q
    | A.PAs (_, q) => hasView q
    | A.PLazy q => hasView q
    | A.PBang q => hasView q
    | A.PSig (q, _) => hasView q
    | A.PSeq items => List.exists (fn A.PA q => hasView q | _ => false) items
    | A.PJux ps => List.exists hasView ps
    | A.POr ps => List.exists hasView ps
    | _ => false

  (* `pat bind p` is the type of p; `bind (name, ty)` binds a variable *)
  fun pat (bind : A.name * T.ty -> unit) (p as A.P ({span, ...}, x)) : T.ty =
    (curSpan := span;
     case x of
       A.PVar v => let val t = newMeta () in bind (v, t); t end
     | A.PWild => newMeta ()
     | A.PLit (l as A.Lit ({span = ls, ...}, lit)) =>
         (case lit of
            A.LInt _ => let val t = newMeta () in litPred (ls, "patlit", t, [preludeClass "Eq", preludeClass "Num"]); t end
          | A.LFloat _ => let val t = newMeta () in litPred (ls, "patlit", t, [preludeClass "Eq", preludeClass "Fractional"]); t end
          | A.LString _ =>
              if overloadedStrings ls then
                (* compared by `==` as a number is, unless at String
                   (GHC's, `overloaded_strings.rst`) *)
                let val t = newMeta () in litPred (ls, "patlit", t, [preludeClass "Eq", preludeClass "IsString"]); t end
              else litType l
          | _ => litType l)
     | A.PNegLit (A.Lit (_, lit)) =>
         let val t = newMeta ()
         in
           litPred (span, "patlit", t, [preludeClass "Eq", case lit of A.LFloat _ => preludeClass "Fractional" | _ => preludeClass "Num"]);
           t
         end
     | A.PCon (c, ps) => conPat (bind, span, c, ps)
     | A.PRec (c, fs) =>
         (* M25: `K {}` of an existential constructor, its hidden types
            rigid as in `K _ ... _` *)
         (case (existentialOf c, fs) of
            (SOME (s, nparams), []) => exConPat (bind, span, c, NONE, s, nparams)
          | _ =>
         let
           val ct = lookupValue c
           val (args, res) = arrows ct
           val info = conInfo c
           (* 3.17.1: a record pattern names each field once *)
           val () = List.app (fn f => err (nameSpan f, "the pattern of `" ^ nameText c ^ "` names the field `" ^ nameText f ^
                                                       "` twice (3.17.1)"))
                      (twice nameKey (List.map #1 fs))
         in
           List.app
             (fn (f, fp) =>
                let
                  val k = nameKey f
                  val at = case Option.map (fn i => #fields i) info of
                             SOME fields => (case List.find (fn (fk, _) => fk = k) (ListPair.zip (fields, List.tabulate (length fields, fn i => i))) of
                                               SOME (_, i) => SOME (List.nth (args, i))
                                             | NONE => NONE)
                           | NONE => NONE
                in
                  case at of
                    SOME a => if T.isForall a then polyPat (bind, fp, a)     (* a polymorphic field (M26) *)
                              else unifyAt (span, "a field of the pattern") (a, pat bind fp)
                  | NONE =>
                      let val _ = pat bind fp
                      in
                        case info of
                          SOME _ => err (nameSpan f, "the constructor has no field `" ^ nameText f ^ "`")
                        | NONE => ()
                      end
                end)
             fs;
           res
         end)
     | A.PTuple ps => T.tuple (List.map (pat bind) ps)
     | A.PList ps =>
         let val t = newMeta ()
         in List.app (fn q => unifyAt (span, "an element of the list pattern") (t, pat bind q)) ps; T.list t end
     | A.PParen q => pat bind q
     (* `v@q`: where q has a view, v is bound first, for the view's
        expression may name it; elsewhere after q, the order of the
        checker's names that 98 mode's Core holds (M3) *)
     | A.PAs (v, q) =>
         if hasView q then
           let val t = newMeta ()
           in bind (v, t); unifyAt (span, "an as-pattern") (t, pat bind q); t end
         else let val t = pat bind q in bind (v, t); t end
     | A.PLazy q =>
         (* M25: a lazy pattern binds no hidden type, as GHC has it *)
         (if patHasEx q then
            err (span, "a lazy pattern `~p` that takes apart an existential constructor, whose hidden types it cannot " ^
                       "bind, as GHC has it (ExistentialQuantification)")
          else ();
          pat bind q)
     | A.PBang q => pat bind q
     (* ViewPatterns' `(e -> p)`: e of a function type whose result p
        matches, the pattern of its argument's type, recorded for the
        desugarer *)
     | A.PView (e, q) =>
         let
           val te = !viewType e
           val () = curSpan := span
           val t1 = newMeta ()
           val tq = pat bind q
         in
           unifyAt (span, "a view pattern's expression and its pattern (ViewPatterns)") (te, T.fn_ (t1, tq));
           record ("view", span, fn () => E.Overloaded {ty = T.zonk t1, dicts = []});
           t1
         end
     (* OrPatterns' `(p1; ...; pn)`: its alternatives of one type *)
     | A.POr ps =>
         let
           (* M25: an alternative binds no hidden type nor context, as it
              binds no variable, for what follows the or-pattern is made
              once (HsMatch) *)
           val () =
             if List.exists patHasEx ps then
               err (span, "an or-pattern whose alternative takes apart an existential constructor, whose hidden types " ^
                          "and context an alternative cannot bind, as it binds no variable (ExistentialQuantification, " ^
                          "OrPatterns)")
             else ()
           val t = newMeta ()
         in List.app (fn q => unifyAt (span, "an alternative of an or-pattern (OrPatterns)") (t, pat bind q)) ps; t end
     | A.PNPlusK (v, _) =>
         let val t = newMeta ()
         in litPred (span, "npk", t, [preludeClass "Integral"]); bind (v, t); t end
     | A.PSeq [A.PA l, A.PO (A.ConOp c), A.PA r] => conPat (bind, span, c, [l, r])
     | A.PSeq items => (List.app (fn A.PA q => ignore (pat bind q) | _ => ()) items; newMeta ())
     | A.PJux ps => (List.app (fn q => ignore (pat bind q)) ps; newMeta ())
     | A.PPun => raise General.Fail "HsInfer: a field's pun, which the renamer rewrites (HsRename)"
     | A.PRecWild => raise General.Fail "HsInfer: a record's `..`, which the renamer rewrites (HsRename)"
     (* ScopedTypeVariables: a pattern's signature, each name not in scope
        bound here to whatever type it stands for (GHC 8.8 on), in scope
        where the pattern's variables are (M24) *)
     | A.PSig (q, t) =>
         let
           val pt = pat bind q
           val () = List.app (fn n => case scopeFind n of
                                        SOME _ => ()
                                      | NONE => tyScope := (n, (newMeta (), T.newKind ())) :: !tyScope)
                      (K.tyVars t)
           val kenv = {env = #tycons (!genv), classKind = classKindOf, vars = ref (scopeKinds (fn _ => false))}
           val st = (K.checkType kenv (t, T.KStar);
                     K.convert (#tycons (!genv), fn n => case scopeFind n of SOME (ty, _) => ty | NONE => newMeta ()) t)
                    handle HsSource.Error e => (err e; newMeta ())
         in
           unifyAt (span, "a pattern and its signature") (pt, st); pt
         end)

  and conPat (bind, span, c, ps) =
    case existentialOf c of
      SOME (s, nparams) => exConPat (bind, span, c, SOME ps, s, nparams)
    | NONE =>
    let
      val ct = lookupValue c
      val (args, res) = arrows ct
    in
      if length args <> length ps then newMeta ()     (* the renamer said so *)
      else (ListPair.app (fn (a, q) =>
                            if T.isForall a then polyPat (bind, q, a)     (* a polymorphic field (M26) *)
                            else unifyAt (span, "an argument of the constructor `" ^ nameText c ^ "`") (a, pat bind q))
              (args, ps);
            res)
    end

  and polyBind (v, t) =
    (locals := M.insert (!locals, nameKey v, Poly (schemeOfForall t));
     record ("bind", nameSpan v, fn () => E.Mono (T.zonk t)))

  (* a pattern on a polytype: a variable has it, `_` ignores it; any other
     matches an instance of it, made where the pattern stands and recorded
     "patinst" there, as GHC instantiates it *)
  and polyPat (bind, p as A.P ({span, ...}, x), t) =
    case x of
      A.PVar v => if !inPatBinding then bind (v, t) else polyBind (v, t)
    | A.PParen q => polyPat (bind, q, t)
    | A.PWild => ()
    | _ => unifyAt (span, "a pattern on a value of the polytype `" ^ T.show (T.zonk t) ^ "`")
             (instantiatedAs ("patinst", span, t), pat bind p)

  (* M25: an existential constructor's pattern: its universal
     variables fresh, its existential ones rigid (skolems, at the level the
     enclosing scope opened, exScope), its context given in the scope, its
     dictionaries bound by the pattern ("conpat" records them); with
     NONE for its fields, `K {}` *)
  and exConPat (bind, span, c, ps, s : T.scheme, nparams) =
    let
      val univ = List.tabulate (nparams, fn _ => newMeta ())
      val sk = skolemise (List.tabulate (#vars s - nparams, fn i => "x" ^ Int.toString (i + 1)))
      val () = exSkolems := List.mapPartial (fn T.TRigid {id, ...} => SOME id | _ => NONE) sk @ !exSkolems
      val tys = univ @ sk
      val (args, res) = arrows (T.substGen (tys, #ty s))
      val ctx = List.map (T.mapPred (fn t => T.substGen (tys, t))) (#ctx s)
      val dnames = List.map (fn _ => fresh "d") ctx
      val () = givens := ListPair.map (fn (n, p) => (p, IParam n)) (dnames, ctx) @ !givens
      (* the hidden types, as Core's case binds them, in Core's order
         (Core.existentials): as they first occur in the context and then
         the fields, not the `forall`'s, one no field has left out *)
      val inCore =
        List.foldl (fn (t, acc) =>
                      case T.repr t of
                        T.TRigid {id, ...} =>
                          if List.exists (fn T.TRigid {id = j, ...} => j = id | _ => false) sk
                             andalso not (List.exists (fn T.TRigid {id = j, ...} => j = id | _ => false) acc)
                          then acc @ [T.repr t] else acc
                      | _ => acc)
          [] (List.concat (List.map gensOf (List.concat (List.map #tys ctx) @ args)))
      val () = record ("conpat", nameSpan c,
                       fn () => E.Binding {scheme = {vars = List.map rigidName inCore, ctx = List.map (T.mapPred T.zonk) ctx,
                                                     ty = T.zonk res},
                                           params = dnames})
    in
      case ps of
        NONE => res
      | SOME ps =>
          if length args <> length ps then newMeta ()
          else (ListPair.app (fn (a, q) =>
                                if T.isForall a then polyPat (bind, q, a)   (* M26: a polymorphic field *)
                                else unifyAt (span, "an argument of the constructor `" ^ nameText c ^ "`") (a, pat bind q))
                  (args, ps);
                res)
    end

  (* M25: a constructor's scheme and its type's parameters, where it
     binds existential variables (more variables than its type has
     parameters) *)
  and existentialOf c =
      case (conInfo c, M.find (#values (!genv), nameKey c)) of
        (SOME {tycon, ...}, SOME (s : T.scheme)) =>
          (case K.find (#tycons (!genv), tycon) of
             SOME {params, ...} => if #vars s > params then SOME (s, params) else NONE
           | NONE => NONE)
      | _ => NONE

  (* M25: whether a pattern takes an existential constructor apart *)
  and patHasEx (A.P (_, x)) =
    case x of
      A.PCon (c, ps) => isSome (existentialOf c) orelse List.exists patHasEx ps
    | A.PRec (c, fs) => isSome (existentialOf c) orelse List.exists (patHasEx o #2) fs
    | A.PTuple ps => List.exists patHasEx ps
    | A.PList ps => List.exists patHasEx ps
    | A.PParen p => patHasEx p
    | A.PAs (_, p) => patHasEx p
    | A.PLazy p => patHasEx p
    | A.PBang p => patHasEx p
    | A.PView (_, p) => patHasEx p
    | A.POr ps => List.exists patHasEx ps
    | A.PSig (p, _) => patHasEx p
    | A.PSeq items => List.exists (fn A.PA p => patHasEx p | A.PO (A.ConOp c) => isSome (existentialOf c) | _ => false) items
    | _ => false

  (* the leaves of a type, a polytype's context's and body's too (M26), in
     Core's order (Core.freeTyVars) *)
  and gensOf t =
    case T.repr t of
      T.TAp (a, b) => gensOf a @ gensOf b
    | T.TForall (_, ps, b) => List.concat (List.map gensOf (List.concat (List.map #tys ps))) @ gensOf b
    | t' => [t']

  (* a constructor's type taken apart: its fields and its result *)
  and arrows t =
    case T.spine t of
      (T.TCon "->", [a, b]) => let val (args, r) = arrows b in (a :: args, r) end
    | _ => ([], t)

  fun binderOf (name : A.name, t : T.ty) =
    (locals := M.insert (!locals, nameKey name, Mono t);
     record ("bind", nameSpan name, fn () => E.Mono (T.zonk t)))

  (* A binding of a declaration group: a function's clauses, together, or
     a pattern binding and the variables it binds, with its module. *)
  datatype binding =
      FunB of {name : A.name, clauses : (A.funlhs * A.rhs) list, home : string}
    | PatB of {pat : A.pat, rhs : A.rhs, vars : A.name list, home : string}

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

  fun patVars (A.P (_, x)) =
    case x of
      A.PVar v => [v]
    | A.PCon (_, ps) => List.concat (List.map patVars ps)
    | A.PRec (_, fs) => List.concat (List.map (fn (_, p) => patVars p) fs)
    | A.PTuple ps => List.concat (List.map patVars ps)
    | A.PList ps => List.concat (List.map patVars ps)
    | A.PParen p => patVars p
    | A.PAs (v, p) => v :: patVars p
    | A.PLazy p => patVars p
    | A.PBang p => patVars p
    | A.PView (_, p) => patVars p
    | A.PNPlusK (v, _) => [v]
    | A.PSeq items => List.concat (List.map (fn A.PA p => patVars p | _ => []) items)
    | A.PSig (p, _) => patVars p
    | _ => []

  (* the bindings of declarations, the clauses of a function together *)
  fun collect ds =
    let
      (* a function's clauses kept last first, and put in order at the end *)
      fun go ([], acc) =
            List.rev (List.map (fn FunB {name, clauses, home} => FunB {name = name, clauses = List.rev clauses, home = home}
                                 | b => b)
                               acc)
        | go ((h, A.D (_, x)) :: rest, acc) =
            case x of
              A.DFun (f, r) =>
                let val n = funName f
                in
                  case acc of
                    FunB {name, clauses, home = h'} :: more =>
                      if nameKey name = nameKey n then go (rest, FunB {name = name, clauses = (f, r) :: clauses, home = h'} :: more)
                      else go (rest, FunB {name = n, clauses = [(f, r)], home = h} :: acc)
                  | _ => go (rest, FunB {name = n, clauses = [(f, r)], home = h} :: acc)
                end
            | A.DPat (p, r) => go (rest, PatB {pat = p, rhs = r, vars = patVars p, home = h} :: acc)
            | _ => go (rest, acc)
    in
      go (ds, [])
    end

  (* a binding's keys: its binders', or, for a pattern binding that binds
     nothing, one of its own *)
  fun bkeys b =
    case b of
      FunB {name, ...} => [nameKey name]
    | PatB {vars = [], pat = A.P ({span, ...}, _), ...} => ["#pattern@" ^ #file span ^ ":" ^ Int.toString (#start span)]
    | PatB {vars, ...} => List.map nameKey vars
  fun bkey b = case bkeys b of k :: _ => k | [] => "?"
  fun bhome b = case b of FunB {home, ...} => home | PatB {home, ...} => home
  fun bname b = case b of FunB {name, ...} => name | PatB {vars = v :: _, ...} => v
                        | PatB {pat = A.P (a, _), ...} => A.Name (a, {qual = "", name = "_"})

  (* M27: a pattern binding restricts its group (Rule 1, 4.5.5), where it
     is not explicitly typed, only in a module with the restriction: under
     NoMonomorphismRestriction none does (D10, by the binding's module) *)
  fun restricts b =
    case b of
      PatB {home, ...} => HsLanguage.has (languageOf home, HsLanguage.MonomorphismRestriction)
    | FunB _ => false

  fun sortStrings xs = ListSort.sort String.compare xs

  (* ---- expressions ---- *)

  val bool = fn () => preludeTy "Bool"

  (* the instance's own head, given in the methods of an instance of a
     class whose instances are found by matching, with its dictionary
     (M22; GHC's Note [Subtle interaction of recursion and overlap]) *)
  (* the type a function's signature gives its clauses, where it has
     `forall` inside (M26): bindingBody's, set by checkAgainst *)
  val expectedFun : T.ty option ref = ref NONE

  val selfGivens : (T.pred * idict) list ref = ref []

  (* M25: the scope of an existential pattern's skolems and givens: a
     case alternative, a function's clause, a lambda. Inside, a level
     deeper, so that the skolems cannot escape to what is outside (the
     watch); at its end, what was wanted inside is solved with the
     pattern's givens in scope, and a predicate on a skolem left over is
     an error (Laufer 1996: nothing is known of the hidden type but its
     context) *)
  fun exScope (ps : A.pat list, f : unit -> 'a) : 'a =
    if not (List.exists patHasEx ps) then f ()
    else
      let
        val outer = !level
        val () = level := outer + 1
        val savedW = !wanted
        val savedG = !givens
        val () = wanted := []
        val r = f () handle e => (level := outer; givens := savedG; wanted := savedW; raise e)
        val ws = solve (!wanted)
        val () = level := outer
        val (bad, out) = List.partition (fn {pred, ...} => List.exists (fn t => containsRigidDeeper (T.zonk t, outer)) (#tys pred)) ws
      in
        List.app (fn {pred, span, origin, binding, ...} =>
                    err (span, noInstance (pred, origin, binding) ^ ": a type an existential constructor hides, of which " ^
                               "nothing is known but the constructor's context, which does not give it (ExistentialQuantification)")) bad;
        givens := savedG;
        wanted := out @ savedW;
        r
      end

  (* an expression's type: a polytype at its top, which an application of
     a function of higher rank or a variable of one gives, instantiated
     there (Serrano et al. 2020's rule iall; M26) *)
  fun exp e : T.ty =
    let val t = exp0 e
    in if T.isForall t then instantiated (A.spanOfExp e, t) else t end

  and exp0 (A.E ({span, ...}, x)) : T.ty =
    (curSpan := span;
     case x of
       A.EVar n => lookupValue n
     | A.ECon n => lookupValue n
     | A.ELit l => litType l
     | A.EApp (f, a) =>
         let
           fun head (A.E (_, x)) =
             case x of
               A.EApp (g, _) => head g
             | A.EVar n => SOME n
             | A.ECon n => SOME n
             | A.EParen g => head g
             | _ => NONE
           fun simple (A.E (_, x)) = case x of A.ELit _ => true | A.EVar _ => true | A.ECon _ => true | A.EParen e => simple e | _ => false
           val tf = exp f
         in
           (* RankNTypes (M26): a function whose parameter or result has a
              `forall`, its argument checked against the parameter *)
           case polyArrow tf of
             SOME (p, res) =>
               (check (a, p, case head f of SOME n => "an argument of `" ^ nameText n ^ "`" | NONE => "an argument");
                res)
           | NONE =>
         let
           val saved = !argOf
           val () = argOf := (case (head f, simple a) of (SOME n, true) => "the argument of `" ^ nameText n ^ "`" | _ => "")
           val ta = exp a handle e => (argOf := saved; raise e)
           val () = argOf := saved
           val r = newMeta ()
         in
           (unifyAt (span, "an application") (tf, T.fn_ (ta, r))
            handle Fail _ =>
              let
                val (x, y) = case readable [T.zonk ta, T.zonk tf] of [x, y] => (T.show x, T.show y) | _ => ("", "")
              in
                raise Fail (span, (case head f of
                                     SOME n => "an argument of `" ^ nameText n ^ "`"
                                   | NONE => "an argument") ^
                                  " has the type `" ^ x ^ "`, where the function, of type `" ^ y ^ "`, takes another" ^ inBinding ())
              end);
           r
         end
         end
     | A.ESeq [A.EA l, A.EO q, A.EA r] =>
         let
           val top = qop q
           val opName = case q of A.VarOp n => nameText n | A.ConOp n => nameText n
           (* RankNTypes (M26): an operator whose parameters are written
              with a `forall`, each operand checked against its own *)
           val polyOperands =
             if not (T.hasForall (T.zonk top)) then NONE
             else
               case T.spine (T.zonk top) of
                 (T.TCon c, [p1, rest]) =>
                   if c <> T.arrowCon then NONE
                   else
                     (case T.spine (T.zonk rest) of
                        (T.TCon c', [p2, res]) => if c' = T.arrowCon then SOME (p1, p2, res) else NONE
                      | _ => NONE)
               | _ => NONE
         in
           case polyOperands of
             SOME (p1, p2, res) =>
               (check (l, p1, "the left operand of `" ^ opName ^ "`");
                check (r, p2, "the right operand of `" ^ opName ^ "`");
                res)
           | NONE =>
               let
                 val tl = exp l
                 val tr = exp r
                 val res = newMeta ()
               in
                 unifyAt (span, "the operands of `" ^ opName ^ "`" ^ inBinding ())
                   (top, T.fn_ (tl, T.fn_ (tr, res)));
                 res
               end
         end
     | A.ESeq [A.ENeg, A.EA e] =>
         let val t = exp e
         in litPred (span, "neg", t, [preludeClass "Num"]); t end
     | A.ESeq items => (List.app (fn A.EA e => ignore (exp e) | _ => ()) items; newMeta ())
     | A.ELam (ps, b) =>
         let
           val saved = !locals
           val savedT = !tyScope
           val t = exScope (ps, fn () =>
                              let
                                val ts = List.map (pat binderOf) ps
                                val tb = exp b
                              in
                                List.foldr T.fn_ tb ts
                              end)
         in
           locals := saved; tyScope := savedT; t
         end
     | A.ELet (ds, b) =>
         let val saved = !locals
         in bindings (ds, false); exp b before locals := saved end
     | A.EIf (c, t, e) =>
         let
           val () = unifyAt (span, "the condition of `if`") (exp c, bool ())
           val tt = exp t
         in
           unifyAt (span, "the branches of `if`") (tt, exp e); tt
         end
     | A.ECase (e, alts) =>
         let
           val te = exp e
           val r = newHole ()
         in
           List.app (fn A.Alt ({span = asp, ...}, p, rh) =>
                       let val saved = !locals val savedT = !tyScope
                       in
                         exScope ([p], fn () =>
                                    (unifyAt (asp, "an alternative's pattern") (te, pat binderOf p);
                                     unifyAt (asp, "an alternative's result") (r, rhs rh)));
                         locals := saved; tyScope := savedT
                       end)
             alts;
           (* the type of a `case` of no alternatives, for the desugarer,
              which no alternative gives (EmptyCase) *)
           if null alts then record ("case", span, fn () => E.Mono (T.zonk r)) else ();
           r
         end
     | A.EDo ss =>
         let
           (* do {e} = e, and a `let` is a `let`: only a statement that is
              not the last, a binding or an expression, needs a monad (3.14) *)
           val needsMonad =
             case List.rev ss of
               _ :: earlier => List.exists (fn A.S (_, A.SLet _) => false | _ => true) earlier
             | [] => false
           val m = newMeta ()
           val () = if needsMonad then litPred (span, "do", m, [preludeClass "Monad"]) else ()
           val saved = !locals
           val savedT = !tyScope
           fun go [] = raise Fail (span, "a `do` with no statement")
             | go [A.S ({span = ssp, ...}, A.SExp e)] =
                 let val t = exp e val a = newMeta ()
                 in if needsMonad then unifyAt (ssp, "the last statement of a `do`") (t, T.TAp (m, a)) else (); t end
             | go [A.S ({span = ssp, ...}, _)] = raise Fail (ssp, "the last statement of a `do` is not an expression")
             | go (A.S ({span = ssp, ...}, s) :: rest) =
                 (case s of
                    A.SBind (p, e) =>
                      let
                        val te = exp e
                      in
                        (* M25: a pattern's hidden types are in scope over the statements after it *)
                        exScope ([p], fn () =>
                                        let val tp = pat binderOf p
                                        in
                                          unifyAt (ssp, "a statement of a `do`, of the `Monad` the `do` is in") (te, T.TAp (m, tp));
                                          go rest
                                        end)
                      end
                  | A.SLet ds => (bindings (ds, false); go rest)
                  | A.SExp e => (unifyAt (ssp, "a statement of a `do`, of the `Monad` the `do` is in") (exp e, T.TAp (m, newMeta ())); go rest))
         in
           (go ss before (locals := saved; tyScope := savedT)) handle e => (tyScope := savedT; raise e)
         end
     | A.ETuple es => T.tuple (List.map exp es)
     | A.EParen e => exp e
     | A.EList es =>
         let val t = newMeta ()
         in List.app (fn e => unifyAt (span, "an element of the list") (t, exp e)) es; T.list t end
     | A.EEnum (f, t, u) =>
         let
           val a = exp f
           val () = Option.app (fn e => unifyAt (span, "an enumeration") (a, exp e)) t
           val () = Option.app (fn e => unifyAt (span, "an enumeration") (a, exp e)) u
         in
           litPred (span, "enum", a, [preludeClass "Enum"]); T.list a
         end
     | A.EComp (e, qs) =>
         let
           val saved = !locals
           val savedT = !tyScope
           (* each qualifier in the scope of those before it, the
              expression in the scope of all; a generator's pattern's
              hidden types (M25) over what follows it *)
           fun go [] = exp e
             | go (A.S ({span = ssp, ...}, s) :: rest) =
                 case s of
                   A.SBind (p, g) =>
                     let val tg = exp g
                     in exScope ([p], fn () => (unifyAt (ssp, "a generator") (tg, T.list (pat binderOf p)); go rest)) end
                 | A.SLet ds => (bindings (ds, false); go rest)
                 | A.SExp g => (unifyAt (ssp, "a guard of a comprehension") (exp g, bool ()); go rest)
           val t = go qs
         in
           locals := saved; tyScope := savedT; T.list t
         end
     | A.ELeftSec (e, q) =>
         let
           val top = qop q
           val te = exp e
           val b = newMeta ()
           val r = newMeta ()
         in
           unifyAt (span, "a left section") (top, T.fn_ (te, T.fn_ (b, r))); T.fn_ (b, r)
         end
     | A.ERightSec (q, e) =>
         let
           val top = qop q
           val te = exp e
           val a = newMeta ()
           val r = newMeta ()
         in
           unifyAt (span, "a right section") (top, T.fn_ (a, T.fn_ (te, r))); T.fn_ (a, r)
         end
     | A.ERecCon (c, fs) =>
         let
           (* M25: `K {}` builds no constructor that hides types, whose
              context's dictionaries it would want *)
           val () = if isSome (existentialOf c) then
                      raise Fail (span, "`" ^ nameText c ^ " {...}` builds a constructor that hides types, which rhc " ^
                                        "builds by its arguments alone (ExistentialQuantification)")
                    else ()
           val ct = lookupValue c
           val (args, res) = arrows ct
           val info = conInfo c
         in
           List.app
             (fn (f, e) =>
                let
                  val at = case info of
                             SOME {fields, ...} =>
                               (case List.find (fn (fk, _) => fk = nameKey f) (ListPair.zip (fields, List.tabulate (length fields, fn i => i))) of
                                  SOME (_, i) => SOME (List.nth (args, i))
                                | NONE => NONE)
                           | NONE => NONE
                in
                  case at of
                    SOME a => if T.hasForall a then check (e, a, "a field of the record")     (* a polymorphic field (M26) *)
                              else let val te = exp e in unifyAt (span, "a field of the record") (a, te) end
                  | NONE =>
                      let val _ = exp e
                      in
                        case info of
                          SOME _ => err (nameSpan f, "the constructor `" ^ nameText c ^ "` has no field `" ^ nameText f ^ "`")
                        | NONE => ()
                      end
                end)
             fs;
           (* 3.15.2: a construction names each field once *)
           List.app (fn f => err (nameSpan f, "the construction of `" ^ nameText c ^ "` names the field `" ^ nameText f ^
                                              "` twice (3.15.2)"))
             (twice nameKey (List.map #1 fs));
           (* 3.15.2: a strict field left out of a construction is an error *)
           (case info of
              SOME {fields, strict, ...} =>
                let
                  val given = List.map (fn (f, _) => nameKey f) fs
                  val missing = List.filter (fn (fk, s) => s andalso not (List.exists (fn g => g = fk) given))
                                  (ListPair.zip (fields, strict))
                in
                  case missing of
                    [] => ()
                  | (fk, _) :: _ =>
                      if fk = "" then
                        err (span, "the construction `" ^ nameText c ^ " {}` leaves out a strict field of `" ^ nameText c ^
                                   "`, where a strict field must be given (3.15.2)")
                      else
                        err (span, "the construction of `" ^ nameText c ^ "` leaves out its strict field `" ^ Mo.label (T.nameOfKey fk) ^
                                   "` (3.15.2)")
                end
            | NONE => ());
           res
         end
     | A.ERecUpd (e, fs) =>
         let
           val te = exp e
         in
           (* 3.15.3: no field twice in one update *)
           ignore (List.foldl (fn ((f, _), seen) =>
                                 let val k = nameKey f
                                 in
                                   if List.exists (fn s => s = k) seen then
                                     (err (nameSpan f, "the update names the field `" ^ nameText f ^ "` twice (3.15.3)"); seen)
                                   else k :: seen
                                 end) [] fs);
           case fs of
             [] => te
           | (f0, _) :: _ =>
               case M.find (#fields (!genv), nameKey f0) of
                 NONE => (List.app (fn (_, v) => ignore (exp v)) fs; te)
               | SOME {tycon, ...} =>
                   let
                     val (params, cons) = case K.find (#tycons (!genv), tycon) of SOME {params, cons, ...} => (params, cons) | NONE => (0, [])
                     val updated = List.map (fn (f, _) => nameKey f) fs
                     (* 3.15.3: a parameter that only updated fields have may change *)
                     val kept =
                       List.concat
                         (List.map
                            (fn ck =>
                               case (M.find (#cons (!genv), ck), M.find (#values (!genv), ck)) of
                                 (SOME {fields, ...}, SOME {ty, ...}) =>
                                   if List.all (fn u => List.exists (fn f => f = u) fields) updated then
                                     let
                                       val (args, _) = arrows ty
                                     in
                                       List.concat (ListPair.map (fn (f, a) => if List.exists (fn u => u = f) updated then []
                                                                               else List.mapPartial (fn T.TGen i => SOME i | _ => NONE) (gensOf a))
                                                      (fields, args))
                                     end
                                   else []
                               | _ => [])
                            cons)
                     (* 3.15.3: a constructor of the type has every field the update names *)
                     val () =
                       if List.exists (fn ck =>
                                         case M.find (#cons (!genv), ck) of
                                           SOME {fields, ...} => List.all (fn u => List.exists (fn f => f = u) fields) updated
                                         | NONE => false) cons
                       then ()
                       else err (span, "no constructor of `" ^ T.nameOfKey tycon ^ "` has every field this update names: " ^
                                       String.concatWith ", " (List.map (fn (f, _) => "`" ^ nameText f ^ "`") fs) ^ " (3.15.3)")
                     val tin = List.tabulate (params, fn _ => newMeta ())
                     val tout = List.tabulate (params, fn i => if List.exists (fn k => k = i) kept then List.nth (tin, i) else newMeta ())
                   in
                     unifyAt (span, "the record updated") (te, T.apply (T.TCon tycon, tin));
                     List.app
                       (fn (f, v) =>
                          case M.find (#fields (!genv), nameKey f) of
                            SOME {tycon = tc, ty, ...} =>
                              if tc = tycon andalso T.hasForall ty then
                                check (v, T.substGen (tout, ty), "a field updated")     (* a polymorphic field (M26) *)
                              else
                                let val tv = exp v
                                in
                                  if tc = tycon then unifyAt (span, "a field updated") (T.substGen (tout, ty), tv)
                                  else err (nameSpan f, "the field `" ^ nameText f ^ "` is not of the type of `" ^ nameText f0 ^ "`")
                                end
                          | NONE => ignore (exp v))
                       fs;
                     (* the update's type, for the desugarer: a parameter no
                        updated field has is what this check made it (3.15.3,
                        the haskell2010 roadmap's D46) *)
                     record ("update", span, fn () => E.Mono (T.zonk (T.apply (T.TCon tycon, tout))));
                     T.apply (T.TCon tycon, tout)
                   end
         end
     | A.ESig (e, c, t) =>
         let
           val {scheme = s, names, kinds, scoped = sc} = signatureOf (c, t)
         in
           explicitExp (span, e, s, names, case e of A.E (_, A.EVar n) => "the signature on `" ^ nameText n ^ "`"
                                                   | _ => "the expression's signature",
                        if sc then SOME kinds else NONE);
           useScheme (span, s, "the expression's signature")
         end
     | A.ETyApp (f, t) => typeApplied (span, f, [t])
     | _ => raise General.Fail "HsInfer: an extension's form, which the renamer rewrites (HsRename)")
    handle Fail e => (err e; newMeta ())

  (* ---- RankNTypes: checking against a type with `forall` (M26) ---- *)

  (* a function type whose parameter or result has a `forall` *)
  and polyArrow t =
    case T.spine (T.zonk t) of
      (T.TCon c, [p, r]) => if c = T.arrowCon andalso (T.hasForall p orelse T.hasForall r) then SOME (p, r) else NONE
    | _ => NONE

  (* an expression checked against a type: a polytype's variables rigid and
     its context given (simplified subsumption), the expected type pushed
     through parentheses, `\`, `if`, `case` and `let`; a type with no
     `forall` unified with the expression's as before *)
  and check (e as A.E ({span, ...}, x), t, what) : unit =
    let val tz = T.zonk t
    in
      if T.isForall tz then polyGen (span, e, tz, what)
      else if not (T.hasForall tz) then unifyAt (span, what ^ inBinding ()) (tz, exp e)
      else
        case x of
          A.EParen e' => check (e', tz, what)
        | A.ELam (ps, b) => lamAgainst (span, ps, b, tz, what)
        | A.EIf (c, t1, e1) =>
            (unifyAt (span, "the condition of `if`") (exp c, bool ()); check (t1, tz, what); check (e1, tz, what))
        | A.ECase (e0, alts) =>
            let val te = exp e0
            in
              List.app (fn A.Alt ({span = asp, ...}, p, rh) =>
                          let val saved = !locals val savedT = !tyScope
                          in
                            exScope ([p], fn () =>
                                       (unifyAt (asp, "an alternative's pattern") (te, pat binderOf p);
                                        rhsAgainst (rh, tz, what)));
                            locals := saved; tyScope := savedT
                          end)
                alts
            end
        | A.ELet (ds, b) =>
            let val saved = !locals
            in bindings (ds, false); check (b, tz, what); locals := saved end
        | _ => unifyAt (span, what ^ inBinding ()) (tz, exp e)
    end

  (* an expression checked against a polytype: abstracted over its
     variables and its context's dictionaries, recorded "gen" at it *)
  and polyGen (span, e, pt, what) =
    if T.isForall pt then genScope ("gen", span, pt, fn body => check (e, body, what) handle Fail e => err e)
    else check (e, pt, what)

  (* `genScope (kind, span, pt, f)`: `f` at the polytype's body, its
     variables rigid a level deeper and its context given, what `f` wants
     of them solved there, recorded `kind` at `span` (before what `f`
     records there, so that nested ones stand outermost first) *)
  and genScope (kind, span, pt, f : T.ty -> unit) =
    case T.repr pt of
      T.TForall (vs, ps, b) =>
        let
          val () = level := !level + 1
          val savedW = !wanted
          val savedG = !givens
          val () = wanted := []
          val rigids = skolemise (List.map (fn ({name, ...}, _) => name) vs)
          val s = ListPair.map (fn (({id, ...}, _), r) => (id, r)) (vs, rigids)
          fun sub t = T.substRigid (s, t)
          val params = List.map (fn p => (fresh "d", T.mapPred sub p)) ps
          val () = givens := List.map (fn (n, p) => (p, IParam n)) params @ !givens
          val body = sub b
          val () = record (kind, span, fn () => E.Binding {scheme = {vars = List.map rigidName rigids, ctx = List.map #2 params,
                                                                     ty = T.zonk body},
                                                           params = List.map #1 params})
          val () = f body
          val ws = solve (!wanted)
          val () = level := !level - 1
          val (deep, outer) = List.partition (fn {pred, ...} => List.exists (fn r => T.metaLevel r > !level) (T.predMetas pred)) ws
        in
          givens := savedG;
          wanted := outer @ savedW;
          defaultAll (deep, "")
        end
    | _ => f pt

  (* a pattern against a parameter's type, a polytype's variable bound at it *)
  and patAgainst (p, a) =
    if T.isForall (T.zonk a) then polyPat (binderOf, p, T.zonk a)
    else if T.hasForall (T.zonk a) then rhoPat (p, T.zonk a)
    else unifyAt (A.spanOfPat p, "a pattern") (a, pat binderOf p)

  (* a pattern on a type with `forall` inside it but not at its top (rank
     3's parameter, `(forall a. a -> a) -> Int`): a variable has the type
     as it is, and any other pattern is matched as before *)
  and rhoPat (p as A.P (_, x), a) =
    case x of
      A.PVar v => binderOf (v, a)
    | A.PParen q => rhoPat (q, a)
    | A.PWild => ()
    | A.PAs (v, q) => (binderOf (v, a); rhoPat (q, a))
    | A.PLazy q => rhoPat (q, a)
    | _ => unifyAt (A.spanOfPat p, "a pattern") (a, pat binderOf p)

  (* a lambda against a function type, its patterns against the
     parameters', its body against the result *)
  and lamAgainst (span, ps, b, t, what) =
    let
      val saved = !locals
      val savedT = !tyScope
      fun go ([], t) = check (b, t, what)
        | go (ps as p :: rest, t) =
            case T.spine (T.zonk t) of
              (T.TCon c, [a, r]) =>
                if c <> T.arrowCon then inferred (ps, t)
                else if T.isForall (T.zonk r) andalso not (null rest) then
                  raise Fail (A.spanOfPat (hd rest), "a pattern after the type's `forall`, in its result (`" ^ T.show (T.zonk r) ^
                                                     "`): a lambda whose result is a polytype takes no more patterns than come before it")
                else (patAgainst (p, a); go (rest, r))
            | _ => inferred (ps, t)
      and inferred (ps, t) =
        let val ts = List.map (pat binderOf) ps
        in unifyAt (span, what ^ inBinding ()) (t, List.foldr T.fn_ (exp b) ts) end
    in
      (* its hidden types (M25) in scope over it *)
      (exScope (ps, fn () => go (ps, t)) before (locals := saved; tyScope := savedT))
      handle e => (locals := saved; tyScope := savedT; raise e)
    end

  (* a function's clause against its signature's type, where the type has
     a `forall` inside *)
  and clauseAgainst (span, name, ps, r, t) =
    let
      val what = "a clause of `" ^ nameText name ^ "`"
      fun go ([], t) = rhsAgainst (r, t, what)
        | go (ps as p :: rest, t) =
            case T.spine (T.zonk t) of
              (T.TCon c, [a, res]) =>
                if c <> T.arrowCon then inferred (ps, t)
                else if T.isForall (T.zonk res) andalso not (null rest) then
                  raise Fail (A.spanOfPat (hd rest), "a pattern after the type's `forall`, in its result (`" ^ T.show (T.zonk res) ^
                                                     "`), which rhc does not yet match: a clause takes no more patterns than " ^
                                                     "come before it")
                else (patAgainst (p, a); go (rest, res))
            | _ => inferred (ps, t)
      and inferred (ps, t) =
        let
          val args = List.map (pat binderOf) ps
          val tr = rhs r
        in
          unifyAt (span, what) (t, List.foldr T.fn_ tr args)
        end
    in
      go (ps, t)
    end

  (* a right-hand side against a type: each of its expressions *)
  and rhsAgainst (r as A.Rhs ({span, ...}, x), t, what) =
    if not (T.hasForall (T.zonk t)) then unifyAt (span, what) (t, rhs r)
    else
      let
        val saved = !locals
        fun wh w = case w of SOME ds => bindings (ds, false) | NONE => ()
      in
        (case x of
           A.Plain (e, w) => (wh w; check (e, t, what))
         | A.Guarded (gs, w) =>
             (wh w;
              List.app (fn A.Guard ({span = gsp, ...}, qs, e) =>
                          let val inner = !locals val innerT = !tyScope
                          in guardQuals (gsp, qs, fn () => check (e, t, what)); locals := inner; tyScope := innerT end)
                gs));
        locals := saved
      end

  and qop q =
    case q of
      A.VarOp n => lookupValue n
    | A.ConOp n => lookupValue n

  (* TypeApplications: `f @t1 ... @tn`, each type the next specified
     variable of `f`'s scheme, `@_` none; `f` a variable or a constructor
     whose variables are specified, a monotype each (M24) *)
  and typeApplied (span, f, args : A.ty option list) =
    case f of
      A.E (_, A.ETyApp (g, t)) => typeApplied (span, g, t :: args)
    | A.E (_, A.EParen g) => typeApplied (span, g, args)
    | A.E (_, A.EVar n) => applyTypes (span, n, args)
    | A.E (_, A.ECon n) => applyTypes (span, n, args)
    | _ => raise Fail (span, "a type argument to an expression that is not a variable or a constructor, whose type alone " ^
                             "has variables a type argument names (TypeApplications)")

  and applyTypes (span, n as A.Name (_, {qual, name}), args) =
    let
      val k = nameKey n
      val origin = "`" ^ nameText n ^ "`"
      (* the value's scheme, and why it has no specified variable *)
      val here = "it has no signature, or its module is of Haskell 98's own set, which numbers no variable as written"
      val notGeneralised = "its type is not generalised"
      fun bound b =
        case b of
          Poly s => SOME (s, if M.member (!specifiedHere, k) then NONE else SOME here)
        | _ => SOME ({vars = 0, ctx = [], ty = T.unit}, SOME notGeneralised)
      val found =
        case (if qual = "" then M.find (!locals, k) else NONE) of
          SOME b => bound b
        | NONE =>
            case M.find (!unitValues, k) of
              SOME b => bound b
            | NONE =>
                case M.find (#values (!genv), k) of
                  SOME s => SOME (s, if M.member (#specified (!genv), k) then NONE
                                     else SOME ("its module's interface says of none: it has no signature, or its module " ^
                                                "is of Haskell 98's own set, as the library of `--language=haskell98` is"))
                | NONE => case (if qual = "" then builtinCon name else NONE) of SOME s => SOME (s, NONE) | NONE => NONE
    in
      case found of
        SOME ({vars = 0, ty, ...}, why) =>
          (* a type of no variable, which no interface marks *)
          raise Fail (span, origin ^ " has no specified type variable for a type argument to name: " ^
                            (case why of
                               SOME w => if w = notGeneralised then w else "its type, `" ^ T.show ty ^ "`, has none"
                             | NONE => "its type, `" ^ T.show ty ^ "`, has none") ^
                            " (TypeApplications)")
      | SOME (s, NONE) =>
          if length args > #vars s then
            raise Fail (span, origin ^ " has " ^ Int.toString (#vars s) ^ " specified type " ^
                              (if #vars s = 1 then "variable" else "variables") ^ ", and is given " ^
                              Int.toString (length args) ^ " type arguments (TypeApplications)")
          else
            let
              val kinds = schemeKinds s
              fun arg (_, NONE) = NONE
                | arg (i, SOME t) =
                    let
                      val () = List.app (fn v => if isSome (scopeFind v) then ()
                                                 else raise Fail (A.spanOfTy t, "the type variable `" ^ v ^ "` of a type " ^
                                                                                "argument is not in scope (TypeApplications)"))
                                 (K.tyVars t)
                      val kenv = {env = #tycons (!genv), classKind = classKindOf, vars = ref (scopeKinds (fn _ => false))}
                    in
                      (K.checkType kenv (t, List.nth (kinds, i));
                       SOME (K.convert (#tycons (!genv), fn v => case scopeFind v of SOME (ty, _) => ty | NONE => newMeta ()) t))
                      handle HsSource.Error e => raise Fail e
                    end
            in
              useSchemeAt (nameSpan n, s, origin, ListPair.map arg (List.tabulate (length args, fn i => i), args))
            end
      | SOME (_, SOME why) =>
          raise Fail (span, origin ^ " has no specified type variable for a type argument to name: " ^ why ^
                            " (TypeApplications)")
      | NONE => (ignore (lookupValue n); raise Fail (span, origin ^ " has no type a type argument can name"))
    end

  (* the kinds of a scheme's variables, by their use in it, an unused one
     `*` (M24) *)
  and schemeKinds ({vars, ctx, ty} : T.scheme) : T.kind list =
    let
      val ks = List.tabulate (vars, fn _ => T.newKind ())
      fun kindOf t =
        case T.repr t of
          T.TGen i => if i < vars then List.nth (ks, i) else T.newKind ()
        | T.TCon c => (case K.find (#tycons (!genv), c) of SOME {kind, ...} => kind | NONE => T.newKind ())
        | T.TAp (f, a) =>
            let val kf = kindOf f val ka = kindOf a val r = T.newKind ()
            in (T.unifyKind (kf, T.KFun (ka, r)) handle T.KindMismatch _ => ()); r end
        | _ => T.newKind ()
      val () = T.unifyKind (kindOf ty, T.KStar) handle T.KindMismatch _ => ()
      val () =
        List.app (fn {cls, tys} =>
                    case classKindOf cls of
                      SOME pks => ListPair.app (fn (t, k) => T.unifyKind (kindOf t, k) handle T.KindMismatch _ => ()) (tys, pks)
                    | NONE => ())
          ctx
    in
      List.map T.defaultKind ks
    end

  and rhs (A.Rhs ({span, ...}, x)) : T.ty =
    let
      val saved = !locals
      fun wh w = case w of SOME ds => bindings (ds, false) | NONE => ()
      val t =
        case x of
          A.Plain (e, w) => (wh w; exp e)
        | A.Guarded (gs, w) =>
            let
              val () = wh w
              val r = newMeta ()
            in
              (* a guard's qualifiers, each in the scope of those before it
                 (2010's 3.13), and its expression in the scope of all: a
                 boolean, of Bool, Haskell 98's only guard; `p <- e`, `p` of
                 `e`'s type; `let`, as a comprehension's *)
              List.app (fn A.Guard ({span = gsp, ...}, qs, e) =>
                          let
                            val inner = !locals
                            (* a pattern's signature's names, in scope over
                               the guard alone (M24) *)
                            val innerT = !tyScope
                          in
                            guardQuals (gsp, qs, fn () => (unifyAt (gsp, "a guarded expression") (r, exp e) handle Fail e => err e));
                            locals := inner;
                            tyScope := innerT
                          end)
                gs;
              r
            end
    in
      locals := saved; t
    end

  (* a guard's qualifiers, each in the scope of those before it, then
     `k`, what follows them; a pattern guard's hidden types (M25) in scope
     over what follows it *)
  and guardQuals (_, [], k) = k ()
    | guardQuals (gsp, A.S ({span = ssp, ...}, q) :: rest, k) =
        case q of
          A.SExp g => ((unifyAt (gsp, "a guard") (exp g, bool ()) handle Fail e => err e); guardQuals (gsp, rest, k))
        | A.SBind (p, g) =>
            (let val tg = exp g
             in
               exScope ([p], fn () =>
                               ((unifyAt (ssp, "a pattern guard") (tg, pat binderOf p) handle Fail e => err e);
                                guardQuals (gsp, rest, k)))
             end
             handle Fail e => err e)
        | A.SLet ds => (bindings (ds, false); guardQuals (gsp, rest, k))

  (* an expression with a signature, checked against it *)
  and explicitExp (span, e, s : T.scheme, names, what, scope : T.kind list option) =
    let
      val () = level := !level + 1
      val savedW = !wanted
      val savedG = !givens
      val () = wanted := []
      val rigids = skolemise names
      val params = List.map (fn p => (fresh "d", T.mapPred (fn t => T.substGen (rigids, t)) p)) (#ctx s)
      val () = givens := List.map (fn (n, p) => (p, IParam n)) params @ !givens
      val t = T.substGen (rigids, #ty s)
      (* ScopedTypeVariables: a `forall`'s names over the expression (M24) *)
      fun body () =
        case scope of
          SOME ks => scoped (fn () => (tyScope := ListPair.zip (names, ListPair.zip (rigids, ks)) @ !tyScope; exp e))
        | NONE => exp e
      (* a type with `forall` inside (M26): the expression checked against it *)
      fun checked () =
        case scope of
          SOME ks => scoped (fn () => (tyScope := ListPair.zip (names, ListPair.zip (rigids, ks)) @ !tyScope; check (e, t, what)))
        | NONE => check (e, t, what)
      val () = (if T.hasForall t then checked () else unifyAt (span, what ^ inBinding ()) (t, body ())) handle Fail e => err e
      val ws = solve (!wanted)
      val () = level := !level - 1
      val (deep, outer) = List.partition (fn {pred, ...} => List.exists (fn r => T.metaLevel r > !level) (T.predMetas pred)) ws
    in
      givens := savedG;
      wanted := outer @ savedW;
      defaultAll (deep, "");
      record ("sig", span, fn () => E.Binding {scheme = {vars = List.map rigidName rigids, ctx = List.map #2 params, ty = T.zonk t},
                                               params = List.map #1 params})
    end

  (* ---- binding groups (4.5) ---- *)

  and bindings (ds : A.decl list, top : bool) : unit = groupsOf (List.map (fn d => (!home, d)) ds, top)

  and groupsOf (ds : (string * A.decl) list, top : bool) : unit =
    let
      val bs = collect ds
      (* M24: the kinds of a signature's variables where its `forall` binds
         them over its binding (ScopedTypeVariables) *)
      val scopes : (string list * T.kind list) M.map ref = ref M.empty
      val sigs : (T.scheme * string list * HsSource.span) M.map =
        List.foldl
          (fn ((h, A.D ({span, ...}, A.DSig (vs, c, t))), m) =>
                ((home := h;
                  let val {scheme = s, names, kinds, scoped = sc} = signatureOf (c, t)
                  in
                    if sc then List.app (fn v => scopes := M.insert (!scopes, nameKey v, (names, kinds))) vs else ();
                    List.foldl (fn (v, m) => M.insert (m, nameKey v, (s, names, span))) m vs
                  end)
                 handle HsSource.Error e => (err e; m) | Fail e => (err e; m))
            | (_, m) => m)
          M.empty ds
      (* `x = e`, and BangPatterns' strict `!x = e`, which GHC reads as a
         binding of the variable (`checkPatBind`), not a pattern's *)
      fun simple b = case b of
                       PatB {pat = A.P (_, A.PVar _), ...} => true
                     | PatB {pat = A.P (_, A.PBang (A.P (_, A.PVar _))), ...} => true
                     | _ => false
      fun explicit b =
        case b of
          FunB {name, ...} => M.member (sigs, nameKey name)
        | PatB {vars = [v], ...} => simple b andalso M.member (sigs, nameKey v)
        | PatB _ => false
      (* R19: a pattern binding that is not simple is monomorphic in its
         constrained variables, whatever signature is given: a signature
         with a context for one of its variables is refused; one without
         is the variable's type *)
      val () =
        List.app (fn b as PatB {vars, ...} =>
                       if simple b then ()
                       else List.app (fn v => case M.find (sigs, nameKey v) of
                                                SOME (s, _, _) =>
                                                  if null (#ctx s) then ()
                                                  else if restricts b then
                                                    err (nameSpan v, "a signature with a context for `" ^ nameText v ^
                                                                     "`, which a pattern binding that is not simple binds: its " ^
                                                                     "constrained variables stay monomorphic, whatever the " ^
                                                                     "signature (4.5.5, R19)")
                                                  (* M27: under NoMonomorphismRestriction too *)
                                                  else
                                                    err (nameSpan v, "a signature with a context for `" ^ nameText v ^
                                                                     "`, which a pattern binding that is not simple binds: rhc " ^
                                                                     "takes no context there, the binding's group having one " ^
                                                                     "context, its own (R19, R21)")
                                              | NONE => ()) vars
                   | _ => ())
          bs
      fun sigOf k = M.find (sigs, k)
      val byKey = List.foldl (fn (b, m) => List.foldl (fn (k, m) => M.insert (m, k, b)) m (bkeys b)) M.empty bs
      fun freeVars b =
        let
          val out = ref []
          fun n nm = out := nameKey nm :: !out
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
      val keys = List.map bkey bs
      (* under RelaxedPolyRec (2010's 4.5.1), by the language of the
         binding's module, a use of a variable with a signature makes no
         dependency: an explicitly typed binding's, or a variable of a
         pattern binding that is not simple (the haskell2010 roadmap's
         D16, (i)) *)
      fun relaxed b = HsLanguage.has (languageOf (bhome b), HsLanguage.RelaxedPolyRec)
      fun deps k =
        case M.find (byKey, k) of
          SOME b =>
            let val r = relaxed b
            in
              List.mapPartial (fn v => case M.find (byKey, v) of
                                         SOME b' => if r andalso M.member (sigs, v) then NONE else SOME (bkey b')
                                       | NONE => NONE)
                (freeVars b)
            end
        | NONE => []
      (* the declaration groups, dependencies first (4.5.1) *)
      val sccs = sccsByOrder (keys, deps)
      (* R21(b): the signatures of one declaration group, made by binding
         alone, have contexts identical up to renaming *)
      val () =
        List.app
          (fn group =>
             case List.mapPartial (fn k => case M.find (byKey, k) of
                                             SOME b => if explicit b then Option.map (fn s => (s, b)) (M.find (sigs, k)) else NONE
                                           | NONE => NONE) group of
               ((s0, _, sp0), b0) :: rest =>
                 List.app (fn ((s, _, _), b) =>
                             if sameContext (#ctx s0, #ctx s) then ()
                             else once (sp0, hinted (bhome b0,
                                                     "the signatures of `" ^ nameText (bname b0) ^ "` and `" ^
                                                     nameText (bname b) ^ "`, one declaration group, have contexts that " ^
                                                     "differ, which 4.5.2 requires to be identical up to renaming (R21)",
                                                     HsLanguage.One "RelaxedPolyRec")))
                   rest
             | [] => ())
          sccs
      (* Rule 1 (4.5.5): a declaration group that holds a pattern binding
         not simple, or a simple one with no signature, is restricted, and
         none of its constrained type variables is generalised, so that no
         explicitly typed binding of the group has a signature with a
         context *)
      val () = List.app (fn group => restrictedGroup (List.mapPartial (fn k => M.find (byKey, k)) group, explicit, sigs)) sccs
      fun bindVar (k, b) = if top then unitValues := M.insert (!unitValues, k, b) else locals := M.insert (!locals, k, b)
      (* the signatures in scope before the groups: an explicitly typed
         binding's, and, where a binding is relaxed, a signed variable's of
         a pattern binding that is not simple, whose use there made no
         dependency, so that its group may be typed before the variable's
         own, which then holds the binding to the signature
         (`implicitGroup`, `patternSignature`); an explicitly typed
         binding's variables specified, in a module that orders them (M24) *)
      val anyRelaxed = List.exists relaxed bs
      val () =
        List.app (fn b => List.app (fn k => case M.find (sigs, k) of
                                              SOME (s, _, _) =>
                                                if explicit b orelse anyRelaxed then
                                                  (bindVar (k, Poly s);
                                                   if explicit b andalso ordered (bhome b) then
                                                     specifiedHere := M.insert (!specifiedHere, k, ())
                                                   else ())
                                                else ()
                                            | NONE => ())
                            (bkeys b))
          bs
      (* such a variable keeps its signature in its own group too, where
         every binding of the group is relaxed, since then no use of it
         makes a dependency, its own binding's included; in a group with a
         binding of Haskell 98 it is monomorphic (R21(c)) *)
      fun assumedIn group = if List.all relaxed group then fn k => M.member (sigs, k) else fn _ => false
      (* M27: MonoLocalBinds, by the binding's module (GHC's
         decideGeneralisationPlan and isClosedBndrGroup): a local group is
         generalised only where each variable it names, its own binders
         aside, is closed: imported, of another module, or bound by a `let`
         or `where` whose binder's type is closed (`openLets`); a variable
         of an argument, a lambda, a case alternative, a generator or a
         statement (Mono), or of a group still inferred (Rec), is not *)
      fun monoLocal b = HsLanguage.has (languageOf (bhome b), HsLanguage.MonoLocalBinds)
      fun closedGroup group =
        let
          val own = List.concat (List.map bkeys group)
          fun closedIn m k =
            List.exists (fn k' => k' = k) own orelse
            (case (case M.find (!locals, k) of NONE => M.find (!unitValues, k) | found => found) of
               SOME (Poly _) => (case M.find (!openLets, k) of SOME h => h <> m | NONE => true)
             | SOME _ => false
             | NONE => true)
        in
          List.all (fn b => List.all (closedIn (bhome b)) (freeVars b)) group
        end
      (* a binder of such a module is type-closed (GHC's tcExtendLetEnv)
         where its scheme has no free variable, of a meta or of an enclosing
         signature, and its group was closed or it has a signature *)
      fun closedTy t =
        case T.repr t of
          T.TMeta _ => false
        | T.TRigid {id, ...} => id < 0     (* a polytype's own variable (M26) *)
        | T.TAp (a, b) => closedTy a andalso closedTy b
        | T.TForall x => not (existsIn (not o closedTy) x)
        | _ => true
      fun typeClosed (b, closed) =
        List.app (fn k =>
                    let
                      val v = if top then M.find (!unitValues, k) else M.find (!locals, k)
                      val tc = (closed orelse M.member (sigs, k)) andalso
                               (case v of
                                  SOME (Poly {ctx, ty, ...}) => closedTy ty andalso List.all (fn {tys, ...} => List.all closedTy tys) ctx
                                | _ => false)
                    in
                      openLets := M.insert (!openLets, k, if tc then "" else bhome b)
                    end)
          (bkeys b)
      (* a signature's, before the groups that may use it *)
      val () = List.app (fn b => if monoLocal b andalso (explicit b orelse anyRelaxed) then typeClosed (b, true) else ()) bs
      (* R21(c): a declaration group is made by binding alone (98's
         4.5.1), a signature cutting nothing but under RelaxedPolyRec
         (`deps`), and its implicitly typed bindings are
         typed as one, each monomorphic in the group (4.4.1; Typing Haskell
         in Haskell's conformant form, 11.6.3), not split again by their
         dependencies on one another *)
      val implicitKeys = List.map bkey (List.filter (not o explicit) bs)
      val groups =
        List.filter (not o null)
          (List.map (List.filter (fn k => List.exists (fn w => w = k) implicitKeys)) sccs)
    in
      List.app (fn g => let
                          val group = List.map (fn k => valOf (M.find (byKey, k))) g
                          val closed = not (List.exists monoLocal group) orelse closedGroup group
                        in
                          implicitGroup (group, bindVar, sigOf, assumedIn group, top orelse closed);
                          List.app (fn b => if monoLocal b then typeClosed (b, closed) else ()) group
                        end)
        groups;
      List.app (fn b => if explicit b then explicitBinding (b, valOf (M.find (sigs, bkey b)), M.find (!scopes, bkey b))
                        else ()) bs
    end

  (* Rule 1 on a declaration group `bs` (4.5.5): where a binding of it
     restricts it, a pattern binding not simple or a simple one with no
     signature, of a module with the restriction (`restricts`), the
     signature of each of its explicitly typed bindings (`explicit`, of
     `sigs`) is refused if it has a context, since none of the group's
     constrained type variables may be generalised *)
  and restrictedGroup (bs : binding list, explicit : binding -> bool,
                       sigs : (T.scheme * string list * HsSource.span) M.map) =
    case List.find (fn b as PatB _ => not (explicit b) andalso restricts b | FunB _ => false) bs of
      NONE => ()
    | SOME r =>
        let
          val by =
            case r of
              PatB {pat = A.P (_, A.PVar v), ...} => "`" ^ nameText v ^ "`, a simple pattern binding with no signature"
            | PatB {pat = A.P (_, A.PBang (A.P (_, A.PVar v))), ...} =>
                "`" ^ nameText v ^ "`, a simple pattern binding with no signature"
            | PatB {vars = [], ...} => "a pattern binding that is not simple"
            | PatB {vars, ...} =>
                "the pattern binding of " ^ String.concatWith " and " (List.map (fn v => "`" ^ nameText v ^ "`") vars) ^
                ", which is not simple"
            | FunB _ => ""
        in
          List.app
            (fn b =>
               if explicit b then
                 case M.find (sigs, bkey b) of
                   SOME (s, names, span) =>
                     if null (#ctx s) then ()
                     else err (span, hinted (bhome r,
                                             "the signature of `" ^ nameText (bname b) ^ "`, `" ^ sigText (s, names) ^
                                             "`, has a context, where its declaration group (4.5.1) is restricted by " ^ by ^
                                             ": Rule 1 generalises no constrained type variable of a restricted group (4.5.5)",
                                             HsLanguage.One "NoMonomorphismRestriction"))
                 | NONE => ()
               else ())
            bs
        end

  (* a signature `s` as written, its variables by their names `names` *)
  and sigText (s : T.scheme, names : string list) =
    let
      val vs = List.map (fn n => T.TRigid {id = 0, name = n ^ "_0"}) names
    in
      T.showScheme {vars = 0, ctx = List.map (T.mapPred (fn t => T.substGen (vs, t))) (#ctx s),
                    ty = T.substGen (vs, #ty s)}
    end

  (* contexts identical up to renaming: the same predicates, once each
     variable is named by where it first appears *)
  and sameContext (a : T.pred list, b : T.pred list) =
    let
      fun canon ps =
        let
          val order = ref []
          fun name t =
            case T.repr t of
              T.TGen i =>
                (case List.find (fn (j, _) => j = i) (!order) of
                   SOME (_, k) => "v" ^ Int.toString k
                 | NONE => (order := !order @ [(i, length (!order))]; "v" ^ Int.toString (length (!order) - 1)))
            | t' => T.show t'
        in
          sortStrings (List.map (fn {cls, tys} => String.concatWith " " (cls :: List.map name tys)) ps)
        end
    in
      canon a = canon b
    end

  (* the type a binding's body has: its clauses' or its right-hand side's *)
  and bindingBody (b, bindPatVar : A.name * T.ty -> unit) : T.ty =
    case b of
      FunB {name, clauses, ...} =>
        let
          (* a signature's type with `forall` inside, which each clause is
             checked against (M26) *)
          val expected = !expectedFun
          val () = expectedFun := NONE
          val t = case expected of SOME et => et | NONE => newHole ()
          fun each et =
            List.app
              (fn (f as A.F ({span, ...}, _), r) =>
                 let
                   val saved = !locals
                   val savedT = !tyScope
                 in
                   (* the clause's hidden types (M25) in scope over it alone *)
                   (exScope (funArgs f, fn () =>
                               case et of
                                 SOME et => (clauseAgainst (span, name, funArgs f, r, et) handle Fail e => err e)
                               | NONE =>
                                   let
                                     val args = List.map (pat binderOf) (funArgs f)
                                     val tr = rhs r
                                   in
                                     (unifyAt (span, "a clause of `" ^ nameText name ^ "`") (t, List.foldr T.fn_ tr args)
                                      handle Fail e => err e)
                                   end)
                    handle Fail e => err e);
                   locals := saved; tyScope := savedT
                 end)
              clauses
          (* a `forall` in a result that one of the clauses' patterns
             comes before (`f :: A -> forall b. b -> C`, `f x y = ...`): its
             variables rigid over every clause, made once for all of them
             before any pattern is checked, recorded "genat" at the
             function's name in the order they stand (GHC's
             matchExpectedFunTys, which skolemises before the zero-argument
             case too; M26) *)
          val n = case clauses of (f, _) :: _ => length (funArgs f) | [] => 0
          fun deepen (t, i, k : T.ty -> unit) =
            if T.isForall (T.zonk t) then genScope ("genat", nameSpan name, T.zonk t, fn rho => deepen (rho, i, k))
            else if i >= n then k t
            else
              case T.spine (T.zonk t) of
                (T.TCon c, [a, res]) =>
                  if c <> T.arrowCon then k t
                  else deepen (res, i + 1, fn r' => k (T.fn_ (a, r')))
              | _ => k t
        in
          (case expected of
             SOME et => deepen (et, 0, fn et' => each (SOME et'))
           | NONE => each NONE);
          t
        end
    | PatB {pat = p, rhs = r, ...} =>
        let
          val () = if patHasEx p then
                     err (A.spanOfPat p, "a pattern binding that takes apart an existential constructor, whose hidden " ^
                                         "types would have no scope: a `case` or a function's argument takes it apart, " ^
                                         "as GHC has it (ExistentialQuantification)")
                   else ()
          val savedT = !tyScope
          val tp = (inPatBinding := true; pat bindPatVar p before inPatBinding := false)
                   handle e => (inPatBinding := false; raise e)
          val tr = rhs r
          val () = tyScope := savedT
        in
          (unifyAt (case p of A.P ({span, ...}, _) => span,
                    "the binding of " ^ String.concatWith " and " (List.map (fn v => "`" ^ nameText v ^ "`") (patVars p)) ^
                    (case r of
                       A.Rhs (_, A.Plain (A.E (_, A.EVar n), NONE)) => " to `" ^ nameText n ^ "`"
                     | _ => "") ^
                    monoGlobals r)
                   (tp, tr) handle Fail e => err e);
          tp
        end

  (* the monomorphic variables of the top level a right-hand side names,
     with their types, for a message *)
  and monoGlobals (A.Rhs (_, x)) =
    let
      val out = ref []
      fun e (A.E (_, x)) =
        case x of
          A.EVar n =>
            let val k = nameKey n
            in
              case (M.find (!unitValues, k), M.find (#values (!genv), k)) of
                (SOME (Mono t), _) => out := (nameText n, t) :: !out
              | (SOME (Poly {vars = 0, ctx = [], ty}), _) => out := (nameText n, ty) :: !out
              | (NONE, SOME {vars = 0, ctx = [], ty}) => out := (nameText n, ty) :: !out
              | _ => ()
            end
        | A.EApp (f, a) => (e f; e a)
        | A.ESeq items => List.app (fn A.EA x => e x | _ => ()) items
        | A.EParen x => e x
        | A.ETuple es => List.app e es
        | A.EList es => List.app e es
        | _ => ()
      val () = case x of A.Plain (x, _) => e x | A.Guarded (gs, _) => List.app (fn A.Guard (_, _, x) => e x) gs
      val found = List.rev (!out)
    in
      if null found then ""
      else " (from " ^ String.concatWith ", " (List.map (fn (n, t) => "`" ^ n ^ "`, of type `" ^ T.show (T.zonk t) ^ "`") found) ^ ")"
    end

  (* An implicitly typed group: inferred, then generalised, its
     constrained variables left open where Rule 1 restricts it. A signed
     variable `assumed` says of keeps the signature it has in scope, its
     uses in the group not monomorphic (`groupsOf`). Where not
     `generalise` (MonoLocalBinds' group that is not closed, M27), nothing
     is generalised: every variable is the enclosing group's, and every
     predicate deferred to it (GHC's NoGen). *)
  and implicitGroup (bs : binding list, bindVar, sigOf : string -> (T.scheme * string list * HsSource.span) option,
                     assumed : string -> bool, generalise : bool) =
    let
      val errorsBefore = length (!errors)
      val outerBinding = !curBinding
      val outer = !level
      val () = level := outer + 1
      val savedW = !wanted
      val () = wanted := []
      (* each binder's type, and its uses inside the group *)
      val binders =
        List.concat
          (List.map (fn b => case b of
                               FunB {name, ...} => [(name, newHole (), ref [])]
                             | PatB {pat = A.P (_, A.PVar _), vars, ...} => List.map (fn v => (v, newHole (), ref [])) vars
                             | PatB {vars, ...} => List.map (fn v => (v, newMeta (), ref [])) vars) bs)
      val () = List.app (fn (n, t, uses) => if assumed (nameKey n) then () else bindVar (nameKey n, Rec (t, uses))) binders
      fun typeOf n = case List.find (fn (m, _, _) => nameKey m = nameKey n) binders of SOME (_, t, _) => t | NONE => newMeta ()
      val () =
        List.app
          (fn b =>
             (home := bhome b;
              curBinding := (case b of FunB {name, ...} => nameText name
                                     | PatB {vars, ...} => String.concatWith ", " (List.map nameText vars));
              case b of
                FunB {name, ...} =>
                  (unifyAt (nameSpan name, "the clauses of `" ^ nameText name ^ "`") (typeOf name, bindingBody (b, fn _ => ()))
                   handle Fail e => err e)
              | PatB {vars, ...} =>
                  (ignore (bindingBody (b, fn (v, t) => (unifyBinder (nameSpan v, "a variable of a pattern binding") (typeOf v, t)
                                                         handle Fail e => err e)));
                   (* a signature without a context: the variable's type *)
                   List.app (fn v => case sigOf (nameKey v) of
                                       SOME (s, _, _) => if null (#ctx s) then
                                                           (unifyAt (nameSpan v, "the signature of `" ^ nameText v ^ "`")
                                                              (typeOf v, #3 (T.instantiate (s, !level, !home)))
                                                            handle Fail e => err e)
                                                         else ()
                                     | NONE => ()) vars)))
          bs
      val ws = solve (!wanted)
      val () = level := outer
      val () = curBinding := outerBinding
      fun deep r = T.metaLevel r > outer
      (* M27: a group not generalised: its variables the enclosing group's *)
      val () =
        if generalise then ()
        else
          (List.app (fn (_, t, _) => List.app (fn r => if deep r then T.setLevel (r, outer) else ()) (T.metas t)) binders;
           List.app (fn {pred, ...} => List.app (fn r => if deep r then T.setLevel (r, outer) else ()) (T.predMetas pred)) ws)
      (* M27: by the module of each pattern binding (`restricts`) *)
      val restrictedBy = if generalise then List.find restricts bs else NONE
      val restricted = isSome restrictedBy
      val (cand, deferred) = List.partition (fn {pred, ...} => List.exists deep (T.predMetas pred)) ws
      (* M23: a variable that the dependencies determine from the
         environment's, or from none, is not generalised (Jones 2000, 6.4),
         and a predicate left on no other is deferred *)
      val (cand, deferred) =
        if !dependent then
          let
            val fixed = closeOver (T.metas, op =)
                          (List.filter (not o deep) (List.concat (List.map (T.predMetas o #pred) cand)), List.map #pred cand)
            val () = List.app (fn r => if deep r then T.setLevel (r, outer) else ()) fixed
            val (c', d') = List.partition (fn {pred, ...} => List.exists deep (T.predMetas pred)) cand
          in
            (c', d' @ deferred)
          end
        else (cand, deferred)
      (* Rule 1: a restricted group's constrained variables are not generalised *)
      val (retained, deferred) =
        if restricted then
          (List.app (fn {pred, ...} => List.app (fn r => if deep r then T.setLevel (r, outer) else ()) (T.predMetas pred)) cand;
           List.app (fn (n, t, _) => List.app (fn r => if T.metaLevel r <= outer then
                                                         monoOwners := (T.metaId r, nameText n, bhome (valOf restrictedBy)) :: !monoOwners
                                                       else ()) (T.metas t))
             binders;
           ([], cand @ deferred))
        else (cand, deferred)
      val types = List.map (fn (n, t, _) => (n, T.zonk t)) binders
      val typeMetas = List.concat (List.map (fn (_, t) => List.filter deep (T.metas t)) types)
      (* M23: with the variables the predicates' dependencies determine from
         them (Jones 2000, 6.3) *)
      fun determined ms = if !dependent then closeOver (T.metas, op =) (ms, List.map #pred retained) else ms
      val typeMetasFd = determined typeMetas
      fun inTypes r = List.exists (fn r' => r' = r) typeMetasFd
      (* ambiguous: a predicate on a variable no binder's type has *)
      val (ambiguous, retained) = List.partition (fn {pred, ...} => not (List.all inTypes (List.filter deep (T.predMetas pred)))) retained
      val () = defaultAll (ambiguous, "")
      val retained = solve retained
      (* One context for the group (R21(a)): a predicate on a variable that
         some binder's type does not have is ambiguous for that binder, and
         is defaulted, for the group, or refused *)
      fun inAll r = List.all (fn (_, t) => List.exists (fn r' => r' = r) (determined (T.metas t))) types
      val (partial, retained) = List.partition (fn {pred, ...} => not (List.all inAll (List.filter deep (T.predMetas pred)))) retained
      val () =
        defaultWith
          (partial, "",
           SOME (fn group =>
                   let
                     val missing = List.filter (fn (n, t) => List.exists (fn {pred, ...} : wanted =>
                                                                            List.exists (fn r => deep r andalso not (List.exists (fn r' => r' = r) (T.metas t)))
                                                                              (T.predMetas pred)) group) types
                   in
                     "the type of " ^ String.concatWith " and " (List.map (fn (n, _) => "`" ^ nameText n ^ "`") missing) ^
                     " is ambiguous: its declaration group, of " ^
                     String.concatWith " and " (List.map (fn (m, _) => "`" ^ nameText m ^ "`") types) ^
                     ", has one context for all its variables (4.5.2, R21), whose `" ^ showPreds (List.map #pred group) ^
                     "` names a variable that type does not have, and no default resolves it (4.3.4)"
                   end),
           fn _ => "")
      val retained = solve retained
      (* the dictionary parameters: one for each predicate, those a superclass's gives aside *)
      val unique =
        List.foldl (fn (w as {pred, ...}, acc) =>
                      if List.exists (fn ({pred = q, ...} : wanted, _) => samePred (q, pred)) acc then acc
                      else acc @ [(w, fresh "d")])
          [] retained
      fun bySuper (p : T.pred) =
        List.find (fn ({pred = q, ...} : wanted, _) => not (samePred (q, p)) andalso isSome (throughSupers (p, (q, IParam "?"))))
          unique
      val params = List.filter (fn ({pred, ...} : wanted, _) => not (isSome (bySuper pred))) unique
      fun dictFor (p : T.pred) =
        case List.find (fn ({pred = q, ...} : wanted, _) => samePred (q, p)) params of
          SOME (_, name) => IParam name
        | NONE =>
            case bySuper p of
              SOME ({pred = q, ...}, _) => getOpt (throughSupers (p, (q, dictFor q)), IParam "?")
            | NONE => IParam "?"
      val () = List.app (fn {pred, cell, ...} => cell := Solved (dictFor pred)) retained
      (* generalisation: each variable deeper than the group's level a rigid one, named *)
      val gens = List.foldl (fn (r, acc) => if List.exists (fn r' => r' = r) acc then acc else acc @ [r]) []
                   (typeMetas @ List.concat (List.map (fn ({pred, ...}, _) => List.filter deep (T.predMetas pred)) params))
      val gens = List.filter deep gens
      val rigids =
        List.map (fn r => let val rg = {id = (counter := !counter + 1; !counter), name = "t" ^ Int.toString (T.metaId r)}
                          in r := T.Link (T.TRigid rg); rg end) gens
      val ctx = List.map (fn ({pred, ...}, _) => T.mapPred T.zonk pred) params
      val paramNames = List.map #2 params
      fun abstract (vars : T.rigid list) t =
        case T.repr t of
          T.TRigid {id, ...} =>
            (case List.find (fn (({id = id', ...} : T.rigid), _) => id = id') (ListPair.zip (vars, List.tabulate (length vars, fn i => i))) of
               SOME (_, i) => T.TGen i
             | NONE => t)
        | T.TAp (a, b) => T.TAp (abstract vars a, abstract vars b)
        | T.TForall x => mapIn (abstract vars) x
        | t' => t'
    in
      List.app
        (fn (n, t, uses) =>
           let
             val tz = T.zonk t
             val vars = List.filter (fn {id, ...} => occursRigid (id, tz)) rigids
             (* M23: and the context's, which its dependencies determine from
                those (Jones 2000, 6.3) *)
             val vars =
               if !dependent then
                 let
                   fun had id = List.exists (fn {id = id', ...} : T.rigid => id = id') vars
                   fun inCtx id = List.exists (fn {tys, ...} : T.pred => List.exists (fn t => occursRigid (id, t)) tys) ctx
                 in
                   vars @ List.filter (fn {id, ...} => not (had id) andalso inCtx id) rigids
                 end
               else vars
             val scheme = {vars = length vars, ctx = List.map (T.mapPred (abstract vars)) ctx,
                           ty = abstract vars tz}
           in
             bindVar (nameKey n, if generalise then Poly scheme else Mono tz);
             (* a signed variable here is one of a pattern binding that is
                not simple (an explicitly typed binding is not in an
                implicit group), held to its signature unless the group
                failed, whose type is then most often that error's *)
             if length (!errors) = errorsBefore then Option.app (fn sg => patternSignature (n, sg, scheme)) (sigOf (nameKey n))
             else ();
             List.app (fn (_, tys, cells) =>
                         (tys := List.map T.TRigid vars;
                          cells := List.map (fn p => ref (Solved (IParam p))) paramNames))
               (!uses);
             record ("bind", nameSpan n,
                     fn () => E.Binding {scheme = {vars = List.map #name vars, ctx = List.map (T.mapPred T.zonk) ctx,
                                                   ty = T.zonk tz},
                                         params = paramNames})
           end)
        binders;
      wanted := deferred @ savedW
    end

  (* `patternSignature (v, (s, names, span), inferred)`: the variable `v`
     of a pattern binding that is not simple, with its signature `s` and
     the scheme `inferred` that its declaration group generalised for it,
     held to the signature rigidly, as `explicitBinding` holds a function:
     the declared type must be one the binding gives (4.4.1), so `s` must
     be an instance of `inferred`, its variables rigid, and is refused
     where it is more general. `inferred` is an instance of `s` already
     where the group unified the variable with one (`implicitGroup`), so
     the two are then one up to renaming. The match makes no variable, so
     that what follows is numbered as before. A signature with a context
     is R19's refusal (`groupsOf`), not this. `implicitGroup` calls it in
     both modes; under RelaxedPolyRec, which cuts the edge to `v` (D16's
     (i)), the groups that use `v` have its signature *)
  and patternSignature (v : A.name, (s : T.scheme, names : string list, _ : HsSource.span), inferred : T.scheme) : unit =
    let
      (* `inferred`'s variables to the parts of `s` they stand for *)
      fun match (m, a, b) =
        case (T.repr a, T.repr b) of
          (T.TGen i, _) =>
            (case List.find (fn (j, _) => j = i) m of
               SOME (_, t) => if eqTy (t, b) then SOME m else NONE
             | NONE => SOME ((i, b) :: m))
        | (T.TAp (f, x), T.TAp (g, y)) => (case match (m, f, g) of SOME m' => match (m', x, y) | NONE => NONE)
        | (T.TCon c, T.TCon d) => if c = d then SOME m else NONE
        | _ => NONE
      (* the type as a message shows it: its variables a, b and on, and
         those its group did not generalise t, t1 and on *)
      val ty = T.zonk (#ty inferred)
      val monos = ListPair.zip (T.metas ty, List.tabulate (length (T.metas ty), fn k => if k = 0 then "t" else "t" ^ Int.toString k))
      fun shown t =
        case T.repr t of
          T.TMeta r =>
            (case List.find (fn (r', _) => r' = r) monos of
               SOME (_, name) => T.TRigid {id = 0, name = name ^ "_0"}
             | NONE => t)
        | T.TAp (a, b) => T.TAp (shown a, shown b)
        | T.TForall x => mapIn shown x
        | t' => t'
      val given = T.showScheme {vars = #vars inferred, ctx = [], ty = shown ty}
      val nogen = List.map (fn (_, name) => "`" ^ name ^ "`") monos
    in
      if not (null (#ctx s)) orelse isSome (match ([], ty, #ty s)) then ()
      else
        err (nameSpan v, "`" ^ nameText v ^ "`: its signature, `" ^ sigText (s, names) ^ "`, is more general than the " ^
                         "type its pattern binding gives it, `" ^ given ^ "`" ^
                         (if null nogen then " (4.4.1)"
                          else ", in which its declaration group generalises no " ^ String.concatWith " or " nogen ^
                               " (4.4.1; 4.5.2, and Rule 1 of 4.5.5)"))
    end

  and occursRigid (id, t) =
    case T.repr t of
      T.TRigid {id = id', ...} => id = id'
    | T.TAp (a, b) => occursRigid (id, a) orelse occursRigid (id, b)
    | T.TForall x => existsIn (fn t => occursRigid (id, t)) x
    | _ => false

  (* A binding checked against a type, with givens: an explicitly typed
     binding, an instance's method, a class's default. *)
  and checkAgainst (b, names : string list, s : T.scheme, prefix : T.ty list, more : (string * T.pred) list, span,
                    scope : (string list * T.kind list) option) =
    let
      val outer = !level
      val () = level := outer + 1
      val savedW = !wanted
      val savedG = !givens
      val savedT = !tyScope
      val () = wanted := []
      val rigids = skolemise names
      (* ScopedTypeVariables: a `forall`'s names over the binding, each for
         its rigid variable (M24) *)
      val () = case scope of
                 SOME (ns, ks) => tyScope := ListPair.zip (ns, ListPair.zip (rigids, ks)) @ !tyScope
               | NONE => ()
      val tys = prefix @ rigids
      val params = List.map (fn p => (fresh "d", T.mapPred (fn t => T.substGen (tys, t)) p)) (#ctx s)
      val () = givens := List.map (fn (n, p) => (p, IParam n)) (params @ more) @ !selfGivens @ !givens
      (* a refused context refuses the binding, its body unread *)
      val () = givenImprovement (span, List.map #2 (params @ more))
               handle Fail e => (level := outer; wanted := savedW; givens := savedG; tyScope := savedT; raise Fail e)
      val t = T.substGen (tys, #ty s)
      val () = home := bhome b
      val outerBinding = !curBinding
      val () = curBinding := (case b of FunB {name, ...} => nameText name
                                      | PatB {vars, ...} => String.concatWith ", " (List.map nameText vars))
      val () =
        (case b of
           FunB _ => ((if T.hasForall t then expectedFun := SOME t else ());
                      unifyAt (span, "the signature of `" ^ nameText (case b of FunB {name, ...} => name | _ => raise Match) ^ "`")
                        (t, bindingBody (b, fn _ => ())) handle Fail e => err e)
         | PatB {pat = A.P (_, A.PVar v), rhs = r, ...} =>
             if T.hasForall t then
               (* M26: its right-hand side checked against the signature's
                  type, which has `forall` inside it *)
               (rhsAgainst (r, t, "the binding of `" ^ nameText v ^ "`") handle Fail e => err e)
             else
               ignore (bindingBody (b, fn (v, tv) => (unifyAt (nameSpan v, "the signature of `" ^ nameText v ^ "`") (t, tv)
                                                      handle Fail e => err e)))
         | PatB {pat, ...} =>
             ignore (bindingBody (b, fn (v, tv) => (unifyAt (nameSpan v, "the signature of `" ^ nameText v ^ "`") (t, tv)
                                                    handle Fail e => err e))))
        handle e => (tyScope := savedT; raise e)
      val () = tyScope := savedT
      val ws = solve (!wanted)
      val () = level := outer
      val () = curBinding := outerBinding
      val (deep, outerWs) = List.partition (fn {pred, ...} => List.exists (fn r => T.metaLevel r > outer) (T.predMetas pred)) ws
    in
      givens := savedG;
      wanted := outerWs @ savedW;
      defaultAll (deep, "");
      (List.map rigidName rigids, List.map #2 params, List.map #1 params, t)
    end

  and explicitBinding (b, (s : T.scheme, names, span), scope) =
    let
      val (vars, ctx, params, t) = checkAgainst (b, names, s, [], [], span, scope)
      val n = case b of FunB {name, ...} => name | PatB {vars = [v], ...} => v | _ => raise Fail (span, "a binding")
    in
      record ("bind", nameSpan n, fn () => E.Binding {scheme = {vars = vars, ctx = List.map (T.mapPred T.zonk) ctx,
                                                               ty = T.zonk t},
                                                      params = params})
    end
    handle Fail e => err e

  val () = viewType := exp

  (* ---- declarations of a unit ---- *)

  fun declsOf (m : module_) = let val A.Module (_, {decls, ...}) = #ast m in List.map (fn d => (#id m, d)) decls end

  fun typeVarNames vs = List.map (fn A.Name (_, {name, ...}) => name) vs


  (* 4.2.1, 4.2.2, 4.2.3: a declaration's type variables are distinct, a
     constructor's fields distinct, a field shared by constructors of one
     type at one type *)
  fun declWellFormed (A.D (_, x)) =
    let
      fun params (c, vs) =
        List.app (fn v => err (nameSpan v, "the type variable `" ^ nameText v ^ "` is a parameter of `" ^ nameText c ^
                                           "` twice, where they must be distinct (4.2.1)"))
          (twice nameText vs)
      fun fieldsOnce (A.C (_, A.CRec (k, fs))) =
            List.app (fn f => err (nameSpan f, "the field `" ^ nameText f ^ "` stands twice in the constructor `" ^ nameText k ^
                                               "`, where a constructor's fields are distinct (4.2.1)"))
              (twice nameText (List.concat (List.map (fn A.Field (_, vs, _, _) => vs) fs)))
        | fieldsOnce _ = ()
    in
      case x of
        A.DData (_, c, vs, cs, _) => (params (c, List.map A.binderName vs); List.app fieldsOnce cs)
      | A.DNewtype (_, c, vs, k, _) => (params (c, List.map A.binderName vs); fieldsOnce k)
      | A.DType (c, vs, _) => params (c, List.map A.binderName vs)
      | _ => ()
    end


  fun varIndex names n =
    case List.find (fn (m, _) => m = n) (ListPair.zip (names, List.tabulate (length names, fn i => i))) of
      SOME (_, i) => T.TGen i
    | NONE => raise Fail (HsSource.noSpan, "the type variable `" ^ n ^ "` is not a parameter of its declaration")

  fun constrParts (A.C (_, x)) =
    case x of
      A.CPlain (n, args) => (n, List.map #2 args, List.map (fn _ => NONE) args)
    | A.CInfix ((_, l), n, (_, r)) => (n, [l, r], [NONE, NONE])
    | A.CRec (n, fs) =>
        let val each = List.concat (List.map (fn A.Field (_, vs, _, t) => List.map (fn v => (v, t)) vs) fs)
        in (n, List.map #2 each, List.map (SOME o #1) each) end
    | A.CEx (_, _, k) => constrParts k

  (* which of a constructor's fields are strict, `!` (or unmarked under
     StrictData, which the renamer made `!`) *)
  fun constrStrict (A.C (_, x)) =
    case x of
      A.CPlain (_, args) => List.map (fn (m, _) => m = A.Strict) args
    | A.CInfix ((l, _), _, (r, _)) => [l = A.Strict, r = A.Strict]
    | A.CRec (_, fs) => List.concat (List.map (fn A.Field (_, vs, m, _) => List.map (fn _ => m = A.Strict) vs) fs)
    | A.CEx (_, _, k) => constrStrict k

  (* the constructors and fields of `data` and `newtype` *)
  fun dataDecl (h, A.D ({span, ...}, x)) =
    let
      val (cx, c, vs, cs) =
        case x of
          A.DData (cx, c, vs, cs, _) => (cx, c, List.map A.binderName vs, cs)
        | A.DNewtype (cx, c, vs, k, _) => (cx, c, List.map A.binderName vs, [k])
        | _ => raise Fail (span, "")
      val names = typeVarNames vs
      val tycon = K.keyOf c
      val result = T.apply (T.TCon tycon, List.tabulate (length names, T.TGen))
      val tenv = #tycons (!genv)
      val ctx = K.contextPreds (tenv, varIndex names) cx
      (* a field's constructors are kept in order; those of this
         declaration are put first, last first, and counted here, then
         turned around once at the end *)
      val added : int M.map ref = ref M.empty
      val nparams = length names
      fun genIndices t = List.mapPartial (fn T.TGen i => SOME i | _ => NONE) (gens t)
      fun one k0 =
        let
          (* an existential constructor (M25): the variables its `forall`
             binds follow the type's parameters, each shadowing a
             parameter of its name, and its context is on them alone *)
          val (exs, excx, k) =
            case k0 of
              A.C (_, A.CEx (evs, ecx, k')) => (typeVarNames evs, ecx, k')
            | _ => ([], NONE, k0)
          val (n, tys, fieldNames) = constrParts k
          val existential = not (null exs) orelse isSome excx
          val () =
            if existential then
              (case k of
                 A.C (_, A.CRec _) =>
                   raise Fail (nameSpan n, "the record constructor `" ^ nameText n ^ "` hides types (`forall` or a context): " ^
                                           "a field of an existential constructor, which rhc does not support")
               | _ => ();
               if null ctx then ()
               else raise Fail (nameSpan n, "the constructor `" ^ nameText n ^ "` hides types (`forall` or a context) in a " ^
                                            "type with a datatype context, which rhc does not support together"))
            else ()
          val allNames = List.map (fn v => if List.exists (fn e => e = v) exs then "" else v) names @ exs
          val fts0 = List.map (K.convert (tenv, varIndex allNames)) tys
          val exCtx0 = K.contextPreds (tenv, varIndex allNames) excx
          (* a context on a parameter of the type is a GADT's local given,
             the roadmap's T4b, which D37's (i) leaves to OutsideIn *)
          val () =
            List.app (fn {cls, tys} =>
                        case List.find (fn i => i < nparams) (List.concat (List.map genIndices tys)) of
                          SOME i =>
                            raise Fail (nameSpan n, "the context of the constructor `" ^ nameText n ^ "` constrains `" ^
                                                    List.nth (names, i) ^ "`, a parameter of `" ^ nameText c ^ "`, with " ^
                                                    T.nameOfKey cls ^ ": a constructor's context on its type's own " ^
                                                    "variable is a GADT's local given, which rhc does not support " ^
                                                    "(ExistentialQuantification's context is on the variables its " ^
                                                    "`forall` binds)")
                        | NONE => ())
              exCtx0
          (* the hidden variables numbered in the order the `forall` binds
             them, after the type's parameters, as GHC's are for a type
             argument (M24), one no field has among them; Core's order is
             another (hiddenInCore) *)
          val fts = fts0
          val exCtx = exCtx0
          val used = List.concat (List.map genIndices fts)
          val cctx = List.filter (fn {tys, ...} => case tys of [T.TGen i] => List.exists (fn j => j = i) used | _ => false) ctx
          val ckey = nameKey n
          val scheme = {vars = nparams + length exs, ctx = if existential then exCtx else cctx, ty = List.foldr T.fn_ result fts}
          val fields = List.map (fn SOME f => nameKey f | NONE => "") fieldNames
          val {values, tycons, classes, cons, fields = fs, methods, specified} = !genv
          val fs' =
            ListPair.foldl
              (fn (SOME f, ft, m) =>
                    let val fk = nameKey f
                    in
                      case M.find (m, fk) of
                        SOME {tycon, ty, cons} =>
                          (if eqTy (ty, ft) then ()
                           else err (nameSpan f, "the field `" ^ nameText f ^ "` has two types in the constructors of `" ^
                                                 nameText c ^ "`, `" ^ T.show ty ^ "` and `" ^ T.show ft ^
                                                 "`, where a field shared by constructors has one (4.2.1)");
                           M.insert (m, fk, {tycon = tycon, ty = ty, cons = (ckey, 0) :: cons}))
                      | NONE => M.insert (m, fk, {tycon = tycon, ty = ft, cons = [(ckey, 0)]})
                    end
                | (NONE, _, m) => m)
              fs (fieldNames, fts)
          val values' =
            ListPair.foldl
              (fn (SOME f, ft, m) => M.insert (m, nameKey f, {vars = length names, ctx = [], ty = T.fn_ (result, ft)})
                | (NONE, _, m) => m)
              (M.insert (values, ckey, scheme)) (fieldNames, fts)
          (* M24: a constructor's and a field's variables are its type's
             parameters, specified, in their order *)
          val specified' =
            if ordered h then
              List.foldl (fn (SOME f, m) => M.insert (m, nameKey f, ()) | (NONE, m) => m) (M.insert (specified, ckey, ()))
                fieldNames
            else specified
        in
          genv := {values = values', tycons = tycons, classes = classes,
                   cons = M.insert (cons, ckey, {tycon = tycon, arity = length fts, fields = fields, strict = constrStrict k}),
                   fields = fs', methods = methods, specified = specified'};
          List.app (fn SOME f => let val fk = nameKey f in added := M.insert (!added, fk, getOpt (M.find (!added, fk), 0) + 1) end
                     | NONE => ())
                   fieldNames
        end
      fun inOrder () =
        let
          val {values, tycons, classes, cons, fields, methods, specified} = !genv
          val fields' =
            M.foldli (fn (fk, n, m) =>
                       case M.find (m, fk) of
                         SOME {tycon, ty, cons} =>
                           M.insert (m, fk, {tycon = tycon, ty = ty, cons = List.revAppend (List.take (cons, n), List.drop (cons, n))})
                       | NONE => m)
                    fields (!added)
        in genv := {values = values, tycons = tycons, classes = classes, cons = cons, fields = fields', methods = methods,
                    specified = specified} end
      (* D42 (d): a constructor's tag is its position, from 0, and one with
         fields is told apart by 16 bits of its object, so one with fields
         past position 65,535 is refused, at itself *)
      fun position (k, i) =
        let val (n, tys, _) = constrParts k
        in
          if i > 65535 andalso not (null tys) then
            err (nameSpan n, "the constructor `" ^ nameText n ^ "` of `" ^ nameText c ^ "` has fields and is at position "
                             ^ Int.toString i ^ " of its type: one with fields is at most at position 65535 (rhc's tags of "
                             ^ "a constructor with fields are 16 bits)")
          else ();
          i + 1
        end
    in
      ignore (List.foldl position 0 cs);
      (List.app one cs handle e => (inOrder (); raise e));
      inOrder ()
    end
  and gens t =
    case T.repr t of
      T.TAp (a, b) => gens a @ gens b
    | t' => [t']

  (* ---- a foreign import (the Report's 8.4; the haskell2010 roadmap's M15, D32) ---- *)

  (* 8.4.2's rule on the import of `var` at the type `t` in the module `h`,
     whose entity is `entity`, and its variable bound at that type, as a
     signature binds it: an argument a basic foreign type, or a newtype of
     a marshallable type whose constructor is in scope in `h`; a result
     also `()`, and `IO` of either; a `dynamic` import of the type `FunPtr
     ft -> ft` and a `wrapper` of `ft -> IO (FunPtr ft)`, `ft` a foreign
     function's type (8.5.1), an `&` import's type a pointer. The basic types are HsForeign's: the Prelude's `Char`,
     `Int`, `Double`, `Float` and `Bool`, and the library's `Ptr`, `FunPtr`,
     `IntN` and `WordN`. *)
  fun foreignImport (h, span, entity : HsForeign.entity, var : A.name, t : A.ty) =
    let
      val () = home := h
      val (s, names) = schemeOf (NONE, t)
      (* a basic type with its name, which tells `StablePtr` from the
         other pointers *)
      datatype verdict = Basic of HsForeign.basic * string | Unit | Hidden of string * string | No
      fun basicKey k =
        let val owner = homeOfKey k
        in
          case List.find (fn n => prelude ("t", n) = SOME k) HsForeign.prelude of
            SOME n => HsForeign.preludeBasic n
          | NONE =>
              if CharVector.exists (fn c => c = #":") owner then HsForeign.libraryBasic (Mo.moduleName owner, T.nameOfKey k)
              else NONE
        end
      fun newtypeOf (k, args) =
        case K.find (#tycons (!genv), k) of
          SOME {newtype = true, cons = [c], ...} =>
            (case M.find (#values (!genv), c) of
               SOME {ty = cty, ...} =>
                 (case T.spine (T.substGen (args, cty)) of
                    (T.TCon a, [field, _]) => if a = T.arrowCon then SOME (c, field) else NONE
                  | _ => NONE)
             | NONE => NONE)
        | _ => NONE
      fun isUnit t = case T.spine (T.repr t) of (T.TCon k, []) => k = T.unitCon | _ => false
      fun ioArg t =
        case T.spine (T.repr t) of
          (T.TCon k, [a]) => if prelude ("t", "IO") = SOME k then SOME a else NONE
        | _ => NONE
      (* what `t` is passed as: `()` where `unit`, `IO` where `io` *)
      fun view (t, unit, io) =
        if unit andalso isUnit t then Unit
        else
          case (io, ioArg t) of
            (true, SOME a) => view (a, true, false)
          | _ =>
              case T.spine (T.repr t) of
                (T.TCon k, args) =>
                  (case basicKey k of
                     SOME b => Basic (b, T.nameOfKey k)
                   | NONE =>
                       case newtypeOf (k, args) of
                         SOME (c, field) => if !entityInScope (h, c) then view (field, false, io) else Hidden (k, c)
                       | NONE => No)
              | _ => No
      fun arrows t =
        case T.spine (T.repr t) of
          (T.TCon k, [a, b]) => if k = T.arrowCon then let val (xs, r) = arrows b in (a :: xs, r) end else ([], t)
        | _ => ([], t)
      fun refused (what, t, v, kind) =
        case v of
          Hidden (k, c) =>
            err (span, "a foreign declaration's " ^ what ^ " of the type " ^ T.show t ^ ", whose newtype `" ^ T.nameOfKey k ^
                       "` has its constructor `" ^ T.nameOfKey c ^ "` out of scope here, which makes it no marshallable " ^
                       "foreign " ^ kind ^ " (8.4.2)")
        | _ =>
            err (span, "a foreign declaration's " ^ what ^ " of the type " ^ T.show t ^ ", which is no marshallable foreign " ^
                       kind ^ " (8.4.2)")
      fun argument t = case view (t, false, false) of Basic _ => () | v => refused ("argument", t, v, "type")
      fun result t = case view (t, true, true) of Basic _ => () | Unit => () | v => refused ("result", t, v, "result type")
      fun function t = let val (args, r) = arrows t in List.app argument args; result r end
      fun pointer (what, t) =
        let
          fun no () = err (span, "a foreign declaration's " ^ what ^ " of the type " ^ T.show t ^ ", where 8.5.1 has `Ptr a` or " ^
                                 "`FunPtr a`")
        in
          case view (t, false, false) of
            Basic (HsForeign.Pointer, n) => if n = "StablePtr" then no () else ()
          | v as Hidden _ => refused (what, t, v, "type")
          | _ => no ()
        end
      (* `FunPtr a`'s `a` *)
      fun funPtrArg t =
        case T.spine (T.repr t) of
          (T.TCon k, [a]) => if basicKey k = SOME HsForeign.Pointer andalso T.nameOfKey k = "FunPtr" then SOME a else NONE
        | _ => NONE
      fun sameTy (a, b) =
        case (T.repr a, T.repr b) of
          (T.TCon x, T.TCon y) => x = y
        | (T.TAp (f, x), T.TAp (g, y)) => sameTy (f, g) andalso sameTy (x, y)
        | (T.TGen i, T.TGen j) => i = j
        | _ => false
      (* `ft` where `t` is `FunPtr ft` *)
      fun pointsTo (t, ft) = case funPtrArg t of SOME a => sameTy (a, ft) | NONE => false
      val ty = #ty s
      val () =
        case (entity, T.spine (T.repr ty)) of
          (HsForeign.Static {address = true, ...}, _) => pointer ("address (`&`)", ty)
        | (HsForeign.Static _, _) => function ty
        | (HsForeign.Dynamic, (T.TCon k, [fp, ft])) =>
            if k = T.arrowCon andalso pointsTo (fp, ft) then function ft
            else err (span, "a dynamic import of the type " ^ T.show ty ^ ", where 8.5.1 has `FunPtr ft -> ft`")
        | (HsForeign.Dynamic, _) => err (span, "a dynamic import of the type " ^ T.show ty ^ ", where 8.5.1 has `FunPtr ft -> ft`")
        | (HsForeign.Wrapper, (T.TCon k, [ft, r])) =>
            if k = T.arrowCon andalso (case ioArg r of SOME p => pointsTo (p, ft) | NONE => false) then function ft
            else err (span, "a wrapper of the type " ^ T.show ty ^ ", where 8.5.1 has `ft -> IO (FunPtr ft)`")
        | (HsForeign.Wrapper, _) => err (span, "a wrapper of the type " ^ T.show ty ^ ", where 8.5.1 has `ft -> IO (FunPtr ft)`")
      val rigids = skolemise names
    in
      unitValues := M.insert (!unitValues, nameKey var, Poly s);
      record ("bind", nameSpan var,
              fn () => E.Binding {scheme = {vars = List.map rigidName rigids, ctx = [], ty = T.substGen (rigids, ty)},
                                  params = []})
    end

  (* a class: its superclasses and methods *)
  fun classDecl (h, A.D ({span, ...}, A.DClass (cx, c, (bs, fds), body)), kinds) =
        let
          val vs = List.map A.binderName bs
          val key = K.keyOf c
          val vnames = List.map (fn A.Name (_, {name, ...}) => name) vs
          val n = length vnames
          val vname = String.concatWith "`, `" vnames
          val kinds = case List.find (fn (k, _) => k = key) kinds of SOME (_, ks) => ks | NONE => List.map (fn _ => T.KStar) vs
          (* MultiParamTypeClasses: a class's parameters are distinct *)
          val () = List.app (fn v => err (nameSpan v, "the class `" ^ nameText c ^ "` has the parameter `" ^ nameText v ^
                                                      "` twice, where a class's parameters are distinct"))
                     (twice nameText vs)
          fun param m =
            case List.find (fn (x, _) => x = m) (ListPair.zip (vnames, List.tabulate (n, fn i => i))) of
              SOME (_, i) => T.TGen i
            | NONE => raise Fail (span, "the context of the class `" ^ nameText c ^ "` names `" ^ m ^ "`, where only its " ^
                                        (if n = 1 then "variable `" else "variables `") ^ vname ^ "` may stand (4.3.1)")
          (* the context's assertions, each once: a context is a set of
             assertions (4.1.3), and one written twice is one superclass,
             one field of the dictionary; each at the class's variables *)
          val supers =
            List.foldl (fn (p, acc) => if List.exists (fn q => samePred (q, p)) acc then acc else acc @ [p]) []
              (K.contextPreds (#tycons (!genv), param) cx)
          fun isParam ty = case T.repr ty of T.TGen i => i < n | _ => false
          (* M23: the functional dependencies, by the places of the
             parameters, each side's once, in order *)
          fun places ns =
            List.foldl (fn (v, acc) =>
                          case List.find (fn (x, _) => x = nameText v) (ListPair.zip (vnames, List.tabulate (n, fn i => i))) of
                            SOME (_, i) => if List.exists (fn j => j = i) acc then acc else acc @ [i]
                          | NONE => (err (nameSpan v, "a functional dependency of the class `" ^ nameText c ^ "` names `" ^
                                                      nameText v ^ "`, which is not its parameter");
                                     acc))
              [] ns
          val fundeps = List.map (fn A.FunDep (l, r) => (places l, places r)) fds
          val () = if null fundeps then () else dependent := true
          val () = if isLibraryString key then stringClass := SOME key else ()
          (* the parameters the ones of `have` determine by the class's
             dependencies and its superclasses' (Jones 2000, 6.3) *)
          fun determinedBy (have : int list) : int list =
            let
              val own = List.map (fn (xs, ys) => (List.map T.TGen xs, List.map T.TGen ys)) fundeps
              fun step (have : int list) : int list =
                List.foldl (fn ((xs, ys), acc) =>
                              if List.all (fn x => List.exists (fn i => i = x) acc) (List.concat (List.map genIndices xs))
                              then List.foldl (fn (y, acc) => if List.exists (fn i => i = y) acc then acc else acc @ [y]) acc
                                     (List.concat (List.map genIndices ys))
                              else acc)
                  (closeOver (genIndices, op =) (have, List.concat (List.map withSupers supers))) own
              val have' = step have
            in
              if length have' = length have then have else determinedBy have'
            end
          val constrained = HsLanguage.has (languageOf h, HsLanguage.ConstrainedClassMethods)
          (* M24: each method's own variables in its order, by its key,
             which its default signature's take *)
          val ownOrder : string list M.map ref = ref M.empty
          val methods =
            List.concat
              (List.map
                 (fn A.D (_, A.DSig (ms, mc0, mt0)) =>
                       let
                         (* M24: a method's `forall` binds its own variables,
                            in its order, every one it names but its
                            class's; without one, a module that orders them
                            takes them left to right over its context and
                            then its type *)
                         val (binders, mc, mt) =
                           case (mc0, mt0) of
                             (NONE, A.T (_, A.TForall (bs, c, t))) => (SOME (List.map (fn A.Name (_, {name, ...}) => name) bs), c, t)
                           | _ => (NONE, mc0, mt0)
                         fun isClassVar m = List.exists (fn v => v = m) vnames
                         val ctxVars = case mc of SOME t => K.tyVars t | NONE => []
                         (* a variable a `forall` leaves unbound, refused
                            below, after its binders, so that the rest is
                            read (M24b) *)
                         val written =
                           case binders of
                             SOME bs => bs @ List.filter (fn m => not (List.exists (fn b => b = m) bs)) (ctxVars @ K.tyVars mt)
                           | NONE => if ordered h then ctxVars @ K.tyVars mt else K.tyVars mt @ ctxVars
                         val () =
                           case binders of
                             SOME bs =>
                               (case List.find isClassVar bs of
                                  SOME v => err (A.spanOfTy mt0, "the `forall` of the method `" ^ nameText (hd ms) ^
                                                                 "` binds the class's variable `" ^ v ^ "`, which its class binds")
                                | NONE =>
                                    case List.find (fn m => not (isClassVar m) andalso not (List.exists (fn b => b = m) bs))
                                           (ctxVars @ K.tyVars mt) of
                                      SOME v => err (A.spanOfTy mt0, "the type variable `" ^ v ^ "` is not in scope: a " ^
                                                                     "signature with `forall` binds every variable it " ^
                                                                     "names but those in scope (ExplicitForAll)")
                                    | NONE => ())
                           | NONE => ()
                         val others = List.filter (fn m => not (isClassVar m)) written
                         val others = List.foldl (fn (n, acc) => if List.exists (fn m => m = n) acc then acc else acc @ [n]) [] others
                         val () = List.app (fn m => ownOrder := M.insert (!ownOrder, nameKey m, others)) ms
                         val names = vnames @ others
                         val vars = ref (ListPair.foldl (fn (v, k, m) => M.insert (m, v, k)) M.empty (vnames, kinds))
                         val kenv = {env = #tycons (!genv), classKind = classKindOf, vars = vars}
                         val () = (K.checkContext kenv mc; K.checkType kenv (mt, T.KStar)) handle HsSource.Error e => err e
                         val () =
                           if isSome binders andalso feature (h, HsLanguage.ScopedTypeVariables) then
                             List.app (fn m => methodScopes := M.insert (!methodScopes, nameKey m,
                                                                          (others, List.map (fn n => case M.find (!vars, n) of
                                                                                                        SOME k => T.defaultKind k
                                                                                                      | NONE => T.KStar)
                                                                                     others)))
                               ms
                           else ()
                         val own = {vars = length names, ctx = K.contextPreds (#tycons (!genv), varIndex names) mc,
                                    ty = K.convert (#tycons (!genv), varIndex names) mt}
                         (* 4.3.1: a method's type mentions its class's variable;
                            each of a class of several, without which a use
                            of the method does not say its instance, or one
                            those it mentions determine (M23) *)
                         val mentioned =
                           List.map (fn i => List.nth (vnames, i))
                             (determinedBy (List.mapPartial (fn (v, i) => if List.exists (fn m => m = v) (K.tyVars mt) then SOME i
                                                                         else NONE)
                                              (ListPair.zip (vnames, List.tabulate (n, fn i => i)))))
                         val () =
                           (* AllowAmbiguousTypes lifts the rule (M24) *)
                           case (feature (h, HsLanguage.AllowAmbiguousTypes),
                                 List.filter (fn v => not (List.exists (fn m => m = v) mentioned)) vnames) of
                             (true, _) => ()
                           | (_, []) => ()
                           | (_, missing) =>
                               List.app (fn m => err (nameSpan m,
                                                      hinted (h, "the type of the method `" ^ nameText m ^
                                                                 "` does not mention the class's variable `" ^
                                                                 (if n = 1 then vname ^ "` (4.3.1)"
                                                                  else hd missing ^ "`, so a use of it does not say its " ^
                                                                       "instance: an ambiguous type (MultiParamTypeClasses" ^
                                                                       (if null fundeps then ", without functional dependencies)"
                                                                        else ", nor do the class's functional dependencies " ^
                                                                             "determine it)")),
                                                              HsLanguage.One "AllowAmbiguousTypes")))
                                 ms
                         (* ConstrainedClassMethods lifts 4.3.1's rule *)
                         val () =
                           if not constrained andalso List.exists (fn {tys, ...} => List.exists isParam tys) (#ctx own) then
                             err (span, hinted (h, "a method's context constrains its class's " ^
                                                   (if n = 1 then "variable `" else "variables `") ^ vname ^ "` (4.3.1)",
                                                HsLanguage.One "ConstrainedClassMethods"))
                           else ()
                       in
                         List.map (fn m => (nameKey m, own)) ms
                       end
                   | _ => [])
                 (getOpt (body, [])))
          val {values, tycons, classes, cons, fields, methods = ms, specified} = !genv
          val values' =
            List.foldl (fn ((k, own : T.scheme), m) =>
                          M.insert (m, k, {vars = #vars own, ctx = {cls = key, tys = List.tabulate (n, T.TGen)} :: #ctx own,
                                           ty = #ty own}))
              values methods
          (* the methods its body gives a default, which an instance that
             leaves one out takes (4.3.2), in the methods' order *)
          val bound = List.concat (List.map bkeys (collect (List.map (fn d => (h, d)) (getOpt (body, [])))))
          val defaults = List.filter (fn m => List.exists (fn b => b = m) bound) (List.map #1 methods)
          (* DefaultSignatures: a default method's own signature, the
             method's type with a context of its own, which an instance
             that takes the default gives at its types; kept beside the
             method's scheme, by its key and " default" *)
          val defaultSigs =
            List.concat
              (List.map
                 (fn A.D ({span = dspan, ...}, A.DDefaultSig (ms, mc0, mt0)) =>
                       let
                         (* M24b: its `forall` binds its own variables, as a
                            method's does, every one it names but its
                            class's *)
                         val (binders, mc, mt) =
                           case (mc0, mt0) of
                             (NONE, A.T (_, A.TForall (bs, c, t))) => (SOME (List.map (fn A.Name (_, {name, ...}) => name) bs), c, t)
                           | _ => (NONE, mc0, mt0)
                         fun isClassVar m = List.exists (fn v => v = m) vnames
                         val ctxVars = case mc of SOME t => K.tyVars t | NONE => []
                         val () =
                           case binders of
                             SOME bs =>
                               (case List.find isClassVar bs of
                                  SOME v => err (A.spanOfTy mt0, "the `forall` of the default signature of `" ^
                                                                 nameText (hd ms) ^ "` binds the class's variable `" ^ v ^
                                                                 "`, which its class binds")
                                | NONE =>
                                    case List.find (fn m => not (isClassVar m) andalso not (List.exists (fn b => b = m) bs))
                                           (K.tyVars mt @ ctxVars) of
                                      SOME v => err (A.spanOfTy mt0, "the type variable `" ^ v ^ "` is not in scope: a " ^
                                                                     "signature with `forall` binds every variable it " ^
                                                                     "names but those in scope (ExplicitForAll)")
                                    | NONE => ())
                           | NONE => ()
                         val others =
                           List.filter (fn m => not (isClassVar m))
                             (case binders of
                                SOME bs => bs @ List.filter (fn m => not (List.exists (fn b => b = m) bs)) (K.tyVars mt @ ctxVars)
                              | NONE => K.tyVars mt @ ctxVars)
                         val others = List.foldl (fn (n, acc) => if List.exists (fn m => m = n) acc then acc else acc @ [n]) [] others
                         (* M24: in its method's order, which a module that
                            orders them may take from a `forall` or a
                            context, so that the same type compares equal:
                            each of the method's own variables is the
                            default's that stands where it does in the two
                            types (M24b: a default signature may name them
                            otherwise), else the default's of its name *)
                         val order = case ms of m :: _ => getOpt (M.find (!ownOrder, nameKey m), []) | [] => []
                         val ownTy = case ms of
                                       m :: _ => Option.map (fn (_, own : T.scheme) => #ty own)
                                                   (List.find (fn (k, _) => k = nameKey m) methods)
                                     | [] => NONE
                         fun walk (a, b, acc) =
                           case (T.repr a, T.repr b) of
                             (T.TGen i, T.TGen j) =>
                               if i < n orelse j < n then acc
                               else
                                 let val d = List.nth (others, j - n)
                                 in if List.exists (fn (i', d') => i' = i orelse d' = d) acc then acc else acc @ [(i, d)] end
                           | (T.TAp (f, x), T.TAp (g, y)) => walk (x, y, walk (f, g, acc))
                           | _ => acc
                         val walked =
                           case ownTy of
                             SOME t => (walk (t, K.convert (#tycons (!genv), varIndex (vnames @ others)) mt, [])
                                        handle HsSource.Error _ => [] | Fail _ => [])
                           | NONE => []
                         val matched = List.map #2 walked
                         val inOrder =
                           List.mapPartial
                             (fn (m, i) =>
                                case List.find (fn (i', _) => i' = i) walked of
                                  SOME (_, d) => SOME d
                                | NONE =>
                                    if List.exists (fn d => d = m) others andalso not (List.exists (fn d => d = m) matched)
                                    then SOME m
                                    else NONE)
                             (ListPair.zip (order, List.tabulate (length order, fn k => n + k)))
                         val others = inOrder @ List.filter (fn d => not (List.exists (fn x => x = d) inOrder)) others
                         val names = vnames @ others
                         val vars = ref (ListPair.foldl (fn (v, k, m) => M.insert (m, v, k)) M.empty (vnames, kinds))
                         val kenv = {env = #tycons (!genv), classKind = classKindOf, vars = vars}
                         val () = (K.checkContext kenv mc; K.checkType kenv (mt, T.KStar)) handle HsSource.Error e => err e
                         val dflt = {vars = length names, ctx = K.contextPreds (#tycons (!genv), varIndex names) mc,
                                     ty = K.convert (#tycons (!genv), varIndex names) mt}
                         (* M24b: under ScopedTypeVariables a `forall`'s
                            variables stand over the default, in its
                            scheme's order, as a method's over its *)
                         val () =
                           if isSome binders andalso feature (h, HsLanguage.ScopedTypeVariables) then
                             List.app (fn m => methodScopes := M.insert (!methodScopes, nameKey m ^ " default",
                                                                          (others, List.map (fn x => case M.find (!vars, x) of
                                                                                                       SOME k => T.defaultKind k
                                                                                                     | NONE => T.KStar)
                                                                                     others)))
                               ms
                           else ()
                       in
                         List.mapPartial
                           (fn m =>
                              case List.find (fn (k, _) => k = nameKey m) methods of
                                NONE => (err (nameSpan m, "the default signature of `" ^ nameText m ^ "` is of no method of the " ^
                                                          "class `" ^ nameText c ^ "` (DefaultSignatures)");
                                         NONE)
                              | SOME (_, own : T.scheme) =>
                                  if #vars own <> #vars dflt orelse not (eqTy (#ty own, #ty dflt)) then
                                    (err (dspan, "the default signature of `" ^ nameText m ^ "` has the type `" ^ T.show (#ty dflt) ^
                                                 "`, where a default signature has the method's type, `" ^ T.show (#ty own) ^
                                                 "`, with a context of its own (DefaultSignatures)");
                                     NONE)
                                  else if not (List.exists (fn b => b = nameKey m) bound) then
                                    (err (dspan, "the default signature of `" ^ nameText m ^ "` has no default method in the " ^
                                                 "class's body (DefaultSignatures)");
                                     NONE)
                                  else SOME (nameKey m ^ " default", dflt))
                           ms
                       end
                   | _ => [])
                 (getOpt (body, [])))
        in
          genv := {values = values', tycons = tycons, cons = cons, fields = fields,
                   classes = C.addClass (classes, {key = key, supers = supers, methods = List.map #1 methods, kinds = kinds,
                                                   defaults = defaults, fundeps = fundeps}),
                   methods = List.foldl (fn ((k, own), m) => M.insert (m, k, {cls = key, scheme = own})) ms (methods @ defaultSigs),
                   (* M24: a method's variables are specified, its class's
                      first *)
                   specified = if ordered h then List.foldl (fn ((k, _), m) => M.insert (m, k, ())) specified methods
                               else specified}
        end
    | classDecl _ = ()

  fun addInstance (i : C.instance, span) =
    let
      val {values, tycons, classes, cons, fields, methods, specified} = !genv
      (* an instance of another of the same head, its variables apart *)
      val twin =
        if #tycon i <> "" andalso not (C.byMatching (classes, #cls i)) then isSome (C.findInstance (classes, #cls i, #tycon i))
        else List.exists (fn j => isSome (matches (j, #head i)) andalso isSome (matches (i, #head j))) (C.ofClass (classes, #cls i))
    in
      if twin then
        err (span, "two instances of `" ^ T.nameOfKey (#cls i) ^ "` at `" ^
                   (if #tycon i <> "" then T.nameOfKey (#tycon i) else String.concatWith " " (List.map T.showArg (#head i))) ^
                   "`, where a program has one")
      else genv := {values = values, tycons = tycons, classes = C.addInstance (classes, i), cons = cons, fields = fields,
                    methods = methods, specified = specified}
    end

  (* an instance's head of Haskell 98's shape: its type constructor and
     variables. With `synonyms` a synonym is expanded first, and with
     `flexible` a head of another shape is NONE (the haskell2010 roadmap's
     M22); a written instance's are the module's TypeSynonymInstances and
     FlexibleInstances, a deriving declaration's neither. *)
  fun headOfShape ({synonyms, flexible}, span, t : A.ty) : (string * string list) option =
    let
      fun astHead (A.T (_, x)) = case x of A.TApp (f, _) => astHead f | A.TParen u => astHead u | A.TSig (u, _) => astHead u | A.TCon n => SOME n | _ => NONE
      val () =
        case astHead t of
          SOME n =>
            (case K.find (#tycons (!genv), K.keyOf n) of
               SOME {synonym = SOME _, ...} =>
                 if synonyms then ()
                 else raise Fail (span, hinted (!home, "an instance at the type synonym `" ^ nameText n ^ "`, where an instance " ^
                                                       "is at a data type or a newtype (4.3.2)",
                                                HsLanguage.One "TypeSynonymInstances"))
             | _ => ())
        | NONE => ()
      val names = K.tyVars t
      val ht = K.convert (#tycons (!genv), varIndex names) t
      val (hd, args) = T.spine ht
      val distinct = List.all (fn (i, a) => case T.repr a of T.TGen j => i = j | _ => false)
                       (ListPair.zip (List.tabulate (length args, fn i => i), args))
      val shape = "an instance's type is a type constructor applied to distinct type variables (4.3.2)" ^
                  (if synonyms then ", which FlexibleInstances lifts" else "")
    in
      case hd of
        T.TCon tc =>
          if distinct andalso length args = length names then SOME (tc, names)
          else if flexible then NONE
          else raise Fail (span, hinted (!home, shape, HsLanguage.One "FlexibleInstances"))
      | _ => if flexible then NONE else raise Fail (span, hinted (!home, shape, HsLanguage.One "FlexibleInstances"))
    end

  fun instanceHead (h, span, t) =
    headOfShape ({synonyms = HsLanguage.has (languageOf h, HsLanguage.TypeSynonymInstances),
                  flexible = HsLanguage.has (languageOf h, HsLanguage.FlexibleInstances)}, span, t)

  (* the variables of an instance's types, each once, in order *)
  fun headNames ts = List.foldl (fn (t, acc) => acc @ List.filter (fn n => not (List.exists (fn m => m = n) acc)) (K.tyVars t)) [] ts

  (* how an instance may overlap another: its pragma's, else under
     OverlappingInstances both ways *)
  fun overlapOf (h, ov) =
    case ov of
      SOME A.Overlappable => C.Overlappable
    | SOME A.Overlapping => C.Overlapping
    | SOME A.Overlaps => C.Overlaps
    | SOME A.Incoherent => C.Incoherent
    | NONE => if HsLanguage.has (languageOf h, HsLanguage.OverlappingInstances) then C.Overlaps else C.Exclusive

  (* An instance's head: of Haskell 98's shape, at a type constructor and
     variables, which overlaps no other, or another, its types over its
     variables, found by matching (the roadmap's M22) *)
  datatype shape = Simple of string * string list | Flexible of string list * T.ty list

  fun instanceShape (h, span, cls, ov, ts : A.ty list) =
    let
      val params = case classKindOf cls of SOME ks => length ks | NONE => length ts
      val () = if params = length ts then ()
               else raise Fail (span, "the instance gives the class `" ^ T.nameOfKey cls ^ "` " ^ Int.toString (length ts) ^
                                      (if length ts = 1 then " type" else " types") ^ ", where it has " ^ Int.toString params ^
                                      (if params = 1 then " parameter" else " parameters"))
      fun flexible () =
        let val names = headNames ts
        in Flexible (names, List.map (K.convert (#tycons (!genv), varIndex names)) ts) end
    in
      case ts of
        [t] =>
          (case instanceHead (h, span, t) of
             SOME (tc, names) =>
               if overlapOf (h, ov) = C.Exclusive then Simple (tc, names)
               else Flexible (names, C.simpleHead (tc, length names))
           | NONE => flexible ())
      | _ =>
          (* MultiParamTypeClasses without FlexibleInstances: each type of
             Haskell 98's shape, its variables distinct *)
          if not (HsLanguage.has (languageOf h, HsLanguage.FlexibleInstances)) andalso
             (List.exists (fn t => not (isSome (instanceHead (h, span, t)))) ts orelse
              length (headNames ts) <> length (List.concat (List.map K.tyVars ts)))
          then raise Fail (span, hinted (h, "an instance's types are each a type constructor applied to distinct type " ^
                                            "variables, all of them distinct, which FlexibleInstances lifts",
                                         HsLanguage.One "FlexibleInstances"))
          else flexible ()
    end

  (* the Paterson conditions on an instance's context, that its reduction
     ends (GHC's, `ghc/docs/users_guide/exts/instances.rst`, "Instance
     termination rules"), unless UndecidableInstances, which an instance
     of a class with functional dependencies keeps (`kept`, D35's (iii)):
     no variable more often in an assertion than in the head, and an
     assertion smaller than the head, its constructors and variables
     counted *)
  fun paterson (h, span, head : T.ty list, ctx : T.pred list, kept) =
    if not kept andalso HsLanguage.has (languageOf h, HsLanguage.UndecidableInstances) then ()
    else
      let
        fun leaves t = case T.repr t of T.TAp (a, b) => leaves a @ leaves b | t' => [t']
        fun all ts = List.concat (List.map leaves ts)
        fun occ (i, ts) = length (List.filter (fn T.TGen j => i = j | _ => false) (all ts))
        val hs = all head
      in
        List.app (fn p as {tys, ...} =>
                    let val gens = List.mapPartial (fn T.TGen i => SOME i | _ => NONE) (all tys)
                    in
                      if List.exists (fn i => occ (i, tys) > occ (i, head)) gens orelse length (all tys) >= length hs then
                        let
                          val msg = "the instance's context `" ^ T.showPred p ^ "` is no smaller than its head, so " ^
                                    "solving it may not end (GHC's Paterson conditions), which UndecidableInstances lifts" ^
                                    (if kept then " but for an instance of a class with functional dependencies (D35)" else "")
                        in
                          (* an instance of a class with functional dependencies
                             keeps them under UndecidableInstances: no hint *)
                          raise Fail (span, if kept then msg else hinted (h, msg, HsLanguage.One "UndecidableInstances"))
                        end
                      else ()
                    end)
          ctx
      end

  (* M23: under FunctionalDependencies, an instance's context may name
     variables its head has not, for the context's dependencies to
     determine: the instance's variables are its head's, then those, and
     it is found by matching *)
  fun instanceShapeCx (h, span, cls, ov, cx, ts : A.ty list) =
    let
      val shape = instanceShape (h, span, cls, ov, ts)
      val inHead = headNames ts
      val extra =
        if HsLanguage.has (languageOf h, HsLanguage.FunctionalDependencies) then
          List.foldl (fn (v, acc) => if List.exists (fn m => m = v) (inHead @ acc) then acc else acc @ [v]) []
            (case cx of SOME t => K.tyVars t | NONE => [])
        else []
    in
      case (shape, extra) of
        (_, []) => shape
      | (Simple (tc, names), _) => Flexible (names @ extra, C.simpleHead (tc, length names))
      | (Flexible (names, hd), _) => Flexible (names @ extra, hd)
    end

  (* `apart (as, bs)`: where the types `as`, over `TGen`s of their own, and
     `bs`, over theirs, unify, the two sides' types under the unifier,
     each side's variables apart (`resolve (true, t)` for one of `as`) *)
  fun apart (as_ : T.ty list, bs : T.ty list) : (bool * T.ty -> T.ty) option =
    let
      val binds : ((bool * int) * (bool * T.ty)) list ref = ref []
      fun walk (s, t) =
        case t of
          T.TGen i =>
            (case List.find (fn ((s', j), _) => s' = s andalso j = i) (!binds) of
               SOME (_, u) => walk u
             | NONE => (s, t))
        | _ => (s, t)
      fun occurs (v, x) =
        case walk x of
          (s, T.TGen j) => v = (s, j)
        | (s, T.TAp (a, b)) => occurs (v, (s, a)) orelse occurs (v, (s, b))
        | _ => false
      fun bind (v, x) = if occurs (v, x) then false else (binds := (v, x) :: !binds; true)
      fun go (a, b) =
        case (walk a, walk b) of
          ((s, T.TGen i), b' as (s', T.TGen j)) => (s = s' andalso i = j) orelse bind ((s, i), b')
        | ((s, T.TGen i), b') => bind ((s, i), b')
        | (a', (s, T.TGen i)) => bind ((s, i), a')
        | ((s, T.TAp (f, x)), (s', T.TAp (g, y))) => go ((s, f), (s', g)) andalso go ((s, x), (s', y))
        | ((_, T.TCon c), (_, T.TCon d)) => c = d
        | _ => false
      fun resolve x =
        case walk x of
          (s, T.TGen i) => T.TCon ((if s then "'" else "`") ^ Int.toString i)
        | (s, T.TAp (a, b)) => T.TAp (resolve (s, a), resolve (s, b))
        | (_, t) => t
    in
      if ListPair.allEq (fn (a, b) => go ((true, a), (false, b))) (as_, bs) then SOME resolve else NONE
    end

  (* An instance of a class with functional dependencies, under D35's
     (iii), the conditions of Sulzmann et al. 2007, each said by name:
     no pragma of overlap (their Paterson conditions exclude overlap, Def.
     11); the Bound Variable Condition (Def. 8); the Coverage Condition of
     each dependency (Def. 7), the class's dependencies of one left side
     taken as one (Def. 18-21), which an instance under
     UndecidableInstances may break only where that one is full (Def. 13),
     its determined arguments share no variable (Def. 19), and the
     Terminating Weak Coverage Condition holds (Def. 14); and the
     Consistency Condition with every instance before it (Def. 6). The
     Paterson conditions are kept under UndecidableInstances (`paterson`). *)
  fun fundepConditions (h, span, cls, ov, names : string list, inHead : int, head : T.ty list, ctx : T.pred list) =
    let
      val fds = fundepsOf cls
      val n = length head
      val cname = "`" ^ T.nameOfKey cls ^ "`"
      fun sorted is = ListSort.sortUnique Int.compare is
      fun union (a, b) = a @ List.filter (fn j => not (List.exists (fn i => i = j) a)) b
      fun minus (a, b) = List.filter (fn i => not (List.exists (fn j => j = i) b)) a
      fun subset (a, b) = List.all (fn i => List.exists (fn j => j = i) b) a
      (* each left side's dependencies merged, with how many there were *)
      val merged =
        List.foldl (fn ((xs, ys), acc) =>
                      let val d = sorted xs
                      in
                        case List.find (fn (d', _, _) => d' = d) acc of
                          SOME _ => List.map (fn (d', r, k) => if d' = d then (d', union (r, minus (ys, d)), k + 1) else (d', r, k)) acc
                        | NONE => acc @ [(d, minus (ys, d), 1)]
                      end)
          [] fds
      fun vars is = List.concat (List.map genIndices (at (head, is)))
      fun nameOf i = List.nth (names, i) handle Subscript => "?"
      (* the instance's types with its variables' names *)
      fun named t = T.substGen (List.map (fn m => T.TRigid {id = 0, name = m ^ "_0"}) names, t)
      fun args is = String.concatWith " " (List.map (fn i => T.showArg (named (List.nth (head, i)))) is)
      fun depText (xs, ys) = "at `" ^ args xs ^ " -> " ^ args ys ^ "`"
      fun refuse msg = raise Fail (span, msg)
      val undecidable = HsLanguage.has (languageOf h, HsLanguage.UndecidableInstances)
      val () =
        if overlapOf (h, ov) = C.Exclusive then ()
        else refuse ("an instance of " ^ cname ^ ", a class with functional dependencies, that may overlap another is not " ^
                     "supported by rhc: the conditions under which its improvement is sound and ends exclude overlap " ^
                     "(Sulzmann et al. 2007, Def. 5 and 11; the haskell2010 roadmap's D35)")
      val () =
        case List.filter (fn i => i >= inHead) (List.concat (List.map (fn {tys, ...} => List.concat (List.map genIndices tys)) ctx)) of
          [] => ()
        | i :: _ => refuse ("the instance's context names `" ^ nameOf i ^ "`, which its head does not, where an instance of " ^
                            cname ^ ", a class with functional dependencies, has the Bound Variable Condition (Sulzmann et " ^
                            "al. 2007, Def. 8)")
      val supers = List.concat (List.map withSupers ctx)
      fun coverage (d, r, k) =
        let
          val missing = minus (vars r, vars d)
          (* what the determining arguments determine through the context *)
          val determined = closeOver (genIndices, op =) (vars d, supers)
        in
          if null missing then ()
          else if not undecidable then
            refuse (hinted (h, "the instance's determined " ^ (if length r = 1 then "argument has" else "arguments have") ^
                               " the variable `" ^ nameOf (hd missing) ^ "`, which its determining ones have not: the " ^
                               "Coverage Condition of the functional dependency " ^ depText (d, r) ^ " of " ^ cname ^
                               " (Sulzmann et al. 2007, Def. 7), which UndecidableInstances relaxes to the Terminating " ^
                               "Weak Coverage Condition (Def. 14)",
                            HsLanguage.One "UndecidableInstances"))
          else if length (union (d, r)) < n then
            refuse ("an instance that breaks the Coverage Condition of the functional dependency " ^ depText (d, r) ^ " of " ^
                    cname ^ ", which is not full, even with the class's others of its left side (Sulzmann et al. 2007, " ^
                    "Def. 13 and 18-21), is not supported by rhc: its improvement may not be confluent (D35)")
          else if k > 1 andalso
                  List.exists (fn (i, j) => i < j andalso List.exists (fn v => List.exists (fn w => v = w) (vars [j])) (vars [i]))
                    (List.concat (List.map (fn i => List.map (fn j => (i, j)) r) r)) then
            refuse ("the instance's determined arguments share a variable, so the functional dependencies of " ^ cname ^
                    " of one left side are not one (Sulzmann et al. 2007, Def. 19), and the instance, which breaks their " ^
                    "Coverage Condition, is not supported by rhc (D35)")
          else if not (subset (vars r, determined)) then
            refuse ("the instance's determined variable `" ^ nameOf (hd (minus (vars r, determined))) ^ "` is determined " ^
                    "neither by its determining arguments nor through its context's functional dependencies: the Weak " ^
                    "Coverage Condition of " ^ depText (d, r) ^ " of " ^ cname ^ " (Sulzmann et al. 2007, Def. 12)")
          else
            case List.filter (fn i => case List.nth (head, i) of T.TGen _ => false | _ => true) r of
              [] => ()
            | i :: _ =>
                refuse ("an instance that breaks the Coverage Condition of the functional dependency " ^ depText (d, r) ^
                        " of " ^ cname ^ " where its determined argument `" ^ T.showArg (named (List.nth (head, i))) ^
                        "` is not a variable is not supported by rhc: the Terminating Weak Coverage Condition (Sulzmann " ^
                        "et al. 2007, Def. 14), without which improvement may not end (D35)")
        end
      val () = List.app coverage merged
      fun consistent (j : C.instance) =
        List.app (fn (xs, ys) =>
                    case apart (at (head, xs), at (#head j, xs)) of
                      SOME resolve =>
                        if eqTys (List.map (fn t => resolve (true, t)) (at (head, ys)),
                                  List.map (fn t => resolve (false, t)) (at (#head j, ys)))
                        then ()
                        else refuse ("the instance and `" ^ T.showPred {cls = cls, tys = #head j} ^ "` agree on the determining " ^
                                     "arguments of the functional dependency " ^ depText (xs, ys) ^ " of " ^ cname ^
                                     " and not on the determined ones: the Consistency Condition (Sulzmann et al. 2007, Def. 6)")
                    | NONE => ())
          fds
    in
      List.app consistent (C.ofClass (#classes (!genv), cls))
    end

  fun writtenInstance (h, A.D ({span, ...}, A.DInstance (ov, cx, c, ts, _))) =
        (let
           val cls = K.keyOf c
           (* 4.3.2: an instance is of a class, not of a type *)
           val () = case (classKindOf cls, K.find (#tycons (!genv), cls)) of
                      (NONE, SOME tc) => raise Fail (nameSpan c, K.typeAsClass (c, tc, "4.3.2"))
                    | _ => ()
           val shape = instanceShapeCx (h, span, cls, ov, cx, ts)
           val names = case shape of Simple (_, names) => names | Flexible (names, _) => names
           val () = case shape of
                      Simple (tc, _) =>
                        (case K.find (#tycons (!genv), tc) of
                           SOME {synonym = SOME _, ...} =>
                             raise Fail (span, hinted (h, "an instance at the type synonym `" ^ T.nameOfKey tc ^ "`, where an " ^
                                                          "instance is at a data type or newtype (4.3.2)",
                                                       HsLanguage.One "TypeSynonymInstances"))
                         | _ => ())
                    | Flexible _ => ()
           val vars = ref M.empty
           val kenv = {env = #tycons (!genv), classKind = classKindOf, vars = vars}
           val () = (K.checkContext kenv cx;
                     case classKindOf cls of
                       SOME ks => if length ks = length ts then ListPair.app (fn (t, k) => K.checkType kenv (t, k)) (ts, ks) else ()
                     | _ => ())
                    handle HsSource.Error e => err e
           val ctx = K.contextPreds (#tycons (!genv), varIndex names) cx
           val (tc, head) = case shape of Simple (tc, names) => (tc, C.simpleHead (tc, length names)) | Flexible (_, hd) => ("", hd)
           (* M23: the variables of the head, and the context's others, which
              the context's dependencies are to determine from them *)
           val inHead = length (headNames ts)
           val dependencies = not (null (fundepsOf cls))
           val () =
             if dependencies orelse length names = inHead then ()
             else
               let val determined = closeOver (genIndices, op =) (List.tabulate (inHead, fn i => i), List.concat (List.map withSupers ctx))
               in
                 case List.filter (fn i => not (List.exists (fn j => j = i) determined)) (List.tabulate (length names, fn i => i)) of
                   [] => ()
                 | i :: _ =>
                     raise Fail (span, "the instance's context names `" ^ List.nth (names, i) ^ "`, which its head does not, " ^
                                       "nor do the context's functional dependencies determine it from the head's: an " ^
                                       "ambiguous context (4.3.2)")
               end
           val () = if dependencies then fundepConditions (h, span, cls, ov, names, inHead, head, ctx) else ()
           val () = paterson (h, span, head, ctx, dependencies)
         in
           addInstance ({id = if tc <> "" then C.instanceId (cls, tc) else C.flexId (cls, head), cls = cls, tycon = tc,
                         vars = length names, head = head, ctx = ctx, derived = false, home = h, overlap = overlapOf (h, ov)},
                        span)
         end
         handle Fail e => err e)
    | writtenInstance _ = ()

  (* the derived instances of a data type, their contexts empty until the
     fixpoint; each with the types of its fields *)
  (* a constructor as deriving reads it *)
  fun derivedConstr (A.C (_, x)) : HsDerive.constr =
    let
      val (n, arity, fields, isInf) =
        case x of
          A.CPlain (n, args) => (n, length args, [], false)
        | A.CInfix (_, n, _) => (n, 2, [], true)
        | A.CRec (n, fs) => let val vs = List.concat (List.map (fn A.Field (_, vs, _, _) => vs) fs) in (n, length vs, vs, false) end
        | A.CEx (_, _, k) => let val {name, arity, fields, isInfix, ...} = derivedConstr k in (name, arity, fields, isInfix) end
    in
      {name = n, arity = arity, fields = fields, isInfix = isInf, fixity = getOpt (!fixityOfKey (nameKey n), (A.Infixl, 9)),
       shapes = []}
    end
  fun withShapes ({name, arity, fields, isInfix, fixity, ...} : HsDerive.constr, shapes) : HsDerive.constr =
    {name = name, arity = arity, fields = fields, isInfix = isInfix, fixity = fixity, shapes = shapes}

  (* the number of parameters a class's argument takes: 0 for a class of
     types, 1 for one of type constructors as Functor; of a class of
     several parameters, its last's, the data type's in a deriving *)
  fun classArity cls =
    case C.findClass (#classes (!genv), cls) of
      SOME {kinds = kinds as _ :: _, ...} =>
        let fun go k = case T.kindRepr k of T.KFun (_, r) => 1 + go r | _ => 0 in go (List.last kinds) end
    | _ => 0

  (* a data type's declaration as deriving reads it: its context, name,
     parameters, constructors and deriving clauses *)
  fun dataParts x =
    case x of
      A.DData (cx, c, vs, cs, ds) => SOME ((cx, c, List.map A.binderName vs, cs), ds)
    | A.DNewtype (cx, c, vs, k, ds) => SOME ((cx, c, List.map A.binderName vs, [k]), ds)
    | _ => NONE

  (* how a class is derived (DerivingStrategies): by the scheme, chapter
     10's and DeriveFunctor's (stock), as an instance of no method of its
     own (DeriveAnyClass), as the instance of a newtype's field's type
     (GeneralizedNewtypeDeriving) or of a type written (DerivingVia), its
     dictionary cast whole (D37), or not, and why. With no strategy named,
     stock where the scheme has the class (E5's P18n), else anyclass where
     DeriveAnyClass is on (C6), else a newtype's by GND, as GHC chooses;
     never Functor's without DeriveFunctor *)
  datatype how = ByStock | ByAnyclass | ByNewtype | ByVia of A.ty | Refused of string * HsLanguage.wants option

  (* what would derive a class rhc does not: GHC's deriving extensions,
     and for any other class DeriveAnyClass or a newtype's
     GeneralizedNewtypeDeriving (the haskell2010 roadmap's D11) *)
  fun derivers cls =
    case cls of
      "Functor" => HsLanguage.One "DeriveFunctor"
    | "Foldable" => HsLanguage.One "DeriveFoldable"
    | "Traversable" => HsLanguage.AllOf ["DeriveTraversable", "DeriveFunctor", "DeriveFoldable"]
    | "Data" => HsLanguage.One "DeriveDataTypeable"
    | "Generic" => HsLanguage.One "DeriveGeneric"
    | "Lift" => HsLanguage.One "DeriveLift"
    | _ => HsLanguage.AnyOf ["DeriveAnyClass", "GeneralizedNewtypeDeriving"]

  (* what would derive a class rhc does not derive by the scheme, for a
     data type or a newtype: GND derives for a newtype alone *)
  fun deriversFor (cls, isNewtype) =
    case derivers cls of
      HsLanguage.AnyOf ["DeriveAnyClass", "GeneralizedNewtypeDeriving"] =>
        if isNewtype then derivers cls else HsLanguage.One "DeriveAnyClass"
    | w => w

  (* a refusal's message, with its hint where it has one *)
  fun withHint (_, m, NONE) = m
    | withHint (h, m, SOME w) = hinted (h, m, w)

  (* the classes chapter 10's scheme derives, looked up once for each
     declaration that derives and before any of its instances, in this
     order, as a unit's entry records its reads; Functor looked up only
     where DeriveFunctor or DeriveAnyClass is on *)
  fun derivable () = List.mapPartial (fn n => prelude ("t", n)) ["Eq", "Ord", "Enum", "Bounded", "Show", "Read", "Ix"]

  fun howDerived (h, derivable, strategy, cn, tyName, isNewtype) =
    let
      val cls = K.keyOf cn
      val lang = languageOf h
      val functorOn = HsLanguage.has (lang, HsLanguage.DeriveFunctor)
      val anyOn = HsLanguage.has (lang, HsLanguage.DeriveAnyClass)
      val gndOn = HsLanguage.has (lang, HsLanguage.GeneralizedNewtypeDeriving)
      val scheme = List.exists (fn d => d = cls) derivable
      val isFunctor = not scheme andalso (functorOn orelse anyOn) andalso SOME cls = prelude ("t", "Functor")
      val stock = scheme orelse (isFunctor andalso functorOn)
      val only = "only Eq, Ord, Enum, Bounded, Show, Read and Ix can" ^ (if functorOn then ", and Functor under DeriveFunctor" else "")
      (* with GND on and no strategy, a newtype's stock classes stay stock
         (E5's P18n) but Enum, which the scheme derives for an enumeration
         alone and GHC by GND *)
      val stockFirst = stock andalso not (gndOn andalso isNewtype andalso SOME cls = prelude ("t", "Enum"))
    in
      (* 4.3.3: what is derived is a class, not a type *)
      case (classKindOf cls, K.find (#tycons (!genv), cls)) of
        (NONE, SOME tc) => Refused (K.typeAsClass (cn, tc, "4.3.3"), NONE)
      | _ =>
      case strategy of
        SOME A.Stock =>
          if stock then ByStock
          else Refused ("the class `" ^ nameText cn ^ "` cannot be derived by the stock strategy: " ^ only ^ " (DerivingStrategies)",
                        case derivers (nameText cn) of HsLanguage.AnyOf _ => NONE | w => SOME w)
      | SOME A.Anyclass =>
          if anyOn then ByAnyclass
          else Refused ("`" ^ nameText cn ^ "` is derived by the anyclass strategy, which needs DeriveAnyClass",
                        SOME (HsLanguage.One "DeriveAnyClass"))
      | SOME A.Newtype =>
          if not gndOn then
            Refused ("`" ^ nameText cn ^ "` is derived for `" ^ tyName ^ "` by the newtype strategy, which needs " ^
                     "GeneralizedNewtypeDeriving", SOME (HsLanguage.One "GeneralizedNewtypeDeriving"))
          else if isNewtype then ByNewtype
          else Refused ("`" ^ nameText cn ^ "` cannot be derived for `" ^ tyName ^ "` by the newtype strategy, which " ^
                        "derives for a newtype alone, and `" ^ tyName ^ "` is a data type (GeneralizedNewtypeDeriving)", NONE)
      | SOME (A.Via t) =>
          if HsLanguage.has (lang, HsLanguage.DerivingVia) then ByVia t
          else Refused ("`" ^ nameText cn ^ "` is derived for `" ^ tyName ^ "` via a type, which needs DerivingVia",
                        SOME (HsLanguage.One "DerivingVia"))
      | NONE =>
          if stockFirst then ByStock
          else if anyOn andalso not isFunctor andalso not stock then
            (* C6: with GND on too, DeriveAnyClass's, as GHC takes it, with
               its warning *)
            (if gndOn andalso isNewtype then
               warn (nameSpan cn, "`" ^ nameText cn ^ "` is derived for `" ^ tyName ^ "` by the anyclass strategy: " ^
                                  "DeriveAnyClass and GeneralizedNewtypeDeriving are both on, and with no strategy named " ^
                                  "DeriveAnyClass's is taken, as GHC takes it; DerivingStrategies names one (C6)")
             else ();
             ByAnyclass)
          else if gndOn andalso isNewtype andalso not isFunctor then ByNewtype
          else Refused ("the class `" ^ nameText cn ^ "` cannot be derived: " ^ only ^ " (10)",
                        SOME (deriversFor (nameText cn, isNewtype)))
    end

  (* the derived instances' records, their contexts empty until the
     fixpoint (deriveContexts) but a deriving declaration's, as written;
     `written` is that context with the number of its type's variables.
     `args` is the types the class is given before the data type's and
     the number of variables they name besides its `vars`
     (MultiParamTypeClasses, classArgs): with them the head is found by
     matching, its variables the type's and then theirs *)
  fun derivedRecord {h, cls, tc, vars, args = (args, extra), written, rest} =
    let
      val head = args @ C.simpleHead (tc, vars)
      val flex = not (null args)
      val id = if flex then C.flexId (cls, head) else C.instanceId (cls, tc)
      val all = vars + extra
    in
      if flex andalso not (null (fundepsOf cls)) then
        fundepConditions (h, #span rest, cls, NONE, List.tabulate (all, fn i => "a" ^ Int.toString (i + 1)), all, head, [])
      else ();
      addInstance ({id = id, cls = cls, tycon = if flex then "" else tc, vars = all, head = head,
                    ctx = case written of SOME (ps, _) => ps | NONE => [], derived = true, home = h,
                    overlap = C.Exclusive}, #span rest);
      {id = id, cls = cls, vars = all, head = head, fields = #fields rest, dataCtx = #dataCtx rest, span = #span rest, home = h,
       tycon = tc, constrs = #constrs rest, anyclass = #anyclass rest, needs = #needs rest, standalone = isSome written,
       via = #via rest}
    end

  (* the types a deriving clause or declaration gives a class before the
     data type (MultiParamTypeClasses, `deriving (C u)`), over the
     instance's variables: of the type's parameters `names`, the `kept`
     first, which the head keeps, then the others the types name, in
     order; each kind checked at its parameter of the class. With them
     the number of those others and every name in order; NONE where the
     class's parameters are not the types and the data type, or a type
     names a parameter the class's argument takes, said *)
  fun classArgs {cn, tyName, names, kept, us} =
    let
      val cls = K.keyOf cn
      val keptNames = List.take (names, kept) handle Subscript => names
      val dropped = List.drop (names, kept) handle Subscript => []
      fun member (v, vs) = List.exists (fn w => w = v) vs
      val named = List.foldl (fn (v, acc) => if member (v, acc) then acc else acc @ [v]) [] (List.concat (List.map K.tyVars us))
      val extra = List.filter (fn v => not (member (v, keptNames))) named
      fun refuse msg = (err (nameSpan cn, "`" ^ nameText cn ^ "` cannot be derived for `" ^ tyName ^ "`: " ^ msg ^
                                          " (MultiParamTypeClasses)"); NONE)
    in
      case classKindOf cls of
        NONE => SOME ([], 0, keptNames)
      | SOME ks =>
          if length ks <> length us + 1 then
            refuse ("it is a class of " ^ Int.toString (length ks) ^ " parameter" ^ (if length ks = 1 then "" else "s") ^
                    ", and the deriving gives it " ^ Int.toString (length us + 1) ^ ", the types written with it and then `" ^
                    tyName ^ "`")
          else
            case List.find (fn v => member (v, dropped)) extra of
              SOME v => refuse ("a type it is given names `" ^ v ^ "`, a parameter of `" ^ tyName ^ "` that the class's " ^
                                "argument takes")
            | NONE =>
                let
                  val kenv = {env = #tycons (!genv), classKind = classKindOf, vars = ref M.empty}
                  val () = ListPair.app (fn (u, k) => K.checkType kenv (u, k)) (us, ks)
                  val all = keptNames @ extra
                in
                  SOME (List.map (K.convert (#tycons (!genv), varIndex all)) us, length extra, all)
                end
    end

  (* DeriveAnyClass: an instance of the class with no method of its own, at
     the type less the parameters the class's argument takes; its context
     what its superclasses need, found with the others' (deriveContexts) *)
  fun anyclassInstance {h, tc, tyName, vars, args, written} cn =
    let val cls = K.keyOf cn
    in
      if not (isSome (C.findClass (#classes (!genv), cls))) then
        (err (nameSpan cn, "`" ^ nameText cn ^ "` is no class, and only a class is derived"); NONE)
      else if vars < 0 then
        (err (nameSpan cn, "`" ^ nameText cn ^ "` cannot be derived for `" ^ tyName ^ "`: its argument takes more " ^
                           "parameters than the type has (DeriveAnyClass)");
         NONE)
      else
        SOME (derivedRecord {h = h, cls = cls, tc = tc, vars = vars, args = args, written = written,
                             rest = {fields = [], dataCtx = [], span = nameSpan cn, constrs = [], anyclass = true, needs = NONE,
                                     via = NONE}})
    end

  (* a derived instance by the scheme, of the data type of the parts given:
     its record, or NONE when it cannot be derived, said *)
  (* M25: a constructor that hides types has no derived instance, as GHC
     has it: its fields' types are not the type's *)
  fun stockInstance (args as {parts = (_, c, _, cs), ...}) cn =
    case List.find (fn A.C (_, A.CEx _) => true | _ => false) cs of
      SOME (A.C (_, A.CEx (_, _, k))) =>
        let val (n, _, _) = constrParts k
        in
          err (nameSpan cn, "`" ^ nameText cn ^ "` is derived for `" ^ nameText c ^ "`, whose constructor `" ^ nameText n ^
                            "` hides types (`forall` or a context), which can not be derived, as GHC has it " ^
                            "(ExistentialQuantification)");
          NONE
        end
    | _ => stockInstanceOf args cn
  and stockInstanceOf {h, parts = (cx, c, vs, cs), written} cn =
    let
      val cls = K.keyOf cn
      val names = typeVarNames vs
      (* 4.3.3: a derived instance's context has the data type's *)
      val dataCtx = K.contextPreds (#tycons (!genv), varIndex names) cx
      val tc = K.keyOf c
      val fields = List.concat (List.map (fn k => let val (_, tys, _) = constrParts k
                                                  in List.map (K.convert (#tycons (!genv), varIndex names)) tys end) cs)
      val enumeration = not (null cs) andalso List.all (fn k => let val (_, tys, _) = constrParts k in null tys end) cs
      (* a deriving declaration's type takes the variables the class leaves *)
      fun record (vars, rest) =
        case written of
          SOME (_, n) =>
            if n = vars then SOME (derivedRecord {h = h, cls = cls, tc = tc, vars = vars, args = ([], 0), written = written,
                                                  rest = rest})
            else (err (nameSpan cn, "`" ^ nameText cn ^ "` is derived at `" ^ nameText c ^ "` applied to " ^ Int.toString n ^
                                    " type variables, where its scheme takes " ^ Int.toString vars ^ " (StandaloneDeriving)");
                  NONE)
        | NONE => SOME (derivedRecord {h = h, cls = cls, tc = tc, vars = vars, args = ([], 0), written = written, rest = rest})
      (* DeriveFunctor: Functor at the type less its last parameter, fmap
         made by how each field holds that parameter; its context Functor of
         what applies to it, found with the others' *)
      fun stockFunctor () =
        let
          val last = length names - 1
          exception Unreachable
          fun occurs t = case T.repr t of T.TGen i => i = last | T.TAp (a, b) => occurs a orelse occurs b | _ => false
          fun init xs = List.take (xs, length xs - 1)
          fun walk t : HsDerive.shape * T.pred list =
            if not (occurs t) then (HsDerive.Other, [])
            else
              case T.spine t of
                (T.TGen _, []) => (HsDerive.Last, [])
              | (hd as T.TCon c, args as _ :: _) =>
                  if c = T.arrowCon andalso length args = 2 then
                    if occurs (List.hd args) then raise Unreachable
                    else let val (sh, ps) = walk (List.last args) in (HsDerive.Result sh, ps) end
                  else if String.isPrefix "(," c then
                    let val ws = List.map walk args in (HsDerive.Tuple (List.map #1 ws), List.concat (List.map #2 ws)) end
                  else applied (hd, args)
              | (hd as T.TGen _, args as _ :: _) => applied (hd, args)
              | _ => raise Unreachable
          and applied (hd, args) =
            if List.exists occurs (init args) then raise Unreachable
            else let val (sh, ps) = walk (List.last args) in (HsDerive.Apply sh, {cls = cls, tys = [T.apply (hd, init args)]} :: ps) end
          fun typesOf k = let val (_, tys, _) = constrParts k in List.map (K.convert (#tycons (!genv), varIndex names)) tys end
          val ctx = List.filter (fn {tys, ...} => not (List.exists occurs tys)) dataCtx
        in
          if null names then
            (err (nameSpan cn, "`Functor` cannot be derived for `" ^ nameText c ^ "`, a type of no parameter (DeriveFunctor)"); NONE)
          else if length ctx <> length dataCtx then
            (err (nameSpan cn, "`Functor` cannot be derived for `" ^ nameText c ^ "`, whose context constrains its last " ^
                               "parameter (DeriveFunctor)"); NONE)
          else
            let
              val shaped = List.map (fn k => (k, List.map walk (typesOf k))) cs
            in
              record (last, {fields = [], dataCtx = ctx, span = nameSpan cn,
                             constrs = List.map (fn (k, ws) => withShapes (derivedConstr k, List.map #1 ws)) shaped, anyclass = false,
                             needs = SOME (List.concat (List.map (fn (_, ws) => List.concat (List.map #2 ws)) shaped)), via = NONE})
            end
            handle Unreachable =>
              (err (nameSpan cn, "`Functor` cannot be derived for `" ^ nameText c ^ "`: its last parameter stands in a " ^
                                 "field where fmap cannot reach it, an argument of a type but its last, or a function's " ^
                                 "argument (DeriveFunctor)");
               NONE)
        end
    in
      if HsLanguage.has (languageOf h, HsLanguage.DeriveFunctor) andalso SOME cls = prelude ("t", "Functor") then stockFunctor ()
      (* EmptyDataDeriving: a deriving clause derives for a type of no
         constructor under it, where Haskell 2010's chapter 11, condition 6
         derives no class for one; a deriving declaration, always *)
      else if null cs andalso not (isSome written) andalso not (HsLanguage.has (languageOf h, HsLanguage.EmptyDataDeriving)) then
        (err (nameSpan cn, hinted (h, "`" ^ nameText cn ^ "` cannot be derived for `" ^ nameText c ^ "`, a type of no " ^
                                      "constructor, but under EmptyDataDeriving (Haskell 2010's chapter 11, condition 6)",
                                   HsLanguage.One "EmptyDataDeriving")); NONE)
      else if (cls = preludeClass "Enum") andalso not enumeration then
        (err (nameSpan cn, "`Enum` is derived only for an enumeration, a type whose constructors take no field (10.2)"); NONE)
      else if (cls = preludeClass "Bounded" orelse cls = preludeClass "Ix") andalso not enumeration andalso length cs <> 1 then
        (err (nameSpan cn, "`" ^ nameText cn ^ "` is derived only for an enumeration or a type of one constructor (10)"); NONE)
      else
        record (length names, {fields = fields, dataCtx = dataCtx, span = nameSpan cn, constrs = List.map derivedConstr cs,
                               anyclass = false, needs = NONE, via = NONE})
    end

  (* the field of the newtype `tc`, over its parameters, TGen 0 and on, and
     their number; NONE where `tc` is no newtype *)
  fun newtypeField tc =
    case K.find (#tycons (!genv), tc) of
      SOME {newtype = true, cons = [k], params, ...} =>
        (case M.find (#values (!genv), k) of
           SOME {ty, ...} => (case arrows ty of ([f], _) => SOME (params, f) | _ => NONE)
         | NONE => NONE)
    | _ => NONE

  (* `t`, over TGen 0 to TGen (n - 1), less its last m arguments where they
     are TGen (n - m) to TGen (n - 1) in order and the rest names none of
     them: the eta reduction GND makes of a newtype's field *)
  fun etaReduce (t, n, m) =
    let
      val (hd, args) = T.spine t
      val k = length args
      val dropped = List.tabulate (m, fn i => n - m + i)
      fun isDropped i = List.exists (fn j => j = i) dropped
      fun mentions t = List.exists (fn T.TGen i => isDropped i | _ => false) (gensOf t)
      fun isGen (a, i) = case T.repr a of T.TGen j => i = j | _ => false
    in
      if m = 0 then SOME t
      else if k < m then NONE
      else
        let val kept = List.take (args, k - m)
        in
          if ListPair.allEq isGen (List.drop (args, k - m), dropped) andalso not (List.exists mentions (hd :: kept))
          then SOME (T.apply (hd, kept))
          else NONE
        end
    end

  (* a newtype at the head of `t` unfolded: a saturated one to its field,
     one given fewer arguments to its field less the parameters it is not
     given, where they reduce (D37); NONE where none unfolds *)
  fun unfoldNewtype t =
    case T.spine t of
      (T.TCon c, args) =>
        (case newtypeField c of
           SOME (n, f) =>
             if length args >= n then SOME (T.apply (T.substGen (List.take (args, n), f), List.drop (args, n)))
             else Option.map (fn r => T.substGen (args, r)) (etaReduce (f, n, n - length args))
         | NONE => NONE)
    | _ => NONE

  (* whether `a` and `b` have one representation: equal where each newtype
     at a head that differs is unfolded (unfoldNewtype), Coercible's
     question in a world without roles (D37); a cycle of newtypes is
     unfolded so far *)
  fun sameRepresentation (a, b) =
    let
      fun same (a, b, fuel) =
        fuel > 0 andalso
        (eqTy (a, b) orelse
         (let val ((ha, xs), (hb, ys)) = (T.spine a, T.spine b)
          in eqTy (ha, hb) andalso length xs = length ys andalso ListPair.all (fn (x, y) => same (x, y, fuel - 1)) (xs, ys) end) orelse
         (case unfoldNewtype a of
            SOME a' => same (a', b, fuel - 1)
          | NONE => (case unfoldNewtype b of SOME b' => same (a, b', fuel - 1) | NONE => false)))
    in same (a, b, 50) end

  (* GeneralizedNewtypeDeriving and DerivingVia: the class's instance at the
     type less the parameters the class's argument takes, whose dictionary
     is the one of its representation, cast whole (D37): a newtype's field
     eta reduced (GND), or the type written after `via`, which must have
     the type's representation. Its context is what the
     representation's instance needs, found with the others'
     (deriveContexts) *)
  fun newtypeInstance {h, parts = (_, c, vs, cs), written, via, args = (args, extra, argNames)} cn =
    let
      val cls = K.keyOf cn
      val names = typeVarNames vs
      val n = length names
      val m = classArity cls
      val tyName = nameText c
      val by = case via of SOME _ => "DerivingVia" | NONE => "GeneralizedNewtypeDeriving"
      fun refuse msg = (err (nameSpan cn, "`" ^ nameText cn ^ "` cannot be derived for `" ^ tyName ^ "`: " ^ msg ^ " (" ^ by ^ ")");
                        NONE)
      val field =
        case cs of
          [k] => (case constrParts k of (_, [t], _) => SOME (K.convert (#tycons (!genv), varIndex names) t) | _ => NONE)
        | _ => NONE
      (* the type at the head's variables, then the parameters the class's
         argument takes, after the variables the class's other types name *)
      fun taken i = T.TGen (n - m + extra + i)
      fun arg () = T.apply (T.TCon (K.keyOf c), List.tabulate (n - m, T.TGen) @ List.tabulate (m, taken))
      (* the instance, of the representation r over the head's variables;
         a deriving declaration's type takes the variables the class leaves *)
      fun record (vars, r) =
        case written of
          SOME (_, k) =>
            if k <> vars then refuse ("the deriving declaration applies it to " ^ Int.toString k ^ " type variables, where " ^
                                      "the class's argument leaves " ^ Int.toString vars)
            else instance (vars, r)
        | NONE => instance (vars, r)
      and instance (vars, r) =
        SOME (derivedRecord {h = h, cls = cls, tc = K.keyOf c, vars = vars, args = (args, extra), written = written,
                             rest = {fields = [], dataCtx = [], span = nameSpan cn, constrs = [], anyclass = false,
                                     needs = SOME [{cls = cls, tys = args @ [r]}], via = SOME r}})
    in
      if not (isSome (C.findClass (#classes (!genv), cls))) then
        (err (nameSpan cn, "`" ^ nameText cn ^ "` is no class, and only a class is derived"); NONE)
      else if m > n then refuse "its argument takes more parameters than the type has"
      else
        case (via, field) of
          (NONE, NONE) => refuse "it is not a newtype"
        | (NONE, SOME f) =>
            (case etaReduce (f, n, m) of
               NONE => refuse ("its field's type, `" ^ T.show f ^ "`, does not end in " ^
                               (if m = 1 then "its last parameter" else "its last " ^ Int.toString m ^ " parameters") ^
                               ", which the class's argument takes, so that no type stands for the newtype less " ^
                               (if m = 1 then "it" else "them"))
             | SOME r => record (n - m, r))
        | (SOME t, _) =>
            let
              val r = K.convert (#tycons (!genv), varIndex argNames) t
                      handle Fail (_, msg) => raise Fail (nameSpan cn, msg ^ ", where a `via` type names the parameters the " ^
                                                                   "instance's head keeps (DerivingVia)")
              val () = K.checkType {env = #tycons (!genv), classKind = classKindOf, vars = ref M.empty}
                                   (t, case classKindOf cls of SOME (ks as _ :: _) => List.last ks | _ => T.KStar)
            in
              if sameRepresentation (arg (), T.apply (r, List.tabulate (m, taken))) then record (n - m, r)
              else refuse ("the `via` type `" ^ T.show r ^ "` does not have the representation of `" ^
                           T.show (T.apply (T.TCon (K.keyOf c), List.tabulate (n - m, T.TGen))) ^ "`")
            end
    end

  (* a data type's deriving clauses' instances, and a deriving
     declaration's (StandaloneDeriving): its context as written, its type a
     data type of the unit's for the scheme, any type for anyclass *)
  fun derivedInstances declOf (h, A.D ({span, ...}, x)) =
    case x of
      A.DDeriving (strategy, cx, cn, us, t) =>
        (let
           val cls = K.keyOf cn
           val (tc, names) = valOf (headOfShape ({synonyms = false, flexible = false}, span, t))
           val tyName = T.nameOfKey tc
         in
           case classArgs {cn = cn, tyName = tyName, names = names, kept = length names, us = us} of
             NONE => []
           | SOME (args, extra, all) =>
         let
           val kenv = {env = #tycons (!genv), classKind = classKindOf, vars = ref M.empty}
           val () = (K.checkContext kenv cx; case classKindOf cls of SOME (ks as _ :: _) => K.checkType kenv (t, List.last ks) | _ => ())
           val written = SOME (K.contextPreds (#tycons (!genv), varIndex all) cx, length names)
           val isNewtype = case K.find (#tycons (!genv), tc) of SOME {newtype, ...} => newtype | NONE => false
           fun ofUnit (what, f) =
             case declOf tc of
               SOME parts => Option.getOpt (Option.map (fn r => [r]) (f parts), [])
             | NONE =>
                 (err (nameSpan cn, "`" ^ nameText cn ^ "` is derived for `" ^ tyName ^ "` by a deriving declaration, which " ^
                                    "rhc derives " ^ what ^ " for a type of the modules compiled with it alone (StandaloneDeriving)");
                  [])
         in
           case howDerived (h, derivable (), strategy, cn, tyName, isNewtype) of
             Refused (m, w) => (err (nameSpan cn, withHint (h, m, w)); [])
           | ByAnyclass => Option.getOpt (Option.map (fn r => [r]) (anyclassInstance {h = h, tc = tc, tyName = tyName,
                                                                                     vars = length names, args = (args, extra),
                                                                                     written = written} cn), [])
           | ByStock => ofUnit ("by the scheme", fn parts => stockInstance {h = h, parts = parts, written = written} cn)
           | ByNewtype => ofUnit ("by its newtype", fn parts => newtypeInstance {h = h, parts = parts, written = written, via = NONE,
                                                                                 args = (args, extra, all)} cn)
           | ByVia t => ofUnit ("via a type", fn parts => newtypeInstance {h = h, parts = parts, written = written, via = SOME t,
                                                                            args = (args, extra, all)} cn)
         end
         end
         handle Fail e => (err e; []) | HsSource.Error e => (err e; []))
    | _ =>
        case dataParts x of
          NONE => []
        | SOME (_, []) => []
        | SOME (parts as (_, c, vs, _), ds) =>
            let
              val scheme = derivable ()
              val isNewtype = case x of A.DNewtype _ => true | _ => false
            in
              List.concat
                (List.map
                   (fn A.Deriv (_, strategy, _, classes) =>
                      List.mapPartial
                        (fn (cn, us) =>
                           let
                             val names = typeVarNames vs
                             val kept = length names - classArity (K.keyOf cn)
                           in
                             case classArgs {cn = cn, tyName = nameText c, names = names, kept = kept, us = us} of
                               NONE => NONE
                             | SOME (args, extra, all) =>
                                 case howDerived (h, scheme, strategy, cn, nameText c, isNewtype) of
                                   ByStock => stockInstance {h = h, parts = parts, written = NONE} cn
                                 | ByAnyclass => anyclassInstance {h = h, tc = K.keyOf c, tyName = nameText c, vars = kept,
                                                                   args = (args, extra), written = NONE} cn
                                 | ByNewtype => newtypeInstance {h = h, parts = parts, written = NONE, via = NONE,
                                                                 args = (args, extra, all)} cn
                                 | ByVia t => newtypeInstance {h = h, parts = parts, written = NONE, via = SOME t,
                                                               args = (args, extra, all)} cn
                                 | Refused (m, w) => (err (nameSpan cn, withHint (h, m, w)); NONE)
                           end)
                        classes)
                   ds)
            end

  (* 10.1: the derived instances' contexts, the least that make every
     field's type an instance, by a fixpoint *)
  fun deriveContexts derived =
    let
      exception NoInstance of T.pred
      (* the instances in scope in the module `h` that derives *)
      fun reduce h (p as {cls, tys} : T.pred) : T.pred list =
        case List.map T.spine tys of
          [(T.TGen _, [])] => [p]
        | [(T.TGen _, _)] => raise NoInstance p
        | [(T.TCon tc, args)] =>
            (case instanceAt (h, cls, tc) of
               SOME {ctx, vars, ...} =>
                 if vars = length args then List.concat (List.map (fn q => reduce h (T.mapPred (fn t => T.substGen (args, t)) q)) ctx)
                 else raise NoInstance p
             | NONE => raise NoInstance p)
        | spines as _ :: _ :: _ =>
            (* a class of several parameters (MultiParamTypeClasses): kept
               where each type is a variable, else by the one instance in
               scope whose head matches *)
            if List.all (fn (T.TGen _, []) => true | _ => false) spines then [p]
            else
              (case List.mapPartial (fn i => if inScope (h, i) then Option.map (fn ts => (i, ts)) (matches (i, tys)) else NONE)
                                    (C.ofClass (#classes (!genv), cls)) of
                 [({ctx, ...}, ts)] => List.concat (List.map (fn q => reduce h (T.mapPred (fn t => T.substGen (ts, t)) q)) ctx)
               | _ => raise NoInstance p)
        | _ => raise NoInstance p
      fun simplify ps =
        let
          val unique = List.foldl (fn (p, acc) => if List.exists (fn q => samePred (q, p)) acc then acc else acc @ [p]) [] ps
        in
          List.filter (fn p => not (List.exists (fn q => #cls q <> #cls p andalso eqTys (#tys q, #tys p) andalso
                                                         isSome (C.superPath (#classes (!genv), #cls q, #cls p))) unique)) unique
        end
      fun key ps = sortStrings (List.map (fn {cls, tys} => String.concatWith " " (cls :: List.map T.show tys)) ps)
      val failed = ref []
      fun round 0 = ()
        | round n =
            let
              val changed =
                List.foldl
                  (fn ({id, cls, fields, span, dataCtx, home = h, anyclass, head, needs, standalone, via, ...}, changed) =>
                     (* a deriving declaration's context is as written *)
                     if standalone orelse List.exists (fn f => f = id) (!failed) then changed
                     else
                       let
                         (* DeriveAnyClass's: what the class's superclasses need at the
                            instance's head, as GHC infers it where no method has a
                            default signature of its own *)
                         val supers = case C.findClass (#classes (!genv), cls) of SOME {supers, ...} => supers | NONE => []
                         (* and, where a method's default has a context of its
                                own (DefaultSignatures), that context's predicates
                                at the head's types alone, as GHC infers it *)
                         val defaultCtx =
                           case C.findClass (#classes (!genv), cls) of
                             SOME {methods, ...} =>
                               List.concat
                                 (List.map (fn m => case M.find (#methods (!genv), m ^ " default") of
                                                      SOME {scheme = {ctx, ...}, ...} =>
                                                        List.filter (fn {tys, ...} =>
                                                                       List.all (fn t => List.all (fn T.TGen i => i < length head
                                                                                                    | _ => true)
                                                                                                  (gensOf t)) tys)
                                                          ctx
                                                    | NONE => [])
                                    methods)
                           | NONE => []
                         val wanted = case needs of
                                        SOME ps => ps
                                      | NONE => if anyclass then List.map (T.mapPred (fn t => T.substGen (head, t)))
                                                                          (supers @ defaultCtx)
                                                else List.map (fn f => {cls = cls, tys = [f]}) fields
                         val ctx = simplify (dataCtx @ List.concat (List.map (reduce h) wanted))
                                   handle NoInstance p =>
                                     (failed := id :: !failed;
                                      err (span, "`" ^ T.nameOfKey cls ^ "` cannot be derived: no instance for `" ^
                                                 T.showPred p ^ (if anyclass then "`, which its superclasses need at the type"
                                                                 else if isSome via then "`, which its representation's instance needs"
                                                                 else "`, which a field's type needs") ^
                                                 (case List.map T.spine (#tys p) of [(T.TGen _, _ :: _)] => ", a context that is not simple (R23)"
                                                                                   | _ => ""));
                                      [])
                         val old = case C.instanceById (#classes (!genv), id) of SOME i => #ctx i | NONE => []
                       in
                         if key ctx = key old then changed
                         else
                           let val {values, tycons, classes, cons, fields, methods, specified} = !genv
                           in
                             genv := {values = values, tycons = tycons, classes = C.withContext (classes, id, ctx), cons = cons,
                                      fields = fields, methods = methods, specified = specified};
                             true
                           end
                       end)
                  false derived
            in
              if changed then round (n - 1) else ()
            end
      (* a deriving declaration's context, as written, gives what the
         scheme's would: each predicate of the least, by itself or a class
         under it (StandaloneDeriving) *)
      fun gives {id, cls, fields, span, dataCtx, home = h, anyclass, needs, standalone, ...} =
        if not standalone orelse anyclass then ()
        else
          let
            val written = case C.instanceById (#classes (!genv), id) of SOME i => #ctx i | NONE => []
            val wanted = case needs of SOME ps => ps | NONE => List.map (fn f => {cls = cls, tys = [f]}) fields
            fun given p = List.exists (fn q => eqTys (#tys q, #tys p) andalso
                                               (#cls q = #cls p orelse isSome (C.superPath (#classes (!genv), #cls q, #cls p))))
                            written
          in
            case List.filter (not o given) (simplify (dataCtx @ List.concat (List.map (reduce h) wanted))) of
              [] => ()
            | p :: _ =>
                (failed := id :: !failed;
                 err (span, "the deriving declaration's context does not give `" ^ T.showPred p ^ "`, which a field's type " ^
                            "needs (StandaloneDeriving)"))
          end
          handle NoInstance p =>
            (failed := id :: !failed;
             err (span, "`" ^ T.nameOfKey cls ^ "` cannot be derived: no instance for `" ^ T.showPred p ^ "`, which a field's " ^
                        "type needs"))
    in
      round 50;
      List.app gives derived;
      !failed
    end

  (* an instance's context's dictionaries and its class's superclasses'
     dictionaries at its type (4.3.2), recorded *)
  fun instanceEvidence (span, i : C.instance, names : string list, via : T.ty option) =
    let
      val outer = !level
      val () = level := outer + 1
      val savedW = !wanted
      val savedG = !givens
      val () = wanted := []
      val () = home := #home i
      val rigids = skolemise names
      val head = List.map (fn t => T.substGen (rigids, t)) (#head i)
      val params = List.map (fn p => (fresh "d", T.mapPred (fn t => T.substGen (rigids, t)) p)) (#ctx i)
      val () = givens := List.map (fn (n, p) => (p, IParam n)) params @ !givens
      val supers = case C.findClass (#classes (!genv), #cls i) of SOME {supers, ...} => supers | NONE => []
      val cells =
        List.map (fn s => let val c = ref Pending
                          in wanted := {pred = T.mapPred (fn t => T.substGen (head, t)) s, cell = c, span = span, home = #home i,
                                        origin = "the instance's superclass `" ^ T.nameOfKey (#cls s) ^ "`", binding = ""} :: !wanted;
                             c
                          end)
          supers
      (* GND's and DerivingVia's: the class's dictionary at the
         representation, which the instance's is, cast whole (D37) *)
      val reused =
        Option.map (fn r => let val c = ref Pending
                                val t = T.substGen (rigids, r)
                                (* the class's types before the data type's
                                   (MultiParamTypeClasses), as the head has them *)
                                val others = List.take (head, length head - 1)
                            in wanted := {pred = {cls = #cls i, tys = others @ [t]}, cell = c, span = span, home = #home i,
                                          origin = "the instance's representation", binding = ""} :: !wanted;
                               (t, c)
                            end)
          via
      val rest = solve (!wanted)
      val () = List.app (fn {pred, span, cell, ...} =>
                           case reused of
                             SOME (_, c) =>
                               if c = cell then
                                 err (span, "the instance needs `" ^ T.showPred pred ^ "`, its representation's, which its " ^
                                            "context does not give (D37)")
                               else err (span, "the instance needs `" ^ T.showPred pred ^ "`, its superclass's, which its context does not give (4.3.2)")
                           | NONE => err (span, "the instance needs `" ^ T.showPred pred ^ "`, its superclass's, which its context does not give (4.3.2)"))
                        rest
    in
      level := outer;
      wanted := savedW;
      record ("instance", span, fn () => E.Instance {inst = #id i, vars = List.map rigidName rigids, params = List.map #1 params,
                                                      supers = List.map finalCell cells});
      Option.app (fn (t, c) => record ("instance", span, fn () => E.Via {ty = T.zonk t, dict = finalCell c})) reused;
      (rigids, params)
      before givens := savedG
    end

  (* `renaming (a, b)`: where the schemes `a` and `b` are one up to the
     names of their variables, the order of their contexts' assertions
     aside, each variable of `b`'s, `TGen j`, as `a`'s *)
  fun renaming (a : T.scheme, b : T.scheme) : int list option =
    if #vars a <> #vars b orelse length (#ctx a) <> length (#ctx b) then NONE
    else
      let
        val ab = Array.array (#vars a, ~1)
        val ba = Array.array (#vars b, ~1)
        fun go (x, y) =
          case (T.repr x, T.repr y) of
            (T.TGen i, T.TGen j) =>
              (case (Array.sub (ab, i), Array.sub (ba, j)) of
                 (~1, ~1) => (Array.update (ab, i, j); Array.update (ba, j, i); true)
               | (j', i') => j' = j andalso i' = i)
          | (T.TAp (f, x'), T.TAp (g, y')) => go (f, g) andalso go (x', y')
          | (T.TGen _, _) => false
          | (_, T.TGen _) => false
          | (x', y') => eqTy (x', y')
        val okTy = go (#ty a, #ty b)
        (* a variable only a context names (AllowAmbiguousTypes), by its
           assertions in their order *)
        val () =
          if okTy andalso Array.exists (fn j => j < 0) ab then
            ignore (ListPair.all (fn (p, q) => #cls p = #cls q andalso ListPair.allEq go (#tys p, #tys q)) (#ctx a, #ctx b))
          else ()
      in
        if not okTy orelse Array.exists (fn j => j < 0) ab then NONE
        else
          let
            val sub = List.tabulate (#vars a, fn i => T.TGen (Array.sub (ab, i)))
            val actx = List.map (T.mapPred (fn t => T.substGen (sub, t))) (#ctx a)
            fun within (ps, qs) = List.all (fn p => List.exists (fn q => samePred (p, q)) qs) ps
          in
            if within (actx, #ctx b) andalso within (#ctx b, actx) then SOME (List.tabulate (#vars b, fn j => Array.sub (ba, j)))
            else NONE
          end
      end

  (* the methods of an instance, each checked at the instance's type; its
     head's variables, by name, rigid, and kind, in scope over its
     signatures (InstanceSigs) and, under ScopedTypeVariables, its methods
     (M24) *)
  fun checkMethods (h, span, cls, headTys, params, body : A.decl list, headScope) =
    let
      val stv = feature (h, HsLanguage.ScopedTypeVariables)
      val sigs = List.concat (List.map (fn A.D ({span, ...}, A.DSig (vs, c, t)) => List.map (fn v => (v, c, t, span)) vs | _ => [])
                                body)
      val bound = List.concat (List.map bkeys (collect (List.map (fn d => (h, d)) body)))
      val () =
        List.app (fn (v, _, _, sp) => if List.exists (fn k => k = nameKey v) bound then ()
                                       else err (sp, "the instance gives `" ^ nameText v ^ "` a signature but no binding " ^
                                                     "(InstanceSigs)"))
          sigs
      (* InstanceSigs: a method's signature in the instance is its type at
         the instance, up to its variables' names, which, bound by a
         `forall` under ScopedTypeVariables, stand over its binding; one
         more general, which GHC takes, is refused (M24) *)
      fun instanceSig (n, own : T.scheme, k) =
        case List.find (fn (v, _, _, _) => nameKey v = nameKey n) sigs of
          NONE => NONE
        | SOME (_, c, t, sp) =>
            let
              val () = home := h
              val {scheme = sg, names, kinds, scoped = sc} =
                scoped (fn () => (tyScope := headScope @ !tyScope; signatureOf (c, t)))
                handle HsSource.Error e => raise Fail e
              val m = #vars own - k
              val want = {vars = m, ctx = List.map (T.mapPred (fn t => T.substGen (headTys @ List.tabulate (m, T.TGen), t))) (#ctx own),
                          ty = T.substGen (headTys @ List.tabulate (m, T.TGen), #ty own)}
            in
              case renaming (sg, want) of
                SOME back =>
                  if sc then SOME (List.map (fn i => List.nth (names, i)) back, List.map (fn i => List.nth (kinds, i)) back)
                  else NONE
              | NONE =>
                  raise Fail (sp, "the instance's signature of `" ^ nameText n ^ "`, `" ^ T.showScheme sg ^ "`, is not the " ^
                                  "method's type at the instance, `" ^ T.showScheme want ^ "`, up to its variables' names: " ^
                                  "one more general is refused, where GHC takes it (InstanceSigs)")
            end
    in
    List.app
      (fn b =>
         let
           val n = case b of FunB {name, ...} => name | PatB {vars = v :: _, ...} => v | _ => raise Fail (span, "a method")
         in
           case M.find (#methods (!genv), nameKey n) of
             SOME {cls = mc, scheme = own} =>
               if mc <> cls then err (nameSpan n, "`" ^ nameText n ^ "` is no method of the class `" ^ T.nameOfKey cls ^ "`")
               else
                 let
                   val ownNames = List.tabulate (#vars own - length headTys, fn i => "m" ^ Int.toString (i + 1))
                   val s = {vars = #vars own, ctx = #ctx own, ty = #ty own}
                   val scope = instanceSig (n, own, length headTys)
                   val (vars, ctx, ps, ty) =
                     scoped (fn () => (if stv then tyScope := headScope @ !tyScope else ();
                                       checkAgainst (b, ownNames, s, headTys, params, nameSpan n, scope)))
                 in
                   record ("bind", nameSpan n, fn () => E.Binding {scheme = {vars = vars, ctx = List.map (T.mapPred T.zonk) ctx,
                                                                            ty = T.zonk ty},
                                                                   params = ps})
                 end
           | NONE => err (nameSpan n, "`" ^ nameText n ^ "` is no method of the class `" ^ T.nameOfKey cls ^ "`")
         end
         handle Fail e => err e)
      (collect (List.map (fn d => (h, d)) body))
    end

  (* an instance's head's variables, each with its rigid variable and its
     kind at the class's parameters (M24) *)
  fun headScopeOf (cls, ts : A.ty list, names : string list, rigids : T.ty list) =
    let
      val pk = case C.findClass (#classes (!genv), cls) of SOME {kinds, ...} => kinds | NONE => List.map (fn _ => T.KStar) ts
      val vars = ref M.empty
      val kenv = {env = #tycons (!genv), classKind = classKindOf, vars = vars}
      val () = ListPair.app (fn (t, k) => K.checkType kenv (t, k)) (ts, pk) handle HsSource.Error _ => () | Fail _ => ()
    in
      ListPair.zip (names, ListPair.zip (rigids, List.map (fn n => case M.find (!vars, n) of SOME k => T.defaultKind k | NONE => T.KStar)
                                                   names))
    end

  (* DefaultSignatures: each method an instance leaves out whose default
     has a context of its own, that context at the instance's types, given
     the instance's context and the method's own, recorded beside the
     instance for the desugarer *)
  fun defaultEvidence (h, span, cls, headTys, params, body) =
    let
      val bound = List.concat (List.map bkeys (collect (List.map (fn d => (h, d)) body)))
      val ms = case C.findClass (#classes (!genv), cls) of SOME {methods, ...} => methods | NONE => []
      fun one m =
        case (M.find (#methods (!genv), m ^ " default"), M.find (#methods (!genv), m)) of
          (SOME {scheme = dflt, ...}, SOME {scheme = own, ...}) =>
            if List.exists (fn b => b = m) bound then ()
            else
              let
                val outer = !level
                val () = level := outer + 1
                val savedW = !wanted
                val savedG = !givens
                val () = wanted := []
                val oks = skolemise (List.tabulate (#vars own - length headTys, fn i => "m" ^ Int.toString (i + 1)))
                val tys = headTys @ oks
                val ownParams = List.map (fn p => (fresh "d", T.mapPred (fn t => T.substGen (tys, t)) p)) (#ctx own)
                val () = givens := List.map (fn (x, p) => (p, IParam x)) (params @ ownParams) @ !givens
                val cells =
                  List.map (fn p => let val c = ref Pending
                                    in wanted := {pred = T.mapPred (fn t => T.substGen (tys, t)) p, cell = c, span = span,
                                                  home = h, origin = "the default of `" ^ T.nameOfKey m ^ "`", binding = ""}
                                                 :: !wanted;
                                       c
                                    end)
                    (#ctx dflt)
                val rest = solve (!wanted)
                val () = List.app (fn {pred, ...} =>
                                     err (span, "the instance takes the default of `" ^ T.nameOfKey m ^ "`, which needs `" ^
                                                T.showPred pred ^ "`, which the instance's context does not give " ^
                                                "(DefaultSignatures)"))
                           rest
              in
                level := outer;
                wanted := savedW;
                givens := savedG;
                record ("instance", span, fn () => E.DefaultMethod {method = m, vars = List.map rigidName oks,
                                                                    params = List.map #1 ownParams,
                                                                    dicts = List.map finalCell cells})
              end
        | _ => ()
    in
      List.app one ms
    end

  fun instanceBodies (h, A.D ({span, ...}, A.DInstance (ov, cx, c, ts, body))) =
        (let
           val cls = K.keyOf c
           val (found, names) =
             case instanceShapeCx (h, span, cls, ov, cx, ts) of
               Simple (tc, names) => (C.findInstance (#classes (!genv), cls, tc), names)
             | Flexible (names, head) => (C.instanceById (#classes (!genv), C.flexId (cls, head)), names)
         in
           case found of
             SOME i =>
               if #home i <> h then ()
               else
                 let
                   val (rigids, params) = instanceEvidence (span, i, names, NONE)
                   val headTys = List.map (fn t => T.substGen (rigids, t)) (#head i)
                 in
                   (* GHC's Note [Subtle interaction of recursion and overlap]
                      (tc176): where the class's instances may overlap, the
                      instance's own head is given in its methods; not where
                      the module's features alone match them, so that a
                      program of Haskell 98 keeps its code under them *)
                   selfGivens := (if C.byMatching (#classes (!genv), cls) then
                                    [({cls = cls, tys = headTys},
                                      IInst (#id i, rigids, List.map (fn (n, _) => ref (Solved (IParam n))) params))]
                                  else []);
                   (checkMethods (h, span, cls, headTys, params, getOpt (body, []), headScopeOf (cls, ts, names, rigids))
                    handle e => (selfGivens := []; raise e));
                   selfGivens := [];
                   defaultEvidence (h, span, cls, headTys, params, getOpt (body, []))
                 end
           | NONE => ()
         end
         handle Fail e => err e)
    | instanceBodies _ = ()

  (* the default methods of a class *)
  fun classBodies (h, A.D ({span, ...}, A.DClass (_, c, (bs, _), body))) =
        let
          val vs = List.map A.binderName bs
          val cls = K.keyOf c
          val vnames = List.map (fn A.Name (_, {name, ...}) => name) vs
          val p = fresh "d"
          val () = record ("class", span, fn () => E.Class {param = p})
          (* M24: under ScopedTypeVariables, the class's variables stand over
             its defaults, and a method's own, bound by its signature's
             `forall`, over its *)
          val stv = feature (h, HsLanguage.ScopedTypeVariables)
          val ckinds = case C.findClass (#classes (!genv), cls) of SOME {kinds, ...} => kinds | NONE => List.map (fn _ => T.KStar) vs
        in
          List.app
            (fn b =>
               (let
                  val n = case b of FunB {name, ...} => name | PatB {vars = v :: _, ...} => v | _ => raise Fail (span, "a method")
                in
                  case M.find (#methods (!genv), nameKey n) of
                    SOME {scheme = own, ...} =>
                      let
                        (* DefaultSignatures: the default at its own signature;
                           M24: under ScopedTypeVariables the method's `forall`
                           over a default of no signature of its own, its
                           class's variables over either, and M24b: a default
                           signature's `forall` over its default *)
                        val (own, ownScope) =
                          case M.find (#methods (!genv), nameKey n ^ " default") of
                            SOME {scheme, ...} => (scheme, if stv then M.find (!methodScopes, nameKey n ^ " default") else NONE)
                          | NONE => (own, if stv then M.find (!methodScopes, nameKey n) else NONE)
                        val outerLevel = !level
                        val () = level := outerLevel + 1
                        val cvs = skolemise vnames
                        val () = level := outerLevel
                        val ownNames = List.tabulate (#vars own - length cvs, fn i => "m" ^ Int.toString (i + 1))
                        val (vars, ctx, ps, ty) =
                          scoped (fn () =>
                                    (if stv then tyScope := ListPair.zip (vnames, ListPair.zip (cvs, ckinds)) @ !tyScope else ();
                                     checkAgainst (b, ownNames, own, cvs, [(p, {cls = cls, tys = cvs})], nameSpan n, ownScope)))
                      in
                        record ("bind", nameSpan n, fn () => E.Binding {scheme = {vars = List.map rigidName cvs @ vars,
                                                                                  ctx = List.map (T.mapPred T.zonk) ctx,
                                                                                  ty = T.zonk ty},
                                                                        params = p :: ps})
                      end
                  | NONE => err (nameSpan n, "`" ^ nameText n ^ "` is no method of the class `" ^ nameText c ^ "`")
                end
                handle Fail e => err e))
            (collect (List.map (fn d => (h, d)) (List.filter (fn A.D (_, A.DSig _) => false | A.D (_, A.DFixity _) => false | _ => true)
                                                   (getOpt (body, [])))))
        end
    | classBodies _ = ()

  (* a module's `default` (4.3.4): each type an instance of Num, by an
     instance in scope in the module, which a chain of its imports reaches
     (5.4), as defaulting asks; under OverloadedStrings, of Num or of
     IsString (GHC's rule, M22c) *)
  fun defaultDecl (h, A.D ({span, ...}, A.DDefault ts)) =
        let
          val tys = List.map (fn t => (K.checkType {env = #tycons (!genv), classKind = classKindOf, vars = ref M.empty} (t, T.KStar);
                                       K.convert (#tycons (!genv), fn _ => raise Fail (span, "a default type has no variable")) t)) ts
                    handle HsSource.Error e => (err e; []) | Fail e => (err e; [])
          val num = preludeClass "Num"
          fun scope t = case T.spine t of (T.TCon tc, _) => outOfScope (h, num, tc) | _ => ""
          val string = if stringsIn h then !stringClass else NONE
          fun isString t = case string of SOME k => holdsAt (h, [{cls = k, tys = [t]}], t) | NONE => false
        in
          List.app (fn t => if holdsAt (h, [{cls = num, tys = [t]}], t) orelse isString t then () else
                              err (span, "the default type `" ^ T.show t ^ "` is not an instance of `Num` " ^
                                         (if isSome string then "or of `IsString` (4.3.4, and OverloadedStrings' rule)"
                                          else "(4.3.4)") ^ scope t)) tys;
          if M.member (!defaultsOf, h) then err (span, "two `default` declarations in one module (4.3.4)")
          else defaultsOf := M.insert (!defaultsOf, h, (tys, true))
        end
    | defaultDecl _ = ()

  (* a type closed for the records: what no binding generalised and no
     default fixed is `()` *)
  fun ground t =
    case T.repr t of
      T.TMeta r => (r := T.Link T.unit; T.unit)
    | T.TAp (a, b) => T.TAp (ground a, ground b)
    | T.TForall x => mapIn ground x
    | t' => t'

  fun check {env, unit, cycleDefault, prelude = pre, fixity, evidence, standard = std} =
    let
      val () = (errors := []; said := []; monoOwners := []; holes := []; argOf := ""; curBinding := ""; level := 0; wanted := []; givens := []; rigidLevels := M.empty; pendingRecords := [];
                genv := env; preludeKey := pre; cycle := cycleDefault; unitModules := List.map #id unit; defaultsOf := M.empty;
                crossFixings := []; locals := M.empty; unitValues := M.empty; openLets := M.empty; fixityOfKey := fixity;
                standard := std; specifiedHere := M.empty; tyScope := []; methodScopes := M.empty;
                languages := List.foldl (fn (m : module_, t) => M.insert (t, #id m, #language m)) M.empty unit;
                dependent := List.exists (fn {fundeps, ...} => not (null fundeps)) (C.classList (#classes env));
                stringClass := Option.map #key (List.find (fn {key, ...} => isLibraryString key) (C.classList (#classes env))))
      val decls = List.concat (List.map declsOf unit)
      (* kinds, then the type constructors, classes, constructors *)
      val typeDecls = List.filter (fn (_, A.D (_, x)) => case x of A.DData _ => true | A.DNewtype _ => true | A.DType _ => true
                                                                 | A.DClass _ => true | A.DKindSig _ => true | _ => false) decls
      (* each module's language by its file, for LiberalTypeSynonyms *)
      val () =
        let
          val byFile =
            List.foldl (fn ({ast = A.Module ({span = {file, ...}, ...}, _), language, ...} : module_, s) =>
                          M.insert (s, file, language))
              M.empty unit
        in
          K.setLanguages (fn f => M.find (byFile, f))
        end
      val {env = tenv, classKinds, errors = kerrs} = K.infer {env = #tycons (!genv), classKind = classKindOf, decls = typeDecls}
      val () = List.app err kerrs
      val () = let val {values, classes, cons, fields, methods, specified, ...} = !genv
               in genv := {values = values, tycons = tenv, classes = classes, cons = cons, fields = fields, methods = methods,
                           specified = specified} end
      val () = List.app (fn (_, d) => declWellFormed d) decls
      val () = List.app (fn d => (classDecl (#1 d, #2 d, classKinds) handle Fail e => err e | HsSource.Error e => err e)) decls
      (* 4.3.1: the superclass relation is acyclic; a class of a cycle loses
         its superclasses, so that nothing after loops *)
      val () =
        List.app
          (fn (_, A.D ({span, ...}, A.DClass (_, c, _, _))) =>
                let
                  val key = K.keyOf c
                  fun supersOf k = case C.findClass (#classes (!genv), k) of SOME c => C.superNames c | NONE => []
                  fun reaches (k, seen) =
                    List.exists (fn s => s = key orelse (not (List.exists (fn x => x = s) seen) andalso reaches (s, s :: seen)))
                      (supersOf k)
                in
                  if reaches (key, [key]) then
                    (err (nameSpan c, "the class `" ^ nameText c ^ "` is its own superclass, where the superclass relation " ^
                                      "must not be cyclic (4.3.1)");
                     case C.findClass (#classes (!genv), key) of
                       SOME {key, methods, kinds, defaults, fundeps, ...} =>
                         let val {values, tycons, classes, cons, fields, methods = ms, specified} = !genv
                         in genv := {values = values, tycons = tycons, cons = cons, fields = fields, methods = ms,
                                     specified = specified,
                                     classes = C.addClass (classes, {key = key, supers = [], methods = methods, kinds = kinds,
                                                                     defaults = defaults, fundeps = fundeps})}
                         end
                     | NONE => ())
                  else ()
                end
            | _ => ())
          decls
      val () = List.app (fn (h, d as A.D (_, x)) => case x of
                                                      A.DData _ => (dataDecl (h, d) handle Fail e => err e | HsSource.Error e => err e)
                                                    | A.DNewtype _ => (dataDecl (h, d) handle Fail e => err e | HsSource.Error e => err e)
                                                    | _ => ()) decls
      (* instances, written and derived *)
      val () = List.app writtenInstance decls
      (* a data type of the unit by its key, for a deriving declaration *)
      fun declOf tc =
        List.foldl (fn ((_, A.D (_, x)), NONE) =>
                         (case dataParts x of SOME (parts as (_, c, _, _), _) => if K.keyOf c = tc then SOME parts else NONE | NONE => NONE)
                     | (_, found) => found)
          NONE decls
      val derived = List.concat (List.map (fn d => (derivedInstances declOf d handle Fail e => (err e; []) | HsSource.Error e => (err e; [])))
                                           decls)
      val underived = deriveContexts derived
      val () = List.app defaultDecl decls
      (* each foreign import's variable at its own type (8.4), before the
         values that use it *)
      val () =
        List.app (fn (h, A.D ({span, ...}, A.DForeign {export = false, callconv, entity, var, ty, ...})) =>
                       (case HsForeign.ofDecl {export = false, callconv = callconv, entity = entity, var = var} of
                          HsForeign.Import (_, e) => (foreignImport (h, span, e, var, ty) handle Fail e => err e | HsSource.Error e => err e)
                        | HsForeign.Refused _ => ())
                   | _ => ())
          decls
      (* the values of the unit, joined *)
      val values = List.filter (fn (_, A.D (_, x)) => case x of A.DFun _ => true | A.DPat _ => true | A.DSig _ => true | _ => false) decls
      val () = groupsOf (values, true)
      (* the derived instances' evidence, and the bodies of classes and instances *)
      val () = List.app classBodies decls
      val () = List.app instanceBodies decls
      (* the derived instances: their evidence, and their methods made by
         HsDerive (D33's C) and checked as a user's (M14) *)
      val generated =
        List.mapPartial
          (fn {id, cls, vars, span, home = h, constrs, anyclass, via, ...} =>
             if List.exists (fn f => f = id) underived then NONE      (* an instance that cannot be derived, said *)
             else
             case C.instanceById (#classes (!genv), id) of
               SOME i =>
                 let
                   val (rigids, params) = instanceEvidence (span, i, List.tabulate (vars, fn k => "a" ^ Int.toString (k + 1)), via)
                   val file = "derived " ^ C.showInstance id ^ " in " ^ h
                 in
                   (* GND's and DerivingVia's: no method, the representation's
                      dictionary cast whole *)
                   if isSome via then SOME (h, id, [])
                   else
                   case (if anyclass then SOME [] else HsDerive.methods {cls = cls, constrs = constrs, entity = !preludeKey, file = file}) of
                     SOME ds =>
                       let val headTys = List.map (fn t => T.substGen (rigids, t)) (#head i)
                       in
                         home := h;
                         checkMethods (h, span, cls, headTys, params, ds, []);
                         if anyclass then defaultEvidence (h, span, cls, headTys, params, ds) else ();
                         SOME (h, id, ds)
                       end
                   | NONE => NONE
                 end
             | NONE => NONE)
          derived
      (* main has the type IO t (5), taken before Rule 2's defaulting, as
         GHC takes it (D43, R160): `main = return ()` is at IO, where
         Rule 2 first would find its monad ambiguous. A main with a
         context is used at it as a variable is, its context solved after
         Rule 2 (and what is left defaulted), and the use recorded at the
         node "main" for the desugarer *)
      val mainWanted =
        List.concat (List.map
          (fn {id, ...} =>
             if Mo.moduleName id <> "Main" then []
             else
               case M.find (!unitValues, Mo.key {space = Mo.Value, home = id, name = "main"}) of
                 SOME b =>
                   let
                     val (t, ws) =
                       case b of
                         Poly (s as {ctx = _ :: _, ...}) =>
                           let
                             (* where main is bound, which a default is made at *)
                             fun isMain (A.Name (_, {name, ...})) = name = "main"
                             val span =
                               case List.find (fn (h, A.D (_, A.DPat (A.P (_, A.PVar n), _))) => h = id andalso isMain n
                                                | (h, A.D (_, A.DFun (A.F (_, A.FPrefix (n, _)), _))) => h = id andalso isMain n
                                                | _ => false) decls of
                                 SOME (_, A.D ({span, ...}, _)) => span
                               | NONE => HsSource.noSpan
                             val (tys, preds, t) = T.instantiate (s, 0, id)
                             val ws = List.map (fn p => {pred = p, cell = ref Pending, span = span, home = id,
                                                         origin = "`main` at its type `IO t` (5)", binding = ""}) preds
                           in
                             record ("main", HsSource.noSpan, fn () => E.Use {tys = List.map T.zonk tys,
                                                                             dicts = List.map (finalCell o #cell) ws});
                             (t, ws)
                           end
                       | Poly s => (#3 (T.instantiate (s, 0, id)), [])
                       | Mono t => (t, [])
                       | Rec (t, _) => (t, [])
                   in
                     (T.unify (fn _ => ()) (t, T.TAp (preludeTy "IO", T.newMeta (0, id)))
                      handle T.Mismatch _ => err (HsSource.noSpan, "`main` has the type `" ^ T.show (T.zonk t) ^
                                                                   "`, where a program's main is of type `IO t` (5)"));
                     ws
                   end
               | NONE => [])
          unit)
      (* Rule 2: what the top level left open, defaulted at the end of the
         module; where the module has the restriction, a refusal says that
         NoMonomorphismRestriction would allow it (M27, D11) *)
      fun restrictionHint (ws : wanted list) =
        case ws of
          {home = h, ...} :: _ =>
            if HsLanguage.has (languageOf h, HsLanguage.MonomorphismRestriction) then
              "\n" ^ HsLanguage.hint (languageOf h, HsLanguage.One "NoMonomorphismRestriction")
            else ""
        | [] => ""
      val () = defaultHinted (solve (!wanted), ", left open by the monomorphism restriction to the end of its module (4.5.5, R20)",
                              restrictionHint)
      val () = wanted := []
      val () =
        case !cycle of
          PerModule =>
            List.app (fn (h, by, span, id) =>
                        err (span, (case List.find (fn (i, _, _) => i = id) (!monoOwners) of
                                      SOME (_, owner, _) => "`" ^ owner ^ "` of " ^ Mo.moduleName h ^ ", which its restriction leaves monomorphic (4.5.5),"
                                    | NONE => "a variable of " ^ Mo.moduleName h ^ " that its restriction leaves monomorphic (4.5.5)") ^
                                   " takes its type from a use in " ^ Mo.moduleName by ^ ", while Rule 2 closes it at the end " ^
                                   "of its own module (D30; --cycle-default=scc closes it at the end of the cycle)" ^
                                   (if HsLanguage.has (languageOf h, HsLanguage.MonomorphismRestriction) then
                                      "\n" ^ HsLanguage.hint (languageOf h, HsLanguage.One "NoMonomorphismRestriction")
                                    else "")))
              (List.rev (!crossFixings))
        | PerGroup => ()
      val () = if null mainWanted then () else defaultAll (solve mainWanted, ", in main's context at its type IO t (5)")
      (* the records, closed *)
      val () = List.app (fn (k, f) => E.add (evidence, k, closeRecord (f ()))) (List.rev (!pendingRecords))
      val () = pendingRecords := []
      val {tycons, classes, cons, fields, methods, values, specified} = !genv
      val values =
        M.foldli (fn (k, b, m) =>
                   M.insert (m, k, case b of
                                     Poly {vars, ctx, ty} => {vars = vars, ctx = List.map (T.mapPred ground) ctx,
                                                              ty = ground ty}
                                   | Mono t => {vars = 0, ctx = [], ty = ground t}
                                   | Rec (t, _) => {vars = 0, ctx = [], ty = ground t}))
          values (!unitValues)
      (* M24: the unit's top level's values with signatures, in a module
         that orders them *)
      val specified = M.foldli (fn (k, _, m) => if M.member (!specifiedHere, k) then M.insert (m, k, ()) else m)
                        specified (!unitValues)
      val result = {values = values, tycons = tycons, classes = classes, cons = cons, fields = fields, methods = methods,
                    specified = specified}
    in
      unitValues := M.empty; locals := M.empty;
      {env = result, errors = List.rev (!errors), derived = generated}
    end

  and closeRecord r =
    case r of
      E.Use {tys, dicts} => E.Use {tys = List.map ground tys, dicts = List.map closeDict dicts}
    | E.Overloaded {ty, dicts} => E.Overloaded {ty = ground ty, dicts = List.map (fn (c, d) => (c, closeDict d)) dicts}
    | E.Binding {scheme = {vars, ctx, ty}, params} =>
        E.Binding {scheme = {vars = vars, ctx = List.map (T.mapPred ground) ctx, ty = ground ty}, params = params}
    | E.Mono t => E.Mono (ground t)
    | E.Instance {inst, vars, params, supers} => E.Instance {inst = inst, vars = vars, params = params, supers = List.map closeDict supers}
    | E.Via {ty, dict} => E.Via {ty = ground ty, dict = closeDict dict}
    | E.DefaultMethod {method, vars, params, dicts} =>
        E.DefaultMethod {method = method, vars = vars, params = params, dicts = List.map closeDict dicts}
    | E.Defaulted {var, preds, candidates, module_, choice} =>
        E.Defaulted {var = var, preds = List.map (T.mapPred ground) preds, candidates = candidates,
                     module_ = module_, choice = ground choice}
    | r => r

  and closeDict d =
    case d of
      E.DParam _ => d
    | E.DInst {inst, tys, args} => E.DInst {inst = inst, tys = List.map ground tys, args = List.map closeDict args}
    | E.DSuper {dict, cls, super} => E.DSuper {dict = closeDict dict, cls = cls, super = super}
end
