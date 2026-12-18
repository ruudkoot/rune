(* ANSI Common Lisp standard library manifest loader and opt-in extension
   registry (`cl_library_sig.sml`).

   Implements: CL_LIBRARY *)
structure ClLibrary :> CL_LIBRARY =
struct
  exception LibraryError of string

  datatype dialect =
      Ansi

  datatype ext =
      ExtMop
    | ExtGrayStreams
    | ExtPln
    | ExtExtensibleSequences
    | ExtOs

  type ext_flags = {
    mop : bool,
    grayStreams : bool,
    pln : bool,
    extensibleSequences : bool,
    os : bool
  }

  type config = {
    dialect : dialect,
    exts : ext_flags
  }

  type unit_desc = {
    id : string,
    relPath : string,
    absPath : string,
    ext : ext option
  }

  val defaultExts : ext_flags = {
    mop = false,
    grayStreams = false,
    pln = false,
    extensibleSequences = false,
    os = false
  }

  val modernExts : ext_flags = {
    mop = true,
    grayStreams = true,
    pln = true,
    extensibleSequences = true,
    os = true
  }

  val defaultConfig : config = {
    dialect = Ansi,
    exts = defaultExts
  }

  val allExts : ext list = [
    ExtGrayStreams,
    ExtPln,
    ExtExtensibleSequences,
    ExtOs,
    ExtMop
  ]

  fun parseDialect (s : string) : dialect option =
    case String.map Char.toLower s of
      "ansi" => SOME Ansi
    | _ => NONE

  fun dialectName (Ansi : dialect) : string = "ansi"

  fun parseExt (s : string) : ext option =
    case String.map Char.toLower s of
      "mop" => SOME ExtMop
    | "gray-streams" => SOME ExtGrayStreams
    | "pln" => SOME ExtPln
    | "extensible-sequences" => SOME ExtExtensibleSequences
    | "os" => SOME ExtOs
    | _ => NONE

  fun extName (e : ext) : string =
    case e of
      ExtMop => "mop"
    | ExtGrayStreams => "gray-streams"
    | ExtPln => "pln"
    | ExtExtensibleSequences => "extensible-sequences"
    | ExtOs => "os"

  fun extRelPath (e : ext) : string =
    case e of
      ExtMop => "ext/mop.lisp"
    | ExtGrayStreams => "ext/gray-streams.lisp"
    | ExtPln => "ext/pln.lisp"
    | ExtExtensibleSequences => "ext/extensible-sequences.lisp"
    | ExtOs => "ext/os.lisp"

  fun extFeatureName (e : ext) : string =
    case e of
      ExtMop => "RLISP-MOP"
    | ExtGrayStreams => "GRAY-STREAMS"
    | ExtPln => "PACKAGE-LOCAL-NICKNAMES"
    | ExtExtensibleSequences => "EXTENSIBLE-SEQUENCES"
    | ExtOs => "RLISP-OS"

  fun extFeatureNames (e : ext) : string list =
    case e of
      ExtMop => ["RLISP-MOP", "CLOSER-MOP"]
    | _ => [extFeatureName e]

  fun hasExt (flags : ext_flags, e : ext) : bool =
    case e of
      ExtMop => #mop flags
    | ExtGrayStreams => #grayStreams flags
    | ExtPln => #pln flags
    | ExtExtensibleSequences => #extensibleSequences flags
    | ExtOs => #os flags

  fun enableExt (flags : ext_flags, e : ext) : ext_flags =
    case e of
      ExtMop => {
        mop = true,
        grayStreams = #grayStreams flags,
        pln = #pln flags,
        extensibleSequences = #extensibleSequences flags,
        os = #os flags
      }
    | ExtGrayStreams => {
        mop = #mop flags,
        grayStreams = true,
        pln = #pln flags,
        extensibleSequences = #extensibleSequences flags,
        os = #os flags
      }
    | ExtPln => {
        mop = #mop flags,
        grayStreams = #grayStreams flags,
        pln = true,
        extensibleSequences = #extensibleSequences flags,
        os = #os flags
      }
    | ExtExtensibleSequences => {
        mop = #mop flags,
        grayStreams = #grayStreams flags,
        pln = #pln flags,
        extensibleSequences = true,
        os = #os flags
      }
    | ExtOs => {
        mop = #mop flags,
        grayStreams = #grayStreams flags,
        pln = #pln flags,
        extensibleSequences = #extensibleSequences flags,
        os = true
      }

  fun canonicalExtString (flags : ext_flags) : string =
    let
      val active =
        List.mapPartial (fn e => if hasExt (flags, e) then SOME (extName e) else NONE) allExts
      fun sort [] = []
        | sort (x :: xs) =
            let
              val (lo, hi) = List.partition (fn y => String.< (y, x)) xs
            in
              sort lo @ [x] @ sort hi
            end
    in
      case sort active of
        [] => "none"
      | xs => String.concatWith "," xs
    end

  fun detectWindowsHost () : bool =
    OS.Path.toString {isAbs = true, vol = "", arcs = ["a"]} = "\\a"

  fun featuresFor (cfg : config) : string list =
    let
      val base = [
        "ANSI-CL",
        "COMMON-LISP",
        "IEEE-FLOATING-POINT",
        "RLISP",
        if detectWindowsHost () then "WIN32" else "UNIX",
        "LITTLE-ENDIAN"
      ]
      val extFeats =
        List.concat
          (List.map
            (fn e => if hasExt (#exts cfg, e) then extFeatureNames e else [])
            allExts)
    in
      base @ extFeats
    end

  fun applyDialectToPkgRegistry (reg : ClPackage.registry, cfg : config) : unit =
    ClPackage.setPlnEnabled (reg, #pln (#exts cfg))

  fun fileReadable (path : string) : bool =
    (not (OS.FileSys.isDir path) andalso OS.FileSys.access (path, [OS.FileSys.A_READ]))
    handle OS.SysErr _ => false

  fun readFileText (path : string) : string =
    let
      val ins = TextIO.openIn path
        handle IO.Io _ => raise LibraryError ("cannot open library file: " ^ path)
    in
      (TextIO.inputAll ins before TextIO.closeIn ins)
      handle e => (TextIO.closeIn ins handle _ => (); raise e)
    end

  fun pathJoin (a : string, b : string) : string =
    if a = "" then b else OS.Path.concat (a, b)

  fun parseManifestLines (text : string) : string list =
    let
      val lines = String.tokens (fn c => c = #"\n" orelse c = #"\r") text
      fun keep line =
        let val t = Ascii.trimWith Char.isSpace line in
          if t = "" orelse String.isPrefix "#" t then NONE
          else SOME t
        end
    in
      List.mapPartial keep lines
    end

  fun unitIdOfRelPath (rel : string) : string =
    let
      val base = OS.Path.file rel
    in
      case OS.Path.splitBaseExt base of
        {base = stem, ext = SOME "lisp"} => stem
      | {base = stem, ext = SOME "lsp"} => stem
      | {base = stem, ext = SOME "cl"} => stem
      | _ => base
    end

  fun loadUnits ({shareDir, config} : {shareDir : string, config : config}) : unit_desc list =
    let
      val manifestRel =
        case #dialect config of
          Ansi => "ansi/manifest"
      val manifestPath = pathJoin (shareDir, manifestRel)
      val ansiRels =
        if fileReadable manifestPath then parseManifestLines (readFileText manifestPath)
        else raise LibraryError ("missing standard library manifest: " ^ manifestPath)
      val ansiUnits =
        List.map (fn rel =>
          let val absP = pathJoin (shareDir, rel) in
            if fileReadable absP then
              {id = "ansi/" ^ unitIdOfRelPath rel, relPath = rel, absPath = absP, ext = NONE}
            else
              raise LibraryError ("missing standard library module: " ^ absP)
          end) ansiRels
      val extUnits =
        List.mapPartial (fn e =>
          if hasExt (#exts config, e) then
            let
              val rel = extRelPath e
              val absP = pathJoin (shareDir, rel)
            in
              if fileReadable absP then
                SOME {id = "ext/" ^ extName e, relPath = rel, absPath = absP, ext = SOME e}
              else
                raise LibraryError ("missing extension module: " ^ absP)
            end
          else NONE) allExts
    in
      ansiUnits @ extUnits
    end

  fun findModule ({shareDir, config, name} : {shareDir : string, config : config, name : string})
      : unit_desc option =
    let
      val units = loadUnits {shareDir = shareDir, config = config}
      val norm = String.map Char.toLower name
    in
      List.find (fn u =>
        String.map Char.toLower (#id u) = norm
        orelse String.map Char.toLower (unitIdOfRelPath (#relPath u)) = norm
        orelse #relPath u = name) units
    end
end
