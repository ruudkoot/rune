(* image.sml -- the image of the basis after the library: the static basis,
   the dynamic basis and the state as the oracle has them once lib/basis has
   run through the rules (specmain.sml, --write-image), written to a text
   file that every host reads back to the same objects, so that a program
   starts from the loaded image instead of elaborating the library again
   (docs/plans/specification.md, M7; risk 8).

   The file is lines of words.  A header, then the counters and tables the
   objects refer to (the name counter, the type names with their arity and
   equality attribute, the exception names, the keys of the basic types, the
   overloading classes and their defaults, the literal forms of the types
   the library registered, the primitives the library named, the fixity
   directives in force, the shapes of the signatures declared), then the
   nodes, one per line, numbered from 1 in the order written, each referring
   only to nodes before it, then the roots.  A node is one of
     S <escaped string>                  Str
     I <integer>                         Int
     A <kind> <number>                   Atom
     N <escaped name>                    a constructor name, interned
     C <name id> <node ids ...>          Con
     M                                   the empty map
     T <height> <left> <key> <value> <right>   a map node (0 for an empty side)
   The nodes form a DAG: a map node is written once, by the identity slot it
   carries (term.sml, MT's int ref), and every other node once per distinct
   content (a table keyed by the kind, the name and the ids of the children),
   so that the environments the closures of the dynamic basis share are
   shared in the file as in memory, and a walk never revisits a node.  A
   variable bound to a term is that term; an unbound variable is an error
   (the bases are ground). *)
structure Image =
struct
  open Term

  exception Image of string
  val version = "runespec-image 1"

  fun esc (s : string) = String.toString s
  fun unesc (s : string) = (case String.fromString s of SOME x => x | NONE => raise Image ("bad string " ^ s))

  (* ---- the shapes of signatures (fromast.sml), as one line of words: { t1 t2 ... | sub1 { ... } sub2 { ... } } ---- *)
  fun shapeWords (FromAst.Shape (ts, subs)) : string list =
    "{" :: List.map esc ts @ ["|"] @ List.concat (List.map (fn (n, sh) => esc n :: shapeWords sh) subs) @ ["}"]
  fun parseShape (ws : string list) : FromAst.shape * string list =
    case ws of
      "{" :: rest =>
        let fun tycons (acc, "|" :: r) = (List.rev acc, r)
              | tycons (acc, w :: r) = tycons (unesc w :: acc, r)
              | tycons (_, []) = raise Image "shape"
            val (ts, r) = tycons ([], rest)
            fun subs (acc, "}" :: r) = (List.rev acc, r)
              | subs (acc, n :: r) = let val (sh, r') = parseShape r in subs ((unesc n, sh) :: acc, r') end
              | subs (_, []) = raise Image "shape"
            val (ss, r) = subs ([], r)
        in (FromAst.Shape (ts, ss), r) end
    | _ => raise Image "shape"

  (* beside the three objects the image holds the literal forms of the types the library registered (the key of a type
     |-> "bits N" or "via LONGVID": specmain.sml, literals), the primitives the library named (Basis.withPrims has them in
     the bases) and the fixity directives in force *)

  (* ---- writing ---- *)
  fun write (path : string, static : term, dynamic : term, state : term, ops : term, literals : (string * string) list, prims : string list, fix : Fixity.env, finals : string list) : int =
    let
      val out = TextIO.openOut path
      fun line s = TextIO.output (out, s ^ "\n")
      val next = ref 0
      val memo : int StringMap.map ref = ref StringMap.empty
      val names : int StringMap.map ref = ref StringMap.empty
      fun emit (s : string) : int = (next := !next + 1; line s; !next)
      fun nameId (n : string) : int =
        (case StringMap.find (!names, n) of
           SOME i => i
         | NONE => let val i = emit ("N " ^ esc n) in names := StringMap.insert (!names, n, i); i end)
      fun shared (key : string, mk : unit -> string) : int =
        (case StringMap.find (!memo, key) of
           SOME i => i
         | NONE => let val i = emit (mk ()) in memo := StringMap.insert (!memo, key, i); i end)
      fun ids xs = String.concatWith " " (List.map Int.toString xs)
      fun node (t : term) : int =
        case t of
          Var (ref (Bound t')) => node t'
        | Var _ => raise Image "the basis holds an unbound variable"
        | Str s => shared ("S" ^ s, fn () => "S " ^ esc s)
        | Int n => shared ("I" ^ IntInf.toString n, fn () => "I " ^ IntInf.toString n)
        | Atom (k, i) => shared ("A" ^ k ^ Int.toString i, fn () => "A " ^ k ^ " " ^ Int.toString i)
        | Map m => tmap m
        | Con (f, xs) =>
            let val ni = nameId f
                val ks = List.map node xs
            in shared ("C" ^ Int.toString ni ^ "|" ^ ids ks, fn () => "C " ^ Int.toString ni ^ (case ks of [] => "" | _ => " " ^ ids ks)) end
      and tmap (m : tmap) : int =
        case m of
          ME => shared ("M", fn () => "M")
        | MT (h, l, k, v, r, slot) =>
            if !slot > 0 then !slot
            else let val li = (case l of ME => 0 | _ => tmap l)
                     val ki = node k
                     val vi = node v
                     val ri = (case r of ME => 0 | _ => tmap r)
                     val i = emit ("T " ^ ids [h, li, ki, vi, ri])
                 in slot := i; i end
      val _ = line version
      val _ = line ("counter " ^ Int.toString (!counter))
      val _ = line ("tyvar-counter " ^ Int.toString (!Builtins.tyvarCounter))
      val _ = line ("skolems " ^ Int.toString (!Modules.skolems))
      val _ = line ("sel-counter " ^ Int.toString (!FromAst.selCounter))
      val _ = List.app (fn i => let val (n, a, e) = tyNameInfo i in line ("tyname " ^ Int.toString i ^ " " ^ Int.toString a ^ " " ^ (if e then "1" else "0") ^ " " ^ esc n) end) (List.rev (!tynameIds))
      val _ = List.app (fn (i, n) => line ("exname " ^ Int.toString i ^ " " ^ esc n)) (List.rev (!exnames))
      val _ = List.app (fn (n, e) => (case deref e of Atom (_, i) => line ("basic-exname " ^ Int.toString i ^ " " ^ esc n) | _ => ())) (List.rev (!Builtins.basicExNames))
      val _ = List.app (fn (i, k) => line ("basic-key " ^ Int.toString i ^ " " ^ esc k)) (List.rev (!basicKeys))
      val _ = List.app (fn (c, def) => line ("class " ^ esc c ^ (case def of Builtins.Basic ks => " basic" ^ String.concat (List.map (fn k => " " ^ esc k) ks)
                                                                           | Builtins.Composite ps => " composite" ^ String.concat (List.map (fn p => " " ^ esc p) ps)))) (!Builtins.classDefs)
      val _ = List.app (fn (c, k) => line ("default " ^ esc c ^ " " ^ esc k)) (!Builtins.classDefaults)
      val _ = List.app (fn (k, form) => line ("literal " ^ esc k ^ " " ^ form)) literals
      val _ = List.app (fn p => line ("prim " ^ esc p)) (List.rev prims)
      val _ = List.app (fn f => line ("final " ^ esc f)) finals
      val _ = List.app (fn (n, f) => line ("fixity " ^ esc n ^ " " ^ (case f of Fixity.Nonfix => "nonfix" | Fixity.Infix d => "infix " ^ Int.toString d | Fixity.Infixr d => "infixr " ^ Int.toString d))) (List.rev (#list fix))
      val _ = List.app (fn (n, sh) => line ("shape " ^ esc n ^ " " ^ String.concatWith " " (shapeWords sh))) (List.rev (!FromAst.sigTable))
      val _ = line "nodes"
      val rs = node static
      val rd = node dynamic
      val rst = node state
      val rops = node ops
      val _ = line ("root " ^ ids [rs, rd, rst, rops])
      val _ = TextIO.closeOut out
    in !next end

  (* ---- reading: the file in one pass; the tables are replaced, the counters restored, the objects returned ---- *)
  fun words (l : string) = String.tokens (fn c => c = #" ") l
  fun int s = (case Int.fromString s of SOME n => n | NONE => raise Image ("bad number " ^ s))
  fun read (path : string) : {static : term, dynamic : term, state : term, ops : term, literals : (string * string) list, prims : string list, fix : Fixity.env, finals : string list} =
    let
      val ins = TextIO.openIn path handle IO.Io _ => raise Image ("cannot read " ^ path)
      val text = TextIO.inputAll ins before TextIO.closeIn ins
      val lines = String.fields (fn c => c = #"\n") text
      val _ = (case lines of v :: _ => if v = version then () else raise Image ("not a basis image (" ^ v ^ ")") | [] => raise Image "empty image")
      (* the header: up to the line `nodes` *)
      val literals = ref [] val prims = ref [] val fixes = ref [] val shapes = ref [] val finals = ref []
      val tynameLines = ref [] val exnameLines = ref [] val basicEx = ref [] val keys = ref [] val classes = ref [] val defaults = ref []
      fun header [] = raise Image "no nodes"
        | header (l :: rest) =
            (case words l of
               ["nodes"] => rest
             | ["counter", n] => (counter := int n; header rest)
             | ["tyvar-counter", n] => (Builtins.tyvarCounter := int n; header rest)
             | ["skolems", n] => (Modules.skolems := int n; header rest)
             | ["sel-counter", n] => (FromAst.selCounter := int n; header rest)
             | "tyname" :: i :: a :: e :: n => (tynameLines := (int i, (unesc (String.concatWith " " n), int a, e = "1")) :: !tynameLines; header rest)
             | "exname" :: i :: n => (exnameLines := (int i, unesc (String.concatWith " " n)) :: !exnameLines; header rest)
             | "basic-exname" :: i :: n => (basicEx := (unesc (String.concatWith " " n), Atom ("en", int i)) :: !basicEx; header rest)
             | ["basic-key", i, k] => (keys := (int i, unesc k) :: !keys; header rest)
             | "class" :: c :: "basic" :: ks => (classes := (unesc c, Builtins.Basic (List.map unesc ks)) :: !classes; header rest)
             | "class" :: c :: "composite" :: ps => (classes := (unesc c, Builtins.Composite (List.map unesc ps)) :: !classes; header rest)
             | ["default", c, k] => (defaults := (unesc c, unesc k) :: !defaults; header rest)
             | "literal" :: k :: form => (literals := (unesc k, String.concatWith " " form) :: !literals; header rest)
             | ["prim", p] => (prims := unesc p :: !prims; header rest)
             | ["final", f] => (finals := unesc f :: !finals; header rest)
             | ["fixity", n, "nonfix"] => (fixes := (unesc n, Fixity.Nonfix) :: !fixes; header rest)
             | ["fixity", n, "infix", d] => (fixes := (unesc n, Fixity.Infix (int d)) :: !fixes; header rest)
             | ["fixity", n, "infixr", d] => (fixes := (unesc n, Fixity.Infixr (int d)) :: !fixes; header rest)
             | "shape" :: n :: sh => (shapes := (unesc n, #1 (parseShape sh)) :: !shapes; header rest)
             | [] => header rest
             | _ => if l = version then header rest else raise Image ("bad header line: " ^ l))
      val body = header lines
      (* the tables: the image's replace the engine's, which must agree on what both have (the basic type names) *)
      val _ = List.app (fn (i, k) => case List.find (fn (j, _) => j = i) (!basicKeys) of
                                       SOME (_, k') => if k = k' then () else raise Image "the image was written with other basic types"
                                     | NONE => raise Image "the image was written with other basic types") (!keys)
      val _ = List.app (fn (i, info) => (case IntTable.find (tynameTable, i) of
                                           SOME _ => IntTable.insert (tynameTable, i, info)
                                         | NONE => addTyName (i, info))) (List.rev (!tynameLines))
      val _ = (exnames := []; List.app (fn (i, n) => nameExName (Atom ("en", i), n)) (List.rev (!exnameLines)))
      val _ = Builtins.basicExNames := List.rev (!basicEx)
      val _ = Builtins.classDefs := List.rev (!classes)
      val _ = Builtins.classDefaults := List.rev (!defaults)
      val _ = FromAst.sigTable := !shapes
      val fix = Fixity.extend ({list = [], table = StringMap.empty}, !fixes)     (* newest first, as the parser keeps them *)
      (* the nodes *)
      val count = List.length body
      val nodes : term array = Array.array (count + 1, Str "")
      val names : string array = Array.array (count + 1, "")
      fun at i = if i = 0 then raise Image "node 0" else Array.sub (nodes, i)
      fun mapAt i = if i = 0 then ME else (case Array.sub (nodes, i) of Map m => m | _ => raise Image "not a map node")
      val roots = ref NONE
      fun fill (_, []) = ()
        | fill (i, l :: rest) =
            (case words l of
               [] => fill (i, rest)
             | "root" :: rs => (roots := SOME (List.map int rs); fill (i, rest))
             | ws =>
                 (Array.update (nodes, i,
                    case ws of
                      "S" :: s => Str (unesc (String.concatWith " " s))
                    | ["I", n] => Int (valOf (IntInf.fromString n))
                    | ["A", k, n] => Atom (k, int n)
                    | "N" :: n => (Array.update (names, i, unesc (String.concatWith " " n)); Str "")
                    | "C" :: n :: ks => Con (Array.sub (names, int n), List.map (fn k => at (int k)) ks)
                    | ["M"] => Map ME
                    | ["T", h, l, k, v, r] => Map (MT (int h, mapAt (int l), at (int k), at (int v), mapAt (int r), ref 0))
                    | _ => raise Image ("bad node line: " ^ l));
                  fill (i + 1, rest)))
      val _ = fill (1, body)
    in
      case !roots of
        SOME [rs, rd, rst, rops] => {static = at rs, dynamic = at rd, state = at rst, ops = at rops, literals = List.rev (!literals), prims = List.rev (!prims), fix = fix, finals = List.rev (!finals)}
      | _ => raise Image "no roots"
    end
end
