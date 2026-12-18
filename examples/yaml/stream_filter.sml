(* Example 3: Constant-memory streaming filter over multi-document YAML streams
   using YamlStream pull reader and streaming writer (docs/plans/lib/yaml.md, M12). *)
structure YamlStreamFilter =
struct
  val inputStream =
    "---\nkind: alert\nseverity: info\nmessage: \"startup complete\"\n"
    ^ "---\nkind: alert\nseverity: error\nmessage: \"disk usage above 90%\"\n"
    ^ "---\nkind: metric\nseverity: info\nvalue: 42\n"
    ^ "---\nkind: alert\nseverity: error\nmessage: \"connection pool exhausted\"\n"

  (* Stream documents one at a time, buffering only the single active document *)
  fun filterBySeverity (targetSeverity : string, input : string) : string =
    let
      val r = YamlStream.fromString YamlConfig.default input
      val outCb = CharBuf.new 128
      val w = YamlStream.writerToSink YamlConfig.defaultEmit (fn chunk => CharBuf.pushString (outCb, chunk))
      val () = YamlStream.writeEvent (w, YamlStream.StreamStart {encoding = Encoding.Utf8})

      fun processDoc (docEvs : YamlStream.event list) =
        let
          (* Check whether this document has severity: targetSeverity *)
          fun hasTarget [] = false
            | hasTarget (YamlStream.Scalar {value = "severity", ...}
                         :: YamlStream.Scalar {value = v, ...} :: _) = v = targetSeverity
            | hasTarget (_ :: rest) = hasTarget rest
        in
          if hasTarget docEvs then
            List.app (fn ev => YamlStream.writeEvent (w, ev)) docEvs
          else ()
        end

      fun loop (inDoc : bool, curRev : YamlStream.event list) =
        case YamlStream.next r of
          NONE => ()
        | SOME (YamlStream.StreamStart _, _) => loop (false, [])
        | SOME (YamlStream.StreamEnd, _) => ()
        | SOME (ev as YamlStream.DocumentStart _, _) => loop (true, [ev])
        | SOME (ev as YamlStream.DocumentEnd _, _) =>
            (processDoc (List.rev (ev :: curRev)); loop (false, []))
        | SOME (ev, _) =>
            if inDoc then loop (true, ev :: curRev) else loop (false, [])

      val () = loop (false, [])
      val () = YamlStream.writeEvent (w, YamlStream.StreamEnd)
      val () = YamlStream.finishWriter w
    in
      CharBuf.toString outCb
    end

  fun main () =
    let
      val filtered = filterBySeverity ("error", inputStream)
      val docs = Yaml.parseAll filtered
    in
      print ("Filtered error alerts (" ^ Int.toString (List.length docs) ^ "):\n" ^ filtered)
    end
end

val () = YamlStreamFilter.main ()
