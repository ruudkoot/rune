(* Mutable dynamically resizing polymorphic arrays.

   The function that `app`, `appi`, `foldl`, `foldli`, `foldr` or `peek` calls
   may change the array: the walk gives it every element as it is when it is
   reached, leaves out those removed before, and does not reach an element
   whose index is not below the length at the start.

   Area: Data structures, binary, and I/O *)
signature DYN_ARRAY =
sig
  (* A growable mutable array of `'a` elements. *)
  type 'a t

  (* `new (initialCap, dummy)` allocates an empty growable array with initial capacity `initialCap`.

     Example: `let val a = DynArray.new (4, 0) in DynArray.push (a, 10); DynArray.sub (a, 0) = 10 end` *)
  val new : int * 'a -> 'a t

  (* `fromList xs` constructs a growable array initialized with the elements of `xs`. *)
  val fromList : 'a list -> 'a t

  (* `fromVector v` constructs a growable array initialized with the elements of `v`. *)
  val fromVector : 'a vector -> 'a t

  (* `length a` returns the current number of elements in `a`. *)
  val length : 'a t -> int

  (* `isEmpty a` is `true` iff `length a = 0`. *)
  val isEmpty : 'a t -> bool

  (* `sub (a, i)` returns element `i` of `a`.

     Raises: `Subscript` if `i < 0` or `i >= length a`. *)
  val sub : 'a t * int -> 'a

  (* `update (a, i, x)` sets element `i` of `a` to `x`.

     Raises: `Subscript` if `i < 0` or `i >= length a`. *)
  val update : 'a t * int * 'a -> unit

  (* `push (a, x)` appends `x` to the end of `a`, growing capacity geometrically if needed. *)
  val push : 'a t * 'a -> unit

  (* `pop a` removes and returns the last element of `a`, or `NONE` if empty. *)
  val pop : 'a t -> 'a option

  (* `ensure (a, minCap)` ensures backing capacity is at least `minCap`. *)
  val ensure : 'a t * int -> unit

  (* `truncate (a, n)` shrinks `length a` to `n` (clamped to `[0, length a]`). *)
  val truncate : 'a t * int -> unit

  (* `clear a` resets `length a` to `0` while retaining backing capacity. *)
  val clear : 'a t -> unit

  (* `toVector a` copies the active elements `0 .. length a - 1` into an immutable vector. *)
  val toVector : 'a t -> 'a vector

  (* `toList a` returns the active elements of `a` as a list in index order. *)
  val toList : 'a t -> 'a list

  (* `app f a` applies `f` to every active element in index order. *)
  val app : ('a -> unit) -> 'a t -> unit

  (* `appi f a` applies `f (i, x)` to every active `(index, element)` pair in ascending order. *)
  val appi : (int * 'a -> unit) -> 'a t -> unit

  (* `foldl f init a` folds `f` left-to-right over active elements of `a`. *)
  val foldl : ('a * 'b -> 'b) -> 'b -> 'a t -> 'b

  (* `foldli f init a` folds `f` left-to-right over active `(index, element)` pairs of `a`. *)
  val foldli : (int * 'a * 'b -> 'b) -> 'b -> 'a t -> 'b

  (* `foldr f init a` folds `f` right-to-left over active elements of `a`. *)
  val foldr : ('a * 'b -> 'b) -> 'b -> 'a t -> 'b

  (* `peek p a` returns the first active element of `a` satisfying `p`, or `NONE`. *)
  val peek : ('a -> bool) -> 'a t -> 'a option
end
