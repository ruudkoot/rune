(* The program shared/task-msort-list.sml with nothing forked: its tasks are done
   where they are forked (shared/task-sequential.sml). *)
structure Benchmark =
struct
  val name = "msort-list-sequential"
  fun run args = Program.run (Concurrent.arguments name args)
end
