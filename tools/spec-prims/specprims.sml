(* spec-prims, the primitives census of the runespec roadmap
   (docs/plans/specification.md, M1): the VM's primitives as src/isa/prims.sml
   describes them, in the language of src/isa/isa.sml, written as the table
   the reference interpreter's APPLY skeleton is built from, spec/prims.txt:
   one line per primitive with its name, arity, class (pure, state, os), type
   and whether the files of lib/basis the Core programs' basis is made of use
   it. With --check it writes nothing and says whether the file is what
   src/isa gives, as runeisa does for the generated tables
   (src/isa/isamain.sml).

   The description is compiled in (PrimIsa.primitives); --root names the tree
   whose lib/basis is read and whose spec/prims.txt is written. The sources
   follow the portability rules of docs/building.md: the Basis subset Rune
   provides, output in the table's order and the ordered maps', no
   assumption on the width of int. *)
structure SpecPrims =
struct
  fun eprintln s = TextIO.output (TextIO.stdErr, s ^ "\n")
  fun println s = TextIO.output (TextIO.stdOut, s ^ "\n")

  val usage =
    "usage: spec-prims [--root DIR] [--check]\n\
    \  --root DIR  the root of the tree (default .): lib/basis is read under\n\
    \              it and spec/prims.txt written under it\n\
    \  --check     write nothing: say whether spec/prims.txt is what src/isa\n\
    \              gives, and fail if it is not\n"

  (* Where the table goes, under the root. *)
  val output = "spec/prims.txt"

  (* The files of lib/basis the Core programs' basis is made of: a primitive
     one of them declares with `_prim "NAME"` is flagged core. *)
  val coreFiles =
    ["pervasive.sml", "int.sml", "string.sml", "char.sml",
     "list.sml", "general.sml", "bool.sml", "option.sml"]

  exception Missing of string

  fun readFile (path : string) : string option =
    let val ins = TextIO.openIn path
    in SOME (TextIO.inputAll ins) before TextIO.closeIn ins end
    handle IO.Io _ => NONE

  fun writeFile (path : string, text : string) : unit =
    let val out = TextIO.openOut path
    in TextIO.output (out, text); TextIO.closeOut out end

  (* ---- the classes ---- *)

  datatype class = Pure | State | Os

  fun className Pure = "pure"
    | className State = "state"
    | className Os = "os"

  fun touchesSystem (e : Isa.effect) =
    case e of Isa.System => true | Isa.SavesImage => true | Isa.NewWorld => true | _ => false

  fun touchesHeap (e : Isa.effect) =
    case e of Isa.ReadsHeap => true | Isa.WritesHeap => true | _ => false

  (* A primitive that may touch the system is os, whatever else it does;
     `anything` (Isa.anything) holds System, so a primitive described with
     the default is os. One that only reads or writes the heap is state. The
     rest, with no effects or only Raises, Allocates or RoundingMode, are
     functions of their arguments (and the rounding mode): pure. *)
  fun classOf (p : Isa.primitive) : class =
    if List.exists touchesSystem (#effects p) then Os
    else if List.exists touchesHeap (#effects p) then State
    else Pure

  (* ---- the core flag ---- *)

  (* The names N of every `_prim "N"` in a text, in order of occurrence: the
     text `_prim "` and what follows it up to the next double quote. *)
  fun primNames (text : string) : string list =
    let
      val marker = "_prim \""
      val n = String.size text
      val m = String.size marker
      fun at i = i + m <= n andalso String.substring (text, i, m) = marker
      fun close i = if i < n andalso String.sub (text, i) <> #"\"" then close (i + 1) else i
      fun go (i, acc) =
        if i + m > n then List.rev acc
        else if at i then
          let val start = i + m
              val stop = close start
          in go (stop, String.substring (text, start, stop - start) :: acc) end
        else go (i + 1, acc)
    in
      go (0, [])
    end

  (* Each core file with the primitives it declares, sorted and without
     repeats; a name that is not a primitive (`_prim "int64"` names a type) is
     left out. *)
  fun coreUses (root : string, table : unit StringMap.map) : (string * string list) list =
    let
      fun uses file =
        let
          val path = root ^ "/lib/basis/" ^ file
          val text = case readFile path of SOME t => t | NONE => raise Missing path
          val names = List.filter (fn n => StringMap.member (table, n)) (primNames text)
          val set = List.foldl (fn (n, s) => StringMap.insert (s, n, ())) StringMap.empty names
        in
          (file, StringMap.listKeys set)
        end
    in
      List.map uses coreFiles
    end

  (* ---- the text ---- *)

  (* Words on lines of at most 76 columns, the first line starting with
     `first`, the others with `cont`; the first line is given even for no
     words. *)
  fun wrap (first : string, cont : string, words : string list) : string list =
    let
      fun go ([], line, _, acc) = List.rev (line :: acc)
        | go (w :: ws, line, empty, acc) =
            if empty then go (ws, line ^ w, false, acc)
            else if String.size line + 1 + String.size w > 76 then
              go (ws, cont ^ w, false, line :: acc)
            else go (ws, line ^ " " ^ w, false, acc)
    in
      go (words, first, true, [])
    end

  val header =
    ["# spec/prims.txt: the primitives census of the runespec roadmap (M1 of",
     "# docs/plans/specification.md): every primitive of the VM as",
     "# src/isa/prims.sml describes it, for the APPLY skeleton of the reference",
     "# interpreter. Generated by `make spec-prims` (tools/spec-prims) from",
     "# src/isa -- do not edit; `make check-spec-prims` fails when it is not what",
     "# src/isa gives.",
     "#",
     "# One line per primitive, in the order of the table (a primitive's number",
     "# is its place among the lines that are not comments, from 0), five fields",
     "# separated by a tab:",
     "#   NAME   what lib/basis binds with `_prim \"NAME\"` (p_NAME in",
     "#          runtime/prims.c)",
     "#   ARITY  the number of arguments",
     "#   CLASS  pure   no effects, or only Raises, Allocates or RoundingMode: a",
     "#                 function of its arguments (and the rounding mode)",
     "#          state  reads or writes the heap (ReadsHeap, WritesHeap) and",
     "#                 nothing of the system",
     "#          os     System, SavesImage or NewWorld, which includes every",
     "#                 primitive described with the default `anything`",
     "#   TYPE   the type the description gives it (its `ty`), or - if none",
     "#   CORE   core if one of the files of lib/basis the Core programs' basis",
     "#          is made of holds the text `_prim \"NAME\"`, else -. The files:"]
    @ wrap ("#          ", "#          ", coreFiles)
    @ ["#          These are the APPLY cases the Core programs need (M3). The flag",
       "#          is computed by scanning the files for `_prim \"` and taking what",
       "#          follows up to the closing quote; a name that is not a primitive",
       "#          (`_prim \"int64\"` names a type) is ignored.",
       "# The trailer, lines starting with #, counts the primitives per class,",
       "# arity and group (the headings of src/isa/prims.sml, in order) and lists",
       "# the core primitives by file.",
       "#"]

  fun census (root : string) : string =
    let
      val prims = PrimIsa.primitives
      fun addName (p : Isa.primitive, s) = StringMap.insert (s, #name p, ())
      val table = List.foldl addName StringMap.empty prims
      val uses = coreUses (root, table)
      val core = List.foldl (fn ((_, names), s) =>
                               List.foldl (fn (n, s) => StringMap.insert (s, n, ())) s names)
                            StringMap.empty uses
      fun line (p : Isa.primitive) =
        String.concatWith "\t"
          [#name p, Int.toString (#arity p), className (classOf p),
           if #ty p = "" then "-" else #ty p,
           if StringMap.member (core, #name p) then "core" else "-"]
      fun count (c : class) = List.length (List.filter (fn p => classOf p = c) prims)
      (* The arities and the groups, counted: the arities in the order of the
         map, the groups in the order the table first lists them. *)
      fun addArity (p : Isa.primitive, m) =
        let val k = case IntMap.find (m, #arity p) of SOME k => k | NONE => 0
        in IntMap.insert (m, #arity p, k + 1) end
      val arities = List.foldl addArity IntMap.empty prims
      fun addGroup (p : Isa.primitive, gs) =
        case gs of
          (g, k) :: rest => if g = #group p then (g, k + 1) :: rest else (#group p, 1) :: gs
        | [] => [(#group p, 1)]
      val groups = List.rev (List.foldl addGroup [] prims)
      fun arityLine (a, k, acc) = ("# arity " ^ Int.toString a ^ " " ^ Int.toString k) :: acc
      fun groupLine (g, k) = "# group " ^ Int.toString k ^ " " ^ g
      fun fileLines (file, names) =
        let val first = "# core " ^ file ^ " " ^ Int.toString (List.length names) ^ ":"
        in case names of [] => [first] | _ => wrap (first ^ " ", "#   ", names) end
      val trailer =
        ["#",
         "# primitives " ^ Int.toString (List.length prims),
         "# class pure " ^ Int.toString (count Pure),
         "# class state " ^ Int.toString (count State),
         "# class os " ^ Int.toString (count Os)]
        @ IntMap.foldri arityLine [] arities
        @ List.map groupLine groups
        @ ["# core " ^ Int.toString (StringMap.numItems core) ^ " primitives, by file:"]
        @ List.concat (List.map fileLines uses)
    in
      String.concatWith "\n" (header @ List.map line prims @ trailer) ^ "\n"
    end

  (* ---- the command line ---- *)

  fun main (_ : string, args : string list) : OS.Process.status =
    let
      fun parse (root, check, []) = SOME (root, check)
        | parse (_, check, "--root" :: dir :: rest) = parse (dir, check, rest)
        | parse (root, _, "--check" :: rest) = parse (root, true, rest)
        | parse _ = NONE
    in
      case parse (".", false, args) of
        NONE => (TextIO.output (TextIO.stdErr, usage); OS.Process.failure)
      | SOME (root, check) =>
          let
            val () = Isa.check ([], PrimIsa.primitives)
            val text = census root
            val path = root ^ "/" ^ output
            val same = readFile path = SOME text
            val dir = root ^ "/spec"
            fun isDir () = OS.FileSys.isDir dir handle OS.SysErr _ => false
            fun write () = (if isDir () then () else OS.FileSys.mkDir dir; writeFile (path, text))
          in
            if check then
              if same then
                (println ("spec-prims: " ^ output ^ " is what src/isa gives"); OS.Process.success)
              else
                (eprintln ("spec-prims: " ^ output ^ " is not what src/isa gives; run make spec-prims");
                 OS.Process.failure)
            else
              (if same then () else write (); OS.Process.success)
          end
    end
    handle Isa.Bad msg => (eprintln ("spec-prims: " ^ msg); OS.Process.failure)
         | Missing path => (eprintln ("spec-prims: cannot read " ^ path); OS.Process.failure)
         | IO.Io {name, ...} => (eprintln ("spec-prims: cannot write " ^ name); OS.Process.failure)
         | OS.SysErr (msg, _) => (eprintln ("spec-prims: " ^ msg); OS.Process.failure)
end
