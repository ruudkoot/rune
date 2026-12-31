(* The documentation of a library as a tree of files (docs/plans/docgen.md,
   D8): a page per signature, a page per structure, the overview, how to
   read a page, and what is documented so far. A library is a directory with
   a library.build; explicit exports define its public names. Legacy libraries
   hide names beginning with Rune. Everything is made in memory first: `write` puts it on disk and
   removes what it no longer makes, `check` only compares. `overview`
   builds the top-level overview of every library, grouped by area, together
   with the global index of identifiers across all libraries. *)
structure DocSite =
struct
  structure I = DocIR
  structure T = DocText
  structure M = DocMarkdown
  structure R = DocResolve
  structure P = DocPage

  type file = string * string          (* path from the root of the output, contents *)

  val pageLimit = 150000               (* GitHub renders larger pages lazily, or not at all *)

  (* The library's own plumbing is named for it and is not documented: a
     structure or functor `RuneFoo`, a signature `RUNE_FOO`. A program can
     still name one, as it can any top-level declaration of the library, but
     it is no part of what the library offers. *)
  fun isPublic (name : string) : bool =
    not (String.isPrefix "Rune" name orelse String.isPrefix "RUNE_" name)

  (* Explicit export lists supersede the legacy Rune-prefix convention.
     load has already removed the private top-level modules in this case. *)
  fun publicOf dir =
    case BasisManifest.scopeOf (DocElab.entriesOf dir) of
      NONE => isPublic
    | SOME _ => (fn (_ : string) => true)

  (* The structure of a dotted name, as the sources declare it. *)
  fun structAt (ms : I.module list, names : string list) : I.structRecord option =
    case names of
      [] => NONE
    | n :: rest =>
        (case List.find (fn I.Struct {name, ...} => name = n | _ => false) ms of
           SOME (I.Struct r) => if List.null rest then SOME r else structAt (#subs r, rest)
         | _ => NONE)

  fun dotted (name : string) : string list = String.fields (fn c => c = #".") name

  (* A structure that is bound to another one by name has that one's body: the
     prose, the notes and the substructures of `Posix.FileSys` are those of
     `RunePosixFileSys`, which is where the sources write them. DocClaims
     follows the same binding for the claims. *)
  fun bodyOf (tops : I.module list, r : I.structRecord) : I.structRecord =
    case #rhs r of
      I.Alias target =>
        (case List.find (fn I.Struct {name, ...} => name = target | _ => false) tops of
           SOME (I.Struct r') =>
             (* what the binding says of itself comes first: `Int64 :> INTEGER =
                Int` has a comment of its own, `Posix.FileSys` has none *)
             if List.null (#doc r) then r'
             else {name = #name r', file = #file r, span = #span r, doc = #doc r,
                   ascription = #ascription r', rhs = #rhs r', subs = #subs r',
                   members = #members r', notes = #notes r', twins = #twins r'}
         | _ => r)
    | _ => r

  fun sort (less : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    ListSort.sort (fn (a, b) => if less (a, b) then LESS else if less (b, a) then GREATER else EQUAL) xs

  fun distinctStrings (xs : string list) : string list =
    let
      val (_, revAcc) =
        List.foldl (fn (x, (seen, acc)) =>
                      if StringSet.member (seen, x) then (seen, acc)
                      else (StringSet.add (seen, x), x :: acc))
                   (StringSet.empty, []) xs
    in List.rev revAcc end


  (* ---- the library ---- *)
  (* A structure bound to itself under a signature, `structure List : LIST =
     List`: a seal file of the library shows a program the structure as its
     signature has it. It declares nothing to document; what it hides is known
     from elaboration, which has the structure as the program sees it. *)
  fun isSeal (I.Struct {name, rhs = I.Alias other, ascription = SOME _, ...}) = name = other
    | isSeal _ = false

  (* The modules of the files of the library's index, in its order: but for the
     seals of a view of the Basis Library, whose pages are the default's (D12) *)
  fun load (dir : string) : I.module list =
    let
      val entries = List.filter (fn e : BasisManifest.entry => not (isSome (#view e))) (DocElab.entriesOf dir)
      val scope = BasisManifest.scopeOf entries
      fun visible key = case scope of NONE => true | SOME exports => List.exists (fn exported => exported = key) exports
      val read = List.map (fn e : BasisManifest.entry => (e, DocExtract.file (dir ^ "/" ^ #file e))) entries
      val seals = List.filter isSeal (List.concat (List.map #2 read))
      (* a structure that a seal file seals with :> is sealed so for a program *)
      fun sealed (m as I.Struct r) =
            (case List.find (fn I.Struct {name, ascription = SOME {opaque, ...}, ...} => opaque andalso name = #name r | _ => false) seals of
               SOME (I.Struct {ascription, ...}) =>
                 I.Struct {name = #name r, file = #file r, span = #span r, doc = #doc r, ascription = ascription,
                           rhs = #rhs r, subs = #subs r, members = #members r, notes = #notes r, twins = #twins r}
             | _ => m)
        | sealed m = m
      val files = List.map (fn (e, ms) => (e, List.map sealed (List.filter (not o isSeal) ms))) read
      val tops = List.concat (List.map #2 files)
      (* A structure bound by name to one the header does not export,
         `structure Shapes = ShapesImpl`, or to a structure inside one, is
         what a program sees of that one under a name it can use: it is
         documented as that one under its own name -- its comment, else the
         other's; its ascription, else the other's; and the other's
         substructures, members and notes -- since the other has no page
         of its own to link to. So is a substructure bound so, but where a
         structure before it, in its body or one around it, has the name it
         is bound to. *)
      fun followed (depth : int, siblings : string list, r : I.structRecord) : I.structRecord =
        let
          val r =
            case #rhs r of
              I.Alias target =>
                let val head = List.hd (dotted target)
                in
                  if depth > 16 orelse visible ("structure", head) orelse List.exists (fn n => n = head) siblings then r
                  else
                    case structAt (tops, dotted target) of
                      NONE => r
                    | SOME t =>
                        followed (depth + 1, [],
                                  {name = #name r, file = #file r, span = #span r,
                                   doc = if List.null (#doc r) then #doc t else #doc r,
                                   ascription = case #ascription r of SOME a => SOME a | NONE => #ascription t,
                                   rhs = #rhs t, subs = #subs t, members = #members t, notes = #notes t, twins = #twins t})
                end
            | _ => r
          fun inner (I.Struct sub, (seen, acc)) = (#name sub :: seen, I.Struct (followed (depth, seen, sub)) :: acc)
            | inner (m, (seen, acc)) = (seen, m :: acc)
        in
          {name = #name r, file = #file r, span = #span r, doc = #doc r, ascription = #ascription r, rhs = #rhs r,
           subs = List.rev (#2 (List.foldl inner (siblings, []) (#subs r))),
           members = #members r, notes = #notes r, twins = #twins r}
        end
      fun exported m =
        case m of
          I.Signature r => if visible ("signature", #name r) then SOME m else NONE
        | I.Struct r => if visible ("structure", #name r) then SOME (I.Struct (followed (0, [], r))) else NONE
        | I.Functor r => if visible ("functor", #name r) then SOME m else NONE
        | I.Decl {kind, names, file, span, doc} =>
            let val names = if kind = "type" then List.filter (fn n => visible ("type", n)) names else []
            in if null names then NONE else SOME (I.Decl {kind = kind, names = names, file = file, span = span, doc = doc}) end
      fun file (e : BasisManifest.entry, ms) =
        case scope of
          SOME _ => List.mapPartial exported ms
        | NONE =>
            (* only a file that every program loads declares the top-level environment *)
            if #when e = BasisManifest.Always then ms
            else List.filter (fn I.Decl _ => false | _ => true) ms
    in List.concat (List.map file files) end

  fun signaturesOf isPublic (modules : I.module list) : I.signatureRecord list =
    List.mapPartial (fn I.Signature s => if isPublic (#name s) then SOME s else NONE | _ => NONE) modules

  (* The notes of the body of the structure at a path such as OS.Path, with
     those of the functor it applies: they hold for every application. *)
  fun notesOf (modules : I.module list) (path : string) : (string * I.doc) list =
    let
      fun functorNotes f =
        case List.find (fn I.Functor {name, ...} => name = f | _ => false) modules of
          SOME (I.Functor {notes, ...}) => notes
        | _ => []
      fun find (ms : I.module list, names) =
        case names of
          [] => []
        | n :: rest =>
            (case List.find (fn I.Struct {name, ...} => name = n | _ => false) ms of
               SOME (I.Struct {notes, subs, rhs, ...}) =>
                 if List.null rest then notes @ (case rhs of I.Apply (f, _) => functorNotes f | _ => [])
                 else find (subs, rest)
             | _ => [])
    in
      find (modules, String.fields (fn c => c = #".") path)
    end

  (* An environment for pages in the directory that `root` leads out of. *)
  fun envOfUsing isPublic (modules : I.module list, out : string, own : string list, sites : DocTests.site list,
             annotations : DocAnnot.file option, outer : {index : R.index, root : string option} list) =
    let
      val tests = List.foldl (fn (s : DocTests.site, m) =>
                                StringMap.insert (m, #scope s, (case StringMap.find (m, #scope s) of
                                                                  SOME l => l @ [s] | NONE => [s])))
                             StringMap.empty sites
      val claims = DocClaims.ofModules isPublic modules
      (* The signature of a structure around this one specifies a structure at
         its path: `SOCKET` specifies `Ctl` inside `Socket`. *)
      fun itemsOfSig (signat : string) : I.item list =
        case List.find (fn I.Signature {name, ...} => name = signat | _ => false) modules of
          SOME (I.Signature {body, ...}) => body
        | _ => []
      fun specifiesStructureAt (signat : string, path : string list) : bool =
        List.exists (fn e : I.entryRecord => #kind e = I.Structure andalso #path e @ [#name e] = path)
                    (P.entriesOf (itemsOfSig signat))
      (* what a structure bound by name to another public one is bound to *)
      val bindings : (string * string) list ref = ref []
      (* Every public structure of the sources that has a page of its own:
         one that says which signature it implements; one that no signature
         describes, such as `WideTextIO`, which matches none of the library's
         and is documented here alone; and one that the signature of a
         structure around it specifies, such as `Socket.Ctl`. A structure that
         is bound by name to another public structure is that structure, and
         has no page of its own: `Text.Char` is `Char`. *)
      val paged : (string * I.structRecord * I.structRecord * DocClaims.claim list) list =
        let
          (* `structure Position : INTEGER = Int` is `Int` by another name,
             and `structure Math = Real.Math` is `Real.Math`; `structure
             Int64 :> INTEGER = Int` is not: the seal makes its types its
             own, and it has a page of its own *)
          fun boundToPublic (r : I.structRecord) =
            case (#rhs r, #ascription r) of
              (_, SOME {opaque = true, ...}) => false
            | (I.Alias t, _) => isPublic t andalso isSome (structAt (modules, dotted t))
            | _ => false
          (* around: the nearest structure that claims a signature, and what it claims *)
          fun walk (prefix, around, r : I.structRecord) =
            if not (isPublic (#name r)) then []
            else if boundToPublic r then
              (case #rhs r of
                 I.Alias t => (bindings := (prefix ^ #name r, t) :: !bindings; [])
               | _ => [])
            else
              let
                val name = prefix ^ #name r
                val body = bodyOf (modules, r)
                val mine = List.filter (fn c : DocClaims.claim => #name c = name) claims
                val here =
                  if not (List.null mine) then [(name, r, body, mine)]
                  else
                    (case around of
                       NONE => if List.null (#doc body) then [] else [(name, r, body, [])]
                     | SOME (outer : string, signat) =>
                         if specifiesStructureAt (signat, List.drop (dotted name, List.length (dotted outer)))
                         then [(name, r, body, [])] else [])
                val around' = case mine of c :: _ => SOME (name, #signat c) | [] => around
              in
                here @ List.concat (List.map (fn I.Struct sub => walk (name ^ ".", around', sub) | _ => [])
                                             (#subs body))
              end
        in
          List.concat (List.map (fn I.Struct r => walk ("", NONE, r) | _ => []) modules)
        end
      (* The structure a name is, following what it is bound to: `Position`
         is `Int`, and `LargeReal.Math` is `Real.Math`. *)
      fun boundTo (name : string) : string =
        let
          fun try [] = name
            | try ((n, t) :: rest) =
                if n = name then boundTo t
                else if String.isPrefix (n ^ ".") name then boundTo (t ^ String.extract (name, String.size n, NONE))
                else try rest
        in
          try (!bindings)
        end
      (* The checks by the structure and member they name, where a check that
         names a structure by another name, `Math.ln/nan` or
         `LargeReal.fromLargeInt/...`, is also one of the structure it is *)
      val tests =
        StringMap.foldli
          (fn (scope, ss, m) =>
             let
               val (str, member) =
                 case List.rev (dotted scope) of
                   member :: rest => (String.concatWith "." (List.rev rest), member)
                 | [] => (scope, "")
               val canonical = boundTo str
             in
               if canonical = str orelse str = "" then m
               else
                 let val key = canonical ^ "." ^ member
                 in StringMap.insert (m, key, (case StringMap.find (m, key) of SOME l => l @ ss | NONE => ss)) end
             end)
          tests tests
      (* The page of a structure, following what it is bound to: the page of
         `Position` is the page of `Int`, since that is what it is. *)
      fun strPageOf (name : string) : string option =
        if List.exists (fn (n, _, _, _) => n = name) paged then SOME (R.strPage name)
        else
          let
            fun try [] = NONE
              | try ((n, t) :: rest) =
                  if n = name then strPageOf t
                  else if String.isPrefix (n ^ ".") name
                  then strPageOf (t ^ String.extract (name, String.size n, NONE))
                  else try rest
          in
            try (!bindings)
          end
      (* the name of every structure that leads somewhere, so that prose that
         names one links to its page *)
      val strPages =
        List.foldl (fn (name, m) => case strPageOf name of
                                      SOME page => StringMap.insert (m, name, page)
                                    | NONE => m)
                   StringMap.empty
                   (List.map (fn (n, _, _, _) => n) paged
                    @ List.map (fn (n, _) => n) (!bindings)
                    @ List.map (fn c : DocClaims.claim => #name c) claims)
      val index = R.indexOf (modules, claims, isPublic, strPages)
      val links = ref []
      val anchors = ref []
      val artifacts = ref (StringMap.empty : DocArtifacts.artifact StringMap.map)
      val declared = List.concat (List.map (fn I.Decl {names, ...} => names | _ => []) modules)
      (* what the annotations say, by the member of a structure: every member
         that a page shows is one of a signature that a structure claims, a
         constructor counts for its datatype, and `List:LIST` is the structure
         as a whole against its signature *)
      val annotated =
        case annotations of
          NONE => (DocAnnot.defaultTitle, fn _ => [])
        | SOME file =>
            let
              val members =
                List.concat (List.map (fn c : DocClaims.claim =>
                                         if #isFunctor c then []
                                         else (#name c ^ ":" ^ #signat c)
                                              :: List.concat
                                                   (List.map (fn e : I.entryRecord =>
                                                                List.map (fn n => String.concatWith "." (#name c :: #path e @ [n]))
                                                                         (#name e :: List.map #name (#cons e)))
                                                             (P.entriesOf (R.bodyOf (index, #signat c)))))
                                      claims)
              val found = DocAnnot.byMember (file, if List.null sites then NONE else SOME sites, members)
            in
              (#title file, fn member => Option.getOpt (StringMap.find (found, member), []))
            end
      (* a member that a structure implementing the signature declares to be
         the top-level name: `val null = null`, or a name the top level declares *)
      fun topLevel (sigName, member) =
        let
          fun ofStruct (I.Struct {name, twins, ...}) =
                if StringMap.find (#structures index, name) <> SOME sigName then NONE
                else
                  (case List.find (fn (m, _) => m = member) twins of
                     SOME (_, other) =>
                       if other = member orelse List.exists (fn d => d = other) declared then SOME other else NONE
                   | NONE => NONE)
            | ofStruct _ = NONE
          fun first [] = NONE
            | first (m :: ms) = (case ofStruct m of SOME t => SOME t | NONE => first ms)
        in
          first modules
        end
    in
      (claims, index, paged,
       fn root => {index = index, root = root, up = out, claims = claims, notesOf = notesOf modules,
                   topLevel = topLevel, tests = tests, annotations = annotated,
                   ownSignature = fn s => List.exists (fn r => r = s) own,
                   strPageOf = strPageOf,
                   links = links, anchors = anchors, artifacts = artifacts, outer = outer} : P.env)
    end

  (* Individual source files retain the legacy visibility convention. *)
  fun envOf args = envOfUsing isPublic args

  (* ---- pages other than those of signatures ---- *)
  fun percent (a : int, b : int) : string = if b = 0 then "-" else Int.toString (a * 100 div b) ^ "%"

  fun capitalised (s : string) : string =
    if s = "" then s else String.str (Char.toUpper (String.sub (s, 0))) ^ String.extract (s, 1, NONE)

  (* The areas in the order in which the library's index first has them; the
     signatures that name none come last. *)
  fun byArea (sigs : I.signatureRecord list) =
    let
      fun areaOf (s : I.signatureRecord) = P.areaOf (#doc s)
      val (_, areasRev) =
        List.foldl (fn (s, (seen, acc)) =>
                      case areaOf s of
                        SOME a => if StringSet.member (seen, a) then (seen, acc)
                                  else (StringSet.add (seen, a), a :: acc)
                      | NONE => (seen, acc))
                   (StringSet.empty, []) sigs
      val areas = List.rev areasRev
    in
      List.map (fn a => (SOME a, List.filter (fn s => areaOf s = SOME a) sigs)) areas
      @ (case List.filter (fn s => areaOf s = NONE) sigs of [] => [] | rest => [(NONE, rest)])
    end

  (* hasTypes: the page of the types that are one type is made (the library elaborates).
     basisLibrary: the top-level environment, the types that are one type, the
     readings and the status of each signature are that library's. Any other
     library is required throughout, and an undocumented entry is an error, so
     its overview does not repeat a status or a count of what is documented.
     conventionsHref: where "how to read these pages" is, one copy for the
     whole tree. *)
  fun readme (env : P.env, title : string, overview : I.doc, sigs : I.signatureRecord list,
              functors : (string * I.doc) list, hasTypes : bool,
              basisLibrary : bool, conventionsHref : string) : string =
    let
      fun link c = case R.resolve (#index env, "", [], []) c of
                     R.Target t => SOME (P.href (env, "README.md", t, Source.noSpan))
                   | _ => NONE
      fun row (s : I.signatureRecord) =
        ["[" ^ M.code (#name s) ^ "](" ^ P.href (env, "README.md", {page = R.sigPage (#name s), anchor = ""}, #span s) ^ ")",
         M.cell link (P.summaryOf (#doc s))]
        @ (if basisLibrary then [M.escape (P.statusOf (#doc s))] else [])
      fun area (a, members) =
        "## " ^ (case a of SOME t => M.escape t | NONE => "Not yet assigned to an area") ^ "\n\n"
        ^ M.table (["Signature", ""] @ (if basisLibrary then ["Status"] else []), List.map row members)
    in
      "# " ^ M.escape title ^ "\n\n"
      ^ String.concat (List.map (M.block link) overview)
      ^ "[How to read these pages](" ^ conventionsHref ^ ")"
      ^ (if basisLibrary then " &middot; [the top-level environment](top-level.md)" else "")
      ^ " &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md)"
      ^ " &middot; [what depends on what](depends.md)"
      ^ (if basisLibrary andalso hasTypes then " &middot; [types that are one type](types.md)" else "")
      ^ (if basisLibrary then " &middot; [readings of the specification](readings.md)" else "")
      ^ " &middot; [what is documented](coverage.md)\n\n"
      ^ String.concat (List.map area (byArea sigs))
      ^ (if List.null functors then ""
         else "## Functors\n\n"
              ^ M.table (["Functor", ""],
                         List.map (fn (name, doc) =>
                                     ["[" ^ M.code name ^ "](" ^ P.href (env, "README.md", {page = R.funPage name, anchor = ""}, Source.noSpan) ^ ")",
                                      M.cell link (P.summaryOf doc)]) functors))
      ^ "---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"
    end

  (* structures: every structure that has a page, with how many members it has
     and how many of them a signature describes. *)
  fun coverage (sigs : I.signatureRecord list,
                structures : {name : string, members : int, described : int} list,
                unpinned : DocNotes.note list) : string =
    let
      fun counts (s : I.signatureRecord) =
        let
          val es = P.entriesOf (#body s)
          val fs = List.filter P.isFunction es
        in
          (List.length es, List.length (List.filter P.isDocumented es),
           List.length fs, List.length (List.filter (fn e => not (List.null (#heads e))) fs))
        end
      val rows = List.map (fn s : I.signatureRecord => (#name s, counts s)) sigs
      val (te, td, tf, th) = List.foldl (fn ((_, (e, d, f, h)), (te, td, tf, th)) => (te + e, td + d, tf + f, th + h))
                                        (0, 0, 0, 0) rows
      fun row (name, (e, d, f, h)) =
        ["[" ^ M.code name ^ "](" ^ R.sigPage name ^ ")", Int.toString e, Int.toString d, percent (d, e),
         Int.toString f, Int.toString h]
    in
      "# What is documented\n\n"
      ^ "An entry is a value, a type, an exception or a substructure that a signature specifies. It is\n"
      ^ "documented when a comment describes it, alone or together with the entry before it. A function\n"
      ^ "(a value whose type shows an arrow) is expected to begin its description with a usage head.\n\n"
      ^ M.table (["Signature", "Entries", "Documented", "", "Functions", "With a usage head"],
                 List.map row rows @ [["**all**", Int.toString te, Int.toString td, percent (td, te), Int.toString tf, Int.toString th]])
      ^ (if List.null structures then ""
         else
           let
             val undescribed = List.filter (fn r => #described r < #members r) structures
             val (tm, td) = List.foldl (fn (r, (m, d)) => (m + #members r, d + #described r)) (0, 0) structures
           in
             "## Members a signature describes\n\n"
             ^ "Every structure has a page of its own, which shows its members with the types it gives them and\n"
             ^ "sends the reader to the signature that says what each means. A member that no signature describes\n"
             ^ "is one a program can name and nothing explains: it is a name beyond the signature, which\n"
             ^ "[structures.md](structures.md) lists, or the structure matches no signature of the library.\n\n"
             ^ Int.toString (List.length structures) ^ " structures have a page, with "
             ^ Int.toString tm ^ " members, of which " ^ Int.toString td ^ " (" ^ percent (td, tm)
             ^ ") are described by a signature.\n\n"
             ^ (if List.null undescribed then ""
                else M.table (["Structure", "Members", "Described", ""],
                              List.map (fn r => ["[" ^ M.code (#name r) ^ "](" ^ R.strPage (#name r) ^ ")",
                                                 Int.toString (#members r), Int.toString (#described r),
                                                 percent (#described r, #members r)])
                                       (sort (fn (a, b) => String.compare (#name a, #name b) = LESS) undescribed)))
           end)
      ^ (case List.filter (fn (_, n) => n > 0) (List.map (fn s : I.signatureRecord => (#name s, List.length (DocExamples.ofSignature s))) sigs) of
           [] => ""
         | withExamples =>
             "## Examples that are run\n\n"
             ^ "Every example is a closed expression of type `bool` that is true, and every counterexample a closed claim\n"
             ^ "that does not hold: each is elaborated when these pages are made and tried by the test suite: "
             ^ Int.toString (List.foldl (fn ((_, n), t) => n + t) 0 withExamples) ^ " of them, "
             ^ (case List.length (List.filter #counter (List.concat (List.map DocExamples.ofSignature sigs))) of
                  0 => ""
                | c => Int.toString c ^ " of them counterexamples, ")
             ^ "in "
             ^ String.concatWith ", " (List.map (fn (name, n) => "[" ^ M.code name ^ "](" ^ R.sigPage name ^ ") (" ^ Int.toString n ^ ")")
                                                withExamples)
             ^ ".\n\n")
      ^ (case List.filter (fn (_, n) => n > 0) (List.map (fn s : I.signatureRecord => (#name s, List.length (DocLaws.ofSignature s))) sigs) of
           [] => ""
         | withLaws =>
             "## Laws that are run\n\n"
             ^ "Every law is elaborated when these pages are made, with its variables typed and given an arbitrary\n"
             ^ "to draw them from, and `make test-laws` holds it at every structure that implements its signature: "
             ^ Int.toString (List.foldl (fn ((_, n), t) => n + t) 0 withLaws) ^ " of them, in "
             ^ String.concatWith ", " (List.map (fn (name, n) => "[" ^ M.code name ^ "](" ^ R.sigPage name ^ ") (" ^ Int.toString n ^ ")")
                                                withLaws)
             ^ ".\n\n")
      ^ (if List.null unpinned then ""
         else "## Notes that no check pins\n\n"
              ^ "A deviation or a limitation that the test suite does not show. A reading or an erratum need not\n"
              ^ "be pinned: many are about the text and not about behaviour.\n\n"
              ^ String.concat (List.map (fn n : DocNotes.note =>
                                           "- " ^ M.code (#id n) ^ " (" ^ M.escape (#kind n) ^ ")"
                                           ^ (if #signat n = "" then "" else ", " ^ #signat n)
                                           ^ (if #structure' n = "" then "" else ", in " ^ M.code (#structure' n)) ^ "\n")
                                        (sort (fn (a : DocNotes.note, b : DocNotes.note) =>
                                                 String.compare (#id a, #id b) = LESS) unpinned))
              ^ "\n")
      ^ "---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"
    end

  (* annotated: the title of the block of annotations and what the file says
     they are, when the pages have them. *)
  fun conventions (annotated : (string * string) option) : string =
    "# How to read these pages\n\n"
    ^ "There is a page for every signature and one for every structure. **The signature says what a\n"
    ^ "member means; the structure says what it is here.** So `LIST` is where `map` is described, and\n"
    ^ "`List` is where its type is `('a -> 'b) -> 'a list -> 'b list`; `MONO_VECTOR` describes `sub`\n"
    ^ "once for the nineteen structures that implement it, and `Word8Vector` shows that its `sub` is\n"
    ^ "`vector * int -> Word8.word`. Nothing is written twice in the sources.\n\n"
    ^ "## A signature's page\n\n"
    ^ "- The table at the top says whether the specification requires the signature, how much of it is\n"
    ^ "  documented, and where its source is.\n"
    ^ "- **Synopsis**: the signature's declaration, then what its comment says about it as a whole.\n"
    ^ "- **Interface**: the text of the signature; every identifier leads to its entry.\n"
    ^ "- The entries, in the order of the source and under its section headings. An entry shows the\n"
    ^ "  specification and then its description, which for a function begins with the function applied\n"
    ^ "  to arguments, such as `take (l, i)`: those names are the names of the arguments in what follows.\n"
    ^ "  **Raises** names an exception and says when it is raised; **Law** is an equation that holds;\n"
    ^ "  **Example**, **Complexity** and **See also** are what they say. An example is more than an\n"
    ^ "  illustration: it is a claim that is true, compiled when the pages are made, with the members of\n"
    ^ "  the signature in scope, and the test suite tries it.\n"
    ^ "- A **figure** shows a rendered SVG image produced from a `Figure:` comment's `Draw.scene`\n"
    ^ "  expression, followed by a folded **Code** block (`<details><summary>Code</summary>`) holding\n"
    ^ "  the self-contained SML snippet that generated it.\n"
    ^ "- A datatype has a table of its constructors, a record one of its fields.\n"
    ^ "- A quoted block is a note on how the library reads its specification: a **Reading** of text that is\n"
    ^ "  silent, ambiguous or contradictory, an **Erratum** of the specification, a **Deviation** of the\n"
    ^ "  library from it, a choice the specification leaves to the **Implementation**, a **Limitation**.\n"
    ^ "  The identifier after the word names the note, and the check of the test suite that pins it\n"
    ^ "  when there is one.\n"
    ^ "- **Tests**, folded: the checks of the test suite whose labels name the member, by the structure\n"
    ^ "  they are written for, or by the test functor and the structures it is applied to.\n"
    ^ (case annotated of
         SOME (title, intro) =>
           "- **" ^ M.escape title ^ "**, folded, when `--annotations` was given, is not from the comments of the library"
           ^ (if intro = "" then "." else ": " ^ M.escape intro) ^ "\n"
       | NONE => "")
    ^ "\n"
    ^ "## A structure's page\n\n"
    ^ "- The table at the top says which signatures the structure implements, whether the specification\n"
    ^ "  requires it, how many members it has, how many checks of the test suite name it, and where its\n"
    ^ "  source is. *none* means that no signature of the library describes it, or that the signature of\n"
    ^ "  the structure around it does.\n"
    ^ "- **Synopsis**: how the source binds the structure to its signatures.\n"
    ^ "- What the comment above the structure says, which is what is true of this structure and not of\n"
    ^ "  every one that implements the signature.\n"
    ^ "- **Members**: every member a program can name, with the type elaboration gives it here, and a\n"
    ^ "  link to where a signature describes it. A type is shown under the shortest name that reaches\n"
    ^ "  it, so that the element of `Word8Vector` is `Word8.word` and not `elem`; *a type of its own* is\n"
    ^ "  a type that only this structure makes.\n"
    ^ "- **Notes**: the notes whose id names this structure, wherever they are written. A reading of the\n"
    ^ "  specification is written in the signature's file, since it holds for every structure that\n"
    ^ "  implements it, and its id names the structure whose checks pin it.\n"
    ^ "- A member that no signature describes is not linked; the library's page of what is documented counts them.\n\n"
    ^ "## Anchors\n\n"
    ^ "Every entry has an anchor `kind-name`, where the kind is one of `val`, `type`, `exn`, `con`\n"
    ^ "(constructor), `fld` (field) and `str` (substructure), and the name is in lower case. A prime is\n"
    ^ "spelled `-prime`. A member of a substructure has the substructure before its name\n"
    ^ "(`val-kind.file`), a field what it is a field of (`fld-failed.why`). A symbolic identifier is\n"
    ^ "spelled out, after `op-`, with these names: `val-op-at` is `@`, `con-op-colon-colon` is `::`.\n"
    ^ "A library's names are ASCII; in a source that `runedoc --unicode` reads, a character above 127\n"
    ^ "is spelled `u` and its code point in hexadecimal, so that `val-u3bb` is a value named U+03BB.\n\n"
    ^ M.table (["Character", "Name"], List.map (fn (c, n) => [M.code c, n]) (DocAnchor.symbolTable ()))
    ^ "---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"

  (* ---- structures and functors ---- *)
  (* The names that a signature specifies at its top: values, types,
     exceptions, constructors and substructures, its includes followed. *)
  fun specified (index : R.index, sigName : string, seen : string list) : string list =
    List.concat
      (List.map (fn I.Item (I.Entry e) =>
                      (case (#kind e, #sigref e) of
                         (I.Include, SOME s) => if List.exists (fn s' => s' = s) seen then [] else specified (index, s, s :: seen)
                       | (I.Include, NONE) => []
                       | (I.Sharing, _) => []
                       | _ => #name e :: List.map (fn c : I.con => #name c) (#cons e))
                  | _ => [])
                (R.bodyOf (index, sigName)))

  (* namesOf: what elaboration knows a structure to declare, if the library
     was elaborated. basisLibrary: only the Basis mixes required, optional and
     extension, so only its table names a status. *)
  (* A structure that shows a program more than its signatures name is an
     error: it needs a seal file in the library. *)
  (* rows: every structure that has a page, with the claims it makes and the
     status of its page, so that the index reaches all of them. *)
  fun structuresPage (env : P.env, title : string, modules : I.module list, sigStatus : string -> string,
                      rows' : {name : string, rhs : I.rhs, file : string, mine : DocClaims.claim list,
                               (* the signature that specifies it, when it claims none itself *)
                               within : string option, status : string} list,
                      namesOf : (string list -> string list option) option,
                      basisLibrary : bool) : string =
    let
      val claims = sort (fn (a : DocClaims.claim, b : DocClaims.claim) =>
                           case String.compare (#name a, #name b) of
                             LESS => true | GREATER => false | EQUAL => #signat a < #signat b)
                        (List.filter (fn c : DocClaims.claim => not (#isFunctor c)) (#claims env))
      fun definedAs (rhs : I.rhs) =
        case rhs of
          I.Alias s => "is " ^ P.strLink (env, "structures.md", s)
        | I.Apply (f, _) => "an application of " ^ M.code f
        | _ => ""
      fun sigLink s = "[" ^ M.code s ^ "](" ^ P.href (env, "structures.md", {page = R.sigPage s, anchor = ""}, Source.noSpan) ^ ")"
      fun statusCell st = if basisLibrary then [st] else []
      (* one row per claim; a structure that claims nothing has one of its own.
         The ascription (: or :>) is its own column, with no heading. *)
      fun rowsOf {name, rhs, file, mine, within, status} =
        let
          val lead = P.strLink (env, "structures.md", name)
          val tail = [definedAs rhs, P.sourceLink (env, "", file)]
        in
          case mine of
            [] => [[lead,
                    (case within of SOME _ => "*in*" | NONE => ""),
                    (case within of SOME sg => sigLink sg | NONE => "*none*"),
                    ""] @ statusCell status @ tail]
          | _ => List.map (fn c : DocClaims.claim =>
                             [lead,
                              if #opaque c then ":>" else ":",
                              sigLink (#signat c),
                              if #realisations c = "" then "" else M.code (#realisations c)]
                             @ statusCell (case #status c of SOME st => st | NONE => sigStatus (#signat c))
                             @ tail)
                          mine
        end
      (* What a structure declares beyond the signatures it claims: of a
         written-out structure what its body declares, in the order of the
         source; of one that is another by name, or an application of a
         functor, what elaboration finds in it. *)
      fun extras (c : DocClaims.claim) =
        let
          val path = String.fields (fn ch => ch = #".") (#name c)
          (* elaboration has the structure as a program sees it, sealed or
             not; without it, what the body of a written-out one declares *)
          val declared =
            case (namesOf, structAt (modules, path)) of
              (SOME f, _) => Option.getOpt (f path, [])
            | (NONE, SOME {members = SOME ms, ...}) => ms
            | _ => []
          (* what the signatures that a structure claims specify at a path
             below it: elaboration knows it with what is included and
             replicated, the syntax otherwise *)
          fun specifiedAt (names : string list, sub : string list) =
            List.concat
              (List.map (fn c' : DocClaims.claim =>
                           if #name c' <> String.concatWith "." names then []
                           else
                             case (if isSome namesOf then DocElab.specifiedBy (#signat c', sub) else NONE) of
                               SOME ns => ns
                             | NONE => if List.null sub then specified (#index env, #signat c', [#signat c']) else [])
                        claims)
          (* also what the signature of a structure around it specifies for it *)
          fun around n = if n >= List.length path then []
                         else specifiedAt (List.take (path, n), List.drop (path, n)) @ around (n + 1)
          val spec = specifiedAt (path, []) @ around 1
          val beyond = List.filter (fn m => not (List.exists (fn s => s = m) spec)) declared
        in
          distinctStrings beyond
        end
      val (_, firstClaimsRev) =
        List.foldl (fn (c : DocClaims.claim, (seen, acc)) =>
                      if StringSet.member (seen, #name c) then (seen, acc)
                      else (StringSet.add (seen, #name c), c :: acc))
                   (StringSet.empty, []) claims
      val firstClaims = List.rev firstClaimsRev
      val () =
        List.app (fn c : DocClaims.claim =>
                    case extras c of
                      [] => ()
                    | ms => DocDiag.error (#span c, #name c ^ " shows a program " ^ String.concatWith ", " ms
                                                    ^ ", which " ^ #signat c ^ " does not name: bind it to its signature"
                                                    ^ " in a seal file of the library"))
                 firstClaims
    in
      "# Structures and what they implement\n\n"
      ^ "[" ^ M.escape title ^ "](README.md)\n\n"
      ^ "Every public structure of the library, with the signature it says it implements. Each has a page of\n"
      ^ "its own, which shows its members with the types it gives them; the signature's page says what they\n"
      ^ "mean. A signature of *none* means that no signature of the library names the structure: its own page\n"
      ^ "is then the only place it is described. *in* before a signature means that the signature of the\n"
      ^ "structure around it specifies this one.\n\n"
      ^ "`:>` before a signature means that the source seals the structure with it, so that its types are its\n"
      ^ "own; `:` that it matches it, which the test suite checks. Either way a program sees the members that\n"
      ^ "the signature names and no others.\n\n"
      ^ M.table (["Structure", "", "Signature", "Realisations"]
                 @ (if basisLibrary then ["Status"] else [])
                 @ ["", "Source"],
                 List.concat (List.map rowsOf (sort (fn (a, b) => String.compare (#name a, #name b) = LESS) rows')))
      ^ "---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"
    end

  fun functorPage (env : P.env, title : string) (name, file, span, doc : I.doc, param, result : I.ascription option) : string =
    let
      val page = R.funPage name
      val mine = List.filter (fn c : DocClaims.claim => #isFunctor c andalso #name c = name) (#claims env)
    in
      "# functor " ^ name ^ "\n\n"
      ^ "[" ^ M.escape title ^ "](" ^ #root env ^ "README.md) &rsaquo; **" ^ name ^ "**\n\n"
      ^ M.table (["", ""],
                 [["Status", M.escape (case P.reserved (doc, "Status") of b :: _ => T.plain b | [] => "optional")],
                  ["Source", P.sourceLink (env, #root env, file)]])
      ^ "## Synopsis\n\n"
      ^ M.fenced ("sml", "functor " ^ name ^ " (" ^ param ^ ")"
                         ^ String.concat (List.map (fn c : DocClaims.claim =>
                                                      (if #opaque c then " :> " else " : ") ^ #signat c
                                                      ^ (if #realisations c = "" then "" else " " ^ #realisations c)) mine))
      ^ (case mine of
           [] => ""
         | cs => "Its result implements "
                 ^ String.concatWith ", " (List.map (fn c : DocClaims.claim =>
                                                       "[" ^ M.code (#signat c) ^ "]("
                                                       ^ P.href (env, page, {page = R.sigPage (#signat c), anchor = ""}, span) ^ ")") cs)
                 ^ ".\n\n")
      ^ P.blocks (env, page, "", [], [], span) doc
      ^ "---\n\n<sub>Generated by runedoc from " ^ M.escape (P.normalise file) ^ "; do not edit.</sub>\n"
    end

  (* ---- the top-level environment ---- *)
  (* The members of public structures that are a top-level name under another
     name: (top-level name, Structure.member, signature of the structure). *)
  fun twinsOfTop isPublic (env : P.env, modules : I.module list) : (string * string * string option) list =
    List.concat
      (List.map (fn I.Struct {name, twins, ...} =>
                      if not (isPublic name) then []
                      else List.mapPartial (fn (member, other) =>
                                              if CharVector.exists (fn c => c = #".") other then NONE
                                              else SOME (other, name ^ "." ^ member, StringMap.find (#structures (#index env), name)))
                                           twins
                  | _ => [])
                modules)

  fun topLevelPage isPublic (env : P.env, title : string, modules : I.module list) : string =
    let
      val page = "top-level.md"
      val twins = twinsOfTop isPublic (env, modules)
      val decls = List.mapPartial (fn I.Decl d => SOME d | _ => NONE) modules
      fun link c = case R.resolve (#index env, "", [], []) c of
                     R.Target t => SOME (P.href (env, page, t, Source.noSpan))
                   | _ => NONE
      fun sameAs name =
        String.concatWith ", "
          (List.mapPartial (fn (top, qualified, _) => if top = name then SOME (M.inlines link [T.Code qualified]) else NONE) twins)
      (* what the signature of a twin says about it, else the comment of the declaration *)
      fun describe (name, doc : I.doc) =
        case List.find (fn (top, _, s) => top = name andalso isSome s) twins of
          SOME (_, qualified, SOME s) =>
            let val member = List.last (String.fields (fn c => c = #".") qualified)
            in
              case List.find (fn e : I.entryRecord => #name e = member andalso List.null (#path e))
                             (P.entriesOf (R.bodyOf (#index env, s))) of
                SOME e => M.cell link (P.summaryOf (#doc e))
              | NONE => M.cell link (P.summaryOf doc)
            end
        | _ => M.cell link (P.summaryOf doc)
      fun rows kinds =
        List.concat (List.map (fn {kind, names, doc, ...} =>
                                 if List.exists (fn k => k = kind) kinds
                                 then List.map (fn n => [M.code n, sameAs n, describe (n, doc)])
                                               (if kind = "datatype" then [List.hd names] else names)
                                 else [])
                              decls)
      fun section (heading, kinds) =
        case rows kinds of [] => "" | rs => "## " ^ heading ^ "\n\n" ^ M.table (["", "Also", ""], rs)
      val infixes = List.filter (fn {kind, ...} => String.isPrefix "infix" kind) decls
      val overloads = List.filter (fn {kind, ...} => String.isPrefix "_overload" kind) decls
    in
      "# The top-level environment\n\n"
      ^ "[" ^ M.escape title ^ "](README.md)\n\n"
      ^ "What a program can name without a structure in front. The types `int`, `word`, `real`, `char`,\n"
      ^ "`string`, `bool`, `list`, `ref`, `array`, `vector`, `exn` and `unit`, the constructors of `bool`,\n"
      ^ "`list` and `ref`, the arithmetic and comparison operators, the operations `^`, `size`, `concat`\n"
      ^ "and `substring` on strings (overloaded over `string` and `WideString.string`, `string` by\n"
      ^ "default) and the exceptions of the language are built into the compiler; the rest is declared\n"
      ^ "by the files of the library that every program loads, and is listed here. A value that is also\n"
      ^ "a member of a structure is described on the page of that structure's signature.\n\n"
      ^ section ("Types", ["type", "datatype"])
      ^ section ("Exceptions", ["exception"])
      ^ section ("Values", ["val"])
      ^ "## Infix identifiers\n\n"
      ^ M.table (["Identifiers", "Status"],
                 List.map (fn (names, status) => [String.concatWith " " (List.map M.code names), status])
                          ([(["*", "/", "div", "mod"], "infix 7"), (["+", "-", "^"], "infix 6"), (["::", "@"], "infixr 5"),
                            (["=", "<>", ">", ">=", "<", "<="], "infix 4"), ([":=", "o"], "infix 3"), (["before"], "infix 0")]
                           @ List.map (fn {kind, names, ...} => (names, kind)) infixes))
      ^ (if List.null overloads then ""
         else "## Types with overloaded constants and operators\n\n"
              ^ "The constants and the arithmetic of the language work at these types, besides the built-in\n"
              ^ "`int`, `word`, `real`, `char` and `string`.\n\n"
              ^ M.table (["Structure", "Class"],
                         List.map (fn {kind, names, ...} =>
                                     [String.concatWith " " (List.map M.code names),
                                      String.extract (kind, String.size "_overload ", NONE)]) overloads))
      ^ "---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"
    end

  (* ---- the exceptions and who raises them ---- *)
  fun exceptionsPage (env : P.env, title : string, sigs : I.signatureRecord list) : string =
    let
      val page = "exceptions.md"
      val raised =
        List.concat
          (List.map (fn s : I.signatureRecord =>
                       List.concat
                         (List.map (fn e : I.entryRecord =>
                                      List.mapPartial (fn body => Option.map (fn exn => (exn, #name s, e)) (T.firstCode body))
                                                      (P.reserved (#doc e, "Raises")))
                                   (P.entriesOf (#body s))))
                    sigs)
      val names = StringSet.toList (List.foldl (fn ((x, _, _), s) => StringSet.add (s, x)) StringSet.empty raised)
      fun line exn =
        "- " ^ M.code exn ^ ": "
        ^ String.concatWith ", "
            (List.mapPartial (fn (x, s, e : I.entryRecord) =>
                                if x <> exn then NONE
                                else SOME ("[" ^ M.code (String.concatWith "." (#path e @ [#name e])) ^ "]("
                                           ^ P.href (env, page, {page = R.sigPage s,
                                                                 anchor = DocAnchor.anchor {bound = I.BEntry (#kind e), path = #path e, name = #name e}},
                                                     #span e)
                                           ^ ") of " ^ s))
                             raised) ^ "\n"
    in
      "# Exceptions and who raises them\n\n"
      ^ "[" ^ M.escape title ^ "](README.md)\n\n"
      ^ "From the **Raises** paragraphs of the documented entries.\n\n"
      ^ String.concat (List.map line names)
      ^ "\n---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"
    end

  (* ---- splitting oversized module pages ---- *)
  fun dirOfPath (p : string) : string =
    case List.rev (String.fields (fn c => c = #"/") p) of
      _ :: rest => String.concatWith "/" (List.rev rest)
    | [] => ""

  fun fileOfPath (p : string) : string =
    List.last (String.fields (fn c => c = #"/") p) handle Empty => p

  fun relHref (fromPath : string, toPath : string) : string =
    let
      val dFrom = dirOfPath fromPath
      val dTo = dirOfPath toPath
    in
      if dFrom = dTo then fileOfPath toPath
      else
        let
          val ups =
            if dFrom = "" then ""
            else String.concat (List.map (fn _ => "../") (String.fields (fn c => c = #"/") dFrom))
        in
          ups ^ toPath
        end
    end

  fun extractFooter (text : string) : string * string =
    let
      val marker = "\n---\n\n<sub>Generated by runedoc"
      val mLen = String.size marker
      val tLen = String.size text
      fun find i =
        if i < 0 then NONE
        else if String.substring (text, i, mLen) = marker then SOME i
        else find (i - 1)
    in
      if tLen < mLen then (text, "")
      else
        case find (tLen - mLen) of
          SOME idx => (String.substring (text, 0, idx + 1), String.extract (text, idx + 1, NONE))
        | NONE => (text, "")
    end

  fun leadingBackticks (s : string) : int =
    let
      val n = String.size s
      fun go i = if i < n andalso String.sub (s, i) = #"`" then go (i + 1) else i
    in go 0 end

  fun updateFence (line : string, fenceLen : int) : int =
    let val k = leadingBackticks line
    in
      if fenceLen = 0 then (if k >= 3 then k else 0)
      else if k >= fenceLen andalso CharVector.all Char.isSpace (String.extract (line, k, NONE)) then 0
      else fenceLen
    end

  fun updatePre (line : string, fenceLen : int, inPre : bool) : bool =
    if fenceLen > 0 then inPre
    else if line = "<pre>" then true
    else if line = "</pre>" then false
    else inPre

  fun updateDetails (line : string, fenceLen : int, inPre : bool, inDetails : bool) : bool =
    if fenceLen > 0 orelse inPre then inDetails
    else if String.isPrefix "<details>" line andalso not (String.isSubstring "</details>" line) then true
    else if String.isSubstring "</details>" line then false
    else inDetails

  fun toLines (s : string) : string list =
    let
      val ls = String.fields (fn c => c = #"\n") s
    in
      case List.rev ls of
        "" :: revRest => List.rev revRest
      | _ => ls
    end

  fun packLineGroups (maxBytes : int, lines : string list) : string list list =
    let
      fun go ([], cur, _, acc) =
            List.rev (if List.null cur then acc else List.rev cur :: acc)
        | go (l :: rest, cur, curSz, acc) =
            let val sz = String.size l + 1
            in
              if not (List.null cur) andalso curSz + sz > maxBytes then
                go (rest, [l], sz, List.rev cur :: acc)
              else
                go (rest, l :: cur, curSz + sz, acc)
            end
    in
      go (lines, [], 0, [])
    end

  fun splitOnBlankLines (maxBytes : int, chunk : string) : string list =
    let
      val ls = toLines chunk
      fun collect ([], _, _, _, cur, acc) =
            List.rev (if List.null cur then acc else (String.concatWith "\n" (List.rev cur) ^ "\n\n") :: acc)
        | collect (l :: rest, fenceLen, inPre, inDetails, cur, acc) =
            let
              val f' = updateFence (l, fenceLen)
              val p' = updatePre (l, fenceLen, inPre)
              val d' = updateDetails (l, fenceLen, inPre, inDetails)
            in
              if fenceLen = 0 andalso not inPre andalso not inDetails andalso l = "" then
                let val nextAcc = if List.null cur then acc else (String.concatWith "\n" (List.rev cur) ^ "\n\n") :: acc
                in collect (rest, f', p', d', [], nextAcc) end
              else
                collect (rest, f', p', d', l :: cur, acc)
            end
      val paras = collect (ls, 0, false, false, [], [])
      val splitBig =
        List.concat
          (List.map (fn p =>
                       if String.size p <= maxBytes then [p]
                       else
                         let
                           val pls =
                             let
                               fun dropEnd [] = []
                                 | dropEnd ("" :: rest) = dropEnd rest
                                 | dropEnd xs = List.rev xs
                             in dropEnd (List.rev (toLines p)) end
                           val firstLine = case pls of l :: _ => l | [] => ""
                           val openFence = leadingBackticks firstLine
                         in
                           if openFence >= 3 andalso List.length pls >= 2 then
                             let
                               val fenceStr = CharVector.tabulate (openFence, fn _ => #"`")
                               val inner = List.take (List.tl pls, List.length pls - 2)
                               val lastLine = List.last pls
                               val closeFence =
                                 if leadingBackticks lastLine >= openFence
                                    andalso CharVector.all Char.isSpace (String.extract (lastLine, leadingBackticks lastLine, NONE))
                                 then lastLine else fenceStr
                               val overhead = String.size firstLine + String.size closeFence + 4
                               val gs = case packLineGroups (Int.max (512, maxBytes - overhead), inner) of [] => [[]] | xs => xs
                             in
                               List.map (fn g => firstLine ^ "\n"
                                                  ^ (if List.null g then "" else String.concatWith "\n" g ^ "\n")
                                                  ^ closeFence ^ "\n\n") gs
                             end
                           else
                             List.map (fn g => String.concatWith "\n" g ^ "\n\n")
                                      (packLineGroups (Int.max (512, maxBytes - 2), pls))
                         end)
                    paras)
      fun packParas ([], cur, _, acc) =
            List.rev (if List.null cur then acc else String.concat (List.rev cur) :: acc)
        | packParas (p :: rest, cur, curSz, acc) =
            let val sz = String.size p
            in
              if not (List.null cur) andalso curSz + sz > maxBytes then
                packParas (rest, [p], sz, String.concat (List.rev cur) :: acc)
              else
                packParas (rest, p :: cur, curSz + sz, acc)
            end
    in
      packParas (splitBig, [], 0, [])
    end

  fun subSplitChunk (maxBlock : int) (chunk : string) : string list =
    if String.size chunk <= maxBlock then [chunk]
    else
      let
        val ls = toLines chunk
        fun findPre (_, _, []) = NONE
          | findPre (i, fenceLen, l :: rest) =
              if fenceLen = 0 andalso l = "<pre>" then SOME i
              else findPre (i + 1, updateFence (l, fenceLen), rest)
        fun findEndPre (_, []) = NONE
          | findEndPre (i, l :: rest) = if l = "</pre>" then SOME i else findEndPre (i + 1, rest)
        fun findTable (i, a :: b :: rest) =
              if String.isPrefix "| " a andalso String.isPrefix "| ---" b then SOME i
              else findTable (i + 1, b :: rest)
          | findTable _ = NONE
      in
        case findPre (0, 0, ls) of
          SOME preIdx =>
            (case findEndPre (preIdx + 1, List.drop (ls, preIdx + 1)) of
               SOME endIdx =>
                 let
                   val preHead = List.take (ls, preIdx + 1)
                   val preBody = List.take (List.drop (ls, preIdx + 1), endIdx - preIdx - 1)
                   val preTail = List.drop (ls, endIdx + 1)
                   val contHeading =
                     case List.find (String.isPrefix "## ") preHead of
                       SOME h => h ^ " (continued)\n\n"
                     | NONE => ""
                   val groups = case packLineGroups (Int.max (1024, maxBlock - 256), preBody) of [] => [[]] | gs => gs
                   fun render (idx, g) =
                     let
                       val bodyStr = if List.null g then "" else "\n" ^ String.concatWith "\n" g
                     in
                       if idx = 0 then
                         String.concatWith "\n" preHead ^ bodyStr ^ "\n</pre>\n\n"
                       else
                         contHeading ^ "<pre>" ^ bodyStr ^ "\n</pre>\n\n"
                     end
                   val preChunks = List.tabulate (List.length groups, fn i => render (i, List.nth (groups, i)))
                   val tailChunks =
                     if List.all (fn l => Ascii.trim l = "") preTail then []
                     else subSplitChunk maxBlock (String.concatWith "\n" preTail ^ "\n")
                 in
                   preChunks @ tailChunks
                 end
             | NONE => splitOnBlankLines (maxBlock, chunk))
        | NONE =>
            (case findTable (0, ls) of
               SOME tblIdx =>
                 let
                   val beforeLines = List.take (ls, tblIdx)
                   val headerLines = List.take (List.drop (ls, tblIdx), 2)
                   fun takeRows ([], acc) = (List.rev acc, [])
                     | takeRows (l :: rest, acc) =
                         if String.isPrefix "| " l then takeRows (rest, l :: acc)
                         else (List.rev acc, l :: rest)
                   val (rowLines, afterLines) = takeRows (List.drop (ls, tblIdx + 2), [])
                 in
                   if List.length rowLines <= 1 then splitOnBlankLines (maxBlock, chunk)
                   else
                     let
                       val contHeading =
                         case List.find (String.isPrefix "## ") beforeLines of
                           SOME h => h ^ " (continued)\n\n"
                         | NONE => ""
                       val headerText = String.concatWith "\n" headerLines ^ "\n"
                       val groups = packLineGroups (Int.max (1024, maxBlock - 512 - String.size headerText), rowLines)
                       fun render (idx, g) =
                         if idx = 0 then
                           String.concatWith "\n" beforeLines ^ (if List.null beforeLines then "" else "\n")
                           ^ headerText ^ String.concatWith "\n" g ^ "\n\n"
                         else
                           contHeading ^ headerText ^ String.concatWith "\n" g ^ "\n\n"
                       val tblChunks = List.tabulate (List.length groups, fn i => render (i, List.nth (groups, i)))
                       val tailChunks =
                         if List.all (fn l => Ascii.trim l = "") afterLines then []
                         else subSplitChunk maxBlock (String.concatWith "\n" afterLines ^ "\n")
                     in
                       tblChunks @ tailChunks
                     end
                 end
             | NONE => splitOnBlankLines (maxBlock, chunk))
      end

  fun splitModuleChunks (maxBlock : int, body : string) : string * string list =
    let
      val ls = toLines body
      fun collect ([], _, _, _, cur, acc) =
            List.rev (if List.null cur then acc else (String.concatWith "\n" (List.rev cur) ^ "\n\n") :: acc)
        | collect (l :: rest, fenceLen, inPre, inDetails, cur, acc) =
            let
              val isHeading =
                fenceLen = 0 andalso not inPre andalso not inDetails
                andalso (String.isPrefix "## " l orelse String.isPrefix "### " l orelse String.isPrefix "#### " l)
              val f' = updateFence (l, fenceLen)
              val p' = updatePre (l, fenceLen, inPre)
              val d' = updateDetails (l, fenceLen, inPre, inDetails)
            in
              if isHeading andalso not (List.null cur) then
                collect (rest, f', p', d', [l], (String.concatWith "\n" (List.rev cur) ^ "\n") :: acc)
              else
                collect (rest, f', p', d', l :: cur, acc)
            end
      val rawChunks = collect (ls, 0, false, false, [], [])
      val (preamble, restChunks) =
        case rawChunks of
          [] => ("", [])
        | [only] =>
            (* A page with no `## ` headings: keep title + metadata table as preamble. *)
            let
              val pls = toLines only
              fun splitAfterTable ([], seenSep, acc) = (String.concatWith "\n" (List.rev acc) ^ "\n", "")
                | splitAfterTable (l :: rest, seenSep, acc) =
                    if String.isPrefix "| ---" l then splitAfterTable (rest, true, l :: acc)
                    else if seenSep andalso not (String.isPrefix "| " l) then
                      (String.concatWith "\n" (List.rev acc) ^ "\n\n", String.concatWith "\n" (l :: rest) ^ "\n")
                    else splitAfterTable (rest, seenSep, l :: acc)
              val (pre, tail) = splitAfterTable (pls, false, [])
            in
              if tail = "" then (only, []) else (pre, [tail])
            end
        | h :: t => (h, t)
      val expanded = List.concat (List.map (subSplitChunk maxBlock) restChunks)
      fun isBareSection (s : string) : bool =
        case List.filter (fn l => Ascii.trim l <> "") (toLines s) of
          [l] => String.isPrefix "## " l
        | _ => false
      fun mergeBare [] = []
        | mergeBare [x] = [x]
        | mergeBare (x :: y :: rest) =
            if isBareSection x andalso String.size x + String.size y <= maxBlock then
              mergeBare ((x ^ y) :: rest)
            else x :: mergeBare (y :: rest)
    in
      (preamble, mergeBare expanded)
    end

  fun extractHtmlAnchors (text : string) : string list =
    let
      val needle = "<a name=\""
      val nLen = String.size needle
      val tLen = String.size text
      fun findClose j =
        if j + 6 > tLen then NONE
        else if String.substring (text, j, 6) = "\"></a>" then SOME j
        else findClose (j + 1)
      fun go (i, acc) =
        if i + nLen > tLen then List.rev acc
        else if String.substring (text, i, nLen) = needle then
          case findClose (i + nLen) of
            SOME j => go (j + 6, String.substring (text, i + nLen, j - i - nLen) :: acc)
          | NONE => go (i + 1, acc)
        else go (i + 1, acc)
    in
      go (0, [])
    end

  fun unescapeMdHeading (s : string) : string =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else if String.sub (s, i) = #"\\" andalso i + 1 < n then
          go (i + 2, String.str (String.sub (s, i + 1)) :: acc)
        else if i + 5 <= n andalso String.substring (s, i, 5) = "&amp;" then
          go (i + 5, "&" :: acc)
        else go (i + 1, String.str (String.sub (s, i)) :: acc)
    in
      go (0, [])
    end

  fun extractSectionHeadingAnchors (text : string) : string list =
    let
      fun go ([], _, _, acc) = List.rev acc
        | go (l :: rest, fenceLen, inPre, acc) =
            let
              val f' = updateFence (l, fenceLen)
              val p' = updatePre (l, fenceLen, inPre)
              val acc' =
                if fenceLen = 0 andalso not inPre andalso String.isPrefix "## " l then
                  P.headingAnchor (unescapeMdHeading (String.extract (l, 3, NONE))) :: acc
                else acc
            in
              go (rest, f', p', acc')
            end
    in
      go (toLines text, 0, false, [])
    end

  fun splitModulePage (origPath : string, text : string) : file list * (string * string) list =
    let
      val splitLimit = pageLimit - 8192
    in
      if String.size text <= splitLimit then ([(origPath, text)], [])
      else
        let
          val (body, footer) = extractFooter text
          val maxBlock = pageLimit - 28672
          val partBudget = pageLimit - 24576 - String.size footer
          val (preamble, blocks) = splitModuleChunks (maxBlock, body)
          fun pack ([], _, cur, _, acc) =
                List.rev (List.rev cur :: acc)
            | pack (b :: rest, idx, cur, curSz, acc) =
                let
                  val sz = String.size b
                  val canBreak = not (List.null cur) orelse (idx = 0 andalso String.size preamble > 2048)
                in
                  if canBreak andalso curSz + sz > partBudget then
                    pack (rest, idx + 1, [b], sz, List.rev cur :: acc)
                  else
                    pack (rest, idx, b :: cur, curSz + sz, acc)
                end
          val packed = pack (blocks, 0, [], String.size preamble, [])
          val total = List.length packed
        in
          if total <= 1 then ([(origPath, text)], [])
          else
            let
              val baseNoExt = String.substring (origPath, 0, String.size origPath - 3)
              fun partPath k = if k = 0 then origPath else baseNoExt ^ "-p" ^ Int.toString k ^ ".md"
              val headingTitle =
                case toLines preamble of
                  l :: _ => if String.isPrefix "# " l then String.extract (l, 2, NONE) else origPath
                | [] => origPath
              fun navBar idx =
                "Parts: "
                ^ String.concatWith " &middot; "
                    (List.tabulate (total, fn j =>
                       let val lbl = Int.toString (j + 1)
                       in if j = idx then "**" ^ lbl ^ "**" else "[" ^ lbl ^ "](" ^ fileOfPath (partPath j) ^ ")" end))
                ^ "\n\n"
              fun ensureBlankEnd s =
                if s = "" then ""
                else if String.isSuffix "\n\n" s then s
                else if String.isSuffix "\n" s then s ^ "\n"
                else s ^ "\n\n"
              val parts =
                List.tabulate (total, fn idx =>
                  let
                    val p = partPath idx
                    val chunkText = ensureBlankEnd (String.concat (List.nth (packed, idx)))
                    val fullText =
                      if idx = 0 then ensureBlankEnd (preamble ^ navBar 0 ^ chunkText) ^ footer
                      else "# " ^ headingTitle ^ " (part " ^ Int.toString (idx + 1) ^ " of " ^ Int.toString total ^ ")\n\n"
                           ^ ensureBlankEnd (navBar idx ^ chunkText) ^ footer
                  in
                    (p, fullText)
                  end)
              val explicitEntries =
                List.concat (List.map (fn (p, t) => List.map (fn a => (origPath ^ "#" ^ a, p)) (extractHtmlAnchors t)) parts)
              val headingEntries =
                List.concat (List.map (fn (p, t) => List.map (fn a => (origPath ^ "#" ^ a, p)) (extractSectionHeadingAnchors t)) parts)
              (* Keep first occurrence for heading anchors (e.g. `## Interface` before `## Interface (continued)`). *)
              val (_, allEntriesRev) =
                List.foldl (fn ((k, p), (seen, acc)) =>
                              if StringSet.member (seen, k) then (seen, acc)
                              else (StringSet.add (seen, k), (k, p) :: acc))
                           (StringSet.empty, []) (explicitEntries @ headingEntries)
            in
              (parts, List.rev allEntriesRev)
            end
        end
    end

  fun rewriteLinkTarget (curPath : string, origOfCur : string option,
                         anchorMap : string StringMap.map,
                         outerRewrites : (string * string StringMap.map) list,
                         target : string) : string =
    let
      fun findHash i =
        if i >= String.size target then NONE
        else if String.sub (target, i) = #"#" then SOME i
        else findHash (i + 1)
    in
      if String.isPrefix "#" target then
        (case origOfCur of
           NONE => target
         | SOME orig =>
             (case StringMap.find (anchorMap, orig ^ target) of
                SOME destPart => if destPart = curPath then target else relHref (curPath, destPart) ^ target
              | NONE => target))
      else
        case findHash 0 of
          NONE => target
        | SOME h =>
            let
              val pageRef = String.substring (target, 0, h)
              val anchorPart = String.extract (target, h, NONE)
              fun stripUps (s, ups) =
                if String.isPrefix "../" s then stripUps (String.extract (s, 3, NONE), ups ^ "../")
                else (ups, s)
              val (ups, bare) = stripUps (pageRef, "")
              val curDir = dirOfPath curPath
              val resolvedKey =
                if ups = "" andalso not (CharVector.exists (fn c => c = #"/") bare) andalso curDir <> "" then
                  curDir ^ "/" ^ bare ^ anchorPart
                else bare ^ anchorPart
            in
              case StringMap.find (anchorMap, resolvedKey) of
                SOME destPart =>
                  if destPart = curPath then anchorPart
                  else if ups = "" andalso curDir <> "" andalso not (CharVector.exists (fn c => c = #"/") bare) then
                    relHref (curPath, destPart) ^ anchorPart
                  else ups ^ destPart ^ anchorPart
              | NONE =>
                  let
                    val relRoot =
                      if curDir = "" then ""
                      else String.concat (List.map (fn _ => "../") (String.fields (fn c => c = #"/") curDir))
                    fun tryOuter [] = target
                      | tryOuter ((prefix, oMap) :: rest) =
                          let
                            val pfx =
                              if String.isPrefix prefix pageRef then SOME prefix
                              else if relRoot <> "" andalso String.isPrefix (relRoot ^ prefix) pageRef then SOME (relRoot ^ prefix)
                              else NONE
                          in
                            case pfx of
                              SOME matched =>
                                let val subPage = String.extract (pageRef, String.size matched, NONE)
                                in
                                  case StringMap.find (oMap, subPage ^ anchorPart) of
                                    SOME destPart => matched ^ destPart ^ anchorPart
                                  | NONE => tryOuter rest
                                end
                            | NONE => tryOuter rest
                          end
                  in
                    tryOuter outerRewrites
                  end
            end
    end

  fun rewriteLinksInFile (curPath : string, origOfCur : string option,
                          anchorMap : string StringMap.map,
                          outerRewrites : (string * string StringMap.map) list,
                          text : string) : string =
    let
      fun rewritePreLine (line : string) : string =
        let
          val n = String.size line
          val needle = "href=\""
          val nLen = String.size needle
          fun findQuote j = if j >= n then NONE else if String.sub (line, j) = #"\"" then SOME j else findQuote (j + 1)
          fun go (i, acc) =
            if i + nLen > n then String.concat (List.rev (String.extract (line, i, NONE) :: acc))
            else if String.substring (line, i, nLen) = needle then
              case findQuote (i + nLen) of
                SOME j =>
                  let
                    val tgt = String.substring (line, i + nLen, j - i - nLen)
                    val tgt' = rewriteLinkTarget (curPath, origOfCur, anchorMap, outerRewrites, tgt)
                  in
                    go (j + 1, "\"" :: tgt' :: needle :: acc)
                  end
              | NONE => go (i + 1, String.str (String.sub (line, i)) :: acc)
            else go (i + 1, String.str (String.sub (line, i)) :: acc)
        in
          go (0, [])
        end
      fun rewriteMdLine (line : string) : string =
        let
          val n = String.size line
          fun countTicks i = if i < n andalso String.sub (line, i) = #"`" then countTicks (i + 1) else i
          fun findParen j =
            if j >= n then NONE
            else if String.sub (line, j) = #")" then SOME j
            else if Char.isSpace (String.sub (line, j)) then NONE
            else findParen (j + 1)
          fun go (i, codeTicks, acc) =
            if i >= n then String.concat (List.rev acc)
            else if codeTicks > 0 then
              if String.sub (line, i) = #"`" then
                let val j = countTicks i
                in go (j, if j - i = codeTicks then 0 else codeTicks, String.substring (line, i, j - i) :: acc) end
              else go (i + 1, codeTicks, String.str (String.sub (line, i)) :: acc)
            else if String.sub (line, i) = #"\\" andalso i + 1 < n then
              go (i + 2, 0, String.substring (line, i, 2) :: acc)
            else if String.sub (line, i) = #"`" then
              let val j = countTicks i
              in go (j, j - i, String.substring (line, i, j - i) :: acc) end
            else if i + 1 < n andalso String.sub (line, i) = #"]" andalso String.sub (line, i + 1) = #"(" then
              (case findParen (i + 2) of
                 SOME j =>
                   let
                     val tgt = String.substring (line, i + 2, j - i - 2)
                     val tgt' = rewriteLinkTarget (curPath, origOfCur, anchorMap, outerRewrites, tgt)
                   in
                     go (j + 1, 0, ")" :: tgt' :: "](" :: acc)
                   end
               | NONE => go (i + 2, 0, "](" :: acc))
            else go (i + 1, 0, String.str (String.sub (line, i)) :: acc)
        in
          go (0, 0, [])
        end
      val trailingNewline = String.isSuffix "\n" text
      fun walk ([], _, _, acc) =
            String.concatWith "\n" (List.rev acc) ^ (if trailingNewline then "\n" else "")
        | walk (l :: rest, fenceLen, inPre, acc) =
            let
              val f' = updateFence (l, fenceLen)
              val p' = updatePre (l, fenceLen, inPre)
              val l' =
                if fenceLen > 0 then l
                else if inPre then rewritePreLine l
                else rewriteMdLine l
            in
              walk (rest, f', p', l' :: acc)
            end
    in
      walk (toLines text, 0, false, [])
    end

  fun scanDiskSplitSigAnchors (docRoot : string) : string StringMap.map =
    let
      val sigDir = docRoot ^ "/sig"
      val isD = OS.FileSys.isDir sigDir handle OS.SysErr _ => false
    in
      if not isD then StringMap.empty
      else
        let
          val d = OS.FileSys.openDir sigDir
          fun readAll acc = case OS.FileSys.readDir d of SOME n => readAll (n :: acc) | NONE => (OS.FileSys.closeDir d; acc)
          val names = ListSort.sort String.compare (readAll [])
          val splitBases =
            List.mapPartial (fn n =>
                               if String.isSuffix "-p1.md" n then
                                 SOME (String.substring (n, 0, String.size n - 6))
                               else NONE)
                            names
        in
          List.foldl
            (fn (baseName, m) =>
               let
                 val origRel = "sig/" ^ baseName ^ ".md"
                 val partFiles =
                   List.filter (fn n => n = baseName ^ ".md"
                                        orelse (String.isPrefix (baseName ^ "-p") n andalso String.isSuffix ".md" n))
                               names
               in
                 List.foldl
                   (fn (fname, m') =>
                      let
                        val partRel = "sig/" ^ fname
                        val content = FileIo.readText (sigDir ^ "/" ^ fname) handle IO.Io _ => ""
                        val m'' =
                          List.foldl (fn (a, mp) => StringMap.insert (mp, origRel ^ "#" ^ a, partRel))
                                     m' (extractHtmlAnchors content)
                      in
                        List.foldl (fn (a, mp) =>
                                      let val k = origRel ^ "#" ^ a
                                      in if StringMap.member (mp, k) then mp else StringMap.insert (mp, k, partRel) end)
                                   m'' (extractSectionHeadingAnchors content)
                      end)
                   m partFiles
               end)
            StringMap.empty splitBases
        end
    end

  (* ---- the global index of identifiers ---- *)
  datatype targetKind =
      ModuleTarget of {page : string}
    | MemberTarget of {signat : string, page : string, anchor : string}

  type occurrence = {
    name : string,
    sortKey : string,
    kind : string,
    library : string,
    rel : string,
    target : targetKind
  }

  (* Every public module (signature, structure including nested structures and
     aliases, functor) and every member specified by a public signature
     (values, types, datatypes, constructors, exceptions, substructures).
     Modules are bucketed by the start of their full name; members of inline
     substructures (e.g. `ST.atime`) are bucketed by their leaf name. *)
  fun occurrencesOfLibrary (outDirOpt : string option)
                           ({name = libName, dir, rel} : {name : string, dir : string, rel : string}) : occurrence list =
    let
      val rel' = P.normalise rel
      val isPublic = publicOf dir
      val modules = load dir
      val sigs = signaturesOf isPublic modules
      val (_, index, _, envAt) = envOfUsing isPublic (modules, "", [], [], NONE, [])
      fun anchorPartsForSig (s : I.signatureRecord) : string StringMap.map =
        let
          val sigName = #name s
          val origPage = R.sigPage sigName
          val diskSigDir =
            case outDirOpt of
              SOME outDir =>
                let val d = outDir ^ "/" ^ rel' ^ "/sig"
                in if OS.FileSys.isDir d handle OS.SysErr _ => false then SOME d else NONE end
            | NONE => NONE
        in
          case diskSigDir of
            SOME sigDir =>
              let
                val p1 = sigDir ^ "/" ^ sigName ^ "-p1.md"
                val diskSplit = OS.FileSys.access (p1, []) handle OS.SysErr _ => false
              in
                if not diskSplit then StringMap.empty
                else
                  let
                    val d = OS.FileSys.openDir sigDir
                    fun readAll acc = case OS.FileSys.readDir d of SOME n => readAll (n :: acc) | NONE => (OS.FileSys.closeDir d; acc)
                    val partFiles =
                      ListSort.sort String.compare
                        (List.filter (fn n => n = sigName ^ ".md"
                                              orelse (String.isPrefix (sigName ^ "-p") n andalso String.isSuffix ".md" n))
                                     (readAll []))
                  in
                    List.foldl
                      (fn (fname, m) =>
                         let
                           val partRel = "sig/" ^ fname
                           val content = FileIo.readText (sigDir ^ "/" ^ fname) handle IO.Io _ => ""
                         in
                           List.foldl (fn (a, mp) => StringMap.insert (mp, a, partRel)) m (extractHtmlAnchors content)
                         end)
                      StringMap.empty partFiles
                  end
              end
          | NONE =>
              let
                val savedDiags = !DocDiag.all
                val text = P.signaturePage (envAt "../", libName) s
                val () = DocDiag.all := savedDiags
                val (_, entries) = splitModulePage (origPage, text)
              in
                List.foldl (fn ((k, partRel), m) =>
                              if String.isPrefix (origPage ^ "#") k then
                                StringMap.insert (m, String.extract (k, String.size origPage + 1, NONE), partRel)
                              else m)
                           StringMap.empty entries
              end
        end
      val sigOccs =
        List.concat
          (List.map (fn s : I.signatureRecord =>
                       let
                         val anchorParts = anchorPartsForSig s
                         val defaultPage = R.sigPage (#name s)
                         val self =
                           {name = #name s, sortKey = #name s, kind = "sig",
                            library = libName, rel = rel',
                            target = ModuleTarget {page = defaultPage}}
                         val members =
                           List.concat
                             (List.map (fn e : I.entryRecord =>
                                          let
                                            val qualified = String.concatWith "." (#path e @ [#name e])
                                            fun occ (bound, path, leaf, shown) =
                                              let
                                                val anc = DocAnchor.anchor {bound = bound, path = path, name = leaf}
                                                val pg = Option.getOpt (StringMap.find (anchorParts, anc), defaultPage)
                                              in
                                                {name = shown, sortKey = leaf, kind = DocAnchor.kindPrefix bound,
                                                 library = libName, rel = rel',
                                                 target = MemberTarget {signat = #name s, page = pg, anchor = anc}}
                                              end
                                          in
                                            occ (I.BEntry (#kind e), #path e, #name e, qualified)
                                            :: List.map (fn c : I.con =>
                                                           occ (I.BCon, #path e, #name c,
                                                                String.concatWith "." (#path e @ [#name c])))
                                                        (#cons e)
                                          end)
                                       (P.entriesOf (#body s)))
                       in
                         self :: members
                       end)
                    sigs)
      val strOccs =
        List.map (fn (strName, page) =>
                    {name = strName, sortKey = strName, kind = "str",
                     library = libName, rel = rel',
                     target = ModuleTarget {page = page}})
                 (StringMap.toList (#strPages index))
      val funOccs =
        List.mapPartial (fn I.Functor f =>
                              if isPublic (#name f) then
                                SOME {name = #name f, sortKey = #name f, kind = "fun",
                                      library = libName, rel = rel',
                                      target = ModuleTarget {page = R.funPage (#name f)}}
                              else NONE
                          | _ => NONE)
                        modules
    in
      sigOccs @ strOccs @ funOccs
    end

  (* The letter bucket an identifier belongs to: its first ASCII letter,
     `unicode` for a non-ASCII start byte, or `symbols`. *)
  fun letterOf (key : string) : string =
    let
      val c = if key = "" then #"?" else String.sub (key, 0)
    in
      if Ident.isStartAscii c then String.str (Char.toLower c)
      else if Ident.isStartByte c then "unicode"
      else "symbols"
    end

  fun compareTarget (a : occurrence, b : occurrence) : order =
    case (#target a, #target b) of
      (ModuleTarget {page = p1}, ModuleTarget {page = p2}) =>
        (case String.compare (#library a, #library b) of
           EQUAL => (case String.compare (p1, p2) of EQUAL => String.compare (#rel a, #rel b) | ord => ord)
         | ord => ord)
    | (ModuleTarget _, MemberTarget _) => LESS
    | (MemberTarget _, ModuleTarget _) => GREATER
    | (MemberTarget {signat = s1, anchor = a1, ...}, MemberTarget {signat = s2, anchor = a2, ...}) =>
        (case String.compare (s1, s2) of
           EQUAL =>
             (case String.compare (#library a, #library b) of
                EQUAL => (case String.compare (a1, a2) of EQUAL => String.compare (#rel a, #rel b) | ord => ord)
              | ord => ord)
         | ord => ord)

  fun lessOcc (a : occurrence, b : occurrence) : bool =
    let
      val lka = String.map Char.toLower (#sortKey a)
      val lkb = String.map Char.toLower (#sortKey b)
    in
      case String.compare (lka, lkb) of
        LESS => true
      | GREATER => false
      | EQUAL =>
          (case String.compare (#sortKey a, #sortKey b) of
             LESS => true
           | GREATER => false
           | EQUAL =>
               let
                 val lna = String.map Char.toLower (#name a)
                 val lnb = String.map Char.toLower (#name b)
               in
                 case String.compare (lna, lnb) of
                   LESS => true
                 | GREATER => false
                 | EQUAL =>
                     (case String.compare (#name a, #name b) of
                        LESS => true
                      | GREATER => false
                      | EQUAL =>
                          (case String.compare (#kind a, #kind b) of
                             LESS => true
                           | GREATER => false
                           | EQUAL => compareTarget (a, b) = LESS))
               end)
    end

  type indexNav = {slug : string, label : string}

  (* Sub-bucket within an ASCII letter (0..27), monotonic with lowercased sortKey:
     0 for 1-char or non-alpha 2nd char before 'a' (`s`, `s'`, `s0`, `s_`, `S.Foo`),
     1..26 for 'a'..'z', 27 for non-ASCII 2nd byte. *)
  fun subBucket (key : string) : int =
    if String.size key < 2 then 0
    else
      let val c = Char.toLower (String.sub (key, 1))
      in
        if c >= #"a" andalso c <= #"z" then Char.ord c - Char.ord #"a" + 1
        else if Char.ord c < Char.ord #"a" then 0
        else 27
      end

  fun bucketLetter (b : int) : string = String.str (Char.chr (Char.ord #"a" + b - 1))

  (* Build the global index pages (filenames relative to `index/`, e.g. `a.md`,
     `sa-si.md`) and the ordered navigation entries for `README.md` and each
     page's header bar. Letters whose body exceeds `pageLimit - 8192` are
     automatically split on clean 2-character alphabetical boundaries using an
     optimal balanced minimax partition so every page stays under `pageLimit`. *)
  fun globalIndexPages (allOccs : occurrence list) : file list * indexNav list =
    let
      val splitLimit = pageLimit - 8192
      val occs = sort lessOcc allOccs
      fun formatTarget (o' : occurrence) : string =
        case #target o' of
          ModuleTarget {page} =>
            "[" ^ M.code (#library o') ^ "](" ^ P.normalise ("../" ^ #rel o' ^ "/" ^ page) ^ ")"
        | MemberTarget {signat, page, anchor} =>
            "[" ^ signat ^ "](" ^ P.normalise ("../" ^ #rel o' ^ "/" ^ page)
            ^ "#" ^ anchor ^ ") (" ^ M.code (#library o') ^ ")"
      fun dedupTargets ([] : occurrence list) : occurrence list = []
        | dedupTargets [x] = [x]
        | dedupTargets (x :: (rest as y :: _)) =
            if compareTarget (x, y) = EQUAL then dedupTargets rest else x :: dedupTargets rest
      (* Group adjacent sorted occurrences sharing (sortKey, name, kind). *)
      fun groupSorted ([] : occurrence list) : occurrence list list = []
        | groupSorted (x :: rest) =
            let
              fun take ([] : occurrence list, acc : occurrence list) = (List.rev acc, [])
                | take (y :: ys, acc) =
                    if #sortKey y = #sortKey x andalso #name y = #name x andalso #kind y = #kind x
                    then take (ys, y :: acc)
                    else (List.rev acc, y :: ys)
              val (g, rem) = take (rest, [x])
            in
              g :: groupSorted rem
            end
      fun renderGroup (g : occurrence list) : string * string * int =
        let
          val first = List.hd g
          val line =
            "- " ^ M.code (#name first) ^ " (" ^ #kind first ^ "): "
            ^ String.concatWith ", " (List.map formatTarget (dedupTargets g)) ^ "\n"
        in
          (#sortKey first, line, String.size line)
        end
      (* Partition sorted occurrences by letter bucket in one linear pass. *)
      val byLetterMap =
        List.foldl (fn (o', m) =>
                      let val l = letterOf (#sortKey o')
                      in StringMap.insert (m, l, o' :: Option.getOpt (StringMap.find (m, l), [])) end)
                   StringMap.empty occs
      val orderedLetters =
        sort (fn (a, b) =>
                (a <> "symbols" andalso b = "symbols") orelse
                (a <> "symbols" andalso b <> "symbols" andalso a < b))
             (List.map #1 (StringMap.toList byLetterMap))
      (* Fallback line-level split if a non-alpha bucket or a single 2-char
         bucket ever exceeds `splitLimit` on its own. *)
      fun splitEvenly (slugBase : string, headingBase : string, lines : (string * string * int) list) =
        let
          fun pack (lim : int) =
            let
              fun go ([], cur, curSz, acc) =
                    List.rev (if List.null cur then acc else (List.rev cur, curSz) :: acc)
                | go ((_, line, sz) :: rest, cur, curSz, acc) =
                    if not (List.null cur) andalso curSz + sz > lim then
                      go (rest, [line], sz, (List.rev cur, curSz) :: acc)
                    else
                      go (rest, line :: cur, curSz + sz, acc)
            in
              go (lines, [], 0, [])
            end
          val parts = pack splitLimit
          fun labelParts (_, []) = []
            | labelParts (i, (ls, _) :: rest) =
                let val s = slugBase ^ "-" ^ Int.toString i
                in {slug = s, label = s, heading = headingBase ^ " (" ^ Int.toString i ^ ")",
                    body = String.concat ls} :: labelParts (i + 1, rest) end
        in
          labelParts (1, parts)
        end
      fun chunksForLetter (l : string) =
        let
          val mine = List.rev (Option.getOpt (StringMap.find (byLetterMap, l), []))
          val rendered = List.map renderGroup (groupSorted mine)
          val totalSize = List.foldl (fn ((_, _, sz), acc) => acc + sz) 0 rendered
          val headingBase = if l = "symbols" then "symbolic identifiers" else capitalised l
        in
          if totalSize <= splitLimit then
            [{slug = l, label = l, heading = headingBase, body = String.concat (List.map #2 rendered)}]
          else if l = "symbols" orelse l = "unicode" then
            splitEvenly (l, headingBase, rendered)
          else
            let
              (* Group into contiguous 2-char sub-buckets 0..27 (monotonic in rendered). *)
              fun makeBuckets [] = []
                | makeBuckets ((sk, line, sz) :: rest) =
                    let
                      val b = subBucket sk
                      fun take ([], ls, s) = (List.rev ls, s, [])
                        | take ((sk', line', sz') :: ys, ls, s) =
                            if subBucket sk' = b then take (ys, line' :: ls, s + sz')
                            else (List.rev ls, s, (sk', line', sz') :: ys)
                      val (ls, s, rem) = take (rest, [line], sz)
                    in
                      (b, ls, s) :: makeBuckets rem
                    end
              val buckets = makeBuckets rendered
              val m = List.length buckets
              val maxBucket = List.foldl (fn ((_, _, s), mx) => Int.max (s, mx)) 0 buckets
            in
              if m < 2 orelse maxBucket > splitLimit then
                splitEvenly (l, headingBase, rendered)
              else
                let
                  val bvec = Vector.fromList buckets
                  val prefix =
                    let
                      val arr = Array.array (m + 1, 0)
                      fun fill i =
                        if i = m then ()
                        else (Array.update (arr, i + 1, Array.sub (arr, i) + #3 (Vector.sub (bvec, i)));
                              fill (i + 1))
                    in
                      fill 0;
                      Array.vector arr
                    end
                  fun rangeSum (i, j) = Vector.sub (prefix, j) - Vector.sub (prefix, i)
                  fun solveK (k : int) : int * int list =
                    let
                      val inf = totalSize + 1
                      val cost = Array.array ((k + 1) * (m + 1), inf)
                      val prev = Array.array ((k + 1) * (m + 1), 0)
                      fun idx (r, j) = r * (m + 1) + j
                      fun init j =
                        if j > m then ()
                        else (Array.update (cost, idx (1, j), rangeSum (0, j));
                              Array.update (prev, idx (1, j), 0);
                              init (j + 1))
                      val () = init 1
                      fun stepR r =
                        if r > k then ()
                        else
                          let
                            fun stepJ j =
                              if j > m then ()
                              else
                                let
                                  fun bestI (i, bestC, bestP) =
                                    if i >= j then (bestC, bestP)
                                    else
                                      let val c = Int.max (Array.sub (cost, idx (r - 1, i)), rangeSum (i, j))
                                      in if c < bestC then bestI (i + 1, c, i) else bestI (i + 1, bestC, bestP) end
                                  val (bc, bp) = bestI (r - 1, inf, r - 1)
                                in
                                  Array.update (cost, idx (r, j), bc);
                                  Array.update (prev, idx (r, j), bp);
                                  stepJ (j + 1)
                                end
                          in
                            stepJ r;
                            stepR (r + 1)
                          end
                      val () = stepR 2
                      fun backtrack (r, j, acc) =
                        if r = 0 then acc
                        else
                          let val p = Array.sub (prev, idx (r, j))
                          in backtrack (r - 1, p, p :: acc) end
                    in
                      (Array.sub (cost, idx (k, m)), backtrack (k, m, [m]))
                    end
                  fun findSplit k =
                    let val (mx, pts) = solveK k
                    in if mx <= splitLimit orelse k >= m then (k, pts) else findSplit (k + 1) end
                  val (k, pts) = findSplit 2
                  fun buildChunks (chunkIdx, prevHi, p1 :: (rest as p2 :: _)) =
                        let
                          val bHi = #1 (Vector.sub (bvec, p2 - 1))
                          fun concatRange i =
                            if i >= p2 then [] else #2 (Vector.sub (bvec, i)) @ concatRange (i + 1)
                          val body = String.concat (concatRange p1)
                          val (slug, heading) =
                            if chunkIdx = 0 andalso bHi = 0 then (l, headingBase)
                            else
                              let
                                val lo = if chunkIdx = 0 then 1 else Int.max (1, prevHi + 1)
                                val hi = if chunkIdx = k - 1 then 26 else Int.min (26, Int.max (lo, bHi))
                              in
                                if lo > 26 then
                                  (l ^ "-other", headingBase ^ " (other)")
                                else
                                  let
                                    val s =
                                      if lo = hi then l ^ bucketLetter lo
                                      else l ^ bucketLetter lo ^ "-" ^ l ^ bucketLetter hi
                                  in
                                    (s, headingBase ^ " (" ^ s ^ ")")
                                  end
                              end
                        in
                          {slug = slug, label = slug, heading = heading, body = body}
                          :: buildChunks (chunkIdx + 1, bHi, rest)
                        end
                    | buildChunks _ = []
                in
                  buildChunks (0, 0, pts)
                end
            end
        end
      val chunks = List.concat (List.map chunksForLetter orderedLetters)
      val nav = List.map (fn {slug, label, ...} => {slug = slug, label = label}) chunks
      fun renderPage {slug, label = _, heading, body} =
        (slug ^ ".md",
         "# Index: " ^ heading ^ "\n\n"
         ^ "[Overview](../README.md) &middot; "
         ^ String.concatWith " "
             (List.map (fn {slug = s, label = lbl} =>
                          if s = slug then "**" ^ lbl ^ "**" else "[" ^ lbl ^ "](" ^ s ^ ".md)")
                       nav)
         ^ "\n\n" ^ body
         ^ "\n---\n\n<sub>Generated by runedoc; do not edit.</sub>\n")
    in
      (List.map renderPage chunks, nav)
    end

  (* ---- the whole tree ---- *)
  fun components (path : string) : string list =
    List.filter (fn c => c <> "" andalso c <> ".") (String.fields (fn c => c = #"/") (P.normalise path))

  (* From the root of the output up to the directory that the paths of the
     sources are relative to. *)
  fun upFrom (out : string) : string = String.concat (List.map (fn _ => "../") (components out))

  (* The first paragraph of a comment, which is the sentence an index uses. *)
  fun firstPara (doc : I.doc) : T.inline list option =
    case List.find (fn T.Para _ => true | _ => false) doc of
      SOME (T.Para is) => if List.null is then NONE else SOME is
    | _ => NONE

  (* README.md is the overview of the library, and the page GitHub renders for
     its directory. The heading is the library's name. An HTML comment
     `<!-- Area: NAME -->` names the area and is not rendered; a paragraph
     `Area: NAME` names it the same way. The first paragraph is the short
     description and the rest is the long one. A missing file is NONE. A file
     that does not begin with a heading is reported here, with an empty name. *)
  fun loadReadme (dir : string) : {title : string, doc : I.doc} option =
    let
      val path = dir ^ "/README.md"
      val text = FileIo.readText path
      val span = {file = path, start = 0, stop = 0}
      val lines = String.fields (fn c => c = #"\n") text
      fun blank l = List.all Char.isSpace (String.explode l)
      fun dropBlanks ls =
        case ls of
          l :: rest => if blank l then dropBlanks rest else ls
        | [] => []
      val trim = Ascii.trim
      fun heading l =
        if String.isPrefix "# " l then SOME (trim (String.extract (l, 2, NONE))) else NONE
      (* A whole line `<!-- Area: NAME -->`. GitHub does not render it. *)
      fun areaComment l =
        let
          val t = trim l
          val openC = "<!--"
          val closeC = "-->"
          val key = "Area:"
        in
          if String.size t >= String.size openC + String.size closeC
             andalso String.isPrefix openC t andalso String.isSuffix closeC t then
            let
              val inner = trim (String.substring (t, String.size openC,
                                                  String.size t - String.size openC - String.size closeC))
            in
              if String.isPrefix key inner then SOME (trim (String.extract (inner, String.size key, NONE)))
              else NONE
            end
          else NONE
        end
      fun bodyOf rest =
        case dropBlanks rest of
          l :: more =>
            (case areaComment l of
               SOME area => "Area: " ^ area ^ "\n\n" ^ String.concatWith "\n" more
             | NONE => String.concatWith "\n" (l :: more))
        | [] => ""
      fun parsed body =
        let
          val doc = T.parse (fn why => DocDiag.error (span, why)) body
          val () =
            List.app (fn T.Artifact _ =>
                           DocDiag.error (span, "`Figure:` is only permitted in `.sml` doc comments, not in `README.md`")
                       | T.Reserved {keyword = "Figure", ...} =>
                           DocDiag.error (span, "`Figure:` is only permitted in `.sml` doc comments, not in `README.md`")
                       | _ => ())
                     doc
        in
          doc
        end
      fun bad () =
        (DocDiag.error (span, "a library's README.md begins with its name, `# Debug Adapter Protocol`");
         {title = "", doc = []})
    in
      case dropBlanks lines of
        [] => SOME (bad ())
      | l :: rest =>
          SOME (case heading l of
                  SOME t => if t = "" then bad () else {title = t, doc = parsed (bodyOf rest)}
                | NONE => bad ())
    end
    handle IO.Io _ => NONE

  (* The name, the area and the short description of a library, from its
     README.md. The rest of the file is the long description, which the
     library's own page shows after the short one and the overview does not.
     An empty area means the library is left out of the overview; the reason
     has been reported. *)
  fun described (dir : string) : {area : string, title : string, blurb : string} =
    let
      val path = dir ^ "/README.md"
      val span = {file = path, start = 0, stop = 0}
      fun fail () = {area = "", title = "", blurb = ""}
      fun areaOf doc = case P.areaOf doc of SOME a => if a = "" then NONE else SOME a | NONE => NONE
    in
      case loadReadme dir of
        NONE =>
          (DocDiag.error (span, "a library's README.md is its overview, and begins with its name, `# Debug Adapter Protocol`");
           fail ())
      | SOME {title = "", ...} => fail ()
      | SOME {title, doc} =>
          (case (areaOf doc, firstPara doc) of
             (SOME a, SOME is) => {area = a, title = title, blurb = M.cell (fn _ => NONE) is}
           | (area, short) =>
               (if not (isSome area) then
                  DocDiag.error (span, "a library's README.md names its area, `<!-- Area: Testing -->`")
                else ();
                if not (isSome short) then
                  DocDiag.error (span, "a library's README.md gives its short description, one paragraph")
                else ();
                fail ()))
    end

  (* The title of the library's pages. The heading of README.md is that name.
     `--title` is the name of a library that has no README.md, and when both
     are given they are the same heading. *)
  fun pageTitle (dir : string, asked : string option) : {title : string, overview : I.doc} =
    let
      val span = {file = dir ^ "/README.md", start = 0, stop = 0}
      fun fallback asked' =
        case asked' of SOME t => t | NONE => List.last (String.tokens (fn c => c = #"/") dir) handle Empty => dir
    in
      case (loadReadme dir, asked) of
        (NONE, asked') => {title = fallback asked', overview = []}
      | (SOME {title = "", doc}, asked') => {title = fallback asked', overview = doc}
      | (SOME {title = t, doc}, NONE) => {title = t, overview = doc}
      | (SOME {title = t, doc}, SOME asked') =>
          if t = asked' then {title = t, overview = doc}
          else (DocDiag.error (span, "--title gives " ^ asked' ^ " and the heading of README.md is " ^ t);
                {title = t, overview = doc})
    end

  (* Top-level library dependency page (`docs/lib/depends.md`): direct
     `requires` from each library's `library.build`, plus an implicit dependency
     on `basis` for every non-`basis` library when `basis` is part of the
     overview, followed by cycle-safe global transitive reduction. *)
  fun overviewDepends (libs : {name : string, dir : string, area : string} list) : string =
    let
      val libSet = List.foldl (fn (l, s) => StringSet.add (s, #name l)) StringSet.empty libs
      val hasBasis = StringSet.member (libSet, "basis")
      val areaMap = List.foldl (fn (l, m) => StringMap.insert (m, #name l, #area l)) StringMap.empty libs
      fun areaOf (name : string) = Option.getOpt (StringMap.find (areaMap, name), "")
      val succMap =
        List.foldl (fn (l, m) =>
                      let
                        val reqs =
                          List.mapPartial
                            (fn w =>
                               let val d = #name (BasisManifest.importOf w)
                               in if d <> #name l andalso StringSet.member (libSet, d) then SOME d else NONE end)
                            (DocElab.requiresOf (#dir l))
                        val withBasis =
                          if hasBasis andalso #name l <> "basis" then reqs @ ["basis"] else reqs
                      in
                        StringMap.insert (m, #name l, distinctStrings withBasis)
                      end)
                   StringMap.empty libs
      fun succOf (name : string) = Option.getOpt (StringMap.find (succMap, name), [])
      val rawCount = List.foldl (fn (l, n) => n + List.length (succOf (#name l))) 0 libs
      fun reachFrom (start : string) : StringSet.set =
        let
          fun dfs ([], seen) = seen
            | dfs (x :: xs, seen) =
                if StringSet.member (seen, x) then dfs (xs, seen)
                else dfs (succOf x @ xs, StringSet.add (seen, x))
        in
          dfs (succOf start, StringSet.empty)
        end
      val reachMap =
        List.foldl (fn (l, m) => StringMap.insert (m, #name l, reachFrom (#name l))) StringMap.empty libs
      fun reachOf (name : string) = Option.getOpt (StringMap.find (reachMap, name), StringSet.empty)
      val reducedMap =
        List.foldl (fn (l, m) =>
                      let
                        val s = succOf (#name l)
                        val kept =
                          List.filter (fn v => not (List.exists (fn w => w <> v andalso StringSet.member (reachOf w, v)) s)) s
                      in
                        StringMap.insert (m, #name l, kept)
                      end)
                   StringMap.empty libs
      fun reducedOf (name : string) = Option.getOpt (StringMap.find (reducedMap, name), [])
      val reducedEdges =
        List.concat (List.map (fn l => List.map (fn v => (#name l, v)) (reducedOf (#name l))) libs)
      val areas = distinctStrings (List.map #area libs)
      fun libsOf (a : string) = List.filter (fn l => #area l = a) libs
      val areaIds =
        List.foldl (fn ((a, k), m) => StringMap.insert (m, a, "a" ^ Int.toString k))
                   StringMap.empty
                   (ListPair.zip (areas, List.tabulate (List.length areas, fn k => k)))
      fun areaId (a : string) = Option.getOpt (StringMap.find (areaIds, a), "a")
      val libIds =
        List.foldl (fn ((l, k), m) => StringMap.insert (m, #name l, "n" ^ Int.toString k))
                   StringMap.empty
                   (ListPair.zip (libs, List.tabulate (List.length libs, fn k => k)))
      fun libId (name : string) = Option.getOpt (StringMap.find (libIds, name), "n")
      fun mermaid (lines : string list) : string =
        "```mermaid\n" ^ String.concatWith "\n" lines ^ "\n```\n\n"
      val areaEdges =
        List.foldl (fn ((u, v), acc) =>
                      let val (a, b) = (areaOf u, areaOf v)
                      in
                        if a = b then acc
                        else
                          case List.find (fn (a', b', _) => a' = a andalso b' = b) acc of
                            SOME _ => List.map (fn (a', b', n) => if a' = a andalso b' = b then (a', b', n + 1) else (a', b', n)) acc
                          | NONE => acc @ [(a, b, 1)]
                      end)
                   [] reducedEdges
      val areaEdges =
        sort (fn ((a, b, _), (a', b', _)) =>
                case String.compare (a, a') of
                  LESS => true | GREATER => false | EQUAL => String.compare (b, b') = LESS)
             areaEdges
      fun areaGraph () =
        mermaid (["flowchart LR"]
                 @ List.map (fn a => "  " ^ areaId a ^ "[\"" ^ a ^ "<br>(" ^ Int.toString (List.length (libsOf a)) ^ ")\"]") areas
                 @ List.map (fn (a, b, n) => "  " ^ areaId a ^ " -- " ^ Int.toString n ^ " --> " ^ areaId b) areaEdges)
      fun areaSection (a : string) =
        let
          val here = libsOf a
          val intraEdges =
            List.concat (List.map (fn l => List.mapPartial (fn v => if areaOf v = a then SOME (#name l, v) else NONE)
                                                           (reducedOf (#name l))) here)
          val extEdges =
            List.concat (List.map (fn l => List.mapPartial (fn v => if areaOf v <> a then SOME (#name l, v) else NONE)
                                                           (reducedOf (#name l))) here)
          val extSet = List.foldl (fn ((_, v), s) => StringSet.add (s, v)) StringSet.empty extEdges
          val externals = List.filter (fn l => StringSet.member (extSet, #name l)) libs
        in
          "## " ^ M.escape a ^ "\n\n"
          ^ mermaid (["flowchart TD"]
                     @ List.map (fn l => "  " ^ libId (#name l) ^ "[\"" ^ #name l ^ "\"]") here
                     @ List.map (fn l => "  " ^ libId (#name l) ^ "([\"" ^ #name l ^ "\"])") externals
                     @ List.map (fn (u, v) => "  " ^ libId u ^ " --> " ^ libId v) intraEdges
                     @ List.map (fn (u, v) => "  " ^ libId u ^ " -.-> " ^ libId v) extEdges)
        end
      val foundationText =
        if hasBasis then "Every library other than `basis` implicitly depends on `basis`. "
        else ""
      val leafText =
        if hasBasis then ", leaving libraries with no other dependencies pointing directly to `basis`"
        else ""
    in
      "# What depends on what\n\n"
      ^ "[Libraries](README.md)\n\n"
      ^ "In each area diagram, a square node is a library in that area (named as `rune --library NAME` takes it)\n"
      ^ "and a rounded node is a direct dependency in another area. A solid arrow points to a dependency\n"
      ^ "in the same area, and a dashed arrow points to a dependency in another area.\n\n"
      ^ foundationText ^ "An arrow that a path of other arrows already implies is left out, so that what\n"
      ^ "is left is the shape of the libraries rather than a wall of lines: the "
      ^ Int.toString rawCount ^ " requirements between the " ^ Int.toString (List.length libs)
      ^ " libraries become " ^ Int.toString (List.length reducedEdges) ^ " arrows" ^ leafText ^ ".\n\n"
      ^ "## The areas\n\n"
      ^ "How the areas rest on each other; each node shows an area and how many libraries it has, and\n"
      ^ "the number on an arrow is how many reduced cross-area dependencies lead from the one to the other.\n\n"
      ^ areaGraph ()
      ^ String.concat (List.map areaSection areas)
      ^ "---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"
    end

  (* docs/lib/README.md, docs/lib/depends.md and docs/lib/index/*.md: the
     libraries grouped by area, the library dependency graph, plus one global
     index over every public signature, structure, functor and signature member
     across all listed libraries. The order of the areas, and of the libraries
     in one, is the order they were asked for. The name of a row is the heading
     of the library's README.md, and the name in code is what `rune --library`
     takes. *)
  fun overviewIn (outDirOpt : string option)
                 (pages : {name : string, dir : string, rel : string} list)
                 : {readme : string, depends : string, index : file list} =
    let
      fun insert ((area, row), []) = [(area, [row])]
        | insert ((area, row), (a, rows) :: rest) =
            if a = area then (a, rows @ [row]) :: rest
            else (a, rows) :: insert ((area, row), rest)
      val describedPages = List.map (fn p => (p, described (#dir p))) pages
      val groups =
        List.foldl (fn ((p, {area, title, blurb}), acc) =>
                      let val row = ["[" ^ M.escape title ^ "](" ^ #rel p ^ "/README.md) " ^ M.code (#name p), blurb]
                      in if area = "" then acc else insert ((area, row), acc) end)
                   [] describedPages
      val libs =
        List.mapPartial (fn ({name, dir, ...}, {area, ...}) =>
                           if area = "" then NONE else SOME {name = name, dir = dir, area = area})
                        describedPages
      val dependsText = overviewDepends libs
      val occs = List.concat (List.map (occurrencesOfLibrary outDirOpt) pages)
      val (indexFiles, nav) = globalIndexPages occs
      fun section (area, rows) = "## " ^ M.escape area ^ "\n\n" ^ M.table (["Library", ""], rows)
      val indexBar =
        if List.null nav then ""
        else "Index: "
             ^ String.concatWith " " (List.map (fn {slug, label} => "[" ^ label ^ "](index/" ^ slug ^ ".md)") nav)
             ^ "\n\n"
      val readmeText =
        "# Libraries\n\n"
        ^ "The libraries that come with Rune, grouped by what they are for. Each is a\n"
        ^ "directory of `lib/` with a library.build, documented from the signatures it is\n"
        ^ "built from. A program asks for one by name, `rune --library NAME`; the Basis\n"
        ^ "Library is what every program starts with.\n\n"
        ^ "[What depends on what](depends.md)\n\n"
        ^ indexBar
        ^ String.concat (List.map section groups)
        ^ "---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"
      val allFiles =
        ("README.md", readmeText)
        :: ("depends.md", dependsText)
        :: List.map (fn (p, text) => ("index/" ^ p, text)) indexFiles
      val () =
        ignore (List.foldl (fn ((path, _), seen) =>
                              let val key = String.map Char.toLower path
                              in
                                if StringMap.member (seen, key)
                                then (DocDiag.error (Source.noSpan, "two generated files differ only in case: " ^ path); seen)
                                else StringMap.insert (seen, key, ())
                              end)
                           StringMap.empty allFiles)
      val () =
        List.app (fn (path, text) =>
                    if String.isSuffix ".md" path andalso String.size text > pageLimit then
                      DocDiag.error (Source.noSpan, path ^ " has " ^ Int.toString (String.size text) ^
                                                    " bytes; GitHub renders pages up to about " ^ Int.toString pageLimit)
                    else ()) allFiles
    in
      {readme = readmeText, depends = dependsText, index = indexFiles}
    end

  fun overview pages = overviewIn NONE pages

  (* Every anchor of a page once, and every link to a page and an anchor that
     are there. pages: the pages that exist, or NONE when only some pages were
     made and links to others cannot be judged. *)
  fun verifyLinks (env : P.env, pages : string list option, checkArtifacts : bool) : unit =
    let
      val anchors = List.rev (!(#anchors env))
      val () =
        ignore (List.foldl (fn ((page, a, span), seen) =>
                              let val key = page ^ "#" ^ a
                              in
                                if StringMap.member (seen, key)
                                then (DocDiag.error (span, "the anchor " ^ a ^ " is on " ^ page ^
                                                           " twice: two names that differ only in case"); seen)
                                else StringMap.insert (seen, key, ())
                              end)
                           StringMap.empty anchors)
      val known = List.foldl (fn ((page, a, _), m) => StringMap.insert (m, page ^ "#" ^ a, ())) StringMap.empty anchors
      val made = List.foldl (fn ((page, _, _), m) => StringMap.insert (m, page, ())) StringMap.empty anchors
      fun exists page = case pages of SOME ps => List.exists (fn p => p = page) ps | NONE => true
    in
      List.app (fn (page, a, span) =>
                  if not checkArtifacts andalso String.isPrefix "fig/" page then ()
                  else if not (exists page) then
                    DocDiag.error (span, "a link leads to " ^ page ^ ", which is not generated")
                  else if a <> "" andalso (isSome pages orelse StringMap.member (made, page))
                          andalso not (StringMap.member (known, page ^ "#" ^ a)) then
                    DocDiag.error (span, "a link leads to " ^ page ^ "#" ^ a ^ ", which is not there")
                  else ())
               (List.rev (!(#links env)))
    end

  fun verify (env : P.env, pages : string list option) : unit = verifyLinks (env, pages, true)

  (* ---- every specified member has a check ---- *)
  (* For every structure that claims a signature, every value and exception
     that the signature specifies itself (what it includes is the business of
     the claim to the included signature) has a check whose label begins with
     `Structure.member/`. A structure that is another structure by name
     (`structure LargeInt = IntInf`) is checked under either name. Returns the
     number of members that have checks; the missing ones are errors. *)
  fun coverageOf isPublic (modules : I.module list, claims : DocClaims.claim list, index : R.index,
                  sites : DocTests.site list, tests : string) : int =
    let
      val scopes = List.foldl (fn (s : DocTests.site, m) => StringMap.insert (m, #scope s, ())) StringMap.empty sites
      fun aliasOf name =
        case structAt (modules, dotted name) of
          SOME {rhs = I.Alias t, ...} => SOME t
        | _ => NONE
      (* the public structures that are bound to this one by name: Math is Real.Math *)
      fun aliasesOf name =
        List.mapPartial (fn I.Struct {name = n, rhs = I.Alias t, ...} => if t = name andalso isPublic n then SOME n else NONE
                          | _ => NONE) modules
      val covered = ref 0
      (* a structure that claims a signature in a comment or is ascribed it;
         not one that has it only through `structure A = B`, which is B's *)
      fun check (c : DocClaims.claim) =
        if #isFunctor c orelse #origin c = "inherited" then ()
        else
          List.app (fn e : I.entryRecord =>
                      if #kind e <> I.Val andalso #kind e <> I.Exception then ()
                      else
                        let
                          val member = String.concatWith "." (#path e @ [#name e])
                          fun has n = StringMap.member (scopes, n ^ "." ^ member)
                        in
                          if has (#name c) orelse (case aliasOf (#name c) of SOME t => has t | NONE => false)
                             orelse List.exists has (aliasesOf (#name c))
                          then covered := !covered + 1
                          else DocDiag.error (#span e, "no check labelled \"" ^ #name c ^ "." ^ member ^ "/...\" in " ^ tests
                                                       ^ " (" ^ #name c ^ " implements " ^ #signat c ^ ")")
                        end)
                   (P.entriesOf (R.bodyOf (index, #signat c)))
    in
      List.app check claims;
      !covered
    end

  (* ---- the types that are one type ---- *)
  (* names: every type of the library with the stamp of its type name and its
     arity (DocElab.typeNames). A type name that has several names is a row:
     the name of the top level first, or else the shortest. *)
  (* Why a name is a name of its type (D7, and the owner's decision of
     2026-09-21 that types are one type only where the specification has it
     so): the signature of the structure, with the `where type`s of its
     claim, says which type it is; or the top level is defined to have the
     type of that structure; or the structure is another structure by name,
     which the specification leaves to the implementation; or nothing says
     so, the specification keeps the type abstract, and the library shows
     what it is made of. *)
  datatype reason = BySignature | ByTopLevel | ByChoice | Leak

  fun typesPage isPublic (env : P.env, title : string, modules : I.module list, lib : DocElab.library,
                 names : (string * int * int) list) : string =
    let
      val page = "types.md"
      (* a structure on the way to the type is another public structure by name *)
      fun isAlias (path : string list) =
        let
          fun upTo k = k >= 1 andalso
                       ((case structAt (modules, List.take (path, k)) of
                           SOME {rhs = I.Alias t, ...} => isPublic (List.hd (dotted t))
                         | _ => false)
                        orelse upTo (k - 1))
        in
          upTo (List.length path)
        end
      fun reasonOf (name : string, topLevel : string list) : reason =
        let
          val parts = String.fields (fn c => c = #".") name
          val path = List.take (parts, List.length parts - 1)
          val ty = List.last parts
          (* what the claims of the structures on the way say *)
          fun determined k =
            k >= 1 andalso
            (List.exists (fn c : DocClaims.claim =>
                            #name c = String.concatWith "." (List.take (path, k)) andalso not (#isFunctor c)
                            andalso DocElab.typeSpecOf lib (#signat c ^ (if #realisations c = "" then "" else " " ^ #realisations c),
                                                            List.drop (path, k), ty) = SOME DocElab.Determined)
                         (#claims env)
             orelse determined (k - 1))
        in
          if determined (List.length path) then BySignature
          else if isAlias path then ByChoice
          else if List.exists (fn t => t = ty) topLevel then ByTopLevel
          else Leak
        end
      (* Where a type is documented: with the signature that the structure
         claims, or one around it; the longest structure first. A type of a
         structure that no signature specifies is not the library's to show. *)
      fun target (name : string) : R.target option =
        let
          val parts = String.fields (fn c => c = #".") name
          fun from k =
            if k < 1 then NONE
            else
              let
                val structure' = String.concatWith "." (List.take (parts, k))
                val rest = List.drop (parts, k)
                val (sub, ty) = (List.take (rest, List.length rest - 1), List.last rest)
                fun first [] = NONE
                  | first ((c : DocClaims.claim) :: cs) =
                      if #name c <> structure' orelse #isFunctor c then first cs
                      else (case R.typeAt (#index env, R.sigPage (#signat c), R.bodyOf (#index env, #signat c), sub, ty) of
                              SOME t => SOME t
                            | NONE => first cs)
              in
                case first (#claims env) of SOME t => SOME t | NONE => from (k - 1)
              end
        in
          from (List.length parts - 1)
        end
      fun link n = Option.map (fn t => P.href (env, page, t, Source.noSpan)) (target n)
      fun qualified (n : string) = CharVector.exists (fn c => c = #".") n
      fun better (a : string, b : string) =
        if qualified a <> qualified b then not (qualified a)
        else String.size a < String.size b orelse (String.size a = String.size b andalso a < b)
      val names = List.filter (fn (n, _, _) => not (qualified n) orelse isSome (target n)) names
      val groups =
        List.foldl (fn ((name, stamp, arity), m) =>
                      IntMap.insert (m, stamp, case IntMap.find (m, stamp) of
                                                 SOME (a, ns) => (a, name :: ns)
                                               | NONE => (arity, [name])))
                   IntMap.empty names
      (* The name a row stands under: that of the top level, or else the type
         that nothing else determines, which is where it is defined
         (`Word8.word`, not `BinIO.elem`); the shortest of several. *)
      fun defines n = not (qualified n) orelse reasonOf (n, []) = Leak
      fun first (a : string, b : string) =
        if qualified a <> qualified b then not (qualified a)
        else if defines a <> defines b then defines a
        else better (a, b)
      val rows =
        List.mapPartial (fn (arity, ns) =>
                           case sort first ns of
                             first :: (rest as _ :: _) => SOME (arity, first, rest)
                           | _ => NONE)
                        (IntMap.values groups)
      val rows = sort (fn ((_, a : string, _), (_, b, _)) => String.map Char.toLower a < String.map Char.toLower b
                                                           orelse (String.map Char.toLower a = String.map Char.toLower b andalso a < b)) rows
      (* every other name of a row with its reason; the names of the top level in the row *)
      val reasoned =
        List.map (fn (arity, first, rest) =>
                    let val top = List.filter (not o qualified) (first :: rest)
                    in (arity, first, List.map (fn n => (n, if qualified n then reasonOf (n, top) else ByTopLevel)) rest) end)
                 rows
      fun count r = List.length (List.filter (fn (_, r') => r' = r) (List.concat (List.map #3 reasoned)))
      (* the types that a signature leaves abstract and that are a record, a
         tuple or the like for a program: they are one type with no other
         name, and show what they are made of all the same *)
      val made =
        List.concat
          (List.map (fn c : DocClaims.claim =>
                       if #isFunctor c orelse #origin c = "inherited" then []
                       else
                         List.mapPartial (fn (sub, ty) =>
                                            let val path = String.fields (fn ch => ch = #".") (#name c) @ sub
                                            in
                                              (* `General.unit` is the `unit` of the top level, which is defined to be one *)
                                              if DocElab.showsItsMaking lib (path, ty)
                                                 andalso not (DocElab.showsItsMaking lib ([], ty))
                                              then SOME (String.concatWith "." (path @ [ty]))
                                              else NONE
                                            end)
                                         (DocElab.abstractTypesOf lib (#signat c ^ (if #realisations c = "" then "" else " " ^ #realisations c))))
                    (#claims env))
      val made = StringSet.toList (List.foldl (fn (n, s) => StringSet.add (s, n)) StringSet.empty made)
      val labels = [(BySignature, "required by the signature"), (ByTopLevel, "required of the top level"),
                    (ByChoice, "the implementation's choice"), (Leak, "abstract in the specification")]
      fun vars 0 = ""
        | vars 1 = "'a "
        | vars n = "(" ^ String.concatWith ", " (List.tabulate (n, fn i => "'" ^ String.str (Char.chr (Char.ord #"a" + i)))) ^ ") "
      fun shown arity n = case link n of
                            SOME href => "[" ^ M.code (vars arity ^ n) ^ "](" ^ href ^ ")"
                          | NONE => M.code (vars arity ^ n)
    in
      "# Types that are one type\n\n"
      ^ "[" ^ M.escape title ^ "](README.md)\n\n"
      ^ "Types with several names: a value of one is a value of the others, and a function on one takes\n"
      ^ "them all. They are found by elaborating the library and comparing the type names, so the table\n"
      ^ "says what is the case and not only what is meant. A type that abbreviates more than a name, such\n"
      ^ "as a reader or a record, is not listed. Every name says why it is a name of its type:\n\n"
      ^ "- **required by the signature** (" ^ Int.toString (count BySignature) ^ "): the signature of the structure, with the `where type`\n"
      ^ "  of its declaration in the specification, says which type it is, as `CharVector.vector` is `string`;\n"
      ^ "- **required of the top level** (" ^ Int.toString (count ByTopLevel) ^ "): the top level is defined to have the type of that\n"
      ^ "  structure, as `int` is `Int.int`;\n"
      ^ "- **the implementation's choice** (" ^ Int.toString (count ByChoice) ^ "): the structure is another structure by name, which the\n"
      ^ "  specification leaves open, as `LargeWord` is `Word64` here; a program that relies on it is not portable;\n"
      ^ "- **abstract in the specification** (" ^ Int.toString (count Leak) ^ "): nothing says which type it is, and the library shows\n"
      ^ "  what it is made of. A program that relies on it is not portable, and the type checker of another\n"
      ^ "  system rejects it. There should be none of these.\n\n"
      ^ M.table (["Type", "Also"],
                 List.map (fn (arity, first, rest) =>
                             [shown arity first,
                              String.concatWith "<br>"
                                (List.mapPartial (fn (r, label) =>
                                                    case List.filter (fn (_, r') => r' = r) rest of
                                                      [] => NONE
                                                    | ns => SOME ("*" ^ label ^ ":* " ^ String.concatWith ", " (List.map (shown arity o #1) ns)))
                                                 labels)])
                          reasoned)
      ^ (if List.null made then ""
         else "## Types that show what they are made of\n\n"
              ^ "The specification keeps these types abstract, and for a program they are a record, a tuple or a\n"
              ^ "function: a program can take them apart, and is not portable when it does. There should be none\n"
              ^ "of these either (" ^ Int.toString (List.length made) ^ ").\n\n"
              ^ String.concatWith ", " (List.map (shown 0) made) ^ "\n\n")
      ^ "---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"
    end

  (* ---- the notes ---- *)
  fun dedupNotes (notes : DocNotes.note list) : DocNotes.note list =
    List.foldl (fn (n, acc) =>
                  (* a declaration of several names has its note once for each: keep one *)
                  if List.exists (fn m : DocNotes.note => #id m = #id n andalso #kind m = #kind n andalso #structure' m = #structure' n
                                                          andalso #member m <> #member n
                                                          andalso #start (#span m) = #start (#span n) andalso #file m = #file n) acc
                  then acc else acc @ [n])
               [] notes

  fun readingsPage (env : P.env, title : string, notes : DocNotes.note list, labels : DocNotes.labels option) : string =
    let
      val page = "readings.md"
      fun link c = case R.resolve (#index env, "", [], []) c of
                     R.Target t => SOME (P.href (env, page, t, Source.noSpan))
                   | _ => NONE
      fun whereOf (n : DocNotes.note) =
        let
          val target =
            if #signat n = "" then NONE
            else if #member n = "" then SOME {page = R.sigPage (#signat n), anchor = ""}
            else
              let val names = String.fields (fn c => c = #".") (#member n)
              in
                R.memberAt (#index env, R.sigPage (#signat n), R.bodyOf (#index env, #signat n),
                            List.take (names, List.length names - 1), List.last names)
              end
          val shown = (if #signat n = "" then "" else #signat n) ^ (if #member n = "" then "" else "." ^ #member n)
        in
          (case target of
             SOME t => "[" ^ M.code shown ^ "](" ^ P.href (env, page, t, #span n) ^ ")"
           | NONE => if shown = "" then "" else M.code shown)
          ^ (if #structure' n = "" then "" else (if shown = "" then "" else ", ") ^ "in " ^ M.code (#structure' n))
        end
      (* the text without the id it begins with *)
      fun textOf (n : DocNotes.note) =
        case #text n of
          T.Code _ :: rest => M.cell link rest
        | is => M.cell link is
      fun pinned (n : DocNotes.note) =
        case labels of
          SOME ls => if DocNotes.isPinned ls n then "" else " *(no check pins it)*"
        | NONE => ""
      fun byId (a : DocNotes.note, b : DocNotes.note) = String.compare (#id a, #id b) = LESS
      fun section (kind, heading, intro) =
        case sort byId (List.filter (fn n : DocNotes.note => #kind n = kind) notes) of
          [] => ""
        | ns =>
            "## " ^ heading ^ "\n\n" ^ intro ^ "\n\n"
            ^ String.concat (List.map (fn n : DocNotes.note =>
                                         "- " ^ M.code (#id n) ^ (if #differs n then " (the suite differs)" else "")
                                         ^ " &mdash; " ^ whereOf n ^ textOf n ^ pinned n ^ "\n") ns)
            ^ "\n"
    in
      "# How the library reads its specification\n\n"
      ^ "[" ^ M.escape title ^ "](README.md)\n\n"
      ^ "The notes of the documentation, from the comments of the library. The name of a note is the label of\n"
      ^ "the check of the test suite that pins it, where there is one.\n\n"
      ^ section ("Reading", "Readings", "Where the text is silent, ambiguous or contradicts itself, and what it is taken to say.")
      ^ section ("Erratum", "Errata", "Where the specification is wrong.")
      ^ section ("Deviation", "Deviations", "Where the library departs from the specification.")
      ^ section ("Implementation", "Choices of the implementation", "What the specification leaves open, and what the library does.")
      ^ section ("Limitation", "Limitations", "What is missing or only partly there.")
      ^ "---\n\n<sub>Generated by runedoc; do not edit.</sub>\n"
    end

  (* ---- documented in full ---- *)
  (* Every signature of a library is documented in full: what is otherwise
     only counted in coverage.md is an error for it -- an entry without
     documentation, a function without a usage head, a first paragraph that
     is too long for a summary, a reference that leads nowhere -- so that a
     signature added is documented as the others are. *)
  val summaryLimit = 160

  fun checkDocumented (sigs : I.signatureRecord list) : unit =
    List.app (fn s : I.signatureRecord =>
                (if List.null (#doc s) then DocDiag.error (#span s, "signature " ^ #name s ^ " has no comment") else ();
                 List.app (fn e : I.entryRecord =>
                             let
                               val what = I.kindName (#kind e) ^ " " ^ String.concatWith "." (#path e @ [#name e])
                               val summary = T.plain (P.summaryOf (#doc e))
                             in
                               if not (P.isDocumented e) then
                                 DocDiag.error (#span e, what ^ " of " ^ #name s ^ " is not documented")
                               else if P.isFunction e andalso List.null (#heads e) then
                                 DocDiag.error (#span e, what ^ " is a function whose description shows no usage, such as `" ^ #name e ^ " x`")
                               else if String.size summary > summaryLimit then
                                 DocDiag.error (#span e, "the first paragraph of " ^ what ^ " has " ^ Int.toString (String.size summary)
                                                         ^ " characters; it is the summary, of at most " ^ Int.toString summaryLimit)
                               else ()
                             end)
                          (P.entriesOf (#body s))))
             sigs

  (* The structure that the examples of a signature are read in. *)
  fun exampleStructureOf (claims : DocClaims.claim list, sigStatus : string -> string) : string -> string option =
    DocExamples.structureOf (claims, fn c : DocClaims.claim => case #status c of SOME st => st | NONE => sigStatus (#signat c))

  (* ---- what depends on what ---- *)
  (* The graph the library's index records: a node is one source file (named by
     the public modules it declares), or a merged 1-to-1 structure-signature
     pair `Str : SIG` (or `Name` when both have the same name) when merging
     keeps the graph acyclic, and an edge is a `requires`. A file that declares
     nothing public is left out, and what it needs is added to what needs it,
     so that the graph is of the library a program sees and not of the
     plumbing. An edge that a path already implies is left out (the transitive
     reduction of the post-merge DAG). The areas are those of the signatures. *)
  datatype fileDecl = SigDecl of string | StrDecl of string | FunDecl of string

  fun dependsPage isPublic (env : P.env, title : string, dir : string,
                            entries : BasisManifest.entry list,
                            modules : I.module list,
                            claims : DocClaims.claim list,
                            areaOfModule : string -> string option) : string =
    let
      val entries = List.filter (fn e : BasisManifest.entry => #when e <> BasisManifest.Seal) entries
      val distinct = distinctStrings
      fun distinctInts (xs : int list) : int list =
        let
          val (_, revAcc) =
            List.foldl (fn (x, (seen, acc)) =>
                          if IntSet.member (seen, x) then (seen, acc)
                          else (IntSet.add (seen, x), x :: acc))
                       (IntSet.empty, []) xs
        in List.rev revAcc end
      val declMapRev =
        List.foldl (fn (m, mp) =>
                      let
                        fun add (f, d) =
                          let val key = P.normalise f
                          in StringMap.insert (mp, key, d :: Option.getOpt (StringMap.find (mp, key), [])) end
                      in
                        case m of
                          I.Signature r => if isPublic (#name r) then add (#file r, SigDecl (#name r)) else mp
                        | I.Struct r => if isPublic (#name r) then add (#file r, StrDecl (#name r)) else mp
                        | I.Functor r => if isPublic (#name r) then add (#file r, FunDecl (#name r)) else mp
                        | I.Decl _ => mp
                      end)
                   StringMap.empty modules
      val declMap = StringMap.map List.rev declMapRev
      fun declsOf (f : string) : fileDecl list =
        Option.getOpt (StringMap.find (declMap, P.normalise (dir ^ "/" ^ f)), [])
      fun sigsOf (f : string) : string list =
        List.mapPartial (fn SigDecl n => SOME n | _ => NONE) (declsOf f)
      fun strsOf (f : string) : string list =
        List.mapPartial (fn StrDecl n => SOME n | _ => NONE) (declsOf f)
      fun funsOf (f : string) : string list =
        List.mapPartial (fn FunDecl n => SOME n | _ => NONE) (declsOf f)
      fun modulesOf (f : string) : string list =
        List.map (fn SigDecl n => n | StrDecl n => n | FunDecl n => n) (declsOf f)
      (* every file that provides a name: `OS` is a structure and a signature,
         and a file that needs the name needs both, as the loader does *)
      val owner =
        List.foldl (fn (e : BasisManifest.entry, m) =>
                      List.foldl (fn (p, m) =>
                                    StringMap.insert (m, p, #file e :: Option.getOpt (StringMap.find (m, p), [])))
                                 m (#provides e))
                   StringMap.empty entries
      val needs =
        List.foldl (fn (e : BasisManifest.entry, m) =>
                      StringMap.insert (m, #file e,
                                        distinct (List.filter (fn f => f <> #file e)
                                                              (List.concat
                                                                 (List.map (fn r => Option.getOpt (StringMap.find (owner, r), []))
                                                                           (#requires e ()))))))
                   StringMap.empty entries
      fun needsOf (f : string) = Option.getOpt (StringMap.find (needs, f), [])
      val files = List.mapPartial (fn e : BasisManifest.entry =>
                                     if List.null (modulesOf (#file e)) then NONE else SOME (#file e))
                                  entries
      (* the public files a file needs, through the plumbing between them *)
      fun expand (f : string) : string list =
        let
          fun go ([], _, acc) = List.rev acc
            | go (g :: rest, seen, acc) =
                if StringMap.member (seen, g) then go (rest, seen, acc)
                else if List.null (modulesOf g) then go (needsOf g @ rest, StringMap.insert (seen, g, ()), acc)
                else go (rest, StringMap.insert (seen, g, ()), g :: acc)
        in
          go (needsOf f, StringMap.insert (StringMap.empty, f, ()), [])
        end
      val succ = List.foldl (fn (f, m) => StringMap.insert (m, f, expand f)) StringMap.empty files
      fun succOf (f : string) = Option.getOpt (StringMap.find (succ, f), [])
      val rawFileReqs = List.foldl (fn (f, n) => n + List.length (succOf f)) 0 files
      (* ---- 1-to-1 structure-signature merging with cycle guard ---- *)
      fun isOneToOne (strName : string, sigName : string) : bool =
        if CharVector.exists (fn c => c = #".") strName then false
        else
          let
            val sigsClaimed =
              distinct
                (List.mapPartial (fn c : DocClaims.claim =>
                                    if not (#isFunctor c) andalso #name c = strName then SOME (#signat c) else NONE)
                                 claims)
            val claimants =
              List.foldl (fn (c : DocClaims.claim, acc) =>
                            if #signat c <> sigName then acc
                            else
                              let val k = (#isFunctor c, #name c)
                              in if List.exists (fn k' => k' = k) acc then acc else k :: acc end)
                         [] claims
          in
            sigsClaimed = [sigName] andalso claimants = [(false, strName)]
          end
      fun areaOfFile (f : string) : string =
        case List.mapPartial areaOfModule (modulesOf f) of
          a :: _ => a
        | [] => "Not in an area"
      (* the label of an unmerged file: the module, the 1-to-1 same-file pair,
         the modules, or the family they are *)
      fun labelOf (f : string) : string =
        case (sigsOf f, strsOf f, funsOf f) of
          ([sigName], [strName], []) =>
            if isOneToOne (strName, sigName) then
              if strName = sigName then strName else strName ^ " : " ^ sigName
            else
              String.concatWith "<br>" (modulesOf f)
        | _ =>
            (case modulesOf f of
               [one] => one
             | ms =>
                 let
                   fun prefix (p, []) = p
                     | prefix (p, m :: rest) =
                         let
                           fun common (i) = if i < String.size p andalso i < String.size m
                                               andalso String.sub (p, i) = String.sub (m, i)
                                            then common (i + 1) else i
                         in prefix (String.substring (p, 0, common 0), rest) end
                   val p = case ms of m :: rest => prefix (m, rest) | [] => ""
                 in
                   if List.length ms >= 4 andalso String.size p >= 3
                   then p ^ "* (" ^ Int.toString (List.length ms) ^ ")"
                   else String.concatWith "<br>" ms
                 end)
      fun isSignatureFile (f : string) =
        not (List.null (sigsOf f)) andalso List.null (strsOf f) andalso List.null (funsOf f)
      val fileIdxMap =
        List.foldl (fn ((f, k), m) => StringMap.insert (m, f, k))
                   StringMap.empty
                   (ListPair.zip (files, List.tabulate (List.length files, fn k => k)))
      fun fileIdx (f : string) = StringMap.find (fileIdxMap, f)
      type gnode = {id : int, pos : int, label : string, area : string, isSig : bool}
      val initNodeMap =
        List.foldl (fn ((f, k), m) =>
                      IntMap.insert (m, k,
                                     {id = k, pos = k, label = labelOf f,
                                      area = areaOfFile f, isSig = isSignatureFile f}))
                   IntMap.empty
                   (ListPair.zip (files, List.tabulate (List.length files, fn k => k)))
      val initAdjMap =
        List.foldl (fn ((f, k), m) =>
                      IntMap.insert (m, k, distinctInts (List.mapPartial fileIdx (succOf f))))
                   IntMap.empty
                   (ListPair.zip (files, List.tabulate (List.length files, fn k => k)))
      val sigFilesByName =
        List.foldl (fn (f, m) =>
                      case (sigsOf f, strsOf f, funsOf f) of
                        ([sigName], [], []) =>
                          StringMap.insert (m, sigName, Option.getOpt (StringMap.find (m, sigName), []) @ [f])
                      | _ => m)
                   StringMap.empty files
      val candidates =
        let
          val raw =
            List.concat
              (List.mapPartial
                 (fn fStr =>
                    case (sigsOf fStr, strsOf fStr, funsOf fStr) of
                      ([], [strName], []) =>
                        let
                          val sigNames =
                            distinct
                              (List.mapPartial (fn c : DocClaims.claim =>
                                                  if not (#isFunctor c) andalso #name c = strName
                                                  then SOME (#signat c) else NONE)
                                               claims)
                        in
                          case sigNames of
                            [sigName] =>
                              if not (isOneToOne (strName, sigName)) then NONE
                              else
                                SOME
                                  (List.mapPartial
                                     (fn fSig =>
                                        if fStr <> fSig andalso areaOfFile fStr = areaOfFile fSig then
                                          (case (fileIdx fStr, fileIdx fSig) of
                                             (SOME iStr, SOME iSig) => SOME (iStr, iSig, strName, sigName)
                                           | _ => NONE)
                                        else NONE)
                                     (Option.getOpt (StringMap.find (sigFilesByName, sigName), [])))
                          | _ => NONE
                        end
                    | _ => NONE)
                 files)
        in
          sort (fn ((u1, v1, _, _), (u2, v2, _, _)) =>
                  let val (m1, m2) = (Int.min (u1, v1), Int.min (u2, v2))
                  in
                    m1 < m2 orelse (m1 = m2 andalso (u1 < u2 orelse (u1 = u2 andalso v1 < v2)))
                  end)
               raw
        end
      fun wouldCreateCycle (adjM : int list IntMap.map, u : int, v : int) : bool =
        let
          fun adjOfM k = Option.getOpt (IntMap.find (adjM, k), [])
          fun reachFrom (start : int) : IntSet.set =
            let
              fun dfs ([], seen) = seen
                | dfs (x :: xs, seen) =
                    if IntSet.member (seen, x) then dfs (xs, seen)
                    else dfs (adjOfM x @ xs, IntSet.add (seen, x))
            in
              dfs (adjOfM start, IntSet.empty)
            end
        in
          List.exists (fn w => w <> v andalso IntSet.member (reachFrom w, v)) (adjOfM u)
          orelse List.exists (fn w => w <> u andalso IntSet.member (reachFrom w, u)) (adjOfM v)
        end
      val (nodeMap, adjMap) =
        List.foldl (fn ((iStr, iSig, strName, sigName), (nodesM, adjM)) =>
                      case (IntMap.find (nodesM, iStr), IntMap.find (nodesM, iSig)) of
                        (SOME nStr, SOME nSig) =>
                          if wouldCreateCycle (adjM, iStr, iSig) then (nodesM, adjM)
                          else
                            let
                              val keepId = if #pos nStr <= #pos nSig then iStr else iSig
                              val dropId = if keepId = iStr then iSig else iStr
                              val mergedLabel = if strName = sigName then strName else strName ^ " : " ^ sigName
                              val mergedNode =
                                {id = keepId, pos = Int.min (#pos nStr, #pos nSig),
                                 label = mergedLabel, area = #area nSig, isSig = false}
                              val nodesM' = IntMap.insert (IntMap.remove (nodesM, dropId), keepId, mergedNode)
                              fun adjOfM k = Option.getOpt (IntMap.find (adjM, k), [])
                              val mergedSucc =
                                distinctInts (List.filter (fn x => x <> iStr andalso x <> iSig)
                                                          (adjOfM iStr @ adjOfM iSig))
                              val adjM1 = IntMap.insert (IntMap.remove (adjM, dropId), keepId, mergedSucc)
                              val adjM' =
                                IntMap.mapi (fn (k, xs) =>
                                               if k = keepId then xs
                                               else distinctInts (List.map (fn x => if x = dropId then keepId else x) xs))
                                            adjM1
                            in
                              (nodesM', adjM')
                            end
                      | _ => (nodesM, adjM))
                   (initNodeMap, initAdjMap) candidates
      val nodes = sort (fn (a : gnode, b : gnode) => #pos a < #pos b) (IntMap.values nodeMap)
      fun succOf (nid : int) = Option.getOpt (IntMap.find (adjMap, nid), [])
      (* every node a node needs, at any distance: computed once for each *)
      val closures : IntSet.set IntMap.map ref = ref IntMap.empty
      fun closureOf (nid : int) : IntSet.set =
        case IntMap.find (!closures, nid) of
          SOME s => s
        | NONE =>
            let
              val s = List.foldl (fn (c, acc) => IntSet.union (IntSet.add (acc, c), closureOf c))
                                 IntSet.empty (succOf nid)
            in
              closures := IntMap.insert (!closures, nid, s); s
            end
      fun edgesOf (nid : int) : int list =
        List.filter (fn b => not (List.exists (fn s => s <> b andalso IntSet.member (closureOf s, b)) (succOf nid)))
                    (succOf nid)
      val edges = List.concat (List.map (fn nd : gnode => List.map (fn g => (#id nd, g)) (edgesOf (#id nd))) nodes)
      (* ---- the nodes ---- *)
      val ids =
        List.foldl (fn ((nd : gnode, k), m) => IntMap.insert (m, #id nd, "n" ^ Int.toString k))
                   IntMap.empty
                   (ListPair.zip (nodes, List.tabulate (List.length nodes, fn k => k)))
      fun idOf (nid : int) = Option.getOpt (IntMap.find (ids, nid), "n")
      fun areaOfNode (nid : int) =
        case IntMap.find (nodeMap, nid) of SOME nd => #area nd | NONE => "Not in an area"
      fun node (nd : gnode) =
        "  " ^ idOf (#id nd) ^ (if #isSig nd then "([\"" ^ #label nd ^ "\"])" else "[\"" ^ #label nd ^ "\"]")
      val areas = distinct (List.map #area nodes)
      fun nodesOf (a : string) = List.filter (fn nd : gnode => #area nd = a) nodes
      fun mermaid (lines : string list) : string =
        "```mermaid\n" ^ String.concatWith "\n" lines ^ "\n```\n\n"
      (* ---- the areas ---- *)
      val areaIds = List.foldl (fn ((a, k), m) => StringMap.insert (m, a, "a" ^ Int.toString k)) StringMap.empty
                               (ListPair.zip (areas, List.tabulate (List.length areas, fn k => k)))
      fun areaId (a : string) = Option.getOpt (StringMap.find (areaIds, a), "a")
      val areaEdges =
        List.foldl (fn ((f, g), acc) =>
                      let val (a, b) = (areaOfNode f, areaOfNode g)
                      in
                        if a = b then acc
                        else
                          case List.find (fn (a', b', _) => a' = a andalso b' = b) acc of
                            SOME _ => List.map (fn (a', b', n) => if a' = a andalso b' = b then (a', b', n + 1) else (a', b', n)) acc
                          | NONE => acc @ [(a, b, 1)]
                      end)
                   [] edges
      val areaEdges = sort (fn ((a, b, _), (a', b', _)) =>
                              case String.compare (a, a') of
                                LESS => true | GREATER => false | EQUAL => String.compare (b, b') = LESS)
                           areaEdges
      fun areaGraph () =
        mermaid (["flowchart LR"]
                 @ List.map (fn a => "  " ^ areaId a ^ "[\"" ^ a ^ "<br>(" ^ Int.toString (List.length (nodesOf a)) ^ ")\"]") areas
                 @ List.map (fn (a, b, n) => "  " ^ areaId a ^ " -- " ^ Int.toString n ^ " --> " ^ areaId b) areaEdges)
      fun areaSection (a : string) =
        let
          val here = nodesOf a
          fun inside nid = areaOfNode nid = a
          val inner =
            List.concat (List.map (fn nd : gnode =>
                                     List.mapPartial (fn g => if inside g then SOME (#id nd, g) else NONE)
                                                     (edgesOf (#id nd)))
                                  here)
          val outward =
            List.foldl (fn ((_, g), acc) =>
                          let val b = areaOfNode g
                          in
                            if b = a then acc
                            else
                              case List.find (fn (b', _) => b' = b) acc of
                                SOME _ => List.map (fn (b', n) => if b' = b then (b', n + 1) else (b', n)) acc
                              | NONE => acc @ [(b, 1)]
                          end)
                       [] (List.concat (List.map (fn nd : gnode => List.map (fn g => (#id nd, g)) (edgesOf (#id nd))) here))
        in
          "## " ^ M.escape a ^ "\n\n"
          ^ mermaid (["flowchart TD"]
                     @ List.map node here
                     @ List.map (fn (f, g) => "  " ^ idOf f ^ " --> " ^ idOf g) inner)
          ^ (if List.null outward then ""
             else "It also needs "
                  ^ String.concatWith ", " (List.map (fn (b, n) => M.escape b ^ " (" ^ Int.toString n ^ ")") outward)
                  ^ ".\n\n")
        end
    in
      "# What depends on what\n\n"
      ^ "[" ^ M.escape title ^ "](README.md)\n\n"
      ^ "A node is a source file of the library (named by the modules it declares, or a family such as the\n"
      ^ "five of `Int8`), with a structure and the sole signature it implements merged into one node\n"
      ^ "`Str : SIG` (or `Name` when both have the same name) whenever merging keeps the graph acyclic.\n"
      ^ "An arrow from one node to another means that the first needs the second to compile, as the\n"
      ^ "library's index records it. An arrow that a path of other arrows already implies is left out, so\n"
      ^ "that what is left is the shape of the library and not a wall of lines: the "
      ^ Int.toString rawFileReqs ^ " requirements across "
      ^ Int.toString (List.length files) ^ " files become "
      ^ Int.toString (List.length nodes) ^ " nodes and "
      ^ Int.toString (List.length edges) ^ " arrows.\n"
      ^ "The graph is acyclic.\n\n"
      ^ "A square node is a structure, a functor, or a merged structure-signature pair; a rounded node\n"
      ^ "is an unmerged signature-only file. Where a signature remains separate, an arrow from it to a\n"
      ^ "structure means that the signature's text names that structure's types, as `STREAM_IO` names\n"
      ^ "those of `TextPrimIO`; a seal file that binds structures to signatures later is no part of this\n"
      ^ "graph.\n\n"
      ^ "## The areas\n\n"
      ^ "How the areas rest on each other; the number on an arrow is how many nodes of the one need a\n"
      ^ "node of the other.\n\n"
      ^ areaGraph ()
      ^ String.concat (List.map areaSection areas)
      ^ "---\n\n<sub>Generated by runedoc from the library's index; do not edit.</sub>\n"
    end

  (* ---- the index of members (members.json) ----
     What a program reads of the documentation: the REPL's `:doc`
     (docs/plans/repl.md, M8). For each public signature, its comment and
     each thing it specifies -- its kind, its name under the substructures it
     is in, its specification, its comment as Markdown without links, and
     its page and anchor -- and for each public structure, the signature
     that describes it. *)
  fun plainDoc (doc : I.doc) : string =
    let
      val inl = M.inlines (fn _ => NONE)
      fun modified (keyword, modifier) = keyword ^ (case modifier of SOME m => " (" ^ m ^ ")" | NONE => "")
      fun one b =
        case b of
          T.Reserved {keyword, modifier, body} =>
            (case keyword of
               "Area" => ""
             | "Status" => ""
             | "Implements" => ""
             | "Pinned by" => ""
             | "Figure" => ""
             | _ =>
                 if T.isNote keyword then "> **" ^ modified (keyword, modifier) ^ "** " ^ inl body ^ "\n\n"
                 else "**" ^ modified (keyword, modifier) ^ "** " ^ inl body ^ "\n\n")
        | _ => M.block (fn _ => NONE) b
    in
      String.concat (List.map one doc)
    end

  fun membersIndexWith (relocate : string * string -> string) isPublic
                       (sigs : I.signatureRecord list, claims : DocClaims.claim list) : string =
    let
      fun entries (page : string, items : I.item list) : (I.entryRecord * string) list =
        List.concat (List.map (fn I.Item (I.Entry e) =>
                                    (e, page) :: (case #body e of SOME inner => entries (page, inner) | NONE => [])
                                | _ => []) items)
      fun member (e : I.entryRecord, page : string, all : (I.entryRecord * string) list) : Json.value =
        let
          (* a specification documented by the comment of the one before it *)
          val doc =
            case (#doc e, #leader e) of
              ([], SOME l) => (case List.find (fn (e', _) => #name e' = l andalso #path e' = #path e) all of
                                 SOME (e', _) => #doc e'
                               | NONE => [])
            | (d, _) => d
          val anc = DocAnchor.anchor {bound = I.BEntry (#kind e), path = #path e, name = #name e}
          val destPage = relocate (page, anc)
        in
          Json.Object [("kind", Json.String (I.kindName (#kind e))),
                       ("name", Json.String (String.concatWith "." (#path e @ [#name e]))),
                       ("spec", Json.String (#spec e)),
                       ("doc", Json.String (plainDoc doc)),
                       ("page", Json.String (destPage ^ "#" ^ anc))]
        end
      fun sigEntry (s : I.signatureRecord) =
        let val all = entries (R.sigPage (#name s), #body s)
        in
          (#name s, Json.Object [("doc", Json.String (plainDoc (#doc s))), ("page", Json.String (R.sigPage (#name s))),
                                 ("members", Json.Array (List.map (fn (e, page) => member (e, page, all)) all))])
        end
      val public = List.filter (fn s : I.signatureRecord => isPublic (#name s)) sigs
      (* a structure once, by the first signature it claims *)
      val (_, describedRev) =
        List.foldl (fn (c : DocClaims.claim, (seen, acc)) =>
                      if isPublic (#name c) andalso isPublic (#signat c) andalso not (StringSet.member (seen, #name c))
                      then (StringSet.add (seen, #name c), c :: acc) else (seen, acc))
                   (StringSet.empty, []) claims
      val described = List.rev describedRev
    in
      Json.encodeIndented 1 (Json.Object [("signatures", Json.Object (List.map sigEntry public)),
                                          ("structures", Json.Object (List.map (fn c : DocClaims.claim =>
                                                                                  (#name c, Json.String (#signat c)))
                                                                               described))])
      ^ "\n"
    end

  fun membersIndex isPublic (sigs, claims) = membersIndexWith (fn (p, _) => p) isPublic (sigs, claims)

  (* The structures a law of a signature is held at: those that claim it
     (docs/plans/quickcheck.md, D8). *)
  fun implementersOf (claims : DocClaims.claim list) (signat : string) : string list =
    StringSet.toList
      (List.foldl (fn (c : DocClaims.claim, s) =>
                     if #signat c = signat andalso not (#isFunctor c) andalso #origin c <> "inherited"
                     then StringSet.add (s, #name c) else s)
                  StringSet.empty claims)

  (* The list of the laws that do not hold, or are not tested, in the
     implementation (--law-skips; D12 as the owner changed it): lines
     `label-glob | FAILS or UNTESTED | why`, where the glob matches a law's
     label at a structure, `MATH.atan2/law-1@Real.Math`. Every line must name
     a law, so that the list stays true; the pages mark each law it names. *)
  fun setLawSkips (file : string, sigs : I.signatureRecord list, claims : DocClaims.claim list) : unit =
    let
      val {annotations = entries, ...} = DocAnnot.load file
      val held = List.concat (List.map (fn l : DocLaws.law =>
                                          List.map (fn st => (l, st, DocLaws.label l ^ "@" ^ st))
                                                   (implementersOf claims (#signat l)))
                                       (List.concat (List.map DocLaws.ofSignature sigs)))
      val () =
        List.app (fn {glob, about, span, ...} : DocAnnot.annotation =>
                    if about <> "FAILS" andalso about <> "UNTESTED" then
                      DocDiag.error (span, "a listed law is `label-glob | FAILS or UNTESTED | why`, not `" ^ about ^ "`")
                    else if not (List.exists (fn (_, _, name) => DocAnnot.matches (glob, name, false)) held) then
                      DocDiag.error (span, "`" ^ glob ^ "` is the label of no law at a structure that holds it")
                    else ())
                 entries
    in
      DocPage.lawSkips :=
        (fn (signat, code) =>
           List.mapPartial (fn {glob, about, text, ...} : DocAnnot.annotation =>
                              case List.filter (fn (l : DocLaws.law, _, name) =>
                                                  #signat l = signat andalso #code l = code
                                                  andalso DocAnnot.matches (glob, name, false))
                                               held of
                                [] => NONE
                              | hs => SOME {kind = about, why = text, at = List.map #2 hs})
                           entries)
    end

  fun build {dir : string, prelude : DocElab.prelude, title : string option, out : string, tests : string option,
             annotations : string option, lawSkips : string option, basisDocs : string option,
             libraryDocs : (string * string) list, basisLibrary : bool,
             artifactsDir : string option,
             shared : {href : string, emit : bool}} : file list =
    let
      val {title, overview} = pageTitle (dir, title)
      val isPublic = publicOf dir
      val modules = load dir
      val sigs = sort (fn (a : I.signatureRecord, b : I.signatureRecord) => String.compare (#name a, #name b) = LESS) (signaturesOf isPublic modules)
      val own = List.map #name sigs
      val sites = case tests of SOME t => DocTests.suite t | NONE => []
      val annotated = Option.map DocAnnot.load annotations
      (* a library written on the Basis Library may name what it documents *)
      val outer =
        (case #basis prelude of
           NONE => []
         | SOME basis =>
             let val (_, index, _, _) = envOfUsing (publicOf basis) (load basis, upFrom out, [], [], NONE, [])
             in [{index = index, root = Option.map (fn d => d ^ "/") basisDocs}] end)
        (* and the other libraries it is written on whose pages are given *)
        @ List.map (fn (library, docs) =>
                      let val (_, index, _, _) = envOfUsing (publicOf library) (load library, upFrom out, [], [], NONE, [])
                      in {index = index, root = SOME (docs ^ "/")} end)
                   libraryDocs
      val (claims, index, paged, env) = envOfUsing isPublic (modules, upFrom out, own, sites, annotated, outer)
      val () = DocClaims.checkNames (#signatures index) claims
      val () = checkDocumented sigs
      val () = case lawSkips of SOME file => setLawSkips (file, sigs, claims) | NONE => DocPage.lawSkips := (fn _ => [])
      (* with a suite: every specified member of a claimed structure has a check *)
      val () = case tests of SOME t => ignore (coverageOf isPublic (modules, claims, index, sites, t)) | NONE => ()
      val notes = dedupNotes (DocNotes.ofModules (isPublic, fn name => StringMap.find (#structures index, name)) modules)
      val labels = case tests of SOME _ => SOME (DocNotes.labelsOf sites) | NONE => NONE
      val () = DocNotes.checkIds notes
      val () = case labels of SOME ls => DocNotes.checkPins ls notes | NONE => ()
      fun sigStatus s = case StringMap.find (#signatures index, s) of
                          SOME (I.Signature {doc, ...}) => P.statusOf doc
                        | _ => "required"
      val exampleStructure = exampleStructureOf (claims, sigStatus)
      val structDocs = List.map (fn (name, _, body : I.structRecord, _) => {name = name, doc = #doc body}) paged
      val artifacts =
        if not (DocArtifacts.hasAny {sigs = sigs, structs = structDocs}) then []
        else
          let
            val fp = DocArtifacts.depFingerprint {libDir = #root prelude, dir = dir, runLibraries = ["draw", "svg", "svg/draw"]}
          in
            DocArtifacts.extract {sigs = sigs, structs = structDocs, structureOf = exampleStructure, depFingerprint = fp}
          end
      val () =
        #artifacts (env "") :=
          List.foldl (fn (a : DocArtifacts.artifact, m) => StringMap.insert (m, #id a, a))
                     StringMap.empty artifacts
      (* the claims that name a signature of the library, checked by the compiler *)
      val elaborated = DocElab.library (dir, prelude)
      val () =
        case elaborated of
          SOME lib =>
            (List.app (fn c : DocClaims.claim =>
                         if StringMap.member (#signatures index, #signat c) then DocElab.checkClaim lib c else ())
                      claims;
             (* the usage heads of the values at the top of a signature, against their elaborated types *)
             List.app (fn s : I.signatureRecord =>
                         List.app (fn e : I.entryRecord =>
                                     if #kind e = I.Val andalso List.null (#path e)
                                     then List.app (fn h => DocElab.checkHead (#name s, #name e, h, #span e)) (#heads e)
                                     else ())
                                  (P.entriesOf (#body s)))
                      sigs;
             (* the examples, under the structure they are read in *)
             List.app (fn s : I.signatureRecord =>
                         List.app (fn e => if #counter e
                                           then DocElab.checkCounterexample lib
                                                  (#code e, DocExamples.counterCheck (exampleStructure (#name s), e), #span e)
                                           else DocElab.checkExample lib
                                                  (#code e, DocExamples.expression (exampleStructure (#name s), e), #span e))
                                  (DocExamples.ofSignature s))
                      sigs;
             (* the laws, under the structure the examples are read in, with
                their variables and the types those have (quickcheck M7) *)
             List.app (fn s : I.signatureRecord =>
                         List.app (fn l : DocLaws.law =>
                                     let
                                       val opens = case exampleStructure (#name s) of
                                                     SOME st => DocLaws.opens (st, #path l)
                                                   | NONE => ""
                                     in
                                       case DocElab.elabLaw lib (opens, #code l, #conditions l, #pure l) of
                                         DocElab.NotSml msg =>
                                           DocDiag.error (#span l, "the law `" ^ #code l ^ "` is no Standard ML: " ^ msg)
                                       | DocElab.Quantified (vars, side) =>
                                           (DocLaws.elaborated := !DocLaws.elaborated @ [(l, vars)];
                                            if isSome (!DocElab.instanceStructures) then
                                              (List.app (fn {name, ty, instance = NONE} =>
                                                              DocDiag.error (#span l, "the law `" ^ #code l ^ "` has a variable `"
                                                                                      ^ name ^ " : " ^ ty
                                                                                      ^ "` that lib/test/property has no arbitrary of")
                                                          | _ => ())
                                                        vars;
                                               case side of
                                                 SOME {ty, instance, ...} =>
                                                   if DocLaws.hasFunction ty then
                                                     DocDiag.error (#span l, "the law `" ^ #code l ^ "` compares functions (`" ^ ty
                                                                             ^ "`), which only their calls can compare: apply both sides to a variable")
                                                   else if not (isSome instance) then
                                                     DocDiag.error (#span l, "the law `" ^ #code l ^ "` compares its sides at `" ^ ty
                                                                             ^ "`, which lib/test/property has no arbitrary of")
                                                   else ()
                                               | NONE => ())
                                            else ())
                                     end)
                                  (DocLaws.ofSignature s))
                      sigs;
             DocPage.lawVariables :=
               (fn (signat, code) =>
                  Option.map #2 (List.find (fn (l : DocLaws.law, _) => #signat l = signat andalso #code l = code)
                                           (!DocLaws.elaborated)));
             if List.null artifacts then ()
             else
               (case DocElab.extendForArtifacts (dir, prelude, lib, DocArtifacts.requiredElabLibraries artifacts) of
                  SOME artLib => List.app (DocElab.checkArtifact artLib) artifacts
                | NONE => ()))
        | NONE => ()
      val functors = List.mapPartial (fn I.Functor f => if isPublic (#name f) then SOME f else NONE | _ => NONE) modules
      val sigPages = List.map (fn s : I.signatureRecord => (R.sigPage (#name s), P.signaturePage (env "../", title) s)) sigs
      (* ---- a page for every structure ----
         Where the signature describes a member, so that a structure's page can
         send the reader there instead of repeating it: a member of a structure
         that claims a signature is described there, and one of a structure
         specified inside another's signature, such as `Posix.FileSys.S`, is
         described on that signature's page under its path. *)
      (* A signature can name a type and a value alike -- `ARRAY` has both a
         type and a value `array` -- so what a member is keys the anchor with
         its name. *)
      fun anchorKey (signat : string, kind : string, path : string list, name : string) =
        String.concatWith "." (signat :: path @ [name]) ^ ":" ^ kind
      fun kindOfEntry (e : I.entryRecord) =
        case #kind e of
          I.Val => "val"
        | I.Exception => "exn"
        | I.Structure => "str"
        | _ => "type"
      val memberAnchors =
        List.foldl (fn (sg : I.signatureRecord, m) =>
                      List.foldl (fn (e : I.entryRecord, m) =>
                                    StringMap.insert (m, anchorKey (#name sg, kindOfEntry e, #path e, #name e),
                                                      DocAnchor.anchor {bound = I.BEntry (#kind e), path = #path e,
                                                                        name = #name e}))
                                 m (P.entriesOf (#body sg)))
                   StringMap.empty sigs
      (* the nearest structure around this one that claims a signature *)
      fun claimedAround (name : string) : DocClaims.claim option =
        let
          fun up (parts : string list) =
            if List.length parts <= 1 then NONE
            else
              let val outer = List.take (parts, List.length parts - 1)
              in
                case List.find (fn c : DocClaims.claim => #name c = String.concatWith "." outer) claims of
                  SOME c => SOME c
                | NONE => up outer
              end
        in
          up (dotted name)
        end
      (* the signature that a signature names for the structure it specifies at
         a path: `REAL` says `structure Math : MATH` *)
      fun sigrefAt (signat : string, path : string list) : string option =
        case List.find (fn e : I.entryRecord =>
                          #kind e = I.Structure andalso #path e @ [#name e] = path)
                       (P.entriesOf (R.bodyOf (index, signat))) of
          SOME e => #sigref e
        | NONE => NONE
      (* the signatures that a signature includes at a path: `WINDOWS` writes
         `structure Key : sig include BIT_FLAGS ... end` *)
      fun includedAt (signat : string, path : string list) : string list =
        let
          (* entriesOf drops the includes; the signature's items still have them *)
          fun walk (items : I.item list) =
            List.concat (List.map (fn I.Item (I.Entry e) =>
                                        (if #kind e = I.Include andalso #path e = path
                                         then (case #sigref e of SOME sg => [sg] | NONE => [])
                                         else [])
                                        @ (case #body e of SOME inner => walk inner | NONE => [])
                                    | _ => [])
                                  items)
        in
          walk (R.bodyOf (index, signat))
        end
      (* what a member is, as the anchors of a page spell it *)
      fun kindOfMember (m : DocElab.member) =
        case m of
          DocElab.MVal _ => "val"
        | DocElab.MCon _ => "val"
        | DocElab.MExn _ => "exn"
        | DocElab.MType _ => "type"
        | DocElab.MData _ => "type"
        | DocElab.MStr => "str"
      fun anchorIn ((signat, path) : string * string list, kind : string, member : string) =
        Option.map (fn a => (R.sigPage signat, a))
                   (StringMap.find (memberAnchors, anchorKey (signat, kind, path, member)))
      (* what a structure's page needs beyond its record: where its members are
         described, and the status and area it inherits when it claims nothing *)
      val pages =
        List.map
          (fn (name, r : I.structRecord, body : I.structRecord, mine) =>
             let
               val around = claimedAround name
               val within = case (mine, around) of
                              ([], SOME c) => SOME (#name c, #signat c)
                            | _ => NONE
               (* the path of this structure inside the one whose signature describes it *)
               val under = case around of
                             SOME c => List.drop (dotted name, List.length (dotted (#name c)))
                           | NONE => []
               val members = Option.mapPartial (fn lib => DocElab.membersOf (lib, isPublic) (dotted name)) elaborated
               (* Where a member may be described: on the page of a signature
                  this structure claims; on the page of the signature of a
                  structure around it, under the path down to this one, where
                  that signature writes the specification out (`POSIX_FILE_SYS`
                  writes the flags of `S`); and on the page of the signature
                  that it names for it (`REAL` says `structure Math : MATH`). *)
               val candidates =
                 List.map (fn c : DocClaims.claim => (#signat c, [] : string list)) mine
                 @ (case around of SOME c => [(#signat c, under)] | NONE => [])
                 @ (case around of
                      SOME c => (case sigrefAt (#signat c, under) of SOME sg => [(sg, [])] | NONE => [])
                    | NONE => [])
                 @ (case around of
                      SOME c => List.map (fn sg => (sg, [] : string list)) (includedAt (#signat c, under))
                    | NONE => [])
               (* only those that describe a member, so that the page names the
                  signatures a reader has something to read on *)
               val describing =
                 List.filter (fn cand =>
                                case members of
                                  NONE => true
                                | SOME ms => List.exists (fn (m, k) => isSome (anchorIn (cand, kindOfMember k, m))) ms)
                             candidates
               fun anchorOf (kind : string, member : string) =
                 let
                   fun try [] = NONE
                     | try (cand :: rest) = (case anchorIn (cand, kind, member) of SOME t => SOME t | NONE => try rest)
                 in try describing end
               val describedBy = distinctStrings (List.map #1 describing)
               val first = case describedBy of sg :: _ => sg | [] => ""
               (* the area of a described structure is its signature's; one that
                  no signature describes names its own *)
               val () =
                 if List.null describedBy orelse not (isSome (P.areaOf (#doc body))) then ()
                 else DocDiag.error (#span body, "`Area:` belongs to " ^ first ^ ", which describes "
                                                 ^ name ^ ": the structure's comment does not name an area")
               val area = case StringMap.find (#signatures index, first) of
                            SOME (I.Signature {doc, ...}) => P.areaOf doc
                          | _ => P.areaOf (#doc body)
               val status = case mine of
                              c :: _ => (case #status c of SOME st => st | NONE => sigStatus (#signat c))
                            | [] => (case around of
                                       SOME c => (case #status c of SOME st => st | NONE => sigStatus (#signat c))
                                     | NONE => P.statusOf (#doc body))
             in
               {name = name, r = r, body = body, mine = mine, within = within, describedBy = describedBy,
                anchorOf = anchorOf, area = area, status = status, members = members}
             end)
          paged
      (* Every public structure of the library is documented: it says which
         signature it implements, its comment describes it, or it is another
         structure by name and that one's page describes it. *)
      val () =
        List.app (fn I.Struct r =>
                       if not (isPublic (#name r)) orelse isSome (#strPageOf (env "") (#name r)) then ()
                       else DocDiag.error (#span r, "structure " ^ #name r ^ " is documented nowhere: give its comment"
                                                    ^ " an `Implements:` paragraph, or a comment that describes it")
                   | _ => ())
                 modules
      (* A note is written where it is read: a reading of the specification
         belongs to the signature's file, since it holds for every structure
         that implements it, and its id names the structure whose checks pin it
         (a check names a structure, never a signature). A structure's page
         therefore shows the notes whose id names it, wherever they are
         written: `String.maxSize/value` is written in `STRING` and is about
         `String`, `WideChar.isAlpha/ascii-classes` in `CHAR` and is about
         `WideChar`. Nothing is written twice in the sources. *)
      val routedNotes =
        let
          val names = List.map (fn {name, ...} => name) pages
          fun scopeOf (id : string) =
            Substring.string (Substring.takel (fn c => c <> #"/") (Substring.full id))
          (* the longest structure whose name the id begins with, so that
             `Posix.Error.name/...` is `Posix.Error`'s and not `Posix`'s *)
          fun homeOf (id : string) =
            let val scope = scopeOf id
            in
              List.foldl (fn (n, best) =>
                            if (scope = n orelse String.isPrefix (n ^ ".") scope)
                               andalso (case best of NONE => true | SOME b => String.size n > String.size b)
                            then SOME n else best)
                         NONE names
            end
        in
          List.mapPartial (fn n : DocNotes.note =>
                             if #structure' n <> "" then NONE     (* already on the structure's page *)
                             else Option.map (fn home => (home, #member n, #block n)) (homeOf (#id n)))
                          notes
        end
      fun notesOfStructure (name : string, own : (string * I.doc) list) : (string * I.doc) list =
        let
          val routed = List.mapPartial (fn (home, member, b) => if home = name then SOME (member, [b]) else NONE)
                                       routedNotes
          fun add ((member, doc), acc) =
            case List.find (fn (m, _) => m = member) acc of
              SOME _ => List.map (fn (m, d) => if m = member then (m, d @ doc) else (m, d)) acc
            | NONE => acc @ [(member, doc)]
        in
          sort (fn ((a, _), (b, _)) => String.compare (a, b) = LESS) (List.foldl add [] (own @ routed))
        end
      (* The rows of structures.md: every structure that claims a signature --
         `Position` claims INTEGER although its page is `Int`'s, since that is
         what it is -- and every structure that has a page of its own. *)
      val indexRows =
        let
          val claimed = List.filter (fn c : DocClaims.claim => not (#isFunctor c)) claims
          val names = distinctStrings (List.map (fn c : DocClaims.claim => #name c) claimed
                                       @ List.map (fn {name, ...} => name) pages)
        in
          List.map (fn n =>
                      let
                        val mine = List.filter (fn c : DocClaims.claim => #name c = n) claimed
                        val page = List.find (fn {name, ...} => name = n) pages
                        val r = case page of
                                  SOME {r, ...} => SOME r
                                | NONE => structAt (modules, dotted n)
                        val file = case (page, mine) of
                                     (SOME {body, ...}, _) => #file body
                                   | (NONE, c :: _) => #file c
                                   | (NONE, []) => (case r of SOME r' => #file r' | NONE => "")
                        val status = case (mine, page) of
                                       (c :: _, _) => (case #status c of SOME st => st | NONE => sigStatus (#signat c))
                                     | ([], SOME {status, ...}) => status
                                     | ([], NONE) => "required"
                      in
                        {name = n, rhs = (case r of SOME r' => #rhs r' | NONE => I.Other),
                         file = file, mine = mine, status = status,
                         within = Option.mapPartial (fn {within, ...} => Option.map #2 within) page}
                      end)
                   names
        end
      (* the area of a module: a signature names it, and a structure has the
         area of the signature that describes it *)
      val areaOfModule =
        let
          val ofSig = List.foldl (fn (sg : I.signatureRecord, m) =>
                                    case P.areaOf (#doc sg) of
                                      SOME a => StringMap.insert (m, #name sg, a)
                                    | NONE => m)
                                 StringMap.empty sigs
          (* a structure or a functor has the area of the signature it claims *)
          val m = List.foldl (fn (c : DocClaims.claim, m) =>
                                case StringMap.find (ofSig, #signat c) of
                                  SOME a => StringMap.insert (m, #name c, a)
                                | NONE => m)
                             ofSig claims
          val m = List.foldl (fn ({name, area, ...}, m) =>
                                case area of SOME a => StringMap.insert (m, name, a) | NONE => m)
                             m pages
        in
          fn name => StringMap.find (m, name)
        end
      (* how much of each structure a signature describes, for coverage.md *)
      val structureCoverage =
        List.mapPartial (fn {name, anchorOf, members, ...} =>
                           case members of
                             NONE => NONE
                           | SOME ms =>
                               let
                                 val shown = List.filter (fn (_, DocElab.MCon _) => false | _ => true) ms
                               in
                                 SOME {name = name, members = List.length shown,
                                       described = List.length (List.filter (fn (m, k) =>
                                                                              isSome (anchorOf (kindOfMember k, m)))
                                                                            shown)}
                               end)
                        pages
      val strPages =
        List.map
          (fn {name, body : I.structRecord, mine, within, describedBy, anchorOf, area, status, members, ...} =>
             (R.strPage name,
              P.structurePage (env "../", title)
                {name = name, file = #file body, span = #span body, doc = #doc body,
                 notes = notesOfStructure (name, #notes body),
                 mine = mine, within = within, describedBy = describedBy, anchorOf = anchorOf,
                 members = members, area = area, status = status}))
          pages
      val funPages = List.map (fn {name, file, span, doc, param, result, ...} =>
                                 (R.funPage name, functorPage (env "../", title) (name, file, span, doc, param, result)))
                              functors
      (* The top-level environment, the types that are one type and the readings
         of the specification are the Basis Library's. conventions.md is one
         copy for every library; the Basis Library writes it, and the others
         link to it. *)
      val basisPages =
        if not basisLibrary then []
        else ("top-level.md", topLevelPage isPublic (env "", title, modules))
             :: ("readings.md", readingsPage (env "", title, notes, labels))
             :: (case elaborated of
                   SOME lib => [("types.md", typesPage isPublic (env "", title, modules, lib, DocElab.typeNames (lib, isPublic)))]
                 | NONE => [])
      val preLoadErrors = DocDiag.numErrors ()
      val artifactFiles =
        case (artifactsDir, artifacts) of
          (SOME d, _ :: _) =>
            if preLoadErrors > 0 then []
            else DocArtifacts.loadFromDir {dir = d, artifacts = artifacts}
        | _ => []
      val checkArtifactLinks = isSome artifactsDir andalso DocDiag.numErrors () = preLoadErrors
      val baseFiles =
        ("README.md", readme (env "", title, overview, sigs, List.map (fn f => (#name f, #doc f)) functors,
                              isSome elaborated, basisLibrary, #href shared))
        :: (if #emit shared then
              [(#href shared, conventions (Option.map (fn a : DocAnnot.file => (#title a, #intro a)) annotated))]
            else [])
        @ (("coverage.md", coverage (sigs, structureCoverage,
                                     case labels of
                                                  SOME ls => List.filter (fn n : DocNotes.note =>
                                                                            (#kind n = "Deviation" orelse #kind n = "Limitation")
                                                                            andalso not (DocNotes.isPinned ls n)) notes
                                                | NONE => []))
        :: ("structures.md",
            structuresPage (env "", title, modules, sigStatus, indexRows,
                            Option.map DocElab.namesOf elaborated, basisLibrary))
        :: ("depends.md", dependsPage isPublic (env "", title, dir, DocElab.entriesOf dir, modules, claims, areaOfModule))
        :: ("exceptions.md", exceptionsPage (env "", title, sigs))
        :: ("notes.tsv", DocNotes.tsv labels notes)
        :: ("claims.tsv", DocClaims.tsv (sort (fn (a : DocClaims.claim, b : DocClaims.claim) =>
                                                case String.compare (#name a, #name b) of
                                                  LESS => true | GREATER => false | EQUAL => #signat a < #signat b) claims,
                                         sigStatus,
                                         List.map (fn s : I.signatureRecord => (#name s, #file s))
                                                  (List.filter (fn s : I.signatureRecord => isPublic (#name s)) sigs)))
        :: basisPages @ artifactFiles)
      val modulePages = sigPages @ strPages @ funPages
      val splitResults = List.map splitModulePage modulePages
      val splitModulePages = List.concat (List.map #1 splitResults)
      val anchorEntries = List.concat (List.map #2 splitResults)
      val partToOrigMap =
        List.foldl (fn (((origPath, _), (parts, _)), m) =>
                      if List.length parts <= 1 then m
                      else List.foldl (fn ((partPath, _), m') => StringMap.insert (m', partPath, origPath)) m parts)
                   StringMap.empty (ListPair.zip (modulePages, splitResults))
      val anchorMap =
        List.foldl (fn ((k, p), m) => StringMap.insert (m, k, p)) StringMap.empty anchorEntries
      val outerDocs =
        (case basisDocs of SOME d => [d] | NONE => [])
        @ List.map #2 libraryDocs
      val outerRewrites =
        List.mapPartial (fn docs =>
                           let
                             val canon = OS.Path.mkCanonical (OS.Path.concat (out, docs))
                             val m = scanDiskSplitSigAnchors canon
                           in
                             if StringMap.isEmpty m then NONE else SOME (docs ^ "/", m)
                           end)
                        outerDocs
      val anySplit = not (List.null anchorEntries) orelse not (List.null outerRewrites)
      fun relocatePage (page, anc) =
        if not anySplit orelse anc = "" then page
        else Option.getOpt (StringMap.find (anchorMap, page ^ "#" ^ anc), page)
      val membersFile =
        ("members.json",
         membersIndexWith relocatePage isPublic
           (sigs, sort (fn (a : DocClaims.claim, b : DocClaims.claim) =>
                          case String.compare (#name a, #name b) of
                            LESS => true | GREATER => false | EQUAL => #signat a < #signat b)
                       claims))
      val rawFiles =
        if not anySplit then baseFiles @ [membersFile] @ splitModulePages
        else
          let
            val e = env ""
            val () =
              #anchors e :=
                List.map (fn (p, a, sp) => (relocatePage (p, a), a, sp)) (!(#anchors e))
            val partNavLinks =
              List.concat
                (List.mapPartial (fn (parts, _) =>
                                    if List.length parts <= 1 then NONE
                                    else SOME (List.map (fn (p, _) => (p, "", Source.noSpan)) parts))
                                 splitResults)
            val () =
              #links e :=
                List.map (fn (p, a, sp) => (relocatePage (p, a), a, sp)) (!(#links e))
                @ partNavLinks
            fun rewriteOne (path, text) =
              if not (String.isSuffix ".md" path) then (path, text)
              else (path, rewriteLinksInFile (path, StringMap.find (partToOrigMap, path), anchorMap, outerRewrites, text))
          in
            List.map rewriteOne (baseFiles @ splitModulePages) @ [membersFile]
          end
      val files = rawFiles
      val () = verifyLinks (env "", SOME (List.map #1 files), checkArtifactLinks)
      (* file names differ in more than case, for the file systems that ignore it *)
      val () =
        ignore (List.foldl (fn ((path, _), seen) =>
                              let val key = String.map Char.toLower path
                              in
                                if StringMap.member (seen, key)
                                then (DocDiag.error (Source.noSpan, "two generated files differ only in case: " ^ path); seen)
                                else StringMap.insert (seen, key, ())
                              end)
                           StringMap.empty files)
      val () =
        List.app (fn (path, text) =>
                    (* a page; members.json is for programs, not for reading *)
                    if String.isSuffix ".md" path andalso String.size text > pageLimit then
                      DocDiag.error (Source.noSpan, path ^ " has " ^ Int.toString (String.size text) ^
                                                    " bytes; GitHub renders pages up to about " ^ Int.toString pageLimit)
                    else ()) files
    in
      files
    end

  (* The programs that try the examples of the signatures, one for each
     signature that has an example. *)
  fun examples {dir : string} : file list =
    let
      val isPublic = publicOf dir
      val modules = load dir
      val (claims, index, _, _) = envOfUsing isPublic (modules, "", [], [], NONE, [])
      fun sigStatus s = case StringMap.find (#signatures index, s) of
                          SOME (I.Signature {doc, ...}) => P.statusOf doc
                        | _ => "required"
      val structureOf = exampleStructureOf (claims, sigStatus)
    in
      List.mapPartial (fn s : I.signatureRecord =>
                         case DocExamples.ofSignature s of
                           [] => NONE
                         | es => SOME (#name s ^ ".sml", DocExamples.program (#name s, P.normalise (#file s), structureOf (#name s), es)))
                      (sort (fn (a : I.signatureRecord, b : I.signatureRecord) => #name a < #name b) (signaturesOf isPublic modules))
    end

  (* The programs that hold the laws of the signatures at every structure
     that implements them (docs/plans/quickcheck.md, D8 and M8), one for each
     signature with a law. A law is elaborated anew at each structure, where
     its variables may have other types. *)
  fun laws {dir : string, prelude : DocElab.prelude} : file list =
    case DocElab.library (dir, prelude) of
      NONE => []
    | SOME lib =>
        let
          val isPublic = publicOf dir
          val modules = load dir
          val (claims, _, _, _) = envOfUsing isPublic (modules, "", [], [], NONE, [])
          val implementers = implementersOf claims
          (* the entry of a law at a structure, and its alternative where
             that draws a type by an arbitrary of the structure's own family
             (DocElab.preferred) *)
          fun entries (l : DocLaws.law) : (string * string option) list =
            case implementers (#signat l) of
              [] => [("  (" ^ DocLaws.str (DocLaws.label l) ^ ", fn () => raise Fail \"no structure implements "
                      ^ #signat l ^ "\")", NONE)]
            | ss => List.map (fn st =>
                                let
                                  val opens = DocLaws.opens (st, #path l)
                                  fun make () = DocLaws.entry (l, st, opens, DocElab.elabLaw lib (opens, #code l, #conditions l, #pure l),
                                                               DocElab.sides (#fixity lib) (#code l), #fixity lib)
                                  val e = make ()
                                  val e' = (DocElab.preferred := SOME st; make ())
                                           handle ex => (DocElab.preferred := NONE; raise ex)
                                  val () = DocElab.preferred := NONE
                                in
                                  (e, if e' = e then NONE else SOME e')
                                end)
                             ss
        in
          List.concat
            (List.mapPartial (fn s : I.signatureRecord =>
                                case DocLaws.ofSignature s of
                                  [] => NONE
                                | ls =>
                                    let
                                      val es = List.concat (List.map entries ls)
                                      val file = P.normalise (#file s)
                                      val alts = List.mapPartial #2 es
                                    in
                                      SOME ((#name s ^ ".sml", DocLaws.program (#name s, file, List.map #1 es))
                                            :: (if List.null alts then []
                                                else [(#name s ^ ".alt", DocLaws.alternatives (#name s, file, alts))]))
                                    end)
                             (sort (fn (a : I.signatureRecord, b : I.signatureRecord) => #name a < #name b) (signaturesOf isPublic modules)))
        end

  fun checkCoverage {dir : string, tests : string} : int =
    let
      val isPublic = publicOf dir
      val modules = load dir
      val (claims, index, _, _) = envOfUsing isPublic (modules, "", [], [], NONE, [])
    in
      coverageOf isPublic (modules, claims, index, DocTests.suite tests, tests)
    end

  (* Emit a single batched SML + .build artifact renderer program for a library,
     writing nothing and returning NONE when the library declares 0 artifacts
     or when all artifacts match `existingManifest`. *)
  fun artifactsProgram {dir : string, prelude : DocElab.prelude, outFile : string,
                        libDir : string option, library : string,
                        existingManifest : string option} : {smlFile : string, buildFile : string} option =
    let
      val isPublic = publicOf dir
      val modules = load dir
      val sigs = sort (fn (a : I.signatureRecord, b : I.signatureRecord) => String.compare (#name a, #name b) = LESS) (signaturesOf isPublic modules)
      val (claims, index, paged, _) = envOfUsing isPublic (modules, "", [], [], NONE, [])
      fun sigStatus s = case StringMap.find (#signatures index, s) of
                          SOME (I.Signature {doc, ...}) => P.statusOf doc
                        | _ => "required"
      val exampleStructure = exampleStructureOf (claims, sigStatus)
      val structDocs = List.map (fn (name, _, body : I.structRecord, _) => {name = name, doc = #doc body}) paged
    in
      if not (DocArtifacts.hasAny {sigs = sigs, structs = structDocs}) then
        (DocArtifacts.removeProgram outFile; NONE)
      else
        let
          val fp = DocArtifacts.depFingerprint {libDir = libDir, dir = dir, runLibraries = ["draw", "svg", "svg/draw"]}
          val artifacts = DocArtifacts.extract {sigs = sigs, structs = structDocs, structureOf = exampleStructure, depFingerprint = fp}
        in
          (case DocElab.library (dir, prelude) of
             SOME lib =>
               (case DocElab.extendForArtifacts (dir, prelude, lib, DocArtifacts.requiredElabLibraries artifacts) of
                  SOME artLib => List.app (DocElab.checkArtifact artLib) artifacts
                | NONE => ())
           | NONE => ());
          if DocDiag.numErrors () > 0 then
            (DocArtifacts.removeProgram outFile; NONE)
          else if (case existingManifest of
                     SOME mf => DocArtifacts.allCached {existingManifest = mf, artifacts = artifacts}
                   | NONE => false) then
            (DocArtifacts.removeProgram outFile; NONE)
          else
            DocArtifacts.emitProgram {outFile = outFile, libDir = libDir, library = library, artifacts = artifacts}
        end
    end

  (* ---- on disk ---- *)
  fun readFile (path : string) : string option =
    SOME (FileIo.readText path) handle IO.Io _ => NONE

  fun isDir (path : string) : bool = OS.FileSys.isDir path handle OS.SysErr _ => false

  fun makeDirs (path : string) : unit = FileIo.mkdirs path

  (* The generated files that are in a directory: .md, .tsv, .sml and .svg below out. *)
  fun existing (out : string) : string list =
    let
      fun walk (rel : string) : string list =
        let
          val dir = if rel = "" then out else out ^ "/" ^ rel
          val d = OS.FileSys.openDir dir
          fun entries acc = case OS.FileSys.readDir d of SOME n => entries (n :: acc) | NONE => (OS.FileSys.closeDir d; acc)
          val names = ListSort.sort String.compare (entries [])
        in
          List.concat (List.map (fn n =>
                                   let val r = if rel = "" then n else rel ^ "/" ^ n
                                   in
                                     if isDir (out ^ "/" ^ r) then walk r
                                     else if String.isSuffix ".md" n orelse String.isSuffix ".tsv" n
                                             orelse String.isSuffix ".sml" n orelse String.isSuffix ".svg" n
                                     then [r] else []
                                   end) names)
        end
    in
      if isDir out then walk "" else []
    end

  fun stale (out : string, files : file list) : string list =
    let
      val kept = List.foldl (fn ((q, _), s) => StringSet.add (s, q)) StringSet.empty files
    in
      List.filter (fn p => not (StringSet.member (kept, p))) (existing out)
    end

  fun writeAtomic (full : string, text : string) : unit =
    if readFile full = SOME text then ()
    else FileIo.writeTextAtomic (full, text)

  fun write (out : string, files : file list) : unit =
    (List.app (fn (path, text) =>
                 let
                   val full = out ^ "/" ^ path
                   val dir = case List.rev (String.fields (fn c => c = #"/") full) of
                               _ :: rest => String.concatWith "/" (List.rev rest)
                             | [] => out
                 in
                   makeDirs dir;
                   writeAtomic (full, text)
                 end) files;
     List.app (fn p => OS.FileSys.remove (out ^ "/" ^ p)) (stale (out, files));
     if not (List.exists (fn (p, _) => String.isPrefix "fig/" p) files) andalso isDir (out ^ "/fig") then
       (OS.FileSys.rmDir (out ^ "/fig") handle OS.SysErr _ => ())
     else ();
     if not (List.exists (fn (p, _) => String.isPrefix "index/" p) files) andalso isDir (out ^ "/index") then
       (OS.FileSys.rmDir (out ^ "/index") handle OS.SysErr _ => ())
     else ())

  (* What differs between the tree on disk and what would be generated. *)
  fun check (out : string, files : file list) : string list =
    List.mapPartial (fn (path, text) =>
                       case readFile (out ^ "/" ^ path) of
                         NONE => SOME (out ^ "/" ^ path ^ " is missing")
                       | SOME t => if t = text then NONE else SOME (out ^ "/" ^ path ^ " is out of date")) files
    @ List.map (fn p => out ^ "/" ^ p ^ " is no longer generated") (stale (out, files))
end
