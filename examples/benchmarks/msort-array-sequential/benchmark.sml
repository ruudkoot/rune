(* The program shared/task-msort-array.sml with nothing forked: its tasks are done
   where they are forked (shared/task-sequential.sml). *)
structure Benchmark =
struct
  val name = "msort-array-sequential"
  fun run args = Program.run (Concurrent.arguments name args)
end
