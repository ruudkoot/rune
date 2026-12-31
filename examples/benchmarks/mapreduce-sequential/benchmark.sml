(* The program shared/task-mapreduce.sml with nothing forked: its tasks are done
   where they are forked (shared/task-sequential.sml). *)
structure Benchmark =
struct
  val name = "mapreduce-sequential"
  fun run args = Program.run (Concurrent.arguments name args)
end
