(* Example 1: Multi-dialect INI inspection, interpolation, Pretty layout,
   and JSON export over Python, Git, and Freedesktop configs (docs/plans/lib/ini.md, M12). *)
structure InspectAndConvert =
struct
  val pySrc =
    "[DEFAULT]\n"
    ^ "root = /opt/rune\n"
    ^ "[paths]\n"
    ^ "bin = ${root}/bin\n"
    ^ "[service]\n"
    ^ "exec = ${paths:bin}/rune-daemon\n"
    ^ "port = 8080\n"

  val gitSrc =
    "[core]\n"
    ^ "\tbare = false\n"
    ^ "\tpackedGitLimit = 256m\n"
    ^ "[remote \"origin\"]\n"
    ^ "\turl = https://example.com/rune.git\n"
    ^ "\tfetch = +refs/heads/*:refs/remotes/origin/*\n"
    ^ "\tfetch = +refs/tags/*:refs/tags/*\n"

  val desktopSrc =
    "# Rune Desktop Entry\n"
    ^ "[Desktop Entry]\n"
    ^ "Type=Application\n"
    ^ "Name=Rune\n"
    ^ "Name[nl]=Rune Ontwikkelomgeving\n"
    ^ "MimeType=text/x-sml;text/plain;\n"

  fun main () =
    let
      val pyCfg = IniConfig.withInterpolation IniConfig.ExtendedInterpolation IniConfig.python
      val pyDoc = Ini.parseWith pyCfg pySrc
      val gitDoc = Ini.parseWith IniConfig.git gitSrc
      val fdDoc = Ini.parseWith IniConfig.freedesktop desktopSrc

      val execPath = valOf (Ini.get (pyDoc, Ini.sec "service", "exec"))
      val limitBytes = valOf (Ini.getGitInt (gitDoc, Ini.sec "core", "packedgitlimit"))
      val nlName = valOf (Ini.getLocalized (fdDoc, Ini.sec "Desktop Entry", "Name", "nl_NL.UTF-8"))
      val mimes = valOf (Ini.getList #";" (fdDoc, Ini.sec "Desktop Entry", "MimeType"))

      val jsonOut = Json.encodeIndented 2 (Ini.toJson Ini.JsonArrayOnMulti gitDoc)
      val prettyOut = Ini.pretty 80 pyDoc
    in
      print ("exec=" ^ execPath ^ "\n");
      print ("git_limit=" ^ IntInf.toString limitBytes ^ "\n");
      print ("desktop_nl=" ^ nlName ^ " mimes=" ^ Int.toString (List.length mimes) ^ "\n");
      print ("pretty_len=" ^ Int.toString (String.size prettyOut)
             ^ " json_len=" ^ Int.toString (String.size jsonOut) ^ "\n")
    end
end

val () = InspectAndConvert.main ()
