(* libraries: test/unit collections binary io compress image png jpeg json geom2d geom3d mesh *)
(* Unit tests for MeshGltf and MeshFormat. *)
structure MeshIoGltfFormatTests =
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
    } (fn (x, y) =>
      let val f = if (x + y) mod 2 = 0 then 1.0 else 0.5
      in (r * f, g * f, b * f, 1.0) end)

  (* ---- MeshGltf: plain, PBR PNG/JPEG, skins, morphs, animations, extensions, Meshopt, Draco ---- *)

  fun testGltfRoundTripsAndExtensions () =
    let
      val baseBox = Mesh.computeTangents
        (Mesh.computeVertexNormals Mesh.AngleWeighted
          (MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}))
      val nv = Mesh.vertexCount baseBox
      val morph0 : Mesh.morph_target = {
        name = SOME "expand",
        positionDeltas = RealVector.tabulate (3 * nv, fn k => Real.fromInt ((k mod 3) + 1) * 0.1),
        normalDeltas = NONE,
        tangentDeltas = NONE
      }
      val joints = Vector.tabulate (4 * nv, fn k =>
        if k mod 4 = 0 then 0 else if k mod 4 = 1 then 1 else 0)
      val weights = RealVector.tabulate (4 * nv, fn k =>
        case k mod 4 of 0 => 0.75 | 1 => 0.25 | _ => 0.0)
      val raw0 = Mesh.toRaw baseBox
      val richMesh = Mesh.fromRaw {
        name = SOME "rich_box",
        positions = #positions raw0,
        indices = #indices raw0,
        normals = #normals raw0,
        tangents = #tangents raw0,
        texcoords0 = #texcoords0 raw0,
        texcoords1 = NONE,
        colors = NONE,
        joints = SOME joints,
        weights = SOME weights,
        materialIds = NONE,
        morphTargets = Vector.fromList [morph0],
        customVertexAttrs = [],
        customFaceAttrs = []
      }

      val matPbr : MeshScene.pbr_material = {
        name = SOME "pbr_ext",
        baseColorFactor = (0.9, 0.8, 0.7, 1.0),
        baseColorTexture = SOME {
          textureIndex = 0, texCoord = 0, scale = 1.0,
          transform = SOME {offset = (0.1, 0.2), rotationRad = 0.25, scale = (2.0, 2.0), texCoord = SOME 0}
        },
        metallicFactor = 0.6,
        roughnessFactor = 0.35,
        metallicRoughnessTexture = SOME {textureIndex = 1, texCoord = 0, scale = 1.0, transform = NONE},
        normalTexture = SOME {textureIndex = 0, texCoord = 0, scale = 0.8, transform = NONE},
        occlusionTexture = SOME {textureIndex = 1, texCoord = 0, scale = 0.5, transform = NONE},
        emissiveFactor = (0.2, 0.1, 0.0),
        emissiveStrength = 2.5,
        emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaMask 0.4,
        doubleSided = true,
        unlit = false,
        ior = 1.45,
        specularFactor = 0.85,
        specularColorFactor = (0.9, 0.95, 1.0),
        transmissionFactor = 0.25,
        clearcoatFactor = 0.5,
        clearcoatRoughnessFactor = 0.15,
        sheenColorFactor = (0.4, 0.3, 0.5),
        sheenRoughnessFactor = 0.3
      }
      val matUnlit : MeshScene.pbr_material = {
        name = SOME "unlit_mat",
        baseColorFactor = (0.2, 0.9, 0.3, 1.0),
        baseColorTexture = NONE,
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
        unlit = true,
        ior = 1.5,
        specularFactor = 1.0,
        specularColorFactor = (1.0, 1.0, 1.0),
        transmissionFactor = 0.0,
        clearcoatFactor = 0.0,
        clearcoatRoughnessFactor = 0.0,
        sheenColorFactor = (0.0, 0.0, 0.0),
        sheenRoughnessFactor = 0.0
      }

      val instXforms = Vector.fromList [
        Geom3d.mat4Compose {translation = Geom3d.vec3 (0.0, 0.0, 0.0), rotation = Geom3d.quatIdentity, scale = Geom3d.vec3 (1.0, 1.0, 1.0)},
        Geom3d.mat4Compose {translation = Geom3d.vec3 (3.0, 0.0, 0.0), rotation = Geom3d.quatIdentity, scale = Geom3d.vec3 (1.0, 1.0, 1.0)}
      ]
      val nodeMesh : MeshScene.scene_node = {
        name = SOME "skinned_box",
        transform = MeshScene.identityTransform,
        children = Vector.fromList [],
        meshIndex = SOME 0,
        skinIndex = SOME 0,
        cameraIndex = NONE,
        lightIndex = NONE,
        morphWeights = SOME (Vector.fromList [0.25]),
        instanceTransforms = NONE
      }
      val nodeJoint0 : MeshScene.scene_node = {
        name = SOME "joint0",
        transform = MeshScene.identityTransform,
        children = Vector.fromList [2],
        meshIndex = NONE,
        skinIndex = NONE,
        cameraIndex = NONE,
        lightIndex = NONE,
        morphWeights = NONE,
        instanceTransforms = NONE
      }
      val nodeJoint1 : MeshScene.scene_node = {
        name = SOME "joint1",
        transform = MeshScene.TransformTrs {
          translation = Geom3d.vec3 (0.0, 0.5, 0.0),
          rotation = Geom3d.quatIdentity,
          scale = Geom3d.vec3 (1.0, 1.0, 1.0)
        },
        children = Vector.fromList [],
        meshIndex = NONE,
        skinIndex = NONE,
        cameraIndex = NONE,
        lightIndex = NONE,
        morphWeights = NONE,
        instanceTransforms = NONE
      }
      val nodeInstLight : MeshScene.scene_node = {
        name = SOME "inst_light",
        transform = MeshScene.identityTransform,
        children = Vector.fromList [],
        meshIndex = SOME 1,
        skinIndex = NONE,
        cameraIndex = SOME 0,
        lightIndex = SOME 0,
        morphWeights = NONE,
        instanceTransforms = SOME instXforms
      }

      val skin0 : MeshScene.skin = {
        name = SOME "rig",
        skeletonRoot = SOME 1,
        joints = Vector.fromList [1, 2],
        inverseBindMatrices = Vector.fromList [
          Geom3d.identity4,
          Geom3d.mat4Compose {translation = Geom3d.vec3 (0.0, ~0.5, 0.0), rotation = Geom3d.quatIdentity, scale = Geom3d.vec3 (1.0, 1.0, 1.0)}
        ]
      }
      val anim0 : MeshScene.animation = {
        name = SOME "bounce",
        channels = Vector.fromList [
          {
            targetNode = 2,
            path = MeshScene.AnimTranslation,
            interp = MeshScene.AnimLinear,
            times = RealVector.fromList [0.0, 1.0],
            values = RealVector.fromList [0.0, 0.5, 0.0, 0.0, 1.5, 0.0]
          },
          {
            targetNode = 1,
            path = MeshScene.AnimRotation,
            interp = MeshScene.AnimStep,
            times = RealVector.fromList [0.0, 0.5],
            values = RealVector.fromList [0.0, 0.0, 0.0, 1.0, 0.0, 0.70710678, 0.0, 0.70710678]
          },
          {
            targetNode = 0,
            path = MeshScene.AnimWeights,
            interp = MeshScene.AnimCubicSpline,
            times = RealVector.fromList [0.0, 1.0],
            values = RealVector.fromList [0.0, 0.0, 0.0, 0.0, 1.0, 0.0]
          }
        ]
      }

      val triMesh = Mesh.withMaterialIds (MeshPrim.box {width = 0.5, height = 0.5, depth = 0.5},
        SOME (Vector.tabulate (12, fn _ => 1)))

      val scene0 : MeshScene.scene = {
        name = SOME "full_scene",
        meshes = Vector.fromList [richMesh, triMesh],
        materials = Vector.fromList [matPbr, matUnlit],
        images = Vector.fromList [
          {name = SOME "albedo", uri = NONE, mimeType = SOME "image/png"},
          {name = SOME "mr", uri = NONE, mimeType = SOME "image/jpeg"}
        ],
        textures = Vector.fromList [
          {name = SOME "tex0", imageIndex = 0, samplerIndex = SOME 0},
          {name = SOME "tex1", imageIndex = 1, samplerIndex = SOME 0}
        ],
        samplers = Vector.fromList [MeshScene.defaultSampler],
        cameras = Vector.fromList [MeshScene.CameraPerspective {
          name = SOME "cam", fovYRad = 0.8, aspect = SOME 1.5, zNear = 0.1, zFar = SOME 100.0
        }],
        lights = Vector.fromList [MeshScene.LightPoint {
          name = SOME "pt", color = (1.0, 0.9, 0.8), intensity = 5.0, range = SOME 20.0
        }],
        nodes = Vector.fromList [nodeMesh, nodeJoint0, nodeJoint1, nodeInstLight],
        roots = Vector.fromList [0, 1, 3],
        skins = Vector.fromList [skin0],
        animations = Vector.fromList [anim0]
      }

      val asset0 : MeshGltf.gltf_asset = {
        scene = scene0,
        images = Vector.fromList [
          SOME (makeImg (4, 4, 0.8, 0.4, 0.2)),
          SOME (makeImg (4, 4, 0.3, 0.7, 0.9))
        ],
        extensionsUsed = [],
        extensionsRequired = [],
        assetVersion = "2.0",
        generator = SOME "RuneTest",
        copyright = SOME "CC0",
        extras = NONE
      }
      val issues0 = MeshGltf.validateAsset asset0

      (* 1. GLB with PNG textures *)
      val glbBytes = MeshGltf.encode MeshGltf.defaultWriteOptions asset0
      val glbDec = MeshGltf.decode MeshGltf.defaultReadOptions glbBytes
      val issuesGlb = MeshGltf.validateAsset glbDec

      (* 2. glTF JSON embedded with JPEG textures & KHR_mesh_quantization *)
      val gltfBytes = MeshGltf.encode {
        binaryGlb = false,
        embedDataUris = true,
        prettyJson = false,
        imageCodec = MeshGltf.EncodeJpeg {quality = 90},
        compression = MeshGltf.CompressNone,
        quantizePositions = true,
        generator = "RuneTest"
      } asset0
      val gltfDec = MeshGltf.decode MeshGltf.defaultReadOptions gltfBytes
      val issuesGltf = MeshGltf.validateAsset gltfDec

      (* Evaluate animation & skin after GLB round-trip *)
      val animPose = MeshScene.evaluateAnimation {animIndex = 0, timeSec = 0.5, loop = false} (#scene glbDec)
      val posedMesh = MeshScene.evaluateSkin {
        mesh = Vector.sub (#meshes (#scene glbDec), 0),
        skin = SOME (Vector.sub (#skins (#scene glbDec), 0)),
        pose = animPose,
        morphWeights = Vector.sub (#morphWeights animPose, 0)
      }

      (* 3. CompressMeshopt GLB *)
      val sph = Mesh.computeVertexNormals Mesh.AngleWeighted (MeshPrim.icoSphere {radius = 1.0, subdivisions = 1})
      val moptGlb = MeshGltf.encodeMesh {
        binaryGlb = true,
        embedDataUris = true,
        prettyJson = false,
        imageCodec = MeshGltf.EncodePng,
        compression = MeshGltf.CompressMeshopt {filterNormals = true},
        quantizePositions = false,
        generator = "RuneTest"
      } sph
      val moptAsset = MeshGltf.decode MeshGltf.defaultReadOptions moptGlb
      val moptMesh = Vector.sub (#meshes (#scene moptAsset), 0)

      (* 4. CompressDraco GLB *)
      val dracoGlb = MeshGltf.encodeMesh {
        binaryGlb = true,
        embedDataUris = true,
        prettyJson = false,
        imageCodec = MeshGltf.EncodePng,
        compression = MeshGltf.CompressDraco MeshDraco.defaultEncodeOptions,
        quantizePositions = false,
        generator = "RuneTest"
      } sph
      val dracoAsset = MeshGltf.decode MeshGltf.defaultReadOptions dracoGlb
      val dracoMesh = Vector.sub (#meshes (#scene dracoAsset), 0)

      (* validateAsset catches bad assetVersion *)
      val badAsset : MeshGltf.gltf_asset = {
        scene = MeshScene.empty,
        images = Vector.fromList [],
        extensionsUsed = [],
        extensionsRequired = [],
        assetVersion = "1.0",
        generator = NONE,
        copyright = NONE,
        extras = NONE
      }
      val badIssues = MeshGltf.validateAsset badAsset

      val mDec0 = Vector.sub (#meshes (#scene glbDec), 0)
      val mat0 = Vector.sub (#materials (#scene glbDec), 0)
      val mat1 = Vector.sub (#materials (#scene glbDec), 1)
    in
      check ("GLB and glTF round-trip validate with 0 issues and preserve images",
        MeshGltf.isGlb glbBytes
        andalso not (MeshGltf.isGlb gltfBytes)
        andalso null issues0 andalso null issuesGlb andalso null issuesGltf
        andalso not (null badIssues)
        andalso Vector.length (#images glbDec) = 2
        andalso isSome (Vector.sub (#images glbDec, 0))
        andalso isSome (Vector.sub (#images glbDec, 1))
        andalso Vector.length (#images gltfDec) = 2
        andalso isSome (Vector.sub (#images gltfDec, 1)));
      check ("glTF preserves PBR Khronos extensions, skins, morphs, animations, lights, instancing",
        #unlit mat1
        andalso approx (1.0e~4, #emissiveStrength mat0, 2.5)
        andalso approx (1.0e~4, #ior mat0, 1.45)
        andalso approx (1.0e~4, #specularFactor mat0, 0.85)
        andalso approx (1.0e~4, #transmissionFactor mat0, 0.25)
        andalso approx (1.0e~4, #clearcoatFactor mat0, 0.5)
        andalso approx (1.0e~4, #sheenRoughnessFactor mat0, 0.3)
        andalso Vector.length (#skins (#scene glbDec)) = 1
        andalso Vector.length (#animations (#scene glbDec)) = 1
        andalso Vector.length (#lights (#scene glbDec)) = 1
        andalso Vector.length (Mesh.morphTargets mDec0) = 1
        andalso Mesh.vertexCount posedMesh = nv
        andalso isSome (#instanceTransforms (Vector.sub (#nodes (#scene glbDec), 3)))
        andalso List.exists (fn e => e = "KHR_mesh_quantization") (#extensionsUsed gltfDec));
      check ("glTF CompressMeshopt and CompressDraco round-trips preserve triangle counts",
        Mesh.triangleCount moptMesh = Mesh.triangleCount sph
        andalso Mesh.triangleCount dracoMesh = Mesh.triangleCount sph
        andalso List.exists (fn e => e = "EXT_meshopt_compression") (#extensionsRequired moptAsset)
        andalso List.exists (fn e => e = "KHR_draco_mesh_compression") (#extensionsRequired dracoAsset)
        andalso null (MeshGltf.validateAsset moptAsset)
        andalso null (MeshGltf.validateAsset dracoAsset))
    end

  fun testGltfAllCompTypesSparseAndModes () =
    let
      (* Build a binary buffer with:
         - 4 VEC3 FLOAT (5126) positions (48 bytes @ 0)
         - 4 VEC3 BYTE (5120) normalized normals (12 bytes @ 48)
         - 4 VEC4 UNSIGNED_BYTE (5121) normalized colors (16 bytes @ 60)
         - 4 VEC2 SHORT (5122) normalized texcoords (16 bytes @ 76)
         - 4 VEC2 UNSIGNED_SHORT (5123) texcoords (16 bytes @ 92)
         - 4 SCALAR UNSIGNED_INT (5125) indices [0,1,2,3] (16 bytes @ 108)
         - sparse indices (1 UBYTE @ 124: [2]) + sparse values (1 VEC3 FLOAT @ 128: [5.0, 6.0, 7.0]) *)
      val bufArr = Word8Array.array (140, 0w0)
      (* 4 FLOAT positions *)
      val posList = [0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  0.0, 1.0, 0.0,  1.0, 1.0, 0.0]
      val () = Vector.appi (fn (i, v) => BinaryFloat.setF32LE (bufArr, 4 * i, v)) (Vector.fromList posList)
      (* 4 BYTE normalized normals = (0, 0, 127) *)
      val () = Vector.appi (fn (i, _) =>
        (Binary.setI8 (bufArr, 48 + 3 * i, 0);
         Binary.setI8 (bufArr, 48 + 3 * i + 1, 0);
         Binary.setI8 (bufArr, 48 + 3 * i + 2, 127))) (Vector.tabulate (4, fn i => i))
      (* 4 UNSIGNED_BYTE normalized colors = (255, 128, 0, 255) *)
      val () = Vector.appi (fn (i, _) =>
        (Word8Array.update (bufArr, 60 + 4 * i, 0wxFF);
         Word8Array.update (bufArr, 60 + 4 * i + 1, 0wx80);
         Word8Array.update (bufArr, 60 + 4 * i + 2, 0wx00);
         Word8Array.update (bufArr, 60 + 4 * i + 3, 0wxFF))) (Vector.tabulate (4, fn i => i))
      (* 4 SHORT normalized texcoords0 *)
      val () = Vector.appi (fn (i, _) =>
        (Binary.setI16LE (bufArr, 76 + 4 * i, 16384);
         Binary.setI16LE (bufArr, 76 + 4 * i + 2, ~16384))) (Vector.tabulate (4, fn i => i))
      (* 4 UNSIGNED_SHORT texcoords1 *)
      val () = Vector.appi (fn (i, _) =>
        (Binary.setU16LE (bufArr, 92 + 4 * i, i);
         Binary.setU16LE (bufArr, 92 + 4 * i + 2, 1))) (Vector.tabulate (4, fn i => i))
      (* 4 UNSIGNED_INT indices [0, 1, 2, 3] *)
      val () = Vector.appi (fn (i, _) => Binary.setU32LE (bufArr, 108 + 4 * i, Word32.fromInt i))
        (Vector.tabulate (4, fn i => i))
      (* Sparse patch: index 2 -> (5.0, 6.0, 7.0) *)
      val () = Word8Array.update (bufArr, 124, 0w2)
      val () = BinaryFloat.setF32LE (bufArr, 128, 5.0)
      val () = BinaryFloat.setF32LE (bufArr, 132, 6.0)
      val () = BinaryFloat.setF32LE (bufArr, 136, 7.0)

      val binUri = "data:application/octet-stream;base64," ^ Base64.encode (Word8Array.vector bufArr)

      fun mkMeshJson mode =
        "{\"primitives\":[{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"COLOR_0\":2,\"TEXCOORD_0\":3,\"TEXCOORD_1\":4},\"indices\":5,\"mode\":"
        ^ Int.toString mode ^ "}]}"

      val gltfJson = String.concat [
        "{\"asset\":{\"version\":\"2.0\"},",
        "\"buffers\":[{\"uri\":\"", binUri, "\",\"byteLength\":140}],",
        "\"bufferViews\":[",
        "{\"buffer\":0,\"byteOffset\":0,\"byteLength\":48},",
        "{\"buffer\":0,\"byteOffset\":48,\"byteLength\":12},",
        "{\"buffer\":0,\"byteOffset\":60,\"byteLength\":16},",
        "{\"buffer\":0,\"byteOffset\":76,\"byteLength\":16},",
        "{\"buffer\":0,\"byteOffset\":92,\"byteLength\":16},",
        "{\"buffer\":0,\"byteOffset\":108,\"byteLength\":16},",
        "{\"buffer\":0,\"byteOffset\":124,\"byteLength\":1},",
        "{\"buffer\":0,\"byteOffset\":128,\"byteLength\":12}",
        "],",
        "\"accessors\":[",
        "{\"bufferView\":0,\"componentType\":5126,\"count\":4,\"type\":\"VEC3\",",
        "\"sparse\":{\"count\":1,\"indices\":{\"bufferView\":6,\"componentType\":5121},\"values\":{\"bufferView\":7}}},",
        "{\"bufferView\":1,\"componentType\":5120,\"normalized\":true,\"count\":4,\"type\":\"VEC3\"},",
        "{\"bufferView\":2,\"componentType\":5121,\"normalized\":true,\"count\":4,\"type\":\"VEC4\"},",
        "{\"bufferView\":3,\"componentType\":5122,\"normalized\":true,\"count\":4,\"type\":\"VEC2\"},",
        "{\"bufferView\":4,\"componentType\":5123,\"count\":4,\"type\":\"VEC2\"},",
        "{\"bufferView\":5,\"componentType\":5125,\"count\":4,\"type\":\"SCALAR\"}",
        "],",
        "\"meshes\":[",
        mkMeshJson 0, ",", mkMeshJson 1, ",", mkMeshJson 2, ",", mkMeshJson 3, ",",
        mkMeshJson 4, ",", mkMeshJson 5, ",", mkMeshJson 6,
        "],",
        "\"nodes\":[{\"mesh\":0},{\"mesh\":1},{\"mesh\":2},{\"mesh\":3},{\"mesh\":4},{\"mesh\":5},{\"mesh\":6}],",
        "\"scenes\":[{\"nodes\":[0,1,2,3,4,5,6]}],\"scene\":0}"
      ]

      val asset = MeshGltf.decodeString MeshGltf.defaultReadOptions gltfJson
      val meshes = #meshes (#scene asset)
      (* mode 0 (4 pts -> 4 tris), mode 1 (4/2=2), mode 2 (4), mode 3 (3),
         mode 4 (4/3=1), mode 5 (4-2=2), mode 6 (4-2=2) *)
      val m0 = Vector.sub (meshes, 0)
      val p2 = Mesh.vertexPos (m0, 2)
      val expectedCounts = [4, 2, 4, 3, 1, 2, 2]
      val countsOk =
        Vector.length meshes = 7
        andalso ListPair.allEq (fn (i, exp) => Mesh.triangleCount (Vector.sub (meshes, i)) = exp)
                  ([0, 1, 2, 3, 4, 5, 6], expectedCounts)
    in
      check ("glTF decodes all component types 5120..5126, sparse accessors, and modes 0..6",
        countsOk
        andalso approx (1.0e~5, #x p2, 5.0)
        andalso approx (1.0e~5, #y p2, 6.0)
        andalso approx (1.0e~5, #z p2, 7.0)
        andalso isSome (Mesh.normals m0)
        andalso isSome (Mesh.colors m0)
        andalso isSome (Mesh.texcoords0 m0)
        andalso isSome (Mesh.texcoords1 m0))
    end

  (* ---- MeshFormat: 9 formats + .gz/.zst + bomb limits ---- *)

  fun testMeshFormat () =
    let
      val box = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val allFmts = [
        (MeshFormat.FmtGltf, "a.gltf", "a.gltf.gz", "a.gltf.zst"),
        (MeshFormat.FmtGlb, "a.glb", "a.glb.gz", "a.glb.zst"),
        (MeshFormat.FmtObj, "a.obj", "a.obj.gz", "a.obj.zst"),
        (MeshFormat.FmtStlAscii, "a.stl", "a.stl.gz", "a.stl.zst"),
        (MeshFormat.FmtStlBinary, "a.stl", "a.stl.gz", "a.stl.zst"),
        (MeshFormat.FmtPly, "a.ply", "a.ply.gz", "a.ply.zst"),
        (MeshFormat.FmtOff, "a.off", "a.off.gz", "a.off.zst"),
        (MeshFormat.Fmt3mf, "a.3mf", "a.3mf.gz", "a.3mf.zst"),
        (MeshFormat.FmtDraco, "a.drc", "a.drc.gz", "a.drc.zst")
      ]

      val extOk = List.all (fn (fmt, plain, gz, zst) =>
        let
          val expectExt = if fmt = MeshFormat.FmtStlAscii then MeshFormat.FmtStlBinary else fmt
        in
          MeshFormat.formatName fmt <> ""
          andalso MeshFormat.detectByExtension plain = SOME expectExt
          andalso MeshFormat.detectByExtension gz = SOME expectExt
          andalso MeshFormat.detectByExtension zst = SOME expectExt
        end) allFmts

      val roundTripOk = List.all (fn (fmt, plain, _, _) =>
        let
          val bytes = MeshFormat.saveMesh fmt box
          val sniffed = MeshFormat.detectBytes {filenameHint = SOME plain} bytes
          val sniffExpected =
            case (fmt, sniffed) of
              (MeshFormat.FmtStlAscii, SOME MeshFormat.FmtStlAscii) => true
            | (MeshFormat.FmtStlAscii, SOME MeshFormat.FmtStlBinary) => true
            | (_, SOME s) => s = fmt
            | (_, NONE) => false
          val decMesh = MeshFormat.loadMesh {limits = MeshIoLimits.default, formatHint = NONE} bytes
          val decScene = MeshFormat.loadScene {
            limits = MeshIoLimits.default, formatHint = NONE, resolver = MeshGltf.denyExternal
          } bytes
        in
          sniffExpected
          andalso Mesh.triangleCount decMesh = 12
          andalso Vector.length (#meshes (#scene decScene)) >= 1
        end) allFmts

      (* saveScene across scene-capable & flattened formats *)
      val sc0 = MeshScene.fromMesh box
      val scGlb = MeshFormat.saveScene MeshFormat.FmtGlb {scene = sc0, images = Vector.fromList []}
      val sc3mf = MeshFormat.saveScene MeshFormat.Fmt3mf {scene = sc0, images = Vector.fromList []}
      val scObj = MeshFormat.saveScene MeshFormat.FmtObj {scene = sc0, images = Vector.fromList []}
      val scLoadedGlb = MeshFormat.loadScene {
        limits = MeshIoLimits.default, formatHint = NONE, resolver = MeshGltf.denyExternal
      } scGlb
      val scLoaded3mf = MeshFormat.loadScene {
        limits = MeshIoLimits.default, formatHint = NONE, resolver = MeshGltf.denyExternal
      } sc3mf
      val scLoadedObj = MeshFormat.loadMesh {limits = MeshIoLimits.default, formatHint = NONE} scObj

      (* Transparent .gz and .zst round-trip *)
      val plyBytes = MeshFormat.saveMesh MeshFormat.FmtPly box
      val plyGz = Gzip.compress Deflate.Default plyBytes
      val plyZst = Zstd.compress Deflate.Default plyBytes
      val sniffGz = MeshFormat.detectBytes {filenameHint = SOME "box.ply.gz"} plyGz
      val sniffZst = MeshFormat.detectBytes {filenameHint = SOME "box.ply.zst"} plyZst
      val decGz = MeshFormat.loadMesh {limits = MeshIoLimits.default, formatHint = NONE} plyGz
      val decZst = MeshFormat.loadMesh {limits = MeshIoLimits.default, formatHint = NONE} plyZst

      (* Bomb limits on .gz and .zst *)
      val bigZero = Word8Vector.tabulate (16384, fn _ => 0w0)
      val bombGz = Gzip.compress Deflate.Default bigZero
      val bombZst = Zstd.compress Deflate.Default bigZero
      val baseLim = MeshIoLimits.strict
      val tightLim : MeshIoLimits.limits = {
        core = #core baseLim,
        maxBufferBytes = #maxBufferBytes baseLim,
        maxDecompressedBytes = IntInf.fromInt 1024,
        maxTextureBytes = #maxTextureBytes baseLim,
        maxZipEntries = #maxZipEntries baseLim,
        maxDracoSymbols = #maxDracoSymbols baseLim
      }
      val gzBombRejected = expectMeshError (MeshError.LimitExceeded, fn () =>
        MeshFormat.loadMesh {limits = tightLim, formatHint = NONE} bombGz)
      val zstBombRejected = expectMeshError (MeshError.LimitExceeded, fn () =>
        MeshFormat.loadMesh {limits = tightLim, formatHint = NONE} bombZst)
    in
      check ("MeshFormat extension detection across all 9 formats + .gz/.zst", extOk);
      check ("MeshFormat auto-detect & round-trip across all 9 formats",
        roundTripOk
        andalso #format scLoadedGlb = MeshFormat.FmtGlb
        andalso #format scLoaded3mf = MeshFormat.Fmt3mf
        andalso Mesh.triangleCount scLoadedObj = 12);
      check ("MeshFormat transparent .gz/.zst decompression & bomb limit rejection",
        sniffGz = SOME MeshFormat.FmtPly
        andalso sniffZst = SOME MeshFormat.FmtPly
        andalso Mesh.triangleCount decGz = 12
        andalso Mesh.triangleCount decZst = 12
        andalso gzBombRejected andalso zstBombRejected)
    end

  fun testGltfHardeningAndSpec () =
    let
      val strictRead : MeshGltf.read_options = {
        limits = MeshIoLimits.default,
        resolver = MeshGltf.denyExternal,
        decodeImages = false,
        decodeCompressed = true,
        strictSpec = true
      }

      (* 1. Duplicate JSON keys rejected in both decode and decodeString *)
      val dupKeyJson = "{\"asset\":{\"version\":\"2.0\",\"version\":\"2.0\"}}"
      val dupKeyStrRej = expectMeshError (MeshError.Format, fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions dupKeyJson)
      val dupKeyBytesRej = expectMeshError (MeshError.Format, fn () =>
        MeshGltf.decode MeshGltf.defaultReadOptions (Byte.stringToBytes dupKeyJson))

      (* 2. Tiny 200-byte accessor OOB pre-allocation bomb & bufferView int overflow & invalid byteStride *)
      val buf16B64 = Base64.encode (Word8Vector.tabulate (16, fn _ => 0w0))
      val accBombJson = String.concat [
        "{\"asset\":{\"version\":\"2.0\"},",
        "\"buffers\":[{\"byteLength\":16,\"uri\":\"data:application/octet-stream;base64,", buf16B64, "\"}],",
        "\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":16}],",
        "\"accessors\":[{\"bufferView\":0,\"componentType\":5121,\"count\":10000000,\"type\":\"VEC3\"}],",
        "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}],",
        "\"nodes\":[{\"mesh\":0}],\"scenes\":[{\"nodes\":[0]}],\"scene\":0}"
      ]
      val accBombRej = expectMeshErrorAny ([MeshError.Format, MeshError.LimitExceeded], fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions accBombJson)

      val nearMaxIntStr = Int.toString (Option.valOf Int.maxInt - 10)
      val bvOvJson = String.concat [
        "{\"asset\":{\"version\":\"2.0\"},",
        "\"buffers\":[{\"byteLength\":16,\"uri\":\"data:application/octet-stream;base64,", buf16B64, "\"}],",
        "\"bufferViews\":[{\"buffer\":0,\"byteOffset\":", nearMaxIntStr, ",\"byteLength\":100}]}"
      ]
      val bvOvRej = expectMeshError (MeshError.Format, fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions bvOvJson)

      val badStrideJson = String.concat [
        "{\"asset\":{\"version\":\"2.0\"},",
        "\"buffers\":[{\"byteLength\":16,\"uri\":\"data:application/octet-stream;base64,", buf16B64, "\"}],",
        "\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":16,\"byteStride\":6}]}"
      ]
      val badStrideRej = expectMeshError (MeshError.Format, fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions badStrideJson)

      (* 3. strictSpec checks: matrix+TRS, signed indices, normalized FLOAT, GLB BOM, dup JSON chunk *)
      val matAndTrsJson = String.concat [
        "{\"asset\":{\"version\":\"2.0\"},",
        "\"nodes\":[{\"matrix\":[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1],\"translation\":[1,0,0]}],",
        "\"scenes\":[{\"nodes\":[0]}],\"scene\":0}"
      ]
      val matAndTrsRej = expectMeshError (MeshError.Format, fn () =>
        MeshGltf.decodeString strictRead matAndTrsJson)

      val buf36 = ByteBuf.new 48
      val () = List.app (fn x => ByteBuf.pushF32LE (buf36, x))
        [0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  0.0, 1.0, 0.0]
      val () = List.app (fn k => ByteBuf.pushU16LE (buf36, k)) [0, 1, 2]
      val buf42B64 = Base64.encode (ByteBuf.toVector buf36)
      val signedIdxJson = String.concat [
        "{\"asset\":{\"version\":\"2.0\"},",
        "\"buffers\":[{\"byteLength\":42,\"uri\":\"data:application/octet-stream;base64,", buf42B64, "\"}],",
        "\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36},{\"buffer\":0,\"byteOffset\":36,\"byteLength\":6}],",
        "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},",
        "{\"bufferView\":1,\"componentType\":5122,\"count\":3,\"type\":\"SCALAR\"}],",
        "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1}]}],",
        "\"nodes\":[{\"mesh\":0}],\"scenes\":[{\"nodes\":[0]}],\"scene\":0}"
      ]
      val signedIdxRej = expectMeshError (MeshError.InvalidAttribute, fn () =>
        MeshGltf.decodeString strictRead signedIdxJson)

      val normFloatJson = String.concat [
        "{\"asset\":{\"version\":\"2.0\"},",
        "\"buffers\":[{\"byteLength\":42,\"uri\":\"data:application/octet-stream;base64,", buf42B64, "\"}],",
        "\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":36}],",
        "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"normalized\":true,\"count\":3,\"type\":\"VEC3\"}],",
        "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}],",
        "\"nodes\":[{\"mesh\":0}],\"scenes\":[{\"nodes\":[0]}],\"scene\":0}"
      ]
      val normFloatRej = expectMeshError (MeshError.InvalidAttribute, fn () =>
        MeshGltf.decodeString strictRead normFloatJson)

      fun mkGlbWithChunks (chunks : (Word32.word * Word8Vector.vector) list) : Word8Vector.vector =
        let
          val payloadLen = List.foldl (fn ((_, v), acc) => acc + 8 + Word8Vector.length v) 0 chunks
          val b = ByteBuf.new (12 + payloadLen)
          val () = ByteBuf.pushU32LE (b, 0wx46546C67)
          val () = ByteBuf.pushU32LE (b, 0w2)
          val () = ByteBuf.pushU32LE (b, Word32.fromInt (12 + payloadLen))
          val () = List.app (fn (ct, v) =>
            (ByteBuf.pushU32LE (b, Word32.fromInt (Word8Vector.length v));
             ByteBuf.pushU32LE (b, ct);
             ByteBuf.pushBytes (b, v))) chunks
        in
          ByteBuf.toVector b
        end
      fun expectMeshCode (code : string, f : unit -> 'a) : bool =
        (f (); false)
        handle MeshError.MeshError e => #code e = code

      val bomJsonChunk = Word8Vector.concat [
        Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF],
        Byte.stringToBytes "{\"asset\":{\"version\":\"2.0\"}}  "
      ] (* 3 + 27 + 2 = 32 bytes, 4-byte aligned *)
      val glbBomRej = expectMeshCode ("GLB_JSON_BOM", fn () =>
        MeshGltf.decode strictRead (mkGlbWithChunks [(0wx4E4F534A, bomJsonChunk)]))
      val okJsonChunk = Byte.stringToBytes "{\"asset\":{\"version\":\"2.0\"}} " (* 27 + 1 = 28 bytes *)
      val glbDupJsonRej = expectMeshCode ("GLB_DUP_JSON", fn () =>
        MeshGltf.decode strictRead (mkGlbWithChunks [(0wx4E4F534A, okJsonChunk), (0wx4E4F534A, okJsonChunk)]))

      (* 4. validateAsset catches NaN in material factors & node TransformMatrix *)
      val nanVal = Option.valOf (Real.fromString "nan")
      val baseMat = MeshScene.defaultMaterial
      val nanMat : MeshScene.pbr_material = {
        name = SOME "nan_mat",
        baseColorFactor = #baseColorFactor baseMat,
        baseColorTexture = NONE,
        metallicFactor = nanVal,
        roughnessFactor = nanVal,
        metallicRoughnessTexture = NONE,
        normalTexture = NONE,
        occlusionTexture = NONE,
        emissiveFactor = #emissiveFactor baseMat,
        emissiveStrength = nanVal,
        emissiveTexture = NONE,
        alphaMode = #alphaMode baseMat,
        doubleSided = false,
        unlit = false,
        ior = nanVal,
        specularFactor = #specularFactor baseMat,
        specularColorFactor = #specularColorFactor baseMat,
        transmissionFactor = #transmissionFactor baseMat,
        clearcoatFactor = #clearcoatFactor baseMat,
        clearcoatRoughnessFactor = #clearcoatRoughnessFactor baseMat,
        sheenColorFactor = #sheenColorFactor baseMat,
        sheenRoughnessFactor = #sheenRoughnessFactor baseMat
      }
      val nanMatAsset : MeshGltf.gltf_asset = {
        scene = {
          name = NONE,
          meshes = Vector.fromList [],
          materials = Vector.fromList [nanMat],
          images = Vector.fromList [],
          textures = Vector.fromList [],
          samplers = Vector.fromList [],
          cameras = Vector.fromList [],
          lights = Vector.fromList [],
          nodes = Vector.fromList [],
          roots = Vector.fromList [],
          skins = Vector.fromList [],
          animations = Vector.fromList []
        },
        images = Vector.fromList [],
        extensionsUsed = [],
        extensionsRequired = [],
        assetVersion = "2.0",
        generator = NONE,
        copyright = NONE,
        extras = NONE
      }
      val nanMatIssues = MeshGltf.validateAsset nanMatAsset

      (* 5. EXT_meshopt_compression glTF JSON emits spec-compliant fallback buffer (buffers.length = 2) *)
      val sph = MeshPrim.icoSphere {radius = 1.0, subdivisions = 1}
      val moptGltfBytes = MeshGltf.encodeMesh {
        binaryGlb = false,
        embedDataUris = true,
        prettyJson = false,
        imageCodec = MeshGltf.EncodePng,
        compression = MeshGltf.CompressMeshopt {filterNormals = false},
        quantizePositions = false,
        generator = "RuneTest"
      } sph
      val moptRootJson = Json.parseBytes JsonConfig.default moptGltfBytes
      val moptBufCount =
        case Json.getField ("buffers", moptRootJson) of
          SOME (Json.Array bs) => List.length bs
        | _ => 0
      val moptGltfDec = MeshGltf.decode MeshGltf.defaultReadOptions moptGltfBytes

      (* 6. quantizePositions=true on instanced node preserves exact instance translation (not scaled by halfExt!) *)
      val smallBox = MeshPrim.box {width = 0.5, height = 0.5, depth = 0.5}
      val instXforms = Vector.fromList [
        Geom3d.mat4Compose {translation = Geom3d.vec3 (0.0, 0.0, 0.0), rotation = Geom3d.quatIdentity, scale = Geom3d.vec3 (1.0, 1.0, 1.0)},
        Geom3d.mat4Compose {translation = Geom3d.vec3 (3.0, 0.0, 0.0), rotation = Geom3d.quatIdentity, scale = Geom3d.vec3 (1.0, 1.0, 1.0)}
      ]
      val instScene : MeshScene.scene = {
        name = SOME "inst_quant",
        meshes = Vector.fromList [smallBox],
        materials = Vector.fromList [MeshScene.defaultMaterial],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = Vector.fromList [{
          name = SOME "inst_node",
          transform = MeshScene.identityTransform,
          children = Vector.fromList [],
          meshIndex = SOME 0,
          skinIndex = NONE,
          cameraIndex = NONE,
          lightIndex = NONE,
          morphWeights = NONE,
          instanceTransforms = SOME instXforms
        }],
        roots = Vector.fromList [0],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
      val instQuantBytes = MeshGltf.encode {
        binaryGlb = true,
        embedDataUris = true,
        prettyJson = false,
        imageCodec = MeshGltf.EncodePng,
        compression = MeshGltf.CompressNone,
        quantizePositions = true,
        generator = "RuneTest"
      } {
        scene = instScene,
        images = Vector.fromList [],
        extensionsUsed = [],
        extensionsRequired = [],
        assetVersion = "2.0",
        generator = NONE,
        copyright = NONE,
        extras = NONE
      }
      val instQuantFlat = MeshGltf.decodeMesh MeshGltf.defaultReadOptions instQuantBytes
      val maxInstX =
        let
          val nv = Mesh.vertexCount instQuantFlat
          fun lp (i, mx) =
            if i >= nv then mx
            else
              let val x = #x (Mesh.vertexPos (instQuantFlat, i))
              in lp (i + 1, if x > mx then x else mx) end
        in
          lp (0, ~1.0e30)
        end

      (* 7. decodeMesh instancing flattening bomb rejected pre-flattening *)
      val manyInsts = Vector.tabulate (50, fn i =>
        Geom3d.mat4Compose {
          translation = Geom3d.vec3 (Real.fromInt i, 0.0, 0.0),
          rotation = Geom3d.quatIdentity,
          scale = Geom3d.vec3 (1.0, 1.0, 1.0)
        })
      val bombInstScene : MeshScene.scene = {
        name = NONE,
        meshes = Vector.fromList [smallBox],
        materials = Vector.fromList [MeshScene.defaultMaterial],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = Vector.fromList [{
          name = NONE,
          transform = MeshScene.identityTransform,
          children = Vector.fromList [],
          meshIndex = SOME 0,
          skinIndex = NONE,
          cameraIndex = NONE,
          lightIndex = NONE,
          morphWeights = NONE,
          instanceTransforms = SOME manyInsts
        }],
        roots = Vector.fromList [0],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
      val bombInstGlb = MeshGltf.encode MeshGltf.defaultWriteOptions {
        scene = bombInstScene,
        images = Vector.fromList [],
        extensionsUsed = [],
        extensionsRequired = [],
        assetVersion = "2.0",
        generator = NONE,
        copyright = NONE,
        extras = NONE
      }
      val tightFlatLim : MeshIoLimits.limits = {
        core = {
          maxVertices = 500,
          maxTriangles = 500,
          maxPolygons = 500,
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
        maxDracoSymbols = 1024
      }
      val instBombRej = expectMeshError (MeshError.LimitExceeded, fn () =>
        MeshGltf.decodeMesh {
          limits = tightFlatLim, resolver = MeshGltf.denyExternal,
          decodeImages = false, decodeCompressed = true, strictSpec = false
        } bombInstGlb)

      (* 8. encode rejects NaN material factors via fmtReal; sandboxDirResolver rejects percent-encoded URI scheme *)
      val nanEncodeRej = expectMeshError (MeshError.Degenerate, fn () =>
        MeshGltf.encode MeshGltf.defaultWriteOptions nanMatAsset)

      val tmpDir = "/tmp/rune_gltf_sandbox_test"
      val () = if OS.FileSys.isDir tmpDir handle OS.SysErr _ => false then ()
               else OS.FileSys.mkDir tmpDir
      val gltfSb = MeshGltf.sandboxDirResolver tmpDir
      val pctSchemeRej = expectMeshError (MeshError.ExternalRef, fn () =>
        gltfSb "file%3A///etc/passwd")
    in
      check ("glTF rejects duplicate JSON keys, accessor OOB pre-allocation bomb, bv overflow, bad byteStride",
        dupKeyStrRej andalso dupKeyBytesRej andalso accBombRej andalso bvOvRej andalso badStrideRej);
      check ("glTF strictSpec rejects matrix+TRS, signed indices, normalized FLOAT, GLB BOM, dup JSON chunk",
        matAndTrsRej andalso signedIdxRej andalso normFloatRej andalso glbBomRej andalso glbDupJsonRej);
      check ("glTF validateAsset catches NaN factors, meshopt emits fallback buffer, quantizePositions preserves instancing",
        List.length nanMatIssues >= 4
        andalso moptBufCount = 2
        andalso Mesh.triangleCount (Vector.sub (#meshes (#scene moptGltfDec), 0)) = Mesh.triangleCount sph
        andalso approx (0.01, maxInstX, 3.25));
      check ("glTF rejects instancing flattening bomb, NaN encode, and percent-encoded URI scheme",
        instBombRej andalso nanEncodeRej andalso pctSchemeRej)
    end

  fun testMeshFormatHardening () =
    let
      val box = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}

      (* 1. .stl.gz wrapping binary STL whose header starts with "solid facet_box\0..." *)
      val solidBinStl = MeshStl.encode {
        format = MeshStl.StlBinary,
        header = "solid facet_box",
        encodeVisCamColors = false
      } box
      val solidBinGz = Gzip.compress Deflate.Default solidBinStl
      val solidBinSniff = MeshFormat.detectBytes {filenameHint = SOME "box.stl.gz"} solidBinGz
      val solidBinSniffNoHint = MeshFormat.detectBytes {filenameHint = NONE} solidBinGz
      val solidBinMesh = MeshFormat.loadMesh {limits = MeshIoLimits.default, formatHint = NONE} solidBinGz
      val solidBinScene = MeshFormat.loadScene {
        limits = MeshIoLimits.default, formatHint = NONE, resolver = MeshGltf.denyExternal
      } solidBinGz

      (* 2. .stl.gz wrapping binary STL whose 80-byte header starts with gzip magic 0x1F 0x8B *)
      val gzMagicHeader = Byte.bytesToString (Word8Vector.fromList [0wx1F, 0wx8B, 0wx08, 0wx00])
      val magicBinStl = MeshStl.encode {
        format = MeshStl.StlBinary,
        header = gzMagicHeader,
        encodeVisCamColors = false
      } box
      val magicBinGz = Gzip.compress Deflate.Default magicBinStl
      val magicScene = MeshFormat.loadScene {
        limits = MeshIoLimits.default, formatHint = SOME MeshFormat.FmtStlBinary,
        resolver = MeshGltf.denyExternal
      } magicBinGz
    in
      check ("MeshFormat detects .stl.gz binary STL starting with 'solid facet' (with & without hint) and loads cleanly",
        solidBinSniff = SOME MeshFormat.FmtStlBinary
        andalso solidBinSniffNoHint = SOME MeshFormat.FmtStlBinary
        andalso Mesh.triangleCount solidBinMesh = 12
        andalso #format solidBinScene = MeshFormat.FmtStlBinary
        andalso Vector.length (#meshes (#scene solidBinScene)) = 1);
      check ("MeshFormat loadScene does not double-decompress .stl.gz whose STL header starts with 0x1F 0x8B",
        #format magicScene = MeshFormat.FmtStlBinary
        andalso Mesh.triangleCount (Vector.sub (#meshes (#scene magicScene), 0)) = 12)
    end

  val tests =
    Test.describe "mesh/io/gltf-format"
      [Test.it "MeshGltf-roundtrip-and-extensions" testGltfRoundTripsAndExtensions,
       Test.it "MeshGltf-comptypes-sparse-modes" testGltfAllCompTypesSparseAndModes,
       Test.it "MeshGltf-hardening-and-spec" testGltfHardeningAndSpec,
       Test.it "MeshFormat-all-9-and-compression" testMeshFormat,
       Test.it "MeshFormat-hardening" testMeshFormatHardening]
end

structure MeshIoGltfFormatTestsMain =
  Main (struct val name = "mesh/io/gltf-format" val tests = MeshIoGltfFormatTests.tests end)
val () = MeshIoGltfFormatTestsMain.main ()
