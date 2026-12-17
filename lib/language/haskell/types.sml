(* Implements: HS_TYPES *)
structure HsTypes :> HS_TYPES =
struct
  (* ---- kinds ---- *)

  datatype kind = KStar | KFun of kind * kind | KVar of kvar ref
  and kvar = KFree of int | KLink of kind

  val kcounter = ref 0
  fun newKind () = (kcounter := !kcounter + 1; KVar (ref (KFree (!kcounter))))

  fun kindRepr (KVar (r as ref (KLink k))) = let val k' = kindRepr k in r := KLink k'; k' end
    | kindRepr k = k

  fun defaultKind k =
    case kindRepr k of
      KVar r => (r := KLink KStar; KStar)
    | KFun (a, b) => KFun (defaultKind a, defaultKind b)
    | KStar => KStar

  fun showKind k =
    case kindRepr k of
      KStar => "*"
    | KVar _ => "*"
    | KFun (a, b) =>
        (case kindRepr a of KFun _ => "(" ^ showKind a ^ ")" | _ => showKind a) ^ " -> " ^ showKind b

  exception KindMismatch of kind * kind

  fun kindOccurs (r, k) =
    case kindRepr k of
      KVar r' => r = r'
    | KFun (a, b) => kindOccurs (r, a) orelse kindOccurs (r, b)
    | KStar => false

  fun unifyKind (a, b) =
    case (kindRepr a, kindRepr b) of
      (KVar r, KVar r') => if r = r' then () else r := KLink (KVar r')
    | (KVar r, k) => if kindOccurs (r, k) then raise KindMismatch (a, b) else r := KLink k
    | (k, KVar r) => if kindOccurs (r, k) then raise KindMismatch (a, b) else r := KLink k
    | (KStar, KStar) => ()
    | (KFun (a1, b1), KFun (a2, b2)) => (unifyKind (a1, a2); unifyKind (b1, b2))
    | _ => raise KindMismatch (a, b)

  (* ---- types ---- *)

  type rigid = {id : int, name : string}

  datatype ty =
      TCon of string
    | TAp of ty * ty
    | TMeta of meta ref
    | TGen of int
    | TRigid of rigid
    | TForall of (rigid * kind) list * {cls : string, tys : ty list} list * ty
  and meta =
      Free of {id : int, level : int, home : string}
    | Link of ty

  type pred = {cls : string, tys : ty list}
  type scheme = {vars : int, ctx : pred list, ty : ty}

  val unitCon = "()"
  val listCon = "[]"
  val arrowCon = "->"
  fun tupleCon n = "(" ^ CharVector.tabulate (n - 1, fn _ => #",") ^ ")"

  fun isTupleCon s = size s >= 3 andalso String.sub (s, 0) = #"(" andalso String.sub (s, 1) = #","

  fun builtinKind name =
    let fun arrows 0 = KStar | arrows n = KFun (KStar, arrows (n - 1))
    in
      if name = unitCon then SOME KStar
      else if name = listCon then SOME (arrows 1)
      else if name = arrowCon then SOME (arrows 2)
      else if isTupleCon name then SOME (arrows (size name - 1))
      else NONE
    end

  fun fn_ (a, b) = TAp (TAp (TCon arrowCon, a), b)
  fun list t = TAp (TCon listCon, t)
  fun apply (t, args) = List.foldl (fn (a, f) => TAp (f, a)) t args
  fun tuple ts = apply (TCon (tupleCon (length ts)), ts)
  val unit = TCon unitCon

  fun repr (TMeta (r as ref (Link t))) = let val t' = repr t in r := Link t'; t' end
    | repr t = t

  fun spine t =
    let
      fun go (t, args) =
        case repr t of
          TAp (f, a) => go (f, a :: args)
        | h => (h, args)
    in
      go (t, [])
    end

  val counter = ref 0
  fun newMeta (level, home) = (counter := !counter + 1; TMeta (ref (Free {id = !counter, level = level, home = home})))

  fun renumber n = (if !counter < n then counter := n else (); if !kcounter < n then kcounter := n else ())
  fun numberFrom n = (counter := n; kcounter := n)

  (* a polytype's own variables: numbered down from -1, apart from the
     checker's rigid variables, which number up *)
  val bounds = ref 0
  fun newBound name = (bounds := !bounds - 1; {id = !bounds, name = name})

  fun mapForall f (vs, ps, b) = TForall (vs, List.map (fn {cls, tys} => {cls = cls, tys = List.map f tys}) ps, f b)

  fun zonk t =
    case repr t of
      TAp (a, b) => TAp (zonk a, zonk b)
    | TForall x => mapForall zonk x
    | t' => t'

  fun substRigid (s : (int * ty) list, t) =
    case repr t of
      TRigid {id, ...} => (case List.find (fn (i, _) => i = id) s of SOME (_, u) => u | NONE => t)
    | TAp (a, b) => TAp (substRigid (s, a), substRigid (s, b))
    (* not a variable an inner `forall` binds again *)
    | TForall (x as (vs, _, _)) =>
        let val s' = List.filter (fn (i, _) => not (List.exists (fn ({id, ...}, _) => id = i) vs)) s
        in mapForall (fn t => substRigid (s', t)) x end
    | t' => t'

  (* the type with each `forall`'s variables made afresh, as a synonym's
     right-hand side is wherever it is expanded, so that no two `forall`s
     of one type bind one variable *)
  fun freshen t =
    case repr t of
      TAp (a, b) => TAp (freshen a, freshen b)
    | TForall (vs, ps, b) =>
        let
          val vs' = List.map (fn ({name, ...}, k) => (newBound name, k)) vs
          val s = ListPair.map (fn (({id, ...}, _), (r, _)) => (id, TRigid r)) (vs, vs')
        in
          mapForall (fn t => freshen (substRigid (s, t))) (vs', ps, b)
        end
    | t' => t'

  fun isForall t = case repr t of TForall _ => true | _ => false

  fun hasForall t =
    case repr t of
      TForall _ => true
    | TAp (a, b) => hasForall a orelse hasForall b
    | _ => false

  (* where a type has a polytype that only a type without `forall` may
     stand for: an argument of a type constructor other than the arrow,
     which ImpredicativeTypes would allow (M26); the constructor's key, ""
     for a type variable's *)
  fun impredicativeAt t =
    case spine t of
      (TCon c, [a, b]) =>
        if c = arrowCon then (case impredicativeAt a of SOME k => SOME k | NONE => impredicativeAt b)
        else if hasForall a orelse hasForall b then SOME c
        else NONE
    | (TForall (_, ps, b), []) =>
        (case List.find (fn {tys, ...} => List.exists hasForall tys) ps of
           SOME {cls, ...} => SOME cls
         | NONE => impredicativeAt b)
    | (TCon c, args) => if List.exists hasForall args then SOME c else NONE
    | (_, args) => if List.exists hasForall args then SOME "" else NONE

  fun rigidIn (ids, t) =
    case repr t of
      TRigid {id, ...} => List.exists (fn i => i = id) ids
    | TAp (a, b) => rigidIn (ids, a) orelse rigidIn (ids, b)
    | TForall (_, ps, b) => List.exists (fn {tys, ...} => List.exists (fn t => rigidIn (ids, t)) tys) ps orelse rigidIn (ids, b)
    | _ => false

  fun metaId (ref (Free {id, ...})) = id | metaId _ = ~1
  fun metaLevel (ref (Free {level, ...})) = level | metaLevel _ = ~1
  fun metaHome (ref (Free {home, ...})) = home | metaHome _ = ""
  fun setLevel (r as ref (Free {id, home, ...}), level) = r := Free {id = id, level = level, home = home}
    | setLevel _ = ()

  fun metasOf ts =
    let
      fun go (t, acc) =
        case repr t of
          TMeta r => if List.exists (fn r' => r' = r) acc then acc else r :: acc
        | TAp (a, b) => go (b, go (a, acc))
        | TForall (_, ps, b) => go (b, List.foldl (fn ({tys, ...}, acc) => List.foldl go acc tys) acc ps)
        | _ => acc
    in
      List.rev (List.foldl go [] ts)
    end

  fun metas t = metasOf [t]
  fun predMetas ({tys, ...} : pred) = metasOf tys

  exception Mismatch of ty * ty
  exception Occurs of ty * ty

  (* the variable r occurs in t; on the way, every variable of t is made
     no deeper than r *)
  fun occursAdjust (r, level, t) =
    case repr t of
      TMeta r' => if r = r' then true else (if metaLevel r' > level then setLevel (r', level) else (); false)
    | TAp (a, b) => occursAdjust (r, level, a) orelse occursAdjust (r, level, b)
    | TForall (_, ps, b) =>
        List.exists (fn {tys, ...} => List.exists (fn t => occursAdjust (r, level, t)) tys) ps orelse occursAdjust (r, level, b)
    | _ => false

  (* two polytypes are one where their variables, renamed alike, have the
     same kinds and make their contexts, in order, and their types one
     (the haskell2010 roadmap's M26: no subsumption between them); a
     variable outside them is never solved to a type that names theirs *)
  fun unify watch (a, b) =
    let
      fun go opened (a, b) =
        case (repr a, repr b) of
          (TMeta r, TMeta r') =>
            (* the deeper variable is bound to the shallower, which keeps its level and its home *)
            if r = r' then () else if metaLevel r >= metaLevel r' then bind opened (r, TMeta r') else bind opened (r', TMeta r)
        | (TMeta r, t) => bind opened (r, t)
        | (t, TMeta r) => bind opened (r, t)
        | (TCon c, TCon c') => if c = c' then () else raise Mismatch (a, b)
        | (TRigid {id, ...}, TRigid {id = id', ...}) => if id = id' then () else raise Mismatch (a, b)
        | (TAp (f, x), TAp (f', x')) => (go opened (f, f'); go opened (x, x'))
        | (TGen i, TGen j) => if i = j then () else raise Mismatch (a, b)
        | (TForall (vs, ps, t), TForall (vs', ps', t')) =>
            if length vs <> length vs' orelse length ps <> length ps' then raise Mismatch (a, b)
            else
              let
                val () = ListPair.app (fn ((_, k), (_, k')) => unifyKind (k, k') handle KindMismatch _ => raise Mismatch (a, b))
                           (vs, vs')
                val s = ListPair.map (fn ((v', _), (v, _)) => (#id v', TRigid v)) (vs', vs)
                val opened' = List.map (fn (v, _) => #id v) vs @ opened
              in
                ListPair.app (fn ({cls, tys}, {cls = cls', tys = tys'}) =>
                                if cls <> cls' orelse length tys <> length tys' then raise Mismatch (a, b)
                                else ListPair.app (fn (x, y) => go opened' (x, substRigid (s, y))) (tys, tys'))
                  (ps, ps');
                go opened' (t, substRigid (s, t'))
              end
        | _ => raise Mismatch (a, b)
      and bind opened (r, t) =
        (if occursAdjust (r, metaLevel r, t) then raise Occurs (TMeta r, t) else ();
         if not (null opened) andalso rigidIn (opened, t) then raise Mismatch (TMeta r, t) else ();
         watch (r, t);
         r := Link t)
    in
      go [] (a, b)
    end

  fun substGen (ts, t) =
    case repr t of
      TGen i => List.nth (ts, i)
    | TAp (a, b) => TAp (substGen (ts, a), substGen (ts, b))
    | TForall x => mapForall (fn t => substGen (ts, t)) x
    | t' => t'

  fun mapPred f ({cls, tys} : pred) = {cls = cls, tys = List.map f tys}

  fun instantiate ({vars, ctx, ty} : scheme, level, home) =
    let
      val ts = List.tabulate (vars, fn _ => newMeta (level, home))
    in
      (ts, List.map (mapPred (fn t => substGen (ts, t))) ctx, substGen (ts, ty))
    end

  (* ---- showing ---- *)

  fun nameOfKey k =
    let
      fun go i = if i >= size k then k else if String.sub (k, i) = #"\t" then String.extract (k, i + 1, NONE) else go (i + 1)
    in
      go 0
    end

  (* a rigid variable's name as written: a signature's `a_12` is `a` *)
  fun written name =
    let
      fun go i =
        if i <= 0 then name
        else if Char.isDigit (String.sub (name, i)) then go (i - 1)
        else if String.sub (name, i) = #"_" andalso i < size name - 1 then String.substring (name, 0, i)
        else name
    in
      go (size name - 1)
    end

  fun letters i = if i < 26 then str (Char.chr (97 + i)) else letters (i div 26 - 1) ^ str (Char.chr (97 + i mod 26))

  fun showWith gen =
    let
      (* M26: a polytype's bound variables by their written names, each
         primed until it is no other variable's name in the type *)
      val taken : string list ref = ref []
      val bound : (int * string) list ref = ref []
      fun namesIn (t, acc) =
        case repr t of
          TGen i => gen i :: acc
        | TRigid {id, name} => if id >= 0 then written name :: acc else acc
        | TMeta r => ("t" ^ Int.toString (metaId r)) :: acc
        | TAp (a, b) => namesIn (b, namesIn (a, acc))
        | TForall (_, ps, b) => namesIn (b, List.foldl (fn ({tys, ...}, acc) => List.foldl namesIn acc tys) acc ps)
        | _ => acc
      fun display name =
        if List.exists (fn n => n = name) (!taken) orelse List.exists (fn (_, n) => n = name) (!bound) then display (name ^ "'")
        else name
      fun atomic t = case repr t of TAp _ => false | _ => true
      fun go (prec, t) =
        case spine t of
          (TCon c, args) =>
            if isTupleCon c andalso length args = size c - 1 then "(" ^ String.concatWith ", " (List.map (fn a => go (0, a)) args) ^ ")"
            else
              (case args of
                 [a, b] => if c = arrowCon then paren (prec > 0, go (1, a) ^ " -> " ^ go (0, b)) else app (prec, c, [a, b])
               | [a] => if c = listCon then "[" ^ go (0, a) ^ "]" else app (prec, c, [a])
               | _ => app (prec, c, args))
        | (TForall (vs, ps, b), []) =>
            let
              val saved = !bound
              val names = List.map (fn ({id, name}, _) => let val n = display (written name) in bound := (id, n) :: !bound; n end) vs
              val text =
                (if null names then "" else "forall " ^ String.concatWith " " names ^ ". ") ^
                (case ps of
                   [] => ""
                 | [p] => pred p ^ " => "
                 | _ => "(" ^ String.concatWith ", " (List.map pred ps) ^ ") => ") ^ go (0, b)
            in
              bound := saved;
              paren (prec > 0, text)
            end
        | (h, []) => head h
        | (h, args) => paren (prec > 1, head h ^ " " ^ String.concatWith " " (List.map (fn a => go (2, a)) args))
      and app (prec, c, []) = nameOfKey c
        | app (prec, c, args) = paren (prec > 1, nameOfKey c ^ " " ^ String.concatWith " " (List.map (fn a => go (2, a)) args))
      and head t =
        case repr t of
          TCon c => nameOfKey c
        | TMeta r => "t" ^ Int.toString (metaId r)
        | TGen i => gen i
        | TRigid {id, name} =>
            if id < 0 then (case List.find (fn (i, _) => i = id) (!bound) of SOME (_, n) => n | NONE => written name)
            else written name
        | TAp _ => go (2, t)
        | TForall _ => go (2, t)
      and pred {cls, tys} = String.concatWith " " (nameOfKey cls :: List.map (fn a => go (2, a)) tys)
      and paren (true, s) = "(" ^ s ^ ")"
        | paren (false, s) = s
    in
      fn t => (taken := namesIn (t, []); bound := []; go (0, t))
    end

  val show = showWith (fn i => letters i)

  (* an argument of a predicate: in parentheses where it is an application *)
  fun showArg ty =
    let val t = show ty
    in if CharVector.exists (fn c => c = #" ") t andalso not (String.isPrefix "[" t) andalso not (String.isPrefix "(" t) then "(" ^ t ^ ")" else t end

  fun showPred ({cls, tys} : pred) = String.concatWith " " (nameOfKey cls :: List.map showArg tys)

  fun showScheme ({ctx, ty, ...} : scheme) =
    (case ctx of
       [] => ""
     | [p] => showPred p ^ " => "
     | ps => "(" ^ String.concatWith ", " (List.map showPred ps) ^ ") => ") ^ show ty
end
