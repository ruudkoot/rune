(* HsLint's second inference (the haskell98 roadmap's M16, D54): a
   transliteration of Typing Haskell in Haskell (Jones 1999) over the
   renamed tree, in the form its 11.6.3 calls conformant: each declaration
   group of 4.5.1, which a signature does not cut, has its implicitly
   typed bindings inferred as one list (`tiImpls`) and its explicitly
   typed ones checked against their signatures after (`tiExpl`), and a
   restricted group's explicitly typed bindings may have no predicates.

   Where it departs from the paper, each for the Report as D32 reads it:

   - restriction is Rule 1's over the whole group, with 4.5.5's simple
     pattern binding, one variable, guards allowed, `(x)` and `~x` not
     simple (R18), not the paper's test of the implicit bindings alone;
   - a pattern binding is inferred as it stands, not by the paper's
     translation to a variable and selectors, and a signed variable of one
     is held to its signature as an explicitly typed binding is;
   - in a restricted group `split` takes every variable of the group's
     types as known, so a constrained variable one type mentions is
     deferred to the module's end (R20), where the paper's takes the
     variables common to all and defaults the others at once;
   - a variable `split` defaults is bound to its default, where the paper
     leaves it in the types it quantifies;
   - each use of a signed variable has its signature's type (R21(c)), the
     signatures of one group have contexts identical up to renaming
     (R21(b)), and defaulting keeps 4.3.4's conditions (R22), a numeric
     class being `Num` or a subclass of it and a standard one the Report's
     library's;
   - Rule 2 closes where each module is inferred, by its own `default`
     (D30): over a cycle a monomorphic variable of one module's binding is
     not fixed by another's code, and two modules whose defaults differ do
     not both constrain one variable; under `--cycle-default=scc` the
     cycle closes as one, with one `default`;
   - by each binding's module (the haskell2010 roadmap's M27, D10), a
     pattern binding restricts its group only under the restriction (a
     signed variable of one in a group not restricted typed by its
     signature, as the checker types it, where it has no context), and
     under MonoLocalBinds a local group none of whose variables but its own
     is closed generalises nothing (GHC's NoGen), its predicates deferred.

   Its substitution is held in the type variables (HsLintTypes), so the
   paper's `apply s` is `zonk`. It shares only the renamer with the
   checker (D54): its unifier, its kinds and its context reduction are
   HsLintTypes', HsLintKinds' and HsLintClasses'. A refusal is
   `HsLintTypes.Refuse`, with where and why, the why naming the
   conformance table's row where one is for it. *)
structure HsLintInfer =
struct
  structure A = HsAst
  structure T = HsLintTypes
  structure C = HsLintClasses
  structure E = HsLintEnv
  structure M = StringMap

  fun refuse (span, msg) = raise T.Refuse (span, msg)

  (* a refusal whose text shows types: their variables named afresh *)
  fun refuseWith (span, f) = raise T.Refuse (span, T.message f)

  (* M22: several instances match a predicate, none the most specific
     that may stand for the others *)
  fun deep p =
    "the instances' contexts do not end: solving " ^ T.showPred p ^ " meets a chain of 200 instances (UndecidableInstances' bound)"

  (* M23: an equation of improvement that does not hold; M22c: IsString's
     rule at a list *)
  fun improving (p as T.IsIn (c, _), a, b) =
    case !C.stringRule of
      SOME (s, _) =>
        if T.idEq (c, s) then
          T.showPred p ^ ": IsString at a list has Char elements (rhc's rule, as base's instance (a ~ Char) => " ^
          "IsString [a]), and " ^ T.showTy a ^ " is not " ^ T.showTy b
        else fundep (p, a, b)
    | NONE => fundep (p, a, b)
  and fundep (p, a, b) =
    "the functional dependency of " ^ T.showPred p ^ " equates " ^ T.showTy a ^ " with " ^ T.showTy b ^
    ", which do not unify, or one of which is a variable of a signature: improvement from a given is refused (D34)"

  fun overlapping (p, heads) =
    "the instances " ^ String.concatWith " and " (List.map T.showPred heads) ^ " overlap at " ^ T.showPred p ^
    ", and neither is more specific with a pragma that lets it stand for the other (OVERLAPPING, OVERLAPPABLE, OVERLAPS)"

  fun nameOf (A.Name (_, q)) = q
  fun spanOfName (A.Name ({span, ...}, _)) = span
  (* a name as the source writes it: a local's without the renamer's `#n` *)
  fun plain ({name, ...} : T.id) =
    case CharVector.findi (fn (i, c) => c = #"#" andalso i > 0) name of
      SOME (i, _) => String.substring (name, 0, i)
    | NONE => name
  fun key n = T.idKey (nameOf n)

  (* ---- the state of an inference ---- *)

  (* the predicates of what is being inferred, which a binding group
     collects for itself (the paper's lists of predicates) *)
  val preds : T.pred list ref = ref []
  fun push ps = preds := ps @ !preds

  fun collecting f =
    let
      val saved = !preds
      val () = preds := []
      val r = f () handle e => (preds := saved; raise e)
      val ps = !preds
    in
      preds := saved; (r, ps)
    end

  (* the top level: the schemes inferred or declared so far, and the types
     of the monomorphic bindings, whose variables are fixed *)
  val tops : T.scheme M.map ref = ref M.empty
  val topMono : T.ty list ref = ref []
  (* the module whose bindings are inferred, for its defaults *)
  val current = ref ""
  val inLibrary = ref false

  (* M27: MonoLocalBinds' closedness, HsLint's own (GHC's
     isClosedBndrGroup): by key, the variables that are not closed, an
     argument's, a lambda's, a case alternative's, a generator's, a
     statement's, a group's while it is inferred and a let-bound one whose
     type is not closed, each with its module; "" a closed one's *)
  val openKeys : string M.map ref = ref M.empty
  fun monoLocalIn mid = mid <> "" andalso HsLanguage.has (E.languageOf mid, HsLanguage.MonoLocalBinds)

  (* A default the inference chose: where, the predicates and the type,
     and whether Rule 2 chose it, where the module was inferred. *)
  type default = {module : string, span : HsSource.span, preds : T.pred list, choice : T.ty, ruleTwo : bool}
  val chosen : default list ref = ref []

  (* A binding of the top level as the inference left it, and whether its
     group is restricted (Rule 1). *)
  type binding = {module : string, id : T.id, scheme : T.scheme, signed : bool, restricted : bool, span : HsSource.span}
  val bindings : binding list ref = ref []

  (* M24: the variables of the signatures whose binding is checked, which
     a ScopedTypeVariables signature inside names: fixed for it; and the
     keys of the values with a signature in a module that orders their
     variables, which a type argument may name *)
  val scopedMono : T.ty list ref = ref []
  val signedKeys : unit M.map ref = ref M.empty

  (* M26: the givens of the signatures and polytypes whose bindings
     enclose what is inferred (HsLintInfer.genAt) *)
  val outerGivens : T.pred list ref = ref []

  fun reset () = (preds := []; tops := M.empty; topMono := []; current := ""; inLibrary := false; chosen := [];
                  bindings := []; T.ruleTwo := ""; openKeys := M.empty; scopedMono := []; signedKeys := M.empty;
                  T.rigids := []; T.holes := [])

  (* What the inference of some modules leaves for the modules after them:
     the types of the top level, its monomorphic variables, the defaults
     chosen and the bindings found *)
  type saved = {tops : T.scheme M.map, topMono : T.ty list, chosen : default list, bindings : binding list}

  fun save () : saved = {tops = !tops, topMono = !topMono, chosen = !chosen, bindings = !bindings}

  (* the types of the top level and the monomorphic variables restored;
     the defaults chosen and the bindings found those of the modules
     inferred after, which a report and a part read, and not those of the
     units before, which they do not (build-cache-issues.md, issue 39) *)
  fun restore (s : saved) =
    (reset (); tops := #tops s; topMono := #topMono s)

  (* what the inference found of the modules `ids` alone: their types of
     the top level, defaults and bindings; their monomorphic variables
     their modules' Rule 2 has resolved, and not kept *)
  fun part (ids : string list) : saved =
    let
      fun mine m = List.exists (fn i => i = m) ids
    in
      {tops = E.ownFold (fn (k, v, acc) => M.insert (acc, k, v)) M.empty (!tops, ids),
       topMono = [],
       chosen = List.filter (fn {module, ...} : default => mine module) (!chosen),
       bindings = List.filter (fn {module, ...} : binding => mine module) (!bindings)}
    end

  (* the first part's map the start, as HsLintEnv.join's *)
  fun join (parts : saved list) : saved =
    {tops = case parts of
              [] => M.empty
            | p :: ps => List.foldl (fn (q, m) => M.foldli (fn (k, v, m) => M.insert (m, k, v)) m (#tops q)) (#tops p) ps,
     topMono = List.concat (List.map #topMono parts), chosen = List.concat (List.map #chosen parts),
     bindings = List.concat (List.map #bindings parts)}

  (* an environment of locals: their schemes, and the types of those that
     are monomorphic, whose variables are fixed (`tv (apply s as)`) *)
  type env = {vals : T.scheme M.map, mono : T.ty list}

  val empty : env = {vals = M.empty, mono = []}

  fun extend ({vals, mono} : env, binds : (string * T.scheme) list) : env =
    {vals = List.foldl (fn ((k, sc), m) => M.insert (m, k, sc)) vals binds,
     mono = List.foldl (fn ((_, sc), acc) => List.map T.TVar (T.schemeTvs sc) @ acc) mono binds}

  (* RankNTypes (the haskell2010 roadmap's M26; Serrano et al. 2020,
     section 4, without Quick Look): a variable given a polytype, as a
     parameter or a field, has it as its scheme, its bound variables
     generic, instantiated where it is used (rule iall) *)
  fun schemeOfForall t =
    case T.prune t of
      T.TForall (vs, ps, b) =>
        let
          val s = ListPair.zip (List.map #id vs, List.tabulate (length vs, T.TGen))
        in
          T.Forall (List.map #kind vs, (List.map (fn (c, ts) => T.IsIn (c, List.map (T.substCon s) ts)) ps, T.substCon s b))
        end
    | t' => T.toScheme t'

  fun extendMono (env : env, binds : (string * T.ty) list) =
    (if monoLocalIn (!current) then List.app (fn (k, _) => openKeys := M.insert (!openKeys, k, !current)) binds else ();
     extend (env, List.map (fn (k, t) => (k, if T.isForall t then schemeOfForall t else T.toScheme t)) binds))

  fun fixedVars ({mono, ...} : env) = T.tvsList (List.map T.zonk (mono @ !topMono @ !scopedMono))

  fun unify (span, what, a, b) =
    T.unify (a, b)
    handle T.Unify why =>
      refuseWith (span, fn () => what ^ ": " ^ T.showTy (T.zonk a) ^ " against " ^ T.showTy (T.zonk b) ^ " (" ^ why ^ ")")

  fun instantiate sc = let val (ps, t) = T.freshInst sc in push ps; t end

  (* M26: a type with its `forall`s at the top instantiated, each at
     fresh variables, its context wanted (rule iall) *)
  fun instTop t = if T.isForall t then instTop (instantiate (schemeOfForall t)) else t

  (* `scoped f`: `f ()`, the type variables in scope put back after *)
  fun scoped f =
    let val saved = !E.tyScope
    in (f () before E.tyScope := saved) handle e => (E.tyScope := saved; raise e) end

  fun member (v, vs) = List.exists (fn w => T.tvEq (v, w)) vs
  fun minus (vs, ws) = List.filter (fn v => not (member (v, ws))) vs
  fun union vss = List.foldl (fn (vs, acc) => acc @ minus (vs, acc)) [] vss
  fun intersect [] = []
    | intersect (vs :: vss) = List.filter (fn v => List.all (fn ws => member (v, ws)) vss) vs

  (* ---- the Prelude's types and classes, which the translations name ---- *)

  fun cls name = E.preludeId name
  fun tBool () = E.preludeTy "Bool"
  fun tChar () = E.preludeTy "Char"

  (* ---- names ---- *)

  (* a variable's scheme: a local's, the top level's, a method's, a
     field's; a primitive of rhc's library, which has no binding to give it
     a type, or a name the library leaves unresolved (until M17's overlay),
     is `forall a. a` *)
  val anything = T.Forall ([T.Star], ([], T.TGen 0))

  (* PreludeRuntime's primitives of a data type's tags, which an
     enumeration's derived instances name (D42), at their own types:
     `con_tag :: a -> Int` and `tag_con :: Int -> a` *)
  fun tagPrimitive ({qual, name} : T.id) =
    if qual <> E.libraryId "PreludeRuntime" then NONE
    else
      case name of
        "con_tag" => SOME (T.Forall ([T.Star], ([], T.fn_ (T.TGen 0, E.preludeTy "Int"))))
      | "tag_con" => SOME (T.Forall ([T.Star], ([], T.fn_ (E.preludeTy "Int", T.TGen 0))))
      | _ => NONE

  fun lookup (env : env, n as A.Name ({span, ...}, q)) : T.scheme =
    let val k = T.idKey q
    in
      case M.find (#vals env, k) of
        SOME sc => sc
      | NONE =>
          case M.find (!tops, k) of
            SOME sc => sc
          | NONE =>
              case M.find (!E.methods, k) of
                SOME {scheme, ...} => scheme
              | NONE =>
                  case M.find (!E.fields, k) of
                    SOME {scheme, ...} => scheme
                  | NONE =>
                      case tagPrimitive q of
                        SOME sc => sc
                      | NONE =>
                          if #qual q <> "" andalso not (M.member (!E.programModules, #qual q)) then anything
                          else if !inLibrary then anything
                          else refuse (span, "hslint has no type for `" ^ A.nameText q ^ "`")
    end

  (* a constructor's instance: its arguments, its result and its context,
     at fresh variables for its type's parameters *)
  (* a constructor the library names and does not define, until M17's
     overlay: its arguments are what they are given *)
  val unknown = {args = [], result = T.TGen ~1, con = NONE, hidden = []}

  (* M25: the skolems of the existential patterns being inferred, each a
     constant of its own (HsLint's second inference has no rigid variables),
     and the givens their constructors' contexts give *)
  val skolemCount = ref 0
  val localGivens : T.pred list ref = ref []
  val inPattern = ref false
  fun skolem k = (skolemCount := !skolemCount + 1; T.TCon {id = {qual = "'sk", name = "sk" ^ Int.toString (!skolemCount)}, kind = k})
  fun isSkolem t = case T.prune t of T.TCon {id = {qual = "'sk", ...}, ...} => true | _ => false
  fun hasSkolem t = case T.prune t of T.TAp (a, b) => hasSkolem a orelse hasSkolem b | t' => isSkolem t'

  fun conInst (A.Name ({span, ...}, q)) : {args : T.ty list, result : T.ty, con : E.con option, hidden : T.ty list} =
    case (#qual q, #name q) of
      ("", "()") => {args = [], result = T.tUnit, con = NONE, hidden = []}
    | ("", "[]") => {args = [], result = T.list (T.newTVar T.Star), con = NONE, hidden = []}
    | ("", ":") => let val a = T.newTVar T.Star in {args = [a, T.list a], result = T.list a, con = NONE, hidden = []} end
    | ("", n) =>
        if String.isPrefix "(," n then
          let val ts = List.tabulate (size n - 1, fn _ => T.newTVar T.Star)
          in {args = ts, result = T.tuple ts, con = NONE, hidden = []} end
        else if !inLibrary then unknown
        else refuse (span, "`" ^ n ^ "` is not a constructor")
    | _ =>
        case M.find (!E.cons, T.idKey q) of
          SOME (c as {tycon, args, context, scheme = T.Forall (ks, (excx, _)), ...}) =>
            let
              val kind = getOpt (E.tyconKind tycon, T.Star)
              val univ = List.map T.newTVar (E.argKinds kind)
              val result = List.foldl (fn (v, f) => T.TAp (f, v)) (T.TCon {id = tycon, kind = kind}) univ
            in
              (* M25: an existential constructor's scheme binds its type's
                 parameters and then the types it hides, its context theirs
                 (HsLintEnv), as a unit's saved part keeps it *)
              case if length ks > length univ then SOME (List.drop (ks, length univ)) else NONE of
                SOME kinds =>
                  (* in a pattern its hidden types are skolems and its context a given;
                     in an expression fresh variables, and its context wanted *)
                  let
                    val hidden = List.map (if !inPattern then skolem else T.newTVar) kinds
                    val vs = Vector.fromList (univ @ hidden)
                    val ps = List.map (T.instPred vs) excx
                  in
                    if !inPattern then localGivens := ps @ !localGivens else push ps;
                    {args = List.map (T.inst vs) args, result = result, con = SOME c, hidden = hidden}
                  end
              | NONE =>
              let val vs = Vector.fromList univ
              in
              push (List.map (T.instPred vs) context);
              {args = List.map (T.inst vs) args, result = result, con = SOME c, hidden = []}
              end
            end
        | NONE =>
            if !inLibrary orelse not (M.member (!E.programModules, #qual q)) then unknown
            else refuse (span, "hslint has no constructor `" ^ A.nameText q ^ "`")

  fun conType n =
    case conInst n of
      {result = T.TGen ~1, ...} => T.newTVar T.Star
    | {args, result, ...} => T.fnMany (args, result)

  (* ---- literals ---- *)

  (* OverloadedStrings' class (M22c): IsString, of the library's
     Data.String *)
  fun isStringId () = {qual = E.libraryId "Data.String", name = "IsString"} : T.id

  (* whether a string literal is OverloadedStrings', `fromString "..."`:
     its module under the feature, and the literal not a derived
     instance's, whose are String's as GHC's are *)
  fun stringsIn mid = HsLanguage.has (E.languageOf mid, HsLanguage.OverloadedStrings)
  fun overloadedString ({span, ...} : A.ann) = stringsIn (!current) andalso not (String.isPrefix "derived " (#file span))

  fun tiLit (A.Lit (ann, l)) =
    case l of
      A.LInt _ => let val a = T.newTVar T.Star in push [T.IsIn (cls "Num", [a])]; a end
    | A.LFloat _ => let val a = T.newTVar T.Star in push [T.IsIn (cls "Fractional", [a])]; a end
    | A.LChar _ => tChar ()
    | A.LString _ =>
        if overloadedString ann then let val a = T.newTVar T.Star in push [T.IsIn (isStringId (), [a])]; a end
        else T.list (tChar ())

  (* ---- patterns (11.2) ---- *)

  (* ViewPatterns: the locals a view's expression is checked among, those
     of where its pattern is (`withViews`), and the variables the patterns
     before it bind, as they are bound; the check of an expression,
     tiExp's, set below *)
  val viewEnv : env ref = ref empty
  val leftBinds : (string * T.ty) list ref = ref []
  val viewExp : (env * A.exp -> T.ty) ref = ref (fn _ => raise Fail "hslint: no check of a view's expression")
  fun left (k, t) = leftBinds := (k, t) :: !leftBinds

  fun tiPat (A.P ({span, ...}, x)) : (string * T.ty) list * T.ty =
    case x of
      A.PVar n => let val t = T.newTVar T.Star in left (key n, t); ([(key n, t)], t) end
    | A.PWild => ([], T.newTVar T.Star)
    | A.PLit (l as A.Lit (ann, A.LString _)) =>
        (* compared by `==`, IsString having no superclass to give Eq *)
        if overloadedString ann then let val t = tiLit l in push [T.IsIn (cls "Eq", [t])]; ([], t) end
        else ([], tiLit l)
    | A.PLit l => ([], tiLit l)
    | A.PNegLit l => ([], tiLit l)
    | A.PCon (c, ps) => conPat (span, c, ps)
    | A.PRec (c, fps) =>
        let
          (* a pattern's constructor, as conPat's: M25's `K {}` of an
             existential constructor makes skolems of its hidden types *)
          val saved = !inPattern
          val () = inPattern := true
          val inst = conInst c handle e => (inPattern := saved; raise e)
          val () = inPattern := saved
          val {args, result, con, ...} =
            case inst of {result = T.TGen ~1, ...} => {args = [], result = T.newTVar T.Star, con = NONE, hidden = []} | r => r
          val fs = case con of SOME {fields, ...} => fields | NONE => []
          fun position (f, i, []) =
                refuse (spanOfName f, "the field `" ^ #name (nameOf f) ^ "` is not one of the constructor's " ^
                                      "(pat.m.label.declared)")
            | position (f, i, SOME g :: rest) = if T.idEq (nameOf f, g) then i else position (f, i + 1, rest)
            | position (f, i, NONE :: rest) = position (f, i + 1, rest)
          fun go ([], _, binds) = binds
            | go ((f, p) :: rest, seen, binds) =
                let
                  val i = position (f, 0, fs)
                  val () = if List.exists (fn j => j = i) seen then
                             refuse (spanOfName f, "the field `" ^ #name (nameOf f) ^ "` twice in a pattern " ^
                                                   "(pat.m.label.twice)")
                           else ()
                  val a = List.nth (args, i)
                  val bs = if T.isForall a then polyPat (p, a)
                           else let val (bs, t) = tiPat p in unify (A.spanOfPat p, "a field's pattern", t, a); bs end
                in
                  go (rest, i :: seen, binds @ bs)
                end
        in
          (go (fps, [], []), result)
        end
    | A.PTuple ps =>
        let val (bss, ts) = ListPair.unzip (List.map tiPat ps)
        in (List.concat bss, T.tuple ts) end
    | A.PList ps =>
        let
          val a = T.newTVar T.Star
          val bss = List.map (fn p => let val (bs, t) = tiPat p in unify (A.spanOfPat p, "an element of a list pattern", t, a); bs end) ps
        in
          (List.concat bss, T.list a)
        end
    | A.PParen p => tiPat p
    | A.PAs (n, p) =>
        let
          val a = T.newTVar T.Star
          val () = left (key n, a)
          val (bs, t) = tiPat p
        in
          unify (span, "an as-pattern", a, t); ((key n, a) :: bs, a)
        end
    | A.PLazy p => tiPat p
    | A.PBang p => tiPat p
    | A.PNPlusK (n, _) =>
        let val a = T.newTVar T.Star in push [T.IsIn (cls "Integral", [a])]; left (key n, a); ([(key n, a)], a) end
    (* ViewPatterns' `(e -> p)`, of e's argument's type, its result p's *)
    | A.PView (e, p) =>
        let
          val te = !viewExp (extendMono (!viewEnv, List.rev (!leftBinds)), e)
          val (bs, tp) = tiPat p
          val a = T.newTVar T.Star
        in
          unify (span, "a view pattern's expression and its pattern (ViewPatterns)", te, T.fn_ (a, tp)); (bs, a)
        end
    (* OrPatterns' `(p1; ...; pn)`: its alternatives of one type, none
       binding a variable *)
    | A.POr ps =>
        let
          val a = T.newTVar T.Star
          val () = List.app (fn p => let val (_, t) = tiPat p in unify (A.spanOfPat p, "an alternative of an or-pattern", t, a) end) ps
        in
          ([], a)
        end
    | A.PSeq [A.PA l, A.PO (A.ConOp c), A.PA r] => conPat (span, c, [l, r])
    (* M24: a pattern's signature, its names not in scope bound to fresh
       variables, in scope where the pattern's variables are *)
    | A.PSig (p, t) =>
        let
          val (bs, tp) = tiPat p
          val scope =
            List.rev
              (List.foldl (fn ((n, u), acc) => if List.exists (fn (m, _) => m = n) acc then acc else (n, u) :: acc) []
                 (!E.tyScope))
          val {ty = st, named, ...} =
            E.typeSigWith {fixed = scope, context = NONE, ty = t, span = span, binders = NONE, scoped = List.map #1 scope,
                           lifted = true}
        in
          E.tyScope := List.map (fn (n, v) => (n, T.TVar v)) named @ !E.tyScope;
          unify (span, "a pattern and its signature", tp, st);
          (bs, tp)
        end
    | _ => refuse (span, "hslint: a pattern of a form it does not know")

  (* M26: a pattern on a value of a polytype: a variable has it, `_`
     ignores it, any other matches an instance of it (rule iall at the
     pattern) *)
  and polyPat (p as A.P ({span, ...}, x), t) : (string * T.ty) list =
    case x of
      A.PVar n => (left (key n, t); [(key n, t)])
    | A.PWild => []
    | A.PParen q => polyPat (q, t)
    | _ =>
        let val (bs, tp) = tiPat p
        in unify (span, "a pattern on a value of a polytype", tp, instTop t); bs end

  and conPat (span, c, ps) =
    let
      val saved = !inPattern
      val () = inPattern := true
      val inst = conInst c handle e => (inPattern := saved; raise e)
      val () = inPattern := saved
      val {args, result, ...} =
        case inst of
          {result = T.TGen ~1, ...} => {args = List.map (fn _ => T.newTVar T.Star) ps, result = T.newTVar T.Star, con = NONE, hidden = []}
        | r => r
      val () = if length args = length ps then ()
               else refuse (span, "the constructor `" ^ #name (nameOf c) ^ "` takes " ^ Int.toString (length args) ^
                                  " arguments (pat.con.arity)")
      val bss = ListPair.map (fn (p, a) =>
                                if T.isForall a then polyPat (p, a)   (* M26: a polymorphic field *)
                                else let val (bs, t) = tiPat p in unify (A.spanOfPat p, "a constructor's argument", t, a); bs end)
                  (ps, args)
    in
      (List.concat bss, result)
    end

  fun tiPats ps = let val (bss, ts) = ListPair.unzip (List.map tiPat ps) in (List.concat bss, ts) end

  (* `withViews (env, f)`: `f ()`, the patterns it checks where `env`'s
     locals are, each view's expression among them and the variables the
     patterns before it bind *)
  fun withViews (env : env, f) =
    let
      val saved = (!viewEnv, !leftBinds)
      fun back () = (viewEnv := #1 saved; leftBinds := #2 saved)
    in
      viewEnv := env; leftBinds := [];
      (f () before back ()) handle e => (back (); raise e)
    end
  fun tiPatIn (env, p) = withViews (env, fn () => tiPat p)
  fun tiPatsIn (env, ps) = withViews (env, fn () => tiPats ps)

  (* ---- the bindings of a declaration list ---- *)

  datatype bind =
      Fun of {id : T.id, clauses : (A.pat list * A.rhs) list, span : HsSource.span}
    | Pat of {pat : A.pat, rhs : A.rhs, vars : T.id list, simple : bool, span : HsSource.span}

  fun binders (A.P (_, x)) =
    case x of
      A.PVar n => [nameOf n]
    | A.PCon (_, ps) => List.concat (List.map binders ps)
    | A.PRec (_, fs) => List.concat (List.map (fn (_, p) => binders p) fs)
    | A.PTuple ps => List.concat (List.map binders ps)
    | A.PList ps => List.concat (List.map binders ps)
    | A.PParen p => binders p
    | A.PAs (n, p) => nameOf n :: binders p
    | A.PLazy p => binders p
    | A.PBang p => binders p
    | A.PView (_, p) => binders p
    | A.PNPlusK (n, _) => [nameOf n]
    | A.PSeq items => List.concat (List.map (fn A.PA p => binders p | A.PO _ => []) items)
    | A.PSig (p, _) => binders p
    | _ => []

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

  fun bindsOf (decls : A.decl list) : bind list =
    let
      fun go ([], acc) =
            List.rev (List.map (fn Fun {id, clauses, span} => Fun {id = id, clauses = List.rev clauses, span = span} | b => b) acc)
        | go (A.D ({span, ...}, x) :: rest, acc) =
            case x of
              A.DFun (f, r) =>
                let val id = nameOf (funName f)
                in
                  case acc of
                    Fun {id = id', clauses, span = sp} :: acc' =>
                      if T.idEq (id, id') then go (rest, Fun {id = id, clauses = (funArgs f, r) :: clauses, span = sp} :: acc')
                      else go (rest, Fun {id = id, clauses = [(funArgs f, r)], span = span} :: acc)
                  | _ => go (rest, Fun {id = id, clauses = [(funArgs f, r)], span = span} :: acc)
                end
            | A.DPat (p as A.P (_, px), r) =>
                let
                  (* `x = e`, and a strict `!x = e` (BangPatterns), GHC's
                     binding of the variable *)
                  val simple = case px of A.PVar _ => true | A.PBang (A.P (_, A.PVar _)) => true | _ => false
                in
                  go (rest, Pat {pat = p, rhs = r, vars = binders p, simple = simple, span = span} :: acc)
                end
            | _ => go (rest, acc)
    in
      go (decls, [])
    end

  fun bound (Fun {id, ...}) = [id]
    | bound (Pat {vars, ...}) = vars

  fun bindSpan (Fun {span, ...}) = span
    | bindSpan (Pat {span, ...}) = span

  (* M27: a binder's module: of the top level its qualifier, a local's the
     module inferred *)
  fun moduleOfId (id : T.id) = if #qual id = "" then !current else #qual id
  fun moduleOfBind b = case bound b of id :: _ => moduleOfId id | [] => !current

  (* the signatures of a declaration list of the module `module`, by the
     key of the name: each scheme, its place, and the names of its
     variables where they are in scope over its binding (M24) *)
  fun sigsOf (module, decls : A.decl list) =
    List.foldl (fn (A.D ({span, ...}, A.DSig (vs, cx, t)), m) =>
                     let val {scheme = sc, names, scoped} = E.signatureOf {context = cx, ty = t, span = span, module = module}
                     in List.foldl (fn (v, m) => M.insert (m, key v, (sc, span, if scoped then SOME names else NONE))) m vs end
                 | (_, m) => m)
      M.empty decls

  (* ---- free variables, for the dependency analysis (4.5.1) ---- *)

  fun fvExp (A.E (_, x), acc) =
    case x of
      A.EVar n => key n :: acc
    | A.ECon _ => acc
    | A.ELit _ => acc
    | A.EApp (f, a) => fvExp (a, fvExp (f, acc))
    | A.ESeq items => List.foldl (fn (A.EA e, acc) => fvExp (e, acc) | (A.EO (A.VarOp n), acc) => key n :: acc | (_, acc) => acc)
                        acc items
    | A.ELam (ps, b) => fvExp (b, fvPats (ps, acc))
    | A.ELet (ds, b) => fvExp (b, fvDecls (ds, acc))
    | A.EIf (a, b, c) => fvExp (c, fvExp (b, fvExp (a, acc)))
    | A.ECase (e, alts) => List.foldl (fn (A.Alt (_, p, r), acc) => fvRhs (r, fvPats ([p], acc))) (fvExp (e, acc)) alts
    | A.EDo ss => fvStmts (ss, acc)
    | A.ETuple es => List.foldl fvExp acc es
    | A.EParen e => fvExp (e, acc)
    | A.EList es => List.foldl fvExp acc es
    | A.EEnum (a, b, c) =>
        List.foldl fvExp (fvExp (a, acc)) (List.mapPartial (fn x => x) [b, c])
    | A.EComp (e, ss) => fvExp (e, fvStmts (ss, acc))
    | A.ELeftSec (e, q) => fvExp (e, fvOp (q, acc))
    | A.ERightSec (q, e) => fvExp (e, fvOp (q, acc))
    | A.ERecCon (_, fs) => List.foldl (fn ((_, e), acc) => fvExp (e, acc)) acc fs
    | A.ERecUpd (e, fs) => List.foldl (fn ((_, e), acc) => fvExp (e, acc)) (fvExp (e, acc)) fs
    | A.ESig (e, _, _) => fvExp (e, acc)
    | A.ETyApp (e, _) => fvExp (e, acc)
    | _ => raise Fail "hslint: an extension's form, which the renamer rewrites (HsRename)"
  and fvOp (A.VarOp n, acc) = key n :: acc
    | fvOp (A.ConOp _, acc) = acc
  and fvStmts (ss, acc) =
    List.foldl (fn (A.S (_, s), acc) =>
                  case s of
                    A.SBind (p, e) => fvExp (e, fvPats ([p], acc))
                  | A.SLet ds => fvDecls (ds, acc)
                  | A.SExp e => fvExp (e, acc))
      acc ss
  and fvRhs (A.Rhs (_, x), acc) =
    case x of
      A.Plain (e, w) => fvExp (e, case w of SOME ds => fvDecls (ds, acc) | NONE => acc)
    | A.Guarded (gs, w) =>
        List.foldl (fn (A.Guard (_, qs, e), acc) => fvExp (e, fvStmts (qs, acc)))
          (case w of SOME ds => fvDecls (ds, acc) | NONE => acc) gs
  and fvDecls (ds, acc) =
    List.foldl (fn (A.D (_, x), acc) =>
                  case x of
                    A.DFun (f, r) => fvRhs (r, fvPats (funArgs f, acc))
                  | A.DPat (p, r) => fvRhs (r, fvPats ([p], acc))
                  | _ => acc)
      acc ds
  (* the free variables of patterns' views' expressions (ViewPatterns) *)
  and fvPats (ps, acc) =
    List.foldl (fn (A.P (_, x), acc) =>
                  case x of
                    A.PView (e, p) => fvPats ([p], fvExp (e, acc))
                  | A.PCon (_, ps) => fvPats (ps, acc)
                  | A.PRec (_, fs) => fvPats (List.map #2 fs, acc)
                  | A.PTuple ps => fvPats (ps, acc)
                  | A.PList ps => fvPats (ps, acc)
                  | A.PParen p => fvPats ([p], acc)
                  | A.PAs (_, p) => fvPats ([p], acc)
                  | A.PLazy p => fvPats ([p], acc)
                  | A.PBang p => fvPats ([p], acc)
                  | A.PSig (p, _) => fvPats ([p], acc)
                  | A.PSeq items => fvPats (List.mapPartial (fn A.PA p => SOME p | _ => NONE) items, acc)
                  | A.POr ps => fvPats (ps, acc)
                  | _ => acc)
      acc ps

  fun fvBind (Fun {clauses, ...}) = List.foldl (fn ((ps, r), acc) => fvRhs (r, fvPats (ps, acc))) [] clauses
    | fvBind (Pat {pat, rhs, ...}) = fvRhs (rhs, fvPats ([pat], []))

  (* the declaration groups of a list of bindings, dependencies first;
     under RelaxedPolyRec (2010's 4.5.1), as `relaxed b` says of a
     binding's module, a use of a variable `signed` says has a signature
     makes no dependency *)
  fun groupsOf (bs : bind list, relaxed : bind -> bool, signed : string -> bool) : bind list list =
    let
      val v = Vector.fromList bs
      val owner = Vector.foldli (fn (i, b, m) => List.foldl (fn (id, m) => M.insert (m, T.idKey id, i)) m (bound b)) M.empty v
      val succs =
        Vector.map (fn b => let val r = relaxed b
                            in List.mapPartial (fn k => if r andalso signed k then NONE else M.find (owner, k)) (fvBind b) end)
          v
    in
      List.map (List.map (fn i => Vector.sub (v, i))) (DigraphOrder.sccs Int.compare (List.tabulate (Vector.length v, fn i => i), fn i => Vector.sub (succs, i)))
    end

  (* An existential pattern's scope, by Laeufer and Odersky's rules (D41's
     record; M25), HsLint's own: `f` infers a lambda, an alternative or a
     clause and gives what it makes and the types it gives out. What is
     wanted there of a type a constructor hides must follow from the givens
     of the constructors matched (its context), and no such type may be
     among the types given out or the environment's (the escape check).
     What `f` wants of other types goes on to the enclosing binding. *)
  fun exScope (env : env, span, f) =
    let
      val savedG = !localGivens
      val k0 = !skolemCount
      val ((r, ts), ps) = collecting f handle e => (localGivens := savedG; raise e)
      fun mine t =
        case T.prune t of
          T.TAp (a, b) => mine a orelse mine b
        | T.TCon {id = {qual = "'sk", name}, ...} =>
            (case Int.fromString (String.extract (name, 2, NONE)) of SOME n => n > k0 | NONE => false)
        | _ => false
    in
      if !skolemCount = k0 then (push ps; localGivens := savedG; r)
      else
        let
          val gs = !localGivens
          val (here, out) = List.partition (fn T.IsIn (_, us) => List.exists mine us) (List.map T.zonkPred ps)
        in
          List.app (fn p => if C.entail gs p then ()
                            else refuseWith (span, fn () => "no instance " ^ T.showPred p ^ ": a type an existential " ^
                                                            "constructor hides has only its constructor's context " ^
                                                            "(ExistentialQuantification)")) here;
          List.app (fn t => if mine (T.zonk t) then
                              refuseWith (span, fn () => "a type an existential constructor hides escapes its pattern, in " ^
                                                         T.showTy (T.zonk t) ^ " (ExistentialQuantification)")
                            else ()) ts;
          List.app (fn v => if mine (T.zonk (T.TVar v)) then
                              refuse (span, "a type an existential constructor hides escapes its pattern, to a variable " ^
                                            "of the environment (ExistentialQuantification)")
                            else ()) (fixedVars env);
          push out;
          localGivens := savedG;
          r
        end
    end

  (* M27: whether a group is closed (GHC's isClosedBndrGroup): each
     variable it names, its own binders aside, not open in the binding's
     module by `openKeys` *)
  fun closedGroup (group : bind list) =
    let val own = List.map T.idKey (List.concat (List.map bound group))
    in
      List.all (fn b => let val m = moduleOfBind b
                        in List.all (fn k => List.exists (fn k' => k' = k) own orelse M.find (!openKeys, k) <> SOME m) (fvBind b) end)
        group
    end

  (* a group's binders, once it is inferred, each of a module under
     MonoLocalBinds type-closed where its scheme has no free variable and
     its group was closed or it has a signature (GHC's tcExtendLetEnv);
     every other closed *)
  fun typeClosed (schemes : (T.id * T.scheme * bool) list, closed) =
    List.app (fn (id, sc, signed) =>
                let
                  val m = moduleOfId id
                  val tc = not (monoLocalIn m) orelse ((closed orelse signed) andalso null (T.schemeTvs sc))
                in
                  openKeys := M.insert (!openKeys, T.idKey id, if tc then "" else m)
                end)
      schemes

  (* ---- expressions (11.3) ---- *)

  fun tiExp (env : env) (A.E ({span, ...}, x)) : T.ty =
    case x of
      A.EVar n => instTop (instantiate (lookup (env, n)))
    | A.ECon n => conType n
    | A.ELit l => tiLit l
    | A.EApp (f, a) =>
        let
          val tf = tiExp env f
        in
          (* M26: a function whose parameter or result has a `forall`: the
             argument checked against the parameter (rule iarg), the
             result's `forall`s instantiated (iall) *)
          case T.spine (T.zonk tf) of
            (T.TCon {id = {qual = "", name = "(->)"}, ...}, [p, r]) =>
              if T.hasForall p orelse T.hasForall r then (checkExp (env, a, p, "an argument"); instTop r)
              else applied (env, span, tf, a)
          | _ => applied (env, span, tf, a)
        end
    | A.ESeq [A.EA l, A.EO q, A.EA r] =>
        let
          val top = opType (env, q)
          fun arrow t = case T.spine (T.zonk t) of
                          (T.TCon {id = {qual = "", name = "(->)"}, ...}, [p, r]) => SOME (p, r)
                        | _ => NONE
        in
          (* M26: an operator whose parameters have a `forall`: each operand
             checked against its own (rule iarg), the result's instantiated *)
          case (if T.hasForall (T.zonk top) then Option.mapPartial (fn (p1, rest) => Option.map (fn (p2, res) => (p1, p2, res)) (arrow rest)) (arrow top)
                else NONE) of
            SOME (p1, p2, res) =>
              (checkExp (env, l, p1, "an operator's left operand"); checkExp (env, r, p2, "an operator's right operand"); instTop res)
          | NONE =>
              let
                val tl = tiExp env l
                val tr = tiExp env r
                val res = T.newTVar T.Star
              in
                unify (span, "an operator's operands", top, T.fn_ (tl, T.fn_ (tr, res))); res
              end
        end
    | A.ESeq [A.ENeg, A.EA e] =>
        let val t = tiExp env e in push [T.IsIn (cls "Num", [t])]; t end
    | A.ESeq _ => refuse (span, "hslint: a sequence of operators fixity did not resolve")
    | A.ELam (ps, b) =>
        scoped (fn () =>
          exScope (env, span, fn () =>
            let
              val (binds, ts) = tiPatsIn (env, ps)
              val t = T.fnMany (ts, tiExp (extendMono (env, binds)) b)
            in
              (t, [t])
            end))
    | A.ELet (ds, b) => tiExp (tiDecls (env, ds)) b
    | A.EIf (c, t, e) =>
        let
          val () = unify (A.spanOfExp c, "a condition (exp.if.type.cond)", tiExp env c, tBool ())
          val tt = tiExp env t
        in
          unify (A.spanOfExp e, "the branches of `if` (exp.if.type.branches)", tiExp env e, tt); tt
        end
    | A.ECase (e, alts) =>
        let
          val te = tiExp env e
          val r = T.newHole T.Star
        in
          List.app (fn A.Alt ({span = sp, ...}, p, rhs) =>
                      scoped (fn () =>
                        exScope (env, sp, fn () =>
                          let
                            val (binds, tp) = tiPatIn (env, p)
                            val () = unify (A.spanOfPat p, "a pattern of `case` (exp.case.type.pats)", tp, te)
                          in
                            (unify (sp, "the bodies of `case` (exp.case.type.bodies)", tiRhs (extendMono (env, binds), rhs), r),
                             [r, te])
                          end)))
            alts;
          r
        end
    | A.EDo ss =>
        (* by its translation (3.14): `do {e} = e`, `do {e; ss} = e >> do {ss}`,
           `do {p <- e; ss} = e >>= \p -> do {ss}` (with `fail`), and
           `do {let ds; ss} = let ds in do {ss}` *)
        let
          fun go (env, []) = refuse (span, "a `do` with no statement")
            | go (env, [A.S (_, A.SExp e)]) = tiExp env e
            | go (env, [A.S ({span = sp, ...}, _)]) = refuse (sp, "the last statement of `do` is an expression")
            | go (env, A.S (_, s) :: rest) =
                case s of
                  A.SExp e => monadicIn (env, e, T.newTVar T.Star, fn () => go (env, rest))
                | A.SBind (p, e) =>
                    (* M25: the pattern's hidden types in scope over the statements after it *)
                    exScope (env, A.spanOfPat p, fn () =>
                      let
                        val (binds, tp) = tiPatIn (env, p)
                        val r = monadicIn (env, e, tp, fn () => go (extendMono (env, binds), rest))
                      in
                        (r, [r])
                      end)
                | A.SLet ds => go (tiDecls (env, ds), rest)
          and monadicIn (env, e, ta, rest) =
            let
              val m = T.newTVar (T.KFun (T.Star, T.Star))
              val () = push [T.IsIn (cls "Monad", [m])]
              val () = unify (A.spanOfExp e, "a statement of `do` (exp.do.methods)", tiExp env e, T.TAp (m, ta))
              val r = rest ()
            in
              unify (span, "the rest of `do` (exp.do.methods)", r, T.TAp (m, T.newTVar T.Star)); r
            end
        in
          scoped (fn () => go (env, ss))
        end
    | A.ETuple es => T.tuple (List.map (tiExp env) es)
    | A.EParen e => tiExp env e
    | A.EList es =>
        let val a = T.newTVar T.Star
        in
          List.app (fn e => unify (A.spanOfExp e, "an element of a list (exp.list.type.same)", tiExp env e, a)) es;
          T.list a
        end
    | A.EEnum (f, t, u) =>
        let
          val a = tiExp env f
          val () = List.app (fn e => unify (A.spanOfExp e, "a bound of an arithmetic sequence (exp.seq.type)", tiExp env e, a))
                     (List.mapPartial (fn x => x) [t, u])
        in
          push [T.IsIn (cls "Enum", [a])]; T.list a
        end
    | A.EComp (e, quals) =>
        let
          (* a generator's pattern's hidden types (M25) in scope over
             what follows it *)
          fun go (env, []) = T.list (tiExp env e)
            | go (env, A.S (_, s) :: rest) =
                case s of
                  A.SBind (p, g) =>
                    let
                      val tg = tiExp env g
                    in
                      exScope (env, A.spanOfPat p, fn () =>
                        let
                          val (binds, tp) = tiPat p
                          val () = unify (A.spanOfExp g, "a generator (exp.comp.gen.type)", tg, T.list tp)
                          val r = go (extendMono (env, binds), rest)
                        in
                          (r, [r])
                        end)
                    end
                | A.SLet ds => go (tiDecls (env, ds), rest)
                | A.SExp g => (unify (A.spanOfExp g, "a guard (exp.comp.guard.type)", tiExp env g, tBool ()); go (env, rest))
        in
          scoped (fn () => go (env, quals))
        end
    | A.ELeftSec (e, q) =>
        let
          val top = opType (env, q)
          val te = tiExp env e
          val b = T.newTVar T.Star
          val c = T.newTVar T.Star
        in
          unify (span, "a section", top, T.fn_ (te, T.fn_ (b, c))); T.fn_ (b, c)
        end
    | A.ERightSec (q, e) =>
        let
          val top = opType (env, q)
          val te = tiExp env e
          val a = T.newTVar T.Star
          val c = T.newTVar T.Star
        in
          unify (span, "a section", top, T.fn_ (a, T.fn_ (te, c))); T.fn_ (a, c)
        end
    | A.ERecCon (c, fes) =>
        let
          val {args, result, con, ...} =
            case conInst c of {result = T.TGen ~1, ...} => {args = [], result = T.newTVar T.Star, con = NONE, hidden = []} | r => r
          val (fs, strict) = case con of SOME {fields, strict, ...} => (fields, strict) | NONE => ([], [])
          fun position (f, i, []) =
                refuse (spanOfName f, "the field `" ^ #name (nameOf f) ^ "` is not one of the constructor's " ^
                                      "(exp.field.con.notown)")
            | position (f, i, SOME g :: rest) = if T.idEq (nameOf f, g) then i else position (f, i + 1, rest)
            | position (f, i, NONE :: rest) = position (f, i + 1, rest)
          val given =
            List.foldl (fn ((f, e), seen) =>
                          let val i = position (f, 0, fs)
                          in
                            if List.exists (fn j => j = i) seen then
                              refuse (spanOfName f, "the field `" ^ #name (nameOf f) ^ "` given twice (exp.field.con.twice)")
                            else ();
                            if T.hasForall (List.nth (args, i)) then checkExp (env, e, List.nth (args, i), "a field's value")
                            else unify (A.spanOfExp e, "a field's value", tiExp env e, List.nth (args, i));
                            i :: seen
                          end)
              [] fes
          val () =
            ListPair.app (fn (i, s) => if s andalso not (List.exists (fn j => j = i) given) then
                                         refuse (span, "a strict field is left out of a construction (exp.field.con.strict)")
                                       else ())
              (List.tabulate (length strict, fn i => i), strict)
        in
          result
        end
    | A.ERecUpd (e, fes) => recUpd (env, span, e, fes)
    | A.ESig (e, cx, t) =>
        let
          val {scheme = sc, names, scoped = sco} = E.signatureOf {context = cx, ty = t, span = span, module = !current}
          val () = push (checkExpl (env, sc, false, span, "the expression", fn t => checkExp (env, e, t, "the expression"),
                                    if sco then SOME names else NONE))
        in
          instTop (instantiate sc)
        end
    | A.ETyApp (f, a) => typeApplied (env, span, f, [a])
    | _ => raise Fail "hslint: an extension's form, which the renamer rewrites (HsRename)"

  and opType (env, A.VarOp n) = instTop (instantiate (lookup (env, n)))
    | opType (env, A.ConOp n) = conType n

  (* an application whose function's type has no `forall` (11.3) *)
  and applied (env, span, tf, a) =
    let
      val ta = tiExp env a
      val r = T.newTVar T.Star
    in
      unify (span, "an application", tf, T.fn_ (ta, r)); r
    end

  (* ---- RankNTypes (the haskell2010 roadmap's M26): Serrano et al.
     2020's section 4, Figs. 2 to 4, without Quick Look and without rule
     ityarg ---- *)

  (* `checkExp (env, e, t, what)`: `e` checked against `t` (the checking
     judgement): a polytype by rule gen, its variables rigid and its
     context given; a type with a `forall` inside pushed through
     parentheses, a lambda (abs), `if`, `case` and `let`; any other
     inferred and unified with it, simplified subsumption's equality
     (rule app's last premise), two polytypes one up to their bound
     variables' names *)
  and checkExp (env : env, e as A.E ({span, ...}, x), t : T.ty, what : string) : unit =
    let val tz = T.zonk t
    in
      if T.isForall tz then genAt (env, span, tz, fn rho => checkExp (env, e, rho, what))
      else if not (T.hasForall tz) then unify (span, what, tiExp env e, tz)
      else
        case x of
          A.EParen e' => checkExp (env, e', tz, what)
        | A.ELam (ps, b) =>
            scoped (fn () => exScope (env, span, fn () => (withViews (env, fn () => lamAgainst (env, span, ps, b, tz, what)), [tz])))
        | A.EIf (c, t1, e1) =>
            (unify (A.spanOfExp c, "a condition (exp.if.type.cond)", tiExp env c, tBool ());
             checkExp (env, t1, tz, what); checkExp (env, e1, tz, what))
        | A.ECase (e0, alts) =>
            let val te = tiExp env e0
            in
              List.app (fn A.Alt ({span = sp, ...}, p, rhs) =>
                          scoped (fn () =>
                            exScope (env, sp, fn () =>
                              let
                                val (binds, tp) = tiPatIn (env, p)
                                val () = unify (A.spanOfPat p, "a pattern of `case` (exp.case.type.pats)", tp, te)
                              in
                                (checkRhs (extendMono (env, binds), rhs, tz, what), [tz, te])
                              end)))
                alts
            end
        | A.ELet (ds, b) => checkExp (tiDecls (env, ds), b, tz, what)
        | _ => unify (span, what, tiExp env e, tz)
    end

  (* rule gen: `body rho` at the polytype's type, its variables fresh rigid
     ones (skolems) and its context given; a predicate the body wants of a
     skolem entailed by the givens there, the others the enclosing
     binding's; no skolem in a type of the environment or of the polytype
     after, which would be its variable's escape *)
  and genAt (env, span, pt, body) =
    case T.prune pt of
      T.TForall (vs, ps, b) =>
        let
          val sks = List.map (fn {kind, ...} => T.newTVar kind) vs
          val skVars = List.mapPartial (fn T.TVar v => SOME v | _ => NONE) sks
          val s = ListPair.zip (List.map #id vs, sks)
          val gs = List.map (fn (c, ts) => T.IsIn (c, List.map (T.substCon s) ts)) ps
          val rho = T.substCon s b
          val savedRigids = !T.rigids
          val savedGivens = !outerGivens
          fun putBack () = (T.rigids := savedRigids; outerGivens := savedGivens)
          val () = T.rigids := List.map T.tvId skVars @ savedRigids
          val () = outerGivens := gs @ savedGivens
          val ((), qs) = collecting (fn () => body rho) handle e => (putBack (); raise e)
          val () = putBack ()
          fun mine t = List.exists (fn v => T.occurs (v, t)) skVars
          (* a predicate of a skolem, or one the polytype's own context
             gives though it names none (T3692's `Bar a => a`, its `a` the
             signature's) *)
          val (here, out) = List.partition (fn q as T.IsIn (_, ts) => List.exists mine ts orelse
                                                                      not (null gs) andalso C.entail gs q)
                                           (List.map T.zonkPred qs)
        in
          List.app (fn q => if C.entail (gs @ savedGivens) q then ()
                            else refuseWith (span, fn () => "no instance " ^ T.showPred q ^ ", which the polytype " ^
                                                            T.showTy (T.zonk pt) ^ "'s context does not give " ^
                                                            "(RankNTypes)"))
            here;
          if List.exists (fn v => List.exists (fn w => T.tvEq (v, w)) skVars) (fixedVars env @ T.tvs (T.zonk pt)) then
            refuseWith (span, fn () => "a variable of the polytype " ^ T.showTy (T.zonk pt) ^ " escapes to a type outside it " ^
                                       "(RankNTypes)")
          else ();
          push out
        end
    | t => body t

  (* rule abs against a function type: each pattern against its
     parameter's type, a polytype's by its variable, the body against the
     result; a pattern after a `forall` in the result refused, as the
     checker refuses it *)
  and lamAgainst (env, span, ps, b, t, what) =
    let
      fun go (env, [], t) = checkExp (env, b, t, what)
        | go (env, ps as p :: rest, t) =
            case T.spine (T.zonk t) of
              (T.TCon {id = {qual = "", name = "(->)"}, ...}, [a, r]) =>
                if T.isForall r andalso not (null rest) then
                  refuseWith (A.spanOfPat (hd rest), fn () => "a pattern after the type's `forall`, in its result (" ^
                                                              T.showTy (T.zonk r) ^ ") (RankNTypes)")
                else go (extendMono (env, patAgainst (p, a)), rest, r)
            | _ => inferred (env, ps, t)
      and inferred (env, ps, t) =
        let
          val (binds, ts) = tiPats ps
        in
          unify (span, what, T.fnMany (ts, tiExp (extendMono (env, binds)) b), t)
        end
    in
      go (env, ps, t)
    end

  (* a pattern against a parameter's type: its variables' types *)
  and patAgainst (p, a) =
    if T.isForall a then polyPat (p, T.zonk a)
    else if T.hasForall (T.zonk a) then rhoPat (p, T.zonk a)
    else let val (bs, t) = tiPat p in unify (A.spanOfPat p, "a pattern", t, a); bs end

  (* M26: a pattern on a type with `forall` inside it, not at its top: a
     variable has the type as it is *)
  and rhoPat (p as A.P (_, x), a) =
    case x of
      A.PVar n => (left (key n, a); [(key n, a)])
    | A.PParen q => rhoPat (q, a)
    | A.PWild => []
    | A.PAs (n, q) => (left (key n, a); (key n, a) :: rhoPat (q, a))
    | A.PLazy q => rhoPat (q, a)
    | _ => let val (bs, t) = tiPat p in unify (A.spanOfPat p, "a pattern", t, a); bs end

  (* a right-hand side checked against a type *)
  and checkRhs (env, r as A.Rhs ({span, ...}, x), t, what) =
    if not (T.hasForall (T.zonk t)) then unify (span, what, tiRhs (env, r), t)
    else
      case x of
        A.Plain (e, w) => checkExp (case w of SOME ds => tiDecls (env, ds) | NONE => env, e, t, what)
      | A.Guarded (gs, w) =>
          let val env' = case w of SOME ds => tiDecls (env, ds) | NONE => env
          in
            List.app (fn A.Guard (_, qs, e) => scoped (fn () => guardQuals (env', qs, [t], fn env'' => checkExp (env'', e, t, what))))
              gs
          end

  (* M24: a variable or a constructor applied to types (TypeApplications),
     each a type of its specified variables in their order: a signature's
     where its module orders them (HsLintEnv.signatureOf), a method's
     class's then its own, a constructor's and a field's its type's
     parameters. A value of a module of Haskell 98's set, or one with no
     signature, has none: as the checker, where HsLint knows it *)
  and typeApplied (env, span, A.E (_, f), args : A.ty option list) =
    case f of
      A.ETyApp (g, a) => typeApplied (env, span, g, a :: args)
    | A.EParen g => typeApplied (env, span, g, args)
    | A.EVar n => varApplied (env, span, n, args)
    | A.ECon n => conApplied (span, n, args)
    | _ => refuse (span, "a type argument to an expression that is neither a variable nor a constructor (TypeApplications)")

  (* a type argument's type at the kind `k`, its variables those in
     scope *)
  and typeArg (t : A.ty, k : T.kind) =
    let
      fun find n = List.find (fn (m, _) => m = n) (!E.tyScope)
      fun var (A.Name ({span = sp, ...}, {name, ...})) =
        case find name of
          SOME (_, u) => u
        | NONE => refuse (sp, "the type variable `" ^ name ^ "` of a type argument is not in scope (TypeApplications)")
      fun con q =
        case E.tyconKind q of
          SOME k => HsLintKinds.fromKind k
        | NONE => E.notTycon (A.spanOfTy t, q, A.nameText q)
      val kt = HsLintKinds.infer {con = con, var = fn n => HsLintKinds.fromKind (T.kindOf (var n))} t
      val () = HsLintKinds.unify (kt, HsLintKinds.fromKind k)
               handle HsLintKinds.Mismatch =>
                 refuse (A.spanOfTy t, "a type argument of kind " ^ HsLintKinds.show kt ^ " for a variable of kind " ^
                                       T.showKind k ^ " (TypeApplications)")
    in
      E.convert var t
    end

  (* the variables `vs` of an instance, given the arguments `args` *)
  and applyArgs (span, what, vs : T.ty list, args : A.ty option list) =
    if length args > length vs then
      refuse (span, what ^ " has " ^ Int.toString (length vs) ^ " specified type variables and is given " ^
                    Int.toString (length args) ^ " type arguments (TypeApplications)")
    else
      ListPair.app (fn (v, SOME a) => unify (A.spanOfTy a, "a type argument of " ^ what, v, typeArg (a, T.kindOf v))
                     | (_, NONE) => ())
        (vs, args)

  and varApplied (env, span, n as A.Name (_, q), args) =
    let
      val k = T.idKey q
      val what = "`" ^ A.nameText q ^ "`"
      fun known mid = isSome (M.find (!E.languages, mid))
      fun refuseUnspecified why = refuse (span, what ^ " has no specified type variable for a type argument to name: " ^ why ^
                                                " (TypeApplications)")
      fun byScheme (T.Forall (ks, (ps, t))) =
        let
          val vs = List.map T.newTVar ks
          val tsv = Vector.fromList vs
        in
          push (List.map (T.instPred tsv) ps);
          applyArgs (span, what, vs, args);
          T.inst tsv t
        end
      fun module () = #qual q
    in
      case M.find (#vals env, k) of
        SOME sc =>
          if M.member (!signedKeys, k) then byScheme sc
          else refuseUnspecified "its type is inferred, or its module numbers no variable as written"
      | NONE =>
          case M.find (!tops, k) of
            SOME sc =>
              if M.member (!signedKeys, k) then byScheme sc
              else if known (module ()) then
                refuseUnspecified "its type is inferred, or its module numbers no variable as written"
              (* a unit's before, whose part keeps its scheme, its
                 variables numbered as its module numbers them, and not
                 its module's language: as the checker reads it *)
              else byScheme sc
          | NONE =>
              case M.find (!E.methods, k) of
                SOME {scheme, class, ...} =>
                  if known (#qual class) andalso not (E.ordered (#qual class)) then
                    refuseUnspecified "its class's module is of Haskell 98's set"
                  else byScheme scheme
              | NONE =>
                  case M.find (!E.fields, k) of
                    SOME {scheme, tycon, ...} =>
                      if known (#qual tycon) andalso not (E.ordered (#qual tycon)) then
                        refuseUnspecified "its type's module is of Haskell 98's set"
                      else
                        let
                          val (ps, t) = T.freshInst scheme
                          val () = push ps
                          val vs = case T.spine t of
                                     (_, [arg, _]) => #2 (T.spine arg)
                                   | _ => []
                        in
                          applyArgs (span, what, vs, args); t
                        end
                  | NONE => (ignore (lookup (env, n)); instantiate anything)
    end

  and conApplied (span, n as A.Name (_, q), args) =
    let
      val what = "`" ^ A.nameText q ^ "`"
      val known = #qual q = "" orelse isSome (M.find (!E.languages, #qual q))
      val () = if #qual q <> "" andalso known andalso not (E.ordered (#qual q)) then
                 refuse (span, what ^ " has no specified type variable for a type argument to name: its module is of " ^
                               "Haskell 98's set (TypeApplications)")
               else ()
    in
      case conInst n of
        {result = T.TGen ~1, ...} => T.newTVar T.Star
      | {args = tys, result, hidden, ...} =>
          (* M25: an existential constructor's hidden types follow its
             type's parameters, in its `forall`'s order, as GHC's *)
          (applyArgs (span, what, #2 (T.spine result) @ hidden, args); T.fnMany (tys, result))
    end

  (* e { f1 = e1, ... } by its translation (3.15.3): the constructors that
     have every field, each taken apart and made again *)
  and recUpd (env, span, e, fes) =
    let
      val infos = List.map (fn (f, _) =>
                              case M.find (!E.fields, key f) of
                                SOME r => r
                              | NONE => refuse (spanOfName f, "`" ^ #name (nameOf f) ^ "` is not a field"))
                    fes
      val tycon = #tycon (hd infos)
      val () = List.app (fn {tycon = t, ...} => if T.idEq (t, tycon) then ()
                                                else refuse (span, "the fields of an update are of one type (exp.field.upd.onetype)"))
                 infos
      val () = ignore (List.foldl (fn ((f, _), seen) =>
                                     if List.exists (fn g => T.idEq (g, nameOf f)) seen then
                                       refuse (spanOfName f, "a field twice in an update (exp.field.upd.twice)")
                                     else nameOf f :: seen)
                         [] fes)
      val consAll =
        List.filter (fn k => List.all (fn {cons, ...} => List.exists (fn (k', _) => T.idEq (k, k')) cons) infos)
          (List.map #1 (#cons (hd infos)))
      val () = if null consAll then refuse (span, "no constructor has every field of the update (exp.field.upd.onecon)") else ()
      val kind = getOpt (E.tyconKind tycon, T.Star)
      val ks = E.argKinds kind
      val va = Vector.fromList (List.map T.newTVar ks)
      val vb = Vector.fromList (List.map T.newTVar ks)
      fun tyOf vs = Vector.foldl (fn (v, f) => T.TAp (f, v)) (T.TCon {id = tycon, kind = kind}) vs
      (* M26: a polymorphic field's new value checked against its polytype,
         once; its type the same in every constructor that has it *)
      val first = valOf (M.find (!E.cons, T.idKey (hd consAll)))
      fun argOf f = Option.map #2 (List.find (fn (SOME g, _) => T.idEq (f, g) | _ => false)
                                     (ListPair.zip (#fields first, #args first)))
      val vals = List.map (fn (f, x) =>
                             case argOf (nameOf f) of
                               SOME arg =>
                                 if T.hasForall arg then (checkExp (env, x, T.inst vb arg, "a field's new value");
                                                          (nameOf f, NONE, A.spanOfExp x))
                                 else (nameOf f, SOME (tiExp env x), A.spanOfExp x)
                             | NONE => (nameOf f, SOME (tiExp env x), A.spanOfExp x)) fes
      fun one k =
        let
          val c = valOf (M.find (!E.cons, T.idKey k))
          fun ctx vs = List.map (T.instPred vs) (#context c)
        in
          push (ctx va @ ctx vb);
          ListPair.app (fn (fo, arg) =>
                          case fo of
                            SOME f =>
                              (case List.find (fn (g, _, _) => T.idEq (f, g)) vals of
                                 SOME (_, SOME t, sp) => unify (sp, "a field's new value", t, T.inst vb arg)
                               | SOME (_, NONE, _) => ()
                               | NONE => T.unify (T.inst va arg, T.inst vb arg))
                          | NONE => T.unify (T.inst va arg, T.inst vb arg))
            (#fields c, #args c)
        end
    in
      List.app one consAll;
      unify (A.spanOfExp e, "the record updated", tiExp env e, tyOf va);
      tyOf vb
    end

  and tiRhs (env, A.Rhs (_, x)) =
    case x of
      A.Plain (e, w) => tiExp (case w of SOME ds => tiDecls (env, ds) | NONE => env) e
    | A.Guarded (gs, w) =>
        let
          val env' = case w of SOME ds => tiDecls (env, ds) | NONE => env
          val r = T.newTVar T.Star
        in
          (* a pattern's signature's names in scope over its guard alone (M24) *)
          List.app (fn A.Guard (_, qs, e) =>
                      scoped (fn () =>
                                guardQuals (env', qs, [r],
                                            fn env'' => unify (A.spanOfExp e, "the bodies of a guarded right-hand side",
                                                               tiExp env'' e, r))))
            gs;
          r
        end

  (* a guard's qualifiers, each extending the environment of those after
     it (2010's 3.13): a boolean of Bool, `p <- g` with `p` at `g`'s type
     (one type, not a generator's list), a `let`, as a comprehension's
     qualifiers; `k` checks what follows them in the environment they
     make, and a pattern guard's hidden types (M25) are in scope over it,
     not to escape to the types `outs` *)
  and guardQuals (env, [], _, k) = k env
    | guardQuals (env, A.S (_, q) :: rest, outs, k) =
        case q of
          A.SExp g => (unify (A.spanOfExp g, "a guard", tiExp env g, tBool ()); guardQuals (env, rest, outs, k))
        | A.SBind (p, g) =>
            let
              val tg = tiExp env g
            in
              exScope (env, A.spanOfPat p, fn () =>
                let
                  val (binds, tp) = tiPat p
                  val () = unify (A.spanOfExp g, "a pattern guard (exp.guard.pattern.type)", tg, tp)
                in
                  (guardQuals (extendMono (env, binds), rest, outs, k), outs)
                end)
            end
        | A.SLet ds => guardQuals (tiDecls (env, ds), rest, outs, k)

  (* the clauses of a function, at the type `t` (tiAlts) *)
  and tiClauses (env, clauses, t, span) =
    if T.hasForall (T.zonk t) then
      (* M26: against a type with a `forall` inside, each clause's patterns
         against its parameters' types and its right-hand side against the
         result; a `forall` in a result that a pattern comes before made
         rigid first, once for every clause (rule gen; GHC's
         matchExpectedFunTys skolemises before the patterns are checked) *)
      let
        val n = case clauses of (ps, _) :: _ => length ps | [] => 0
        fun deepen (t, i, acc, k) =
          if T.isForall (T.zonk t) then genAt (env, span, T.zonk t, fn rho => deepen (rho, i, acc, k))
          else if i >= n then k (List.rev acc, t)
          else
            case T.spine (T.zonk t) of
              (T.TCon {id = {qual = "", name = "(->)"}, ...}, [a, r]) => deepen (r, i + 1, a :: acc, k)
            | _ => k (List.rev acc, t)
        (* each clause's hidden types (M25) in scope over it alone, as
           below *)
        fun clause (args, res) (ps, rhs) =
          scoped (fn () =>
            exScope (env, span, fn () =>
              let
                fun go (env, p :: rest, a :: args') = go (extendMono (env, patAgainst (p, a)), rest, args')
                  | go (env, [], _) = checkRhs (env, rhs, res, "a clause")
                  | go (env, ps, []) =
                      let
                        val (binds, ts) = tiPats ps
                        val r = tiRhs (extendMono (env, binds), rhs)
                      in
                        unify (span, "a clause", T.fnMany (ts, r), res)
                      end
              in
                (withViews (env, fn () => go (env, ps, args)), [t])
              end))
      in
        deepen (t, 0, [], fn (args, res) => List.app (clause (args, res)) clauses)
      end
    else
    List.app (fn (ps, rhs) =>
                scoped (fn () =>
                  exScope (env, span, fn () =>
                    let
                      val (binds, ts) = tiPatsIn (env, ps)
                      val r = tiRhs (extendMono (env, binds), rhs)
                    in
                      (unify (span, "a clause", T.fnMany (ts, r), t), [t])
                    end)))
      clauses

  (* ---- binding groups (11.6) ---- *)

  (* `checkExpl (env, sc, restricted, span, what, body, scope)`: tiExpl,
     where `body t` infers the binding at the type `t`; the deferred
     predicates. The signature's variables are rigid while its binding is
     inferred (M24), and `scope`, where given, names them, by number, over
     it (ScopedTypeVariables; "" for one it does not name) *)
  and checkExpl (env, sc as T.Forall (ks, (qs0, t0)), restricted, span, what, body, scope : string list option) =
    let
      val () =
        if restricted andalso not (null qs0) then
          refuse (span, what ^ " has a signature with a context in a restricted group: Rule 1 lets no constrained type " ^
                        "variable of the group be generalized (mr.rule1.constrained, mr.ex.nonsimple.sig)")
        else ()
      (* T.freshInst, its variables kept *)
      val gens = List.map T.newTVar ks
      val genv = Vector.fromList gens
      val qs = List.map (T.instPred genv) qs0
      val t = T.inst genv t0
      (* the signature's own variables, which stand for themselves *)
      val own = T.tvsList (t :: List.concat (List.map (fn T.IsIn (_, us) => us) qs))
      val genVars = List.mapPartial (fn T.TVar v => SOME v | _ => NONE) gens
      val savedRigids = !T.rigids
      val savedScope = !E.tyScope
      val savedMono = !scopedMono
      fun putBack () = (T.rigids := savedRigids; E.tyScope := savedScope; scopedMono := savedMono)
      val () = T.rigids := List.map T.tvId genVars @ savedRigids
      val () =
        case scope of
          SOME names =>
            (E.tyScope := List.mapPartial (fn (n, g) => if n = "" then NONE else SOME (n, g)) (ListPair.zip (names, gens)) @
                          !E.tyScope;
             scopedMono := gens @ !scopedMono)
        | NONE => ()
      val savedOuter = !outerGivens
      val () = outerGivens := qs @ savedOuter
      val ((), ps) = collecting (fn () => body t) handle e => (putBack (); outerGivens := savedOuter; raise e)
      val () = (putBack (); outerGivens := savedOuter)
      val qs' = List.map T.zonkPred qs
      val t' = T.zonk t
      val fs = fixedVars env
      (* M23: and the context's variables the type's determine (Jones 2000,
         6.3) *)
      val gs = if !C.dependent then minus (C.closeFd (T.tvs t', qs'), fs) else minus (T.tvs t', fs)
      (* the signature's scheme again, over its variables that the
         environment does not fix, in its order *)
      val sc' = T.quantifyInOrder (List.filter (fn v => not (member (v, fs))) genVars, (qs', t'))
      (* M22: its context given, where a predicate a given could be is not
         solved by an instance (HsLintClasses.givens) *)
      val saved = (!C.givens, !C.rigid)
      fun restore () = (C.givens := #1 saved; C.rigid := #2 saved)
      val () = (C.givens := qs'; C.rigid := (fn v => List.exists (fn w => T.tvEq (v, w)) own))
      (* M23: improved first, by the context too, and what the context
         then gives, before or after reduction, not wanted *)
      val (ps', (ds, rs, defs)) =
        (let
           val () = if C.improving () then C.improve (List.map T.zonkPred ps) else ()
           val ps' = List.filter (not o C.entail qs') (List.map T.zonkPred ps)
           val (ds, rs, defs) = split (span, fs, gs, ps')
         in
           (ps', (ds, if !C.dependent then List.filter (not o C.entail qs') (List.map T.zonkPred rs) else rs, defs))
         end
         handle C.Improve x => (restore (); refuseWith (span, fn () => improving x))
              | e => (restore (); raise e))
      val () = restore ()
    in
      if not (T.schemeEq (sc, sc')) then
        refuseWith (span, fn () => what ^ ": the signature " ^ T.showScheme sc ^ " is more general than the type inferred, " ^
                                   T.showScheme sc' ^ " (dec.sig.toogeneral)")
      else if not (null rs) then
        refuseWith (span, fn () => what ^ ": the signature's context is too weak, the binding needs " ^
                                   String.concatWith ", " (List.map T.showPred rs) ^ " (dec.sig.toogeneral.ctx)")
      else (bindDefaults (span, defs); ds)
    end

  (* split, its predicates' failures worded (11.5) *)
  and split (span, fs, gs, ps) =
    (C.stringsNumeric := stringsIn (!current); C.split (E.defaultsOf (!current), fs, gs, ps))
    handle C.NoInstance p => refuseWith (span, fn () => "no instance " ^ T.showPred p ^ " (dec.ctx.noinstance)")
         | C.Improve x => refuseWith (span, fn () => improving x)
         | C.Overlap (p, hs) => refuseWith (span, fn () => overlapping (p, hs))
         | C.Deep p => refuseWith (span, fn () => deep p)
         | C.Ambiguous (v, qs) =>
             refuseWith (span, fn () => "an ambiguous type variable, constrained by " ^
                                        String.concatWith ", " (List.map T.showPred qs) ^
                                        ", which no default resolves (def.ambig, def.cond, def.pick.none)")

  and bindDefaults (span, defs) =
    List.app (fn (v, qs, t) =>
                (chosen := !chosen @ [{module = !current, span = span, preds = List.map (generic v) qs, choice = t,
                                       ruleTwo = false}];
                 T.unify (T.TVar v, t)))
      defs

  (* a defaulted predicate with its variable as the generic `a` *)
  and generic v (T.IsIn (c, ts)) = T.IsIn (c, List.map (E.abstract [v]) ts)

  (* `tiGroup (env, group, sigs, generalise)`: a declaration group, its
     explicit bindings checked after its implicit ones are inferred as one
     list, those generalised where `generalise` (M27); its deferred
     predicates and the schemes of what it binds *)
  and tiGroup (env : env, group : bind list, sigs, generalise) : T.pred list * (T.id * T.scheme * bool) list * bool =
    let
      fun sigOf id = Option.map #1 (M.find (sigs, T.idKey id))
      fun scopeOf id = case M.find (sigs, T.idKey id) of SOME (_, _, sc) => sc | NONE => NONE
      fun signed id = isSome (sigOf id)
      val span = bindSpan (hd group)
      (* M27: by the binding's module's MonomorphismRestriction *)
      fun restricting b = HsLanguage.has (E.languageOf (moduleOfBind b), HsLanguage.MonomorphismRestriction)
      val restricted =
        List.exists (fn b as Pat {simple = false, ...} => restricting b
                      | b as Pat {simple = true, vars, ...} => List.exists (not o signed) vars andalso restricting b
                      | Fun _ => false)
          group
      fun explicit (Fun {id, ...}) = signed id
        | explicit (Pat {simple, vars, ...}) = simple andalso List.all signed vars
      val expls = List.filter explicit group
      val impls = List.filter (not o explicit) group
      val declared =
        List.concat (List.map (fn b => List.mapPartial (fn id => Option.map (fn sc => (id, sc)) (sigOf id)) (bound b)) group)
      (* R21(b): the signatures of one group have one context, up to
         renaming *)
      val () =
        case declared of
          (_, first) :: rest =>
            List.app (fn (id, sc) =>
                        if contextsAgree (first, sc) then ()
                        else refuse (span, "the signatures of one declaration group have contexts identical up to " ^
                                           "renaming, and `" ^ plain id ^ "`'s differs (dec.gen.sig.identical, R21)"))
              rest
        | [] => ()
      val env' = extend (env, List.map (fn (id, sc) => (T.idKey id, sc)) declared)
      (* M24: a type argument may name a signed variable's in a module that
         orders them *)
      val () = if E.ordered (!current) then
                 List.app (fn (id, _) => signedKeys := M.insert (!signedKeys, T.idKey id, ())) declared
               else ()
      val (ds1, inferred) = if null impls then ([], []) else tiImpls (env', impls, restricted, span, sigOf, generalise)
      val env'' = extend (env', List.mapPartial (fn (id, sc) => if signed id then NONE else SOME (T.idKey id, sc)) inferred)
      val ds2 =
        List.concat
          (List.map
             (fn b =>
                case b of
                  Fun {id, clauses, span} =>
                    checkExpl (env'', valOf (sigOf id), restricted, span, "`" ^ plain id ^ "`",
                               fn t => tiClauses (env'', clauses, t, span), scopeOf id)
                | Pat {vars = [id], rhs, span, ...} =>
                    checkExpl (env'', valOf (sigOf id), restricted, span, "`" ^ plain id ^ "`",
                               fn t => if T.hasForall (T.zonk t) then checkRhs (env'', rhs, t, "`" ^ plain id ^ "`")
                                       else unify (span, "`" ^ plain id ^ "`", tiRhs (env'', rhs), t),
                               scopeOf id)
                | Pat _ => [])
             expls)
      (* a signed variable of a pattern binding that is not simple: its
         signature against what the pattern gave it, the variables that
         the group left free in it, a restricted group's constrained ones
         among them, fixed (4.5.5, R19) *)
      val ds3 =
        List.concat
          (List.mapPartial
             (fn (id, sc) =>
                case List.find (fn (id', _) => T.idEq (id, id')) inferred of
                  SOME (_, inf) =>
                    SOME (checkExpl (extend (env'', [(T.idKey id, inf)]), sc, restricted, span, "`" ^ plain id ^ "`",
                                     fn t => unify (span, "`" ^ plain id ^ "`'s signature", instantiate inf, t), NONE))
                | NONE => NONE)
             declared)
      val schemes =
        List.map (fn (id, sc) => (id, sc, true)) declared
        @ List.mapPartial (fn (id, sc) => if signed id then NONE else SOME (id, sc, false)) inferred
    in
      (ds1 @ ds2 @ ds3, schemes, restricted)
    end

  (* tiImpls, in the conformant form: a restricted group's constrained
     variables that its types mention are neither generalized nor
     defaulted here, but deferred (R20); where not `generalise`, nothing
     is generalized, defaulted or split, every predicate deferred (M27,
     GHC's NoGen); in a group not restricted, a signature without a context
     is its variable's type, as the checker's implicitGroup has it (M27,
     under NoMonomorphismRestriction), a restricted group's being held to
     theirs after (tiGroup) *)
  and tiImpls (env : env, bs : bind list, restricted, span, sigOf, generalise) =
    let
      fun signed id = isSome (sigOf id)
      fun assume b =
        case b of
          Fun {id, ...} => let val t = T.newHole T.Star in ([(id, t)], NONE) end
        | Pat {pat, ...} =>
            let val (binds, t) = tiPatIn (env, pat)
            in (List.map (fn (k, t) => (valOf (List.find (fn id => T.idKey id = k) (bound b)), t)) binds, SOME t) end
      val ((assumed, ()), ps) =
        collecting (fn () => scoped (fn () =>
          let
            val assumed = List.map assume bs
            val all = List.concat (List.map #1 assumed)
            val env' = extendMono (env, List.mapPartial (fn (id, t) => if signed id then NONE else SOME (T.idKey id, t)) all)
            val () =
              ListPair.app
                (fn (Fun {id, clauses, span}, ([(_, t)], _)) => tiClauses (env', clauses, t, span)
                  | (Pat {rhs, span, ...}, (vars, SOME t)) =>
                      (unify (span, "a pattern binding", tiRhs (env', rhs), t);
                       if restricted then ()
                       else List.app (fn (id, v) =>
                                        case sigOf id of
                                          SOME (sc as T.Forall (_, ([], _))) =>
                                            unify (span, "`" ^ plain id ^ "`'s signature", v, instantiate sc)
                                        | _ => ())
                              vars)
                  | _ => ())
                (bs, assumed)
          in
            (all, ())
          end))
      val ps' = List.map T.zonkPred ps
      val ts' = List.map (fn (_, t) => T.zonk t) assumed
    in
      if not generalise then (ps', List.map (fn ((id, _), t) => (id, T.quantify ([], ([], t)))) (ListPair.zip (assumed, ts')))
      else
    let
      val fs = fixedVars env
      val vss = List.map T.tvs ts'
      val gs = minus (union vss, fs)
      val (ds, rs, defs) = split (span, fs, if restricted then union vss else intersect vss, ps')
      val () = bindDefaults (span, defs)
      (* M23: generalised over the retained predicates' variables the types'
         determine too, and not over those the environment's determine
         (Jones 2000, 6.4) *)
      val gs = if !C.dependent then minus (C.closeFd (C.current gs, rs), C.closeFd (C.current fs, ps')) else gs
    in
      if restricted then
        let val gs' = minus (gs, T.predTvs rs)
        in (ds @ rs, List.map (fn ((id, _), t) => (id, T.quantify (gs', ([], t)))) (ListPair.zip (assumed, ts'))) end
      else (ds, List.map (fn ((id, _), t) => (id, T.quantify (gs, (rs, t)))) (ListPair.zip (assumed, ts')))
    end
    end

  (* two contexts that are one up to a renaming of their variables *)
  and contextsAgree (T.Forall (_, (ps, _)), T.Forall (_, (qs, _))) =
    let
      fun matchTy (m, a, b) =
        case (a, b) of
          (T.TGen i, T.TGen j) =>
            (case (List.find (fn (x, _) => x = i) m, List.find (fn (_, y) => y = j) m) of
               (SOME (_, y), _) => if y = j then SOME m else NONE
             | (NONE, SOME _) => NONE
             | (NONE, NONE) => SOME ((i, j) :: m))
        | (T.TAp (f, x), T.TAp (g, y)) => (case matchTy (m, f, g) of SOME m' => matchTy (m', x, y) | NONE => NONE)
        | (T.TCon c, T.TCon d) => if T.idEq (#id c, #id d) then SOME m else NONE
        | _ => NONE
      fun matchTys (m, [], []) = SOME m
        | matchTys (m, t :: ts, u :: us) = (case matchTy (m, t, u) of SOME m' => matchTys (m', ts, us) | NONE => NONE)
        | matchTys _ = NONE
      fun search ([], [], _) = true
        | search (T.IsIn (c, ts) :: rest, qs, m) =
            let
              fun try ([], _) = false
                | try ((q as T.IsIn (d, us)) :: more, prior) =
                    (T.idEq (c, d) andalso
                     (case matchTys (m, ts, us) of
                        SOME m' => search (rest, List.rev prior @ more, m')
                      | NONE => false))
                    orelse try (more, q :: prior)
            in
              try (qs, [])
            end
        | search _ = false
    in
      length ps = length qs andalso search (ps, qs, [])
    end

  (* a `let`'s or a `where`'s declarations: each group in order, its
     deferred predicates passed out (tiSeq tiBindGroup) *)
  and tiDecls (env : env, decls : A.decl list) : env =
    let
      val sigs = sigsOf (!current, decls)
      (* M27: under MonoLocalBinds, a group generalised only where closed *)
      val monoLocal = monoLocalIn (!current)
      fun go (env, []) = env
        | go (env, group :: rest) =
            let
              val closed = not monoLocal orelse closedGroup group
              val (ds, schemes, _) = tiGroup (env, group, sigs, closed)
              val () = if monoLocal then typeClosed (schemes, closed) else ()
            in push ds; go (extend (env, List.map (fn (id, sc, _) => (T.idKey id, sc)) schemes), rest) end
      (* under RelaxedPolyRec, by the module inferred, every signature in
         scope from the start, as Typing Haskell in Haskell's tiBindGroup
         has its explicitly typed bindings' *)
      val relaxed = HsLanguage.has (E.languageOf (!current), HsLanguage.RelaxedPolyRec)
      val env0 = if relaxed then extend (env, M.foldli (fn (k, (sc, _, _), acc) => (k, sc) :: acc) [] sigs) else env
    in
      go (env0, groupsOf (bindsOf decls, fn _ => relaxed, fn k => M.member (sigs, k)))
    end

  val () = viewExp := (fn (env, e) => tiExp env e)

  (* ---- the top level of a group of modules (11.6.4) ---- *)

  (* the scheme a method of `cls` has in an instance of types `heads`
     (one in Haskell 98) over generic variables with the context
     `context` *)
  fun methodInInstance ({scheme, ...} : E.method, heads, context, arity, kinds, self) =
    let
      val ws = Vector.fromList (List.map T.newTVar kinds)
      val (ps, t) = T.freshInst scheme
      val () = case ps of
                 T.IsIn (_, ts) :: _ => ListPair.appEq (fn (a, h) => T.unify (a, T.inst ws h)) (ts, heads)
               | [] => ()
      (* M22: where instances are found by matching, the instance's own
         head is given in its methods (GHC's Note [Subtle interaction of
         recursion and overlap]) *)
      val mine = case (self, ps) of (true, p :: _) => [p] | _ => []
      val qual = (List.map (T.instPred ws) context @ mine @ List.drop (ps, 1), t)
      val vs = T.tvsList (t :: List.concat (List.map (fn T.IsIn (_, us) => us) (#1 qual)))
    in
      T.quantify (vs, qual)
    end

  (* ---- a foreign import (the Report's 8.4.2; the haskell2010 roadmap's D32, G33) ---- *)

  (* HsLint's own reading of 8.4.2's rule on the import of `var` at the
     type `t` in the module `mid`, whose entity is `entity`, and its
     variable bound at that type, as a signature binds it: an argument a
     basic foreign type or a newtype of a marshallable type, unfolded by
     this environment's newtypes; a result also `()`, and `IO` of either; a
     `dynamic` import of the type `FunPtr ft -> ft` and a `wrapper` of `ft
     -> IO (FunPtr ft)`, `ft` a foreign function's type (8.5.1), an `&`
     import's type a pointer. The basic types are
     HsForeign's. That a newtype's constructor is in scope is the
     checker's, which has the renamer's scopes. *)
  fun foreignImport (mid : string, span : HsSource.span, entity : HsForeign.entity, var : A.name, t : A.ty) =
    let
      val sc = E.sigScheme {context = NONE, ty = t, span = span}
      val T.Forall (_, (_, ty)) = sc
      fun basicOf (id as {qual, name} : T.id) =
        if List.exists (fn n => T.idEq (id, E.preludeId n)) HsForeign.prelude then HsForeign.preludeBasic name
        else if CharVector.exists (fn c => c = #":") qual then HsForeign.libraryBasic (HsModules.moduleName qual, name)
        else NONE
      fun newtypeField (id, args) =
        case M.find (!E.tydefs, T.idKey id) of
          SOME (E.Data {newtype = true, cons = [c], ...}) =>
            (case M.find (!E.cons, T.idKey c) of
               SOME {args = [field], ...} => SOME (T.inst (Vector.fromList args) field)
             | _ => NONE)
        | _ => NONE
      fun isUnit t = case T.spine (T.prune t) of (T.TCon {id, ...}, []) => T.idEq (id, T.builtin "()") | _ => false
      fun ioArg t =
        case T.spine (T.prune t) of
          (T.TCon {id, ...}, [a]) => if T.idEq (id, E.preludeId "IO") then SOME a else NONE
        | _ => NONE
      (* the basic type `t` is passed as: `()` where `unit`, `IO` where `io` *)
      fun view (t, unit, io) =
        if unit andalso isUnit t then SOME NONE
        else
          case (io, ioArg t) of
            (true, SOME a) => view (a, true, false)
          | _ =>
              case T.spine (T.prune t) of
                (T.TCon {id, ...}, args) =>
                  (case basicOf id of
                     SOME b => SOME (SOME b)
                   | NONE => case newtypeField (id, args) of SOME f => view (f, false, io) | NONE => NONE)
              | _ => NONE
      fun arrows t =
        case T.spine (T.prune t) of
          (T.TCon {id = {qual = "", name = "(->)"}, ...}, [a, b]) => let val (xs, r) = arrows b in (a :: xs, r) end
        | _ => ([], t)
      fun no (what, t, kind) =
        refuseWith (span, fn () => "a foreign declaration's " ^ what ^ " of the type " ^ T.showTy t ^
                                   ", which is no marshallable foreign " ^ kind ^ " (ffi.marshal)")
      fun argument t = case view (t, false, false) of SOME (SOME _) => () | _ => no ("argument", t, "type")
      fun result t = case view (t, true, true) of SOME _ => () | NONE => no ("result", t, "result type")
      fun function t = let val (args, r) = arrows t in List.app argument args; result r end
      (* the name of the basic type `t` is passed as, its newtypes unfolded *)
      fun basicName t =
        case T.spine (T.prune t) of
          (T.TCon {id, ...}, args) =>
            (case basicOf id of
               SOME _ => SOME (#name id)
             | NONE => case newtypeField (id, args) of SOME f => basicName f | NONE => NONE)
        | _ => NONE
      fun pointer (what, t) =
        let
          fun no () = refuseWith (span, fn () => "a foreign declaration's " ^ what ^ " of the type " ^ T.showTy t ^
                                                 ", where 8.5.1 has `Ptr a` or `FunPtr a` (ffi.marshal)")
        in
          case (view (t, false, false), basicName t) of
            (SOME (SOME HsForeign.Pointer), SOME n) => if n = "StablePtr" then no () else ()
          | _ => no ()
        end
      fun shape what = refuseWith (span, fn () => "a " ^ what ^ " of the type " ^ T.showTy ty ^ " (ffi.marshal)")
      fun funPtrArg t =
        case T.spine (T.prune t) of
          (T.TCon {id, ...}, [a]) => if basicOf id = SOME HsForeign.Pointer andalso #name id = "FunPtr" then SOME a else NONE
        | _ => NONE
      fun sameTy (a, b) =
        case (T.prune a, T.prune b) of
          (T.TCon {id = x, ...}, T.TCon {id = y, ...}) => T.idEq (x, y)
        | (T.TAp (f, x), T.TAp (g, y)) => sameTy (f, g) andalso sameTy (x, y)
        | (T.TGen i, T.TGen j) => i = j
        | _ => false
      fun pointsTo (t, ft) = case funPtrArg t of SOME a => sameTy (a, ft) | NONE => false
      fun isArrow id = T.idEq (id, {qual = "", name = "(->)"})
      val () =
        case (entity, T.spine (T.prune ty)) of
          (HsForeign.Static {address = true, ...}, _) => pointer ("address (`&`)", ty)
        | (HsForeign.Static _, _) => function ty
        | (HsForeign.Dynamic, (T.TCon {id, ...}, [fp, ft])) =>
            if isArrow id andalso pointsTo (fp, ft) then function ft
            else shape "dynamic import, where 8.5.1 has `FunPtr ft -> ft`,"
        | (HsForeign.Dynamic, _) => shape "dynamic import, where 8.5.1 has `FunPtr ft -> ft`,"
        | (HsForeign.Wrapper, (T.TCon {id, ...}, [ft, r])) =>
            if isArrow id andalso (case ioArg r of SOME p => pointsTo (p, ft) | NONE => false) then function ft
            else shape "wrapper, where 8.5.1 has `ft -> IO (FunPtr ft)`,"
        | (HsForeign.Wrapper, _) => shape "wrapper, where 8.5.1 has `ft -> IO (FunPtr ft)`,"
    in
      tops := M.insert (!tops, key var, sc);
      bindings := !bindings @ [{module = mid, id = nameOf var, scheme = sc, signed = true, restricted = false, span = span}]
    end

  (* `modules {group, main, derived}`: a strongly connected
     group of modules (tiProgram): the declaration groups of its top level
     in their order, then its classes' default methods and its instances'
     methods, explicitly typed bindings both, a derived instance's made as
     the tree a user would write (`derived`: its module, its identity
     `CLS@TYCON` and its methods; D54) as any instance's, at the head and
     the least context this inference derived, the type of `main`, and
     Rule 2, each module's or, where its modules have CycleDefaultScc, the
     group's (D30's --cycle-default=scc) *)
  fun modules {group : E.module list, main : string option, derived : (string * string * A.decl list) list} =
    let
      val cycleDefault = List.all (fn {language, ...} : E.module => HsLanguage.has (language, HsLanguage.CycleDefaultScc)) group
      (* 5.4: an instance in scope where the inference is, by the imports
         of the module it infers (R26) *)
      val () = C.inScope := (fn i => !current = "" orelse E.reaches (!current, E.moduleOfInst i))
      val anyMonoLocal = List.exists (fn {language, ...} : E.module => HsLanguage.has (language, HsLanguage.MonoLocalBinds)) group
      (* M22: where a wanted predicate no instance holds yet is kept, by
         the module inferred, as the checker's `deferring` *)
      fun deferringIn mid =
        List.exists (fn f => HsLanguage.has (E.languageOf mid, f))
          [HsLanguage.FlexibleContexts, HsLanguage.FlexibleInstances, HsLanguage.MultiParamTypeClasses]
      val () = C.deferring := (fn () => !current <> "" andalso deferringIn (!current))
      (* M23: whether a class has functional dependencies, which
         improvement waits for; M22c: whether the program has the
         library's IsString, whose rule at a list improvement applies *)
      val () = C.noteDependent ()
      val () = C.stringRule := (case C.findClass (isStringId ()) of SOME _ => SOME (isStringId (), tChar ()) | NONE => NONE)
      val mods = Vector.fromList group
      (* the bindings of the top level, each with its module *)
      val tagged =
        List.concat (List.map (fn {id, ast = A.Module (_, {decls, ...}), library, ...} : E.module =>
                                 List.map (fn b => (b, id, library)) (bindsOf decls)) group)
      val sigs =
        List.foldl (fn ({id, ast = A.Module (_, {decls, ...}), ...} : E.module, m) =>
                      M.foldli (fn (k, v, m) => M.insert (m, k, v)) m (sigsOf (id, decls)))
          M.empty group
      val byFile =
        List.foldl (fn ({id, ast = A.Module ({span, ...}, _), library, ...} : E.module, m) => M.insert (m, #file span, (id, library)))
          M.empty group
      (* a binding's module: its binders' (a name of the top level is its
         entity, qualified by its module), or its file's *)
      fun whose b =
        case bound b of
          {qual, ...} :: _ => (qual, Vector.exists (fn {id, library, ...} => id = qual andalso library) mods)
        | [] => getOpt (M.find (byFile, #file (bindSpan b)), ("", false))
      val deferred : (T.pred * string * HsSource.span) list ref = ref []
      fun group' bs =
        let
          val (mid, lib) = whose (hd bs)
          val () = (current := mid; inLibrary := lib; T.ruleTwo := (if cycleDefault then "" else mid))
          (* M27: a group of the top level is generalised; its binders'
             closedness kept where a module of the cycle has MonoLocalBinds *)
          val closed = not anyMonoLocal orelse closedGroup bs
          val (ds, schemes, restricted) = tiGroup (empty, bs, sigs, true)
          val () = if anyMonoLocal then typeClosed (schemes, closed) else ()
          val () = deferred := !deferred @ List.map (fn p => (p, mid, bindSpan (hd bs))) ds
          val () = List.app (fn (id, sc, signed) =>
                               (tops := M.insert (!tops, T.idKey id, sc);
                                List.app (fn v => let val T.TV {owner, ...} = v in if !owner = "" then owner := mid else () end)
                                  (T.schemeTvs sc);
                                topMono := List.map T.TVar (T.schemeTvs sc) @ !topMono))
                     schemes
        in
          bindings := !bindings @ List.map (fn (id, sc, signed) => {module = #qual id, id = id, scheme = sc, signed = signed,
                                                                    restricted = restricted, span = bindSpan (hd bs)})
                                    schemes
        end
      (* each foreign import's variable at its own type (8.4), before the
         groups that use it *)
      val () =
        List.app (fn {id, ast = A.Module (_, {decls, ...}), library, ...} : E.module =>
                    List.app (fn A.D ({span, ...}, A.DForeign {export = false, callconv, entity, var, ty, ...}) =>
                                   (case HsForeign.ofDecl {export = false, callconv = callconv, entity = entity, var = var} of
                                      HsForeign.Import (_, e) => (current := id; inLibrary := library; foreignImport (id, span, e, var, ty))
                                    | HsForeign.Refused m => refuseWith (span, fn () => m ^ " (ffi.decl)"))
                               | _ => ())
                      decls)
          group
      (* under RelaxedPolyRec, where any module of the group has it, every
         signed binding's signature in scope from the start, as Typing
         Haskell in Haskell's tiBindGroup has its explicitly typed
         bindings': a relaxed module's binding may use a signed binding of
         a module that is not relaxed, which its own group types after it
         (the haskell2010 roadmap's E13: a cycle of a relaxed module and a
         98 one) *)
      val anyRelaxed = List.exists (fn {language, ...} : E.module => HsLanguage.has (language, HsLanguage.RelaxedPolyRec)) group
      val () =
        if not anyRelaxed then ()
        else
          List.app (fn (b, _, _) =>
                      List.app (fn id => case M.find (sigs, T.idKey id) of
                                           SOME (sc, _, _) => tops := M.insert (!tops, T.idKey id, sc)
                                         | NONE => ())
                        (bound b))
            tagged
      val () = List.app group' (groupsOf (List.map #1 tagged,
                                          fn b => HsLanguage.has (E.languageOf (#1 (whose b)), HsLanguage.RelaxedPolyRec),
                                          fn k => M.member (sigs, k)))
      fun libraryOf mid = Vector.exists (fn {id, library, ...} => id = mid andalso library) mods
      fun inGroup mid = Vector.exists (fn {id, ...} => id = mid) mods
      (* class defaults and instance methods: explicitly typed bindings *)
      fun method (mid, b, sc, scope) =
        let
          val () = (current := mid; inLibrary := libraryOf mid; T.ruleTwo := (if cycleDefault then "" else mid))
          val ds =
            case b of
              Fun {id, clauses, span} =>
                checkExpl (empty, sc, false, span, "the method `" ^ plain id ^ "`", fn t => tiClauses (empty, clauses, t, span),
                           scope)
            | Pat {vars = [id], rhs, span, ...} =>
                checkExpl (empty, sc, false, span, "the method `" ^ plain id ^ "`",
                           fn t => unify (span, "the method `" ^ plain id ^ "`", tiRhs (empty, rhs), t), scope)
            | Pat {span, ...} => refuse (span, "a pattern binding in a class or an instance declaration")
        in
          deferred := !deferred @ List.map (fn p => (p, mid, bindSpan b)) ds
        end
      val () =
        List.app (fn {class, decls, module} =>
                    if inGroup module then
                      (* a default at its own signature where it has one
                         (DefaultSignatures); M24: under ScopedTypeVariables,
                         its class's variables over it, and the method's
                         `forall`'s over a default of no signature of its
                         own *)
                      List.app (fn b =>
                                  let
                                    val k = T.idKey (hd (bound b))
                                    val stv = E.feature (module, HsLanguage.ScopedTypeVariables)
                                  in
                                    case (M.find (!E.methods, k ^ " default"), M.find (!E.methods, k)) of
                                      (SOME {scheme, ...}, _) =>
                                        method (module, b, scheme, if stv then M.find (!E.methodScopes, k ^ " default") else NONE)
                                    | (NONE, SOME {scheme, ...}) =>
                                        method (module, b, scheme, if stv then M.find (!E.methodScopes, k) else NONE)
                                    | (NONE, NONE) => refuse (bindSpan b, "`" ^ plain (hd (bound b)) ^ "` is not a method of `" ^
                                                                          plain class ^ "`")
                                  end)
                        (bindsOf decls)
                    else ())
          (!E.classDecls)
      (* M24: an instance's method at its class's type for the instance, its
         variables numbered the instance's first, in order, then the
         method's own, as its class has them; and the names over it: the
         instance's under ScopedTypeVariables, and its own where its
         signature in the instance (InstanceSigs), which is its type there
         up to its variables' names, has a `forall` *)
      fun orderedMethod (module, {scheme = T.Forall (mks, (mps, mt)), ...} : E.method, heads, context, arity, kinds, self,
                         names : string list, sigOf) =
        let
          val ws = List.map T.newTVar kinds
          val wsv = Vector.fromList ws
          val mvs = List.map T.newTVar mks
          val mvv = Vector.fromList mvs
          val ps = List.map (T.instPred mvv) mps
          val t = T.inst mvv mt
          val () = case ps of
                     T.IsIn (_, ts) :: _ => ListPair.appEq (fn (a, h) => T.unify (a, T.inst wsv h)) (ts, heads)
                   | [] => ()
          val own = List.drop (mvs, length heads) handle Subscript => []
          fun tv t = case T.prune t of T.TVar v => SOME v | _ => NONE
          val mine = case (self, ps) of (true, p :: _) => [p] | _ => []
          val qual = (List.map (T.instPred wsv) context @ mine @ List.drop (ps, 1), t)
          val sc = T.quantifyInOrder (List.mapPartial tv (ws @ own), qual)
          val stv = E.feature (module, HsLanguage.ScopedTypeVariables)
          val headNames = if length names = length ws then names else List.map (fn _ => "") ws
          val ownNames =
            case sigOf of
              NONE => List.map (fn _ => "") own
            | SOME (c, ty, sp, what) =>
                let
                  val want = T.quantifyInOrder (List.mapPartial tv own, (List.drop (ps, 1), t))
                  val {scheme = sg, names = sgNames, scoped = sco} =
                    scoped (fn () => (E.tyScope := List.mapPartial (fn (n, w) => if n = "" then NONE else SOME (n, w))
                                                     (ListPair.zip (headNames, ws)) @ !E.tyScope;
                                      E.signatureOf {context = c, ty = ty, span = sp, module = module}))
                  val T.Forall (sks, (sps, st)) = sg
                  val T.Forall (wks, (wps, wt)) = want
                  val rv = List.map T.newTVar sks
                  val rvv = Vector.fromList rv
                  val fv = List.map T.newTVar wks
                  val fvv = Vector.fromList fv
                  val savedR = !T.rigids
                  val () = T.rigids := List.mapPartial (Option.map T.tvId o tv) (rv @ ws) @ savedR
                  val unified = (T.unify (T.inst fvv wt, T.inst rvv st); true) handle T.Unify _ => false
                  val () = T.rigids := savedR
                  fun indexOf (v, i, []) = NONE
                    | indexOf (v, i, r :: rs) = (case tv r of SOME w => if T.tvEq (v, w) then SOME i else indexOf (v, i + 1, rs)
                                                            | NONE => indexOf (v, i + 1, rs))
                  val image = List.map (fn f => case tv f of SOME v => indexOf (v, 0, rv) | NONE => NONE) fv
                  val distinct =
                    List.all isSome image andalso length rv = length fv andalso
                    #2 (List.foldl (fn (SOME i, (seen, ok)) => (i :: seen, ok andalso not (List.exists (fn j => j = i) seen))
                                     | (NONE, (seen, _)) => (seen, false)) ([], true) image)
                  val wps' = List.map (T.zonkPred o T.instPred fvv) wps
                  val sps' = List.map (T.zonkPred o T.instPred rvv) sps
                  fun within (xs, ys) = List.all (fn p => List.exists (fn q => T.predEq (p, q)) ys) xs
                in
                  if unified andalso distinct andalso within (wps', sps') andalso within (sps', wps') then
                    List.map (fn SOME i => if sco then List.nth (sgNames, i) else "" | NONE => "") image
                  else
                    refuseWith (sp, fn () => "the instance's signature of " ^ what ^ ", " ^ T.showScheme sg ^ ", is not the " ^
                                             "method's type at the instance, " ^ T.showScheme want ^ ", up to its variables' " ^
                                             "names (InstanceSigs)")
                end
        in
          (sc, if stv then SOME (headNames @ ownNames) else NONE)
        end

      (* an instance's methods, each at its class's type for the instance *)
      fun instanceMethods (module, class, heads, kinds, context, arity, decls, names) =
        let
          val kinds =
            case (kinds, heads) of
              (SOME ks, _) => ks
            | (NONE, [head]) => (case T.spine head of
                                   (T.TCon {kind, ...}, _) => (List.take (E.argKinds kind, arity) handle Subscript => [])
                                 | _ => [])
            | _ => []
          (* M24: the instance's signatures (InstanceSigs), each of a method
             it binds *)
          val sigs = List.concat (List.map (fn A.D ({span, ...}, A.DSig (vs, c, t)) => List.map (fn v => (v, c, t, span)) vs
                                             | _ => [])
                                    decls)
          val bound' = List.concat (List.map bound (bindsOf decls))
          val () = List.app (fn (v, _, _, sp) =>
                               if List.exists (fn id => T.idEq (id, nameOf v)) bound' then ()
                               else refuse (sp, "the instance gives `" ^ #name (nameOf v) ^ "` a signature but no binding " ^
                                                "(InstanceSigs)"))
                     sigs
          val ordered = E.feature (module, HsLanguage.ScopedTypeVariables) orelse E.feature (module, HsLanguage.InstanceSigs)
        in
          List.app (fn b =>
                      case M.find (!E.methods, T.idKey (hd (bound b))) of
                        SOME (m as {class = c, ...}) =>
                          if T.idEq (c, class) then
                            if ordered then
                              let
                                val id = hd (bound b)
                                val sigOf = Option.map (fn (_, c, t, sp) => (c, t, sp, "`" ^ plain id ^ "`"))
                                              (List.find (fn (v, _, _, _) => T.idEq (nameOf v, id)) sigs)
                                val (sc, scope) =
                                  orderedMethod (module, m, heads, context, arity, kinds, C.isMatching class, names, sigOf)
                              in
                                method (module, b, sc, scope)
                              end
                            else method (module, b, methodInInstance (m, heads, context, arity, kinds, C.isMatching class), NONE)
                          else refuse (bindSpan b, "`" ^ plain (hd (bound b)) ^ "` is not a method of `" ^
                                                   plain class ^ "`")
                      | NONE => refuse (bindSpan b, "`" ^ plain (hd (bound b)) ^ "` is not a method of `" ^
                                                    plain class ^ "`"))
            (bindsOf decls)
        end
      val () =
        List.app (fn {class, heads, kinds, context, arity, decls, module, span, names} =>
                    if inGroup module then instanceMethods (module, class, heads, SOME kinds, context, arity, decls, names)
                    else ())
          (!E.instances)
      (* a derived instance's methods, at what this inference derived *)
      val () =
        List.app (fn (module, inst, decls) =>
                    if inGroup module then
                      let
                        val (class, tc) = E.ofInstanceId inst
                        val span = case decls of A.D ({span, ...}, _) :: _ => span | [] => HsSource.noSpan
                        (* of a class of several parameters, found by its head,
                           `CLS@{HEAD}` (MultiParamTypeClasses) *)
                        val flex = case CharVector.findi (fn (_, ch) => ch = #"@") inst of
                                     SOME (k, _) => if k + 1 < size inst andalso String.sub (inst, k + 1) = #"{"
                                                    then SOME (String.extract (inst, k + 1, NONE)) else NONE
                                   | NONE => NONE
                      in
                        case (case flex of
                                SOME key => List.find (fn i as {derived, head, ...} : C.inst =>
                                                         derived andalso not (C.simpleInst i) andalso E.flexKey head = key)
                                              (C.instsOf class)
                              | NONE =>
                                  case M.find (!C.heads, C.headKey (class, tc)) of
                                    SOME (i as {derived = true, ...}) => SOME i
                                  | _ => NONE) of
                          SOME {head = T.IsIn (_, hs), context, arity, ...} =>
                            instanceMethods (module, class, hs, NONE, context, arity, decls, [])
                        | NONE => refuse (span, "a derived instance of `" ^ plain class ^ "` at `" ^
                                                (case flex of SOME key => key | NONE => plain tc) ^
                                                "` is made, which no deriving clause asks for")
                      end
                    else ())
          derived
      (* main has the type IO t (5), taken before Rule 2 below, GHC's
         order (D43, R160): `main = return ()`'s monad is IO by it *)
      val () =
        case main of
          SOME mid =>
            if inGroup mid then
              case M.find (!tops, T.idKey {qual = mid, name = "main"}) of
                SOME sc =>
                  let
                    val (ps, t) = T.freshInst sc
                    val span = case List.find (fn {id, ...} : binding => T.idEq (id, {qual = mid, name = "main"})) (!bindings) of
                                 SOME {span, ...} => span
                               | NONE => HsSource.noSpan
                  in
                    current := mid;
                    T.ruleTwo := (if cycleDefault then "" else mid);
                    unify (span, "main has the type IO t (prog.main.type)", t, T.TAp (E.preludeTy "IO", T.newTVar T.Star));
                    deferred := !deferred @ List.map (fn p => (p, mid, span)) ps
                  end
              | NONE => ()
            else ()
        | NONE => ()
      (* M23: improvement over all that is left, first *)
      val () = C.improve (List.map (T.zonkPred o #1) (!deferred))
               handle C.Improve x => refuseWith (HsSource.noSpan, fn () => improving x)
      (* Rule 2: what is left is defaulted, each module's predicates by its
         own default (D30), or the group's under --cycle-default=scc *)
      val reduced =
        List.concat
          (Vector.foldr (fn ({id, ...}, acc) =>
                           let
                             val mine = List.filter (fn (_, m, _) => m = id) (!deferred)
                             val () = (current := id; inLibrary := libraryOf id)
                             (* each predicate reduced with the place it arose *)
                             val rs =
                               List.concat
                                 (List.map (fn (p, _, sp) =>
                                              List.map (fn q => (q, id, sp)) (C.toHnfs [T.zonkPred p])
                                              handle C.NoInstance q =>
                                                       refuseWith (sp, fn () => "no instance " ^ T.showPred q ^ " (dec.ctx.noinstance)")
                                                   | C.Overlap (q, hs) => refuseWith (sp, fn () => overlapping (q, hs))
                                                   | C.Deep q => refuseWith (sp, fn () => deep q))
                                    mine)
                           in
                             rs :: acc
                           end)
             [] mods)
      val vars = T.predTvs (List.map #1 reduced)
      fun defaultsFor ms =
        if cycleDefault then
          let val all = List.map (fn {id, ...} => E.defaultsOf id) (Vector.foldr op :: [] mods)
          in hd all end
        else E.defaultsOf (hd ms)
      val () =
        if cycleDefault then
          let val all = Vector.foldr (fn ({id, ...}, acc) => E.defaultsOf id :: acc) [] mods
          in
            List.app (fn ds => if length ds = length (hd all) andalso ListPair.all T.same (ds, hd all) then ()
                               else refuse (HsSource.noSpan, "the modules of a cycle declare different defaults, " ^
                                                             "and --cycle-default=scc takes one for the cycle (D30)"))
              all
          end
        else ()
      val () = T.ruleTwo := ""
    in
      List.app
        (fn v =>
           let
             val mine = List.filter (fn (p, _, _) => C.mentions (v, p)) reduced
             val ms = List.map #2 mine
             val sp = case mine of (_, _, s) :: _ => s | [] => HsSource.noSpan
             val ds = defaultsFor ms
             val () =
               List.app (fn m => let val ds' = E.defaultsOf m
                                 in
                                   if length ds' = length ds andalso ListPair.all T.same (ds', ds) then ()
                                   else refuse (sp, "a type variable constrained in two modules of a cycle whose defaults " ^
                                                    "differ (D30)")
                                 end)
                 (if cycleDefault then [] else ms)
             val qs = List.map #1 mine
           in
             current := hd ms;
             C.stringsNumeric := stringsIn (if cycleDefault then #id (Vector.sub (mods, 0)) else hd ms);
             case C.candidates (ds, (v, qs)) of
               t :: _ => (chosen := !chosen @ [{module = hd ms, span = sp, preds = List.map (generic v) (C.simplify qs),
                                                choice = t, ruleTwo = true}];
                          T.unify (T.TVar v, t))
             | [] => refuseWith (sp, fn () => "Rule 2: a monomorphic type variable left when the module is inferred, " ^
                                              "constrained by " ^ String.concatWith ", " (List.map (T.showPred o T.zonkPred) qs) ^
                                              ", which no default resolves (mr.rule2.notdefaultable)")
           end)
        vars;
      deferred := []
    end
end
