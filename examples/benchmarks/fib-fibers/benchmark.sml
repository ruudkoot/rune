(* The program shared/task-fib.sml with a fiber for each task that is forked,
   up to FIBERS of them (shared/task-fibers.sml). *)
structure Benchmark =
struct
  val name = "fib-fibers"
  fun run args = Program.run (Concurrent.arguments name args)
end
