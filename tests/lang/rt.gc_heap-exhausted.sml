(* The heap's limit (--heap-limit, its .vmargs: 1 MiB) passed by small
   objects -- a list's cells, which no primitive asks for -- ends the run
   with "heap limit exceeded" and status 2: only a request a primitive
   makes, which it can refuse before acting, raises Size (rt.size). The
   list is 300,000 cells, about 7 MB, so that the run stops of itself
   where it is run without the limit. *)
fun grow (n, acc) = if n = 300000 then acc else grow (n + 1, n :: acc)
val () = print (Int.toString (length (grow (0, []))) ^ "\n")
