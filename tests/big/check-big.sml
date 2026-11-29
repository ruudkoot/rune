(* make check-big (the lifting-limits roadmap's M5; docs/testing.md, Huge objects here): huge objects at the
   largest scale this machine holds. Not part of make check: it wants about 14 GiB free and most of an hour.

     check-big KIT.tar.gz WORKDIR RUNE MEMGB

   - The air-gap kit's cases (tools/airgap/README.md), in rounds of its run.sh, each case at a scale that makes its
     object about 8 GiB: a string, a byte array, a pointer array with young values stored at high indices across
     minor and major collections, an array of reals, an image, a vector, a file read whole; and B02's objects of
     exactly a maxLen where they fit, the string of 2^32 - 2 bytes among them. Their full sizes are past 2^32,
     which waits for the length escape (M6), so those rounds are --ignore-caps: the case itself, not its cap. B01
     (every maxLen + 1 raises Size, before anything is made), B03, B04 and B13 at full scale on every engine.
   - The 32-bit VMs' longest object (tests/big/longest32.sml), on bin/runevm32 and bin/runevm-stack32.

   Every case runs alone, under ulimit -v, --heap-limit and a timeout of its own (run.sh plans them; MEMGB is the
   most it believes free), so that nothing grows past what it asks for. It is no job of the test runner's, whose
   address-space limit would refuse these sizes. A round passes with no failure (F:-) and at least one case run;
   a case the machine's memory or disk cannot hold is skipped (S: ...M or ...D) and said, not failed. The rounds'
   lines go to WORKDIR/summary.txt. *)
structure CheckBig =
struct
  fun say s = (print s; TextIO.flushOut TextIO.stdOut)
  fun quote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) s ^ "'"
  fun system cmd = OS.Process.isSuccess (OS.Process.system cmd)
  fun readText f =
    let val i = TextIO.openIn f in TextIO.inputAll i before TextIO.closeIn i end
    handle IO.Io _ => ""
  fun lines s = List.filter (fn l => l <> "") (String.fields (fn c => c = #"\n") s)
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false

  (* the rounds: a name, run.sh's --only, its --scale, and more of its options. B06's and B09's byte arrays at
     the scale that makes them just under Word8Array.maxLen (2^36 / 17 and 2^40 / 257 bytes, 3.8 and 4.0 GiB),
     the rest at about 8 GiB. B10 with a heap limit of its own: run.sh plans it at 1.2 times its string, but the
     restored program makes a second string to compare (tools/airgap/big.sml, image), which needs two *)
  val rounds =
    [("small", "B00,B01,B03,B04,B13", 1, ""),
     ("atmax", "B02", 1, ""),
     ("string", "B05", 2, "--ignore-caps"),
     ("bytes", "B06", 17, "--ignore-caps"),
     ("array", "B07", 4, "--ignore-caps"),
     ("reals", "B08", 8, "--ignore-caps"),
     ("tera", "B09", 257, "--ignore-caps"),
     ("image", "B10", 2, "--ignore-caps --heap-limit 6000000000"),
     ("vector", "B11", 16, "--ignore-caps"),
     ("input", "B12", 2, "--ignore-caps")]

  (* one round of run.sh: its lines shown, and whether it passed *)
  fun round (dir, work, memgb) (name, cases, scale, opts) =
    let
      val out = work ^ "/" ^ name ^ ".txt"
      val () = say ("check-big: " ^ name ^ " (" ^ cases ^ ", scale " ^ Int.toString scale
                    ^ (if opts = "" then "" else ", " ^ opts) ^ ")\n")
      val _ = OS.Process.system ("cd " ^ quote dir ^ " && sh run.sh --only " ^ cases ^ " --scale " ^ Int.toString scale
                                 ^ " --mem-gb " ^ memgb ^ " --work " ^ quote (work ^ "/run-" ^ name) ^ " " ^ opts
                                 ^ " > " ^ quote out ^ " 2>&1")
      val shown = lines (readText out)
      val summary = case List.filter (String.isPrefix "RUNE-BIG ") shown of [] => "(no summary line)" | ls => List.last ls
      val () = List.app (fn l => if String.isPrefix "RUNE-BIG " l then () else say ("  " ^ l ^ "\n")) shown
      val () = say ("  " ^ summary ^ "\n")
      (* RUNE-BIG commit sS mG passed/run F:... *)
      val fields = String.tokens (fn c => c = #" ") summary
      val ran = case fields of
                  _ :: _ :: _ :: _ :: pr :: _ =>
                    (case String.fields (fn c => c = #"/") pr of [_, r] => getOpt (Int.fromString r, 0) | _ => 0)
                | _ => 0
      val ok = List.exists (fn f => f = "F:-") fields andalso ran > 0
      val () = if ok then () else say ("check-big: " ^ name ^ " FAILED (the log: " ^ work ^ "/run-" ^ name ^ "/run.log)\n")
    in (name ^ " " ^ summary, ok) end

  (* the 32-bit VMs: the longest object at start, and Size for a second one *)
  val want32 = "2147418104 Size true"
  fun vm32 (work, rune) =
    let
      val rbc = work ^ "/longest32.rbc" and stack = work ^ "/longest32.stack.rbc"
      val () = say "check-big: 32-bit VMs (tests/big/longest32.sml)\n"
      val compiled =
        system ("(" ^ quote rune ^ " -o " ^ quote rbc ^ " tests/big/longest32.sml && " ^ quote rune ^ " --target=stack -o "
                ^ quote stack ^ " tests/big/longest32.sml) > " ^ quote (work ^ "/longest32.compile") ^ " 2>&1")
      fun one (vm, prog) =
        let
          val out = work ^ "/" ^ vm ^ ".txt"
          val _ = OS.Process.system ("(ulimit -v 4500000 2>/dev/null; exec timeout 600 bin/" ^ vm
                                     ^ " --heap-limit 4000000000 " ^ quote prog ^ ") > " ^ quote out ^ " 2>&1")
          val got = String.concatWith " | " (lines (readText out))
          val ok = got = want32
        in
          say ("  " ^ (if ok then "PASS " else "FAIL ") ^ vm ^ ": " ^ got ^ (if ok then "" else " (want " ^ want32 ^ ")") ^ "\n");
          (vm ^ (if ok then " PASS " else " FAIL ") ^ got, ok)
        end
    in
      if compiled then [one ("runevm32", rbc), one ("runevm-stack32", stack)]
      else (say ("  FAIL: tests/big/longest32.sml does not compile (" ^ work ^ "/longest32.compile)\n");
            [("longest32 FAIL compile", false)])
    end

  fun main () =
    case CommandLine.arguments () of
      [kit, work, rune, memgb] =>
        let
          val () = if system ("mkdir -p " ^ quote work) then () else raise Fail ("cannot make " ^ work)
          val work = OS.FileSys.fullPath work
          val () = ignore (system ("rm -rf " ^ quote work ^ "/rune-big-* " ^ quote work ^ "/run-*"))
          val () = if system ("tar -C " ^ quote work ^ " -xzf " ^ quote kit) then () else raise Fail ("cannot unpack " ^ kit)
          val dir =
            case List.filter (fn n => String.isPrefix "rune-big-" n andalso isDir (work ^ "/" ^ n))
                   (let val d = OS.FileSys.openDir work
                        fun go acc = case OS.FileSys.readDir d of NONE => acc | SOME n => go (n :: acc)
                    in go [] before OS.FileSys.closeDir d end) of
              [d] => work ^ "/" ^ d
            | _ => raise Fail ("no kit in " ^ work)
          val results = List.map (round (dir, work, memgb)) rounds @ vm32 (work, rune)
          val summary = TextIO.openOut (work ^ "/summary.txt")
          val () = List.app (fn (l, _) => TextIO.output (summary, l ^ "\n")) results
          val () = TextIO.closeOut summary
          val failed = List.length (List.filter (fn (_, ok) => not ok) results)
        in
          if failed = 0 then (say ("check-big: PASS (" ^ work ^ "/summary.txt)\n"); OS.Process.exit OS.Process.success)
          else (say ("check-big: FAIL, " ^ Int.toString failed ^ " of " ^ Int.toString (length results) ^ " ("
                     ^ work ^ "/summary.txt)\n");
                OS.Process.exit OS.Process.failure)
        end
    | _ => (say "usage: check-big KIT.tar.gz WORKDIR RUNE MEMGB\n"; OS.Process.exit OS.Process.failure)
end

val () = CheckBig.main () handle Fail why => (print ("check-big: " ^ why ^ "\n"); OS.Process.exit OS.Process.failure)
