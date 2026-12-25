(* The pipeline of shared/concurrent-pipeline.sml, a record through all stages
   before the next. *)
structure Benchmark =
struct
  val name = "pipeline-sequential"
  fun run args =
    let
      val (stages, grain, size) = Concurrent.arguments name args
      fun through (i, record) = if i > stages then record else through (i + 1, Pipeline.stage (i, grain, record))
      fun go (n, sum) = if n = size then sum else go (n + 1, Pipeline.sink (through (1, Pipeline.record n), sum))
    in Pipeline.result (stages, size, go (0, 0)) end
end
