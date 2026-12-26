(* bin/rune-corpora: fetch, build and export the corpora of corpora.json
   (README.md, beside this file). *)
structure CorporaMain =
struct
  structure T = CorporaTable
  structure P = CorporaProcess

  val usage = String.concatWith "\n"
    ["usage: rune-corpora [OPTION...] [COMMAND]",
     "  list                 the sets of the table and whether they are here (the default)",
     "  make SET...          fetch, build and export each set, and the sets it needs, where it is not here",
     "  fetch SET...         only fetch what `make` would",
     "  verify [SET...]      read the sets that are here (or these) and compare them with the table",
     "  path SET             print the directory of a set, or say why it cannot be used",
     "options:",
     "  --prefix DIR         where the corpora are (RUNE_CORPORA; ~/.local/rune-corpora)",
     "  --archives DIR       a directory of archives and clones to use before the network, whatever their names;",
     "                       may be repeated (RUNE_CORPORA_ARCHIVES: such directories, with : between them)",
     "  --offline            use no network",
     "  --jobs N             how many programs a build runs at a time (4)",
     "  --table FILE         another table than tools/corpora/corpora.json",
     "  --keep               keep the build's directory (the next `make` removes it)",
     ""]

  exception Usage of string

  type options = {prefix : string, archives : string list, offline : bool, jobs : int, table : string, keep : bool}

  fun say s = P.say (s ^ "\n")
  fun warn s = (TextIO.output (TextIO.stdErr, "rune-corpora: " ^ s ^ "\n"); TextIO.flushOut TextIO.stdErr)

  fun parse arguments : options * string list =
    let
      val prefix = ref "" and offline = ref false and jobs = ref 4 and keep = ref false
      val table = ref (Sh.fromRoot "tools/corpora/corpora.json")
      val archives = ref (List.map P.absolute (String.tokens (fn c => c = #":") (Sh.env ("RUNE_CORPORA_ARCHIVES", ""))))
      fun number n =
        case Int.fromString n of
          SOME k => if k > 0 andalso Int.toString k = n then k else raise Usage ("--jobs " ^ n)
        | NONE => raise Usage ("--jobs " ^ n)
      fun go (words, "--prefix" :: d :: rest) = (prefix := P.absolute d; go (words, rest))
        | go (words, "--archives" :: d :: rest) = (archives := !archives @ [P.absolute d]; go (words, rest))
        | go (words, "--jobs" :: n :: rest) = (jobs := number n; go (words, rest))
        | go (words, "--table" :: f :: rest) = (table := P.absolute f; go (words, rest))
        | go (words, "--offline" :: rest) = (offline := true; go (words, rest))
        | go (words, "--keep" :: rest) = (keep := true; go (words, rest))
        | go (words, w :: rest) =
            if String.isPrefix "-" w then raise Usage ("the option " ^ w ^ " is not known, or lacks its argument") else go (w :: words, rest)
        | go (words, []) = List.rev words
      val words = go ([], arguments)
    in
      ({prefix = if !prefix = "" then T.prefix () else !prefix, archives = !archives, offline = !offline, jobs = !jobs,
        table = !table, keep = !keep}, words)
    end

  fun get table name =
    case T.find table name of
      SOME s => s
    | NONE => P.fail ("the table has no set " ^ name ^ "; its sets: "
                      ^ String.concatWith " " (List.map (fn s : T.set => #name s) (#sets table)))

  (* the sets that these need, each before those that need it, and these *)
  fun closure table names =
    List.rev (List.foldl (fn (n, done) =>
      let
        fun visit (n, done) =
          if List.exists (fn d => d = n) done then done
          else n :: List.foldl visit done (#sets (get table n))
      in visit (n, done) end) [] names)

  (* ---- Listing ---- *)

  fun list (table : T.table) ({prefix, ...} : options) =
    let
      fun one (s : T.set) =
        say (StringCvt.padRight #" " 22 (#name s)
             ^ (case T.state table (prefix, s) of
                  T.Ready _ => "here     "
                | T.Absent _ => if P.exists (T.directory (prefix, s)) then "stale    " else if T.pinned s then "-        " else "- (new)  ")
             ^ #what s)
    in
      say ("The corpora of tools/corpora/corpora.json, in " ^ prefix ^ ":");
      List.app one (#sets table);
      say ("`make corpora CORPORA=\"SET ...\"` makes sets. One marked (new) was never built, so that the table has no checksums for it.")
    end

  (* ---- Making ---- *)

  (* the machine's programs that sets need; a message for each that is missing *)
  fun needs table names =
    let
      val wanted = List.foldl (fn (n, ns) => if List.exists (fn m => m = n) ns then ns else ns @ [n]) []
                              (List.concat (List.map (fn n => #needs (get table n)) names))
      fun missing n =
        let val need = T.needOf table n
        in if CorporaSandbox.succeeds ["sh", "-c", #probe need] then NONE else SOME (n ^ " is missing: " ^ #hint need) end
    in
      case List.mapPartial missing wanted of
        [] => ()
      | ms => P.fail (String.concatWith "\n" ms)
    end

  (* the free megabytes of the file system of a directory, where df tells *)
  fun free scratch dir =
    case P.printed scratch ["df", "-Pm", "--", dir] of
      NONE => NONE
    | SOME text =>
        case Sh.lines text of
          [_, line] => (case String.tokens Char.isSpace line of _ :: _ :: _ :: n :: _ => IntInf.fromString n | _ => NONE)
        | _ => NONE

  fun fetchSources table (o' : options) scratch names =
    let
      val store = #prefix o' ^ "/sources"
      val wanted = List.foldl (fn (n, ns) => if List.exists (fn m => m = n) ns then ns else ns @ [n]) []
                              (List.concat (List.map (fn n => #sources (get table n)) names))
    in
      Sh.mkdirs store;
      List.app (fn n => CorporaFetch.source {store = store, scratch = scratch, archives = #archives o', offline = #offline o'}
                                            (T.sourceOf table n)) wanted
    end

  (* What runs that were killed have left: private directories of processes
     that are no more. *)
  fun tidy ({prefix, ...} : options) =
    List.app (fn n =>
        case List.rev (String.tokens (fn c => c = #"-") n) of
          pid :: _ =>
            if String.isPrefix ".making-" n andalso not (P.running pid) then
              (say ("removing what a run that was stopped left: " ^ prefix ^ "/" ^ n); P.discard (prefix ^ "/" ^ n))
            else ()
        | [] => ()) (Sh.entries prefix)

  (* A private directory for F, removed after it, also where it fails. *)
  fun within (o' : options) label f =
    let
      val dir = P.private (#prefix o', label)
      fun finish () = if #keep o' then say ("kept " ^ dir) else P.discard dir
    in (f dir before finish ()) handle e => (finish (); raise e) end

  fun duration t =
    let val s = LargeInt.toInt (Time.toSeconds t)
    in if s < 60 then Int.toString s ^ " s" else Int.toString (s div 60) ^ " min " ^ Int.toString (s mod 60) ^ " s" end

  fun build table (o' : options) (s : T.set) =
    within o' (#name s) (fn dir =>
      let
        val {prefix, offline, jobs, ...} = o'
        val started = Runtime.clock ()
        val name = #name s
        val () = say (name ^ ": " ^ #what s)
        val () =
          case free dir dir of
            SOME mb => if IntInf.>= (mb, #disk s) then ()
                       else P.fail (name ^ " needs " ^ P.digits (#disk s) ^ " MB of disk while it is built, and " ^ prefix ^ " has "
                                    ^ P.digits mb ^ " MB")
          | NONE => ()
        val () = fetchSources table o' dir [name]
        val cap = case CorporaSandbox.cap (#memory s) of
                    SOME words => words
                  | NONE => (warn ("systemd-run gives no scope here, so nothing caps the build's memory; the table says "
                                   ^ #memory s ^ " is enough"); [])
        val made = dir ^ "/set"
        val () = List.app Sh.mkdirs [dir ^ "/work", dir ^ "/tmp", dir ^ "/scripts", made]
        val box : CorporaSandbox.box =
          {work = dir, scripts = dir ^ "/scripts", made = (name, made), jobs = jobs, cap = cap,
           sources = List.map (CorporaFetch.mount (prefix ^ "/sources") o T.sourceOf table) (#sources s),
           sets = List.map (fn n => (n, T.directory (prefix, get table n))) (List.filter (fn n => n <> name) (closure table [name]))}
        val log = prefix ^ "/logs/" ^ name ^ ".log"
        val () = Sh.mkdirs (prefix ^ "/logs")
        val () = Sh.write (log, "")
        fun step (label, network, lines) =
          if null lines then ()
          else
            let
              val () = say ("  " ^ name ^ ": " ^ label)
              val () = Sh.write (dir ^ "/scripts/" ^ label, String.concat (List.map (fn l => l ^ "\n") ("set -eux" :: lines)))
              val out = dir ^ "/output"
              val status = P.run {command = CorporaSandbox.command box {network = network, script = label}, directory = "/",
                                  output = out, errors = out, seconds = 60 * #minutes s, environment = fn e => e}
              val () = Sh.append (log, "---- " ^ label ^ "\n" ^ Sh.read out)
            in
              if status = 0 then ()
              else P.fail (name ^ ": " ^ label ^ " "
                           ^ (if status = 124 then "took more than the table's " ^ Int.toString (#minutes s) ^ " minutes"
                              (* the kernel's KILL, or the TERM by which systemd ends the rest of a scope after one *)
                              else if status = 137 orelse status = 143 then
                                "was killed: did it need more than the table's " ^ #memory s ^ " of memory, with --jobs " ^ Int.toString jobs ^ "?"
                              else "failed with status " ^ Int.toString status)
                           ^ "; the end of " ^ log ^ ":\n" ^ P.tail 15 log)
            end
        val () = step ("checkout", false, List.concat (List.map (CorporaFetch.checkout o T.sourceOf table) (#sources s)))
        val () = if offline andalso not (null (#network s)) then P.fail (name ^ " fetches while it is built, and --offline forbids it") else ()
        val () = step ("fetch", true, #network s)
        val recipe =
          case #recipe s of
            NONE => []
          | SOME "arena" => CorporaArena.make {repository = dir ^ "/work/arena", scripts = dir ^ "/scripts"}
          | SOME r => P.fail ("the recipe " ^ r ^ " is not known")
        val () = step ("build", false, recipe @ #build s)
        val {found, listing, wrong} = CorporaOutputs.all dir (made, s)
        val () = List.app (fn f => say ("  " ^ CorporaOutputs.describe f)) found
        val () = if null wrong then () else P.fail (name ^ " is not what the table pins, and is not kept:\n" ^ String.concatWith "\n" wrong)
        val () = Sh.write (made ^ "/SHA256SUMS", listing)
        val () = Sh.write (made ^ "/receipt.json", T.receiptText (T.key table s, found))
        val target = T.directory (prefix, s)
        (* an older build steps aside, and goes with this run's directory *)
        val () = if P.exists target then OS.FileSys.rename {old = target, new = dir ^ "/old"} else ()
        val () = OS.FileSys.rename {old = made, new = target}
      in
        say ("  " ^ name ^ ": made in " ^ duration (Time.- (Runtime.clock (), started)) ^ ", in " ^ target);
        if T.pinned s then ()
        else say ("  " ^ name ^ " has no checksums in the table yet: write those above into it once a second build has given them too")
      end)

  fun make table (o' : options) names =
    let
      val all = closure table names
      fun absent n = case T.state table (#prefix o', get table n) of T.Ready _ => false | T.Absent _ => true
      val () = List.app (fn n => if absent n then () else say (n ^ ": here already, in " ^ T.directory (#prefix o', get table n))) all
      val todo = List.filter absent all
    in
      if null todo then ()
      else
        (case CorporaSandbox.missing () of SOME why => P.fail why | NONE => ();
         needs table todo;
         Sh.mkdirs (#prefix o');
         tidy o';
         List.app (build table o' o get table) todo)
    end

  fun verify table (o' : options) names =
    let
      val {prefix, ...} = o'
      fun ready (s : T.set) = case T.state table (prefix, s) of T.Ready _ => true | T.Absent _ => false
      val sets = if null names then List.filter ready (#sets table) else List.map (get table) names
      fun one dir (s : T.set) =
        case T.state table (prefix, s) of
          T.Absent why => (say (#name s ^ ": " ^ why ^ "; " ^ T.command s); false)
        | T.Ready made =>
            let
              val {found, wrong, ...} = CorporaOutputs.all dir (made, s)
              (* one without checksums in the table is held to its receipt *)
              val same = case T.receiptOf (T.receipt (prefix, s)) of SOME (_, old) => old = found | NONE => false
            in
              List.app (fn f => say (#name s ^ ": " ^ CorporaOutputs.describe f)) found;
              if same andalso null wrong then true
              else (say (#name s ^ ": NOT what was built" ^ String.concat (List.map (fn w => "\n" ^ w) wrong)); false)
            end
    in
      if not (P.exists prefix) then (say ("there are no corpora in " ^ prefix); null names)
      else within o' "verify" (fn dir => List.foldl (fn (s, ok) => one dir s andalso ok) true sets)
    end

  fun run arguments =
    let
      val (o', words) = parse arguments
      val table = T.read (#table o')
    in
      case words of
        [] => (list table o'; true)
      | ["list"] => (list table o'; true)
      | "make" :: (names as _ :: _) => (make table o' names; true)
      | "fetch" :: (names as _ :: _) =>
          (Sh.mkdirs (#prefix o'); within o' "fetch" (fn dir => fetchSources table o' dir (closure table names)); true)
      | "verify" :: names => verify table o' names
      | ["path", n] =>
          let val s = get table n
          in
            case T.state table (#prefix o', s) of
              T.Ready dir => (say dir; true)
            | T.Absent why => (warn (why ^ "; " ^ T.command s ^ " makes it"); false)
          end
      | _ => raise Usage "what to do is not clear"
    end

  fun main () =
    let
      fun failed why = (warn why; OS.Process.failure)
    in
      (if CommandLine.arguments () = ["--help"] then (P.say usage; OS.Process.success)
       else if run (CommandLine.arguments ()) then OS.Process.success else OS.Process.failure)
      handle Usage why => (warn why; TextIO.output (TextIO.stdErr, usage); OS.Process.failure)
           | P.Failed why => failed why
           | T.Table why => failed why
           | e as IO.Io _ => failed (Sh.exnText e)
           | e as OS.SysErr _ => failed (Sh.exnText e)
    end
end

val () = OS.Process.exit (CorporaMain.main ())
