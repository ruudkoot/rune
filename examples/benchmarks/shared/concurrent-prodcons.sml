(* Producers and consumers at one buffer of GRAIN items: what does not depend
   on how they are run. Half of FIBERS produce and the others consume; there
   are SIZE items in all, each a fresh record with a small list. *)
structure Prodcons =
struct
  type item = {from : int, serial : int, body : int list}
  fun producers fibers = Int.max (1, fibers div 2)
  fun consumers fibers = Int.max (1, fibers - producers fibers)
  fun item (p, i) : item = {from = p, serial = i, body = [p, i, p + i]}
  (* a consumer's items, in any order *)
  fun add ({from, serial, body} : item, sum) = (sum + from * 7 + serial + List.foldl op+ 0 body) mod Concurrent.modulus
  fun result (fibers, items, sum) =
    "prodcons: " ^ Int.toString (producers fibers) ^ " producers, " ^ Int.toString (consumers fibers) ^ " consumers, "
    ^ Int.toString items ^ " items, checksum " ^ Int.toString sum
end
