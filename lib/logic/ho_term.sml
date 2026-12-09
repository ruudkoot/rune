(* Simply-typed higher-order signatures and locally nameless lambda terms
   supporting beta-eta normalization and lossless FO/HO embeddings
   (docs/plans/lib/logic.md, M2). *)

(* Implements: HO_TERM *)
structure HoTerm :> HO_TERM =
struct
  datatype ty =
      Base of Signature.sort_id
    | Arrow of ty * ty

  type ho_sym_id = int

  type ho_var = {name : string, index : int, ty : ty}
  type meta_var = {name : string, index : int, ty : ty}

  type binder_spec = {
    keyword : string,
    unicodeKeyword : string option,
    separator : string,
    precedence : int
  }

  type ho_sym_info = {
    id : ho_sym_id,
    name : string,
    ty : ty,
    syntax : Signature.syntax_spec option,
    binder : binder_spec option
  }

  datatype t =
      Bound of int
    | Free of ho_var
    | Meta of meta_var
    | Const of ho_sym_id
    | Lam of string * ty * t
    | App of t * t

  val maxBetaSteps : int = 200000

  (* ---- Internal Persistent AVL Map ---- *)

  datatype ('k, 'v) avl =
      Empty
    | Node of int * ('k, 'v) avl * 'k * 'v * ('k, 'v) avl

  fun avlHeight Empty = 0
    | avlHeight (Node (h, _, _, _, _)) = h

  fun avlMk (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      Node (1 + (if hl >= hr then hl else hr), l, k, v, r)
    end

  fun avlBalance (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, ll, lk, lv, lr) =>
             if avlHeight ll >= avlHeight lr then
               avlMk (ll, lk, lv, avlMk (lr, k, v, r))
             else
               (case lr of
                  Node (_, lrl, lrk, lrv, lrr) =>
                    avlMk (avlMk (ll, lk, lv, lrl), lrk, lrv, avlMk (lrr, k, v, r))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, rl, rk, rv, rr) =>
             if avlHeight rr >= avlHeight rl then
               avlMk (avlMk (l, k, v, rl), rk, rv, rr)
             else
               (case rl of
                  Node (_, rll, rlk, rlv, rlr) =>
                    avlMk (avlMk (l, k, v, rll), rlk, rlv, avlMk (rlr, rk, rv, rr))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else
        avlMk (l, k, v, r)
    end

  fun avlLookup (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k) : 'v option =
    case tree of
      Empty => NONE
    | Node (_, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlLookup cmp (l, key)
         | GREATER => avlLookup cmp (r, key)
         | EQUAL => SOME v)

  fun avlInsert (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl =
    case tree of
      Empty => Node (1, Empty, key, value, Empty)
    | Node (h, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlBalance (avlInsert cmp (l, key, value), k, v, r)
         | GREATER => avlBalance (l, k, v, avlInsert cmp (r, key, value))
         | EQUAL => Node (h, l, key, value, r))

  fun avlFoldr (f : 'k * 'v * 'a -> 'a) (acc : 'a) (tree : ('k, 'v) avl) : 'a =
    case tree of
      Empty => acc
    | Node (_, l, k, v, r) =>
        let
          val accR = avlFoldr f acc r
          val accM = f (k, v, accR)
        in
          avlFoldr f accM l
        end

  type ho_sig = {
    fo : Signature.t,
    symCount : int,
    symsById : (ho_sym_id, ho_sym_info) avl,
    symsByName : (string, ho_sym_id) avl,
    foToHo : (Signature.symbol_id, ho_sym_id) avl,
    hoToFo : (ho_sym_id, Signature.symbol_id) avl
  }

  type meta_subst = (meta_var, t) avl

  (* ---- Types & Ordering ---- *)

  fun mkArrow (args : ty list, res : ty) : ty =
    List.foldr (fn (a, acc) => Arrow (a, acc)) res args

  fun splitArrow (ty0 : ty) : ty list * ty =
    let
      fun go (Arrow (a, b), revArgs) = go (b, a :: revArgs)
        | go (res, revArgs) = (List.rev revArgs, res)
    in
      go (ty0, [])
    end

  fun compareTy (Base s1, Base s2) = Signature.compareSort (s1, s2)
    | compareTy (Base _, Arrow _) = LESS
    | compareTy (Arrow _, Base _) = GREATER
    | compareTy (Arrow (a1, b1), Arrow (a2, b2)) =
        (case compareTy (a1, a2) of
           EQUAL => compareTy (b1, b2)
         | ord => ord)

  fun compareSym (a : ho_sym_id, b : ho_sym_id) : order =
    Int.compare (a, b)

  fun compareVar (a : ho_var, b : ho_var) : order =
    case String.compare (#name a, #name b) of
      EQUAL =>
        (case Int.compare (#index a, #index b) of
           EQUAL => compareTy (#ty a, #ty b)
         | ord => ord)
    | ord => ord

  fun compareMeta (a : meta_var, b : meta_var) : order =
    case String.compare (#name a, #name b) of
      EQUAL =>
        (case Int.compare (#index a, #index b) of
           EQUAL => compareTy (#ty a, #ty b)
         | ord => ord)
    | ord => ord

  fun equalVar (a : ho_var, b : ho_var) : bool =
    #index a = #index b andalso #name a = #name b andalso #ty a = #ty b

  fun equalMeta (a : meta_var, b : meta_var) : bool =
    #index a = #index b andalso #name a = #name b andalso #ty a = #ty b

  (* ---- Higher-Order Signature Validation & Operations ---- *)

  fun hasSort (fo : Signature.t, sid : Signature.sort_id) : bool =
    (ignore (Signature.sortName (fo, sid)); true)
    handle Signature.LogicError _ => false

  fun validateTy (fo : Signature.t, ctx : string, ty0 : ty) : unit =
    let
      fun go (d : int, t0 : ty) : unit =
        if d > Term.maxTermDepth then
          raise Signature.LogicError (ctx ^ ": maximum type nesting depth exceeded")
        else
          case t0 of
            Base sid =>
              if hasSort (fo, sid) then ()
              else raise Signature.LogicError (ctx ^ ": unknown base sort in type")
          | Arrow (a, b) => (go (d + 1, a); go (d + 1, b))
    in
      go (0, ty0)
    end

  fun validateSyntax (expectedArity : int, syn : Signature.syntax_spec) : unit =
    let
      val parts = #parts syn
      fun walk ([], _, holes, toks) = (holes, toks)
        | walk (Signature.Hole :: rest, prevHole, holes, toks) =
            if prevHole then
              raise Signature.LogicError
                "HoTerm.addConst: mixfix syntax cannot contain consecutive holes"
            else
              walk (rest, true, holes + 1, toks)
        | walk (Signature.Token tok :: rest, _, holes, toks) =
            if tok = "" then
              raise Signature.LogicError
                "HoTerm.addConst: mixfix syntax token must be non-empty"
            else
              walk (rest, false, holes, toks + 1)

      fun checkUnicode ([], n, expected) =
            if n = expected then ()
            else
              raise Signature.LogicError
                ("HoTerm.addConst: unicode token count mismatch (expected "
                 ^ Int.toString expected ^ ", got " ^ Int.toString n ^ ")")
        | checkUnicode (tok :: rest, n, expected) =
            if tok = "" then
              raise Signature.LogicError
                "HoTerm.addConst: unicode token must be non-empty"
            else
              checkUnicode (rest, n + 1, expected)
    in
      case parts of
        [] => raise Signature.LogicError "HoTerm.addConst: mixfix syntax parts must be non-empty"
      | _ =>
          let
            val (holes, toks) = walk (parts, false, 0, 0)
          in
            if toks = 0 then
              raise Signature.LogicError
                "HoTerm.addConst: mixfix syntax must contain at least one token"
            else if holes <> expectedArity then
              raise Signature.LogicError
                ("HoTerm.addConst: mixfix hole count mismatch (expected "
                 ^ Int.toString expectedArity ^ ", got " ^ Int.toString holes ^ ")")
            else
              case #unicodeTokens syn of
                NONE => ()
              | SOME utoks => checkUnicode (utoks, 0, toks)
          end
    end

  fun validateBinder (ty0 : ty, bspec : binder_spec) : unit =
    let
      val () =
        if #keyword bspec = "" then
          raise Signature.LogicError "HoTerm.addConst: binder keyword must be non-empty"
        else ()
      val () =
        if #separator bspec = "" then
          raise Signature.LogicError "HoTerm.addConst: binder separator must be non-empty"
        else ()
      val () =
        case #unicodeKeyword bspec of
          NONE => ()
        | SOME "" =>
            raise Signature.LogicError "HoTerm.addConst: binder unicodeKeyword must be non-empty"
        | SOME _ => ()
    in
      case ty0 of
        Arrow (Arrow (_, _), _) => ()
      | _ =>
          raise Signature.LogicError
            "HoTerm.addConst: binder constant must have higher-order type (a -> b) -> c"
    end

  fun fromFoSig (fo0 : Signature.t) : ho_sig =
    let
      val emptyHs : ho_sig = {
        fo = fo0,
        symCount = 0,
        symsById = Empty,
        symsByName = Empty,
        foToHo = Empty,
        hoToFo = Empty
      }
      fun liftOne (foSym : Signature.symbol_id, hs : ho_sig) : ho_sig =
        let
          val finfo = Signature.symbolInfo (fo0, foSym)
          val id = #symCount hs
          val liftedTy = mkArrow (List.map Base (#argSorts finfo), Base (#resultSort finfo))
          val hinfo : ho_sym_info = {
            id = id,
            name = #name finfo,
            ty = liftedTy,
            syntax = #syntax finfo,
            binder = NONE
          }
        in
          {
            fo = #fo hs,
            symCount = id + 1,
            symsById = avlInsert Int.compare (#symsById hs, id, hinfo),
            symsByName = avlInsert String.compare (#symsByName hs, #name finfo, id),
            foToHo = avlInsert Signature.compareSymbol (#foToHo hs, foSym, id),
            hoToFo = avlInsert Int.compare (#hoToFo hs, id, foSym)
          }
        end
    in
      List.foldl liftOne emptyHs (Signature.symbols fo0)
    end

  fun foSig (hs : ho_sig) : Signature.t = #fo hs

  fun addSort (hs : ho_sig, name : string) : ho_sig * Signature.sort_id =
    let
      val (fo', sid) = Signature.addSort (#fo hs, name)
      val hs' : ho_sig = {
        fo = fo',
        symCount = #symCount hs,
        symsById = #symsById hs,
        symsByName = #symsByName hs,
        foToHo = #foToHo hs,
        hoToFo = #hoToFo hs
      }
    in
      (hs', sid)
    end

  fun findConst (hs : ho_sig, name : string) : ho_sym_id option =
    avlLookup String.compare (#symsByName hs, name)

  fun requireConst (hs : ho_sig, name : string) : ho_sym_id =
    case findConst (hs, name) of
      SOME id => id
    | NONE => raise Signature.LogicError ("HoTerm.requireConst: unknown constant \"" ^ name ^ "\"")

  fun constInfo (hs : ho_sig, id : ho_sym_id) : ho_sym_info =
    case avlLookup Int.compare (#symsById hs, id) of
      SOME info => info
    | NONE =>
        raise Signature.LogicError ("HoTerm.constInfo: unknown ho_sym_id " ^ Int.toString id)

  fun consts (hs : ho_sig) : ho_sym_id list =
    List.tabulate (#symCount hs, fn i => i)

  fun addConst
        (hs : ho_sig,
         {name, ty, syntax, binder} : {
           name : string,
           ty : ty,
           syntax : Signature.syntax_spec option,
           binder : binder_spec option
         }) : ho_sig * ho_sym_id =
    if name = "" then
      raise Signature.LogicError "HoTerm.addConst: constant name must be non-empty"
    else if #symCount hs >= Signature.maxSymbols then
      raise Signature.LogicError "HoTerm.addConst: maximum number of constants exceeded"
    else
      case findConst (hs, name) of
        SOME _ =>
          raise Signature.LogicError ("HoTerm.addConst: duplicate constant \"" ^ name ^ "\"")
      | NONE =>
          let
            val () = validateTy (#fo hs, "HoTerm.addConst", ty)
            val (argTys, _) = splitArrow ty
            val () =
              case syntax of
                NONE => ()
              | SOME syn => validateSyntax (List.length argTys, syn)
            val () =
              case binder of
                NONE => ()
              | SOME bspec => validateBinder (ty, bspec)
            val id = #symCount hs
            val info : ho_sym_info = {
              id = id,
              name = name,
              ty = ty,
              syntax = syntax,
              binder = binder
            }
            val hs' : ho_sig = {
              fo = #fo hs,
              symCount = id + 1,
              symsById = avlInsert Int.compare (#symsById hs, id, info),
              symsByName = avlInsert String.compare (#symsByName hs, name, id),
              foToHo = #foToHo hs,
              hoToFo = #hoToFo hs
            }
          in
            (hs', id)
          end

  (* ---- Locally Nameless Term Operations ---- *)

  fun mkApp (head : t, args : t list) : t =
    List.foldl (fn (arg, acc) => App (acc, arg)) head args

  fun stripApp (tm : t) : t * t list =
    let
      fun go (App (f, a), acc) = go (f, a :: acc)
        | go (head, acc) = (head, acc)
    in
      go (tm, [])
    end

  fun shift (delta : int, cutoff : int, tm : t) : t =
    if delta = 0 then tm
    else
      case tm of
        Bound j => if j >= cutoff then Bound (j + delta) else tm
      | Free _ => tm
      | Meta _ => tm
      | Const _ => tm
      | Lam (name, ty, body) => Lam (name, ty, shift (delta, cutoff + 1, body))
      | App (f, a) => App (shift (delta, cutoff, f), shift (delta, cutoff, a))

  fun isLocallyClosed (tm : t) : bool =
    let
      fun go (cutoff : int, node : t) : bool =
        case node of
          Bound j => j >= 0 andalso j < cutoff
        | Free _ => true
        | Meta _ => true
        | Const _ => true
        | Lam (_, _, body) => go (cutoff + 1, body)
        | App (f, a) => go (cutoff, f) andalso go (cutoff, a)
    in
      go (0, tm)
    end

  fun hasBound (target : int, tm : t) : bool =
    case tm of
      Bound j => j = target
    | Free _ => false
    | Meta _ => false
    | Const _ => false
    | Lam (_, _, body) => hasBound (target + 1, body)
    | App (f, a) => hasBound (target, f) orelse hasBound (target, a)

  fun openTerm (body : t, replacement : t) : t =
    let
      val repClosed = isLocallyClosed replacement
      fun go (k : int, node : t) : t =
        case node of
          Bound j =>
            if j = k then
              if k = 0 orelse repClosed then replacement
              else shift (k, 0, replacement)
            else if j > k then Bound (j - 1)
            else node
        | Free _ => node
        | Meta _ => node
        | Const _ => node
        | Lam (name, ty, b) => Lam (name, ty, go (k + 1, b))
        | App (f, a) => App (go (k, f), go (k, a))
    in
      go (0, body)
    end

  fun closeTerm (v : ho_var, body : t) : t =
    let
      fun go (k : int, node : t) : t =
        case node of
          Bound j => if j >= k then Bound (j + 1) else node
        | Free u => if equalVar (u, v) then Bound k else node
        | Meta _ => node
        | Const _ => node
        | Lam (name, ty, b) => Lam (name, ty, go (k + 1, b))
        | App (f, a) => App (go (k, f), go (k, a))
    in
      go (0, body)
    end

  fun mkLam (binders : ho_var list, body : t) : t =
    List.foldr (fn (v, acc) => Lam (#name v, #ty v, closeTerm (v, acc))) body binders

  fun alphaEqual (Bound i, Bound j) = i = j
    | alphaEqual (Free u, Free v) = equalVar (u, v)
    | alphaEqual (Meta u, Meta v) = equalMeta (u, v)
    | alphaEqual (Const c1, Const c2) = c1 = c2
    | alphaEqual (Lam (_, ty1, b1), Lam (_, ty2, b2)) =
        ty1 = ty2 andalso alphaEqual (b1, b2)
    | alphaEqual (App (f1, a1), App (f2, a2)) =
        alphaEqual (f1, f2) andalso alphaEqual (a1, a2)
    | alphaEqual _ = false

  (* ---- Bounded Metrics, Type Checking & Variable Queries ---- *)

  fun measureBounded (ctx : string, maxNodes : int, maxDepth : int, tm : t) : int * int * bool =
    let
      fun go (d : int, lamD : int, node : t, nAcc : int, dMax : int, closed : bool)
            : int * int * bool =
        let
          val n1 = nAcc + 1
          val () =
            if n1 > maxNodes then
              raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
            else ()
          val () =
            if d > maxDepth then
              raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
            else ()
          val dMax1 = if d > dMax then d else dMax
        in
          case node of
            Bound j => (n1, dMax1, closed andalso j >= 0 andalso j < lamD)
          | Free _ => (n1, dMax1, closed)
          | Meta _ => (n1, dMax1, closed)
          | Const _ => (n1, dMax1, closed)
          | Lam (_, _, b) => go (d + 1, lamD + 1, b, n1, dMax1, closed)
          | App (f, a) =>
              let
                val (n2, dMax2, cl1) = go (d + 1, lamD, f, n1, dMax1, closed)
              in
                go (d + 1, lamD, a, n2, dMax2, cl1)
              end
        end
    in
      go (0, 0, tm, 0, 0, true)
    end

  fun checkBoundsOnly (ctx : string, tm : t) : unit =
    ignore (measureBounded (ctx, Term.maxTermNodes, Term.maxTermDepth, tm))

  fun nthTy (env : ty list, idx : int) : ty option =
    if idx < 0 then NONE
    else
      let
        fun go ([], _) = NONE
          | go (x :: _, 0) = SOME x
          | go (_ :: rest, k) = go (rest, k - 1)
      in
        go (env, idx)
      end

  fun typeOf (hs : ho_sig, tm : t) : ty =
    let
      val nodes : int ref = ref 0
      val fo = #fo hs
      fun check (curDepth : int, boundEnv : ty list, node : t) : ty =
        let
          val n = !nodes + 1
          val () =
            if n > Term.maxTermNodes then
              raise Signature.LogicError "HoTerm.typeOf: maximum term node count exceeded"
            else
              nodes := n
          val () =
            if curDepth > Term.maxTermDepth then
              raise Signature.LogicError "HoTerm.typeOf: maximum term depth exceeded"
            else ()
        in
          case node of
            Bound k =>
              (case nthTy (boundEnv, k) of
                 SOME ty0 => ty0
               | NONE =>
                   raise Signature.LogicError
                     ("HoTerm.typeOf: dangling Bound index " ^ Int.toString k))
          | Free v =>
              (validateTy (fo, "HoTerm.typeOf", #ty v); #ty v)
          | Meta mv =>
              (validateTy (fo, "HoTerm.typeOf", #ty mv); #ty mv)
          | Const id =>
              #ty (constInfo (hs, id))
          | Lam (_, domTy, body) =>
              let
                val () = validateTy (fo, "HoTerm.typeOf", domTy)
                val bodyTy = check (curDepth + 1, domTy :: boundEnv, body)
              in
                Arrow (domTy, bodyTy)
              end
          | App (f, a) =>
              let
                val fTy = check (curDepth + 1, boundEnv, f)
                val aTy = check (curDepth + 1, boundEnv, a)
              in
                case fTy of
                  Arrow (domTy, codTy) =>
                    if domTy = aTy then codTy
                    else
                      raise Signature.LogicError
                        "HoTerm.typeOf: argument type mismatch in application"
                | Base _ =>
                    raise Signature.LogicError
                      "HoTerm.typeOf: cannot apply term of base type"
              end
        end
    in
      check (0, [], tm)
    end

  fun freeVars (tm : t) : ho_var list =
    let
      fun loop ([], seen) = seen
        | loop (Bound _ :: stack, seen) = loop (stack, seen)
        | loop (Free v :: stack, seen) =
            loop (stack, avlInsert compareVar (seen, v, ()))
        | loop (Meta _ :: stack, seen) = loop (stack, seen)
        | loop (Const _ :: stack, seen) = loop (stack, seen)
        | loop (Lam (_, _, b) :: stack, seen) = loop (b :: stack, seen)
        | loop (App (f, a) :: stack, seen) = loop (f :: a :: stack, seen)
      val seen = loop ([tm], Empty)
    in
      avlFoldr (fn (v, (), acc) => v :: acc) [] seen
    end

  fun metaVars (tm : t) : meta_var list =
    let
      fun loop ([], seen) = seen
        | loop (Bound _ :: stack, seen) = loop (stack, seen)
        | loop (Free _ :: stack, seen) = loop (stack, seen)
        | loop (Meta mv :: stack, seen) =
            loop (stack, avlInsert compareMeta (seen, mv, ()))
        | loop (Const _ :: stack, seen) = loop (stack, seen)
        | loop (Lam (_, _, b) :: stack, seen) = loop (b :: stack, seen)
        | loop (App (f, a) :: stack, seen) = loop (f :: a :: stack, seen)
      val seen = loop ([tm], Empty)
    in
      avlFoldr (fn (mv, (), acc) => mv :: acc) [] seen
    end

  (* ---- Capture-Avoiding Substitutions ---- *)

  fun substFree (v : ho_var, replacement : t, tm : t) : t =
    let
      val nodes : int ref = ref 0
      val repInfo : (int * int * bool) option ref = ref NONE
      fun getRepInfo (remNodes : int, remDepth : int) : int * int * bool =
        case !repInfo of
          SOME info => info
        | NONE =>
            let
              val info = measureBounded ("HoTerm.substFree", remNodes, remDepth, replacement)
            in
              repInfo := SOME info;
              info
            end
      fun go (curDepth : int, lamDepth : int, node : t) : t =
        let
          val () =
            if curDepth > Term.maxTermDepth then
              raise Signature.LogicError "HoTerm.substFree: maximum term depth exceeded"
            else ()
        in
          case node of
            Free u =>
              if equalVar (u, v) then
                let
                  val (rNodes, rDepth, rClosed) =
                    getRepInfo (Term.maxTermNodes - !nodes, Term.maxTermDepth - curDepth)
                  val n = !nodes + rNodes
                in
                  if n > Term.maxTermNodes then
                    raise Signature.LogicError
                      "HoTerm.substFree: maximum term node count exceeded"
                  else if curDepth + rDepth > Term.maxTermDepth then
                    raise Signature.LogicError
                      "HoTerm.substFree: maximum term depth exceeded"
                  else
                    (nodes := n;
                     if lamDepth = 0 orelse rClosed then replacement
                     else shift (lamDepth, 0, replacement))
                end
              else
                let
                  val n = !nodes + 1
                in
                  if n > Term.maxTermNodes then
                    raise Signature.LogicError
                      "HoTerm.substFree: maximum term node count exceeded"
                  else (nodes := n; node)
                end
          | Bound _ =>
              let
                val n = !nodes + 1
              in
                if n > Term.maxTermNodes then
                  raise Signature.LogicError "HoTerm.substFree: maximum term node count exceeded"
                else (nodes := n; node)
              end
          | Meta _ =>
              let
                val n = !nodes + 1
              in
                if n > Term.maxTermNodes then
                  raise Signature.LogicError "HoTerm.substFree: maximum term node count exceeded"
                else (nodes := n; node)
              end
          | Const _ =>
              let
                val n = !nodes + 1
              in
                if n > Term.maxTermNodes then
                  raise Signature.LogicError "HoTerm.substFree: maximum term node count exceeded"
                else (nodes := n; node)
              end
          | Lam (name, ty, b) =>
              let
                val n = !nodes + 1
                val () =
                  if n > Term.maxTermNodes then
                    raise Signature.LogicError
                      "HoTerm.substFree: maximum term node count exceeded"
                  else nodes := n
              in
                Lam (name, ty, go (curDepth + 1, lamDepth + 1, b))
              end
          | App (f, a) =>
              let
                val n = !nodes + 1
                val () =
                  if n > Term.maxTermNodes then
                    raise Signature.LogicError
                      "HoTerm.substFree: maximum term node count exceeded"
                  else nodes := n
                val f' = go (curDepth + 1, lamDepth, f)
                val a' = go (curDepth + 1, lamDepth, a)
              in
                App (f', a')
              end
        end
    in
      go (0, 0, tm)
    end

  val emptyMetaSubst : meta_subst = Empty

  fun extendMetaSubst (sub : meta_subst, mv : meta_var, tm : t) : meta_subst =
    avlInsert compareMeta (sub, mv, tm)

  fun lookupMetaSubst (sub : meta_subst, mv : meta_var) : t option =
    avlLookup compareMeta (sub, mv)

  fun metaSubstToList (sub : meta_subst) : (meta_var * t) list =
    avlFoldr (fn (mv, tm, acc) => (mv, tm) :: acc) [] sub

  fun applyMetaSubst (sub : meta_subst, tm : t) : t =
    case sub of
      Empty => (checkBoundsOnly ("HoTerm.applyMetaSubst", tm); tm)
    | _ =>
        let
          val nodes : int ref = ref 0
          val rhsCache : (meta_var, int * int * bool) avl ref = ref Empty
          fun go (curDepth : int, lamDepth : int, node : t) : t =
            let
              val () =
                if curDepth > Term.maxTermDepth then
                  raise Signature.LogicError "HoTerm.applyMetaSubst: maximum term depth exceeded"
                else ()
            in
              case node of
                Meta mv =>
                  (case avlLookup compareMeta (sub, mv) of
                     NONE =>
                       let
                         val n = !nodes + 1
                       in
                         if n > Term.maxTermNodes then
                           raise Signature.LogicError
                             "HoTerm.applyMetaSubst: maximum term node count exceeded"
                         else (nodes := n; node)
                       end
                   | SOME rhs =>
                       let
                         val (rNodes, rDepth, rClosed) =
                           case avlLookup compareMeta (!rhsCache, mv) of
                             SOME info => info
                           | NONE =>
                               let
                                 val info =
                                   measureBounded
                                     ("HoTerm.applyMetaSubst",
                                      Term.maxTermNodes - !nodes,
                                      Term.maxTermDepth - curDepth,
                                      rhs)
                               in
                                 rhsCache := avlInsert compareMeta (!rhsCache, mv, info);
                                 info
                               end
                         val n = !nodes + rNodes
                       in
                         if n > Term.maxTermNodes then
                           raise Signature.LogicError
                             "HoTerm.applyMetaSubst: maximum term node count exceeded"
                         else if curDepth + rDepth > Term.maxTermDepth then
                           raise Signature.LogicError
                             "HoTerm.applyMetaSubst: maximum term depth exceeded"
                         else
                           (nodes := n;
                            if lamDepth = 0 orelse rClosed then rhs
                            else shift (lamDepth, 0, rhs))
                       end)
              | Bound _ =>
                  let
                    val n = !nodes + 1
                  in
                    if n > Term.maxTermNodes then
                      raise Signature.LogicError
                        "HoTerm.applyMetaSubst: maximum term node count exceeded"
                    else (nodes := n; node)
                  end
              | Free _ =>
                  let
                    val n = !nodes + 1
                  in
                    if n > Term.maxTermNodes then
                      raise Signature.LogicError
                        "HoTerm.applyMetaSubst: maximum term node count exceeded"
                    else (nodes := n; node)
                  end
              | Const _ =>
                  let
                    val n = !nodes + 1
                  in
                    if n > Term.maxTermNodes then
                      raise Signature.LogicError
                        "HoTerm.applyMetaSubst: maximum term node count exceeded"
                    else (nodes := n; node)
                  end
              | Lam (name, ty, b) =>
                  let
                    val n = !nodes + 1
                    val () =
                      if n > Term.maxTermNodes then
                        raise Signature.LogicError
                          "HoTerm.applyMetaSubst: maximum term node count exceeded"
                      else nodes := n
                  in
                    Lam (name, ty, go (curDepth + 1, lamDepth + 1, b))
                  end
              | App (f, a) =>
                  let
                    val n = !nodes + 1
                    val () =
                      if n > Term.maxTermNodes then
                        raise Signature.LogicError
                          "HoTerm.applyMetaSubst: maximum term node count exceeded"
                      else nodes := n
                    val f' = go (curDepth + 1, lamDepth, f)
                    val a' = go (curDepth + 1, lamDepth, a)
                  in
                    App (f', a')
                  end
            end
        in
          go (0, 0, tm)
        end

  fun composeMetaSubst (s2 : meta_subst, s1 : meta_subst) : meta_subst =
    let
      val afterS1 =
        avlFoldr
          (fn (mv, tm, acc) =>
             let
               val tm' = applyMetaSubst (s2, tm)
             in
               if alphaEqual (tm', Meta mv) then acc
               else avlInsert compareMeta (acc, mv, tm')
             end)
          Empty
          s1
    in
      avlFoldr
        (fn (mv, tm, acc) =>
           case avlLookup compareMeta (s1, mv) of
             SOME _ => acc
           | NONE =>
               if alphaEqual (tm, Meta mv) then acc
               else avlInsert compareMeta (acc, mv, tm))
        afterS1
        s2
    end

  (* ---- Bounded Normal-Order Beta & Beta-Eta Normalization ---- *)

  fun openTermBounded (ctx : string, body : t, replacement : t) : t =
    let
      val nodes : int ref = ref 0
      val repInfo : (int * int * bool) option ref = ref NONE
      fun getRepInfo (remNodes : int, remDepth : int) : int * int * bool =
        case !repInfo of
          SOME info => info
        | NONE =>
            let
              val info = measureBounded (ctx, remNodes, remDepth, replacement)
            in
              repInfo := SOME info;
              info
            end
      fun go (curDepth : int, k : int, node : t) : t =
        let
          val () =
            if curDepth > Term.maxTermDepth then
              raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
            else ()
        in
          case node of
            Bound j =>
              if j = k then
                let
                  val (rNodes, rDepth, rClosed) =
                    getRepInfo (Term.maxTermNodes - !nodes, Term.maxTermDepth - curDepth)
                  val n = !nodes + rNodes
                in
                  if n > Term.maxTermNodes then
                    raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                  else if curDepth + rDepth > Term.maxTermDepth then
                    raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
                  else
                    (nodes := n;
                     if k = 0 orelse rClosed then replacement
                     else shift (k, 0, replacement))
                end
              else
                let
                  val n = !nodes + 1
                in
                  if n > Term.maxTermNodes then
                    raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                  else
                    (nodes := n;
                     if j > k then Bound (j - 1) else node)
                end
          | Free _ =>
              let
                val n = !nodes + 1
              in
                if n > Term.maxTermNodes then
                  raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                else (nodes := n; node)
              end
          | Meta _ =>
              let
                val n = !nodes + 1
              in
                if n > Term.maxTermNodes then
                  raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                else (nodes := n; node)
              end
          | Const _ =>
              let
                val n = !nodes + 1
              in
                if n > Term.maxTermNodes then
                  raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                else (nodes := n; node)
              end
          | Lam (name, ty, b) =>
              let
                val n = !nodes + 1
                val () =
                  if n > Term.maxTermNodes then
                    raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                  else nodes := n
              in
                Lam (name, ty, go (curDepth + 1, k + 1, b))
              end
          | App (f, a) =>
              let
                val n = !nodes + 1
                val () =
                  if n > Term.maxTermNodes then
                    raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                  else nodes := n
                val f' = go (curDepth + 1, k, f)
                val a' = go (curDepth + 1, k, a)
              in
                App (f', a')
              end
        end
    in
      go (0, 0, body)
    end

  fun betaNormCore (ctx : string, limit : int, steps : int ref, tm : t) : t =
    let
      val () = checkBoundsOnly (ctx, tm)
      fun spendStep () =
        if !steps >= limit then
          raise Signature.LogicError (ctx ^ ": maximum reduction steps exceeded")
        else
          steps := !steps + 1

      fun whnf (d : int, node : t) : t =
        if d > Term.maxTermDepth then
          raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
        else
          case node of
            App (f, a) =>
              (case whnf (d + 1, f) of
                 Lam (_, _, body) =>
                   let
                     val () = spendStep ()
                     val contracted = openTermBounded (ctx, body, a)
                   in
                     whnf (d, contracted)
                   end
               | f' => App (f', a))
          | _ => node

      fun norm (d : int, node : t) : t =
        if d > Term.maxTermDepth then
          raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
        else
          let
            val w = whnf (d, node)
          in
            case w of
              Lam (name, ty, body) =>
                Lam (name, ty, norm (d + 1, body))
            | App (f, a) =>
                let
                  val f' = normNeutral (d + 1, f)
                  val a' = norm (d + 1, a)
                in
                  App (f', a')
                end
            | _ => w
          end

      and normNeutral (d : int, node : t) : t =
        if d > Term.maxTermDepth then
          raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
        else
          case node of
            App (f, a) =>
              let
                val f' = normNeutral (d + 1, f)
                val a' = norm (d + 1, a)
              in
                App (f', a')
              end
          | _ => node

      val res = norm (0, tm)
      val () = checkBoundsOnly (ctx, res)
    in
      res
    end

  fun resolveStepLimit (ctx : string, maxSteps : int) : int =
    if maxSteps < 0 then
      raise Signature.LogicError (ctx ^ ": maxSteps must be non-negative")
    else if maxSteps > maxBetaSteps then
      maxBetaSteps
    else
      maxSteps

  fun betaNormalize {maxSteps : int} (tm : t) : t =
    let
      val limit = resolveStepLimit ("HoTerm.betaNormalize", maxSteps)
      val steps : int ref = ref 0
    in
      betaNormCore ("HoTerm.betaNormalize", limit, steps, tm)
    end

  fun betaEtaNormalize {maxSteps : int} (hs : ho_sig, tm : t) : t =
    let
      val () = ignore (typeOf (hs, tm))
      val limit = resolveStepLimit ("HoTerm.betaEtaNormalize", maxSteps)
      val steps : int ref = ref 0
      fun spendStep () =
        if !steps >= limit then
          raise Signature.LogicError
            "HoTerm.betaEtaNormalize: maximum reduction steps exceeded"
        else
          steps := !steps + 1

      fun etaPass (node : t) : t * bool =
        case node of
          Lam (name, ty, body) =>
            let
              val (body', ch) = etaPass body
            in
              case body' of
                App (f, Bound 0) =>
                  if not (hasBound (0, f)) then
                    (spendStep (); (shift (~1, 0, f), true))
                  else
                    (Lam (name, ty, body'), ch)
              | _ => (Lam (name, ty, body'), ch)
            end
        | App (f, a) =>
            let
              val (f', ch1) = etaPass f
              val (a', ch2) = etaPass a
            in
              (App (f', a'), ch1 orelse ch2)
            end
        | _ => (node, false)

      fun loop (cur : t) : t =
        let
          val b = betaNormCore ("HoTerm.betaEtaNormalize", limit, steps, cur)
          val (e, changed) = etaPass b
        in
          if changed then loop e else e
        end
    in
      loop tm
    end

  (* ---- Lossless First-Order Embeddings & Projections ---- *)

  fun fromFoTerm (hs : ho_sig, tm : Term.t) : t =
    let
      val fo = #fo hs
      val () = Term.validate (fo, tm)
      fun go (node : Term.t) : t =
        case node of
          Term.Var v =>
            Free {name = #name v, index = #index v, ty = Base (#sort v)}
        | Term.App (foSym, args) =>
            (case avlLookup Signature.compareSymbol (#foToHo hs, foSym) of
               SOME hoSym => mkApp (Const hoSym, List.map go args)
             | NONE =>
                 raise Signature.LogicError
                   "HoTerm.fromFoTerm: first-order symbol missing from higher-order signature")
      val res = go tm
      val () = checkBoundsOnly ("HoTerm.fromFoTerm", res)
    in
      res
    end

  fun toFoTerm (hs : ho_sig, tm : t) : Term.t option =
    let
      val fo = #fo hs
      fun go (node : t) : (Term.t * Signature.sort_id) option =
        case node of
          Free v =>
            (case #ty v of
               Base sid =>
                 if hasSort (fo, sid) then
                   SOME (Term.Var {name = #name v, index = #index v, sort = sid}, sid)
                 else NONE
             | Arrow _ => NONE)
        | Bound _ => NONE
        | Meta _ => NONE
        | Lam _ => NONE
        | Const _ => goApp node
        | App _ => goApp node

      and goApp (node : t) : (Term.t * Signature.sort_id) option =
        let
          val (head, args) = stripApp node
        in
          case head of
            Const hoSym =>
              (case avlLookup Int.compare (#hoToFo hs, hoSym) of
                 NONE => NONE
               | SOME foSym =>
                   let
                     val info = Signature.symbolInfo (fo, foSym)
                     val expSorts = #argSorts info
                     fun goArgs ([], [], revAcc) = SOME (List.rev revAcc)
                       | goArgs (a :: aRest, expS :: sRest, revAcc) =
                           (case go a of
                              NONE => NONE
                            | SOME (foA, actS) =>
                                if actS = expS then goArgs (aRest, sRest, foA :: revAcc)
                                else NONE)
                       | goArgs _ = NONE
                   in
                     case goArgs (args, expSorts, []) of
                       NONE => NONE
                     | SOME foArgs => SOME (Term.App (foSym, foArgs), #resultSort info)
                   end)
          | _ => NONE
        end
    in
      case go tm of
        NONE => NONE
      | SOME (foTm, _) =>
          ((Term.validate (fo, foTm); SOME foTm)
           handle Signature.LogicError _ => NONE)
    end
end
