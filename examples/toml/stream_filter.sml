(* Example: Constant-memory streaming filter over a Cargo.lock-style [[package]]
   TOML stream using TomlStream pull reader and streaming writer
   (docs/plans/lib/toml.md, M12). *)
structure TomlStreamFilterExample =
struct
  val lockStream =
    "version = 4\n\n"
    ^ "[[package]]\nname = \"alpha\"\nversion = \"1.0.0\"\nselected = true\n\n"
    ^ "[[package]]\nname = \"beta\"\nversion = \"2.3.1\"\nselected = false\n\n"
    ^ "[[package]]\nname = \"gamma\"\nversion = \"0.9.4\"\nselected = true\n"

  fun main () =
    let
      val r = TomlStream.fromString TomlConfig.default lockStream
      val curName = ref ""
      val curVer = ref ""
      val curKey = ref ""
      val selectedRev = ref ([] : (string * string) list)

      fun onEvent (ev, _) =
        case ev of
          TomlStream.ArrayTableHeader _ => (curName := ""; curVer := ""; curKey := "")
        | TomlStream.Key [{name, ...}] => curKey := name
        | TomlStream.StringVal {value, ...} =>
            if !curKey = "name" then curName := value
            else if !curKey = "version" then curVer := value
            else ()
        | TomlStream.BoolVal true =>
            if !curKey = "selected" then
              selectedRev := (!curName, !curVer) :: !selectedRev
            else ()
        | _ => ()

      val () = TomlStream.app onEvent r
      val outBuf = ref ([] : string list)
      val w = TomlStream.writerToSink TomlConfig.defaultEmit (fn s => outBuf := s :: !outBuf)
      val () = TomlStream.writeEvent (w, TomlStream.DocumentStart)
      val () =
        List.app (fn (nm, ver) =>
          (TomlStream.writeEvent (w, TomlStream.ArrayTableHeader [{name = "selected", style = TomlStream.BareKey}]);
           TomlStream.writeEvent (w, TomlStream.Key [{name = "name", style = TomlStream.BareKey}]);
           TomlStream.writeEvent (w, TomlStream.StringVal {value = nm, style = TomlStream.Basic});
           TomlStream.writeEvent (w, TomlStream.Key [{name = "version", style = TomlStream.BareKey}]);
           TomlStream.writeEvent (w, TomlStream.StringVal {value = ver, style = TomlStream.Basic})))
          (List.rev (!selectedRev))
      val () = TomlStream.writeEvent (w, TomlStream.DocumentEnd)
      val () = TomlStream.finishWriter w
    in
      print "=== Filtered TOML Stream ===\n";
      print (String.concat (List.rev (!outBuf)))
    end
end

val () = TomlStreamFilterExample.main ()
