(* Example 2: Lossless minimal-diff updating of commented .gitconfig, php.ini
   (including uncommentKey/commentOutKey), and .desktop files via IniDoc,
   IniPath, and IniCursor (docs/plans/lib/ini.md, M12). *)
structure GitconfigAndDesktopUpdater =
struct
  val gitSrc =
    "# Repository configuration\n"
    ^ "[user]\n"
    ^ "\tname = Ruud Koot\n"
    ^ "\temail = old@example.com  # primary\n"
    ^ "\n"
    ^ "[remote \"origin\"]\n"
    ^ "\turl = https://old.example.com/rune.git\n"

  val phpSrc =
    "; Runtime PHP settings\n"
    ^ "[PHP]\n"
    ^ "engine          = On\n"
    ^ "; memory_limit  = 128M\n"
    ^ "display_errors  = On\n"

  fun main () =
    let
      (* Surgical .gitconfig edit via IniCursor *)
      val g0 = IniDoc.parseWith IniConfig.git gitSrc
      val cUser = valOf (IniCursor.downSection (IniCursor.fromDoc g0, Ini.sec "user"))
      val cEmail = valOf (IniCursor.downKey (cUser, "email"))
      val g1 = IniCursor.toDoc (IniCursor.replaceValue "inbox@ruudkoot.nl" cEmail)
      val gStats = IniDoc.diffStats g1

      (* Surgical php.ini edit: uncomment memory_limit + comment out display_errors *)
      val p0 = IniDoc.parseWith IniConfig.php phpSrc
      val p1 = IniDoc.uncommentKey (p0, Ini.sec "PHP", "memory_limit", SOME "512M")
      val p2 = IniDoc.commentOutKey (p1, Ini.sec "PHP", "display_errors")
      val pStats = IniDoc.diffStats p2
    in
      print ("git preserved=" ^ Int.toString (#preservedBytes gStats) ^ "/" ^ Int.toString (#totalBytes gStats) ^ "\n");
      print (IniDoc.toString g1);
      print ("php preserved=" ^ Int.toString (#preservedBytes pStats) ^ "/" ^ Int.toString (#totalBytes pStats) ^ "\n");
      print (IniDoc.toString p2)
    end
end

val () = GitconfigAndDesktopUpdater.main ()
