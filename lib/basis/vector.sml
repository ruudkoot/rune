(* Vector: immutable arrays with structural equality.

   Implements: VECTOR *)
structure Vector =
struct
  type 'a vector = 'a vector
  (* the heap's longest vector, as Array.maxLen (array.sml) *)
  val maxLen = (_prim "rt_max_length" : int -> int) 8

  val fromList = vector
  val length = _prim "vector_length" : 'a vector -> int
  val sub = _prim "vector_sub" : 'a vector * int -> 'a

  (* copies in C, for the library (seal_vector.sml leaves them out):
     append (a, b) is concat [a, b]; extract (v, i, n) the n elements from i,
     raising Subscript where VectorSlice.slice would *)
  val append = _prim "vector_concat" : 'a vector * 'a vector -> 'a vector
  val extract = _prim "vector_extract" : 'a vector * int * int -> 'a vector

  (* a vector is made as an array, filled in place and then made the vector
     where it lies (array_freeze): no list, and no copy *)
  val newArray = _prim "array_new" : int * 'a -> 'a array
  val setArray = _prim "array_update" : 'a array * int * 'a -> unit
  val frozen = _prim "array_freeze" : 'a array -> 'a vector

  (* "If n < 0 or maxLen < n, then the Size exception is raised": before f
     is applied; then f of 0 to n - 1 in turn *)
  fun tabulate (n, f) =
    if n < 0 orelse n > maxLen then raise Size
    else if n = 0 then fromList []
    else
      let
        val a = newArray (n, f 0)
        fun go i = if i < n then (setArray (a, i, f i); go (i + 1)) else ()
      in go 1; frozen a end

  fun foldli f init v =
    let val n = length v
        fun go (i, acc) = if i < n then go (i + 1, f (i, sub (v, i), acc)) else acc
    in go (0, init) end

  fun foldri f init v =
    let fun go (i, acc) = if i >= 0 then go (i - 1, f (i, sub (v, i), acc)) else acc
    in go (length v - 1, init) end

  fun foldl f init v = foldli (fn (_, x, acc) => f (x, acc)) init v
  fun foldr f init v = foldri (fn (_, x, acc) => f (x, acc)) init v

  fun toList v = foldr (op ::) [] v
  fun appi f v = foldli (fn (i, x, ()) => f (i, x)) () v
  fun app f v = appi (fn (_, x) => f x) v
  fun mapi f v = tabulate (length v, fn i => f (i, sub (v, i)))
  fun map f v = mapi (fn (_, x) => f x) v
  val concat = _prim "vector_concat_list" : 'a vector list -> 'a vector
  fun update (v, i, x) =
    if i < 0 orelse i >= length v then raise Subscript
    else mapi (fn (j, y) => if i = j then x else y) v

  fun findi p v =
    let val n = length v
        fun go i = if i < n then (if p (i, sub (v, i)) then SOME (i, sub (v, i)) else go (i + 1)) else NONE
    in go 0 end

  fun find p v = Option.map #2 (findi (fn (_, x) => p x) v)
  fun exists p v = isSome (find p v)
  fun all p v = not (exists (not o p) v)
  fun collate cmp (a, b) = List.collate cmp (toList a, toList b)
end
