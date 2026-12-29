(* libraries: test/unit test/property random collections binary io compress zip xml image png geom2d geom3d mesh mesh/geom *)
(* Unit and property tests for Mesh3mf, MeshOptCodec, and MeshDraco. *)
structure MeshIoThreemfCompressTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectMeshError (cat : MeshError.category, f : unit -> 'a) : bool =
    (f (); false)
    handle MeshError.MeshError e => #category e = cat

  fun expectMeshErrorAny (cats : MeshError.category list, f : unit -> 'a) : bool =
    (f (); false)
    handle MeshError.MeshError e => List.exists (fn c => c = #category e) cats

  fun makeImg (w : int, h : int, r : real, g : real, b : real) : Image.t =
    Image.tabulate {
      width = w,
      height = h,
      layout = Image.Rgba8,
      colorSpace = Image.SRgb,
      alpha = Image.Opaque
    } (fn _ => (r, g, b, 1.0))

  (* ---- Mesh3mf ---- *)

  fun testMesh3mf () =
    let
      (* Build a multi-object assembly:
         mesh 0: colored box (colorgroup)
         mesh 1: textured box (texture2dgroup + PNG texture)
         mesh 2: plain box with basematerials
         arranged in a transformed parent -> child hierarchy *)
      val boxColor0 = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val nv0 = Mesh.vertexCount boxColor0
      val cols0 = RealVector.tabulate (4 * nv0, fn k =>
        case k mod 4 of 0 => 0.9 | 1 => 0.2 | 2 => 0.3 | _ => 1.0)
      val meshColored = Mesh.withColors (Mesh.withName (boxColor0, SOME "colored_box"), SOME cols0)

      val boxTex0 = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val meshTextured = Mesh.withMaterialIds (Mesh.withName (boxTex0, SOME "textured_box"),
        SOME (Vector.tabulate (Mesh.triangleCount boxTex0, fn _ => 1)))

      val meshBaseMat = Mesh.withMaterialIds (
        Mesh.withName (MeshPrim.box {width = 0.5, height = 0.5, depth = 0.5}, SOME "base_box"),
        SOME (Vector.tabulate (Mesh.triangleCount boxTex0, fn _ => 0)))

      val matRed : MeshScene.pbr_material = {
        name = SOME "red_base",
        baseColorFactor = (0.85, 0.15, 0.15, 1.0),
        baseColorTexture = NONE,
        metallicFactor = 0.0,
        roughnessFactor = 0.8,
        metallicRoughnessTexture = NONE,
        normalTexture = NONE,
        occlusionTexture = NONE,
        emissiveFactor = (0.0, 0.0, 0.0),
        emissiveStrength = 1.0,
        emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaOpaque,
        doubleSided = false,
        unlit = false,
        ior = 1.5,
        specularFactor = 1.0,
        specularColorFactor = (1.0, 1.0, 1.0),
        transmissionFactor = 0.0,
        clearcoatFactor = 0.0,
        clearcoatRoughnessFactor = 0.0,
        sheenColorFactor = (0.0, 0.0, 0.0),
        sheenRoughnessFactor = 0.0
      }

      val matTextured : MeshScene.pbr_material = {
        name = SOME "tex_mat",
        baseColorFactor = (1.0, 1.0, 1.0, 1.0),
        baseColorTexture = SOME {textureIndex = 0, texCoord = 0, scale = 1.0, transform = NONE},
        metallicFactor = 0.0,
        roughnessFactor = 1.0,
        metallicRoughnessTexture = NONE,
        normalTexture = NONE,
        occlusionTexture = NONE,
        emissiveFactor = (0.0, 0.0, 0.0),
        emissiveStrength = 1.0,
        emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaOpaque,
        doubleSided = false,
        unlit = false,
        ior = 1.5,
        specularFactor = 1.0,
        specularColorFactor = (1.0, 1.0, 1.0),
        transmissionFactor = 0.0,
        clearcoatFactor = 0.0,
        clearcoatRoughnessFactor = 0.0,
        sheenColorFactor = (0.0, 0.0, 0.0),
        sheenRoughnessFactor = 0.0
      }

      val rootNode : MeshScene.scene_node = {
        name = SOME "assembly_root",
        transform = MeshScene.TransformTrs {
          translation = Geom3d.vec3 (2.0, 0.0, 0.0),
          rotation = Geom3d.quatIdentity,
          scale = Geom3d.vec3 (1.0, 1.0, 1.0)
        },
        children = Vector.fromList [1, 2],
        meshIndex = SOME 0,
        skinIndex = NONE,
        cameraIndex = NONE,
        lightIndex = NONE,
        morphWeights = NONE,
        instanceTransforms = NONE
      }
      val childTex : MeshScene.scene_node = {
        name = SOME "child_tex",
        transform = MeshScene.TransformTrs {
          translation = Geom3d.vec3 (0.0, 3.0, 0.0),
          rotation = Geom3d.quatIdentity,
          scale = Geom3d.vec3 (1.0, 1.0, 1.0)
        },
        children = Vector.fromList [],
        meshIndex = SOME 1,
        skinIndex = NONE,
        cameraIndex = NONE,
        lightIndex = NONE,
        morphWeights = NONE,
        instanceTransforms = NONE
      }
      val childBase : MeshScene.scene_node = {
        name = SOME "child_base",
        transform = MeshScene.TransformTrs {
          translation = Geom3d.vec3 (0.0, ~2.0, 0.0),
          rotation = Geom3d.quatIdentity,
          scale = Geom3d.vec3 (1.0, 1.0, 1.0)
        },
        children = Vector.fromList [],
        meshIndex = SOME 2,
        skinIndex = NONE,
        cameraIndex = NONE,
        lightIndex = NONE,
        morphWeights = NONE,
        instanceTransforms = NONE
      }

      val scene0 : MeshScene.scene = {
        name = SOME "3mf_assembly",
        meshes = Vector.fromList [meshColored, meshTextured, meshBaseMat],
        materials = Vector.fromList [matRed, matTextured],
        images = Vector.fromList [{name = SOME "tex0", uri = SOME "/3D/Textures/tex0.png", mimeType = SOME "image/png"}],
        textures = Vector.fromList [{name = SOME "tex0", imageIndex = 0, samplerIndex = NONE}],
        samplers = Vector.fromList [MeshScene.defaultSampler],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = Vector.fromList [rootNode, childTex, childBase],
        roots = Vector.fromList [0],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }

      val model0 : Mesh3mf.model_3mf = {
        unit = Mesh3mf.Centimeter,
        metadata = [("Title", "AssemblyTest")],
        scene = scene0,
        images = Vector.fromList [SOME (makeImg (4, 4, 0.2, 0.6, 0.9))]
      }

      val bytes = Mesh3mf.encode {
        unit = Mesh3mf.Centimeter,
        title = SOME "AssemblyTest",
        designer = SOME "Rune",
        compressLevel = 6
      } model0

      val decRaw = Mesh3mf.decode {
        limits = MeshIoLimits.default,
        scaleToMeters = false,
        loadTextures = true
      } bytes
      val decMeters = Mesh3mf.decode {
        limits = MeshIoLimits.default,
        scaleToMeters = true,
        loadTextures = true
      } bytes
      val flatRaw = Mesh3mf.decodeMesh {
        limits = MeshIoLimits.default,
        scaleToMeters = false,
        loadTextures = false
      } bytes
      val flatMeters = Mesh3mf.decodeMesh {
        limits = MeshIoLimits.default,
        scaleToMeters = true,
        loadTextures = false
      } bytes

      (* Unit scale factors *)
      val unitsOk =
        approx (1.0e~12, Mesh3mf.unitToMeters Mesh3mf.Micron, 1.0e~6)
        andalso approx (1.0e~12, Mesh3mf.unitToMeters Mesh3mf.Millimeter, 1.0e~3)
        andalso approx (1.0e~12, Mesh3mf.unitToMeters Mesh3mf.Centimeter, 1.0e~2)
        andalso approx (1.0e~12, Mesh3mf.unitToMeters Mesh3mf.Inch, 0.0254)
        andalso approx (1.0e~12, Mesh3mf.unitToMeters Mesh3mf.Foot, 0.3048)
        andalso approx (1.0e~12, Mesh3mf.unitToMeters Mesh3mf.Meter, 1.0)

      val volRaw = #signedVolume (MeshRepair.massProperties {density = 1.0} flatRaw)
      val volMeters = #signedVolume (MeshRepair.massProperties {density = 1.0} flatMeters)

      (* XML DOCTYPE / entity DoS rejection inside 3MF *)
      val evilXml = String.concat [
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n",
        "<!DOCTYPE model [ <!ENTITY lol \"lol\"> ]>\n",
        "<model unit=\"millimeter\" xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">",
        "<resources/><build/></model>\n"
      ]
      val relsXml = String.concat [
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">",
        "<Relationship Target=\"/3D/3dmodel.model\" Id=\"rel0\" ",
        "Type=\"http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel\"/>",
        "</Relationships>"
      ]
      val evilZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "_rels/.rels", data = Byte.stringToBytes relsXml},
        {header = Zip.makeEntryHeader "3D/3dmodel.model", data = Byte.stringToBytes evilXml}
      ]
      val doctypeRejected = expectMeshErrorAny ([MeshError.ExternalRef, MeshError.Syntax, MeshError.Format],
        fn () => Mesh3mf.decode Mesh3mf.defaultReadOptions evilZip)

      (* ZIP bomb rejection via entry count / decompressed size cap *)
      val bigPayload = Word8Vector.tabulate (8192, fn _ => 0wx41)
      val bombZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "_rels/.rels", data = Byte.stringToBytes relsXml},
        {header = Zip.makeEntryHeader "3D/3dmodel.model", data = bigPayload}
      ]
      val baseLim = MeshIoLimits.strict
      val tightLim : MeshIoLimits.limits = {
        core = #core baseLim,
        maxBufferBytes = #maxBufferBytes baseLim,
        maxDecompressedBytes = IntInf.fromInt 1024,
        maxTextureBytes = #maxTextureBytes baseLim,
        maxZipEntries = #maxZipEntries baseLim,
        maxDracoSymbols = #maxDracoSymbols baseLim
      }
      val zipBombRejected = expectMeshError (MeshError.LimitExceeded, fn () =>
        Mesh3mf.decode {limits = tightLim, scaleToMeters = false, loadTextures = false} bombZip)
    in
      check ("3MF assembly, basematerials, colorgroup, texture2dgroup round-trip",
        #unit decRaw = Mesh3mf.Centimeter
        andalso Mesh.triangleCount flatRaw = 36
        andalso Vector.length (#images decRaw) >= 1
        andalso isSome (Vector.sub (#images decRaw, 0))
        andalso Vector.length (#materials (#scene decRaw)) >= 1);
      check ("3MF unit scaling to meters scales volume by 1e-6 for Centimeter",
        unitsOk
        andalso approx (1.0e~4, volRaw, 2.125)
        andalso approx (1.0e~10, volMeters, 2.125e~6)
        andalso Vector.length (#meshes (#scene decMeters)) >= 1);
      check ("3MF rejects XML DOCTYPE entities and ZIP decompression bombs",
        doctypeRejected andalso zipBombRejected)
    end

  (* ---- MeshOptCodec ---- *)

  fun testMeshOptCodec () =
    let
      (* v0 and v1 ModeAttributes bit-exact round-trip *)
      val count = 137
      val stride = 12
      val rawV = Word8Vector.tabulate (count * stride, fn i =>
        Word8.fromInt ((i * 37 + (i div 12) * 13) mod 256))
      val encV0 = MeshOptCodec.encodeBuffer {
        count = count, byteStride = stride,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterNone, version = 0
      } rawV
      val decV0 = MeshOptCodec.decodeBuffer {
        limits = MeshIoLimits.default, count = count, byteStride = stride,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterNone
      } encV0
      val encV1 = MeshOptCodec.encodeBuffer {
        count = count, byteStride = stride,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterNone, version = 1
      } rawV
      val decV1 = MeshOptCodec.decodeBuffer {
        limits = MeshIoLimits.default, count = count, byteStride = stride,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterNone
      } encV1

      (* ModeTriangles 16-bit & 32-bit index buffers (exact up to cyclic triangle rotation) *)
      val sph = MeshPrim.icoSphere {radius = 1.0, subdivisions = 1}
      val nt = Mesh.triangleCount sph
      val idxs = Mesh.indices sph
      val idxCount = Vector.length idxs
      fun sameTriRot (aBytes, bBytes, idxSize, t) =
        let
          fun get k =
            if idxSize = 2 then Binary.getU16LE (aBytes, (3 * t + k) * 2)
            else Word32.toInt (Binary.getU32LE (aBytes, (3 * t + k) * 4))
          fun getB k =
            if idxSize = 2 then Binary.getU16LE (bBytes, (3 * t + k) * 2)
            else Word32.toInt (Binary.getU32LE (bBytes, (3 * t + k) * 4))
          val a0 = get 0
          val a1 = get 1
          val a2 = get 2
          val b0 = getB 0
          val b1 = getB 1
          val b2 = getB 2
        in
          (a0 = b0 andalso a1 = b1 andalso a2 = b2)
          orelse (a1 = b0 andalso a2 = b1 andalso a0 = b2)
          orelse (a2 = b0 andalso a0 = b1 andalso a1 = b2)
        end
      val idx16Bytes =
        let val a = Word8Array.array (idxCount * 2, 0w0)
        in Vector.appi (fn (i, v) => Binary.setU16LE (a, 2 * i, v)) idxs;
           Word8Array.vector a
        end
      val idx32Bytes =
        let val a = Word8Array.array (idxCount * 4, 0w0)
        in Vector.appi (fn (i, v) => Binary.setU32LE (a, 4 * i, Word32.fromInt v)) idxs;
           Word8Array.vector a
        end
      val encI16 = MeshOptCodec.encodeIndexBuffer {indexCount = idxCount, indexSize = 2} idx16Bytes
      val decI16 = MeshOptCodec.decodeIndexBuffer {limits = MeshIoLimits.default, indexCount = idxCount, indexSize = 2} encI16
      val encI32 = MeshOptCodec.encodeIndexBuffer {indexCount = idxCount, indexSize = 4} idx32Bytes
      val decI32 = MeshOptCodec.decodeIndexBuffer {limits = MeshIoLimits.default, indexCount = idxCount, indexSize = 4} encI32
      val tri16Ok =
        Word8Vector.length decI16 = Word8Vector.length idx16Bytes
        andalso List.all (fn t => sameTriRot (idx16Bytes, decI16, 2, t)) (List.tabulate (nt, fn i => i))
      val tri32Ok =
        Word8Vector.length decI32 = Word8Vector.length idx32Bytes
        andalso List.all (fn t => sameTriRot (idx32Bytes, decI32, 4, t)) (List.tabulate (nt, fn i => i))

      (* ModeIndices sequence *)
      val seqBytes = Word8Vector.tabulate (40 * 4, fn i =>
        let val k = i div 4
        in case i mod 4 of 0 => Word8.fromInt ((k * 3) mod 256) | _ => 0w0 end)
      val encSeq = MeshOptCodec.encodeBuffer {
        count = 40, byteStride = 4,
        mode = MeshOptCodec.ModeIndices, filter = MeshOptCodec.FilterNone, version = 0
      } seqBytes
      val decSeq = MeshOptCodec.decodeBuffer {
        limits = MeshIoLimits.default, count = 40, byteStride = 4,
        mode = MeshOptCodec.ModeIndices, filter = MeshOptCodec.FilterNone
      } encSeq

      (* Filters: Octahedral (4 & 8), Quaternion (8), Exponential (8) *)
      val oct4 =
        let
          val a = Word8Array.array (16 * 4, 0w0)
          fun lp i =
            if i >= 16 then Word8Array.vector a
            else
              let
                val ang = Real.fromInt i * 0.4
                val nx = Math.cos ang * 0.8
                val ny = Math.sin ang * 0.8
                val nz = 0.6
              in
                Binary.setI8 (a, 4 * i, Real.round (nx * 127.0));
                Binary.setI8 (a, 4 * i + 1, Real.round (ny * 127.0));
                Binary.setI8 (a, 4 * i + 2, Real.round (nz * 127.0));
                Word8Array.update (a, 4 * i + 3, Word8.fromInt (i mod 2));
                lp (i + 1)
              end
        in lp 0 end
      val oct4Rt = MeshOptCodec.unapplyFilter {filter = MeshOptCodec.FilterOctahedral, count = 16, byteStride = 4}
        (MeshOptCodec.applyFilter {filter = MeshOptCodec.FilterOctahedral, count = 16, byteStride = 4} oct4)
      val oct4Ok =
        List.all (fn i =>
          let
            val ax = Real.fromInt (Binary.getI8 (oct4, 4 * i)) / 127.0
            val ay = Real.fromInt (Binary.getI8 (oct4, 4 * i + 1)) / 127.0
            val az = Real.fromInt (Binary.getI8 (oct4, 4 * i + 2)) / 127.0
            val bx = Real.fromInt (Binary.getI8 (oct4Rt, 4 * i)) / 127.0
            val by = Real.fromInt (Binary.getI8 (oct4Rt, 4 * i + 1)) / 127.0
            val bz = Real.fromInt (Binary.getI8 (oct4Rt, 4 * i + 2)) / 127.0
            val dot = ax * bx + ay * by + az * bz
          in
            dot > 0.995
            andalso Word8Vector.sub (oct4, 4 * i + 3) = Word8Vector.sub (oct4Rt, 4 * i + 3)
          end) (List.tabulate (16, fn i => i))

      val oct8 =
        let
          val a = Word8Array.array (16 * 8, 0w0)
          fun lp i =
            if i >= 16 then Word8Array.vector a
            else
              let
                val ang = Real.fromInt i * 0.37
                val nx = Math.cos ang * 0.6
                val ny = Math.sin ang * 0.6
                val nz = 0.8
              in
                Binary.setI16LE (a, 8 * i, Real.round (nx * 32767.0));
                Binary.setI16LE (a, 8 * i + 2, Real.round (ny * 32767.0));
                Binary.setI16LE (a, 8 * i + 4, Real.round (nz * 32767.0));
                Binary.setI16LE (a, 8 * i + 6, 1);
                lp (i + 1)
              end
        in lp 0 end
      val oct8Buf = MeshOptCodec.encodeBuffer {
        count = 16, byteStride = 8,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterOctahedral, version = 1
      } oct8
      val oct8Dec = MeshOptCodec.decodeBuffer {
        limits = MeshIoLimits.default, count = 16, byteStride = 8,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterOctahedral
      } oct8Buf
      val oct8Ok =
        List.all (fn i =>
          let
            val ax = Real.fromInt (Binary.getI16LE (oct8, 8 * i)) / 32767.0
            val ay = Real.fromInt (Binary.getI16LE (oct8, 8 * i + 2)) / 32767.0
            val az = Real.fromInt (Binary.getI16LE (oct8, 8 * i + 4)) / 32767.0
            val bx = Real.fromInt (Binary.getI16LE (oct8Dec, 8 * i)) / 32767.0
            val by = Real.fromInt (Binary.getI16LE (oct8Dec, 8 * i + 2)) / 32767.0
            val bz = Real.fromInt (Binary.getI16LE (oct8Dec, 8 * i + 4)) / 32767.0
          in
            ax * bx + ay * by + az * bz > 0.9999
          end) (List.tabulate (16, fn i => i))

      val quat8 =
        let
          val a = Word8Array.array (16 * 8, 0w0)
          fun lp i =
            if i >= 16 then Word8Array.vector a
            else
              let
                val q = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (1.0, 2.0, ~0.5)), Real.fromInt i * 0.25)
              in
                Binary.setI16LE (a, 8 * i, Real.round (#x q * 32767.0));
                Binary.setI16LE (a, 8 * i + 2, Real.round (#y q * 32767.0));
                Binary.setI16LE (a, 8 * i + 4, Real.round (#z q * 32767.0));
                Binary.setI16LE (a, 8 * i + 6, Real.round (#w q * 32767.0));
                lp (i + 1)
              end
        in lp 0 end
      val quat8Rt = MeshOptCodec.unapplyFilter {filter = MeshOptCodec.FilterQuaternion, count = 16, byteStride = 8}
        (MeshOptCodec.applyFilter {filter = MeshOptCodec.FilterQuaternion, count = 16, byteStride = 8} quat8)
      val quat8Ok =
        List.all (fn i =>
          let
            fun rd (v, k) = Real.fromInt (Binary.getI16LE (v, 8 * i + 2 * k)) / 32767.0
            val dot = Real.abs (rd (quat8, 0) * rd (quat8Rt, 0) + rd (quat8, 1) * rd (quat8Rt, 1)
                              + rd (quat8, 2) * rd (quat8Rt, 2) + rd (quat8, 3) * rd (quat8Rt, 3))
          in
            dot > 0.999
          end) (List.tabulate (16, fn i => i))

      val expSrc =
        let
          val a = Word8Array.array (16 * 8, 0w0)
          fun lp i =
            if i >= 16 then Word8Array.vector a
            else
              (BinaryFloat.setF32LE (a, 8 * i, Real.fromInt i * 0.25 + 1.0);
               BinaryFloat.setF32LE (a, 8 * i + 4, ~0.5 * Real.fromInt i);
               lp (i + 1))
        in lp 0 end
      val expEnc = MeshOptCodec.encodeBuffer {
        count = 16, byteStride = 8,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterExponential, version = 1
      } expSrc
      val expDec = MeshOptCodec.decodeBuffer {
        limits = MeshIoLimits.default, count = 16, byteStride = 8,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterExponential
      } expEnc
      val expApproxOk =
        let
          fun lp i =
            if i >= 32 then true
            else
              let
                val a = BinaryFloat.getF32LE (expSrc, 4 * i)
                val b = BinaryFloat.getF32LE (expDec, 4 * i)
              in approx (1.0e~5, a, b) andalso lp (i + 1) end
        in lp 0 end
    in
      check ("MeshOptCodec bit-exact v0/v1 vertex attribute round-trip",
        decV0 = rawV andalso decV1 = rawV);
      check ("MeshOptCodec ModeTriangles (16/32-bit, cyclic-preserving) and bit-exact ModeIndices round-trip",
        nt > 0 andalso tri16Ok andalso tri32Ok andalso decSeq = seqBytes);
      check ("MeshOptCodec Octahedral, Quaternion, and Exponential filters round-trip",
        oct4Ok andalso oct8Ok andalso quat8Ok andalso expApproxOk)
    end

  fun propMeshOptVertexRoundTrip () =
    let
      val genCase =
        Gen.bind (Gen.intRange (0, 80)) (fn n =>
          Gen.bind (Gen.elements (Vector.fromList [4, 8, 12, 16])) (fn stride =>
            Gen.bind (Gen.elements (Vector.fromList [0, 1])) (fn ver =>
              Gen.map (fn bs => (n, stride, ver, Word8Vector.fromList bs))
                (Gen.listOf (Gen.return (n * stride))
                   (Gen.map Word8.fromInt (Gen.intRange (0, 255)))))))
      fun showCase (n, stride, ver, _) =
        "n=" ^ Int.toString n ^ ",stride=" ^ Int.toString stride ^ ",v=" ^ Int.toString ver
    in
      Prop.forAllGen (genCase, showCase) (fn (n, stride, ver, bytes) =>
        let
          val enc = MeshOptCodec.encodeBuffer {
            count = n, byteStride = stride,
            mode = MeshOptCodec.ModeAttributes,
            filter = MeshOptCodec.FilterNone,
            version = ver
          } bytes
          val dec = MeshOptCodec.decodeBuffer {
            limits = MeshIoLimits.default,
            count = n, byteStride = stride,
            mode = MeshOptCodec.ModeAttributes,
            filter = MeshOptCodec.FilterNone
          } enc
        in
          Prop.holds (dec = bytes)
        end)
    end

  fun propMeshOptIndexRoundTrip () =
    let
      val genCase =
        Gen.bind (Gen.intRange (1, 30)) (fn nTris =>
          Gen.bind (Gen.elements (Vector.fromList [2, 4])) (fn idxSz =>
            Gen.map (fn idxs => (nTris * 3, idxSz, idxs))
              (Gen.listOf (Gen.return (nTris * 3)) (Gen.intRange (0, 255)))))
      fun showCase (idxCount, idxSz, _) =
        "idxCount=" ^ Int.toString idxCount ^ ",sz=" ^ Int.toString idxSz
    in
      Prop.forAllGen (genCase, showCase) (fn (idxCount, idxSz, idxs) =>
        let
          val arr = Word8Array.array (idxCount * idxSz, 0w0)
          val () = Vector.appi (fn (i, v) =>
            if idxSz = 2 then Binary.setU16LE (arr, 2 * i, v)
            else Binary.setU32LE (arr, 4 * i, Word32.fromInt v)) (Vector.fromList idxs)
          val raw = Word8Array.vector arr
          val encTri = MeshOptCodec.encodeIndexBuffer {indexCount = idxCount, indexSize = idxSz} raw
          val decTri = MeshOptCodec.decodeIndexBuffer {
            limits = MeshIoLimits.default, indexCount = idxCount, indexSize = idxSz
          } encTri
          val nTris = idxCount div 3
          fun triSameRot t =
            let
              fun rd (b, k) =
                if idxSz = 2 then Binary.getU16LE (b, (3 * t + k) * 2)
                else Word32.toInt (Binary.getU32LE (b, (3 * t + k) * 4))
              val a0 = rd (raw, 0)
              val a1 = rd (raw, 1)
              val a2 = rd (raw, 2)
              val b0 = rd (decTri, 0)
              val b1 = rd (decTri, 1)
              val b2 = rd (decTri, 2)
            in
              (a0 = b0 andalso a1 = b1 andalso a2 = b2)
              orelse (a1 = b0 andalso a2 = b1 andalso a0 = b2)
              orelse (a2 = b0 andalso a0 = b1 andalso a1 = b2)
            end
          val encSeq = MeshOptCodec.encodeBuffer {
            count = idxCount, byteStride = idxSz,
            mode = MeshOptCodec.ModeIndices, filter = MeshOptCodec.FilterNone, version = 1
          } raw
          val decSeq = MeshOptCodec.decodeBuffer {
            limits = MeshIoLimits.default, count = idxCount, byteStride = idxSz,
            mode = MeshOptCodec.ModeIndices, filter = MeshOptCodec.FilterNone
          } encSeq
        in
          Prop.holds (
            Word8Vector.length decTri = Word8Vector.length raw
            andalso List.all triSameRot (List.tabulate (nTris, fn i => i))
            andalso decSeq = raw)
        end)
    end

  (* ---- MeshDraco ---- *)

  fun maxPosHausdorff (m1 : Mesh.t, m2 : Mesh.t) : real =
    let
      val nv1 = Mesh.vertexCount m1
      val nv2 = Mesh.vertexCount m2
      fun nearestDist (p : Geom3d.point3) =
        let
          fun lp (j, best) =
            if j >= nv2 then best
            else
              let
                val q = Mesh.vertexPos (m2, j)
                val dx = #x p - #x q
                val dy = #y p - #y q
                val dz = #z p - #z q
                val d = Real.max (Real.abs dx, Real.max (Real.abs dy, Real.abs dz))
              in
                lp (j + 1, if d < best then d else best)
              end
        in
          lp (0, 1.0e30)
        end
      fun lp1 (i, mx) =
        if i >= nv1 then mx
        else
          let val d = nearestDist (Mesh.vertexPos (m1, i))
          in lp1 (i + 1, if d > mx then d else mx) end
    in
      lp1 (0, 0.0)
    end

  fun testMeshDraco () =
    let
      (* Unit-cube-scaled sphere so max extent = 1.0, allowing direct 2^{-bits} check *)
      val sph = Mesh.computeVertexNormals Mesh.AngleWeighted
                  (MeshPrim.icoSphere {radius = 0.5, subdivisions = 1})

      fun runRoundTrip (method, valence, pred, posBits) =
        let
          val opts : MeshDraco.encode_options = {
            method = method,
            useValenceEdgeBreaker = valence,
            positionBits = posBits,
            normalBits = 10,
            texcoordBits = 12,
            colorBits = 8,
            genericBits = 12,
            octahedralNormals = true,
            prediction = pred
          }
          val {bytes, attrIds} = MeshDraco.encodeMesh opts sph
          val hdr = MeshDraco.inspectHeader bytes
          val pay = MeshDraco.decodePayload MeshIoLimits.default bytes
          val dec = MeshDraco.decodeMesh MeshIoLimits.default bytes
          val err = maxPosHausdorff (sph, dec)
          val bound = Math.pow (2.0, Real.fromInt (~posBits)) + 1.0e~12
        in
          (hdr, pay, dec, attrIds, err <= bound)
        end

      (* Standard EdgeBreaker + Valence EdgeBreaker + Sequential *)
      val (hVal, pVal, dVal, idsVal, okVal) =
        runRoundTrip (MeshDraco.MethodEdgeBreaker, true, MeshDraco.PredConstrainedMultiParallelogram, 14)
      val (hStd, _, dStd, _, okStd) =
        runRoundTrip (MeshDraco.MethodEdgeBreaker, false, MeshDraco.PredParallelogram, 12)
      val (hSeq, _, dSeq, _, okSeq) =
        runRoundTrip (MeshDraco.MethodSequential, false, MeshDraco.PredDifference, 11)

      (* All remaining prediction schemes *)
      val (_, _, dNone, _, okNone) =
        runRoundTrip (MeshDraco.MethodEdgeBreaker, true, MeshDraco.PredNone, 10)
      val (_, _, dMulti, _, okMulti) =
        runRoundTrip (MeshDraco.MethodEdgeBreaker, true, MeshDraco.PredMultiParallelogram, 12)
      val (_, _, dTex, _, okTex) =
        runRoundTrip (MeshDraco.MethodEdgeBreaker, true, MeshDraco.PredTexCoordsPortable, 12)
      val (_, _, dGeoN, _, okGeoN) =
        runRoundTrip (MeshDraco.MethodEdgeBreaker, true, MeshDraco.PredGeometricNormal, 12)

      (* KD-tree and Sequential point clouds *)
      val pc0 = MeshPointCloud.sampleMeshSurface {count = 80, seed = 0w19} sph
      val pcKdBytes = MeshDraco.encodePointCloud {
        method = MeshDraco.MethodKdTree,
        useValenceEdgeBreaker = true,
        positionBits = 12,
        normalBits = 10,
        texcoordBits = 12,
        colorBits = 8,
        genericBits = 12,
        octahedralNormals = true,
        prediction = MeshDraco.PredDifference
      } pc0
      val pcKdDec = MeshDraco.decodePointCloud MeshIoLimits.default pcKdBytes

      val pcSeqBytes = MeshDraco.encodePointCloud {
        method = MeshDraco.MethodSequential,
        useValenceEdgeBreaker = false,
        positionBits = 12,
        normalBits = 10,
        texcoordBits = 12,
        colorBits = 8,
        genericBits = 12,
        octahedralNormals = true,
        prediction = MeshDraco.PredDifference
      } pc0
      val pcSeqDec = MeshDraco.decodePointCloud MeshIoLimits.default pcSeqBytes

      (* DoS rejections: truncated stream & bogus header/counts *)
      val truncRejected = expectMeshErrorAny ([MeshError.Compression, MeshError.Format], fn () =>
        MeshDraco.decodeMesh MeshIoLimits.default
          (Word8VectorSlice.vector (Word8VectorSlice.slice (#bytes (MeshDraco.encodeMesh MeshDraco.defaultEncodeOptions sph), 0, SOME 12))))

      val badMagic = Byte.stringToBytes "NOPE_BAD_HEADER_0000"
      val magicRejected = expectMeshErrorAny ([MeshError.Format, MeshError.Compression], fn () =>
        MeshDraco.inspectHeader badMagic)

      (* Oversized vertex count under strict limits *)
      val tinyLim : MeshIoLimits.limits = {
        core = {
          maxVertices = 5,
          maxTriangles = 5,
          maxPolygons = 5,
          maxPolygonArity = 4,
          maxAttributes = 8,
          maxMorphTargets = 2,
          maxSceneNodes = 16,
          maxSceneDepth = 8,
          maxBuffers = 8,
          maxBvhDepth = 32,
          maxOctreeDepth = 16,
          maxCsgTriangles = 100,
          maxVoxelCells = 1000
        },
        maxBufferBytes = IntInf.fromInt 65536,
        maxDecompressedBytes = IntInf.fromInt 65536,
        maxTextureBytes = IntInf.fromInt 65536,
        maxZipEntries = 16,
        maxDracoSymbols = 64
      }
      val {bytes = sphBytes, ...} = MeshDraco.encodeMesh MeshDraco.defaultEncodeOptions sph
      val limitRejected = expectMeshError (MeshError.LimitExceeded, fn () =>
        MeshDraco.decodeMesh tinyLim sphBytes)
    in
      check ("Draco EdgeBreaker (Valence & Standard) and Sequential round-trips with <= 2^-bits error",
        #geometryKind hVal = MeshDraco.DracoTriMesh
        andalso #method hVal = MeshDraco.MethodEdgeBreaker
        andalso #method hStd = MeshDraco.MethodEdgeBreaker
        andalso #method hSeq = MeshDraco.MethodSequential
        andalso Mesh.triangleCount dVal = Mesh.triangleCount sph andalso okVal
        andalso Mesh.triangleCount dStd = Mesh.triangleCount sph andalso okStd
        andalso Mesh.triangleCount dSeq = Mesh.triangleCount sph andalso okSeq
        andalso #vertexCount pVal = Mesh.vertexCount sph
        andalso not (null idsVal));
      check ("Draco all 7 prediction schemes round-trip within quantization bound",
        okNone andalso okMulti andalso okTex andalso okGeoN
        andalso Mesh.triangleCount dNone = Mesh.triangleCount sph
        andalso Mesh.triangleCount dMulti = Mesh.triangleCount sph
        andalso Mesh.triangleCount dTex = Mesh.triangleCount sph
        andalso Mesh.triangleCount dGeoN = Mesh.triangleCount sph
        andalso isSome (Mesh.normals dGeoN));
      check ("Draco KD-tree and Sequential point-cloud round-trips",
        MeshPointCloud.pointCount pcKdDec = 80
        andalso MeshPointCloud.pointCount pcSeqDec = 80);
      check ("Draco rejects invalid magic, truncated bitstreams, and MeshIoLimits exceeded",
        truncRejected andalso magicRejected andalso limitRejected)
    end

  fun test3mfHardening () =
    let
      val relsXml = String.concat [
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">",
        "<Relationship Target=\"/3D/3dmodel.model\" Id=\"rel0\" ",
        "Type=\"http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel\"/>",
        "</Relationships>"
      ]
      fun mk3mfZip (modelXml : string) : Word8Vector.vector =
        Zip.createBytes Zip.defaultWriteOptions [
          {header = Zip.makeEntryHeader "_rels/.rels", data = Byte.stringToBytes relsXml},
          {header = Zip.makeEntryHeader "3D/3dmodel.model", data = Byte.stringToBytes modelXml}
        ]

      (* 1. Multi-colorgroup key collision: two distinct colorgroups both using p1="0" on shared vertex 0 *)
      val multiCgXml = String.concat [
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<model unit=\"millimeter\" xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\" ",
        "xmlns:m=\"http://schemas.microsoft.com/3dmanufacturing/material/2015/02\">",
        "<resources>",
        "<m:colorgroup id=\"1\"><m:color color=\"#FF0000FF\"/></m:colorgroup>",
        "<m:colorgroup id=\"2\"><m:color color=\"#0000FFFF\"/></m:colorgroup>",
        "<object id=\"3\" type=\"model\"><mesh>",
        "<vertices>",
        "<vertex x=\"0\" y=\"0\" z=\"0\"/>",
        "<vertex x=\"1.e2\" y=\"0\" z=\"0\"/>",
        "<vertex x=\"0\" y=\"1.\" z=\"0\"/>",
        "<vertex x=\"-1\" y=\"0\" z=\"0\"/>",
        "</vertices>",
        "<triangles>",
        "<triangle v1=\"0\" v2=\"1\" v3=\"2\" pid=\"1\" p1=\"0\"/>",
        "<triangle v1=\"0\" v2=\"2\" v3=\"3\" pid=\"2\" p1=\"0\"/>",
        "</triangles>",
        "</mesh></object>",
        "</resources>",
        "<build><item objectid=\"3\"/></build>",
        "</model>"
      ]
      val multiCgMesh = Mesh3mf.decodeMesh Mesh3mf.defaultReadOptions (mk3mfZip multiCgXml)
      val (t0a, t0b, t0c) = Mesh.triangleIndices (multiCgMesh, 0)
      val (t1a, t1b, _) = Mesh.triangleIndices (multiCgMesh, 1)
      val multiCgOk =
        Mesh.triangleCount multiCgMesh = 2
        andalso Mesh.vertexCount multiCgMesh = 6
        andalso t0a <> t1a
        andalso t0c <> t1b
        andalso approx (1.0e~6, #x (Mesh.vertexPos (multiCgMesh, t0b)), 100.0)
        andalso approx (1.0e~6, #y (Mesh.vertexPos (multiCgMesh, t0c)), 1.0)
        andalso (case Mesh.colors multiCgMesh of
                   NONE => false
                 | SOME cs =>
                     approx (0.02, RealVector.sub (cs, 4 * t0a), 1.0)
                     andalso approx (0.02, RealVector.sub (cs, 4 * t0a + 2), 0.0)
                     andalso approx (0.02, RealVector.sub (cs, 4 * t1a), 0.0)
                     andalso approx (0.02, RealVector.sub (cs, 4 * t1a + 2), 1.0))

      (* 2. Deep component chain (depth 40) + compressLevel=0 (Store) round-trip *)
      val chainDepth = 40
      val unitBox = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val chainNodes = Vector.tabulate (chainDepth + 1, fn i => {
        name = SOME ("n" ^ Int.toString i),
        transform =
          if i < chainDepth then
            MeshScene.TransformTrs {
              translation = Geom3d.vec3 (1.0, 0.0, 0.0),
              rotation = Geom3d.quatIdentity,
              scale = Geom3d.vec3 (1.0, 1.0, 1.0)
            }
          else MeshScene.identityTransform,
        children = if i < chainDepth then Vector.fromList [i + 1] else Vector.fromList [],
        meshIndex = if i = chainDepth then SOME 0 else NONE,
        skinIndex = NONE,
        cameraIndex = NONE,
        lightIndex = NONE,
        morphWeights = NONE,
        instanceTransforms = NONE
      })
      val chainScene : MeshScene.scene = {
        name = SOME "deep_chain",
        meshes = Vector.fromList [unitBox],
        materials = Vector.fromList [MeshScene.defaultMaterial],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = chainNodes,
        roots = Vector.fromList [0],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
      val chainBytes = Mesh3mf.encode {
        unit = Mesh3mf.Meter, title = SOME "Deep", designer = NONE, compressLevel = 0
      } {unit = Mesh3mf.Meter, metadata = [], scene = chainScene, images = Vector.fromList []}
      val chainFlat = Mesh3mf.decodeMesh Mesh3mf.defaultReadOptions chainBytes
      val chainOk =
        Mesh.triangleCount chainFlat = 12
        andalso #x (Mesh.vertexPos (chainFlat, 0)) > 39.0

      (* 3. Component cycle rejection *)
      val cycleXml = String.concat [
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<model unit=\"millimeter\" xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">",
        "<resources>",
        "<object id=\"1\" type=\"model\"><components><component objectid=\"2\"/></components></object>",
        "<object id=\"2\" type=\"model\"><components><component objectid=\"1\"/></components></object>",
        "</resources><build><item objectid=\"1\"/></build></model>"
      ]
      val cycleRej = expectMeshError (MeshError.Topology, fn () =>
        Mesh3mf.decode Mesh3mf.defaultReadOptions (mk3mfZip cycleXml))

      (* 4. DAG flattening OOM bomb rejected by decodeMesh pre-flattening guard *)
      val dagLevels =
        String.concat (List.tabulate (10, fn k =>
          let val oid = k + 2 val prev = k + 1
          in
            "<object id=\"" ^ Int.toString oid ^ "\" type=\"model\"><components>"
            ^ "<component objectid=\"" ^ Int.toString prev ^ "\"/>"
            ^ "<component objectid=\"" ^ Int.toString prev ^ "\"/>"
            ^ "</components></object>"
          end))
      val dagXml = String.concat [
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<model unit=\"millimeter\" xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">",
        "<resources>",
        "<object id=\"1\" type=\"model\"><mesh><vertices>",
        "<vertex x=\"0\" y=\"0\" z=\"0\"/><vertex x=\"1\" y=\"0\" z=\"0\"/><vertex x=\"0\" y=\"1\" z=\"0\"/>",
        "</vertices><triangles><triangle v1=\"0\" v2=\"1\" v3=\"2\"/></triangles></mesh></object>",
        dagLevels,
        "</resources><build><item objectid=\"11\"/></build></model>"
      ]
      val tinyFlatLim : MeshIoLimits.limits = {
        core = {
          maxVertices = 1000,
          maxTriangles = 1000,
          maxPolygons = 1000,
          maxPolygonArity = 64,
          maxAttributes = 16,
          maxMorphTargets = 4,
          maxSceneNodes = 65536,
          maxSceneDepth = 64,
          maxBuffers = 64,
          maxBvhDepth = 32,
          maxOctreeDepth = 16,
          maxCsgTriangles = 1000,
          maxVoxelCells = 1000
        },
        maxBufferBytes = IntInf.fromInt 1048576,
        maxDecompressedBytes = IntInf.fromInt 1048576,
        maxTextureBytes = IntInf.fromInt 1048576,
        maxZipEntries = 64,
        maxDracoSymbols = 1024
      }
      val dagFlatRej = expectMeshError (MeshError.LimitExceeded, fn () =>
        Mesh3mf.decodeMesh {limits = tinyFlatLim, scaleToMeters = false, loadTextures = false}
          (mk3mfZip dagXml))

      (* 5. Missing vertex attribute & invalid float tokens rejected *)
      val missingAttrXml = String.concat [
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<model unit=\"millimeter\" xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">",
        "<resources><object id=\"1\" type=\"model\"><mesh><vertices>",
        "<vertex y=\"0\" z=\"0\"/>",
        "</vertices><triangles/></mesh></object></resources><build><item objectid=\"1\"/></build></model>"
      ]
      val missingAttrRej = expectMeshError (MeshError.Format, fn () =>
        Mesh3mf.decode Mesh3mf.defaultReadOptions (mk3mfZip missingAttrXml))

      val badFloatXml = String.concat [
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<model unit=\"millimeter\" xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">",
        "<resources><object id=\"1\" type=\"model\"><mesh><vertices>",
        "<vertex x=\"~1.0\" y=\"0\" z=\"0\"/>",
        "</vertices><triangles/></mesh></object></resources><build><item objectid=\"1\"/></build></model>"
      ]
      val badFloatRej = expectMeshError (MeshError.Syntax, fn () =>
        Mesh3mf.decode Mesh3mf.defaultReadOptions (mk3mfZip badFloatXml))
    in
      check ("3MF splits corners across distinct colorgroups and parses 1.e2/1. floats", multiCgOk);
      check ("3MF iterative deep component chain (depth 40) + Store level round-trips", chainOk);
      check ("3MF rejects component cycles, DAG flattening bombs, missing attrs, and ~floats",
        cycleRej andalso dagFlatRej andalso missingAttrRej andalso badFloatRej)
    end

  fun testMeshOptHardening () =
    let
      (* Overlong 5th VByte (>= 16 in 5th byte overflows uint32) *)
      val overVByte = Word8Vector.fromList [0wxD0, 0wx80, 0wx80, 0wx80, 0wx80, 0wx10]
      val overVByteRej = expectMeshError (MeshError.Compression, fn () =>
        MeshOptCodec.decodeBuffer {
          limits = MeshIoLimits.default, count = 1, byteStride = 4,
          mode = MeshOptCodec.ModeIndices, filter = MeshOptCodec.FilterNone
        } overVByte)

      (* Invalid v1 vertex channel mode (mode = 2 > 1) *)
      val badModeV1 = Word8Vector.fromList [0wxA1, 0wx02, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0]
      val badModeRej = expectMeshError (MeshError.Compression, fn () =>
        MeshOptCodec.decodeBuffer {
          limits = MeshIoLimits.default, count = 1, byteStride = 4,
          mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterNone
        } badModeV1)

      (* encodeIndexBuffer & encodeBuffer(ModeIndices) reject >= 2^31 index and > 2^30-1 delta *)
      val hiIdxArr = Word8Array.array (12, 0w0)
      val () = Binary.setU32LE (hiIdxArr, 0, 0wx80000000)
      val () = Binary.setU32LE (hiIdxArr, 4, 0w1)
      val () = Binary.setU32LE (hiIdxArr, 8, 0w2)
      val hiIdxVec = Word8Array.vector hiIdxArr
      val triHiRej = expectMeshError (MeshError.Compression, fn () =>
        MeshOptCodec.encodeIndexBuffer {indexCount = 3, indexSize = 4} hiIdxVec)
      val seqHiRej = expectMeshError (MeshError.Compression, fn () =>
        MeshOptCodec.encodeBuffer {
          count = 3, byteStride = 4,
          mode = MeshOptCodec.ModeIndices, filter = MeshOptCodec.FilterNone, version = 1
        } hiIdxVec)

      val bigJumpArr = Word8Array.array (8, 0w0)
      val () = Binary.setU32LE (bigJumpArr, 0, 0w0)
      val () = Binary.setU32LE (bigJumpArr, 4, 0wx40000001) (* delta = 2^30 + 1 > 2^30 - 1 *)
      val seqJumpRej = expectMeshError (MeshError.Compression, fn () =>
        MeshOptCodec.encodeBuffer {
          count = 2, byteStride = 4,
          mode = MeshOptCodec.ModeIndices, filter = MeshOptCodec.FilterNone, version = 1
        } (Word8Array.vector bigJumpArr))

      (* Multi-block v1 hoisted loop bit-exactness across 300 vertices, stride 12 *)
      val raw300 = Word8Vector.tabulate (300 * 12, fn i =>
        let val v = i div 12 val c = i mod 12
        in
          if c < 4 then Word8.fromInt ((v * 3 + c) mod 256)
          else Word8.fromInt (Word.toInt (Word.xorb (Word.fromInt (v mod 4), Word.fromInt (c * 17))))
        end)
      val enc300 = MeshOptCodec.encodeBuffer {
        count = 300, byteStride = 12,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterNone, version = 1
      } raw300
      val dec300 = MeshOptCodec.decodeBuffer {
        limits = MeshIoLimits.default, count = 300, byteStride = 12,
        mode = MeshOptCodec.ModeAttributes, filter = MeshOptCodec.FilterNone
      } enc300
    in
      check ("MeshOptCodec rejects overlong VByte, bad v1 mode, >=2^31 indices, and 31-bit delta overflow",
        overVByteRej andalso badModeRej andalso triHiRej andalso seqHiRej andalso seqJumpRej);
      check ("MeshOptCodec hoisted multi-block v1 vertex codec is bit-exact", dec300 = raw300)
    end

  fun testDracoHardening () =
    let
      (* 1. 40-byte EdgeBreaker OOM bomb: numFaces=500000, nStart=0, numSyms=0 *)
      val ebBombBuf = ByteBuf.new 32
      val () = ByteBuf.pushString (ebBombBuf, "DRACO")
      val () = List.app (fn b => ByteBuf.pushIntByte (ebBombBuf, b))
        [2, 2, 1, 1, 0,   (* TriMesh, EdgeBreaker, flags=0 *)
         0,               (* travType=0 *)
         3,               (* numEncVerts=3 *)
         160, 194, 30,    (* numFaces=500000 in LEB128 *)
         0,               (* numAttrData=0 *)
         0,               (* numSyms=0 *)
         0,               (* numSplits=0 *)
         0]               (* nStart=0 -> nStart + numSyms <> numFaces *)
      val ebBombRej = expectMeshErrorAny ([MeshError.Compression, MeshError.LimitExceeded], fn () =>
        MeshDraco.decodePayload MeshIoLimits.default (ByteBuf.toVector ebBombBuf))

      (* 2. Corrupted EdgeBreaker stream must raise MeshError (never uncaught Subscript) *)
      val box = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val {bytes = boxDrc, ...} = MeshDraco.encodeMesh MeshDraco.defaultEncodeOptions box
      val drcLen = Word8Vector.length boxDrc
      val probeLim : MeshIoLimits.limits = {
        core = {
          maxVertices = 4096,
          maxTriangles = 4096,
          maxPolygons = 4096,
          maxPolygonArity = 64,
          maxAttributes = 16,
          maxMorphTargets = 4,
          maxSceneNodes = 64,
          maxSceneDepth = 16,
          maxBuffers = 16,
          maxBvhDepth = 32,
          maxOctreeDepth = 16,
          maxCsgTriangles = 1000,
          maxVoxelCells = 1000
        },
        maxBufferBytes = IntInf.fromInt 1048576,
        maxDecompressedBytes = IntInf.fromInt 1048576,
        maxTextureBytes = IntInf.fromInt 1048576,
        maxZipEntries = 32,
        maxDracoSymbols = 4096
      }
      val noUncaughtSubscript =
        let
          fun probe pos =
            if pos >= Int.min (drcLen, 96) then true
            else
              let
                val mut = Word8Vector.tabulate (drcLen, fn i =>
                  if i = pos then Word8.xorb (Word8Vector.sub (boxDrc, i), 0wxFF)
                  else Word8Vector.sub (boxDrc, i))
                val safe =
                  (ignore (MeshDraco.decodeMesh probeLim mut); true)
                  handle MeshError.MeshError _ => true
                       | _ => false
              in
                safe andalso probe (pos + 1)
              end
        in
          probe 10
        end

      (* 3. KD-tree header with NaN mins, negative range, or empty bitstream (rawLen=0) *)
      fun mkKdHeader (min0Bits : Word32.word, rangeBits : Word32.word, rawLen : int) =
        let
          val b = ByteBuf.new 64
          val () = ByteBuf.pushString (b, "DRACO")
          val () = List.app (fn x => ByteBuf.pushIntByte (b, x))
            [2, 2, 0, 1, 0,   (* PointCloud, KdTree *)
             232, 7,          (* numVerts=1000 *)
             1,               (* nDecs=1 *)
             0, 9, 3, 0, 0, 1, 12] (* AttrPosition, F32, comps=3, norm=0, uid=0, xform=1, qBits=12 *)
          val () = ByteBuf.pushU32LE (b, min0Bits)
          val () = ByteBuf.pushU32LE (b, 0w0)
          val () = ByteBuf.pushU32LE (b, 0w0)
          val () = ByteBuf.pushU32LE (b, rangeBits)
          val () = ByteBuf.pushIntByte (b, rawLen)
        in
          ByteBuf.toVector b
        end
      val kdNanRej = expectMeshError (MeshError.Degenerate, fn () =>
        MeshDraco.decodePointCloud MeshIoLimits.default (mkKdHeader (0wx7FC00000, 0wx3F800000, 1)))
      val kdNegRangeRej = expectMeshError (MeshError.Compression, fn () =>
        MeshDraco.decodePointCloud MeshIoLimits.default (mkKdHeader (0w0, 0wxBF800000, 1)))
      val kdEmptyRej = expectMeshError (MeshError.Compression, fn () =>
        MeshDraco.decodePointCloud MeshIoLimits.default (mkKdHeader (0w0, 0wx3F800000, 0)))

      (* 4. Octahedral attribute transform (xform=2) with comps=2 rejected *)
      val badOctBuf = ByteBuf.new 32
      val () = ByteBuf.pushString (badOctBuf, "DRACO")
      val () = List.app (fn x => ByteBuf.pushIntByte (badOctBuf, x))
        [2, 2, 0, 0, 0,     (* PointCloud, Sequential *)
         1,                 (* numVerts=1 *)
         1,                 (* nDecs=1 *)
         1, 9, 2, 0, 0, 2, 8] (* AttrNormal, F32, comps=2, norm=0, uid=0, xform=2 (OCT), qBits=8 *)
      val badOctRej = expectMeshError (MeshError.Compression, fn () =>
        MeshDraco.decodePayload MeshIoLimits.default (ByteBuf.toVector badOctBuf))
    in
      check ("Draco rejects EdgeBreaker OOM bomb, NaN/neg-range/empty KD-tree, bad oct comps, and corrupted streams safely",
        ebBombRej andalso noUncaughtSubscript andalso kdNanRej
        andalso kdNegRangeRej andalso kdEmptyRej andalso badOctRej)
    end

  val tests =
    Test.describe "mesh/io/threemf-compress"
      [Test.it "Mesh3mf" testMesh3mf,
       Test.it "Mesh3mf-hardening" test3mfHardening,
       Test.it "MeshOptCodec" testMeshOptCodec,
       Test.it "MeshOptCodec-hardening" testMeshOptHardening,
       Test.property "MeshOptCodec-vertex-roundtrip-prop" propMeshOptVertexRoundTrip,
       Test.property "MeshOptCodec-index-roundtrip-prop" propMeshOptIndexRoundTrip,
       Test.it "MeshDraco" testMeshDraco,
       Test.it "MeshDraco-hardening" testDracoHardening]
end

structure MeshIoThreemfCompressTestsMain =
  Main (struct val name = "mesh/io/threemf-compress" val tests = MeshIoThreemfCompressTests.tests end)
val () = MeshIoThreemfCompressTestsMain.main ()
