(* Gaussian Cube volumetric I/O, 256-case Marching Cubes isosurface
   extraction, Molden GTO/MO/frequency evaluation, streaming ORCA/Gaussian/Psi4
   log parsers, and Huckel molecular orbital solver.

   Implements: CHEM_QUANTUM *)
structure ChemQuantum :> CHEM_QUANTUM =
struct
  structure G3 = Geom3d

  (* ---- Unit Conversion and Physical Constants ---- *)

  val bohrToAng : real = 0.529177210903
  val angToBohr : real = 1.0 / 0.529177210903
  val auToDebye : real = 2.541746473
  val piVal : real = 3.14159265358979323846

  (* ---- Basic String, Number, and Limit Helpers ---- *)

  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trim (s : string) : string =
    Substring.string
      (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))

  fun toLower (s : string) : string =
    String.map Char.toLower s

  fun containsSubstr (hay : string, needle : string) : bool =
    let
      val nh = String.size hay
      val nn = String.size needle
      fun matchAt i j =
        if j >= nn then true
        else if String.sub (hay, i + j) = String.sub (needle, j) then matchAt i (j + 1)
        else false
      fun scan i =
        if i + nn > nh then false
        else if matchAt i 0 then true
        else scan (i + 1)
    in
      if nn = 0 then true else scan 0
    end

  fun findSubstr (hay : string, needle : string) : int option =
    let
      val nh = String.size hay
      val nn = String.size needle
      fun matchAt i j =
        if j >= nn then true
        else if String.sub (hay, i + j) = String.sub (needle, j) then matchAt i (j + 1)
        else false
      fun scan i =
        if i + nn > nh then NONE
        else if matchAt i 0 then SOME i
        else scan (i + 1)
    in
      if nn = 0 then SOME 0 else scan 0
    end

  fun splitFields (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i = if i < n andalso isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun takeTok i = if i < n andalso not (isSpace (String.sub (s, i))) then takeTok (i + 1) else i
      fun go (i, acc) =
        let val i0 = skipWs i
        in
          if i0 >= n then List.rev acc
          else
            let val i1 = takeTok i0
            in go (i1, String.substring (s, i0, i1 - i0) :: acc)
            end
        end
    in
      go (0, [])
    end

  fun splitLines (s : string) : string list =
    let
      val n = String.size s
      fun stripCr str =
        let val m = String.size str
        in if m > 0 andalso String.sub (str, m - 1) = #"\r" then String.substring (str, 0, m - 1) else str
        end
      fun go (i, start, acc) =
        if i >= n then
          if start >= n then List.rev acc
          else List.rev (stripCr (String.substring (s, start, n - start)) :: acc)
        else if String.sub (s, i) = #"\n" then
          go (i + 1, i + 1, stripCr (String.substring (s, start, i - start)) :: acc)
        else
          go (i + 1, start, acc)
    in
      go (0, 0, [])
    end

  fun checkInputBytes (lim : ChemLimits.limits, nBytes : IntInf.int, code : string) : unit =
    if IntInf.> (nBytes, #maxInputBytes lim) then
      ChemError.fail (ChemError.LimitExceeded, code,
        "input size " ^ IntInf.toString nBytes ^ " exceeds maxInputBytes "
        ^ IntInf.toString (#maxInputBytes lim))
    else ()

  fun parseIntInfStrict (s : string, ctx : string) : IntInf.int =
    let
      val t = trim s
      val n = String.size t
      fun checkDigits i =
        if i >= n then true
        else
          let val c = String.sub (t, i)
          in c >= #"0" andalso c <= #"9" andalso checkDigits (i + 1)
          end
      val start =
        if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"~" orelse String.sub (t, 0) = #"+") then 1
        else 0
    in
      if n > start andalso checkDigits start then
        case IntInf.fromString t of
          SOME v => v
        | NONE => ChemError.fail (ChemError.Format, "QC-INT", "invalid integer '" ^ s ^ "' in " ^ ctx)
      else ChemError.fail (ChemError.Format, "QC-INT", "invalid integer '" ^ s ^ "' in " ^ ctx)
    end

  fun parseIntStrict (s : string, ctx : string) : int =
    let
      val v = parseIntInfStrict (s, ctx)
      val minI = IntInf.fromInt (Option.getOpt (Int.minInt, ~1073741824))
      val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
    in
      if IntInf.< (v, minI) orelse IntInf.> (v, maxI) then
        ChemError.fail (ChemError.LimitExceeded, "QC-INT-RANGE", "integer out of range in " ^ ctx)
      else IntInf.toInt v
    end

  fun normalizeFloatStr (s : string) : string =
    let
      val t = trim s
      val n = String.size t
      val t1 =
        if n > 0 andalso String.sub (t, 0) = #"+" then String.substring (t, 1, n - 1)
        else t
    in
      String.map (fn c =>
        if c = #"D" orelse c = #"d" then #"E"
        else if c = #"-" then #"~"
        else c) t1
    end

  fun parseRealStrict (s : string, ctx : string) : real =
    let val t = normalizeFloatStr s
    in
      if String.size t = 0 then
        ChemError.fail (ChemError.Format, "QC-REAL", "empty real in " ^ ctx)
      else
        case Real.fromString t of
          SOME r =>
            if Real.isFinite r then r
            else ChemError.fail (ChemError.Format, "QC-REAL", "non-finite real '" ^ s ^ "' in " ^ ctx)
        | NONE => ChemError.fail (ChemError.Format, "QC-REAL", "invalid real '" ^ s ^ "' in " ^ ctx)
    end

  fun parseRealOpt (s : string) : real option =
    let val t = normalizeFloatStr s
    in
      if String.size t = 0 then NONE
      else
        case Real.fromString t of
          SOME r => if Real.isFinite r then SOME r else NONE
        | NONE => NONE
    end

  fun smlRealToAscii (s : string) : string =
    String.map (fn c => if c = #"~" then #"-" else c) s

  fun fmtSci (x : real) : string =
    let
      val y = if not (Real.isFinite x) then 0.0
              else if Real.abs x < 1.0e~30 then 0.0
              else x
    in
      smlRealToAscii (Real.fmt (StringCvt.SCI (SOME 6)) y)
    end

  fun fmtFix (dec : int) (x : real) : string =
    let
      val y = if not (Real.isFinite x) then 0.0
              else if Real.abs x < 0.5e~12 then 0.0
              else x
    in
      smlRealToAscii (Real.fmt (StringCvt.FIX (SOME dec)) y)
    end

  fun padLeft (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else String.implode (List.tabulate (w - n, fn _ => #" ")) ^ s
    end

  (* ---- Streaming ByteSource Line Reader ---- *)

  fun stringByteSource (s : string) : ByteSource.source =
    let
      val total = String.size s
    in
      ByteSource.fromReader {
        size = IntInf.fromInt total,
        readAt = fn (off, len) =>
          let
            val i = IntInf.toInt off
            val k = Int.max (0, Int.min (len, total - i))
          in
            Byte.stringToBytes (String.substring (s, i, k))
          end,
        close = fn () => ()
      }
    end

  fun eachLineFromByteSource (lim : ChemLimits.limits) (src : ByteSource.source)
      (onLine : string -> unit) : unit =
    let
      val totalBytes = ByteSource.size src
      val () = checkInputBytes (lim, totalBytes, "QC-BYTES")
      val chunkLen = 65536
      val carry = ref ""
      fun stripCr str =
        let val m = String.size str
        in if m > 0 andalso String.sub (str, m - 1) = #"\r" then String.substring (str, 0, m - 1) else str
        end
      fun processChunk (off : IntInf.int) =
        if IntInf.>= (off, totalBytes) then
          let val rem = !carry
          in if String.size rem > 0 then onLine (stripCr rem) else ()
          end
        else
          let
            val remBytes = IntInf.- (totalBytes, off)
            val want = if IntInf.< (remBytes, IntInf.fromInt chunkLen) then IntInf.toInt remBytes else chunkLen
            val bv = ByteSource.readAt (src, off, want)
            val got = Word8Vector.length bv
          in
            if got = 0 then
              let val rem = !carry
              in if String.size rem > 0 then onLine (stripCr rem) else ()
              end
            else
              let
                val txt = Byte.bytesToString bv
                val combined = !carry ^ txt
                val n = String.size combined
                fun scanLines (i, start) =
                  if i >= n then
                    carry := String.substring (combined, start, n - start)
                  else if String.sub (combined, i) = #"\n" then
                    (onLine (stripCr (String.substring (combined, start, i - start)));
                     scanLines (i + 1, i + 1))
                  else
                    scanLines (i + 1, start)
              in
                scanLines (0, 0);
                processChunk (IntInf.+ (off, IntInf.fromInt got))
              end
          end
    in
      (processChunk (IntInf.fromInt 0);
       ByteSource.close src)
      handle e => (ByteSource.close src; raise e)
    end

  (* ---- Gaussian Cube Grid Types and I/O ---- *)

  type cube_grid = {
    title : string,
    comment : string,
    origin : G3.point3,
    counts : int * int * int,
    axes : G3.vec3 * G3.vec3 * G3.vec3,
    atomicNums : int vector,
    charges : real vector,
    coords : G3.point3 vector,
    values : real vector
  }

  type isosurface = {
    vertices : G3.point3 vector,
    normals : G3.vec3 vector,
    triangles : (int * int * int) vector
  }

  fun checkGridBounds (lim : ChemLimits.limits, nx : IntInf.int, ny : IntInf.int, nz : IntInf.int)
      : int * int * int =
    let
      val zero = IntInf.fromInt 0
      val () =
        if IntInf.<= (nx, zero) orelse IntInf.<= (ny, zero) orelse IntInf.<= (nz, zero) then
          ChemError.fail (ChemError.Format, "CUBE-DIMS",
            "cube grid counts must be strictly positive")
        else ()
      val totalPts = IntInf.* (nx, IntInf.* (ny, nz))
      val () =
        if IntInf.> (totalPts, #maxCubeGridPoints lim) then
          ChemError.fail (ChemError.LimitExceeded, "CUBE-GRID-LIMIT",
            "cube grid point count " ^ IntInf.toString totalPts
            ^ " exceeds maxCubeGridPoints " ^ IntInf.toString (#maxCubeGridPoints lim))
        else ()
      val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
      val () =
        if IntInf.> (totalPts, maxI) then
          ChemError.fail (ChemError.LimitExceeded, "CUBE-GRID-INT31",
            "cube grid point count exceeds 31-bit vector size")
        else ()
    in
      (IntInf.toInt nx, IntInf.toInt ny, IntInf.toInt nz)
    end

  fun parseCubeWith (lim : ChemLimits.limits) (s : string) : cube_grid =
    let
      val len = String.size s
      val () = checkInputBytes (lim, IntInf.fromInt len, "CUBE-BYTES")
      fun readLine (pos : int) : string * int =
        if pos > len then
          ChemError.fail (ChemError.Format, "CUBE-EOF", "unexpected end of Gaussian Cube header")
        else
          let
            fun findNl i =
              if i >= len then (i, i)
              else if String.sub (s, i) = #"\n" then (i, i + 1)
              else findNl (i + 1)
            val (lineEnd, nextPos) = findNl pos
            val rawEnd =
              if lineEnd > pos andalso String.sub (s, lineEnd - 1) = #"\r" then lineEnd - 1
              else lineEnd
          in
            (String.substring (s, pos, rawEnd - pos), nextPos)
          end
      val (title, p1) = readLine 0
      val (comment, p2) = readLine p1
      val (l3, p3) = readLine p2
      val f3 = splitFields l3
      val (natomsRawInf, origin, nval) =
        case f3 of
          [ns, ox, oy, oz] =>
            (parseIntInfStrict (ns, "cube atom count"),
             G3.pt3 (parseRealStrict (ox, "cube origin x"),
                     parseRealStrict (oy, "cube origin y"),
                     parseRealStrict (oz, "cube origin z")),
             1)
        | [ns, ox, oy, oz, nv] =>
            (parseIntInfStrict (ns, "cube atom count"),
             G3.pt3 (parseRealStrict (ox, "cube origin x"),
                     parseRealStrict (oy, "cube origin y"),
                     parseRealStrict (oz, "cube origin z")),
             parseIntStrict (nv, "cube nval"))
        | _ => ChemError.fail (ChemError.Format, "CUBE-HDR", "malformed cube origin line")
      val () =
        if nval <> 1 then
          ChemError.fail (ChemError.Unsupported, "CUBE-NVAL",
            "only single-scalar-per-point cubes (nval = 1) are supported")
        else ()
      val isMoCube = IntInf.< (natomsRawInf, IntInf.fromInt 0)
      val natomsInf = IntInf.abs natomsRawInf
      val () =
        if IntInf.> (natomsInf, IntInf.fromInt (#maxAtoms lim)) then
          ChemError.fail (ChemError.LimitExceeded, "CUBE-ATOMS",
            "cube atom count " ^ IntInf.toString natomsInf
            ^ " exceeds maxAtoms " ^ Int.toString (#maxAtoms lim))
        else ()
      val natoms = IntInf.toInt natomsInf

      fun parseAxisLine (p, label) =
        let
          val (ln, pNext) = readLine p
          val fs = splitFields ln
        in
          case fs of
            [nc, ax, ay, az] =>
              (parseIntInfStrict (nc, label ^ " count"),
               G3.vec3 (parseRealStrict (ax, label ^ " x"),
                        parseRealStrict (ay, label ^ " y"),
                        parseRealStrict (az, label ^ " z")),
               pNext)
          | _ => ChemError.fail (ChemError.Format, "CUBE-AXIS", "malformed cube axis line (" ^ label ^ ")")
        end

      val (nxInf, axVec, p4) = parseAxisLine (p3, "x-axis")
      val (nyInf, ayVec, p5) = parseAxisLine (p4, "y-axis")
      val (nzInf, azVec, p6) = parseAxisLine (p5, "z-axis")
      val (nx, ny, nz) = checkGridBounds (lim, nxInf, nyInf, nzInf)

      val zArr = Array.array (natoms, 0)
      val chgArr = Array.array (natoms, 0.0)
      val crdArr = Array.array (natoms, G3.origin3)
      fun readAtoms (i, p) =
        if i >= natoms then p
        else
          let
            val (ln, pNext) = readLine p
          in
            case splitFields ln of
              [zs, cs, xs, ys, zps] =>
                let
                  val z = parseIntStrict (zs, "cube atomic number")
                  val () =
                    if z < 0 orelse z > ChemElement.maxAtomicNum then
                      ChemError.fail (ChemError.Valence, "CUBE-Z",
                        "atomic number " ^ Int.toString z ^ " out of range")
                    else ()
                in
                  Array.update (zArr, i, z);
                  Array.update (chgArr, i, parseRealStrict (cs, "cube atom charge"));
                  Array.update (crdArr, i, G3.pt3 (parseRealStrict (xs, "cube atom x"),
                                                   parseRealStrict (ys, "cube atom y"),
                                                   parseRealStrict (zps, "cube atom z")));
                  readAtoms (i + 1, pNext)
                end
            | _ => ChemError.fail (ChemError.Format, "CUBE-ATOM", "malformed cube atom line")
          end
      val pAfterAtoms = readAtoms (0, p6)

      fun skipWs pos =
        if pos < len andalso isSpace (String.sub (s, pos)) then skipWs (pos + 1) else pos
      fun nextToken pos =
        let val p0 = skipWs pos
        in
          if p0 >= len then NONE
          else
            let
              fun scan j =
                if j < len andalso not (isSpace (String.sub (s, j))) then scan (j + 1) else j
              val p1 = scan p0
            in
              SOME (String.substring (s, p0, p1 - p0), p1)
            end
        end

      val pValuesStart =
        if not isMoCube then pAfterAtoms
        else
          case nextToken pAfterAtoms of
            SOME (nmoTok, pMid) =>
              let
                val nmo = parseIntStrict (nmoTok, "cube MO count")
                val () =
                  if nmo < 1 orelse nmo > 1024 then
                    ChemError.fail (ChemError.Format, "CUBE-NMO", "invalid cube MO header count")
                  else ()
                fun skipMos (k, pos) =
                  if k >= nmo then pos
                  else
                    case nextToken pos of
                      SOME (idxTok, pNext) =>
                        (ignore (parseIntStrict (idxTok, "cube MO index"));
                         skipMos (k + 1, pNext))
                    | NONE => ChemError.fail (ChemError.Format, "CUBE-NMO", "truncated cube MO header")
              in
                if nmo <> 1 then
                  ChemError.fail (ChemError.Unsupported, "CUBE-MULTI-MO",
                    "multi-MO cube files (nmo > 1) are not supported")
                else skipMos (0, pMid)
              end
          | NONE => ChemError.fail (ChemError.Format, "CUBE-NMO", "missing MO header in orbital cube")

      val totalPts = nx * ny * nz
      val valArr = Array.array (totalPts, 0.0)
      fun readVals (idx, pos) =
        if idx >= totalPts then ()
        else
          case nextToken pos of
            SOME (tok, pNext) =>
              (Array.update (valArr, idx, parseRealStrict (tok, "cube grid value"));
               readVals (idx + 1, pNext))
          | NONE =>
              ChemError.fail (ChemError.Format, "CUBE-TRUNC",
                "cube data truncated: expected " ^ Int.toString totalPts
                ^ " values, got " ^ Int.toString idx)
      val () = readVals (0, pValuesStart)
    in
      {
        title = title,
        comment = comment,
        origin = origin,
        counts = (nx, ny, nz),
        axes = (axVec, ayVec, azVec),
        atomicNums = Array.vector zArr,
        charges = Array.vector chgArr,
        coords = Array.vector crdArr,
        values = Array.vector valArr
      }
    end

  fun parseCube (s : string) : cube_grid =
    parseCubeWith ChemLimits.defaults s

  fun toCube (grid : cube_grid) : string =
    let
      val (nx, ny, nz) = #counts grid
      val (ax, ay, az) = #axes grid
      val natoms = Vector.length (#atomicNums grid)
      val () =
        if nx <= 0 orelse ny <= 0 orelse nz <= 0 then
          ChemError.fail (ChemError.Format, "CUBE-DIMS", "cube grid counts must be positive")
        else if Vector.length (#charges grid) <> natoms orelse Vector.length (#coords grid) <> natoms then
          ChemError.fail (ChemError.Format, "CUBE-ATOMLEN", "inconsistent cube atom array lengths")
        else if Vector.length (#values grid) <> nx * ny * nz then
          ChemError.fail (ChemError.Format, "CUBE-VALLEN", "cube values vector length mismatches counts")
        else ()
      val acc = ref []
      fun emit str = acc := str :: !acc
      fun fmtCoord (r : real) = padLeft (12, fmtFix 6 r)
      val orig = #origin grid
      val () = emit (#title grid ^ "\n")
      val () = emit (#comment grid ^ "\n")
      val () = emit (padLeft (5, Int.toString natoms)
                     ^ fmtCoord (#x orig) ^ fmtCoord (#y orig) ^ fmtCoord (#z orig) ^ "\n")
      val () = emit (padLeft (5, Int.toString nx)
                     ^ fmtCoord (#dx ax) ^ fmtCoord (#dy ax) ^ fmtCoord (#dz ax) ^ "\n")
      val () = emit (padLeft (5, Int.toString ny)
                     ^ fmtCoord (#dx ay) ^ fmtCoord (#dy ay) ^ fmtCoord (#dz ay) ^ "\n")
      val () = emit (padLeft (5, Int.toString nz)
                     ^ fmtCoord (#dx az) ^ fmtCoord (#dy az) ^ fmtCoord (#dz az) ^ "\n")
      fun emitAtoms i =
        if i >= natoms then ()
        else
          let
            val z = Vector.sub (#atomicNums grid, i)
            val q = Vector.sub (#charges grid, i)
            val p = Vector.sub (#coords grid, i)
          in
            emit (padLeft (5, Int.toString z)
                  ^ fmtCoord q ^ fmtCoord (#x p) ^ fmtCoord (#y p) ^ fmtCoord (#z p) ^ "\n");
            emitAtoms (i + 1)
          end
      val () = emitAtoms 0
      val vals = #values grid
      fun emitX ix =
        if ix >= nx then ()
        else
          let
            fun emitY iy =
              if iy >= ny then ()
              else
                let
                  val base = (ix * ny + iy) * nz
                  fun emitZ (iz, col) =
                    if iz >= nz then
                      (if col > 0 then emit "\n" else ())
                    else
                      let
                        val v = Vector.sub (vals, base + iz)
                        val s = padLeft (13, fmtSci v)
                      in
                        emit s;
                        if col = 5 then (emit "\n"; emitZ (iz + 1, 0))
                        else emitZ (iz + 1, col + 1)
                      end
                in
                  emitZ (0, 0);
                  emitY (iy + 1)
                end
          in
            emitY 0;
            emitX (ix + 1)
          end
      val () = emitX 0
    in
      String.concat (List.rev (!acc))
    end

  (* ---- 256-Case Crack-Free Marching Cubes ---- *)

  val mcCornerOffsets : (int * int * int) vector = Vector.fromList [
    (0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0),
    (0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)
  ]

  val mcEdgeEndpoints : (int * int) vector = Vector.fromList [
    (0, 1), (1, 2), (2, 3), (3, 0),
    (4, 5), (5, 6), (6, 7), (7, 4),
    (0, 4), (1, 5), (2, 6), (3, 7)
  ]

  val mcTriTable : (int * int * int) list vector =
    let
      val faces = [
        [0, 3, 2, 1],
        [4, 5, 6, 7],
        [0, 1, 5, 4],
        [3, 7, 6, 2],
        [0, 4, 7, 3],
        [1, 2, 6, 5]
      ]
      fun edgeOfPair (a, b) =
        let
          fun find i =
            if i >= 12 then 0
            else
              let val (u, v) = Vector.sub (mcEdgeEndpoints, i)
              in if (u = a andalso v = b) orelse (u = b andalso v = a) then i else find (i + 1)
              end
        in find 0
        end
      fun edgeMid e =
        let
          val (a, b) = Vector.sub (mcEdgeEndpoints, e)
          val (ax, ay, az) = Vector.sub (mcCornerOffsets, a)
          val (bx, by, bz) = Vector.sub (mcCornerOffsets, b)
        in
          (0.5 * Real.fromInt (ax + bx),
           0.5 * Real.fromInt (ay + by),
           0.5 * Real.fromInt (az + bz))
        end
      fun sameFace (a, b, c) =
        let
          val (x1, y1, z1) = edgeMid a
          val (x2, y2, z2) = edgeMid b
          val (x3, y3, z3) = edgeMid c
          fun sameCoord (u, v, w) =
            Real.abs (u - v) < 1.0e~9 andalso Real.abs (v - w) < 1.0e~9
            andalso (Real.abs u < 1.0e~9 orelse Real.abs (u - 1.0) < 1.0e~9)
        in
          sameCoord (x1, x2, x3) orelse sameCoord (y1, y2, y3) orelse sameCoord (z1, z2, z3)
        end
      fun buildForMask m =
        let
          fun bit v = Word.andb (Word.fromInt m, Word.<< (0w1, Word.fromInt v)) <> 0w0
          val nextEdge = Array.array (12, ~1)
          val () = List.app (fn cs =>
            let
              val cArr = Vector.fromList cs
              fun prev i = Vector.sub (cArr, (i + 3) mod 4)
              fun cur i = Vector.sub (cArr, i)
              fun nxt i = Vector.sub (cArr, (i + 1) mod 4)
              fun go i =
                if i >= 4 then ()
                else
                  let
                    val p = prev i
                    val c = cur i
                  in
                    if bit c andalso not (bit p) then
                      let
                        val ie = edgeOfPair (p, c)
                        fun findOut (k, steps) =
                          if steps >= 4 then ie
                          else
                            let val a = cur k val b = nxt k
                            in
                              if bit a andalso not (bit b) then edgeOfPair (a, b)
                              else findOut ((k + 1) mod 4, steps + 1)
                            end
                      in
                        Array.update (nextEdge, ie, findOut (i, 0))
                      end
                    else ();
                    go (i + 1)
                  end
            in
              go 0
            end) faces
          val seen = Array.array (12, false)
          fun extractCycles i acc =
            if i >= 12 then List.rev acc
            else if Array.sub (nextEdge, i) < 0 orelse Array.sub (seen, i) then extractCycles (i + 1) acc
            else
              let
                fun walk cur cyc =
                  if Array.sub (seen, cur) then List.rev cyc
                  else (Array.update (seen, cur, true); walk (Array.sub (nextEdge, cur)) (cur :: cyc))
              in
                extractCycles (i + 1) (walk i [] :: acc)
              end
          fun triangulate cyc =
            let
              val n = List.length cyc
              val arr = Vector.fromList cyc
            in
              if n < 3 then []
              else if n = 3 then [(Vector.sub (arr, 0), Vector.sub (arr, 1), Vector.sub (arr, 2))]
              else
                let
                  fun tryFan rootIdx =
                    let
                      val r = Vector.sub (arr, rootIdx)
                      fun mk i acc =
                        if i >= n - 1 then List.rev acc
                        else
                          mk (i + 1) ((r, Vector.sub (arr, (rootIdx + i) mod n),
                                          Vector.sub (arr, (rootIdx + i + 1) mod n)) :: acc)
                      val tris = mk 1 []
                    in
                      if List.exists sameFace tris then NONE else SOME tris
                    end
                  fun findRoot i =
                    if i >= n then
                      let
                        val r = Vector.sub (arr, 0)
                        fun mk k acc =
                          if k >= n - 1 then List.rev acc
                          else mk (k + 1) ((r, Vector.sub (arr, k), Vector.sub (arr, k + 1)) :: acc)
                      in mk 1 []
                      end
                    else
                      case tryFan i of
                        SOME ts => ts
                      | NONE => findRoot (i + 1)
                in
                  findRoot 0
                end
            end
        in
          List.concat (List.map triangulate (extractCycles 0 []))
        end
    in
      Vector.tabulate (256, buildForMask)
    end

  fun marchingCubes {isoLevel : real} (grid : cube_grid) : isosurface =
    let
      val (nx, ny, nz) = #counts grid
      val vals = #values grid
      val () =
        if not (Real.isFinite isoLevel) then
          ChemError.fail (ChemError.Format, "MC-ISO", "non-finite isoLevel")
        else if nx <= 0 orelse ny <= 0 orelse nz <= 0 then
          ChemError.fail (ChemError.Format, "MC-DIMS", "cube grid counts must be positive")
        else if Vector.length vals <> nx * ny * nz then
          ChemError.fail (ChemError.Format, "MC-LEN", "cube values vector length mismatches counts")
        else ()
    in
      if nx < 2 orelse ny < 2 orelse nz < 2 then
        {vertices = Vector.fromList [], normals = Vector.fromList [], triangles = Vector.fromList []}
      else
        let
          val origin = #origin grid
          val (ax, ay, az) = #axes grid
          val nynz = ny * nz

          fun gridVal (ix, iy, iz) =
            Vector.sub (vals, (ix * ny + iy) * nz + iz)

          fun gridPos (ix, iy, iz) =
            let
              val fx = Real.fromInt ix
              val fy = Real.fromInt iy
              val fz = Real.fromInt iz
            in
              G3.pt3 (
                #x origin + fx * #dx ax + fy * #dx ay + fz * #dx az,
                #y origin + fx * #dy ax + fy * #dy ay + fz * #dy az,
                #z origin + fx * #dz ax + fy * #dz ay + fz * #dz az
              )
            end

          (* Invert J^T where columns of J are ax, ay, az so worldGrad = (J^T)^{-1} * indexGrad *)
          val jtMat = Tensor.fromList TensorDtype.f64 ([3, 3], [
            #dx ax, #dy ax, #dz ax,
            #dx ay, #dy ay, #dz ay,
            #dx az, #dy az, #dz az
          ])
          val detJt = G3.det3x3 (
            (#dx ax, #dy ax, #dz ax),
            (#dx ay, #dy ay, #dz ay),
            (#dx az, #dy az, #dz az)
          )
          val useInvJt = Real.isFinite detJt andalso Real.abs detJt > 1.0e~18

          fun indexGradToWorld (gx, gy, gz) =
            if useInvJt then
              let
                val rhs = Tensor.fromList TensorDtype.f64 ([3], [gx, gy, gz])
                val w = Lapack.solve (jtMat, rhs)
              in
                G3.vec3 (Tensor.get (w, [0]), Tensor.get (w, [1]), Tensor.get (w, [2]))
              end
              handle TensorError.TensorError _ => G3.vec3 (gx, gy, gz)
            else
              let
                val lx = G3.norm3 ax
                val ly = G3.norm3 ay
                val lz = G3.norm3 az
              in
                G3.addVec3 (
                  if lx > 1.0e~15 then G3.scale3 (gx / (lx * lx), ax) else G3.zeroVec3,
                  G3.addVec3 (
                    if ly > 1.0e~15 then G3.scale3 (gy / (ly * ly), ay) else G3.zeroVec3,
                    if lz > 1.0e~15 then G3.scale3 (gz / (lz * lz), az) else G3.zeroVec3
                  )
                )
              end

          fun cornerGrad (ix, iy, iz) =
            let
              val gx =
                if ix = 0 then gridVal (1, iy, iz) - gridVal (0, iy, iz)
                else if ix = nx - 1 then gridVal (nx - 1, iy, iz) - gridVal (nx - 2, iy, iz)
                else 0.5 * (gridVal (ix + 1, iy, iz) - gridVal (ix - 1, iy, iz))
              val gy =
                if iy = 0 then gridVal (ix, 1, iz) - gridVal (ix, 0, iz)
                else if iy = ny - 1 then gridVal (ix, ny - 1, iz) - gridVal (ix, ny - 2, iz)
                else 0.5 * (gridVal (ix, iy + 1, iz) - gridVal (ix, iy - 1, iz))
              val gz =
                if iz = 0 then gridVal (ix, iy, 1) - gridVal (ix, iy, 0)
                else if iz = nz - 1 then gridVal (ix, iy, nz - 1) - gridVal (ix, iy, nz - 2)
                else 0.5 * (gridVal (ix, iy, iz + 1) - gridVal (ix, iy, iz - 1))
            in
              indexGradToWorld (gx, gy, gz)
            end

          (* Open-bucket hash table for edge deduplication *)
          val numBuckets = 16381
          val buckets : (int * int * int * int * int) list array = Array.array (numBuckets, [])
          val vertsDyn = DynArray.new (256, G3.origin3)
          val normsDyn = DynArray.new (256, G3.unitZ)
          val trisDyn = DynArray.new (256, (0, 0, 0))

          fun edgeCanonical (ix, iy, iz, e) =
            case e of
              0  => (ix,     iy,     iz,     0)
            | 1  => (ix + 1, iy,     iz,     1)
            | 2  => (ix,     iy + 1, iz,     0)
            | 3  => (ix,     iy,     iz,     1)
            | 4  => (ix,     iy,     iz + 1, 0)
            | 5  => (ix + 1, iy,     iz + 1, 1)
            | 6  => (ix,     iy + 1, iz + 1, 0)
            | 7  => (ix,     iy,     iz + 1, 1)
            | 8  => (ix,     iy,     iz,     2)
            | 9  => (ix + 1, iy,     iz,     2)
            | 10 => (ix + 1, iy + 1, iz,     2)
            | _  => (ix,     iy + 1, iz,     2)

          fun hashKey (kx, ky, kz, dir) =
            let
              val h1 = Word32.* (Word32.fromInt kx, Word32.fromInt 73856093)
              val h2 = Word32.* (Word32.fromInt ky, Word32.fromInt 19349663)
              val h3 = Word32.* (Word32.fromInt kz, Word32.fromInt 83492791)
              val h4 = Word32.* (Word32.fromInt dir, Word32.fromInt 265443576)
              val h = Word32.xorb (Word32.xorb (h1, h2), Word32.xorb (h3, h4))
              val idx = Word32.toInt (Word32.mod (h, Word32.fromInt numBuckets))
            in
              idx
            end

          fun getOrCreateEdgeVertex (ix, iy, iz, e) =
            let
              val (kx, ky, kz, dir) = edgeCanonical (ix, iy, iz, e)
              val bIdx = hashKey (kx, ky, kz, dir)
              val lst = Array.sub (buckets, bIdx)
              fun search [] = NONE
                | search ((ex, ey, ez, ed, vid) :: rest) =
                    if ex = kx andalso ey = ky andalso ez = kz andalso ed = dir then SOME vid
                    else search rest
            in
              case search lst of
                SOME vid => vid
              | NONE =>
                  let
                    val (ax0, ay0, az0) = (kx, ky, kz)
                    val (bx0, by0, bz0) =
                      if dir = 0 then (kx + 1, ky, kz)
                      else if dir = 1 then (kx, ky + 1, kz)
                      else (kx, ky, kz + 1)
                    val va = gridVal (ax0, ay0, az0)
                    val vb = gridVal (bx0, by0, bz0)
                    val denom = vb - va
                    val tRaw = if Real.abs denom < 1.0e~30 then 0.5 else (isoLevel - va) / denom
                    val t = Real.max (0.0, Real.min (1.0, tRaw))
                    val pa = gridPos (ax0, ay0, az0)
                    val pb = gridPos (bx0, by0, bz0)
                    val p = G3.lerp3 (pa, pb, t)
                    val ga = cornerGrad (ax0, ay0, az0)
                    val gb = cornerGrad (bx0, by0, bz0)
                    val g = G3.addVec3 (G3.scale3 (1.0 - t, ga), G3.scale3 (t, gb))
                    val gn = if G3.norm3 g > 1.0e~15 then G3.normalize3 g else G3.zeroVec3
                    val vid = DynArray.length vertsDyn
                  in
                    DynArray.push (vertsDyn, p);
                    DynArray.push (normsDyn, gn);
                    Array.update (buckets, bIdx, (kx, ky, kz, dir, vid) :: lst);
                    vid
                  end
            end

          val _ = nynz
          val cVals = Array.array (8, 0.0)
          fun stepX ix =
            if ix >= nx - 1 then ()
            else
              let
                fun stepY iy =
                  if iy >= ny - 1 then ()
                  else
                    let
                      fun stepZ iz =
                        if iz >= nz - 1 then ()
                        else
                          let
                            fun fillMask (k, m) =
                              if k >= 8 then m
                              else
                                let
                                  val (dx, dy, dz) = Vector.sub (mcCornerOffsets, k)
                                  val v = gridVal (ix + dx, iy + dy, iz + dz)
                                  val () = Array.update (cVals, k, v)
                                  val m' = if v < isoLevel then m + Word.toInt (Word.<< (0w1, Word.fromInt k)) else m
                                in
                                  fillMask (k + 1, m')
                                end
                            val mask = fillMask (0, 0)
                          in
                            if mask <> 0 andalso mask <> 255 then
                              let
                                val tris = Vector.sub (mcTriTable, mask)
                                val edgeVids = Array.array (12, ~1)
                                fun vidFor e =
                                  let val cached = Array.sub (edgeVids, e)
                                  in
                                    if cached >= 0 then cached
                                    else
                                      let val v = getOrCreateEdgeVertex (ix, iy, iz, e)
                                      in Array.update (edgeVids, e, v); v
                                      end
                                  end
                              in
                                List.app (fn (ea, eb, ec) =>
                                  let
                                    val i0 = vidFor ea
                                    val i1 = vidFor eb
                                    val i2 = vidFor ec
                                  in
                                    if i0 <> i1 andalso i1 <> i2 andalso i0 <> i2 then
                                      DynArray.push (trisDyn, (i0, i1, i2))
                                    else ()
                                  end) tris
                              end
                            else ();
                            stepZ (iz + 1)
                          end
                    in
                      stepZ 0;
                      stepY (iy + 1)
                    end
              in
                stepY 0;
                stepX (ix + 1)
              end
          val () = stepX 0

          (* Fill any zero gradient normals using area-weighted adjacent face normals *)
          val nV = DynArray.length vertsDyn
          val nT = DynArray.length trisDyn
          val fallbackNorms = Array.array (nV, G3.zeroVec3)
          fun accumFaceNormals t =
            if t >= nT then ()
            else
              let
                val (i0, i1, i2) = DynArray.sub (trisDyn, t)
                val p0 = DynArray.sub (vertsDyn, i0)
                val p1 = DynArray.sub (vertsDyn, i1)
                val p2 = DynArray.sub (vertsDyn, i2)
                val fnVec = G3.cross3 (G3.diff3 (p1, p0), G3.diff3 (p2, p0))
              in
                Array.update (fallbackNorms, i0, G3.addVec3 (Array.sub (fallbackNorms, i0), fnVec));
                Array.update (fallbackNorms, i1, G3.addVec3 (Array.sub (fallbackNorms, i1), fnVec));
                Array.update (fallbackNorms, i2, G3.addVec3 (Array.sub (fallbackNorms, i2), fnVec));
                accumFaceNormals (t + 1)
              end
          val () = accumFaceNormals 0
          fun fixNorms v =
            if v >= nV then ()
            else
              let val g = DynArray.sub (normsDyn, v)
              in
                if G3.norm3 g <= 1.0e~12 then
                  let val f = Array.sub (fallbackNorms, v)
                  in
                    DynArray.update (normsDyn, v,
                      if G3.norm3 f > 1.0e~15 then G3.normalize3 f else G3.unitZ)
                  end
                else ();
                fixNorms (v + 1)
              end
          val () = fixNorms 0
        in
          {
            vertices = DynArray.toVector vertsDyn,
            normals = DynArray.toVector normsDyn,
            triangles = DynArray.toVector trisDyn
          }
        end
    end

  (* ---- Molden GTO / MO / Frequency Codec ---- *)

  datatype gto_shell_kind =
      ShellS
    | ShellP
    | ShellD
    | ShellF
    | ShellG

  type gto_primitive = {
    alpha : real,
    coeff : real
  }

  type gto_shell = {
    atomIdx : int,
    kind : gto_shell_kind,
    primitives : gto_primitive list
  }

  type mo_orbital = {
    symmetry : string,
    energy : real,
    spin : string,
    occupation : real,
    coeffs : real vector
  }

  type molden_doc = {
    atoms : {symbol : string, atomicNum : int, pos : G3.point3} vector,
    spherical : {d : bool, f : bool, g : bool},
    shells : gto_shell list,
    mos : mo_orbital list,
    vibFreqs : real list,
    vibModes : G3.vec3 vector list
  }

  fun shellBasisCount (sph : {d : bool, f : bool, g : bool}) (k : gto_shell_kind) : int =
    case k of
      ShellS => 1
    | ShellP => 3
    | ShellD => if #d sph then 5 else 6
    | ShellF => if #f sph then 7 else 10
    | ShellG => if #g sph then 9 else 15

  fun totalAoCount (sph : {d : bool, f : bool, g : bool}) (shells : gto_shell list) : int =
    List.foldl (fn (sh, acc) => acc + shellBasisCount sph (#kind sh)) 0 shells

  fun parseMoldenWith (lim : ChemLimits.limits) (s : string) : molden_doc =
    let
      val () = checkInputBytes (lim, IntInf.fromInt (String.size s), "MOLDEN-BYTES")
      val lines = splitLines s
      val atomsRef : {symbol : string, atomicNum : int, pos : G3.point3} list ref = ref []
      val atomCountRef = ref 0
      val hasAtomsSection = ref false
      val frAtomCountRef = ref 0
      val maxAoLimit = IntInf.min (IntInf.* (IntInf.fromInt (#maxAtoms lim), IntInf.fromInt 64),
                                   #maxCubeGridPoints lim)
      val sphD = ref false
      val sphF = ref false
      val sphG = ref false
      val shellsRef : gto_shell list ref = ref []
      val mosRef : mo_orbital list ref = ref []
      val freqsRef : real list ref = ref []
      val modesRef : G3.vec3 vector list ref = ref []

      datatype section =
          SecNone
        | SecAtoms of bool   (* true = Angs, false = AU *)
        | SecGto
        | SecMo
        | SecFreq
        | SecFrCoord
        | SecFrNormCoord
        | SecOther

      val curSec = ref SecNone

      (* GTO state *)
      val gtoAtomIdx = ref ~1

      (* MO state *)
      val moSym = ref ""
      val moEne = ref 0.0
      val moSpin = ref "Alpha"
      val moOcc = ref 0.0
      val moHasData = ref false
      val moCoeffs : (int * real) list ref = ref []

      fun flushMo () =
        if !moHasData then
          let
            val maxIdx = List.foldl (fn ((idx, _), mx) => Int.max (idx, mx)) 0 (!moCoeffs)
            val nAo = Int.max (maxIdx, totalAoCount {d = !sphD, f = !sphF, g = !sphG} (!shellsRef))
            val () =
              if IntInf.> (IntInf.fromInt nAo, maxAoLimit) then
                ChemError.fail (ChemError.LimitExceeded, "MOLDEN-MO-LIMIT",
                  "MO AO basis size " ^ Int.toString nAo
                  ^ " exceeds limit " ^ IntInf.toString maxAoLimit)
              else ()
            val arr = Array.array (nAo, 0.0)
            val () = List.app (fn (idx, c) =>
              if idx >= 1 andalso idx <= nAo then Array.update (arr, idx - 1, c)
              else ChemError.fail (ChemError.Format, "MOLDEN-MO-IDX",
                "MO AO index " ^ Int.toString idx ^ " out of bounds 1.." ^ Int.toString nAo)) (!moCoeffs)
          in
            mosRef := {
              symmetry = !moSym,
              energy = !moEne,
              spin = !moSpin,
              occupation = !moOcc,
              coeffs = Array.vector arr
            } :: !mosRef;
            moSym := "";
            moEne := 0.0;
            moSpin := "Alpha";
            moOcc := 0.0;
            moHasData := false;
            moCoeffs := []
          end
        else ()

      (* FR-NORM-COORD state *)
      val modeVecs : G3.vec3 list ref = ref []
      val inMode = ref false
      fun flushMode () =
        if !inMode then
          (modesRef := Vector.fromList (List.rev (!modeVecs)) :: !modesRef;
           modeVecs := [];
           inMode := false)
        else ()

      fun isHeader (t : string) : bool =
        String.size t > 0 andalso String.sub (t, 0) = #"["

      fun switchSection (t : string) =
        let
          val tl = toLower t
          val () = if !curSec = SecMo then flushMo () else ()
          val () = if !curSec = SecFrNormCoord then flushMode () else ()
        in
          if containsSubstr (tl, "[atoms]") then
            (hasAtomsSection := true;
             curSec := SecAtoms (containsSubstr (tl, "angs")))
          else if containsSubstr (tl, "[gto]") then
            (gtoAtomIdx := ~1; curSec := SecGto)
          else if containsSubstr (tl, "[mo]") then
            curSec := SecMo
          else if containsSubstr (tl, "[5d7f]") then
            (sphD := true; sphF := true; curSec := SecNone)
          else if containsSubstr (tl, "[5d10f]") then
            (sphD := true; sphF := false; curSec := SecNone)
          else if containsSubstr (tl, "[5d]") then
            (sphD := true; curSec := SecNone)
          else if containsSubstr (tl, "[6d]") then
            (sphD := false; curSec := SecNone)
          else if containsSubstr (tl, "[7f]") then
            (sphF := true; curSec := SecNone)
          else if containsSubstr (tl, "[10f]") then
            (sphF := false; curSec := SecNone)
          else if containsSubstr (tl, "[9g]") then
            (sphG := true; curSec := SecNone)
          else if containsSubstr (tl, "[15g]") then
            (sphG := false; curSec := SecNone)
          else if containsSubstr (tl, "[freq]") then
            curSec := SecFreq
          else if containsSubstr (tl, "[fr-coord]") then
            curSec := SecFrCoord
          else if containsSubstr (tl, "[fr-norm-coord]") then
            curSec := SecFrNormCoord
          else if containsSubstr (tl, "[molden format]") then
            curSec := SecNone
          else
            curSec := SecOther
        end

      fun parseGtoBlock restLines =
        case restLines of
          [] => []
        | ln :: rest =>
            let val t = trim ln
            in
              if t = "" then (gtoAtomIdx := ~1; rest)
              else if isHeader t then (switchSection t; rest)
              else
                let val fs = splitFields t
                in
                  if !gtoAtomIdx < 0 then
                    case fs of
                      [aStr, _] =>
                        let
                          val aIdx = parseIntStrict (aStr, "Molden GTO atom") - 1
                          val () =
                            if aIdx < 0 orelse aIdx >= !atomCountRef then
                              ChemError.fail (ChemError.Format, "MOLDEN-GTO-ATOM",
                                "GTO atom index out of range")
                            else ()
                        in
                          gtoAtomIdx := aIdx;
                          parseGtoBlock rest
                        end
                    | [aStr] =>
                        let
                          val aIdx = parseIntStrict (aStr, "Molden GTO atom") - 1
                          val () =
                            if aIdx < 0 orelse aIdx >= !atomCountRef then
                              ChemError.fail (ChemError.Format, "MOLDEN-GTO-ATOM",
                                "GTO atom index out of range")
                            else ()
                        in
                          gtoAtomIdx := aIdx;
                          parseGtoBlock rest
                        end
                    | _ => ChemError.fail (ChemError.Format, "MOLDEN-GTO", "malformed GTO atom header")
                  else
                    case fs of
                      shStr :: npStr :: _ =>
                        let
                          val shL = toLower shStr
                          val nPrim = parseIntStrict (npStr, "Molden nPrim")
                          val () =
                            if nPrim < 0 orelse nPrim > 4096 then
                              ChemError.fail (ChemError.LimitExceeded, "MOLDEN-NPRIM",
                                "primitive count out of bounds")
                            else ()
                          fun readPrims (k, ls, sAcc, pAcc) =
                            if k >= nPrim then (List.rev sAcc, List.rev pAcc, ls)
                            else
                              case ls of
                                [] => ChemError.fail (ChemError.Format, "MOLDEN-GTO-EOF",
                                        "truncated GTO primitive block")
                              | pln :: ls' =>
                                  case splitFields pln of
                                    [aStr, cStr] =>
                                      readPrims (k + 1, ls',
                                        {alpha = parseRealStrict (aStr, "GTO alpha"),
                                         coeff = parseRealStrict (cStr, "GTO coeff")} :: sAcc,
                                        pAcc)
                                  | [aStr, csStr, cpStr] =>
                                      readPrims (k + 1, ls',
                                        {alpha = parseRealStrict (aStr, "GTO alpha"),
                                         coeff = parseRealStrict (csStr, "GTO s-coeff")} :: sAcc,
                                        {alpha = parseRealStrict (aStr, "GTO alpha"),
                                         coeff = parseRealStrict (cpStr, "GTO p-coeff")} :: pAcc)
                                  | _ => ChemError.fail (ChemError.Format, "MOLDEN-PRIM",
                                           "malformed GTO primitive line")
                          val (prims1, prims2, restAfter) = readPrims (0, rest, [], [])
                        in
                          if shL = "sp" then
                            (shellsRef := {atomIdx = !gtoAtomIdx, kind = ShellS, primitives = prims1} :: !shellsRef;
                             shellsRef := {atomIdx = !gtoAtomIdx, kind = ShellP, primitives = prims2} :: !shellsRef)
                          else
                            let
                              val kind =
                                if shL = "s" then ShellS
                                else if shL = "p" then ShellP
                                else if shL = "d" then ShellD
                                else if shL = "f" then ShellF
                                else if shL = "g" then ShellG
                                else ChemError.fail (ChemError.Unsupported, "MOLDEN-SHELL",
                                       "unsupported GTO shell type '" ^ shStr ^ "'")
                            in
                              shellsRef := {atomIdx = !gtoAtomIdx, kind = kind, primitives = prims1} :: !shellsRef
                            end;
                          parseGtoBlock restAfter
                        end
                    | _ => ChemError.fail (ChemError.Format, "MOLDEN-SHELL-HDR", "malformed GTO shell header")
                end
            end

      fun parseKeyVal (ln : string) : (string * string) option =
        case findSubstr (ln, "=") of
          NONE => NONE
        | SOME idx =>
            SOME (toLower (trim (String.substring (ln, 0, idx))),
                  trim (String.substring (ln, idx + 1, String.size ln - idx - 1)))

      fun processLines [] = ()
        | processLines (ln :: rest) =
            let val t = trim ln
            in
              if t = "" then
                processLines rest
              else if isHeader t then
                (switchSection t;
                 if !curSec = SecGto then processLines (parseGtoBlock rest)
                 else processLines rest)
              else
                case !curSec of
                  SecGto =>
                    processLines (parseGtoBlock (ln :: rest))
                | SecAtoms isAngs =>
                    (case splitFields t of
                       [sym, _, zStr, xs, ys, zs] =>
                         let
                           val () =
                             if !atomCountRef + 1 > #maxAtoms lim then
                               ChemError.fail (ChemError.LimitExceeded, "MOLDEN-ATOMS",
                                 "atom count exceeds maxAtoms")
                             else ()
                           val z = parseIntStrict (zStr, "Molden atomic number")
                           val scale = if isAngs then angToBohr else 1.0
                           val pos = G3.pt3 (
                             parseRealStrict (xs, "Molden x") * scale,
                             parseRealStrict (ys, "Molden y") * scale,
                             parseRealStrict (zs, "Molden z") * scale
                           )
                         in
                           atomsRef := {symbol = sym, atomicNum = z, pos = pos} :: !atomsRef;
                           atomCountRef := !atomCountRef + 1;
                           processLines rest
                         end
                     | _ => ChemError.fail (ChemError.Format, "MOLDEN-ATOM", "malformed [Atoms] line"))
                | SecMo =>
                    (case parseKeyVal t of
                       SOME (k, v) =>
                         (if k = "sym" then
                            (if !moHasData andalso not (List.null (!moCoeffs)) then flushMo () else ();
                             moHasData := true;
                             moSym := v)
                          else if k = "ene" then
                            (if !moHasData andalso not (List.null (!moCoeffs)) then flushMo () else ();
                             moHasData := true;
                             moEne := parseRealStrict (v, "Molden MO energy"))
                          else if k = "spin" then
                            (moHasData := true; moSpin := v)
                          else if k = "occup" then
                            (moHasData := true; moOcc := parseRealStrict (v, "Molden MO occup"))
                          else ();
                          processLines rest)
                     | NONE =>
                         (case splitFields t of
                            [idxStr, cStr] =>
                              let
                                val idxInf = parseIntInfStrict (idxStr, "Molden AO idx")
                                val () =
                                  if IntInf.> (idxInf, maxAoLimit) then
                                    ChemError.fail (ChemError.LimitExceeded, "MOLDEN-MO-LIMIT",
                                      "MO AO index " ^ IntInf.toString idxInf
                                      ^ " exceeds limit " ^ IntInf.toString maxAoLimit)
                                  else ()
                                val idx = parseIntStrict (idxStr, "Molden AO idx")
                              in
                                moHasData := true;
                                moCoeffs := (idx, parseRealStrict (cStr, "Molden MO coeff")) :: !moCoeffs;
                                processLines rest
                              end
                          | _ => processLines rest))
                | SecFreq =>
                    (freqsRef := parseRealStrict (t, "Molden frequency") :: !freqsRef;
                     processLines rest)
                | SecFrNormCoord =>
                    let val tl = toLower t
                    in
                      if containsSubstr (tl, "vibration") then
                        (flushMode (); inMode := true; processLines rest)
                      else
                        case splitFields t of
                          [dx, dy, dz] =>
                            (modeVecs := G3.vec3 (parseRealStrict (dx, "mode dx"),
                                                  parseRealStrict (dy, "mode dy"),
                                                  parseRealStrict (dz, "mode dz")) :: !modeVecs;
                             processLines rest)
                        | _ => processLines rest
                    end
                | SecFrCoord =>
                    (* If [Atoms] was omitted, populate atoms from [FR-COORD] (already in Bohr) *)
                    (if not (!hasAtomsSection) then
                       case splitFields t of
                         [sym, xs, ys, zs] =>
                           let
                             val () =
                               if !frAtomCountRef + 1 > #maxAtoms lim then
                                 ChemError.fail (ChemError.LimitExceeded, "MOLDEN-FRCOORD-ATOMS",
                                   "FR-COORD atom count exceeds maxAtoms")
                               else ()
                             val z = case ChemElement.bySymbol sym of SOME e => #atomicNum e | NONE => 0
                             val pos = G3.pt3 (parseRealStrict (xs, "fr x"),
                                               parseRealStrict (ys, "fr y"),
                                               parseRealStrict (zs, "fr z"))
                           in
                             atomsRef := {symbol = sym, atomicNum = z, pos = pos} :: !atomsRef;
                             frAtomCountRef := !frAtomCountRef + 1
                           end
                       | _ => ()
                     else ();
                     processLines rest)
                | _ => processLines rest
            end

      val () = processLines lines
      val () = if !curSec = SecMo then flushMo () else ()
      val () = if !curSec = SecFrNormCoord then flushMode () else ()
    in
      {
        atoms = Vector.fromList (List.rev (!atomsRef)),
        spherical = {d = !sphD, f = !sphF, g = !sphG},
        shells = List.rev (!shellsRef),
        mos = List.rev (!mosRef),
        vibFreqs = List.rev (!freqsRef),
        vibModes = List.rev (!modesRef)
      }
    end

  fun parseMolden (s : string) : molden_doc =
    parseMoldenWith ChemLimits.defaults s

  fun toMolden (doc : molden_doc) : string =
    let
      val acc = ref []
      fun emit s = acc := s :: !acc
      val () = emit "[Molden Format]\n"
      val atoms = #atoms doc
      val nAtoms = Vector.length atoms
      val () =
        if nAtoms > 0 then
          (emit "[Atoms] AU\n";
           Vector.appi (fn (i, a) =>
             emit (#symbol a ^ " " ^ Int.toString (i + 1) ^ " " ^ Int.toString (#atomicNum a) ^ " "
                   ^ fmtFix 8 (#x (#pos a)) ^ " "
                   ^ fmtFix 8 (#y (#pos a)) ^ " "
                   ^ fmtFix 8 (#z (#pos a)) ^ "\n")) atoms)
        else ()
      val sph = #spherical doc
      val () = if #d sph then emit "[5D]\n" else ()
      val () = if #f sph then emit "[7F]\n" else ()
      val () = if #g sph then emit "[9G]\n" else ()
      val shells = #shells doc
      fun kindStr k =
        case k of
          ShellS => "s"
        | ShellP => "p"
        | ShellD => "d"
        | ShellF => "f"
        | ShellG => "g"
      val () =
        if not (List.null shells) then
          let
            val () = emit "[GTO]\n"
            fun emitAtomShells aIdx =
              if aIdx >= nAtoms then ()
              else
                let val mine = List.filter (fn sh => #atomIdx sh = aIdx) shells
                in
                  if not (List.null mine) then
                    (emit (" " ^ Int.toString (aIdx + 1) ^ " 0\n");
                     List.app (fn sh =>
                       (emit (" " ^ kindStr (#kind sh) ^ " "
                              ^ Int.toString (List.length (#primitives sh)) ^ " 1.00\n");
                        List.app (fn pr =>
                          emit ("  " ^ fmtSci (#alpha pr) ^ " " ^ fmtSci (#coeff pr) ^ "\n")) (#primitives sh))) mine;
                     emit "\n")
                  else ();
                  emitAtomShells (aIdx + 1)
                end
          in
            emitAtomShells 0
          end
        else ()
      val mos = #mos doc
      val () =
        if not (List.null mos) then
          (emit "[MO]\n";
           List.app (fn mo =>
             (emit (" Sym= " ^ (if #symmetry mo = "" then "1a" else #symmetry mo) ^ "\n");
              emit (" Ene= " ^ fmtFix 8 (#energy mo) ^ "\n");
              emit (" Spin= " ^ (if #spin mo = "" then "Alpha" else #spin mo) ^ "\n");
              emit (" Occup= " ^ fmtFix 6 (#occupation mo) ^ "\n");
              Vector.appi (fn (i, c) =>
                emit (" " ^ padLeft (4, Int.toString (i + 1)) ^ " " ^ fmtSci c ^ "\n")) (#coeffs mo))) mos)
        else ()
      val freqs = #vibFreqs doc
      val () =
        if not (List.null freqs) then
          (emit "[FREQ]\n";
           List.app (fn f => emit (" " ^ fmtFix 4 f ^ "\n")) freqs)
        else ()
      val modes = #vibModes doc
      val () =
        if not (List.null modes) then
          (if nAtoms > 0 then
             (emit "[FR-COORD]\n";
              Vector.app (fn a =>
                emit (" " ^ #symbol a ^ " " ^ fmtFix 8 (#x (#pos a)) ^ " "
                      ^ fmtFix 8 (#y (#pos a)) ^ " " ^ fmtFix 8 (#z (#pos a)) ^ "\n")) atoms)
           else ();
           emit "[FR-NORM-COORD]\n";
           List.app (fn (idx, vecs) =>
             (emit (" vibration " ^ Int.toString (idx + 1) ^ "\n");
              Vector.app (fn v =>
                emit (" " ^ fmtFix 6 (#dx v) ^ " " ^ fmtFix 6 (#dy v) ^ " " ^ fmtFix 6 (#dz v) ^ "\n")) vecs))
             (List.tabulate (List.length modes, fn i => (i, List.nth (modes, i)))))
        else ()
    in
      String.concat (List.rev (!acc))
    end

  fun evaluateMoOnGrid {origin : G3.point3, counts = (nx, ny, nz), axes = (ax, ay, az),
                        limits : ChemLimits.limits}
                       (doc : molden_doc) (moIdx : int) : cube_grid =
    let
      val (nx, ny, nz) = checkGridBounds (limits, IntInf.fromInt nx, IntInf.fromInt ny, IntInf.fromInt nz)
      val mos = #mos doc
      val numMos = List.length mos
      val () =
        if moIdx < 0 orelse moIdx >= numMos then
          ChemError.fail (ChemError.Format, "MOLDEN-MO-IDX",
            "MO index " ^ Int.toString moIdx ^ " out of bounds 0.." ^ Int.toString (numMos - 1))
        else ()
      val mo = List.nth (mos, moIdx)
      val sph = #spherical doc
      val shells = #shells doc
      val nAo = totalAoCount sph shells
      val coeffs = #coeffs mo
      val () =
        if Vector.length coeffs < nAo then
          ChemError.fail (ChemError.Format, "MOLDEN-COEFF-LEN",
            "MO coefficient vector shorter than AO basis count")
        else ()
      val atoms = #atoms doc
      val nAtoms = Vector.length atoms

      (* Precompute primitive normalization factors N_{L,0,0}(alpha) for each shell *)
      fun doubleFactOdd L =
        if L <= 0 then 1.0
        else Real.fromInt (2 * L - 1) * doubleFactOdd (L - 1)

      fun shellAngL k =
        case k of
          ShellS => 0
        | ShellP => 1
        | ShellD => 2
        | ShellF => 3
        | ShellG => 4

      val norm2OverPi34 = Math.pow (2.0 / piVal, 0.75)

      val compiledShells =
        List.foldl (fn (sh, (aoOff, acc)) =>
          let
            val aIdx = #atomIdx sh
            val () =
              if aIdx < 0 orelse aIdx >= nAtoms then
                ChemError.fail (ChemError.Format, "MOLDEN-ATOM-IDX", "shell atomIdx out of range")
              else ()
            val k = #kind sh
            val L = shellAngL k
            val dfL = Math.sqrt (doubleFactOdd L)
            val prims =
              List.map (fn {alpha, coeff} =>
                let
                  val a = if alpha > 0.0 then alpha else 0.0
                  val n0 = norm2OverPi34 * Math.pow (a, 0.75) * Math.pow (4.0 * a, 0.5 * Real.fromInt L) / dfL
                in
                  (a, coeff * n0)
                end) (#primitives sh)
            val cnt = shellBasisCount sph k
          in
            (aoOff + cnt, (aIdx, #pos (Vector.sub (atoms, aIdx)), k, aoOff, prims) :: acc)
          end) (0, []) shells
      val shellList = List.rev (#2 compiledShells)

      (* Angular basis ratios and real spherical harmonic constants *)
      val s3 = Math.sqrt 3.0
      val s5 = Math.sqrt 5.0
      val s7 = Math.sqrt 7.0
      val s15 = Math.sqrt 15.0
      val s35 = Math.sqrt 35.0
      val s35o3 = Math.sqrt (35.0 / 3.0)
      val s3o8 = Math.sqrt (3.0 / 8.0)
      val s5o8 = Math.sqrt (5.0 / 8.0)
      val s35o8 = Math.sqrt (35.0 / 8.0)

      fun evalShellContrib (k, aoOff, dx, dy, dz, r2, radial) : real =
        let
          fun c j = Vector.sub (coeffs, aoOff + j)
        in
          case k of
            ShellS => c 0 * radial
          | ShellP => radial * (c 0 * dx + c 1 * dy + c 2 * dz)
          | ShellD =>
              let
                val x2 = dx * dx
                val y2 = dy * dy
                val z2 = dz * dz
                val ang =
                  if #d sph then
                    c 0 * (0.5 * (2.0 * z2 - x2 - y2))
                    + c 1 * (s3 * dx * dz)
                    + c 2 * (s3 * dy * dz)
                    + c 3 * (0.5 * s3 * (x2 - y2))
                    + c 4 * (s3 * dx * dy)
                  else
                    c 0 * x2
                    + c 1 * y2
                    + c 2 * z2
                    + c 3 * (s3 * dx * dy)
                    + c 4 * (s3 * dx * dz)
                    + c 5 * (s3 * dy * dz)
              in
                radial * ang
              end
          | ShellF =>
              let
                val x2 = dx * dx
                val y2 = dy * dy
                val z2 = dz * dz
                val ang =
                  if #f sph then
                    c 0 * (0.5 * dz * (2.0 * z2 - 3.0 * x2 - 3.0 * y2))
                    + c 1 * (s3o8 * dx * (4.0 * z2 - x2 - y2))
                    + c 2 * (s3o8 * dy * (4.0 * z2 - x2 - y2))
                    + c 3 * (0.5 * s15 * dz * (x2 - y2))
                    + c 4 * (s15 * dx * dy * dz)
                    + c 5 * (s5o8 * dx * (x2 - 3.0 * y2))
                    + c 6 * (s5o8 * dy * (3.0 * x2 - y2))
                  else
                    c 0 * (dx * x2)
                    + c 1 * (dy * y2)
                    + c 2 * (dz * z2)
                    + c 3 * (s5 * dx * y2)
                    + c 4 * (s5 * x2 * dy)
                    + c 5 * (s5 * x2 * dz)
                    + c 6 * (s5 * dx * z2)
                    + c 7 * (s5 * dy * z2)
                    + c 8 * (s5 * y2 * dz)
                    + c 9 * (s15 * dx * dy * dz)
              in
                radial * ang
              end
          | ShellG =>
              let
                val x2 = dx * dx
                val y2 = dy * dy
                val z2 = dz * dz
                val ang =
                  if #g sph then
                    let
                      val x4 = x2 * x2
                      val y4 = y2 * y2
                      val z4 = z2 * z2
                      val r4 = r2 * r2
                    in
                      c 0 * (0.125 * (35.0 * z4 - 30.0 * z2 * r2 + 3.0 * r4))
                      + c 1 * (s5o8 * dx * dz * (7.0 * z2 - 3.0 * r2))
                      + c 2 * (s5o8 * dy * dz * (7.0 * z2 - 3.0 * r2))
                      + c 3 * (0.25 * s5 * (x2 - y2) * (7.0 * z2 - r2))
                      + c 4 * (0.5 * s5 * dx * dy * (7.0 * z2 - r2))
                      + c 5 * (s35o8 * dx * dz * (x2 - 3.0 * y2))
                      + c 6 * (s35o8 * dy * dz * (3.0 * x2 - y2))
                      + c 7 * (0.125 * s35 * (x4 - 6.0 * x2 * y2 + y4))
                      + c 8 * (0.5 * s35 * dx * dy * (x2 - y2))
                    end
                  else
                    c 0 * (x2 * x2)
                    + c 1 * (y2 * y2)
                    + c 2 * (z2 * z2)
                    + c 3 * (s7 * x2 * dx * dy)
                    + c 4 * (s7 * x2 * dx * dz)
                    + c 5 * (s7 * dx * y2 * dy)
                    + c 6 * (s7 * y2 * dy * dz)
                    + c 7 * (s7 * dx * z2 * dz)
                    + c 8 * (s7 * dy * z2 * dz)
                    + c 9 * (s35o3 * x2 * y2)
                    + c 10 * (s35o3 * x2 * z2)
                    + c 11 * (s35o3 * y2 * z2)
                    + c 12 * (s35 * x2 * dy * dz)
                    + c 13 * (s35 * dx * y2 * dz)
                    + c 14 * (s35 * dx * dy * z2)
              in
                radial * ang
              end
        end

      val totalPts = nx * ny * nz
      val outArr = Array.array (totalPts, 0.0)

      fun evalPoint (x, y, z) =
        List.foldl (fn ((_, cen, k, aoOff, prims), sum) =>
          let
            val dx = x - #x cen
            val dy = y - #y cen
            val dz = z - #z cen
            val r2 = dx * dx + dy * dy + dz * dz
            val radial =
              List.foldl (fn ((a, cw), rs) =>
                let val arg = ~a * r2
                in if arg < ~80.0 then rs else rs + cw * Math.exp arg
                end) 0.0 prims
          in
            if Real.abs radial <= 1.0e~30 then sum
            else sum + evalShellContrib (k, aoOff, dx, dy, dz, r2, radial)
          end) 0.0 shellList

      fun loopX ix =
        if ix >= nx then ()
        else
          let
            val fx = Real.fromInt ix
            fun loopY iy =
              if iy >= ny then ()
              else
                let
                  val fy = Real.fromInt iy
                  val base = (ix * ny + iy) * nz
                  fun loopZ iz =
                    if iz >= nz then ()
                    else
                      let
                        val fz = Real.fromInt iz
                        val x = #x origin + fx * #dx ax + fy * #dx ay + fz * #dx az
                        val y = #y origin + fx * #dy ax + fy * #dy ay + fz * #dy az
                        val z = #z origin + fx * #dz ax + fy * #dz ay + fz * #dz az
                      in
                        Array.update (outArr, base + iz, evalPoint (x, y, z));
                        loopZ (iz + 1)
                      end
                in
                  loopZ 0;
                  loopY (iy + 1)
                end
          in
            loopY 0;
            loopX (ix + 1)
          end
      val () = loopX 0
    in
      {
        title = "MO " ^ Int.toString (moIdx + 1) ^ " (" ^ #symmetry mo ^ ")",
        comment = "Energy=" ^ fmtFix 6 (#energy mo) ^ " Eh Occup=" ^ fmtFix 2 (#occupation mo),
        origin = origin,
        counts = (nx, ny, nz),
        axes = (ax, ay, az),
        atomicNums = Vector.tabulate (nAtoms, fn i => #atomicNum (Vector.sub (atoms, i))),
        charges = Vector.tabulate (nAtoms, fn i => Real.fromInt (#atomicNum (Vector.sub (atoms, i)))),
        coords = Vector.tabulate (nAtoms, fn i => #pos (Vector.sub (atoms, i))),
        values = Array.vector outArr
      }
    end

  (* ---- Quantum Chemistry Log Parsers (ORCA / Gaussian / Psi4) ---- *)

  type qc_result = {
    program : string,
    coords : G3.point3 vector,
    atomicNums : int vector,
    scfEnergies : real list,
    moEnergies : real vector,
    homoIndex : int option,
    mulCharges : real vector option,
    lowdinCharges : real vector option,
    dipole : G3.vec3 option,
    vibFreqs : real vector,
    basisCount : int,
    converged : bool
  }

  fun symbolToZ (sym : string) : int =
    case ChemElement.bySymbol sym of
      SOME el => #atomicNum el
    | NONE =>
        let
          val n = String.size sym
          fun stripDigits i =
            if i >= n then i
            else if Char.isAlpha (String.sub (sym, i)) then stripDigits (i + 1)
            else i
          val prefix = String.substring (sym, 0, stripDigits 0)
        in
          case ChemElement.bySymbol prefix of
            SOME el => #atomicNum el
          | NONE => 0
        end

  fun parseOrcaLogWith (lim : ChemLimits.limits) (s : string) : qc_result =
    let
      val coordsRef : G3.point3 list ref = ref []
      val zRef : int list ref = ref []
      val curCoords : G3.point3 list ref = ref []
      val curZs : int list ref = ref []
      val inCoords = ref false
      val coordDashCount = ref 0

      val scfList : real list ref = ref []
      val basisCnt = ref 0

      val moList : real list ref = ref []
      val homoRef : int option ref = ref NONE
      val curMos : real list ref = ref []
      val curHomo : int option ref = ref NONE
      val inOrb = ref false
      val orbSkipHeader = ref 0

      val mulRef : real list option ref = ref NONE
      val curMul : real list ref = ref []
      val inMul = ref false

      val lowRef : real list option ref = ref NONE
      val curLow : real list ref = ref []
      val inLow = ref false

      val dipoleRef : G3.vec3 option ref = ref NONE
      val vibsRef : real list ref = ref []
      val inVib = ref false

      val seenScfConv = ref false
      val seenTermNorm = ref false
      val seenNotConv = ref false

      fun checkAtomLimit cnt =
        if cnt > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "ORCA-ATOMS",
            "ORCA atom count exceeds maxAtoms")
        else ()

      fun processLine (ln : string) : unit =
        let val t = trim ln
        in
          if !inCoords then
            if containsSubstr (t, "---") then
              (coordDashCount := !coordDashCount + 1;
               if !coordDashCount >= 2 then
                 (inCoords := false;
                  if not (List.null (!curCoords)) then
                    (coordsRef := List.rev (!curCoords); zRef := List.rev (!curZs))
                  else ())
               else ())
            else if t = "" then
              (inCoords := false;
               if not (List.null (!curCoords)) then
                 (coordsRef := List.rev (!curCoords); zRef := List.rev (!curZs))
               else ())
            else
              case splitFields t of
                [sym, xs, ys, zs] =>
                  (case (parseRealOpt xs, parseRealOpt ys, parseRealOpt zs) of
                     (SOME x, SOME y, SOME z) =>
                       (checkAtomLimit (List.length (!curCoords) + 1);
                        curCoords := G3.pt3 (x, y, z) :: !curCoords;
                        curZs := symbolToZ sym :: !curZs)
                   | _ => ())
              | _ => ()
          else if !inOrb then
            if t = "" orelse containsSubstr (t, "SPIN DOWN") orelse containsSubstr (t, "Total") then
              (inOrb := false;
               if not (List.null (!curMos)) then
                 (moList := List.rev (!curMos); homoRef := !curHomo)
               else ())
            else if !orbSkipHeader > 0 then
              orbSkipHeader := !orbSkipHeader - 1
            else if containsSubstr (t, "---") orelse containsSubstr (t, "OCC") then
              ()
            else
              case splitFields t of
                _ :: occS :: ehS :: _ =>
                  (case (parseRealOpt occS, parseRealOpt ehS) of
                     (SOME occ, SOME eh) =>
                       let val idx = List.length (!curMos)
                       in
                         curMos := eh :: !curMos;
                         if occ > 0.01 then curHomo := SOME idx else ()
                       end
                   | _ => (inOrb := false;
                           if not (List.null (!curMos)) then
                             (moList := List.rev (!curMos); homoRef := !curHomo)
                           else ()))
              | _ => ()
          else if !inMul then
            if t = "" orelse containsSubstr (t, "Sum of atomic charges") then
              (inMul := false;
               if not (List.null (!curMul)) then mulRef := SOME (List.rev (!curMul)) else ())
            else if containsSubstr (t, "---") then ()
            else
              case List.rev (splitFields t) of
                qS :: _ =>
                  (case parseRealOpt qS of
                     SOME q => curMul := q :: !curMul
                   | NONE => ())
              | _ => ()
          else if !inLow then
            if t = "" orelse containsSubstr (t, "Sum of") then
              (inLow := false;
               if not (List.null (!curLow)) then lowRef := SOME (List.rev (!curLow)) else ())
            else if containsSubstr (t, "---") then ()
            else
              case List.rev (splitFields t) of
                qS :: _ =>
                  (case parseRealOpt qS of
                     SOME q => curLow := q :: !curLow
                   | NONE => ())
              | _ => ()
          else if !inVib then
            if t = "" then inVib := false
            else if containsSubstr (t, "---") then ()
            else if containsSubstr (t, "cm**-1") then
              let
                val fs = splitFields t
                fun findBeforeCm [] = NONE
                  | findBeforeCm (x :: "cm**-1" :: _) = parseRealOpt x
                  | findBeforeCm (_ :: xs) = findBeforeCm xs
              in
                case findBeforeCm fs of
                  SOME f => if Real.abs f > 1.0e~3 then vibsRef := f :: !vibsRef else ()
                | NONE => ()
              end
            else ()
          else
            if containsSubstr (t, "CARTESIAN COORDINATES (ANGSTROEM)") then
              (inCoords := true; coordDashCount := 0; curCoords := []; curZs := [])
            else if containsSubstr (t, "Number of basis functions") orelse containsSubstr (t, "Basis Dimension") then
              (case List.rev (splitFields t) of
                 nS :: _ =>
                   (case Int.fromString nS of
                      SOME nb => basisCnt := nb
                    | NONE => ())
               | _ => ())
            else if containsSubstr (t, "FINAL SINGLE POINT ENERGY") then
              (case List.rev (splitFields t) of
                 eS :: _ =>
                   (case parseRealOpt eS of
                      SOME e => scfList := e :: !scfList
                    | NONE => ())
               | _ => ())
            else if containsSubstr (t, "ORBITAL ENERGIES") then
              (inOrb := true; orbSkipHeader := 2; curMos := []; curHomo := NONE)
            else if containsSubstr (t, "MULLIKEN ATOMIC CHARGES") then
              (inMul := true; curMul := [])
            else if containsSubstr (t, "LOEWDIN ATOMIC CHARGES") then
              (inLow := true; curLow := [])
            else if containsSubstr (t, "Total Dipole Moment") then
              (case findSubstr (t, ":") of
                 SOME idx =>
                   (case splitFields (String.substring (t, idx + 1, String.size t - idx - 1)) of
                      [dxS, dyS, dzS] =>
                        (case (parseRealOpt dxS, parseRealOpt dyS, parseRealOpt dzS) of
                           (SOME dx, SOME dy, SOME dz) =>
                             dipoleRef := SOME (G3.vec3 (dx * auToDebye, dy * auToDebye, dz * auToDebye))
                         | _ => ())
                    | _ => ())
               | NONE => ())
            else if containsSubstr (t, "VIBRATIONAL FREQUENCIES") then
              (inVib := true; vibsRef := [])
            else if containsSubstr (t, "SCF CONVERGED AFTER") orelse containsSubstr (t, "HURRAY")
                    orelse containsSubstr (t, "THE OPTIMIZATION HAS CONVERGED") then
              seenScfConv := true
            else if containsSubstr (t, "ORCA TERMINATED NORMALLY") then
              seenTermNorm := true
            else if containsSubstr (t, "SCF NOT CONVERGED") orelse containsSubstr (t, "error termination") then
              seenNotConv := true
            else ()
        end

      val () = eachLineFromByteSource lim (stringByteSource s) processLine
      val () = if !inCoords andalso not (List.null (!curCoords)) then
                 (coordsRef := List.rev (!curCoords); zRef := List.rev (!curZs))
               else ()
      val () = if !inOrb andalso not (List.null (!curMos)) then
                 (moList := List.rev (!curMos); homoRef := !curHomo)
               else ()
      val () = if !inMul andalso not (List.null (!curMul)) then mulRef := SOME (List.rev (!curMul)) else ()
      val () = if !inLow andalso not (List.null (!curLow)) then lowRef := SOME (List.rev (!curLow)) else ()
    in
      {
        program = "ORCA",
        coords = Vector.fromList (!coordsRef),
        atomicNums = Vector.fromList (!zRef),
        scfEnergies = List.rev (!scfList),
        moEnergies = Vector.fromList (!moList),
        homoIndex = !homoRef,
        mulCharges = Option.map Vector.fromList (!mulRef),
        lowdinCharges = Option.map Vector.fromList (!lowRef),
        dipole = !dipoleRef,
        vibFreqs = Vector.fromList (List.rev (!vibsRef)),
        basisCount = !basisCnt,
        converged = (not (!seenNotConv)) andalso (!seenTermNorm orelse !seenScfConv)
      }
    end

  fun parseOrcaLog (s : string) : qc_result =
    parseOrcaLogWith ChemLimits.defaults s

  fun parseGaussianLogWith (lim : ChemLimits.limits) (s : string) : qc_result =
    let
      val coordsRef : G3.point3 list ref = ref []
      val zRef : int list ref = ref []
      val curCoords : G3.point3 list ref = ref []
      val curZs : int list ref = ref []
      val inOrient = ref false
      val orientDashes = ref 0

      val scfList : real list ref = ref []
      val basisCnt = ref 0

      val moOcc : real list ref = ref []
      val moVirt : real list ref = ref []
      val lastWasVirt = ref false

      val mulRef : real list option ref = ref NONE
      val curMul : real list ref = ref []
      val inMul = ref false
      val mulSkip = ref 0

      val dipoleRef : G3.vec3 option ref = ref NONE
      val expectDipoleVec = ref false

      val vibsRef : real list ref = ref []

      val seenNormTerm = ref false
      val seenScfDone = ref false
      val seenFail = ref false

      fun splitNegNumbers (tok : string) : string list =
        let
          val n = String.size tok
          fun go (i, start, acc) =
            if i >= n then List.rev (String.substring (tok, start, n - start) :: acc)
            else
              let
                val c = String.sub (tok, i)
                val prev = if i > 0 then String.sub (tok, i - 1) else #" "
                val isExp = prev = #"E" orelse prev = #"e" orelse prev = #"D" orelse prev = #"d"
              in
                if i > start andalso c = #"-" andalso not isExp then
                  go (i + 1, i, String.substring (tok, start, i - start) :: acc)
                else
                  go (i + 1, start, acc)
              end
        in
          go (0, 0, [])
        end

      fun parseEigTokens (toks : string list) : real list =
        List.mapPartial parseRealOpt (List.concat (List.map splitNegNumbers toks))

      fun processLine (ln : string) : unit =
        let val t = trim ln
        in
          if !expectDipoleVec then
            (expectDipoleVec := false;
             let
               val fs = splitFields t
               fun extractDip [] acc = acc
                 | extractDip ("X=" :: xS :: rest) (_, y, z) = extractDip rest (parseRealOpt xS, y, z)
                 | extractDip ("Y=" :: yS :: rest) (x, _, z) = extractDip rest (x, parseRealOpt yS, z)
                 | extractDip ("Z=" :: zS :: rest) (x, y, _) = extractDip rest (x, y, parseRealOpt zS)
                 | extractDip (_ :: rest) acc = extractDip rest acc
             in
               case extractDip fs (NONE, NONE, NONE) of
                 (SOME dx, SOME dy, SOME dz) => dipoleRef := SOME (G3.vec3 (dx, dy, dz))
               | _ => ()
             end)
          else if !inOrient then
            if containsSubstr (t, "---") then
              (orientDashes := !orientDashes + 1;
               if !orientDashes >= 3 then
                 (inOrient := false;
                  if not (List.null (!curCoords)) then
                    (coordsRef := List.rev (!curCoords); zRef := List.rev (!curZs))
                  else ())
               else ())
            else if !orientDashes = 2 then
              case splitFields t of
                [_, zStr, _, xs, ys, zs] =>
                  (case (Int.fromString zStr, parseRealOpt xs, parseRealOpt ys, parseRealOpt zs) of
                     (SOME z, SOME x, SOME y, SOME zp) =>
                       (if List.length (!curCoords) + 1 > #maxAtoms lim then
                          ChemError.fail (ChemError.LimitExceeded, "GAUSS-ATOMS",
                            "Gaussian atom count exceeds maxAtoms")
                        else ();
                        curZs := z :: !curZs;
                        curCoords := G3.pt3 (x, y, zp) :: !curCoords)
                   | _ => ())
              | _ => ()
            else ()
          else if !inMul then
            if !mulSkip > 0 then mulSkip := !mulSkip - 1
            else if t = "" orelse containsSubstr (t, "Sum of Mulliken") then
              (inMul := false;
               if not (List.null (!curMul)) then mulRef := SOME (List.rev (!curMul)) else ())
            else
              case splitFields t of
                [_, _, qS] =>
                  (case parseRealOpt qS of
                     SOME q => curMul := q :: !curMul
                   | NONE => ())
              | _ => ()
          else
            if containsSubstr (t, "Standard orientation:") orelse containsSubstr (t, "Input orientation:") then
              (inOrient := true; orientDashes := 0; curCoords := []; curZs := [])
            else if containsSubstr (t, "basis functions,") then
              (case splitFields t of
                 nbS :: "basis" :: _ =>
                   (case Int.fromString nbS of SOME nb => basisCnt := nb | NONE => ())
               | _ => ())
            else if containsSubstr (t, "NBasis=") then
              (case findSubstr (t, "NBasis=") of
                 SOME idx =>
                   (case splitFields (String.substring (t, idx + 7, String.size t - idx - 7)) of
                      nbS :: _ =>
                        (case Int.fromString nbS of SOME nb => basisCnt := nb | NONE => ())
                    | _ => ())
               | NONE => ())
            else if containsSubstr (t, "SCF Done:") then
              (seenScfDone := true;
               case findSubstr (t, "=") of
                 SOME idx =>
                   (case splitFields (String.substring (t, idx + 1, String.size t - idx - 1)) of
                      eS :: _ =>
                        (case parseRealOpt eS of
                           SOME e => scfList := e :: !scfList
                         | NONE => ())
                    | _ => ())
               | NONE => ())
            else if containsSubstr (t, "Alpha  occ. eigenvalues --") then
              (if !lastWasVirt then (moOcc := []; moVirt := []; lastWasVirt := false) else ();
               case findSubstr (t, "--") of
                 SOME idx =>
                   let val vals = parseEigTokens (splitFields (String.substring (t, idx + 2, String.size t - idx - 2)))
                   in moOcc := List.revAppend (vals, !moOcc)
                   end
               | NONE => ())
            else if containsSubstr (t, "Alpha virt. eigenvalues --") then
              (lastWasVirt := true;
               case findSubstr (t, "--") of
                 SOME idx =>
                   let val vals = parseEigTokens (splitFields (String.substring (t, idx + 2, String.size t - idx - 2)))
                   in moVirt := List.revAppend (vals, !moVirt)
                   end
               | NONE => ())
            else if containsSubstr (t, "Mulliken charges:") orelse containsSubstr (t, "Mulliken atomic charges:") then
              (inMul := true; mulSkip := 1; curMul := [])
            else if containsSubstr (t, "Dipole moment (field-independent basis, Debye):") then
              expectDipoleVec := true
            else if containsSubstr (t, "Frequencies --") then
              (case findSubstr (t, "--") of
                 SOME idx =>
                   let val fs = List.mapPartial parseRealOpt (splitFields (String.substring (t, idx + 2, String.size t - idx - 2)))
                   in vibsRef := List.revAppend (fs, !vibsRef)
                   end
               | NONE => ())
            else if containsSubstr (t, "Normal termination of Gaussian") then
              seenNormTerm := true
            else if containsSubstr (t, "Convergence failure") orelse containsSubstr (t, "Error termination") then
              seenFail := true
            else ()
        end

      val () = eachLineFromByteSource lim (stringByteSource s) processLine
      val occs = List.rev (!moOcc)
      val virts = List.rev (!moVirt)
      val numOcc = List.length occs
      val homoIdx = if numOcc > 0 then SOME (numOcc - 1) else NONE
    in
      {
        program = "Gaussian",
        coords = Vector.fromList (!coordsRef),
        atomicNums = Vector.fromList (!zRef),
        scfEnergies = List.rev (!scfList),
        moEnergies = Vector.fromList (occs @ virts),
        homoIndex = homoIdx,
        mulCharges = Option.map Vector.fromList (!mulRef),
        lowdinCharges = NONE,
        dipole = !dipoleRef,
        vibFreqs = Vector.fromList (List.rev (!vibsRef)),
        basisCount = !basisCnt,
        converged = (not (!seenFail)) andalso (!seenNormTerm orelse !seenScfDone)
      }
    end

  fun parseGaussianLog (s : string) : qc_result =
    parseGaussianLogWith ChemLimits.defaults s

  fun parsePsi4LogWith (lim : ChemLimits.limits) (s : string) : qc_result =
    let
      val coordsRef : G3.point3 list ref = ref []
      val zRef : int list ref = ref []
      val curCoords : G3.point3 list ref = ref []
      val curZs : int list ref = ref []
      val inGeom = ref false
      val geomUnitScale = ref 1.0

      val scfList : real list ref = ref []
      val basisCnt = ref 0

      val orbOccList : real list ref = ref []
      val orbVirtList : real list ref = ref []
      val orbSection = ref 0 (* 0 = none, 1 = occ, 2 = virt *)

      val mulRef : real list option ref = ref NONE
      val curMul : real list ref = ref []
      val inMul = ref false

      val lowRef : real list option ref = ref NONE
      val curLow : real list ref = ref []
      val inLow = ref false

      val dipoleRef : G3.vec3 option ref = ref NONE
      val expectDipole = ref false

      val vibsRef : real list ref = ref []
      val seenSuccess = ref false
      val seenFinalEnergy = ref false
      val seenFail = ref false

      fun parseIrrepEnergies (toks : string list, acc : real list) : real list =
        case toks of
          _ :: eS :: rest =>
            (case parseRealOpt eS of
               SOME e => parseIrrepEnergies (rest, e :: acc)
             | NONE => parseIrrepEnergies (eS :: rest, acc))
        | _ => List.rev acc

      fun processLine (ln : string) : unit =
        let val t = trim ln
        in
          if !expectDipole then
            (if containsSubstr (t, "X:") andalso containsSubstr (t, "Y:") andalso containsSubstr (t, "Z:") then
               let
                 val fs = splitFields t
                 fun scanDip [] acc = acc
                   | scanDip ("X:" :: xS :: rest) (_, y, z) = scanDip rest (parseRealOpt xS, y, z)
                   | scanDip ("Y:" :: yS :: rest) (x, _, z) = scanDip rest (x, parseRealOpt yS, z)
                   | scanDip ("Z:" :: zS :: rest) (x, y, _) = scanDip rest (x, y, parseRealOpt zS)
                   | scanDip (_ :: rest) acc = scanDip rest acc
               in
                 (case scanDip fs (NONE, NONE, NONE) of
                    (SOME dx, SOME dy, SOME dz) => dipoleRef := SOME (G3.vec3 (dx, dy, dz))
                  | _ => ());
                 expectDipole := false
               end
             else if t = "" then () else expectDipole := false)
          else if !inGeom then
            if containsSubstr (t, "Center") orelse containsSubstr (t, "---") then ()
            else if t = "" then
              (inGeom := false;
               if not (List.null (!curCoords)) then
                 (coordsRef := List.rev (!curCoords); zRef := List.rev (!curZs))
               else ())
            else
              case splitFields t of
                sym :: xs :: ys :: zs :: _ =>
                  (case (parseRealOpt xs, parseRealOpt ys, parseRealOpt zs) of
                     (SOME x, SOME y, SOME zp) =>
                       (if List.length (!curCoords) + 1 > #maxAtoms lim then
                          ChemError.fail (ChemError.LimitExceeded, "PSI4-ATOMS",
                            "Psi4 atom count exceeds maxAtoms")
                        else ();
                        curZs := symbolToZ sym :: !curZs;
                        curCoords := G3.pt3 (x * !geomUnitScale, y * !geomUnitScale, zp * !geomUnitScale) :: !curCoords)
                   | _ =>
                       (inGeom := false;
                        if not (List.null (!curCoords)) then
                          (coordsRef := List.rev (!curCoords); zRef := List.rev (!curZs))
                        else ()))
              | _ => ()
          else if !orbSection <> 0 then
            if t = "" then
              if (!orbSection = 1 andalso List.null (!orbOccList))
                 orelse (!orbSection = 2 andalso List.null (!orbVirtList)) then ()
              else orbSection := 0
            else if containsSubstr (t, "Virtual:") orelse containsSubstr (t, "Alpha Virtual:") then
              (orbSection := 2; orbVirtList := [])
            else if containsSubstr (t, "Final Occupation") orelse containsSubstr (t, "---") then
              orbSection := 0
            else
              let val es = parseIrrepEnergies (splitFields t, [])
              in
                if !orbSection = 1 then orbOccList := List.revAppend (es, !orbOccList)
                else orbVirtList := List.revAppend (es, !orbVirtList)
              end
          else if !inMul then
            if t = "" then
              (if not (List.null (!curMul)) then
                 (inMul := false; mulRef := SOME (List.rev (!curMul)))
               else ())
            else if containsSubstr (t, "Center") orelse containsSubstr (t, "---") then ()
            else
              case List.rev (splitFields t) of
                qS :: _ =>
                  (case parseRealOpt qS of
                     SOME q => curMul := q :: !curMul
                   | NONE => inMul := false)
              | _ => ()
          else if !inLow then
            if t = "" then
              (if not (List.null (!curLow)) then
                 (inLow := false; lowRef := SOME (List.rev (!curLow)))
               else ())
            else if containsSubstr (t, "Center") orelse containsSubstr (t, "---") then ()
            else
              case List.rev (splitFields t) of
                qS :: _ =>
                  (case parseRealOpt qS of
                     SOME q => curLow := q :: !curLow
                   | NONE => inLow := false)
              | _ => ()
          else
            if containsSubstr (t, "Geometry (in Angstrom)") then
              (inGeom := true; geomUnitScale := 1.0; curCoords := []; curZs := [])
            else if containsSubstr (t, "Geometry (in Bohr)") then
              (inGeom := true; geomUnitScale := bohrToAng; curCoords := []; curZs := [])
            else if containsSubstr (t, "Number of basis functions") then
              (case List.rev (splitFields t) of
                 nbS :: _ =>
                   (case Int.fromString nbS of SOME nb => basisCnt := nb | NONE => ())
               | _ => ())
            else if containsSubstr (t, "Final Energy:") then
              (seenFinalEnergy := true;
               case findSubstr (t, "Final Energy:") of
                 SOME idx =>
                   (case splitFields (String.substring (t, idx + 13, String.size t - idx - 13)) of
                      eS :: _ =>
                        (case parseRealOpt eS of
                           SOME e => scfList := e :: !scfList
                         | NONE => ())
                    | _ => ())
               | NONE => ())
            else if containsSubstr (t, "Total Energy =") then
              (seenFinalEnergy := true;
               case findSubstr (t, "=") of
                 SOME idx =>
                   (case splitFields (String.substring (t, idx + 1, String.size t - idx - 1)) of
                      eS :: _ =>
                        (case parseRealOpt eS of
                           SOME e => scfList := e :: !scfList
                         | NONE => ())
                    | _ => ())
               | NONE => ())
            else if containsSubstr (t, "Doubly Occupied:") orelse containsSubstr (t, "Alpha Occupied:") then
              (orbSection := 1; orbOccList := [])
            else if containsSubstr (t, "Virtual:") orelse containsSubstr (t, "Alpha Virtual:") then
              (orbSection := 2; orbVirtList := [])
            else if containsSubstr (t, "Mulliken Charges:") then
              (inMul := true; curMul := [])
            else if containsSubstr (t, "Lowdin Charges:") then
              (inLow := true; curLow := [])
            else if containsSubstr (t, "Dipole Moment: [D]") then
              expectDipole := true
            else if containsSubstr (t, "Freq [cm^-1]") then
              (case findSubstr (t, "[cm^-1]") of
                 SOME idx =>
                   let val fs = List.mapPartial parseRealOpt (splitFields (String.substring (t, idx + 7, String.size t - idx - 7)))
                   in vibsRef := List.revAppend (fs, !vibsRef)
                   end
               | NONE => ())
            else if containsSubstr (t, "Psi4 exiting successfully") orelse containsSubstr (t, "Optimization is complete") then
              seenSuccess := true
            else if containsSubstr (t, "Failed to converge") then
              seenFail := true
            else ()
        end

      val () = eachLineFromByteSource lim (stringByteSource s) processLine
      val () = if !inGeom andalso not (List.null (!curCoords)) then
                 (coordsRef := List.rev (!curCoords); zRef := List.rev (!curZs))
               else ()
      val () = if !inMul andalso not (List.null (!curMul)) then mulRef := SOME (List.rev (!curMul)) else ()
      val () = if !inLow andalso not (List.null (!curLow)) then lowRef := SOME (List.rev (!curLow)) else ()
      val occs = ListSort.sort Real.compare (!orbOccList)
      val virts = ListSort.sort Real.compare (!orbVirtList)
      val nOcc = List.length occs
      val homoIdx = if nOcc > 0 then SOME (nOcc - 1) else NONE
    in
      {
        program = "Psi4",
        coords = Vector.fromList (!coordsRef),
        atomicNums = Vector.fromList (!zRef),
        scfEnergies = List.rev (!scfList),
        moEnergies = Vector.fromList (occs @ virts),
        homoIndex = homoIdx,
        mulCharges = Option.map Vector.fromList (!mulRef),
        lowdinCharges = Option.map Vector.fromList (!lowRef),
        dipole = !dipoleRef,
        vibFreqs = Vector.fromList (List.rev (!vibsRef)),
        basisCount = !basisCnt,
        converged = (not (!seenFail)) andalso (!seenSuccess orelse !seenFinalEnergy)
      }
    end

  fun parsePsi4Log (s : string) : qc_result =
    parsePsi4LogWith ChemLimits.defaults s

  fun parseQcLog (s : string) : qc_result =
    let
      val isOrca = ref false
      val isGauss = ref false
      val isPsi4 = ref false
      val lim = ChemLimits.defaults
      fun sniff (ln : string) =
        if !isOrca orelse !isGauss orelse !isPsi4 then ()
        else if containsSubstr (ln, "O   R   C   A")
                orelse containsSubstr (ln, "FINAL SINGLE POINT ENERGY")
                orelse containsSubstr (ln, "ORCA TERMINATED")
                orelse containsSubstr (ln, "CARTESIAN COORDINATES (ANGSTROEM)") then
          isOrca := true
        else if containsSubstr (ln, "Entering Gaussian System")
                orelse containsSubstr (ln, "Gaussian(R)")
                orelse containsSubstr (ln, "Standard orientation:")
                orelse containsSubstr (ln, "SCF Done:")
                orelse containsSubstr (ln, "Normal termination of Gaussian") then
          isGauss := true
        else if containsSubstr (ln, "Psi4")
                orelse containsSubstr (ln, "==> Geometry <==")
                orelse containsSubstr (ln, "Final Energy:")
                orelse containsSubstr (ln, "Geometry (in Angstrom)") then
          isPsi4 := true
        else ()
      val () = eachLineFromByteSource lim (stringByteSource s) sniff
    in
      if !isOrca then parseOrcaLogWith lim s
      else if !isGauss then parseGaussianLogWith lim s
      else if !isPsi4 then parsePsi4LogWith lim s
      else ChemError.fail (ChemError.Format, "QC-DETECT",
             "unable to detect ORCA, Gaussian, or Psi4 quantum chemistry log format")
    end

  (* ---- Huckel Molecular Orbital (HMO) Solver ---- *)

  type huckel_result = {
    piAtomIndices : int vector,
    energies : real vector,
    orbitals : real vector vector,
    totalPiEnergy : real,
    homoIndex : int option,
    lumoIndex : int option,
    charges : real vector,
    bondOrders : (int * int * real) list
  }

  fun huckelMo {alpha : real, beta : real} (rawMol : ChemMol.t) : huckel_result =
    let
      val () =
        if not (Real.isFinite alpha) orelse not (Real.isFinite beta) then
          ChemError.fail (ChemError.Format, "HMO-PARAM", "non-finite alpha or beta in huckelMo")
        else ()
      val mol =
        case ChemMol.sanitizeState rawMol of
          ChemMol.Sanitized _ => rawMol
        | ChemMol.Unsanitized => ChemPerceive.sanitize ChemPerceive.defaultOptions rawMol
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol

      fun isHalogen z = z = 9 orelse z = 17 orelse z = 35 orelse z = 53

      fun isBasePiAtom a =
        let val at = ChemMol.atom (mol, a)
        in
          #aromatic at
          orelse #hybridization at = ChemMol.Sp2
          orelse List.exists (fn (_, b) =>
            let val ord = #order (ChemMol.bond (mol, b))
            in ord = ChemMol.Double orelse ord = ChemMol.Aromatic
            end) (ChemMol.neighbors (mol, a))
        end

      val inPiMask = Array.tabulate (n, isBasePiAtom)

      (* Include conjugated halogen donors (F/Cl/Br/I) attached to an sp2/aromatic atom *)
      val () =
        let
          fun scanHal a =
            if a >= n then ()
            else
              (if not (Array.sub (inPiMask, a)) then
                 let
                   val at = ChemMol.atom (mol, a)
                   val z = #atomicNum at
                   val nbrs = ChemMol.neighbors (mol, a)
                 in
                   if isHalogen z andalso #formalCharge at = 0
                      andalso List.length nbrs = 1
                      andalso #explicitH at + #implicitH at = 0
                      andalso Array.sub (inPiMask, #1 (hd nbrs))
                   then Array.update (inPiMask, a, true)
                   else ()
                 end
               else ();
               scanHal (a + 1))
        in
          scanHal 0
        end

      val piAtomsDyn = DynArray.new (16, 0)
      val globalToLocal = Array.array (n, ~1)
      val () =
        let
          fun collect a =
            if a >= n then ()
            else
              (if Array.sub (inPiMask, a) then
                 let val lIdx = DynArray.length piAtomsDyn
                 in
                   Array.update (globalToLocal, a, lIdx);
                   DynArray.push (piAtomsDyn, a)
                 end
               else ();
               collect (a + 1))
        in
          collect 0
        end
      val numPi = DynArray.length piAtomsDyn
    in
      if numPi = 0 then
        {
          piAtomIndices = Vector.fromList [],
          energies = Vector.fromList [],
          orbitals = Vector.fromList [],
          totalPiEnergy = 0.0,
          homoIndex = NONE,
          lumoIndex = NONE,
          charges = Vector.fromList [],
          bondOrders = []
        }
      else
        let
          val piAtoms = DynArray.toVector piAtomsDyn

          (* Classify each pi atom's Streitwieser (h_X, piElectronContribution, kCategory) *)
          (* kCategory: 0 = C/sp2(1e), 1 = N(1e, pyridine), 2 = N(2e, pyrrole/amine),
                        3 = O(1e, carbonyl), 4 = O(2e, furan/OH), 5 = S(1e), 6 = S(2e),
                        7 = F, 8 = Cl, 9 = Br, 10 = I, 11 = B *)
          fun classifyPiAtom (a : int) : real * int * int =
            let
              val at = ChemMol.atom (mol, a)
              val z = #atomicNum at
              val q = #formalCharge at
              val nbrs = ChemMol.neighbors (mol, a)
              val hasDouble =
                List.exists (fn (_, b) => #order (ChemMol.bond (mol, b)) = ChemMol.Double) nbrs
              val sigma = List.length nbrs + #explicitH at + #implicitH at
            in
              if z = 6 orelse z = 14 orelse z = 32 then
                let val nE = Int.max (0, 1 - q)
                in (0.0, nE, 0)
                end
              else if z = 5 then
                (if q < 0 then (~0.5, 1, 11) else (~1.0, 0, 11))
              else if z = 7 orelse z = 15 orelse z = 33 then
                if q > 0 then (2.0, 1, 1)
                else if q < 0 then (1.0, 2, 2)
                else if hasDouble orelse sigma <= 2 then (0.5, 1, 1)
                else (1.5, 2, 2)
              else if z = 8 orelse z = 34 then
                if q > 0 then (2.5, 1, 3)
                else if q < 0 then (1.0, 2, 4)
                else if hasDouble then (1.0, 1, 3)
                else (2.0, 2, 4)
              else if z = 16 then
                if q > 0 then (1.5, 1, 5)
                else if hasDouble then (0.5, 1, 5)
                else (1.0, 2, 6)
              else if z = 9 then (3.0, 2, 7)
              else if z = 17 then (2.0, 2, 8)
              else if z = 35 then (1.5, 2, 9)
              else if z = 53 then (1.0, 2, 10)
              else (0.0, 1, 0)
            end

          fun kParam (cat1 : int, cat2 : int) : real =
            let
              val (a, b) = if cat1 <= cat2 then (cat1, cat2) else (cat2, cat1)
            in
              if a = 0 andalso b = 0 then 1.0
              else if a = 0 andalso b = 1 then 1.0
              else if a = 0 andalso b = 2 then 0.8
              else if a = 0 andalso b = 3 then 1.0
              else if a = 0 andalso b = 4 then 0.8
              else if a = 0 andalso b = 5 then 0.8
              else if a = 0 andalso b = 6 then 0.8
              else if a = 0 andalso b = 7 then 0.7
              else if a = 0 andalso b = 8 then 0.4
              else if a = 0 andalso b = 9 then 0.3
              else if a = 0 andalso b = 10 then 0.25
              else if a = 0 andalso b = 11 then 0.7
              else if a = 1 andalso b = 1 then 1.0
              else if a = 1 andalso b = 2 then 0.9
              else if a = 1 andalso b = 3 then 1.0
              else if a = 1 andalso b = 4 then 0.8
              else if b = 11 then 0.8
              else 0.8
            end

          val atomInfo = Vector.tabulate (numPi, fn i => classifyPiAtom (Vector.sub (piAtoms, i)))
          val hArr = Array.array (numPi * numPi, 0.0)
          val () =
            Vector.appi (fn (i, (hVal, _, _)) =>
              Array.update (hArr, i * numPi + i, alpha + hVal * beta)) atomInfo

          val piBondsRev = ref []
          val () =
            let
              fun scanB b =
                if b >= m then ()
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                    val u = #src bd
                    val v = #dst bd
                    val lu = Array.sub (globalToLocal, u)
                    val lv = Array.sub (globalToLocal, v)
                  in
                    if lu >= 0 andalso lv >= 0 andalso lu <> lv then
                      let
                        val k = kParam (#3 (Vector.sub (atomInfo, lu)), #3 (Vector.sub (atomInfo, lv)))
                        val hij = k * beta
                        val (au, av) = if u < v then (u, v) else (v, u)
                      in
                        Array.update (hArr, lu * numPi + lv, hij);
                        Array.update (hArr, lv * numPi + lu, hij);
                        piBondsRev := (au, av) :: !piBondsRev
                      end
                    else ();
                    scanB (b + 1)
                  end
            in
              scanB 0
            end

          val hMat = Tensor.tabulate TensorDtype.f64 ([numPi, numPi], fn [i, j] => Array.sub (hArr, i * numPi + j) | _ => 0.0)
          val {values = evalsT, vectors = evecs} = Lapack.eigh {uplo = Lapack.Lower} hMat
          val evals = Tensor.toVector evalsT
          val orbitalsVec =
            Vector.tabulate (numPi, fn k =>
              Vector.tabulate (numPi, fn i => Tensor.get (evecs, [i, k])))

          val totalPiElec = Vector.foldl (fn ((_, ne, _), acc) => acc + ne) 0 atomInfo

          (* Aufbau + Hund filling over degenerate shells *)
          val occArr = Array.array (numPi, 0.0)
          val degTol = 1.0e~7 * Real.max (1.0, Real.abs beta)
          fun fillShells (k, rem) =
            if k >= numPi orelse rem <= 0 then ()
            else
              let
                val ek = Vector.sub (evals, k)
                fun findEnd j =
                  if j >= numPi then j
                  else if Real.abs (Vector.sub (evals, j) - ek) <= degTol then findEnd (j + 1)
                  else j
                val kEnd = findEnd (k + 1)
                val g = kEnd - k
                val cap = 2 * g
                val use = Int.min (rem, cap)
                val firstPass = Int.min (use, g)
                val secondPass = Int.max (0, use - g)
                fun setOcc j =
                  if j >= g then ()
                  else
                    let
                      val o1 = if j < firstPass then 1.0 else 0.0
                      val o2 = if j < secondPass then 1.0 else 0.0
                    in
                      Array.update (occArr, k + j, o1 + o2);
                      setOcc (j + 1)
                    end
              in
                setOcc 0;
                fillShells (kEnd, rem - use)
              end
          val () = fillShells (0, totalPiElec)

          val totalE =
            let
              fun sum (k, acc) =
                if k >= numPi then acc
                else sum (k + 1, acc + Array.sub (occArr, k) * Vector.sub (evals, k))
            in
              sum (0, 0.0)
            end

          val homoIdx =
            let
              fun findH (k, best) =
                if k >= numPi then best
                else if Array.sub (occArr, k) > 0.0 then findH (k + 1, SOME k)
                else findH (k + 1, best)
            in
              findH (0, NONE)
            end

          val lumoIdx =
            let
              fun findL k =
                if k >= numPi then NONE
                else if Array.sub (occArr, k) <= 0.0 then SOME k
                else findL (k + 1)
            in
              findL 0
            end

          val chargesVec =
            Vector.tabulate (numPi, fn i =>
              let
                val nCore = Real.fromInt (#2 (Vector.sub (atomInfo, i)))
                fun sumDens (k, acc) =
                  if k >= numPi then acc
                  else
                    let
                      val ok = Array.sub (occArr, k)
                      val cik = Vector.sub (Vector.sub (orbitalsVec, k), i)
                    in
                      sumDens (k + 1, acc + ok * cik * cik)
                    end
              in
                nCore - sumDens (0, 0.0)
              end)

          val sortedPairs =
            ListSort.sort (fn ((u1, v1), (u2, v2)) =>
              case Int.compare (u1, u2) of
                EQUAL => Int.compare (v1, v2)
              | ord => ord) (!piBondsRev)

          val bondOrdersList =
            List.map (fn (u, v) =>
              let
                val lu = Array.sub (globalToLocal, u)
                val lv = Array.sub (globalToLocal, v)
                fun sumBo (k, acc) =
                  if k >= numPi then acc
                  else
                    let
                      val ok = Array.sub (occArr, k)
                      val mo = Vector.sub (orbitalsVec, k)
                    in
                      sumBo (k + 1, acc + ok * Vector.sub (mo, lu) * Vector.sub (mo, lv))
                    end
              in
                (u, v, sumBo (0, 0.0))
              end) sortedPairs
        in
          {
            piAtomIndices = piAtoms,
            energies = evals,
            orbitals = orbitalsVec,
            totalPiEnergy = totalE,
            homoIndex = homoIdx,
            lumoIndex = lumoIdx,
            charges = chargesVec,
            bondOrders = bondOrdersList
          }
        end
    end
end
