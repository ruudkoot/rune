(* The declarations of a program as HsLint's second inference reads them
   (the haskell98 roadmap's M16, D54): its type constructors, synonyms and
   classes with the kinds inferred for them over their dependency groups
   (4.6), the types of its constructors, fields and methods, its instances,
   written and derived, with the contexts of the derived ones found by the
   fixpoint of 4.3.3 and 10.1, and each module's default types (4.3.4).
   Every check of a declaration that the Report makes static is made here:
   each refusal names the row of the conformance table it is for.

   It reads the renamed tree: a name of the top level is its entity, with
   the module's identity, and the special syntax stays as written. It is
   HsLint's own reading, and shares nothing with the checker's (D54). *)
structure HsLintEnv =
struct
  structure A = HsAst
  structure T = HsLintTypes
  structure C = HsLintClasses
  structure K = HsLintKinds
  structure M = StringMap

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

  (* a module of the program: its identity, its renamed and resolved
     tree, whether it is the library's, and its language *)
  type module = {id : string, ast : A.module, library : bool, language : HsLanguage.t}

  (* a type constructor: a data type or newtype with its constructors, a
     synonym with its arity and its expansion over generic variables, or
     built in *)
  datatype tydef =
      Data of {kind : T.kind, cons : T.id list, newtype : bool}
    | Synonym of {kind : T.kind, arity : int, rhs : T.ty}

  (* a data constructor: its type, its arguments' fields and strictness,
     and its type constructor *)
  type con = {id : T.id, scheme : T.scheme, arity : int, fields : T.id option list, strict : bool list, tycon : T.id,
              args : T.ty list, context : T.pred list}

  (* a field: its selector's type, and the constructors that have it, with
     its position in each *)
  type field = {id : T.id, tycon : T.id, scheme : T.scheme, cons : (T.id * int) list}

  (* a class's method: its type, the class's predicate first *)
  type method = {id : T.id, class : T.id, scheme : T.scheme}

  (* a written instance, for its methods: the class, the instance's types
     (one in Haskell 98) and context over generic variables, their kinds,
     its bindings and module *)
  type instance = {class : T.id, heads : T.ty list, kinds : T.kind list, context : T.pred list, arity : int,
                   decls : A.decl list, module : string, span : HsSource.span, names : string list}

  (* a class declaration, for its default methods *)
  type classDecl = {class : T.id, decls : A.decl list, module : string}

  val tydefs : tydef M.map ref = ref M.empty
  val cons : con M.map ref = ref M.empty
  val fields : field M.map ref = ref M.empty
  val methods : method M.map ref = ref M.empty
  val classKinds : T.kind M.map ref = ref M.empty
  (* the number of parameters of a class of several (M22), by its
     declaration, while the modules declaring it are read; a class of a
     unit before them has it in its `more` *)
  val classArity : int M.map ref = ref M.empty
  val defaults : T.ty list M.map ref = ref M.empty
  val instances : instance list ref = ref []
  (* a derived instance's representation, GND's or DerivingVia's, over its
     head's variables, by `CLASS\tTYCON` of their keys, or by `CLASS\t{HEAD}`
     (flexKey) where the class has several parameters (D37): the types of
     the dictionary it reuses, the class's others before the representation *)
  val reps : T.ty list M.map ref = ref M.empty
  val classDecls : classDecl list ref = ref []
  (* the identity of the Prelude, and the modules of the program *)
  val prelude = ref ""
  val programModules : bool M.map ref = ref M.empty
  (* the program's library's names, which each inference and check sets,
     and the language of each module given *)
  val names : HsLibraryNames.t ref = ref HsLibraryNames.haskell98
  fun libraryId m = HsLibraryNames.identity (!names, m)
  val languages : HsLanguage.t M.map ref = ref M.empty
  fun languageOf id = getOpt (M.find (!languages, id), HsLanguage.ofEdition HsLanguage.Haskell98)
  fun feature (id, f) = HsLanguage.has (languageOf id, f)

  (* the haskell2010 roadmap's M24, as HsInfer's `ordered`: a module whose
     set is not Haskell 98's own, but for the 98 roadmap's options of a
     run, numbers a signature's variables as written, a `forall`'s in its
     order, else left to right over its context and then its type *)
  local
    val options = [HsLanguage.HierarchicalModules, HsLanguage.CycleDefaultScc]
    fun core l = List.filter (fn f => not (List.exists (fn g => g = f) options)) (HsLanguage.features l)
    val core98 = core (HsLanguage.ofEdition HsLanguage.Haskell98)
  in
    fun ordered id = core (languageOf id) <> core98
  end

  (* ScopedTypeVariables' type variables in scope (M24): each name with
     the type it stands for, the innermost first *)
  val tyScope : (string * T.ty) list ref = ref []

  (* a method's class's variables and its own, by its key, in its
     scheme's order, where its signature's `forall` puts them in scope
     over its default (M24) *)
  val methodScopes : string list M.map ref = ref M.empty

  (* each module's imports, the Prelude's implicit one among them, and the
     module of each file: 5.4's scope of instances (R26) *)
  val imports : string list M.map ref = ref M.empty
  val fileModule : string M.map ref = ref M.empty
  (* each type's standalone kind signature (StandaloneKindSignatures),
     by its key, with the signature's span *)
  val kindSigs : (HsSource.span * A.kind) M.map ref = ref M.empty
  (* what `reaches` found, by `M\tN` *)
  val closures : bool M.map ref = ref M.empty

  fun reset () =
    (tydefs := M.empty; cons := M.empty; fields := M.empty; methods := M.empty; classKinds := M.empty;
     classArity := M.empty; defaults := M.empty; instances := []; reps := M.empty; classDecls := []; prelude := "";
     programModules := M.empty; languages := M.empty; imports := M.empty; fileModule := M.empty; closures := M.empty;
     kindSigs := M.empty; tyScope := []; methodScopes := M.empty; C.reset ())

  fun refuse (span, msg) = raise T.Refuse (span, msg)

  fun nameOf (A.Name (_, q)) = q
  fun spanOfName (A.Name ({span, ...}, _)) = span
  fun text (A.Name (_, q)) = #name q
  fun plain ({name, ...} : T.id) = name

  (* ---- the Prelude's entities, which the translations name ---- *)

  fun preludeId name = {qual = !prelude, name = name} : T.id

  (* the identity of the program's module of the name `m`, the library's
     where there is one *)
  fun moduleId m =
    if M.member (!programModules, libraryId m) then SOME (libraryId m)
    else if M.member (!programModules, m) then SOME m
    else NONE

  (* 5.4: whether a chain of imports leads from module `m` to `n`, `m`
     among those it reaches; and the module of an instance, by its file,
     HsLint's own of no file the Prelude's. A search breadth first from
     `m` that stops at `n`, which finds the Prelude or a module `m`
     imports at once, and not all `m` reaches, which made a module at the
     end of a chain of n cost as n (build-cache-issues.md, issue 39) *)
  fun reaches (m : string, n : string) : bool =
    m = n orelse
    (case M.find (!closures, m ^ "\t" ^ n) of
       SOME b => b
     | NONE =>
         let
           fun go ([], [], _) = false
             | go ([], later, seen) = go (List.rev later, [], seen)
             | go (x :: rest, later, seen) =
                 if x = n then true
                 else if M.member (seen, x) then go (rest, later, seen)
                 else go (rest, List.revAppend (getOpt (M.find (!imports, x), []), later), M.insert (seen, x, ()))
           val b = go ([m], [], M.empty)
         in
           closures := M.insert (!closures, m ^ "\t" ^ n, b); b
         end)
  fun moduleOfInst ({span = {file, ...}, ...} : C.inst) =
    if file = "" then !prelude else getOpt (M.find (!fileModule, file), !prelude)

  fun tyconKind (q : T.id) : T.kind option =
    if #qual q = "" then
      case #name q of
        "()" => SOME T.Star
      | "[]" => SOME (T.KFun (T.Star, T.Star))
      | "(->)" => SOME (T.KFun (T.Star, T.KFun (T.Star, T.Star)))
      | n => if String.isPrefix "(," n then SOME (K.toKind (K.tupleKind (size n - 1))) else NONE
    else
      case M.find (!tydefs, T.idKey q) of
        SOME (Data {kind, ...}) => SOME kind
      | SOME (Synonym {kind, ...}) => SOME kind
      | NONE => NONE

  (* Types and classes are names of two kinds in one namespace (1.4): a
     name where a type is wanted that no type constructor has, refused as
     a class's where a class has it (kind.checked), else as not defined,
     in the words `shown` *)
  fun notTycon (span, q : T.id, shown) =
    if M.member (!classKinds, T.idKey q) then
      refuse (span, "`" ^ #name q ^ "` is a class, where a type is wanted (kind.checked)")
    else refuse (span, "the type constructor `" ^ shown ^ "` is not defined")

  (* and a name where a class is wanted that no class has, refused as a
     type's where a type has it *)
  fun notClass (span, q : T.id, shown) =
    case (M.find (!tydefs, T.idKey q), tyconKind q) of
      (SOME (Synonym _), _) => refuse (span, "`" ^ #name q ^ "` is a type synonym, where a class is wanted (kind.checked)")
    | (_, SOME _) => refuse (span, "`" ^ #name q ^ "` is a type, where a class is wanted (kind.checked)")
    | (_, NONE) => refuse (span, "`" ^ shown ^ "` is not a class")

  (* a type constructor of the Prelude, by its name: `Char`, `Bool` *)
  fun preludeTy name =
    let val q = preludeId name
    in T.TCon {id = q, kind = getOpt (tyconKind q, T.Star)} end

  (* the expansion of a nullary synonym of the Prelude, `String` *)
  fun tString () = T.list (preludeTy "Char")

  (* ---- types of the source ---- *)

  (* a type without its parentheses, and without its kind signature
     (KindSignatures), which the kinds checked already *)
  fun strip (A.T (_, A.TParen t)) = strip t
    | strip (A.T (_, A.TSig (t, _))) = strip t
    | strip t = t

  (* the head of an application of the source and its arguments *)
  fun tySpine t =
    let
      fun go (t, args) =
        case strip t of
          A.T (_, A.TApp (f, a)) => go (f, a :: args)
        | h => (h, args)
    in
      go (t, [])
    end

  (* the type-level names a type mentions *)
  fun tyNames (A.T (_, x), acc) =
    case x of
      A.TCon (A.Name (_, q)) => q :: acc
    | A.TApp (f, a) => tyNames (a, tyNames (f, acc))
    | A.TFun (a, b) => tyNames (b, tyNames (a, acc))
    | A.TList a => tyNames (a, acc)
    | A.TTuple ts => List.foldl tyNames acc ts
    | A.TParen t => tyNames (t, acc)
    | A.TSig (t, _) => tyNames (t, acc)
    | A.TVar _ => acc
    | A.TForall (_, c, t) => tyNames (t, case c of SOME c => tyNames (c, acc) | NONE => acc)
    | A.TSeq items =>
        List.foldl (fn (A.TA t, acc) => tyNames (t, acc) | (A.TO (A.ConOp (A.Name (_, q))), acc) => q :: acc
                     | (_, acc) => acc) acc items

  (* a context's predicates: each class with its types, one in Haskell
     98 *)
  fun predsOf (cx : A.ty option) : (A.name * A.ty list) list =
    let
      fun one t =
        case tySpine t of
          (A.T (_, A.TCon c), args as _ :: _) => (c, args)
        | _ => refuse (A.spanOfTy t, "a context holds class assertions, each a class and a type")
    in
      case cx of
        NONE => []
      | SOME t =>
          case strip t of
            A.T (_, A.TTuple ts) => List.map one ts
          | A.T (_, A.TCon (A.Name (_, {qual = "", name = "()"}))) => []
          | t' => [one t']
    end

  (* LiberalTypeSynonyms: a type with each synonym applied to all its
     parameters expanded, the arguments of a synonym after its expansion;
     a synonym still given fewer is refused (dec.type.partial) *)
  fun expandLiberal (span, t : T.ty) : T.ty =
    let
      fun go t =
        case T.spine t of
          (h as T.TCon {id, ...}, args) =>
            (case M.find (!tydefs, T.idKey id) of
               SOME (Synonym {arity, rhs, ...}) =>
                 if length args >= arity then
                   go (List.foldl (fn (a, f) => T.TAp (f, a)) (T.inst (Vector.fromList (List.take (args, arity))) rhs)
                         (List.drop (args, arity)))
                 else
                   refuse (span, "the type synonym `" ^ plain id ^ "` takes " ^ Int.toString arity ^ " arguments and is " ^
                                 "given " ^ Int.toString (length args) ^ " after the synonyms are expanded " ^
                                 "(dec.type.partial, LiberalTypeSynonyms)")
             | _ => List.foldl (fn (a, f) => T.TAp (f, go a)) h args)
        | (h, args) => List.foldl (fn (a, f) => T.TAp (f, go a)) h args
    in
      go t
    end

  (* the kind a class's variable has *)
  fun classKind (n as A.Name ({span, ...}, q)) =
    case M.find (!classKinds, T.idKey q) of
      SOME k => k
    | NONE => notClass (span, q, text n)

  fun argKinds (T.KFun (a, b)) = a :: argKinds b
    | argKinds T.Star = []

  (* M22: the number of a class's parameters, and their kinds: a class of
     several has the kind of its pseudo-tuple, k1 -> ... -> kn -> * *)
  fun arityOf (q : T.id) =
    case M.find (!classArity, T.idKey q) of
      SOME n => n
    | NONE => case C.moreOf q of SOME {kinds, ...} => length kinds | NONE => 1
  fun paramKindsOf (q : T.id) =
    case C.moreOf q of
      SOME {kinds, ...} => kinds
    | NONE =>
        let val k = getOpt (M.find (!classKinds, T.idKey q), T.Star)
        in if arityOf q = 1 then [k] else List.take (argKinds k, arityOf q) handle Subscript => [] end
  fun paramKinds (n as A.Name (_, q)) = (ignore (classKind n); paramKindsOf q)

  (* an assertion's class is given as many types as it has parameters *)
  fun arityCheck (c as A.Name ({span, ...}, q), ts : A.ty list) =
    if length ts = arityOf q then ()
    else refuse (span, "the class `" ^ text c ^ "` has " ^ Int.toString (arityOf q) ^ " parameters, and is given " ^
                       Int.toString (length ts) ^ " types (MultiParamTypeClasses)")

  (* `convert vars t`: the type `t` with its variables as `vars` gives
     them and its synonyms expanded; a synonym is applied to all its
     arguments (4.2.2, dec.type.partial), under LiberalTypeSynonyms after
     the expansion *)
  fun convert (vars : A.name -> T.ty) (t : A.ty) : T.ty =
    let
      val liberal =
        feature (getOpt (M.find (!fileModule, #file (A.spanOfTy t)), ""), HsLanguage.LiberalTypeSynonyms)
      fun go t =
        let val (h, args) = tySpine t
        in
          case h of
            A.T ({span, ...}, A.TCon (n as A.Name (_, q))) =>
              (case M.find (!tydefs, T.idKey q) of
                 SOME (Synonym {arity, rhs, ...}) =>
                   if length args < arity then
                     if liberal then
                       List.foldl (fn (a, f) => T.TAp (f, go a))
                         (T.TCon {id = q, kind = valOf (tyconKind q)}) args
                     else
                     refuse (span, "the type synonym `" ^ text n ^ "` takes " ^ Int.toString arity ^
                                   " arguments and is given " ^ Int.toString (length args) ^ " (dec.type.partial)")
                   else
                     let
                       val ts = Vector.fromList (List.map go (List.take (args, arity)))
                       (* a synonym for a polytype (M26): its `forall`s
                          afresh wherever it is expanded *)
                       val expanded = T.inst ts rhs
                       val expanded = if T.hasForall expanded then T.freshen expanded else expanded
                     in
                       List.foldl (fn (a, f) => T.TAp (f, go a)) expanded (List.drop (args, arity))
                     end
               | _ =>
                   let
                     val k = case tyconKind q of
                               SOME k => k
                             | NONE => notTycon (span, q, text n)
                   in
                     List.foldl (fn (a, f) => T.TAp (f, go a)) (T.TCon {id = q, kind = k}) args
                   end)
          | _ =>
              let
                val A.T (_, x) = h
                val hd =
                  case x of
                    A.TVar n => vars n
                  | A.TFun (a, b) => T.fn_ (go a, go b)
                  | A.TList a => T.list (go a)
                  | A.TTuple ts => T.tuple (List.map go ts)
                  (* M26: a polytype inside a type (RankNTypes), its
                     variables constants of their own, of the kinds the
                     type's kinds gave them (HsLintKinds.boundKind), its
                     context's classes at their types *)
                  | A.TForall (bs, cx, b) =>
                      let
                        val bound = List.map (fn n => (n, T.newBound (getOpt (K.boundKind n, T.Star)))) bs
                        fun vars' n = case List.find (fn (m, _) => text m = text n) bound of
                                        SOME (_, c) => T.TCon c
                                      | NONE => vars n
                        fun assertion (c, ts) =
                          let
                            val () = arityCheck (c, ts)
                            val us = List.map (convert vars') ts
                          in
                            ListPair.app (fn ((t, u), k) =>
                                            if T.kindOf u = k then ()
                                            else refuse (A.spanOfTy t, "the class `" ^ text c ^ "` is of types of kind " ^
                                                                       T.showKind k ^ " (kind.checked)"))
                              (ListPair.zip (ts, us), paramKinds c);
                            (nameOf c, us)
                          end
                      in
                        T.TForall (List.map #2 bound, List.map assertion (predsOf cx), convert vars' b)
                      end
                  | _ => refuse (A.spanOfTy h, "a type of a form HsLint does not know")
              in
                List.foldl (fn (a, f) => T.TAp (f, go a)) hd args
              end
        end
      val r = if liberal then expandLiberal (A.spanOfTy t, go t) else go t
    in
      (* M26: a polytype as a function's argument or result alone, or a
         field's type, once synonyms are expanded: not as another type's
         argument (Serrano et al. 2020's monotypes; ImpredicativeTypes) *)
      if T.hasForall r andalso T.impredicative r then
        refuse (A.spanOfTy t, "a type with `forall` in it as an argument of a type constructor other than `->`, an " ^
                              "impredicative type (ImpredicativeTypes)")
      else r
    end

  (* `typeSig {fixed, context, ty, span}`: a type signature's variables,
     each with a fresh variable of the kind its use gives it, those of
     `fixed` (a class's variable) as given, then its predicates and type.
     The type has kind `*`; a predicate's type its class's kind. *)
  (* the variables a type names, each once, in order *)
  fun namesOf (ts : A.ty list) : string list =
    let
      fun go (A.T (_, x), acc) =
        case x of
          A.TVar (A.Name (_, {name, ...})) => if List.exists (fn m => m = name) acc then acc else acc @ [name]
        | A.TCon _ => acc
        | A.TApp (f, a) => go (a, go (f, acc))
        | A.TFun (a, b) => go (b, go (a, acc))
        | A.TList t => go (t, acc)
        | A.TTuple ts => List.foldl go acc ts
        | A.TParen t => go (t, acc)
        | A.TSig (t, _) => go (t, acc)
        (* M26: not those a `forall` inside the type binds *)
        | A.TForall (bs, c, t) =>
            let val inner = go (t, case c of SOME c => go (c, acc) | NONE => acc)
            in List.filter (fn n => List.exists (fn m => m = n) acc orelse not (List.exists (fn b => text b = n) bs)) inner end
        (* type operators, which HsFixity resolved before (TypeOperators) *)
        | A.TSeq items => List.foldl (fn (A.TA t, acc) => go (t, acc) | (_, acc) => acc) acc items
    in
      List.foldl go [] ts
    end

  fun typeSig {fixed : (string * T.ty) list, context : A.ty option, ty : A.ty, span : HsSource.span} =
    let
      val {vars, preds, ty = t, ...} =
        typeSigWith {fixed = fixed, context = context, ty = ty, span = span, binders = NONE, scoped = [], lifted = false}
    in
      {vars = vars, preds = preds, ty = t}
    end

  (* M24: `binders`, a `forall`'s, each a variable of the signature's own
     even where its type does not name it, and every variable it names
     but those of `fixed`; `scoped`, the names of `fixed` in scope by
     ScopedTypeVariables, which no ambiguity concerns; `lifted`, whether
     AllowAmbiguousTypes lifts 4.3.4's rule *)
  and typeSigWith {fixed : (string * T.ty) list, context : A.ty option, ty : A.ty, span : HsSource.span,
                   binders : string list option, scoped : string list, lifted : bool} =
    let
      val () =
        case binders of
          SOME bs =>
            (case List.find (fn n => not (List.exists (fn b => b = n) bs) andalso not (List.exists (fn (m, _) => m = n) fixed))
                    (namesOf (ty :: (case context of SOME c => [c] | NONE => []))) of
               SOME n => refuse (span, "the type variable `" ^ n ^ "` is not in scope: a signature with `forall` binds every " ^
                                       "variable it names but those in scope (ExplicitForAll)")
             | NONE => ())
        | NONE => ()
      val kinds : (string * K.ikind) list ref =
        ref (List.map (fn (n, t) => (n, K.fromKind (T.kindOf t))) fixed @
             (case binders of SOME bs => List.map (fn b => (b, K.fresh ())) bs | NONE => []))
      fun var (A.Name (_, {name, ...})) =
        case List.find (fn (n, _) => n = name) (!kinds) of
          SOME (_, k) => k
        | NONE => let val k = K.fresh () in kinds := !kinds @ [(name, k)]; k end
      fun con q =
        case tyconKind q of
          SOME k => K.fromKind k
        | NONE => notTycon (span, q, A.nameText q)
      val infer = K.infer {con = con, var = var}
      val () = K.unify (infer ty, K.KStar)
               handle K.Mismatch => refuse (A.spanOfTy ty, "a signature's type has kind *, and this one has kind " ^
                                                            K.show (infer ty) ^ " (kind.sig.star)")
      val preds = predsOf context
      val () =
        List.app (fn (c, ts) =>
                    (arityCheck (c, ts);
                     ListPair.app (fn (t, k) =>
                                     K.unify (infer t, K.fromKind k)
                                     handle K.Mismatch => refuse (A.spanOfTy t, "the class `" ^ text c ^ "` is of types of kind " ^
                                                                                T.showKind k ^ " (kind.checked)"))
                       (ts, paramKinds c)))
          preds
      val vars =
        List.map (fn (n, k) =>
                    case List.find (fn (m, _) => m = n) fixed of
                      SOME (_, t) => (n, t)
                    | NONE => (n, T.newTVar (K.toKind k)))
          (!kinds)
      fun look (A.Name ({span = sp, ...}, {name, ...})) =
        case List.find (fn (n, _) => n = name) vars of
          SOME (_, t) => t
        | NONE => refuse (sp, "the type variable `" ^ name ^ "` is not in scope")
      val ps = List.map (fn (c, ts) => T.IsIn (nameOf c, List.map (convert look) ts)) preds
      val t = convert look ty
      (* a variable of the context that the type does not mention makes the
         type ambiguous (4.1.4, 4.3.4), unless the context's functional
         dependencies determine it from those it does (M23) *)
      val mentioned =
        if List.all (fn v => T.occurs (v, t)) (T.predTvs ps) then T.tvs t
        else C.closeFd (T.tvs t, ps)
      (* M24: a variable in scope is not the signature's, nor ambiguous;
         AllowAmbiguousTypes lifts the rule *)
      val outer = List.mapPartial (fn (n, t) => if List.exists (fn m => m = n) scoped
                                                then (case T.prune t of T.TVar v => SOME v | _ => NONE) else NONE) fixed
      val () =
        if lifted then ()
        else
          List.app (fn v => if List.exists (fn w => T.tvEq (v, w)) (mentioned @ outer) then ()
                            else refuse (span, "the context of a signature constrains a type variable its type does not " ^
                                               "mention, an ambiguous type (ty.sem.form, def.ambig.def_written)"))
            (T.predTvs ps)
      val named = List.mapPartial (fn (n, t) => if List.exists (fn (m, _) => m = n) fixed then NONE
                                                else case T.prune t of T.TVar v => SOME (n, v) | _ => NONE) vars
    in
      {vars = List.map #2 named, preds = ps, ty = t, named = named}
    end

  (* the scheme of a signature, over all its variables *)
  fun sigScheme {context, ty, span} =
    let val {vars, preds, ty = t} = typeSig {fixed = [], context = context, ty = ty, span = span}
    in T.quantify (vars, (preds, t)) end

  (* M24: the signature of a value in the module `module`: its scheme,
     the names of its variables in order, and whether they are in scope
     over its binding (a `forall`'s, under ScopedTypeVariables). Its
     variables are numbered as HsInfer numbers them in a module that
     orders them (`ordered`), as a type argument names them, and else as
     `sigScheme`; the names in scope stand for their types *)
  fun signatureOf {context, ty, span, module} =
    let
      val (binders, context, ty) =
        case (context, ty) of
          (NONE, A.T (_, A.TForall (bs, c, t))) => (SOME (List.map text bs), c, t)
        | _ => (NONE, context, ty)
      (* M26: under RankNTypes, `forall a. C a => forall b. D b => t` is
         one scheme, its variables and contexts in order: GHC instantiates
         and skolemises such a type whole *)
      fun merge (binders, ctxs, t as A.T (_, x)) =
        case x of
          A.TForall (bs, c, t') =>
            merge (case (binders, bs) of
                     (_, []) => binders
                   | (SOME b0, _) => SOME (b0 @ List.map text bs)
                   | (NONE, _) => NONE,
                   ctxs @ (case c of SOME c => [c] | NONE => []), t')
        | A.TParen (t' as A.T (_, A.TForall _)) => merge (binders, ctxs, t')
        | _ => (binders, ctxs, t)
      val (binders, context, ty) =
        if feature (module, HsLanguage.RankNTypes) then
          let
            val (binders, ctxs, ty) = merge (binders, case context of SOME c => [c] | NONE => [], ty)
            fun items t = case strip t of
                            A.T (_, A.TTuple ts) => ts
                          | A.T (_, A.TCon (A.Name (_, {qual = "", name = "()"}))) => []
                          | t' => [t']
          in
            (binders,
             case ctxs of
               [] => NONE
             | [c] => SOME c
             | A.T (ann, _) :: _ => SOME (A.T (ann, A.TTuple (List.concat (List.map items ctxs)))),
             ty)
          end
        else (binders, context, ty)
      val scope =
        List.rev
          (List.foldl (fn ((n, t), acc) => if List.exists (fn (m, _) => m = n) acc then acc else (n, t) :: acc) []
             (List.filter (fn (n, _) => case binders of SOME bs => not (List.exists (fn b => b = n) bs) | NONE => true)
                (!tyScope)))
      val {vars, preds, ty = t, named} =
        typeSigWith {fixed = scope, context = context, ty = ty, span = span, binders = binders, scoped = List.map #1 scope,
                     lifted = feature (module, HsLanguage.AllowAmbiguousTypes)}
      val ordering =
        case binders of
          SOME bs => SOME bs
        | NONE => if ordered module then SOME (namesOf ((case context of SOME c => [c] | NONE => []) @ [ty])) else NONE
    in
      case ordering of
        SOME ns =>
          let
            val names = List.filter (fn n => List.exists (fn (m, _) => m = n) named) ns
            val vs = List.map (fn n => #2 (valOf (List.find (fn (m, _) => m = n) named))) names
          in
            {scheme = T.quantifyInOrder (vs, (preds, t)), names = names,
             scoped = isSome binders andalso feature (module, HsLanguage.ScopedTypeVariables)}
          end
      | NONE => {scheme = T.quantify (vars, (preds, t)), names = [], scoped = false}
    end

  (* ---- the declarations of type constructors and classes ---- *)

  datatype tdecl =
      TData of {id : T.id, cx : A.ty option, params : A.name list, sigs : A.kind option list, cons : A.constr list,
                deriv : A.deriv list, newtype : bool, module : string, span : HsSource.span}
    | TSyn of {id : T.id, params : A.name list, sigs : A.kind option list, rhs : A.ty, module : string,
               span : HsSource.span}
    | TClass of {id : T.id, cx : A.ty option, vars : A.name list, varSigs : A.kind option list, fundeps : A.fundep list,
                 decls : A.decl list, module : string,
                 span : HsSource.span}

  fun tdeclId (TData {id, ...}) = id
    | tdeclId (TSyn {id, ...}) = id
    | tdeclId (TClass {id, ...}) = id

  fun conArgs (A.C (_, x)) =
    case x of
      A.CEx (_, _, k) => conArgs k   (* M25 *)
    | A.CPlain (k, args) => (k, List.map (fn (s, t) => (NONE, s, t)) args)
    | A.CInfix (l, k, r) => (k, [(NONE, #1 l, #2 l), (NONE, #1 r, #2 r)])
    | A.CRec (k, fs) =>
        (k, List.concat (List.map (fn A.Field (_, vs, s, t) => List.map (fn v => (SOME (nameOf v), s, t)) vs) fs))

  fun sigsOf decls =
    List.mapPartial (fn A.D ({span, ...}, A.DSig (vs, cx, t)) => SOME (vs, cx, t, span) | _ => NONE) decls

  (* the type-level names a declaration depends on, for its group *)
  fun tdeclNames d =
    case d of
      TData {cx, cons, ...} =>
        List.foldl (fn (c, acc) => List.foldl (fn ((_, _, t), acc) => tyNames (t, acc)) acc (#2 (conArgs c)))
          (case cx of SOME t => tyNames (t, []) | NONE => []) cons
    | TSyn {rhs, ...} => tyNames (rhs, [])
    | TClass {cx, decls, ...} =>
        List.foldl (fn ((_, c, t, _), acc) => tyNames (t, case c of SOME c => tyNames (c, acc) | NONE => acc))
          (case cx of SOME t => tyNames (t, []) | NONE => []) (sigsOf decls)

  fun collect (modules : module list) =
    List.concat
      (List.map
         (fn {id = mid, ast = A.Module (_, {decls, ...}), ...} =>
            List.mapPartial
              (fn A.D ({span, ...}, x) =>
                 case x of
                   A.DData (cx, n, ps, cs, d) =>
                     SOME (TData {id = nameOf n, cx = cx, params = List.map A.binderName ps,
                                  sigs = List.map A.binderKind ps, cons = cs, deriv = d, newtype = false,
                                  module = mid, span = span})
                 | A.DNewtype (cx, n, ps, c, d) =>
                     SOME (TData {id = nameOf n, cx = cx, params = List.map A.binderName ps,
                                  sigs = List.map A.binderKind ps, cons = [c], deriv = d, newtype = true,
                                  module = mid, span = span})
                 | A.DType (n, ps, t) =>
                     SOME (TSyn {id = nameOf n, params = List.map A.binderName ps, sigs = List.map A.binderKind ps,
                                 rhs = t, module = mid, span = span})
                 | A.DClass (cx, n, (vs, fds), body) =>
                     SOME (TClass {id = nameOf n, cx = cx, vars = List.map A.binderName vs,
                                   varSigs = List.map A.binderKind vs, fundeps = fds, decls = getOpt (body, []),
                                   module = mid, span = span})
                 | A.DKindSig (ns, k) =>
                     (List.app (fn n => kindSigs := M.insert (!kindSigs, T.idKey (nameOf n), (span, k))) ns; NONE)
                 | _ => NONE)
              decls)
         modules)

  (* type variables of a declaration's head: distinct (dec.data.vars.distinct,
     dec.type.vars.distinct) *)
  fun distinct (row, ps : A.name list) =
    let
      fun go ([], _) = ()
        | go (p :: rest, seen) =
            if List.exists (fn n => n = plain (nameOf p)) seen then
              refuse (spanOfName p, "the type variable `" ^ text p ^ "` is a parameter twice (" ^ row ^ ")")
            else go (rest, plain (nameOf p) :: seen)
    in
      go (ps, [])
    end

  (* ---- kind inference over the groups (4.6) ---- *)

  fun inferKinds (ds : tdecl vector) =
    let
      val () = Vector.app (fn TClass {id, vars, ...} =>
                                if length vars = 1 then () else classArity := M.insert (!classArity, T.idKey id, length vars)
                            | _ => ())
                 ds
      val n = Vector.length ds
      val index = Vector.foldli (fn (i, d, m) => M.insert (m, T.idKey (tdeclId d), i)) M.empty ds
      fun succs i =
        List.mapPartial (fn q => M.find (index, T.idKey q)) (tdeclNames (Vector.sub (ds, i)))
      val groups = DigraphOrder.sccs Int.compare (List.tabulate (n, fn i => i), succs)
      fun group members =
        let
          val vars = List.map (fn i => (i, K.fresh ())) members
          fun own q =
            case M.find (index, T.idKey q) of
              SOME i => (case List.find (fn (j, _) => j = i) vars of SOME (_, k) => SOME k | NONE => NONE)
            | NONE => NONE
          fun ownDecl q = Option.map (fn i => Vector.sub (ds, i)) (M.find (index, T.idKey q))
          (* a class of the group where a type is wanted takes a kind of
             its own, and `convert` refuses it (notTycon); a type of the
             group where a class is wanted is refused here (kind.checked) *)
          fun con q =
            case own q of
              SOME k => (case ownDecl q of SOME (TClass _) => K.fresh () | _ => k)
            | NONE => (case tyconKind q of
                         SOME k => K.fromKind k
                       | NONE => K.fresh ())
          fun clsKind (c as A.Name ({span, ...}, q)) =
            case own q of
              SOME k =>
                (case ownDecl q of
                   SOME (TClass _) => k
                 | SOME (TSyn _) => refuse (span, "`" ^ text c ^ "` is a type synonym, where a class is wanted (kind.checked)")
                 | _ => refuse (span, "`" ^ text c ^ "` is a type, where a class is wanted (kind.checked)"))
            | NONE => (case M.find (!classKinds, T.idKey q) of
                         SOME k => K.fromKind k
                       | NONE => notClass (span, q, text c))
          (* a parameter's kind is the one its signature writes, or
             one to infer (KindSignatures) *)
          fun env (params, sigs) =
            let val ks = ListPair.map (fn (p, s) => (plain (nameOf p), case s of SOME k => K.ofAst k | NONE => K.fresh ()))
                           (params, sigs)
            in
              (ks,
               fn (v as A.Name ({span, ...}, {name, ...})) =>
                  case List.find (fn (m, _) => m = name) ks of
                    SOME (_, k) => k
                  | NONE => refuse (span, "the type variable `" ^ name ^ "` is not a parameter of the declaration " ^
                                          "(dec.data.vars.rhs, dec.type.vars.scope)"))
            end
          fun want (infer, t, k, msg) =
            K.unify (infer t, k) handle K.Mismatch => refuse (A.spanOfTy t, msg)
          fun context (infer, cx) =
            List.app (fn (c, [t]) =>
                         (arityCheck (c, [t]);
                          want (infer, t, clsKind c, "the class `" ^ text c ^ "` is of types of another kind (kind.checked)"))
                       | (c as A.Name ({span, ...}, _), ts) =>
                           (* M22: a class of several parameters, of its pseudo-tuple's kind *)
                           (arityCheck (c, ts);
                            K.unify (List.foldr (fn (t, r) => K.KArr (infer t, r)) K.KStar ts, clsKind c)
                            handle K.Mismatch => refuse (span, "the class `" ^ text c ^ "` is of types of another kind " ^
                                                               "(kind.checked)")))
              (predsOf cx)
          (* a type's standalone kind signature is its kind; a class's
             would end in Data.Kind's `Constraint`, which rhc lacks *)
          fun signed (i, k) =
            let val d = Vector.sub (ds, i)
            in
              case M.find (!kindSigs, T.idKey (tdeclId d)) of
                NONE => ()
              | SOME (span, s) =>
                  case d of
                    TClass _ => refuse (span, "a class's kind signature, whose kind would end in Data.Kind's " ^
                                              "`Constraint` (StandaloneKindSignatures)")
                  | _ => K.unify (k, K.ofAst s)
                         handle K.Mismatch => refuse (span, "a type's kind signature gives it a kind its declaration " ^
                                                            "does not have (StandaloneKindSignatures)")
            end
          fun one (i, k) =
            case Vector.sub (ds, i) of
              TData {params, sigs, cx, cons = cs, ...} =>
                let
                  val () = distinct ("dec.data.vars.distinct", params)
                  val (ks, var) = env (params, sigs)
                  val infer = K.infer {con = con, var = var}
                in
                  context (infer, cx);
                  List.app (fn c =>
                              let
                                (* M25: an existential constructor's own variables *)
                                val infer =
                                  case c of
                                    A.C (_, A.CEx (evs, ecx, _)) =>
                                      let
                                        val eks = List.map (fn v => (plain (nameOf v), K.fresh ())) evs
                                        fun var' (n as A.Name (_, {name, ...})) =
                                          case List.find (fn (m, _) => m = name) eks of SOME (_, k) => k | NONE => var n
                                        val inf = K.infer {con = con, var = var'}
                                      in
                                        context (inf, ecx); inf
                                      end
                                  | _ => infer
                              in
                                List.app (fn (_, _, t) => want (infer, t, K.KStar, "a field's type has kind * (kind.checked)"))
                                  (#2 (conArgs c))
                              end)
                    cs;
                  K.unify (k, List.foldr (fn ((_, a), r) => K.KArr (a, r)) K.KStar ks)
                  handle K.Mismatch => refuse (#span (case Vector.sub (ds, i) of TData r => r | _ => raise Fail "data"),
                                               "a type constructor of one kind is used at another (kind.consistent)")
                end
            | TSyn {params, sigs, rhs, span, ...} =>
                let
                  val () = distinct ("dec.type.vars.distinct", params)
                  val (ks, var) = env (params, sigs)
                  val kr = K.infer {con = con, var = var} rhs
                in
                  K.unify (k, List.foldr (fn ((_, a), r) => K.KArr (a, r)) kr ks)
                  handle K.Mismatch => refuse (span, "a type synonym of one kind is used at another (kind.consistent)")
                end
            | TClass {vars, varSigs, cx, decls, span, ...} =>
                let
                  (* M22: a class of several parameters has the kind of its
                     pseudo-tuple; a variable's written kind (KindSignatures)
                     is its kind *)
                  val () = distinct ("MultiParamTypeClasses", vars)
                  fun mismatch () = refuse (span, "a class of one kind is used at another (kind.consistent)")
                  val own =
                    case ListPair.zip (vars, varSigs) of
                      [(v, s)] =>
                        (case s of
                           SOME s => (K.unify (k, K.ofAst s) handle K.Mismatch => mismatch ())
                         | NONE => ();
                         [(plain (nameOf v), k)])
                    | vss => let val ks = List.map (fn (v, s) => (plain (nameOf v), case s of SOME s => K.ofAst s
                                                                                      | NONE => K.fresh ())) vss
                             in
                               K.unify (k, List.foldr (fn ((_, a), r) => K.KArr (a, r)) K.KStar ks)
                               handle K.Mismatch => mismatch ();
                               ks
                             end
                  fun var (A.Name ({span, ...}, {name = m, ...})) =
                    case List.find (fn (x, _) => x = m) own of
                      SOME (_, kk) => kk
                    | NONE => refuse (span, "the type variable `" ^ m ^ "` is not the class's (cls.class.super.onlyvar)")
                  val () = context (K.infer {con = con, var = var}, cx)
                in
                  List.app
                    (fn (_, c, t, _) =>
                       let
                         val ks = ref own
                         fun var' (A.Name (_, {name = m, ...})) =
                           case List.find (fn (x, _) => x = m) (!ks) of
                             SOME (_, kk) => kk
                           | NONE => let val kk = K.fresh () in ks := (m, kk) :: !ks; kk end
                         val infer = K.infer {con = con, var = var'}
                       in
                         want (infer, t, K.KStar, "a method's type has kind * (kind.sig.star)");
                         context (infer, c)
                       end)
                    (sigsOf decls)
                end
        in
          List.app signed vars;
          List.app one vars;
          List.app (fn (i, k) =>
                      let val d = Vector.sub (ds, i)
                      in
                        case d of
                          TClass {id, ...} => classKinds := M.insert (!classKinds, T.idKey id, K.toKind k)
                        | TData {id, newtype, ...} =>
                            tydefs := M.insert (!tydefs, T.idKey id, Data {kind = K.toKind k, cons = [], newtype = newtype})
                        | TSyn {id, params, ...} =>
                            tydefs := M.insert (!tydefs, T.idKey id,
                                                Synonym {kind = K.toKind k, arity = length params, rhs = T.TGen 0})
                      end)
            vars
        end
    in
      List.app group groups
    end

  (* ---- synonyms: no cycle, expanded in their order (4.2.2) ---- *)

  fun synonyms (ds : tdecl list) =
    let
      val syns = Vector.fromList (List.filter (fn TSyn _ => true | _ => false) ds)
      val n = Vector.length syns
      val index = Vector.foldli (fn (i, d, m) => M.insert (m, T.idKey (tdeclId d), i)) M.empty syns
      fun succs i = List.mapPartial (fn q => M.find (index, T.idKey q)) (tdeclNames (Vector.sub (syns, i)))
      fun one i =
        case Vector.sub (syns, i) of
          TSyn {id, params, rhs, ...} =>
            let
              val found = M.find (!tydefs, T.idKey id)
              fun kinds (0, _) = []
                | kinds (i, T.KFun (k, r)) = k :: kinds (i - 1, r)
                | kinds (i, T.Star) = T.Star :: kinds (i - 1, T.Star)
              (* each parameter a constant of its kind while the right-hand
                 side is converted, so that a class in a context inside it
                 (M26) is checked at it, then the synonym's generic variable *)
              val cs = List.map T.newBound (kinds (length params, case found of SOME (Synonym {kind, ...}) => kind | _ => T.Star))
              val gens = ListPair.map (fn (p, c) => (plain (nameOf p), c)) (params, cs)
              fun var (A.Name ({span, ...}, {name, ...})) =
                case List.find (fn (m, _) => m = name) gens of
                  SOME (_, c) => T.TCon c
                | NONE => refuse (span, "the type variable `" ^ name ^ "` is not a parameter of the synonym (dec.type.vars.scope)")
              val t = T.substCon (List.tabulate (length cs, fn j => (#id (List.nth (cs, j)), T.TGen j))) (convert var rhs)
            in
              case found of
                SOME (Synonym {kind, arity, ...}) =>
                  tydefs := M.insert (!tydefs, T.idKey id, Synonym {kind = kind, arity = arity, rhs = t})
              | _ => ()
            end
        | _ => ()
    in
      List.app
        (fn [i] =>
              if List.exists (fn j => j = i) (succs i) then
                (case Vector.sub (syns, i) of
                   TSyn {span, id, ...} => refuse (span, "the type synonym `" ^ plain id ^ "` is defined by itself (dec.type.rec.self)")
                 | _ => ())
              else one i
          | group =>
              case Vector.sub (syns, hd group) of
                TSyn {span, ...} => refuse (span, "type synonyms defined by one another (dec.type.rec.mutual)")
              | _ => ())
        (DigraphOrder.sccs Int.compare (List.tabulate (n, fn i => i), succs))
    end

  (* ---- data types and newtypes: constructors and fields (4.2.1, 4.2.3) ---- *)

  (* the type with the variables `vs` made the generic variables of their
     positions *)
  fun abstract (vs : T.tyvar list) t =
    let
      fun index (v, i, []) = NONE
        | index (v, i, w :: ws) = if T.tvEq (v, w) then SOME i else index (v, i + 1, ws)
      fun go t =
        case T.prune t of
          T.TVar v => (case index (v, 0, vs) of SOME i => T.TGen i | NONE => T.TVar v)
        | T.TAp (a, b) => T.TAp (go a, go b)
        | T.TForall (ws, ps, b) => T.TForall (ws, List.map (fn (c, ts) => (c, List.map go ts)) ps, go b)
        | t' => t'
    in
      go t
    end

  fun datatypes (ds : tdecl list) =
    List.app
      (fn TData {id, cx, params, cons = cs, newtype, span, ...} =>
            let
              val kind = case M.find (!tydefs, T.idKey id) of SOME (Data {kind, ...}) => kind | _ => T.Star
              val vs = ListPair.map (fn (p, k) => (plain (nameOf p), T.newTVar k)) (params, argKinds kind)
              fun var (A.Name ({span, ...}, {name, ...})) =
                case List.find (fn (m, _) => m = name) vs of
                  SOME (_, t) => t
                | NONE => refuse (span, "the type variable `" ^ name ^ "` is not a parameter of the declaration " ^
                                        "(dec.data.vars.rhs, dec.data.vars.ctx)")
              val tvs = List.mapPartial (fn (_, t) => case t of T.TVar v => SOME v | _ => NONE) vs
              val result = List.foldl (fn ((_, t), f) => T.TAp (f, t)) (T.TCon {id = id, kind = kind}) vs
              val context = List.map (fn (c, ts) => T.IsIn (nameOf c, List.map (convert var) ts)) (predsOf cx)
              val fieldTypes : (T.id * T.ty * T.id * int * T.pred list) list ref = ref []
              fun con c0 =
                let
                  (* M25: an existential constructor's own variables, after the type's *)
                  val (evs, ecx, c) = case c0 of A.C (_, A.CEx (evs, ecx, c')) => (evs, ecx, c') | _ => ([], NONE, c0)
                  val exVs = List.map (fn p => (plain (nameOf p), T.newTVar T.Star)) evs
                  val exTvs = List.mapPartial (fn (_, t) => case t of T.TVar v => SOME v | _ => NONE) exVs
                  fun var (n as A.Name ({span, ...}, {name, ...})) =
                    case List.find (fn (m, _) => m = name) (exVs @ vs) of
                      SOME (_, t) => t
                    | NONE => refuse (span, "the type variable `" ^ name ^ "` is not a parameter of the declaration " ^
                                            "(dec.data.vars.rhs, dec.data.vars.ctx)")
                  val (k, args) = conArgs c
                  (* a field once in a constructor (3.15.1, exp.field.once) *)
                  val () =
                    ignore (List.foldl (fn ((SOME f, _, t), seen) =>
                                            if List.exists (fn g => T.idEq (f, g)) seen then
                                              refuse (A.spanOfTy t, "the field `" ^ plain f ^ "` twice in the constructor `" ^
                                                                    text k ^ "` (exp.field.once)")
                                            else f :: seen
                                         | (_, seen) => seen)
                              [] args)
                  val ts = List.map (fn (_, _, t) => convert var t) args
                  val free = T.tvsList ts
                  val cx = List.filter (fn p => List.all (fn v => List.exists (fn w => T.tvEq (v, w)) free) (T.predTvs [p]))
                             context
                  val excx = List.map (fn (d, us) => T.IsIn (nameOf d, List.map (convert var) us)) (predsOf ecx)
                  val () =
                    List.app (fn p => if List.exists (fn v => List.exists (fn w => T.tvEq (v, w)) tvs) (T.predTvs [p]) then
                                        refuse (span, "hslint: an existential constructor's context constrains a parameter " ^
                                                      "of its type, a GADT's local given (ExistentialQuantification)")
                                      else ()) excx
                  val existential = not (null evs) orelse isSome ecx
                  val cx = if existential then excx else cx
                  (* an existential constructor's scheme binds the type's
                     parameters and then its own variables, in order, its
                     context on them, which is how HsLintInfer.conInst
                     knows it, from a unit's saved part too *)
                  val scheme =
                    if existential then T.quantifyInOrder (tvs @ exTvs, (cx, T.fnMany (ts, result)))
                    else T.quantify (tvs, (cx, T.fnMany (ts, result)))
                  val () =
                    List.app (fn (((SOME f, _, _), t), i) => fieldTypes := (f, t, nameOf k, i, cx) :: !fieldTypes
                               | _ => ())
                      (ListPair.zip (ListPair.zip (args, ts), List.tabulate (length ts, fn i => i)))
                in
                  cons := M.insert (!cons, T.idKey (nameOf k),
                                    {id = nameOf k, scheme = scheme, arity = length ts,
                                     fields = List.map #1 args, strict = List.map (fn (_, s, _) => s = A.Strict) args, tycon = id,
                                     args = List.map (abstract (tvs @ exTvs)) ts,
                                     context = if null evs andalso not (isSome ecx)
                                               then List.map (fn T.IsIn (c, ts) => T.IsIn (c, List.map (abstract tvs) ts)) cx
                                               else []});
                  nameOf k
                end
              val names = List.map con cs
              val allFields = List.rev (!fieldTypes)
              (* a field: one type in every constructor that has it
                 (dec.field.shared.differ) *)
              fun fieldsOf [] = ()
                | fieldsOf ((f, t, _, _, _) :: rest) =
                    let
                      val all = List.filter (fn (g, _, _, _, _) => T.idEq (f, g)) allFields
                      val () =
                        List.app (fn (_, u, _, _, _) =>
                                    if T.same (t, u) then ()
                                    else refuse (span, "the field `" ^ plain f ^ "` has two types in the constructors of `" ^
                                                       plain id ^ "` (dec.field.shared.differ)"))
                          all
                      val cx = List.foldl (fn ((_, _, _, _, ps), acc) =>
                                             acc @ List.filter (fn p => not (List.exists (fn q => T.predEq (p, q)) acc)) ps)
                                 [] all
                    in
                      fields := M.insert (!fields, T.idKey f,
                                          {id = f, tycon = id, scheme = T.quantify (tvs, (cx, T.fn_ (result, t))),
                                           cons = List.map (fn (_, _, k, i, _) => (k, i)) all});
                      fieldsOf (List.filter (fn (g, _, _, _, _) => not (T.idEq (f, g))) rest)
                    end
            in
              fieldsOf allFields;
              tydefs := M.insert (!tydefs, T.idKey id, Data {kind = kind, cons = names, newtype = newtype})
            end
        | _ => ())
      ds

  (* ---- classes (4.3.1) ---- *)

  fun classes (ds : tdecl list) =
    let
      val cls = List.mapPartial (fn TClass r => SOME r | _ => NONE) ds
      fun std ({qual, ...} : T.id) = HsLibraryNames.isLibrary (!names, qual)
      (* Haskell 98's form: one parameter, each superclass on it alone *)
      fun simple ({cx, vars, fundeps, ...} : {id : T.id, cx : A.ty option, vars : A.name list, varSigs : A.kind option list,
                                              fundeps : A.fundep list, decls : A.decl list, module : string,
                                              span : HsSource.span}) =
        case (vars, fundeps) of
          ([v], []) => List.all (fn (_, [t]) => (case strip t of A.T (_, A.TVar w) => plain (nameOf w) = plain (nameOf v) | _ => false)
                            | _ => false)
                   (predsOf cx)
        | _ => false
      fun head (r as {id, cx, vars, module, ...}) =
        if not (simple r) andalso
           (length vars > 1 orelse HsLanguage.has (languageOf module, HsLanguage.FlexibleContexts))
        then headMore r
        else head98 r
      (* M22: a class of several parameters, or whose superclasses are on
         types of its parameters (FlexibleContexts): its superclasses'
         predicates, each once, over its parameters, tagged by their
         places (HsClasses.superTag) *)
      and headMore {id, cx, vars, fundeps = fds, ...} =
        let
          val names = List.map (plain o nameOf) vars
          (* M23: the functional dependencies, by the places of the
             parameters, each side's once *)
          fun place (A.Name ({span = sp, ...}, {name = m, ...})) =
            let fun go (_, []) = refuse (sp, "a functional dependency names `" ^ m ^ "`, which is not a parameter of the class")
                  | go (i, n :: ns) = if n = m then i else go (i + 1, ns)
            in go (0, names) end
          fun places ns =
            List.rev (List.foldl (fn (i, acc) => if List.exists (fn j => j = i) acc then acc else i :: acc) [] (List.map place ns))
          val fundeps = List.map (fn A.FunDep (l, r) => (places l, places r)) fds
          fun index (A.Name ({span = sp, ...}, {name = m, ...})) =
            let fun go (_, []) = refuse (sp, "the type variable `" ^ m ^ "` is not the class's (cls.class.super.onlyvar)")
                  | go (i, n :: ns) = if n = m then T.TGen i else go (i + 1, ns)
            in go (0, names) end
          val sups =
            List.rev
              (List.foldl (fn (p, acc) => if List.exists (fn q => T.predEq (p, q)) acc then acc else p :: acc) []
                 (List.map (fn (c, ts) => T.IsIn (nameOf c, List.map (convert index) ts)) (predsOf cx)))
          val tagged = ListPair.map (fn (sp as T.IsIn (c, _), i) => (sp, T.idKey c ^ "/" ^ Int.toString i))
                         (sups, List.tabulate (length sups, fn i => i))
          val kind = getOpt (M.find (!classKinds, T.idKey id), T.Star)
          val kinds = if length vars = 1 then [kind] else List.take (argKinds kind, length vars) handle Subscript => []
        in
          C.classes := M.insert (!C.classes, T.idKey id,
                                 {id = id, kind = kind, std = std id, more = SOME {kinds = kinds, supers = tagged, fundeps = fundeps},
                                  supers = List.rev (List.foldl (fn (T.IsIn (s, _), acc) => if List.exists (fn x => T.idEq (x, s)) acc then acc
                                                                                             else s :: acc)
                                                       [] sups)})
        end
      and head98 {id, cx, vars, span, ...} =
        let
          val var = case vars of [v] => v | _ => refuse (span, "a class of several parameters (MultiParamTypeClasses)")
          val name = plain (nameOf var)
          fun super (c, [t]) =
                (case strip t of
                   A.T (_, A.TVar v) =>
                     if plain (nameOf v) = name then nameOf c
                     else refuse (spanOfName v, "a superclass context constrains the class's variable alone (cls.class.super.onlyvar)")
                 | t' => refuse (A.spanOfTy t', "a superclass context constrains the class's variable alone (cls.class.super.onlyvar)"))
            | super (c, _) = refuse (spanOfName c, "a superclass context constrains the class's variable alone (cls.class.super.onlyvar)")
          val kind = getOpt (M.find (!classKinds, T.idKey id), T.Star)
        in
          C.classes := M.insert (!C.classes, T.idKey id,
                                 {id = id, kind = kind, std = std id, more = NONE,
                                  (* each class the context names once: the
                                     context is a set of assertions (4.1.3) *)
                                  supers = List.rev (List.foldl (fn (s, acc) => if List.exists (fn x => T.idEq (x, s)) acc then acc
                                                                               else s :: acc)
                                                       [] (List.map super (predsOf cx)))})
        end
      fun cyclic {id, span, ...} =
        if List.exists (fn d => T.idEq (d, id)) (List.concat (List.map C.closure (C.supers id))) then
          refuse (span, "the class `" ^ plain id ^ "` is its own superclass: the superclass relation is cyclic " ^
                        "(cls.class.super.acyclic)")
        else ()
      fun body {id, vars = params, decls, module, span, ...} =
        let
          (* M22: a class of several parameters; ConstrainedClassMethods *)
          val kinds = paramKindsOf id
          val as_ = List.map T.newTVar kinds
          val avs = List.map (fn T.TVar v => v | _ => raise Fail "a class's variable") as_
          val names = List.map (plain o nameOf) params
          val constrained = HsLanguage.has (languageOf module, HsLanguage.ConstrainedClassMethods)
          fun method (vs, c0, t0, sp) =
            let
              (* M24: a `forall` binds the method's own variables, in its
                 order, and not its class's; a module that orders them
                 takes them as written, else as Typing Haskell in Haskell *)
              val (binders, c, t) =
                case (c0, t0) of
                  (NONE, A.T (_, A.TForall (bs, c', t'))) => (SOME (List.map text bs), c', t')
                | _ => (NONE, c0, t0)
              val () =
                case binders of
                  SOME bs => (case List.find (fn b => List.exists (fn n => n = b) names) bs of
                                SOME b => refuse (sp, "the `forall` of a method's type binds its class's variable `" ^ b ^ "`")
                              | NONE => ())
                | NONE => ()
              val lifted = HsLanguage.has (languageOf module, HsLanguage.AllowAmbiguousTypes)
              val {vars, preds, ty, named} =
                typeSigWith {fixed = ListPair.zip (names, as_), context = c, ty = t, span = sp, binders = binders, scoped = [],
                             lifted = lifted}
              val order =
                case binders of
                  SOME bs => SOME bs
                | NONE => if ordered module then SOME (namesOf ((case c of SOME c => [c] | NONE => []) @ [t])) else NONE
              val ownNames = case order of SOME ns => List.filter (fn n => List.exists (fn (m, _) => m = n) named) ns
                                         | NONE => []
              (* under ScopedTypeVariables, its class's variables over its
                 default, and its own where a `forall` binds them *)
              val () =
                if HsLanguage.has (languageOf module, HsLanguage.ScopedTypeVariables) then
                  List.app (fn v => methodScopes := M.insert (!methodScopes, T.idKey (nameOf v),
                                                              names @ List.map (fn n => if isSome binders then n else "") ownNames))
                    vs
                else ()
              val () =
                case List.find (fn (av, _) => List.exists (fn v => T.tvEq (v, av)) (T.predTvs preds)) (ListPair.zip (avs, names)) of
                  SOME (_, name) =>
                    if constrained then ()
                    else refuse (sp, "a method's own context may not constrain the class's variable `" ^ name ^
                                     "` (cls.method.ctx.notu)")
                | NONE => ()
              (* M23: or one the class's functional dependencies, or its
                 superclasses', determine from those it mentions *)
              val mentioned =
                if List.all (fn av => T.occurs (av, ty)) avs then avs
                else C.closeFd (List.filter (fn av => T.occurs (av, ty)) avs, [T.IsIn (id, as_)])
              val () =
                List.app (fn (av, name) =>
                            if lifted orelse List.exists (fn v => T.tvEq (v, av)) mentioned then ()
                            else if length names = 1 then
                              refuse (sp, "a method's type mentions the class's variable `" ^ name ^ "` (cls.method.mentions)")
                            else refuse (sp, "a method's type mentions every parameter of its class, and not `" ^ name ^
                                             "`: its uses would be ambiguous (MultiParamTypeClasses)"))
                  (ListPair.zip (avs, names))
              val scheme =
                case order of
                  SOME _ => T.quantifyInOrder (avs @ List.map (fn n => #2 (valOf (List.find (fn (m, _) => m = n) named))) ownNames,
                                               (T.IsIn (id, as_) :: preds, ty))
                | NONE => T.quantify (avs @ vars, (T.IsIn (id, as_) :: preds, ty))
            in
              List.app (fn v => methods := M.insert (!methods, T.idKey (nameOf v), {id = nameOf v, class = id, scheme = scheme}))
                vs
            end
          (* DefaultSignatures: a default method's own signature, the
             method's type with a context of its own, which may constrain
             the class's variables; kept beside the method's, by its key and
             " default". M24b: its `forall` binds its own variables, as a
             method's does; its own variables are numbered as its method's,
             each as the method's that stands where it does in the two
             types, as HsInfer numbers them, so that an instance's record
             of the default's variables names them alike *)
          fun defaultSig (A.D ({span = sp, ...}, A.DDefaultSig (vs, c0, t0))) =
                let
                  val (binders, c, t) =
                    case (c0, t0) of
                      (NONE, A.T (_, A.TForall (bs, c', t'))) => (SOME (List.map text bs), c', t')
                    | _ => (NONE, c0, t0)
                  val () =
                    case binders of
                      SOME bs => (case List.find (fn b => List.exists (fn n => n = b) names) bs of
                                    SOME b => refuse (sp, "the `forall` of a default signature binds its class's variable `" ^
                                                          b ^ "`")
                                  | NONE => ())
                    | NONE => ()
                  val {preds, ty, named, ...} =
                    typeSigWith {fixed = ListPair.zip (names, as_), context = c, ty = t, span = sp, binders = binders,
                                 scoped = [], lifted = false}
                  val nc = length names
                  fun walk (a, b, acc) =
                    case (a, T.prune b) of
                      (T.TGen i, T.TVar tv) =>
                        if i >= nc andalso List.exists (fn (_, w) => T.tvEq (w, tv)) named
                           andalso not (List.exists (fn (i', (_, w)) => i' = i orelse T.tvEq (w, tv)) acc)
                        then (i, valOf (List.find (fn (_, w) => T.tvEq (w, tv)) named)) :: acc
                        else acc
                    | (T.TAp (f, x), T.TAp (g, y)) => walk (x, y, walk (f, g, acc))
                    | _ => acc
                  fun schemeOf (T.Forall (_, (_, mty))) =
                    let
                      (* the method's own variables in its order *)
                      val first =
                        List.map #2 (ListSort.sort (fn ((j, _), (i, _)) => Int.compare (j, i)) (walk (mty, ty, [])))
                      val rest = List.filter (fn (_, w) => not (List.exists (fn (_, w') => T.tvEq (w, w')) first)) named
                      val own = first @ rest
                    in
                      (T.quantifyInOrder (avs @ List.map #2 own, (T.IsIn (id, as_) :: preds, ty)), List.map #1 own)
                    end
                in
                  List.app (fn v =>
                              case M.find (!methods, T.idKey (nameOf v)) of
                                SOME {class, scheme = own, ...} =>
                                  if not (T.idEq (class, id)) then
                                    refuse (sp, "the default signature of `" ^ text v ^ "` is of no method of `" ^ plain id ^
                                                "` (cls.default.sig)")
                                  else
                                    let
                                      val (scheme, ownNames) = schemeOf own
                                      val (_, a) = T.freshInst own
                                      val (_, b) = T.freshInst scheme
                                    in
                                      (T.unify (a, b) handle T.Unify _ =>
                                         refuse (sp, "the default signature of `" ^ text v ^ "` is not the method's type with " ^
                                                     "a context of its own (cls.default.sig)"));
                                      methods := M.insert (!methods, T.idKey (nameOf v) ^ " default",
                                                           {id = nameOf v, class = id, scheme = scheme});
                                      (* M24: under ScopedTypeVariables, its
                                         class's variables over its default;
                                         M24b: and its `forall`'s *)
                                      if HsLanguage.has (languageOf module, HsLanguage.ScopedTypeVariables) then
                                        methodScopes := M.insert (!methodScopes, T.idKey (nameOf v) ^ " default",
                                                                  names @ (if isSome binders then ownNames else []))
                                      else ()
                                    end
                              | NONE => refuse (sp, "the default signature of `" ^ text v ^ "` is of no method of `" ^
                                                    plain id ^ "` (cls.default.sig)"))
                    vs
                end
            | defaultSig _ = ()
        in
          List.app method (sigsOf decls);
          List.app defaultSig decls;
          classDecls := !classDecls @ [{class = id, decls = decls, module = module}]
        end
    in
      List.app head cls;
      List.app cyclic cls;
      List.app body cls
    end

  (* ---- instances (4.3.2) ---- *)

  fun headTycon (T.IsIn (_, ts)) =
    case List.map T.spine ts of
      [(T.TCon {id, ...}, _)] => SOME id
    | _ => NONE

  (* an entity of a key, `SPACE HOME \t NAME` (HsModules.key), or a
     built-in name *)
  fun idOfKey (k : string) : T.id =
    if k = "->" then {qual = "", name = "(->)"}
    else
      case CharVector.findi (fn (_, c) => c = #"\t") k of
        SOME (i, _) => {qual = String.substring (k, 1, i - 1), name = String.extract (k, i + 1, NONE)}
      | NONE => {qual = "", name = k}

  (* the class and the type constructor of an instance's identity,
     `CLS@TYCON` (HsClasses.instanceId) *)
  fun ofInstanceId (inst : string) : T.id * T.id =
    case CharVector.findi (fn (_, c) => c = #"@") inst of
      SOME (i, _) => (idOfKey (String.substring (inst, 0, i)), idOfKey (String.extract (inst, i + 1, NONE)))
    | NONE => (idOfKey inst, idOfKey "")

  (* the instance of the class for the same type constructor, if any:
     one per class and type in the program (cls.inst.once) *)
  fun existing (cls, tc) = M.find (!C.heads, C.headKey (cls, tc))

  fun duplicate (span, cls, tc, row) =
    case existing (cls, tc) of
      SOME _ => refuse (span, "a second instance of `" ^ plain cls ^ "` for `" ^ plain tc ^ "`: a type is an instance of a " ^
                              "class once in a program (" ^ row ^ ")")
    | NONE => ()

  (* M22: an instance of the same head as another, their variables apart:
     the head of each matches the other's *)
  fun twin (span, cls, hs : T.ty list, arity) =
    let val mine = {head = T.IsIn (cls, hs), context = [], arity = arity, span = span, derived = false, overlap = C.Exclusive}
    in
      case List.find (fn i as {head = T.IsIn (_, hs'), ...} : C.inst =>
                        isSome (C.matching (i, hs)) andalso isSome (C.matching (mine, hs')))
             (C.instsOf cls) of
        SOME _ => refuse (span, "a second instance of `" ^ plain cls ^ "` at " ^
                                String.concatWith " " (List.map (fn t => T.showTyAt (2, t)) hs) ^
                                ": an instance of a class at a head is once in a program (cls.inst.once)")
      | NONE => ()
    end

  (* the identity the checker gives an instance found by matching,
     `CLS@{HEAD}` (HsClasses.flexId), its types as Core writes them *)
  fun coreText ({qual, name} : T.id) =
    if qual = "" then (if name = "(->)" then "->" else name) else qual ^ "." ^ name
  fun flexText t =
    case T.spine t of
      (T.TCon {id, ...}, []) => coreText id
    | (T.TCon {id, ...}, args) => coreText id ^ "{" ^ String.concatWith "," (List.map flexText args) ^ "}"
    | (T.TGen i, []) => "g" ^ Int.toString i
    | (T.TGen i, args) => "g" ^ Int.toString i ^ "{" ^ String.concatWith "," (List.map flexText args) ^ "}"
    | _ => "?"
  fun flexKey (T.IsIn (_, hs)) = "{" ^ String.concatWith "," (List.map flexText hs) ^ "}"

  (* the variables of types, each once, in order (HsKinds.tyVars) *)
  fun tyVarsOf ts =
    let
      fun go (A.T (_, x), acc) =
        case x of
          A.TVar v => if List.exists (fn w => plain (nameOf w) = plain (nameOf v)) acc then acc else acc @ [v]
        | A.TCon _ => acc
        | A.TApp (f, a) => go (a, go (f, acc))
        | A.TFun (a, b) => go (b, go (a, acc))
        | A.TList t => go (t, acc)
        | A.TTuple ts => List.foldl go acc ts
        | A.TParen t => go (t, acc)
        | A.TSig (t, _) => go (t, acc)
        (* M26: not those a `forall` inside the type binds *)
        | A.TForall (bs, c, t) =>
            let val inner = go (t, case c of SOME c => go (c, acc) | NONE => acc)
            in
              List.filter (fn v => List.exists (fn w => plain (nameOf w) = plain (nameOf v)) acc
                                   orelse not (List.exists (fn b => text b = plain (nameOf v)) bs))
                inner
            end
        | A.TSeq items => List.foldl (fn (A.TA t, acc) => go (t, acc) | (_, acc) => acc) acc items
    in
      List.foldl go [] ts
    end

  (* the features under which an instance is read as M22 reads it *)
  val instanceFeatures =
    [HsLanguage.MultiParamTypeClasses, HsLanguage.FlexibleInstances, HsLanguage.FlexibleContexts,
     HsLanguage.TypeSynonymInstances, HsLanguage.OverlappingInstances, HsLanguage.UndecidableInstances,
     HsLanguage.FunctionalDependencies]

  (* ---- an instance's functional dependencies (M23) ---- *)

  (* the generic variables of types, in order, each as often as it occurs *)
  fun gensOf ts = List.concat (List.map (fn T.TGen i => [i] | T.TAp (a, b) => gensOf [a, b] | _ => []) ts)
  fun member (i, is) = List.exists (fn j => j = i) is
  fun addNew (is, have) =
    have @ List.rev (List.foldl (fn (i, acc) => if member (i, have) orelse member (i, acc) then acc else i :: acc) [] is)

  (* `from` and every generic variable the functional dependencies of
     `ps`, and of their superclasses, determine from it, through *)
  fun determinedFrom (from, ps) =
    let
      val qs = List.concat (List.map C.bySuper ps)
      fun round have =
        List.foldl (fn (T.IsIn (c, ts), have) =>
                      List.foldl (fn ((xs, ys), have) =>
                                    if List.all (fn i => member (i, have)) (gensOf (C.at (ts, xs)))
                                    then addNew (gensOf (C.at (ts, ys)), have)
                                    else have)
                        have (C.fundepsOf c))
          have qs
      fun fix have = let val have' = round have in if length have' = length have then have else fix have' end
    in
      fix from
    end

  (* whether, where two instances' determining types unify, each over
     generic variables of its own, their determined types are then the
     same: Robinson's unification on new variables, linked without kinds *)
  fun agree ((m, xs, ys), (n, xs', ys')) =
    let
      val mine = Vector.tabulate (m, fn _ => T.newTVar T.Star)
      val theirs = Vector.tabulate (n, fn _ => T.newTVar T.Star)
      fun link (v as T.TV {link = l, ...}, t) = if T.occurs (v, t) then raise T.Unify "" else l := SOME t
      fun go (a, b) =
        case (T.prune a, T.prune b) of
          (T.TVar v, T.TVar w) => if T.tvEq (v, w) then () else link (v, T.TVar w)
        | (T.TVar v, t) => link (v, t)
        | (t, T.TVar v) => link (v, t)
        | (T.TAp (f, x), T.TAp (g, y)) => (go (f, g); go (x, y))
        | (T.TCon c, T.TCon d) => if T.idEq (#id c, #id d) then () else raise T.Unify ""
        | _ => raise T.Unify ""
      val unified = (ListPair.app go (List.map (T.inst mine) xs, List.map (T.inst theirs) xs'); true) handle T.Unify _ => false
    in
      not unified orelse ListPair.allEq T.same (List.map (T.zonk o T.inst mine) ys, List.map (T.zonk o T.inst theirs) ys')
    end

  (* An instance of a class with functional dependencies under D35's
     (iii), HsLint's reading of Sulzmann et al. 2007: no overlap (Def.
     11); the Bound Variable Condition (Def. 8); for each of the class's
     dependencies, those of one left side merged into one (Def. 18-21),
     the Coverage Condition (Def. 7), which under UndecidableInstances a
     full one (Def. 13) whose determined types share no variable (Def.
     19) may break where the Weak Coverage Condition (Def. 12) holds and
     its determined types are variables (Def. 14); and the Consistency
     Condition with each instance of the class before it (Def. 6) *)
  fun dependencyConditions {span, cls, overlap, undecidable, names : A.name list, inHead, heads : T.ty list,
                            context : T.pred list, arity} =
    let
      val fds = C.fundepsOf cls
      val cname = "`" ^ plain cls ^ "`"
      fun name i = text (List.nth (names, i)) handle Subscript => "?"
      val named = T.inst (Vector.fromList (List.map (fn v => T.TCon {id = T.builtin (text v), kind = T.Star}) names))
      fun shown is = String.concatWith " " (List.map (fn i => T.showTyAt (2, named (List.nth (heads, i)))) is)
      fun dep (l, r) = "`" ^ shown l ^ " -> " ^ shown r ^ "`"
      val () =
        if overlap = C.Exclusive then ()
        else refuse (span, "an instance of " ^ cname ^ ", a class with functional dependencies, that may overlap another: " ^
                           "rhc does not support it, as Sulzmann et al. 2007 exclude overlap (Def. 11; D35)")
      val () =
        case List.filter (fn i => i >= inHead) (gensOf (List.concat (List.map (fn T.IsIn (_, us) => us) context))) of
          [] => ()
        | i :: _ => refuse (span, "the context of an instance of " ^ cname ^ ", a class with functional dependencies, names `" ^
                                  name i ^ "`, which its head does not: the Bound Variable Condition (Sulzmann et al. 2007, " ^
                                  "Def. 8)")
      fun sort is = ListSort.sortUnique Int.compare is
      (* each left side's dependencies merged, and whether there were
         several *)
      val merged =
        List.foldl (fn ((xs, ys), acc) =>
                      let val l = sort xs
                          val r = List.filter (fn y => not (member (y, l))) ys
                      in
                        if List.exists (fn (l', _, _) => l' = l) acc
                        then List.map (fn (l', r', m) => if l' = l then (l', addNew (r, r'), true) else (l', r', m)) acc
                        else acc @ [(l, addNew (r, []), false)]
                      end)
          [] fds
      fun cover (l, r, several) =
        let
          val from = gensOf (C.at (heads, l))
          val to = gensOf (C.at (heads, r))
          fun shares (i, j) = i < j andalso List.exists (fn v => member (v, gensOf [List.nth (heads, j)])) (gensOf [List.nth (heads, i)])
        in
          case List.filter (fn v => not (member (v, from))) to of
            [] => ()
          | v :: _ =>
              if not undecidable then
                refuse (span, "the dependency " ^ dep (l, r) ^ " of " ^ cname ^ " does not cover `" ^ name v ^ "`: the " ^
                              "Coverage Condition (Sulzmann et al. 2007, Def. 7), which UndecidableInstances relaxes")
              else if length l + length r < length heads then
                refuse (span, "the dependency " ^ dep (l, r) ^ " of " ^ cname ^ ", which the instance does not cover, is not " ^
                              "full, merged with the class's others of its left side (Sulzmann et al. 2007, Def. 13 and " ^
                              "18-21): rhc does not support it (D35)")
              else if several andalso List.exists shares (List.concat (List.map (fn i => List.map (fn j => (i, j)) r) r)) then
                refuse (span, "the determined types of the dependency " ^ dep (l, r) ^ " of " ^ cname ^ ", which the " ^
                              "instance does not cover, share a variable (Sulzmann et al. 2007, Def. 19): rhc does not " ^
                              "support it (D35)")
              else
                case List.filter (fn v => not (member (v, determinedFrom (from, context)))) to of
                  w :: _ =>
                    refuse (span, "the dependency " ^ dep (l, r) ^ " of " ^ cname ^ " does not determine `" ^ name w ^
                                  "`, by itself or through the instance's context: the Weak Coverage Condition " ^
                                  "(Sulzmann et al. 2007, Def. 12)")
                | [] =>
                    case List.find (fn i => case List.nth (heads, i) of T.TGen _ => false | _ => true) r of
                      SOME i =>
                        refuse (span, "the dependency " ^ dep (l, r) ^ " of " ^ cname ^ ", which the instance does not " ^
                                      "cover, determines `" ^ shown [i] ^ "`, not a variable: the Terminating Weak " ^
                                      "Coverage Condition (Sulzmann et al. 2007, Def. 14), which GHC's `Mul` breaks")
                    | NONE => ()
        end
      val () = List.app cover merged
    in
      List.app (fn {head = T.IsIn (_, hs), arity = n, ...} : C.inst =>
                  List.app (fn (xs, ys) =>
                              if agree ((arity, C.at (heads, xs), C.at (heads, ys)), (n, C.at (hs, xs), C.at (hs, ys))) then ()
                              else refuse (span, "the instance and that at " ^
                                                 String.concatWith " " (List.map (fn t => T.showTyAt (2, t)) hs) ^
                                                 " agree on the dependency " ^ dep (xs, ys) ^ " of " ^ cname ^ "'s " ^
                                                 "determining types and not on its determined ones: the Consistency " ^
                                                 "Condition (Sulzmann et al. 2007, Def. 6)"))
                    fds)
        (C.instsOf cls)
    end

  (* M22: an instance of a class of several parameters, of a head other
     than Haskell 98's, that may overlap another, or of a module with one
     of `instanceFeatures`: its types' variables in the order they first
     occur (HsInfer's headNames), their kinds inferred; a head of Haskell
     98's shape unless FlexibleInstances, a synonym expanded under
     TypeSynonymInstances; a context on variables unless FlexibleContexts,
     under the Paterson conditions unless UndecidableInstances, which an
     instance of a class with functional dependencies keeps (M23); under
     FunctionalDependencies a context may name variables the head does
     not, numbered after its own, that the context's dependencies
     determine from them *)
  fun writtenMore (mid, span, cx, c, tys, overlap, body) =
    let
      fun has f = HsLanguage.has (languageOf mid, f)
      val cls = nameOf c
      val dependent = not (null (C.fundepsOf cls))
      val n = arityOf cls
      val () = if length tys = n then ()
               else refuse (span, "the instance gives the class `" ^ text c ^ "` " ^ Int.toString (length tys) ^
                                  (if length tys = 1 then " type" else " types") ^ ", where it has " ^ Int.toString n ^
                                  (if n = 1 then " parameter" else " parameters") ^ " (MultiParamTypeClasses)")
      val names = tyVarsOf tys
      val inHead = length names
      val names =
        if has HsLanguage.FunctionalDependencies then
          names @ List.filter (fn v => not (List.exists (fn w => plain (nameOf w) = plain (nameOf v)) names))
                    (tyVarsOf (List.concat (List.map #2 (predsOf cx))))
        else names
      val kvs = List.map (fn v => (plain (nameOf v), K.fresh ())) names
      fun kvar (A.Name ({span = sp, ...}, {name, ...})) =
        case List.find (fn (m, _) => m = name) kvs of
          SOME (_, k) => k
        | NONE => refuse (sp, "an instance's context constrains the variables of its type alone (cls.inst.ctx.vars)")
      fun kcon q =
        case tyconKind q of
          SOME k => K.fromKind k
        | NONE => notTycon (span, q, A.nameText q)
      val infer = K.infer {con = kcon, var = kvar}
      val () = ListPair.app (fn (t, k) => K.unify (infer t, K.fromKind k)
                                          handle K.Mismatch => refuse (A.spanOfTy t, "the class `" ^ text c ^ "` is of types of " ^
                                                                                     "kind " ^ T.showKind k ^ ", and the " ^
                                                                                     "instance's type is not (cls.inst.kind)"))
                 (tys, paramKinds c)
      val preds = predsOf cx
      val () = List.app (fn (d, us) =>
                           (arityCheck (d, us);
                            ListPair.app (fn (u, k) => K.unify (infer u, K.fromKind k)
                                                       handle K.Mismatch => refuse (A.spanOfTy u, "the class `" ^ text d ^ "` is of " ^
                                                                                                  "types of another kind (kind.checked)"))
                              (us, paramKinds d)))
                 preds
      val kinds = List.map (fn (_, k) => K.toKind k) kvs
      fun index (A.Name ({span = sp, ...}, {name, ...})) =
        let fun go (_, []) = refuse (sp, "an instance's context constrains the variables of its type alone (cls.inst.ctx.vars)")
              | go (i, (m, _) :: rest) = if m = name then T.TGen i else go (i + 1, rest)
        in go (0, kvs) end
      (* Haskell 98's shape: a type constructor applied to distinct
         variables, all of the instance's types' distinct *)
      fun synonymHead t =
        case tySpine t of
          (A.T ({span = sp, ...}, A.TCon n), _) =>
            (case M.find (!tydefs, T.idKey (nameOf n)) of SOME (Synonym _) => SOME (sp, n) | _ => NONE)
        | _ => NONE
      val () =
        if has HsLanguage.TypeSynonymInstances orelse has HsLanguage.FlexibleInstances then ()
        else List.app (fn t => case synonymHead t of
                                 SOME (sp, n) => refuse (sp, "an instance's type may not be the type synonym `" ^ text n ^
                                                             "` (cls.inst.reject.synonym)")
                               | NONE => ())
               tys
      val heads = List.map (convert index) tys
      fun shape98 t =
        case T.spine t of
          (T.TCon _, args) => List.all (fn a => case a of T.TGen _ => true | _ => false) args
        | _ => false
      val gens = List.concat (List.map (fn t => List.filter (fn T.TGen _ => true | _ => false) (#2 (T.spine t))) heads)
      val () =
        if has HsLanguage.FlexibleInstances then ()
        else if List.all shape98 heads andalso length gens = inHead then ()
        else refuse (span, "an instance's types are each a type constructor applied to distinct type variables, all of " ^
                           "them distinct, which FlexibleInstances lifts (cls.inst.reject.nested)")
      val context =
        List.map (fn (d, us) =>
                    if has HsLanguage.FlexibleContexts then T.IsIn (nameOf d, List.map (convert index) us)
                    else T.IsIn (nameOf d, List.map (fn u => case strip u of
                                                               A.T (_, A.TVar v) => index v
                                                             | u' => refuse (A.spanOfTy u', "an instance's context constrains " ^
                                                                                            "type variables alone " ^
                                                                                            "(cls.inst.ctx.simple)"))
                                            us))
          preds
      (* the context's variables the head has not, each determined *)
      val () =
        if dependent orelse inHead = length kvs then ()
        else
          case List.filter (fn i => not (member (i, determinedFrom (List.tabulate (inHead, fn i => i), context))))
                 (List.tabulate (length kvs, fn i => i)) of
            [] => ()
          | i :: _ => refuse (span, "the instance's context names `" ^ text (List.nth (names, i)) ^ "`, which its head " ^
                                    "does not and the context's functional dependencies do not determine: an ambiguous " ^
                                    "context (4.3.2)")
      val () =
        if dependent then
          dependencyConditions {span = span, cls = cls, overlap = overlap, undecidable = has HsLanguage.UndecidableInstances,
                                names = names, inHead = inHead, heads = heads, context = context, arity = length kvs}
        else ()
      (* the Paterson conditions (GHC's, "Instance termination rules"):
         no variable more often in an assertion than in the head, and an
         assertion smaller than the head *)
      val () =
        if has HsLanguage.UndecidableInstances andalso not dependent then ()
        else
          let
            fun leaves t = case T.prune t of T.TAp (a, b) => leaves a @ leaves b | t' => [t']
            fun all ts = List.concat (List.map leaves ts)
            fun occ (i, ts) = length (List.filter (fn T.TGen j => i = j | _ => false) (all ts))
            val hs = all heads
          in
            List.app (fn p as T.IsIn (_, us) =>
                        let val gs = List.mapPartial (fn T.TGen i => SOME i | _ => NONE) (all us)
                        in
                          if List.exists (fn i => occ (i, us) > occ (i, heads)) gs orelse length (all us) >= length hs then
                            refuse (span, "the instance's context " ^ T.showPred p ^ " is no smaller than its head, so " ^
                                          "solving it may not end (the Paterson conditions), which UndecidableInstances lifts" ^
                                          (if dependent then " but for a class with functional dependencies (D35)" else ""))
                          else ()
                        end)
              context
          end
      val () = twin (span, cls, heads, length kvs)
    in
      C.addInst {head = T.IsIn (cls, heads), context = context, arity = length kvs, span = span, derived = false,
                 overlap = overlap};
      instances := !instances @ [{class = cls, heads = heads, kinds = kinds, context = context, arity = length kvs,
                                  decls = getOpt (body, []), module = mid, span = span, names = List.map #1 kvs}]
    end

  (* an instance's head and context, written or a deriving declaration's:
     the class, the type constructor, its variables, the head at them and
     the context on them (4.3.2) *)
  fun instanceHeadAt (ckind, span, cx, c, ty) =
    let
      val cls = nameOf c
      fun var t =
        case strip t of
          A.T (_, A.TVar v) => v
        | t' => refuse (A.spanOfTy t', "an instance's type is a type constructor applied to type variables " ^
                                       "(cls.inst.reject.nested)")
      val (tc, vs) =
        case strip ty of
          A.T (_, A.TList t) => (T.builtin "[]", [var t])
        | A.T (_, A.TTuple ts) => (T.builtin (T.tupleName (length ts)), List.map var ts)
        | A.T (_, A.TFun (a, b)) => (T.builtin "(->)", [var a, var b])
        | t' =>
            case tySpine t' of
              (A.T ({span = sp, ...}, A.TCon n), args) =>
                (case M.find (!tydefs, T.idKey (nameOf n)) of
                   SOME (Synonym _) =>
                     refuse (sp, "an instance's type may not be the type synonym `" ^ text n ^ "` (cls.inst.reject.synonym)")
                 | _ => (nameOf n, List.map var args))
            | (h, _) => refuse (A.spanOfTy h, "an instance's type is a type constructor applied to type variables, " ^
                                              "not a type variable (cls.inst.reject.var)")
      val () = distinct ("cls.inst.reject.repeated", vs)
      val tk = case tyconKind tc of
                 SOME k => k
               | NONE => if M.member (!classKinds, T.idKey tc) then notTycon (span, tc, plain tc)
                         else refuse (span, "`" ^ plain tc ^ "` is not a type constructor")
      val ks = argKinds tk
      fun drop (k, 0) = SOME k
        | drop (T.KFun (_, r), n) = drop (r, n - 1)
        | drop (T.Star, _) = NONE
      val () =
        case drop (tk, length vs) of
          SOME k => if k = ckind then ()
                    else refuse (span, "the class `" ^ text c ^ "` is of types of kind " ^ T.showKind ckind ^
                                       ", and the instance's type has kind " ^ T.showKind k ^ " (cls.inst.kind)")
        | NONE => refuse (span, "an instance's type applies `" ^ plain tc ^ "` to more types than its kind takes " ^
                                "(kind.checked)")
      val head = List.foldl (fn (i, f) => T.TAp (f, T.TGen i)) (T.TCon {id = tc, kind = tk})
                   (List.tabulate (length vs, fn i => i))
      fun position v =
        let
          fun go (i, []) = refuse (spanOfName v, "an instance's context constrains the variables of its type alone " ^
                                                 "(cls.inst.ctx.vars)")
            | go (i, w :: ws) = if plain (nameOf w) = plain (nameOf v) then i else go (i + 1, ws)
        in
          go (0, vs)
        end
      val context =
        List.map (fn (d, [t]) =>
                    (case strip t of
                       A.T (_, A.TVar v) =>
                         let val i = position v
                         in
                           if classKind d = List.nth (ks, i) then T.IsIn (nameOf d, [T.TGen i])
                           else refuse (A.spanOfTy t, "the class `" ^ text d ^ "` is of types of another kind " ^
                                                      "(kind.checked)")
                         end
                     | t' => refuse (A.spanOfTy t', "an instance's context constrains type variables alone " ^
                                                    "(cls.inst.ctx.simple)"))
                   | (d, ts) => (arityCheck (d, ts); raise Fail "HsLint: an assertion of several types"))
          (predsOf cx)
    in
      {cls = cls, tc = tc, vs = vs, head = head, context = context}
    end
  (* at the class's kind; a deriving declaration's at its last parameter's
     (MultiParamTypeClasses) *)
  fun instanceHead (span, cx, c, ty) = instanceHeadAt (classKind c, span, cx, c, ty)

  fun written (modules : module list) =
    let
      fun one mid (A.D ({span, ...}, A.DInstance (ov, cx, c, tys, body))) =
            let
              fun has f = HsLanguage.has (languageOf mid, f)
              val overlap =
                case ov of
                  SOME A.Overlappable => C.Overlappable
                | SOME A.Overlapping => C.Overlapping
                | SOME A.Overlaps => C.Overlaps
                | SOME A.Incoherent => C.Incoherent
                | NONE => if has HsLanguage.OverlappingInstances then C.Overlaps else C.Exclusive
            in
              if overlap <> C.Exclusive orelse length tys <> 1 orelse List.exists has instanceFeatures orelse
                 not (null (C.fundepsOf (nameOf c)))
              then writtenMore (mid, span, cx, c, tys, overlap, body)
              else written98 (mid, span, cx, c, hd tys, body)
            end
        | one _ _ = ()
      and written98 (mid, span, cx, c, ty, body) =
            let
              val {cls, tc, vs, head, context} = instanceHead (span, cx, c, ty)
              val ks = argKinds (valOf (tyconKind tc))
            in
              duplicate (span, cls, tc, "cls.inst.once");
              if C.isMatching cls then twin (span, cls, [head], length vs) else ();
              C.addInst {head = T.IsIn (cls, [head]), context = context, arity = length vs, span = span, derived = false,
                         overlap = C.Exclusive};
              instances := !instances @ [{class = cls, heads = [head], kinds = List.take (ks, length vs), context = context,
                                          arity = length vs, decls = getOpt (body, []), module = mid, span = span,
                                          names = List.map (fn v => plain (nameOf v)) vs}]
            end
    in
      List.app (fn {id, ast = A.Module (_, {decls, ...}), ...} => List.app (one id) decls) modules
    end

  (* ---- the tuples' instances (6.1.4, 15.1) ---- *)

  (* Every tuple of 2 to 15 components is an instance of Eq, Ord, Bounded,
     Read and Show (6.1.4) and of Ix (15.1) where its components are. The
     Report's code gives a few and calls the rest similar, which M17's
     overlay is to write (ov.tuples.fifteen); until it does, HsLint adds
     each instance the program does not declare, as derived. *)
  fun tuples () =
    let
      val classes =
        List.filter (fn c => isSome (M.find (!C.classes, T.idKey c)))
          (List.mapPartial (fn (m, n) => Option.map (fn mid => {qual = mid, name = n}) (moduleId m))
             (let val {prelude = p, text, ix, ...} = !names
              in [(p, "Eq"), (p, "Ord"), (p, "Bounded"), (text, "Read"), (text, "Show"), (ix, "Ix")] end))
      fun one (cls, n) =
        let
          val tc = T.builtin (T.tupleName n)
          val head = List.foldl (fn (i, f) => T.TAp (f, T.TGen i)) (T.TCon {id = tc, kind = valOf (tyconKind tc)})
                       (List.tabulate (n, fn i => i))
        in
          case existing (cls, tc) of
            SOME _ => ()
          | NONE => C.addInst {head = T.IsIn (cls, [head]), context = List.tabulate (n, fn i => T.IsIn (cls, [T.TGen i])),
                               arity = n, span = HsSource.noSpan, derived = true, overlap = C.Exclusive}
        end
    in
      List.app (fn c => List.app (fn n => one (c, n)) (List.tabulate (14, fn i => i + 2))) classes
    end

  (* ---- derived instances (4.3.3, 10) ---- *)

  val derivable = ["Eq", "Ord", "Enum", "Bounded", "Show", "Read", "Ix"]

  (* the parameters a class's argument takes, by its kind: 0 for a class of
     types, 1 for one of type constructors; of a class of several
     parameters, its last's, which a deriving gives the data type *)
  fun classTakes (cls : T.id) =
    case List.rev (paramKindsOf cls) of
      k :: _ => let fun go (T.KFun (_, r)) = 1 + go r | go _ = 0 in go k end
    | [] => 0

  (* the types a deriving gives a class before the data type
     (MultiParamTypeClasses), over the head's variables: the type's
     parameters it keeps, `names`, then the others the types name, in
     order (HsKinds.tyVars); with the number of those others. None names
     a parameter of `dropped`, which the class's argument takes *)
  fun classArgsOf (c, tyName, us : A.ty list, names : string list, dropped : string list) =
    let
      val named = List.map (fn v => plain (nameOf v)) (tyVarsOf us)
      fun member (v, vs) = List.exists (fn w => w = v) vs
      val others = List.filter (fn v => not (member (v, names))) named
      val () = case List.find (fn v => member (v, dropped)) others of
                 SOME v => refuse (spanOfName c, "a type the deriving gives `" ^ text c ^ "` names `" ^ v ^ "`, a parameter of `" ^
                                                 tyName ^ "` that its argument takes (cls.derive.anyclass)")
               | NONE => ()
      val all = ListPair.zip (names @ others, List.tabulate (length names + length others, fn i => i))
      fun var (A.Name ({span, ...}, {name, ...})) =
        case List.find (fn (m, _) => m = name) all of
          SOME (_, i) => T.TGen i
        | NONE => refuse (span, "the type variable `" ^ name ^ "` is not a parameter of the deriving (kind.checked)")
    in
      (List.map (convert var) us, length others)
    end

  (* what a derived instance's dictionary is: made by the scheme or as
     DeriveAnyClass's, or a representation's, cast whole (D37): a
     newtype's field's (GND) or a type's written after `via` *)
  datatype reuse = Made | Field | Via of A.ty

  (* how a class is derived (DerivingStrategies): by the scheme, chapter
     10's and DeriveFunctor's (stock), as an instance of no method of its
     own (DeriveAnyClass), or a representation's instance reused
     (GeneralizedNewtypeDeriving for a newtype, DerivingVia); with no
     strategy named, stock where the scheme has the class (but Enum of a
     newtype under GND), else anyclass under DeriveAnyClass, else a
     newtype's by GND, never Functor's without DeriveFunctor.
     HsLint's specification of each name is GHC's users guide (D41):
     exts/deriving_strategies.rst, derive_any_class.rst, deriving_extra.rst
     (DeriveFunctor), standalone_deriving.rst, empty_data_deriving.rst,
     newtype_deriving.rst and deriving_via.rst *)
  fun how (module, strategy, c, isNewtype) =
    let
      val cls = nameOf c
      (* what is derived is a class, not a type (kind.checked) *)
      val () = if isSome (tyconKind cls) andalso not (M.member (!classKinds, T.idKey cls)) then notClass (spanOfName c, cls, text c)
               else ()
      val lang = languageOf module
      val isFunctor = C.isStd cls andalso plain cls = "Functor"
      val functorOn = isFunctor andalso HsLanguage.has (lang, HsLanguage.DeriveFunctor)
      val stock = functorOn orelse (C.isStd cls andalso List.exists (fn n => n = plain cls) derivable)
      val anyOn = HsLanguage.has (lang, HsLanguage.DeriveAnyClass)
      val gndOn = HsLanguage.has (lang, HsLanguage.GeneralizedNewtypeDeriving)
      val byField = gndOn andalso isNewtype
    in
      case strategy of
        SOME A.Stock =>
          if stock then {anyclass = false, functor_ = functorOn, reuse = Made}
          else refuse (spanOfName c, "the stock strategy derives Eq, Ord, Enum, Bounded, Show, Read and Ix, and Functor " ^
                                     "under DeriveFunctor, not `" ^ text c ^ "` (cls.derive.strategy)")
      | SOME A.Anyclass =>
          if anyOn then {anyclass = true, functor_ = false, reuse = Made}
          else refuse (spanOfName c, "the anyclass strategy derives under DeriveAnyClass alone (cls.derive.strategy)")
      | SOME A.Newtype =>
          if byField then {anyclass = false, functor_ = false, reuse = Field}
          else if gndOn then refuse (spanOfName c, "the newtype strategy derives for a newtype alone (cls.derive.newtype)")
          else refuse (spanOfName c, "the newtype strategy derives under GeneralizedNewtypeDeriving alone (cls.derive.strategy)")
      | SOME (A.Via t) =>
          if HsLanguage.has (lang, HsLanguage.DerivingVia) then {anyclass = false, functor_ = false, reuse = Via t}
          else refuse (spanOfName c, "a `via` type derives under DerivingVia alone (cls.derive.via)")
      | NONE =>
          if stock andalso not (byField andalso C.isStd cls andalso plain cls = "Enum") then
            {anyclass = false, functor_ = functorOn, reuse = Made}
          else if anyOn andalso not isFunctor andalso not stock then {anyclass = true, functor_ = false, reuse = Made}
          else if byField andalso not (isFunctor andalso anyOn) then {anyclass = false, functor_ = false, reuse = Field}
          else refuse (spanOfName c, "the class `" ^ text c ^ "` cannot be derived: only Eq, Ord, Enum, Bounded, " ^
                                     "Show, Read and Ix can (cls.derive.user)")
    end

  (* a newtype at t's head unfolded once: given its parameters, to its
     field; given fewer, to its field less the parameters it is not given,
     where the field ends in them and names them nowhere else *)
  fun unfoldNewtype t =
    case T.spine t of
      (T.TCon {id, kind}, args) =>
        (case M.find (!tydefs, T.idKey id) of
           SOME (Data {newtype = true, cons = [k], ...}) =>
             (case M.find (!cons, T.idKey k) of
                SOME {args = [f], ...} =>
                  let
                    val n = length (argKinds kind)
                    val given = length args
                  in
                    if given = n then SOME (T.inst (Vector.fromList args) f)
                    else if given > n then NONE
                    else Option.map (T.inst (Vector.fromList args)) (etaReduce (f, n, n - given))
                  end
              | _ => NONE)
         | _ => NONE)
    | _ => NONE
  (* f over TGen 0 to TGen (n - 1) less its last m arguments, where they are
     TGen (n - m) to TGen (n - 1) and the rest names none of them *)
  and etaReduce (f, n, m) =
    let
      val (h, args) = T.spine f
      val k = length args
      fun gens t = case t of T.TGen i => [i] | T.TAp (a, b) => gens a @ gens b | _ => []
      fun dropped i = i >= n - m
    in
      if k < m then NONE
      else if ListPair.allEq (fn (T.TGen i, j) => i = j | _ => false) (List.drop (args, k - m), List.tabulate (m, fn i => n - m + i))
              andalso not (List.exists (fn t => List.exists dropped (gens t)) (h :: List.take (args, k - m)))
      then SOME (List.foldl (fn (a, g) => T.TAp (g, a)) h (List.take (args, k - m)))
      else NONE
    end

  (* whether a and b have one representation: the same where each newtype
     at a head that differs is unfolded (unfoldNewtype), Coercible without
     roles (D37) *)
  fun sameRepresentation (a, b) =
    let
      fun go (a, b, fuel) =
        fuel > 0 andalso
        (T.same (a, b) orelse
         (let val ((ha, xs), (hb, ys)) = (T.spine a, T.spine b)
          in T.same (ha, hb) andalso length xs = length ys andalso ListPair.all (fn (x, y) => go (x, y, fuel - 1)) (xs, ys) end)
         orelse
         (case unfoldNewtype a of
            SOME a' => go (a', b, fuel - 1)
          | NONE => (case unfoldNewtype b of SOME b' => go (a, b', fuel - 1) | NONE => false)))
    in go (a, b, 50) end

  fun derived (ds : tdecl list, modules : module list) =
    let
      (* what is to be derived: the class, the type constructor, its
         arity and constructors, where; a deriving declaration's context,
         as written (StandaloneDeriving) *)
      fun item {module, strategy, c, us, names = written_names, tycon = id, params, cons = cs', cx, written, newtype} =
        let
          val cls = nameOf c
          val {anyclass, functor_, reuse} = how (module, strategy, c, newtype)
          val reused = case reuse of Made => false | _ => true
          val stock = not anyclass andalso not functor_ andalso not reused
          (* M22: a deriving gives a class as many types as it has
             parameters, those written with it (MultiParamTypeClasses) and
             then the data type *)
          val () = if arityOf cls = length us + 1 then ()
                   else refuse (spanOfName c, "`" ^ text c ^ "` is a class of " ^ Int.toString (arityOf cls) ^ " parameters, " ^
                                              "and the deriving gives it " ^ Int.toString (length us + 1) ^ ": the types " ^
                                              "written with it, then the data type (cls.derive.anyclass)")
          (* DeriveAnyClass's head is the type less the parameters its
             class's argument takes; DeriveFunctor's, less its last *)
          val takes = if anyclass orelse reused then classTakes cls else if functor_ then 1 else 0
          val () = if takes <= length params then ()
                   else refuse (spanOfName c, "`" ^ text c ^ "` takes a type of more parameters than `" ^ plain id ^
                                              "` has (cls.derive.anyclass)")
          val () = case written of
                     SOME (_, n) => if n = length params - takes then ()
                                    else refuse (spanOfName c, "a deriving declaration's type has the class's kind (kind.checked)")
                   | NONE => ()
          val arities = List.map (fn k => #arity (valOf (M.find (!cons, T.idKey (nameOf (#1 (conArgs k)))))))
                          cs'
          val enumeration = not (null arities) andalso List.all (fn a => a = 0) arities
          (* a type of no constructor: by a deriving clause under
             EmptyDataDeriving alone (Haskell 2010's chapter 11, condition
             6, where it is off), by a declaration always *)
          val () =
            if stock andalso null cs' andalso not (isSome written) andalso
               not (HsLanguage.has (languageOf module, HsLanguage.EmptyDataDeriving)) then
              refuse (spanOfName c, "a deriving clause derives for `" ^ plain id ^ "`, a type of no constructor, under " ^
                                    "EmptyDataDeriving alone (der.cond.empty)")
            else ()
          val () =
            case (stock, plain cls) of
              (true, "Enum") => if enumeration then ()
                                else refuse (spanOfName c, "Enum is derived for an enumeration alone (cls.derive.impossible)")
            | (true, "Bounded") => if enumeration orelse length cs' = 1 then ()
                                   else refuse (spanOfName c, "Bounded is derived for an enumeration or a type of one " ^
                                                              "constructor (cls.derive.impossible)")
            | (true, "Ix") => if enumeration orelse length cs' = 1 then ()
                              else refuse (spanOfName c, "Ix is derived for an enumeration or a type of one constructor " ^
                                                         "(cls.derive.impossible)")
            | _ => ()
          (* GND's and DerivingVia's representation, over the head's
             variables: the newtype's field eta reduced, or the `via` type,
             of the type's representation (D37) *)
          val n = length params
          val kept = n - takes
          (* the class's other types, over the kept parameters' names (a
             deriving declaration's, as its type writes them) and then theirs *)
          val keptNames = case written_names of
                            SOME vs => vs
                          | NONE => List.map (fn p => plain (nameOf p)) (List.take (params, kept))
          val (args, extra) = classArgsOf (c, plain id, us, keptNames,
                                           case written_names of
                                             SOME _ => []
                                           | NONE => List.map (fn p => plain (nameOf p)) (List.drop (params, kept)))
          (* the type, its parameters the class's argument takes after the
             variables the class's other types name *)
          fun taken i = T.TGen (kept + extra + i)
          val headTy = List.foldl (fn (t, f) => T.TAp (f, t)) (T.TCon {id = id, kind = getOpt (tyconKind id, T.Star)})
                                  (List.tabulate (kept, T.TGen) @ List.tabulate (takes, taken))
          val rep =
            case reuse of
              Made => NONE
            | Field =>
                (case List.map (fn k => #args (valOf (M.find (!cons, T.idKey (nameOf (#1 (conArgs k))))))) cs' of
                   [[f]] =>
                     (case etaReduce (f, n, takes) of
                        SOME r => SOME r
                      | NONE => refuse (spanOfName c, "`" ^ text c ^ "` cannot be derived for `" ^ plain id ^ "` by its newtype: " ^
                                                      "its field does not end in the parameters the class's argument takes " ^
                                                      "(cls.derive.newtype)"))
                 | _ => refuse (spanOfName c, "the newtype strategy derives for a newtype alone (cls.derive.newtype)"))
            | Via t =>
                let
                  val named = List.map (fn v => plain (nameOf v)) (tyVarsOf us)
                  val byName = ListPair.map (fn (m, i) => (m, T.TGen i))
                                 (keptNames @ List.filter (fn v => not (List.exists (fn w => w = v) keptNames)) named,
                                  List.tabulate (kept + extra, fn i => i))
                  fun var (A.Name ({span, ...}, {name, ...})) =
                    case List.find (fn (m, _) => m = name) byName of
                      SOME (_, t) => t
                    | NONE => refuse (span, "the `via` type names `" ^ name ^ "`, no parameter the instance's head keeps " ^
                                            "(cls.derive.via)")
                  val r = convert var t
                in
                  if sameRepresentation (headTy, List.foldl (fn (t, f) => T.TAp (f, t)) r (List.tabulate (takes, taken)))
                  then SOME r
                  else refuse (spanOfName c, "`" ^ text c ^ "` cannot be derived for `" ^ plain id ^ "` via a type of another " ^
                                             "representation (cls.derive.via)")
                end
          val keptHead = List.foldl (fn (i, f) => T.TAp (f, T.TGen i)) (T.TCon {id = id, kind = getOpt (tyconKind id, T.Star)})
                                    (List.tabulate (kept, fn i => i))
          val () = case rep of
                     SOME r => reps := M.insert (!reps, if null args then T.idKey cls ^ "\t" ^ T.idKey id
                                                        else T.idKey cls ^ "\t" ^ flexKey (T.IsIn (cls, args @ [keptHead])),
                                                 args @ [r])
                   | NONE => ()
        in
          {cls = cls, tycon = id, arity = length params - takes, cx = cx, params = params,
           cons = List.map (fn k => nameOf (#1 (conArgs k))) cs', span = spanOfName c, anyclass = anyclass,
           functor_ = functor_, written = Option.map #1 written, rep = rep, args = args, extra = extra}
        end
      fun clauses (TData {id, deriv, params, cons, cx, module, newtype, ...}) =
            List.concat
              (List.map (fn A.Deriv (_, strategy, _, cs) =>
                           List.map (fn (c, us) => item {module = module, strategy = strategy, c = c, us = us, names = NONE,
                                                         tycon = id, params = params, cons = cons, cx = cx, written = NONE,
                                                         newtype = newtype})
                             cs)
                 deriv)
        | clauses _ = []
      (* a deriving declaration: by the scheme for a data type of these
         modules, as anyclass's for any type *)
      fun declaration mid (A.D ({span, ...}, A.DDeriving (strategy, cx, c, us, ty))) =
            let
              val {cls, tc, vs, context, ...} =
                instanceHeadAt (case List.rev (paramKinds c) of k :: _ => k | [] => classKind c, span, cx, c, ty)
              val names = List.map (fn v => plain (nameOf v)) vs
            in
              case List.find (fn TData {id, ...} => T.idKey id = T.idKey tc | _ => false) ds of
                SOME (TData {params, cons, cx = dcx, newtype, ...}) =>
                  [item {module = mid, strategy = strategy, c = c, us = us, names = SOME names, tycon = tc, params = params,
                         cons = cons, cx = dcx, written = SOME (context, length vs), newtype = newtype}]
              | _ =>
                  case how (mid, strategy, c, false) of
                    {anyclass = true, ...} =>
                      let
                        val () = if arityOf cls = length us + 1 then ()
                                 else refuse (spanOfName c, "`" ^ text c ^ "` is a class of " ^ Int.toString (arityOf cls) ^
                                                            " parameters, and the deriving gives it " ^
                                                            Int.toString (length us + 1) ^ ": the types written with it, " ^
                                                            "then the data type (cls.derive.anyclass)")
                        val (args, extra) = classArgsOf (c, plain tc, us, names, [])
                      in
                        [{cls = cls, tycon = tc, arity = length vs, cx = NONE, params = [], cons = [], span = spanOfName c,
                          anyclass = true, functor_ = false, written = SOME context, rep = NONE, args = args, extra = extra}]
                      end
                  | _ => refuse (spanOfName c, "a deriving declaration derives by the scheme for a data type of the " ^
                                               "program's alone (cls.derive.standalone)")
            end
        | declaration _ _ = []
      val todo = Vector.fromList (List.concat (List.map clauses ds) @
                                  List.concat (List.map (fn {id, ast = A.Module (_, {decls, ...}), ...} : module =>
                                                            List.concat (List.map (declaration id) decls))
                                                 modules))
      val n = Vector.length todo
      val contexts = Array.array (n, [] : T.pred list)
      val writtenInsts = !C.insts
      val writtenAdded = !C.added
      val writtenHeads = !C.heads
      fun headOf {tycon, arity, ...} =
        let val k = getOpt (tyconKind tycon, T.Star)
        in List.foldl (fn (i, f) => T.TAp (f, T.TGen i)) (T.TCon {id = tycon, kind = k}) (List.tabulate (arity, fn i => i)) end
      (* the head's types: the class's others, then the data type's *)
      fun headsOf (d as {args, ...}) = args @ [headOf d]
      fun install () =
        (C.insts := writtenInsts;
         C.added := writtenAdded;
         C.heads := writtenHeads;
         Vector.appi (fn (i, d as {cls, arity, extra, span, written, ...}) =>
                        C.addInst {head = T.IsIn (cls, headsOf d), context = getOpt (written, Array.sub (contexts, i)),
                                   arity = arity + extra, span = span, derived = true, overlap = C.Exclusive})
           todo)
      (* the least context: each field's type in the class, with the data
         type's own context (10.1's cx), reduced to predicates on the
         type's variables (dec.ctx.derive.simple) *)
      fun contextOf {cls, tycon, arity, cons = ks, span, cx, params, anyclass, functor_, rep, args, extra, ...} =
        let
          val kinds = List.take (argKinds (getOpt (tyconKind tycon, T.Star)), arity)
          val vs = List.map T.newTVar kinds
          (* the variables the class's other types name besides *)
          val others = List.tabulate (extra, fn _ => T.newTVar T.Star)
          val ts = Vector.fromList (vs @ others)
          (* the fields' types, at the variables; none for DeriveAnyClass,
             whose head may take fewer variables than the fields name *)
          val fieldTys = if anyclass orelse functor_ orelse isSome rep then []
                         else List.concat (List.map (fn k => List.map (T.inst ts) (#args (valOf (M.find (!cons, T.idKey k))))) ks)
          (* Functor's: each field at the variables and the last parameter,
             and Functor of each type whose last argument holds it, where fmap
             reaches it: no argument but the last, no function's argument *)
          val functorNeeds =
            if not functor_ then []
            else
              let
                val lastVar = T.newTVar T.Star
                val all = Vector.fromList (vs @ [lastVar])
                fun isLast t = case (T.prune t, T.prune lastVar) of (T.TVar v, T.TVar w) => T.tvEq (v, w) | _ => false
                fun occ t = isLast t orelse (case T.prune t of T.TAp (a, b) => occ a orelse occ b | _ => false)
                fun spine (t, args) = case T.prune t of T.TAp (f, a) => spine (f, a :: args) | h => (h, args)
                fun unreachable () =
                  refuse (span, "`Functor` cannot be derived for `" ^ plain tycon ^ "`: its last parameter stands where fmap " ^
                                "cannot reach it (cls.derive.functor)")
                fun walk t =
                  if not (occ t) orelse isLast t then []
                  else
                    case spine (t, []) of
                      (T.TCon {id = {qual = "", name = "(->)"}, ...}, [a, b]) => if occ a then unreachable () else walk b
                    | (h as T.TCon {id = {qual = "", name}, ...}, args) =>
                        if String.isPrefix "(," name then List.concat (List.map walk args) else applied (h, args)
                    | (h, args as _ :: _) => applied (h, args)
                    | _ => unreachable ()
                and applied (h, args) =
                  let val init = List.take (args, length args - 1)
                  in
                    if List.exists occ init then unreachable ()
                    else T.IsIn (cls, [List.foldl (fn (a, f) => T.TAp (f, a)) h init]) :: walk (List.last args)
                  end
              in
                List.concat (List.map (fn k => List.concat (List.map (walk o T.inst all) (#args (valOf (M.find (!cons, T.idKey k))))))
                                      ks)
              end
          (* the instance's head at the fresh variables; with the class's
             other types before it, its types *)
          val head = List.foldl (fn (v, f) => T.TAp (f, v)) (T.TCon {id = tycon, kind = getOpt (tyconKind tycon, T.Star)}) vs
          val heads = List.map (T.inst ts) args @ [head]
          (* a predicate with the type's variables as its parameters, a, b *)
          fun shown (T.IsIn (d, ts)) =
            T.showPred (T.IsIn (d, List.map (abstract (List.mapPartial (fn T.TVar v => SOME v | _ => NONE) (vs @ others))) ts))
          (* the data declaration's own context, cx of 10.1's
             `instance (cx, cx') => C (T u1 ... uk)` *)
          val byName = ListPair.map (fn (p, v) => (plain (nameOf p), v)) (params, vs)
          fun var (A.Name ({span, ...}, {name, ...})) =
            case List.find (fn (m, _) => m = name) byName of
              SOME (_, t) => t
            | NONE => refuse (span, "the type variable `" ^ name ^ "` is not a parameter of the declaration " ^
                                    "(dec.data.vars.ctx)")
          val dataCtx = if isSome rep then [] else List.map (fn (c, ts) => T.IsIn (nameOf c, List.map (convert var) ts)) (predsOf cx)
          (* DefaultSignatures: what the defaults' own contexts need of the
             class's variable alone, at the head, which the instance takes
             (GHC infers DeriveAnyClass's context from them) *)
          fun ofClassVar t = case t of T.TGen i => i < length heads | T.TAp (a, b) => ofClassVar a andalso ofClassVar b | _ => true
          val defaultNeeds =
            if not anyclass then []
            else
              M.foldli (fn (k, {class, scheme = T.Forall (_, (_ :: preds, _)), ...} : method, acc) =>
                            if String.isSuffix " default" k andalso T.idEq (class, cls) then
                              acc @ List.mapPartial (fn p as T.IsIn (_, us) =>
                                                        if List.all ofClassVar us then SOME (T.instPred (Vector.fromList heads) p)
                                                        else NONE)
                                                    preds
                            else acc
                        | (_, _, acc) => acc)
                [] (!methods)
          (* what must hold: each field's type in the class (10.1); for
             DeriveAnyClass, the class's superclasses at the head and what
             the defaults need, as GHC infers it; for a representation's
             dictionary (GND, DerivingVia), the class at the representation *)
          val needed = if anyclass then (if null args then List.map (fn s => T.IsIn (s, [head])) (C.supers cls)
                                         else List.map #1 (C.superPreds (T.IsIn (cls, heads)))) @ defaultNeeds
                       else if isSome rep then [T.IsIn (cls, List.map (T.inst ts) args @ [T.inst ts (valOf rep)])]
                       else if functor_ then functorNeeds @ dataCtx
                       else List.map (fn t => T.IsIn (cls, [t])) fieldTys @ dataCtx
          val reduced = C.reduce needed
                        handle C.NoInstance p =>
                                 refuse (span, "`" ^ plain cls ^ "` cannot be derived for `" ^ plain tycon ^ "`: no instance " ^
                                               shown p ^ " (cls.derive.impossible)")
                             | C.Overlap (p, _) =>
                                 refuse (span, "`" ^ plain cls ^ "` cannot be derived for `" ^ plain tycon ^ "`: instances overlap at " ^
                                               shown p)
                             | C.Deep p =>
                                 refuse (span, "`" ^ plain cls ^ "` cannot be derived for `" ^ plain tycon ^ "`: the instances' " ^
                                               "contexts do not end at " ^ shown p)
          fun position (v, i, []) = NONE
            | position (v, i, t :: rest) =
                (case T.prune t of T.TVar w => if T.tvEq (v, w) then SOME i else position (v, i + 1, rest) | _ => position (v, i + 1, rest))
          fun simple (p as T.IsIn (d, ts)) =
            case List.map T.prune ts of
              [T.TVar v] => (case position (v, 0, vs @ others) of
                               SOME i => (T.idKey d ^ "/" ^ Int.toString i, T.IsIn (d, [T.TGen i]))
                             | NONE => refuse (span, "a derived context of a variable not the type's"))
            | us =>
                (* of a class of several parameters, each a variable *)
                let val is = List.map (fn T.TVar v => position (v, 0, vs @ others) | _ => NONE) us
                in
                  if length us > 1 andalso List.all isSome is then
                    (T.idKey d ^ "/" ^ String.concatWith "," (List.map (Int.toString o valOf) is),
                     T.IsIn (d, List.map (T.TGen o valOf) is))
                  else refuse (span, "the derived instance of `" ^ plain cls ^ "` for `" ^ plain tycon ^ "` would need the " ^
                                     "context " ^ shown p ^ ", which is not simple (dec.ctx.derive.simple)")
                end
          val keyed = List.map simple reduced
          val sorted = List.foldl (fn ((k, p), acc) =>
                                     if List.exists (fn (k', _) => k' = k) acc then acc
                                     else let
                                            fun ins [] = [(k, p)]
                                              | ins ((x as (k', _)) :: rest) = if String.< (k, k') then (k, p) :: x :: rest
                                                                               else x :: ins rest
                                          in ins acc end)
                         [] keyed
        in
          List.map #2 sorted
        end
      fun sameCtx (a, b) = length a = length b andalso ListPair.all T.predEq (a, b)
      fun loop () =
        let
          val () = install ()
          val changed = ref false
          val () =
            Vector.appi (fn (i, d as {written, ...}) =>
                           if isSome written then ()
                           else
                             let val c = contextOf d
                             in if sameCtx (c, Array.sub (contexts, i)) then () else (Array.update (contexts, i, c); changed := true) end)
              todo
        in
          if !changed then loop () else ()
        end
      (* a deriving declaration's context gives what the scheme's would:
         each predicate of the least context, by the written one *)
      fun gives (d as {written = SOME ctx, anyclass = false, cls, tycon, span, arity, extra, ...}) =
            let
              val kinds = List.take (argKinds (getOpt (tyconKind tycon, T.Star)), arity) handle Subscript => []
              val ts = Vector.fromList (List.map T.newTVar (kinds @ List.tabulate (arity + extra - length kinds, fn _ => T.Star)))
              val given = List.map (T.instPred ts) ctx
            in
              List.app (fn p => if C.entail given (T.instPred ts p) then ()
                                else refuse (span, "the deriving declaration of `" ^ plain cls ^ "` for `" ^ plain tycon ^
                                                   "` needs " ^ T.showPred p ^ " in its context, which the fields need " ^
                                                   "(cls.derive.standalone)"))
                (contextOf d)
            end
        | gives _ = ()
    in
      (* a derived instance beside a written one (cls.derive.explicit.also),
         or a declaration's beside another (cls.inst.once) *)
      Vector.app (fn d as {cls, tycon, span, written, args, arity, extra, ...} =>
                    if null args then
                      (duplicate (span, cls, tycon, if isSome written then "cls.inst.once" else "cls.derive.explicit.also");
                       C.addInst {head = T.IsIn (cls, [T.TCon {id = tycon, kind = T.Star}]), context = [], arity = 0,
                                  span = span, derived = true, overlap = C.Exclusive})
                    (* MultiParamTypeClasses: another instance whose head is the
                       same, its variables apart (cls.inst.once) *)
                    else twin (span, cls, headsOf d, arity + extra))
        todo;
      loop ();
      Vector.app gives todo
    end

  (* ---- every instance's superclasses (4.3.2, cls.inst.super) ---- *)

  fun superclasses (checked : C.inst -> bool) =
    M.foldli
      (fn (_, is, ()) =>
         List.app
           (fn i as {head = p as T.IsIn (cls, hs), context, arity, span, derived, ...} =>
              if not (checked i) then ()
              else
              let
                val kinds = case headTycon p of
                              SOME tc => (List.take (argKinds (getOpt (tyconKind tc, T.Star)), arity) handle Subscript => [])
                            | NONE => []
                val ts = Vector.fromList (List.map T.newTVar (kinds @ List.tabulate (arity - length kinds, fn _ => T.Star)))
                val p' = T.instPred ts p
                val ctx = List.map (T.instPred ts) context
              in
                (* M22: each superclass's predicate, of a class of several
                   parameters too *)
                List.app (fn (sp as T.IsIn (s, _), _) =>
                            if C.entail ctx sp then ()
                            else refuse (span, "the " ^ (if derived then "derived " else "") ^ "instance of `" ^ plain cls ^
                                               "` for " ^ String.concatWith " " (List.map T.showTy hs) ^
                                               " needs an instance of its superclass `" ^ plain s ^
                                               "` whose context its own implies (cls.inst.super)"))
                  (C.superPreds p')
              end)
           is)
      () (C.addedBy checked)

  (* ---- default declarations (4.3.4) ---- *)

  (* a module's: under OverloadedStrings with no declaration, String after
     4.3.4's two (GHC's rule, M22c) *)
  fun defaultsOf mid =
    case M.find (!defaults, mid) of
      SOME ts => ts
    | NONE =>
        [preludeTy "Integer", preludeTy "Double"] @
        (if HsLanguage.has (languageOf mid, HsLanguage.OverloadedStrings) then [tString ()] else [])

  fun defaultDecls (modules : module list) =
    List.app
      (fn {id = mid, ast = A.Module (_, {decls, ...}), ...} =>
         let
           val ds = List.mapPartial (fn A.D ({span, ...}, A.DDefault ts) => SOME (span, ts) | _ => NONE) decls
           fun ty t =
             let
               val {vars, ty = t', ...} = typeSig {fixed = [], context = NONE, ty = t, span = A.spanOfTy t}
               val () = if null vars then () else refuse (A.spanOfTy t, "a default type has no type variable (def.decl)")
               val num = preludeId "Num"
               (* under OverloadedStrings, Num or IsString (GHC's rule, M22c) *)
               val classes =
                 num :: (if HsLanguage.has (languageOf mid, HsLanguage.OverloadedStrings)
                         then [{qual = libraryId "Data.String", name = "IsString"}] else [])
               val what = if length classes > 1 then "Num or of IsString" else "Num"
               (* whether Num t' (or IsString t') holds by the instances `scope` takes *)
               fun holds scope =
                 let val was = !C.inScope
                 in
                   (C.inScope := scope;
                    List.exists (fn c => C.entail [] (T.IsIn (c, [t']))) classes
                    before C.inScope := was)
                   handle e => (C.inScope := was; raise e)
                 end
             in
               (* 5.4: by the instances in scope in the module, a chain of
                  its imports reaching theirs *)
               if holds (fn i => reaches (mid, moduleOfInst i)) then t'
               else if holds (fn _ => true) then
                 refuse (A.spanOfTy t, "a default type is an instance of " ^ what ^ " where its declaration is, and the " ^
                                       "instance of " ^ T.showTy t' ^ " is not in scope there (def.decl.num)")
               else refuse (A.spanOfTy t, "a default type is an instance of " ^ what ^ ", and " ^ T.showTy t' ^
                                          " is not (def.decl.num)")
             end
         in
           case ds of
             [] => ()
           | [(_, ts)] => defaults := M.insert (!defaults, mid, List.map ty ts)
           | _ :: (span, _) :: _ => refuse (span, "a second default declaration in one module (def.one.permodule)")
         end)
      modules

  (* ---- the program's declarations ---- *)

  (* What the environment holds, with its classes and instances: kept
     with the inference of the library's modules for the programs of a
     saved world (`more`) *)
  type saved = {tydefs : tydef M.map, cons : con M.map, fields : field M.map, methods : method M.map,
                classKinds : T.kind M.map, defaults : T.ty list M.map, instances : instance list,
                classDecls : classDecl list, prelude : string, programModules : bool M.map,
                classes : C.class M.map, insts : C.inst list M.map, heads : C.inst M.map, numId : T.id option,
                imports : string list M.map, fileModule : string M.map}

  fun save () : saved =
    {tydefs = !tydefs, cons = !cons, fields = !fields, methods = !methods, classKinds = !classKinds,
     defaults = !defaults, instances = !instances, classDecls = !classDecls, prelude = !prelude,
     programModules = !programModules, classes = !C.classes, insts = !C.insts, heads = !C.heads, numId = !C.numId,
     imports = !imports, fileModule = !fileModule}

  fun restore (s : saved) =
    (tydefs := #tydefs s; cons := #cons s; fields := #fields s; methods := #methods s; classKinds := #classKinds s;
     defaults := #defaults s; instances := #instances s; classDecls := #classDecls s; prelude := #prelude s;
     programModules := #programModules s; C.classes := #classes s; C.insts := #insts s; C.added := []; C.heads := #heads s; C.numId := #numId s;
     imports := #imports s; fileModule := #fileModule s; closures := M.empty)

  (* the module of a key, `QUAL NAME` *)
  fun qualOf (k : string) = case CharVector.findi (fn (_, c) => c = #" ") k of SOME (i, _) => String.substring (k, 0, i)
                                                                          | NONE => ""

  (* `ownFold f init (m, ids)`: `M.foldli f init m` over the keys of `m`,
     `QUAL NAME`, whose QUAL is one of `ids`, in the same order, at the
     cost of those keys and not of every key: a unit's own, beside those
     of all the units before it (build-cache-issues.md, issue 39) *)
  fun ownFold f init (m, ids : string list) =
    let
      fun distinct (x :: (rest as y :: _)) = if x = y then distinct rest else x :: distinct rest
        | distinct xs = xs
    in
      List.foldl (fn (p, acc) => foldPrefix f acc (m, p)) init (distinct (T.sortStrings (List.map (fn i => i ^ " ") ids)))
    end

  (* `part (ids, files, fromNothing)`: what the environment holds of the
     modules `ids`, whose files are `files`: a unit's own, beside the units
     before it; the unit built from nothing also has the Prelude's identity
     and HsLint's own instances, of no file. Each found where it is kept,
     by its module's keys, its file, or among the instances added since
     the units before were restored *)
  fun part (ids : string list, files : string list, fromNothing : bool) : saved =
    let
      fun mine q = List.exists (fn i => i = q) ids
      fun keyed m = ownFold (fn (k, v, acc) => M.insert (acc, k, v)) M.empty (m, ids)
      fun byModule m = List.foldl (fn (i, acc) => case M.find (m, i) of SOME v => M.insert (acc, i, v) | NONE => acc) M.empty ids
      fun ofFile ({span = {file, ...}, ...} : C.inst) =
        if file = "" then fromNothing else List.exists (fn f => f = file) files
      val insts = C.addedBy ofFile
    in
      {tydefs = keyed (!tydefs), cons = keyed (!cons), fields = keyed (!fields), methods = keyed (!methods),
       classKinds = keyed (!classKinds), defaults = byModule (!defaults),
       instances = List.filter (fn {module, ...} : instance => mine module) (!instances),
       classDecls = List.filter (fn {module, ...} : classDecl => mine module) (!classDecls),
       prelude = if fromNothing then !prelude else "",
       programModules = byModule (!programModules),
       classes = keyed (!C.classes),
       insts = insts,
       heads = C.headsOf insts,
       numId = if fromNothing then !C.numId else NONE,
       imports = byModule (!imports),
       fileModule = List.foldl (fn (f, acc) => case M.find (!fileModule, f) of
                                                 SOME m => if mine m then M.insert (acc, f, m) else acc
                                               | NONE => acc)
                      M.empty files}
    end

  (* parts put together, in order: a key of a later part wins, lists are
     appended, the instances of one class the earlier part's first. The
     first part's maps are the start, the later parts' put into them, so
     that a driver that joins a unit's part onto what it joined before pays
     for the unit's part, not again for all before it
     (build-cache-issues.md, issue 39) *)
  fun join (parts : saved list) : saved =
    let
      fun union f =
        case parts of
          [] => M.empty
        | p :: ps => List.foldl (fn (q, m) => M.foldli (fn (k, v, m) => M.insert (m, k, v)) m (f q)) (f p) ps
      val insts =
        case parts of
          [] => M.empty
        | p :: ps => List.foldl (fn (q, m) => M.foldli (fn (k, is, m) => M.insert (m, k, getOpt (M.find (m, k), []) @ is))
                                                m (#insts q))
                       (#insts p) ps
      val classes = union #classes
      val heads = union #heads
      val prelude = case List.find (fn p => #prelude p <> "") parts of SOME p => #prelude p | NONE => ""
    in
      {tydefs = union #tydefs, cons = union #cons, fields = union #fields, methods = union #methods,
       classKinds = union #classKinds, defaults = union #defaults,
       instances = List.concat (List.map #instances parts), classDecls = List.concat (List.map #classDecls parts),
       prelude = prelude, programModules = union #programModules, classes = classes, insts = insts, heads = heads,
       imports = union #imports, fileModule = union #fileModule,
       numId = let val num = {qual = if prelude = "" then libraryId (#prelude (!names)) else prelude, name = "Num"} : T.id
               in if M.member (classes, T.idKey num) then SOME num else NONE end}
    end

  (* `build modules` is the environment of `modules`, from nothing;
     `more modules`, of `modules` beside what the environment holds, the
     modules they import among it *)
  fun build (modules : module list) =
    let
      val () = reset ()
      val () =
        prelude :=
          (case List.find (fn {id, ...} => HsModules.moduleName id = "Prelude") modules of
             SOME {id, ...} => id
           | NONE => libraryId (#prelude (!names)))
    in
      extend (modules, true)
    end

  and more (modules : module list) = extend (modules, false)

  and extend (modules : module list, whole : bool) =
    let
      val () = List.app (fn {id, ...} => programModules := M.insert (!programModules, id, true)) modules
      val () = List.app (fn {id, language, ...} : module => languages := M.insert (!languages, id, language)) modules
      (* the modules each imports, by the names it writes, the Prelude's
         implicit import with them, and each module's file *)
      val () =
        List.app
          (fn {id, ast = A.Module ({span, ...}, {imports = is, ...}), language, ...} : module =>
             let
               val named = List.map (fn A.Import (_, {module = A.Name (_, {name, ...}), ...}) => name) is
               val ids = List.mapPartial moduleId named
               val implicit = HsModules.moduleName id <> "Prelude" andalso not (List.exists (fn n => n = "Prelude") named)
               (* OverloadedStrings' implicit import of Data.String (M22c) *)
               val strings = if HsLanguage.has (language, HsLanguage.OverloadedStrings) then [libraryId "Data.String"] else []
             in
               imports := M.insert (!imports, id, (if implicit then ids @ [!prelude] else ids) @ strings);
               closures := M.empty;
               fileModule := M.insert (!fileModule, #file span, id)
             end)
          modules
      val ds = collect modules
      val () = inferKinds (Vector.fromList ds)
      val () = synonyms ds
      val () = datatypes ds
      val () = classes ds
      (* M23: the instances' checks improve where a class has dependencies *)
      val () = C.noteDependent ()
      val () = if M.member (!C.classes, T.idKey (preludeId "Num")) then C.numId := SOME (preludeId "Num") else ()
      val () = written modules
      val () = tuples ()
      val () = derived (ds, modules)
      (* the instances of these modules: those of the modules before them
         were checked with them *)
      val files = List.map (fn {ast = A.Module ({span, ...}, _), ...} : module => #file span) modules
      val () = superclasses (fn {span = {file, ...}, ...} : C.inst =>
                               if file = "" then whole else List.exists (fn f => f = file) files)
    in
      defaultDecls modules
    end
end
