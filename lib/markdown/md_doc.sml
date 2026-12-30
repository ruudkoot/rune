(* Lossless span-preserving CST editor with YamlDoc & TomlDoc frontmatter bridges (M6 & M7). *)

(* Implements: MD_DOC *)
structure MdDoc : MD_DOC =
struct
  type doc = MdCst.doc
  type diff_stats = MdCst.diff_stats

  fun patchErr (cat, code, msg) =
    raise MdPos.MdError {category = cat, code = code, message = msg, span = MdPos.emptySpan, context = NONE}

  val parseWith = MdCst.parseWith
  fun parse s = parseWith MdConfig.full s
  fun parseBytes cfg bytes = parseWith cfg (Byte.bytesToString bytes)

  fun readFileBytes (cfg : MdConfig.config, path : string) : Word8Vector.vector =
    (case #maxInputBytes (MdConfig.limitsOf cfg) of
       SOME m => FileIo.readBytesBounded (IntInf.fromInt m, path)
     | NONE => FileIo.readBytes path)
    handle FileIo.FileTooLarge _ => patchErr (MdPos.Limit, "L001", "input exceeds maxInputBytes limit")
         | IO.Io {name, ...} => patchErr (MdPos.Io, "IO01", "cannot open file: " ^ name)
         | OS.SysErr (msg, _) => patchErr (MdPos.Io, "IO01", "cannot open file: " ^ path ^ ": " ^ msg)

  fun atomicWriteBytes (path : string, bytes : Word8Vector.vector) : unit =
    FileIo.writeBytesAtomic (path, bytes)
    handle IO.Io {name, ...} => patchErr (MdPos.Io, "IO04", "atomic write failed for " ^ name)
         | OS.SysErr (msg, _) => patchErr (MdPos.Io, "IO04", "atomic write failed for " ^ path ^ ": " ^ msg)

  fun parseFile cfg path =
    let
      val cfg' =
        case MdConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => MdConfig.withSourceName (SOME path) cfg
    in
      parseBytes cfg' (readFileBytes (cfg', path))
    end

  fun fromAst opts d =
    parseWith MdConfig.full (Md.encodeWith opts d)

  val toString = MdCst.toString
  val toBytes = MdCst.toBytes
  val diffStats = MdCst.diffStats

  fun toAst (d : doc) : MdAst.document =
    Md.parseWith (#cfg d) (toString d)

  fun frontmatter (d : doc) : MdAst.frontmatter option =
    #frontmatter (toAst d)

  fun blockCount (d : doc) : int = List.length (#blocks d)

  fun blockAt (d : doc, idx : int) : MdAst.block option =
    if idx < 0 orelse idx >= List.length (#blocks d) then NONE
    else SOME (#astBlock (List.nth (#blocks d, idx)))

  fun toc (d : doc) : MdAst.toc_entry list =
    MdAst.extractToc (toAst d)

  (* ---- Raw lossless frontmatter update primitive ---- *)
  fun toCstKind MdAst.FmYaml = MdCst.FmYaml
    | toCstKind MdAst.FmToml = MdCst.FmToml
    | toCstKind MdAst.FmJson = MdCst.FmJson

  fun missingFmErr MdAst.FmYaml = ("F010", "document does not have YAML frontmatter")
    | missingFmErr MdAst.FmToml = ("F011", "document does not have TOML frontmatter")
    | missingFmErr MdAst.FmJson = ("F012", "document does not have JSON frontmatter")

  fun updateFrontmatterRaw (d : doc, kind : MdAst.fm_kind, f : string -> string * int) : doc =
    let
      val wantKind = toCstKind kind
      val (openLine, closeLine, rawBody) =
        case #frontmatter d of
          SOME (MdCst.FmClean {kind = k, openLine, closeLine, bodySpan = (lo, hi), ...}) =>
            if k = wantKind then (openLine, closeLine, MdCst.slice (#source d, lo, hi))
            else let val (c, m) = missingFmErr kind in patchErr (MdPos.Frontmatter, c, m) end
        | SOME (MdCst.FmDirty {kind = k, openLine, closeLine, body, ...}) =>
            if k = wantKind then (openLine, closeLine, body)
            else let val (c, m) = missingFmErr kind in patchErr (MdPos.Frontmatter, c, m) end
        | NONE => let val (c, m) = missingFmErr kind in patchErr (MdPos.Frontmatter, c, m) end
      val (newBody, bodyPreserved) = f rawBody
      val fencePreserved =
        case kind of
          MdAst.FmJson => 0
        | _ => String.size openLine + String.size closeLine
    in
      {
        cfg = #cfg d, source = #source d, bomBytes = #bomBytes d,
        defaultLineEnding = #defaultLineEnding d,
        frontmatter = SOME (MdCst.FmDirty {
          kind = wantKind, openLine = openLine, closeLine = closeLine,
          body = newBody, preservedBytes = fencePreserved + bodyPreserved
        }),
        blocks = #blocks d, footerTrivia = #footerTrivia d, footerSpan = #footerSpan d,
        insertedCount = #insertedCount d, deletedCount = #deletedCount d, fmTouched = true
      }
    end

  fun setFrontmatter (d : doc, {kind, raw, ...} : MdAst.frontmatter) : doc =
    let
      val nl = #defaultLineEnding d
      val newFm =
        case kind of
          MdAst.FmYaml =>
            MdCst.FmDirty {kind = MdCst.FmYaml, openLine = "---" ^ nl, closeLine = "---" ^ nl,
                           body = raw, preservedBytes = 0}
        | MdAst.FmToml =>
            MdCst.FmDirty {kind = MdCst.FmToml, openLine = "+++" ^ nl, closeLine = "+++" ^ nl,
                           body = raw, preservedBytes = 0}
        | MdAst.FmJson =>
            MdCst.FmDirty {kind = MdCst.FmJson, openLine = "", closeLine = "",
                           body = raw, preservedBytes = 0}
      (* Ensure first block has a blank line after freshly inserted frontmatter *)
      val bs' =
        case (#frontmatter d, #blocks d) of
          (NONE, b0 :: rest) =>
            if String.size (#leadingTrivia b0) = 0 then
              {cleanSpan = NONE, leadingTrivia = nl, bodyText = #bodyText b0,
               trailingNl = #trailingNl b0, astBlock = #astBlock b0} :: rest
            else #blocks d
        | _ => #blocks d
    in
      {
        cfg = #cfg d, source = #source d, bomBytes = #bomBytes d,
        defaultLineEnding = nl,
        frontmatter = SOME newFm,
        blocks = bs', footerTrivia = #footerTrivia d, footerSpan = #footerSpan d,
        insertedCount = #insertedCount d, deletedCount = #deletedCount d, fmTouched = true
      }
    end

  fun deleteFrontmatter (d : doc) : doc =
    {
      cfg = #cfg d, source = #source d, bomBytes = #bomBytes d,
      defaultLineEnding = #defaultLineEnding d,
      frontmatter = NONE,
      blocks = #blocks d, footerTrivia = #footerTrivia d, footerSpan = #footerSpan d,
      insertedCount = #insertedCount d, deletedCount = #deletedCount d, fmTouched = true
    }

  (* ---- Surgical block updates ---- *)
  fun setBlock (d : doc, idx : int, b : MdAst.block) : doc =
    let
      val bs = #blocks d
      val n = List.length bs
      val () = if idx < 0 orelse idx >= n then patchErr (MdPos.Patch, "PT01", "block index out of range") else ()
      fun upd (_, []) = []
        | upd (i, cb :: rest) =
            if i = idx then
              MdCst.makeDirtyBlock (d, #leadingTrivia cb, #trailingNl cb, b) :: rest
            else cb :: upd (i + 1, rest)
    in
      MdCst.withBlocks (d, upd (0, bs), 0, 0)
    end

  fun insertBlockBefore (d : doc, idx : int, b : MdAst.block) : doc =
    let
      val bs = #blocks d
      val n = List.length bs
      val nl = #defaultLineEnding d
      val () = if idx < 0 orelse idx > n then patchErr (MdPos.Patch, "PT01", "insertBlockBefore index out of range") else ()
      fun ins (0, []) = [MdCst.makeDirtyBlock (d, "", nl, b)]
        | ins (0, cb :: rest) =
            let
              val newCb = MdCst.makeDirtyBlock (d, #leadingTrivia cb, nl, b)
              val shiftedCb = {cleanSpan = NONE, leadingTrivia = nl, bodyText = #bodyText cb,
                               trailingNl = #trailingNl cb, astBlock = #astBlock cb}
            in
              newCb :: shiftedCb :: rest
            end
        | ins (i, cb :: rest) = cb :: ins (i - 1, rest)
        | ins (_, []) = []
    in
      MdCst.withBlocks (d, ins (idx, bs), 1, 0)
    end

  fun insertBlockAfter (d : doc, idx : int, b : MdAst.block) : doc =
    let
      val bs = #blocks d
      val n = List.length bs
      val nl = #defaultLineEnding d
      val () = if idx < 0 orelse idx >= n then patchErr (MdPos.Patch, "PT01", "insertBlockAfter index out of range") else ()
      fun ins (_, []) = []
        | ins (i, cb :: rest) =
            if i = idx then
              let
                val fixed = MdCst.ensureTrailingNl (nl, cb)
                val newCb = MdCst.makeDirtyBlock (d, nl, nl, b)
              in
                fixed :: newCb :: rest
              end
            else cb :: ins (i + 1, rest)
    in
      MdCst.withBlocks (d, ins (0, bs), 1, 0)
    end

  fun appendBlock (d : doc, b : MdAst.block) : doc =
    let
      val bs = #blocks d
      val nl = #defaultLineEnding d
    in
      if List.null bs then
        MdCst.withBlocks (d, [MdCst.makeDirtyBlock (d, "", nl, b)], 1, 0)
      else
        insertBlockAfter (d, List.length bs - 1, b)
    end

  fun deleteBlock (d : doc, idx : int) : doc =
    let
      val bs = #blocks d
      val n = List.length bs
      val () = if idx < 0 orelse idx >= n then patchErr (MdPos.Patch, "PT01", "deleteBlock index out of range") else ()
      fun rem (_, []) = []
        | rem (i, cb :: rest) = if i = idx then rest else cb :: rem (i + 1, rest)
    in
      MdCst.withBlocks (d, rem (0, bs), 0, 1)
    end

  (* ---- Heading-section resolution & surgical edits ---- *)
  fun headingMatches (target : string, blk : MdAst.block) : bool =
    case blk of
      MdAst.Heading {id, children, ...} =>
        let
          val title = MdAst.plainText children
          val slug = case id of SOME explicit => explicit | NONE => MdAst.slugify title
          val tSlug = MdAst.slugify target
        in title = target orelse slug = target orelse slug = tSlug end
    | _ => false

  fun resolveSectionBounds (d : doc, p : MdPath.path) : (int * int) option =
    let
      val bv = Vector.fromList (#blocks d)
      val n = Vector.length bv
      fun findEnd (i, lvl) =
        if i >= n then n
        else case #astBlock (Vector.sub (bv, i)) of
               MdAst.Heading {level, ...} => if level <= lvl then i else findEnd (i + 1, lvl)
             | _ => findEnd (i + 1, lvl)
      fun findByName (lo, hi, target) =
        let
          fun scan i =
            if i >= hi then NONE
            else
              let val b = #astBlock (Vector.sub (bv, i)) in
                if headingMatches (target, b) then
                  case b of MdAst.Heading {level, ...} => SOME (i, Int.min (hi, findEnd (i + 1, level))) | _ => NONE
                else scan (i + 1)
              end
        in scan lo end
      fun findByIdx (lo, hi, targetIdx) =
        let
          fun scan (i, c) =
            if i >= hi then NONE
            else case #astBlock (Vector.sub (bv, i)) of
                   MdAst.Heading {level, ...} =>
                     let val e = Int.min (hi, findEnd (i + 1, level)) in
                       if c = targetIdx then SOME (i, e) else scan (e, c + 1)
                     end
                 | _ => scan (i + 1, c)
        in if targetIdx < 0 then NONE else scan (lo, 0) end
      fun walk (lo, hi, []) = NONE
        | walk (lo, hi, [MdPath.Section s]) = findByName (lo, hi, s)
        | walk (lo, hi, [MdPath.SectionIndex i]) = findByIdx (lo, hi, i)
        | walk (lo, hi, MdPath.Section s :: rest) =
            (case findByName (lo, hi, s) of SOME (h, e) => walk (h + 1, e, rest) | NONE => NONE)
        | walk (lo, hi, MdPath.SectionIndex i :: rest) =
            (case findByIdx (lo, hi, i) of SOME (h, e) => walk (h + 1, e, rest) | NONE => NONE)
        | walk _ = NONE
    in
      walk (0, n, MdPath.segments p)
    end

  fun setSection (d : doc, p : MdPath.path, bodyBlocks : MdAst.block list) : doc =
    case resolveSectionBounds (d, p) of
      NONE => patchErr (MdPos.Patch, "PT02", "section not found: " ^ MdPath.toString p)
    | SOME (hIdx, endIdx) =>
        let
          val bs = #blocks d
          val nl = #defaultLineEnding d
          val prefix = List.take (bs, hIdx + 1)
          val prefixFixed =
            case List.rev prefix of
              h :: r => List.rev (MdCst.ensureTrailingNl (nl, h) :: r)
            | [] => []
          val suffix = List.drop (bs, endIdx)
          val newBody = List.map (fn b => MdCst.makeDirtyBlock (d, nl, nl, b)) bodyBlocks
        in
          MdCst.withBlocks (d, prefixFixed @ newBody @ suffix, List.length bodyBlocks, endIdx - hIdx - 1)
        end

  fun appendToSection (d : doc, p : MdPath.path, b : MdAst.block) : doc =
    case resolveSectionBounds (d, p) of
      NONE => patchErr (MdPos.Patch, "PT02", "section not found: " ^ MdPath.toString p)
    | SOME (_, endIdx) => insertBlockAfter (d, endIdx - 1, b)

  fun insertSectionAfter (d : doc, p : MdPath.path, heading : MdAst.block, body : MdAst.block list) : doc =
    case resolveSectionBounds (d, p) of
      NONE => patchErr (MdPos.Patch, "PT02", "section not found: " ^ MdPath.toString p)
    | SOME (_, endIdx) =>
        let
          val bs = #blocks d
          val nl = #defaultLineEnding d
          val prefix = List.take (bs, endIdx)
          val prefixFixed =
            case List.rev prefix of
              last :: r => List.rev (MdCst.ensureTrailingNl (nl, last) :: r)
            | [] => []
          val suffix = List.drop (bs, endIdx)
          val added = List.map (fn b => MdCst.makeDirtyBlock (d, nl, nl, b)) (heading :: body)
        in
          MdCst.withBlocks (d, prefixFixed @ added @ suffix, List.length added, 0)
        end

  fun deleteSection (d : doc, p : MdPath.path) : doc =
    case resolveSectionBounds (d, p) of
      NONE => patchErr (MdPos.Patch, "PT02", "section not found: " ^ MdPath.toString p)
    | SOME (hIdx, endIdx) =>
        let
          val bs = #blocks d
          val kept = List.take (bs, hIdx) @ List.drop (bs, endIdx)
        in
          MdCst.withBlocks (d, kept, 0, endIdx - hIdx)
        end

  fun renameHeading (d : doc, p : MdPath.path, newTitle : MdAst.inline list) : doc =
    case resolveSectionBounds (d, p) of
      NONE => patchErr (MdPos.Patch, "PT02", "section not found: " ^ MdPath.toString p)
    | SOME (hIdx, _) =>
        let
          val cb = List.nth (#blocks d, hIdx)
        in
          case #astBlock cb of
            MdAst.Heading {level, id, style, span, ...} =>
              let
                val newBlk = MdAst.Heading {level = level, id = id, style = style, children = newTitle, span = span}
                val opts = MdCst.emitCfg d
                val optsStyled = {
                  width = #width opts, headingStyle = style, bullet = #bullet opts,
                  fence = #fence opts, emphasis = #emphasis opts, alignTables = #alignTables opts,
                  lineEnding = #lineEnding opts
                }
                val newCb : MdCst.cst_block = {
                  cleanSpan = NONE,
                  leadingTrivia = #leadingTrivia cb,
                  bodyText = MdEmit.encodeBlock optsStyled newBlk,
                  trailingNl = #trailingNl cb,
                  astBlock = newBlk
                }
                fun upd (_, []) = []
                  | upd (i, x :: xs) = if i = hIdx then newCb :: xs else x :: upd (i + 1, xs)
              in
                MdCst.withBlocks (d, upd (0, #blocks d), 0, 0)
              end
          | _ => patchErr (MdPos.Patch, "PT03", "target block is not a heading")
        end

  (* ---- 1-byte surgical GFM task checkbox flipping ---- *)
  fun countTasksInBlock (b : MdAst.block) : int =
    case b of
      MdAst.List {items, ...} =>
        List.foldl (fn (it, acc) =>
          let val own = if Option.isSome (#checked it) then 1 else 0
          in acc + own + List.foldl (fn (sb, a) => a + countTasksInBlock sb) 0 (#blocks it) end) 0 items
    | MdAst.Quote {blocks, ...} => List.foldl (fn (sb, a) => a + countTasksInBlock sb) 0 blocks
    | MdAst.Alert {blocks, ...} => List.foldl (fn (sb, a) => a + countTasksInBlock sb) 0 blocks
    | _ => 0

  (* Flips the targetLocalIdx-th `[ ]`/`[x]`/`[X]` task marker inside a single block's raw text! *)
  fun flipNthCheckboxInText (raw : string, targetLocalIdx : int, checked : bool) : string option =
    let
      val n = String.size raw
      val replacement = if checked then "x" else " "
      fun lineEnd i =
        if i >= n then n
        else if String.sub (raw, i) = #"\n" orelse String.sub (raw, i) = #"\r" then i
        else lineEnd (i + 1)
      fun nextLine i =
        if i >= n then n
        else if String.sub (raw, i) = #"\n" then i + 1
        else if String.sub (raw, i) = #"\r" then
          if i + 1 < n andalso String.sub (raw, i + 1) = #"\n" then i + 2 else i + 1
        else nextLine (i + 1)
      fun skipSpaces (j, e) =
        if j < e andalso (String.sub (raw, j) = #" " orelse String.sub (raw, j) = #"\t") then skipSpaces (j + 1, e) else j
      fun stripQuotes (j, e) =
        let val j0 = skipSpaces (j, e) in
          if j0 < e andalso String.sub (raw, j0) = #">" then stripQuotes (j0 + 1, e) else j0
        end
      fun isTaskAt (j0, e) =
        let
          val j1 =
            if j0 < e andalso (String.sub (raw, j0) = #"-" orelse String.sub (raw, j0) = #"*" orelse String.sub (raw, j0) = #"+") then
              SOME (j0 + 1)
            else if j0 < e andalso Char.isDigit (String.sub (raw, j0)) then
              let fun digs k = if k < e andalso Char.isDigit (String.sub (raw, k)) then digs (k + 1) else k
                  val d = digs j0
              in if d < e andalso (String.sub (raw, d) = #"." orelse String.sub (raw, d) = #")") then SOME (d + 1) else NONE end
            else NONE
        in
          case j1 of
            NONE => NONE
          | SOME k =>
              let val k2 = skipSpaces (k, e) in
                if k2 > k andalso k2 + 2 < e andalso String.sub (raw, k2) = #"[" andalso String.sub (raw, k2 + 2) = #"]"
                   andalso (String.sub (raw, k2 + 1) = #" " orelse String.sub (raw, k2 + 1) = #"\t"
                            orelse String.sub (raw, k2 + 1) = #"x" orelse String.sub (raw, k2 + 1) = #"X")
                   andalso (k2 + 3 < n andalso
                            (String.sub (raw, k2 + 3) = #" " orelse String.sub (raw, k2 + 3) = #"\t"
                             orelse String.sub (raw, k2 + 3) = #"\n" orelse String.sub (raw, k2 + 3) = #"\r"))
                then SOME (k2 + 1)
                else NONE
              end
        end
      fun scan (lineStart, seen, fenceOpt : (char * int) option) =
        if lineStart >= n then NONE
        else
          let
            val e = lineEnd lineStart
            val contentStart = stripQuotes (lineStart, e)
            val lineStr = MdBlocks.expandLead (String.substring (raw, contentStart, e - contentStart))
            val nxt = nextLine e
          in
            case fenceOpt of
              SOME (fch, fcnt) =>
                if MdBlocks.closesFence ((fch, fcnt, 0, ""), lineStr) then
                  scan (nxt, seen, NONE)
                else scan (nxt, seen, fenceOpt)
            | NONE =>
                (case MdBlocks.fence lineStr of
                   SOME (fch, fcnt, _, _) => scan (nxt, seen, SOME (fch, fcnt))
                 | NONE =>
                     (case isTaskAt (contentStart, e) of
                        SOME boxCharPos =>
                          if seen = targetLocalIdx then
                            SOME (String.substring (raw, 0, boxCharPos) ^ replacement ^ String.extract (raw, boxCharPos + 1, NONE))
                          else scan (nxt, seen + 1, NONE)
                      | NONE => scan (nxt, seen, NONE)))
          end
    in
      scan (0, 0, NONE)
    end

  fun setTaskChecked (d : doc, taskIdx : int, checked : bool) : doc =
    let
      val () = if taskIdx < 0 then patchErr (MdPos.Patch, "PT04", "negative task index") else ()
      fun walk (_, []) = patchErr (MdPos.Patch, "PT04", "task index out of range: " ^ Int.toString taskIdx)
        | walk (seen, cb :: rest) =
            let val cnt = countTasksInBlock (#astBlock cb) in
              if taskIdx < seen + cnt then
                let
                  val localIdx = taskIdx - seen
                in
                  case flipNthCheckboxInText (#bodyText cb, localIdx, checked) of
                    SOME patchedText =>
                      let
                        val reParsed =
                          case #blocks (Md.parseWith (#cfg d) (patchedText ^ "\n")) of
                            b :: _ => b
                          | [] => #astBlock cb
                        val updated : MdCst.cst_block = {
                          cleanSpan = NONE,
                          leadingTrivia = #leadingTrivia cb,
                          bodyText = patchedText,
                          trailingNl = #trailingNl cb,
                          astBlock = reParsed
                        }
                      in
                        updated :: rest
                      end
                  | NONE => patchErr (MdPos.Patch, "PT04", "unable to locate checkbox token in block")
                end
              else cb :: walk (seen + cnt, rest)
            end
    in
      MdCst.withBlocks (d, walk (0, #blocks d), 0, 0)
    end

  (* ---- GFM Table surgical updates ---- *)
  fun setTableCell (d : doc, tblIdx : int, rowIdx : int, colIdx : int, cell : MdAst.inline list) : doc =
    case blockAt (d, tblIdx) of
      SOME (MdAst.Table {align, header, rows, span}) =>
        let
          val cols = List.length header
          val () = if colIdx < 0 orelse colIdx >= cols then patchErr (MdPos.Patch, "PT05", "table column out of range") else ()
          fun repAt (i, v, xs) =
            let
              fun go (_, []) = []
                | go (k, x :: rest) = if k = i then v :: rest else x :: go (k + 1, rest)
            in go (0, xs) end
          val (header', rows') =
            if rowIdx = ~1 then (repAt (colIdx, cell, header), rows)
            else if rowIdx >= 0 andalso rowIdx < List.length rows then
              (header, repAt (rowIdx, repAt (colIdx, cell, List.nth (rows, rowIdx)), rows))
            else patchErr (MdPos.Patch, "PT05", "table row out of range")
        in
          setBlock (d, tblIdx, MdAst.Table {align = align, header = header', rows = rows', span = span})
        end
    | _ => patchErr (MdPos.Patch, "PT05", "block is not a GFM table")

  fun appendTableRow (d : doc, tblIdx : int, row : MdAst.inline list list) : doc =
    case blockAt (d, tblIdx) of
      SOME (MdAst.Table {align, header, rows, span}) =>
        setBlock (d, tblIdx, MdAst.Table {align = align, header = header, rows = rows @ [row], span = span})
    | _ => patchErr (MdPos.Patch, "PT05", "block is not a GFM table")

  fun deleteTableRow (d : doc, tblIdx : int, rowIdx : int) : doc =
    case blockAt (d, tblIdx) of
      SOME (MdAst.Table {align, header, rows, span}) =>
        if rowIdx < 0 orelse rowIdx >= List.length rows then
          patchErr (MdPos.Patch, "PT05", "table row out of range")
        else
          let
            fun rem (_, []) = []
              | rem (i, r :: rs) = if i = rowIdx then rs else r :: rem (i + 1, rs)
          in
            setBlock (d, tblIdx, MdAst.Table {align = align, header = header, rows = rem (0, rows), span = span})
          end
    | _ => patchErr (MdPos.Patch, "PT05", "block is not a GFM table")

  (* ---- Link definitions & surgical link/image rewriting ---- *)
  fun formatLinkDefLine (label : string, dest : string, title : string option, nl : string) : string =
    "[" ^ label ^ "]: " ^ MdEmit.formatDestination dest
    ^ (case title of SOME t => MdEmit.formatTitle t | NONE => "") ^ nl

  fun setLinkDef (d : doc, label : string, dest : string, title : string option) : doc =
    let
      val norm = MdUnicode.normalizeLabel label
      val nl = #defaultLineEnding d
      val newLine = formatLinkDefLine (label, dest, title, nl)
      val text = toString d
      val ls = String.fields (fn c => c = #"\n") (String.translate (fn #"\r" => "" | c => String.str c) text)
      val cleanLs = case List.rev ls of "" :: r => List.rev r | _ => ls
      val replaced = ref false
      fun isTargetDef l =
        let val t = Ascii.trimLeftWith MdUnicode.isAsciiWhite l in
          String.isPrefix "[" t
          andalso (case Substring.position "]:" (Substring.full t) of
                     (pref, suf) =>
                       Substring.size suf >= 2
                       andalso MdUnicode.normalizeLabel (Substring.string (Substring.triml 1 pref)) = norm)
        end
      fun mapOutsideFences ([], _, acc) = List.rev acc
        | mapOutsideFences (l :: rest, fenceOpt : (char * int) option, acc) =
            let val expanded = MdBlocks.expandLead l in
              case fenceOpt of
                SOME (fch, fcnt) =>
                  let val nextF = if MdBlocks.closesFence ((fch, fcnt, 0, ""), expanded) then NONE else fenceOpt in
                    mapOutsideFences (rest, nextF, l :: acc)
                  end
              | NONE =>
                  (case MdBlocks.fence expanded of
                     SOME (fch, fcnt, _, _) => mapOutsideFences (rest, SOME (fch, fcnt), l :: acc)
                   | NONE =>
                       if not (!replaced) andalso isTargetDef l then
                         (replaced := true;
                          mapOutsideFences (rest, NONE, Ascii.trimRightWith (fn c => c = #"\n" orelse c = #"\r") newLine :: acc))
                       else mapOutsideFences (rest, NONE, l :: acc))
            end
      val updatedLines = mapOutsideFences (cleanLs, NONE, [])
    in
      if !replaced then
        parseWith (#cfg d) (String.concatWith nl updatedLines ^ nl)
      else
        let
          val ft = #footerTrivia d
          val bsFixed =
            if ft = "" then
              case List.rev (#blocks d) of
                last :: r => List.rev (MdCst.ensureTrailingNl (nl, last) :: r)
              | [] => []
            else #blocks d
          val sep =
            if ft = "" then (if List.null bsFixed then "" else nl)
            else
              let val lastCh = String.sub (ft, String.size ft - 1) in
                if lastCh = #"\n" orelse lastCh = #"\r" then "" else nl
              end
          val newFooter = ft ^ sep ^ newLine
        in
          {
            cfg = #cfg d, source = #source d, bomBytes = #bomBytes d,
            defaultLineEnding = nl, frontmatter = #frontmatter d,
            blocks = bsFixed, footerTrivia = newFooter, footerSpan = NONE,
            insertedCount = #insertedCount d + 1, deletedCount = #deletedCount d,
            fmTouched = #fmTouched d
          }
        end
    end

  fun deleteLinkDef (d : doc, label : string) : doc =
    let
      val norm = MdUnicode.normalizeLabel label
      val nl = #defaultLineEnding d
      val text = toString d
      val ls = String.fields (fn c => c = #"\n") (String.translate (fn #"\r" => "" | c => String.str c) text)
      val cleanLs = case List.rev ls of "" :: r => List.rev r | _ => ls
      fun isTargetDef l =
        let val t = Ascii.trimLeftWith MdUnicode.isAsciiWhite l in
          String.isPrefix "[" t
          andalso (case Substring.position "]:" (Substring.full t) of
                     (pref, suf) =>
                       Substring.size suf >= 2
                       andalso MdUnicode.normalizeLabel (Substring.string (Substring.triml 1 pref)) = norm)
        end
      fun filterOutsideFences ([], _, acc) = List.rev acc
        | filterOutsideFences (l :: rest, fenceOpt : (char * int) option, acc) =
            let val expanded = MdBlocks.expandLead l in
              case fenceOpt of
                SOME (fch, fcnt) =>
                  let val nextF = if MdBlocks.closesFence ((fch, fcnt, 0, ""), expanded) then NONE else fenceOpt in
                    filterOutsideFences (rest, nextF, l :: acc)
                  end
              | NONE =>
                  (case MdBlocks.fence expanded of
                     SOME (fch, fcnt, _, _) => filterOutsideFences (rest, SOME (fch, fcnt), l :: acc)
                   | NONE =>
                       if isTargetDef l then filterOutsideFences (rest, NONE, acc)
                       else filterOutsideFences (rest, NONE, l :: acc))
            end
      val kept = filterOutsideFences (cleanLs, NONE, [])
    in
      parseWith (#cfg d) (String.concatWith nl kept ^ (if List.null kept then "" else nl))
    end

  fun rewriteInBlock (d : doc, transform : MdAst.inline -> MdAst.inline) : doc =
    let
      fun mapI inl =
        let
          val m =
            case inl of
              MdAst.Emphasis {children, span} => MdAst.Emphasis {children = List.map mapI children, span = span}
            | MdAst.Strong {children, span} => MdAst.Strong {children = List.map mapI children, span = span}
            | MdAst.Strikethrough {children, span} => MdAst.Strikethrough {children = List.map mapI children, span = span}
            | MdAst.Link {destination, title, label, autolink, children, span} =>
                MdAst.Link {destination = destination, title = title, label = label, autolink = autolink,
                            children = List.map mapI children, span = span}
            | MdAst.Image {source, title, label, alt, span} =>
                MdAst.Image {source = source, title = title, label = label, alt = List.map mapI alt, span = span}
            | other => other
        in transform m end
      fun mapB b =
        case b of
          MdAst.Heading {level, id, style, children, span} =>
            MdAst.Heading {level = level, id = id, style = style, children = List.map mapI children, span = span}
        | MdAst.Paragraph {children, span} => MdAst.Paragraph {children = List.map mapI children, span = span}
        | MdAst.Quote {blocks, span} => MdAst.Quote {blocks = List.map mapB blocks, span = span}
        | MdAst.Alert {kind, blocks, span} => MdAst.Alert {kind = kind, blocks = List.map mapB blocks, span = span}
        | MdAst.List {ordered, start, tight, items, span} =>
            MdAst.List {ordered = ordered, start = start, tight = tight,
                        items = List.map (fn it => {checked = #checked it, blocks = List.map mapB (#blocks it), span = #span it}) items,
                        span = span}
        | MdAst.Table {align, header, rows, span} =>
            MdAst.Table {align = align, header = List.map (List.map mapI) header,
                         rows = List.map (List.map (List.map mapI)) rows, span = span}
        | MdAst.DefList {entries, span} =>
            MdAst.DefList {entries = List.map (fn e =>
              {term = List.map mapI (#term e),
               definitions = List.map (List.map mapB) (#definitions e),
               span = #span e}) entries, span = span}
        | other => other
      val bs' =
        List.map (fn cb =>
          let val b' = mapB (#astBlock cb) in
            if MdAst.equalBlock (#astBlock cb, b') then cb
            else MdCst.makeDirtyBlock (d, #leadingTrivia cb, #trailingNl cb, b')
          end) (#blocks d)
    in
      MdCst.withBlocks (d, bs', 0, 0)
    end

  fun rewriteLinks (d : doc, f : string -> string) : doc =
    rewriteInBlock (d, fn inl =>
      case inl of
        MdAst.Link {destination, title, label, autolink, children, span} =>
          MdAst.Link {destination = f destination, title = title, label = label, autolink = autolink, children = children, span = span}
      | other => other)

  fun rewriteImages (d : doc, f : string -> string) : doc =
    rewriteInBlock (d, fn inl =>
      case inl of
        MdAst.Image {source, title, label, alt, span} =>
          MdAst.Image {source = f source, title = title, label = label, alt = alt, span = span}
      | other => other)

  (* ---- Marker-bounded <!-- TOC --> ... <!-- /TOC --> update ---- *)
  fun updateToc (d : doc, maxLevel : int) : doc =
    let
      val entries = List.filter (fn e => #level e <= maxLevel) (toc d)
      val minLvl = List.foldl (fn (e, m) => Int.min (#level e, m)) 6 entries
      val nl = #defaultLineEnding d
      val tocBody =
        let
          fun escTocText s =
            String.translate (fn #"\\" => "\\\\" | #"[" => "\\[" | #"]" => "\\]" | c => String.str c) s
        in
          String.concatWith nl (List.map (fn e =>
            let val ind = CharVector.tabulate (Int.max (0, (#level e - minLvl) * 2), fn _ => #" ") in
              ind ^ "- [" ^ escTocText (#text e) ^ "](#" ^ #slug e ^ ")"
            end) entries)
        end
      val full = toString d
      val openMark = "<!-- TOC -->"
      val closeMark = "<!-- /TOC -->"
      val (beforeOpen, fromOpen) = Substring.position openMark (Substring.full full)
    in
      if Substring.size fromOpen = 0 then
        patchErr (MdPos.Patch, "PT06", "missing <!-- TOC --> marker in document")
      else
        let
          val afterOpen = Substring.triml (String.size openMark) fromOpen
          val (_, fromClose) = Substring.position closeMark afterOpen
        in
          if Substring.size fromClose = 0 then
            patchErr (MdPos.Patch, "PT06", "missing <!-- /TOC --> closing marker in document")
          else
            let
              val rebuilt =
                Substring.string beforeOpen ^ openMark ^ nl
                ^ (if tocBody = "" then "" else tocBody ^ nl)
                ^ Substring.string fromClose
            in
              parseWith (#cfg d) rebuilt
            end
        end
    end

  fun writeFile path d =
    atomicWriteBytes (path, toBytes d)

  fun updateFile cfg path f =
    let
      val orig = parseFile cfg path
      val origText = toString orig
      val updated = f orig
      val newText = toString updated
      val stats = diffStats updated
      val () = if newText <> origText then writeFile path updated else ()
    in
      stats
    end
end
