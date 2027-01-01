(* Implements: HS_DS_ENV *)
structure HsDsEnv :> HS_DS_ENV =
struct
  structure M = StringMap
  structure T = HsTypes
  structure E = HsEvidence
  structure C = HsDsCore

  type program = {infer : HsInfer.env, evidence : HsEvidence.table, prelude : string * string -> string option,
                  library : string -> bool, entity : string * string * string -> string}

  val current : program option ref = ref NONE
  val primTypes : string M.map ref = ref M.empty
  val builtinCons : string M.map ref = ref M.empty
  val conFields : string list M.map ref = ref M.empty
  (* the keys each was given since `mark`, the latest first *)
  val primSet : string list ref = ref []
  val builtinSet : string list ref = ref []
  val fieldsSet : string list ref = ref []

  fun mark () = (primSet := []; builtinSet := []; fieldsSet := [])

  fun start p = (current := SOME p; primTypes := M.empty; builtinCons := M.empty; conFields := M.empty; mark ())

  fun continue p = current := SOME p

  type saved = {primTypes : string M.map, builtinCons : string M.map, conFields : string list M.map}

  fun save () = {primTypes = !primTypes, builtinCons = !builtinCons, conFields = !conFields}

  fun restore (s : saved) = (primTypes := #primTypes s; builtinCons := #builtinCons s; conFields := #conFields s; mark ())

  fun forget () = (primTypes := M.empty; builtinCons := M.empty; conFields := M.empty; mark ())

  type known = {primTypes : (string * string) list, builtinCons : (string * string) list,
                fields : (string * string list) list}

  fun known () = {primTypes = M.toList (!primTypes), builtinCons = M.toList (!builtinCons), fields = M.toList (!conFields)}

  fun primType (k, c) = (primTypes := M.insert (!primTypes, k, c); primSet := k :: !primSet)
  fun builtinCon (k, c) = (builtinCons := M.insert (!builtinCons, k, c); builtinSet := k :: !builtinSet)
  fun setFields (k, fs) = (conFields := M.insert (!conFields, k, fs); fieldsSet := k :: !fieldsSet)

  fun learn ({primTypes = ps, builtinCons = bs, fields = fs} : known) =
    (List.app primType ps; List.app builtinCon bs; List.app setFields fs)

  (* the entries of `now` whose keys `set` holds and `old` does not, by key:
     those of `M.toList now` that `old` has not, where every key `now`
     has and `old` has not is in `set` *)
  fun addedOf (old : 'a M.map, now : 'a M.map, set : string list) : (string * 'a) list =
    let val keys = List.foldl (fn (k, s) => if M.member (old, k) then s else M.insert (s, k, ())) M.empty set
    in List.rev (M.foldli (fn (k, (), acc) => case M.find (now, k) of SOME v => (k, v) :: acc | NONE => acc) [] keys) end

  fun addedSince (s : saved) : known =
    {primTypes = addedOf (#primTypes s, !primTypes, !primSet), builtinCons = addedOf (#builtinCons s, !builtinCons, !builtinSet),
     fields = addedOf (#conFields s, !conFields, !fieldsSet)}

  fun prog () = case !current of SOME p => p | NONE => raise Fail "HsDsEnv: no program"

  fun classes () = HsInfer.classes (#infer (prog ()))
  fun valueScheme k = HsInfer.valueScheme (#infer (prog ()), k)
  fun tyconKind k = HsInfer.tyconKind (#infer (prog ()), k)

  fun prelude (space, name) =
    case #prelude (prog ()) (space, name) of
      SOME k => k
    | NONE => raise Fail ("HsDsEnv: the Prelude exports no " ^ name)

  fun isLibrary id = #library (prog ()) id

  fun libraryEntity e = #entity (prog ()) e

  fun fieldsOf k = getOpt (M.find (!conFields, k), [])

  (* ---- Names ---- *)

  fun valueKey (HsAst.Name (_, {qual, name})) =
    if qual = "" then name else HsModules.key {space = HsModules.Value, home = qual, name = name}

  (* a key's module and name: `s<home>\t<name>`, or a built-in name *)
  fun split k =
    case CharVector.findi (fn (_, c) => c = #"\t") k of
      SOME (i, _) => (String.substring (k, 1, i - 1), String.extract (k, i + 1, NONE))
    | NONE => ("", k)

  fun homeOf k = #1 (split k)
  fun nameOf k = #2 (split k)

  fun coreName k = case split k of ("", n) => n | (h, n) => h ^ "." ^ n

  fun isPrimType k = M.member (!primTypes, k)

  fun tyconName k = case M.find (!primTypes, k) of SOME c => c | NONE => coreName k

  fun conName k = case M.find (!builtinCons, k) of SOME c => c | NONE => coreName k

  fun dictCon cls = "%dict:" ^ coreName cls

  fun dfunName id =
    case CharVector.findi (fn (_, c) => c = #"@") id of
      SOME (i, _) => "%inst:" ^ coreName (String.substring (id, 0, i)) ^ "@" ^ coreName (String.extract (id, i + 1, NONE))
    | NONE => "%inst:" ^ id

  fun superName (c, s) = "%super:" ^ coreName c ^ ">" ^ coreName s

  fun defaultName m = "%dm:" ^ coreName m

  (* ---- Scopes ---- *)

  type env = {vars : (Core.atom * Core.ty) M.map, tyvars : Core.kind M.map}

  val empty : env = {vars = M.empty, tyvars = M.empty}

  fun bind ({vars, tyvars} : env, x, a, t) : env = {vars = M.insert (vars, x, (a, t)), tyvars = tyvars}

  fun lookup ({vars, ...} : env, x) = M.find (vars, x)

  fun bindTypes ({vars, tyvars} : env, vs) : env =
    {vars = vars, tyvars = List.foldl (fn ((a, k), m) => M.insert (m, a, k)) tyvars vs}

  fun typeVars ({tyvars, ...} : env) = M.toList tyvars

  (* ---- Types ---- *)

  (* a polytype's own variable in Core: its name and its number, apart
     from the checker's rigid variables', `a_12` *)
  fun boundName (id, name) = name ^ "_f" ^ Int.toString (~ id)

  fun kindOf k =
    case T.defaultKind k of
      T.KFun (a, b) => Core.Arrow (kindOf a, kindOf b)
    | _ => Core.Star

  fun conv (env : env, gens : Core.ty list) t =
    let
      val (h, args) = T.spine t
      val cargs = List.map (conv (env, gens)) args
      fun applied c = Core.apply (c, cargs)
    in
      case T.repr h of
        T.TCon k =>
          if k = T.arrowCon then
            (case cargs of
               [a, b] => Core.TFun (a, b)
             | _ => Core.apply (Core.TCon "->", cargs))
          else applied (Core.TCon (tyconName k))
      | T.TRigid {id, name} =>
          if id < 0 then applied (Core.TVar (boundName (id, name)))
          else if M.member (#tyvars env, name) then applied (Core.TVar name)
          else if null cargs then C.unitTy
          else applied (Core.TVar name)
      | T.TGen i =>
          if i < length gens then applied (List.nth (gens, i))
          else raise Fail "HsDsEnv: a scheme's variable out of range"
      | T.TMeta _ => C.unitTy
      | T.TAp _ => raise Fail "HsDsEnv: a type's spine"
      (* a polytype (M26): Core's forall over its variables, its context's
         dictionaries its first parameters, as a scheme's are *)
      | T.TForall (vs, ps, b) =>
          let
            val names = List.map (fn ({id, name}, k) => (boundName (id, name), kindOf k)) vs
            val env' = bindTypes (env, names)
            val dts = List.map (fn {cls, tys} => List.foldl (fn (t, f) => Core.TApp (f, t)) (Core.TCon (tyconName cls))
                                                   (List.map (conv (env', gens)) tys)) ps
          in
            applied (List.foldr (fn ((a, k), r) => Core.TForall (a, k, r)) (List.foldr Core.TFun (conv (env', gens) b) dts) names)
          end
    end

  fun ty env t = conv (env, []) t
  fun tyGen (env, gens) t = conv (env, gens) t

  fun dictTy (cls, tys) = List.foldl (fn (t, f) => Core.TApp (f, t)) (Core.TCon (tyconName cls)) tys

  fun predTy env ({cls, tys} : T.pred) = dictTy (cls, List.map (ty env) tys)

  fun foralls (ks, t) = List.foldr (fn ((a, k), r) => Core.TForall (a, k, r)) t ks

  fun scheme env ({vars, ctx, ty = t} : E.scheme) =
    let
      val env' = bindTypes (env, List.map (fn v => (v, Core.Star)) vars)
      val dts = List.map (predTy env') ctx
      val body = ty env' t
      val ks = C.inferKinds (vars, fn a => M.find (#tyvars env, a), dts @ [body])
    in
      (foralls (ks, List.foldr Core.TFun body dts), ks)
    end

  fun genScheme ({vars, ctx, ty = t} : T.scheme) =
    let
      val names = List.tabulate (vars, fn i => "g" ^ Int.toString (i + 1))
      val gens = List.map Core.TVar names
      val dts = List.map (fn {cls, tys} => dictTy (cls, List.map (tyGen (empty, gens)) tys)) ctx
      val body = tyGen (empty, gens) t
      val ks = C.inferKinds (names, fn _ => NONE, dts @ [body])
    in
      foralls (ks, List.foldr Core.TFun body dts)
    end

  fun ioTy t = Core.TApp (Core.TCon "IO", t)

  (* ---- Records ---- *)

  fun records (kind, span) = E.find (#evidence (prog ()), E.node (kind, span))

  fun useOf span =
    case List.find (fn E.Use _ => true | _ => false) (records ("use", span)) of
      SOME (E.Use r) => r
    | _ => {tys = [], dicts = []}

  fun bindOf span = case records ("bind", span) of r :: _ => SOME r | [] => NONE

  fun overloadedOf (kind, span) =
    case List.find (fn E.Overloaded _ => true | _ => false) (records (kind, span)) of
      SOME (E.Overloaded {ty = t, dicts}) => (t, dicts)
    | _ => raise Fail ("HsDsEnv: no record " ^ E.node (kind, span))

  (* a string literal's record under OverloadedStrings (M22c), where its
     type is not String: at String it is the string itself, as GHC's is
     (its shortCutLit and tidyNPat) *)
  fun overloadedString (kind, span) =
    case List.find (fn E.Overloaded _ => true | _ => false) (records (kind, span)) of
      SOME (E.Overloaded {ty = t, dicts}) =>
        (case t of
           T.TAp (T.TCon l, T.TCon c) =>
             if l = T.listCon andalso SOME c = #prelude (prog ()) ("t", "Char") then NONE else SOME (t, dicts)
         | _ => SOME (t, dicts))
    | _ => NONE

  (* ---- Expressions ---- *)

  fun declared name =
    case C.valueType name of
      SOME t => C.var (name, t)
    | NONE => raise Fail ("HsDsEnv: " ^ name ^ " is not declared")

  fun global key = declared (coreName key)

  (* the types a dictionary is of, its class's applied to them *)
  fun dictArgs t =
    let
      fun go (Core.TApp (f, a), acc) = go (f, a :: acc)
        | go (Core.TCon _, acc) = acc
        | go (_, _) = raise Fail ("HsDsEnv: " ^ CoreText.showTy t ^ " is no dictionary's type")
    in
      case Core.stripEval t of
        t' as Core.TApp _ => go (t', [])
      | t' => raise Fail ("HsDsEnv: " ^ CoreText.showTy t' ^ " is no dictionary's type")
    end

  fun dict env d =
    case d of
      E.DParam p =>
        (case lookup (env, p) of
           SOME (a, t) => (Core.Atom a, t)
         | NONE => raise Fail ("HsDsEnv: the dictionary parameter " ^ p ^ " is not in scope"))
    | E.DInst {inst, tys, args} =>
        C.appAtoms (C.app (declared (dfunName inst), List.map (Core.TyArg o ty env) tys), List.map (dict env) args)
    | E.DSuper {dict = d', cls, super} =>
        let val x = dict env d'
        in C.appAtoms (C.app (declared (superName (cls, super)), List.map Core.TyArg (dictArgs (#2 x))), [x]) end

  fun instantiate env (f, tys, dicts) =
    C.appAtoms (C.app (f, List.map (Core.TyArg o ty env) tys), List.map (dict env) dicts)

  fun method env (key, tys, dicts) = C.appAtoms (C.app (global key, List.map Core.TyArg tys), dicts)

  fun superDict env (d, cls, super) =
    case HsClasses.superPath (classes (), cls, super) of
      SOME path =>
        let
          fun walk (d, c :: (rest as s :: _)) = walk (E.DSuper {dict = d, cls = c, super = s}, rest)
            | walk (d, _) = d
        in
          walk (d, path)
        end
    | NONE => raise Fail ("HsDsEnv: " ^ coreName super ^ " is no superclass of " ^ coreName cls)

  (* ---- Literals ---- *)

  (* the type constructor of the instance a dictionary is, where it is one
     at no types *)
  fun knownTycon d =
    case d of
      E.DInst {inst, tys = [], args = []} =>
        (case CharVector.findi (fn (_, c) => c = #"@") inst of
           SOME (i, _) => SOME (String.extract (inst, i + 1, NONE))
         | NONE => NONE)
    | _ => NONE

  fun isPrelude (d, name) =
    case knownTycon d of
      SOME tc => (case #prelude (prog ()) ("t", name) of SOME k => k = tc | NONE => false)
    | NONE => false

  fun litAtom l = (Core.Atom (Core.Lit l), Core.TEval (Core.litTy l))

  fun inIntRange i = (ignore (Int.fromLarge i); true) handle Overflow => false

  fun integerLit env (i, t, num) =
    if isPrelude (num, "Int") andalso inIntRange i then litAtom (Core.LInt i)
    else if isPrelude (num, "Integer") then litAtom (Core.LInteger i)
    else C.appAtoms (method env (prelude ("v", "fromInteger"), [ty env t], [dict env num]), [litAtom (Core.LInteger i)])

  (* the value of a floating literal's text, n / d in lowest terms *)
  fun rational text =
    let
      val {negative, mantissa, exponent, binary} = HsToken.floating text
      val zero = IntInf.fromInt 0
      val one = IntInf.fromInt 1
      val base = IntInf.fromInt (if binary then 2 else 10)
      val (n, d) =
        if IntInf.>= (exponent, zero) then (IntInf.* (mantissa, IntInf.pow (base, IntInf.toInt exponent)), one)
        else (mantissa, IntInf.pow (base, IntInf.toInt (IntInf.~ exponent)))
      val r = Rational.make (if negative then IntInf.~ n else n, d)
    in
      (Rational.num r, Rational.den r)
    end

  (* The value nearest m * 2 ^ e (m >= 0) of a binary floating type of
     `bits` significant bits, the least exponent `least` (its subnormals')
     and the bound 2 ^ `top`, ties to even, as `a * 10 ^ x` of `digits`
     significant digits at most, which read back to it: `NONE` at or past
     the bound. *)
  fun nearest {bits, least, top, digits} (m, e) =
    let
      val zero = IntInf.fromInt 0
      val two = IntInf.fromInt 2
      fun pow2 n = IntInf.pow (two, n)
      val width = if m = zero then 0 else IntInf.log2 m + 1
      val magnitude = IntInf.+ (IntInf.fromInt width, e)
    in
      if m = zero orelse IntInf.< (magnitude, IntInf.fromInt (least - 1)) then SOME (zero, 0)
      else if IntInf.> (magnitude, IntInf.fromInt (top + 1)) then NONE
      else
        let
          val e = IntInf.toInt e
          val q = Int.max (width + e - bits, least)
          val mm =
            if e >= q then IntInf.* (m, pow2 (e - q))
            else
              let
                val (quo, r) = IntInf.divMod (m, pow2 (q - e))
                val half = pow2 (q - e - 1)
              in
                if IntInf.> (r, half) orelse (r = half andalso IntInf.rem (quo, two) <> zero)
                then IntInf.+ (quo, IntInf.fromInt 1) else quo
              end
        in
          if mm <> zero andalso IntInf.log2 mm + 1 + q > top then NONE
          else
            let
              val (a, x) = if q >= 0 then (IntInf.* (mm, pow2 q), 0) else (IntInf.* (mm, IntInf.pow (IntInf.fromInt 5, ~q)), q)
              val n = size (IntInf.toString a)
            in
              if n <= digits then SOME (a, x)
              else
                let
                  val p = IntInf.pow (IntInf.fromInt 10, n - digits)
                  val (quo, r) = IntInf.divMod (a, p)
                in
                  SOME (if IntInf.>= (IntInf.* (r, two), p) then IntInf.+ (quo, IntInf.fromInt 1) else quo, x + n - digits)
                end
            end
        end
    end

  (* A floating literal's text as Core's literal of a Double (`double`) or
     a Float holds it: the Report's own as written; one with a sign
     (NegativeLiterals) or underscores (NumericUnderscores) as `m e x`,
     `m * 10 ^ x` exactly; and a hexadecimal one (HexFloatLiterals) as the
     type's value nearest it, in the digits that read back to it, `1e400`
     or `1e50` past the type's bound, an infinity. *)
  fun coreText (double, text) =
    if not (String.isPrefix "-" text) andalso not (CharVector.exists (fn c => c = #"_" orelse c = #"x" orelse c = #"X") text)
    then text
    else
      let
        val {negative, mantissa, exponent, binary} = HsToken.floating text
        fun signed (neg, v) = (if neg then "-" else "") ^ IntInf.toString v
        fun written (m, x) = signed (negative, m) ^ "e" ^ signed (IntInf.< (x, IntInf.fromInt 0), IntInf.abs x)
        val format =
          if double then {bits = 53, least = ~1074, top = 1024, digits = 17}
          else {bits = 24, least = ~149, top = 128, digits = 9}
      in
        if not binary then written (mantissa, exponent)
        else
          case nearest format (mantissa, exponent) of
            SOME (a, x) => written (a, IntInf.fromInt x)
          | NONE => (if negative then "-" else "") ^ (if double then "1e400" else "1e50")
      end

  fun rationalLit env (text, t, frac) =
    if isPrelude (frac, "Double") then litAtom (Core.LDouble (coreText (true, text)))
    else if isPrelude (frac, "Float") then litAtom (Core.LFloat (coreText (false, text)))
    else
      let
        val (n, d) = rational text
        val r = C.con (conName (libraryEntity ("v", "Ratio", ":%")), [Core.TCon "Integer"],
                       [litAtom (Core.LInteger n), litAtom (Core.LInteger d)])
      in
        C.appAtoms (method env (prelude ("v", "fromRational"), [ty env t], [dict env frac]), [r])
      end

  fun negativeZero l =
    case l of
      HsAst.LInt (i, s) =>
        if i = IntInf.fromInt 0 andalso String.isPrefix "-" s then SOME (HsAst.LInt (i, String.extract (s, 1, NONE)))
        else NONE
    | HsAst.LFloat s =>
        if String.isPrefix "-" s andalso #mantissa (HsToken.floating s) = IntInf.fromInt 0 then
          SOME (HsAst.LFloat (String.extract (s, 1, NONE)))
        else NONE
    | _ => NONE

  (* a code point in UTF-8 (including surrogates, which Haskell Char spans) *)
  fun utf8 c =
    if c >= 0xD800 andalso c <= 0xDFFF then
      let
        fun byte b = String.str (Char.chr b)
        fun cont (v, below) = byte (128 + (v div below) mod 64)
      in byte (224 + c div 4096) ^ cont (c, 64) ^ cont (c, 1) end
    else Utf8.encode c

  fun stringLit [] = C.con ("[]", [Core.TCon "Char"], [])
    | stringLit cs =
        C.appAtoms (declared "primUnpackString", [litAtom (Core.LStr (String.concat (List.map utf8 cs)))])

  fun fromStringLit env (cs, t, isString) =
    C.appAtoms (method env (libraryEntity ("v", "Data.String", "fromString"), [ty env t], [dict env isString]),
                [stringLit cs])

  (* ---- Core's own types as Haskell sees them ---- *)

  val world = Core.TCon "World"

  fun haskellForm t =
    case t of
      Core.TEval u => haskellForm u
    | Core.TFun (Core.TCon "World", Core.TUTuple [Core.TCon "World", x]) => ioTy (haskellForm x)
    | Core.TFun (Core.TCon "World", Core.TCon "World") => ioTy C.unitTy
    | Core.TFun (a, b) => Core.TFun (haskellForm a, haskellForm b)
    | Core.TForall (a, k, b) => Core.TForall (a, k, haskellForm b)
    | Core.TApp (f, a) => Core.TApp (haskellForm f, haskellForm a)
    | Core.TUTuple ts => Core.TUTuple (List.map haskellForm ts)
    | _ => t

  fun matchType (p, vars, t) =
    let
      val s : (string * Core.ty) list ref = ref []
      fun m (pt, u) =
        case (pt, u) of
          (Core.TVar a, _) =>
            if List.exists (fn v => v = a) vars then
              (case List.find (fn (b, _) => b = a) (!s) of
                 SOME (_, u') => Core.equalTy (u', u)
               | NONE => (s := (a, u) :: !s; true))
            else (case u of Core.TVar b => a = b | _ => false)
        | (Core.TCon c, Core.TCon d) => c = d
        | (Core.TApp (f, a), Core.TApp (g, b)) => m (f, g) andalso m (a, b)
        | (Core.TFun (a, b), Core.TFun (c, d)) => m (a, c) andalso m (b, d)
        | _ => false
    in
      if m (haskellForm p, haskellForm t) then
        SOME (List.map (fn v => case List.find (fn (b, _) => b = v) (!s) of SOME (_, u) => u | NONE => C.unitTy) vars)
      else NONE
    end

  (* every ! of t gone *)
  fun noEval t =
    case t of
      Core.TEval u => noEval u
    | Core.TFun (a, b) => Core.TFun (noEval a, noEval b)
    | Core.TForall (a, k, b) => Core.TForall (a, k, noEval b)
    | Core.TApp (f, a) => Core.TApp (noEval f, noEval a)
    | Core.TUTuple ts => Core.TUTuple (List.map noEval ts)
    | _ => t

  fun sameUpToEval (a, b) = Core.equalTy (noEval a, noEval b)

  (* `toHaskell (x, want)`: x, of a type of Core's making, as `want` *)
  fun toHaskell ((e, have), want) =
    case (Core.stripEval have, want) of
      (Core.TForall (_, _, _), Core.TForall (a, k, w)) =>
        let val inner = toHaskell (C.app ((e, have), [Core.TyArg (Core.TVar a)]), w)
        in C.lam ([Core.TyBinder (a, k)], inner) end
    | (_, Core.TForall (a, k, w)) =>
        (* a type the primitive does not take, as exit's result *)
        C.lam ([Core.TyBinder (a, k)], toHaskell ((e, have), w))
    | (Core.TFun (Core.TCon "World", r), Core.TApp (Core.TCon "IO", t)) =>
        let
          val w = C.fresh "w"
          val call = C.app ((e, have), [Core.ValArg (Core.Var w)])
          val result = Core.TUTuple [world, t]
          val body =
            case r of
              Core.TUTuple [_, xt] =>
                let
                  val w1 = C.fresh "w"
                  val x = C.fresh "r"
                  val y = C.fresh "y"
                  val (inner, _) =
                    C.let_ (y, t, toHaskell (C.var (x, xt), t),
                            (Core.UTuple [Core.Var w1, Core.Var y], result))
                in
                  (Core.Case (#1 call, C.fresh "u", [Core.AltUTuple ([w1, x], inner)]), result)
                end
            | Core.TCon "World" =>
                let
                  val w1 = C.fresh "w"
                  val y = C.fresh "y"
                  val value = if Core.equalTy (t, C.unitTy) then C.unitVal () else C.fail ("exn_error", "an action that ends the program returned", t)
                  val (inner, _) = C.let_ (y, t, value, (Core.UTuple [Core.Var w1, Core.Var y], result))
                in
                  (Core.Case (#1 call, w1, [Core.AltDefault inner]), result)
                end
            | _ => raise Fail ("HsDsEnv: an action of " ^ CoreText.showTy have)
        in
          C.cast (C.lam ([Core.ValBinder (w, world)], body), want)
        end
    | (Core.TFun _, Core.TFun _) =>
        let
          (* the parameters, and what each is made for Core: up to an
             action's state, which is the action's own *)
          fun params (have, want) =
            case (Core.stripEval have, want) of
              (Core.TFun (Core.TCon "World", _), _) => ([], want)
            | (Core.TFun (hp, hr), Core.TFun (wp, wr)) =>
                let val (ps, res) = params (hr, wr) in ((C.fresh "a", hp, wp) :: ps, res) end
            | _ => ([], want)
          val (ps, res) = params (have, want)
          (* evaluated, those that are to be, once every one is given: so a
             function of two arguments is one of Core and of Mid, and given
             one it is a value, whatever that is *)
          fun apply (f, []) = toHaskell (f, res)
            | apply (f, (x, hp, wp) :: ps) = toCoreAtom (C.var (x, wp), hp, fn (a, _) => apply (C.app (f, [Core.ValArg a]), ps))
        in
          C.lam (List.map (fn (x, _, wp) => Core.ValBinder (x, wp)) ps, apply ((e, have), ps))
        end
    | _ =>
        if sameUpToEval (have, want) then (e, have)
        else raise Fail ("HsDsEnv: " ^ CoreText.showTy have ^ " cannot be made " ^ CoreText.showTy want)

  (* `toCoreAtom (x, target, k)`: k given the atom of x as Core's `target`,
     evaluated where it is `!`, in the scope of the case that forces it *)
  and toCoreAtom (x, target, k) =
    case target of
      Core.TEval tt => toCoreAtom (x, tt, fn (a, t) => C.force ((Core.Atom a, t), fn (v, vt) => k (Core.Var v, vt)))
    | _ => C.atom (toCore (x, target), k)

  (* `toCore (x, target)`: x, of a Haskell type, as Core's lazy `target` *)
  and toCore ((e, et), target) =
    case (Core.stripEval et, target) of
      (_, Core.TEval tt) => toCore ((e, et), tt)
    | (Core.TApp (Core.TCon "IO", t), Core.TFun (Core.TCon "World", r)) =>
        let val rep = Core.TFun (world, Core.TUTuple [world, t])
        in
          if Core.equalTy (rep, target) then C.cast ((e, et), rep)
          else toCore (C.cast ((e, et), rep), target)
        end
    | (Core.TFun (Core.TCon "World", Core.TUTuple [_, xt]), Core.TFun (Core.TCon "World", Core.TUTuple [_, tt])) =>
        if Core.equalTy (xt, tt) then (e, et)
        else raise Fail ("HsDsEnv: an action of " ^ CoreText.showTy et ^ " made one of " ^ CoreText.showTy target)
    | (Core.TFun (wp, _), Core.TFun (hp, hr)) =>
        let
          val y = C.fresh "a"
          val body = C.atom (toHaskell (C.var (y, hp), wp), fn (a, _) => toCore (C.app ((e, et), [Core.ValArg a]), hr))
        in
          C.lam ([Core.ValBinder (y, hp)], body)
        end
    | _ =>
        if sameUpToEval (et, target) then (e, et)
        else raise Fail ("HsDsEnv: " ^ CoreText.showTy et ^ " cannot be made Core's " ^ CoreText.showTy target)
end
