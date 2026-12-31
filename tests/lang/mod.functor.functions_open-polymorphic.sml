(* A polymorphic value made with a parameter's open constructor, as a part of
   another value, an argument and a result: at its type each way that the
   constructor's descriptor may go (--lint) *)
signature S =
sig
  type 'a t
  datatype 'a d = C of 'a t | N
  val empty : 'a t
end
functor F (X : S) =
struct
  val some = SOME (X.C X.empty)
  val ints : int X.d option = some
  val strings : string X.d option = some
  val pair = (X.C X.empty, [X.C X.empty, X.N])
  val left : int X.d = #1 pair
  val right : bool X.d list = #2 pair
  fun new () = X.C X.empty
  val given = let val f = fn (x, _) => x in f (X.C X.empty, 1) end : int X.d
end
structure Lists = struct type 'a t = 'a list datatype 'a d = C of 'a t | N val empty = [] end
structure Pairs = struct type 'a t = 'a list * int datatype 'a d = C of 'a t | N val empty = ([], 7) end
structure A = F (Lists)
structure B = F (Pairs)
fun lists (Lists.C l) = Int.toString (length l) | lists Lists.N = "N"
fun pairs (Pairs.C (l, n)) = Int.toString (length l + n) | pairs Pairs.N = "N"
fun line ss = print (String.concatWith " " ss ^ "\n")
val () = line (List.map lists [valOf A.ints, A.left, A.new (), A.given] @ List.map lists [valOf A.strings] @ List.map lists A.right)
val () = line (List.map pairs [valOf B.ints, B.left, B.new (), B.given] @ List.map pairs [valOf B.strings] @ List.map pairs B.right)
