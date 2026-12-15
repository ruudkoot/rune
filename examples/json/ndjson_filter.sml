(* Constant-memory NDJSON log stream reader and symmetric streaming writer
   using JsonStream. *)
structure NdjsonFilter =
struct
  val logStream =
    "{\"level\":\"info\",\"msg\":\"boot\",\"ms\":12}\n"
    ^ "{\"level\":\"error\",\"msg\":\"timeout\",\"ms\":5000}\n"
    ^ "{\"level\":\"warn\",\"msg\":\"retry\",\"ms\":250}\n"
    ^ "{\"level\":\"error\",\"msg\":\"reset\",\"ms\":180}\n"

  fun main () =
    let
      val reader = JsonStream.fromStringMode JsonStream.Ndjson JsonConfig.rfc8259 logStream
      val (records, errors) =
        JsonStream.fold
          (fn (JsonStream.ObjectStart, _, (r, e)) => (r + 1, e)
            | (JsonStream.StringVal "error", _, (r, e)) => (r, e + 1)
            | (_, _, acc) => acc)
          (0, 0) reader
      val out = ref []
      val w = JsonStream.writerToSink JsonConfig.compactEmit (fn s => out := s :: (!out))
      val () = List.app (fn ev => JsonStream.writeEvent (w, ev))
        [JsonStream.ObjectStart,
         JsonStream.ObjectKey "records", JsonStream.NumberVal (Int.toString records),
         JsonStream.ObjectKey "errors", JsonStream.NumberVal (Int.toString errors),
         JsonStream.ObjectEnd]
      val () = JsonStream.finishWriter w
    in
      print ("Summary: " ^ String.concat (List.rev (!out)) ^ "\n")
    end
end

val () = NdjsonFilter.main ()
