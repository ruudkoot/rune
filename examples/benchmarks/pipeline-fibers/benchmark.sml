(* The pipeline of shared/concurrent-pipeline.sml, a fiber for each stage and
   mailboxes between them. The source is a fiber too, which lets the stages run
   after every 64 records. *)
structure Benchmark =
struct
  structure Mailbox = Fibers.Mailbox

  val name = "pipeline-fibers"
  fun run args =
    let
      val (stages, grain, size) = Concurrent.arguments name args
      type link = Pipeline.record option Mailbox.mailbox   (* NONE after the last *)
      fun source (out : link) n =
        if n = size then Mailbox.send (out, NONE)
        else (Mailbox.send (out, SOME (Pipeline.record n)); if n mod 64 = 63 then Fiber.yield () else (); source out (n + 1))
      fun stage (i, inp : link, out : link) =
        case Mailbox.receive inp of
          NONE => Mailbox.send (out, NONE)
        | SOME record => (Mailbox.send (out, SOME (Pipeline.stage (i, grain, record))); stage (i, inp, out))
      fun chain (i, inp) =
        if i > stages then inp
        else let val out = Mailbox.new () in ignore (Fiber.spawn (fn () => stage (i, inp, out))); chain (i + 1, out) end
      val first = Mailbox.new ()
      val last = chain (1, first)
      fun sink (n, sum) =
        case Mailbox.receive last of
          NONE => (n, sum)
        | SOME record => sink (n + 1, Pipeline.sink (record, sum))
      val _ = Fiber.spawn (fn () => source first 0)
      val (records, sum) = sink (0, 0)
    in Pipeline.result (stages, records, sum) end
end
