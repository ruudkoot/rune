(* Lossless span-preserving Concrete Syntax Tree (CST) and surgical patcher
   for CommonMark, GFM, and YAML/TOML frontmatter Markdown documents (M6 & M7). *)

structure MdCst =
struct
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenBlocks : int,
    insertedBlocks : int,
    deletedBlocks : int,
    frontmatterTouched : bool
  }

  datatype fm_kind = FmYaml | FmToml | FmJson

  datatype cst_fm =
      FmClean of {
        outerSpan : int * int,
        kind : fm_kind,
        openLine : string,
        closeLine : string,
        bodySpan : int * int
      }
    | FmDirtyYaml of {openLine : string, closeLine : string, ydoc : YamlDoc.doc}
    | FmDirtyToml of {openLine : string, closeLine : string, tdoc : TomlDoc.doc}
    | FmDirtyJson of {rendered : string}

  type cst_block = {
    cleanSpan : (int * int) option, (* SOME (lo, hi) covers leadingTrivia + block bytes verbatim! *)
    leadingTrivia : string,
    bodyText : string,
    trailingNl : string,
    astBlock : MdAst.block
  }

  type doc = {
    cfg : MdConfig.config,
    source : string,
    bomBytes : string,
    defaultLineEnding : string,
    frontmatter : cst_fm option,
    blocks : cst_block list,
    footerTrivia : string,
    footerSpan : (int * int) option,
    insertedCount : int,
    deletedCount : int,
    fmTouched : bool
  }

  fun patchErr (cat, code, msg) =
    raise MdPos.MdError {category = cat, code = code, message = msg, span = MdPos.emptySpan, context = NONE}

  fun slice (s : string, lo : int, hi : int) : string =
    if hi <= lo then "" else String.substring (s, lo, hi - lo)

  fun detectLineEnding (s : string) : string =
    let
      val n = String.size s
      fun go i =
        if i >= n then "\n"
        else if String.sub (s, i) = #"\n" then
          if i > 0 andalso String.sub (s, i - 1) = #"\r" then "\r\n" else "\n"
        else go (i + 1)
    in go 0 end

  fun findFirstEol (s : string, i : int) : (int * int) =
    let
      val n = String.size s
      fun go j =
        if j >= n then (n, n)
        else if String.sub (s, j) = #"\n" then (j, j + 1)
        else if String.sub (s, j) = #"\r" then
          if j + 1 < n andalso String.sub (s, j + 1) = #"\n" then (j, j + 2)
          else (j, j + 1)
        else go (j + 1)
    in go i end

  fun findLastLineStart (s : string, lo : int, hi : int) : int =
    let
      (* hi points right after closing line's newline (or EOF). Walk backward over final newline then line content. *)
      val p0 =
        if hi > lo andalso String.sub (s, hi - 1) = #"\n" then
          if hi - 1 > lo andalso String.sub (s, hi - 2) = #"\r" then hi - 2 else hi - 1
        else if hi > lo andalso String.sub (s, hi - 1) = #"\r" then hi - 1
        else hi
      fun back j =
        if j <= lo then lo
        else if String.sub (s, j - 1) = #"\n" orelse String.sub (s, j - 1) = #"\r" then j
        else back (j - 1)
    in
      back p0
    end

  fun parseWith (cfg : MdConfig.config) (s : string) : doc =
    let
      val ast = MdBlocks.parseDocument cfg s
      val n = String.size s
      val defNl = detectLineEnding s
      val (bomBytes, startOff) =
        if n >= 3 andalso Char.ord (String.sub (s, 0)) = 0xEF
           andalso Char.ord (String.sub (s, 1)) = 0xBB
           andalso Char.ord (String.sub (s, 2)) = 0xBF then
          (slice (s, 0, 3), 3)
        else ("", 0)

      val (fmCst, afterFm) =
        case #frontmatter ast of
          NONE => (NONE, startOff)
        | SOME {kind = astKind, raw = rawBody, span = sp} =>
            let
              val kind =
                case astKind of
                  MdAst.FmYaml =>
                    (if Ascii.trimWith MdUnicode.isAsciiWhite rawBody <> "" then
                       (ignore (Yaml.parse rawBody)
                        handle YamlPos.YamlError e =>
                          raise MdPos.MdError {category = MdPos.Frontmatter, code = "F001",
                                               message = "YAML frontmatter error: " ^ #message e,
                                               span = sp, context = NONE})
                     else ();
                     FmYaml)
                | MdAst.FmToml =>
                    (ignore (Toml.parse rawBody)
                     handle TomlPos.TomlError e =>
                       raise MdPos.MdError {category = MdPos.Frontmatter, code = "F002",
                                            message = "TOML frontmatter error: " ^ #message e,
                                            span = sp, context = NONE};
                     FmToml)
                | MdAst.FmJson => FmJson
              val lo = #byteOffset (#startPos sp)
              val hi = #byteOffset (#endPos sp)
              val (_, afterOpen) = findFirstEol (s, lo)
              val closeStart = findLastLineStart (s, afterOpen, hi)
              val openLine = slice (s, lo, afterOpen)
              val closeLine = slice (s, closeStart, hi)
              val bodySpan = case kind of FmJson => (lo, hi) | _ => (afterOpen, closeStart)
            in
              (SOME (FmClean {outerSpan = (lo, hi), kind = kind, openLine = openLine, closeLine = closeLine, bodySpan = bodySpan}), hi)
            end

      fun buildBlocks (prevEnd : int, [], acc) = (List.rev acc, prevEnd)
        | buildBlocks (prevEnd, blk :: rest, acc) =
            let
              val sp = MdAst.blockSpan blk
              val bLo = Int.max (prevEnd, Int.min (n, #byteOffset (#startPos sp)))
              val bHi = Int.max (bLo, Int.min (n, #byteOffset (#endPos sp)))
              val leadTriv = slice (s, prevEnd, bLo)
              val rawSlice = slice (s, bLo, bHi)
              val (bodyTxt, trailNl) =
                if bHi - bLo >= 2 andalso String.sub (s, bHi - 2) = #"\r" andalso String.sub (s, bHi - 1) = #"\n" then
                  (slice (s, bLo, bHi - 2), "\r\n")
                else if bHi - bLo >= 1 andalso String.sub (s, bHi - 1) = #"\n" then
                  (slice (s, bLo, bHi - 1), "\n")
                else (rawSlice, "")
              val cb : cst_block = {
                cleanSpan = SOME (prevEnd, bHi),
                leadingTrivia = leadTriv,
                bodyText = bodyTxt,
                trailingNl = trailNl,
                astBlock = blk
              }
            in
              buildBlocks (bHi, rest, cb :: acc)
            end

      val (cstBlocks, afterBlocks) = buildBlocks (afterFm, #blocks ast, [])
      val footer = slice (s, afterBlocks, n)
    in
      {
        cfg = cfg,
        source = s,
        bomBytes = bomBytes,
        defaultLineEnding = defNl,
        frontmatter = fmCst,
        blocks = cstBlocks,
        footerTrivia = footer,
        footerSpan = SOME (afterBlocks, n),
        insertedCount = 0,
        deletedCount = 0,
        fmTouched = false
      }
    end

  fun renderFrontmatter (src : string, fm : cst_fm) : string =
    case fm of
      FmClean {outerSpan = (lo, hi), ...} => slice (src, lo, hi)
    | FmDirtyYaml {openLine, closeLine, ydoc} =>
        let
          val body = YamlDoc.toString ydoc
          val nl = if String.size openLine >= 2 andalso String.sub (openLine, String.size openLine - 2) = #"\r" then "\r\n" else "\n"
          val bodyFixed =
            if String.size body = 0 orelse String.sub (body, String.size body - 1) = #"\n" then body
            else body ^ nl
        in openLine ^ bodyFixed ^ closeLine end
    | FmDirtyToml {openLine, closeLine, tdoc} =>
        let
          val body = TomlDoc.toString tdoc
          val nl = if String.size openLine >= 2 andalso String.sub (openLine, String.size openLine - 2) = #"\r" then "\r\n" else "\n"
          val bodyFixed =
            if String.size body = 0 orelse String.sub (body, String.size body - 1) = #"\n" then body
            else body ^ nl
        in openLine ^ bodyFixed ^ closeLine end
    | FmDirtyJson {rendered} => rendered

  fun renderBlock (src : string, cb : cst_block) : string =
    case #cleanSpan cb of
      SOME (lo, hi) => slice (src, lo, hi)
    | NONE => #leadingTrivia cb ^ #bodyText cb ^ #trailingNl cb

  fun toString (d : doc) : string =
    let
      val src = #source d
      val buf = CharBuf.new (Int.max (64, String.size src + 64))
      val () = CharBuf.pushString (buf, #bomBytes d)
      val () =
        case #frontmatter d of
          SOME fm => CharBuf.pushString (buf, renderFrontmatter (src, fm))
        | NONE => ()
      val () = List.app (fn cb => CharBuf.pushString (buf, renderBlock (src, cb))) (#blocks d)
      val () =
        case #footerSpan d of
          SOME (lo, hi) => CharBuf.pushString (buf, slice (src, lo, hi))
        | NONE => CharBuf.pushString (buf, #footerTrivia d)
    in
      CharBuf.contents buf
    end

  fun toBytes (d : doc) : Word8Vector.vector =
    Byte.stringToBytes (toString d)

  fun diffStats (d : doc) : diff_stats =
    let
      val total = String.size (toString d)
      val preserved = ref (String.size (#bomBytes d))
      val rewritten = ref 0
      val () =
        case #frontmatter d of
          NONE => ()
        | SOME (FmClean {outerSpan = (lo, hi), ...}) => preserved := !preserved + (hi - lo)
        | SOME (FmDirtyYaml {openLine, closeLine, ydoc}) =>
            let val yst = YamlDoc.diffStats (YamlDoc.parseStream (YamlDoc.toString ydoc)) in
              preserved := !preserved + String.size openLine + String.size closeLine;
              ignore yst
            end
        | SOME (FmDirtyToml {openLine, closeLine, tdoc}) =>
            let val tst = TomlDoc.diffStats tdoc in
              preserved := !preserved + String.size openLine + String.size closeLine + #preservedBytes tst
            end
        | SOME (FmDirtyJson _) => ()
      val () =
        List.app (fn cb =>
          case #cleanSpan cb of
            SOME (lo, hi) => preserved := !preserved + (hi - lo)
          | NONE => rewritten := !rewritten + 1) (#blocks d)
      val () =
        case #footerSpan d of
          SOME (lo, hi) => preserved := !preserved + (hi - lo)
        | NONE => ()
    in
      {
        totalBytes = total,
        preservedBytes = !preserved,
        rewrittenBlocks = !rewritten,
        insertedBlocks = #insertedCount d,
        deletedBlocks = #deletedCount d,
        frontmatterTouched = #fmTouched d
      }
    end

  fun emitCfg (d : doc) : MdConfig.emit_config =
    {
      width = 80,
      headingStyle = MdConfig.Atx,
      bullet = MdConfig.Dash,
      fence = MdConfig.Backtick,
      emphasis = MdConfig.EmAsterisk,
      alignTables = true,
      lineEnding = #defaultLineEnding d
    }

  fun makeDirtyBlock (d : doc, leadTriv : string, trailNl : string, blk : MdAst.block) : cst_block =
    {
      cleanSpan = NONE,
      leadingTrivia = leadTriv,
      bodyText = MdEmit.encodeBlock (emitCfg d) blk,
      trailingNl = trailNl,
      astBlock = blk
    }

  fun ensureTrailingNl (nl : string, cb : cst_block) : cst_block =
    if #trailingNl cb <> "" then cb
    else
      {
        cleanSpan = NONE,
        leadingTrivia = #leadingTrivia cb,
        bodyText = #bodyText cb,
        trailingNl = nl,
        astBlock = #astBlock cb
      }

  fun withBlocks (d : doc, bs : cst_block list, ins : int, del : int) : doc =
    {
      cfg = #cfg d,
      source = #source d,
      bomBytes = #bomBytes d,
      defaultLineEnding = #defaultLineEnding d,
      frontmatter = #frontmatter d,
      blocks = bs,
      footerTrivia = #footerTrivia d,
      footerSpan = #footerSpan d,
      insertedCount = #insertedCount d + ins,
      deletedCount = #deletedCount d + del,
      fmTouched = #fmTouched d
    }
end
