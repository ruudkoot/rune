(* Pure-SML SVG 1.1 / SVG 2 Conformance Test Suite runner targeting W3C
   W3C_SVG_11_TestSuite (svg/ layout), Linebender resvg-test-suite (tests/
   layout), or any directory containing .svg / .svgz files
   (docs/plans/lib/svg.md, M10). *)
structure SvgConfRunner : sig val run : string list -> unit end =
struct
  val shQuote = Sh.quote
  val trim = Sh.trim
  val isDir = Sh.isDir
  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText
  val withTempDir = ConfHarness.withTempDir

  fun toLowerAscii (s : string) : string = Ascii.toLower s

  fun isSvgFileName (name : string) : bool =
    let val low = toLowerAscii name
    in String.isSuffix ".svg" low orelse String.isSuffix ".svgz" low end

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    OS.Path.concat (dir, name)

  fun listDirSorted (dir : string) : string list =
    let
      val ds = OS.FileSys.openDir dir
      fun loop acc =
        case OS.FileSys.readDir ds of
          NONE => acc
        | SOME name =>
            if name = "." orelse name = ".." orelse String.isPrefix "." name then loop acc
            else loop (name :: acc)
      val entries = loop [] handle ex => (OS.FileSys.closeDir ds; raise ex)
      val () = OS.FileSys.closeDir ds
    in
      ListSort.sort String.compare entries
    end

  fun resolveScanRoot (dir : string) : string =
    let
      val entries = listDirSorted dir handle OS.SysErr _ => []
      val hasDirectSvg =
        List.exists (fn e => isSvgFileName e andalso not (isDir (joinPath (dir, e)))) entries
    in
      if hasDirectSvg then dir
      else if isDir (joinPath (dir, "svg")) then joinPath (dir, "svg")
      else if isDir (joinPath (dir, "tests")) then joinPath (dir, "tests")
      else dir
    end

  fun collectSvgFiles (root : string) : string list =
    ListSort.sort String.compare (ConfHarness.walkFiles {root = root, exts = [".svg", ".svgz"]})

  fun isGzipBytes (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 2
    andalso Word8Vector.sub (v, 0) = 0wx1F
    andalso Word8Vector.sub (v, 1) = 0wx8B

  fun snippet (s : string) : string =
    String.toString (if size s > 140 then String.substring (s, 0, 140) else s)

  datatype core_result =
      CoreOk of string
    | CoreFail of string

  fun checkOneCore (path : string) : core_result =
    (let
       val doc = Svg.parseFile Svg.defaultParseConfig path
       val s1 = Svg.toString doc
       val doc2 = Svg.parse s1
       val s2 = Svg.toString doc2
     in
       if s2 <> s1 then
         CoreFail (path ^ ": AST round-trip unstable\n  first:  " ^ snippet s1 ^ "\n  second: " ^ snippet s2)
       else
         let
           val gz1 = Svg.toSvgz Svg.defaultWriteConfig doc
           val gz2 = Svg.toSvgz Svg.defaultWriteConfig doc
         in
           if not (isGzipBytes gz1) then
             CoreFail (path ^ ": toSvgz missing RFC 1952 GZIP magic header")
           else if gz1 <> gz2 then
             CoreFail (path ^ ": toSvgz output is non-deterministic")
           else
             let
               val docGz = Svg.parseBytes Svg.defaultParseConfig gz1
               val sGz = Svg.toString docGz
             in
               if sGz <> s1 then
                 CoreFail (path ^ ": .svgz round-trip mismatch\n  plain: " ^ snippet s1 ^ "\n  svgz:  " ^ snippet sGz)
               else
                 let
                   val boundsOk =
                     (case SvgEdit.bounds doc of
                        Geom2d.EmptyBox => true
                      | Geom2d.Box b =>
                          Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
                          andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
                          andalso #minX b <= #maxX b andalso #minY b <= #maxY b)
                     handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true
                 in
                   if boundsOk then CoreOk s1
                   else CoreFail (path ^ ": SvgEdit.bounds produced non-finite or inverted box")
                 end
             end
         end
     end)
    handle Svg.SvgError {code, message} =>
             CoreFail (path ^ ": SvgError [" ^ code ^ "] " ^ message)
         | ex =>
             CoreFail (path ^ ": unexpected exception " ^ General.exnMessage ex)

  fun hasPixelCheckOracle () : bool =
    if not (isExec "/usr/bin/python3") then false
    else
      let
        val cmd =
          "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"librsvg-2.so.2\"); ctypes.CDLL(\"libcairo.so.2\")' >/dev/null 2>&1"
      in
        OS.Process.isSuccess (OS.Process.system cmd)
      end

  val pixelCheckPy : string = String.concatWith "\n" [
    "import ctypes, gzip, sys",
    "",
    "class RsvgRectangle(ctypes.Structure):",
    "  _fields_ = [('x', ctypes.c_double), ('y', ctypes.c_double),",
    "              ('width', ctypes.c_double), ('height', ctypes.c_double)]",
    "",
    "rsvg = ctypes.CDLL('librsvg-2.so.2')",
    "cairo = ctypes.CDLL('libcairo.so.2')",
    "gobj = ctypes.CDLL('libgobject-2.0.so.0')",
    "",
    "rsvg.rsvg_handle_new_from_data.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_void_p)]",
    "rsvg.rsvg_handle_new_from_data.restype = ctypes.c_void_p",
    "rsvg.rsvg_handle_set_dpi.argtypes = [ctypes.c_void_p, ctypes.c_double]",
    "rsvg.rsvg_handle_set_dpi.restype = None",
    "rsvg.rsvg_handle_render_document.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(RsvgRectangle), ctypes.POINTER(ctypes.c_void_p)]",
    "rsvg.rsvg_handle_render_document.restype = ctypes.c_int",
    "cairo.cairo_image_surface_create.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_int]",
    "cairo.cairo_image_surface_create.restype = ctypes.c_void_p",
    "cairo.cairo_create.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_create.restype = ctypes.c_void_p",
    "cairo.cairo_surface_flush.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_image_surface_get_data.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_image_surface_get_data.restype = ctypes.c_void_p",
    "cairo.cairo_image_surface_get_stride.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_image_surface_get_stride.restype = ctypes.c_int",
    "cairo.cairo_destroy.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_surface_destroy.argtypes = [ctypes.c_void_p]",
    "gobj.g_object_unref.argtypes = [ctypes.c_void_p]",
    "",
    "def render_file(path):",
    "  with open(path, 'rb') as f:",
    "    data = f.read()",
    "  if len(data) >= 2 and data[0] == 0x1F and data[1] == 0x8B:",
    "    data = gzip.decompress(data)",
    "  err = ctypes.c_void_p()",
    "  h = rsvg.rsvg_handle_new_from_data(data, len(data), ctypes.byref(err))",
    "  if not h:",
    "    return None",
    "  rsvg.rsvg_handle_set_dpi(h, 96.0)",
    "  surf = cairo.cairo_image_surface_create(0, 200, 200)",
    "  cr = cairo.cairo_create(surf)",
    "  vp = RsvgRectangle(0.0, 0.0, 200.0, 200.0)",
    "  ok = rsvg.rsvg_handle_render_document(h, cr, ctypes.byref(vp), ctypes.byref(err))",
    "  cairo.cairo_surface_flush(surf)",
    "  ptr = cairo.cairo_image_surface_get_data(surf)",
    "  stride = cairo.cairo_image_surface_get_stride(surf)",
    "  buf = ctypes.string_at(ptr, stride * 200) if ok else None",
    "  cairo.cairo_destroy(cr)",
    "  cairo.cairo_surface_destroy(surf)",
    "  gobj.g_object_unref(h)",
    "  return buf",
    "",
    "manifest_path = sys.argv[1]",
    "out_path = sys.argv[2]",
    "out_lines = []",
    "with open(manifest_path, 'r', encoding='utf-8') as mf:",
    "  for raw in mf:",
    "    line = raw.rstrip('\\r\\n')",
    "    if not line:",
    "      continue",
    "    parts = line.split('\\t')",
    "    idx, orig_p, rt_p = parts[0], parts[1], parts[2]",
    "    b1 = render_file(orig_p)",
    "    if b1 is None:",
    "      out_lines.append(idx + '\\tSKIP\\torig-unrenderable')",
    "      continue",
    "    b2 = render_file(rt_p)",
    "    if b2 is None:",
    "      out_lines.append(idx + '\\tFAIL\\trt-unrenderable')",
    "      continue",
    "    if b1 == b2:",
    "      max_delta = 0",
    "    else:",
    "      max_delta = max(abs(x - y) for x, y in zip(b1, b2))",
    "    if max_delta <= 1:",
    "      out_lines.append(idx + '\\tPASS\\t' + str(max_delta))",
    "    else:",
    "      out_lines.append(idx + '\\tFAIL\\tmaxDelta=' + str(max_delta))",
    "with open(out_path, 'w', encoding='utf-8') as of:",
    "  of.write('\\n'.join(out_lines) + ('\\n' if out_lines else ''))",
    ""
  ]

  fun runPixelChecks (items : (int * string * string) list) : (int * string * string) list =
    withTempDir "rune-svgconf-px" (fn dir =>
      let
        val scriptPath = joinPath (dir, "check_pixels.py")
        val manifestPath = joinPath (dir, "manifest.tsv")
        val outPath = joinPath (dir, "results.tsv")
        val () = writeTextFile (scriptPath, pixelCheckPy)
        val manifestLines =
          List.map
            (fn (idx, origPath, rtSvg) =>
              let val rtPath = joinPath (dir, "rt_" ^ Int.toString idx ^ ".svg")
              in
                writeTextFile (rtPath, rtSvg);
                Int.toString idx ^ "\t" ^ origPath ^ "\t" ^ rtPath
              end)
            items
        val () = writeTextFile (manifestPath, String.concatWith "\n" manifestLines ^ "\n")
        val cmd =
          "/usr/bin/python3 " ^ shQuote scriptPath ^ " " ^ shQuote manifestPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1"
        val st = OS.Process.system cmd
      in
        if not (OS.Process.isSuccess st) then
          List.map (fn (idx, _, _) => (idx, "FAIL", "librsvg pixel-check helper exited non-zero")) items
        else
          let
            val raw = readTextFile outPath
            val lines =
              List.filter (fn l => size (trim l) > 0) (String.fields (fn c => c = #"\n") raw)
            fun parseLine l =
              case String.fields (fn c => c = #"\t") l of
                idxStr :: verdict :: detail :: _ =>
                  (case Int.fromString idxStr of
                     SOME idx => SOME (idx, verdict, detail)
                   | NONE => NONE)
              | _ => NONE
          in
            List.mapPartial parseLine lines
          end
      end)

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val defaultDir =
        case OS.Process.getEnv "RUNE_SVGCONF_DIR" of
          SOME d => d
        | NONE => "/tmp/svgconf"
      val dirRef = ref defaultDir
      val pixelCheckRef = ref false
      val maxPrintRef = ref (if List.exists (fn a => a = "--max-print" orelse a = "--max-errors" orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args then #maxPrint opts else 40)
      fun parse [] = ()
        | parse ("--pixel-check" :: rest) = (pixelCheckRef := true; parse rest)
        | parse ("--dir" :: d :: rest) = (dirRef := d; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (d :: rest) = (dirRef := d; parse rest)
      val () = parse (#rest opts)
      val dir = !dirRef
    in
      if not (isDir dir) then
        (print ("FAIL svgconf: missing directory " ^ dir ^ "\n");
         OS.Process.exit OS.Process.failure)
      else
        let
          val scanRoot = resolveScanRoot dir
          val files0 = collectSvgFiles scanRoot
          val files = List.filter (fn p => ConfHarness.matchesFilter (opts, p)) files0
        in
          if List.null files then
            (print ("FAIL svgconf: no .svg or .svgz files found in " ^ dir ^ "\n");
             OS.Process.exit OS.Process.failure)
          else
            let
              val tally = ConfHarness.newTally {suite = "svgconf", maxPrint = !maxPrintRef}
              val okForPixelsRev = ref ([] : (int * string * string) list)

              fun runCoreLoop ([], _) = ()
                | runCoreLoop (p :: rest, idx) =
                    (case checkOneCore p of
                       CoreOk s1 =>
                         if !pixelCheckRef then
                           okForPixelsRev := (idx, p, s1) :: !okForPixelsRev
                         else
                           ConfHarness.recordPass (tally, p)
                     | CoreFail msg =>
                         ConfHarness.recordFail (tally, msg, "");
                     runCoreLoop (rest, idx + 1))

              val () = runCoreLoop (files, 0)
              val okForPixels = List.rev (!okForPixelsRev)

              val () =
                if !pixelCheckRef andalso not (List.null okForPixels) then
                  if hasPixelCheckOracle () then
                    let
                      val pxResults = runPixelChecks okForPixels
                      val byIdx = Array.array (List.length files, NONE : (string * string) option)
                      val () =
                        List.app
                          (fn (i, v, d) =>
                            if i >= 0 andalso i < Array.length byIdx then
                              Array.update (byIdx, i, SOME (v, d))
                            else ())
                          pxResults
                    in
                      List.app
                        (fn (idx, path, _) =>
                          case Array.sub (byIdx, idx) of
                            SOME ("PASS", _) => ConfHarness.recordPass (tally, path)
                          | SOME ("SKIP", reason) => ConfHarness.recordSkip (tally, path, reason)
                          | SOME ("FAIL", detail) =>
                              ConfHarness.recordFail (tally, path, "pixel-check mismatch (" ^ detail ^ ")")
                          | _ =>
                              ConfHarness.recordFail (tally, path, "missing pixel-check result"))
                        okForPixels
                    end
                  else
                    (print "INFO svgconf: --pixel-check skipped (python3/librsvg-2.so.2/libcairo.so.2 unavailable)\n";
                     List.app (fn (_, p, _) => ConfHarness.recordPass (tally, p)) okForPixels)
                else ()

              val st = ConfHarness.finish tally
            in
              if OS.Process.isSuccess st then () else OS.Process.exit OS.Process.failure
            end
        end
    end
end
