(* The heap's limit (--heap-limit, its .vmargs) passed by small objects --
   a list's cells, which no primitive asks for -- ends the run with "heap
   limit exceeded" and status 2: only a request a primitive makes, which it
   can refuse before acting, raises Size (rt.size). *)
fun grow (n, acc) = grow (n + 1, n :: acc)
val () = print (Int.toString (length (grow (0, []))) ^ "\n")
