(* Immutable densely-indexed 3D triangle mesh representation backed by unboxed
   float64 `RealVector.vector` coordinate and attribute arrays, with MikkTSpace
   tangent generation, coordinate-system conversion, and functional builders. *)

(* Implements: MESH *)
structure Mesh :> MESH =
struct
  datatype coord_system =
      YUpRightHanded
    | ZUpRightHanded
    | YUpLeftHanded
    | ZUpLeftHanded

  datatype normal_mode =
      AreaWeighted
    | AngleWeighted
    | UniformWeighted
    | CreaseAngle of real

  type morph_target = {
    name : string option,
    positionDeltas : RealVector.vector,
    normalDeltas : RealVector.vector option,
    tangentDeltas : RealVector.vector option
  }

  datatype custom_attr =
      CustomReal of {components : int, data : RealVector.vector}
    | CustomInt of {components : int, data : int vector}

  type raw_mesh = {
    name : string option,
    positions : RealVector.vector,
    indices : int vector,
    normals : RealVector.vector option,
    tangents : RealVector.vector option,
    texcoords0 : RealVector.vector option,
    texcoords1 : RealVector.vector option,
    colors : RealVector.vector option,
    joints : int vector option,
    weights : RealVector.vector option,
    materialIds : int vector option,
    morphTargets : morph_target vector,
    customVertexAttrs : (string * custom_attr) list,
    customFaceAttrs : (string * custom_attr) list
  }

  type t = raw_mesh

  type builder = {
    positions : real DynArray.t,
    indices : int DynArray.t,
    normals : real DynArray.t option ref,
    texcoords0 : real DynArray.t option ref,
    colors : real DynArray.t option ref,
    materialIds : int DynArray.t option ref,
    vertCount : int ref,
    triCount : int ref
  }

  val emptyRealVec = RealVector.fromList []
  val emptyIntVec = Vector.fromList []

  val empty : t = {
    name = NONE,
    positions = emptyRealVec,
    indices = emptyIntVec,
    normals = NONE,
    tangents = NONE,
    texcoords0 = NONE,
    texcoords1 = NONE,
    colors = NONE,
    joints = NONE,
    weights = NONE,
    materialIds = NONE,
    morphTargets = Vector.fromList [],
    customVertexAttrs = [],
    customFaceAttrs = []
  }

  (* ---- Internal validation helpers ---- *)

  fun checkFiniteRealVec (code, label, v : RealVector.vector) =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else
          MeshError.fail (MeshError.Degenerate, code,
            label ^ " contains non-finite value at index " ^ Int.toString i)
    in
      loop 0
    end

  fun checkRealOpt (label, expectedLen, opt : RealVector.vector option) =
    case opt of
      NONE => ()
    | SOME v =>
        if RealVector.length v <> expectedLen then
          MeshError.fail (MeshError.InvalidAttribute, "MESH_ATTR_LENGTH",
            label ^ " length " ^ Int.toString (RealVector.length v)
            ^ " does not match expected " ^ Int.toString expectedLen)
        else
          checkFiniteRealVec ("MESH_NONFINITE_ATTR", label, v)

  fun checkCustomAttrs (scope, count, attrs : (string * custom_attr) list) =
    List.app (fn (k, attr) =>
      case attr of
        CustomReal {components, data} =>
          if components < 1 then
            MeshError.fail (MeshError.InvalidAttribute, "MESH_CUSTOM_COMPONENTS",
              scope ^ " custom attribute '" ^ k ^ "' has components < 1")
          else if RealVector.length data mod components <> 0
                  orelse RealVector.length data div components <> count then
            MeshError.fail (MeshError.InvalidAttribute, "MESH_CUSTOM_LENGTH",
              scope ^ " custom attribute '" ^ k ^ "' length mismatch")
          else
            checkFiniteRealVec ("MESH_NONFINITE_CUSTOM", k, data)
      | CustomInt {components, data} =>
          if components < 1 then
            MeshError.fail (MeshError.InvalidAttribute, "MESH_CUSTOM_COMPONENTS",
              scope ^ " custom attribute '" ^ k ^ "' has components < 1")
          else if Vector.length data mod components <> 0
                  orelse Vector.length data div components <> count then
            MeshError.fail (MeshError.InvalidAttribute, "MESH_CUSTOM_LENGTH",
              scope ^ " custom attribute '" ^ k ^ "' length mismatch")
          else ()) attrs

  fun validateRaw (raw : raw_mesh) : unit =
    let
      val posLen = RealVector.length (#positions raw)
      val idxLen = Vector.length (#indices raw)
    in
      if posLen mod 3 <> 0 then
        MeshError.fail (MeshError.InvalidAttribute, "MESH_POS_LEN",
          "positions length " ^ Int.toString posLen ^ " is not a multiple of 3")
      else if idxLen mod 3 <> 0 then
        MeshError.fail (MeshError.InvalidAttribute, "MESH_IDX_LEN",
          "indices length " ^ Int.toString idxLen ^ " is not a multiple of 3")
      else
        let
          val vCount = posLen div 3
          val tCount = idxLen div 3
          val () = checkFiniteRealVec ("MESH_NONFINITE_POS", "positions", #positions raw)
          val () =
            let
              val idxs = #indices raw
              fun loop i =
                if i >= idxLen then ()
                else
                  let val vi = Vector.sub (idxs, i)
                  in
                    if vi < 0 orelse vi >= vCount then
                      MeshError.fail (MeshError.InvalidIndex, "MESH_INDEX_OOB",
                        "triangle index " ^ Int.toString vi ^ " at slot " ^ Int.toString i
                        ^ " out of bounds [0, " ^ Int.toString vCount ^ ")")
                    else loop (i + 1)
                  end
            in
              loop 0
            end
          val () = checkRealOpt ("normals", 3 * vCount, #normals raw)
          val () = checkRealOpt ("tangents", 4 * vCount, #tangents raw)
          val () = checkRealOpt ("texcoords0", 2 * vCount, #texcoords0 raw)
          val () = checkRealOpt ("texcoords1", 2 * vCount, #texcoords1 raw)
          val () = checkRealOpt ("colors", 4 * vCount, #colors raw)
          val () = checkRealOpt ("weights", 4 * vCount, #weights raw)
          val () =
            case #joints raw of
              NONE => ()
            | SOME js =>
                if Vector.length js <> 4 * vCount then
                  MeshError.fail (MeshError.InvalidAttribute, "MESH_JOINTS_LEN",
                    "joints length does not match 4 * vertexCount")
                else
                  let
                    val n = Vector.length js
                    fun loop i =
                      if i >= n then ()
                      else if Vector.sub (js, i) < 0 then
                        MeshError.fail (MeshError.InvalidIndex, "MESH_JOINT_NEG",
                          "negative joint index at slot " ^ Int.toString i)
                      else loop (i + 1)
                  in
                    loop 0
                  end
          val () =
            case #materialIds raw of
              NONE => ()
            | SOME mids =>
                if Vector.length mids <> tCount then
                  MeshError.fail (MeshError.InvalidAttribute, "MESH_MATIDS_LEN",
                    "materialIds length does not match triangleCount")
                else ()
          val () =
            Vector.app (fn mt =>
              (checkRealOpt ("morph positionDeltas", 3 * vCount, SOME (#positionDeltas mt));
               checkRealOpt ("morph normalDeltas", 3 * vCount, #normalDeltas mt);
               checkRealOpt ("morph tangentDeltas", 3 * vCount, #tangentDeltas mt)))
              (#morphTargets raw)
          val () = checkCustomAttrs ("vertex", vCount, #customVertexAttrs raw)
          val () = checkCustomAttrs ("face", tCount, #customFaceAttrs raw)
        in
          ()
        end
    end

  fun fromRaw raw = (validateRaw raw; raw)

  fun toRaw (m : t) : raw_mesh = m

  fun fromPointsAndTriangles {positions = pts, triangles = tris} =
    let
      val vCount = Vector.length pts
      val tCount = Vector.length tris
      val posArr = RealArray.array (3 * vCount, 0.0)
      val idxArr = Array.array (3 * tCount, 0)
      fun fillV i =
        if i >= vCount then ()
        else
          let val {x, y, z} = Vector.sub (pts, i)
          in
            RealArray.update (posArr, 3 * i, x);
            RealArray.update (posArr, 3 * i + 1, y);
            RealArray.update (posArr, 3 * i + 2, z);
            fillV (i + 1)
          end
      fun fillT i =
        if i >= tCount then ()
        else
          let val (a, b, c) = Vector.sub (tris, i)
          in
            Array.update (idxArr, 3 * i, a);
            Array.update (idxArr, 3 * i + 1, b);
            Array.update (idxArr, 3 * i + 2, c);
            fillT (i + 1)
          end
      val () = (fillV 0; fillT 0)
    in
      fromRaw {
        name = NONE,
        positions = RealArray.vector posArr,
        indices = Array.vector idxArr,
        normals = NONE,
        tangents = NONE,
        texcoords0 = NONE,
        texcoords1 = NONE,
        colors = NONE,
        joints = NONE,
        weights = NONE,
        materialIds = NONE,
        morphTargets = Vector.fromList [],
        customVertexAttrs = [],
        customFaceAttrs = []
      }
    end

  fun validate (m : t) : unit =
    let
      val () = validateRaw m
      val vCount = RealVector.length (#positions m) div 3
      val () =
        case #normals m of
          NONE => ()
        | SOME ns =>
            let
              fun loop i =
                if i >= vCount then ()
                else
                  let
                    val nx = RealVector.sub (ns, 3 * i)
                    val ny = RealVector.sub (ns, 3 * i + 1)
                    val nz = RealVector.sub (ns, 3 * i + 2)
                    val len = Math.sqrt (nx * nx + ny * ny + nz * nz)
                  in
                    if len <= 1.0e~12 orelse Real.abs (len - 1.0) <= 1.0e~2 then
                      loop (i + 1)
                    else
                      MeshError.fail (MeshError.InvalidAttribute, "MESH_NONUNIT_NORMAL",
                        "normal at vertex " ^ Int.toString i ^ " is not unit length")
                  end
            in
              loop 0
            end
      val () =
        case #weights m of
          NONE => ()
        | SOME ws =>
            let
              fun loop i =
                if i >= vCount then ()
                else
                  let
                    val w0 = RealVector.sub (ws, 4 * i)
                    val w1 = RealVector.sub (ws, 4 * i + 1)
                    val w2 = RealVector.sub (ws, 4 * i + 2)
                    val w3 = RealVector.sub (ws, 4 * i + 3)
                  in
                    if w0 < ~1.0e~6 orelse w1 < ~1.0e~6 orelse w2 < ~1.0e~6 orelse w3 < ~1.0e~6 then
                      MeshError.fail (MeshError.InvalidAttribute, "MESH_NEG_WEIGHT",
                        "negative skinning weight at vertex " ^ Int.toString i)
                    else loop (i + 1)
                  end
            in
              loop 0
            end
    in
      ()
    end

  (* ---- Builder ---- *)

  fun newBuilder () : builder = {
    positions = DynArray.new (64, 0.0),
    indices = DynArray.new (64, 0),
    normals = ref NONE,
    texcoords0 = ref NONE,
    colors = ref NONE,
    materialIds = ref NONE,
    vertCount = ref 0,
    triCount = ref 0
  }

  fun padChannel (chRef : real DynArray.t option ref, stride : int, prevVerts : int, defVals : real list) =
    case !chRef of
      SOME arr => arr
    | NONE =>
        let
          val arr = DynArray.new (Int.max (64, (prevVerts + 1) * stride), 0.0)
          fun fill 0 = ()
            | fill k = (List.app (fn v => DynArray.push (arr, v)) defVals; fill (k - 1))
        in
          fill prevVerts;
          chRef := SOME arr;
          arr
        end

  fun addVertex (b : builder, p : Geom3d.point3) : int =
    let
      val idx = !(#vertCount b)
    in
      DynArray.push (#positions b, #x p);
      DynArray.push (#positions b, #y p);
      DynArray.push (#positions b, #z p);
      (case !(#normals b) of
         NONE => ()
       | SOME arr => (DynArray.push (arr, 0.0); DynArray.push (arr, 0.0); DynArray.push (arr, 0.0)));
      (case !(#texcoords0 b) of
         NONE => ()
       | SOME arr => (DynArray.push (arr, 0.0); DynArray.push (arr, 0.0)));
      (case !(#colors b) of
         NONE => ()
       | SOME arr => (DynArray.push (arr, 1.0); DynArray.push (arr, 1.0); DynArray.push (arr, 1.0); DynArray.push (arr, 1.0)));
      #vertCount b := idx + 1;
      idx
    end

  fun addVertexFull (b : builder) {pos : Geom3d.point3, normal, uv0, color} : int =
    let
      val idx = !(#vertCount b)
    in
      DynArray.push (#positions b, #x pos);
      DynArray.push (#positions b, #y pos);
      DynArray.push (#positions b, #z pos);
      (case normal of
         SOME (n : Geom3d.vec3) =>
           let val arr = padChannel (#normals b, 3, idx, [0.0, 0.0, 0.0])
           in DynArray.push (arr, #dx n); DynArray.push (arr, #dy n); DynArray.push (arr, #dz n) end
       | NONE =>
           (case !(#normals b) of
              NONE => ()
            | SOME arr => (DynArray.push (arr, 0.0); DynArray.push (arr, 0.0); DynArray.push (arr, 0.0))));
      (case uv0 of
         SOME (uv : Geom2d.point) =>
           let val arr = padChannel (#texcoords0 b, 2, idx, [0.0, 0.0])
           in DynArray.push (arr, #x uv); DynArray.push (arr, #y uv) end
       | NONE =>
           (case !(#texcoords0 b) of
              NONE => ()
            | SOME arr => (DynArray.push (arr, 0.0); DynArray.push (arr, 0.0))));
      (case color of
         SOME (r, g, bl, a) =>
           let val arr = padChannel (#colors b, 4, idx, [1.0, 1.0, 1.0, 1.0])
           in DynArray.push (arr, r); DynArray.push (arr, g); DynArray.push (arr, bl); DynArray.push (arr, a) end
       | NONE =>
           (case !(#colors b) of
              NONE => ()
            | SOME arr => (DynArray.push (arr, 1.0); DynArray.push (arr, 1.0); DynArray.push (arr, 1.0); DynArray.push (arr, 1.0))));
      #vertCount b := idx + 1;
      idx
    end

  fun addTriangle (b : builder, i0 : int, i1 : int, i2 : int) : unit =
    let
      val t = !(#triCount b)
    in
      DynArray.push (#indices b, i0);
      DynArray.push (#indices b, i1);
      DynArray.push (#indices b, i2);
      (case !(#materialIds b) of
         NONE => ()
       | SOME arr => DynArray.push (arr, 0));
      #triCount b := t + 1
    end

  fun addTriangleMat (b : builder, i0 : int, i1 : int, i2 : int, matId : int) : unit =
    let
      val t = !(#triCount b)
      val arr =
        case !(#materialIds b) of
          SOME a => a
        | NONE =>
            let
              val a = DynArray.new (Int.max (64, t + 1), 0)
              fun fill 0 = () | fill k = (DynArray.push (a, 0); fill (k - 1))
            in
              fill t;
              #materialIds b := SOME a;
              a
            end
    in
      DynArray.push (#indices b, i0);
      DynArray.push (#indices b, i1);
      DynArray.push (#indices b, i2);
      DynArray.push (arr, matId);
      #triCount b := t + 1
    end

  fun dynToRealVec (d : real DynArray.t) : RealVector.vector =
    RealVector.tabulate (DynArray.length d, fn i => DynArray.sub (d, i))

  fun finishBuilder (nameOpt : string option) (b : builder) : t =
    fromRaw {
      name = nameOpt,
      positions = dynToRealVec (#positions b),
      indices = DynArray.toVector (#indices b),
      normals = Option.map dynToRealVec (!(#normals b)),
      tangents = NONE,
      texcoords0 = Option.map dynToRealVec (!(#texcoords0 b)),
      texcoords1 = NONE,
      colors = Option.map dynToRealVec (!(#colors b)),
      joints = NONE,
      weights = NONE,
      materialIds = Option.map DynArray.toVector (!(#materialIds b)),
      morphTargets = Vector.fromList [],
      customVertexAttrs = [],
      customFaceAttrs = []
    }

  (* ---- Basic queries and element access ---- *)

  fun name (m : t) = #name m

  fun withName (m : t, n) : t = {
    name = n,
    positions = #positions m,
    indices = #indices m,
    normals = #normals m,
    tangents = #tangents m,
    texcoords0 = #texcoords0 m,
    texcoords1 = #texcoords1 m,
    colors = #colors m,
    joints = #joints m,
    weights = #weights m,
    materialIds = #materialIds m,
    morphTargets = #morphTargets m,
    customVertexAttrs = #customVertexAttrs m,
    customFaceAttrs = #customFaceAttrs m
  }

  fun vertexCount (m : t) = RealVector.length (#positions m) div 3
  fun triangleCount (m : t) = Vector.length (#indices m) div 3
  fun isEmpty (m : t) = triangleCount m = 0
  fun positions (m : t) = #positions m
  fun indices (m : t) = #indices m

  fun vertexPos (m : t, v : int) : Geom3d.point3 =
    let
      val vCount = vertexCount m
    in
      if v < 0 orelse v >= vCount then
        MeshError.fail (MeshError.InvalidIndex, "MESH_VERT_OOB",
          "vertex index " ^ Int.toString v ^ " out of bounds")
      else
        let val p = #positions m
        in
          {x = RealVector.sub (p, 3 * v),
           y = RealVector.sub (p, 3 * v + 1),
           z = RealVector.sub (p, 3 * v + 2)}
        end
    end

  fun triangleIndices (m : t, f : int) : int * int * int =
    let
      val tCount = triangleCount m
    in
      if f < 0 orelse f >= tCount then
        MeshError.fail (MeshError.InvalidIndex, "MESH_TRI_OOB",
          "triangle index " ^ Int.toString f ^ " out of bounds")
      else
        let val idxs = #indices m
        in
          (Vector.sub (idxs, 3 * f),
           Vector.sub (idxs, 3 * f + 1),
           Vector.sub (idxs, 3 * f + 2))
        end
    end

  fun trianglePositions (m : t, f : int) =
    let
      val (i0, i1, i2) = triangleIndices (m, f)
    in
      (vertexPos (m, i0), vertexPos (m, i1), vertexPos (m, i2))
    end

  fun normals (m : t) = #normals m
  fun tangents (m : t) = #tangents m
  fun texcoords0 (m : t) = #texcoords0 m
  fun texcoords1 (m : t) = #texcoords1 m
  fun colors (m : t) = #colors m
  fun joints (m : t) = #joints m
  fun weights (m : t) = #weights m
  fun materialIds (m : t) = #materialIds m
  fun morphTargets (m : t) = #morphTargets m

  fun lookupAttr (_, []) = NONE
    | lookupAttr (key : string, (k, v) :: rest) =
        if k = key then SOME v else lookupAttr (key, rest)

  fun replaceAttr (key : string, attr, []) = [(key, attr)]
    | replaceAttr (key, attr, (k, v) :: rest) =
        if k = key then (key, attr) :: rest
        else (k, v) :: replaceAttr (key, attr, rest)

  fun customVertexAttr (m : t, key) = lookupAttr (key, #customVertexAttrs m)
  fun customFaceAttr (m : t, key) = lookupAttr (key, #customFaceAttrs m)

  fun bounds (m : t) : Geom3d.bbox3 =
    let
      val ps = #positions m
      val n = RealVector.length ps
    in
      if n = 0 then Geom3d.EmptyBox3
      else
        let
          fun loop (i, minX, minY, minZ, maxX, maxY, maxZ) =
            if i >= n then
              Geom3d.Box3 {
                minX = minX, minY = minY, minZ = minZ,
                maxX = maxX, maxY = maxY, maxZ = maxZ
              }
            else
              let
                val x = RealVector.sub (ps, i)
                val y = RealVector.sub (ps, i + 1)
                val z = RealVector.sub (ps, i + 2)
              in
                loop (i + 3,
                  Real.min (minX, x), Real.min (minY, y), Real.min (minZ, z),
                  Real.max (maxX, x), Real.max (maxY, y), Real.max (maxZ, z))
              end
          val x0 = RealVector.sub (ps, 0)
          val y0 = RealVector.sub (ps, 1)
          val z0 = RealVector.sub (ps, 2)
        in
          loop (3, x0, y0, z0, x0, y0, z0)
        end
    end

  (* ---- Attribute updates ---- *)

  fun withNormals (m : t, ns) =
    fromRaw {
      name = #name m, positions = #positions m, indices = #indices m,
      normals = ns, tangents = #tangents m, texcoords0 = #texcoords0 m,
      texcoords1 = #texcoords1 m, colors = #colors m, joints = #joints m,
      weights = #weights m, materialIds = #materialIds m,
      morphTargets = #morphTargets m, customVertexAttrs = #customVertexAttrs m,
      customFaceAttrs = #customFaceAttrs m
    }

  fun withTangents (m : t, ts) =
    fromRaw {
      name = #name m, positions = #positions m, indices = #indices m,
      normals = #normals m, tangents = ts, texcoords0 = #texcoords0 m,
      texcoords1 = #texcoords1 m, colors = #colors m, joints = #joints m,
      weights = #weights m, materialIds = #materialIds m,
      morphTargets = #morphTargets m, customVertexAttrs = #customVertexAttrs m,
      customFaceAttrs = #customFaceAttrs m
    }

  fun withTexcoords0 (m : t, uvs) =
    fromRaw {
      name = #name m, positions = #positions m, indices = #indices m,
      normals = #normals m, tangents = #tangents m, texcoords0 = uvs,
      texcoords1 = #texcoords1 m, colors = #colors m, joints = #joints m,
      weights = #weights m, materialIds = #materialIds m,
      morphTargets = #morphTargets m, customVertexAttrs = #customVertexAttrs m,
      customFaceAttrs = #customFaceAttrs m
    }

  fun withTexcoords1 (m : t, uvs) =
    fromRaw {
      name = #name m, positions = #positions m, indices = #indices m,
      normals = #normals m, tangents = #tangents m, texcoords0 = #texcoords0 m,
      texcoords1 = uvs, colors = #colors m, joints = #joints m,
      weights = #weights m, materialIds = #materialIds m,
      morphTargets = #morphTargets m, customVertexAttrs = #customVertexAttrs m,
      customFaceAttrs = #customFaceAttrs m
    }

  fun withColors (m : t, cols) =
    fromRaw {
      name = #name m, positions = #positions m, indices = #indices m,
      normals = #normals m, tangents = #tangents m, texcoords0 = #texcoords0 m,
      texcoords1 = #texcoords1 m, colors = cols, joints = #joints m,
      weights = #weights m, materialIds = #materialIds m,
      morphTargets = #morphTargets m, customVertexAttrs = #customVertexAttrs m,
      customFaceAttrs = #customFaceAttrs m
    }

  fun withMaterialIds (m : t, ids) =
    fromRaw {
      name = #name m, positions = #positions m, indices = #indices m,
      normals = #normals m, tangents = #tangents m, texcoords0 = #texcoords0 m,
      texcoords1 = #texcoords1 m, colors = #colors m, joints = #joints m,
      weights = #weights m, materialIds = ids,
      morphTargets = #morphTargets m, customVertexAttrs = #customVertexAttrs m,
      customFaceAttrs = #customFaceAttrs m
    }

  fun withCustomVertexAttr (m : t, key, attr) =
    fromRaw {
      name = #name m, positions = #positions m, indices = #indices m,
      normals = #normals m, tangents = #tangents m, texcoords0 = #texcoords0 m,
      texcoords1 = #texcoords1 m, colors = #colors m, joints = #joints m,
      weights = #weights m, materialIds = #materialIds m,
      morphTargets = #morphTargets m,
      customVertexAttrs = replaceAttr (key, attr, #customVertexAttrs m),
      customFaceAttrs = #customFaceAttrs m
    }

  fun withCustomFaceAttr (m : t, key, attr) =
    fromRaw {
      name = #name m, positions = #positions m, indices = #indices m,
      normals = #normals m, tangents = #tangents m, texcoords0 = #texcoords0 m,
      texcoords1 = #texcoords1 m, colors = #colors m, joints = #joints m,
      weights = #weights m, materialIds = #materialIds m,
      morphTargets = #morphTargets m,
      customVertexAttrs = #customVertexAttrs m,
      customFaceAttrs = replaceAttr (key, attr, #customFaceAttrs m)
    }

  (* ---- Transforms and coordinate conversions ---- *)

  fun mapVec3RealVec (f : Geom3d.vec3 -> Geom3d.vec3, rv : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length rv div 3
      val arr = RealArray.array (3 * n, 0.0)
      fun loop i =
        if i >= n then ()
        else
          let
            val v = {dx = RealVector.sub (rv, 3 * i),
                     dy = RealVector.sub (rv, 3 * i + 1),
                     dz = RealVector.sub (rv, 3 * i + 2)}
            val v' = f v
          in
            RealArray.update (arr, 3 * i, #dx v');
            RealArray.update (arr, 3 * i + 1, #dy v');
            RealArray.update (arr, 3 * i + 2, #dz v');
            loop (i + 1)
          end
      val () = loop 0
    in
      RealArray.vector arr
    end

  fun transform (xform : Geom3d.mat4, m : t) : t =
    let
      val vCount = vertexCount m
      val tCount = triangleCount m
      val pos = #positions m
      val posArr = RealArray.array (3 * vCount, 0.0)
      fun fillPos i =
        if i >= vCount then ()
        else
          let
            val p = {x = RealVector.sub (pos, 3 * i),
                     y = RealVector.sub (pos, 3 * i + 1),
                     z = RealVector.sub (pos, 3 * i + 2)}
            val p' = Geom3d.transformPoint4 (xform, p)
          in
            RealArray.update (posArr, 3 * i, #x p');
            RealArray.update (posArr, 3 * i + 1, #y p');
            RealArray.update (posArr, 3 * i + 2, #z p');
            fillPos (i + 1)
          end
      val () = fillPos 0
      val det = Geom3d.det4 xform
      val flip = det < 0.0
      val indices' =
        if not flip then #indices m
        else
          let
            val idxs = #indices m
            val arr = Array.array (3 * tCount, 0)
            fun loop f =
              if f >= tCount then ()
              else
                (Array.update (arr, 3 * f, Vector.sub (idxs, 3 * f));
                 Array.update (arr, 3 * f + 1, Vector.sub (idxs, 3 * f + 2));
                 Array.update (arr, 3 * f + 2, Vector.sub (idxs, 3 * f + 1));
                 loop (f + 1))
            val () = loop 0
          in
            Array.vector arr
          end
      val nmOpt = Geom3d.normalMatrix4 xform
      val nmDeltaMatOpt =
        case nmOpt of
          NONE => NONE
        | SOME nm =>
            let
              val c = Geom3d.toCols4 nm
              val m00 = Vector.sub (c, 0) val m10 = Vector.sub (c, 1) val m20 = Vector.sub (c, 2)
              val m01 = Vector.sub (c, 4) val m11 = Vector.sub (c, 5) val m21 = Vector.sub (c, 6)
              val m02 = Vector.sub (c, 8) val m12 = Vector.sub (c, 9) val m22 = Vector.sub (c, 10)
              val maxNm =
                Real.max (Real.max (Real.abs m00, Real.max (Real.abs m01, Real.abs m02)),
                  Real.max (Real.max (Real.abs m10, Real.max (Real.abs m11, Real.abs m12)),
                    Real.max (Real.abs m20, Real.max (Real.abs m21, Real.abs m22))))
            in
              if maxNm <= 0.0 orelse not (Real.isFinite maxNm) then NONE
              else
                let
                  val s00 = m00 / maxNm val s10 = m10 / maxNm val s20 = m20 / maxNm
                  val s01 = m01 / maxNm val s11 = m11 / maxNm val s21 = m21 / maxNm
                  val s02 = m02 / maxNm val s12 = m12 / maxNm val s22 = m22 / maxNm
                  val detS = Geom3d.det3x3 ((s00, s01, s02), (s10, s11, s12), (s20, s21, s22))
                  val k =
                    if Real.isFinite detS andalso Real.abs detS > 0.0 then
                      let val r = Math.pow (Real.abs detS, ~1.0 / 3.0)
                      in if Real.isFinite r then r else 1.0 end
                    else 1.0
                in
                  SOME (s00 * k, s01 * k, s02 * k,
                        s10 * k, s11 * k, s12 * k,
                        s20 * k, s21 * k, s22 * k)
                end
            end
      fun xformNormal v =
        case nmOpt of
          NONE => Geom3d.zeroVec3
        | SOME nm =>
            if Real.== (#dx v, 0.0) andalso Real.== (#dy v, 0.0) andalso Real.== (#dz v, 0.0) then
              Geom3d.zeroVec3
            else Geom3d.normalize3 (Geom3d.transformVec4 (nm, v))
      fun xformNormalDelta v =
        case nmDeltaMatOpt of
          NONE => Geom3d.zeroVec3
        | SOME (a00, a01, a02, a10, a11, a12, a20, a21, a22) =>
            {dx = a00 * #dx v + a01 * #dy v + a02 * #dz v,
             dy = a10 * #dx v + a11 * #dy v + a12 * #dz v,
             dz = a20 * #dx v + a21 * #dy v + a22 * #dz v}
      val normals' = Option.map (fn ns => mapVec3RealVec (xformNormal, ns)) (#normals m)
      val tangents' =
        case #tangents m of
          NONE => NONE
        | SOME ts =>
            let
              val arr = RealArray.array (4 * vCount, 0.0)
              fun loop i =
                if i >= vCount then ()
                else
                  let
                    val tv = {dx = RealVector.sub (ts, 4 * i),
                              dy = RealVector.sub (ts, 4 * i + 1),
                              dz = RealVector.sub (ts, 4 * i + 2)}
                    val w = RealVector.sub (ts, 4 * i + 3)
                    val tv1 = Geom3d.transformVec4 (xform, tv)
                    val tv2 =
                      case normals' of
                        NONE => Geom3d.normalize3 tv1
                      | SOME ns =>
                          let
                            val nv = {dx = RealVector.sub (ns, 3 * i),
                                      dy = RealVector.sub (ns, 3 * i + 1),
                                      dz = RealVector.sub (ns, 3 * i + 2)}
                            val ortho = Geom3d.subVec3 (tv1, Geom3d.scale3 (Geom3d.dot3 (nv, tv1), nv))
                          in
                            if Real.== (Geom3d.normSq3 ortho, 0.0) then Geom3d.normalize3 tv1
                            else Geom3d.normalize3 ortho
                          end
                    val w' = if flip then ~w else w
                  in
                    RealArray.update (arr, 4 * i, #dx tv2);
                    RealArray.update (arr, 4 * i + 1, #dy tv2);
                    RealArray.update (arr, 4 * i + 2, #dz tv2);
                    RealArray.update (arr, 4 * i + 3, w');
                    loop (i + 1)
                  end
              val () = loop 0
            in
              SOME (RealArray.vector arr)
            end
      val morphs' =
        Vector.map (fn mt => {
          name = #name mt,
          positionDeltas = mapVec3RealVec (fn v => Geom3d.transformVec4 (xform, v), #positionDeltas mt),
          normalDeltas = Option.map (fn ns => mapVec3RealVec (xformNormalDelta, ns)) (#normalDeltas mt),
          tangentDeltas = Option.map (fn ts => mapVec3RealVec (fn v => Geom3d.transformVec4 (xform, v), ts)) (#tangentDeltas mt)
        }) (#morphTargets m)
    in
      fromRaw {
        name = #name m,
        positions = RealArray.vector posArr,
        indices = indices',
        normals = normals',
        tangents = tangents',
        texcoords0 = #texcoords0 m,
        texcoords1 = #texcoords1 m,
        colors = #colors m,
        joints = #joints m,
        weights = #weights m,
        materialIds = #materialIds m,
        morphTargets = morphs',
        customVertexAttrs = #customVertexAttrs m,
        customFaceAttrs = #customFaceAttrs m
      }
    end

  fun toYUpMatrix ZUpRightHanded =
        (* (x, y, z)_ZUp -> (x, z, -y)_YUp *)
        Geom3d.fromCols4 (Vector.fromList [
          1.0, 0.0, 0.0, 0.0,
          0.0, 0.0, ~1.0, 0.0,
          0.0, 1.0, 0.0, 0.0,
          0.0, 0.0, 0.0, 1.0
        ])
    | toYUpMatrix YUpLeftHanded =
        Geom3d.scale4 (1.0, 1.0, ~1.0)
    | toYUpMatrix ZUpLeftHanded =
        (* (x, y, z)_ZUpLH -> (y, z, -x)_YUp *)
        Geom3d.fromCols4 (Vector.fromList [
          0.0, 0.0, ~1.0, 0.0,
          1.0, 0.0, 0.0, 0.0,
          0.0, 1.0, 0.0, 0.0,
          0.0, 0.0, 0.0, 1.0
        ])
    | toYUpMatrix YUpRightHanded = Geom3d.identity4

  fun fromYUpMatrix YUpRightHanded = Geom3d.identity4
    | fromYUpMatrix ZUpRightHanded = Geom3d.transpose4 (toYUpMatrix ZUpRightHanded)
    | fromYUpMatrix YUpLeftHanded = toYUpMatrix YUpLeftHanded
    | fromYUpMatrix ZUpLeftHanded = Geom3d.transpose4 (toYUpMatrix ZUpLeftHanded)

  fun convertCoordinateSystem {from, to} (m : t) : t =
    if from = to then m
    else transform (Geom3d.mul4 (fromYUpMatrix to, toYUpMatrix from), m)

  fun flipWinding (m : t) : t =
    let
      val tCount = triangleCount m
      val idxs = #indices m
      val arr = Array.array (3 * tCount, 0)
      fun loop f =
        if f >= tCount then ()
        else
          (Array.update (arr, 3 * f, Vector.sub (idxs, 3 * f));
           Array.update (arr, 3 * f + 1, Vector.sub (idxs, 3 * f + 2));
           Array.update (arr, 3 * f + 2, Vector.sub (idxs, 3 * f + 1));
           loop (f + 1))
      val () = loop 0
      val normals' =
        Option.map (fn ns => RealVector.map Real.~ ns) (#normals m)
      val tangents' =
        Option.map (fn ts =>
          RealVector.tabulate (RealVector.length ts, fn i =>
            if i mod 4 = 3 then ~(RealVector.sub (ts, i))
            else RealVector.sub (ts, i))) (#tangents m)
    in
      fromRaw {
        name = #name m, positions = #positions m, indices = Array.vector arr,
        normals = normals', tangents = tangents', texcoords0 = #texcoords0 m,
        texcoords1 = #texcoords1 m, colors = #colors m, joints = #joints m,
        weights = #weights m, materialIds = #materialIds m,
        morphTargets = #morphTargets m, customVertexAttrs = #customVertexAttrs m,
        customFaceAttrs = #customFaceAttrs m
      }
    end

  fun flipV (m : t) : t =
    let
      fun flipUv rv =
        RealVector.tabulate (RealVector.length rv, fn i =>
          if i mod 2 = 1 then 1.0 - RealVector.sub (rv, i)
          else RealVector.sub (rv, i))
    in
      fromRaw {
        name = #name m, positions = #positions m, indices = #indices m,
        normals = #normals m, tangents = #tangents m,
        texcoords0 = Option.map flipUv (#texcoords0 m),
        texcoords1 = Option.map flipUv (#texcoords1 m),
        colors = #colors m, joints = #joints m,
        weights = #weights m, materialIds = #materialIds m,
        morphTargets = #morphTargets m, customVertexAttrs = #customVertexAttrs m,
        customFaceAttrs = #customFaceAttrs m
      }
    end

  (* ---- Face/vertex normals and MikkTSpace tangents ---- *)

  fun maxAbsVec3 ({dx, dy, dz} : Geom3d.vec3) : real =
    Real.max (Real.abs dx, Real.max (Real.abs dy, Real.abs dz))

  fun safeUnitTriNormal (p0 : Geom3d.point3, p1 : Geom3d.point3, p2 : Geom3d.point3) : Geom3d.vec3 =
    let
      val e1 = Geom3d.diff3 (p1, p0)
      val e2 = Geom3d.diff3 (p2, p0)
      val m1 = maxAbsVec3 e1
      val m2 = maxAbsVec3 e2
    in
      if m1 <= 0.0 orelse m2 <= 0.0 orelse not (Real.isFinite m1) orelse not (Real.isFinite m2) then
        Geom3d.zeroVec3
      else
        Geom3d.normalize3 (Geom3d.cross3 (
          Geom3d.scale3 (1.0 / m1, e1),
          Geom3d.scale3 (1.0 / m2, e2)))
    end

  fun computeFaceNormals (m : t) : Geom3d.vec3 vector =
    let
      val tCount = triangleCount m
    in
      Vector.tabulate (tCount, fn f =>
        safeUnitTriNormal (trianglePositions (m, f)))
    end

  fun computeNormalsNoSplit (mode : normal_mode, m : t) : RealVector.vector =
    let
      val vCount = vertexCount m
      val tCount = triangleCount m
      val acc = RealArray.array (3 * vCount, 0.0)
      val areaScaleInv =
        case bounds m of
          Geom3d.EmptyBox3 => 1.0
        | Geom3d.Box3 b =>
            let
              val s = Real.max (#maxX b - #minX b,
                        Real.max (#maxY b - #minY b, #maxZ b - #minZ b))
            in
              if s > 0.0 andalso Real.isFinite s then 1.0 / s else 1.0
            end
      fun addTo (vi, w, n : Geom3d.vec3) =
        (RealArray.update (acc, 3 * vi, RealArray.sub (acc, 3 * vi) + w * #dx n);
         RealArray.update (acc, 3 * vi + 1, RealArray.sub (acc, 3 * vi + 1) + w * #dy n);
         RealArray.update (acc, 3 * vi + 2, RealArray.sub (acc, 3 * vi + 2) + w * #dz n))
      fun loopTri f =
        if f >= tCount then ()
        else
          let
            val (i0, i1, i2) = triangleIndices (m, f)
            val p0 = vertexPos (m, i0)
            val p1 = vertexPos (m, i1)
            val p2 = vertexPos (m, i2)
          in
            case mode of
              AreaWeighted =>
                let
                  val e01 = Geom3d.scale3 (areaScaleInv, Geom3d.diff3 (p1, p0))
                  val e02 = Geom3d.scale3 (areaScaleInv, Geom3d.diff3 (p2, p0))
                  val rawN = Geom3d.cross3 (e01, e02)
                in
                  addTo (i0, 1.0, rawN);
                  addTo (i1, 1.0, rawN);
                  addTo (i2, 1.0, rawN)
                end
            | UniformWeighted =>
                let val n = safeUnitTriNormal (p0, p1, p2)
                in
                  addTo (i0, 1.0, n);
                  addTo (i1, 1.0, n);
                  addTo (i2, 1.0, n)
                end
            | _ =>
                let
                  val n = safeUnitTriNormal (p0, p1, p2)
                  val e01 = Geom3d.diff3 (p1, p0)
                  val e02 = Geom3d.diff3 (p2, p0)
                  val e12 = Geom3d.diff3 (p2, p1)
                  val a0 = Geom3d.angle3 (e01, e02)
                  val a1 = Geom3d.angle3 (Geom3d.negVec3 e01, e12)
                  val a2 = Geom3d.angle3 (Geom3d.negVec3 e02, Geom3d.negVec3 e12)
                in
                  addTo (i0, a0, n);
                  addTo (i1, a1, n);
                  addTo (i2, a2, n)
                end;
            loopTri (f + 1)
          end
      val () = loopTri 0
      fun normLoop i =
        if i >= vCount then ()
        else
          let
            val n = Geom3d.normalize3 {
              dx = RealArray.sub (acc, 3 * i),
              dy = RealArray.sub (acc, 3 * i + 1),
              dz = RealArray.sub (acc, 3 * i + 2)
            }
          in
            RealArray.update (acc, 3 * i, #dx n);
            RealArray.update (acc, 3 * i + 1, #dy n);
            RealArray.update (acc, 3 * i + 2, #dz n);
            normLoop (i + 1)
          end
      val () = normLoop 0
    in
      RealArray.vector acc
    end

  fun computeCreaseNormals (maxAngle : real, m : t) : t =
    let
      val () =
        if not (Real.isFinite maxAngle) orelse maxAngle < 0.0 then
          MeshError.fail (MeshError.Degenerate, "MESH_BAD_CREASE_ANGLE",
            "CreaseAngle threshold must be finite and non-negative")
        else ()
      val vCount = vertexCount m
      val tCount = triangleCount m
      val faceNormals = computeFaceNormals m
      val idxs = #indices m
      (* Build list of incident (tri, slotInTri, otherV1, otherV2) per vertex. *)
      val adj = Array.array (vCount, [] : (int * int * int * int) list)
      fun addInc (v, entry) = Array.update (adj, v, entry :: Array.sub (adj, v))
      fun gatherTris f =
        if f >= tCount then ()
        else
          let
            val i0 = Vector.sub (idxs, 3 * f)
            val i1 = Vector.sub (idxs, 3 * f + 1)
            val i2 = Vector.sub (idxs, 3 * f + 2)
          in
            addInc (i0, (f, 0, i1, i2));
            addInc (i1, (f, 1, i2, i0));
            addInc (i2, (f, 2, i0, i1));
            gatherTris (f + 1)
          end
      val () = gatherTris 0
      val newIdxArr = Array.tabulate (3 * tCount, fn i => Vector.sub (idxs, i))
      val vertOrigin = DynArray.new (Int.max (16, vCount), 0)
      val () =
        let
          fun initOrig i = if i >= vCount then () else (DynArray.push (vertOrigin, i); initOrig (i + 1))
        in
          initOrig 0
        end
      fun smoothFaces (f1, f2) =
        let
          val n1 = Vector.sub (faceNormals, f1)
          val n2 = Vector.sub (faceNormals, f2)
        in
          Geom3d.normSq3 n1 > 0.0
          andalso Geom3d.normSq3 n2 > 0.0
          andalso Geom3d.angle3 (n1, n2) <= maxAngle
        end
      fun smoothNeighbors ((f1, _, a1, b1), (f2, _, a2, b2)) =
        (a1 = a2 orelse a1 = b2 orelse b1 = a2 orelse b1 = b2)
        andalso smoothFaces (f1, f2)
      fun processVert v =
        if v >= vCount then ()
        else
          let
            val inc = Vector.fromList (Array.sub (adj, v))
            val k = Vector.length inc
          in
            if k <= 1 then processVert (v + 1)
            else
              let
                val visited = Array.array (k, false)
                val spokeMap =
                  if k <= 16 then IntMap.empty
                  else
                    let
                      fun addSpoke (mp, w, j) =
                        let val cur = case IntMap.find (mp, w) of SOME xs => xs | NONE => []
                        in IntMap.insert (mp, w, j :: cur) end
                      fun build (j, mp) =
                        if j >= k then mp
                        else
                          let val (_, _, a, b) = Vector.sub (inc, j)
                          in build (j + 1, addSpoke (addSpoke (mp, a, j), b, j)) end
                    in
                      build (0, IntMap.empty)
                    end
                fun bfs (queue, comp) =
                  case queue of
                    [] => comp
                  | q :: qs =>
                      let
                        val eQ as (fQ, _, aQ, bQ) = Vector.sub (inc, q)
                        val (qs', comp') =
                          if k <= 16 then
                            let
                              fun scan (j, qAcc, cAcc) =
                                if j >= k then (qAcc, cAcc)
                                else if Array.sub (visited, j) then scan (j + 1, qAcc, cAcc)
                                else if smoothNeighbors (eQ, Vector.sub (inc, j)) then
                                  (Array.update (visited, j, true);
                                   scan (j + 1, j :: qAcc, Vector.sub (inc, j) :: cAcc))
                                else scan (j + 1, qAcc, cAcc)
                            in
                              scan (0, qs, comp)
                            end
                          else
                            let
                              fun visitSpoke (w, qAcc, cAcc) =
                                case IntMap.find (spokeMap, w) of
                                  NONE => (qAcc, cAcc)
                                | SOME js =>
                                    List.foldl (fn (j, (qa, ca)) =>
                                      if Array.sub (visited, j) then (qa, ca)
                                      else
                                        let val eJ as (fJ, _, _, _) = Vector.sub (inc, j)
                                        in
                                          if smoothFaces (fQ, fJ) then
                                            (Array.update (visited, j, true); (j :: qa, eJ :: ca))
                                          else (qa, ca)
                                        end) (qAcc, cAcc) js
                              val (q1, c1) = visitSpoke (aQ, qs, comp)
                            in
                              visitSpoke (bQ, q1, c1)
                            end
                      in
                        bfs (qs', comp')
                      end
                fun gatherComps (i, acc) =
                  if i >= k then List.rev acc
                  else if Array.sub (visited, i) then gatherComps (i + 1, acc)
                  else
                    (Array.update (visited, i, true);
                     gatherComps (i + 1, bfs ([i], [Vector.sub (inc, i)]) :: acc))
                val comps = gatherComps (0, [])
              in
                (case comps of
                   [] => ()
                 | _ :: rest =>
                     List.app (fn comp =>
                       let
                         val newV = DynArray.length vertOrigin
                       in
                         DynArray.push (vertOrigin, v);
                         List.app (fn (f, slot, _, _) =>
                           Array.update (newIdxArr, 3 * f + slot, newV)) comp
                       end) rest);
                processVert (v + 1)
              end
          end
      val () = processVert 0
      val newV = DynArray.length vertOrigin
      val mapArr = Array.tabulate (newV, fn i => DynArray.sub (vertOrigin, i))
      fun remapReal (stride, rv) =
        RealVector.tabulate (newV * stride, fn i =>
          let
            val v = i div stride
            val c = i mod stride
            val ov = Array.sub (mapArr, v)
          in
            RealVector.sub (rv, ov * stride + c)
          end)
      fun remapInt (stride, iv) =
        Vector.tabulate (newV * stride, fn i =>
          let
            val v = i div stride
            val c = i mod stride
            val ov = Array.sub (mapArr, v)
          in
            Vector.sub (iv, ov * stride + c)
          end)
      val mSplit =
        if newV = vCount then m
        else
          fromRaw {
            name = #name m,
            positions = remapReal (3, #positions m),
            indices = Array.vector newIdxArr,
            normals = NONE,
            tangents = Option.map (fn ts => remapReal (4, ts)) (#tangents m),
            texcoords0 = Option.map (fn uvs => remapReal (2, uvs)) (#texcoords0 m),
            texcoords1 = Option.map (fn uvs => remapReal (2, uvs)) (#texcoords1 m),
            colors = Option.map (fn cs => remapReal (4, cs)) (#colors m),
            joints = Option.map (fn js => remapInt (4, js)) (#joints m),
            weights = Option.map (fn ws => remapReal (4, ws)) (#weights m),
            materialIds = #materialIds m,
            morphTargets = Vector.map (fn mt => {
              name = #name mt,
              positionDeltas = remapReal (3, #positionDeltas mt),
              normalDeltas = Option.map (fn ns => remapReal (3, ns)) (#normalDeltas mt),
              tangentDeltas = Option.map (fn ts => remapReal (3, ts)) (#tangentDeltas mt)
            }) (#morphTargets m),
            customVertexAttrs = List.map (fn (k, attr) =>
              case attr of
                CustomReal {components, data} =>
                  (k, CustomReal {components = components, data = remapReal (components, data)})
              | CustomInt {components, data} =>
                  (k, CustomInt {components = components, data = remapInt (components, data)}))
              (#customVertexAttrs m),
            customFaceAttrs = #customFaceAttrs m
          }
    in
      withNormals (mSplit, SOME (computeNormalsNoSplit (AngleWeighted, mSplit)))
    end

  fun computeVertexNormals mode m =
    case mode of
      CreaseAngle maxAngle => computeCreaseNormals (maxAngle, m)
    | _ => withNormals (m, SOME (computeNormalsNoSplit (mode, m)))

  fun computeTangents (m : t) : t =
    case #texcoords0 m of
      NONE =>
        MeshError.fail (MeshError.InvalidAttribute, "MESH_NO_TEXCOORDS0",
          "computeTangents requires texcoords0")
    | SOME uvs =>
        let
          val mWithNorms =
            case #normals m of
              SOME _ => m
            | NONE => computeVertexNormals AngleWeighted m
          val ns = valOf (#normals mWithNorms)
          val vCount = vertexCount mWithNorms
          val tCount = triangleCount mWithNorms
          val tan1 = RealArray.array (3 * vCount, 0.0)
          val tan2 = RealArray.array (3 * vCount, 0.0)
          fun accum (arr, vi, w, v : Geom3d.vec3) =
            (RealArray.update (arr, 3 * vi, RealArray.sub (arr, 3 * vi) + w * #dx v);
             RealArray.update (arr, 3 * vi + 1, RealArray.sub (arr, 3 * vi + 1) + w * #dy v);
             RealArray.update (arr, 3 * vi + 2, RealArray.sub (arr, 3 * vi + 2) + w * #dz v))
          fun loopTri f =
            if f >= tCount then ()
            else
              let
                val (i0, i1, i2) = triangleIndices (mWithNorms, f)
                val p0 = vertexPos (mWithNorms, i0)
                val p1 = vertexPos (mWithNorms, i1)
                val p2 = vertexPos (mWithNorms, i2)
                val u0 = RealVector.sub (uvs, 2 * i0)
                val v0 = RealVector.sub (uvs, 2 * i0 + 1)
                val u1 = RealVector.sub (uvs, 2 * i1)
                val v1 = RealVector.sub (uvs, 2 * i1 + 1)
                val u2 = RealVector.sub (uvs, 2 * i2)
                val v2 = RealVector.sub (uvs, 2 * i2 + 1)
                val e1 = Geom3d.diff3 (p1, p0)
                val e2 = Geom3d.diff3 (p2, p0)
                val e12 = Geom3d.diff3 (p2, p1)
                val du1Raw = u1 - u0
                val dv1Raw = v1 - v0
                val du2Raw = u2 - u0
                val dv2Raw = v2 - v0
                val uvScale = Real.max (Real.max (Real.abs du1Raw, Real.abs dv1Raw),
                                        Real.max (Real.abs du2Raw, Real.abs dv2Raw))
                val posScale = Real.max (maxAbsVec3 e1, maxAbsVec3 e2)
              in
                if uvScale > 0.0 andalso Real.isFinite uvScale
                   andalso posScale > 0.0 andalso Real.isFinite posScale then
                  let
                    val invUv = 1.0 / uvScale
                    val du1 = du1Raw * invUv
                    val dv1 = dv1Raw * invUv
                    val du2 = du2Raw * invUv
                    val dv2 = dv2Raw * invUv
                    val det = du1 * dv2 - du2 * dv1
                  in
                    if Real.abs det > 1.0e~20 andalso Real.isFinite det then
                      let
                        val invPos = 1.0 / posScale
                        val e1s = Geom3d.scale3 (invPos, e1)
                        val e2s = Geom3d.scale3 (invPos, e2)
                        val sgn = if det < 0.0 then ~1.0 else 1.0
                        val sRaw = {
                          dx = (dv2 * #dx e1s - dv1 * #dx e2s) * sgn,
                          dy = (dv2 * #dy e1s - dv1 * #dy e2s) * sgn,
                          dz = (dv2 * #dz e1s - dv1 * #dz e2s) * sgn
                        }
                        val tRaw = {
                          dx = (du1 * #dx e2s - du2 * #dx e1s) * sgn,
                          dy = (du1 * #dy e2s - du2 * #dy e1s) * sgn,
                          dz = (du1 * #dz e2s - du2 * #dz e1s) * sgn
                        }
                        val sUnit = Geom3d.normalize3 sRaw
                        val tUnit = Geom3d.normalize3 tRaw
                        val a0 = Geom3d.angle3 (e1, e2)
                        val a1 = Geom3d.angle3 (Geom3d.negVec3 e1, e12)
                        val a2 = Geom3d.angle3 (Geom3d.negVec3 e2, Geom3d.negVec3 e12)
                      in
                        accum (tan1, i0, a0, sUnit);
                        accum (tan1, i1, a1, sUnit);
                        accum (tan1, i2, a2, sUnit);
                        accum (tan2, i0, a0, tUnit);
                        accum (tan2, i1, a1, tUnit);
                        accum (tan2, i2, a2, tUnit)
                      end
                    else ()
                  end
                else ();
                loopTri (f + 1)
              end
          val () = loopTri 0
          val tangArr = RealArray.array (4 * vCount, 0.0)
          fun fallbackOrtho (n : Geom3d.vec3) =
            if Real.== (Geom3d.normSq3 n, 0.0) then Geom3d.unitX
            else
              let
                val axis = if Real.abs (#dx n) < 0.9 then Geom3d.unitX else Geom3d.unitY
              in
                Geom3d.normalize3 (Geom3d.cross3 (n, axis))
              end
          fun buildVert i =
            if i >= vCount then ()
            else
              let
                val n = Geom3d.normalize3 {
                  dx = RealVector.sub (ns, 3 * i),
                  dy = RealVector.sub (ns, 3 * i + 1),
                  dz = RealVector.sub (ns, 3 * i + 2)
                }
                val t = {dx = RealArray.sub (tan1, 3 * i),
                         dy = RealArray.sub (tan1, 3 * i + 1),
                         dz = RealArray.sub (tan1, 3 * i + 2)}
                val b = {dx = RealArray.sub (tan2, 3 * i),
                         dy = RealArray.sub (tan2, 3 * i + 1),
                         dz = RealArray.sub (tan2, 3 * i + 2)}
                val ortho = Geom3d.subVec3 (t, Geom3d.scale3 (Geom3d.dot3 (n, t), n))
                val tUnit =
                  if Geom3d.normSq3 ortho <= 1.0e~24 then fallbackOrtho n
                  else Geom3d.normalize3 ortho
                val sign =
                  if Geom3d.dot3 (Geom3d.cross3 (n, tUnit), b) < 0.0 then ~1.0
                  else 1.0
              in
                RealArray.update (tangArr, 4 * i, #dx tUnit);
                RealArray.update (tangArr, 4 * i + 1, #dy tUnit);
                RealArray.update (tangArr, 4 * i + 2, #dz tUnit);
                RealArray.update (tangArr, 4 * i + 3, sign);
                buildVert (i + 1)
              end
          val () = buildVert 0
        in
          withTangents (mWithNorms, SOME (RealArray.vector tangArr))
        end

  (* ---- Merging and partitioning ---- *)

  fun merge [] = empty
    | merge [m] = m
    | merge meshes =
        let
          val nonEmpty = List.filter (fn m => vertexCount m > 0 orelse triangleCount m > 0) meshes
          val firstName =
            case List.find (fn m => isSome (#name m)) meshes of
              SOME m => #name m
            | NONE => NONE
        in
          case nonEmpty of
            [] => withName (empty, firstName)
          | [m] => (case #name m of SOME _ => m | NONE => withName (m, firstName))
          | active =>
              let
                val hasNormals = List.all (fn m => vertexCount m = 0 orelse isSome (#normals m)) active
                val hasTangents = List.all (fn m => vertexCount m = 0 orelse isSome (#tangents m)) active
                val hasUv0 = List.all (fn m => vertexCount m = 0 orelse isSome (#texcoords0 m)) active
                val hasUv1 = List.all (fn m => vertexCount m = 0 orelse isSome (#texcoords1 m)) active
                val hasColors = List.all (fn m => vertexCount m = 0 orelse isSome (#colors m)) active
                val hasJoints = List.all (fn m => vertexCount m = 0 orelse isSome (#joints m)) active
                val hasWeights = List.all (fn m => vertexCount m = 0 orelse isSome (#weights m)) active
                val hasMatIds = List.exists (fn m => isSome (#materialIds m)) active
                val totalV = List.foldl (fn (m, acc) => acc + vertexCount m) 0 active
                val totalT = List.foldl (fn (m, acc) => acc + triangleCount m) 0 active
                val posArr = RealArray.array (3 * totalV, 0.0)
                val idxArr = Array.array (3 * totalT, 0)
                val normArr = if hasNormals then SOME (RealArray.array (3 * totalV, 0.0)) else NONE
                val tangArr = if hasTangents then SOME (RealArray.array (4 * totalV, 0.0)) else NONE
                val uv0Arr = if hasUv0 then SOME (RealArray.array (2 * totalV, 0.0)) else NONE
                val uv1Arr = if hasUv1 then SOME (RealArray.array (2 * totalV, 0.0)) else NONE
                val colArr = if hasColors then SOME (RealArray.array (4 * totalV, 0.0)) else NONE
                val jntArr = if hasJoints then SOME (Array.array (4 * totalV, 0)) else NONE
                val wgtArr = if hasWeights then SOME (RealArray.array (4 * totalV, 0.0)) else NONE
                val matArr = if hasMatIds then SOME (Array.array (totalT, 0)) else NONE
                fun copyReal (src : RealVector.vector, dst : RealArray.array, dstOff : int) =
                  let
                    val n = RealVector.length src
                    fun loop i =
                      if i >= n then ()
                      else (RealArray.update (dst, dstOff + i, RealVector.sub (src, i)); loop (i + 1))
                  in loop 0 end
                fun copyInt (src : int vector, dst : int array, dstOff : int, delta : int) =
                  let
                    val n = Vector.length src
                    fun loop i =
                      if i >= n then ()
                      else (Array.update (dst, dstOff + i, Vector.sub (src, i) + delta); loop (i + 1))
                  in loop 0 end
                fun appMesh (m, vOff, tOff) =
                  let
                    val vc = vertexCount m
                    val tc = triangleCount m
                  in
                    copyReal (#positions m, posArr, 3 * vOff);
                    copyInt (#indices m, idxArr, 3 * tOff, vOff);
                    (case (normArr, #normals m) of (SOME dst, SOME src) => copyReal (src, dst, 3 * vOff) | _ => ());
                    (case (tangArr, #tangents m) of (SOME dst, SOME src) => copyReal (src, dst, 4 * vOff) | _ => ());
                    (case (uv0Arr, #texcoords0 m) of (SOME dst, SOME src) => copyReal (src, dst, 2 * vOff) | _ => ());
                    (case (uv1Arr, #texcoords1 m) of (SOME dst, SOME src) => copyReal (src, dst, 2 * vOff) | _ => ());
                    (case (colArr, #colors m) of (SOME dst, SOME src) => copyReal (src, dst, 4 * vOff) | _ => ());
                    (case (jntArr, #joints m) of (SOME dst, SOME src) => copyInt (src, dst, 4 * vOff, 0) | _ => ());
                    (case (wgtArr, #weights m) of (SOME dst, SOME src) => copyReal (src, dst, 4 * vOff) | _ => ());
                    (case matArr of
                       NONE => ()
                     | SOME dst =>
                         (case #materialIds m of
                            SOME src => copyInt (src, dst, tOff, 0)
                          | NONE =>
                              let fun z i = if i >= tc then () else (Array.update (dst, tOff + i, 0); z (i + 1))
                              in z 0 end));
                    (vOff + vc, tOff + tc)
                  end
                val _ = List.foldl (fn (m, (vOff, tOff)) => appMesh (m, vOff, tOff)) (0, 0) active
              in
                fromRaw {
                  name = firstName,
                  positions = RealArray.vector posArr,
                  indices = Array.vector idxArr,
                  normals = Option.map RealArray.vector normArr,
                  tangents = Option.map RealArray.vector tangArr,
                  texcoords0 = Option.map RealArray.vector uv0Arr,
                  texcoords1 = Option.map RealArray.vector uv1Arr,
                  colors = Option.map RealArray.vector colArr,
                  joints = Option.map Array.vector jntArr,
                  weights = Option.map RealArray.vector wgtArr,
                  materialIds = Option.map Array.vector matArr,
                  morphTargets = Vector.fromList [],
                  customVertexAttrs = [],
                  customFaceAttrs = []
                }
              end
        end

  fun extractSubmesh (m : t, triIndices : int vector) : t =
    let
      val vCount = vertexCount m
      val tCount = triangleCount m
      val subT = Vector.length triIndices
      val vMap = Array.array (vCount, ~1)
      val origVerts = DynArray.new (Int.max (16, subT * 3), 0)
      val newIdxArr = Array.array (3 * subT, 0)
      fun mapVert ov =
        let val cur = Array.sub (vMap, ov)
        in
          if cur >= 0 then cur
          else
            let val nv = DynArray.length origVerts
            in
              Array.update (vMap, ov, nv);
              DynArray.push (origVerts, ov);
              nv
            end
        end
      fun loopT i =
        if i >= subT then ()
        else
          let
            val f = Vector.sub (triIndices, i)
          in
            if f < 0 orelse f >= tCount then
              MeshError.fail (MeshError.InvalidIndex, "MESH_SUBMESH_TRI_OOB",
                "triangle index " ^ Int.toString f ^ " out of bounds")
            else
              let
                val (a, b, c) = triangleIndices (m, f)
              in
                Array.update (newIdxArr, 3 * i, mapVert a);
                Array.update (newIdxArr, 3 * i + 1, mapVert b);
                Array.update (newIdxArr, 3 * i + 2, mapVert c);
                loopT (i + 1)
              end
          end
      val () = loopT 0
      val newV = DynArray.length origVerts
      val origArr = Array.tabulate (newV, fn i => DynArray.sub (origVerts, i))
      fun gatherRealVert (stride, rv) =
        RealVector.tabulate (newV * stride, fn i =>
          RealVector.sub (rv, Array.sub (origArr, i div stride) * stride + i mod stride))
      fun gatherIntVert (stride, iv) =
        Vector.tabulate (newV * stride, fn i =>
          Vector.sub (iv, Array.sub (origArr, i div stride) * stride + i mod stride))
      fun gatherRealFace (stride, rv) =
        RealVector.tabulate (subT * stride, fn i =>
          RealVector.sub (rv, Vector.sub (triIndices, i div stride) * stride + i mod stride))
      fun gatherIntFace (stride, iv) =
        Vector.tabulate (subT * stride, fn i =>
          Vector.sub (iv, Vector.sub (triIndices, i div stride) * stride + i mod stride))
    in
      fromRaw {
        name = #name m,
        positions = gatherRealVert (3, #positions m),
        indices = Array.vector newIdxArr,
        normals = Option.map (fn rv => gatherRealVert (3, rv)) (#normals m),
        tangents = Option.map (fn rv => gatherRealVert (4, rv)) (#tangents m),
        texcoords0 = Option.map (fn rv => gatherRealVert (2, rv)) (#texcoords0 m),
        texcoords1 = Option.map (fn rv => gatherRealVert (2, rv)) (#texcoords1 m),
        colors = Option.map (fn rv => gatherRealVert (4, rv)) (#colors m),
        joints = Option.map (fn iv => gatherIntVert (4, iv)) (#joints m),
        weights = Option.map (fn rv => gatherRealVert (4, rv)) (#weights m),
        materialIds = Option.map (fn mids => Vector.tabulate (subT, fn i => Vector.sub (mids, Vector.sub (triIndices, i)))) (#materialIds m),
        morphTargets = Vector.map (fn mt => {
          name = #name mt,
          positionDeltas = gatherRealVert (3, #positionDeltas mt),
          normalDeltas = Option.map (fn rv => gatherRealVert (3, rv)) (#normalDeltas mt),
          tangentDeltas = Option.map (fn rv => gatherRealVert (3, rv)) (#tangentDeltas mt)
        }) (#morphTargets m),
        customVertexAttrs = List.map (fn (k, attr) =>
          case attr of
            CustomReal {components, data} =>
              (k, CustomReal {components = components, data = gatherRealVert (components, data)})
          | CustomInt {components, data} =>
              (k, CustomInt {components = components, data = gatherIntVert (components, data)}))
          (#customVertexAttrs m),
        customFaceAttrs = List.map (fn (k, attr) =>
          case attr of
            CustomReal {components, data} =>
              (k, CustomReal {components = components, data = gatherRealFace (components, data)})
          | CustomInt {components, data} =>
              (k, CustomInt {components = components, data = gatherIntFace (components, data)}))
          (#customFaceAttrs m)
      }
    end

  fun splitByMaterial (m : t) : (int * t) list =
    let
      val tCount = triangleCount m
    in
      if tCount = 0 then []
      else
        case #materialIds m of
          NONE => [(0, m)]
        | SOME mids =>
            let
              fun collect (f, mp) =
                if f >= tCount then mp
                else
                  let
                    val matId = Vector.sub (mids, f)
                    val cur = case IntMap.find (mp, matId) of SOME xs => xs | NONE => []
                  in
                    collect (f + 1, IntMap.insert (mp, matId, f :: cur))
                  end
              val mp = collect (0, IntMap.empty)
            in
              IntMap.foldri (fn (matId, revTris, acc) =>
                let
                  val sub = extractSubmesh (m, Vector.fromList (List.rev revTris))
                in
                  (matId, sub) :: acc
                end) [] mp
            end
    end
end
