(* Implements: CONF_HARNESS *)
structure ConfHarness :> CONF_HARNESS =
struct
  type cli_options = {
    filter : string option,
    maxPrint : int,
    listOnly : bool,
    verbose : bool,
    rest : string list
  }

  type tally = {
    suite : string,
    maxPrint : int,
    pass : int ref,
    skip : int ref,
    fail : int ref,
    failsRev : (string * string) list ref
  }

  val tmpSeq = ref 0

  fun parsePositiveInt (s : string, fallback : int) : int =
    case Int.fromString s of
      SOME n => if n > 0 then n else fallback
    | NONE => fallback

  fun parseCli (args : string list) : cli_options =
    let
      fun loop ([], filter, maxPrint, listOnly, verbose, restRev) =
            {
              filter = filter,
              maxPrint = maxPrint,
              listOnly = listOnly,
              verbose = verbose,
              rest = List.rev restRev
            }
        | loop (a :: rest, filter, maxPrint, listOnly, verbose, restRev) =
            if a = "--list" then
              loop (rest, filter, maxPrint, true, verbose, restRev)
            else if a = "--verbose" orelse a = "-v" then
              loop (rest, filter, maxPrint, listOnly, true, restRev)
            else if a = "--filter" then
              (case rest of
                 p :: rest' => loop (rest', SOME p, maxPrint, listOnly, verbose, restRev)
               | [] => loop ([], filter, maxPrint, listOnly, verbose, a :: restRev))
            else if String.isPrefix "--filter=" a then
              let
                val p = String.extract (a, String.size "--filter=", NONE)
              in
                loop (rest, SOME p, maxPrint, listOnly, verbose, restRev)
              end
            else if a = "--max-print" orelse a = "--max-errors" then
              (case rest of
                 n :: rest' =>
                   loop (rest', filter, parsePositiveInt (n, maxPrint), listOnly, verbose, restRev)
               | [] => loop ([], filter, maxPrint, listOnly, verbose, a :: restRev))
            else if String.isPrefix "--max-print=" a then
              let
                val n = String.extract (a, String.size "--max-print=", NONE)
              in
                loop (rest, filter, parsePositiveInt (n, maxPrint), listOnly, verbose, restRev)
              end
            else if String.isPrefix "--max-errors=" a then
              let
                val n = String.extract (a, String.size "--max-errors=", NONE)
              in
                loop (rest, filter, parsePositiveInt (n, maxPrint), listOnly, verbose, restRev)
              end
            else
              loop (rest, filter, maxPrint, listOnly, verbose, a :: restRev)
    in
      loop (args, NONE, 20, false, false, [])
    end

  fun newTally {suite : string, maxPrint : int} : tally =
    {
      suite = suite,
      maxPrint = if maxPrint >= 0 then maxPrint else 20,
      pass = ref 0,
      skip = ref 0,
      fail = ref 0,
      failsRev = ref []
    }

  fun recordPass (t : tally, _ : string) : unit =
    #pass t := !(#pass t) + 1

  fun recordSkip (t : tally, _ : string, _ : string) : unit =
    #skip t := !(#skip t) + 1

  fun recordFail (t : tally, name : string, detail : string) : unit =
    (#fail t := !(#fail t) + 1;
     #failsRev t := (name, detail) :: !(#failsRev t))

  fun matchesFilter (opts : cli_options, name : string) : bool =
    case #filter opts of
      NONE => true
    | SOME pat => String.isSubstring pat name

  fun isDirPath (p : string) : bool =
    OS.FileSys.isDir p handle OS.SysErr _ => false

  fun listSortedDir (dir : string) : string list =
    let
      val ds = OS.FileSys.openDir dir
      fun loop acc =
        case OS.FileSys.readDir ds of
          NONE => acc
        | SOME name =>
            if name = "." orelse name = ".." orelse String.isPrefix "." name then loop acc
            else loop (name :: acc)
      val entries = loop [] handle ex => (OS.FileSys.closeDir ds; raise ex)
      val () = OS.FileSys.closeDir ds
    in
      ListSort.sort String.compare entries
    end

  fun walkFiles {root : string, exts : string list} : string list =
    if not (isDirPath root) then []
    else
      let
        val lowExts = List.map Ascii.toLower exts
        fun hasExt name =
          case lowExts of
            [] => true
          | _ =>
              let val low = Ascii.toLower name
              in List.exists (fn ext => String.isSuffix ext low) lowExts end
        val accRev = ref ([] : string list)
        fun walk dir =
          let
            val entries = listSortedDir dir handle OS.SysErr _ => []
          in
            List.app
              (fn name =>
                let val path = OS.Path.concat (dir, name)
                in
                  if isDirPath path then walk path
                  else if hasExt name then accRev := path :: !accRev
                  else ()
                end)
              entries
          end
        val () = walk root
      in
        List.rev (!accRev)
      end

  fun withTempDir (prefix : string) (f : string -> 'a) : 'a =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val cleanPrefix = if prefix = "" then "conf" else prefix
      val dir = "/tmp/" ^ cleanPrefix ^ "_" ^ Int.toString pid ^ "_" ^ Int.toString id
      val () = FileIo.mkdirs dir
      val res =
        f dir
        handle ex => (FileIo.removeTree dir handle _ => (); raise ex)
      val () = FileIo.removeTree dir handle _ => ()
    in
      res
    end

  fun finish (t : tally) : OS.Process.status =
    let
      val p = !(#pass t)
      val f = !(#fail t)
      val s = !(#skip t)
      val total = p + f + s
      val fails = List.rev (!(#failsRev t))
      val maxP = #maxPrint t
      val shown = if List.length fails > maxP then List.take (fails, maxP) else fails
      val () =
        List.app
          (fn (name, detail) =>
            if detail = "" then print ("  FAIL " ^ name ^ "\n")
            else print ("  FAIL " ^ name ^ ": " ^ detail ^ "\n"))
          shown
      val () =
        if List.length fails > maxP then
          print ("  ... (" ^ Int.toString (List.length fails - maxP) ^ " more failures omitted)\n")
        else ()
      val status = if f = 0 then "PASS" else "FAIL"
    in
      print (status ^ " " ^ #suite t ^ ": " ^ Int.toString p ^ " pass, " ^
             Int.toString f ^ " fail, " ^ Int.toString s ^ " skipped (" ^
             Int.toString total ^ " total)\n");
      if f = 0 then OS.Process.success else OS.Process.failure
    end
end
