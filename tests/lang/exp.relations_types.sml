datatype color = Red | Green | Blue
datatype 'a tree = Leaf | Node of 'a tree * 'a * 'a tree

structure AbsTag :>
sig
  type t
  val mk : int -> t
  val cmp : t * t -> order
  val hash : t -> word
end =
struct
  datatype t = Tag of int
  fun mk n = Tag n
  fun cmp (Tag a, Tag b) = Int.compare (a, b)
  fun hash (Tag a) = RelRt.hashTag a
end

order type AbsTag.t = AbsTag.cmp and AbsTag.hash

signature S =
sig
  val r : {id : int, name : string} relation key (id)
end

structure Impl =
struct
  val r = relation [{id = 1, name = "Ada"}, {id = 2, name = "Bob"}] key (id) fd (name -> id)
end

structure Checked : S = Impl

functor F (X : S) =
struct
  val out = select X.r (id >= 1)
end

structure App = F (Checked)

signature TWO_FDS =
sig
  val r1 : {id : int, name : string} relation key (id)
  val r2 : {id : int, name : string} relation key (id) fd (name -> id)
  val f : {id : int, name : string} relation key (id) fd (name -> id) -> int
end

structure TwoFds : TWO_FDS =
struct
  val r1 = relation [{id = 1, name = "Ada"}] key (id)
  val r2 = relation [{id = 2, name = "Bob"}] key (id) fd (name -> id)
  fun f r = RelRt.size r
end

functor CheckTwoFds (X : TWO_FDS) =
struct
  val total = RelRt.size X.r1 + RelRt.size X.r2 + X.f X.r2
end

structure AppTwo = CheckTwoFds (TwoFds)

val fns = relation [{id = 1, f = (fn x => x + 10)}] key (id)
val fns2 = extend fns {res = f 5}

val trees = relation [
  {c = Red, t = Node (Leaf, 1, Leaf)},
  {c = Green, t = Leaf}
] key (c, t)

val absR = relation [{t = AbsTag.mk 1, v = "a"}, {t = AbsTag.mk 1, v = "a"}] key (t)
val nan = 0.0 / 0.0
val reals = relation [{x = ~0.0}, {x = 0.0}, {x = nan}, {x = nan}] key (x)

val () = (
  print ("app=" ^ Int.toString (RelRt.size App.out) ^ "\n");
  print ("fn=" ^ Int.toString (#res (hd (RelRt.toRows fns2))) ^ "\n");
  print ("trees=" ^ Int.toString (RelRt.size trees) ^ "\n");
  print ("abs=" ^ Int.toString (RelRt.size absR) ^ "\n");
  print ("reals=" ^ Int.toString (RelRt.size reals) ^ "\n");
  print ("two=" ^ Int.toString AppTwo.total ^ "\n")
)
