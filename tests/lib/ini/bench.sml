(* libraries: test/unit ini *)
(* M12 performance benchmark suite for lib/ini (run at -O2 --count).
   Workloads:
     1. IniStream.fold over a 1,500-section (~100 KiB) multi-section INI stream
     2. Ini.parseWith IniConfig.git + Ini.toString round-trip over 400 sections
     3. Ini.resolveWith ExtendedInterpolation over 200 interpolated entries
     4. IniDoc surgical 1-key update + uncommentKey on a 500-section commented
        php.ini-shaped file (> 99% verbatim byte preservation) *)
structure IniBench =
struct
  val check = Expect.that

  fun makeLargeIni (nSec : int) : string =
    String.concat (List.tabulate (nSec, fn i =>
      let val s = Int.toString i
      in
        "; Section " ^ s ^ " config\n"
        ^ "[service_" ^ s ^ "]\n"
        ^ "host      = 10.0.0." ^ Int.toString (i mod 255) ^ "\n"
        ^ "port      = " ^ Int.toString (8000 + i) ^ "\n"
        ^ "; limit   = 128M\n"
        ^ "enabled   = true\n\n"
      end))

  fun makeGitIni (nSec : int) : string =
    String.concat (List.tabulate (nSec, fn i =>
      let val s = Int.toString i
      in
        "[remote \"origin-" ^ s ^ "\"]\n"
        ^ "\turl = https://git.example.com/org/repo-" ^ s ^ ".git\n"
        ^ "\tfetch = +refs/heads/*:refs/remotes/origin-" ^ s ^ "/*\n"
      end))

  fun makeInterpIni (n : int) : string =
    "[DEFAULT]\nbase = /srv/rune\nenv = prod\n[paths]\n"
    ^ String.concat (List.tabulate (n, fn i =>
        "dir" ^ Int.toString i ^ " = ${base}/${env}/svc-" ^ Int.toString i ^ "\n"))

  fun testBench () =
    let
      (* 1. Streaming fold over 1,500 sections *)
      val streamSrc = makeLargeIni 1500
      val (secs, ents) =
        IniStream.fold
          (fn (IniStream.SectionHeader _, _, (s, e)) => (s + 1, e)
            | (IniStream.Entry _, _, (s, e)) => (s, e + 1)
            | (_, _, acc) => acc)
          (0, 0) (IniStream.fromString IniConfig.default streamSrc)
      val () = check ("bench.stream 1500 sections", secs = 1500 andalso ents = 4500)

      (* 2. Git parse + encode over 400 sections *)
      val gitSrc = makeGitIni 400
      val gitDoc = Ini.parseWith IniConfig.git gitSrc
      val gitOut = Ini.toString gitDoc
      val () = check ("bench.git 400 sections round-trip",
        List.length (Ini.sections gitDoc) = 400 andalso String.size gitOut > 10000)

      (* 3. ExtendedInterpolation resolveWith over 200 entries *)
      val extCfg = IniConfig.withInterpolation IniConfig.ExtendedInterpolation IniConfig.python
      val extDoc = Ini.parseWith extCfg (makeInterpIni 200)
      val resolved = Ini.resolveWith IniInterp.extendedOptions extDoc
      val () = check ("bench.interp 200 entries",
        Ini.get (resolved, Ini.sec "paths", "dir199") = SOME "/srv/rune/prod/svc-199")

      (* 4. Surgical 1-key update + uncommentKey on 500-section commented php.ini *)
      val phpSrc = makeLargeIni 500
      val d0 = IniDoc.parseWith IniConfig.php phpSrc
      val d1 = IniDoc.set (d0, Ini.sec "service_250", "port", "9999")
      val d2 = IniDoc.uncommentKey (d1, Ini.sec "service_250", "limit", SOME "512M")
      val st = IniDoc.diffStats d2
      val pct = (#preservedBytes st * 1000) div Int.max (1, #totalBytes st)
      val () = check ("bench.cst > 99% verbatim bytes",
        #rewrittenItems st = 2 andalso pct >= 990
        andalso IniDoc.get (d2, IniPath.parse "service_250.limit") = SOME "512M")
      val () =
        print ("BENCH ini: streamSecs=" ^ Int.toString secs
               ^ " cstTotal=" ^ Int.toString (#totalBytes st)
               ^ " cstPreserved=" ^ Int.toString (#preservedBytes st)
               ^ " (" ^ Int.toString (pct div 10) ^ "." ^ Int.toString (pct mod 10) ^ "%)\n")
    in
      ()
    end

  val suite = Test.describe "ini/bench" [Test.it "workloads" testBench]
end

structure IniBenchMain = Main (struct val name = "ini/bench" val tests = IniBench.suite end)
val () = IniBenchMain.main ()
