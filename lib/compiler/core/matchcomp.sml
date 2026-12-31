(* Pattern match compilation, two ways:
   * rule by rule (backtracking): rules are tried in order, each the scope
     of a join point without parameters that is the rest (the next rule),
     to which each of its tests that fails jumps (tried) -- where --passes
     leaves out "trees", for a match of one rule, and where a tree would
     grow too big;
   * as a decision tree (M9, the optional pass "trees", from -O0 since
     ir-and-optimization M2: it makes the compile cheaper as well as the
     code faster, E4): see `trees` below. *)
structure MatchComp =
struct
  open Ast Lambda

  val freshVar = Stamp.fresh

  fun bindVar (stamp, isGlobal, value, k) =
    if isGlobal then Seq (SetGlobal (stamp, value), k) else Let (stamp, value, k)

  (* each local variable an expression is made to read, told to Translate
     (the slots of a record a functor's body sets are those read) *)
  val noteLocal : (int -> unit) ref = ref (fn _ => ())
  val () = CompilerState.cellRoot ("MatchComp.noteLocal", noteLocal)

  fun exnConExp (info : exninfo) =
    case #builtin info of
      SOME k => BuiltinExn k
    | NONE => if #isGlobal info then Global (#stamp info) else (!noteLocal (#stamp info); Var (#stamp info))

  fun sconConst sc =
    case sc of
      SInt i => CInt i
    | SWord w => CWord w
    | SReal r => CReal r
    | SString s => CString s
    | SWideString _ => Error.bug "sconConst: a string constant with a code point above 255"
    | SChar (c, _) => CChar c

  (* The type of a special constant: what elaboration found, where the
     constant is overloaded, else that of its kind. *)
  fun sconTy (sc, slot : Types.ty option ref) : Ty.ty =
    case !slot of
      SOME t => Ty.fromTypes t
    | NONE =>
        (case sc of
           SInt _ => Ty.int
         | SWord _ => Ty.con (#stamp Types.wordTycon, "word", [])
         | SReal _ => Ty.con (#stamp Types.realTycon, "real", [])
         | SChar _ => Ty.con (#stamp Types.charTycon, "char", [])
         | SString _ => Ty.string
         | SWideString _ => Ty.string)

  (* The wide constants made while a top-level declaration is translated:
     each a global and what sets it, which the declaration runs first
     (Translate.transProgram), so that a constant is made once and not where
     it is evaluated (the utf8 roadmap's M4, E8) *)
  val hoisted : (int * lexp) list ref = ref []
  val () = CompilerState.cellRoot ("MatchComp.hoisted", hoisted)

  (* An IntInf.int constant that an immediate holds, -2^62 to 2^62 - 1, is
     the int of the same digits, which the primitive intinf_from_int makes
     the IntInf.int it is (haskell98 M31): nothing read where it is
     evaluated. *)
  val immMin = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 62))
  val immMax = IntInf.- (IntInf.pow (IntInf.fromInt 2, 62), IntInf.fromInt 1)
  fun smallIntInf (c : Types.tycon, sc) : IntInf.int option =
    case sc of
      SInt i =>
        if Types.isIntInfStamp (#stamp c) andalso IntInf.>= (i, immMin) andalso IntInf.<= (i, immMax)
        then SOME i
        else NONE
    | _ => NONE

  (* What a special constant is made from at the type elaboration found for
     it: itself, a constant; for an IntInf.int that an immediate holds
     (smallIntInf), the int of the same digits; or for a type registered with
     `_overload ... via f`, f (and the type), applied to the digits. *)
  datatype making = Itself | FromInt of IntInf.int | Through of int * Types.ty

  fun making (sc, slot : Types.ty option ref) : making =
    case !slot of
      SOME t =>
        (case Types.resolve t of
           rt as Types.TCon (c, _) =>
             (case (Overload.literalOf c, smallIntInf (c, sc)) of
                (_, SOME i) => FromInt i
              | (SOME (Overload.Via f), NONE) => Through (f, rt)
              | _ => Itself)
         | _ => Itself)
    | NONE => Itself

  (* A special constant at the type elaboration found for it, ty: a constant,
     or for a type registered with `_overload ... via f` the application of f
     to the digits (the text, for a real constant), but for an IntInf.int
     that an immediate holds (smallIntInf): a global, made once, for a
     character or string constant (hoisted). *)
  fun sconExpAt (sc, slot : Types.ty option ref, ty : Ty.ty) : lexp =
    let
      val once = case sc of SString _ => true | SWideString _ => true | SChar _ => true | _ => false
      fun digits i = if IntInf.< (i, IntInf.fromInt 0) then "~" ^ IntInf.toString (IntInf.~ i) else IntInf.toString i
      fun text () =
        case sc of
          SInt i => digits i
        | SWord w => digits w
        | SReal r => r
        | SChar (c, _) => Scon.escape c
        | SString s => Scon.text (List.map Char.ord (String.explode s))
        | SWideString (s, _) => Scon.text s
    in
      case making (sc, slot) of
        Itself => Const (constAt (sconConst sc, ty), ty)
      | FromInt i => Prim ("intinf_from_int", SOME (Ty.arrow (Ty.int, ty)), [Const (CInt i, Ty.int)])
      | Through (f, rt) =>
          let val make = App (Inst (Global f, Ty.arrow (Ty.string, ty)), Const (CString (text ()), Ty.string))
          in
            if not once then make
            else
              let val g = Stamp.fresh ()
              in Ty.bindVar (g, rt); hoisted := (g, make) :: !hoisted; Global g end
          end
    end

  fun sconExp (sc, slot : Types.ty option ref) : lexp = sconExpAt (sc, slot, sconTy (sc, slot))

  fun info (slot : patinfo option ref, sp) =
    case !slot of
      SOME i => i
    | NONE => Error.bug ("pattern not annotated at " ^ Source.describe sp)

  (* Sorted labels of the record type a flexible record pattern resolved to. *)
  fun recordLabels (slot : Types.ty option ref, sp) : string list =
    case !slot of
      SOME t =>
        (case Types.resolve t of
           Types.TRecord fields => List.map #1 fields
         | _ => Error.bug ("flexible record pattern did not resolve to a record at " ^ Source.describe sp))
    | NONE => Error.bug "flexible record pattern not annotated"

  (* the join point of the next rule, where a test of a rule compiled rule
     by rule fails (tried) *)
  val nextRule = ref ~1
  val () = CompilerState.cellRoot ("MatchComp.nextRule", nextRule)
  fun fail () = Jump (!nextRule, [])
  (* a rule, and the rest if it fails: a join point without parameters *)
  fun tried (rule : unit -> lexp, rest : unit -> lexp) : lexp =
    let
      val j = freshVar ()
      val outer = !nextRule
      val () = nextRule := j
      val a = rule ()
      val () = nextRule := outer
      val b = rest ()
    in Join (j, [], b, a) end

  fun eqTy t = Ty.arrow (Ty.tuple [t, t], Ty.bool)
  fun testEq (a, b, t, k) = If (Prim ("poly_eq", SOME (eqTy t), [a, b]), k, fail ())
  fun testTag (v, tag, k) =
    If (Prim ("poly_eq", SOME (eqTy Ty.int), [ConTag (Var v), Const (CInt (IntInf.fromInt tag), Ty.int)]), k, fail ())
  fun testExn (v, exncon, k) = If (Prim ("ptr_eq", SOME (eqTy Ty.exnCon), [ExnCon (Var v), exncon]), k, fail ())

  (* The type of an exception's payload. *)
  fun exnArgTy (info : exninfo) : Ty.ty =
    case StampTable.find (Ty.exnArgs, #stamp info) of
      SOME (SOME t) => Ty.fromTypes t
    | _ => Error.bug ("exception " ^ #name info ^ " has no payload")

  (* Can matching this pattern fail? *)
  fun refutable (p : pat) : bool =
    case p of
      PWild (_, _) => false
    | PScon _ => true
    | PVar (_, slot, sp, _) =>
        (case info (slot, sp) of
           PIVar _ => false
         | PICon i => #ncons i > 1
         | PIExn _ => true)
    | PRecord (fields, _, _, _, _) => List.exists (fn (_, p, _) => refutable p) fields
    | PTuple (ps, _, _) => List.exists refutable ps
    | PList _ => true
    | PApp (_, slot, arg, sp, _) =>
        (case info (slot, sp) of
           PICon i => (#ncons i > 1 andalso not (#isRef i)) orelse refutable arg
         | _ => true)
    | PTyped (p, _, _, _) => refutable p
    | PLayered (_, _, p, _, _, _) => refutable p
    | POr (ps, _, _) => List.all refutable ps

  (* The local variables a rule binds, in order, with their types; with
     global, its global ones (a top-level val binding's) instead. *)
  fun boundVars (global : bool) (ps : pat list) : (int * Ty.ty) list =
    let
      fun ty stamp =
        case StampTable.find (Ty.binders, stamp) of
          SOME t => Ty.fromTypes t
        | NONE => Error.bug ("pattern variable v" ^ Int.toString stamp ^ " has no type")
      fun localVar (slot, sp, acc) =
        case info (slot, sp) of
          PIVar (stamp, g) => if g = global then (stamp, ty stamp) :: acc else acc
        | _ => acc
      fun go (p, acc) =
        case p of
          PWild (_, _) => acc
        | PScon _ => acc
        | PVar (_, slot, sp, _) => localVar (slot, sp, acc)
        | PRecord (fields, _, _, _, _) => List.foldl (fn ((_, p, _), acc) => go (p, acc)) acc fields
        | PTuple (ps, _, _) => List.foldl go acc ps
        | PList (ps, _, _) => List.foldl go acc ps
        | PApp (_, _, arg, _, _) => go (arg, acc)
        | PTyped (p, _, _, _) => go (p, acc)
        | PLayered (_, _, p, slot, sp, _) => go (p, localVar (slot, sp, acc))
        | POr (p :: _, _, _) => go (p, acc)       (* every alternative binds the same *)
        | POr ([], _, _) => acc
    in List.rev (List.foldl go [] ps) end

  val varsOf = boundVars false

  (* compilePat (p, v, k): test/destructure the value in variable v against
     p, binding its variables, then continue with k. *)
  fun compilePat (p : pat, v : int, k : lexp) : lexp = compilePatWith bindVar (p, v, k)

  (* the same, each variable bound by bind *)
  and compilePatWith bind (p : pat, v : int, k : lexp) : lexp =
    case p of
      PWild (_, _) => k
    | PScon (sc, slot, _, _) => testEq (Var v, sconExp (sc, slot), sconTy (sc, slot), k)
    | PVar (_, slot, sp, _) =>
        (case info (slot, sp) of
           PIVar (stamp, g) => bind (stamp, g, Var v, k)
         | PICon i => if #ncons i <= 1 then k else testTag (v, #tag i, k)
         | PIExn i => testExn (v, exnConExp i, k))
    | PRecord (fields, flex, slot, sp, _) =>
        let
          val fields = unlabel fields
          val labels = if flex then recordLabels (slot, sp) else List.map #1 (Types.sortFields fields)
          fun index lab =
            case Types.labelIndex (List.map (fn l => (l, ())) labels, lab) of
              SOME i => i
            | NONE => Error.bug ("record label " ^ lab ^ " missing")
        in
          compileFields bind (List.map (fn (l, p) => (index l, p)) fields, v, k)
        end
    | PTuple ([], _, _) => k
    | PTuple (ps, _, _) =>
        compileFields bind (ListPair.zip (List.tabulate (List.length ps, fn i => i), ps), v, k)
    | PList ([], _, _) => testTag (v, Types.nilTag (), k)
    | PList (p :: rest, sp, _) =>
        let
          val cell = freshVar ()
          val hd = freshVar ()
          val tl = freshVar ()
        in
          testTag (v, Types.consTag (),
            Let (cell, Decon (Types.consTag (), Var v),
              Let (hd, Select (0, Var cell),
                Let (tl, Select (1, Var cell),
                  compilePatWith bind (p, hd, compilePatWith bind (PList (rest, sp, noId), tl, k))))))
        end
    | PApp (_, slot, arg, sp, _) =>
        (case info (slot, sp) of
           PICon i =>
             let val w = freshVar ()
             in
               if #isRef i then Let (w, Prim ("ref_get", NONE, [Var v]), compilePatWith bind (arg, w, k))
               else
                 let val inner = Let (w, Decon (#tag i, Var v), compilePatWith bind (arg, w, k))
                 in if #ncons i <= 1 then inner else testTag (v, #tag i, inner) end
             end
         | PIExn i =>
             let val w = freshVar ()
             in testExn (v, exnConExp i, Let (w, ExnArg (exnArgTy i, Var v), compilePatWith bind (arg, w, k))) end
         | PIVar _ => Error.bug "constructor application pattern annotated as variable")
    | PTyped (p, _, _, _) => compilePatWith bind (p, v, k)
    | PLayered (_, _, p, slot, sp, _) =>
        (case info (slot, sp) of
           PIVar (stamp, g) => bind (stamp, g, Var v, compilePatWith bind (p, v, k))
         | _ => Error.bug "layered pattern annotated as constructor")
    | POr (ps, _, _) =>
        (* what follows is a join point of what the pattern binds, for the
           first alternative that matches to jump to: what follows asks
           nothing of which did, so that where it fails no other is tried,
           but the next rule *)
        let
          val vars = List.map (fn (s, t) => (s, false, t)) (varsOf [p]) @ List.map (fn (s, t) => (s, true, t)) (boundVars true [p])
          val j = freshVar ()
          val params = List.map (fn (_, _, t) => (freshVar (), t)) vars
          val rest = ListPair.foldr (fn ((s, g, _), (x, _), k) => bind (s, g, Var x, k)) k (vars, params)
          fun alternative q () =
            let
              val mine = List.map (fn (s, _, _) => (s, freshVar ())) vars
              fun mineOf s = case List.find (fn (s', _) => s' = s) mine of
                               SOME (_, x) => x
                             | NONE => Error.bug "a variable that one alternative alone binds"
            in compilePatWith (fn (s, _, e, k) => Let (mineOf s, e, k)) (q, v, Jump (j, List.map (Var o #2) mine)) end
          fun first [] = Error.bug "an or-pattern of no alternative"
            | first [q] = alternative q ()
            | first (q :: qs) = if refutable q then tried (alternative q, fn () => first qs) else alternative q ()
        in Join (j, params, rest, first ps) end

  and compileFields bind (fields : (int * pat) list, v : int, k : lexp) : lexp =
    case fields of
      [] => k
    | (i, p) :: rest =>
        (case p of
           PWild (_, _) => compileFields bind (rest, v, k)
         | _ =>
           let val w = freshVar ()
           in Let (w, Select (i, Var v), compilePatWith bind (p, w, compileFields bind (rest, v, k))) end)

  (* Match the value in v against rules in order; `failure` runs if none
     matches. *)
  fun backtrack (v : int, rules : (pat * lexp) list, failure : lexp) : lexp =
    case rules of
      [] => failure
    | (p, body) :: rest =>
        if refutable p then tried (fn () => compilePat (p, v, body), fn () => backtrack (v, rest, failure))
        else compilePat (p, v, body)

  (* Multi-argument clauses (fun declarations): each clause has one pattern
     per parameter. *)
  fun backtrackClauses (vars : int list, clauses : (pat list * lexp) list, failure : lexp) : lexp =
    case clauses of
      [] => failure
    | (pats, body) :: rest =>
        let
          val canFail = List.exists refutable pats
          fun matched () = ListPair.foldr (fn (p, v, k) => compilePat (p, v, k)) body (pats, vars)
        in
          if canFail then tried (matched, fn () => backtrackClauses (vars, rest, failure)) else matched ()
        end

  (* ---- decision trees (docs/plans/middle-end.md, M9) ---- *)

  (* A match of several rules as a decision tree (Maranget, "Compiling
     pattern matching to good decision trees", 2008): the rules are a
     matrix, a row of patterns for each, against the values in hand (the
     columns). The first row's first pattern that tests something picks the
     column; the rows are split by what the test finds; and a row whose
     patterns are all wild -- the first -- is the rule that matches. So no
     value is tested twice on a way through, a test is made only where the
     rules still in play differ, and where the rules name every constructor
     of a datatype the last is what is left, untested (D14). Each rule's
     body is a join point whose parameters are its variables, so that a
     body reached on several ways is not copied. *)

  exception TooBig

  (* A row: its patterns, the variables bound so far (stamp, global?, the
     variable holding the value) and its rule. *)
  type row = {pats : pat list, binds : (int * bool * int) list, rule : int}

  fun isWild (PWild (_, _)) = true
    | isWild _ = false

  (* p against the value in v, its variables taken off and bound to v *)
  fun strip (p : pat, v : int, binds : (int * bool * int) list) : pat * (int * bool * int) list =
    case p of
      PTyped (q, _, _, _) => strip (q, v, binds)
    | PLayered (_, _, q, slot, sp, _) =>
        (case info (slot, sp) of
           PIVar (stamp, g) => strip (q, v, (stamp, g, v) :: binds)
         | _ => Error.bug "layered pattern annotated as constructor")
    | PVar (_, slot, sp, _) =>
        (case info (slot, sp) of
           PIVar (stamp, g) => (PWild (sp, noId), (stamp, g, v) :: binds)
         | PICon i => if #ncons i <= 1 then (PWild (sp, noId), binds) else (p, binds)
         | PIExn _ => (p, binds))
    | PTuple ([], sp, _) => (PWild (sp, noId), binds)
    | _ => (p, binds)

  fun stripRow (cols : int list) ({pats, binds, rule} : row) : row =
    let
      val (pats', binds') =
        ListPair.foldl (fn (p, v, (acc, bs)) => let val (p', bs') = strip (p, v, bs) in (p' :: acc, bs') end)
                       ([], binds) (pats, cols)
    in {pats = List.rev pats', binds = binds', rule = rule} end

  (* What a column's tests are, from a pattern of it that tests something. *)
  datatype kind =
      KProd of int                        (* a tuple or record of so many fields: no test *)
    | KRef                                (* ref p: no test *)
    | KCon of int                         (* a datatype of so many constructors *)
    | KExn
    | KConst

  fun kind (p : pat) : kind =
    case p of
      PTuple (ps, _, _) => KProd (List.length ps)
    | PRecord (_, _, _, _, _) => KProd (List.length (fieldsOf p))
    | PList _ => KCon 2
    | PScon _ => KConst
    | PVar (_, slot, sp, _) =>
        (case info (slot, sp) of
           PICon i => KCon (#ncons i)
         | PIExn _ => KExn
         | PIVar _ => Error.bug "a variable where a test is")
    | PApp (_, slot, _, sp, _) =>
        (case info (slot, sp) of
           PICon i => if #isRef i then KRef else KCon (#ncons i)
         | PIExn _ => KExn
         | PIVar _ => Error.bug "constructor application pattern annotated as variable")
    | _ => Error.bug "a wild pattern where a test is"

  (* The fields of a record pattern, a pattern for each label of its type in
     order, wild where it names none. *)
  and fieldsOf (p : pat) : pat list =
    case p of
      PRecord (fields, flex, slot, sp, _) =>
        let val fields = unlabel fields
            val labels = if flex then recordLabels (slot, sp) else List.map #1 (Types.sortFields fields)
        in List.map (fn l => case List.find (fn (l', _) => l' = l) fields of SOME (_, q) => q | NONE => PWild (sp, noId)) labels end
    | _ => Error.bug "fields of what is no record pattern"

  (* The constructor a pattern tests for, by tag, whether it has an
     argument, and its argument's pattern; NONE for a wild one. *)
  fun conOf (p : pat) : (int * bool * pat option) option =
    case p of
      PList ([], _, _) => SOME (Types.nilTag (), false, NONE)
    | PList (q :: rest, sp, _) => SOME (Types.consTag (), true, SOME (PTuple ([q, PList (rest, sp, noId)], sp, noId)))
    | PVar (_, slot, sp, _) => (case info (slot, sp) of PICon i => SOME (#tag i, #hasArg i, NONE) | _ => NONE)
    | PApp (_, slot, arg, sp, _) => (case info (slot, sp) of PICon i => SOME (#tag i, #hasArg i, SOME arg) | _ => NONE)
    | _ => NONE

  fun exnOf (p : pat) : (exninfo * pat option) option =
    case p of
      PVar (_, slot, sp, _) => (case info (slot, sp) of PIExn e => SOME (e, NONE) | _ => NONE)
    | PApp (_, slot, arg, sp, _) => (case info (slot, sp) of PIExn e => SOME (e, SOME arg) | _ => NONE)
    | _ => NONE

  fun sameExn (a : exninfo, b : exninfo) = #stamp a = #stamp b andalso #builtin a = #builtin b

  (* Whether a constant is written as one, where two different ones cannot
     both match a value: one sconExp makes a Const of. One of a type whose
     literals go through a function (_overload ... via), or an IntInf.int
     made from an int, is only known to match where it is the same one. Told
     without making the constant, which for a wide one sets a global each
     time sconExp is asked (big-adts defect 8); a wide string, made only
     through a function, is not. *)
  fun itself (sc, slot) =
    case (sc, making (sc, slot)) of
      (SWideString _, _) => false
    | (_, Itself) => true
    | _ => false

  (* A column of constants that are each written as one (itself), split in
     one walk over its cells (big-adts M4): the constants in the order the
     cells first name them, each with its first cell's constant, type and
     span and the places of its cells in order; the constant of each cell,
     by its place in that order, NONE for a wild one; and the places of the
     wild cells. Two cells name one constant where sconConst makes them
     equal. NONE where a cell is another pattern or another constant. *)
  type constGroup = {scon : scon, slot : Types.ty option ref, span : Source.span, places : int list}
  type constants = {groups : constGroup vector, groupOf : int option vector, wilds : int list}

  (* a constant as a key, one for each constant *)
  fun constKey (k : const) : string =
    case k of
      CInt i => "i" ^ IntInf.toString i
    | CWord w => "w" ^ IntInf.toString w
    | CInt64 i => "I" ^ IntInf.toString i
    | CWord64 w => "W" ^ IntInf.toString w
    | CReal r => "r" ^ r
    | CString s => "s" ^ s
    | CChar c => "c" ^ Int.toString c

  fun groupConstants (cells : pat list) : constants option =
    let
      (* the first cell of each constant and the constant of each cell,
         reversed; n constants so far, found by their keys *)
      fun walk ([], _, _, firsts, ofs) = SOME (List.rev firsts, List.rev ofs)
        | walk (q :: more, n, keys, firsts, ofs) =
            case q of
              PWild _ => walk (more, n, keys, firsts, NONE :: ofs)
            | PScon (sc, slot, sp, _) =>
                if not (itself (sc, slot)) then NONE
                else
                  let val k = constKey (sconConst sc)
                  in
                    case StringMap.find (keys, k) of
                      SOME g => walk (more, n, keys, firsts, SOME g :: ofs)
                    | NONE => walk (more, n + 1, StringMap.insert (keys, k, n), (sc, slot, sp) :: firsts, SOME n :: ofs)
                  end
            | _ => NONE
    in
      case walk (cells, 0, StringMap.empty, [], []) of
        NONE => NONE
      | SOME (firsts, ofs) =>
          let
            val groupOf = Vector.fromList ofs
            val places = Array.array (List.length firsts, [])
            val wilds = Vector.foldri (fn (i, SOME g, ws) => (Array.update (places, g, i :: Array.sub (places, g)); ws)
                                        | (i, NONE, ws) => i :: ws)
                                      [] groupOf
            val groups = Vector.mapi (fn (g, (sc, slot, sp)) => {scon = sc, slot = slot, span = sp, places = Array.sub (places, g)})
                                     (Vector.fromList firsts)
          in
            SOME {groups = groups, groupOf = groupOf, wilds = wilds}
          end
    end

  (* Two lists of rows, each in the order of their places, as one list in
     that order, each made a row by its list's function. *)
  fun merge (f : 'a -> row, g : 'b -> row) (xs : (int * 'a) list, ys : (int * 'b) list) : row list =
    let
      fun go ([], ys, acc) = List.revAppend (acc, List.map (g o #2) ys)
        | go (xs, [], acc) = List.revAppend (acc, List.map (f o #2) xs)
        | go (xs as (i, x) :: xs', ys as (k, y) :: ys', acc) =
            if i < k then go (xs', ys, f x :: acc) else go (xs, ys', g y :: acc)
    in go (xs, ys, []) end

  fun replace (xs : 'a list, c : int, new : 'a list) : 'a list = List.take (xs, c) @ new @ List.drop (xs, c + 1)

  fun firstIndex (pred : 'a -> bool) (xs : 'a list) : int option =
    let fun go (_, []) = NONE | go (i, x :: rest) = if pred x then SOME i else go (i + 1, rest)
    in go (0, xs) end

  fun ifTag (v : int, tag : int, yes : lexp, no : lexp) : lexp =
    If (Prim ("poly_eq", SOME (eqTy Ty.int), [ConTag (Var v), Const (CInt (IntInf.fromInt tag), Ty.int)]), yes, no)

  (* Which of the cases, each a string and its code, the string in v is,
     where they are many (stringSwitchMin): found by the string's length --
     tests of an int, which the code makes in line -- and then compared
     with each of that length in turn, or, where they are many
     (charSwitchMin), by a character where they differ most, and so on, and
     compared with one; deflt where it is none of them, which is small (a
     jump), since it is copied (performance M5, D7 B). Where there are many
     lengths or characters, a test of `<` halves them. The two thresholds
     are what the compiler compiling itself found best: a test of a
     character saves a comparison of strings, but the code grows, and the
     compiler takes longer over every node it makes. *)
  val stringSwitchMin = 6
  val charSwitchMin = 8

  (* A column of int, char or word constants written as themselves, where it
     names valueSwitchMin or more (big-adts M9; D4 C; F3 the words): split
     by every one at once, as strings are, and the value found among them by
     a halving with `<` (int_lt, char_lt, word_lt, a word's unsigned) down
     to three tests of a constant or of a dense run of valueRunMin constants
     or more, each run a Switch (Lambda), the SWITCHINT (a word's:
     SWITCHWORD) of its table. A run is dense as Lower takes a datatype's
     tags to be for a SWITCH: its values from the lowest span fewer than
     four times as many as it has, and eight; and they are from -2^30 to
     2^30 - 1 (a word's from 0), the keys a Case holds on every host the
     compiler runs on and a switch's base as an immediate operand. A word
     of 2^30 or more is a constant of its own, found by halving, and so is
     every constant of a Word64.word, which is a box past 63 bits (no
     immediate a switch takes); word, Word8, Word16 and Word32 are words
     here. Below the thresholds the column is tested for one constant at a
     time; at 32 the compiler builds itself byte for byte as before (E3). *)
  val valueSwitchMin = 32
  val valueRunMin = 32
  (* the most values a run's table spans: a count a SWITCHINT takes *)
  val valueRunMax = 1000000
  fun denseRun (span : IntInf.int, n : int) : bool = IntInf.< (span, IntInf.fromInt (4 * n + 8))
  val keyMin = IntInf.fromInt ~1073741824
  val keyMax = IntInf.fromInt 1073741823
  (* what a value is tested for, in order: a constant, and its code; or a
     dense run, from its lowest value, and each value's code *)
  datatype segment = One of IntInf.int * lexp | Run of IntInf.int * (int * lexp) list

  fun stringSwitch (v : int, cases : (string * lexp) list, deflt : lexp) : lexp =
    let
      val charTy = Ty.con (#stamp Types.charTycon, "char", [])
      fun prim (p, dom, r, args) = Prim (p, SOME (Ty.arrow (dom, r)), args)
      fun pair t = Ty.tuple [t, t]
      fun sameString s = prim ("poly_eq", pair Ty.string, Ty.bool, [Var v, Const (CString s, Ty.string)])
      (* the groups of xs by key, in the order of their keys, each in the
         order of xs: in one walk, each group grown at its head and reversed
         once (big-adts M4) *)
      fun groupBy (key : 'a -> int) (xs : 'a list) : (int * 'a list) list =
        let
          val groups = List.foldl (fn (x, m) => let val k = key x in IntMap.insert (m, k, x :: getOpt (IntMap.find (m, k), [])) end)
                                  IntMap.empty xs
        in List.map (fn (k, ys) => (k, List.rev ys)) (IntMap.toList groups) end
      (* the code of each group by the key in w, of type ty: a test of
         equality for each of a few, else a halving by lt *)
      fun dispatch (w : int, ty : Ty.ty, lt : string, const : int -> lexp, groups : (int * lexp) list) : lexp =
        if List.length groups <= 3 then
          List.foldr (fn ((k, code), rest) => If (prim ("poly_eq", pair ty, Ty.bool, [Var w, const k]), code, rest))
                     deflt groups
        else
          let
            val half = List.length groups div 2
            val (low, high) = (List.take (groups, half), List.drop (groups, half))
          in
            If (prim (lt, pair ty, Ty.bool, [Var w, const (#1 (hd high))]),
                dispatch (w, ty, lt, const, low), dispatch (w, ty, lt, const, high))
          end
      (* the cases of one length: compared in turn, or, where they are
         many, told apart by the character at the place where they have the
         most different ones *)
      fun byChars (len : int, cs : (string * lexp) list) : lexp =
        if List.length cs < charSwitchMin then
          List.foldr (fn ((s, code), rest) => If (sameString s, code, rest)) deflt cs
        else
          let
            fun distinct i =
              List.length (groupBy (fn (s, _) => Char.ord (String.sub (s, i))) cs)
            fun best (i, (bi, bn)) =
              if i = len then bi
              else let val n = distinct i in best (i + 1, if n > bn then (i, n) else (bi, bn)) end
            val i = best (0, (0, 0))
            val w = freshVar ()
            val groups = groupBy (fn (s, _) => Char.ord (String.sub (s, i))) cs
          in
            Let (w, prim ("string_sub", Ty.tuple [Ty.string, Ty.int], charTy, [Var v, Const (CInt (IntInf.fromInt i), Ty.int)]),
                 dispatch (w, charTy, "char_lt", fn k => Const (CChar k, charTy),
                           List.map (fn (_, g) => (Char.ord (String.sub (#1 (hd g), i)), byChars (len, g))) groups))
          end
      val n = freshVar ()
      val groups = groupBy (fn (s, _) => String.size s) cases
    in
      Let (n, prim ("string_size", Ty.string, Ty.int, [Var v]),
           dispatch (n, Ty.int, "int_lt", fn k => Const (CInt (IntInf.fromInt k), Ty.int),
                     List.map (fn (len, g) => (len, byChars (len, g))) groups))
    end

  (* the rows that rules' patterns make, one for each choice of an
     alternative of each or-pattern (Ast.alternatives): most, where there
     are as many or more *)
  fun rowsIn (most : int) (pats : pat list) : int =
    let
      fun ways p =
        case p of
          POr (ps, _, _) => List.foldl (fn (p, n) => Int.min (most, n + ways p)) 0 ps
        | PRecord (fields, _, _, _, _) => all (List.map #2 fields)
        | PTuple (ps, _, _) => all ps
        | PList (ps, _, _) => all ps
        | PApp (_, _, arg, _, _) => ways arg
        | PTyped (q, _, _, _) => ways q
        | PLayered (_, _, q, _, _, _) => ways q
        | _ => 1
      and all ps = List.foldl (fn (p, n) => if n = most then n else Int.min (most, n * ways p)) 1 ps
    in all pats end

  (* A tree too big for the rules raises TooBig, for them to be matched
     rule by rule instead: one of too many rows (a rule with or-patterns is
     a row for each choice of their alternatives, which all jump to its
     body), or of too many tests for its rows. *)
  val mostRows = 1024
  fun trees (vars : int list, rules : (pat list * lexp) list, failure : lexp) : lexp =
    let
      val nrows = List.foldl (fn ((pats, _), n) => if n > mostRows then n else n + rowsIn (mostRows + 1) pats) 0 rules
      val () = if nrows > mostRows andalso nrows > List.length rules then raise TooBig else ()
      (* A rule's join: its label, parameters and body, the stamps whose
         values a jump to it passes, and whether the leaf sets the rule's
         globals. A rule with an or-pattern has a leaf for each alternative,
         and a global is set once: its join takes the globals as parameters
         too, and its body sets them. *)
      fun join (pats, body) =
        if List.exists hasOr pats then
          let
            val locals = varsOf pats
            val globals = boundVars true pats
            val fresh = List.map (fn (_, t) => (freshVar (), t)) globals
            val body = ListPair.foldr (fn ((f, _), (g, _), k) => Seq (SetGlobal (g, Var f), k)) body (fresh, globals)
          in (freshVar (), locals @ fresh, body, List.map #1 (locals @ globals), false) end
        else let val params = varsOf pats in (freshVar (), params, body, List.map #1 params, true) end
      val joins = Vector.fromList (List.map join rules)
      (* the leaves made of each rule: one reached by a single leaf has its
         body there (below), no join point *)
      val leaves = Array.array (Vector.length joins, 0)
      val budget = ref (64 + 16 * nrows)
      fun spend () = (budget := !budget - 1; if !budget < 0 then raise TooBig else ())

      (* the rule of the first row matches: its globals set, and a jump to
         its body with the values of its variables *)
      fun leaf ({binds, rule, ...} : row) : lexp =
        let
          val (j, _, _, args, setGlobals) = Vector.sub (joins, rule)
          val () = Array.update (leaves, rule, Array.sub (leaves, rule) + 1)
          fun valueOf s =
            case List.find (fn (s', _, _) => s' = s) binds of
              SOME (_, _, w) => Var w
            | NONE => Error.bug "a variable of a rule not bound on the way to it"
          val jump = Jump (j, List.map valueOf args)
        in
          if setGlobals then List.foldl (fn ((s, true, w), k) => Seq (SetGlobal (s, Var w), k) | (_, k) => k) jump binds
          else jump
        end

      fun tree (cols : int list, rows : row list) : lexp =
        case List.map (stripRow cols) rows of
          [] => failure
        | rows as first :: _ =>
            (case firstIndex (not o isWild) (#pats first) of
               NONE => leaf first
             | SOME c => (spend (); column (c, cols, rows)))

      and column (c : int, cols : int list, rows : row list) : lexp =
        let
          val v = List.nth (cols, c)
          val p = List.nth (#pats (hd rows), c)
          val sp = spanOfPat p
          fun cell (r : row) = List.nth (#pats r, c)
          fun put (r : row, new) : row = {pats = replace (#pats r, c, new), binds = #binds r, rule = #rule r}
          fun fresh n = List.tabulate (n, fn _ => freshVar ())
        in
          case kind p of
            KProd arity =>
              let
                val ws = fresh arity
                fun fields q =
                  case q of
                    PTuple (ps, _, _) => ps
                  | PRecord _ => fieldsOf q
                  | _ => List.tabulate (arity, fn _ => PWild (sp, noId))
                val sub = tree (replace (cols, c, ws), List.map (fn r => put (r, fields (cell r))) rows)
              in
                #2 (List.foldr (fn (w, (i, k)) => (i - 1, Let (w, Select (i, Var v), k))) (arity - 1, sub) ws)
              end
          | KRef =>
              let
                val w = freshVar ()
                fun inner q = case q of PApp (_, _, arg, _, _) => arg | _ => PWild (sp, noId)
              in
                Let (w, Prim ("ref_get", NONE, [Var v]), tree (replace (cols, c, [w]), List.map (fn r => put (r, [inner (cell r)])) rows))
              end
          | KCon ncons =>
              let
                (* the constructors the column names, in the order it first
                   does, each with whether it has an argument, and the rows
                   that name none, with their places: one walk (big-adts
                   M4), which keeps each constructor's rows, with their
                   places and arguments, by its tag, reversed *)
                val named : (int * (row * pat option)) list StampTable.table = StampTable.table 16
                fun walk ([], _, tags, wilds) = (List.rev tags, List.rev wilds)
                  | walk (r :: more, i, tags, wilds) =
                      case conOf (cell r) of
                        NONE => walk (more, i + 1, tags, (i, r) :: wilds)
                      | SOME (t, hasArg, arg) =>
                          (case StampTable.find (named, t) of
                             NONE => (StampTable.insert (named, t, [(i, (r, arg))]); walk (more, i + 1, (t, hasArg) :: tags, wilds))
                           | SOME mine => (StampTable.insert (named, t, (i, (r, arg)) :: mine); walk (more, i + 1, tags, wilds)))
                val (tags, wilds) = walk (rows, 0, [], [])
                fun branch (t, hasArg) =
                  let
                    val w = freshVar ()
                    fun namedRow (r, arg) = put (r, if hasArg then [case arg of SOME a => a | NONE => PWild (sp, noId)] else [])
                    fun wildRow r = put (r, if hasArg then [PWild (sp, noId)] else [])
                    val mine = List.rev (valOf (StampTable.find (named, t)))
                    val sub = tree (replace (cols, c, if hasArg then [w] else []), merge (namedRow, wildRow) (mine, wilds))
                  in
                    if hasArg then Let (w, Decon (t, Var v), sub) else sub
                  end
                (* the rows that name no constructor, where one not named is found *)
                val default =
                  if List.length tags >= ncons then NONE
                  else SOME (tree (replace (cols, c, []),
                                   List.mapPartial (fn (_, r) => if isWild (cell r) then SOME (put (r, [])) else NONE) wilds))
                fun chain [] = Error.bug "a test of no constructor"
                  | chain [(t, a)] = (case default of NONE => branch (t, a) | SOME d => ifTag (v, t, branch (t, a), d))
                  | chain ((t, a) :: rest) = ifTag (v, t, branch (t, a), chain rest)
              in
                chain tags
              end
          | KExn =>
              let
                val (e, _) = valOf (exnOf p)
                val hasArg = #hasArg e
                val w = freshVar ()
                fun same q = case exnOf q of SOME (e', _) => sameExn (e, e') | NONE => false
                (* where the value's constructor is e: its argument is had; a
                   row of another constructor, which may be e by another
                   name, is still tested *)
                fun yesRow r =
                  let val q = cell r
                  in
                    if same q then
                      put (r, PWild (sp, noId) :: (if hasArg then [case exnOf q of SOME (_, SOME a) => a | _ => PWild (sp, noId)] else []))
                    else put (r, q :: (if hasArg then [PWild (sp, noId)] else []))
                  end
                val yes = tree (replace (cols, c, v :: (if hasArg then [w] else [])), List.map yesRow rows)
                val yes = if hasArg then Let (w, ExnArg (exnArgTy e, Var v), yes) else yes
                val no = tree (cols, List.filter (fn r => not (same (cell r))) rows)
              in
                If (Prim ("ptr_eq", SOME (eqTy Ty.exnCon), [ExnCon (Var v), exnConExp e]), yes, no)
              end
          | KConst =>
              let
                val (sc, slot) = case p of PScon (sc, slot, _, _) => (sc, slot) | _ => Error.bug "a constant pattern"
                val rowsV = Vector.fromList rows
                fun placed (places : int list) : (int * row) list = List.map (fn i => (i, Vector.sub (rowsV, i))) places
                (* Where every constant of the column is written as one,
                   its rows are split once (groupConstants; big-adts M4). A
                   column of strings, where it names many: split by every
                   one at once, the value found among them by stringSwitch,
                   and the rows of none a join point it jumps to
                   (performance M5) *)
                fun manyStrings ({groups, ...} : constants) =
                  Vector.length groups >= stringSwitchMin andalso Ty.equal (sconTy (sc, slot), Ty.string)
                  andalso Vector.all (fn {scon = SString _, ...} => true | _ => false) groups
                fun stringCases ({groups, wilds, ...} : constants) =
                  let
                    val rest = replace (cols, c, [])
                    fun drop r = put (r, [])
                    val wilds = placed wilds
                    val none = tree (rest, List.map (drop o #2) wilds)
                    val j = freshVar ()
                    fun branch ({scon, places, ...} : constGroup) =
                      case scon of
                        SString s => (s, tree (rest, merge (drop, drop) (placed places, wilds)))
                      | _ => Error.bug "a string constant"
                  in
                    Join (j, [], none, stringSwitch (v, List.map branch (Vector.foldr (op ::) [] groups), Jump (j, [])))
                  end
                (* a column of many ints, chars or words (valueSwitchMin);
                   a Word64.word's by halving only *)
                val charTy = Ty.con (#stamp Types.charTycon, "char", [])
                val wordTy = Ty.con (#stamp Types.wordTycon, "word", [])
                fun isWord64Ty t =
                  case Ty.view t of
                    Ty.Con (s, _, _) => Types.isWord64Stamp s
                  | _ => false
                fun manyValues ({groups, ...} : constants) =
                  Vector.length groups >= valueSwitchMin
                  andalso (let val t = sconTy (sc, slot)
                           in Ty.equal (t, Ty.int) orelse Ty.equal (t, charTy) orelse Ty.equal (t, wordTy) orelse isWord64Ty t end)
                  andalso Vector.all (fn {scon = SInt _, ...} => true | {scon = SChar _, ...} => true | {scon = SWord _, ...} => true
                                       | _ => false) groups
                fun valueCases ({groups, wilds, ...} : constants) =
                  let
                    val rest = replace (cols, c, [])
                    fun drop r = put (r, [])
                    val wilds = placed wilds
                    val none = tree (rest, List.map (drop o #2) wilds)
                    val j = freshVar ()
                    val ty = sconTy (sc, slot)
                    val (lt, constOf) =
                      if Ty.equal (ty, charTy) then ("char_lt", fn k => CChar (IntInf.toInt k))
                      else if Ty.equal (ty, wordTy) then ("word_lt", fn k => CWord k)
                      else if isWord64Ty ty then ("word64_lt", fn k => CWord k)
                      else ("int_lt", fn k => CInt k)
                    (* a run's table: of a value an immediate always is *)
                    val tables = not (isWord64Ty ty)
                    fun keyOf sc' =
                      case sc' of
                        SInt i => i
                      | SChar (k, _) => IntInf.fromInt k
                      | SWord w => w
                      | _ => Error.bug "an int constant"
                    (* each constant's code, in the order the rows first name
                       it, then by its value *)
                    val coded = List.map (fn ({scon, places, ...} : constGroup) =>
                                            (keyOf scon, tree (rest, merge (drop, drop) (placed places, wilds))))
                                         (Vector.foldr (op ::) [] groups)
                    val sorted = Types.sortBy (fn ((a, _), (b, _)) => IntInf.< (a, b)) coded
                    (* the dense runs, each as long as it stays dense, in order *)
                    fun runs ([], acc) = List.rev acc
                      | runs ((k, e) :: more, acc) =
                          let
                            fun grow ((k', e') :: more', n, members) =
                                  if IntInf.<= (k', keyMax) andalso denseRun (IntInf.- (k', k), n + 1)
                                     andalso IntInf.< (IntInf.- (k', k), IntInf.fromInt valueRunMax)
                                  then grow (more', n + 1, (k', e') :: members)
                                  else (List.rev members, n, (k', e') :: more')
                              | grow ([], n, members) = (List.rev members, n, [])
                            val (members, n, after) =
                              if tables andalso IntInf.>= (k, keyMin) andalso IntInf.<= (k, keyMax) then grow (more, 1, [(k, e)])
                              else ([(k, e)], 1, more)
                          in
                            if n >= valueRunMin
                            then runs (after, Run (k, List.map (fn (k', e') => (IntInf.toInt k', e')) members) :: acc)
                            else runs (after, List.revAppend (List.map One members, acc))
                          end
                    val segments = runs (sorted, [])
                    fun prim (p, ty', args) = Prim (p, SOME (Ty.arrow (Ty.tuple [ty, ty], ty')), args)
                    fun const k = Const (constAt (constOf k, ty), ty)
                    fun firstKey (One (k, _)) = k
                      | firstKey (Run (k, _)) = k
                    fun test (One (k, e), no) = If (prim ("poly_eq", Ty.bool, [Var v, const k]), e, no)
                      | test (Run (_, arms), no) = Switch (Var v, arms, no)
                    fun dispatch (segs, n) =
                      if n <= 3 then List.foldr test (Jump (j, [])) segs
                      else
                        let
                          val h = n div 2
                          val (low, high) = (List.take (segs, h), List.drop (segs, h))
                        in
                          If (prim (lt, Ty.bool, [Var v, const (firstKey (hd high))]), dispatch (low, h), dispatch (high, n - h))
                        end
                  in
                    Join (j, [], none, dispatch (segments, List.length segments))
                  end
                (* Else the value is tested for one constant at a time: the
                   first row's, where it is its rows and the wild ones, where
                   it is not the rest, again while the first row of the rest
                   tests this column. Each constant's rows found by its
                   place, and its type and expression made once. *)
                fun oneByOne ({groups, groupOf, wilds} : constants) =
                  let
                    val n = Vector.length rowsV
                    val tested = Array.array (Vector.length groups, false)
                    fun out i = case Vector.sub (groupOf, i) of SOME g => Array.sub (tested, g) | NONE => false
                    fun next i = if i < n andalso out i then next (i + 1) else i
                    val wilds = placed wilds
                    (* the tests from the one of the row at first, each its
                       constant and where it is, reversed; and where the
                       value is none of them *)
                    fun tests (first, made) =
                      let
                        val g = valOf (Vector.sub (groupOf, first))
                        val {scon, slot, span, places} = Vector.sub (groups, g)
                        val yes = tree (cols, merge (fn r => put (r, [PWild (span, noId)]), fn r => r) (placed places, wilds))
                        val () = Array.update (tested, g, true)
                        val made = (scon, slot, yes) :: made
                        val first = next first
                      in
                        if first >= n then (made, failure)
                        else if firstIndex (not o isWild) (#pats (Vector.sub (rowsV, first))) = SOME c
                        then (spend (); tests (first, made))
                        else (made, tree (cols, Vector.foldri (fn (i, r, rs) => if out i then rs else r :: rs) [] rowsV))
                      end
                    val (made, none) = tests (0, [])
                  in
                    List.foldl (fn ((sc, slot, yes), no) =>
                                  let val t = sconTy (sc, slot)
                                  in If (Prim ("poly_eq", SOME (eqTy t), [Var v, sconExpAt (sc, slot, t)]), yes, no) end)
                               none made
                  end
                (* A column with a constant made through a function
                   (`_overload ... via`, an IntInf.int) is split one constant
                   at a time, by its rows: two such constants that differ may
                   still be one value. *)
                fun same q =
                  case q of
                    PScon (sc', slot', _, _) =>
                      if itself (sc, slot) andalso itself (sc', slot') then sconConst sc = sconConst sc' else sc = sc'
                  | _ => false
                fun other q =
                  case q of
                    PScon (sc', slot', _, _) => itself (sc, slot) andalso itself (sc', slot') andalso sconConst sc <> sconConst sc'
                  | _ => false
                (* where the value is the constant, a row of another literal
                   cannot match; one of another constant is still tested *)
                fun oneConstant () =
                  let
                    val yes = tree (cols, List.mapPartial (fn r => let val q = cell r
                                                                   in
                                                                     if same q then SOME (put (r, [PWild (sp, noId)]))
                                                                     else if other q then NONE
                                                                     else SOME r
                                                                   end) rows)
                    val no = tree (cols, List.filter (fn r => not (same (cell r))) rows)
                    val t = sconTy (sc, slot)
                  in
                    If (Prim ("poly_eq", SOME (eqTy t), [Var v, sconExp (sc, slot)]), yes, no)
                  end
                (* a column of strings written as constants, where it names
                   many: split by every one at once, the value found among
                   them by stringSwitch, and the rows of none a join point
                   it jumps to (performance M5) *)
                fun stringOf q =
                  case q of
                    PScon (sc' as SString s, slot', _, _) => if itself (sc', slot') then SOME s else NONE
                  | _ => NONE
                fun everyString strings =
                  let
                    val rest = replace (cols, c, [])
                    fun branch s =
                      tree (rest, List.mapPartial (fn r => case stringOf (cell r) of
                                                             SOME s' => if s' = s then SOME (put (r, [])) else NONE
                                                           | NONE => SOME (put (r, []))) rows)
                    val none = tree (rest, List.mapPartial (fn r => if isWild (cell r) then SOME (put (r, [])) else NONE) rows)
                    val j = freshVar ()
                  in
                    Join (j, [], none, stringSwitch (v, List.map (fn s => (s, branch s)) strings, Jump (j, [])))
                  end
                fun throughFunctions () =
                  let
                    val strings =
                      List.foldl (fn (r, acc) => case stringOf (cell r) of
                                                   SOME s => if List.exists (fn s' => s' = s) acc then acc else acc @ [s]
                                                 | NONE => acc) [] rows
                  in
                    if List.length strings >= stringSwitchMin andalso Ty.equal (sconTy (sc, slot), Ty.string)
                       andalso List.all (fn r => isWild (cell r) orelse isSome (stringOf (cell r))) rows
                    then everyString strings
                    else oneConstant ()
                  end
              in
                case groupConstants (List.map cell rows) of
                  SOME cs =>
                    if manyStrings cs then stringCases cs
                    else if manyValues cs then valueCases cs
                    else oneByOne cs
                | NONE => throughFunctions ()
              end
        end

      (* every choice of an element from each list, in order *)
      fun choices [] = [[]]
        | choices (xs :: rest) =
          let val tails = choices rest
          in List.concat (List.map (fn x => List.map (fn t => x :: t) tails) xs) end
      fun rowsOf (i, (pats, _)) =
        if List.exists hasOr pats then
          List.map (fn alt => {pats = alt, binds = [], rule = i}) (choices (List.map alternatives pats))
        else [{pats = pats, binds = [], rule = i}]
      (* the rows of the rules in their order, each rule's with its index *)
      val tree = tree (vars, List.concat (List.rev (#2 (List.foldl (fn (rule, (i, made)) => (i + 1, rowsOf (i, rule) :: made))
                                                                    (0, []) rules))))
      (* A rule the tree reaches by one leaf has its body in that leaf, its
         parameters bound to what the jump gives, and no join point: so no
         chain of a join point for each rule reaches Simplify, which would
         place each in a walk of the rest (big-adts D2 B). A leaf is in the
         tree's If, Let, Seq, Join and Switch (a run of int or char
         constants, big-adts M9), which is all the tree makes around one. *)
      val placed : ((int * Ty.ty) list * lexp) StampTable.table = StampTable.table 16
      val () = Vector.appi (fn (i, (j, params, body, _, _)) =>
                              if Array.sub (leaves, i) = 1 then StampTable.insert (placed, j, (params, body)) else ()) joins
      val nplaced = Array.foldl (fn (n, k) => if n = 1 then k + 1 else k) 0 leaves
      val found = ref 0
      fun place e =
        case e of
          Jump (j, xs) =>
            (case StampTable.find (placed, j) of
               SOME (params, body) => (found := !found + 1; ListPair.foldr (fn ((p, _), x, k) => Let (p, x, k)) body (params, xs))
             | NONE => e)
        | If (c, t, f) => If (c, place t, place f)
        | Let (x, v, k) => Let (x, v, place k)
        | Seq (a, k) => Seq (a, place k)
        | Join (j, ps, b, s) => Join (j, ps, place b, place s)
        | Switch (x, arms, d) => let val arms = List.map (fn (k, a) => (k, place a)) arms in Switch (x, arms, place d) end
        | _ => e
      val tree = if nplaced = 0 then tree else place tree
      val () = if !found = nplaced then () else Error.bug "a rule's one leaf not found in its tree"
    in
      Vector.foldr (fn ((j, params, body, _, _), k) => if isSome (StampTable.find (placed, j)) then k else Join (j, params, body, k))
                   tree joins
    end

  fun useTrees rules = List.length rules >= 2 andalso Pass.enabled ("trees", 0)

  (* A match with an or-pattern is a decision tree at every level. *)
  fun anyOr (rules : (pat list * lexp) list) = List.exists (fn (pats, _) => List.exists hasOr pats) rules

  (* The tree, or the rules in turn where it is too big: the wide constants
     made for the tree are then named by nothing, and set by nothing. *)
  fun treeOr (vars, clauses, failure, inTurn : unit -> lexp) : lexp =
    let val made = !hoisted
    in trees (vars, clauses, failure) handle TooBig => (hoisted := made; inTurn ()) end

  (* Match the value in v against rules in order; `failure` runs if none matches. *)
  fun compileMatch (v : int, rules : (pat * lexp) list, failure : lexp) : lexp =
    let
      val clauses = List.map (fn (p, b) => ([p], b)) rules
      fun inTurn () = backtrack (v, rules, failure)
    in if anyOr clauses orelse useTrees clauses then treeOr ([v], clauses, failure, inTurn) else inTurn () end

  (* Multi-argument clauses (fun declarations): each clause has one pattern per parameter. *)
  fun compileClauses (vars : int list, clauses : (pat list * lexp) list, failure : lexp) : lexp =
    let fun inTurn () = backtrackClauses (vars, clauses, failure)
    in if anyOr clauses orelse useTrees clauses then treeOr (vars, clauses, failure, inTurn) else inTurn () end
end
