(* IpTrie: a PATRICIA trie of prefixes for each version.

   Implements: IP_TRIE *)
structure IpTrie :> IP_TRIE =
struct
  structure B = NetAddrBits

  (* A node is a prefix, the value it is mapped to if it is in the map,
     and the prefixes inside it whose next bit is 0 and 1. A node that is
     not in the map has two of them. *)
  datatype 'a tree =
      Empty
    | Node of {key : B.bits, len : int, value : 'a option, zero : 'a tree, one : 'a tree}

  type 'a t = {four : 'a tree, six : 'a tree, size : int}

  val empty : 'a t = {four = Empty, six = Empty, size = 0}

  fun size (m : 'a t) = #size m

  fun keyOf p =
    let val a = IpPrefix.network p
    in
      case IpAddr.toWord32 a of
        SOME w => (B.fromWord32 w, 32, IpPrefix.length p)
      | NONE => (IpAddr.toWords a, 128, IpPrefix.length p)
    end

  fun prefixOf (width, key, len) =
    valOf (IpPrefix.make (if width = 32 then IpAddr.fromWord32 (#4 key) else IpAddr.v6 key, len))

  (* a node as it must be: one not in the map has two branches *)
  fun node (_, _, NONE, Empty, t) = t
    | node (_, _, NONE, t, Empty) = t
    | node (key, len, value, zero, one) = Node {key = key, len = len, value = value, zero = zero, one = one}

  fun branch (width, key, len, t, u) =
    if B.bit (key, width, len) then (u, t) else (t, u)

  (* `t` with the prefix (key, len) given `f` of what it had; and whether
     it had something *)
  fun update width (t, key, len, f) =
    case t of
      Empty => (case f NONE of SOME v => (Node {key = key, len = len, value = SOME v, zero = Empty, one = Empty}, NONE)
                             | NONE => (Empty, NONE))
    | Node {key = k, len = l, value, zero, one} =>
        let val c = Int.min (B.common (key, k, width), Int.min (len, l))
        in
          if c = l andalso c = len then (node (k, l, f value, zero, one), value)
          else if c = l then
            (* inside the node, on the side of its next bit *)
            if B.bit (key, width, l) then
              let val (one', old) = update width (one, key, len, f) in (node (k, l, value, zero, one'), old) end
            else
              let val (zero', old) = update width (zero, key, len, f) in (node (k, l, value, zero', one), old) end
          else
            case f NONE of
              NONE => (t, NONE)
            | SOME v =>
                if c = len then
                  (* the node is inside the new prefix *)
                  let val (z, n) = branch (width, k, len, t, Empty)
                  in (Node {key = key, len = len, value = SOME v, zero = z, one = n}, NONE) end
                else
                  (* they part at the bit c *)
                  let
                    val leaf = Node {key = key, len = len, value = SOME v, zero = Empty, one = Empty}
                    val (z, n) = branch (width, key, c, leaf, t)
                  in (Node {key = B.andb (key, B.mask (width, c)), len = c, value = NONE, zero = z, one = n}, NONE) end
        end

  fun change ({four, six, size} : 'a t, p, f) =
    let
      val (key, width, len) = keyOf p
      val (t, old) = update width (if width = 32 then four else six, key, len, f)
      val size = size + (case (old, f old) of (NONE, SOME _) => 1 | (SOME _, NONE) => ~1 | _ => 0)
    in if width = 32 then {four = t, six = six, size = size} else {four = four, six = t, size = size} end

  fun insert (m, p, v) = change (m, p, fn _ => SOME v)

  fun remove (m, p) = change (m, p, fn _ => NONE)

  (* the nodes from the root on the path of (key, len) whose prefixes hold
     it, the deepest first *)
  fun path width (t, key, len) =
    let
      fun go (Empty, acc) = acc
        | go (Node {key = k, len = l, value, zero, one}, acc) =
            if l <= len andalso B.common (key, k, width) >= l then
              let val acc = (k, l, value) :: acc
              in if l = len then acc else go (if B.bit (key, width, l) then one else zero, acc) end
            else acc
    in go (t, []) end

  fun treeOf ({four, six, ...} : 'a t, width) = if width = 32 then four else six

  fun find (m, p) =
    let val (key, width, len) = keyOf p
    in
      case path width (treeOf (m, width), key, len) of
        (_, l, value) :: _ => if l = len then value else NONE
      | [] => NONE
    end

  fun addrKey a =
    case IpAddr.toWord32 a of
      SOME w => (B.fromWord32 w, 32)
    | NONE => (IpAddr.toWords a, 128)

  fun matches (m, a) =
    let val (key, width) = addrKey a
    in
      List.mapPartial (fn (k, l, value) => Option.map (fn v => (prefixOf (width, k, l), v)) value)
                      (path width (treeOf (m, width), key, width))
    end

  fun longestMatch (m, a) =
    let
      val (key, width) = addrKey a
      fun go (Empty, best) = best
        | go (Node {key = k, len = l, value, zero, one}, best) =
            if B.common (key, k, width) >= l then
              let val best = case value of SOME v => SOME (k, l, v) | NONE => best
              in if l = width then best else go (if B.bit (key, width, l) then one else zero, best) end
            else best
    in
      case go (treeOf (m, width), NONE) of
        SOME (k, l, v) => SOME (prefixOf (width, k, l), v)
      | NONE => NONE
    end

  fun foldl f init ({four, six, ...} : 'a t) =
    let
      fun go _ (Empty, acc) = acc
        | go width (Node {key, len, value, zero, one}, acc) =
            let val acc = case value of SOME v => f (prefixOf (width, key, len), v, acc) | NONE => acc
            in go width (one, go width (zero, acc)) end
    in go 128 (six, go 32 (four, init)) end
end
