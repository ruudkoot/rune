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
  structure M = HsStringMap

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

  (* a written instance, for its methods: the class, the instance's type
     and context over generic variables, its bindings and module *)
  type instance = {class : T.id, head : T.ty, context : T.pred list, arity : int, decls : A.decl list,
                   module : string, span : HsSource.span}

  (* a class declaration, for its default methods *)
  type classDecl = {class : T.id, decls : A.decl list, module : string}

  val tydefs : tydef M.map ref = ref M.empty
  val cons : con M.map ref = ref M.empty
  val fields : field M.map ref = ref M.empty
  val methods : method M.map ref = ref M.empty
  val classKinds : T.kind M.map ref = ref M.empty
  val defaults : T.ty list M.map ref = ref M.empty
  val instances : instance list ref = ref []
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

  (* each module's imports, the Prelude's implicit one among them, and the
     module of each file: 5.4's scope of instances (R26) *)
  val imports : string list M.map ref = ref M.empty
  val fileModule : string M.map ref = ref M.empty
  (* what `reaches` found, by `M\tN` *)
  val closures : bool M.map ref = ref M.empty

  fun reset () =
    (tydefs := M.empty; cons := M.empty; fields := M.empty; methods := M.empty; classKinds := M.empty;
     defaults := M.empty; instances := []; classDecls := []; prelude := ""; programModules := M.empty;
     languages := M.empty; imports := M.empty; fileModule := M.empty; closures := M.empty;
     C.reset ())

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

  (* a type constructor of the Prelude, by its name: `Char`, `Bool` *)
  fun preludeTy name =
    let val q = preludeId name
    in T.TCon {id = q, kind = getOpt (tyconKind q, T.Star)} end

  (* the expansion of a nullary synonym of the Prelude, `String` *)
  fun tString () = T.list (preludeTy "Char")

  (* ---- types of the source ---- *)

  fun strip (A.T (_, A.TParen t)) = strip t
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
    | A.TVar _ => acc

  (* a context's predicates: each class with its type *)
  fun predsOf (cx : A.ty option) : (A.name * A.ty) list =
    let
      fun one t =
        case tySpine t of
          (A.T (_, A.TCon c), [arg]) => (c, arg)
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

  (* `convert vars t`: the type `t` with its variables as `vars` gives
     them and its synonyms expanded; a synonym is applied to all its
     arguments (4.2.2, dec.type.partial) *)
  fun convert (vars : A.name -> T.ty) (t : A.ty) : T.ty =
    let
      fun go t =
        let val (h, args) = tySpine t
        in
          case h of
            A.T ({span, ...}, A.TCon (n as A.Name (_, q))) =>
              (case M.find (!tydefs, T.idKey q) of
                 SOME (Synonym {arity, rhs, ...}) =>
                   if length args < arity then
                     refuse (span, "the type synonym `" ^ text n ^ "` takes " ^ Int.toString arity ^
                                   " arguments and is given " ^ Int.toString (length args) ^ " (dec.type.partial)")
                   else
                     let
                       val ts = Vector.fromList (List.map go (List.take (args, arity)))
                     in
                       List.foldl (fn (a, f) => T.TAp (f, go a)) (T.inst ts rhs) (List.drop (args, arity))
                     end
               | _ =>
                   let
                     val k = case tyconKind q of
                               SOME k => k
                             | NONE => refuse (span, "the type constructor `" ^ text n ^ "` is not defined")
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
                  | _ => refuse (A.spanOfTy h, "a type of a form HsLint does not know")
              in
                List.foldl (fn (a, f) => T.TAp (f, go a)) hd args
              end
        end
    in
      go t
    end

  (* the kind a class's variable has *)
  fun classKind (n as A.Name ({span, ...}, q)) =
    case M.find (!classKinds, T.idKey q) of
      SOME k => k
    | NONE => refuse (span, "`" ^ text n ^ "` is not a class")

  (* `typeSig {fixed, context, ty, span}`: a type signature's variables,
     each with a fresh variable of the kind its use gives it, those of
     `fixed` (a class's variable) as given, then its predicates and type.
     The type has kind `*`; a predicate's type its class's kind. *)
  fun typeSig {fixed : (string * T.ty) list, context : A.ty option, ty : A.ty, span : HsSource.span} =
    let
      val kinds : (string * K.ikind) list ref =
        ref (List.map (fn (n, t) => (n, K.fromKind (T.kindOf t))) fixed)
      fun var (A.Name (_, {name, ...})) =
        case List.find (fn (n, _) => n = name) (!kinds) of
          SOME (_, k) => k
        | NONE => let val k = K.fresh () in kinds := !kinds @ [(name, k)]; k end
      fun con q =
        case tyconKind q of
          SOME k => K.fromKind k
        | NONE => refuse (span, "the type constructor `" ^ A.nameText q ^ "` is not defined")
      val infer = K.infer {con = con, var = var}
      val () = K.unify (infer ty, K.KStar)
               handle K.Mismatch => refuse (A.spanOfTy ty, "a signature's type has kind *, and this one has kind " ^
                                                            K.show (infer ty) ^ " (kind.sig.star)")
      val preds = predsOf context
      val () =
        List.app (fn (c, t) =>
                    K.unify (infer t, K.fromKind (classKind c))
                    handle K.Mismatch => refuse (A.spanOfTy t, "the class `" ^ text c ^ "` is of types of kind " ^
                                                               T.showKind (classKind c) ^ " (kind.checked)"))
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
      val ps = List.map (fn (c, t) => T.IsIn (nameOf c, [convert look t])) preds
      val t = convert look ty
      (* a variable of the context that the type does not mention makes the
         type ambiguous (4.1.4, 4.3.4) *)
      val () =
        List.app (fn v => if T.occurs (v, t) then ()
                          else refuse (span, "the context of a signature constrains a type variable its type does not " ^
                                             "mention, an ambiguous type (ty.sem.form, def.ambig.def_written)"))
          (T.predTvs ps)
      val own = List.mapPartial (fn (n, t) => if List.exists (fn (m, _) => m = n) fixed then NONE
                                              else case T.prune t of T.TVar v => SOME v | _ => NONE) vars
    in
      {vars = own, preds = ps, ty = t}
    end

  (* the scheme of a signature, over all its variables *)
  fun sigScheme {context, ty, span} =
    let val {vars, preds, ty = t} = typeSig {fixed = [], context = context, ty = ty, span = span}
    in T.quantify (vars, (preds, t)) end

  (* ---- the declarations of type constructors and classes ---- *)

  datatype tdecl =
      TData of {id : T.id, cx : A.ty option, params : A.name list, sigs : A.kind option list, cons : A.constr list,
                deriv : A.deriv list, newtype : bool, module : string, span : HsSource.span}
    | TSyn of {id : T.id, params : A.name list, sigs : A.kind option list, rhs : A.ty, module : string,
               span : HsSource.span}
    | TClass of {id : T.id, cx : A.ty option, var : A.name, varSig : A.kind option, decls : A.decl list, module : string,
                 span : HsSource.span}

  fun tdeclId (TData {id, ...}) = id
    | tdeclId (TSyn {id, ...}) = id
    | tdeclId (TClass {id, ...}) = id

  fun conArgs (A.C (_, x)) =
    case x of
      A.CPlain (k, args) => (k, List.map (fn (s, t) => (NONE, s, t)) args)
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
                 | A.DClass (cx, n, v, body) =>
                     SOME (TClass {id = nameOf n, cx = cx, var = A.binderName v, varSig = A.binderKind v,
                                   decls = getOpt (body, []), module = mid, span = span})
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
      val n = Vector.length ds
      val index = Vector.foldli (fn (i, d, m) => M.insert (m, T.idKey (tdeclId d), i)) M.empty ds
      fun succs i =
        List.mapPartial (fn q => M.find (index, T.idKey q)) (tdeclNames (Vector.sub (ds, i)))
      val groups = HsLintScc.groups (n, succs)
      fun group members =
        let
          val vars = List.map (fn i => (i, K.fresh ())) members
          fun own q =
            case M.find (index, T.idKey q) of
              SOME i => (case List.find (fn (j, _) => j = i) vars of SOME (_, k) => SOME k | NONE => NONE)
            | NONE => NONE
          fun con q =
            case own q of
              SOME k => k
            | NONE => (case tyconKind q of
                         SOME k => K.fromKind k
                       | NONE => K.fresh ())
          fun clsKind (c as A.Name ({span, ...}, q)) =
            case own q of
              SOME k => k
            | NONE => (case M.find (!classKinds, T.idKey q) of
                         SOME k => K.fromKind k
                       | NONE => refuse (span, "`" ^ text c ^ "` is not a class"))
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
            List.app (fn (c, t) => want (infer, t, clsKind c, "the class `" ^ text c ^ "` is of types of another kind " ^
                                                             "(kind.checked)"))
              (predsOf cx)
          fun one (i, k) =
            case Vector.sub (ds, i) of
              TData {params, sigs, cx, cons = cs, ...} =>
                let
                  val () = distinct ("dec.data.vars.distinct", params)
                  val (ks, var) = env (params, sigs)
                  val infer = K.infer {con = con, var = var}
                in
                  context (infer, cx);
                  List.app (fn c => List.app (fn (_, _, t) => want (infer, t, K.KStar, "a field's type has kind * (kind.checked)"))
                                      (#2 (conArgs c)))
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
            | TClass {var = v, varSig, cx, decls, span, ...} =>
                let
                  val name = plain (nameOf v)
                  val () = case varSig of
                             SOME s => (K.unify (k, K.ofAst s)
                                        handle K.Mismatch => refuse (span, "a class of one kind is used at another " ^
                                                                           "(kind.consistent)"))
                           | NONE => ()
                  fun var (A.Name ({span, ...}, {name = m, ...})) =
                    if m = name then k else refuse (span, "the type variable `" ^ m ^ "` is not the class's (cls.class.super.onlyvar)")
                  val () = context (K.infer {con = con, var = var}, cx)
                in
                  List.app
                    (fn (_, c, t, _) =>
                       let
                         val ks = ref [(name, k)]
                         fun var' (A.Name (_, {name = m, ...})) =
                           case List.find (fn (x, _) => x = m) (!ks) of
                             SOME (_, kk) => kk
                           | NONE => let val kk = K.fresh () in ks := !ks @ [(m, kk)]; kk end
                         val infer = K.infer {con = con, var = var'}
                       in
                         want (infer, t, K.KStar, "a method's type has kind * (kind.sig.star)");
                         context (infer, c)
                       end)
                    (sigsOf decls)
                end
        in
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
              val gens = List.tabulate (length params, fn j => (plain (nameOf (List.nth (params, j))), T.TGen j))
              fun var (A.Name ({span, ...}, {name, ...})) =
                case List.find (fn (m, _) => m = name) gens of
                  SOME (_, t) => t
                | NONE => refuse (span, "the type variable `" ^ name ^ "` is not a parameter of the synonym (dec.type.vars.scope)")
              val t = convert var rhs
            in
              case M.find (!tydefs, T.idKey id) of
                SOME (Synonym {kind, arity, ...}) =>
                  tydefs := M.insert (!tydefs, T.idKey id, Synonym {kind = kind, arity = arity, rhs = t})
              | _ => ()
            end
        | _ => ()
    in
      List.app
        (fn [i] =>
              if HsLintScc.selfLoop succs i then
                (case Vector.sub (syns, i) of
                   TSyn {span, id, ...} => refuse (span, "the type synonym `" ^ plain id ^ "` is defined by itself (dec.type.rec.self)")
                 | _ => ())
              else one i
          | group =>
              case Vector.sub (syns, hd group) of
                TSyn {span, ...} => refuse (span, "type synonyms defined by one another (dec.type.rec.mutual)")
              | _ => ())
        (HsLintScc.groups (n, succs))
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
        | t' => t'
    in
      go t
    end

  fun argKinds (T.KFun (a, b)) = a :: argKinds b
    | argKinds T.Star = []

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
              val context = List.map (fn (c, t) => T.IsIn (nameOf c, [convert var t])) (predsOf cx)
              val fieldTypes : (T.id * T.ty * T.id * int * T.pred list) list ref = ref []
              fun con c =
                let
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
                  val scheme = T.quantify (tvs, (cx, T.fnMany (ts, result)))
                  val () =
                    List.app (fn (((SOME f, _, _), t), i) => fieldTypes := !fieldTypes @ [(f, t, nameOf k, i, cx)]
                               | _ => ())
                      (ListPair.zip (ListPair.zip (args, ts), List.tabulate (length ts, fn i => i)))
                in
                  cons := M.insert (!cons, T.idKey (nameOf k),
                                    {id = nameOf k, scheme = scheme, arity = length ts,
                                     fields = List.map #1 args, strict = List.map #2 args, tycon = id,
                                     args = List.map (abstract tvs) ts,
                                     context = List.map (fn T.IsIn (c, ts) => T.IsIn (c, List.map (abstract tvs) ts)) cx});
                  nameOf k
                end
              val names = List.map con cs
              (* a field: one type in every constructor that has it
                 (dec.field.shared.differ) *)
              fun fieldsOf [] = ()
                | fieldsOf ((f, t, _, _, _) :: rest) =
                    let
                      val all = List.filter (fn (g, _, _, _, _) => T.idEq (f, g)) (!fieldTypes)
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
              fieldsOf (!fieldTypes);
              tydefs := M.insert (!tydefs, T.idKey id, Data {kind = kind, cons = names, newtype = newtype})
            end
        | _ => ())
      ds

  (* ---- classes (4.3.1) ---- *)

  fun classes (ds : tdecl list) =
    let
      val cls = List.mapPartial (fn TClass r => SOME r | _ => NONE) ds
      fun std ({qual, ...} : T.id) = HsLibraryNames.isLibrary (!names, qual)
      fun head {id, cx, var, span, ...} =
        let
          val name = plain (nameOf var)
          fun super (c, t) =
            case strip t of
              A.T (_, A.TVar v) =>
                if plain (nameOf v) = name then nameOf c
                else refuse (spanOfName v, "a superclass context constrains the class's variable alone (cls.class.super.onlyvar)")
            | t' => refuse (A.spanOfTy t', "a superclass context constrains the class's variable alone (cls.class.super.onlyvar)")
          val kind = getOpt (M.find (!classKinds, T.idKey id), T.Star)
        in
          C.classes := M.insert (!C.classes, T.idKey id,
                                 {id = id, kind = kind, std = std id,
                                  (* each class the context names once: the
                                     context is a set of assertions (4.1.3) *)
                                  supers = List.foldl (fn (s, acc) => if List.exists (fn x => T.idEq (x, s)) acc then acc
                                                                       else acc @ [s])
                                             [] (List.map super (predsOf cx))})
        end
      fun cyclic {id, span, ...} =
        if List.exists (fn d => T.idEq (d, id)) (List.concat (List.map C.closure (C.supers id))) then
          refuse (span, "the class `" ^ plain id ^ "` is its own superclass: the superclass relation is cyclic " ^
                        "(cls.class.super.acyclic)")
        else ()
      fun body {id, var, decls, module, ...} =
        let
          val kind = getOpt (M.find (!classKinds, T.idKey id), T.Star)
          val a = T.newTVar kind
          val av = case a of T.TVar v => v | _ => raise Fail "a class's variable"
          val name = plain (nameOf var)
          fun method (vs, c, t, sp) =
            let
              val {vars, preds, ty} = typeSig {fixed = [(name, a)], context = c, ty = t, span = sp}
              val () =
                if List.exists (fn v => T.tvEq (v, av)) (T.predTvs preds) then
                  refuse (sp, "a method's own context may not constrain the class's variable `" ^ name ^ "` (cls.method.ctx.notu)")
                else ()
              val () =
                if T.occurs (av, ty) then ()
                else refuse (sp, "a method's type mentions the class's variable `" ^ name ^ "` (cls.method.mentions)")
              val scheme = T.quantify (av :: vars, (T.IsIn (id, [a]) :: preds, ty))
            in
              List.app (fn v => methods := M.insert (!methods, T.idKey (nameOf v), {id = nameOf v, class = id, scheme = scheme}))
                vs
            end
        in
          List.app method (sigsOf decls);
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

  (* an instance's head and context, written or a deriving declaration's:
     the class, the type constructor, its variables, the head at them and
     the context on them (4.3.2) *)
  fun instanceHead (span, cx, c, ty) =
    let
      val cls = nameOf c
      val ckind = classKind c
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
      val tk = case tyconKind tc of SOME k => k | NONE => refuse (span, "`" ^ plain tc ^ "` is not a type constructor")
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
        List.map (fn (d, t) =>
                    case strip t of
                      A.T (_, A.TVar v) =>
                        let val i = position v
                        in
                          if classKind d = List.nth (ks, i) then T.IsIn (nameOf d, [T.TGen i])
                          else refuse (A.spanOfTy t, "the class `" ^ text d ^ "` is of types of another kind " ^
                                                     "(kind.checked)")
                        end
                    | t' => refuse (A.spanOfTy t', "an instance's context constrains type variables alone " ^
                                                   "(cls.inst.ctx.simple)"))
          (predsOf cx)
    in
      {cls = cls, tc = tc, vs = vs, head = head, context = context}
    end

  fun written (modules : module list) =
    let
      fun one mid (A.D ({span, ...}, A.DInstance (cx, c, ty, body))) =
            let
              val {cls, tc, vs, head, context} = instanceHead (span, cx, c, ty)
            in
              duplicate (span, cls, tc, "cls.inst.once");
              C.addInst {head = T.IsIn (cls, [head]), context = context, arity = length vs, span = span, derived = false};
              instances := !instances @ [{class = cls, head = head, context = context, arity = length vs,
                                          decls = getOpt (body, []), module = mid, span = span}]
            end
        | one _ _ = ()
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
                               arity = n, span = HsSource.noSpan, derived = true}
        end
    in
      List.app (fn c => List.app (fn n => one (c, n)) (List.tabulate (14, fn i => i + 2))) classes
    end

  (* ---- derived instances (4.3.3, 10) ---- *)

  val derivable = ["Eq", "Ord", "Enum", "Bounded", "Show", "Read", "Ix"]

  (* the parameters a class's argument takes, by its kind: 0 for a class of
     types, 1 for one of type constructors *)
  fun classTakes (cls : T.id) =
    case M.find (!classKinds, T.idKey cls) of
      SOME k => let fun go (T.KFun (_, r)) = 1 + go r | go _ = 0 in go k end
    | NONE => 0

  (* how a class is derived (DerivingStrategies): by the scheme, chapter
     10's and DeriveFunctor's (stock), or as an instance of no method of
     its own (DeriveAnyClass); with no strategy named, stock where the
     scheme has the class, else anyclass under DeriveAnyClass, never
     Functor's without DeriveFunctor; the newtype strategy is refused.
     HsLint's specification of each name is GHC's users guide (D41):
     exts/deriving_strategies.rst, derive_any_class.rst, deriving_extra.rst
     (DeriveFunctor), standalone_deriving.rst and empty_data_deriving.rst *)
  fun how (module, strategy, c) =
    let
      val cls = nameOf c
      val lang = languageOf module
      val isFunctor = C.isStd cls andalso plain cls = "Functor"
      val functorOn = isFunctor andalso HsLanguage.has (lang, HsLanguage.DeriveFunctor)
      val stock = functorOn orelse (C.isStd cls andalso List.exists (fn n => n = plain cls) derivable)
      val anyOn = HsLanguage.has (lang, HsLanguage.DeriveAnyClass)
    in
      case strategy of
        SOME A.Stock =>
          if stock then {anyclass = false, functor_ = functorOn}
          else refuse (spanOfName c, "the stock strategy derives Eq, Ord, Enum, Bounded, Show, Read and Ix, and Functor " ^
                                     "under DeriveFunctor, not `" ^ text c ^ "` (cls.derive.strategy)")
      | SOME A.Anyclass =>
          if anyOn then {anyclass = true, functor_ = false}
          else refuse (spanOfName c, "the anyclass strategy derives under DeriveAnyClass alone (cls.derive.strategy)")
      | SOME A.Newtype =>
          refuse (spanOfName c, "the newtype strategy derives by GeneralizedNewtypeDeriving, which HsLint does not take " ^
                                "(cls.derive.strategy)")
      | NONE =>
          if stock then {anyclass = false, functor_ = functorOn}
          else if anyOn andalso not isFunctor then {anyclass = true, functor_ = false}
          else refuse (spanOfName c, "the class `" ^ text c ^ "` cannot be derived: only Eq, Ord, Enum, Bounded, " ^
                                     "Show, Read and Ix can (cls.derive.user)")
    end

  fun derived (ds : tdecl list, modules : module list) =
    let
      (* what is to be derived: the class, the type constructor, its
         arity and constructors, where; a deriving declaration's context,
         as written (StandaloneDeriving) *)
      fun item {module, strategy, c, tycon = id, params, cons = cs', cx, written} =
        let
          val cls = nameOf c
          val {anyclass, functor_} = how (module, strategy, c)
          val stock = not anyclass andalso not functor_
          (* DeriveAnyClass's head is the type less the parameters its
             class's argument takes; DeriveFunctor's, less its last *)
          val takes = if anyclass then classTakes cls else if functor_ then 1 else 0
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
             EmptyDataDeriving alone, by a declaration always *)
          val () =
            if stock andalso null cs' andalso not (isSome written) andalso
               not (HsLanguage.has (languageOf module, HsLanguage.EmptyDataDeriving)) then
              refuse (spanOfName c, "a deriving clause derives for `" ^ plain id ^ "`, a type of no constructor, under " ^
                                    "EmptyDataDeriving alone (cls.derive.empty)")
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
        in
          {cls = cls, tycon = id, arity = length params - takes, cx = cx, params = params,
           cons = List.map (fn k => nameOf (#1 (conArgs k))) cs', span = spanOfName c, anyclass = anyclass,
           functor_ = functor_, written = Option.map #1 written}
        end
      fun clauses (TData {id, deriv, params, cons, cx, module, ...}) =
            List.concat
              (List.map (fn A.Deriv (_, strategy, _, cs) =>
                           List.map (fn c => item {module = module, strategy = strategy, c = c, tycon = id, params = params,
                                                   cons = cons, cx = cx, written = NONE})
                             cs)
                 deriv)
        | clauses _ = []
      (* a deriving declaration: by the scheme for a data type of these
         modules, as anyclass's for any type *)
      fun declaration mid (A.D ({span, ...}, A.DDeriving (strategy, cx, c, ty))) =
            let
              val {cls, tc, vs, context, ...} = instanceHead (span, cx, c, ty)
            in
              case List.find (fn TData {id, ...} => T.idKey id = T.idKey tc | _ => false) ds of
                SOME (TData {params, cons, cx = dcx, ...}) =>
                  [item {module = mid, strategy = strategy, c = c, tycon = tc, params = params, cons = cons, cx = dcx,
                         written = SOME (context, length vs)}]
              | _ =>
                  case how (mid, strategy, c) of
                    {anyclass = true, ...} =>
                      [{cls = cls, tycon = tc, arity = length vs, cx = NONE, params = [], cons = [], span = spanOfName c,
                        anyclass = true, functor_ = false, written = SOME context}]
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
      fun install () =
        (C.insts := writtenInsts;
         C.added := writtenAdded;
         C.heads := writtenHeads;
         Vector.appi (fn (i, d as {cls, arity, span, written, ...}) =>
                        C.addInst {head = T.IsIn (cls, [headOf d]), context = getOpt (written, Array.sub (contexts, i)), arity = arity,
                                   span = span, derived = true})
           todo)
      (* the least context: each field's type in the class, with the data
         type's own context (10.1's cx), reduced to predicates on the
         type's variables (dec.ctx.derive.simple) *)
      fun contextOf {cls, tycon, arity, cons = ks, span, cx, params, anyclass, functor_, ...} =
        let
          val kinds = List.take (argKinds (getOpt (tyconKind tycon, T.Star)), arity)
          val vs = List.map T.newTVar kinds
          val ts = Vector.fromList vs
          (* the fields' types, at the variables; none for DeriveAnyClass,
             whose head may take fewer variables than the fields name *)
          val fieldTys = if anyclass orelse functor_ then []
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
          (* the instance's head at the fresh variables *)
          val head = List.foldl (fn (v, f) => T.TAp (f, v)) (T.TCon {id = tycon, kind = getOpt (tyconKind tycon, T.Star)}) vs
          (* a predicate with the type's variables as its parameters, a, b *)
          fun shown (T.IsIn (d, ts)) =
            T.showPred (T.IsIn (d, List.map (abstract (List.mapPartial (fn T.TVar v => SOME v | _ => NONE) vs)) ts))
          (* the data declaration's own context, cx of 10.1's
             `instance (cx, cx') => C (T u1 ... uk)` *)
          val byName = ListPair.map (fn (p, v) => (plain (nameOf p), v)) (params, vs)
          fun var (A.Name ({span, ...}, {name, ...})) =
            case List.find (fn (m, _) => m = name) byName of
              SOME (_, t) => t
            | NONE => refuse (span, "the type variable `" ^ name ^ "` is not a parameter of the declaration " ^
                                    "(dec.data.vars.ctx)")
          val dataCtx = List.map (fn (c, t) => T.IsIn (nameOf c, [convert var t])) (predsOf cx)
          (* what must hold: each field's type in the class (10.1), or, for
             DeriveAnyClass, the class's superclasses at the head, as GHC
             infers it where no method has a default signature *)
          val needed = if anyclass then List.map (fn s => T.IsIn (s, [head])) (C.supers cls)
                       else if functor_ then functorNeeds @ dataCtx
                       else List.map (fn t => T.IsIn (cls, [t])) fieldTys @ dataCtx
          val reduced = C.reduce needed
                        handle C.NoInstance p =>
                          refuse (span, "`" ^ plain cls ^ "` cannot be derived for `" ^ plain tycon ^ "`: no instance " ^
                                        shown p ^ " (cls.derive.impossible)")
          fun position (v, i, []) = NONE
            | position (v, i, t :: rest) =
                (case T.prune t of T.TVar w => if T.tvEq (v, w) then SOME i else position (v, i + 1, rest) | _ => position (v, i + 1, rest))
          fun simple (p as T.IsIn (d, ts)) =
            case List.map T.prune ts of
              [T.TVar v] => (case position (v, 0, vs) of SOME i => (T.idKey d ^ "/" ^ Int.toString i, T.IsIn (d, [T.TGen i]))
                                                     | NONE => refuse (span, "a derived context of a variable not the type's"))
            | _ => refuse (span, "the derived instance of `" ^ plain cls ^ "` for `" ^ plain tycon ^ "` would need the context " ^
                                 shown p ^ ", which is not simple (dec.ctx.derive.simple)")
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
      fun gives (d as {written = SOME ctx, anyclass = false, cls, tycon, span, arity, ...}) =
            let
              val kinds = List.take (argKinds (getOpt (tyconKind tycon, T.Star)), arity) handle Subscript => []
              val ts = Vector.fromList (List.map T.newTVar (kinds @ List.tabulate (arity - length kinds, fn _ => T.Star)))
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
      Vector.app (fn {cls, tycon, span, written, ...} =>
                    (duplicate (span, cls, tycon, if isSome written then "cls.inst.once" else "cls.derive.explicit.also");
                     C.addInst {head = T.IsIn (cls, [T.TCon {id = tycon, kind = T.Star}]), context = [], arity = 0,
                                span = span, derived = true}))
        todo;
      loop ();
      Vector.app gives todo
    end

  (* ---- every instance's superclasses (4.3.2, cls.inst.super) ---- *)

  fun superclasses (checked : C.inst -> bool) =
    M.foldl
      (fn (_, is, ()) =>
         List.app
           (fn i as {head = p as T.IsIn (cls, _), context, arity, span, derived} =>
              if not (checked i) then ()
              else
              let
                val h = T.oneArg p
                val kinds = case headTycon p of
                              SOME tc => (List.take (argKinds (getOpt (tyconKind tc, T.Star)), arity) handle Subscript => [])
                            | NONE => []
                val ts = Vector.fromList (List.map T.newTVar (kinds @ List.tabulate (arity - length kinds, fn _ => T.Star)))
                val h' = T.inst ts h
                val ctx = List.map (T.instPred ts) context
              in
                List.app (fn s =>
                            if C.entail ctx (T.IsIn (s, [h'])) then ()
                            else refuse (span, "the " ^ (if derived then "derived " else "") ^ "instance of `" ^ plain cls ^
                                               "` for " ^ T.showTy h ^ " needs an instance of its superclass `" ^ plain s ^
                                               "` whose context its own implies (cls.inst.super)"))
                  (C.supers cls)
              end)
           is)
      () (C.addedBy checked)

  (* ---- default declarations (4.3.4) ---- *)

  fun defaultsOf mid =
    case M.find (!defaults, mid) of
      SOME ts => ts
    | NONE => [preludeTy "Integer", preludeTy "Double"]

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
               (* whether Num t' holds by the instances `scope` takes *)
               fun holds scope =
                 let val was = !C.inScope
                 in
                   (C.inScope := scope; C.entail [] (T.IsIn (num, [t'])) before C.inScope := was)
                   handle e => (C.inScope := was; raise e)
                 end
             in
               (* 5.4: by the instances in scope in the module, a chain of
                  its imports reaching theirs *)
               if holds (fn i => reaches (mid, moduleOfInst i)) then t'
               else if holds (fn _ => true) then
                 refuse (A.spanOfTy t, "a default type is an instance of Num where its declaration is, and the instance " ^
                                       "of " ^ T.showTy t' ^ " is not in scope there (def.decl.num)")
               else refuse (A.spanOfTy t, "a default type is an instance of Num, and " ^ T.showTy t' ^ " is not (def.decl.num)")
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

  (* `ownFold f init (m, ids)`: `M.foldl f init m` over the keys of `m`,
     `QUAL NAME`, whose QUAL is one of `ids`, in the same order, at the
     cost of those keys and not of every key: a unit's own, beside those
     of all the units before it (build-cache-issues.md, issue 39) *)
  fun ownFold f init (m, ids : string list) =
    let
      fun distinct (x :: (rest as y :: _)) = if x = y then distinct rest else x :: distinct rest
        | distinct xs = xs
    in
      List.foldl (fn (p, acc) => M.foldPrefix f acc (m, p)) init (distinct (T.sortStrings (List.map (fn i => i ^ " ") ids)))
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
        | p :: ps => List.foldl (fn (q, m) => M.foldl (fn (k, v, m) => M.insert (m, k, v)) m (f q)) (f p) ps
      val insts =
        case parts of
          [] => M.empty
        | p :: ps => List.foldl (fn (q, m) => M.foldl (fn (k, is, m) => M.insert (m, k, getOpt (M.find (m, k), []) @ is))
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
          (fn {id, ast = A.Module ({span, ...}, {imports = is, ...}), ...} : module =>
             let
               val named = List.map (fn A.Import (_, {module = A.Name (_, {name, ...}), ...}) => name) is
               val ids = List.mapPartial moduleId named
               val implicit = HsModules.moduleName id <> "Prelude" andalso not (List.exists (fn n => n = "Prelude") named)
             in
               imports := M.insert (!imports, id, if implicit then ids @ [!prelude] else ids);
               closures := M.empty;
               fileModule := M.insert (!fileModule, #file span, id)
             end)
          modules
      val ds = collect modules
      val () = inferKinds (Vector.fromList ds)
      val () = synonyms ds
      val () = datatypes ds
      val () = classes ds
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
