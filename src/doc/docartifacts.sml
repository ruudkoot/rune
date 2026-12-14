(* Extensible code-generated documentation artifacts (docs/plans/docs/images.md,
   D2, M3). Defines the typed artifact registry, canonical asset IDs and
   relative paths, deterministic Pickle.hash source digests, AST determinism
   and purity lint, and batched SML + .build program codegen without linking
   lib/svg, lib/draw, lib/font, lib/plot, or lib/image into runedoc.rbc. *)
structure DocArtifacts =
struct
  structure I = DocIR
  structure T = DocText

  datatype kind = datatype T.artifact_kind

  type spec = {
    kind : kind,
    kindName : string,
    keyword : string,
    expectedType : string,
    elabLibraries : string list,
    runLibraries : string list,
    subdir : string,
    extension : string,
    maxBytes : int,
    renderProfileVersion : string
  }

  val maxSvgBytes : int = 131072
  val renderProfileVersion : string = "static-svg11-v1"

  fun specOf (k : kind) : spec =
    case k of
      DrawSvg =>
        {kind = DrawSvg,
         kindName = "draw-svg",
         keyword = "Figure",
         expectedType = "Draw.scene",
         elabLibraries = ["draw"],
         runLibraries = ["draw", "svg"],
         subdir = "fig",
         extension = ".svg",
         maxBytes = maxSvgBytes,
         renderProfileVersion = renderProfileVersion}

  type artifact = {
    id : string,
    kind : kind,
    page : string,
    anchor : string,
    path : string,
    alt : string,
    caption : T.inline list,
    slug : string option,
    code : string,
    codeDisplay : string,
    opens : string list,
    sourceHash : string,
    span : Source.span
  }

  fun canonicalCode (code : string) : string = T.trim code

  fun computeSourceHash {kind : kind, id : string, opens : string list, code : string, depFingerprint : string} : string =
    let
      val sp = specOf kind
      val w = Pickle.writer ()
    in
      Pickle.string (w, "fig-v1");
      Pickle.string (w, #kindName sp);
      Pickle.string (w, id);
      Pickle.list Pickle.string (w, opens);
      Pickle.string (w, canonicalCode code);
      Pickle.string (w, #renderProfileVersion sp);
      Pickle.string (w, depFingerprint);
      Pickle.hash (Pickle.contents w)
    end

  fun isSafeId (id : string) : bool =
    id <> "" andalso id <> "." andalso id <> ".."
    andalso not (String.isSubstring ".." id)
    andalso not (CharVector.exists (fn c => c = #"/" orelse c = #"\\" orelse c = #"\000" orelse Char.isSpace c) id)

  fun prefixes ([], _) = []
    | prefixes (p :: ps, sofar) = (sofar ^ "." ^ p) :: prefixes (ps, sofar ^ "." ^ p)

  fun opensFor (base : string option, path : string list) : string list =
    case base of
      NONE => []
    | SOME s => s :: prefixes (path, s)

  (* Quick pre-check before computing depFingerprint so 0-artifact libraries
     pay zero I/O cost. *)
  fun hasAny {sigs : I.signatureRecord list, structs : {name : string, doc : I.doc} list} : bool =
    let
      fun inDoc doc = List.exists (fn T.Artifact _ => true | _ => false) doc
      fun inItems items =
        List.exists (fn I.Prose doc => inDoc doc
                      | I.Item (I.Entry e) =>
                          inDoc (#doc e) orelse (case #body e of SOME inner => inItems inner | NONE => false)
                      | _ => false) items
    in
      List.exists (fn s : I.signatureRecord => inDoc (#doc s) orelse inItems (#body s)) sigs
      orelse List.exists (fn {doc, ...} => inDoc doc) structs
    end

  fun readTextOpt (path : string) : string option =
    let val ins = TextIO.openIn path
    in SOME (TextIO.inputAll ins before TextIO.closeIn ins) end
    handle IO.Io _ => NONE

  (* Deterministic content fingerprint over the library's and graphics stack's
     source files so edits to plot/draw/svg/font invalidate sourceHash. *)
  fun depFingerprint {libDir : string option, dir : string, runLibraries : string list} : string =
    let
      fun canon p = OS.Path.mkCanonical p
      fun addUnique (x, acc) = if List.exists (fn y => canon y = canon x) acc then acc else acc @ [x]
      val libDirs =
        case libDir of
          NONE => [dir]
        | SOME root =>
            let
              val reqs = #libraries (LibraryIndex.index {root = root, dir = dir})
              val deps = LibraryIndex.libraries (root, reqs @ runLibraries)
            in
              List.foldl addUnique [] (deps @ [dir])
            end
      fun libLabel d =
        case libDir of
          NONE => OS.Path.file d
        | SOME root =>
            let
              val cr = canon root ^ "/"
              val cd = canon d
            in
              if String.isPrefix cr cd then String.extract (cd, String.size cr, NONE)
              else OS.Path.file cd
            end
      val h = Pickle.hasher ()
      fun feedFile (label, rel, full) =
        case readTextOpt full of
          NONE => ()
        | SOME bytes =>
            (Pickle.feed (h, label); Pickle.feed (h, "\000");
             Pickle.feed (h, rel); Pickle.feed (h, "\000");
             Pickle.feed (h, Int.toString (String.size bytes)); Pickle.feed (h, "\000");
             Pickle.feed (h, bytes); Pickle.feed (h, "\000"))
      fun sortStrings (xs : string list) =
        let
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (x :: xs, y :: ys) = if y < x then y :: merge (x :: xs, ys) else x :: merge (xs, y :: ys)
          fun split (xs, a, b) = case xs of [] => (a, b) | x :: r => split (r, x :: b, a)
          fun go [] = [] | go [x] = [x] | go xs = let val (a, b) = split (xs, [], []) in merge (go (List.rev a), go (List.rev b)) end
        in go xs end
      fun hashLib d =
        let
          val label = libLabel d
          val root = getOpt (libDir, OS.Path.dir d)
          val entries = LibraryIndex.entries {root = root, dir = d}
          val files = sortStrings (List.map #file entries)
        in
          feedFile (label, "library.build", d ^ "/library.build");
          List.app (fn f => feedFile (label, f, d ^ "/" ^ f)) files
        end
    in
      List.app hashLib libDirs;
      Pickle.finish h
    end

  fun extract {sigs : I.signatureRecord list,
               structs : {name : string, doc : I.doc} list,
               structureOf : string -> string option,
               depFingerprint : string} : artifact list =
    let
      val acc : artifact list ref = ref []
      fun emit {kind, id, page, anchor, caption, slug, codeDisplay, opens, span} =
        let
          val sp = specOf kind
          val () =
            if isSafeId id then ()
            else DocDiag.error (span, "figure id `" ^ id ^ "` is not a safe POSIX filename")
          val path = #subdir sp ^ "/" ^ id ^ #extension sp
          val code = canonicalCode codeDisplay
          val sourceHash = computeSourceHash {kind = kind, id = id, opens = opens, code = code, depFingerprint = depFingerprint}
        in
          acc :=
            {id = id,
             kind = kind,
             page = page,
             anchor = anchor,
             path = path,
             alt = T.plain caption,
             caption = caption,
             slug = slug,
             code = code,
             codeDisplay = codeDisplay,
             opens = opens,
             sourceHash = sourceHash,
             span = span} :: !acc
        end
      fun slugSuffix slug = case slug of SOME s => "-" ^ s | NONE => ""
      fun fromDoc (idPrefix, page, anchor, opens) (doc : I.doc) =
        List.app (fn T.Artifact {kind, slug, caption, code, span} =>
                      emit {kind = kind,
                            id = idPrefix ^ slugSuffix slug,
                            page = page,
                            anchor = anchor,
                            caption = caption,
                            slug = slug,
                            codeDisplay = code,
                            opens = opens,
                            span = span}
                   | _ => ())
                 doc
      fun fromSig (s : I.signatureRecord) =
        let
          val sigName = #name s
          val page = "sig/" ^ sigName ^ ".md"
          val baseStr = structureOf sigName
          val proseIdx = ref 0
          fun walkItems items =
            List.app (fn I.Section _ => ()
                       | I.Prose doc =>
                           (proseIdx := !proseIdx + 1;
                            let val a = "prose-" ^ Int.toString (!proseIdx)
                            in fromDoc (sigName ^ "-" ^ a, page, a, opensFor (baseStr, [])) doc end)
                       | I.Item (I.Entry e) =>
                           if #kind e = I.Include orelse #kind e = I.Sharing then ()
                           else
                             let
                               val a = DocAnchor.anchor {bound = I.BEntry (#kind e), path = #path e, name = #name e}
                             in
                               fromDoc (sigName ^ "-" ^ a, page, a, opensFor (baseStr, #path e)) (#doc e);
                               case #body e of
                                 SOME inner => walkItems inner
                               | NONE => ()
                             end)
                     items
        in
          fromDoc (sigName ^ "-overview", page, "overview", opensFor (baseStr, [])) (#doc s);
          walkItems (#body s)
        end
      fun fromStruct {name : string, doc : I.doc} =
        let
          val id = "str-" ^ name
        in
          fromDoc (id, "str/" ^ name ^ ".md", id, [name]) doc
        end
      val () = List.app fromSig sigs
      val () = List.app fromStruct structs
      val raw = List.rev (!acc)
      (* Enforce case-insensitive uniqueness of IDs and paths *)
      val () =
        ignore
          (List.foldl
             (fn (a : artifact, (seenIds, seenPaths)) =>
                let
                  val idKey = String.map Char.toLower (#id a)
                  val pathKey = String.map Char.toLower (#path a)
                  val seenIds' =
                    if StringMap.member (seenIds, idKey) then
                      (DocDiag.error (#span a, "duplicate figure asset id `" ^ #id a ^ "` (or case-insensitive collision)");
                       seenIds)
                    else StringMap.insert (seenIds, idKey, ())
                  val seenPaths' =
                    if StringMap.member (seenPaths, pathKey) then
                      (DocDiag.error (#span a, "duplicate figure asset path `" ^ #path a ^ "` (or case-insensitive collision)");
                       seenPaths)
                    else StringMap.insert (seenPaths, pathKey, ())
                in
                  (seenIds', seenPaths')
                end)
             (StringMap.empty, StringMap.empty)
             raw)
    in
      raw
    end

  fun distinctStrings (xs : string list) : string list =
    List.foldl (fn (x, acc) => if List.exists (fn y => y = x) acc then acc else acc @ [x]) [] xs

  fun requiredElabLibraries (arts : artifact list) : string list =
    distinctStrings (List.concat (List.map (fn a => #elabLibraries (specOf (#kind a))) arts))

  fun requiredRunLibraries (arts : artifact list) : string list =
    distinctStrings (List.concat (List.map (fn a => #runLibraries (specOf (#kind a))) arts))

  (* ---- AST determinism and purity lint ---- *)

  val forbiddenExact : (string list * string * string) list =
    [(["FontBook"], "withSystemFonts", "FontBook.withSystemFonts"),
     (["FontBook"], "addDirectory", "FontBook.addDirectory"),
     (["Random"], "fromEntropy", "Random.fromEntropy"),
     (["Time"], "now", "Time.now"),
     (["Date"], "fromTimeLocal", "Date.fromTimeLocal"),
     (["OS", "Process"], "getEnv", "OS.Process.getEnv"),
     (["OS", "Process"], "system", "OS.Process.system"),
     (["OS", "Process"], "exit", "OS.Process.exit"),
     (["OS", "Process"], "terminate", "OS.Process.terminate"),
     (["OS", "Process"], "atExit", "OS.Process.atExit")]

  val forbiddenModules : (string list * string) list =
    [(["OS", "FileSys"], "OS.FileSys"),
     (["OS", "IO"], "OS.IO"),
     (["Posix"], "Posix"),
     (["TextIO"], "TextIO"),
     (["BinIO"], "BinIO"),
     (["Socket"], "Socket"),
     (["Subprocess"], "Subprocess"),
     (["CommandLine"], "CommandLine")]

  fun listPrefix ([], _) = true
    | listPrefix (x :: xs, y :: ys) = x = y andalso listPrefix (xs, ys)
    | listPrefix _ = false

  fun forbiddenStamps (env : Env.env) : string IntMap.map =
    let
      fun addExact ((path, name, label), m) =
        case Env.findVal (env, (path, name)) of
          SOME (Env.Val {stamp, ...}) => IntMap.insert (m, stamp, label)
        | SOME (Env.Prim {name = _, ...}) => m
        | _ => m
      fun addStr (prefix, Env.Env {vals, strs, ...}, m) =
        let
          val m' =
            StringMap.foldli
              (fn (name, v, m) =>
                 case v of
                   Env.Val {stamp, ...} => IntMap.insert (m, stamp, prefix ^ "." ^ name)
                 | _ => m)
              m vals
        in
          StringMap.foldli
            (fn (name, sub, m) => addStr (prefix ^ "." ^ name, sub, m))
            m' strs
        end
      val m0 = List.foldl addExact IntMap.empty forbiddenExact
    in
      List.foldl
        (fn ((path, label), m) =>
           case Env.findStr (env, path) of
             SOME strEnv => addStr (label, strEnv, m)
           | NONE => m)
        m0 forbiddenModules
    end

  fun checkLongidSyntactic (opens : string list list) (path : string list, name : string) : string option =
    let
      fun matchExact (p, n) =
        case List.find (fn (fp, fn', _) => fp = p andalso fn' = n) forbiddenExact of
          SOME (_, _, label) => SOME label
        | NONE => NONE
      fun matchMod (p, n) =
        case List.find (fn (mp, _) => listPrefix (mp, p)) forbiddenModules of
          SOME _ => SOME (Ast.longidToString (p, n))
        | NONE => NONE
      fun direct (p, n) =
        case matchExact (p, n) of
          SOME lbl => SOME lbl
        | NONE => matchMod (p, n)
    in
      case direct (path, name) of
        SOME lbl => SOME lbl
      | NONE =>
          if List.null path then
            List.foldl (fn (opPath, found) =>
                          case found of SOME _ => found | NONE => direct (opPath, name))
                       NONE opens
          else NONE
    end

  fun walkExp (envOpt : Env.env option, stamps : string IntMap.map) (opens : string list list) (e : Ast.exp) (acc : string list) : string list =
    let
      fun add (lbl, acc) = if List.exists (fn x => x = lbl) acc then acc else acc @ [lbl]
      fun exp opens e acc = walkExp (envOpt, stamps) opens e acc
      fun dec opens d acc = walkDec (envOpt, stamps) opens d acc
    in
      case e of
        Ast.EScon _ => acc
      | Ast.ESelect _ => acc
      | Ast.EVar (longid, slot, _, _) =>
          (case !slot of
             SOME (Ast.VGlobal (stamp, _)) =>
               (case IntMap.find (stamps, stamp) of
                  SOME lbl => add (lbl, acc)
                | NONE => acc)
           | SOME _ => acc
           | NONE =>
               (case checkLongidSyntactic opens longid of
                  SOME lbl => add (lbl, acc)
                | NONE => acc))
      | Ast.EPrim (n, _, _, _, _) => add ("_prim \"" ^ n ^ "\"", acc)
      | Ast.ERecord (fields, _, _) => List.foldl (fn ((_, e', _), a) => exp opens e' a) acc fields
      | Ast.ETuple (es, _, _) => List.foldl (fn (e', a) => exp opens e' a) acc es
      | Ast.EList (es, _, _, _) => List.foldl (fn (e', a) => exp opens e' a) acc es
      | Ast.ESeq (es, _, _) => List.foldl (fn (e', a) => exp opens e' a) acc es
      | Ast.ELet (ds, body, _, _) =>
          let val (opens', acc') = List.foldl (fn (d, (ops, a)) => dec ops d a) (opens, acc) ds
          in exp opens' body acc' end
      | Ast.EApp (f, a, _, _) => exp opens a (exp opens f acc)
      | Ast.ETyped (e', _, _, _) => exp opens e' acc
      | Ast.EAndalso (a, b, _, _) => exp opens b (exp opens a acc)
      | Ast.EOrelse (a, b, _, _) => exp opens b (exp opens a acc)
      | Ast.EHandle (e', mrules, _, _) =>
          List.foldl (fn ((_, body), a) => exp opens body a) (exp opens e' acc) mrules
      | Ast.ERaise (e', _, _) => exp opens e' acc
      | Ast.EIf (a, b, c, _, _) => exp opens c (exp opens b (exp opens a acc))
      | Ast.EWhile (a, b, _, _) => exp opens b (exp opens a acc)
      | Ast.ECase (e', mrules, _, _) =>
          List.foldl (fn ((_, body), a) => exp opens body a) (exp opens e' acc) mrules
      | Ast.EFn (mrules, _, _, _) =>
          List.foldl (fn ((_, body), a) => exp opens body a) acc mrules
      | Ast.ERelation (es, _, _, _, _) => List.foldl (fn (e', a) => exp opens e' a) acc es
      | Ast.ERelSelect (e', p, _, _, _, _) => exp opens p (exp opens e' acc)
      | Ast.ERelProject (e', _, _, _, _, _) => exp opens e' acc
      | Ast.ERelExtend (e', fs, _, _, _, _) => List.foldl (fn ((_, x, _), a) => exp opens x a) (exp opens e' acc) fs
      | Ast.ERelRename (e', _, _, _, _) => exp opens e' acc
      | Ast.ERelJoin (k, a, b, _, _, _, _) =>
          let val acc' = exp opens b (exp opens a acc)
          in case k of Ast.JoinTheta p => exp opens p acc' | _ => acc' end
      | Ast.ERelSetOp (_, a, b, _, _, _) => exp opens b (exp opens a acc)
      | Ast.ERelDivide (a, b, _, _, _) => exp opens b (exp opens a acc)
      | Ast.ERelGroupBy (e', _, aggs, _, _, _, _) =>
          List.foldl (fn ((_, Ast.AggExpr x, _), a) => exp opens x a | ((_, _, _), a) => a) (exp opens e' acc) aggs
      | Ast.ERecUpdate (r, _, e', _, _, _) => exp opens e' (exp opens r acc)
      | Ast.ERecExtend (r, _, e', _, _, _) => exp opens e' (exp opens r acc)
      | Ast.ERecRestrict (r, _, _, _, _) => exp opens r acc
      | Ast.ERecMerge (a, b, _, _, _) => exp opens b (exp opens a acc)
      | Ast.EOrdHash _ => acc
    end

  and walkDec (envOpt : Env.env option, stamps : string IntMap.map) (opens : string list list) (d : Ast.dec) (acc : string list)
      : string list list * string list =
    let
      fun exp ops e a = walkExp (envOpt, stamps) ops e a
      fun strexp ops se a = walkStrexp (envOpt, stamps) ops se a
    in
      case d of
        Ast.DVal (_, bs, _, _) => (opens, List.foldl (fn ((_, e), a) => exp opens e a) acc bs)
      | Ast.DValRec (_, bs, _, _) => (opens, List.foldl (fn ((_, e), a) => exp opens e a) acc bs)
      | Ast.DFun (_, fdefs, _, _) =>
          (opens,
           List.foldl (fn ({clauses, ...} : Ast.fundef, a) =>
                         List.foldl (fn ({body, ...} : Ast.clause, a') => exp opens body a') a clauses)
                      acc fdefs)
      | Ast.DAbstype (_, _, ds, _, _) =>
          List.foldl (fn (d', (ops, a)) => walkDec (envOpt, stamps) ops d' a) (opens, acc) ds
      | Ast.DLocal (d1, d2, _, _) =>
          let
            val (opens1, acc1) = List.foldl (fn (d', (ops, a)) => walkDec (envOpt, stamps) ops d' a) (opens, acc) d1
            val (_, acc2) = List.foldl (fn (d', (ops, a)) => walkDec (envOpt, stamps) ops d' a) (opens1, acc1) d2
          in
            (opens, acc2)
          end
      | Ast.DOpen (longids, _, _) =>
          (List.map (fn (p, n) => p @ [n]) longids @ opens, acc)
      | Ast.DStructure (bs, _, _) =>
          (opens, List.foldl (fn ({strexp = se, ...} : Ast.strbind, a) => strexp opens se a) acc bs)
      | Ast.DFunctor (bs, _, _) =>
          (opens, List.foldl (fn ({body, ...} : Ast.funbind, a) => strexp opens body a) acc bs)
      | _ => (opens, acc)
    end

  and walkStrexp (envOpt, stamps) opens se acc =
    case se of
      Ast.StrStruct (ds, _, _) =>
        #2 (List.foldl (fn (d, (ops, a)) => walkDec (envOpt, stamps) ops d a) (opens, acc) ds)
    | Ast.StrAscribe (se', _, _, _, _) => walkStrexp (envOpt, stamps) opens se' acc
    | Ast.StrApp (_, se', _, _) => walkStrexp (envOpt, stamps) opens se' acc
    | Ast.StrLet (ds, se', _, _) =>
        let val (ops', acc') = List.foldl (fn (d, (ops, a)) => walkDec (envOpt, stamps) ops d a) (opens, acc) ds
        in walkStrexp (envOpt, stamps) ops' se' acc' end
    | Ast.StrDynamic _ =>
        let val lbl = "_dynamic"
        in if List.exists (fn x => x = lbl) acc then acc else acc @ [lbl] end
    | Ast.StrExport _ =>
        let val lbl = "_export"
        in if List.exists (fn x => x = lbl) acc then acc else acc @ [lbl] end
    | Ast.StrId _ => acc

  fun lintPurity (e : Ast.exp) : string list =
    walkExp (NONE, IntMap.empty) [] e []

  fun lintPurityWithEnv (env : Env.env) (e : Ast.exp) : string list =
    walkExp (SOME env, forbiddenStamps env) [] e []

  fun lintProgram (prog : Ast.program) : string list =
    #2 (List.foldl (fn (d, (ops, a)) => walkDec (NONE, IntMap.empty) ops d a) ([], []) prog)

  fun lintProgramWithEnv (env : Env.env) (prog : Ast.program) : string list =
    #2 (List.foldl (fn (d, (ops, a)) => walkDec (SOME env, forbiddenStamps env) ops d a) ([], []) prog)

  (* ---- Batched SML + .build program emission ---- *)

  fun smlStr (s : string) : string = "\"" ^ String.toString s ^ "\""

  fun makeDirs (path : string) : unit =
    let
      val parts = List.filter (fn c => c <> "" andalso c <> ".") (String.fields (fn c => c = #"/") path)
      fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false
    in
      ignore
        (List.foldl
           (fn (c, prefix) =>
              let
                val p =
                  if prefix = "" then c
                  else if prefix = "/" then "/" ^ c
                  else prefix ^ "/" ^ c
              in
                (if isDir p then () else OS.FileSys.mkDir p);
                p
              end)
           (if String.isPrefix "/" path then "/" else "")
           parts)
    end

  fun writeFile (path : string, text : string) : unit =
    let
      val dir = OS.Path.dir path
      val () = if dir = "" orelse dir = "." then () else makeDirs dir
      val outs = TextIO.openOut path
    in
      TextIO.output (outs, text);
      TextIO.closeOut outs
    end

  fun sortArtifacts (arts : artifact list) : artifact list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge ((x : artifact) :: xs, (y : artifact) :: ys) =
            if #id y < #id x then y :: merge (x :: xs, ys) else x :: merge (xs, y :: ys)
      fun split (xs, a, b) = case xs of [] => (a, b) | x :: rest => split (rest, x :: b, a)
      fun go [] = [] | go [x] = [x] | go xs = let val (a, b) = split (xs, [], []) in merge (go (List.rev a), go (List.rev b)) end
    in
      go arts
    end

  fun buildPathOf (smlFile : string) : string =
    if String.isSuffix ".sml" smlFile then
      String.substring (smlFile, 0, String.size smlFile - 4) ^ ".build"
    else smlFile ^ ".build"

  fun removeProgram (outFile : string) : unit =
    ((OS.FileSys.remove outFile handle OS.SysErr _ => ());
     (OS.FileSys.remove (buildPathOf outFile) handle OS.SysErr _ => ()))

  type manifest_row = {
    id : string,
    kind : string,
    page : string,
    anchor : string,
    sourceHash : string,
    path : string,
    contentHash : string,
    bytes : int
  }

  val manifestHeader : string =
    "id\tkind\tpage\tanchor\tsource_hash\tpath\tcontent_hash\tbytes\n"

  fun parseManifest (file : string) : manifest_row list =
    case readTextOpt file of
      NONE => []
    | SOME text =>
        let
          val lines = String.fields (fn c => c = #"\n") text
          fun parseLine l =
            if l = "" then NONE
            else
              case String.fields (fn c => c = #"\t") l of
                [id, kind, page, anchor, sh, path, ch, bs] =>
                  if id = "id" then NONE
                  else
                    (case Int.fromString bs of
                       SOME n =>
                         SOME {id = id, kind = kind, page = page, anchor = anchor,
                               sourceHash = sh, path = path, contentHash = ch, bytes = n}
                     | NONE => NONE)
              | _ => NONE
        in
          List.mapPartial parseLine lines
        end

  fun isCachedRow (baseDir : string, rows : manifest_row list) (a : artifact) : bool =
    let
      val sp = specOf (#kind a)
    in
      case List.find (fn (r : manifest_row) =>
                        #id r = #id a
                        andalso #kind r = #kindName sp
                        andalso #sourceHash r = #sourceHash a
                        andalso #path r = #path a) rows of
        NONE => false
      | SOME r =>
          let
            val fullPath = OS.Path.concat (baseDir, #path a)
          in
            case readTextOpt fullPath of
              NONE => false
            | SOME bytes =>
                String.size bytes = #bytes r
                andalso String.size bytes <= #maxBytes sp
                andalso Pickle.hash bytes = #contentHash r
          end
    end

  fun allCached {existingManifest : string, artifacts : artifact list} : bool =
    if List.null artifacts then true
    else
      let
        val baseDir = case OS.Path.dir existingManifest of "" => "." | d => d
        val rows = parseManifest existingManifest
      in
        if List.null rows then false
        else List.all (isCachedRow (baseDir, rows)) artifacts
      end

  fun formatManifestRow (a : artifact, contentHash : string, nbytes : int) : string =
    let
      val sp = specOf (#kind a)
    in
      String.concatWith "\t"
        [#id a, #kindName sp, #page a, #anchor a, #sourceHash a, #path a, contentHash, Int.toString nbytes] ^ "\n"
    end

  fun hasValidManifestHeader (text : string) : bool =
    case String.fields (fn c => c = #"\n") text of
      h :: _ => (h ^ "\n") = manifestHeader
    | [] => false

  (* ---- Pure-SML static SVG 1.1 safety & quality verifier ---- *)

  fun verifyStaticSvg (id : string, svgBytes : string) : string list =
    let
      val n = String.size svgBytes
      val errors : string list ref = ref []
      fun err msg =
        if List.exists (fn e => e = msg) (!errors) then ()
        else errors := msg :: !errors
      fun asciiLower s = String.map Char.toLower s
      fun trim s = T.trim s
      fun startsAt (i, p) =
        i + String.size p <= n andalso String.substring (svgBytes, i, String.size p) = p
      fun findSub (pat, from) =
        let
          val m = String.size pat
          fun go i =
            if i + m > n then NONE
            else if String.substring (svgBytes, i, m) = pat then SOME i
            else go (i + 1)
        in
          go from
        end
      fun parseNumber (s : string) : real option =
        let val t = trim s
        in
          if t = "" then NONE
          else
            case Real.scan Substring.getc (Substring.full t) of
              SOME (x, rest) =>
                if Substring.isEmpty rest andalso Real.isFinite x then SOME x else NONE
            | NONE => NONE
        end
      fun parseLength (s : string) : real option =
        let
          val t = trim s
          val stripped =
            if String.isSuffix "px" t orelse String.isSuffix "pt" t then
              String.substring (t, 0, String.size t - 2)
            else t
        in
          parseNumber stripped
        end
      fun parseViewBox (s : string) : (real * real * real * real) option =
        let
          val toks = String.tokens (fn c => Char.isSpace c orelse c = #",") (trim s)
        in
          case List.mapPartial parseNumber toks of
            [x, y, w, h] =>
              if List.length toks = 4
                 andalso Real.isFinite x andalso Real.isFinite y
                 andalso w > 0.0 andalso w <= 4096.0
                 andalso h > 0.0 andalso h <= 4096.0
              then SOME (x, y, w, h)
              else NONE
          | _ => NONE
        end
      fun isNameChar c =
        Char.isAlphaNum c orelse c = #"_" orelse c = #"-" orelse c = #":" orelse c = #"."
      fun skipWs i =
        if i < n andalso Char.isSpace (String.sub (svgBytes, i)) then skipWs (i + 1) else i
      fun readName i =
        let
          fun go j = if j < n andalso isNameChar (String.sub (svgBytes, j)) then go (j + 1) else j
          val j = go i
        in
          (String.substring (svgBytes, i, j - i), j)
        end
      fun readAttrs (i, acc) =
        let val i = skipWs i
        in
          if i >= n then (List.rev acc, false, i, SOME "unclosed XML tag")
          else if startsAt (i, "/>") then (List.rev acc, true, i + 2, NONE)
          else if String.sub (svgBytes, i) = #">" then (List.rev acc, false, i + 1, NONE)
          else
            let
              val (k, j) = readName i
            in
              if k = "" then (List.rev acc, false, i, SOME "malformed XML attribute")
              else
                let val j = skipWs j
                in
                  if j < n andalso String.sub (svgBytes, j) = #"=" then
                    let
                      val j = skipWs (j + 1)
                    in
                      if j < n andalso (String.sub (svgBytes, j) = #"\"" orelse String.sub (svgBytes, j) = #"'") then
                        let
                          val q = String.sub (svgBytes, j)
                          fun findEnd p =
                            if p >= n then NONE
                            else if String.sub (svgBytes, p) = q then SOME p
                            else findEnd (p + 1)
                        in
                          case findEnd (j + 1) of
                            NONE => (List.rev acc, false, n, SOME "unclosed attribute quote")
                          | SOME endPos =>
                              readAttrs (endPos + 1, (k, String.substring (svgBytes, j + 1, endPos - j - 1)) :: acc)
                        end
                      else (List.rev acc, false, j, SOME ("unquoted attribute value for " ^ k))
                    end
                  else readAttrs (j, (k, "") :: acc)
                end
            end
        end
      fun findAttr (target : string, attrs : (string * string) list) : string option =
        let val t = asciiLower target
        in Option.map #2 (List.find (fn (k, _) => asciiLower k = t) attrs) end
      fun isBase64Char c =
        (c >= #"A" andalso c <= #"Z") orelse (c >= #"a" andalso c <= #"z")
        orelse (c >= #"0" andalso c <= #"9") orelse c = #"+" orelse c = #"/" orelse c = #"="
      fun isSafePngDataUri (v : string) : bool =
        let
          val vl = asciiLower v
          val pfx = "data:image/png;base64,"
        in
          String.isPrefix pfx vl andalso
          let val payload = String.extract (v, String.size pfx, NONE)
          in payload <> "" andalso CharVector.all isBase64Char payload end
        end
      fun isSafeHref (tagLower : string, raw : string) : bool =
        let val v = trim raw
        in
          if v = "" orelse String.isSubstring "&#" v then false
          else if String.isPrefix "#" v then
            String.size v > 1 andalso not (CharVector.exists Char.isSpace v)
          else if tagLower = "image" then isSafePngDataUri v
          else false
        end
      fun checkUrls (ctx : string, raw : string) : unit =
        let
          val low = asciiLower raw
          val m = String.size low
          fun checkFrom i =
            if i + 4 > m then ()
            else if String.substring (low, i, 4) = "url(" then
              let
                fun findClose p =
                  if p >= m then NONE
                  else if String.sub (raw, p) = #")" then SOME p
                  else findClose (p + 1)
              in
                case findClose (i + 4) of
                  NONE => err (ctx ^ " contains unclosed url(...) reference")
                | SOME closePos =>
                    let
                      val inner0 = trim (String.substring (raw, i + 4, closePos - (i + 4)))
                      val inner =
                        if String.size inner0 >= 2
                           andalso ((String.sub (inner0, 0) = #"\"" andalso String.sub (inner0, String.size inner0 - 1) = #"\"")
                                    orelse (String.sub (inner0, 0) = #"'" andalso String.sub (inner0, String.size inner0 - 1) = #"'"))
                        then trim (String.substring (inner0, 1, String.size inner0 - 2))
                        else inner0
                    in
                      if String.isPrefix "#" inner andalso String.size inner > 1
                         andalso not (String.isSubstring "&#" inner)
                      then checkFrom (closePos + 1)
                      else (err (ctx ^ " contains non-local url(...) reference `" ^ inner ^ "`");
                            checkFrom (closePos + 1))
                    end
              end
            else checkFrom (i + 1)
        in
          checkFrom 0
        end
      fun checkTextSafety (ctx : string, raw : string) : unit =
        let val low = asciiLower raw
        in
          if String.isSubstring "@import" low then err (ctx ^ " contains forbidden @import") else ();
          if String.isSubstring "javascript:" low then err (ctx ^ " contains forbidden javascript: URI") else ();
          if String.isSubstring "vbscript:" low then err (ctx ^ " contains forbidden vbscript: URI") else ();
          if String.isSubstring "expression(" low then err (ctx ^ " contains forbidden CSS expression(") else ();
          if String.isSubstring "http://" low then err (ctx ^ " contains forbidden http:// URI") else ();
          if String.isSubstring "https://" low then err (ctx ^ " contains forbidden https:// URI") else ();
          if String.isSubstring "file://" low then err (ctx ^ " contains forbidden file:// URI") else ();
          checkUrls (ctx, raw)
        end
      fun styleProp (propName : string, styleStr : string) : string option =
        let
          val target = asciiLower propName
          val decls = String.fields (fn c => c = #";") styleStr
          fun find [] = NONE
            | find (d :: ds) =
                case String.fields (fn c => c = #":") d of
                  k :: v :: rest =>
                    if asciiLower (trim k) = target then SOME (trim (String.concatWith ":" (v :: rest)))
                    else find ds
                | _ => find ds
        in
          find decls
        end
      fun isOpaqueColor (raw : string) : bool =
        let val v = asciiLower (trim raw)
        in
          if v = "none" orelse v = "transparent" orelse v = "" then false
          else if String.isPrefix "rgba(" v andalso String.isSuffix ")" v then
            let
              val inner = String.substring (v, 5, String.size v - 6)
              val parts = String.fields (fn c => c = #",") inner
            in
              case parts of
                [_, _, _, a] =>
                  (case parseNumber a of SOME av => av >= 0.999 | NONE => false)
              | _ => true
            end
          else if String.isPrefix "#" v then
            let val hex = String.extract (v, 1, NONE)
            in
              if String.size hex = 8 then
                String.extract (hex, 6, NONE) = "ff"
              else if String.size hex = 4 then
                String.extract (hex, 3, NONE) = "f"
              else true
            end
          else true
        end
      fun isOpaqueOpacity (rawOpt : string option) : bool =
        case rawOpt of
          NONE => true
        | SOME s =>
            (case parseNumber s of
               SOME x => x >= 0.999
             | NONE => false)
      fun isOpaqueBgRect (rootBoxOpt : (real * real * real * real) option, attrs : (string * string) list) : bool =
        let
          val styleStr = getOpt (findAttr ("style", attrs), "")
          val fillOpt = case findAttr ("fill", attrs) of SOME f => SOME f | NONE => styleProp ("fill", styleStr)
          val fillOpOpt = case findAttr ("fill-opacity", attrs) of SOME o' => SOME o' | NONE => styleProp ("fill-opacity", styleStr)
          val opOpt = case findAttr ("opacity", attrs) of SOME o' => SOME o' | NONE => styleProp ("opacity", styleStr)
          val dispOpt = case findAttr ("display", attrs) of SOME d => SOME (asciiLower (trim d)) | NONE => Option.map asciiLower (styleProp ("display", styleStr))
          val visOpt = case findAttr ("visibility", attrs) of SOME v => SOME (asciiLower (trim v)) | NONE => Option.map asciiLower (styleProp ("visibility", styleStr))
          val fillOk = case fillOpt of NONE => true | SOME f => isOpaqueColor f
          val opOk = isOpaqueOpacity fillOpOpt andalso isOpaqueOpacity opOpt
          val visOk = dispOpt <> SOME "none" andalso visOpt <> SOME "hidden"
          val coversOk =
            case (rootBoxOpt, findAttr ("width", attrs), findAttr ("height", attrs)) of
              (SOME (vx, vy, vw, vh), SOME ws, SOME hs) =>
                let
                  val xOk = case findAttr ("x", attrs) of
                              NONE => vx <= 0.01
                            | SOME xs => (case parseLength xs of SOME x => x <= vx + 0.01 | NONE => false)
                  val yOk = case findAttr ("y", attrs) of
                              NONE => vy <= 0.01
                            | SOME ys => (case parseLength ys of SOME y => y <= vy + 0.01 | NONE => false)
                  val wOk = trim ws = "100%" orelse (case parseLength ws of SOME w => w >= vw - 0.01 | NONE => false)
                  val hOk = trim hs = "100%" orelse (case parseLength hs of SOME h => h >= vh - 0.01 | NONE => false)
                in
                  xOk andalso yOk andalso wOk andalso hOk
                end
            | (NONE, _, _) => false
            | _ => false
        in
          fillOk andalso opOk andalso visOk andalso coversOk
        end

      val sawRoot = ref false
      val depth = ref 0
      val inStyle = ref false
      val styleStart = ref 0
      val rootBox : (real * real * real * real) option ref = ref NONE
      val sawOpaqueBg = ref false
      val sawFirstDrawable = ref false

      fun checkDim (label : string, vOpt : string option) : unit =
        case vOpt of
          NONE => err ("<svg> missing required `" ^ label ^ "` attribute")
        | SOME s =>
            (case parseLength s of
               SOME x =>
                 if x > 0.0 andalso x <= 4096.0 then ()
                 else err ("<svg> `" ^ label ^ "` (" ^ s ^ ") must be > 0 and <= 4096.0")
             | NONE => err ("<svg> has invalid `" ^ label ^ "` attribute `" ^ s ^ "`"))

      fun checkRootAttrs (attrs : (string * string) list) : unit =
        (case findAttr ("xmlns", attrs) of
           SOME "http://www.w3.org/2000/svg" => ()
         | SOME other => err ("<svg> `xmlns` must be \"http://www.w3.org/2000/svg\", found \"" ^ other ^ "\"")
         | NONE => err "<svg> missing required `xmlns=\"http://www.w3.org/2000/svg\"` attribute";
         checkDim ("width", findAttr ("width", attrs));
         checkDim ("height", findAttr ("height", attrs));
         case findAttr ("viewBox", attrs) of
           NONE => err "<svg> missing required `viewBox` attribute"
         | SOME vb =>
             (case parseViewBox vb of
                SOME box => rootBox := SOME box
              | NONE => err ("<svg> has invalid or oversized `viewBox=\"" ^ vb ^ "\"`")))

      fun checkTagAttrs (tagLower : string, attrs : (string * string) list) : unit =
        List.app
          (fn (k, v) =>
             let val kl = asciiLower k
             in
               if String.isPrefix "on" kl then
                 err ("SVG contains forbidden event attribute `" ^ k ^ "=`")
               else if kl = "href" orelse kl = "xlink:href" then
                 if isSafeHref (tagLower, v) then ()
                 else err ("SVG contains forbidden URI in `" ^ k ^ "` on <" ^ tagLower ^ ">")
               else if kl = "xmlns" orelse String.isPrefix "xmlns:" kl then
                 if kl = "xmlns" andalso v <> "http://www.w3.org/2000/svg" then
                   err ("SVG has unexpected xmlns \"" ^ v ^ "\"")
                 else if kl = "xmlns:xlink" andalso v <> "http://www.w3.org/1999/xlink" then
                   err ("SVG has unexpected xmlns:xlink \"" ^ v ^ "\"")
                 else ()
               else
                 checkTextSafety ("SVG attribute `" ^ k ^ "`", v)
             end)
          attrs

      fun scan i =
        if i >= n then ()
        else
          case findSub ("<", i) of
            NONE =>
              (if !inStyle then checkTextSafety ("SVG <style>", String.extract (svgBytes, !styleStart, NONE)) else ())
          | SOME lt =>
              (if !inStyle then
                 checkTextSafety ("SVG <style>", String.substring (svgBytes, !styleStart, lt - !styleStart))
               else ();
               if startsAt (lt, "<!--") then
                 (case findSub ("-->", lt + 4) of
                    NONE => err "SVG contains unclosed XML comment"
                  | SOME cEnd => scan (cEnd + 3))
               else if startsAt (lt, "<?") then
                 (case findSub ("?>", lt + 2) of
                    NONE => err "SVG contains unclosed processing instruction"
                  | SOME pEnd =>
                      let val pi = asciiLower (String.substring (svgBytes, lt + 2, pEnd - (lt + 2)))
                      in
                        if String.isPrefix "xml-stylesheet" (trim pi) then
                          err "SVG contains forbidden <?xml-stylesheet?> directive"
                        else ();
                        scan (pEnd + 2)
                      end)
               else if startsAt (lt, "<![CDATA[") then
                 (case findSub ("]]>", lt + 9) of
                    NONE => err "SVG contains unclosed CDATA section"
                  | SOME cEnd =>
                      (if !inStyle then
                         checkTextSafety ("SVG <style> CDATA", String.substring (svgBytes, lt + 9, cEnd - (lt + 9)))
                       else ();
                       scan (cEnd + 3)))
               else if startsAt (lt, "<!") then
                 (err "SVG contains forbidden <!DOCTYPE> or declaration";
                  case findSub (">", lt + 2) of
                    NONE => ()
                  | SOME dEnd => scan (dEnd + 1))
               else if startsAt (lt, "</") then
                 let val (tName, j) = readName (lt + 2)
                 in
                   case findSub (">", j) of
                     NONE => err "SVG contains unclosed closing tag"
                   | SOME gEnd =>
                       let val tl = asciiLower tName
                       in
                         if tl = "style" then inStyle := false else ();
                         if !depth > 0 then depth := !depth - 1 else ();
                         scan (gEnd + 1)
                       end
                 end
               else
                 let
                   val (tName, j) = readName (lt + 1)
                 in
                   if tName = "" then err "SVG contains malformed `<` tag"
                   else
                     let
                       val (attrs, selfClosing, nextPos, parseErr) = readAttrs (j, [])
                     in
                       case parseErr of
                         SOME msg => err ("SVG parse error: " ^ msg)
                       | NONE =>
                           let
                             val tl = asciiLower tName
                             val () =
                               if not (!sawRoot) then
                                 (sawRoot := true;
                                  if tl <> "svg" then
                                    err ("SVG root element must be <svg>, found <" ^ tName ^ ">")
                                  else checkRootAttrs attrs)
                               else
                                 (if tl = "script" orelse tl = "foreignobject" orelse tl = "iframe"
                                     orelse tl = "object" orelse tl = "embed"
                                  then err ("SVG contains forbidden <" ^ tName ^ "> element")
                                  else ();
                                  if !depth = 1 then
                                    if tl = "defs" orelse tl = "title" orelse tl = "desc" orelse tl = "metadata" then ()
                                    else
                                      let
                                        val isBgAttr = findAttr ("data-rune-background", attrs) = SOME "true"
                                      in
                                        if tl = "rect" andalso (not (!sawFirstDrawable) orelse isBgAttr)
                                           andalso isOpaqueBgRect (!rootBox, attrs)
                                        then sawOpaqueBg := true
                                        else ();
                                        sawFirstDrawable := true
                                      end
                                  else ())
                             val () = checkTagAttrs (tl, attrs)
                             val () =
                               if not selfClosing then
                                 (depth := !depth + 1;
                                  if tl = "style" then (inStyle := true; styleStart := nextPos) else ())
                               else ()
                           in
                             scan nextPos
                           end
                     end
                 end)
    in
      if n = 0 then ["SVG `" ^ id ^ "` is empty"]
      else if n > maxSvgBytes then
        ["SVG `" ^ id ^ "` size " ^ Int.toString n ^ " bytes exceeds maxSvgBytes (" ^ Int.toString maxSvgBytes ^ ")"]
      else
        (scan 0;
         if not (!sawRoot) then err "missing root <svg> element" else ();
         if !sawRoot andalso not (!sawOpaqueBg) then
           err "SVG lacks an opaque full-canvas background <rect> (`data-rune-background=\"true\"`)"
         else ();
         List.rev (!errors))
    end

  fun loadFromDir {dir : string, artifacts : artifact list} : (string * string) list =
    if List.null artifacts then []
    else
      let
        val manifestPath = OS.Path.concat (dir, "artifacts.tsv")
      in
        case readTextOpt manifestPath of
          NONE =>
            (DocDiag.error (Source.noSpan, "missing rendered artifacts manifest `" ^ manifestPath ^ "`");
             [])
        | SOME text =>
            if not (hasValidManifestHeader text) then
              (DocDiag.error (Source.noSpan, "invalid manifest header in `" ^ manifestPath ^ "`");
               [])
            else
              let
                val rows = parseManifest manifestPath
                val sorted = sortArtifacts artifacts
                val svgFiles : (string * string) list ref = ref []
                val rowLines : string list ref = ref []
                fun checkOne (a : artifact) =
                  let
                    val sp = specOf (#kind a)
                  in
                    case List.find (fn (r : manifest_row) =>
                                      #id r = #id a
                                      andalso #kind r = #kindName sp
                                      andalso #path r = #path a) rows of
                      NONE =>
                        DocDiag.error (#span a, "artifact `" ^ #id a ^ "` is missing from `" ^ manifestPath ^ "`")
                    | SOME r =>
                        if #sourceHash r <> #sourceHash a then
                          DocDiag.error (#span a, "artifact `" ^ #id a ^ "` in `" ^ manifestPath ^ "` is out of date (`source_hash` mismatch)")
                        else
                          let
                            val filePath = OS.Path.concat (dir, #path a)
                          in
                            case readTextOpt filePath of
                              NONE =>
                                DocDiag.error (#span a, "missing rendered artifact file `" ^ filePath ^ "`")
                            | SOME content =>
                                let
                                  val nb = String.size content
                                  val ch = Pickle.hash content
                                in
                                  if nb <> #bytes r then
                                    DocDiag.error (#span a, "artifact `" ^ #id a ^ "` byte count mismatch in `" ^ filePath ^ "`")
                                  else if nb > #maxBytes sp then
                                    DocDiag.error (#span a, "artifact `" ^ #id a ^ "` exceeds maxSvgBytes (" ^ Int.toString nb ^ " > " ^ Int.toString (#maxBytes sp) ^ ")")
                                  else if ch <> #contentHash r then
                                    DocDiag.error (#span a, "artifact `" ^ #id a ^ "` content_hash mismatch in `" ^ filePath ^ "`")
                                  else
                                    case verifyStaticSvg (#id a, content) of
                                      [] =>
                                        (svgFiles := (#path a, content) :: !svgFiles;
                                         rowLines := formatManifestRow (a, ch, nb) :: !rowLines)
                                    | errs =>
                                        List.app (fn msg =>
                                                    DocDiag.error (#span a, "artifact `" ^ #id a ^ "` failed SVG safety check in `" ^ filePath ^ "`: " ^ msg))
                                                 errs
                                end
                          end
                  end
                val () = List.app checkOne sorted
                val manifestText = manifestHeader ^ String.concat (List.rev (!rowLines))
              in
                ("artifacts.tsv", manifestText) :: List.rev (!svgFiles)
              end
      end

  fun resolveLibraries (libDir : string option, library : string, runLibs : string list) : string list =
    let
      val libRef =
        if BasisManifest.isLibraryPath library then
          (OS.FileSys.fullPath library handle OS.SysErr _ => library)
        else library
    in
      case libDir of
        NONE => distinctStrings (libRef :: runLibs)
      | SOME root =>
          let
            val canonRoot = OS.Path.mkCanonical root
            val canonBasis = OS.Path.mkCanonical (root ^ "/basis")
            val libFull =
              if BasisManifest.isLibraryPath library then OS.Path.mkCanonical library
              else OS.Path.mkCanonical (root ^ "/" ^ library)
            val isBasisDoc = libFull = canonBasis
            val topRefs = (if isBasisDoc then [] else [libRef]) @ runLibs
            val closure = LibraryIndex.libraries (root, topRefs)
            val prefix = canonRoot ^ "/"
            fun toWord d =
              let val cd = OS.Path.mkCanonical d
              in
                if cd = canonBasis then NONE
                else if String.isPrefix prefix cd then SOME (String.extract (cd, String.size prefix, NONE))
                else SOME (OS.FileSys.fullPath d handle OS.SysErr _ => d)
              end
          in
            distinctStrings (List.mapPartial toWord closure)
          end
    end

  (* Pure-Basis rx2fw hash helper matching Pickle.hash exactly (32 lowercase hex chars). *)
  val rx2fwRuntimeSource : string =
    "local\n\
    \  val width = Word.wordSize\n\
    \  fun w63 (h, m, l) = Word.orb (Word.orb (Word.<< (Word.fromInt h, 0w42), Word.<< (Word.fromInt m, 0w21)), Word.fromInt l)\n\
    \  fun l63 (h, m, l) = Word64.orb (Word64.orb (Word64.<< (Word64.fromInt h, 0w42), Word64.<< (Word64.fromInt m, 0w21)), Word64.fromInt l)\n\
    \  val p1 = w63 (0x78dde, 0xd8c2f, 0xbca87)\n\
    \  val p2 = w63 (0x10acab, 0x11e93e, 0x14eb4f)\n\
    \  val p3 = w63 (0x59599, 0x1d8cf1, 0x1779f9)\n\
    \  val p4 = w63 (0x17af2, 0x13be15, 0x12ae63)\n\
    \  val m63 = w63 (0x1fffff, 0x1fffff, 0x1fffff)\n\
    \  val l1 = l63 (0x78dde, 0xd8c2f, 0xbca87)\n\
    \  val l2 = l63 (0x10acab, 0x11e93e, 0x14eb4f)\n\
    \  val l3 = l63 (0x59599, 0x1d8cf1, 0x1779f9)\n\
    \  val l4 = l63 (0x17af2, 0x13be15, 0x12ae63)\n\
    \  val lm = l63 (0x1fffff, 0x1fffff, 0x1fffff)\n\
    \  fun hexOf nibble = CharVector.tabulate (16, fn i => String.sub (\"0123456789abcdef\", nibble (60 - 4 * i)))\n\
    \  fun hexWord w = hexOf (fn s => Word.toInt (Word.andb (Word.>> (w, Word.fromInt s), 0wxF)))\n\
    \  fun hexLong w = hexOf (fn s => Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt s), 0wxF)))\n\
    \  fun steps63 s =\n\
    \    let\n\
    \      val len = String.size s\n\
    \      fun byte i = Word.fromInt (Char.ord (String.sub (s, i)))\n\
    \      fun step (a, b, x) =\n\
    \        let val a = a + x * p2 and b = b + x * p4\n\
    \        in (Word.orb (Word.<< (a, 0w31), Word.>> (a, 0w32)) * p1, Word.orb (Word.<< (b, 0w27), Word.>> (b, 0w36)) * p3) end\n\
    \      fun go (i, a, b) =\n\
    \        if i + 7 > len then (i, a, b)\n\
    \        else\n\
    \          let val x = (((((byte (i + 6) * 0w256 + byte (i + 5)) * 0w256 + byte (i + 4)) * 0w256 + byte (i + 3)) * 0w256 + byte (i + 2)) * 0w256 + byte (i + 1)) * 0w256 + byte i\n\
    \              val (a, b) = step (a, b, x)\n\
    \          in go (i + 7, a, b) end\n\
    \      fun tl (i, m, acc) = if m < i then acc else tl (i, m - 1, acc * 0w256 + byte m)\n\
    \      val (i, a, b) = go (0, p1, p3)\n\
    \      val (a, b) = if i < len then step (a, b, tl (i, len - 1, 0w0)) else (a, b)\n\
    \      val (a, b) = step (a, b, Word.fromInt len)\n\
    \      fun ending h = let val h = Word.xorb (h, Word.>> (h, 0w33)) * p2 val h = Word.xorb (h, Word.>> (h, 0w29)) * p3 in Word.xorb (h, Word.>> (h, 0w32)) end\n\
    \    in hexWord (ending a) ^ hexWord (ending b) end\n\
    \  fun stepsWide s =\n\
    \    let\n\
    \      val len = String.size s\n\
    \      fun byte i = Word.fromInt (Char.ord (String.sub (s, i)))\n\
    \      fun step (a, b, x) =\n\
    \        let val a = Word.andb (a + x * p2, m63) and b = Word.andb (b + x * p4, m63)\n\
    \        in (Word.orb (Word.<< (a, 0w31), Word.>> (a, 0w32)) * p1, Word.orb (Word.<< (b, 0w27), Word.>> (b, 0w36)) * p3) end\n\
    \      fun go (i, a, b) =\n\
    \        if i + 7 > len then (i, a, b)\n\
    \        else\n\
    \          let val x = (((((byte (i + 6) * 0w256 + byte (i + 5)) * 0w256 + byte (i + 4)) * 0w256 + byte (i + 3)) * 0w256 + byte (i + 2)) * 0w256 + byte (i + 1)) * 0w256 + byte i\n\
    \              val (a, b) = step (a, b, x)\n\
    \          in go (i + 7, a, b) end\n\
    \      fun tl (i, m, acc) = if m < i then acc else tl (i, m - 1, acc * 0w256 + byte m)\n\
    \      val (i, a, b) = go (0, p1, p3)\n\
    \      val (a, b) = if i < len then step (a, b, tl (i, len - 1, 0w0)) else (a, b)\n\
    \      val (a, b) = step (a, b, Word.fromInt len)\n\
    \      fun ending h =\n\
    \        let val h = Word.andb (h, m63) val h = Word.andb (Word.xorb (h, Word.>> (h, 0w33)) * p2, m63)\n\
    \            val h = Word.andb (Word.xorb (h, Word.>> (h, 0w29)) * p3, m63) in Word.xorb (h, Word.>> (h, 0w32)) end\n\
    \    in hexWord (ending a) ^ hexWord (ending b) end\n\
    \  fun stepsNarrow s =\n\
    \    let\n\
    \      val len = String.size s\n\
    \      fun stepLong (a, b, x) =\n\
    \        let val a = Word64.andb (Word64.+ (a, Word64.* (x, l2)), lm) and b = Word64.andb (Word64.+ (b, Word64.* (x, l4)), lm)\n\
    \        in (Word64.* (Word64.orb (Word64.<< (a, 0w31), Word64.>> (a, 0w32)), l1), Word64.* (Word64.orb (Word64.<< (b, 0w27), Word64.>> (b, 0w36)), l3)) end\n\
    \      fun go (i, a, b, p, k) =\n\
    \        if i = len then (a, b, p, k)\n\
    \        else\n\
    \          let val p = Word64.orb (p, Word64.<< (Word64.fromInt (Char.ord (String.sub (s, i))), Word.fromInt (8 * k)))\n\
    \          in if k = 6 then let val (a, b) = stepLong (a, b, p) in go (i + 1, a, b, 0w0, 0) end else go (i + 1, a, b, p, k + 1) end\n\
    \      val (a, b, p, k) = go (0, l1, l3, 0w0, 0)\n\
    \      val (a, b) = if k > 0 then stepLong (a, b, p) else (a, b)\n\
    \      val (a, b) = stepLong (a, b, Word64.fromInt len)\n\
    \      fun ending h =\n\
    \        let val h = Word64.andb (h, lm) val h = Word64.andb (Word64.* (Word64.xorb (h, Word64.>> (h, 0w33)), l2), lm)\n\
    \            val h = Word64.andb (Word64.* (Word64.xorb (h, Word64.>> (h, 0w29)), l3), lm) in Word64.xorb (h, Word64.>> (h, 0w32)) end\n\
    \    in hexLong (ending a) ^ hexLong (ending b) end\n\
    \in\n\
    \  fun hashBytes s = if width = 63 then steps63 s else if width > 63 then stepsWide s else stepsNarrow s\n\
    \end\n"

  fun renderEntryCode (a : artifact) : string =
    let
      val sp = specOf (#kind a)
      val openExpr =
        case #opens a of
          [] => "((" ^ #code a ^ ") : " ^ #expectedType sp ^ ")"
        | os => "let open " ^ String.concatWith " " os ^ " in ((" ^ #code a ^ ") : " ^ #expectedType sp ^ ") end"
    in
      "  {id = " ^ smlStr (#id a)
      ^ ", kind = " ^ smlStr (#kindName sp)
      ^ ", page = " ^ smlStr (#page a)
      ^ ", anchor = " ^ smlStr (#anchor a)
      ^ ", sourceHash = " ^ smlStr (#sourceHash a)
      ^ ", path = " ^ smlStr (#path a)
      ^ ", maxBytes = " ^ Int.toString (#maxBytes sp)
      ^ ", render = fn () => " ^ openExpr ^ "}"
    end

  fun emitProgram {outFile : string, libDir : string option, library : string, artifacts : artifact list}
      : {smlFile : string, buildFile : string} option =
    if List.null artifacts then NONE
    else
      let
        val sorted = sortArtifacts artifacts
        val runLibs = requiredRunLibraries sorted
        val libs = resolveLibraries (libDir, library, runLibs)
        val buildFile = buildPathOf outFile
        val smlBase = OS.Path.file outFile
        val buildText =
          "(* Generated by runedoc --artifacts-program; do not edit. *)\n"
          ^ "libraries " ^ String.concatWith " " libs ^ " end\n"
          ^ "files\n  " ^ smlBase ^ "\nend\n"
        val smlText =
          "(* Generated by runedoc --artifacts-program for " ^ library ^ "; do not edit. *)\n"
          ^ "fun fail msg =\n"
          ^ "  (TextIO.output (TextIO.stdErr, \"runedoc-artifacts: \" ^ msg ^ \"\\n\");\n"
          ^ "   OS.Process.exit OS.Process.failure)\n\n"
          ^ "fun readFileOpt path =\n"
          ^ "  let val ins = TextIO.openIn path\n"
          ^ "  in SOME (TextIO.inputAll ins before TextIO.closeIn ins) end\n"
          ^ "  handle IO.Io _ => NONE\n\n"
          ^ "fun makeDirs path =\n"
          ^ "  let\n"
          ^ "    val parts = List.filter (fn c => c <> \"\" andalso c <> \".\") (String.fields (fn c => c = #\"/\") path)\n"
          ^ "    fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false\n"
          ^ "  in\n"
          ^ "    ignore (List.foldl (fn (c, prefix) =>\n"
          ^ "      let val p = if prefix = \"\" then c else if prefix = \"/\" then \"/\" ^ c else prefix ^ \"/\" ^ c\n"
          ^ "      in (if isDir p then () else OS.FileSys.mkDir p); p end)\n"
          ^ "      (if String.isPrefix \"/\" path then \"/\" else \"\") parts)\n"
          ^ "  end\n\n"
          ^ "fun writeFileIfChanged (path, text) =\n"
          ^ "  let val dir = OS.Path.dir path\n"
          ^ "  in\n"
          ^ "    if dir = \"\" orelse dir = \".\" then () else makeDirs dir;\n"
          ^ "    if readFileOpt path = SOME text then ()\n"
          ^ "    else let val outs = TextIO.openOut path in TextIO.output (outs, text); TextIO.closeOut outs end\n"
          ^ "  end\n\n"
          ^ rx2fwRuntimeSource ^ "\n"
          ^ "type manifest_row = {id : string, kind : string, sourceHash : string, path : string, contentHash : string, bytes : int}\n\n"
          ^ "fun parseManifest (file : string) : manifest_row list =\n"
          ^ "  case readFileOpt file of\n"
          ^ "    NONE => []\n"
          ^ "  | SOME text =>\n"
          ^ "      let\n"
          ^ "        val lines = String.fields (fn c => c = #\"\\n\") text\n"
          ^ "        fun parseLine l =\n"
          ^ "          case String.fields (fn c => c = #\"\\t\") l of\n"
          ^ "            [id, kind, _, _, sh, path, ch, bs] =>\n"
          ^ "              if id = \"id\" then NONE\n"
          ^ "              else (case Int.fromString bs of\n"
          ^ "                      SOME n => SOME {id = id, kind = kind, sourceHash = sh, path = path, contentHash = ch, bytes = n}\n"
          ^ "                    | NONE => NONE)\n"
          ^ "          | _ => NONE\n"
          ^ "      in List.mapPartial parseLine lines end\n\n"
          ^ "val writeCfg : Svg.write_config =\n"
          ^ "  {profile = Svg.Svg1_1,\n"
          ^ "   precision = 2,\n"
          ^ "   writeXmlDecl = false,\n"
          ^ "   pretty = false,\n"
          ^ "   prettyWidth = 80,\n"
          ^ "   compactPaths = true,\n"
          ^ "   gzipLevel = #gzipLevel Svg.defaultWriteConfig}\n\n"
          ^ "fun renderOne (outDir : string, existingDir : string option, existing : manifest_row list)\n"
          ^ "              ({id, kind, page, anchor, sourceHash, path, maxBytes, render}\n"
          ^ "                 : {id : string, kind : string, page : string, anchor : string, sourceHash : string, path : string, maxBytes : int, render : unit -> Draw.scene}) : string =\n"
          ^ "  let\n"
          ^ "    fun tryReuse () =\n"
          ^ "      case List.find (fn (r : manifest_row) => #id r = id andalso #kind r = kind andalso #sourceHash r = sourceHash andalso #path r = path) existing of\n"
          ^ "        NONE => NONE\n"
          ^ "      | SOME r =>\n"
          ^ "          let\n"
          ^ "            val srcPath = case existingDir of SOME d => if d = \"\" then path else d ^ \"/\" ^ path | NONE => outDir ^ \"/\" ^ path\n"
          ^ "          in\n"
          ^ "            case readFileOpt srcPath of\n"
          ^ "              NONE => NONE\n"
          ^ "            | SOME bytes =>\n"
          ^ "                if String.size bytes = #bytes r andalso String.size bytes <= maxBytes andalso hashBytes bytes = #contentHash r\n"
          ^ "                then (writeFileIfChanged (outDir ^ \"/\" ^ path, bytes); SOME (#contentHash r, #bytes r))\n"
          ^ "                else NONE\n"
          ^ "          end\n"
          ^ "    val (contentHash, nbytes) =\n"
          ^ "      case tryReuse () of\n"
          ^ "        SOME res => res\n"
          ^ "      | NONE =>\n"
          ^ "          let\n"
          ^ "            val sc = render () handle ex => fail (id ^ \": evaluation raised \" ^ exnName ex ^ \": \" ^ exnMessage ex)\n"
          ^ "            val w = #widthPt sc\n"
          ^ "            val h = #heightPt sc\n"
          ^ "            val () =\n"
          ^ "              if Real.isFinite w andalso Real.isFinite h andalso w > 0.0 andalso h > 0.0 andalso w <= 4096.0 andalso h <= 4096.0\n"
          ^ "              then ()\n"
          ^ "              else fail (id ^ \": invalid scene dimensions (\" ^ Real.toString w ^ \" x \" ^ Real.toString h ^ \" pt; must be finite, > 0, <= 4096.0)\")\n"
          ^ "            val () =\n"
          ^ "              case #background sc of\n"
          ^ "                SOME _ => ()\n"
          ^ "              | NONE => fail (id ^ \": Draw.scene #background must be SOME color (e.g. SOME Color.white)\")\n"
          ^ "            val doc0 = SvgDraw.fromDrawWith SvgDraw.staticExportOptions sc\n"
          ^ "            val doc1 = SvgEdit.pruneUnusedDefs doc0\n"
          ^ "            val doc2 = SvgEdit.sanitize SvgEdit.defaultSanitizeConfig doc1\n"
          ^ "            val diags = SvgValidate.validate Svg.Svg1_1 doc2\n"
          ^ "            val () =\n"
          ^ "              case diags of\n"
          ^ "                [] => ()\n"
          ^ "              | _ => fail (id ^ \": SvgValidate (Svg1_1) failed: \"\n"
          ^ "                           ^ String.concatWith \"; \" (List.map (fn d => \"[\" ^ #code d ^ \"] \" ^ #message d) diags))\n"
          ^ "            val svgBytes = Svg.write writeCfg doc2\n"
          ^ "            val nb = String.size svgBytes\n"
          ^ "            val () =\n"
          ^ "              if nb <= maxBytes then ()\n"
          ^ "              else fail (id ^ \": SVG size \" ^ Int.toString nb ^ \" bytes exceeds maxSvgBytes (\" ^ Int.toString maxBytes ^ \")\")\n"
          ^ "            val ch = hashBytes svgBytes\n"
          ^ "            val () = writeFileIfChanged (outDir ^ \"/\" ^ path, svgBytes)\n"
          ^ "          in\n"
          ^ "            (ch, nb)\n"
          ^ "          end\n"
          ^ "  in\n"
          ^ "    String.concatWith \"\\t\" [id, kind, page, anchor, sourceHash, path, contentHash, Int.toString nbytes] ^ \"\\n\"\n"
          ^ "  end\n\n"
          ^ "val figures =\n"
          ^ "  [\n"
          ^ String.concatWith ",\n" (List.map renderEntryCode sorted)
          ^ "\n  ]\n\n"
          ^ "val () =\n"
          ^ "  let\n"
          ^ "    val outDir = ref (NONE : string option)\n"
          ^ "    val existingManifest = ref (NONE : string option)\n"
          ^ "    fun parse args =\n"
          ^ "      case args of\n"
          ^ "        [] => ()\n"
          ^ "      | \"--out\" :: d :: rest => (outDir := SOME d; parse rest)\n"
          ^ "      | [\"--out\"] => fail \"--out requires a directory\"\n"
          ^ "      | \"--existing-manifest\" :: f :: rest => (existingManifest := SOME f; parse rest)\n"
          ^ "      | [\"--existing-manifest\"] => fail \"--existing-manifest requires a file\"\n"
          ^ "      | a :: _ => fail (\"unknown argument: \" ^ a)\n"
          ^ "    val () = parse (CommandLine.arguments ())\n"
          ^ "    val dir = case !outDir of SOME d => d | NONE => fail \"missing --out DIR\"\n"
          ^ "    val () = makeDirs dir\n"
          ^ "    val (existingDir, existingRows) =\n"
          ^ "      case !existingManifest of\n"
          ^ "        NONE => (NONE, [])\n"
          ^ "      | SOME f => (SOME (OS.Path.dir f), parseManifest f)\n"
          ^ "    val rows = List.map (renderOne (dir, existingDir, existingRows)) figures\n"
          ^ "    val manifest = \"id\\tkind\\tpage\\tanchor\\tsource_hash\\tpath\\tcontent_hash\\tbytes\\n\" ^ String.concat rows\n"
          ^ "  in\n"
          ^ "    writeFileIfChanged (dir ^ \"/artifacts.tsv\", manifest)\n"
          ^ "  end\n"
      in
        writeFile (outFile, smlText);
        writeFile (buildFile, buildText);
        SOME {smlFile = outFile, buildFile = buildFile}
      end
end
