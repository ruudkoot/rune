(* the abbreviation after withtype is seen outside the abstype, in a
   structure's body and in a let too *)
structure M =
struct
  abstype t = C of int
  withtype u = t * int
  with
    val mk : int -> u = fn n => (C n, n)
    fun get (C n) = n
  end
  val x : u = mk 1
end
val () =
  let
    abstype t = C of string withtype u = t list with val mk : string -> u = fn s => [C s] fun get (C s) = s end
    val x : u = mk "two" @ mk "three"
  in print (Int.toString (M.get (#1 M.x)) ^ " " ^ String.concatWith " " (List.map get x) ^ "\n") end
