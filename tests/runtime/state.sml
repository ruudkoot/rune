(* The census of the runtime's state (docs/runtime.md, The process's state):
   every variable of the process that the runtime's C has, read from what
   was built of it, is on the reviewed list state.tsv, which says why it may
   be the process's while several threads run VMs in it. A variable that is
   not on the list, or a line of the list that names none, fails.

     state LIST SOURCES FILE...

   LIST is the list, SOURCES the runtime's folder, and each FILE an
   executable, an object or an archive of objects, for Linux (ELF) or for
   Windows (PE, COFF). Of an executable's variables those are the runtime's
   whose file is one of SOURCES's; the C library's start-up code and what is
   linked from archives of others is not judged. Prints a FAIL line for each
   that is wrong, and what it read. Compiled with --library binary, unicode,
   digest and binfmt; tests/runner/vmstate.sml runs it. *)
structure State =
struct
  exception Usage of string

  (* ---- what the runtime's sources are *)
  fun files directory =
    let
      val d = OS.FileSys.openDir directory
      fun go acc =
        case OS.FileSys.readDir d of
          NONE => (OS.FileSys.closeDir d; acc)
        | SOME name =>
            let val path = OS.Path.concat (directory, name)
            in go (if OS.FileSys.isDir path then files path @ acc
                   else if OS.Path.ext name = SOME "c" then name :: acc else acc) end
    in go [] end

  (* ---- the variables of a file: its source, the name in it, whether each
     thread has its own *)
  type variable = {source : string option, name : string, thread : bool}

  (* a static of a function is NAME.N *)
  fun plain name =
    let
      val (front, back) = Substring.splitr Char.isDigit (Substring.full name)
    in
      if Substring.isEmpty back orelse not (Substring.isSuffix "." front) then name
      else Substring.string (Substring.trimr 1 front)
    end
  fun after prefix name = if String.isPrefix prefix name then SOME (String.extract (name, size prefix, NONE)) else NONE
  fun writes (flags, bit) = IntInf.andb (flags, bit) <> 0

  (* the sections a loader makes read-only once it has relocated them, and
     the descriptors of functions that a 64-bit PowerPC's ABI has *)
  fun relocated name =
    List.exists (fn s => s = name) [".got", ".got.plt", ".dynamic", ".init_array", ".fini_array", ".preinit_array", ".opd"]
    orelse String.isPrefix ".data.rel.ro" name

  fun elf (member, bytes) : variable list =
    let
      val {sections, symbols, ...} = BinfmtElf.parse BinfmtLimits.defaults bytes
      val table = Vector.fromList sections
      fun section i = if i > 0 andalso i < Vector.length table then SOME (Vector.sub (table, i)) else NONE
      fun one ({name, symType, shndx, size, bind, ...} : BinfmtElf.symbol, (source, acc)) =
        case symType of
          BinfmtElf.SttFile => (SOME name, acc)
        | BinfmtElf.SttSection => (source, acc)
        | _ =>
            let
              val writable =
                shndx = BinfmtElf.shnCommon
                orelse (case section shndx of
                          SOME {name, flags, ...} => writes (flags, BinfmtElf.shfWrite) andalso not (relocated name)
                        | NONE => false)
              val from = case member of SOME _ => member | NONE => if bind = BinfmtElf.StbLocal then source else NONE
            in
              if writable andalso size > 0
              then (source, {source = from, name = plain name, thread = symType = BinfmtElf.SttTls} :: acc)
              else (source, acc)
            end
    in #2 (List.foldl one (NONE, []) symbols) end

  (* COFF gives no size, names a symbol's file before it as ELF does for its
     own alone, and on a 32-bit x86 puts an underscore before a C name; gcc
     for Windows keeps a thread's variable NAME behind __emutls_v.NAME *)
  fun coff (member, bytes) : variable list =
    let
      val {coff, sections, symbols, ...} = BinfmtPe.parse BinfmtLimits.defaults bytes
      val table = Vector.fromList sections
      val i386 = #machine coff = 0x14c
      fun upToNul s = Substring.string (Substring.takel (fn c => c <> #"\000") (Substring.full s))
      fun one ({name, sectionNumber, storageClass, aux, ...} : BinfmtPe.symbol, (source, acc)) =
        if storageClass = 103 then (SOME (upToNul (Byte.bytesToString aux)), acc)
        else if sectionNumber < 1 orelse sectionNumber > Vector.length table orelse String.isPrefix "." name then (source, acc)
        else
          let
            val {name = section, characteristics, ...} = Vector.sub (table, sectionNumber - 1)
            val writable = Word32.andb (characteristics, BinfmtPe.scnMemWrite) <> 0w0
                           andalso not (List.exists (fn s => String.isPrefix s section) [".idata", ".CRT", ".ctors", ".dtors"])
            val name = if i386 then Option.getOpt (after "_" name, name) else name
            val (thread, name) = case after "__emutls_v." name of SOME n => (true, n) | NONE => (false, name)
          in
            if writable then (source, {source = case member of SOME _ => member | NONE => source, name = plain name, thread = thread} :: acc)
            else (source, acc)
          end
    in #2 (List.foldl one (NONE, []) symbols) end

  datatype system = Linux | Windows
  fun named Linux = "linux" | named Windows = "windows"
  fun object (member, bytes) =
    if BinfmtElf.isElf bytes then (Linux, elf (member, bytes))
    else if BinfmtPe.isPe bytes orelse BinfmtPe.isCoff bytes then (Windows, coff (member, bytes))
    else raise Usage "neither ELF nor PE nor COFF"
  fun read path =
    let val s = BinIO.openIn path val v = BinIO.inputAll s in BinIO.closeIn s; v end
  fun variables path : system * variable list =
    let
      val bytes = read path
      fun source name = OS.Path.joinBaseExt {base = OS.Path.base name, ext = SOME "c"}
    in
      if not (BinfmtAr.isArchive bytes) then object (NONE, bytes)
      else
        let
          val {members, ...} = BinfmtAr.parse BinfmtLimits.defaults bytes
          val parts = List.map (fn {name, data, ...} : BinfmtAr.member => object (SOME (source name), data)) members
        in (case parts of (system, _) :: _ => system | [] => raise Usage "an empty archive", List.concat (List.map #2 parts)) end
    end

  (* ---- the list: FILE NAME SYSTEMS CLASS WHY, tabs between; # begins a
     comment. SYSTEMS is linux, windows or both, and ends in ? where a build
     may be without it (no GMP, no foreign functions). *)
  type line = {file : string, name : string, systems : system list, always : bool, class : string, number : int}
  val classes = ["lock", "under", "atomic", "once", "thread"]
  fun parse (number, text) : line =
    let fun bad why = raise Usage ("line " ^ Int.toString number ^ ": " ^ why)
    in
      case String.fields (fn c => c = #"\t") text of
        [file, name, systems, class, why] =>
          let
            val always = not (String.isSuffix "?" systems)
            val systems = case String.tokens (fn c => c = #"?") systems of
                            ["linux"] => [Linux] | ["windows"] => [Windows] | ["both"] => [Linux, Windows]
                          | _ => bad ("no such systems: " ^ systems)
            val word = hd (String.tokens Char.isSpace class) handle Empty => ""
          in
            if not (List.exists (fn c => c = word) classes) then bad ("no such class: " ^ class) else ();
            if why = "" then bad "no reason" else ();
            {file = file, name = name, systems = systems, always = always, class = class, number = number}
          end
      | _ => bad "not five fields"
    end
  fun parseAll text =
    let
      fun go (_, []) = []
        | go (n, l :: ls) = if l = "" orelse String.isPrefix "#" l then go (n + 1, ls) else parse (n, l) :: go (n + 1, ls)
    in go (1, String.fields (fn c => c = #"\n") text) end
  fun base file = OS.Path.file file

  (* ---- the two held together *)
  fun judge (lines : line list, sources : string list, read : (string * system * variable list) list) : string list =
    let
      val wrong = ref ([] : string list)
      fun fail why = wrong := why :: !wrong
      val said = ref ([] : string list)   (* a variable of several files, said once *)
      fun is (f, s) = f = s orelse (size f >= 14 andalso String.isPrefix f s)   (* COFF cuts a long name *)
      (* a global of an ELF executable has no file; what the C library of the
         system gives it is NAME@VERSION, and a name that begins with two
         underscores is a library's that is linked in or the compiler's
         (__gmp_allocate_func, __aarch64_have_lse_atomics) *)
      fun ours (NONE, name) = not (Char.contains name #"@" orelse String.isPrefix "__" name)
        | ours (SOME f, _) = List.exists (fn s => is (f, s)) sources
      fun same (system, {source, name, ...} : variable) (l : line) =
        #name l = name andalso List.exists (fn s => s = system) (#systems l)
        andalso (case source of NONE => true | SOME f => is (f, base (#file l)))
      fun variable (path, system) (v as {source, name, thread}) =
        if not (ours (source, name)) then ()
        else
          case List.find (same (system, v)) lines of
            NONE =>
              let val what = Option.getOpt (source, "a file") ^ " has the variable " ^ name
              in
                if List.exists (fn w => w = what) (!said) then ()
                else (said := what :: !said;
                      fail (what ^ " (" ^ path ^ "), which is not on the list: make it a VM's, a collection's or a thread's, or put it behind a lock or an atomic"))
              end
          | SOME l =>
              if thread <> (#class l = "thread")
              then fail (path ^ ": " ^ #file l ^ "'s " ^ name ^ (if thread then " is" else " is not") ^ " each thread's own, and the list says " ^ #class l)
              else ()
      val () = List.app (fn (path, system, vs) => List.app (variable (path, system)) vs) read
      (* every line names a variable, on each system it says *)
      fun found (l : line) system =
        List.exists (fn (_, s, vs) => s = system andalso List.exists (fn v => same (system, v) l) vs) read
      fun stale (l : line) =
        if not (#always l) then ()
        else List.app (fn system =>
               if List.exists (fn (_, s, _) => s = system) read andalso not (found l system)
               then fail ("line " ^ Int.toString (#number l) ^ ": " ^ #file l ^ " has no variable " ^ #name l ^ " on " ^ named system)
               else ()) (#systems l)
      (* what is behind a lock names one of the same file *)
      fun lock (l : line) =
        case String.tokens Char.isSpace (#class l) of
          ["under", k] =>
            if List.exists (fn m : line => #file m = #file l andalso #name m = k andalso #class m = "lock") lines then ()
            else fail ("line " ^ Int.toString (#number l) ^ ": " ^ #file l ^ " has no lock " ^ k ^ " on the list")
        | [_] => if #class l = "under" then fail ("line " ^ Int.toString (#number l) ^ ": under which lock?") else ()
        | _ => fail ("line " ^ Int.toString (#number l) ^ ": what is " ^ #class l ^ "?")
      val () = List.app (fn l => (stale l; lock l)) lines
    in List.rev (!wrong) end

  fun main (list :: folder :: (paths as _ :: _)) =
        let
          val lines = parseAll (Byte.bytesToString (read list))
          val sources = files folder
          val read = List.map (fn p => let val (s, vs) = variables p handle Usage why => raise Usage (p ^ ": " ^ why) in (p, s, vs) end) paths
          val wrong = judge (lines, sources, read)
        in
          List.app (fn (p, s, vs) => print (p ^ ": " ^ Int.toString (length vs) ^ " writable symbols, " ^ named s ^ "\n")) read;
          List.app (fn w => print ("FAIL " ^ w ^ "\n")) wrong;
          if null wrong then OS.Process.success else OS.Process.failure
        end
    | main _ = raise Usage "usage: state LIST SOURCES FILE..."
end

val () = OS.Process.exit (State.main (CommandLine.arguments ())
                          handle State.Usage why => (print ("FAIL " ^ why ^ "\n"); OS.Process.failure))
