(* Example 3: Constant-memory streaming section filter & dialect converter over
   IniStream pull reader and symmetric writer (docs/plans/lib/ini.md, M12). *)
structure StreamFilter =
struct
  val sampleInput =
    "# Large multi-service inventory\n"
    ^ "[service_api]\n"
    ^ "host = 10.0.0.1\n"
    ^ "tier = prod\n"
    ^ "\n"
    ^ "[service_dev]\n"
    ^ "host = 127.0.0.1\n"
    ^ "tier = dev\n"
    ^ "\n"
    ^ "[service_web]\n"
    ^ "host = 10.0.0.2\n"
    ^ "tier = prod\n"

  fun main () =
    let
      val outRev = ref ([] : string list)
      val writer = IniStream.writerToSink (IniConfig.emitFor IniConfig.Windows) (fn s => outRev := s :: !outRev)
      val reader = IniStream.fromString IniConfig.default sampleInput
      val keepCur = ref false
      val keptEntries = ref 0
      val () =
        IniStream.app (fn (ev, _) =>
          case ev of
            IniStream.StartDocument _ => IniStream.writeEvent (writer, ev)
          | IniStream.EndDocument => IniStream.writeEvent (writer, ev)
          | IniStream.SectionHeader {name, ...} =>
              if String.isPrefix "service_" name andalso name <> "service_dev" then
                (keepCur := true; IniStream.writeEvent (writer, ev))
              else keepCur := false
          | IniStream.Entry _ =>
              if !keepCur then (keptEntries := !keptEntries + 1; IniStream.writeEvent (writer, ev))
              else ()
          | _ => ()) reader
      val () = IniStream.finishWriter writer
      val result = String.concat (List.rev (!outRev))
    in
      print ("kept_entries=" ^ Int.toString (!keptEntries) ^ " bytes=" ^ Int.toString (String.size result) ^ "\n");
      print result
    end
end

val () = StreamFilter.main ()
