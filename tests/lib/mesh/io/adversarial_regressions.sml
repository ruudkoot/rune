(* libraries: test/unit collections binary io compress json geom2d geom3d mesh *)
(* Adversarial regression tests for lib/mesh/io codecs. *)
structure MeshIoAdversarialRegressionsTests =
struct
  val check = Expect.that

  fun expectMeshError (f : unit -> 'a) : bool =
    (f (); false)
    handle MeshError.MeshError _ => true
         | _ => false

  fun testObjCrLineEndingsAndContinuations () =
    let
      val crOnlyObj =
        "v 0.0 0.0 0.0\rv 1.0 0.0 0.0\rv 0.0 1.0 0.0\rf 1 2 3\r"
      val tri1 =
        (Mesh.triangleCount (MeshObj.decodeMesh MeshObj.defaultReadOptions crOnlyObj))
        handle _ => ~1

      val bsCrObj =
        "v 0.0 0.0 \\\r0.0\nv 1.0 0.0 0.0\nv 0.0 1.0 0.0\nf 1 2 3\n"
      val tri2 =
        (Mesh.triangleCount (MeshObj.decodeMesh MeshObj.defaultReadOptions bsCrObj))
        handle _ => ~1
    in
      check ("MeshObj handles CR-only line endings", tri1 = 1);
      check ("MeshObj handles backslash-CR line continuations", tri2 = 1)
    end

  fun testMeshOptCorruptDeltaOverflow () =
    let
      (* ModeTriangles: two huge positive VByte deltas overflowing signed Int32 *)
      val triBad = Word8Vector.fromList [
        0wxE0, 0wxFF, 0wxFF,
        0wxFF, 0wxFE, 0wxFF, 0wxFF, 0wxFF, 0wx0F,
        0wxFE, 0wxFF, 0wxFF, 0wxFF, 0wx0F,
        0w0, 0w0
      ]
      val triReject = expectMeshError (fn () =>
        MeshOptCodec.decodeIndexBuffer {
          limits = MeshIoLimits.default, indexCount = 6, indexSize = 4
        } triBad)

      (* ModeIndices: three +0x3FFFFFFF deltas overflowing signed Int32 *)
      val seqBad = Word8Vector.fromList [
        0wxD0,
        0wxFC, 0wxFF, 0wxFF, 0wxFF, 0wx0F,
        0wxFC, 0wxFF, 0wxFF, 0wxFF, 0wx0F,
        0wxFC, 0wxFF, 0wxFF, 0wxFF, 0wx0F
      ]
      val seqReject = expectMeshError (fn () =>
        MeshOptCodec.decodeBuffer {
          limits = MeshIoLimits.default, count = 3, byteStride = 4,
          mode = MeshOptCodec.ModeIndices, filter = MeshOptCodec.FilterNone
        } seqBad)
    in
      check ("MeshOptCodec ModeTriangles delta overflow raises MeshError", triReject);
      check ("MeshOptCodec ModeIndices delta overflow raises MeshError", seqReject)
    end

  fun testDracoCorruptAttrPosComponents () =
    let
      val m = MeshPrim.plane {width = 2.0, depth = 2.0, segX = 5, segZ = 5}
      val {bytes, ...} = MeshDraco.encodeMesh MeshDraco.defaultEncodeOptions m
      (* Mutate TEXCOORD attr kind (3) at byte 174 to AttrPosition (0) while keeping comps=2 *)
      val mutated = Word8Vector.tabulate (Word8Vector.length bytes, fn j =>
        if j = 174 then 0w0 else Word8Vector.sub (bytes, j))
      val rejected = expectMeshError (fn () =>
        MeshDraco.decodeMesh MeshIoLimits.default mutated)
    in
      check ("MeshDraco rejects corrupted AttrPosition with non-3 components via MeshError", rejected)
    end

  fun testGltfInstancingComponentMismatch () =
    let
      val binBuf = ByteBuf.new 64
      val () = List.app (fn x => ByteBuf.pushF32LE (binBuf, x))
        [0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  0.0, 1.0, 0.0,  1.0, 1.0, 0.0]
      val b64 = Base64.encode (ByteBuf.toVector binBuf)
      val gltfJson =
        "{\"asset\":{\"version\":\"2.0\"}," ^
        "\"extensionsUsed\":[\"EXT_mesh_gpu_instancing\"]," ^
        "\"buffers\":[{\"byteLength\":48,\"uri\":\"data:application/octet-stream;base64," ^ b64 ^ "\"}]," ^
        "\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":48}]," ^
        "\"accessors\":[" ^
          "{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," ^
          "{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"}" ^
        "]," ^
        "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]," ^
        "\"nodes\":[{\"mesh\":0,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{\"TRANSLATION\":0,\"ROTATION\":1}}}}]," ^
        "\"scenes\":[{\"nodes\":[0]}],\"scene\":0}"
      val rejected = expectMeshError (fn () =>
        MeshGltf.decode MeshGltf.defaultReadOptions (Byte.stringToBytes gltfJson))
    in
      check ("MeshGltf EXT_mesh_gpu_instancing rejects non-VEC4 ROTATION via MeshError", rejected)
    end

  fun testPlyStreamWriteLargePolygon () =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val poly256 = Vector.tabulate (256, fn i => i)
      val rejected = expectMeshError (fn () =>
        MeshPly.streamWriteMesh
          {format = MeshPly.PlyBinaryLittle, doublePrecision = false, comments = []}
          {vertexCount = 0, faceCount = 1, hasNormals = false, hasColors = false,
           writeVertices = fn _ => (), writeFaces = fn emit => emit poly256}
          sink)
      val () = ByteSink.close sink
      val _ = finish ()
    in
      check ("MeshPly streamWriteMesh binary rejects face arity > 255 via MeshError", rejected)
    end

  val tests =
    Test.describe "mesh/io/adversarial-regressions"
      [Test.it "MeshObj-CR-line-endings" testObjCrLineEndingsAndContinuations,
       Test.it "MeshOptCodec-Int32-delta-overflow" testMeshOptCorruptDeltaOverflow,
       Test.it "MeshDraco-corrupt-AttrPosition-comps" testDracoCorruptAttrPosComponents,
       Test.it "MeshGltf-instancing-comp-mismatch" testGltfInstancingComponentMismatch,
       Test.it "MeshPly-streamWriteMesh-arity256" testPlyStreamWriteLargePolygon]
end

structure MeshIoAdversarialRegressionsTestsMain =
  Main (struct val name = "mesh/io/adversarial-regressions" val tests = MeshIoAdversarialRegressionsTests.tests end)
val () = MeshIoAdversarialRegressionsTestsMain.main ()
