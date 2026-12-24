(* the first unit: functions whose Mid its basis keeps, for the units after
   it to copy and specialise (Expand.keepValues), and what they call *)
structure Seq =
struct
  exception Empty of string
  val made = ref 0
  fun note () = made := !made + 1                         (* called from a body kept, by name *)
  fun step x = (note (); x)                               (* small: it goes with those that call it *)
  (* a function of a function, its arguments one at a time *)
  fun fold f b l = case l of [] => b | x :: r => fold f (f (step x, b)) r
  (* in a tuple *)
  fun build (n, f) = let fun go i = if i >= n then [] else f i :: go (i + 1) in go 0 end
  (* given later than its first argument *)
  fun orElse default f = f () handle Empty _ => default
  (* one that raises, and one that raises in the function it is given *)
  fun first p l = case l of [] => raise Empty "first" | x :: r => if p x then x else first p r
  (* equality at a type variable, and through another's *)
  fun member (x, l) = case l of [] => false | y :: r => x = y orelse member (x, r)
  fun distinct l = fold (fn (x, acc) => if member (x, acc) then acc else x :: acc) [] l
  (* two that call each other *)
  fun evens f l = case l of [] => [] | x :: r => f x :: odds f r
  and odds f l = case l of [] => [] | _ :: r => evens f r
  (* a function that keeps a function *)
  datatype 'a box = Box of 'a -> 'a
  fun box f = Box f
  fun unbox (Box f) x = f x
  fun twice f = unbox (box (f o f))
end
(* a functor's functions, polymorphic and not *)
functor Ordered (type t val less : t * t -> bool) =
struct
  fun insert (x, l) = case l of [] => [x] | y :: r => if less (x, y) then x :: l else y :: insert (x, r)
  fun sort l = Seq.fold insert [] l
  fun by key l = Seq.fold (fn (x, acc) => (key x, x) :: acc) [] l
end
