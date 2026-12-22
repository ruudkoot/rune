(* The page of a signature (docs/plans/docgen.md, D8), as Markdown: a status
   table, the synopsis, the overview from the signature's comment, a line of
   contents, the interface with every identifier linked down the page, and
   the entries under their section headings. An entry is a heading with an
   explicit anchor, the specification, and what the comment says, the
   reserved paragraphs each in their own form; a datatype has a table of its
   constructors and a record one of its fields. *)
structure DocPage =
struct
  structure I = DocIR
  structure T = DocText
  structure M = DocMarkdown
  structure R = DocResolve

  (* What a page is rendered with. root: from the page's directory to the
     root of the output ("../"); up: from there to the directory the source
     paths are relative to. links: every link written, as (page, anchor) from
     the root, for the check that it leads somewhere. anchors: every anchor
     written, as (page, anchor). *)
  type env = {index : R.index, root : string, up : string,
              claims : DocClaims.claim list,
              (* whether a name is a signature of the library, every one of which is documented in full:
                 what is a warning elsewhere is an error there *)
              ownSignature : string -> bool,
              (* the top-level name that a member of a signature also has, through a structure that implements it *)
              topLevel : string * string -> string option,
              (* the check sites of the test suite, by their scope: List.take *)
              tests : DocTests.site list StringMap.map,
              (* what is said about a member from outside (DocAnnot), by its name with the structure: the title
                 of the block, and whom each remark is about with its text *)
              annotations : string * (string -> (string * string) list),
              (* the notes of a structure's body, and of the functor it applies, by member *)
              notesOf : string -> (string * I.doc) list,
              (* the page that describes a structure of that name, if any *)
              strPageOf : string -> string option,
              links : (string * string * Source.span) list ref,
              anchors : (string * string * Source.span) list ref,
              artifacts : DocArtifacts.artifact StringMap.map ref,
              (* for a library written on the Basis Library: the Basis Library's index, where a reference
                 the library does not resolve is looked up, and where its pages are from the root of the
                 output (--basis-docs), if they are to be linked *)
              outer : {index : R.index, root : string option} list}

  fun href (env : env, from : string, {page, anchor} : R.target, span : Source.span) : string =
    (#links env := (page, anchor, span) :: !(#links env);
     if page = from andalso anchor = "" then List.last (String.fields (fn c => c = #"/") page)
     else (if page = from then "" else #root env ^ page) ^ (if anchor = "" then "" else "#" ^ anchor))

  (* A reference the library does not resolve, looked up in the Basis Library
     it is written on: NONE when it is not there either, SOME NONE when it is
     but its pages are not to be linked, and SOME (SOME link) otherwise. A
     link out of the output is not checked (verify cannot see those pages). *)
  (* A name of a library the documented one is written on: the Basis
     Library, or one of --library-docs. SOME NONE where it has no pages to
     link to. *)
  fun outside (env : env) (c : string) : string option option =
    List.foldl (fn ({index, root}, found) =>
                  case found of
                    SOME _ => found
                  | NONE =>
                      (case R.resolve (index, "", [], []) c of
                         R.Target {page, anchor} =>
                           SOME (Option.map (fn r => #root env ^ r ^ page ^ (if anchor = "" then "" else "#" ^ anchor)) root)
                       | _ => NONE))
               NONE (#outer env)

  (* A structure's name, as a link to its page when it has one. *)
  fun strLink (env : env, from : string, name : string) : string =
    case #strPageOf env name of
      SOME page => "[" ^ DocMarkdown.code name ^ "](" ^ href (env, from, {page = page, anchor = ""}, Source.noSpan) ^ ")"
    | NONE => DocMarkdown.code name

  (* A path without `dir/..` in it. *)
  fun normalise (path : string) : string =
    if path="" then "" else
      let val canonical=OS.Path.mkCanonical path
      in if OS.Path.validVolume {isAbs=true,vol="C:"} then
           String.map (fn #"\\" => #"/" | c => c) canonical else canonical end

  (* Native Windows paths need a file URI in Markdown, including UNC hosts. *)
  fun sourceUrl path =
    if OS.Path.validVolume {isAbs=true,vol="C:"} andalso OS.Path.isAbsolute path andalso OS.Path.getVolume path<>"" then
      let val hex="0123456789ABCDEF"
          val encoded=String.translate (fn c =>
            if Char.ord c<128 andalso (Char.isAlphaNum c orelse Char.contains "-._~/:" c) then str c else
              "%" ^ str (String.sub (hex,Char.ord c div 16)) ^ str (String.sub (hex,Char.ord c mod 16))) path
      in "file:" ^ (if String.isPrefix "//" path then "" else "///") ^ encoded end
    else path

  (* A link to a source file from a page: the way back to where the paths of
     the sources begin, and then the path; an absolute path is where it is. *)
  fun sourceLink (env : env, root : string, file : string) : string =
    let val f = normalise file
    in "[" ^ DocMarkdown.escape f ^ "](" ^ (if OS.Path.isAbsolute f then sourceUrl f else root ^ #up env ^ f) ^ ")" end

  (* ---- counting ---- *)
  fun entriesOf (items : I.item list) : I.entryRecord list =
    List.concat (List.map (fn I.Item (I.Entry e) =>
                                (if #kind e = I.Include orelse #kind e = I.Sharing then [] else [e])
                                @ (case #body e of SOME inner => entriesOf inner | NONE => [])
                            | _ => []) items)

  fun isDocumented (e : I.entryRecord) : bool = not (List.null (#doc e)) orelse isSome (#leader e)

  (* A value whose type shows an arrow is expected to have a usage head. *)
  fun isFunction (e : I.entryRecord) : bool =
    #kind e = I.Val andalso String.isSubstring "->" (#spec e)

  fun reserved (doc : I.doc, keyword : string) : T.inline list list =
    List.mapPartial (fn T.Reserved {keyword = k, body, ...} => if k = keyword then SOME body else NONE | _ => NONE) doc

  fun statusOf (doc : I.doc) : string =
    case reserved (doc, "Status") of body :: _ => T.plain body | [] => "required"

  fun areaOf (doc : I.doc) : string option =
    case reserved (doc, "Area") of body :: _ => SOME (T.plain body) | [] => NONE

  (* The first paragraph on one line: the summary of index pages. *)
  fun summaryOf (doc : I.doc) : T.inline list =
    case List.find (fn T.Para _ => true | _ => false) doc of
      SOME (T.Para is) => is
    | _ => []

  (* ---- the blocks of a comment ---- *)
  (* strict: a reference that leads nowhere is an error. It is, for what a
     signature of the library says; it is not for a structure's own comment,
     which may name the library's internals -- `RuneIODesc.FD` is real and is
     documented nowhere. *)
  (* The variables of a law of a signature, where it elaborated: set by the
     site when the library has been elaborated (quickcheck M7). *)
  val lawVariables : (string * string -> DocElab.variable list option) ref = ref (fn _ => NONE)
  (* What the list of laws that do not hold, or are not tested, says of a law
     of a signature (--law-skips): its kind, FAILS or UNTESTED, why, and the
     structures it is listed at. Set by the site. *)
  val lawSkips : (string * string -> {kind : string, why : string, at : string list} list) ref = ref (fn _ => [])

  fun blocksAt (strict : bool) (idPrefixOpt : string option)
               (env : env, page : string, sigName : string, path : string list, args : string list, span : Source.span)
               (doc : I.doc) : string =
    let
      (* quiet: a reference that leads nowhere is plain code, as the
         arbitrary of a law's domain is, which names the tester's library *)
      fun linkWith quiet c =
        case R.resolve (#index env, sigName, path, args) c of
          R.Target t => SOME (href (env, page, t, span))
        | R.Unresolved =>
            (case outside env c of
               SOME l => l
             | NONE =>
                 (if quiet then ()
                  else (if strict andalso #ownSignature env sigName then DocDiag.error else DocDiag.warn)
                         (span, "`" ^ c ^ "` names nothing that is documented");
                  NONE))
        | R.Unknown => Option.join (outside env c)
        | _ => NONE
      val link = linkWith false
      val inl = M.inlines link
      fun labelled (label, body) = "**" ^ label ^ "** " ^ inl body ^ "\n\n"
      fun quoted s = String.concatWith "\n" (List.map (fn l => if l = "" then ">" else "> " ^ l)
                                                      (String.fields (fn c => c = #"\n") s)) ^ "\n\n"
      fun one b =
        case b of
          T.Reserved {keyword, modifier, body} =>
            (case keyword of
               "Raises" =>
                 ((case T.firstCode body of
                     SOME exn =>
                       (case R.resolve (#index env, sigName, path, args) exn of
                          R.Target _ => ()
                        | _ => if #ownSignature env sigName andalso not (isSome (outside env exn))
                               then DocDiag.error (span, "`Raises:` names `" ^ exn ^ "`, which is no exception that is documented")
                               else ())
                   | NONE => ());
                  labelled ("Raises", body))
             | "Law" =>
                 (* the variables each law holds for, as elaboration typed them *)
                 let
                   val parts = DocLawGrammar.parts body
                   val vars = List.concat (List.mapPartial (fn l => !lawVariables (sigName, l)) (#laws parts))
                   val gens = List.map #2 (#domains parts)
                   val inl = M.inlines (fn c => linkWith (List.exists (fn g => g = c) gens) c)
                   fun labelled (label, body) = "**" ^ label ^ "** " ^ inl body ^ "\n\n"
                   val (_, onceRev) =
                     List.foldl (fn (v : DocElab.variable, (seen, acc)) =>
                                   if StringSet.member (seen, #name v) then (seen, acc)
                                   else (StringSet.add (seen, #name v), v :: acc))
                                (StringSet.empty, []) vars
                   val once = List.rev onceRev
                   val head = case modifier of SOME m => "Law (" ^ M.escape m ^ ")" | NONE => "Law"
                   (* a law on the list of those that do not hold, or are
                      not tested, says so beneath it *)
                   fun listing [x] = x
                     | listing [x, y] = x ^ " and " ^ y
                     | listing (x :: rest) = x ^ ", " ^ listing rest
                     | listing [] = ""
                   fun mark (code, {kind, why, at}) =
                     "> **" ^ (if kind = "FAILS" then "Does not hold in Rune" else "Not tested in Rune") ^ "**"
                     ^ (if List.length (#laws parts) > 1 then " (" ^ M.code code ^ ")" else "")
                     ^ " at " ^ listing (List.map M.code at) ^ ": " ^ inl (T.inlines (fn _ => ()) why) ^ "\n\n"
                   val marks = String.concat (List.concat (List.map (fn code => List.map (fn m => mark (code, m))
                                                                                          (!lawSkips (sigName, code)))
                                                                    (#laws parts)))
                 in
                   (if List.null once then labelled (head, body)
                    else "**" ^ head ^ "** " ^ inl body ^ " (for every "
                         ^ String.concatWith ", " (List.map (fn {name, ty, ...} => M.code (name ^ " : " ^ ty)) once)
                         ^ ")\n\n")
                   ^ marks
                 end
             | "Example" => labelled ("Example", body)
             | "Counterexample" => labelled ("Counterexample", body)
             | "Complexity" => labelled ("Complexity", body)
             | "See also" => labelled ("See also", body)
             | "Equivalents" => "**Equivalents** " ^ M.inlines (linkWith true) body ^ "\n\n"
             | "Area" => ""
             | "Status" => ""
             | "Implements" => ""
             | "Pinned by" => ""
             | _ =>
                 if T.isNote keyword then
                   quoted ("**" ^ keyword ^ "**" ^ (case modifier of SOME m => " (" ^ M.escape m ^ ")" | NONE => "") ^ " " ^ inl body)
                 else "")
        | T.Artifact {kind, slug, caption, code, span = artSpan} =>
            (case idPrefixOpt of
               NONE => ""
             | SOME idPrefix =>
                 let
                   val id = idPrefix ^ (case slug of SOME s => "-" ^ s | NONE => "")
                   val sp = DocArtifacts.specOf kind
                   val (relPath, altText, codeDisplay) =
                     case StringMap.find (!(#artifacts env), id) of
                       SOME (art : DocArtifacts.artifact) => (#path art, #alt art, #codeDisplay art)
                     | NONE => (#subdir sp ^ "/" ^ id ^ #extension sp, T.plain caption, code)
                   val src = #root env ^ relPath
                   val () = #links env := (relPath, "", artSpan) :: !(#links env)
                 in
                   M.image {alt = altText, src = src}
                   ^ "\n\n<details><summary>Code</summary>\n\n"
                   ^ M.fenced ("sml", codeDisplay)
                   ^ "</details>\n\n"
                 end)
        | _ => M.block link b
    in
      String.concat (List.map one doc)
    end

  (* The text of a comment in a table cell. *)
  fun cellOf (env : env, page, sigName, path, args, span) (doc : I.doc) : string =
    let
      fun link c =
        case R.resolve (#index env, sigName, path, args) c of
          R.Target t => SOME (href (env, page, t, span))
        | _ => NONE
    in
      String.concatWith "<br><br>"
        (List.mapPartial (fn T.Para is => SOME (M.cell link is)
                           | T.Reserved {keyword, body, ...} =>
                               if T.isNote keyword orelse keyword = "Example" orelse keyword = "Counterexample"
                                  orelse keyword = "See also"
                               then SOME ("**" ^ keyword ^ "** " ^ M.cell link body) else NONE
                           | T.CodeBlock c => SOME (M.code (T.oneLine c))
                           | T.Bullets items => SOME (String.concatWith "<br>" (List.map (fn is => "&bull; " ^ M.cell link is) items))
                           | T.Artifact _ => NONE)
                         doc)
    end

  fun mark (env : env, page : string, binding : I.binding, span : Source.span) : string =
    let val a = DocAnchor.anchor binding
    in #anchors env := (page, a, span) :: !(#anchors env); M.anchor a end

  (* ---- the checks of an entry ---- *)
  (* The sites that check the member at path.name of signature sigName: those
     labelled with a structure that implements it. *)
  val blocks = blocksAt true NONE
  val blocksLoose = blocksAt false NONE

  fun sitesOf (env : env, sigName : string, member : string) : (string * DocTests.site) list =
    List.concat
      (List.map (fn c : DocClaims.claim =>
                   if #signat c <> sigName orelse #isFunctor c then []
                   else List.map (fn s => (#name c, s))
                                 (Option.getOpt (StringMap.find (#tests env, #name c ^ "." ^ member), [])))
                (#claims env))

  (* The checks of an entry. A label names a member by its name alone,
     `Array.array/Size-negative`, so where a signature has a type and a value
     of one name -- `ARRAY` has both an `array` -- the checks are the value's,
     which is what they call; counted under both, they would count twice. *)
  fun sitesOfEntry (env : env, sigName : string, e : I.entryRecord) : (string * DocTests.site) list =
    case sitesOf (env, sigName, String.concatWith "." (#path e @ [#name e])) of
      [] => []
    | sites =>
        let
          (* only a type with checks needs to know whether a value shares its name *)
          val isType = case #kind e of I.Type => true | I.Eqtype => true | I.Datatype => true | _ => false
          val valueToo =
            isType andalso List.exists (fn e' : I.entryRecord => #kind e' = I.Val andalso #name e' = #name e
                                                                 andalso #path e' = #path e)
                                       (entriesOf (R.bodyOf (#index env, sigName)))
        in
          if valueToo then [] else sites
        end

  fun distinct (xs : string list) : string list =
    let
      val (_, revAcc) =
        List.foldl (fn (x, (seen, acc)) =>
                      if StringSet.member (seen, x) then (seen, acc)
                      else (StringSet.add (seen, x), x :: acc))
                   (StringSet.empty, []) xs
    in List.rev revAcc end

  (* The number of different checks among some sites: a check of a test
     functor is one, however many structures the functor is applied to. *)
  fun countSites (sites : (string * DocTests.site) list) : int =
    List.length (distinct (List.map (fn (structure', s : DocTests.site) =>
                                       case #via s of
                                         SOME f => f ^ " " ^ #case' s
                                       | NONE => structure' ^ " " ^ #file s ^ " " ^ #case' s) sites))

  fun siteText (s : DocTests.site) : string =
    M.code (#case' s)
    ^ (case (#kind s, #exn s) of
         ("raises", SOME e) => " (raises " ^ M.escape e ^ ")"
       | ("raises", NONE) => " (raises)"
       | _ => "")

  (* A collapsed list: the checks written for one structure by file, then
     those of test functors, each once with the structures it is applied to. *)
  fun testsBlock (env : env, sites : (string * DocTests.site) list) : string =
    if List.null sites then ""
    else
      let
        fun fileLink f = sourceLink (env, #root env, f)
        val direct = List.filter (fn (_, s : DocTests.site) => not (isSome (#via s))) sites
        val viaFunctor = List.filter (fn (_, s : DocTests.site) => isSome (#via s)) sites
        val directGroups = distinct (List.map (fn (st, s : DocTests.site) => st ^ "\t" ^ #file s) direct)
        val functorFiles = distinct (List.mapPartial (fn (_, s : DocTests.site) => #via s) viaFunctor)
        fun directLine key =
          let
            val mine = List.filter (fn (st, s : DocTests.site) => st ^ "\t" ^ #file s = key) direct
            val (st, first) = List.hd mine
          in
            "For " ^ M.code st ^ ", in " ^ fileLink (#file first) ^ ": "
            ^ String.concatWith " &middot; " (distinct (List.map (fn (_, s) => siteText s) mine)) ^ "\n\n"
          end
        fun functorLine f =
          let
            val mine = List.filter (fn (_, s : DocTests.site) => #via s = SOME f) viaFunctor
          in
            "In " ^ fileLink f ^ ", applied to "
            ^ String.concatWith ", " (List.map M.code (distinct (List.map #1 mine))) ^ ": "
            ^ String.concatWith " &middot; " (distinct (List.map (fn (_, s) => siteText s) mine)) ^ "\n\n"
          end
      in
        "<details><summary>Tests (" ^ Int.toString (countSites sites) ^ ")</summary>\n\n"
        ^ String.concat (List.map directLine directGroups)
        ^ String.concat (List.map functorLine functorFiles)
        ^ "</details>\n\n"
      end

  (* A collapsed list of what the annotations say about the structures that
     implement the signature. keysOf: what to look up for a structure, its
     members `List.take` or the structure against the signature, `List:LIST`.
     A remark that is made about several is there once, with all it is about. *)
  fun annotationsBlock (env : env, sigName : string, keysOf : string -> string list) : string =
    let
      val (title, find) = #annotations env
      val found =
        List.concat (List.map (fn c : DocClaims.claim =>
                                 if #signat c <> sigName orelse #isFunctor c then []
                                 else List.concat (List.map find (keysOf (#name c))))
                              (#claims env))
      val texts = distinct (List.map #2 found)
      fun line text =
        "- **" ^ String.concatWith ", " (List.map M.escape (distinct (List.mapPartial (fn (about, t) => if t = text then SOME about else NONE) found)))
        ^ "** &mdash; " ^ M.escape text ^ "\n"
    in
      if List.null texts then ""
      else "<details><summary>" ^ M.escape title ^ " (" ^ Int.toString (List.length texts) ^ ")</summary>\n\n"
           ^ String.concat (List.map line texts) ^ "\n</details>\n\n"
    end

  (* ---- entries ---- *)
  fun headingLevel (path : string list) : string = if List.null path then "### " else "#### "

  fun fieldRows (env : env, page, sigName, owner : string list, span) (fields : I.field list) : string list list =
    List.map (fn {label, ty, doc} : I.field =>
                [mark (env, page, {bound = I.BField, path = owner, name = label}, span) ^ M.code label,
                 M.cell (fn _ => NONE) [T.Code ty],
                 cellOf (env, page, sigName, owner, [], span) doc]) fields

  (* An entry with the entries documented with it (those it leads). *)
  fun entry (env : env, page : string, sigName : string, proseIdx : int ref)
            (e : I.entryRecord, followers : I.entryRecord list) : string =
    let
      val group = e :: followers
      val path = #path e
      val span = #span e
      val args = List.concat (List.map (fn g : I.entryRecord => List.concat (List.map #args (#heads g))) group)
      val names = String.concatWith ", " (List.map (fn g : I.entryRecord => M.code (#name g)) group)
      val marks = String.concat (List.map (fn g : I.entryRecord =>
                                             mark (env, page, {bound = I.BEntry (#kind g), path = #path g, name = #name g}, #span g))
                                          group)
      val spec = M.fenced ("sml", String.concatWith "\n" (List.map #spec group))
      val consTable =
        if List.null (#cons e) then ""
        else
          M.table (["Constructor", "Argument", "Description"],
                   List.concat
                     (List.map (fn {name, arg, fields, doc} : I.con =>
                                  [mark (env, page, {bound = I.BCon, path = path, name = name}, span) ^ M.code name,
                                   (case arg of SOME t => M.cell (fn _ => NONE) [T.Code t] | NONE => ""),
                                   cellOf (env, page, sigName, path, [], span) doc]
                                  :: List.map (fn row => case row of
                                                           [l, t, d] => ["&nbsp;&nbsp;&nbsp;&nbsp;" ^ l, t, d]
                                                         | _ => row)
                                              (fieldRows (env, page, sigName, path @ [name], span) fields))
                               (#cons e)))
      val fieldTable =
        if List.null (#fields e) then ""
        else M.table (["Field", "Type", "Description"], fieldRows (env, page, sigName, path @ [#name e], span) (#fields e))
      val entryAnchor = DocAnchor.anchor {bound = I.BEntry (#kind e), path = path, name = #name e}
      val inner =
        case #body e of
          SOME items => items' (env, page, sigName, proseIdx) items
        | NONE => ""
      (* the notes that the implementations have on these members *)
      val instanceNotes =
        String.concat
          (List.map (fn c : DocClaims.claim =>
                       String.concat
                         (List.map (fn (member, doc) =>
                                      if List.exists (fn g : I.entryRecord =>
                                                        String.concatWith "." (#path g @ [#name g]) = member) group
                                      then "In " ^ M.code (#name c) ^ ":\n\n" ^ blocks (env, page, sigName, path, args, #span c) doc
                                      else "")
                                   (#notesOf env (#name c))))
                    (List.filter (fn c : DocClaims.claim => #signat c = sigName andalso not (#isFunctor c)) (#claims env)))
    in
      headingLevel path ^ marks ^ names ^ "\n\n"
      ^ (if #kind e = I.Structure andalso isSome (#body e) then "" else spec)
      ^ (case (#kind e, #sigref e) of
           (I.Structure, SOME s) =>
             if StringMap.member (#signatures (#index env), s)
             then "A substructure: its members are described on the page of ["
                  ^ M.code s ^ "](" ^ href (env, page, {page = R.sigPage s, anchor = ""}, span) ^ ").\n\n"
             else ""
         | _ => "")
      ^ blocksAt true (SOME (sigName ^ "-" ^ entryAnchor)) (env, page, sigName, path, args, span) (#doc e)
      ^ consTable ^ fieldTable
      ^ (case List.mapPartial (fn g : I.entryRecord =>
                                 if List.null (#path g) then #topLevel env (sigName, #name g) else NONE) group of
           [] => ""
         | tops => "Also in the [top-level environment](" ^ #root env ^ "top-level.md): "
                   ^ String.concatWith ", " (List.map M.code tops) ^ ".\n\n")
      ^ instanceNotes
      ^ annotationsBlock (env, sigName,
                          fn structure' =>
                            List.concat (List.map (fn g : I.entryRecord =>
                                                     (* a check of a constructor is one of its datatype *)
                                                     List.map (fn n => String.concatWith "." (structure' :: #path g @ [n]))
                                                              (#name g :: List.map #name (#cons g)))
                                                  group))
      ^ testsBlock (env, List.concat (List.map (fn g : I.entryRecord => sitesOfEntry (env, sigName, g)) group))
      ^ inner
    end

  (* The items of a body: sections, prose, and entries with their followers. *)
  and items' (env : env, page : string, sigName : string, proseIdx : int ref) (items : I.item list) : string =
    let
      fun go [] = []
        | go (I.Section title :: rest) = ("## " ^ M.escape title ^ "\n\n") :: go rest
        | go (I.Prose doc :: rest) =
            (proseIdx := !proseIdx + 1;
             blocksAt true (SOME (sigName ^ "-prose-" ^ Int.toString (!proseIdx)))
                      (env, page, sigName, [], [], Source.noSpan) doc :: go rest)
        | go (I.Item (I.Entry e) :: rest) =
            if #kind e = I.Sharing then go rest
            else if #kind e = I.Include then includeNote e :: go rest
            else
              let
                fun follows (I.Item (I.Entry f)) = #leader f = SOME (#name e)
                  | follows _ = false
                fun take (l, acc) = case l of x :: xs => if follows x then take (xs, x :: acc) else (List.rev acc, l)
                                            | [] => (List.rev acc, [])
                val (fs, rest') = take (rest, [])
              in
                entry (env, page, sigName, proseIdx) (e, List.map (fn I.Item (I.Entry f) => f | _ => e) fs) :: go rest'
              end
      (* `include S`: what is inherited, each member with its summary and a
         link to where it is described *)
      and includeNote (e : I.entryRecord) =
        case #sigref e of
          SOME s =>
            let
              val known = StringMap.member (#signatures (#index env), s)
              val target = if known
                           then "[" ^ M.code s ^ "](" ^ href (env, page, {page = R.sigPage s, anchor = ""}, #span e) ^ ")"
                           else M.code s
              val inherited = if known then entriesOf (R.bodyOf (#index env, s)) else []
              fun row (m : I.entryRecord) =
                ["[" ^ M.code (String.concatWith "." (#path m @ [#name m])) ^ "]("
                 ^ href (env, page, {page = R.sigPage s,
                                     anchor = DocAnchor.anchor {bound = I.BEntry (#kind m), path = #path m, name = #name m}},
                         #span e) ^ ")",
                 I.kindName (#kind m),
                 M.cell (fn _ => NONE) (summaryOf (#doc m))]
            in
              "**Included from " ^ target ^ "**: " ^ M.code (#spec e) ^ "\n\n"
              ^ blocks (env, page, sigName, #path e, [], #span e) (#doc e)
              ^ (if List.null inherited then "" else M.table (["Member", "", ""], List.map row inherited))
            end
        | NONE => (case #body e of SOME inner => items' (env, page, sigName, proseIdx) inner | NONE => "")
    in
      String.concat (go items)
    end

  (* ---- the interface ---- *)
  (* A gap between two declarations keeps the blank line the source puts
     there, and the comments the source had between them are gone, so the
     block reads as a column of declarations with a blank line between every
     two. Tighten it: a run of newlines becomes one, and the indentation of
     the next token, which is the last line of the gap, stays. *)
  fun tighten (text : string) : string =
    if not (CharVector.exists (fn c => c = #"\n") text) then text
    else
      case String.fields (fn c => c = #"\n") text of
        [] => text
      | first :: rest =>
          let
            fun keep [] = []
              | keep [last] = [last]
              | keep (l :: more) = if CharVector.all Char.isSpace l then keep more else l :: keep more
          in String.concatWith "\n" (first :: keep rest) end

  fun interface (env : env, page : string, pieces : I.piece list, span : Source.span) : string =
    "<pre>\n"
    ^ String.concat (List.map (fn (text, NONE) => M.escapeHtml (tighten text)
                                | (text, SOME b) =>
                                    "<a href=\"" ^ href (env, page, {page = page, anchor = DocAnchor.anchor b}, span) ^ "\">"
                                    ^ M.escapeHtml text ^ "</a>") pieces)
    ^ "\n</pre>\n\n"

  fun sections (items : I.item list) : string list =
    List.mapPartial (fn I.Section t => SOME t | _ => NONE) items

  (* GitHub's anchor of a heading: lowercased, punctuation dropped, blanks to
     hyphens. Section titles are ours, so this is safe for them. *)
  fun headingAnchor (title : string) : string =
    String.translate (fn c => if Char.isAlphaNum c then String.str (Char.toLower c)
                              else if c = #" " orelse c = #"-" then "-" else "") (Ident.asciiSpelling title)

  (* ---- a structure's page ---- *)
  (* A signature says what a member means; a structure says what it is here.
     So this page shows every member with the type elaboration gives it --
     `Word8Vector.sub` is `vector * int -> word` where `MONO_VECTOR` can only
     write `vector * int -> elem` -- and links each to its description on the
     signature's page. Nothing the signature says is repeated here. *)
  fun structurePage (env : env, library : string)
                    ({name, file, span, doc, notes, mine, within, describedBy, members, area, status, anchorOf}
                       : {name : string, file : string, span : Source.span, doc : I.doc,
                          notes : (string * I.doc) list, mine : DocClaims.claim list,
                          (* the structure around this one whose signature specifies it, and that signature *)
                          within : (string * string) option,
                          (* the signatures whose pages describe the members *)
                          describedBy : string list,
                          members : (string * DocElab.member) list option,
                          area : string option, status : string,
                          (* where a signature describes a member of this kind and name *)
                          anchorOf : string * string -> (string * string) option}) : string =
    let
      val page = R.strPage name
      val sigNames = List.map (fn c : DocClaims.claim => #signat c) mine
      val first = case describedBy of sg :: _ => sg | [] => ""
      (* the structure's own prose: what the claim paragraphs say is in the
         table above, and the area in the line above that *)
      val overview =
        List.filter (fn T.Reserved {keyword, ...} =>
                          not (keyword = "See also" orelse keyword = "Implements"
                               orelse keyword = "Status" orelse keyword = "Area")
                      | _ => true) doc
      val seeAlso = reserved (doc, "See also")
      fun link c =
        case R.resolve (#index env, first, [], []) c of
          R.Target t => SOME (href (env, page, t, span))
        | _ => NONE
      fun sigLink sg = "[" ^ M.code sg ^ "](" ^ href (env, page, {page = R.sigPage sg, anchor = ""}, span) ^ ")"
      (* a member links to where a signature describes it, when one does *)
      fun linked (kind : string, m : string) =
        case anchorOf (kind, m) of
          SOME t => "[" ^ M.code m ^ "](" ^ href (env, page, {page = #1 t, anchor = #2 t}, span) ^ ")"
        | NONE => M.code m
      fun row (m, DocElab.MVal ty) = SOME ["val", linked ("val", m), M.code ty]
        | row (m, DocElab.MExn NONE) = SOME ["exception", linked ("exn", m), ""]
        | row (m, DocElab.MExn (SOME ty)) = SOME ["exception", linked ("exn", m), M.code ("of " ^ ty)]
        | row (m, DocElab.MType {defn = SOME d, ...}) = SOME ["type", linked ("type", m), M.code d]
        | row (m, DocElab.MType {defn = NONE, ...}) = SOME ["type", linked ("type", m), "*a type of its own*"]
        | row (m, DocElab.MData {cons, ...}) =
            SOME ["datatype", linked ("type", m), String.concatWith " &#124; " (List.map M.code cons)]
        (* a substructure has a page of its own, and says which signature it implements *)
        | row (m, DocElab.MStr) =
            let
              val full = name ^ "." ^ m
              val its = List.filter (fn c : DocClaims.claim => #name c = full) (#claims env)
            in
              SOME ["structure",
                    (case #strPageOf env full of
                       SOME p => "[" ^ M.code m ^ "](" ^ href (env, page, {page = p, anchor = ""}, span) ^ ")"
                     | NONE => linked ("str", m)),
                    String.concatWith ", " (List.map (fn c => sigLink (#signat c)) its)]
            end
        (* a constructor belongs to the datatype's row *)
        | row (_, DocElab.MCon _) = NONE
      val rows = case members of SOME ms => List.mapPartial row ms | NONE => []
      (* the checks of the suite that name this structure, member by member:
         two members may each have a case of one name, `Array.sub/basic` and
         `Array.update/basic`, and those are two checks *)
      val checks =
        case members of
          NONE => 0
        | SOME ms =>
            List.foldl (fn (m, n) =>
                          n + countSites (List.map (fn s => (name, s))
                                                   (Option.getOpt (StringMap.find (#tests env, name ^ "." ^ m), []))))
                       0 (distinct (List.map #1 ms))
      val annotated =
        annotationsBlock (env, first,
                          fn structure' =>
                             if structure' <> name then []
                             else List.map (fn sg => name ^ ":" ^ sg) sigNames
                                  @ (case members of
                                       SOME ms => List.map (fn (m, _) => name ^ "." ^ m) ms
                                     | NONE => []))
    in
      "# structure " ^ name ^ "\n\n"
      ^ "[" ^ M.escape library ^ "](" ^ #root env ^ "README.md)"
      ^ (case area of SOME a => " &rsaquo; " ^ M.escape a | NONE => "")
      ^ " &rsaquo; [Structures](" ^ #root env ^ "structures.md) &rsaquo; **" ^ name ^ "**\n\n"
      ^ M.table (["", ""],
                 [[(if List.length sigNames = 1 then "Signature" else "Signatures"),
                   (case (sigNames, within) of
                      ([], SOME (outer, sg)) =>
                        "none: " ^ sigLink sg ^ " specifies it inside " ^ strLink (env, page, outer)
                    | ([], NONE) => "none: it matches no signature of the library"
                    | _ => String.concatWith ", " (List.map sigLink sigNames))],
                  ["Status", M.escape status],
                  ["Members", if List.null rows then "known only by elaborating the library"
                              else Int.toString (List.length rows)],
                  ["Tests", if StringMap.isEmpty (#tests env) then "not listed"
                            else Int.toString checks ^ " checks"],
                  ["Source", sourceLink (env, #root env, file)]])
      ^ (if List.null mine then ""
         else "## Synopsis\n\n"
              ^ M.fenced ("sml", String.concatWith "\n"
                                   (List.map (fn c : DocClaims.claim =>
                                                "structure " ^ name ^ (if #opaque c then " :> " else " : ") ^ #signat c
                                                ^ (if #realisations c = "" then "" else " " ^ #realisations c))
                                             mine)))
      ^ blocksAt false (SOME ("str-" ^ name)) (env, page, first, [], [], span) overview
      ^ (if List.null rows then ""
         else "## Members\n\n"
              ^ (case describedBy of
                   [] => "The types are this structure's own."
                 | sgs => "What each means is on " ^ String.concatWith " and " (List.map sigLink sgs)
                          ^ "; the types are this structure's own.")
              ^ "\n\n" ^ M.table (["", "Member", "Is"], rows))
      ^ (if List.null notes then ""
         else "## Notes\n\n"
              ^ String.concat (List.map (fn (m, d) =>
                                           "### " ^ M.escape m ^ "\n\n" ^ blocksLoose (env, page, first, [], [], span) d)
                                        notes))
      ^ annotated
      ^ (if List.null seeAlso then ""
         else "## See also\n\n" ^ String.concatWith " &middot; " (List.map (M.inlines link) seeAlso) ^ "\n\n")
      ^ "---\n\n<sub>Generated by runedoc from " ^ M.escape (normalise file) ^ "; do not edit.</sub>\n"
    end

  (* ---- the page ---- *)
  fun signaturePage (env : env, library : string)
                    ({name, file, span, doc, interface = pieces, sigexp, body, ...} : I.signatureRecord) : string =
    let
      val page = R.sigPage name
      val es = entriesOf body
      val documented = List.length (List.filter isDocumented es)
      val area = areaOf doc
      val overview = List.filter (fn T.Reserved {keyword = "See also", ...} => false | _ => true) doc
      val seeAlso = reserved (doc, "See also")
      val titles = sections body
      val contents =
        if List.null titles then ""
        else "## Contents\n\n"
             ^ String.concatWith " &middot;\n" (List.map (fn t => "[" ^ M.escape t ^ "](#" ^ headingAnchor t ^ ")") titles) ^ "\n\n"
      fun link c =
        case R.resolve (#index env, name, [], []) c of
          R.Target t => SOME (href (env, page, t, span))
        | _ => NONE
      (* the implementations, by name *)
      fun insert (c : DocClaims.claim, []) = [c]
        | insert (c, c' :: rest) = if #name c < #name c' then c :: c' :: rest else c' :: insert (c, rest)
      val mine = List.foldl insert [] (List.filter (fn c : DocClaims.claim => #signat c = name) (#claims env))
      fun statusOfClaim (c : DocClaims.claim) = case #status c of SOME st => st | NONE => statusOf doc
    in
      "# signature " ^ name ^ "\n\n"
      ^ "[" ^ M.escape library ^ "](" ^ #root env ^ "README.md)"
      ^ (case area of SOME a => " &rsaquo; " ^ M.escape a | NONE => "") ^ " &rsaquo; **" ^ name ^ "**\n\n"
      ^ M.table (["", ""],
                 [["Status", M.escape (statusOf doc)],
                  ["Implementations", if List.null mine then "none" else Int.toString (List.length mine)],
                  ["Documentation", Int.toString documented ^ " of " ^ Int.toString (List.length es) ^ " entries documented"],
                  ["Tests",
                   let
                     val perEntry = List.map (fn e : I.entryRecord => sitesOfEntry (env, name, e)) es
                     val checked = List.length (List.filter (fn l => not (List.null l)) perEntry)
                   in
                     if StringMap.isEmpty (#tests env) then "not listed"
                     else Int.toString (List.foldl (fn (l, n) => n + countSites l) 0 perEntry) ^ " checks of "
                          ^ Int.toString checked ^ " entries"
                   end],
                  ["Source", sourceLink (env, #root env, file)]])
      ^ "## Synopsis\n\n"
      ^ M.fenced ("sml", String.concatWith "\n"
                          (("signature " ^ name ^ (case sigexp of SOME s => " = " ^ s | NONE => ""))
                           :: List.map (fn c : DocClaims.claim =>
                                          (if #isFunctor c then "functor " ^ #name c ^ " (...)" else "structure " ^ #name c)
                                          ^ (if #opaque c then " :> " else " : ") ^ name
                                          ^ (if #realisations c = "" then "" else " " ^ #realisations c)
                                          ^ (if statusOfClaim c = "required" then "" else "  (* " ^ statusOfClaim c ^ " *)"))
                                       mine))
      ^ (if List.null mine then ""
         else M.table (["Implementation", "", "Source"],
                       List.map (fn c : DocClaims.claim =>
                                   [strLink (env, page, #name c), M.cell link (#summary c),
                                    sourceLink (env, #root env, #file c)])
                                mine))
      ^ blocksAt true (SOME (name ^ "-overview")) (env, page, name, [], [], span) overview
      ^ annotationsBlock (env, name, fn structure' => [structure' ^ ":" ^ name])
      ^ contents
      ^ (if List.null pieces orelse isSome sigexp then "" else "## Interface\n\n" ^ interface (env, page, pieces, span))
      ^ items' (env, page, name, ref 0) body
      ^ (if List.null seeAlso then ""
         else "## See also\n\n" ^ String.concatWith " &middot; " (List.map (M.inlines link) seeAlso) ^ "\n\n")
      ^ "---\n\n<sub>Generated by runedoc from " ^ M.escape (normalise file) ^ "; do not edit.</sub>\n"
    end
end
