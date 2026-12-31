(* A token that goes round a ring of FIBERS members until it has made SIZE
   hops: what does not depend on how the members are run. The token carries a
   list, of which each member keeps 2 * GRAIN elements and puts GRAIN fresh
   cells before them. *)
structure Ring =
struct
  type token = {hops : int, sum : int, trail : int list}   (* hops: those still to make *)
  fun start size : token = {hops = size, sum = 0, trail = []}
  (* the token as the member ME passes it on *)
  fun hop (me, grain, {hops, sum, trail} : token) : token =
    let
      fun extend (0, l) = l | extend (k, l) = extend (k - 1, (me + k) :: l)
      val trail = extend (grain, List.take (trail, Int.min (List.length trail, 2 * grain)))
    in {hops = hops - 1, sum = (sum + List.foldl op+ me trail) mod Concurrent.modulus, trail = trail} end
  fun result (fibers, size, {sum, trail, ...} : token) =
    "ring: " ^ Int.toString fibers ^ " fibers, " ^ Int.toString size ^ " hops, sum " ^ Int.toString sum ^ " trail "
    ^ Int.toString (List.length trail)
end
