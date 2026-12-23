structure NativeFaults =
struct
  open Sh
  (* the checks of a native executable's debug information
     (NativeChecks.exeDebug, exeDebugger, exeBacktraces): each tool's
     reading, spoilt on its way, is refused, and says so *)
  fun faults () =
    let
      val dir = run ^ "/native-exe-faults"
      val () = mkdirs dir
      fun need name = case NativeChecks.tool name of SOME path => path | NONE => raise NativeChecks.Check (name ^ " is unavailable")
      fun one (name, tool, real, spoil, args, message) =
        let
          val here = dir ^ "/" ^ name
          val () = mkdirs here
          val () = write (here ^ "/" ^ tool, "#!/bin/sh\n" ^ quote real ^ " \"$@\" > " ^ quote (here ^ "/said") ^ "\ns=$?\n" ^ spoil ^ " "
                                             ^ quote (here ^ "/said") ^ "\nexit $s\n")
          val () = Posix.FileSys.chmod (here ^ "/" ^ tool, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr, Posix.FileSys.S.ixusr])
          val status = Children.exec NativeChecks.limits (setEnv ("RUNE_TEST_RUN", here) o setEnv ("PATH", here ^ ":" ^ env ("PATH", "")))
            {cmd = fromRoot "bin/rune-native-check" :: args, dir = SOME root, stdin = "",
             stdout = here ^ "/stdout", stderr = here ^ "/stderr", timeout = 120}
        in
          if status = 0 andalso String.isSubstring message (read (here ^ "/stdout")) then ()
          else say ("FAIL native executable fault: " ^ name ^ ": " ^ firstNonEmpty (here ^ "/stdout") ^ "\n")
        end
    in {need = need, one = one} end
  fun exe () =
    let
      val {need, one} = faults ()
      val dwarf = case NativeChecks.dwarfTool () of SOME path => path | NONE => raise NativeChecks.Check "llvm-dwarfdump is unavailable"
      val debug = ["native-exe-debug", "examples/hello.sml"]
    in
      one ("wrong-line", "llvm-dwarfdump", dwarf, "sed 's/^\\(0x[0-9a-f]* *\\)\\([0-9]\\)/\\19\\2/'", debug, "readelf and llvm-dwarfdump read different lines");
      one ("frames-hidden", "llvm-dwarfdump", dwarf, "sed '10,$ { / FDE cie=/d }'", debug, ".eh_frame has no entry of function ");
      one ("wrong-symbol", "nm", need "nm", "sed 's/ [0-9a-f]* t \\(.*#0\\)$/ 1 t \\1/'", debug, "is not at its code");
      one ("wrong-location", "addr2line", need "addr2line", "sed 's/:[0-9]*$/:999/'", ["native-exe-debug", "examples/nqueens.sml"], "addr2line: expected ");
      one ("main-lost", "gdb", need "gdb", "sed '/ in main /d'", ["native-exe-debugger", "gdb"], "gdb shows no in main ")
    end
  (* a frame of a whole backtrace lost, and one at another line *)
  fun backtraces () =
    let
      val {need, one} = faults ()
      val args = ["native-exe-backtraces", "gdb"]
    in
      one ("frame-lost", "gdb", need "gdb", "sed '/ in middle#/d'", args, "gdb shows leaf frames.sml:2, leaf frames.sml:4, fn frames.sml:9");
      one ("other-line", "gdb", need "gdb", "sed '/ in each#/s/:8$/:7/'", args, "each frames.sml:7, <toplevel> frames.sml:10")
    end
end
