(* Gaussian Cube volumetric I/O, Molden basis/MO/frequency codecs, and
   streaming ORCA/Gaussian/Psi4 log parsers.

   Implements: CHEM_QUANTUM_IO *)
structure ChemQuantumIo :> CHEM_QUANTUM_IO =
struct
  structure G3 = Geom3d

  val bohrToAng : real = ChemQuantum.bohrToAng
  val angToBohr : real = ChemQuantum.angToBohr
  val auToDebye : real = ChemQuantum.auToDebye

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

  fun stripUtf8Bom (s : string) : string =
    if String.size s >= 3
       andalso Char.ord (String.sub (s, 0)) = 239
       andalso Char.ord (String.sub (s, 1)) = 187
       andalso Char.ord (String.sub (s, 2)) = 191
    then String.substring (s, 3, String.size s - 3)
    else s

  fun splitLines (s0 : string) : string list =
    let
      val s = stripUtf8Bom s0
      val n = String.size s
      fun go (i, start, acc) =
        if i >= n then
          if start >= n then List.rev acc
          else List.rev (String.substring (s, start, n - start) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\n" then
              go (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
            else if c = #"\r" then
              let
                val ln = String.substring (s, start, i - start)
                val nextI = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
              in
                go (nextI, nextI, ln :: acc)
              end
            else
              go (i + 1, start, acc)
          end
    in
      go (0, 0, [])
    end

  fun checkInputBytes (lim : ChemLimits.limits, nBytes : IntInf.int, code : string) : unit =
    (ChemLimits.validate lim;
     if IntInf.> (nBytes, #maxInputBytes lim) then
       ChemError.fail (ChemError.LimitExceeded, code,
         "input size " ^ IntInf.toString nBytes ^ " exceeds maxInputBytes "
         ^ IntInf.toString (#maxInputBytes lim))
     else ())

  fun parseIntInfOpt (s : string) : IntInf.int option =
    let
      val t = trim s
      val n = String.size t
      fun checkDigits i =
        if i >= n then true
        else
          let val c = String.sub (t, i)
          in c >= #"0" andalso c <= #"9" andalso checkDigits (i + 1)
          end
    in
      if n = 0 then NONE
      else
        let
          val c0 = String.sub (t, 0)
          val (isNeg, start) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
        in
          if start >= n orelse not (checkDigits start) then NONE
          else
            let
              val digits = if start = 0 then t else String.substring (t, start, n - start)
              val smlStr = if isNeg then "~" ^ digits else digits
            in
              IntInf.fromString smlStr
            end
        end
    end

  fun parseIntInfStrict (s : string, ctx : string) : IntInf.int =
    case parseIntInfOpt s of
      SOME v => v
    | NONE => ChemError.fail (ChemError.Format, "QC-INT", "invalid integer '" ^ s ^ "' in " ^ ctx)

  fun parseIntOpt (s : string) : int option =
    case parseIntInfOpt s of
      NONE => NONE
    | SOME v =>
        let
          val minI = IntInf.fromInt (Option.getOpt (Int.minInt, ~1073741824))
          val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
        in
          if IntInf.< (v, minI) orelse IntInf.> (v, maxI) then NONE
          else SOME (IntInf.toInt v)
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

  fun parseRealOpt (s : string) : real option =
    let
      val t = trim s
      val n = String.size t
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun scanDigs i = if i < n andalso isDig (String.sub (t, i)) then scanDigs (i + 1) else i
      val i0 =
        if n > 0 andalso (String.sub (t, 0) = #"+" orelse String.sub (t, 0) = #"-") then 1
        else 0
      val i1 = scanDigs i0
      val hasInt = i1 > i0
      val (hasDot, dotPos, i2, hasFrac) =
        if i1 < n andalso String.sub (t, i1) = #"." then
          let val j = scanDigs (i1 + 1)
          in (true, i1, j, j > i1 + 1)
          end
        else (false, ~1, i1, false)
      val (valid, expPos) =
        if not (hasInt orelse hasFrac) then (false, ~1)
        else if i2 = n then (true, ~1)
        else
          let val ec = String.sub (t, i2)
          in
            if ec <> #"e" andalso ec <> #"E" andalso ec <> #"d" andalso ec <> #"D" then (false, ~1)
            else
              let
                val e0 = i2 + 1
                val e1 =
                  if e0 < n andalso (String.sub (t, e0) = #"+" orelse String.sub (t, e0) = #"-") then
                    e0 + 1
                  else e0
                val e2 = scanDigs e1
              in
                (e2 > e1 andalso e2 = n, i2)
              end
          end
    in
      if not valid then NONE
      else
        let
          val buf = CharBuf.new (n + 2)
          fun emit i =
            if i >= n then ()
            else
              let val c = String.sub (t, i)
              in
                if i = 0 andalso c = #"+" then emit (i + 1)
                else if i = 0 andalso c = #"-" then (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else if hasDot andalso not hasFrac andalso i = dotPos then
                  (CharBuf.pushChar (buf, #"."); CharBuf.pushChar (buf, #"0"); emit (i + 1))
                else if i = expPos then
                  (CharBuf.pushChar (buf, #"e"); emit (i + 1))
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"+" then
                  emit (i + 1)
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"-" then
                  (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else
                  (CharBuf.pushChar (buf, c); emit (i + 1))
              end
          val () = emit 0
        in
          (case Real.fromString (CharBuf.toString buf) of
             SOME r => if Real.isFinite r then SOME r else NONE
           | NONE => NONE)
          handle Overflow => NONE
        end
    end

  fun parseRealStrict (s : string, ctx : string) : real =
    case parseRealOpt s of
      SOME r => r
    | NONE => ChemError.fail (ChemError.Format, "QC-REAL", "invalid real '" ^ s ^ "' in " ^ ctx)

  fun smlRealToAscii (s : string) : string =
    String.map (fn c => if c = #"~" then #"-" else c) s

  fun fmtSci (x : real) : string =
    let
      val y = if not (Real.isFinite x) orelse Real.== (x, 0.0) then 0.0 else x
    in
      smlRealToAscii (Real.fmt (StringCvt.SCI (SOME 6)) y)
    end

  fun fmtFix (dec : int) (x : real) : string =
    let
      val y = if not (Real.isFinite x) then 0.0
              else if Real.abs x < 0.5 * Math.pow (10.0, Real.fromInt (~dec)) then 0.0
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
      val carryBuf = CharBuf.new 256
      val firstLine = ref true
      val skipNextLf = ref false
      fun emitLine (raw : string) : unit =
        let
          val ln =
            if !firstLine then (firstLine := false; stripUtf8Bom raw)
            else raw
        in
          onLine ln
        end
      fun flushCarry () : unit =
        if CharBuf.length carryBuf > 0 then
          let val rem = CharBuf.toString carryBuf
          in
            CharBuf.clear carryBuf;
            emitLine rem
          end
        else ()
      fun processChunk (off : IntInf.int) =
        if IntInf.>= (off, totalBytes) then flushCarry ()
        else
          let
            val remBytes = IntInf.- (totalBytes, off)
            val want = if IntInf.< (remBytes, IntInf.fromInt chunkLen) then IntInf.toInt remBytes else chunkLen
            val bv = ByteSource.readAt (src, off, want)
            val got = Word8Vector.length bv
          in
            if got = 0 then flushCarry ()
            else
              let
                val txt = Byte.bytesToString bv
                val n = String.size txt
                fun scanLines (i, start) =
                  if i >= n then
                    if start < n then
                      CharBuf.pushString (carryBuf, String.substring (txt, start, n - start))
                    else ()
                  else if !skipNextLf then
                    (skipNextLf := false;
                     if String.sub (txt, i) = #"\n" then scanLines (i + 1, i + 1)
                     else scanLines (i, start))
                  else
                    let val c = String.sub (txt, i)
                    in
                      if c = #"\n" orelse c = #"\r" then
                        let
                          val seg = String.substring (txt, start, i - start)
                          val line =
                            if CharBuf.length carryBuf > 0 then
                              (CharBuf.pushString (carryBuf, seg);
                               let val s = CharBuf.toString carryBuf
                               in CharBuf.clear carryBuf; s
                               end)
                            else seg
                          val nextI =
                            if c = #"\r" then
                              if i + 1 < n andalso String.sub (txt, i + 1) = #"\n" then i + 2
                              else if i + 1 >= n then (skipNextLf := true; i + 1)
                              else i + 1
                            else i + 1
                        in
                          emitLine line;
                          scanLines (nextI, nextI)
                        end
                      else
                        scanLines (i + 1, start)
                    end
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

  (* ---- Gaussian Cube File Codec ---- *)

  fun parseCubeWith (lim : ChemLimits.limits) (s0 : string) : ChemQuantum.cube_grid =
    let
      val () = checkInputBytes (lim, IntInf.fromInt (String.size s0), "CUBE-BYTES")
      val s = stripUtf8Bom s0
      val len = String.size s
      fun readLine (pos : int) : string * int =
        if pos >= len then
          ChemError.fail (ChemError.Format, "CUBE-EOF", "unexpected end of Gaussian Cube header")
        else
          let
            fun findEol i =
              if i >= len then (len, len)
              else
                let val c = String.sub (s, i)
                in
                  if c = #"\n" then (i, i + 1)
                  else if c = #"\r" then
                    if i + 1 < len andalso String.sub (s, i + 1) = #"\n" then (i, i + 2)
                    else (i, i + 1)
                  else findEol (i + 1)
                end
            val (lineEnd, nextPos) = findEol pos
          in
            (String.substring (s, pos, lineEnd - pos), nextPos)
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
      val (nx, ny, nz) = ChemQuantum.checkGridBounds (lim, nxInf, nyInf, nzInf)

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

  fun parseCube (s : string) : ChemQuantum.cube_grid =
    parseCubeWith ChemLimits.defaults s

  fun toCube (grid : ChemQuantum.cube_grid) : string =
    let
      val (nx, ny, nz) = #counts grid
      val (ax, ay, az) = #axes grid
      val natoms = Vector.length (#atomicNums grid)
      val () =
        if nx <= 0 orelse ny <= 0 orelse nz <= 0 then
          ChemError.fail (ChemError.Format, "CUBE-DIMS", "cube grid counts must be positive")
        else if Vector.length (#charges grid) <> natoms orelse Vector.length (#coords grid) <> natoms then
          ChemError.fail (ChemError.Format, "CUBE-ATOMLEN", "inconsistent cube atom array lengths")
        else if IntInf.* (IntInf.fromInt nx, IntInf.* (IntInf.fromInt ny, IntInf.fromInt nz))
                <> IntInf.fromInt (Vector.length (#values grid)) then
          ChemError.fail (ChemError.Format, "CUBE-VALLEN", "cube values vector length mismatches counts")
        else ()
      val acc = ref []
      fun emit str = acc := str :: !acc
      fun fmtCoord (r : real) = padLeft (12, fmtFix 6 r)
      fun cleanLine str =
        String.map (fn c => if c = #"\n" orelse c = #"\r" then #" " else c) str
      val orig = #origin grid
      val () = emit (cleanLine (#title grid) ^ "\n")
      val () = emit (cleanLine (#comment grid) ^ "\n")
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
            val () =
              if z < 0 orelse z > ChemElement.maxAtomicNum then
                ChemError.fail (ChemError.Valence, "CUBE-Z",
                  "atomic number " ^ Int.toString z ^ " out of range in toCube")
              else ()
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

  (* ---- Molden Format Codec ---- *)

  fun parseMoldenWith (lim : ChemLimits.limits) (s : string) : ChemQuantum.molden_doc =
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
      val explicitF = ref false
      val sphG = ref false
      val shellsRef : ChemQuantum.gto_shell list ref = ref []
      val shellCountRef = ref 0
      val mosRef : ChemQuantum.mo_orbital list ref = ref []
      val moCountRef = ref 0
      val totalMoCoeffsInf = ref (IntInf.fromInt 0)
      val freqsRef : real list ref = ref []
      val modesRef : G3.vec3 vector list ref = ref []
      val modeCountRef = ref 0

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
      val gtoAtomIdx = ref ~1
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
            val nAo = Int.max (maxIdx, ChemQuantum.totalAoCount {d = !sphD, f = !sphF, g = !sphG} (!shellsRef))
            val nextMoCount = !moCountRef + 1
            val nextTotalCoeffs = IntInf.+ (!totalMoCoeffsInf, IntInf.fromInt nAo)
            val () =
              if IntInf.> (IntInf.fromInt nAo, maxAoLimit) then
                ChemError.fail (ChemError.LimitExceeded, "MOLDEN-MO-LIMIT",
                  "MO AO basis size " ^ Int.toString nAo
                  ^ " exceeds limit " ^ IntInf.toString maxAoLimit)
              else if IntInf.> (IntInf.fromInt nextMoCount, maxAoLimit) then
                ChemError.fail (ChemError.LimitExceeded, "MOLDEN-MO-COUNT",
                  "Molden MO count exceeds limit")
              else if IntInf.> (nextTotalCoeffs, #maxCubeGridPoints lim) then
                ChemError.fail (ChemError.LimitExceeded, "MOLDEN-MO-COEFFS",
                  "total Molden MO coefficient entries exceed maxCubeGridPoints")
              else ()
            val arr = Array.array (nAo, 0.0)
            val () = List.app (fn (idx, c) =>
              if idx >= 1 andalso idx <= nAo then Array.update (arr, idx - 1, c)
              else ChemError.fail (ChemError.Format, "MOLDEN-MO-IDX",
                "MO AO index " ^ Int.toString idx ^ " out of bounds 1.." ^ Int.toString nAo)) (!moCoeffs)
          in
            moCountRef := nextMoCount;
            totalMoCoeffsInf := nextTotalCoeffs;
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

      val modeVecs : G3.vec3 list ref = ref []
      val inMode = ref false
      fun flushMode () =
        if !inMode then
          (if !modeCountRef >= #maxConformers lim * 64 then
             ChemError.fail (ChemError.LimitExceeded, "MOLDEN-MODES",
               "Molden vibrational mode count exceeds limit")
           else
             (modeCountRef := !modeCountRef + 1;
              modesRef := Vector.fromList (List.rev (!modeVecs)) :: !modesRef;
              modeVecs := [];
              inMode := false))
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
            (sphD := true; sphF := true; explicitF := true; curSec := SecNone)
          else if containsSubstr (tl, "[5d10f]") then
            (sphD := true; sphF := false; explicitF := true; curSec := SecNone)
          else if containsSubstr (tl, "[5d]") then
            (sphD := true;
             if not (!explicitF) then sphF := true else ();
             curSec := SecNone)
          else if containsSubstr (tl, "[6d]") then
            (sphD := false; curSec := SecNone)
          else if containsSubstr (tl, "[7f]") then
            (sphF := true; explicitF := true; curSec := SecNone)
          else if containsSubstr (tl, "[10f]") then
            (sphF := false; explicitF := true; curSec := SecNone)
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
                            if nPrim < 0 then
                              ChemError.fail (ChemError.Format, "MOLDEN-NPRIM",
                                "negative primitive count in Molden GTO")
                            else if nPrim > 4096 then
                              ChemError.fail (ChemError.LimitExceeded, "MOLDEN-NPRIM",
                                "primitive count out of bounds")
                            else ()
                          fun pushShell sh =
                            let val nextSh = !shellCountRef + 1
                            in
                              if IntInf.> (IntInf.fromInt nextSh, maxAoLimit) then
                                ChemError.fail (ChemError.LimitExceeded, "MOLDEN-SHELL-LIMIT",
                                  "Molden shell count exceeds limit")
                              else
                                (shellCountRef := nextSh;
                                 shellsRef := sh :: !shellsRef)
                            end
                          fun checkAlpha aStr =
                            let val a = parseRealStrict (aStr, "GTO alpha")
                            in
                              if a <= 0.0 then
                                ChemError.fail (ChemError.Format, "MOLDEN-PRIM",
                                  "GTO primitive exponent must be positive")
                              else a
                            end
                          fun readPrims (k, ls, sAcc, pAcc) =
                            if k >= nPrim then (List.rev sAcc, List.rev pAcc, ls)
                            else
                              case ls of
                                [] => ChemError.fail (ChemError.Format, "MOLDEN-GTO-EOF",
                                        "truncated GTO primitive block")
                              | pln :: ls' =>
                                  case splitFields pln of
                                    [aStr, cStr] =>
                                      if shL = "sp" then
                                        ChemError.fail (ChemError.Format, "MOLDEN-PRIM",
                                          "Molden SP shell primitive requires 3 fields")
                                      else
                                        readPrims (k + 1, ls',
                                          {alpha = checkAlpha aStr,
                                           coeff = parseRealStrict (cStr, "GTO coeff")} :: sAcc,
                                          pAcc)
                                  | [aStr, csStr, cpStr] =>
                                      if shL <> "sp" then
                                        ChemError.fail (ChemError.Format, "MOLDEN-PRIM",
                                          "non-SP Molden GTO primitive expects 2 fields")
                                      else
                                        let val a = checkAlpha aStr
                                        in
                                          readPrims (k + 1, ls',
                                            {alpha = a,
                                             coeff = parseRealStrict (csStr, "GTO s-coeff")} :: sAcc,
                                            {alpha = a,
                                             coeff = parseRealStrict (cpStr, "GTO p-coeff")} :: pAcc)
                                        end
                                  | _ => ChemError.fail (ChemError.Format, "MOLDEN-PRIM",
                                           "malformed GTO primitive line")
                          val (prims1, prims2, restAfter) = readPrims (0, rest, [], [])
                        in
                          if shL = "sp" then
                            (pushShell {atomIdx = !gtoAtomIdx, kind = ChemQuantum.ShellS, primitives = prims1};
                             pushShell {atomIdx = !gtoAtomIdx, kind = ChemQuantum.ShellP, primitives = prims2})
                          else
                            let
                              val kind =
                                if shL = "s" then ChemQuantum.ShellS
                                else if shL = "p" then ChemQuantum.ShellP
                                else if shL = "d" then ChemQuantum.ShellD
                                else if shL = "f" then ChemQuantum.ShellF
                                else if shL = "g" then ChemQuantum.ShellG
                                else ChemError.fail (ChemError.Unsupported, "MOLDEN-SHELL",
                                       "unsupported GTO shell type '" ^ shStr ^ "'")
                            in
                              pushShell {atomIdx = !gtoAtomIdx, kind = kind, primitives = prims1}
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
                             if !atomCountRef >= #maxAtoms lim then
                               ChemError.fail (ChemError.LimitExceeded, "MOLDEN-ATOMS",
                                 "atom count exceeds maxAtoms")
                             else ()
                           val z = parseIntStrict (zStr, "Molden atomic number")
                           val () =
                             if z < 0 orelse z > ChemElement.maxAtomicNum then
                               ChemError.fail (ChemError.Valence, "MOLDEN-Z",
                                 "Molden atomic number " ^ Int.toString z ^ " out of range")
                             else ()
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
                         (if k = "sym" orelse k = "ene" orelse k = "spin" orelse k = "occup" then
                            if !moHasData andalso not (List.null (!moCoeffs)) then flushMo () else ()
                          else ();
                          if k = "sym" then
                            (moHasData := true; moSym := v)
                          else if k = "ene" then
                            (moHasData := true; moEne := parseRealStrict (v, "Molden MO energy"))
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
                                  if IntInf.< (idxInf, IntInf.fromInt 1) then
                                    ChemError.fail (ChemError.Format, "MOLDEN-MO-IDX",
                                      "MO AO index must be >= 1")
                                  else if IntInf.> (idxInf, maxAoLimit) then
                                    ChemError.fail (ChemError.LimitExceeded, "MOLDEN-MO-LIMIT",
                                      "MO AO index " ^ IntInf.toString idxInf
                                      ^ " exceeds limit " ^ IntInf.toString maxAoLimit)
                                  else ()
                                val idx = IntInf.toInt idxInf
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

  fun parseMolden (s : string) : ChemQuantum.molden_doc =
    parseMoldenWith ChemLimits.defaults s

  fun toMolden (doc : ChemQuantum.molden_doc) : string =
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
      val () =
        case (#d sph, #f sph) of
          (true, true) => emit "[5D7F]\n"
        | (true, false) => emit "[5D10F]\n"
        | (false, true) => emit "[7F]\n"
        | (false, false) => ()
      val () = if #g sph then emit "[9G]\n" else ()
      val shells = #shells doc
      fun kindStr k =
        case k of
          ChemQuantum.ShellS => "s"
        | ChemQuantum.ShellP => "p"
        | ChemQuantum.ShellD => "d"
        | ChemQuantum.ShellF => "f"
        | ChemQuantum.ShellG => "g"
      val () =
        if not (List.null shells) andalso nAtoms > 0 then
          let
            val byAtom = Array.array (nAtoms, [] : ChemQuantum.gto_shell list)
            val () = List.app (fn sh =>
              let val ai = #atomIdx sh
              in
                if ai >= 0 andalso ai < nAtoms then
                  Array.update (byAtom, ai, sh :: Array.sub (byAtom, ai))
                else ()
              end) shells
            val () = emit "[GTO]\n"
            fun emitAtomShells aIdx =
              if aIdx >= nAtoms then ()
              else
                let val mine = List.rev (Array.sub (byAtom, aIdx))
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
           let
             fun emitModes (_, []) = ()
               | emitModes (idx, vecs :: restModes) =
                   (emit (" vibration " ^ Int.toString (idx + 1) ^ "\n");
                    Vector.app (fn v =>
                      emit (" " ^ fmtFix 6 (#dx v) ^ " " ^ fmtFix 6 (#dy v) ^ " " ^ fmtFix 6 (#dz v) ^ "\n")) vecs;
                    emitModes (idx + 1, restModes))
           in
             emitModes (0, modes)
           end)
        else ()
    in
      String.concat (List.rev (!acc))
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
      val curCoordCount = ref 0
      val inCoords = ref false
      val coordDashCount = ref 0

      val scfList : real list ref = ref []
      val basisCnt = ref 0

      val moList : real list ref = ref []
      val homoRef : int option ref = ref NONE
      val curMos : real list ref = ref []
      val curMoCount = ref 0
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
                       (checkAtomLimit (!curCoordCount + 1);
                        curCoordCount := !curCoordCount + 1;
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
                       let val idx = !curMoCount
                       in
                         curMoCount := idx + 1;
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
              (inCoords := true; coordDashCount := 0; curCoords := []; curZs := []; curCoordCount := 0)
            else if containsSubstr (t, "Number of basis functions") orelse containsSubstr (t, "Basis Dimension") then
              (case List.rev (splitFields t) of
                 nS :: _ =>
                   (case parseIntOpt nS of
                      SOME nb => if nb >= 0 then basisCnt := nb else ()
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
              (inOrb := true; orbSkipHeader := 2; curMos := []; curMoCount := 0; curHomo := NONE)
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
      val curCoordCount = ref 0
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
                  (case (parseIntOpt zStr, parseRealOpt xs, parseRealOpt ys, parseRealOpt zs) of
                     (SOME z, SOME x, SOME y, SOME zp) =>
                       if z >= 0 andalso z <= ChemElement.maxAtomicNum then
                         (if !curCoordCount >= #maxAtoms lim then
                            ChemError.fail (ChemError.LimitExceeded, "GAUSS-ATOMS",
                              "Gaussian atom count exceeds maxAtoms")
                          else ();
                          curCoordCount := !curCoordCount + 1;
                          curZs := z :: !curZs;
                          curCoords := G3.pt3 (x, y, zp) :: !curCoords)
                       else ()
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
              (inOrient := true; orientDashes := 0; curCoords := []; curZs := []; curCoordCount := 0)
            else if containsSubstr (t, "basis functions,") then
              (case splitFields t of
                 nbS :: "basis" :: _ =>
                   (case parseIntOpt nbS of SOME nb => if nb >= 0 then basisCnt := nb else () | NONE => ())
               | _ => ())
            else if containsSubstr (t, "NBasis=") then
              (case findSubstr (t, "NBasis=") of
                 SOME idx =>
                   (case splitFields (String.substring (t, idx + 7, String.size t - idx - 7)) of
                      nbS :: _ =>
                        (case parseIntOpt nbS of SOME nb => if nb >= 0 then basisCnt := nb else () | NONE => ())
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
      val curCoordCount = ref 0
      val inGeom = ref false
      val geomUnitScale = ref 1.0

      val scfList : real list ref = ref []
      val basisCnt = ref 0

      val orbOccList : real list ref = ref []
      val orbVirtList : real list ref = ref []
      val orbSection = ref 0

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
                       (if !curCoordCount >= #maxAtoms lim then
                          ChemError.fail (ChemError.LimitExceeded, "PSI4-ATOMS",
                            "Psi4 atom count exceeds maxAtoms")
                        else ();
                        curCoordCount := !curCoordCount + 1;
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
              (inGeom := true; geomUnitScale := 1.0; curCoords := []; curZs := []; curCoordCount := 0)
            else if containsSubstr (t, "Geometry (in Bohr)") then
              (inGeom := true; geomUnitScale := bohrToAng; curCoords := []; curZs := []; curCoordCount := 0)
            else if containsSubstr (t, "Number of basis functions") then
              (case List.rev (splitFields t) of
                 nbS :: _ =>
                   (case parseIntOpt nbS of SOME nb => if nb >= 0 then basisCnt := nb else () | NONE => ())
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
end
