(* The table of shared/concurrent-hashtable.sml, its workers taking turns of
   GRAIN operations in one loop, so that nobody is between them and a bucket. *)
structure Benchmark =
struct
  val name = "hashtable-sequential"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val fibers = Int.max (1, fibers)
      val table = Hashtable.table ()
      val added = ref 0
      val found = ref 0
      fun step (w, i) =
        case Hashtable.operation (fibers, w, i) of
          Hashtable.Add (k, v) =>
            let val b = Hashtable.bucket (table, k)
            in
              case Hashtable.find (!b, k) of
                SOME _ => ()
              | NONE => (b := (k, v) :: !b; added := !added + 1)
            end
        | Hashtable.Find k =>
            (case Hashtable.find (!(Hashtable.bucket (table, k)), k) of
               SOME v => found := (!found + v) mod Concurrent.modulus
             | NONE => ())
    in
      Concurrent.turns (fibers, size div fibers, grain, step);
      Hashtable.result (fibers, !added, Hashtable.entries table)
    end
end
