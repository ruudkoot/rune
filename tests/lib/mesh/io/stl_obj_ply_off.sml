(* libraries: test/unit collections binary io source image png geom2d geom3d mesh mesh/geom *)
(* Unit tests for MeshStl, MeshObj, MeshPly, and MeshOff. *)
structure MeshIoCoreFormatsTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt3 (eps, p1 : Geom3d.point3, p2 : Geom3d.point3) =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun approxVec3 (eps, v1 : Geom3d.vec3, v2 : Geom3d.vec3) =
    approx (eps, #dx v1, #dx v2)
    andalso approx (eps, #dy v1, #dy v2)
    andalso approx (eps, #dz v1, #dz v2)

  fun expectMeshError (cat : MeshError.category, f : unit -> 'a) : bool =
    (f (); false)
    handle MeshError.MeshError e => #category e = cat

  fun expectMeshErrorAny (cats : MeshError.category list, f : unit -> 'a) : bool =
    (f (); false)
    handle MeshError.MeshError e => List.exists (fn c => c = #category e) cats

  fun makePngBytes (w : int, h : int, r : int, g : int, b : int) : Word8Vector.vector =
    let
      val fr = Real.fromInt r / 255.0
      val fg = Real.fromInt g / 255.0
      val fb = Real.fromInt b / 255.0
      val img = Image.tabulate {
        width = w,
        height = h,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Opaque
      } (fn _ => (fr, fg, fb, 1.0))
    in
      Png.encode img
    end

  fun makeQuadMeshWithAttrs () : Mesh.t =
    let
      val m0 = MeshPrim.box {width = 2.0, height = 1.0, depth = 3.0}
      val nv = Mesh.vertexCount m0
      val cols = RealVector.tabulate (4 * nv, fn k =>
        case k mod 4 of
          0 => 0.8
        | 1 => 0.25
        | 2 => 0.5
        | _ => 1.0)
      val m1 = Mesh.withColors (m0, SOME cols)
      val matIds = Vector.tabulate (Mesh.triangleCount m1, fn i => i mod 2)
    in
      Mesh.withMaterialIds (m1, SOME matIds)
    end

  (* ---- MeshStl ---- *)

  fun testMeshStl () =
    let
      val box = MeshPrim.box {width = 2.0, height = 3.0, depth = 4.0}
      val binBytes = MeshStl.encode MeshStl.defaultWriteOptions box
      val ascBytes = MeshStl.encode {
        format = MeshStl.StlAscii,
        header = "rune_ascii_box",
        encodeVisCamColors = false
      } box
      val ascStr = MeshStl.encodeString {solidName = "rune_ascii_box"} box

      val decBin = MeshStl.decode MeshStl.defaultReadOptions binBytes
      val decAsc = MeshStl.decode MeshStl.defaultReadOptions ascBytes
      val decStr = MeshStl.decodeString MeshStl.defaultReadOptions ascStr

      (* Binary STL whose 80-byte header begins with "solid " must sniff as StlBinary *)
      val solidBinBytes = MeshStl.encode {
        format = MeshStl.StlBinary,
        header = "solid misleading_header_name",
        encodeVisCamColors = false
      } box
      val sniffBin = MeshStl.detectFormat binBytes
      val sniffAsc = MeshStl.detectFormat ascBytes
      val sniffSolidBin = MeshStl.detectFormat solidBinBytes
      val decSolidBin = MeshStl.decode MeshStl.defaultReadOptions solidBinBytes

      (* VisCAM per-facet colors *)
      val colBox = makeQuadMeshWithAttrs ()
      val visBytes = MeshStl.encode {
        format = MeshStl.StlBinary,
        header = "VisCAM test",
        encodeVisCamColors = true
      } colBox
      val decVis = MeshStl.decode {
        limits = MeshIoLimits.default,
        weldTolerance = NONE,
        decodeVisCamColors = true,
        strictCounts = true
      } visBytes
      val visColsOk =
        case Mesh.colors decVis of
          NONE => false
        | SOME cv =>
            RealVector.length cv = 4 * Mesh.vertexCount decVis
            andalso approx (0.08, RealVector.sub (cv, 0), 0.8)
            andalso approx (0.08, RealVector.sub (cv, 1), 0.25)
            andalso approx (0.08, RealVector.sub (cv, 2), 0.5)

      (* Streaming write with triangleCount = NONE (backpatched) vs in-memory parity *)
      val (sink, getBytes) = ByteSink.toBytes ()
      val () = MeshStl.streamWrite {
        format = MeshStl.StlBinary,
        header = "streamed",
        encodeVisCamColors = false
      } {
        triangleCount = NONE,
        writeFacets = fn emit =>
          let
            val nt = Mesh.triangleCount box
            fun loop i =
              if i >= nt then ()
              else
                let
                  val (p0, p1, p2) = Mesh.trianglePositions (box, i)
                  val n = Geom3d.normalize3 (Geom3d.triangleNormal3 (p0, p1, p2))
                in
                  emit {normal = n, v0 = p0, v1 = p1, v2 = p2, attr = 0w0};
                  loop (i + 1)
                end
          in
            loop 0
          end
      } sink
      val () = ByteSink.close sink
      val streamBinBytes = getBytes ()
      val decFromStream = MeshStl.decode MeshStl.defaultReadOptions streamBinBytes

      val srcBin = ByteSource.fromBytes streamBinBytes
      val streamedTris = MeshStl.streamRead MeshStl.defaultReadOptions srcBin
        (fn (fac, acc) => fac :: acc) []
      val () = ByteSource.close srcBin

      val srcAsc = ByteSource.fromBytes ascBytes
      val streamedAscTris = MeshStl.streamRead MeshStl.defaultReadOptions srcAsc
        (fn (fac, acc) => fac :: acc) []
      val () = ByteSource.close srcAsc

      (* Truncated / bomb binary STL rejection *)
      val bombHdr = Word8Array.array (84, 0w0)
      val () = Binary.setU32LE (bombHdr, 80, 0wx3B9ACA00) (* 1,000,000,000 *)
      val bombVec = Word8Array.vector bombHdr
      val bombRejected = expectMeshErrorAny ([MeshError.LimitExceeded, MeshError.Format],
        fn () => MeshStl.decode MeshStl.defaultReadOptions bombVec)
    in
      check ("STL binary and ASCII round-trip triangle count and mass properties",
        Mesh.triangleCount decBin = 12
        andalso Mesh.triangleCount decAsc = 12
        andalso Mesh.triangleCount decStr = 12
        andalso approx (1.0e~4, #signedVolume (MeshRepair.massProperties {density = 1.0} decBin), 24.0)
        andalso approx (1.0e~4, #signedVolume (MeshRepair.massProperties {density = 1.0} decAsc), 24.0));
      check ("STL sniffing distinguishes ASCII vs binary starting with 'solid '",
        sniffBin = MeshStl.StlBinary
        andalso sniffAsc = MeshStl.StlAscii
        andalso sniffSolidBin = MeshStl.StlBinary
        andalso Mesh.triangleCount decSolidBin = 12);
      check ("STL VisCAM 15-bit per-facet colors round-trip", visColsOk);
      check ("STL streaming write/read parity with in-memory decode",
        Mesh.triangleCount decFromStream = 12
        andalso List.length streamedTris = 12
        andalso List.length streamedAscTris = 12
        andalso approx (1.0e~4, #signedVolume (MeshRepair.massProperties {density = 1.0} decFromStream), 24.0));
      check ("STL rejects oversized binary triangle count bomb before allocation", bombRejected)
    end

  (* ---- MeshObj ---- *)

  fun testMeshObj () =
    let
      (* Lossless quad + pentagon N-gon PolyMesh round-trip *)
      val quadBox = MeshPrim.polyBox {width = 2.0, height = 2.0, depth = 2.0}
      val quadObj = MeshObj.encodePoly MeshObj.defaultWriteOptions quadBox
      val quadBack = MeshObj.decodePoly MeshObj.defaultReadOptions quadObj

      (* Build a prism with a pentagon (5-gon) face *)
      val ngonObj = String.concat [
        "v 0 0 0\n",
        "v 2 0 0\n",
        "v 3 1.5 0\n",
        "v 1 2.5 0\n",
        "v -1 1.5 0\n",
        "v 0 0 1\n",
        "v 2 0 1\n",
        "f 1 2 3 4 5\n",
        "f 1 2 7 6\n"
      ]
      val ngonPoly = MeshObj.decodePoly MeshObj.defaultReadOptions ngonObj
      val ngonReEnc = MeshObj.encodePoly MeshObj.defaultWriteOptions ngonPoly
      val ngonBack = MeshObj.decodePoly MeshObj.defaultReadOptions ngonReEnc
      val ngonMesh = MeshObj.decodeMesh MeshObj.defaultReadOptions ngonObj

      (* Classic + PBR MTL & texture loading *)
      val mtlText = String.concat [
        "newmtl pbr_gold\n",
        "Ka 0.1 0.1 0.1\n",
        "Kd 0.9 0.7 0.2\n",
        "Ks 0.95 0.85 0.4\n",
        "Ke 0.05 0.02 0.0\n",
        "Ns 128.0\n",
        "d 0.95\n",
        "Ni 1.5\n",
        "Pm 0.85\n",
        "Pr 0.25\n",
        "illum 2\n",
        "map_Kd gold_albedo.png\n",
        "norm gold_normal.png\n"
      ]
      val mats = MeshObj.decodeMtl MeshIoLimits.default mtlText
      val mtlReEnc = MeshObj.encodeMtl mats
      val matsBack = MeshObj.decodeMtl MeshIoLimits.default mtlReEnc

      val texPng = makePngBytes (2, 2, 220, 180, 50)
      val normPng = makePngBytes (2, 2, 128, 128, 255)
      val objWithMtl = String.concat [
        "mtllib test.mtl\n",
        "o gold_tri\n",
        "v 0 0 0\n",
        "v 1 0 0\n",
        "v 0 1 0\n",
        "vt 0 0\n",
        "vt 1 0\n",
        "vt 0 1\n",
        "usemtl pbr_gold\n",
        "f 1/1 2/2 3/3\n"
      ]
      fun memResolver "test.mtl" = SOME (Byte.stringToBytes mtlText)
        | memResolver "gold_albedo.png" = SOME texPng
        | memResolver "gold_normal.png" = SOME normPng
        | memResolver _ = NONE
      val loaded = MeshObj.decodeScene {
        limits = MeshIoLimits.default,
        resolver = memResolver,
        triangulateMode = PolyMesh.Earcut,
        flipV = false,
        loadTextures = true
      } objWithMtl

      (* denyExternal & sandboxDirResolver path traversal rejections *)
      val deniedMtl = expectMeshError (MeshError.ExternalRef, fn () =>
        MeshObj.decodeScene MeshObj.defaultReadOptions objWithMtl)

      val tmpDir = "/tmp/rune_obj_sandbox_test"
      val () = if OS.FileSys.isDir tmpDir handle OS.SysErr _ => false then ()
               else OS.FileSys.mkDir tmpDir
      val sbResolver = MeshObj.sandboxDirResolver tmpDir
      val travUp = expectMeshError (MeshError.ExternalRef, fn () =>
        sbResolver "../etc/passwd")
      val travAbs = expectMeshError (MeshError.ExternalRef, fn () =>
        sbResolver "/etc/passwd")
      val travNul = expectMeshError (MeshError.ExternalRef, fn () =>
        sbResolver "foo\000.mtl")
    in
      check ("OBJ lossless PolyMesh round-trip preserves pure quads and 5-gon arities",
        PolyMesh.isPureQuads quadBack
        andalso PolyMesh.faceCount quadBack = 6
        andalso PolyMesh.faceCount ngonBack = 2
        andalso PolyMesh.faceArity (ngonBack, 0) = 5
        andalso PolyMesh.faceArity (ngonBack, 1) = 4
        andalso Mesh.triangleCount ngonMesh = 5);
      check ("OBJ PBR MTL round-trip and texture scene decoding",
        List.length matsBack = 1
        andalso approx (1.0e~6, Option.valOf (#metallic (hd matsBack)), 0.85)
        andalso approx (1.0e~6, Option.valOf (#roughness (hd matsBack)), 0.25)
        andalso Vector.length (#materials (#scene loaded)) >= 1
        andalso approx (1.0e~6, #metallicFactor (Vector.sub (#materials (#scene loaded), 0)), 0.85)
        andalso Vector.length (#images loaded) >= 2);
      check ("OBJ denyExternal and sandboxDirResolver reject traversal, absolute paths, and null bytes",
        deniedMtl andalso travUp andalso travAbs andalso travNul)
    end

  (* ---- MeshPly ---- *)

  fun testMeshPly () =
    let
      val mesh0 = Mesh.computeVertexNormals Mesh.AngleWeighted (makeQuadMeshWithAttrs ())
      val plyAsc = MeshPly.encodeMesh {
        format = MeshPly.PlyAscii, doublePrecision = false, comments = ["ascii test"]
      } mesh0
      val plyLE = MeshPly.encodeMesh {
        format = MeshPly.PlyBinaryLittle, doublePrecision = true, comments = ["le double"]
      } mesh0
      val plyBE = MeshPly.encodeMesh {
        format = MeshPly.PlyBinaryBig, doublePrecision = false, comments = ["be float"]
      } mesh0

      val decAsc = MeshPly.decodeMesh MeshPly.defaultReadOptions plyAsc
      val decLE = MeshPly.decodeMesh MeshPly.defaultReadOptions plyLE
      val decBE = MeshPly.decodeMesh MeshPly.defaultReadOptions plyBE

      (* PolyMesh round-trip *)
      val pBox = MeshPrim.polyBox {width = 1.0, height = 2.0, depth = 3.0}
      val plyPolyBytes = MeshPly.encodePoly MeshPly.defaultWriteOptions pBox
      val pBoxBack = MeshPly.decodePoly MeshPly.defaultReadOptions plyPolyBytes

      (* Point cloud round-trip *)
      val pc0 = MeshPointCloud.sampleMeshSurface {count = 40, seed = 0w7} mesh0
      val plyPcBytes = MeshPly.encodePointCloud MeshPly.defaultWriteOptions pc0
      val pcBack = MeshPly.decodePointCloud MeshIoLimits.default plyPcBytes

      (* Generic ply_document preserving custom elements and list properties *)
      val doc0 : MeshPly.ply_document = {
        header = {
          format = MeshPly.PlyBinaryBig,
          comments = ["custom doc"],
          objInfo = ["unit=meter"],
          elements = [
            {name = "vertex", count = 2,
             properties = [
               MeshPly.PropScalar {name = "x", ty = MeshPly.PlyFloat32},
               MeshPly.PropScalar {name = "y", ty = MeshPly.PlyFloat32},
               MeshPly.PropScalar {name = "z", ty = MeshPly.PlyFloat32}
             ]},
            {name = "edge", count = 1,
             properties = [
               MeshPly.PropScalar {name = "vertex1", ty = MeshPly.PlyInt32},
               MeshPly.PropScalar {name = "vertex2", ty = MeshPly.PlyInt32},
               MeshPly.PropList {name = "weights", countTy = MeshPly.PlyUInt8, itemTy = MeshPly.PlyFloat32}
             ]}
          ]
        },
        elements = [
          ("vertex", Vector.fromList [
            Vector.fromList [MeshPly.ValReal 1.0, MeshPly.ValReal 2.0, MeshPly.ValReal 3.0],
            Vector.fromList [MeshPly.ValReal 4.0, MeshPly.ValReal 5.0, MeshPly.ValReal 6.0]
          ]),
          ("edge", Vector.fromList [
            Vector.fromList [MeshPly.ValInt 0, MeshPly.ValInt 1,
              MeshPly.ValRealList (RealVector.fromList [0.25, 0.75])]
          ])
        ]
      }
      val docBytes = MeshPly.encodeDocument doc0
      val docBack = MeshPly.decodeDocument MeshIoLimits.default docBytes

      (* Streaming write/read vs in-memory parity *)
      val (sink, getPlyBytes) = ByteSink.toBytes ()
      val nv = Mesh.vertexCount mesh0
      val nt = Mesh.triangleCount mesh0
      val () = MeshPly.streamWriteMesh MeshPly.defaultWriteOptions {
        vertexCount = nv,
        faceCount = nt,
        hasNormals = true,
        hasColors = true,
        writeVertices = fn emitV =>
          let
            val ns = Option.valOf (Mesh.normals mesh0)
            val cs = Option.valOf (Mesh.colors mesh0)
            fun lp i =
              if i >= nv then ()
              else
                let
                  val p = Mesh.vertexPos (mesh0, i)
                  val n = Geom3d.vec3 (RealVector.sub (ns, 3 * i),
                                       RealVector.sub (ns, 3 * i + 1),
                                       RealVector.sub (ns, 3 * i + 2))
                  val c = (RealVector.sub (cs, 4 * i), RealVector.sub (cs, 4 * i + 1),
                           RealVector.sub (cs, 4 * i + 2), RealVector.sub (cs, 4 * i + 3))
                in
                  emitV (p, SOME n, SOME c);
                  lp (i + 1)
                end
          in
            lp 0
          end,
        writeFaces = fn emitF =>
          let
            fun lp i =
              if i >= nt then ()
              else
                let val (a, b, c) = Mesh.triangleIndices (mesh0, i)
                in emitF (Vector.fromList [a, b, c]); lp (i + 1) end
          in
            lp 0
          end
      } sink
      val () = ByteSink.close sink
      val streamPlyBytes = getPlyBytes ()
      val srcHdr = ByteSource.fromBytes streamPlyBytes
      val {header = hdrParsed, ...} = MeshPly.readHeader MeshIoLimits.default srcHdr
      val () = ByteSource.close srcHdr

      val srcStream = ByteSource.fromBytes streamPlyBytes
      val sVerts = ref 0
      val sFaces = ref 0
      val () = MeshPly.streamRead MeshPly.defaultReadOptions srcStream {
        onHeader = fn _ => (),
        onVertex = fn _ => sVerts := !sVerts + 1,
        onFace = fn _ => sFaces := !sFaces + 1
      }
      val () = ByteSource.close srcStream
      val decStreamInMem = MeshPly.decodeMesh MeshPly.defaultReadOptions streamPlyBytes
    in
      check ("PLY ASCII / binary LE (f64) / binary BE (f32) Mesh round-trips",
        Mesh.vertexCount decAsc = nv andalso Mesh.triangleCount decAsc = nt
        andalso Mesh.vertexCount decLE = nv andalso Mesh.triangleCount decLE = nt
        andalso Mesh.vertexCount decBE = nv andalso Mesh.triangleCount decBE = nt
        andalso approx (1.0e~4, #signedVolume (MeshRepair.massProperties {density = 1.0} decAsc), 6.0)
        andalso approx (1.0e~10, #signedVolume (MeshRepair.massProperties {density = 1.0} decLE), 6.0)
        andalso approx (1.0e~4, #signedVolume (MeshRepair.massProperties {density = 1.0} decBE), 6.0)
        andalso isSome (Mesh.normals decLE) andalso isSome (Mesh.colors decBE));
      check ("PLY PolyMesh and PointCloud round-trips",
        PolyMesh.isPureQuads pBoxBack
        andalso PolyMesh.faceCount pBoxBack = 6
        andalso MeshPointCloud.pointCount pcBack = 40);
      check ("PLY generic ply_document preserves custom elements and list properties",
        List.length (#elements docBack) = 2
        andalso #objInfo (#header docBack) = ["unit=meter"]
        andalso (case Vector.sub (Vector.sub (#2 (List.nth (#elements docBack, 1)), 0), 2) of
                   MeshPly.ValRealList rv => RealVector.length rv = 2
                 | _ => false));
      check ("PLY readHeader + streamWriteMesh + streamRead parity with decodeMesh",
        #format hdrParsed = MeshPly.PlyBinaryLittle
        andalso !sVerts = nv andalso !sFaces = nt
        andalso Mesh.vertexCount decStreamInMem = nv
        andalso Mesh.triangleCount decStreamInMem = nt)
    end

  (* ---- MeshOff ---- *)

  fun testMeshOff () =
    let
      val base = MeshPrim.box {width = 1.5, height = 2.0, depth = 2.5}
      val nv = Mesh.vertexCount base
      val cols = RealVector.tabulate (4 * nv, fn k =>
        if k mod 4 = 3 then 1.0 else 0.6)
      val rich = Mesh.withColors (base, SOME cols)

      val offPlain = MeshOff.encodeMesh {
        binary = false, writeNormals = false, writeColors = false, writeTexcoords = false
      } base
      val offCoff = MeshOff.encodeMesh {
        binary = false, writeNormals = false, writeColors = true, writeTexcoords = false
      } rich
      val offNoff = MeshOff.encodeMesh {
        binary = false, writeNormals = true, writeColors = false, writeTexcoords = false
      } rich
      val offCnoff = MeshOff.encodeMesh {
        binary = false, writeNormals = true, writeColors = true, writeTexcoords = false
      } rich
      val offStoff = MeshOff.encodeMesh {
        binary = false, writeNormals = false, writeColors = false, writeTexcoords = true
      } rich
      val offBin = MeshOff.encodeMesh {
        binary = true, writeNormals = true, writeColors = true, writeTexcoords = true
      } rich

      val dPlain = MeshOff.decodeMesh MeshOff.defaultReadOptions offPlain
      val dCoff = MeshOff.decodeMesh MeshOff.defaultReadOptions offCoff
      val dNoff = MeshOff.decodeMesh MeshOff.defaultReadOptions offNoff
      val dCnoff = MeshOff.decodeMesh MeshOff.defaultReadOptions offCnoff
      val dStoff = MeshOff.decodeMesh MeshOff.defaultReadOptions offStoff
      val dBin = MeshOff.decodeMesh MeshOff.defaultReadOptions offBin

      (* Pure-quad PolyMesh OFF round-trip *)
      val qBox = MeshPrim.polyBox {width = 1.0, height = 1.0, depth = 1.0}
      val qBytes = MeshOff.encodePoly MeshOff.defaultWriteOptions qBox
      val qBack = MeshOff.decodePoly MeshOff.defaultReadOptions qBytes
    in
      check ("OFF/COFF/NOFF/CNOFF/STOFF/binary OFF round-trips preserve geometry & channels",
        Mesh.triangleCount dPlain = 12
        andalso Mesh.triangleCount dCoff = 12 andalso isSome (Mesh.colors dCoff)
        andalso Mesh.triangleCount dNoff = 12 andalso isSome (Mesh.normals dNoff)
        andalso Mesh.triangleCount dCnoff = 12 andalso isSome (Mesh.colors dCnoff) andalso isSome (Mesh.normals dCnoff)
        andalso Mesh.triangleCount dStoff = 12 andalso isSome (Mesh.texcoords0 dStoff)
        andalso Mesh.triangleCount dBin = 12 andalso isSome (Mesh.normals dBin)
        andalso approx (1.0e~4, #signedVolume (MeshRepair.massProperties {density = 1.0} dBin), 7.5));
      check ("OFF PolyMesh preserves quads",
        PolyMesh.isPureQuads qBack andalso PolyMesh.faceCount qBack = 6)
    end

  fun testMeshIoErrorAndLimits () =
    let
      val src = "v 0 0 0\nf 1 2 99\n"
      val sp : SourcePos.span = {
        source = SOME "test.obj",
        startPos = {byteOffset = 8, bitOffset = 0, line = 2, column = 1},
        endPos = {byteOffset = 16, bitOffset = 0, line = 2, column = 9}
      }
      val spanErr =
        (MeshIoError.failAt (MeshError.InvalidIndex, "E_IDX", sp, "index out of range"); false)
        handle MeshError.MeshError e =>
          let val formatted = MeshIoError.formatErrorWithSource (src, e, sp)
          in
            String.isSubstring "E_IDX" formatted
            andalso String.isSubstring "test.obj:2:1" formatted
            andalso String.isSubstring "f 1 2 99" formatted
          end

      val strict = MeshIoLimits.strict
      val badZeroIo : MeshIoLimits.limits = {
        core = #core strict,
        maxBufferBytes = IntInf.fromInt 0,
        maxDecompressedBytes = #maxDecompressedBytes strict,
        maxTextureBytes = #maxTextureBytes strict,
        maxZipEntries = #maxZipEntries strict,
        maxDracoSymbols = #maxDracoSymbols strict
      }
      val validateOk =
        (MeshIoLimits.validate MeshIoLimits.strict;
         MeshIoLimits.validate MeshIoLimits.default;
         MeshIoLimits.validate MeshIoLimits.permissive;
         MeshIoLimits.validate MeshIoLimits.unlimited;
         true)
        andalso expectMeshError (MeshError.LimitExceeded, fn () => MeshIoLimits.validate badZeroIo)
    in
      check ("MeshIoError failAt and formatErrorWithSource", spanErr);
      check ("MeshIoLimits validate rejects zero/negative caps", validateOk)
    end

  fun testStlHardening () =
    let
      (* Strict float parsing: "1.e2" = 100.0, "1." = 1.0; reject ~1.0, 1.0abc, NaN, Inf *)
      val sciAscii = String.concat [
        "solid sci\n",
        "  facet normal 0 0 1\n",
        "    outer loop\n",
        "      vertex 0. 0 0\n",
        "      vertex 1.e2 0 0\n",
        "      vertex 0 1. 0\n",
        "    endloop\n",
        "  endfacet\n",
        "endsolid sci\n"
      ]
      val sciMesh = MeshStl.decodeString {
        limits = MeshIoLimits.default,
        weldTolerance = NONE,
        decodeVisCamColors = false,
        strictCounts = true
      } sciAscii
      val sciV1 = Mesh.vertexPos (sciMesh, 1)
      val sciV2 = Mesh.vertexPos (sciMesh, 2)

      fun mkBadFloatStl tok =
        "solid b\nfacet normal 0 0 1\nouter loop\nvertex " ^ tok
        ^ " 0 0\nvertex 1 0 0\nvertex 0 1 0\nendloop\nendfacet\nendsolid b\n"
      val rejTilde = expectMeshError (MeshError.Syntax, fn () =>
        MeshStl.decodeString MeshStl.defaultReadOptions (mkBadFloatStl "~1.0"))
      val rejTrail = expectMeshError (MeshError.Syntax, fn () =>
        MeshStl.decodeString MeshStl.defaultReadOptions (mkBadFloatStl "1.0abc"))
      val rejNan = expectMeshError (MeshError.Degenerate, fn () =>
        MeshStl.decodeString MeshStl.defaultReadOptions (mkBadFloatStl "NaN"))
      val rejInf = expectMeshError (MeshError.Degenerate, fn () =>
        MeshStl.decodeString MeshStl.defaultReadOptions (mkBadFloatStl "Infinity"))

      (* CR-only line endings & UTF-8 BOM in both decodeString and streamRead *)
      val bomPrefix = Byte.bytesToString (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF])
      val crBomAscii =
        bomPrefix
        ^ "solid cr\rfacet normal 0 0 1\router loop\r"
        ^ "vertex 0 0 0\rvertex 1 0 0\rvertex 0 1 0\r"
        ^ "endloop\rendfacet\rendsolid cr\r"
      val crMesh = MeshStl.decodeString MeshStl.defaultReadOptions crBomAscii
      val crSrc = ByteSource.fromBytes (Byte.stringToBytes crBomAscii)
      val crStreamCnt = MeshStl.streamRead MeshStl.defaultReadOptions crSrc (fn (_, n) => n + 1) 0
      val () = ByteSource.close crSrc

      (* Empty ASCII STL without 'solid' rejected with Syntax *)
      val emptyRej = expectMeshError (MeshError.Syntax, fn () =>
        MeshStl.decodeString MeshStl.defaultReadOptions "   \n  \r\n")

      (* Truncated binary STL whose 80-byte header starts with "solid " + NUL bytes *)
      val solidBombArr = Word8Array.array (84, 0w0)
      val hdrStr = "solid binary_bomb_hdr"
      val () = CharVector.appi (fn (i, c) =>
        Word8Array.update (solidBombArr, i, Byte.charToByte c)) hdrStr
      val () = Binary.setU32LE (solidBombArr, 80, 0wx000F4240) (* 1,000,000 tris, truncated *)
      val solidBombVec = Word8Array.vector solidBombArr
      val solidBombFmt = MeshStl.detectFormat solidBombVec
      val solidBombDecRej = expectMeshErrorAny ([MeshError.Format, MeshError.LimitExceeded], fn () =>
        MeshStl.decode MeshStl.defaultReadOptions solidBombVec)
      val solidBombSrc = ByteSource.fromBytes solidBombVec
      val solidBombStreamRej = expectMeshErrorAny ([MeshError.Format, MeshError.LimitExceeded], fn () =>
        MeshStl.streamRead MeshStl.defaultReadOptions solidBombSrc (fn (_, n) => n + 1) 0)
      val () = ByteSource.close solidBombSrc

      (* streamWrite sanitizes non-finite normals so re-decoding succeeds *)
      val nanVal = Option.valOf (Real.fromString "nan")
      val nanFac : MeshStl.facet = {
        normal = Geom3d.vec3 (nanVal, 0.0, 0.0),
        v0 = Geom3d.pt3 (0.0, 0.0, 0.0),
        v1 = Geom3d.pt3 (1.0, 0.0, 0.0),
        v2 = Geom3d.pt3 (0.0, 1.0, 0.0),
        attr = 0w0
      }
      val (ascSink, getAscBytes) = ByteSink.toBytes ()
      val () = MeshStl.streamWrite {
        format = MeshStl.StlAscii, header = "sanitized", encodeVisCamColors = false
      } {triangleCount = SOME 1, writeFacets = fn emit => emit nanFac} ascSink
      val () = ByteSink.close ascSink
      val sanAscMesh = MeshStl.decode MeshStl.defaultReadOptions (getAscBytes ())
      val (binSink, getBinBytes) = ByteSink.toBytes ()
      val () = MeshStl.streamWrite {
        format = MeshStl.StlBinary, header = "sanitized", encodeVisCamColors = false
      } {triangleCount = SOME 1, writeFacets = fn emit => emit nanFac} binSink
      val () = ByteSink.close binSink
      val sanBinMesh = MeshStl.decode MeshStl.defaultReadOptions (getBinBytes ())
    in
      check ("STL strict real parsing handles 1.e2/1. and rejects ~1.0, trailing garbage, NaN, Inf",
        approx (1.0e~9, #x sciV1, 100.0)
        andalso approx (1.0e~9, #y sciV2, 1.0)
        andalso rejTilde andalso rejTrail andalso rejNan andalso rejInf);
      check ("STL handles CR-only & UTF-8 BOM in decodeString/streamRead and rejects empty ASCII",
        Mesh.triangleCount crMesh = 1
        andalso crStreamCnt = 1
        andalso emptyRej);
      check ("STL detects truncated binary starting with 'solid ' + NUL as StlBinary and rejects it",
        solidBombFmt = MeshStl.StlBinary
        andalso solidBombDecRej
        andalso solidBombStreamRej);
      check ("STL streamWrite sanitizes non-finite normals for ASCII and binary output",
        Mesh.triangleCount sanAscMesh = 1 andalso Mesh.triangleCount sanBinMesh = 1)
    end

  fun testObjHardening () =
    let
      (* Comment ending with backslash must NOT swallow the following vertex line *)
      val commentBsObj = String.concat [
        "# comment ending with backslash \\\n",
        "v 0 0 0\n",
        "v 1.e2 0 0\n",
        "v 0 1. 0\n",
        "vn 0 0 1\n",
        "f -3//-1 -2//-1 -1//-1\n"
      ]
      val bomPrefix = Byte.bytesToString (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF])
      val cmMesh = MeshObj.decodeMesh MeshObj.defaultReadOptions (bomPrefix ^ commentBsObj)
      val cmV1 = Mesh.vertexPos (cmMesh, 1)
      val cmV2 = Mesh.vertexPos (cmMesh, 2)

      (* Long backslash continuation chain (non-quadratic O(N) concatenation) *)
      val longContParts = List.tabulate (300, fn _ => " \\\n")
      val longContObj = "v 0" ^ String.concat longContParts ^ " 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n"
      val longContMesh = MeshObj.decodeMesh MeshObj.defaultReadOptions longContObj

      (* Strict numeric rejections: ~, trailing junk, huge index overflow, homogeneous w overflow *)
      val rejTilde = expectMeshError (MeshError.Syntax, fn () =>
        MeshObj.decodeMesh MeshObj.defaultReadOptions "v ~1.0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n")
      val rejTrail = expectMeshError (MeshError.Syntax, fn () =>
        MeshObj.decodeMesh MeshObj.defaultReadOptions "v 1.0abc 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n")
      val rejIdxOv = expectMeshError (MeshError.InvalidIndex, fn () =>
        MeshObj.decodeMesh MeshObj.defaultReadOptions
          "v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 999999999999999999999999\n")
      val rejHomOv = expectMeshError (MeshError.Degenerate, fn () =>
        MeshObj.decodeMesh MeshObj.defaultReadOptions
          "v 1e308 0 0 1e-10\nv 1 0 0\nv 0 1 0\nf 1 2 3\n")

      (* MTL option parsing: -o 0 0 01_albedo.png must NOT swallow 01_albedo.png *)
      val mtlText = "newmtl m0\nmap_Kd -o 0 0 01_albedo.png\n"
      val mtls = MeshObj.decodeMtl MeshIoLimits.default mtlText
      val mapOk =
        case mtls of
          [m] => #mapDiffuse m = SOME "01_albedo.png"
        | _ => false

      (* Multi-object decodeScene compacts vertices per object instead of duplicating all vertices *)
      val multiObj = String.concat [
        "o objA\n",
        "v 0 0 0\nv 1 0 0\nv 0 1 0\n",
        "f 1 2 3\n",
        "o objB\n",
        "v 10 0 0\nv 11 0 0\nv 10 1 0\n",
        "f 4 5 6\n"
      ]
      val loadedMulti = MeshObj.decodeScene MeshObj.defaultReadOptions multiObj
      val ms = #meshes (#scene loadedMulti)
      val compactOk =
        Vector.length ms = 2
        andalso Mesh.vertexCount (Vector.sub (ms, 0)) = 3
        andalso Mesh.vertexCount (Vector.sub (ms, 1)) = 3
        andalso approx (1.0e~9, #x (Mesh.vertexPos (Vector.sub (ms, 1), 0)), 10.0)
    in
      check ("OBJ strips BOM, ignores '# comment \\', handles 1.e2/1. and negative v//vn indices",
        Mesh.triangleCount cmMesh = 1
        andalso approx (1.0e~9, #x cmV1, 100.0)
        andalso approx (1.0e~9, #y cmV2, 1.0)
        andalso Mesh.triangleCount longContMesh = 1);
      check ("OBJ rejects ~float, trailing garbage, huge int overflow, and homogeneous w overflow",
        rejTilde andalso rejTrail andalso rejIdxOv andalso rejHomOv);
      check ("OBJ MTL -o option does not swallow digit-prefixed filename and multi-object compacts verts",
        mapOk andalso compactOk)
    end

  fun testPlyHardening () =
    let
      (* ASCII negative integer formatting uses '-' not '~', and round-trips cleanly *)
      val negDoc : MeshPly.ply_document = {
        header = {
          format = MeshPly.PlyAscii,
          comments = ["line1\nline2"],
          objInfo = ["k=v"],
          elements = [
            {name = "vertex", count = 3,
             properties = [
               MeshPly.PropScalar {name = "x", ty = MeshPly.PlyFloat32},
               MeshPly.PropScalar {name = "y", ty = MeshPly.PlyFloat32},
               MeshPly.PropScalar {name = "z", ty = MeshPly.PlyFloat32},
               MeshPly.PropScalar {name = "tag", ty = MeshPly.PlyInt32}
             ]},
            {name = "tristrips", count = 1,
             properties = [
               MeshPly.PropList {name = "vertex_indices", countTy = MeshPly.PlyInt32, itemTy = MeshPly.PlyInt32}
             ]}
          ]
        },
        elements = [
          ("vertex", Vector.fromList [
            Vector.fromList [MeshPly.ValReal 0.0, MeshPly.ValReal 0.0, MeshPly.ValReal 0.0, MeshPly.ValInt ~5],
            Vector.fromList [MeshPly.ValReal 1.0, MeshPly.ValReal 0.0, MeshPly.ValReal 0.0, MeshPly.ValInt ~1],
            Vector.fromList [MeshPly.ValReal 0.0, MeshPly.ValReal 1.0, MeshPly.ValReal 0.0, MeshPly.ValInt 7]
          ]),
          ("tristrips", Vector.fromList [
            Vector.fromList [MeshPly.ValIntList (Vector.fromList [0, 1, 2, ~1])]
          ])
        ]
      }
      val negBytes = MeshPly.encodeDocument negDoc
      val negText = Byte.bytesToString negBytes
      val noTildeInAscii = not (String.isSubstring "~" negText)
      val negBack = MeshPly.decodeDocument MeshIoLimits.default negBytes
      val negTagOk =
        case Vector.sub (Vector.sub (#2 (List.nth (#elements negBack, 0)), 0), 3) of
          MeshPly.ValInt ~5 => true
        | _ => false
      val negMesh = MeshPly.decodeMesh MeshPly.defaultReadOptions negBytes

      (* Uppercase COMMENT/OBJ_INFO, CR-only line endings, and 1.e2 scientific floats *)
      val crPlyStr =
        "ply\rformat ascii 1.0\rCOMMENT Hello World\rOBJ_INFO key=val\r"
        ^ "element vertex 3\rproperty float x\rproperty float y\rproperty float z\r"
        ^ "element face 1\rproperty list uchar int vertex_indices\rend_header\r"
        ^ "0. 0 0\r1.e2 0 0\r0 1. 0\r3 0 1 2\r"
      val crDoc = MeshPly.decodeDocument MeshIoLimits.default (Byte.stringToBytes crPlyStr)
      val crMesh = MeshPly.decodeMesh MeshPly.defaultReadOptions (Byte.stringToBytes crPlyStr)
      val crHdr = #header crDoc
      val crOk =
        #comments crHdr = ["Hello World"]
        andalso #objInfo crHdr = ["key=val"]
        andalso Mesh.triangleCount crMesh = 1
        andalso approx (1.0e~5, #x (Mesh.vertexPos (crMesh, 1)), 100.0)

      (* Header & payload adversarial rejections *)
      val dupFmt = Byte.stringToBytes
        "ply\nformat ascii 1.0\nformat ascii 1.0\nelement vertex 0\nend_header\n"
      val dupFmtRej = expectMeshError (MeshError.Format, fn () =>
        MeshPly.decodeDocument MeshIoLimits.default dupFmt)

      val zeroPropNonZero = Byte.stringToBytes
        "ply\nformat ascii 1.0\nelement bogus 5\nend_header\n"
      val zeroPropRej = expectMeshError (MeshError.Format, fn () =>
        MeshPly.decodeDocument MeshIoLimits.default zeroPropNonZero)

      val hugeCountPly = Byte.stringToBytes
        "ply\nformat ascii 1.0\nelement vertex 9999999999999999999999999\nproperty float x\nend_header\n"
      val hugeCountRej = expectMeshError (MeshError.LimitExceeded, fn () =>
        MeshPly.decodeDocument MeshIoLimits.default hugeCountPly)

      val asciiBombPly = Byte.stringToBytes
        "ply\nformat ascii 1.0\nelement vertex 1000000\nproperty float x\nproperty float y\nproperty float z\nend_header\n0 0 0\n"
      val asciiBombRej = expectMeshErrorAny ([MeshError.Format, MeshError.LimitExceeded], fn () =>
        MeshPly.decodeDocument MeshIoLimits.default asciiBombPly)

      val negUnsignedPly = Byte.stringToBytes
        "ply\nformat ascii 1.0\nelement vertex 1\nproperty float x\nproperty float y\nproperty float z\nproperty uchar red\nend_header\n0 0 0 -1\n"
      val negUnsignedRej = expectMeshError (MeshError.Format, fn () =>
        MeshPly.decodeDocument MeshIoLimits.default negUnsignedPly)

      val asciiListBombPly = Byte.stringToBytes
        "ply\nformat ascii 1.0\nelement face 1\nproperty list int int vertex_indices\nend_header\n50000 0 1\n"
      val asciiListBombRej = expectMeshErrorAny ([MeshError.Format, MeshError.LimitExceeded], fn () =>
        MeshPly.decodeDocument MeshIoLimits.default asciiListBombPly)

      (* Binary PLY encodePoly with 260-gon auto-selects uint16 list count and round-trips *)
      val nPoly = 260
      val polyPos = RealVector.tabulate (3 * nPoly, fn k =>
        let
          val vi = k div 3
          val ang = 6.283185307179586 * Real.fromInt vi / Real.fromInt nPoly
        in
          case k mod 3 of 0 => Math.cos ang | 1 => Math.sin ang | _ => 0.0
        end)
      val poly260 = PolyMesh.fromRaw {
        name = NONE,
        positions = polyPos,
        normals = NONE,
        texcoords = NONE,
        colors = NONE,
        faceOffsets = Vector.fromList [0, nPoly],
        facePositions = Vector.tabulate (nPoly, fn i => i),
        faceNormals = NONE,
        faceTexcoords = NONE,
        faceColors = NONE,
        faceMaterialIds = NONE,
        faceSmoothingGroups = NONE
      }
      val poly260Bytes = MeshPly.encodePoly MeshPly.defaultWriteOptions poly260
      val poly260Back = MeshPly.decodePoly MeshPly.defaultReadOptions poly260Bytes

      (* encodeDocument rejects header/row count mismatch *)
      val mismatchDoc : MeshPly.ply_document = {
        header = {
          format = MeshPly.PlyAscii,
          comments = [],
          objInfo = [],
          elements = [{name = "vertex", count = 2,
                       properties = [MeshPly.PropScalar {name = "x", ty = MeshPly.PlyFloat32}]}]
        },
        elements = [("vertex", Vector.fromList [Vector.fromList [MeshPly.ValReal 0.0]])]
      }
      val mismatchRej = expectMeshError (MeshError.Format, fn () =>
        MeshPly.encodeDocument mismatchDoc)
    in
      check ("PLY ASCII negative integers emit '-' not '~' and round-trip with tristrips",
        noTildeInAscii andalso negTagOk andalso Mesh.triangleCount negMesh = 1);
      check ("PLY handles CR-only endings, uppercase COMMENT/OBJ_INFO, and 1.e2 floats", crOk);
      check ("PLY rejects dup format, 0-prop elements, count overflow, ASCII/list bombs, neg unsigned",
        dupFmtRej andalso zeroPropRej andalso hugeCountRej
        andalso asciiBombRej andalso negUnsignedRej andalso asciiListBombRej);
      check ("PLY binary encodePoly auto-upgrades list count for 260-gon and encodeDocument validates rows",
        PolyMesh.faceCount poly260Back = 1
        andalso PolyMesh.faceArity (poly260Back, 0) = 260
        andalso mismatchRej)
    end

  fun testOffHardening () =
    let
      (* Inline counts on header line, CR-only line endings, UTF-8 BOM, and 1.e2/1. floats *)
      val bomPrefix = Byte.bytesToString (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF])
      val inlineOff = bomPrefix ^ "OFF 3 1 0\r0. 0 0\r1.e2 0 0\r0 1. 0\r3 0 1 2\r"
      val inlineMesh = MeshOff.decodeMesh MeshOff.defaultReadOptions (Byte.stringToBytes inlineOff)
      val inlineOk =
        Mesh.triangleCount inlineMesh = 1
        andalso approx (1.0e~9, #x (Mesh.vertexPos (inlineMesh, 1)), 100.0)
        andalso approx (1.0e~9, #y (Mesh.vertexPos (inlineMesh, 2)), 1.0)

      (* Tiny-file ASCII OFF count bomb rejected BEFORE pre-allocation *)
      val offBomb = Byte.stringToBytes "STCNOFF\n1000000 1000000 0\n"
      val offBombRej = expectMeshErrorAny ([MeshError.Format, MeshError.LimitExceeded], fn () =>
        MeshOff.decodeMesh MeshOff.defaultReadOptions offBomb)

      (* Overflowing count string, ~float, trailing garbage, 4OFF w overflow *)
      val offOvRej = expectMeshError (MeshError.LimitExceeded, fn () =>
        MeshOff.decodeMesh MeshOff.defaultReadOptions
          (Byte.stringToBytes "OFF\n999999999999999999999999 0 0\n"))
      val offBadFloatRej = expectMeshError (MeshError.Syntax, fn () =>
        MeshOff.decodeMesh MeshOff.defaultReadOptions
          (Byte.stringToBytes "OFF\n1 0 0\n~1.0 0 0\n"))
      val off4OvRej = expectMeshError (MeshError.Degenerate, fn () =>
        MeshOff.decodeMesh MeshOff.defaultReadOptions
          (Byte.stringToBytes "4OFF\n1 0 0\n1e308 0 0 1e-10\n"))

      (* encodePoly omits per-vertex NOFF normals when faceNormals <> facePositions *)
      val splitNormPoly = PolyMesh.fromRaw {
        name = NONE,
        positions = RealVector.fromList [0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  0.0, 1.0, 0.0],
        normals = SOME (RealVector.fromList [0.0, 0.0, 1.0,  0.0, 1.0, 0.0,  1.0, 0.0, 0.0]),
        texcoords = NONE,
        colors = NONE,
        faceOffsets = Vector.fromList [0, 3],
        facePositions = Vector.fromList [0, 1, 2],
        faceNormals = SOME (Vector.fromList [2, 1, 0]),
        faceTexcoords = NONE,
        faceColors = NONE,
        faceMaterialIds = NONE,
        faceSmoothingGroups = NONE
      }
      val splitOffBytes = MeshOff.encodePoly {
        binary = false, writeNormals = true, writeColors = false, writeTexcoords = false
      } splitNormPoly
      val splitOffBack = MeshOff.decodePoly MeshOff.defaultReadOptions splitOffBytes
    in
      check ("OFF supports inline header counts, CR-only endings, UTF-8 BOM, and 1.e2/1. floats", inlineOk);
      check ("OFF rejects tiny-file count bomb, int overflow, ~float, and 4OFF division overflow",
        offBombRej andalso offOvRej andalso offBadFloatRej andalso off4OvRej);
      check ("OFF encodePoly does not emit scrambled normals when faceNormals <> facePositions",
        PolyMesh.faceCount splitOffBack = 1
        andalso not (Option.isSome (#normals (PolyMesh.toRaw splitOffBack))))
    end

  val tests =
    Test.describe "mesh/io/stl-obj-ply-off"
      [Test.it "MeshIoError-and-MeshIoLimits" testMeshIoErrorAndLimits,
       Test.it "MeshStl" testMeshStl,
       Test.it "MeshObj" testMeshObj,
       Test.it "MeshPly" testMeshPly,
       Test.it "MeshOff" testMeshOff,
       Test.it "MeshStl-hardening" testStlHardening,
       Test.it "MeshObj-hardening" testObjHardening,
       Test.it "MeshPly-hardening" testPlyHardening,
       Test.it "MeshOff-hardening" testOffHardening]
end

structure MeshIoCoreFormatsTestsMain =
  Main (struct val name = "mesh/io/stl-obj-ply-off" val tests = MeshIoCoreFormatsTests.tests end)
val () = MeshIoCoreFormatsTestsMain.main ()
