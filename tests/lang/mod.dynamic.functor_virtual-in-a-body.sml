(* A virtual functor applied in the body of another functor, which the
   expansion copies for each of its applications (docs/ir.md, Functors
   compiled once): the application in a copy stays a call, so the datatype
   it makes lies in every copy as the virtual functor's function makes it
   and reads it, its element one field whatever it is there, a pair too.
   Applied to the body's parameter, and to a structure the body makes of it
   and of what a virtual structure gives *)
signature ELEM = sig type t val x : t val show : t -> string end
signature BOX =
sig
  type elem
  datatype box = One of elem | Empty
  val make : elem -> box
  val get : box -> string
end
signature TREE = sig datatype 'a tree = Leaf | Node of 'a * 'a tree val leaf : 'a -> 'a tree end

_export functor Box (E : ELEM) : BOX where type elem = E.t =
struct
  type elem = E.t
  datatype box = One of elem | Empty
  val make = One
  fun get (One x) = E.show x
    | get Empty = "empty"
end
_export structure Tree : TREE = struct datatype 'a tree = Leaf | Node of 'a * 'a tree fun leaf x = Node (x, Leaf) end
functor Box = _virtual (E : ELEM) : BOX where type elem = E.t
structure Tree = _virtual : TREE

functor Uses (E : ELEM) =
struct
  structure B = Box (E)
  (* made there and read here; made here and read there *)
  val there = case B.make E.x of B.One x => E.show x | B.Empty => "none"
  val here = B.get (B.One E.x)
  val all = [B.make E.x, B.Empty, B.One E.x]
  structure Trees = Box (struct
    type t = E.t Tree.tree
    val x = Tree.Node (E.x, Tree.leaf E.x)
    fun show Tree.Leaf = "." | show (Tree.Node (x, t)) = E.show x ^ show t
  end)
  val trees = Trees.get (Trees.One (Tree.leaf E.x)) ^ " "
              ^ (case Trees.make (Tree.leaf E.x) of Trees.One (Tree.Node (x, Tree.Leaf)) => E.show x | _ => "another")
end

structure Int = Uses (struct type t = int val x = 5 val show = Int.toString end)
structure Pair = Uses (struct type t = string * string val x = ("a", "b") fun show (a, b) = a ^ b end)
val () = print (Int.there ^ " " ^ Int.here ^ " " ^ Pair.there ^ " " ^ Pair.here ^ "\n")
val () = List.app (fn Int.B.One n => print (if n = 5 then "five\n" else "another\n") | Int.B.Empty => print "none\n") Int.all
val () = List.app (fn Pair.B.One (a, b) => print (b ^ a ^ "\n") | Pair.B.Empty => print "none\n") Pair.all
val () = print (Int.trees ^ " " ^ Pair.trees ^ "\n")
