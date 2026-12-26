(* Corpora: how a test finds a corpus of the rtt roadmap
   (tools/corpora/README.md): Lean's exports, Rocq's compiled files, the
   arena's tests. None is in the repository, and no target of make fetches
   one: a test whose corpus is not here is skipped, with the command that
   makes it.

     Corpora.requires "lean" (Test.it "init" ...)     the test, skipped where the set lean is not here
     Corpora.file ("lean", "init.ndjson")             the path of an output, for the test's command line
     Corpora.find "lean"                              Found DIRECTORY, or Absent WHY, in a job

   `bin/rune-test corpus lean` prints the directory, or why it cannot be used,
   and is the probe of the capability `corpus:lean`. A corpus that was made
   from other pins than the table's is not here. *)
structure Corpora =
struct
  structure T = CorporaTable

  val file' = "tools/corpora/corpora.json"
  val read' : T.table option ref = ref NONE
  fun table () =
    case !read' of
      SOME t => t
    | NONE => let val t = T.read (Sh.fromRoot file') in read' := SOME t; t end

  datatype found = Found of string | Absent of string

  fun command name = T.command (T.get (table ()) name)

  (* Where a set is, or why it cannot be used and how to make it. *)
  fun find name =
    let val t = table () val s = T.get t name
    in
      case T.state t (T.prefix (), s) of
        T.Ready dir => Found dir
      | T.Absent why => Absent (why ^ "; " ^ T.command s ^ " makes it")
    end
    handle T.Table why => Absent why

  (* the path that an output of a set has when it is here *)
  fun file (name, path) = T.directory (T.prefix (), T.get (table ()) name) ^ "/" ^ path

  fun capability name = "corpus:" ^ name

  (* A capability for each set. A table that cannot be read gives none, and
     the test rtt/corpora/table says what is wrong with it. *)
  fun capabilities () =
    List.map (fn s : T.set => {name = capability (#name s), probe = "bin/rune-test corpus " ^ Sh.quote (#name s), hint = "run: " ^ T.command s})
             (#sets (table ()))
    handle T.Table _ => []

  fun requires name tree = Test.requires [capability name] tree

  (* bin/rune-test corpus NAME *)
  fun main name =
    case find name of
      Found dir => Sh.say (dir ^ "\n")
    | Absent why => (Sh.say (why ^ "\n"); OS.Process.exit OS.Process.failure)
end
