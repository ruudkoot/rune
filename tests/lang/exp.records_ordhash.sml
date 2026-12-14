(* _ordHash compiler-synthesized dictionaries & order type *)
structure Id :> sig
  type t
  val mk : int -> t
  val cmp : t * t -> order
  val hash : t -> word
end = struct
  datatype t = Id of int
  fun mk n = Id n
  fun cmp (Id a, Id b) = Int.compare (a, b)
  fun hash (Id a) = Word.fromInt a
end

order type Id.t = Id.cmp and Id.hash

datatype 'a tree = Leaf | Node of 'a tree * 'a * 'a tree

structure OpaqueDt :>
sig
  datatype t = A | B
  val eq : t * t -> bool
end =
struct
  datatype t = A | B
  fun eq (x, y) = #compare _ordHash (x, y) = EQUAL
end

datatype wrap = W of OpaqueDt.t

fun dictOps x y =
  let val d = _ordHash
  in (#compare d (x, y), #hash d x = #hash d y, #show d x) end

val () =
  let
    val rd : {compare : real * real -> order, hash : real -> word, show : real -> string} = _ordHash
    val nan = 0.0 / 0.0
    val (_, sameZ, _) = dictOps ~0.0 0.0
    val (nanOrd1, _, _) = dictOps 1.0 nan
    val (nanOrd2, _, _) = dictOps nan nan
    val (tOrd, _, tShow) = dictOps (Node (Leaf, [1, 2], Leaf)) (Node (Leaf, [1, 3], Leaf))
    val (idOrd, _, _) = dictOps (Id.mk 1) (Id.mk 2)
    val (recOrd, _, recShow) = dictOps {a = 1, b = SOME "hi"} {a = 1, b = SOME "hi"}
    val (odOrd, _, _) = dictOps OpaqueDt.A OpaqueDt.B
    val (wOrd, _, _) = dictOps (W OpaqueDt.A) (W OpaqueDt.A)
    fun ordStr LESS = "<" | ordStr EQUAL = "=" | ordStr GREATER = ">"
  in
    print (Bool.toString sameZ ^ " " ^ ordStr nanOrd1 ^ " " ^ ordStr nanOrd2 ^ " "
           ^ ordStr tOrd ^ " " ^ ordStr idOrd ^ " " ^ ordStr recOrd ^ " "
           ^ ordStr odOrd ^ " " ^ ordStr wOrd ^ " " ^ Bool.toString (OpaqueDt.eq (OpaqueDt.A, OpaqueDt.A)) ^ " "
           ^ Bool.toString (#compare rd (~0.0, 0.0) = EQUAL) ^ "\n");
    print (tShow ^ " | " ^ recShow ^ "\n")
  end
