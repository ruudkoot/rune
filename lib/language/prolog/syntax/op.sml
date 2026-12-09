(* Implements: PL_OP *)
structure PlOp :> PL_OP =
struct
  datatype fixity = FX | FY | XF | YF | XFX | XFY | YFX
  datatype class = Prefix | Infix | Postfix

  type entry = {priority : int, fixity : fixity, name : string}

  exception OpError of {kind : string, message : string}

  fun classOf f =
    case f of
      FX => Prefix
    | FY => Prefix
    | XF => Postfix
    | YF => Postfix
    | XFX => Infix
    | XFY => Infix
    | YFX => Infix

  fun fixityToString f =
    case f of
      FX => "fx"
    | FY => "fy"
    | XF => "xf"
    | YF => "yf"
    | XFX => "xfx"
    | XFY => "xfy"
    | YFX => "yfx"

  fun fixityFromString s =
    case s of
      "fx" => SOME FX
    | "fy" => SOME FY
    | "xf" => SOME XF
    | "yf" => SOME YF
    | "xfx" => SOME XFX
    | "xfy" => SOME XFY
    | "yfx" => SOME YFX
    | _ => NONE

  type slot = {prefix : (int * fixity) option, nonPrefix : (int * fixity) option}

  val emptySlot : slot = {prefix = NONE, nonPrefix = NONE}

  fun isEmptySlot ({prefix, nonPrefix} : slot) =
    not (Option.isSome prefix) andalso not (Option.isSome nonPrefix)

  (* Deterministic immutable AVL map from string to slot. *)
  datatype tree =
      Leaf
    | Node of int * string * slot * tree * tree

  type table = tree

  val empty : table = Leaf

  fun height Leaf = 0
    | height (Node (h, _, _, _, _)) = h

  fun node (k, v, l, r) =
    Node (1 + Int.max (height l, height r), k, v, l, r)

  fun balanceFactor Leaf = 0
    | balanceFactor (Node (_, _, _, l, r)) = height l - height r

  fun rotRight (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        node (lk, lv, ll, node (k, v, lr, r))
    | rotRight t = t

  fun rotLeft (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        node (rk, rv, node (k, v, l, rl), rr)
    | rotLeft t = t

  fun rebalance (k, v, l, r) =
    let
      val t = node (k, v, l, r)
      val bf = balanceFactor t
    in
      if bf > 1 then
        if balanceFactor l < 0 then
          rotRight (node (k, v, rotLeft l, r))
        else
          rotRight t
      else if bf < ~1 then
        if balanceFactor r > 0 then
          rotLeft (node (k, v, l, rotRight r))
        else
          rotLeft t
      else
        t
    end

  fun find (Leaf, _) = NONE
    | find (Node (_, k, v, l, r), key) =
        case String.compare (key, k) of
          LESS => find (l, key)
        | GREATER => find (r, key)
        | EQUAL => SOME v

  fun insert (Leaf, key, v) = Node (1, key, v, Leaf, Leaf)
    | insert (Node (_, k, old, l, r), key, v) =
        case String.compare (key, k) of
          LESS => rebalance (k, old, insert (l, key, v), r)
        | GREATER => rebalance (k, old, l, insert (r, key, v))
        | EQUAL => node (k, v, l, r)

  fun removeMin (Node (_, k, v, Leaf, r)) = (k, v, r)
    | removeMin (Node (_, k, v, l, r)) =
        let val (mk, mv, l') = removeMin l
        in (mk, mv, rebalance (k, v, l', r)) end
    | removeMin Leaf = raise Fail "PlOp.removeMin: impossible"

  fun delete (Leaf, _) = Leaf
    | delete (Node (_, k, v, l, r), key) =
        case String.compare (key, k) of
          LESS => rebalance (k, v, delete (l, key), r)
        | GREATER => rebalance (k, v, l, delete (r, key))
        | EQUAL =>
            (case (l, r) of
               (Leaf, _) => r
             | (_, Leaf) => l
             | _ =>
                 let val (mk, mv, r') = removeMin r
                 in rebalance (mk, mv, l, r') end)

  fun updateSlot (tbl, name, newSlot) =
    if isEmptySlot newSlot then delete (tbl, name)
    else insert (tbl, name, newSlot)

  fun defineCore (checkProtected, tbl, prio, fix, name) =
    let
      val () =
        if prio < 0 orelse prio > 1200 then
          raise OpError {kind = "domain_error",
                         message = "operator priority must be in 0..1200, got " ^ Int.toString prio}
        else ()
      val () =
        if not checkProtected then ()
        else if name = "," then
          raise OpError {kind = "permission_error",
                         message = "cannot modify operator ','"}
        else if name = "[]" orelse name = "{}" then
          raise OpError {kind = "permission_error",
                         message = "cannot create operator '" ^ name ^ "'"}
        else if name = "|" andalso (classOf fix <> Infix orelse prio < 1001) then
          raise OpError {kind = "permission_error",
                         message = "operator '|' must be infix with priority >= 1001"}
        else ()
      val cur = case find (tbl, name) of SOME s => s | NONE => emptySlot
      val cls = classOf fix
      val nextSlot =
        if prio = 0 then
          case cls of
            Prefix => {prefix = NONE, nonPrefix = #nonPrefix cur}
          | Infix =>
              (case #nonPrefix cur of
                 SOME (_, oldFix) =>
                   if classOf oldFix = Infix then {prefix = #prefix cur, nonPrefix = NONE}
                   else cur
               | NONE => cur)
          | Postfix =>
              (case #nonPrefix cur of
                 SOME (_, oldFix) =>
                   if classOf oldFix = Postfix then {prefix = #prefix cur, nonPrefix = NONE}
                   else cur
               | NONE => cur)
        else
          case cls of
            Prefix => {prefix = SOME (prio, fix), nonPrefix = #nonPrefix cur}
          | Infix =>
              (case #nonPrefix cur of
                 SOME (_, oldFix) =>
                   if checkProtected andalso classOf oldFix = Postfix then
                     raise OpError {kind = "permission_error",
                                    message = "cannot define infix operator '" ^ name
                                              ^ "' while postfix operator exists"}
                   else
                     {prefix = #prefix cur, nonPrefix = SOME (prio, fix)}
               | NONE => {prefix = #prefix cur, nonPrefix = SOME (prio, fix)})
          | Postfix =>
              (case #nonPrefix cur of
                 SOME (_, oldFix) =>
                   if checkProtected andalso classOf oldFix = Infix then
                     raise OpError {kind = "permission_error",
                                    message = "cannot define postfix operator '" ^ name
                                              ^ "' while infix operator exists"}
                   else
                     {prefix = #prefix cur, nonPrefix = SOME (prio, fix)}
               | NONE => {prefix = #prefix cur, nonPrefix = SOME (prio, fix)})
    in
      updateSlot (tbl, name, nextSlot)
    end

  fun define (tbl, prio, fix, name) = defineCore (true, tbl, prio, fix, name)
  fun defineUnchecked (tbl, prio, fix, name) = defineCore (false, tbl, prio, fix, name)

  fun buildList specs =
    List.foldl (fn ((p, f, n), t) => defineUnchecked (t, p, f, n)) empty specs

  fun all tbl =
    let
      fun go (Leaf, acc) = acc
        | go (Node (_, name, {prefix, nonPrefix}, l, r), acc) =
            let
              val acc1 = go (r, acc)
              val acc2 =
                case nonPrefix of
                  SOME (p, f) => {priority = p, fixity = f, name = name} :: acc1
                | NONE => acc1
              val acc3 =
                case prefix of
                  SOME (p, f) => {priority = p, fixity = f, name = name} :: acc2
                | NONE => acc2
            in
              go (l, acc3)
            end
    in
      go (tbl, [])
    end

  fun merge (base, extra) =
    List.foldl
      (fn ({priority, fixity, name}, acc) => defineUnchecked (acc, priority, fixity, name))
      base
      (all extra)

  fun lookupPrefix (tbl, name) =
    case find (tbl, name) of
      SOME {prefix, ...} => prefix
    | NONE => NONE

  fun lookupInfixOrPostfix (tbl, name) =
    case find (tbl, name) of
      SOME {nonPrefix, ...} => nonPrefix
    | NONE => NONE

  fun lookupInfix (tbl, name) =
    case lookupInfixOrPostfix (tbl, name) of
      SOME (p, f) => if classOf f = Infix then SOME (p, f) else NONE
    | NONE => NONE

  fun lookupPostfix (tbl, name) =
    case lookupInfixOrPostfix (tbl, name) of
      SOME (p, f) => if classOf f = Postfix then SOME (p, f) else NONE
    | NONE => NONE

  fun isOperator (tbl, name) =
    Option.isSome (find (tbl, name))

  fun matching (tbl, prioOpt, fixOpt, nameOpt) =
    let
      fun ok ({priority, fixity, name} : entry) =
        (case prioOpt of NONE => true | SOME p => p = priority)
        andalso (case fixOpt of NONE => true | SOME f => f = fixity)
        andalso (case nameOpt of NONE => true | SOME n => n = name)
    in
      List.filter ok (all tbl)
    end

  (* ISO/IEC 13211-1:1995 + TC1 (2007) + TC2 (2012) + TC3 (2017) predefined operators. *)
  val isoCore : table =
    buildList
      [(1200, XFX, ":-"),
       (1200, XFX, "-->"),
       (1200, FX,  ":-"),
       (1200, FX,  "?-"),
       (1105, XFY, "|"),
       (1100, XFY, ";"),
       (1050, XFY, "->"),
       (1000, XFY, ","),
       (900,  FY,  "\\+"),
       (700,  XFX, "="),
       (700,  XFX, "\\="),
       (700,  XFX, "=="),
       (700,  XFX, "\\=="),
       (700,  XFX, "@<"),
       (700,  XFX, "@=<"),
       (700,  XFX, "@>"),
       (700,  XFX, "@>="),
       (700,  XFX, "=.."),
       (700,  XFX, "is"),
       (700,  XFX, "=:="),
       (700,  XFX, "=\\="),
       (700,  XFX, "<"),
       (700,  XFX, "=<"),
       (700,  XFX, ">"),
       (700,  XFX, ">="),
       (500,  YFX, "+"),
       (500,  YFX, "-"),
       (500,  YFX, "/\\"),
       (500,  YFX, "\\/"),
       (400,  YFX, "*"),
       (400,  YFX, "/"),
       (400,  YFX, "//"),
       (400,  YFX, "rem"),
       (400,  YFX, "mod"),
       (400,  YFX, "<<"),
       (400,  YFX, ">>"),
       (400,  YFX, "div"),
       (200,  XFX, "**"),
       (200,  XFY, "^"),
       (200,  FY,  "+"),
       (200,  FY,  "-"),
       (200,  FY,  "\\")]

  (* ISO/IEC 13211-1 + ISO/IEC 13211-2 Modules `:` operator. *)
  val iso : table = defineUnchecked (isoCore, 600, XFY, ":")

  val swiExt : table =
    buildList
      [(1150, FX,  "dynamic"),
       (1150, FX,  "multifile"),
       (1150, FX,  "discontiguous"),
       (1150, FX,  "initialization"),
       (1150, FX,  "meta_predicate"),
       (1150, FX,  "module_transparent"),
       (1150, FX,  "public"),
       (1150, FX,  "volatile"),
       (1150, FX,  "table"),
       (1050, XFY, "*->"),
       (700,  XFX, "=@="),
       (700,  XFX, "\\=@="),
       (700,  XFX, "as"),
       (400,  YFX, "xor")]

  val clpfdExt : table =
    buildList
      [(760, YFX, "#<==>"),
       (750, XFY, "#==>"),
       (750, YFX, "#<=="),
       (740, YFX, "#\\/"),
       (730, YFX, "#\\"),
       (720, YFX, "#/\\"),
       (710, FY,  "#\\"),
       (700, XFX, "#="),
       (700, XFX, "#\\="),
       (700, XFX, "#<"),
       (700, XFX, "#=<"),
       (700, XFX, "#>"),
       (700, XFX, "#>="),
       (700, XFX, "in"),
       (700, XFX, "ins"),
       (700, XFX, "in_set"),
       (450, XFX, "..")]

  val rationalExt : table =
    buildList [(400, YFX, "rdiv")]

  val dictExt : table =
    buildList
      [(700, XFX, ":<"),
       (700, XFX, ">:<")]

  val chrExt : table =
    buildList
      [(1200, XFX, "@"),
       (1190, XFX, "pragma"),
       (1180, XFX, "<=>"),
       (1180, XFX, "==>"),
       (1150, FX,  "chr_constraint"),
       (1150, FX,  "chr_type"),
       (1150, FX,  "chr_option"),
       (1100, XFX, "\\")]
end
