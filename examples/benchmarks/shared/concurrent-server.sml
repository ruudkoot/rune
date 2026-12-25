(* Requests to a server that hands them out to FIBERS workers: what does not
   depend on how they are run. There are FIBERS div 4 + 1 clients and SIZE
   requests in all. A worker looks a request's key up in a search tree of
   strings that all share, does GRAIN steps of work and replies with a value
   and the path it took. *)
structure Server =
struct
  datatype tree = Empty | Tree of tree * int * string * tree
  type request = {id : int, key : int}
  type reply = {id : int, value : int, path : int list}

  val keys = 512
  fun clients fibers = fibers div 4 + 1
  fun table () =
    let
      fun build (lo, hi) =
        if lo >= hi then Empty
        else let val m = (lo + hi) div 2 in Tree (build (lo, m), m, "v" ^ Int.toString (m * m), build (m + 1, hi)) end
    in build (0, keys) end
  (* request i of client c *)
  fun request (c, i) : request = {id = i, key = (c * 131 + i * 17) mod keys}
  fun serve (table, grain, {id, key} : request) : reply =
    let
      fun lookup (Empty, path) = ("", path)
        | lookup (Tree (l, k, v, r), path) =
            if key < k then lookup (l, k :: path) else if key > k then lookup (r, k :: path) else (v, path)
      val (v, path) = lookup (table, [])
      fun work (0, x) = x | work (n, x) = work (n - 1, Concurrent.next x)
    in {id = id, value = Word32.toInt (Word32.mod (work (grain, Word32.fromInt (key + String.size v)), 0w1000)), path = path} end
  (* a client's replies, in any order *)
  fun add ({id, value, path} : reply, sum) = (sum + value + id + List.length path) mod Concurrent.modulus
  fun result (fibers, requests, sum) =
    "server: " ^ Int.toString fibers ^ " workers, " ^ Int.toString (clients fibers) ^ " clients, " ^ Int.toString requests
    ^ " requests, checksum " ^ Int.toString sum
end
