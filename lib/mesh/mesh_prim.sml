(* Procedural 3D primitive mesh generators, Platonic solids, quad meshes,
   and 2D-to-3D extrusion, lathe revolution, and sweep constructors with
   analytical normals and clean UV parameterizations. *)

(* Implements: MESH_PRIM *)
structure MeshPrim :> MESH_PRIM =
struct
  datatype platonic_solid =
      Tetrahedron
    | Cube
    | Octahedron
    | Dodecahedron
    | Icosahedron

  datatype sweep_frame =
      BishopFrame
    | FrenetFrame

  val twoPi = 2.0 * Math.pi

  fun checkPosReal (name, x) =
    if not (Real.isFinite x) orelse x <= 0.0 then
      MeshError.fail (MeshError.Degenerate, "PRIM_BAD_DIM",
        name ^ " must be finite and > 0")
    else ()

  fun checkNonNegReal (name, x) =
    if not (Real.isFinite x) orelse x < 0.0 then
      MeshError.fail (MeshError.Degenerate, "PRIM_BAD_DIM",
        name ^ " must be finite and >= 0")
    else ()

  fun checkMinInt (name, n, minN) =
    if n < minN then
      MeshError.fail (MeshError.InvalidAttribute, "PRIM_BAD_SEG",
        name ^ " must be >= " ^ Int.toString minN)
    else ()

  fun clamp (lo, hi, x) = Real.max (lo, Real.min (hi, x))

  fun addFaceGrid (b : Mesh.builder, origin : Geom3d.point3,
                   uVec : Geom3d.vec3, vVec : Geom3d.vec3,
                   nVec : Geom3d.vec3, segU : int, segV : int) : unit =
    let
      val cols = segU + 1
      val grid = Array.array ((segV + 1) * cols, 0)
      fun makeVerts (iv, iu) =
        if iv > segV then ()
        else if iu > segU then makeVerts (iv + 1, 0)
        else
          let
            val fu = Real.fromInt iu / Real.fromInt segU
            val fv = Real.fromInt iv / Real.fromInt segV
            val p = Geom3d.add3 (origin,
              Geom3d.addVec3 (Geom3d.scale3 (fu, uVec), Geom3d.scale3 (fv, vVec)))
            val vi = Mesh.addVertexFull b {
              pos = p,
              normal = SOME nVec,
              uv0 = SOME (Geom2d.pt (fu, fv)),
              color = NONE
            }
          in
            Array.update (grid, iv * cols + iu, vi);
            makeVerts (iv, iu + 1)
          end
      fun makeTris (iv, iu) =
        if iv >= segV then ()
        else if iu >= segU then makeTris (iv + 1, 0)
        else
          let
            val v00 = Array.sub (grid, iv * cols + iu)
            val v10 = Array.sub (grid, iv * cols + iu + 1)
            val v11 = Array.sub (grid, (iv + 1) * cols + iu + 1)
            val v01 = Array.sub (grid, (iv + 1) * cols + iu)
          in
            Mesh.addTriangle (b, v00, v10, v11);
            Mesh.addTriangle (b, v00, v11, v01);
            makeTris (iv, iu + 1)
          end
    in
      makeVerts (0, 0);
      makeTris (0, 0)
    end

  fun boxSubdivided {width, height, depth, segX, segY, segZ} =
    let
      val () = checkPosReal ("width", width)
      val () = checkPosReal ("height", height)
      val () = checkPosReal ("depth", depth)
      val () = checkMinInt ("segX", segX, 1)
      val () = checkMinInt ("segY", segY, 1)
      val () = checkMinInt ("segZ", segZ, 1)
      val hx = width * 0.5
      val hy = height * 0.5
      val hz = depth * 0.5
      val b = Mesh.newBuilder ()
    in
      (* +Z front: u = +X, v = +Y, u x v = +Z *)
      addFaceGrid (b, Geom3d.pt3 (~hx, ~hy, hz), Geom3d.vec3 (width, 0.0, 0.0), Geom3d.vec3 (0.0, height, 0.0), Geom3d.unitZ, segX, segY);
      (* -Z back: u = -X, v = +Y, u x v = -Z *)
      addFaceGrid (b, Geom3d.pt3 (hx, ~hy, ~hz), Geom3d.vec3 (~width, 0.0, 0.0), Geom3d.vec3 (0.0, height, 0.0), Geom3d.negVec3 Geom3d.unitZ, segX, segY);
      (* +X right: u = -Z, v = +Y, u x v = +X *)
      addFaceGrid (b, Geom3d.pt3 (hx, ~hy, hz), Geom3d.vec3 (0.0, 0.0, ~depth), Geom3d.vec3 (0.0, height, 0.0), Geom3d.unitX, segZ, segY);
      (* -X left: u = +Z, v = +Y, u x v = -X *)
      addFaceGrid (b, Geom3d.pt3 (~hx, ~hy, ~hz), Geom3d.vec3 (0.0, 0.0, depth), Geom3d.vec3 (0.0, height, 0.0), Geom3d.negVec3 Geom3d.unitX, segZ, segY);
      (* +Y top: u = +X, v = -Z, u x v = +Y *)
      addFaceGrid (b, Geom3d.pt3 (~hx, hy, hz), Geom3d.vec3 (width, 0.0, 0.0), Geom3d.vec3 (0.0, 0.0, ~depth), Geom3d.unitY, segX, segZ);
      (* -Y bottom: u = +X, v = +Z, u x v = -Y *)
      addFaceGrid (b, Geom3d.pt3 (~hx, ~hy, ~hz), Geom3d.vec3 (width, 0.0, 0.0), Geom3d.vec3 (0.0, 0.0, depth), Geom3d.negVec3 Geom3d.unitY, segX, segZ);
      Mesh.finishBuilder (SOME "box") b
    end

  fun box {width, height, depth} =
    boxSubdivided {width = width, height = height, depth = depth, segX = 1, segY = 1, segZ = 1}

  fun uvSphere {radius, slices, stacks} =
    let
      val () = checkPosReal ("radius", radius)
      val () = checkMinInt ("slices", slices, 3)
      val () = checkMinInt ("stacks", stacks, 2)
      val b = Mesh.newBuilder ()
      val north = Mesh.addVertexFull b {
        pos = Geom3d.pt3 (0.0, radius, 0.0),
        normal = SOME Geom3d.unitY,
        uv0 = SOME (Geom2d.pt (0.5, 0.0)),
        color = NONE
      }
      val cols = slices + 1
      val ringCount = stacks - 1
      val grid = Array.array (ringCount * cols, 0)
      fun makeRings (j, i) =
        if j >= ringCount then ()
        else if i > slices then makeRings (j + 1, 0)
        else
          let
            val fv = Real.fromInt (j + 1) / Real.fromInt stacks
            val fu = Real.fromInt i / Real.fromInt slices
            val phi = Math.pi * fv
            val theta = twoPi * fu
            val sinPhi = Math.sin phi
            val cosPhi = Math.cos phi
            val nx = sinPhi * Math.sin theta
            val ny = cosPhi
            val nz = sinPhi * Math.cos theta
            val vi = Mesh.addVertexFull b {
              pos = Geom3d.pt3 (radius * nx, radius * ny, radius * nz),
              normal = SOME (Geom3d.normalize3 (Geom3d.vec3 (nx, ny, nz))),
              uv0 = SOME (Geom2d.pt (fu, fv)),
              color = NONE
            }
          in
            Array.update (grid, j * cols + i, vi);
            makeRings (j, i + 1)
          end
      val () = makeRings (0, 0)
      val south = Mesh.addVertexFull b {
        pos = Geom3d.pt3 (0.0, ~radius, 0.0),
        normal = SOME (Geom3d.negVec3 Geom3d.unitY),
        uv0 = SOME (Geom2d.pt (0.5, 1.0)),
        color = NONE
      }
      fun topCap i =
        if i >= slices then ()
        else
          let
            val v10 = Array.sub (grid, i)
            val v11 = Array.sub (grid, i + 1)
          in
            Mesh.addTriangle (b, north, v10, v11);
            topCap (i + 1)
          end
      fun midBands (j, i) =
        if j >= ringCount - 1 then ()
        else if i >= slices then midBands (j + 1, 0)
        else
          let
            val v00 = Array.sub (grid, j * cols + i)
            val v01 = Array.sub (grid, j * cols + i + 1)
            val v10 = Array.sub (grid, (j + 1) * cols + i)
            val v11 = Array.sub (grid, (j + 1) * cols + i + 1)
          in
            Mesh.addTriangle (b, v00, v10, v11);
            Mesh.addTriangle (b, v00, v11, v01);
            midBands (j, i + 1)
          end
      fun botCap i =
        if i >= slices then ()
        else
          let
            val row = (ringCount - 1) * cols
            val v00 = Array.sub (grid, row + i)
            val v01 = Array.sub (grid, row + i + 1)
          in
            Mesh.addTriangle (b, v00, south, v01);
            botCap (i + 1)
          end
    in
      topCap 0;
      midBands (0, 0);
      botCap 0;
      Mesh.finishBuilder (SOME "uvSphere") b
    end

  structure EdgeTable = HashTableFn (
    struct
      type hash_key = int * int
      fun hash (a, b) = Hash.pair (Hash.int, Hash.int) (a, b)
      fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
    end
  )

  fun icosahedronData () : Geom3d.vec3 list * (int * int * int) list =
    let
      val t = (1.0 + Math.sqrt 5.0) * 0.5
      val raw = [
        (~1.0, t, 0.0), (1.0, t, 0.0), (~1.0, ~t, 0.0), (1.0, ~t, 0.0),
        (0.0, ~1.0, t), (0.0, 1.0, t), (0.0, ~1.0, ~t), (0.0, 1.0, ~t),
        (t, 0.0, ~1.0), (t, 0.0, 1.0), (~t, 0.0, ~1.0), (~t, 0.0, 1.0)
      ]
      val dirs = List.map (fn (x, y, z) => Geom3d.normalize3 (Geom3d.vec3 (x, y, z))) raw
      val tris = [
        (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11),
        (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
        (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9),
        (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)
      ]
    in
      (dirs, tris)
    end

  fun sphericalUv (n : Geom3d.vec3) : Geom2d.point =
    let
      val u = 0.5 + Math.atan2 (#dx n, #dz n) / twoPi
      val v = Math.acos (clamp (~1.0, 1.0, #dy n)) / Math.pi
    in
      Geom2d.pt (u, v)
    end

  fun icoSphere {radius, subdivisions} =
    let
      val () = checkPosReal ("radius", radius)
      val () = checkMinInt ("subdivisions", subdivisions, 0)
      val (initDirs, initTris) = icosahedronData ()
      val verts = DynArray.fromList initDirs
      val curTris = ref initTris
      fun midpoint (cache, i, j) =
        let
          val key = if i < j then (i, j) else (j, i)
        in
          case EdgeTable.find (cache, key) of
            SOME m => m
          | NONE =>
              let
                val a = DynArray.sub (verts, i)
                val b = DynArray.sub (verts, j)
                val m = Geom3d.normalize3 (Geom3d.addVec3 (a, b))
                val idx = DynArray.length verts
              in
                DynArray.push (verts, m);
                EdgeTable.insert (cache, key, idx);
                idx
              end
        end
      fun subdivideStep 0 = ()
        | subdivideStep s =
            let
              val tris = !curTris
              val cache = EdgeTable.new (List.length tris * 2)
              fun step ([], acc) = List.rev acc
                | step ((a, b, c) :: rest, acc) =
                    let
                      val ab = midpoint (cache, a, b)
                      val bc = midpoint (cache, b, c)
                      val ca = midpoint (cache, c, a)
                    in
                      step (rest,
                        (a, ab, ca) :: (b, bc, ab) :: (c, ca, bc) :: (ab, bc, ca) :: acc)
                    end
            in
              curTris := step (tris, []);
              subdivideStep (s - 1)
            end
      val () = subdivideStep subdivisions
      val b = Mesh.newBuilder ()
      val () = DynArray.app (fn n =>
        ignore (Mesh.addVertexFull b {
          pos = Geom3d.add3 (Geom3d.origin3, Geom3d.scale3 (radius, n)),
          normal = SOME n,
          uv0 = SOME (sphericalUv n),
          color = NONE
        })) verts
      val () = List.app (fn (i0, i1, i2) => Mesh.addTriangle (b, i0, i1, i2)) (!curTris)
    in
      Mesh.finishBuilder (SOME "icoSphere") b
    end

  fun cylinder {radiusBottom, radiusTop, height, slices, stacks, capped} =
    let
      val () = checkNonNegReal ("radiusBottom", radiusBottom)
      val () = checkNonNegReal ("radiusTop", radiusTop)
      val () =
        if radiusBottom <= 0.0 andalso radiusTop <= 0.0 then
          MeshError.fail (MeshError.Degenerate, "PRIM_ZERO_RADIUS",
            "cylinder requires at least one positive radius")
        else ()
      val () = checkPosReal ("height", height)
      val () = checkMinInt ("slices", slices, 3)
      val () = checkMinInt ("stacks", stacks, 1)
      val b = Mesh.newBuilder ()
      val halfH = height * 0.5
      val slope = radiusBottom - radiusTop
      val cols = slices + 1
      val grid = Array.array ((stacks + 1) * cols, 0)
      fun makeSides (j, i) =
        if j > stacks then ()
        else if i > slices then makeSides (j + 1, 0)
        else
          let
            val fv = Real.fromInt j / Real.fromInt stacks
            val fu = Real.fromInt i / Real.fromInt slices
            val y = ~halfH + fv * height
            val r = radiusBottom + fv * (radiusTop - radiusBottom)
            val theta = twoPi * fu
            val sx = Math.sin theta
            val cz = Math.cos theta
            val n = Geom3d.normalize3 (Geom3d.vec3 (sx * height, slope, cz * height))
            val vi = Mesh.addVertexFull b {
              pos = Geom3d.pt3 (r * sx, y, r * cz),
              normal = SOME n,
              uv0 = SOME (Geom2d.pt (fu, 1.0 - fv)),
              color = NONE
            }
          in
            Array.update (grid, j * cols + i, vi);
            makeSides (j, i + 1)
          end
      val () = makeSides (0, 0)
      fun sideTris (j, i) =
        if j >= stacks then ()
        else if i >= slices then sideTris (j + 1, 0)
        else
          let
            val v00 = Array.sub (grid, j * cols + i)
            val v10 = Array.sub (grid, j * cols + i + 1)
            val v11 = Array.sub (grid, (j + 1) * cols + i + 1)
            val v01 = Array.sub (grid, (j + 1) * cols + i)
          in
            if j = 0 andalso radiusBottom <= 0.0 then
              Mesh.addTriangle (b, v00, v11, v01)
            else if j = stacks - 1 andalso radiusTop <= 0.0 then
              Mesh.addTriangle (b, v00, v10, v01)
            else
              (Mesh.addTriangle (b, v00, v10, v11);
               Mesh.addTriangle (b, v00, v11, v01));
            sideTris (j, i + 1)
          end
      val () = sideTris (0, 0)
      fun addCap (isTop : bool, r : real, y : real) =
        if not capped orelse r <= 0.0 then ()
        else
          let
            val ny = if isTop then 1.0 else ~1.0
            val n = Geom3d.vec3 (0.0, ny, 0.0)
            val center = Mesh.addVertexFull b {
              pos = Geom3d.pt3 (0.0, y, 0.0),
              normal = SOME n,
              uv0 = SOME (Geom2d.pt (0.5, 0.5)),
              color = NONE
            }
            val ring = Array.tabulate (slices + 1, fn i =>
              let
                val theta = twoPi * (Real.fromInt i / Real.fromInt slices)
                val sx = Math.sin theta
                val cz = Math.cos theta
              in
                Mesh.addVertexFull b {
                  pos = Geom3d.pt3 (r * sx, y, r * cz),
                  normal = SOME n,
                  uv0 = SOME (Geom2d.pt (0.5 + 0.5 * sx, 0.5 + 0.5 * cz)),
                  color = NONE
                }
              end)
            fun loop i =
              if i >= slices then ()
              else
                let
                  val a = Array.sub (ring, i)
                  val c = Array.sub (ring, i + 1)
                in
                  if isTop then Mesh.addTriangle (b, center, a, c)
                  else Mesh.addTriangle (b, center, c, a);
                  loop (i + 1)
                end
          in
            loop 0
          end
    in
      addCap (true, radiusTop, halfH);
      addCap (false, radiusBottom, ~halfH);
      Mesh.finishBuilder (SOME "cylinder") b
    end

  fun cone {radius, height, slices, capped} =
    Mesh.withName (
      cylinder {
        radiusBottom = radius,
        radiusTop = 0.0,
        height = height,
        slices = slices,
        stacks = 1,
        capped = capped
      },
      SOME "cone")

  fun capsule {radius, cylinderHeight, slices, hemiStacks} =
    let
      val () = checkPosReal ("radius", radius)
      val () = checkNonNegReal ("cylinderHeight", cylinderHeight)
      val () = checkMinInt ("slices", slices, 3)
      val () = checkMinInt ("hemiStacks", hemiStacks, 1)
      val b = Mesh.newBuilder ()
      val halfC = cylinderHeight * 0.5
      val totalH = cylinderHeight + 2.0 * radius
      val cols = slices + 1
      (* Profile rings from north pole (phi=0) down to south pole (phi=pi).
         Wait: build rings from north to south excluding poles, matching uvSphere. *)
      val topRings = hemiStacks
      val botRings = hemiStacks
      val ringList = DynArray.new (topRings + botRings + 2, (0.0, 0.0, 0.0, 0.0))
      (* North pole handled as single vertex; add rings:
         Top hemi: k = 1 .. hemiStacks -> phi = (k / hemiStacks) * (pi/2)
         Bottom hemi: k = 0 .. hemiStacks - 1 -> phi = pi/2 + (k / hemiStacks) * (pi/2) *)
      val () =
        let
          fun addTop k =
            if k > hemiStacks then ()
            else
              let
                val phi = (Real.fromInt k / Real.fromInt hemiStacks) * (Math.pi * 0.5)
                val sinP = Math.sin phi
                val cosP = Math.cos phi
                val y = halfC + radius * cosP
                val v = (radius * cosP + halfC + radius) / totalH
              in
                DynArray.push (ringList, (radius * sinP, y, sinP, cosP));
                ignore v;
                addTop (k + 1)
              end
          fun addBot k =
            if k >= hemiStacks then ()
            else
              let
                val phi = Math.pi * 0.5 + (Real.fromInt k / Real.fromInt hemiStacks) * (Math.pi * 0.5)
                val sinP = Math.sin phi
                val cosP = Math.cos phi
                val y = ~halfC + radius * cosP
              in
                if k = 0 andalso cylinderHeight <= 0.0 then ()
                else DynArray.push (ringList, (radius * sinP, y, sinP, cosP));
                addBot (k + 1)
              end
        in
          addTop 1;
          addBot 0
        end
      val nRings = DynArray.length ringList
      val north = Mesh.addVertexFull b {
        pos = Geom3d.pt3 (0.0, halfC + radius, 0.0),
        normal = SOME Geom3d.unitY,
        uv0 = SOME (Geom2d.pt (0.5, 0.0)),
        color = NONE
      }
      val grid = Array.array (nRings * cols, 0)
      fun makeRings (j, i) =
        if j >= nRings then ()
        else if i > slices then makeRings (j + 1, 0)
        else
          let
            val (rr, y, nr, ny) = DynArray.sub (ringList, j)
            val fu = Real.fromInt i / Real.fromInt slices
            val fv = (halfC + radius - y) / totalH
            val theta = twoPi * fu
            val sx = Math.sin theta
            val cz = Math.cos theta
            val vi = Mesh.addVertexFull b {
              pos = Geom3d.pt3 (rr * sx, y, rr * cz),
              normal = SOME (Geom3d.normalize3 (Geom3d.vec3 (nr * sx, ny, nr * cz))),
              uv0 = SOME (Geom2d.pt (fu, fv)),
              color = NONE
            }
          in
            Array.update (grid, j * cols + i, vi);
            makeRings (j, i + 1)
          end
      val () = makeRings (0, 0)
      val south = Mesh.addVertexFull b {
        pos = Geom3d.pt3 (0.0, ~(halfC + radius), 0.0),
        normal = SOME (Geom3d.negVec3 Geom3d.unitY),
        uv0 = SOME (Geom2d.pt (0.5, 1.0)),
        color = NONE
      }
      fun capTop i =
        if i >= slices then ()
        else (Mesh.addTriangle (b, north, Array.sub (grid, i), Array.sub (grid, i + 1)); capTop (i + 1))
      fun mid (j, i) =
        if j >= nRings - 1 then ()
        else if i >= slices then mid (j + 1, 0)
        else
          let
            val v00 = Array.sub (grid, j * cols + i)
            val v01 = Array.sub (grid, j * cols + i + 1)
            val v10 = Array.sub (grid, (j + 1) * cols + i)
            val v11 = Array.sub (grid, (j + 1) * cols + i + 1)
          in
            Mesh.addTriangle (b, v00, v10, v11);
            Mesh.addTriangle (b, v00, v11, v01);
            mid (j, i + 1)
          end
      fun capBot i =
        if i >= slices then ()
        else
          let val row = (nRings - 1) * cols
          in
            Mesh.addTriangle (b, Array.sub (grid, row + i), south, Array.sub (grid, row + i + 1));
            capBot (i + 1)
          end
    in
      capTop 0;
      mid (0, 0);
      capBot 0;
      Mesh.finishBuilder (SOME "capsule") b
    end

  fun torus {majorRadius, minorRadius, majorSegments, minorSegments} =
    let
      val () = checkPosReal ("majorRadius", majorRadius)
      val () = checkPosReal ("minorRadius", minorRadius)
      val () = checkMinInt ("majorSegments", majorSegments, 3)
      val () = checkMinInt ("minorSegments", minorSegments, 3)
      val b = Mesh.newBuilder ()
      val cols = minorSegments + 1
      val grid = Array.array ((majorSegments + 1) * cols, 0)
      fun makeVerts (i, j) =
        if i > majorSegments then ()
        else if j > minorSegments then makeVerts (i + 1, 0)
        else
          let
            val fu = Real.fromInt i / Real.fromInt majorSegments
            val fv = Real.fromInt j / Real.fromInt minorSegments
            val theta = twoPi * fu
            val phi = twoPi * fv
            val sx = Math.sin theta
            val cz = Math.cos theta
            val cp = Math.cos phi
            val sp = Math.sin phi
            val rr = majorRadius + minorRadius * cp
            val vi = Mesh.addVertexFull b {
              pos = Geom3d.pt3 (rr * sx, minorRadius * sp, rr * cz),
              normal = SOME (Geom3d.normalize3 (Geom3d.vec3 (cp * sx, sp, cp * cz))),
              uv0 = SOME (Geom2d.pt (fu, fv)),
              color = NONE
            }
          in
            Array.update (grid, i * cols + j, vi);
            makeVerts (i, j + 1)
          end
      fun makeTris (i, j) =
        if i >= majorSegments then ()
        else if j >= minorSegments then makeTris (i + 1, 0)
        else
          let
            val v00 = Array.sub (grid, i * cols + j)
            val v10 = Array.sub (grid, (i + 1) * cols + j)
            val v11 = Array.sub (grid, (i + 1) * cols + j + 1)
            val v01 = Array.sub (grid, i * cols + j + 1)
          in
            Mesh.addTriangle (b, v00, v10, v11);
            Mesh.addTriangle (b, v00, v11, v01);
            makeTris (i, j + 1)
          end
    in
      makeVerts (0, 0);
      makeTris (0, 0);
      Mesh.finishBuilder (SOME "torus") b
    end

  fun plane {width, depth, segX, segZ} =
    let
      val () = checkPosReal ("width", width)
      val () = checkPosReal ("depth", depth)
      val () = checkMinInt ("segX", segX, 1)
      val () = checkMinInt ("segZ", segZ, 1)
      val b = Mesh.newBuilder ()
      val hx = width * 0.5
      val hz = depth * 0.5
    in
      (* +Y top: u = +X, v = -Z -> (+X) x (-Z) = +Y *)
      addFaceGrid (b, Geom3d.pt3 (~hx, 0.0, hz),
        Geom3d.vec3 (width, 0.0, 0.0), Geom3d.vec3 (0.0, 0.0, ~depth),
        Geom3d.unitY, segX, segZ);
      Mesh.finishBuilder (SOME "plane") b
    end

  fun platonic {solid, radius} =
    let
      val () = checkPosReal ("radius", radius)
      fun buildFromPolys (nameStr, rawVerts : Geom3d.vec3 list, faces : int list list) =
        let
          val b = Mesh.newBuilder ()
          val dirs = Vector.fromList (List.map Geom3d.normalize3 rawVerts)
          val () = Vector.app (fn d =>
            ignore (Mesh.addVertexFull b {
              pos = Geom3d.add3 (Geom3d.origin3, Geom3d.scale3 (radius, d)),
              normal = SOME d,
              uv0 = SOME (sphericalUv d),
              color = NONE
            })) dirs
          fun orientAndEmit face =
            case face of
              [] => ()
            | [_] => ()
            | [_, _] => ()
            | a :: b0 :: c0 :: _ =>
                let
                  val va = Vector.sub (dirs, a)
                  val vb = Vector.sub (dirs, b0)
                  val vc = Vector.sub (dirs, c0)
                  val n = Geom3d.cross3 (Geom3d.subVec3 (vb, va), Geom3d.subVec3 (vc, va))
                  val ordered = if Geom3d.dot3 (n, va) >= 0.0 then face else List.rev face
                  val v0 = hd ordered
                  fun fan (u :: v :: rest) = (Mesh.addTriangle (b, v0, u, v); fan (v :: rest))
                    | fan _ = ()
                in
                  fan (tl ordered)
                end
        in
          List.app orientAndEmit faces;
          Mesh.finishBuilder (SOME nameStr) b
        end
    in
      case solid of
        Tetrahedron =>
          buildFromPolys ("tetrahedron", [
            Geom3d.vec3 (1.0, 1.0, 1.0),
            Geom3d.vec3 (1.0, ~1.0, ~1.0),
            Geom3d.vec3 (~1.0, 1.0, ~1.0),
            Geom3d.vec3 (~1.0, ~1.0, 1.0)
          ], [
            [0, 1, 2], [0, 3, 1], [0, 2, 3], [1, 3, 2]
          ])
      | Cube =>
          buildFromPolys ("cube", [
            Geom3d.vec3 (~1.0, ~1.0, ~1.0), Geom3d.vec3 (1.0, ~1.0, ~1.0),
            Geom3d.vec3 (1.0, 1.0, ~1.0), Geom3d.vec3 (~1.0, 1.0, ~1.0),
            Geom3d.vec3 (~1.0, ~1.0, 1.0), Geom3d.vec3 (1.0, ~1.0, 1.0),
            Geom3d.vec3 (1.0, 1.0, 1.0), Geom3d.vec3 (~1.0, 1.0, 1.0)
          ], [
            [4, 5, 6, 7], [1, 0, 3, 2],
            [5, 1, 2, 6], [0, 4, 7, 3],
            [7, 6, 2, 3], [0, 1, 5, 4]
          ])
      | Octahedron =>
          buildFromPolys ("octahedron", [
            Geom3d.vec3 (1.0, 0.0, 0.0), Geom3d.vec3 (~1.0, 0.0, 0.0),
            Geom3d.vec3 (0.0, 1.0, 0.0), Geom3d.vec3 (0.0, ~1.0, 0.0),
            Geom3d.vec3 (0.0, 0.0, 1.0), Geom3d.vec3 (0.0, 0.0, ~1.0)
          ], [
            [0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0],
            [4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5]
          ])
      | Icosahedron =>
          let val (dirs, tris) = icosahedronData ()
          in
            buildFromPolys ("icosahedron", dirs,
              List.map (fn (a, b, c) => [a, b, c]) tris)
          end
      | Dodecahedron =>
          let
            val phi = (1.0 + Math.sqrt 5.0) * 0.5
            val invPhi = 1.0 / phi
            val rawVerts = [
              Geom3d.vec3 (1.0, 1.0, 1.0), Geom3d.vec3 (1.0, 1.0, ~1.0),
              Geom3d.vec3 (1.0, ~1.0, 1.0), Geom3d.vec3 (1.0, ~1.0, ~1.0),
              Geom3d.vec3 (~1.0, 1.0, 1.0), Geom3d.vec3 (~1.0, 1.0, ~1.0),
              Geom3d.vec3 (~1.0, ~1.0, 1.0), Geom3d.vec3 (~1.0, ~1.0, ~1.0),
              Geom3d.vec3 (0.0, invPhi, phi), Geom3d.vec3 (0.0, invPhi, ~phi),
              Geom3d.vec3 (0.0, ~invPhi, phi), Geom3d.vec3 (0.0, ~invPhi, ~phi),
              Geom3d.vec3 (invPhi, phi, 0.0), Geom3d.vec3 (invPhi, ~phi, 0.0),
              Geom3d.vec3 (~invPhi, phi, 0.0), Geom3d.vec3 (~invPhi, ~phi, 0.0),
              Geom3d.vec3 (phi, 0.0, invPhi), Geom3d.vec3 (phi, 0.0, ~invPhi),
              Geom3d.vec3 (~phi, 0.0, invPhi), Geom3d.vec3 (~phi, 0.0, ~invPhi)
            ]
            val faceDirs = List.map Geom3d.normalize3 [
              Geom3d.vec3 (0.0, phi, 1.0), Geom3d.vec3 (0.0, phi, ~1.0),
              Geom3d.vec3 (0.0, ~phi, 1.0), Geom3d.vec3 (0.0, ~phi, ~1.0),
              Geom3d.vec3 (1.0, 0.0, phi), Geom3d.vec3 (~1.0, 0.0, phi),
              Geom3d.vec3 (1.0, 0.0, ~phi), Geom3d.vec3 (~1.0, 0.0, ~phi),
              Geom3d.vec3 (phi, 1.0, 0.0), Geom3d.vec3 (phi, ~1.0, 0.0),
              Geom3d.vec3 (~phi, 1.0, 0.0), Geom3d.vec3 (~phi, ~1.0, 0.0)
            ]
            val vertArr = Vector.fromList rawVerts
            fun buildPentagon (fnDir : Geom3d.vec3) =
              let
                val scored = List.tabulate (20, fn i => (i, Geom3d.dot3 (Vector.sub (vertArr, i), fnDir)))
                val sorted = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (b, a)) scored
                val top5 = List.take (sorted, 5)
                val axis = if Real.abs (#dx fnDir) < 0.9 then Geom3d.unitX else Geom3d.unitY
                val u = Geom3d.normalize3 (Geom3d.cross3 (axis, fnDir))
                val v = Geom3d.cross3 (fnDir, u)
                val angled = List.map (fn (i, _) =>
                  let val p = Vector.sub (vertArr, i)
                  in (i, Math.atan2 (Geom3d.dot3 (p, v), Geom3d.dot3 (p, u))) end) top5
                val ordered = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (a, b)) angled
              in
                List.map #1 ordered
              end
            val faces = List.map buildPentagon faceDirs
          in
            buildFromPolys ("dodecahedron", rawVerts, faces)
          end
    end

  (* ---- Quad PolyMesh primitives ---- *)

  fun polyBox {width, height, depth} =
    let
      val () = checkPosReal ("width", width)
      val () = checkPosReal ("height", height)
      val () = checkPosReal ("depth", depth)
      val hx = width * 0.5
      val hy = height * 0.5
      val hz = depth * 0.5
    in
      PolyMesh.fromRaw {
        name = SOME "polyBox",
        positions = RealVector.fromList [
          ~hx, ~hy, ~hz,  hx, ~hy, ~hz,  hx, hy, ~hz,  ~hx, hy, ~hz,
          ~hx, ~hy,  hz,  hx, ~hy,  hz,  hx, hy,  hz,  ~hx, hy,  hz
        ],
        normals = SOME (RealVector.fromList [
          0.0, 0.0, 1.0,  0.0, 0.0, ~1.0,
          1.0, 0.0, 0.0,  ~1.0, 0.0, 0.0,
          0.0, 1.0, 0.0,  0.0, ~1.0, 0.0
        ]),
        texcoords = SOME (RealVector.fromList [
          0.0, 0.0,  1.0, 0.0,  1.0, 1.0,  0.0, 1.0
        ]),
        colors = NONE,
        faceOffsets = Vector.fromList [0, 4, 8, 12, 16, 20, 24],
        facePositions = Vector.fromList [
          4, 5, 6, 7,
          1, 0, 3, 2,
          5, 1, 2, 6,
          0, 4, 7, 3,
          7, 6, 2, 3,
          0, 1, 5, 4
        ],
        faceNormals = SOME (Vector.fromList [
          0, 0, 0, 0,  1, 1, 1, 1,
          2, 2, 2, 2,  3, 3, 3, 3,
          4, 4, 4, 4,  5, 5, 5, 5
        ]),
        faceTexcoords = SOME (Vector.fromList [
          0, 1, 2, 3,  0, 1, 2, 3,
          0, 1, 2, 3,  0, 1, 2, 3,
          0, 1, 2, 3,  0, 1, 2, 3
        ]),
        faceColors = NONE,
        faceMaterialIds = NONE,
        faceSmoothingGroups = NONE
      }
    end

  fun polyTorus {majorRadius, minorRadius, majorSegments, minorSegments} =
    let
      val () = checkPosReal ("majorRadius", majorRadius)
      val () = checkPosReal ("minorRadius", minorRadius)
      val () = checkMinInt ("majorSegments", majorSegments, 3)
      val () = checkMinInt ("minorSegments", minorSegments, 3)
      val nPos = majorSegments * minorSegments
      val posArr = RealArray.array (3 * nPos, 0.0)
      val normArr = RealArray.array (3 * nPos, 0.0)
      fun fillPos (i, j) =
        if i >= majorSegments then ()
        else if j >= minorSegments then fillPos (i + 1, 0)
        else
          let
            val theta = twoPi * (Real.fromInt i / Real.fromInt majorSegments)
            val phi = twoPi * (Real.fromInt j / Real.fromInt minorSegments)
            val sx = Math.sin theta
            val cz = Math.cos theta
            val cp = Math.cos phi
            val sp = Math.sin phi
            val rr = majorRadius + minorRadius * cp
            val idx = i * minorSegments + j
            val n = Geom3d.normalize3 (Geom3d.vec3 (cp * sx, sp, cp * cz))
          in
            RealArray.update (posArr, 3 * idx, rr * sx);
            RealArray.update (posArr, 3 * idx + 1, minorRadius * sp);
            RealArray.update (posArr, 3 * idx + 2, rr * cz);
            RealArray.update (normArr, 3 * idx, #dx n);
            RealArray.update (normArr, 3 * idx + 1, #dy n);
            RealArray.update (normArr, 3 * idx + 2, #dz n);
            fillPos (i, j + 1)
          end
      val () = fillPos (0, 0)
      val uvCols = minorSegments + 1
      val uvArr = RealArray.array (2 * (majorSegments + 1) * uvCols, 0.0)
      fun fillUv (i, j) =
        if i > majorSegments then ()
        else if j > minorSegments then fillUv (i + 1, 0)
        else
          let val idx = i * uvCols + j
          in
            RealArray.update (uvArr, 2 * idx, Real.fromInt i / Real.fromInt majorSegments);
            RealArray.update (uvArr, 2 * idx + 1, Real.fromInt j / Real.fromInt minorSegments);
            fillUv (i, j + 1)
          end
      val () = fillUv (0, 0)
      val fCount = majorSegments * minorSegments
      val fPos = Array.array (4 * fCount, 0)
      val fUv = Array.array (4 * fCount, 0)
      fun fillFaces (i, j) =
        if i >= majorSegments then ()
        else if j >= minorSegments then fillFaces (i + 1, 0)
        else
          let
            val f = i * minorSegments + j
            val iNext = (i + 1) mod majorSegments
            val jNext = (j + 1) mod minorSegments
            val p00 = i * minorSegments + j
            val p10 = iNext * minorSegments + j
            val p11 = iNext * minorSegments + jNext
            val p01 = i * minorSegments + jNext
            val u00 = i * uvCols + j
            val u10 = (i + 1) * uvCols + j
            val u11 = (i + 1) * uvCols + j + 1
            val u01 = i * uvCols + j + 1
          in
            Array.update (fPos, 4 * f, p00);
            Array.update (fPos, 4 * f + 1, p10);
            Array.update (fPos, 4 * f + 2, p11);
            Array.update (fPos, 4 * f + 3, p01);
            Array.update (fUv, 4 * f, u00);
            Array.update (fUv, 4 * f + 1, u10);
            Array.update (fUv, 4 * f + 2, u11);
            Array.update (fUv, 4 * f + 3, u01);
            fillFaces (i, j + 1)
          end
      val () = fillFaces (0, 0)
      val fpVec = Array.vector fPos
    in
      PolyMesh.fromRaw {
        name = SOME "polyTorus",
        positions = RealArray.vector posArr,
        normals = SOME (RealArray.vector normArr),
        texcoords = SOME (RealArray.vector uvArr),
        colors = NONE,
        faceOffsets = Vector.tabulate (fCount + 1, fn f => 4 * f),
        facePositions = fpVec,
        faceNormals = SOME fpVec,
        faceTexcoords = SOME (Array.vector fUv),
        faceColors = NONE,
        faceMaterialIds = NONE,
        faceSmoothingGroups = NONE
      }
    end

  (* ---- Constructive 2D-to-3D generators ---- *)

  fun ringSignedArea (ring : Geom2d.point vector) : real =
    let
      val n = Vector.length ring
      fun loop (i, acc) =
        if i >= n then 0.5 * acc
        else
          let
            val a = Vector.sub (ring, i)
            val b = Vector.sub (ring, (i + 1) mod n)
          in
            loop (i + 1, acc + (#x a * #y b - #x b * #y a))
          end
    in
      loop (0, 0.0)
    end

  fun normalizeRing (wantCCW : bool, ring : Geom2d.point vector) : Geom2d.point vector =
    let
      val n = Vector.length ring
      val area = ringSignedArea ring
    in
      if n < 3 then ring
      else if (wantCCW andalso area < 0.0) orelse ((not wantCCW) andalso area > 0.0) then
        Vector.tabulate (n, fn i => Vector.sub (ring, n - 1 - i))
      else ring
    end

  fun extrude2d {polygon, depth, bevelSize, bevelSegments, capped} =
    let
      val () = checkPosReal ("depth", depth)
      val () = checkNonNegReal ("bevelSize", bevelSize)
      val () = checkMinInt ("bevelSegments", bevelSegments, 0)
      val ext = normalizeRing (true, #exterior polygon)
      val holes = Vector.map (fn h => normalizeRing (false, h)) (#holes polygon)
      val normPoly : Geom2dMesh.polygon_with_holes = {exterior = ext, holes = holes}
      val b = Mesh.newBuilder ()
      val useBevel = bevelSize > 0.0 andalso bevelSegments > 0
      val effBevel =
        if not useBevel then 0.0
        else Real.min (bevelSize, depth * 0.45)

      fun safeUnitTriNormal (a : Geom3d.point3, bPt : Geom3d.point3, c : Geom3d.point3) : Geom3d.vec3 =
        let
          val e1 = Geom3d.normalize3 (Geom3d.diff3 (bPt, a))
          val e2 = Geom3d.normalize3 (Geom3d.diff3 (c, a))
        in
          Geom3d.normalize3 (Geom3d.cross3 (e1, e2))
        end

      fun addWall (ring0 : Geom2d.point vector, ring1 : Geom2d.point vector, z0 : real, z1 : real) =
        let
          val n = Vector.length ring0
          fun edgeLoop i =
            if i >= n then ()
            else
              let
                val j = (i + 1) mod n
                val a0 = Vector.sub (ring0, i)
                val b0 = Vector.sub (ring0, j)
                val a1 = Vector.sub (ring1, i)
                val b1 = Vector.sub (ring1, j)
                val p00 = Geom3d.pt3 (#x a0, #y a0, z0)
                val p10 = Geom3d.pt3 (#x b0, #y b0, z0)
                val p11 = Geom3d.pt3 (#x b1, #y b1, z1)
                val p01 = Geom3d.pt3 (#x a1, #y a1, z1)
                val faceN = safeUnitTriNormal (p00, p10, p11)
                val u0 = Real.fromInt i / Real.fromInt n
                val u1 = Real.fromInt (i + 1) / Real.fromInt n
                val i00 = Mesh.addVertexFull b {pos = p00, normal = SOME faceN, uv0 = SOME (Geom2d.pt (u0, 0.0)), color = NONE}
                val i10 = Mesh.addVertexFull b {pos = p10, normal = SOME faceN, uv0 = SOME (Geom2d.pt (u1, 0.0)), color = NONE}
                val i11 = Mesh.addVertexFull b {pos = p11, normal = SOME faceN, uv0 = SOME (Geom2d.pt (u1, 1.0)), color = NONE}
                val i01 = Mesh.addVertexFull b {pos = p01, normal = SOME faceN, uv0 = SOME (Geom2d.pt (u0, 1.0)), color = NONE}
              in
                Mesh.addTriangle (b, i00, i10, i11);
                Mesh.addTriangle (b, i00, i11, i01);
                edgeLoop (i + 1)
              end
        in
          if n >= 3 andalso Vector.length ring1 = n then edgeLoop 0 else ()
        end

      fun addCap (poly : Geom2dMesh.polygon_with_holes, z : real, front : bool) =
        if not capped then ()
        else
          let
            val triRes = Geom2dMesh.triangulatePolygon poly
            val pts = #points triRes
            val tris = #triangles triRes
            val nPts = Vector.length pts
            val normal = Geom3d.vec3 (0.0, 0.0, if front then 1.0 else ~1.0)
            val vMap = Array.tabulate (nPts, fn i =>
              let val p = Vector.sub (pts, i)
              in
                Mesh.addVertexFull b {
                  pos = Geom3d.pt3 (#x p, #y p, z),
                  normal = SOME normal,
                  uv0 = SOME p,
                  color = NONE
                }
              end)
          in
            Vector.app (fn (i0, i1, i2) =>
              let
                val a = Array.sub (vMap, i0)
                val c0 = Array.sub (vMap, i1)
                val c1 = Array.sub (vMap, i2)
              in
                if front then Mesh.addTriangle (b, a, c0, c1)
                else Mesh.addTriangle (b, a, c1, c0)
              end) tris
          end

      val (capPoly, zWall0, zWall1, validBevel) =
        if not useBevel then (normPoly, 0.0, depth, false)
        else
          let
            val insetExt = Geom2dMesh.offsetPolygon (~effBevel, ext)
            val insetHoles = Vector.map (fn h => Geom2dMesh.offsetPolygon (effBevel, h)) holes
            val okExt = Vector.length insetExt = Vector.length ext andalso ringSignedArea insetExt > 0.0
            val okHoles =
              let
                fun chk i =
                  if i >= Vector.length holes then true
                  else Vector.length (Vector.sub (insetHoles, i)) = Vector.length (Vector.sub (holes, i))
                       andalso chk (i + 1)
              in chk 0 end
          in
            if okExt andalso okHoles then
              ({exterior = insetExt, holes = insetHoles}, effBevel, depth - effBevel, true)
            else
              (normPoly, 0.0, depth, false)
          end
    in
      if validBevel then
        let
          fun lerpRing (rA : Geom2d.point vector, rB : Geom2d.point vector, t : real) : Geom2d.point vector =
            Vector.tabulate (Vector.length rA, fn i =>
              let
                val a = Vector.sub (rA, i)
                val bPt = Vector.sub (rB, i)
              in
                Geom2d.pt (#x a + t * (#x bPt - #x a), #y a + t * (#y bPt - #y a))
              end)
          fun emitBevelRings (isTop : bool, rInner, rOuter, zStart, zEnd, s) =
            if s >= bevelSegments then ()
            else
              let
                val t0 = Real.fromInt s / Real.fromInt bevelSegments
                val t1 = Real.fromInt (s + 1) / Real.fromInt bevelSegments
                val a0 = Math.pi * 0.5 * t0
                val a1 = Math.pi * 0.5 * t1
                val (w0, w1, z0, z1) =
                  if isTop then
                    (1.0 - Math.cos a0,
                     1.0 - Math.cos a1,
                     zStart + (zEnd - zStart) * Math.sin a0,
                     zStart + (zEnd - zStart) * Math.sin a1)
                  else
                    (Math.sin a0,
                     Math.sin a1,
                     zStart + (zEnd - zStart) * (1.0 - Math.cos a0),
                     zStart + (zEnd - zStart) * (1.0 - Math.cos a1))
              in
                addWall (lerpRing (rInner, rOuter, w0), lerpRing (rInner, rOuter, w1), z0, z1);
                emitBevelRings (isTop, rInner, rOuter, zStart, zEnd, s + 1)
              end
        in
          emitBevelRings (false, #exterior capPoly, ext, 0.0, zWall0, 0);
          Vector.appi (fn (hi, h) =>
            emitBevelRings (false, Vector.sub (#holes capPoly, hi), h, 0.0, zWall0, 0)) holes;
          addWall (ext, ext, zWall0, zWall1);
          Vector.app (fn h => addWall (h, h, zWall0, zWall1)) holes;
          emitBevelRings (true, ext, #exterior capPoly, zWall1, depth, 0);
          Vector.appi (fn (hi, h) =>
            emitBevelRings (true, h, Vector.sub (#holes capPoly, hi), zWall1, depth, 0)) holes;
          addCap (capPoly, 0.0, false);
          addCap (capPoly, depth, true)
        end
      else
        (addWall (ext, ext, 0.0, depth);
         Vector.app (fn h => addWall (h, h, 0.0, depth)) holes;
         addCap (normPoly, 0.0, false);
         addCap (normPoly, depth, true));
      Mesh.finishBuilder (SOME "extrude2d") b
    end

  fun revolve2d {profile, segments, angleRad, weldPoles} =
    let
      val nProf = Vector.length profile
      val () = checkMinInt ("profile length", nProf, 2)
      val () = checkMinInt ("segments", segments, 3)
      val () =
        if not (Real.isFinite angleRad) orelse Real.abs angleRad <= 1.0e~12 then
          MeshError.fail (MeshError.Degenerate, "PRIM_BAD_ANGLE",
            "angleRad must be finite and non-zero")
        else ()
      val fullRev = Real.abs (Real.abs angleRad - twoPi) <= 1.0e~6
      val effAngle = if angleRad < 0.0 then ~angleRad else angleRad
      val b = Mesh.newBuilder ()
      val poleEps = 1.0e~9
      val isPole = Vector.tabulate (nProf, fn j => Real.abs (#x (Vector.sub (profile, j))) <= poleEps)
      (* Compute 2D profile normals (outward right-hand normal of tangent along profile). *)
      val profNormals = Vector.tabulate (nProf, fn j =>
        let
          val pPrev = Vector.sub (profile, Int.max (0, j - 1))
          val pNext = Vector.sub (profile, Int.min (nProf - 1, j + 1))
          val dr = #x pNext - #x pPrev
          val dy = #y pNext - #y pPrev
          val v = Geom3d.normalize3 (Geom3d.vec3 (dy, ~dr, 0.0))
        in
          if Real.== (#dx v, 0.0) andalso Real.== (#dy v, 0.0) then (1.0, 0.0)
          else (#dx v, #dy v)
        end)
      val cols = segments + 1
      val grid = Array.array (nProf * cols, 0)
      fun fillGrid j =
        if j >= nProf then ()
        else
          let
            val pt = Vector.sub (profile, j)
            val r = #x pt
            val y = #y pt
            val (nr, ny) = Vector.sub (profNormals, j)
            val fv = Real.fromInt j / Real.fromInt (nProf - 1)
          in
            if weldPoles andalso Vector.sub (isPole, j) then
              let
                val vi = Mesh.addVertexFull b {
                  pos = Geom3d.pt3 (0.0, y, 0.0),
                  normal = SOME (Geom3d.normalize3 (Geom3d.vec3 (0.0, if ny >= 0.0 then 1.0 else ~1.0, 0.0))),
                  uv0 = SOME (Geom2d.pt (0.5, fv)),
                  color = NONE
                }
                fun setRow i = if i > segments then () else (Array.update (grid, j * cols + i, vi); setRow (i + 1))
              in
                setRow 0
              end
            else
              let
                fun fillCol i =
                  if i > segments then ()
                  else if fullRev andalso i = segments andalso weldPoles then
                    Array.update (grid, j * cols + i, Array.sub (grid, j * cols))
                  else
                    let
                      val fu = Real.fromInt i / Real.fromInt segments
                      val theta = effAngle * fu
                      val sx = Math.sin theta
                      val cz = Math.cos theta
                      val vi = Mesh.addVertexFull b {
                        pos = Geom3d.pt3 (r * sx, y, r * cz),
                        normal = SOME (Geom3d.normalize3 (Geom3d.vec3 (nr * sx, ny, nr * cz))),
                        uv0 = SOME (Geom2d.pt (fu, fv)),
                        color = NONE
                      }
                    in
                      Array.update (grid, j * cols + i, vi);
                      fillCol (i + 1)
                    end
              in
                fillCol 0
              end;
            fillGrid (j + 1)
          end
      val () = fillGrid 0
      fun emitTris (j, i) =
        if j >= nProf - 1 then ()
        else if i >= segments then emitTris (j + 1, 0)
        else
          let
            val p0 = Vector.sub (isPole, j)
            val p1 = Vector.sub (isPole, j + 1)
            val v00 = Array.sub (grid, j * cols + i)
            val v10 = Array.sub (grid, j * cols + i + 1)
            val v11 = Array.sub (grid, (j + 1) * cols + i + 1)
            val v01 = Array.sub (grid, (j + 1) * cols + i)
          in
            if p0 andalso p1 then ()
            else if p0 then Mesh.addTriangle (b, v00, v11, v01)
            else if p1 then Mesh.addTriangle (b, v00, v10, v01)
            else
              (Mesh.addTriangle (b, v00, v10, v11);
               Mesh.addTriangle (b, v00, v11, v01));
            emitTris (j, i + 1)
          end
    in
      emitTris (0, 0);
      Mesh.finishBuilder (SOME "revolve2d") b
    end

  fun sweepPolyline {profile, spine, closedSpine, frame, capped} =
    let
      val nProf = Vector.length profile
      val nSpine = Vector.length spine
      val () = checkMinInt ("profile length", nProf, 3)
      val () = checkMinInt ("spine length", nSpine, if closedSpine then 3 else 2)
      val profCCW = normalizeRing (true, profile)
      val tangents = Array.tabulate (nSpine, fn i =>
        let
          val raw =
            if closedSpine then
              Geom3d.diff3 (Vector.sub (spine, (i + 1) mod nSpine),
                            Vector.sub (spine, (i + nSpine - 1) mod nSpine))
            else if i = 0 then
              Geom3d.diff3 (Vector.sub (spine, 1), Vector.sub (spine, 0))
            else if i = nSpine - 1 then
              Geom3d.diff3 (Vector.sub (spine, nSpine - 1), Vector.sub (spine, nSpine - 2))
            else
              Geom3d.diff3 (Vector.sub (spine, i + 1), Vector.sub (spine, i - 1))
          val t = Geom3d.normalize3 raw
        in
          if Real.== (Geom3d.normSq3 t, 0.0) then Geom3d.unitZ else t
        end)
      fun initNormal (t : Geom3d.vec3) : Geom3d.vec3 =
        let
          val axis = if Real.abs (#dx t) < 0.9 then Geom3d.unitX else Geom3d.unitY
        in
          Geom3d.normalize3 (Geom3d.cross3 (t, axis))
        end
      fun transportNormal (tPrev : Geom3d.vec3, nPrev : Geom3d.vec3, tCur : Geom3d.vec3) : Geom3d.vec3 =
        let
          val rotAxis = Geom3d.cross3 (tPrev, tCur)
          val nRot =
            if Geom3d.normSq3 rotAxis <= 1.0e~24 then nPrev
            else
              let val q = Geom3d.quatFromAxisAngle (rotAxis, Geom3d.angle3 (tPrev, tCur))
              in Geom3d.quatRotateVec (q, nPrev) end
          val nOrtho = Geom3d.subVec3 (nRot, Geom3d.scale3 (Geom3d.dot3 (tCur, nRot), tCur))
        in
          if Geom3d.normSq3 nOrtho <= 1.0e~24 then initNormal tCur
          else Geom3d.normalize3 nOrtho
        end
      val frames = Array.array (nSpine, (Geom3d.unitZ, Geom3d.unitX, Geom3d.unitY))
      val () =
        case frame of
          BishopFrame =>
            let
              val t0 = Array.sub (tangents, 0)
              val n0 = initNormal t0
              val b0 = Geom3d.cross3 (t0, n0)
              val () = Array.update (frames, 0, (t0, n0, b0))
              fun step i =
                if i >= nSpine then ()
                else
                  let
                    val (tPrev, nPrev, _) = Array.sub (frames, i - 1)
                    val tCur = Array.sub (tangents, i)
                    val nCur = transportNormal (tPrev, nPrev, tCur)
                    val bCur = Geom3d.cross3 (tCur, nCur)
                  in
                    Array.update (frames, i, (tCur, nCur, bCur));
                    step (i + 1)
                  end
              val () = step 1
            in
              if closedSpine then
                let
                  val (tLast, nLast, _) = Array.sub (frames, nSpine - 1)
                  val nWrap = transportNormal (tLast, nLast, t0)
                  val cosTw = clamp (~1.0, 1.0, Geom3d.dot3 (nWrap, n0))
                  val sinTw = Geom3d.dot3 (t0, Geom3d.cross3 (nWrap, n0))
                  val totalTw = Math.atan2 (sinTw, cosTw)
                  fun untwist i =
                    if i >= nSpine then ()
                    else
                      let
                        val (ti, ni, _) = Array.sub (frames, i)
                        val ang = totalTw * (Real.fromInt i / Real.fromInt nSpine)
                        val q = Geom3d.quatFromAxisAngle (ti, ang)
                        val ni' = Geom3d.normalize3 (Geom3d.quatRotateVec (q, ni))
                        val bi' = Geom3d.cross3 (ti, ni')
                      in
                        Array.update (frames, i, (ti, ni', bi'));
                        untwist (i + 1)
                      end
                in
                  untwist 1
                end
              else ()
            end
        | FrenetFrame =>
            let
              fun step i =
                if i >= nSpine then ()
                else
                  let
                    val ti = Array.sub (tangents, i)
                    val kRaw =
                      if closedSpine then
                        Geom3d.subVec3 (Array.sub (tangents, (i + 1) mod nSpine),
                                        Array.sub (tangents, (i + nSpine - 1) mod nSpine))
                      else if i = 0 then
                        Geom3d.subVec3 (Array.sub (tangents, 1), ti)
                      else if i = nSpine - 1 then
                        Geom3d.subVec3 (ti, Array.sub (tangents, i - 1))
                      else
                        Geom3d.subVec3 (Array.sub (tangents, i + 1), Array.sub (tangents, i - 1))
                    val kOrtho = Geom3d.subVec3 (kRaw, Geom3d.scale3 (Geom3d.dot3 (ti, kRaw), ti))
                    val ni =
                      if Geom3d.normSq3 kOrtho > 1.0e~18 then Geom3d.normalize3 kOrtho
                      else if i = 0 then initNormal ti
                      else
                        let val (tPrev, nPrev, _) = Array.sub (frames, i - 1)
                        in transportNormal (tPrev, nPrev, ti) end
                    val bi = Geom3d.cross3 (ti, ni)
                  in
                    Array.update (frames, i, (ti, ni, bi));
                    step (i + 1)
                  end
            in
              step 0
            end

      val b = Mesh.newBuilder ()
      val segCount = if closedSpine then nSpine else nSpine - 1
      val ringPos = Array.tabulate (nSpine, fn i =>
        let
          val si = Vector.sub (spine, i)
          val (_, ni, bi) = Array.sub (frames, i)
        in
          Array.tabulate (nProf, fn j =>
            let val p = Vector.sub (profCCW, j)
            in
              Geom3d.add3 (si,
                Geom3d.addVec3 (Geom3d.scale3 (#x p, ni), Geom3d.scale3 (#y p, bi)))
            end)
        end)
      fun emitSegment s =
        if s >= segCount then ()
        else
          let
            val sNext = (s + 1) mod nSpine
            val r0 = Array.sub (ringPos, s)
            val r1 = Array.sub (ringPos, sNext)
            val v0 = Real.fromInt s / Real.fromInt segCount
            val v1 = Real.fromInt (s + 1) / Real.fromInt segCount
            fun emitEdge j =
              if j >= nProf then ()
              else
                let
                  val jNext = (j + 1) mod nProf
                  val p00 = Array.sub (r0, j)
                  val p10 = Array.sub (r0, jNext)
                  val p11 = Array.sub (r1, jNext)
                  val p01 = Array.sub (r1, j)
                  val e1 = Geom3d.normalize3 (Geom3d.diff3 (p10, p00))
                  val e2 = Geom3d.normalize3 (Geom3d.diff3 (p11, p00))
                  val faceN = Geom3d.normalize3 (Geom3d.cross3 (e1, e2))
                  val u0 = Real.fromInt j / Real.fromInt nProf
                  val u1 = Real.fromInt (j + 1) / Real.fromInt nProf
                  val i00 = Mesh.addVertexFull b {pos = p00, normal = SOME faceN, uv0 = SOME (Geom2d.pt (u0, v0)), color = NONE}
                  val i10 = Mesh.addVertexFull b {pos = p10, normal = SOME faceN, uv0 = SOME (Geom2d.pt (u1, v0)), color = NONE}
                  val i11 = Mesh.addVertexFull b {pos = p11, normal = SOME faceN, uv0 = SOME (Geom2d.pt (u1, v1)), color = NONE}
                  val i01 = Mesh.addVertexFull b {pos = p01, normal = SOME faceN, uv0 = SOME (Geom2d.pt (u0, v1)), color = NONE}
                in
                  Mesh.addTriangle (b, i00, i10, i11);
                  Mesh.addTriangle (b, i00, i11, i01);
                  emitEdge (j + 1)
                end
          in
            emitEdge 0;
            emitSegment (s + 1)
          end
      val () = emitSegment 0
      val () =
        if capped andalso not closedSpine then
          let
            val triRes = Geom2dMesh.triangulatePolygon {
              exterior = profCCW,
              holes = Vector.fromList []
            }
            val pts = #points triRes
            val tris = #triangles triRes
            fun addEndCap (si : int, flip : bool) =
              let
                val sPt = Vector.sub (spine, si)
                val (ti, ni, bi) = Array.sub (frames, si)
                val capN = if flip then Geom3d.negVec3 ti else ti
                val vMap = Array.tabulate (Vector.length pts, fn k =>
                  let val p = Vector.sub (pts, k)
                  in
                    Mesh.addVertexFull b {
                      pos = Geom3d.add3 (sPt,
                        Geom3d.addVec3 (Geom3d.scale3 (#x p, ni), Geom3d.scale3 (#y p, bi))),
                      normal = SOME capN,
                      uv0 = SOME p,
                      color = NONE
                    }
                  end)
              in
                Vector.app (fn (i0, i1, i2) =>
                  let
                    val a = Array.sub (vMap, i0)
                    val c0 = Array.sub (vMap, i1)
                    val c1 = Array.sub (vMap, i2)
                  in
                    if flip then Mesh.addTriangle (b, a, c1, c0)
                    else Mesh.addTriangle (b, a, c0, c1)
                  end) tris
              end
          in
            addEndCap (0, true);
            addEndCap (nSpine - 1, false)
          end
        else ()
    in
      Mesh.finishBuilder (SOME "sweepPolyline") b
    end
end
