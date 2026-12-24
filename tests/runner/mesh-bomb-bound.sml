(* M20 capped-heap bomb-resistance & O(1) streaming proof for lib/mesh and
   lib/mesh/io inside a hard 16 MiB VM heap cap
   (--heap-size 16777216 --heap-limit 16777216):
     1.  stl-binary-overflow-bomb (84+50=134 bytes claiming 0x7FFFFFFF triangles)
     2.  ply-element-and-list-bombs (999999999 vertices, 50000000 face list count)
     3.  obj-arity-and-traversal-bombs (maxPolygonArity+1, mtllib ../../../etc/passwd)
     4.  off-count-overflow-bomb (OFF 1000000000 1000000000 0)
     5.  threemf-zip-and-xml-bombs (ZIP expansion, maxZipEntries+1, deep XML/entity)
     6.  gltf-cycle-and-depth-bombs (0->1->0 cycle, maxSceneDepth+1 chain)
     7.  gltf-sparse-and-bv-oob-bombs (sparse count > maxVertices, bufferView OOB)
     8.  gltf-embedded-image-bombs (65536x65536 PNG/JPEG data URI > maxTextureBytes)
     9.  meshopt-decompression-bomb (count * byteStride > maxDecompressedBytes)
     10. draco-bitstream-bombs (huge counts, malformed rANS table, truncated EdgeBreaker)
     11. csg-and-voxel-bombs (maxCsgTriangles, maxVoxelCells)
     12. compressed-wrapper-bombs (.gz and .zst > maxDecompressedBytes in MeshFormat)
     13. stl-150k-streaming-o1 (streamWrite + streamRead 150,000 triangles)
     14. ply-100k-200k-streaming-o1 (streamWriteMesh + streamRead 100kV / 200kF) *)
structure MeshBombBound =
struct
  structure E = MeshError
  structure L = MeshLimits
  structure BB = ByteBuf

  fun raisesMesh (name : string, cats : E.category list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.MeshError {category, ...} =>
                        List.exists (fn c => c = category) cats
                    | _ => false
    }

  fun le32Bytes (w : Word32.word) : Word8Vector.vector =
    let
      val arr = Word8Array.array (4, 0w0)
      val () = Binary.setU32LE (arr, 0, w)
    in
      Word8Array.vector arr
    end

  fun be32Bytes (w : Word32.word) : Word8Vector.vector =
    let
      val arr = Word8Array.array (4, 0w0)
      val () = Binary.setU32BE (arr, 0, w)
    in
      Word8Array.vector arr
    end

  fun crc32Of (v : Word8Vector.vector) : Word32.word =
    let
      val n = Word8Vector.length v
      fun stepBit (c : Word32.word, 0) = c
        | stepBit (c, k) =
            if Word32.andb (c, 0w1) <> 0w0 then
              stepBit (Word32.xorb (Word32.>> (c, 0w1), 0wxEDB88320), k - 1)
            else
              stepBit (Word32.>> (c, 0w1), k - 1)
      fun loop (i, crc : Word32.word) =
        if i >= n then Word32.xorb (crc, 0wxFFFFFFFF)
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val c1 = Word32.xorb (crc, b)
            val c2 = stepBit (c1, 8)
          in
            loop (i + 1, c2)
          end
    in
      loop (0, 0wxFFFFFFFF)
    end

  fun removeQuiet (path : string) : unit =
    (OS.FileSys.remove path handle OS.SysErr _ => ())

  (* 1. Binary STL triangle-count overflow bomb *)
  fun testStlBombs () : bool =
    let
      val hdr = Word8Vector.tabulate (80, fn _ => 0w0)
      val triCnt = le32Bytes (0wx7FFFFFFF : Word32.word)
      val oneFacet = Word8Vector.tabulate (50, fn _ => 0w0)
      val bomb134 = Word8Vector.concat [hdr, triCnt, oneFacet]
      val src = ByteSource.fromBytes bomb134
      val streamOk =
        raisesMesh ("stl-stream-0x7fffffff", [E.LimitExceeded], fn () =>
          MeshStl.streamRead MeshStl.defaultReadOptions src (fn (_, a) => a) ())
      val () = ByteSource.close src
    in
      raisesMesh ("stl-decode-0x7fffffff", [E.LimitExceeded], fn () =>
        MeshStl.decode MeshStl.defaultReadOptions bomb134)
      andalso streamOk
    end

  (* 2. PLY huge element / list-arity bomb *)
  fun testPlyBombs () : bool =
    let
      val asciiVertBomb = Byte.stringToBytes (
        "ply\n"
        ^ "format ascii 1.0\n"
        ^ "element vertex 999999999\n"
        ^ "property float x\n"
        ^ "property float y\n"
        ^ "property float z\n"
        ^ "end_header\n")
      val binVertHeader = Byte.stringToBytes (
        "ply\n"
        ^ "format binary_little_endian 1.0\n"
        ^ "element vertex 999999999\n"
        ^ "property float x\n"
        ^ "property float y\n"
        ^ "property float z\n"
        ^ "end_header\n")
      val binVertBomb = Word8Vector.concat [binVertHeader, Word8Vector.tabulate (12, fn _ => 0w0)]
      val asciiListBomb = Byte.stringToBytes (
        "ply\n"
        ^ "format ascii 1.0\n"
        ^ "element vertex 3\n"
        ^ "property float x\n"
        ^ "property float y\n"
        ^ "property float z\n"
        ^ "element face 1\n"
        ^ "property list int int vertex_indices\n"
        ^ "end_header\n"
        ^ "0 0 0\n"
        ^ "1 0 0\n"
        ^ "0 1 0\n"
        ^ "50000000 0 1 2\n")
      val binListHeader = Byte.stringToBytes (
        "ply\n"
        ^ "format binary_little_endian 1.0\n"
        ^ "element vertex 3\n"
        ^ "property float x\n"
        ^ "property float y\n"
        ^ "property float z\n"
        ^ "element face 1\n"
        ^ "property list uint int vertex_indices\n"
        ^ "end_header\n")
      val binListPayload = BB.new 64
      val () = (
        BB.pushF32LE (binListPayload, 0.0); BB.pushF32LE (binListPayload, 0.0); BB.pushF32LE (binListPayload, 0.0);
        BB.pushF32LE (binListPayload, 1.0); BB.pushF32LE (binListPayload, 0.0); BB.pushF32LE (binListPayload, 0.0);
        BB.pushF32LE (binListPayload, 0.0); BB.pushF32LE (binListPayload, 1.0); BB.pushF32LE (binListPayload, 0.0);
        BB.pushU32LE (binListPayload, 0w50000000);
        BB.pushU32LE (binListPayload, 0w0);
        BB.pushU32LE (binListPayload, 0w1);
        BB.pushU32LE (binListPayload, 0w2)
      )
      val binListBomb = Word8Vector.concat [binListHeader, BB.toVector binListPayload]
    in
      raisesMesh ("ply-ascii-vert-999999999", [E.LimitExceeded], fn () =>
        MeshPly.decodeMesh MeshPly.defaultReadOptions asciiVertBomb)
      andalso raisesMesh ("ply-bin-vert-999999999", [E.LimitExceeded], fn () =>
        MeshPly.decodeMesh MeshPly.defaultReadOptions binVertBomb)
      andalso raisesMesh ("ply-ascii-face-list-50000000", [E.LimitExceeded], fn () =>
        MeshPly.decodeMesh MeshPly.defaultReadOptions asciiListBomb)
      andalso raisesMesh ("ply-bin-face-list-50000000", [E.LimitExceeded, E.Format], fn () =>
        MeshPly.decodeMesh MeshPly.defaultReadOptions binListBomb)
    end

  (* 3. OBJ massive face-arity & mtllib path-traversal bomb *)
  fun testObjBombs () : bool =
    let
      val arityDef = #maxPolygonArity L.default + 1
      val objArityDef =
        "v 0 0 0\nv 1 0 0\nv 0 1 0\nf"
        ^ BombHarness.repeatStr (" 1", arityDef)
        ^ "\n"
      val arityStrict = #maxPolygonArity L.strict + 1
      val objArityStrict =
        "v 0 0 0\nv 1 0 0\nv 0 1 0\nf"
        ^ BombHarness.repeatStr (" 1", arityStrict)
        ^ "\n"
      val strictOpts : MeshObj.read_options = {
        limits = L.strict,
        resolver = MeshObj.denyExternal,
        triangulateMode = PolyMesh.Earcut,
        flipV = false,
        loadTextures = true
      }
      val traversalObj =
        "mtllib ../../../etc/passwd\n"
        ^ "v 0 0 0\nv 1 0 0\nv 0 1 0\n"
        ^ "f 1 2 3\n"
      val sandboxOpts : MeshObj.read_options = {
        limits = L.default,
        resolver = MeshObj.sandboxDirResolver "/tmp",
        triangulateMode = PolyMesh.Earcut,
        flipV = false,
        loadTextures = true
      }
    in
      raisesMesh ("obj-face-arity-default", [E.LimitExceeded], fn () =>
        MeshObj.decodeMesh MeshObj.defaultReadOptions objArityDef)
      andalso raisesMesh ("obj-face-arity-strict", [E.LimitExceeded], fn () =>
        MeshObj.decodeMesh strictOpts objArityStrict)
      andalso raisesMesh ("obj-mtllib-deny-external", [E.ExternalRef], fn () =>
        MeshObj.decodeScene MeshObj.defaultReadOptions traversalObj)
      andalso raisesMesh ("obj-mtllib-sandbox-traversal", [E.ExternalRef], fn () =>
        MeshObj.decodeScene sandboxOpts traversalObj)
    end

  (* 4. OFF vertex/face count overflow bomb *)
  fun testOffBombs () : bool =
    let
      val asciiOffBomb = Byte.stringToBytes "OFF\n1000000000 1000000000 0\n"
      val binOffBomb = Word8Vector.concat [
        Byte.stringToBytes "OFF BINARY\n",
        be32Bytes 0w1000000000,
        be32Bytes 0w1000000000,
        be32Bytes 0w0
      ]
    in
      raisesMesh ("off-ascii-1e9-counts", [E.LimitExceeded], fn () =>
        MeshOff.decodeMesh MeshOff.defaultReadOptions asciiOffBomb)
      andalso raisesMesh ("off-bin-1e9-counts", [E.LimitExceeded], fn () =>
        MeshOff.decodeMesh MeshOff.defaultReadOptions binOffBomb)
    end

  (* 5. 3MF ZIP-bomb, maxZipEntries + 1 archive, and deeply nested XML / entity expansion *)
  fun makeRawZipManyEntries (count : int) : Word8Vector.vector =
    let
      val payload = Byte.stringToBytes "<x/>"
      val comp = Deflate.compress Deflate.Default payload
      val out = BB.new 4096
      val name0 = Byte.stringToBytes "e0.xml"
      val () = (
        BB.pushU32LE (out, 0wx04034B50);
        BB.pushU16LE (out, 20); BB.pushU16LE (out, 0);
        BB.pushU16LE (out, 8); BB.pushU16LE (out, 0); BB.pushU16LE (out, 0x0021);
        BB.pushU32LE (out, crc32Of payload);
        BB.pushU32LE (out, Word32.fromInt (Word8Vector.length comp));
        BB.pushU32LE (out, Word32.fromInt (Word8Vector.length payload));
        BB.pushU16LE (out, Word8Vector.length name0); BB.pushU16LE (out, 0);
        BB.pushBytes (out, name0);
        BB.pushBytes (out, comp)
      )
      val cdStart = BB.length out
      fun pushCd i =
        if i >= count then ()
        else
          let val nm = Byte.stringToBytes ("e" ^ Int.toString i ^ ".xml")
          in
            BB.pushU32LE (out, 0wx02014B50);
            BB.pushU16LE (out, 20); BB.pushU16LE (out, 20); BB.pushU16LE (out, 0);
            BB.pushU16LE (out, 8); BB.pushU16LE (out, 0); BB.pushU16LE (out, 0x0021);
            BB.pushU32LE (out, crc32Of payload);
            BB.pushU32LE (out, Word32.fromInt (Word8Vector.length comp));
            BB.pushU32LE (out, Word32.fromInt (Word8Vector.length payload));
            BB.pushU16LE (out, Word8Vector.length nm); BB.pushU16LE (out, 0); BB.pushU16LE (out, 0);
            BB.pushU16LE (out, 0); BB.pushU16LE (out, 0);
            BB.pushU32LE (out, 0w0); BB.pushU32LE (out, 0w0);
            BB.pushBytes (out, nm);
            pushCd (i + 1)
          end
      val () = pushCd 0
      val cdSize = BB.length out - cdStart
      val () = (
        BB.pushU32LE (out, 0wx06054B50);
        BB.pushU16LE (out, 0); BB.pushU16LE (out, 0);
        BB.pushU16LE (out, count); BB.pushU16LE (out, count);
        BB.pushU32LE (out, Word32.fromInt cdSize);
        BB.pushU32LE (out, Word32.fromInt cdStart);
        BB.pushU16LE (out, 0)
      )
    in
      BB.toVector out
    end

  fun makeRawZipInflateBomb (declaredUncomp : Word32.word) : Word8Vector.vector =
    let
      val payload = Byte.stringToBytes "small"
      val comp = Deflate.compress Deflate.Default payload
      val out = BB.new 256
      val nm = Byte.stringToBytes "3D/3dmodel.model"
      val () = (
        BB.pushU32LE (out, 0wx04034B50);
        BB.pushU16LE (out, 20); BB.pushU16LE (out, 0);
        BB.pushU16LE (out, 8); BB.pushU16LE (out, 0); BB.pushU16LE (out, 0x0021);
        BB.pushU32LE (out, crc32Of payload);
        BB.pushU32LE (out, Word32.fromInt (Word8Vector.length comp));
        BB.pushU32LE (out, declaredUncomp);
        BB.pushU16LE (out, Word8Vector.length nm); BB.pushU16LE (out, 0);
        BB.pushBytes (out, nm);
        BB.pushBytes (out, comp)
      )
      val cdStart = BB.length out
      val () = (
        BB.pushU32LE (out, 0wx02014B50);
        BB.pushU16LE (out, 20); BB.pushU16LE (out, 20); BB.pushU16LE (out, 0);
        BB.pushU16LE (out, 8); BB.pushU16LE (out, 0); BB.pushU16LE (out, 0x0021);
        BB.pushU32LE (out, crc32Of payload);
        BB.pushU32LE (out, Word32.fromInt (Word8Vector.length comp));
        BB.pushU32LE (out, declaredUncomp);
        BB.pushU16LE (out, Word8Vector.length nm); BB.pushU16LE (out, 0); BB.pushU16LE (out, 0);
        BB.pushU16LE (out, 0); BB.pushU16LE (out, 0);
        BB.pushU32LE (out, 0w0); BB.pushU32LE (out, 0w0);
        BB.pushBytes (out, nm)
      )
      val cdSize = BB.length out - cdStart
      val () = (
        BB.pushU32LE (out, 0wx06054B50);
        BB.pushU16LE (out, 0); BB.pushU16LE (out, 0);
        BB.pushU16LE (out, 1); BB.pushU16LE (out, 1);
        BB.pushU32LE (out, Word32.fromInt cdSize);
        BB.pushU32LE (out, Word32.fromInt cdStart);
        BB.pushU16LE (out, 0)
      )
    in
      BB.toVector out
    end

  fun makeMinimal3mfArchive (modelXml : string) : Word8Vector.vector =
    let
      val relsXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        ^ "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        ^ "<Relationship Target=\"/3D/3dmodel.model\" Id=\"rel0\" "
        ^ "Type=\"http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel\"/>"
        ^ "</Relationships>\n"
    in
      Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "_rels/.rels", data = Byte.stringToBytes relsXml},
        {header = Zip.makeEntryHeader "3D/3dmodel.model", data = Byte.stringToBytes modelXml}
      ]
    end

  fun test3mfBombs () : bool =
    let
      val zipDeclBomb = makeRawZipInflateBomb (0wx20000000 : Word32.word)
      val bigZeros = Word8Vector.tabulate (131072, fn _ => 0w0)
      val zipActualBomb = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "3D/3dmodel.model", data = bigZeros}
      ]
      val tightLim : L.limits = {
        maxVertices = 1000, maxTriangles = 1000, maxPolygons = 1000, maxPolygonArity = 64,
        maxAttributes = 16, maxMorphTargets = 16, maxSceneNodes = 64, maxSceneDepth = 16,
        maxBuffers = 16, maxBufferBytes = IntInf.fromInt 65536,
        maxDecompressedBytes = IntInf.fromInt 65536, maxTextureBytes = IntInf.fromInt 65536,
        maxZipEntries = 32, maxDracoSymbols = 1024, maxBvhDepth = 32, maxOctreeDepth = 8,
        maxCsgTriangles = 100, maxVoxelCells = 1000
      }
      val tightOpts : Mesh3mf.read_options = {
        limits = tightLim, scaleToMeters = false, loadTextures = false
      }
      val strictOpts : Mesh3mf.read_options = {
        limits = L.strict, scaleToMeters = false, loadTextures = false
      }
      val entriesDefBomb = makeRawZipManyEntries (#maxZipEntries L.default + 1)
      val entriesStrict = Zip.createBytes Zip.defaultWriteOptions (
        List.tabulate (#maxZipEntries L.strict + 1, fn i =>
          {header = Zip.makeEntryHeader ("e" ^ Int.toString i ^ ".xml"),
           data = Byte.stringToBytes "<x/>"}))
      val deepXmlModel =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        ^ "<model xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">\n"
        ^ "<resources>"
        ^ BombHarness.repeatStr ("<object id=\"1\"><components>", 135)
        ^ "<component objectid=\"1\"/>"
        ^ BombHarness.repeatStr ("</components></object>", 135)
        ^ "</resources><build/></model>\n"
      val deep3mf = makeMinimal3mfArchive deepXmlModel
      val entityXmlModel =
        "<?xml version=\"1.0\"?>\n"
        ^ "<!DOCTYPE model [<!ENTITY a \"aaaaaaaaaa\">"
        ^ "<!ENTITY b \"&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;\">"
        ^ "<!ENTITY c \"&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;\">"
        ^ "<!ENTITY d \"&c;&c;&c;&c;&c;&c;&c;&c;&c;&c;\">]>\n"
        ^ "<model xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">"
        ^ "<metadata name=\"Title\">&d;</metadata><resources/><build/></model>\n"
      val entity3mf = makeMinimal3mfArchive entityXmlModel
    in
      raisesMesh ("3mf-zip-declared-512mib", [E.LimitExceeded], fn () =>
        Mesh3mf.decode Mesh3mf.defaultReadOptions zipDeclBomb)
      andalso raisesMesh ("3mf-zip-inflated-bomb", [E.LimitExceeded], fn () =>
        Mesh3mf.decode tightOpts zipActualBomb)
      andalso raisesMesh ("3mf-zip-maxEntries-default", [E.LimitExceeded], fn () =>
        Mesh3mf.decode Mesh3mf.defaultReadOptions entriesDefBomb)
      andalso raisesMesh ("3mf-zip-maxEntries-strict", [E.LimitExceeded], fn () =>
        Mesh3mf.decode strictOpts entriesStrict)
      andalso raisesMesh ("3mf-xml-deep-object-nest", [E.LimitExceeded], fn () =>
        Mesh3mf.decode Mesh3mf.defaultReadOptions deep3mf)
      andalso raisesMesh ("3mf-xml-entity-expansion", [E.ExternalRef, E.LimitExceeded, E.Format], fn () =>
        Mesh3mf.decode Mesh3mf.defaultReadOptions entity3mf)
    end

  (* 6. glTF / GLB cyclic node graph (0 -> 1 -> 0) and deep hierarchy (maxSceneDepth + 1) *)
  fun makeGltfBytes (json : string) : Word8Vector.vector =
    Byte.stringToBytes json

  fun wrapGlb (jsonStr : string, binBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val jRaw = Byte.stringToBytes jsonStr
      val jPad = (4 - (Word8Vector.length jRaw mod 4)) mod 4
      val jLen = Word8Vector.length jRaw + jPad
      val bPad = (4 - (Word8Vector.length binBytes mod 4)) mod 4
      val bLen = Word8Vector.length binBytes + bPad
      val hasBin = Word8Vector.length binBytes > 0
      val totalLen = 12 + 8 + jLen + (if hasBin then 8 + bLen else 0)
      val buf = BB.new totalLen
      fun pushPads (0, _) = ()
        | pushPads (k, w) = (BB.pushByte (buf, w); pushPads (k - 1, w))
    in
      BB.pushU32LE (buf, 0wx46546C67);
      BB.pushU32LE (buf, 0w2);
      BB.pushU32LE (buf, Word32.fromInt totalLen);
      BB.pushU32LE (buf, Word32.fromInt jLen);
      BB.pushU32LE (buf, 0wx4E4F534A);
      BB.pushBytes (buf, jRaw);
      pushPads (jPad, 0wx20);
      if hasBin then
        (BB.pushU32LE (buf, Word32.fromInt bLen);
         BB.pushU32LE (buf, 0wx004E4942);
         BB.pushBytes (buf, binBytes);
         pushPads (bPad, 0w0))
      else ();
      BB.toVector buf
    end

  fun testGltfHierarchyBombs () : bool =
    let
      val cycleJson =
        "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],"
        ^ "\"nodes\":[{\"children\":[1]},{\"children\":[0]}]}"
      val cycleGlb = wrapGlb (cycleJson, Word8Vector.fromList [])
      val depthCount = #maxSceneDepth L.default + 2
      val chainNodes =
        String.concatWith "," (List.tabulate (depthCount, fn i =>
          if i + 1 < depthCount then "{\"children\":[" ^ Int.toString (i + 1) ^ "]}"
          else "{}"))
      val deepJson =
        "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":["
        ^ chainNodes ^ "]}"
    in
      raisesMesh ("gltf-node-cycle", [E.Topology], fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions cycleJson)
      andalso raisesMesh ("glb-node-cycle", [E.Topology], fn () =>
        MeshGltf.decode MeshGltf.defaultReadOptions cycleGlb)
      andalso raisesMesh ("gltf-deep-hierarchy", [E.LimitExceeded], fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions deepJson)
    end

  (* 7. glTF sparse accessor (count > maxVertices) & buffer-view OOB bomb *)
  fun testGltfAccessorBombs () : bool =
    let
      val tinyBinB64 = Base64.encode (Word8Vector.tabulate (16, fn _ => 0w0))
      val sparseOverVertsJson =
        "{\"asset\":{\"version\":\"2.0\"},"
        ^ "\"buffers\":[{\"uri\":\"data:application/octet-stream;base64," ^ tinyBinB64 ^ "\",\"byteLength\":16}],"
        ^ "\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":4},"
        ^ "{\"buffer\":0,\"byteOffset\":4,\"byteLength\":12}],"
        ^ "\"accessors\":[{\"componentType\":5126,\"count\":10000001,\"type\":\"VEC3\","
        ^ "\"sparse\":{\"count\":1,\"indices\":{\"bufferView\":0,\"componentType\":5125},\"values\":{\"bufferView\":1}}}],"
        ^ "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]}"
      val sparseOverCountJson =
        "{\"asset\":{\"version\":\"2.0\"},"
        ^ "\"buffers\":[{\"uri\":\"data:application/octet-stream;base64," ^ tinyBinB64 ^ "\",\"byteLength\":16}],"
        ^ "\"bufferViews\":[{\"buffer\":0,\"byteOffset\":0,\"byteLength\":4},"
        ^ "{\"buffer\":0,\"byteOffset\":4,\"byteLength\":12}],"
        ^ "\"accessors\":[{\"componentType\":5126,\"count\":3,\"type\":\"VEC3\","
        ^ "\"sparse\":{\"count\":100,\"indices\":{\"bufferView\":0,\"componentType\":5125},\"values\":{\"bufferView\":1}}}],"
        ^ "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]}"
      val bvOobJson =
        "{\"asset\":{\"version\":\"2.0\"},"
        ^ "\"buffers\":[{\"uri\":\"data:application/octet-stream;base64," ^ tinyBinB64 ^ "\",\"byteLength\":16}],"
        ^ "\"bufferViews\":[{\"buffer\":0,\"byteOffset\":12,\"byteLength\":100}],"
        ^ "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],"
        ^ "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]}"
    in
      raisesMesh ("gltf-sparse-over-maxVertices", [E.LimitExceeded], fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions sparseOverVertsJson)
      andalso raisesMesh ("gltf-sparse-over-count", [E.Format], fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions sparseOverCountJson)
      andalso raisesMesh ("gltf-bufferview-oob", [E.Format], fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions bvOobJson)
    end

  (* 8. glTF embedded PNG/JPEG decompression bomb (65,536 x 65,536 > maxTextureBytes) *)
  fun makePngBombBytes (w : int, h : int) : Word8Vector.vector =
    let
      val sigBytes = Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]
      val ihdrBody = BB.new 17
      val () = (
        BB.pushString (ihdrBody, "IHDR");
        BB.pushU32BE (ihdrBody, Word32.fromInt w);
        BB.pushU32BE (ihdrBody, Word32.fromInt h);
        BB.pushIntByte (ihdrBody, 8);
        BB.pushIntByte (ihdrBody, 6);
        BB.pushIntByte (ihdrBody, 0);
        BB.pushIntByte (ihdrBody, 0);
        BB.pushIntByte (ihdrBody, 0)
      )
      val ihdrVec = BB.toVector ihdrBody
      val ihdrCrc = crc32Of ihdrVec
      val iendChunk = Word8Vector.fromList [
        0wx00, 0wx00, 0wx00, 0wx00,
        0wx49, 0wx45, 0wx4E, 0wx44,
        0wxAE, 0wx42, 0wx60, 0wx82
      ]
    in
      Word8Vector.concat [sigBytes, be32Bytes 0w13, ihdrVec, be32Bytes ihdrCrc, iendChunk]
    end

  fun makeJpegBombBytes (w : int, h : int) : Word8Vector.vector =
    Word8Vector.fromList [
      0wxFF, 0wxD8,
      0wxFF, 0wxC0, 0wx00, 0wx0B,
      0wx08,
      Word8.fromInt ((h div 256) mod 256), Word8.fromInt (h mod 256),
      Word8.fromInt ((w div 256) mod 256), Word8.fromInt (w mod 256),
      0wx01, 0wx01, 0wx11, 0wx00,
      0wxFF, 0wxD9
    ]

  fun testGltfImageBombs () : bool =
    let
      val pngB64 = Base64.encode (makePngBombBytes (65536, 65536))
      val jpgB64 = Base64.encode (makeJpegBombBytes (65535, 65535))
      val gltfPng =
        "{\"asset\":{\"version\":\"2.0\"},"
        ^ "\"images\":[{\"uri\":\"data:image/png;base64," ^ pngB64 ^ "\"}]}"
      val gltfJpg =
        "{\"asset\":{\"version\":\"2.0\"},"
        ^ "\"images\":[{\"uri\":\"data:image/jpeg;base64," ^ jpgB64 ^ "\"}]}"
    in
      raisesMesh ("gltf-png-65536x65536-bomb", [E.LimitExceeded], fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions gltfPng)
      andalso raisesMesh ("gltf-jpeg-65535x65535-bomb", [E.LimitExceeded], fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions gltfJpg)
    end

  (* 9. Meshopt decompression bomb (count * byteStride > maxDecompressedBytes) *)
  fun testMeshoptBombs () : bool =
    let
      val tinyPayload = Word8Vector.fromList [0wxA0, 0wx00, 0wx00, 0wx00]
      val binB64 = Base64.encode (Word8Vector.tabulate (16, fn _ => 0wxA0))
      val gltfMeshoptBomb =
        "{\"asset\":{\"version\":\"2.0\"},"
        ^ "\"extensionsUsed\":[\"EXT_meshopt_compression\"],"
        ^ "\"extensionsRequired\":[\"EXT_meshopt_compression\"],"
        ^ "\"buffers\":[{\"uri\":\"data:application/octet-stream;base64," ^ binB64 ^ "\",\"byteLength\":16}],"
        ^ "\"bufferViews\":[{\"buffer\":0,\"byteLength\":16,\"extensions\":{\"EXT_meshopt_compression\":{"
        ^ "\"buffer\":0,\"byteOffset\":0,\"byteLength\":16,\"byteStride\":16,\"count\":100000000,\"mode\":\"ATTRIBUTES\"}}}]}"
    in
      raisesMesh ("meshopt-direct-overflow", [E.LimitExceeded], fn () =>
        MeshOptCodec.decodeBuffer {
          limits = L.default,
          count = 100000000,
          byteStride = 16,
          mode = MeshOptCodec.ModeAttributes,
          filter = MeshOptCodec.FilterNone
        } tinyPayload)
      andalso raisesMesh ("meshopt-gltf-overflow", [E.LimitExceeded], fn () =>
        MeshGltf.decodeString MeshGltf.defaultReadOptions gltfMeshoptBomb)
    end

  (* 10. Draco bitstream / rANS / EdgeBreaker bomb *)
  fun pushVarU32 (buf : BB.t, n : int) : unit =
    Leb128.pushUnsigned (buf, IntInf.fromInt n)

  fun testDracoBombs () : bool =
    let
      fun mkHdr (buf : BB.t, methodByte : int) =
        (BB.pushString (buf, "DRACO");
         BB.pushIntByte (buf, 2);
         BB.pushIntByte (buf, 2);
         BB.pushIntByte (buf, 1);
         BB.pushIntByte (buf, methodByte);
         BB.pushIntByte (buf, 0))
      (* Huge numEncodedVertices in EdgeBreaker *)
      val bHugeVerts = BB.new 32
      val () = (mkHdr (bHugeVerts, 1); BB.pushIntByte (bHugeVerts, 2); pushVarU32 (bHugeVerts, 100000000))
      (* Huge numFaces in EdgeBreaker *)
      val bHugeFaces = BB.new 32
      val () = (mkHdr (bHugeFaces, 1); BB.pushIntByte (bHugeFaces, 2); pushVarU32 (bHugeFaces, 3); pushVarU32 (bHugeFaces, 100000000))
      (* Huge numEncodedSymbols in EdgeBreaker *)
      val bHugeSyms = BB.new 32
      val () = (
        mkHdr (bHugeSyms, 1);
        BB.pushIntByte (bHugeSyms, 2);
        pushVarU32 (bHugeSyms, 3);
        pushVarU32 (bHugeSyms, 1);
        BB.pushIntByte (bHugeSyms, 1);
        pushVarU32 (bHugeSyms, 100000000)
      )
      (* Malformed rANS probability sum + truncated EdgeBreaker CLERS stream *)
      val bBadRans = BB.new 64
      val () = (
        mkHdr (bBadRans, 1);
        BB.pushIntByte (bBadRans, 2); (* valence EdgeBreaker *)
        pushVarU32 (bBadRans, 3); (* numEncVerts *)
        pushVarU32 (bBadRans, 1); (* numFaces *)
        BB.pushIntByte (bBadRans, 1); (* numAttrData *)
        pushVarU32 (bBadRans, 2); (* numSyms *)
        pushVarU32 (bBadRans, 0); (* numSplits *)
        pushVarU32 (bBadRans, 1); (* nStart *)
        BB.pushIntByte (bBadRans, 7); (* mask=7 (all 3 verts new) *)
        pushVarU32 (bBadRans, 1); (* nBnd *)
        pushVarU32 (bBadRans, 1); (* bndLen *)
        BB.pushIntByte (bBadRans, 0); (* 1-byte rANS bit stream header *)
        BB.pushIntByte (bBadRans, 1); (* scheme 1: raw rANS *)
        BB.pushIntByte (bBadRans, 12); (* precisionBits = 12 (prec = 4096) *)
        pushVarU32 (bBadRans, 2); (* alpSize = 2 *)
        pushVarU32 (bBadRans, 100); (* prob[0] = 100 *)
        pushVarU32 (bBadRans, 100)  (* prob[1] = 100 -> sum 200 <> 4096 *)
      )
      (* Truncated EdgeBreaker standard CLERS stream *)
      val bTruncEb = BB.new 64
      val () = (
        mkHdr (bTruncEb, 1);
        BB.pushIntByte (bTruncEb, 0); (* standard EdgeBreaker *)
        pushVarU32 (bTruncEb, 4); (* numEncVerts *)
        pushVarU32 (bTruncEb, 2); (* numFaces *)
        BB.pushIntByte (bTruncEb, 1); (* numAttrData *)
        pushVarU32 (bTruncEb, 1); (* numSyms *)
        pushVarU32 (bTruncEb, 0); (* numSplits *)
        pushVarU32 (bTruncEb, 1); (* nStart *)
        BB.pushIntByte (bTruncEb, 7); (* mask=7 *)
        pushVarU32 (bTruncEb, 3); (* nBnd *)
        pushVarU32 (bTruncEb, 0)  (* bndLen = 0 -> empty rANS bit buffer *)
      )
    in
      raisesMesh ("draco-huge-verts", [E.LimitExceeded], fn () =>
        MeshDraco.decodeMesh L.default (BB.toVector bHugeVerts))
      andalso raisesMesh ("draco-huge-faces", [E.LimitExceeded], fn () =>
        MeshDraco.decodeMesh L.default (BB.toVector bHugeFaces))
      andalso raisesMesh ("draco-huge-syms", [E.LimitExceeded], fn () =>
        MeshDraco.decodeMesh L.default (BB.toVector bHugeSyms))
      andalso raisesMesh ("draco-bad-rans-table", [E.Compression], fn () =>
        MeshDraco.decodeMesh L.default (BB.toVector bBadRans))
      andalso raisesMesh ("draco-trunc-eb-clers", [E.Compression], fn () =>
        MeshDraco.decodeMesh L.default (BB.toVector bTruncEb))
    end

  (* 11. CSG (maxCsgTriangles) & Voxel/SDF (maxVoxelCells) complexity bombs *)
  fun testCsgAndVoxelBombs () : bool =
    let
      val boxA = MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}
      val boxB = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val tightCsgLim : L.limits = {
        maxVertices = 1000, maxTriangles = 1000, maxPolygons = 1000, maxPolygonArity = 64,
        maxAttributes = 16, maxMorphTargets = 16, maxSceneNodes = 64, maxSceneDepth = 16,
        maxBuffers = 16, maxBufferBytes = IntInf.fromInt 65536,
        maxDecompressedBytes = IntInf.fromInt 65536, maxTextureBytes = IntInf.fromInt 65536,
        maxZipEntries = 32, maxDracoSymbols = 1024, maxBvhDepth = 32, maxOctreeDepth = 8,
        maxCsgTriangles = 16, maxVoxelCells = 1000
      }
      val bigTriMesh = Mesh.fromRaw {
        name = NONE,
        positions = RealVector.fromList [0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  0.0, 1.0, 0.0],
        indices = Vector.tabulate (3 * 50001, fn k => k mod 3),
        normals = NONE, tangents = NONE, texcoords0 = NONE, texcoords1 = NONE,
        colors = NONE, joints = NONE, weights = NONE, materialIds = NONE,
        morphTargets = Vector.fromList [], customVertexAttrs = [], customFaceAttrs = []
      }
      val unitBox : Geom3d.box3 = {
        minX = ~1.0, minY = ~1.0, minZ = ~1.0,
        maxX = 1.0, maxY = 1.0, maxZ = 1.0
      }
    in
      raisesMesh ("csg-maxCsgTriangles-tight", [E.LimitExceeded], fn () =>
        MeshCsg.boolean {
          operation = MeshCsg.Union,
          mode = MeshCsg.ExactCorefine,
          limits = tightCsgLim
        } (boxA, boxB))
      andalso raisesMesh ("csg-maxCsgTriangles-strict", [E.LimitExceeded], fn () =>
        MeshCsg.boolean {
          operation = MeshCsg.Union,
          mode = MeshCsg.ExactCorefine,
          limits = L.strict
        } (bigTriMesh, boxB))
      andalso raisesMesh ("implicit-sampleSdf-maxVoxelCells", [E.LimitExceeded], fn () =>
        MeshImplicit.sampleSdf {
          limits = L.default,
          bounds = unitBox,
          nx = 1000,
          ny = 1000,
          nz = 1000
        } (fn _ => 0.0))
      andalso raisesMesh ("implicit-voxelize-maxVoxelCells", [E.LimitExceeded], fn () =>
        MeshImplicit.voxelize {
          limits = L.default,
          resolution = 512,
          solid = true
        } boxA)
    end

  (* 12. .gz / .zst compressed mesh wrapper bomb exceeding maxDecompressedBytes *)
  fun testCompressedWrapperBombs () : bool =
    let
      val zeros = Word8Vector.tabulate (131072, fn _ => 0wx20)
      val gzBomb = Gzip.compress Deflate.Best zeros
      val zstBomb = Zstd.compress Deflate.Best zeros
      val tightLim : L.limits = {
        maxVertices = 1000, maxTriangles = 1000, maxPolygons = 1000, maxPolygonArity = 64,
        maxAttributes = 16, maxMorphTargets = 16, maxSceneNodes = 64, maxSceneDepth = 16,
        maxBuffers = 16, maxBufferBytes = IntInf.fromInt 65536,
        maxDecompressedBytes = IntInf.fromInt 65536, maxTextureBytes = IntInf.fromInt 65536,
        maxZipEntries = 32, maxDracoSymbols = 1024, maxBvhDepth = 32, maxOctreeDepth = 8,
        maxCsgTriangles = 100, maxVoxelCells = 1000
      }
    in
      raisesMesh ("format-gz-bomb", [E.LimitExceeded], fn () =>
        MeshFormat.loadMesh {limits = tightLim, formatHint = NONE} gzBomb)
      andalso raisesMesh ("format-zst-bomb", [E.LimitExceeded], fn () =>
        MeshFormat.loadMesh {limits = tightLim, formatHint = NONE} zstBomb)
    end

  (* 13. O(1)-memory streaming proof: 150,000-triangle binary STL *)
  fun testStreamingStl150k () : bool =
    let
      val path = "/tmp/m20_mesh_stream_150k.stl"
      val nTris = 150000
      val () = removeQuiet path
      val ok =
        (let
           val sink = ByteSink.toFile path
           fun writeFacets (emit : MeshStl.facet -> unit) : unit =
             let
               val n = {dx = 0.0, dy = 1.0, dz = 0.0}
               fun lp i =
                 if i >= nTris then ()
                 else
                   let
                     val x0 = Real.fromInt (i mod 150)
                     val x1 = x0 + 1.0
                     val z0 = Real.fromInt (i div 150)
                   in
                     emit {
                       normal = n,
                       v0 = {x = x0, y = 0.0, z = z0},
                       v1 = {x = x1, y = 1.0, z = z0},
                       v2 = {x = x0, y = 0.0, z = z0 + 1.0},
                       attr = 0w0
                     };
                     lp (i + 1)
                   end
             in
               lp 0
             end
           val () =
             MeshStl.streamWrite MeshStl.defaultWriteOptions {
               triangleCount = SOME nTris,
               writeFacets = writeFacets
             } sink
             handle ex => ((ByteSink.close sink handle _ => ()); raise ex)
           val () = (ByteSink.flush sink; ByteSink.close sink)

           val src = ByteSource.fromFile path
           val initAcc = (0, Real.posInf, Real.posInf, Real.posInf,
                             Real.negInf, Real.negInf, Real.negInf)
           fun stepFacet (fac : MeshStl.facet, (cnt, minX, minY, minZ, maxX, maxY, maxZ)) =
             let
               fun addPt (p : Geom3d.point3, (lx, ly, lz, hx, hy, hz)) =
                 (Real.min (lx, #x p), Real.min (ly, #y p), Real.min (lz, #z p),
                  Real.max (hx, #x p), Real.max (hy, #y p), Real.max (hz, #z p))
               val b0 = addPt (#v0 fac, (minX, minY, minZ, maxX, maxY, maxZ))
               val b1 = addPt (#v1 fac, b0)
               val (lx, ly, lz, hx, hy, hz) = addPt (#v2 fac, b1)
             in
               (cnt + 1, lx, ly, lz, hx, hy, hz)
             end
           val (gotCount, lx, ly, lz, hx, hy, hz) =
             MeshStl.streamRead MeshStl.defaultReadOptions src stepFacet initAcc
             handle ex => ((ByteSource.close src handle _ => ()); raise ex)
           val () = ByteSource.close src
           fun approx (a, b) = Real.abs (a - b) < 1.0e~4
         in
           gotCount = nTris
           andalso approx (lx, 0.0) andalso approx (ly, 0.0) andalso approx (lz, 0.0)
           andalso approx (hx, 150.0) andalso approx (hy, 1.0) andalso approx (hz, 1000.0)
         end)
        handle _ => false
      val () = removeQuiet path
    in
      ok
    end

  (* 14. O(1)-memory streaming proof: 100,000-vertex / 200,000-triangle binary LE PLY *)
  fun testStreamingPly100k200k () : bool =
    let
      val path = "/tmp/m20_mesh_stream_100k_200k.ply"
      val nVerts = 100000
      val nFaces = 200000
      val () = removeQuiet path
      val ok =
        (let
           val sink = ByteSink.toFile path
           fun writeV (emit : Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit) =
             let
               fun lp i =
                 if i >= nVerts then ()
                 else
                   (emit ({x = Real.fromInt (i mod 1000),
                           y = Real.fromInt (i div 1000),
                           z = Real.fromInt (i mod 17)}, NONE, NONE);
                    lp (i + 1))
             in
               lp 0
             end
           fun writeF (emit : int vector -> unit) =
             let
               fun lp f =
                 if f >= nFaces then ()
                 else
                   (emit (Vector.fromList [f mod nVerts, (f + 1) mod nVerts, (f + 2) mod nVerts]);
                    lp (f + 1))
             in
               lp 0
             end
           val () =
             MeshPly.streamWriteMesh MeshPly.defaultWriteOptions {
               vertexCount = nVerts,
               faceCount = nFaces,
               hasNormals = false,
               hasColors = false,
               writeVertices = writeV,
               writeFaces = writeF
             } sink
             handle ex => ((ByteSink.close sink handle _ => ()); raise ex)
           val () = (ByteSink.flush sink; ByteSink.close sink)

           val src = ByteSource.fromFile path
           val gotV = ref 0
           val gotF = ref 0
           val vChecksum = ref (0w0 : Word64.word)
           val fChecksum = ref (0w0 : Word64.word)
           val hdrVerts = ref ~1
           val hdrFaces = ref ~1
           fun onHdr (h : MeshPly.ply_header) =
             List.app (fn (el : MeshPly.element_decl) =>
               if #name el = "vertex" then hdrVerts := #count el
               else if #name el = "face" then hdrFaces := #count el
               else ()) (#elements h)
           fun onVert (p : Geom3d.point3, _, _) =
             let
               val ix = Real.round (#x p)
               val iy = Real.round (#y p)
               val iz = Real.round (#z p)
               val term = Word64.fromInt (ix + 3 * iy + 7 * iz + 1)
             in
               gotV := !gotV + 1;
               vChecksum := Word64.+ (Word64.* (!vChecksum, 0w1315423911), term)
             end
           fun onFace (iv : int vector) =
             if Vector.length iv <> 3 then ()
             else
               let
                 val a = Vector.sub (iv, 0)
                 val b = Vector.sub (iv, 1)
                 val c = Vector.sub (iv, 2)
                 val term = Word64.fromInt (a + 3 * b + 7 * c + 1)
               in
                 gotF := !gotF + 1;
                 fChecksum := Word64.+ (Word64.* (!fChecksum, 0w2654435761), term)
               end
           val () =
             MeshPly.streamRead MeshPly.defaultReadOptions src {
               onHeader = onHdr,
               onVertex = onVert,
               onFace = onFace
             }
             handle ex => ((ByteSource.close src handle _ => ()); raise ex)
           val () = ByteSource.close src

           fun expectedVChecksum (i, acc) =
             if i >= nVerts then acc
             else
               let
                 val ix = i mod 1000
                 val iy = i div 1000
                 val iz = i mod 17
                 val term = Word64.fromInt (ix + 3 * iy + 7 * iz + 1)
               in
                 expectedVChecksum (i + 1, Word64.+ (Word64.* (acc, 0w1315423911), term))
               end
           fun expectedFChecksum (f, acc) =
             if f >= nFaces then acc
             else
               let
                 val a = f mod nVerts
                 val b = (f + 1) mod nVerts
                 val c = (f + 2) mod nVerts
                 val term = Word64.fromInt (a + 3 * b + 7 * c + 1)
               in
                 expectedFChecksum (f + 1, Word64.+ (Word64.* (acc, 0w2654435761), term))
               end
         in
           !hdrVerts = nVerts andalso !hdrFaces = nFaces
           andalso !gotV = nVerts andalso !gotF = nFaces
           andalso !vChecksum = expectedVChecksum (0, 0w0)
           andalso !fChecksum = expectedFChecksum (0, 0w0)
         end)
        handle _ => false
      val () = removeQuiet path
    in
      ok
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "mesh-bomb-bound",
      checks = [
        ("stl-binary-overflow-bomb", testStlBombs),
        ("ply-element-and-list-bombs", testPlyBombs),
        ("obj-arity-and-traversal-bombs", testObjBombs),
        ("off-count-overflow-bomb", testOffBombs),
        ("threemf-zip-and-xml-bombs", test3mfBombs),
        ("gltf-cycle-and-depth-bombs", testGltfHierarchyBombs),
        ("gltf-sparse-and-bv-oob-bombs", testGltfAccessorBombs),
        ("gltf-embedded-image-bombs", testGltfImageBombs),
        ("meshopt-decompression-bomb", testMeshoptBombs),
        ("draco-bitstream-bombs", testDracoBombs),
        ("csg-and-voxel-bombs", testCsgAndVoxelBombs),
        ("compressed-wrapper-bombs", testCompressedWrapperBombs),
        ("stl-150k-streaming-o1", testStreamingStl150k),
        ("ply-100k-200k-streaming-o1", testStreamingPly100k200k)
      ]
    }
end

val () = MeshBombBound.main ()
