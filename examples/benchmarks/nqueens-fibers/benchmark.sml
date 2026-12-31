(* The program shared/task-nqueens.sml with a fiber for each task that is forked,
   up to FIBERS of them (shared/task-fibers.sml). *)
structure Benchmark =
struct
  val name = "nqueens-fibers"
  fun run args = Program.run (Concurrent.arguments name args)
end
