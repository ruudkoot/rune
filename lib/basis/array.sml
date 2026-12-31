(* Array: mutable arrays with identity equality.

   Implements: ARRAY *)
structure Array =
struct
  type 'a array = 'a array
  type 'a vector = 'a vector
  (* the heap's longest array, read at load as Int.precision is:
     8,796,093,022,207 on a 64-bit VM, 268,427,263 on a 32-bit one (runtime/gc/gc.h, LONGEST),
     and the host's own under tests/basis's xc1 (the lifting-limits
     roadmap's D5 B) *)
  val maxLen = (_prim "rt_max_length" : int -> int) 8

  val array = _prim "array_new" : int * 'a -> 'a array
  val fromList = _prim "array_from_list" : 'a list -> 'a array
  val length = _prim "array_length" : 'a array -> int
  val sub = _prim "array_sub" : 'a array * int -> 'a
  val update = _prim "array_update" : 'a array * int * 'a -> unit

  (* "If n < 0 or maxLen < n, then the Size exception is raised": before f
     is applied; then f of 0 to n - 1 in turn, into the array in place: no
     list (performance M8) *)
  fun tabulate (n, f) =
    if n < 0 orelse n > maxLen then raise Size
    else if n = 0 then fromList []
    else
      let
        val a = array (n, f 0)
        fun go i = if i < n then (update (a, i, f i); go (i + 1)) else ()
      in go 1; a end

  fun appi f a =
    let val n = length a
        fun go i = if i < n then (f (i, sub (a, i)); go (i + 1)) else ()
    in go 0 end

  fun app f a = appi (fn (_, x) => f x) a

  fun modifyi f a =
    let val n = length a
        fun go i = if i < n then (update (a, i, f (i, sub (a, i))); go (i + 1)) else ()
    in go 0 end

  fun modify f a = modifyi (fn (_, x) => f x) a

  fun foldli f init a =
    let val n = length a
        fun go (i, acc) = if i < n then go (i + 1, f (i, sub (a, i), acc)) else acc
    in go (0, init) end

  fun foldri f init a =
    let fun go (i, acc) = if i >= 0 then go (i - 1, f (i, sub (a, i), acc)) else acc
    in go (length a - 1, init) end

  fun foldl f init a = foldli (fn (_, x, acc) => f (x, acc)) init a
  fun foldr f init a = foldri (fn (_, x, acc) => f (x, acc)) init a

  fun toList a = foldr (op ::) [] a
  fun vector a = (_prim "array_to_vector" : 'a array -> 'a vector) a

  fun findi p a =
    let val n = length a
        fun go i =
          if i >= n then NONE
          else let val x = sub (a, i) in if p (i, x) then SOME (i, x) else go (i + 1) end   (* (p may change it) *)
    in go 0 end

  fun find p a = Option.map #2 (findi (fn (_, x) => p x) a)
  fun exists p a = isSome (find p a)
  fun all p a = not (exists (not o p) a)

  (* "If di < 0 or if |dst| < di+|src|, then the Subscript exception is
     raised", before anything is copied, and without an overflowing sum. When
     src and dst are one array the ranges are equal, so the order is free. *)
  fun copy {src, dst, di} =
    if di < 0 orelse di > length dst - length src then raise Subscript
    else appi (fn (i, x) => update (dst, di + i, x)) src

  fun copyVec {src, dst, di} =
    if di < 0 orelse di > length dst - Vector.length src then raise Subscript
    else Vector.appi (fn (i, x) => update (dst, di + i, x)) src

  fun collate cmp (a, b) = List.collate cmp (toList a, toList b)
end
