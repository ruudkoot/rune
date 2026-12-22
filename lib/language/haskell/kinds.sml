(* Implements: HS_KINDS *)
structure HsKinds :> HS_KINDS =
struct
  structure A = HsAst
  structure T = HsTypes
  structure M = StringMap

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

  type tycon = {key : string, kind : T.kind, params : int, synonym : T.ty option, cons : string list, newtype : bool}
  type env = tycon M.map

  fun keyOf (A.Name (_, {qual, name})) =
    if qual = "" then (if name = "(->)" then T.arrowCon else name)
    else HsModules.key {space = HsModules.Type, home = qual, name = name}

  fun conKey (A.Name (_, {qual, name})) =
    if qual = "" then name else HsModules.key {space = HsModules.Value, home = qual, name = name}

  fun find (env, key) =
    case M.find (env, key) of
      SOME t => SOME t
    | NONE =>
        Option.map (fn k => {key = key, kind = k, params = 0, synonym = NONE, cons = [], newtype = false})
          (T.builtinKind key)

  fun spanOfTy (A.T ({span, ...}, _)) = span

  (* a kind as KindSignatures and StandaloneKindSignatures write it, a
     name `*`, which the renamer makes it where it is Data.Kind's `Type`
     and refuses otherwise *)
  fun writtenKind (A.K (_, x)) =
    case x of
      A.KStar => T.KStar
    | A.KFun (a, b) => T.KFun (writtenKind a, writtenKind b)
    | A.KParen k => writtenKind k
    | A.KCon _ => T.KStar

  (* a type as a message shows it: names without their modules, a type
     operator's application infix (TypeOperators) *)
  fun showTy (A.T (_, x)) =
    case x of
      A.TVar (A.Name (_, {name, ...})) => name
    | A.TCon (A.Name (_, q as {name, ...})) => if A.isSymbolic q then "(" ^ name ^ ")" else name
    | A.TApp (A.T (_, A.TApp (A.T (_, A.TCon (A.Name (_, q as {name, ...}))), l)), r) =>
        if A.isSymbolic q then showAtom l ^ " " ^ name ^ " " ^ showAtom r
        else name ^ " " ^ showAtom l ^ " " ^ showAtom r
    | A.TApp (f, a) => showTy f ^ " " ^ showAtom a
    | A.TFun (a, b) => showAtom a ^ " -> " ^ showTy b
    | A.TList t => "[" ^ showTy t ^ "]"
    | A.TTuple ts => "(" ^ String.concatWith ", " (List.map showTy ts) ^ ")"
    | A.TParen t => "(" ^ showTy t ^ ")"
    | A.TSig (t, k) => "(" ^ showTy t ^ " :: " ^ T.showKind (writtenKind k) ^ ")"
    | A.TForall (bs, c, t) =>
        "forall " ^ String.concatWith " " (List.map (fn A.Name (_, {name, ...}) => name) bs) ^ ". " ^
        (case c of SOME c => showTy c ^ " => " | NONE => "") ^ showTy t
    | A.TSeq items =>
        String.concatWith " " (List.map (fn A.TA t => showAtom t
                                          | A.TO (A.ConOp (A.Name (_, q))) =>
                                              if A.isSymbolic q then #name q else "`" ^ #name q ^ "`"
                                          | A.TO (A.VarOp (A.Name (_, q))) => "`" ^ #name q ^ "`") items)
  and showAtom (t as A.T (_, x)) =
    case x of
      A.TApp _ => "(" ^ showTy t ^ ")"
    | A.TFun _ => "(" ^ showTy t ^ ")"
    | A.TSeq _ => "(" ^ showTy t ^ ")"
    | _ => showTy t

  fun tyVars t0 =
    let
      fun go (t as A.T (_, x), acc) =
        case x of
          A.TVar (A.Name (_, {name, ...})) => if List.exists (fn v => v = name) acc then acc else acc @ [name]
        | A.TCon _ => acc
        | A.TApp (f, a) => go (a, go (f, acc))
        | A.TFun (a, b) => go (b, go (a, acc))
        | A.TList t => go (t, acc)
        | A.TTuple ts => List.foldl go acc ts
        | A.TParen t => go (t, acc)
        | A.TSeq items =>
            List.foldl (fn (A.TA t, acc) => go (t, acc)
                         | (A.TO (A.VarOp (A.Name (_, {name, ...}))), acc) =>
                             if List.exists (fn v => v = name) acc then acc else acc @ [name]
                         | (_, acc) => acc) acc items
        | A.TSig (t, _) => go (t, acc)
        (* a `forall` heading the type: its variables in its order, then
           those it does not bind (M24); a `forall` inside it (RankNTypes,
           M26) only those it does not bind *)
        | A.TForall (bs, c, t') =>
            let
              val bound = List.map (fn A.Name (_, {name, ...}) => name) bs
              val inner = go (t', case c of SOME c => go (c, []) | NONE => [])
              fun add (v, acc) = if List.exists (fn w => w = v) acc then acc else acc @ [v]
              val own = if isRoot t then bound else []
            in
              List.foldl add (List.foldl add acc own) (List.filter (fn v => not (List.exists (fn b => b = v) bound)) inner)
            end
      and isRoot (A.T ({span, ...}, _)) = case t0 of A.T ({span = s0, ...}, _) => span = s0
    in
      go (t0, [])
    end

  (* the kinds of the variables a `forall` inside a type binds (M26), by
     the place each is written, as kindOf found them for convert *)
  val boundKinds : T.kind M.map ref = ref M.empty
  fun placeKey (A.Name ({span = {file, start, ...}, ...}, _)) = file ^ ":" ^ Int.toString start

  (* the class assertions of a context *)
  fun assertions (A.T (_, x)) =
    case x of
      A.TTuple ts => ts
    | A.TParen t => assertions t
    | A.TSig (t, _) => assertions t
    | _ => [A.T (A.noAnn, x)]

  fun assertionsOf ctx = case ctx of NONE => [] | SOME t => (case t of A.T (_, A.TTuple ts) => ts | _ => [t])

  (* a class assertion's class and its types, one in Haskell 98 (several
     under MultiParamTypeClasses) *)
  fun splitAssertion (t as A.T (a, x)) =
    case x of
      A.TApp (A.T (_, A.TCon c), arg) => SOME (c, [arg])
    | A.TApp (f as A.T (_, A.TApp _), arg) =>
        (case splitAssertion f of SOME (c, args) => SOME (c, args @ [arg]) | NONE => NONE)
    | A.TParen t' => splitAssertion t'
    | A.TSig (t', _) => splitAssertion t'
    | _ => NONE

  (* ---- kinds of types ---- *)

  type kenv = {env : env, classKind : string -> T.kind list option, vars : T.kind M.map ref}

  fun err (span, msg) = raise HsSource.Error (span, msg)

  (* Types and classes are names of two kinds in one namespace (1.4): a
     class's name where a type is wanted, and a type's where a class is,
     which only their meaning tells apart *)
  fun classAsType (A.Name (_, {name, ...})) = "`" ^ name ^ "` is a class, where a type is wanted (4.1.2)"
  fun typeAsClass (A.Name (_, {name, ...}), {synonym, ...} : tycon, section) =
    "`" ^ name ^ "` is a " ^ (if isSome synonym then "type synonym" else "type") ^ ", where a class is wanted (" ^
    section ^ ")"

  (* an assertion's class that is a type: refused *)
  fun notTypeAsClass (env, c as A.Name ({span, ...}, _)) =
    case find (env, keyOf c) of
      SOME tc => err (span, typeAsClass (c, tc, "4.1.3"))
    | NONE => ()

  fun headName (A.T (_, x)) =
    case x of
      A.TApp (f, _) => headName f
    | A.TParen t => headName t
    | A.TSig (t, _) => headName t
    | A.TCon (A.Name (_, {name, ...})) => SOME name
    | _ => NONE

  fun isForallT (A.T (_, A.TForall _)) = true
    | isForallT _ = false

  (* The language of the module of a file, which the checker says
     (HsInfer). Under LiberalTypeSynonyms a synonym's application is checked
     after its expansion, so that a synonym given fewer arguments than its
     parameters may be the argument of another synonym that applies it to
     them all; without it, the refusal hints at it (D11) *)
  val languageAt : (string -> HsLanguage.t option) ref = ref (fn _ => NONE)
  fun setLanguages f = languageAt := f
  fun liberal t =
    case !languageAt (#file (spanOfTy t)) of
      SOME l => HsLanguage.has (l, HsLanguage.LiberalTypeSynonyms)
    | NONE => false

  (* the head of an application of the checker's types and its arguments *)
  fun tySpine (T.TAp (f, a), args) = tySpine (f, a :: args)
    | tySpine (h, args) = (h, args)

  (* LiberalTypeSynonyms: a type with each synonym that heads an
     application of all its parameters expanded, after the expansion of
     the synonym it was an argument of *)
  fun expandSynonyms env t =
    let
      fun go t =
        case tySpine (t, []) of
          (h as T.TCon key, args) =>
            let val args' = List.map go args
            in
              case find (env, key) of
                SOME {synonym = SOME rhs, params, ...} =>
                  if length args' >= params then
                    go (T.apply (T.substGen (List.take (args', params), rhs), List.drop (args', params)))
                  else T.apply (h, args')
              | _ => T.apply (h, args')
            end
        | (h, []) => h
        | (h, args) => T.apply (h, List.map go args)
    in
      go t
    end

  (* the first synonym of a type still applied to fewer arguments than its
     parameters, after expansion *)
  fun partialSynonym env t =
    let
      fun first [] = NONE
        | first (x :: xs) = case partialSynonym env x of SOME p => SOME p | NONE => first xs
    in
      case tySpine (t, []) of
        (T.TCon key, args) =>
          (case find (env, key) of
             SOME {synonym = SOME _, params, ...} =>
               if length args < params then SOME (key, length args, params) else first args
           | _ => first args)
      | (_, args) => first args
    end

  (* the type `t` as the checker's with no synonym expanded, a type
     variable a constructor of its own *)
  fun unexpanded (A.T (_, x)) =
    case x of
      A.TVar (A.Name (_, {name, ...})) => T.TCon ("'" ^ name)
    | A.TCon n => T.TCon (keyOf n)
    | A.TApp (f, a) => T.TAp (unexpanded f, unexpanded a)
    | A.TFun (a, b) => T.fn_ (unexpanded a, unexpanded b)
    | A.TList t => T.list (unexpanded t)
    | A.TTuple ts => T.tuple (List.map unexpanded ts)
    | A.TParen t => unexpanded t
    | A.TSig (t, _) => unexpanded t
    | A.TForall (_, _, t) => unexpanded t
    | A.TSeq _ => T.TCon "?"

  (* D11's hint at a synonym given fewer arguments than its parameters in
     the type `whole`, where LiberalTypeSynonyms would accept it: where
     each synonym is applied to all its parameters once they are
     expanded *)
  fun liberalHint (env, whole, {file, ...} : HsSource.span) =
    case !languageAt file of
      SOME l =>
        if isSome (partialSynonym env (expandSynonyms env (unexpanded whole))) then ""
        else "\n" ^ HsLanguage.hint (l, HsLanguage.One "LiberalTypeSynonyms")
    | NONE => ""

  fun kindOf ({env, classKind, vars} : kenv) t0 =
    let
      (* a synonym is applied to all its parameters (4.2.2); under
         LiberalTypeSynonyms after its expansion, which `convert` checks *)
      fun synonymApplied (A.T ({span, ...}, x), args) =
        case x of
          A.TApp (f, _) => synonymApplied (f, args + 1)
        | A.TParen t => synonymApplied (t, args)
        | A.TSig (t, _) => synonymApplied (t, args)
        | A.TCon n =>
            (case find (env, keyOf n) of
               SOME {synonym = SOME _, params, ...} =>
                 if args < params then
                   err (span, "the type synonym `" ^ (case n of A.Name (_, {name, ...}) => name) ^ "` is applied to " ^
                              Int.toString args ^ " of its " ^ Int.toString params ^ " parameters: a synonym is always " ^
                              "applied to all of them" ^ liberalHint (env, t0, span))
                 else ()
             | _ => ())
        | _ => ()
      fun go t = (if liberal t then () else synonymApplied (t, 0); kind t)
      (* the kind of a type at the head of an application, or alone *)
      and kind (t as A.T ({span, ...}, x)) =
        case x of
          A.TVar (A.Name (_, {name, ...})) =>
            (case M.find (!vars, name) of
               SOME k => k
             | NONE => let val k = T.newKind () in vars := M.insert (!vars, name, k); k end)
        | A.TCon n =>
            (case find (env, keyOf n) of
               SOME {kind, ...} => kind
             | NONE => if isSome (classKind (keyOf n)) then err (span, classAsType n) else T.newKind ())
        | A.TApp (f, a) =>
            let
              val kf = kind f
              val ka = go a
              val r = T.newKind ()
            in
              T.unifyKind (kf, T.KFun (ka, r))
              handle T.KindMismatch _ =>
                err (spanOfTy f,
                     case T.kindRepr kf of
                       T.KStar => (case headName f of
                                     SOME h => "`" ^ h ^ "` is applied to more types than its kind takes: `" ^ showTy f ^
                                               "` is of kind * and is applied to `" ^ showTy a ^ "`"
                                   | NONE => "the type `" ^ showTy f ^ "` of kind * is applied to a type, as only a type constructor can be")
                     | _ => "the type `" ^ showTy f ^ "`, of kind " ^ T.showKind kf ^ ", is applied to `" ^ showTy a ^
                            "`, of kind " ^ T.showKind ka);
              r
            end
        | A.TFun (a, b) => (check (a, T.KStar); check (b, T.KStar); T.KStar)
        | A.TList t => (check (t, T.KStar); T.KStar)
        | A.TTuple ts => (List.app (fn t => check (t, T.KStar)) ts; T.KStar)
        | A.TParen t => kind t
        (* KindSignatures: `t` at the kind written *)
        | A.TSig (t, k) => let val w = writtenKind k in check (t, w); w end
        (* a signature's `forall` (M24): its variables, its context's
           assertions at their classes' kinds, its type of kind *; one
           inside the type (RankNTypes, M26) binds its variables there
           alone, each at a kind of its own *)
        | A.TForall (bs, c, t) =>
            if spanOfTy t0 <> span orelse not (isForallT t0) then
              let
                val saved = List.map (fn A.Name (_, {name, ...}) => (name, M.find (!vars, name))) bs
                val fresh = List.map (fn b as A.Name (_, {name, ...}) => (b, name, T.newKind ())) bs
                val () = List.app (fn (_, n, k) => vars := M.insert (!vars, n, k)) fresh
                val () = assertsThen (bs, c, t)
              in
                List.app (fn (b, _, k) => boundKinds := M.insert (!boundKinds, placeKey b, k)) fresh;
                List.app (fn (n, SOME k) => vars := M.insert (!vars, n, k)
                           | (n, NONE) => vars := M.foldli (fn (m, k, acc) => if m = n then acc else M.insert (acc, m, k)) M.empty (!vars))
                  saved;
                T.KStar
              end
            else
            (List.app (fn A.Name (_, {name, ...}) =>
                         if M.member (!vars, name) then () else vars := M.insert (!vars, name, T.newKind ())) bs;
             assertsThen (bs, c, t);
             T.KStar)
        | A.TSeq _ => err (span, "a sequence of type operators, which HsFixity resolves before kinds")
      and assertsThen (_, c, t) =
            (List.app (fn a =>
                         case splitAssertion a of
                           SOME (cls, args) =>
                             (case classKind (keyOf cls) of
                                SOME ks =>
                                  if length ks = length args then ListPair.app check (args, ks)
                                  else err (spanOfTy a, "the class `" ^ T.nameOfKey (keyOf cls) ^ "` has " ^
                                                        Int.toString (length ks) ^
                                                        (if length ks = 1 then " parameter" else " parameters") ^
                                                        ", and the assertion gives it " ^ Int.toString (length args))
                              | NONE => (notTypeAsClass (env, cls); List.app (fn arg => ignore (go arg)) args))
                         | NONE => ())
               (assertionsOf c);
             check (t, T.KStar))
      and check (t, want) =
        let val k = go t
        in
          T.unifyKind (k, want)
          handle T.KindMismatch _ =>
            err (spanOfTy t, "the type `" ^ showTy t ^ "` has kind " ^ T.showKind k ^ ", where a type of kind " ^
                             T.showKind want ^ " is wanted")
        end
    in
      go t0
    end

  fun checkType (kenv : kenv) (t, want) =
    let val k = kindOf kenv t
    in
      T.unifyKind (k, want)
      handle T.KindMismatch _ =>
        err (spanOfTy t, "the type `" ^ showTy t ^ "` has kind " ^ T.showKind k ^ ", where a type of kind " ^
                         T.showKind want ^ " is wanted")
    end

  fun checkContext (kenv as {env, classKind, ...} : kenv) ctx =
    List.app
      (fn a =>
         case splitAssertion a of
           SOME (c, args) =>
             (case classKind (keyOf c) of
                SOME ks =>
                  if length ks = length args then ListPair.app (fn (arg, k) => checkType kenv (arg, k)) (args, ks)
                  else err (spanOfTy a, "the class `" ^ T.nameOfKey (keyOf c) ^ "` has " ^ Int.toString (length ks) ^
                                        (if length ks = 1 then " parameter" else " parameters") ^ ", and the assertion gives it " ^
                                        Int.toString (length args))
              | NONE => (notTypeAsClass (env, c); List.app (fn arg => ignore (kindOf kenv arg)) args))
         | NONE => ())
      (assertionsOf ctx)

  (* ---- types made the checker's ---- *)

  fun convert (env, var) t =
    let
      val lib = liberal t
      fun go (t as A.T ({span, ...}, x)) =
        case x of
          A.TApp _ => app (t, [])
        | A.TCon _ => app (t, [])
        | A.TVar (A.Name (_, {name, ...})) => var name
        | A.TFun (a, b) => T.fn_ (go a, go b)
        | A.TList t => T.list (go t)
        | A.TTuple ts => T.tuple (List.map go ts)
        | A.TParen t => go t
        | A.TSig (t, _) => go t
        (* a polytype (RankNTypes, M26): its variables fresh, at the kinds
           kindOf found for them *)
        | A.TForall (bs, c, body) =>
            let
              val vs = List.map (fn b as A.Name (_, {name, ...}) =>
                                   (name, T.newBound name,
                                    case M.find (!boundKinds, placeKey b) of SOME k => T.defaultKind k | NONE => T.KStar))
                         bs
              fun var' n = case List.find (fn (m, _, _) => m = n) vs of SOME (_, r, _) => T.TRigid r | NONE => var n
              val ps = List.mapPartial (fn a => case splitAssertion a of
                                                  SOME (cls, args) => SOME {cls = keyOf cls, tys = List.map (convert (env, var')) args}
                                                | NONE => NONE)
                         (assertionsOf c)
            in
              T.TForall (List.map (fn (_, r, k) => (r, k)) vs, ps, convert (env, var') body)
            end
        | A.TSeq _ => err (span, "a sequence of type operators, which HsFixity resolves before types")
      and app (A.T ({span, ...}, x), args) =
        case x of
          A.TApp (f, a) => app (f, a :: args)
        | A.TParen t => app (t, args)
        | A.TSig (t, _) => app (t, args)
        | A.TCon n =>
            let val key = keyOf n
            in
              case find (env, key) of
                SOME {synonym = SOME rhs, params, ...} =>
                  if length args < params then
                    (* LiberalTypeSynonyms: left for the expansion of the
                       synonym it is an argument of *)
                    if lib then T.apply (T.TCon key, List.map go args)
                    else
                      err (span, "the type synonym `" ^ T.nameOfKey key ^ "` is applied to " ^ Int.toString (length args) ^
                                 " of its " ^ Int.toString params ^ " parameters: a synonym is always applied to all of them" ^
                                 liberalHint (env, t, span))
                  else
                    let val expanded = T.substGen (List.map go (List.take (args, params)), rhs)
                    in
                      (* a synonym for a polytype (M26): its `forall`s
                         afresh wherever it is expanded *)
                      T.apply (if T.hasForall expanded then T.freshen expanded else expanded, List.map go (List.drop (args, params)))
                    end
              | _ => T.apply (T.TCon key, List.map go args)
            end
        | _ => T.apply (go (A.T (A.noAnn, x)), List.map go args)
      val r =
        if not lib then go t
        else
          let val r = expandSynonyms env (go t)
          in
            case partialSynonym env r of
              SOME (key, given, params) =>
                err (spanOfTy t, "the type synonym `" ^ T.nameOfKey key ^ "` is applied to " ^ Int.toString given ^
                                 " of its " ^ Int.toString params ^ " parameters after the synonyms of the type are " ^
                                 "expanded (LiberalTypeSynonyms): a synonym is always applied to all of them")
            | NONE => r
          end
    in
      (* RankNTypes (M26): a polytype only as a function's argument or
         result, at the top or a field's type, once synonyms are expanded *)
      if T.hasForall r then
        case T.impredicativeAt r of
          SOME c => err (spanOfTy t, "a type with `forall` in it as an argument of " ^
                                     (if c = "" then "a type variable" else "`" ^ T.nameOfKey c ^ "`") ^ ", an impredicative " ^
                                     "type, which rhc does not support (ImpredicativeTypes): under RankNTypes a polytype stands " ^
                                     "only as a function's argument or result, or as a field's type")
        | NONE => r
      else r
    end

  fun contextPreds (env, var) ctx =
    List.mapPartial
      (fn a => case splitAssertion a of
                 SOME (c, args) => SOME {cls = keyOf c, tys = List.map (convert (env, var)) args}
               | NONE => NONE)
      (assertionsOf ctx)

  (* ---- kind inference over a unit's declarations ---- *)

  fun declKey (home, A.D (_, x)) =
    case x of
      A.DData (_, c, _, _, _) => SOME (keyOf c)
    | A.DNewtype (_, c, _, _, _) => SOME (keyOf c)
    | A.DType (c, _, _) => SOME (keyOf c)
    | A.DClass (_, c, _, _) => SOME (keyOf c)
    | _ => NONE

  (* the type constructors and classes a declaration names *)
  fun mentions (A.D (_, x)) =
    let
      fun ty (A.T (_, t), acc) =
        case t of
          A.TCon n => keyOf n :: acc
        | A.TApp (f, a) => ty (a, ty (f, acc))
        | A.TFun (a, b) => ty (b, ty (a, acc))
        | A.TList t => ty (t, acc)
        | A.TTuple ts => List.foldl ty acc ts
        | A.TParen t => ty (t, acc)
        | A.TSig (t, _) => ty (t, acc)
        | A.TVar _ => acc
        | A.TForall (_, c, t) => ty (t, case c of SOME c => ty (c, acc) | NONE => acc)
        | A.TSeq items =>
            List.foldl (fn (A.TA t, acc) => ty (t, acc) | (A.TO (A.ConOp n), acc) => keyOf n :: acc | (_, acc) => acc)
              acc items
      fun ctx (c, acc) = case c of SOME t => ty (t, acc) | NONE => acc
      fun constr (A.C (_, k), acc) =
        case k of
          A.CPlain (_, args) => List.foldl (fn ((_, t), acc) => ty (t, acc)) acc args
        | A.CInfix ((_, l), _, (_, r)) => ty (r, ty (l, acc))
        | A.CRec (_, fs) => List.foldl (fn (A.Field (_, _, _, t), acc) => ty (t, acc)) acc fs
        | A.CEx (_, c, k) => constr (k, ctx (c, acc))
    in
      case x of
        A.DData (cx, _, _, cs, _) => List.foldl constr (ctx (cx, [])) cs
      | A.DNewtype (cx, _, _, c, _) => constr (c, ctx (cx, []))
      | A.DType (_, _, t) => ty (t, [])
      | A.DClass (cx, _, _, body) =>
          List.foldl (fn (A.D (_, A.DSig (_, c, t)), acc) => ty (t, ctx (c, acc))
                       | (A.D (_, A.DDefaultSig (_, c, t)), acc) => ty (t, ctx (c, acc))
                       | (_, acc) => acc) (ctx (cx, []))
            (getOpt (body, []))
      | _ => []
    end

  fun nameText (A.Name (_, {name, ...})) = name

  (* a binder's provisional kind: its signature's, or one to infer *)
  fun binderKind b = case A.binderKind b of SOME k => writtenKind k | NONE => T.newKind ()

  (* a constructor's name, an existential one's too (M25) *)
  fun conName (A.C (_, c)) =
    case c of A.CPlain (n, _) => n | A.CInfix (_, n, _) => n | A.CRec (n, _) => n | A.CEx (_, _, k) => conName k

  fun infer {env, classKind, decls} =
    let
      val errors : (HsSource.span * string) list ref = ref []
      val typeDecls = List.mapPartial (fn (home, d) => Option.map (fn k => (k, (home, d))) (declKey (home, d))) decls
      val byKey = List.foldl (fn ((k, hd), m) => M.insert (m, k, hd)) M.empty typeDecls
      val groups = sccsByOrder (List.map #1 typeDecls, fn k => mentions (#2 (valOf (M.find (byKey, k)))))
      val env = ref env
      val classKinds : T.kind list M.map ref = ref M.empty
      fun ck key = case M.find (!classKinds, key) of SOME k => SOME k | NONE => classKind key
      fun guard f = f () handle HsSource.Error e => errors := e :: !errors
      fun arrows (ks, r) = List.foldr T.KFun r ks
      (* StandaloneKindSignatures: each type's kind signature, by its key *)
      val kindSigs =
        List.foldl (fn ((_, A.D (_, A.DKindSig (cs, k))), m) => List.foldl (fn (c, m) => M.insert (m, keyOf c, (c, k))) m cs
                     | (_, m) => m)
          M.empty decls
      fun sigErr (A.Name ({span, ...}, {name, ...}), msg) =
        (errors := (span, "the kind signature of `" ^ name ^ "`" ^ msg) :: !errors; NONE)
      (* the kinds a type's signature gives its parameters, as many as its
         declaration binds, and its kind after them: a parameter's written
         kind the signature's, a data type's * *)
      fun signed (key, vs, data) : (T.kind list * T.kind) option =
        case M.find (kindSigs, key) of
          NONE => NONE
        | SOME (c, k) =>
            let
              val whole = writtenKind k
              fun isStar k = (T.unifyKind (k, T.KStar); true) handle T.KindMismatch _ => false
              fun count vs = Int.toString (length vs) ^ (if length vs = 1 then " parameter" else " parameters")
              fun split (k, 0, acc) = SOME (List.rev acc, k)
                | split (T.KFun (a, b), i, acc) = split (b, i - 1, a :: acc)
                | split (_, _, _) = NONE
              fun agrees (b, a) =
                case A.binderKind b of
                  SOME bk => ((T.unifyKind (writtenKind bk, a); true) handle T.KindMismatch _ => false)
                | NONE => true
            in
              case split (whole, length vs, []) of
                NONE => sigErr (c, ", " ^ T.showKind whole ^ ", takes fewer types than its declaration's " ^ count vs)
              | SOME (args, r) =>
                  if data andalso not (isStar r) then
                    sigErr (c, ", " ^ T.showKind whole ^ ", leaves the kind " ^ T.showKind r ^ " after its declaration's " ^
                               count vs ^ ", where a data type's kind ends in *")
                  else if not (ListPair.all agrees (vs, args)) then
                    sigErr (c, ", " ^ T.showKind whole ^ ", gives a parameter another kind than the one its " ^
                               "declaration writes")
                  else SOME (args, r)
            end
      fun group keys =
        let
          (* provisional kinds: a kind signature's, or one to infer *)
          fun params (k, vs, data) =
            case signed (k, vs, data) of
              SOME (args, r) => (args, SOME r)
            | NONE => (List.map binderKind vs, NONE)
          val provisional =
            List.map
              (fn k =>
                 let val (_, A.D (_, x)) = valOf (M.find (byKey, k))
                 in
                   case x of
                     A.DData (_, _, vs, _, _) => (k, #1 (params (k, vs, true)), T.KStar, false)
                   | A.DNewtype (_, _, vs, _, _) => (k, #1 (params (k, vs, true)), T.KStar, false)
                   | A.DType (_, vs, _) =>
                       let val (ps, r) = params (k, vs, false) in (k, ps, getOpt (r, T.newKind ()), false) end
                   | A.DClass (_, c, (vs, _), _) =>
                       (if M.member (kindSigs, k) then
                          ignore (sigErr (c, ": a class's kind ends in that of constraints, which rhc has no name for " ^
                                             "(Data.Kind's `Constraint`), so rhc reads no kind signature of a class"))
                        else ();
                        (k, List.map binderKind vs, T.KStar, true))
                   | _ => (k, [], T.KStar, false)
                 end)
              keys
          val () =
            List.app
              (fn (k, ps, r, isClass) =>
                 if isClass then classKinds := M.insert (!classKinds, k, ps)
                 else env := M.insert (!env, k, {key = k, kind = arrows (ps, r), params = length ps, synonym = NONE, cons = [],
                                                 newtype = false}))
              provisional
          fun vars (names, ks) =
            ref (ListPair.foldl (fn (n, k, m) => M.insert (m, nameText (A.binderName n), k)) M.empty (names, ks))
          fun kenv vs : kenv = {env = !env, classKind = ck, vars = vs}
          (* the variables existential constructors bind (M25), whose
             kinds are checked once the group's are known *)
          val hidden : (A.name * T.kind) list ref = ref []
          fun constrTypes (A.C (_, k)) =
            case k of
              A.CPlain (_, args) => List.map #2 args
            | A.CInfix ((_, l), _, (_, r)) => [l, r]
            | A.CRec (_, fs) => List.map (fn A.Field (_, _, _, t) => t) fs
            | A.CEx (_, _, k) => constrTypes k
          val () =
            List.app
              (fn (k, ps, r, _) =>
                 let val (_, A.D (_, x)) = valOf (M.find (byKey, k))
                 in
                   case x of
                     A.DData (cx, _, vs, cs, _) =>
                       let
                         val vm = vars (vs, ps)
                         (* an existential constructor's own variables (M25),
                            each shadowing a parameter of its name, and its
                            context on them *)
                         fun within (A.C (_, A.CEx (evs, ecx, _))) =
                               let
                                 val ks = List.map (fn v => (v, T.newKind ())) evs
                                 val () = hidden := ks @ !hidden
                                 val vm' = ref (List.foldl (fn ((v, k), m) => M.insert (m, nameText v, k)) (!vm) ks)
                               in guard (fn () => checkContext (kenv vm') ecx); vm' end
                           | within _ = vm
                       in
                         guard (fn () => checkContext (kenv vm) cx);
                         List.app (fn c => let val vm' = within c
                                           in List.app (fn t => guard (fn () => checkType (kenv vm') (t, T.KStar))) (constrTypes c)
                                           end) cs
                       end
                   | A.DNewtype (cx, _, vs, c, _) =>
                       let val vm = vars (vs, ps)
                       in
                         guard (fn () => checkContext (kenv vm) cx);
                         List.app (fn t => guard (fn () => checkType (kenv vm) (t, T.KStar))) (constrTypes c)
                       end
                   | A.DType (_, vs, t) => guard (fn () => checkType (kenv (vars (vs, ps))) (t, r))
                   | A.DClass (cx, _, (vs, _), body) =>
                       (guard (fn () => checkContext (kenv (vars (vs, ps))) cx);
                        List.app
                          (fn A.D (_, A.DSig (_, c, t)) =>
                                let val vm = vars (vs, ps)
                                in guard (fn () => (checkContext (kenv vm) c; checkType (kenv vm) (t, T.KStar))) end
                            | A.D (_, A.DDefaultSig (_, c, t)) =>
                                let val vm = vars (vs, ps)
                                in guard (fn () => (checkContext (kenv vm) c; checkType (kenv vm) (t, T.KStar))) end
                            | _ => ())
                          (getOpt (body, [])))
                   | _ => ()
                 end)
              provisional
          (* every kind left open is * *)
          val () =
            List.app
              (fn (k, ps, r, isClass) =>
                 if isClass then classKinds := M.insert (!classKinds, k, List.map T.defaultKind ps)
                 else
                   let val {params, ...} = valOf (M.find (!env, k))
                   in
                     env := M.insert (!env, k, {key = k, kind = T.defaultKind (arrows (ps, r)), params = params, synonym = NONE,
                                                cons = [], newtype = false})
                   end)
              provisional
          (* a hidden type is of kind *: Core's convention gives an
             existential no other (Core.existentials), and Mid makes it unit *)
          val () =
            List.app
              (fn (v as A.Name ({span, ...}, _), k) =>
                 case T.defaultKind k of
                   T.KStar => ()
                 | k' => errors := (span, "the type variable `" ^ nameText v ^ "`, which a constructor hides, is of kind " ^
                                          T.showKind k' ^ ": a hidden type of a kind other than *, which rhc does not " ^
                                          "support (ExistentialQuantification)") :: !errors)
              (!hidden)
        in
          ()
        end
      val () = List.app group groups
      (* the synonyms' right-hand sides and the constructors, kinds known *)
      fun finish (k, (home, A.D ({span, ...}, x))) =
        case x of
          A.DType (_, vs, t) =>
            let
              val names = List.map (nameText o A.binderName) vs
              fun var n =
                case List.find (fn (m, _) => m = n) (ListPair.zip (names, List.tabulate (length names, fn i => i))) of
                  SOME (_, i) => T.TGen i
                | NONE => raise HsSource.Error (span, "the type variable `" ^ n ^ "` is not a parameter of the synonym")
              val rhs = convert (!env, var) t
              val {kind, params, ...} = valOf (M.find (!env, k))
            in
              env := M.insert (!env, k, {key = k, kind = kind, params = params, synonym = SOME rhs, cons = [], newtype = false})
            end
        | A.DData (_, _, _, cs, _) =>
            let val {kind, params, ...} = valOf (M.find (!env, k))
            in
              env := M.insert (!env, k, {key = k, kind = kind, params = params, synonym = NONE,
                                         cons = List.map (fn c => conKey (conName c)) cs,
                                         newtype = false})
            end
        | A.DNewtype (_, _, _, A.C (_, c), _) =>
            let val {kind, params, ...} = valOf (M.find (!env, k))
            in
              env := M.insert (!env, k, {key = k, kind = kind, params = params, synonym = NONE,
                                         cons = [conKey (conName (A.C (A.noAnn, c)))],
                                         newtype = true})
            end
        | _ => ()
      (* synonyms in dependency order, so each expands those before it *)
      val () =
        List.app
          (fn g =>
             case g of
               [k] =>
                 let val hd = valOf (M.find (byKey, k))
                 in
                   case hd of
                     (_, A.D ({span, ...}, A.DType _)) =>
                       if List.exists (fn m => m = k) (mentions (#2 hd)) then
                         errors := (span, "the type synonym `" ^ T.nameOfKey k ^ "` is defined by itself") :: !errors
                       else guard (fn () => finish (k, hd))
                   | _ => guard (fn () => finish (k, hd))
                 end
             | ks =>
                 let
                   fun isSyn k = case M.find (byKey, k) of SOME (_, A.D (_, A.DType _)) => true | _ => false
                   val syns = List.filter isSyn ks
                   val synGroups = sccsByOrder (syns, fn k => List.filter isSyn (mentions (#2 (valOf (M.find (byKey, k))))))
                 in
                   List.app
                     (fn [k] =>
                           let val hd as (_, A.D ({span, ...}, _)) = valOf (M.find (byKey, k))
                           in
                             if List.exists (fn m => m = k) (mentions (#2 hd)) then
                               errors := (span, "the type synonym `" ^ T.nameOfKey k ^ "` is defined by itself") :: !errors
                             else guard (fn () => finish (k, hd))
                           end
                       | cyc =>
                           List.app
                             (fn k =>
                                let val (_, A.D ({span, ...}, _)) = valOf (M.find (byKey, k))
                                in
                                  errors := (span, "the type synonym `" ^ T.nameOfKey k ^ "` is in a cycle of synonyms, " ^
                                                   "which no data type or newtype breaks") :: !errors
                                end)
                             cyc)
                     synGroups;
                   List.app (fn k => if isSyn k then () else guard (fn () => finish (k, valOf (M.find (byKey, k))))) ks
                 end)
          groups
    in
      {env = !env, classKinds = M.toList (!classKinds), errors = List.rev (!errors)}
    end
end
