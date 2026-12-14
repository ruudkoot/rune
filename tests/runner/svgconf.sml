(* Pure-SML SVG 1.1 / SVG 2 Conformance Test Suite runner targeting W3C
   W3C_SVG_11_TestSuite (svg/ layout), Linebender resvg-test-suite (tests/
   layout), or any directory containing .svg / .svgz files
   (docs/plans/lib/svg.md, M10). *)
structure SvgConfRunner : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun toLowerAscii (s : string) : string =
    String.map Char.toLower s

  fun isSvgFileName (name : string) : bool =
    let val low = toLowerAscii name
    in String.isSuffix ".svg" low orelse String.isSuffix ".svgz" low end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun mergeSort (xs : string list) : string list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if String.<= (x, y) then x :: merge (xs', y :: ys')
            else y :: merge (x :: xs', ys')
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let val (l, r) = split (ys, [], [])
            in merge (sort l, sort r) end
    in
      sort xs
    end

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
      mergeSort entries
    end

  fun joinPath (dir : string, name : string) : string =
    if size dir > 0 andalso String.sub (dir, size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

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
    let
      val accRev = ref ([] : string list)
      fun walk (dir : string) : unit =
        let val entries = listDirSorted dir
        in
          List.app
            (fn name =>
              let val full = joinPath (dir, name)
              in
                if isDir full then walk full
                else if isSvgFileName name then accRev := full :: !accRev
                else ()
              end)
            entries
        end
      val () = walk root
    in
      mergeSort (!accRev)
    end

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in
      ()
    end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in
      s
    end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in
      tryNext ()
    end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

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
      val defaultDir =
        case OS.Process.getEnv "RUNE_SVGCONF_DIR" of
          SOME d => d
        | NONE => "/tmp/svgconf"
      val dirRef = ref defaultDir
      val pixelCheckRef = ref false
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      fun parse [] = ()
        | parse ("--pixel-check" :: rest) = (pixelCheckRef := true; parse rest)
        | parse ("--dir" :: d :: rest) = (dirRef := d; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (d :: rest) = (dirRef := d; parse rest)
      val () = parse args
      val dir = !dirRef
    in
      if not (isDir dir) then
        (print ("FAIL svgconf: missing directory " ^ dir ^ "\n");
         OS.Process.exit OS.Process.failure)
      else
        let
          val scanRoot = resolveScanRoot dir
          val files0 = collectSvgFiles scanRoot
          val files =
            case !filterRef of
              NONE => files0
            | SOME f => List.filter (fn p => String.isSubstring f p) files0
        in
          if List.null files then
            (print ("FAIL svgconf: no .svg or .svgz files found in " ^ dir ^ "\n");
             OS.Process.exit OS.Process.failure)
          else
            let
              val passN = ref 0
              val failN = ref 0
              val skipN = ref 0
              val failuresRev = ref ([] : string list)
              val okForPixelsRev = ref ([] : (int * string * string) list)

              fun runCoreLoop ([], _) = ()
                | runCoreLoop (p :: rest, idx) =
                    (case checkOneCore p of
                       CoreOk s1 =>
                         if !pixelCheckRef then
                           okForPixelsRev := (idx, p, s1) :: !okForPixelsRev
                         else
                           passN := !passN + 1
                     | CoreFail msg =>
                         (failN := !failN + 1; failuresRev := msg :: !failuresRev);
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
                            SOME ("PASS", _) => passN := !passN + 1
                          | SOME ("SKIP", _) => skipN := !skipN + 1
                          | SOME ("FAIL", detail) =>
                              (failN := !failN + 1;
                               failuresRev := (path ^ ": pixel-check mismatch (" ^ detail ^ ")") :: !failuresRev)
                          | _ =>
                              (failN := !failN + 1;
                               failuresRev := (path ^ ": missing pixel-check result") :: !failuresRev))
                        okForPixels
                    end
                  else
                    (print "INFO svgconf: --pixel-check skipped (python3/librsvg-2.so.2/libcairo.so.2 unavailable)\n";
                     passN := !passN + List.length okForPixels)
                else ()

              val failures = List.rev (!failuresRev)
              val shown =
                if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
                else failures
              val () = List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown
              val () =
                if List.length failures > !maxPrintRef then
                  print ("  ... (" ^ Int.toString (List.length failures - !maxPrintRef) ^ " more failures omitted)\n")
                else ()
              val total = List.length files
              val status = if !failN = 0 then "PASS" else "FAIL"
            in
              print (status ^ " svgconf: " ^ Int.toString (!passN) ^ " pass, " ^
                     Int.toString (!failN) ^ " fail, " ^
                     Int.toString (!skipN) ^ " skipped (" ^
                     Int.toString total ^ " total)\n");
              if !failN = 0 then () else OS.Process.exit OS.Process.failure
            end
        end
    end
end
