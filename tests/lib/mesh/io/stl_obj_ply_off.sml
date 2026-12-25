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

  val tests =
    Test.describe "mesh/io/stl-obj-ply-off"
      [Test.it "MeshIoError-and-MeshIoLimits" testMeshIoErrorAndLimits,
       Test.it "MeshStl" testMeshStl,
       Test.it "MeshObj" testMeshObj,
       Test.it "MeshPly" testMeshPly,
       Test.it "MeshOff" testMeshOff]
end

structure MeshIoCoreFormatsTestsMain =
  Main (struct val name = "mesh/io/stl-obj-ply-off" val tests = MeshIoCoreFormatsTests.tests end)
val () = MeshIoCoreFormatsTestsMain.main ()
