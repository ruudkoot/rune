(* Typed composable column expression DSL (2-valued and 3-valued Kleene
   missing semantics, FD hint extraction) and aggregate descriptors for V2. *)
structure V2Expr =
struct
  datatype hint_node =
      HCol of string
    | HNonNullLit
    | HAnd of hint_node * hint_node
    | HEq of hint_node * hint_node
    | HOther

  type 'a expr = {
    deps : string list,
    hint : hint_node,
    ordHash : 'a OrdHash.t option,
    compile : (string -> V2Col.col_data) -> (int -> 'a option)
  }

  fun mergeDeps (a : string list, b : string list) : string list =
    FdSet.setToList (FdSet.setUnion (FdSet.setFromList a, FdSet.setFromList b))

  fun deps (e : 'a expr) : string list = #deps e

  fun extractHintsFromNode (h : hint_node) : FdSet.select_hint list =
    case h of
      HAnd (a, b) => extractHintsFromNode a @ extractHintsFromNode b
    | HEq (HCol c, HNonNullLit) => [FdSet.ConstEq c]
    | HEq (HNonNullLit, HCol c) => [FdSet.ConstEq c]
    | HEq (HCol c1, HCol c2) => [FdSet.AttrEq (c1, c2)]
    | _ => []

  fun selectHints (e : bool expr) : FdSet.select_hint list =
    extractHintsFromNode (#hint e)

  fun compile (e : 'a expr) (lookup : string -> V2Col.col_data) : int -> 'a option =
    #compile e lookup

  fun pickOrdHash (e1 : 'a expr, e2 : 'a expr) : 'a OrdHash.t =
    case #ordHash e1 of
      SOME oh => oh
    | NONE =>
        case #ordHash e2 of
          SOME oh => oh
        | NONE => raise Fail "V2Expr: comparison requires at least one col/typed-lit operand or cmpBy/eqBy"

  (* ---- Constructors ---- *)

  fun col (c : 'a V2Col.col) : 'a expr =
    let
      val nm = V2Col.name c
    in
      {deps = [nm],
       hint = HCol nm,
       ordHash = SOME (V2Col.ordHash c),
       compile = fn lookup =>
         let
           val cd = lookup nm
           val () =
             if V2Col.dataPrismId cd <> V2Col.prismId c then
               raise V2Col.TypeMismatch ("column '" ^ nm ^ "' witness mismatch (got "
                                         ^ V2Col.kindToString (V2Col.dataKind cd) ^ ")")
             else ()
         in
           if not (V2Col.hasNulls cd) then
             (fn i => SOME (V2Col.get c (cd, i)))
           else
             (fn i => V2Col.getOpt c (cd, i))
         end}
    end

  fun lit (x : 'a) : 'a expr =
    {deps = [],
     hint = HNonNullLit,
     ordHash = NONE,
     compile = fn _ => fn _ => SOME x}

  fun litTyped (oh : 'a OrdHash.t, x : 'a) : 'a expr =
    {deps = [],
     hint = HNonNullLit,
     ordHash = SOME oh,
     compile = fn _ => fn _ => SOME x}

  fun litInt (n : int) : int expr = litTyped (OrdHash.int, n)
  fun litInt64 (n : Int64.int) : Int64.int expr = litTyped (OrdHash.int64, n)
  fun litReal (r : real) : real expr = litTyped (OrdHash.realTotal, r)
  fun litBool (b : bool) : bool expr = litTyped (OrdHash.bool, b)
  fun litStr (s : string) : string expr = litTyped (OrdHash.string, s)
  fun litDate (d : CivilDate.t) : CivilDate.t expr = litTyped (OrdHash.civilDate, d)

  fun litNull () : 'a expr =
    {deps = [],
     hint = HOther,
     ordHash = NONE,
     compile = fn _ => fn _ => NONE}

  (* ---- Lifting SML functions ---- *)

  fun mapWith (oh : 'b OrdHash.t) (f : 'a -> 'b) (e : 'a expr) : 'b expr =
    {deps = #deps e,
     hint = HOther,
     ordHash = SOME oh,
     compile = fn lookup =>
       let val ev = #compile e lookup
       in fn i => case ev i of NONE => NONE | SOME x => SOME (f x) end}

  fun map (f : 'a -> 'b) (e : 'a expr) : 'b expr =
    {deps = #deps e,
     hint = HOther,
     ordHash = NONE,
     compile = fn lookup =>
       let val ev = #compile e lookup
       in fn i => case ev i of NONE => NONE | SOME x => SOME (f x) end}

  fun map2With (oh : 'c OrdHash.t) (f : 'a * 'b -> 'c) (e1 : 'a expr, e2 : 'b expr) : 'c expr =
    {deps = mergeDeps (#deps e1, #deps e2),
     hint = HOther,
     ordHash = SOME oh,
     compile = fn lookup =>
       let
         val ev1 = #compile e1 lookup
         val ev2 = #compile e2 lookup
       in
         fn i =>
           case (ev1 i, ev2 i) of
             (SOME x, SOME y) => SOME (f (x, y))
           | _ => NONE
       end}

  fun map2 (f : 'a * 'b -> 'c) (e1 : 'a expr, e2 : 'b expr) : 'c expr =
    {deps = mergeDeps (#deps e1, #deps e2),
     hint = HOther,
     ordHash = NONE,
     compile = fn lookup =>
       let
         val ev1 = #compile e1 lookup
         val ev2 = #compile e2 lookup
       in
         fn i =>
           case (ev1 i, ev2 i) of
             (SOME x, SOME y) => SOME (f (x, y))
           | _ => NONE
       end}

  fun mapOpt (f : 'a option -> 'b option) (e : 'a expr) : 'b expr =
    {deps = #deps e,
     hint = HOther,
     ordHash = NONE,
     compile = fn lookup =>
       let val ev = #compile e lookup
       in fn i => f (ev i) end}

  fun map2Opt (f : 'a option * 'b option -> 'c option) (e1 : 'a expr, e2 : 'b expr) : 'c expr =
    {deps = mergeDeps (#deps e1, #deps e2),
     hint = HOther,
     ordHash = NONE,
     compile = fn lookup =>
       let
         val ev1 = #compile e1 lookup
         val ev2 = #compile e2 lookup
       in
         fn i => f (ev1 i, ev2 i)
       end}

  fun ifThenElse (cond : bool expr, thn : 'a expr, els : 'a expr) : 'a expr =
    {deps = mergeDeps (#deps cond, mergeDeps (#deps thn, #deps els)),
     hint = HOther,
     ordHash = (case #ordHash thn of SOME oh => SOME oh | NONE => #ordHash els),
     compile = fn lookup =>
       let
         val ec = #compile cond lookup
         val et = #compile thn lookup
         val ee = #compile els lookup
       in
         fn i =>
           case ec i of
             SOME true => et i
           | _ => ee i
       end}

  (* ---- Arithmetic & String ops ---- *)

  fun add (a : real expr, b : real expr) : real expr = map2With OrdHash.realTotal Real.+ (a, b)
  fun sub (a : real expr, b : real expr) : real expr = map2With OrdHash.realTotal Real.- (a, b)
  fun mul (a : real expr, b : real expr) : real expr = map2With OrdHash.realTotal Real.* (a, b)
  fun op div (a : real expr, b : real expr) : real expr = map2With OrdHash.realTotal Real./ (a, b)
  val divReal : real expr * real expr -> real expr = op div
  fun neg (a : real expr) : real expr = mapWith OrdHash.realTotal Real.~ a
  fun abs (a : real expr) : real expr = mapWith OrdHash.realTotal Real.abs a

  fun addInt (a : int expr, b : int expr) : int expr = map2With OrdHash.int Int.+ (a, b)
  fun subInt (a : int expr, b : int expr) : int expr = map2With OrdHash.int Int.- (a, b)
  fun mulInt (a : int expr, b : int expr) : int expr = map2With OrdHash.int Int.* (a, b)
  fun divInt (a : int expr, b : int expr) : int expr = map2With OrdHash.int Int.div (a, b)
  fun modInt (a : int expr, b : int expr) : int expr = map2With OrdHash.int Int.mod (a, b)
  fun negInt (a : int expr) : int expr = mapWith OrdHash.int Int.~ a
  fun absInt (a : int expr) : int expr = mapWith OrdHash.int Int.abs a

  fun addInt64 (a : Int64.int expr, b : Int64.int expr) : Int64.int expr =
    map2With OrdHash.int64 Int64.+ (a, b)
  fun subInt64 (a : Int64.int expr, b : Int64.int expr) : Int64.int expr =
    map2With OrdHash.int64 Int64.- (a, b)
  fun mulInt64 (a : Int64.int expr, b : Int64.int expr) : Int64.int expr =
    map2With OrdHash.int64 Int64.* (a, b)
  fun divInt64 (a : Int64.int expr, b : Int64.int expr) : Int64.int expr =
    map2With OrdHash.int64 Int64.div (a, b)

  fun toReal (a : int expr) : real expr = mapWith OrdHash.realTotal Real.fromInt a
  fun int64ToReal (a : Int64.int expr) : real expr =
    mapWith OrdHash.realTotal (fn x => Real.fromLargeInt (Int64.toLarge x)) a
  fun realToInt (a : real expr) : int expr = mapWith OrdHash.int Real.floor a

  fun strConcat (a : string expr, b : string expr) : string expr =
    map2With OrdHash.string (fn (x, y) => x ^ y) (a, b)
  fun strLen (a : string expr) : int expr = mapWith OrdHash.int String.size a
  fun strUpper (a : string expr) : string expr = mapWith OrdHash.string (String.map Char.toUpper) a
  fun strLower (a : string expr) : string expr = mapWith OrdHash.string (String.map Char.toLower) a
  fun strContains (a : string expr, needle : string) : bool expr =
    let
      val nn = String.size needle
      fun hasSub s =
        if nn = 0 then true
        else
          let
            val sn = String.size s
            fun matchAt i j =
              if j >= nn then true
              else if String.sub (s, i + j) = String.sub (needle, j) then matchAt i (j + 1)
              else false
            fun go i =
              if i + nn > sn then false
              else if matchAt i 0 then true
              else go (i + 1)
          in
            go 0
          end
    in
      mapWith OrdHash.bool hasSub a
    end

  (* ---- 2-valued comparison and missing-value ops ---- *)

  fun cmpBy (cmp : 'a * 'a -> order) (e1 : 'a expr, e2 : 'a expr) : order expr =
    {deps = mergeDeps (#deps e1, #deps e2),
     hint = HOther,
     ordHash = NONE,
     compile = fn lookup =>
       let
         val ev1 = #compile e1 lookup
         val ev2 = #compile e2 lookup
       in
         fn i =>
           case (ev1 i, ev2 i) of
             (SOME a, SOME b) => SOME (cmp (a, b))
           | _ => NONE
       end}

  fun eqBy (eqFn : 'a * 'a -> bool) (e1 : 'a expr, e2 : 'a expr) : bool expr =
    {deps = mergeDeps (#deps e1, #deps e2),
     hint = HEq (#hint e1, #hint e2),
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let
         val ev1 = #compile e1 lookup
         val ev2 = #compile e2 lookup
       in
         fn i =>
           case (ev1 i, ev2 i) of
             (SOME a, SOME b) => SOME (eqFn (a, b))
           | _ => SOME false
       end}

  fun eq (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in eqBy (OrdHash.equal oh) (e1, e2) end

  fun ne (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {deps = mergeDeps (#deps e1, #deps e2),
       hint = HOther,
       ordHash = SOME OrdHash.bool,
       compile = fn lookup =>
         let
           val ev1 = #compile e1 lookup
           val ev2 = #compile e2 lookup
         in
           fn i =>
             case (ev1 i, ev2 i) of
               (SOME a, SOME b) => SOME (not (OrdHash.equal oh (a, b)))
             | _ => SOME false
         end}
    end

  fun cmpPred (want : order -> bool) (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {deps = mergeDeps (#deps e1, #deps e2),
       hint = HOther,
       ordHash = SOME OrdHash.bool,
       compile = fn lookup =>
         let
           val ev1 = #compile e1 lookup
           val ev2 = #compile e2 lookup
         in
           fn i =>
             case (ev1 i, ev2 i) of
               (SOME a, SOME b) => SOME (want (#compare oh (a, b)))
             | _ => SOME false
         end}
    end

  fun lt (e1 : 'a expr, e2 : 'a expr) : bool expr = cmpPred (fn LESS => true | _ => false) (e1, e2)
  fun le (e1 : 'a expr, e2 : 'a expr) : bool expr = cmpPred (fn GREATER => false | _ => true) (e1, e2)
  fun gt (e1 : 'a expr, e2 : 'a expr) : bool expr = cmpPred (fn GREATER => true | _ => false) (e1, e2)
  fun ge (e1 : 'a expr, e2 : 'a expr) : bool expr = cmpPred (fn LESS => false | _ => true) (e1, e2)

  fun eqMissing (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {deps = mergeDeps (#deps e1, #deps e2),
       hint = HEq (#hint e1, #hint e2),
       ordHash = SOME OrdHash.bool,
       compile = fn lookup =>
         let
           val ev1 = #compile e1 lookup
           val ev2 = #compile e2 lookup
         in
           fn i =>
             case (ev1 i, ev2 i) of
               (NONE, NONE) => SOME true
             | (SOME a, SOME b) => SOME (OrdHash.equal oh (a, b))
             | _ => SOME false
         end}
    end

  fun andb (p : bool expr, q : bool expr) : bool expr =
    {deps = mergeDeps (#deps p, #deps q),
     hint = HAnd (#hint p, #hint q),
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let
         val ep = #compile p lookup
         val eqq = #compile q lookup
       in
         fn i =>
           case ep i of
             SOME true => (case eqq i of SOME true => SOME true | _ => SOME false)
           | _ => SOME false
       end}

  fun orb (p : bool expr, q : bool expr) : bool expr =
    {deps = mergeDeps (#deps p, #deps q),
     hint = HOther,
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let
         val ep = #compile p lookup
         val eqq = #compile q lookup
       in
         fn i =>
           case ep i of
             SOME true => SOME true
           | _ => (case eqq i of SOME true => SOME true | _ => SOME false)
       end}

  fun notb (p : bool expr) : bool expr =
    {deps = #deps p,
     hint = HOther,
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let val ep = #compile p lookup
       in fn i => case ep i of SOME true => SOME false | _ => SOME true end}

  fun isNull (e : 'a expr) : bool expr =
    {deps = #deps e,
     hint = HOther,
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let val ev = #compile e lookup
       in fn i => SOME (not (Option.isSome (ev i))) end}

  fun isNotNull (e : 'a expr) : bool expr =
    {deps = #deps e,
     hint = HOther,
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let val ev = #compile e lookup
       in fn i => SOME (Option.isSome (ev i)) end}

  fun coalesce (e1 : 'a expr, e2 : 'a expr) : 'a expr =
    {deps = mergeDeps (#deps e1, #deps e2),
     hint = HOther,
     ordHash = (case #ordHash e1 of SOME oh => SOME oh | NONE => #ordHash e2),
     compile = fn lookup =>
       let
         val ev1 = #compile e1 lookup
         val ev2 = #compile e2 lookup
       in
         fn i => case ev1 i of SOME x => SOME x | NONE => ev2 i
       end}

  fun coalesceList (es : 'a expr list) : 'a expr =
    case es of
      [] => litNull ()
    | [e] => e
    | e :: rest => coalesce (e, coalesceList rest)

  fun isIn (e : 'a expr, xs : 'a list) : bool expr =
    let
      val oh =
        case #ordHash e of
          SOME o' => o'
        | NONE => raise Fail "V2Expr.isIn: expression has no OrdHash witness"
    in
      {deps = #deps e,
       hint = HOther,
       ordHash = SOME OrdHash.bool,
       compile = fn lookup =>
         let val ev = #compile e lookup
         in
           fn i =>
             case ev i of
               NONE => SOME false
             | SOME a => SOME (List.exists (fn x => OrdHash.equal oh (a, x)) xs)
         end}
    end

  (* ---- Explicit 3-valued Kleene ops ---- *)

  fun eq3 (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {deps = mergeDeps (#deps e1, #deps e2),
       hint = HEq (#hint e1, #hint e2),
       ordHash = SOME OrdHash.bool,
       compile = fn lookup =>
         let
           val ev1 = #compile e1 lookup
           val ev2 = #compile e2 lookup
         in
           fn i =>
             case (ev1 i, ev2 i) of
               (SOME a, SOME b) => SOME (OrdHash.equal oh (a, b))
             | _ => NONE
         end}
    end

  fun ne3 (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {deps = mergeDeps (#deps e1, #deps e2),
       hint = HOther,
       ordHash = SOME OrdHash.bool,
       compile = fn lookup =>
         let
           val ev1 = #compile e1 lookup
           val ev2 = #compile e2 lookup
         in
           fn i =>
             case (ev1 i, ev2 i) of
               (SOME a, SOME b) => SOME (not (OrdHash.equal oh (a, b)))
             | _ => NONE
         end}
    end

  fun cmpPred3 (want : order -> bool) (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {deps = mergeDeps (#deps e1, #deps e2),
       hint = HOther,
       ordHash = SOME OrdHash.bool,
       compile = fn lookup =>
         let
           val ev1 = #compile e1 lookup
           val ev2 = #compile e2 lookup
         in
           fn i =>
             case (ev1 i, ev2 i) of
               (SOME a, SOME b) => SOME (want (#compare oh (a, b)))
             | _ => NONE
         end}
    end

  fun lt3 (e1 : 'a expr, e2 : 'a expr) : bool expr = cmpPred3 (fn LESS => true | _ => false) (e1, e2)
  fun le3 (e1 : 'a expr, e2 : 'a expr) : bool expr = cmpPred3 (fn GREATER => false | _ => true) (e1, e2)
  fun gt3 (e1 : 'a expr, e2 : 'a expr) : bool expr = cmpPred3 (fn GREATER => true | _ => false) (e1, e2)
  fun ge3 (e1 : 'a expr, e2 : 'a expr) : bool expr = cmpPred3 (fn LESS => false | _ => true) (e1, e2)

  fun and3 (p : bool expr, q : bool expr) : bool expr =
    {deps = mergeDeps (#deps p, #deps q),
     hint = HAnd (#hint p, #hint q),
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let
         val ep = #compile p lookup
         val eqq = #compile q lookup
       in
         fn i =>
           case (ep i, eqq i) of
             (SOME false, _) => SOME false
           | (_, SOME false) => SOME false
           | (SOME true, SOME true) => SOME true
           | _ => NONE
       end}

  fun or3 (p : bool expr, q : bool expr) : bool expr =
    {deps = mergeDeps (#deps p, #deps q),
     hint = HOther,
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let
         val ep = #compile p lookup
         val eqq = #compile q lookup
       in
         fn i =>
           case (ep i, eqq i) of
             (SOME true, _) => SOME true
           | (_, SOME true) => SOME true
           | (SOME false, SOME false) => SOME false
           | _ => NONE
       end}

  fun not3 (p : bool expr) : bool expr =
    {deps = #deps p,
     hint = HOther,
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let val ep = #compile p lookup
       in fn i => case ep i of SOME b => SOME (not b) | NONE => NONE end}

  fun isTrue (p : bool expr) : bool expr =
    {deps = #deps p,
     hint = #hint p,
     ordHash = SOME OrdHash.bool,
     compile = fn lookup =>
       let val ep = #compile p lookup
       in fn i => case ep i of SOME true => SOME true | _ => SOME false end}

  (* ---- Aggregate descriptors (Agg) ---- *)

  structure Agg =
  struct
    type spec = {
      outCol : V2Col.any_col,
      deps : string list,
      compute : (string -> V2Col.col_data) -> int vector list -> V2Col.col_data
    }

    fun outCol (s : spec) : V2Col.any_col = #outCol s
    fun deps (s : spec) : string list = #deps s

    fun count (out : int V2Col.col) : spec =
      {outCol = V2Col.any out,
       deps = [],
       compute = fn _ => fn groups =>
         let
           val gv = Vector.fromList groups
         in
           V2Col.tabulate out (Vector.length gv) (fn gi => Vector.length (Vector.sub (gv, gi)))
         end}

    fun countNonNull (out : int V2Col.col, src : V2Col.any_col) : spec =
      let
        val srcName = V2Col.anyName src
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulate out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val n = Vector.length idxs
                 fun go (k, acc) =
                   if k >= n then acc
                   else if V2Col.isNullAt (cd, Vector.sub (idxs, k)) then go (k + 1, acc)
                   else go (k + 1, acc + 1)
               in
                 go (0, 0)
               end)
           end}
      end

    fun countDistinct (out : int V2Col.col, src : V2Col.any_col) : spec =
      let
        val srcName = V2Col.anyName src
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulate out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val nonNull =
                   List.filter (fn r => not (V2Col.isNullAt (cd, r)))
                     (List.tabulate (Vector.length idxs, fn k => Vector.sub (idxs, k)))
                 val sorted = ListSort.sort (fn (a, b) => V2Col.compareAt (cd, a, b)) nonNull
                 fun countUniq ([], acc) = acc
                   | countUniq ([_], acc) = acc + 1
                   | countUniq (a :: (rest as b :: _), acc) =
                       if V2Col.compareAt (cd, a, b) = EQUAL then countUniq (rest, acc)
                       else countUniq (rest, acc + 1)
               in
                 countUniq (sorted, 0)
               end)
           end}
      end

    fun sumExpr (out : real V2Col.col) (e : real expr) : spec =
      {outCol = V2Col.any out,
       deps = #deps e,
       compute = fn lookup => fn groups =>
         let
           val ev = #compile e lookup
           val gv = Vector.fromList groups
         in
           V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
             let
               val idxs = Vector.sub (gv, gi)
               val n = Vector.length idxs
               fun go (k, hasAny, acc) =
                 if k >= n then (if hasAny then SOME acc else NONE)
                 else
                   case ev (Vector.sub (idxs, k)) of
                     NONE => go (k + 1, hasAny, acc)
                   | SOME x => go (k + 1, true, acc + x)
             in
               go (0, false, 0.0)
             end)
         end}

    fun sum (out : real V2Col.col, src : real V2Col.col) : spec =
      sumExpr out (col src)

    fun sumIntExpr (out : int V2Col.col) (e : int expr) : spec =
      {outCol = V2Col.any out,
       deps = #deps e,
       compute = fn lookup => fn groups =>
         let
           val ev = #compile e lookup
           val gv = Vector.fromList groups
         in
           V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
             let
               val idxs = Vector.sub (gv, gi)
               val n = Vector.length idxs
               fun go (k, hasAny, acc) =
                 if k >= n then (if hasAny then SOME acc else NONE)
                 else
                   case ev (Vector.sub (idxs, k)) of
                     NONE => go (k + 1, hasAny, acc)
                   | SOME x => go (k + 1, true, acc + x)
             in
               go (0, false, 0)
             end)
         end}

    fun sumInt (out : int V2Col.col, src : int V2Col.col) : spec =
      sumIntExpr out (col src)

    fun sumInt64 (out : Int64.int V2Col.col, src : Int64.int V2Col.col) : spec =
      let
        val srcName = V2Col.name src
        val z = Int64.fromInt 0
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val n = Vector.length idxs
                 fun go (k, hasAny, acc) =
                   if k >= n then (if hasAny then SOME acc else NONE)
                   else
                     case V2Col.getOpt src (cd, Vector.sub (idxs, k)) of
                       NONE => go (k + 1, hasAny, acc)
                     | SOME x => go (k + 1, true, Int64.+ (acc, x))
               in
                 go (0, false, z)
               end)
           end}
      end

    fun meanExpr (out : real V2Col.col) (e : real expr) : spec =
      {outCol = V2Col.any out,
       deps = #deps e,
       compute = fn lookup => fn groups =>
         let
           val ev = #compile e lookup
           val gv = Vector.fromList groups
         in
           V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
             let
               val idxs = Vector.sub (gv, gi)
               val n = Vector.length idxs
               fun go (k, cnt, sumAcc) =
                 if k >= n then
                   if cnt = 0 then NONE else SOME (sumAcc / Real.fromInt cnt)
                 else
                   case ev (Vector.sub (idxs, k)) of
                     NONE => go (k + 1, cnt, sumAcc)
                   | SOME x => go (k + 1, cnt + 1, sumAcc + x)
             in
               go (0, 0, 0.0)
             end)
         end}

    fun mean (out : real V2Col.col, src : real V2Col.col) : spec =
      meanExpr out (col src)

    fun welfordVarStd (wantStd : bool) (out : real V2Col.col, src : real V2Col.col) : spec =
      let
        val srcName = V2Col.name src
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val n = Vector.length idxs
                 fun go (k, cnt, m, m2) =
                   if k >= n then
                     if cnt < 2 then NONE
                     else
                       let val v = m2 / Real.fromInt (cnt - 1)
                       in SOME (if wantStd then Math.sqrt v else v) end
                   else
                     case V2Col.getOpt src (cd, Vector.sub (idxs, k)) of
                       NONE => go (k + 1, cnt, m, m2)
                     | SOME x =>
                         let
                           val cnt' = cnt + 1
                           val delta = x - m
                           val m' = m + delta / Real.fromInt cnt'
                           val delta2 = x - m'
                         in
                           go (k + 1, cnt', m', m2 + delta * delta2)
                         end
               in
                 go (0, 0, 0.0, 0.0)
               end)
           end}
      end

    fun var (out : real V2Col.col, src : real V2Col.col) : spec =
      welfordVarStd false (out, src)

    fun std (out : real V2Col.col, src : real V2Col.col) : spec =
      welfordVarStd true (out, src)

    fun quantile (out : real V2Col.col, src : real V2Col.col, p : real) : spec =
      let
        val srcName = V2Col.name src
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val n = Vector.length idxs
                 fun collect (k, acc) =
                   if k >= n then List.rev acc
                   else
                     case V2Col.getOpt src (cd, Vector.sub (idxs, k)) of
                       NONE => collect (k + 1, acc)
                     | SOME x => collect (k + 1, x :: acc)
                 val xs = collect (0, [])
               in
                 case xs of
                   [] => NONE
                 | _ =>
                     if List.all Real.isFinite xs then
                       SOME (Stats.quantile Stats.R7 (Vector.fromList xs, p))
                     else
                       let
                         val sorted = Vector.fromList (ListSort.sort (#compare OrdHash.realTotal) xs)
                         val m = Vector.length sorted
                         val idx = Real.floor (p * Real.fromInt (m - 1))
                       in
                         SOME (Vector.sub (sorted, Int.max (0, Int.min (m - 1, idx))))
                       end
               end)
           end}
      end

    fun median (out : real V2Col.col, src : real V2Col.col) : spec =
      quantile (out, src, 0.5)

    fun extremum (wantMax : bool) (out : 'a V2Col.col, src : 'a V2Col.col) : spec =
      let
        val srcName = V2Col.name src
        val cmp = #compare (V2Col.ordHash src)
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val n = Vector.length idxs
                 fun go (k, bestOpt) =
                   if k >= n then bestOpt
                   else
                     case V2Col.getOpt src (cd, Vector.sub (idxs, k)) of
                       NONE => go (k + 1, bestOpt)
                     | SOME x =>
                         case bestOpt of
                           NONE => go (k + 1, SOME x)
                         | SOME b =>
                             let
                               val ord = cmp (x, b)
                               val replace = if wantMax then ord = GREATER else ord = LESS
                             in
                               go (k + 1, if replace then SOME x else bestOpt)
                             end
               in
                 go (0, NONE)
               end)
           end}
      end

    fun min (out : 'a V2Col.col, src : 'a V2Col.col) : spec = extremum false (out, src)
    fun max (out : 'a V2Col.col, src : 'a V2Col.col) : spec = extremum true (out, src)

    fun first (out : 'a V2Col.col, src : 'a V2Col.col) : spec =
      let
        val srcName = V2Col.name src
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val n = Vector.length idxs
                 fun go k =
                   if k >= n then NONE
                   else case V2Col.getOpt src (cd, Vector.sub (idxs, k)) of
                     SOME x => SOME x
                   | NONE => go (k + 1)
               in
                 go 0
               end)
           end}
      end

    fun last (out : 'a V2Col.col, src : 'a V2Col.col) : spec =
      let
        val srcName = V2Col.name src
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 fun go k =
                   if k < 0 then NONE
                   else case V2Col.getOpt src (cd, Vector.sub (idxs, k)) of
                     SOME x => SOME x
                   | NONE => go (k - 1)
               in
                 go (Vector.length idxs - 1)
               end)
           end}
      end

    fun collect (out : 'a list V2Col.col, src : 'a V2Col.col) : spec =
      let
        val srcName = V2Col.name src
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulate out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val n = Vector.length idxs
                 fun go (k, acc) =
                   if k >= n then List.rev acc
                   else
                     case V2Col.getOpt src (cd, Vector.sub (idxs, k)) of
                       NONE => go (k + 1, acc)
                     | SOME x => go (k + 1, x :: acc)
               in
                 go (0, [])
               end)
           end}
      end

    fun the (out : 'a V2Col.col, src : 'a V2Col.col) : spec =
      let
        val srcName = V2Col.name src
        val eqFn = OrdHash.equal (V2Col.ordHash src)
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulateOpt out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val n = Vector.length idxs
                 fun go (k, seenOpt) =
                   if k >= n then seenOpt
                   else
                     case V2Col.getOpt src (cd, Vector.sub (idxs, k)) of
                       NONE => go (k + 1, seenOpt)
                     | SOME x =>
                         case seenOpt of
                           NONE => go (k + 1, SOME x)
                         | SOME y =>
                             if eqFn (x, y) then go (k + 1, seenOpt)
                             else raise Fail ("Agg.the: differing values in group for column '" ^ srcName ^ "'")
               in
                 go (0, NONE)
               end)
           end}
      end

    fun fold {out : 'b V2Col.col, src : 'a V2Col.col, init : 'b, step : 'a * 'b -> 'b} : spec =
      let
        val srcName = V2Col.name src
      in
        {outCol = V2Col.any out,
         deps = [srcName],
         compute = fn lookup => fn groups =>
           let
             val cd = lookup srcName
             val gv = Vector.fromList groups
           in
             V2Col.tabulate out (Vector.length gv) (fn gi =>
               let
                 val idxs = Vector.sub (gv, gi)
                 val n = Vector.length idxs
                 fun go (k, acc) =
                   if k >= n then acc
                   else
                     case V2Col.getOpt src (cd, Vector.sub (idxs, k)) of
                       NONE => go (k + 1, acc)
                     | SOME x => go (k + 1, step (x, acc))
               in
                 go (0, init)
               end)
           end}
      end

    fun foldExpr {out : 'b V2Col.col, expr : 'a expr, init : 'b, step : 'a * 'b -> 'b} : spec =
      {outCol = V2Col.any out,
       deps = #deps expr,
       compute = fn lookup => fn groups =>
         let
           val ev = #compile expr lookup
           val gv = Vector.fromList groups
         in
           V2Col.tabulate out (Vector.length gv) (fn gi =>
             let
               val idxs = Vector.sub (gv, gi)
               val n = Vector.length idxs
               fun go (k, acc) =
                 if k >= n then acc
                 else
                   case ev (Vector.sub (idxs, k)) of
                     NONE => go (k + 1, acc)
                   | SOME x => go (k + 1, step (x, acc))
             in
               go (0, init)
             end)
         end}
  end
end
