(* Native 3D molecular, macromolecular, periodic crystal, and orbital rendering
   over Draw3d.

   Implements: CHEM_DRAW3D *)
structure ChemDraw3d :> CHEM_DRAW3D =
struct
  structure G3 = Geom3d

  datatype style3d =
      Wireframe
    | Licorice
    | BallAndStick
    | SpaceFillingCpk

  datatype bio_style =
      BackboneTrace
    | CartoonRibbon
    | LicoriceAndLigand

  val angToBohr : real = ChemQuantum.angToBohr
  val maxMeshVerts : int = 250000
  val maxMeshTris : int = 400000
  val maxWirePrims : int = 250000
  val maxViewportDimPt : real = 1000000.0

  fun isFinitePt3 ({x, y, z} : G3.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun isFiniteVec3 ({dx, dy, dz} : G3.vec3) : bool =
    Real.isFinite dx andalso Real.isFinite dy andalso Real.isFinite dz

  fun safeAtomicNum (z : int) : int =
    if z < 0 orelse z > ChemElement.maxAtomicNum then 0 else z

  fun safeCovRadius (z : int) : real =
    ChemElement.covalentRadius (safeAtomicNum z)

  fun safeVdwRadius (z : int) : real =
    ChemElement.vdwRadius (safeAtomicNum z)

  fun safeNormalize3 (v : G3.vec3, fallback : G3.vec3) : G3.vec3 =
    if not (isFiniteVec3 v) then fallback
    else
      let
        val u = G3.normalize3 v
      in
        if isFiniteVec3 u andalso G3.norm3 u > 1.0e~9 then u else fallback
      end

  fun viewportSize (vp : Geom2d.box) : real * real =
    let
      val w = #maxX vp - #minX vp
      val h = #maxY vp - #minY vp
    in
      (if Real.isFinite w andalso w >= 8.0 then Real.min (maxViewportDimPt, w) else 320.0,
       if Real.isFinite h andalso h >= 8.0 then Real.min (maxViewportDimPt, h) else 240.0)
    end

  fun isValidCamera (c : G3.camera) : bool =
    if not (isFinitePt3 (#eye c) andalso isFinitePt3 (#target c) andalso isFiniteVec3 (#up c)) then
      false
    else
      (let
         val vp = G3.viewProjMatrix c
       in
         isFinitePt3 (G3.transformPoint4 (vp, G3.origin3))
         andalso isFiniteVec3 (G3.transformVec4 (vp, G3.unitX))
         andalso isFiniteVec3 (G3.transformVec4 (vp, G3.unitY))
         andalso isFiniteVec3 (G3.transformVec4 (vp, G3.unitZ))
       end
       handle Domain => false)

  fun measureFiniteBounds3 (pts : G3.point3 list) : (G3.point3 * real) option =
    let
      fun firstFinite [] = NONE
        | firstFinite (p :: rest) =
            if isFinitePt3 p then SOME (p, rest) else firstFinite rest
    in
      case firstFinite pts of
        NONE => NONE
      | SOME (p0, rest) =>
          let
            fun loop ([], minX, minY, minZ, maxX, maxY, maxZ) =
                  let
                    val cx = 0.5 * minX + 0.5 * maxX
                    val cy = 0.5 * minY + 0.5 * maxY
                    val cz = 0.5 * minZ + 0.5 * maxZ
                    val hx = 0.5 * maxX - 0.5 * minX
                    val hy = 0.5 * maxY - 0.5 * minY
                    val hz = 0.5 * maxZ - 0.5 * minZ
                    val halfDiag = G3.norm3 (G3.vec3 (hx, hy, hz))
                  in
                    SOME (G3.pt3 (cx, cy, cz), halfDiag)
                  end
              | loop (p :: tl, minX, minY, minZ, maxX, maxY, maxZ) =
                  if isFinitePt3 p then
                    loop (tl,
                      Real.min (minX, #x p), Real.min (minY, #y p), Real.min (minZ, #z p),
                      Real.max (maxX, #x p), Real.max (maxY, #y p), Real.max (maxZ, #z p))
                  else
                    loop (tl, minX, minY, minZ, maxX, maxY, maxZ)
          in
            loop (rest, #x p0, #y p0, #z p0, #x p0, #y p0, #z p0)
          end
    end

  fun autoCameraEx (vp : Geom2d.box, pts : G3.point3 list,
                    minRadius : real, padRadius : real,
                    camOpt : G3.camera option) : G3.camera =
    case camOpt of
      SOME c =>
        if isValidCamera c then c
        else autoCameraEx (vp, pts, minRadius, padRadius, NONE)
    | NONE =>
        let
          val (w, h) = viewportSize vp
          val aspect = w / h
          val safePad = if Real.isFinite padRadius andalso padRadius > 0.0 then padRadius else 0.0
          val safeMin = if Real.isFinite minRadius andalso minRadius > 0.0 then minRadius else 1.0e~9
          val (target, radius) =
            case measureFiniteBounds3 pts of
              NONE => (G3.origin3, Real.max (1.5, safePad))
            | SOME (c, halfDiag) =>
                if not (Real.isFinite halfDiag) orelse halfDiag <= 1.0e~12 then
                  (c, Real.max (1.5, safePad))
                else
                  (c, Real.min (1.0e150, Real.max (safeMin, halfDiag + safePad)))
          val fovY = Math.pi / 4.5
          val tanHalfY = Math.tan (0.5 * fovY)
          val tanHalf = Real.min (tanHalfY, Real.max (0.1, aspect) * tanHalfY)
          val dist = Real.max (1.0e~8, (radius / tanHalf) * 1.25)
          val near = Real.max (dist * 0.05, dist - 1.8 * radius)
          val far = dist + 2.5 * radius
        in
          G3.orbitCamera {
            target = target,
            distance = dist,
            azimuthDeg = 35.0,
            elevationDeg = 22.0,
            projection = G3.Perspective {fovYRad = fovY, aspect = aspect, near = near, far = far}
          }
        end

  fun makeScene3d (vp : Geom2d.box, theme : ChemDrawTheme.t, cam : G3.camera, nodes : Draw3d.node3d list) : Draw3d.scene3d =
    let
      val (w, h) = viewportSize vp
    in
      {
        widthPt = w,
        heightPt = h,
        background = SOME (#background theme),
        camera = cam,
        lightDir = G3.normalize3 (G3.vec3 (0.45, 0.72, 0.55)),
        ambient = 0.28,
        root = case nodes of [] => Draw3d.Empty3d | [n] => n | _ => Draw3d.Group3d nodes
      }
    end

  (* ---- Procedural Icosphere Template (Outward Normals & CCW Winding) ---- *)

  type unit_mesh = {
    verts : G3.vec3 vector,
    tris : (int * int * int) vector
  }

  fun makeIcoTemplate (subdiv : int) : unit_mesh =
    let
      val t = 0.5 * (1.0 + Math.sqrt 5.0)
      fun nv (x, y, z) = G3.normalize3 (G3.vec3 (x, y, z))
      val baseVerts = [
        nv (~1.0,  t, 0.0), nv ( 1.0,  t, 0.0), nv (~1.0, ~t, 0.0), nv ( 1.0, ~t, 0.0),
        nv ( 0.0, ~1.0,  t), nv ( 0.0,  1.0,  t), nv ( 0.0, ~1.0, ~t), nv ( 0.0,  1.0, ~t),
        nv (  t,  0.0, ~1.0), nv (  t,  0.0,  1.0), nv ( ~t,  0.0, ~1.0), nv ( ~t,  0.0,  1.0)
      ]
      val baseTris = [
        (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11),
        (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
        (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9),
        (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)
      ]

      fun subdivideOnce (vs : G3.vec3 list, ts : (int * int * int) list) =
        let
          val vList = ref (List.rev vs)
          val nV = ref (List.length vs)
          val midCache = ref ([] : ((int * int) * int) list)
          fun getMid (a, b) =
            let
              val key = if a < b then (a, b) else (b, a)
            in
              case List.find (fn (k, _) => k = key) (!midCache) of
                SOME (_, idx) => idx
              | NONE =>
                  let
                    val va = List.nth (vs, a)
                    val vb = List.nth (vs, b)
                    val vm = G3.normalize3 (G3.addVec3 (va, vb))
                    val idx = !nV
                  in
                    vList := vm :: !vList;
                    nV := idx + 1;
                    midCache := (key, idx) :: !midCache;
                    idx
                  end
            end
          val newTris = List.concat (List.map (fn (a, b, c) =>
            let
              val ab = getMid (a, b)
              val bc = getMid (b, c)
              val ca = getMid (c, a)
            in
              [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
            end) ts)
        in
          (List.rev (!vList), newTris)
        end

      fun iter (0, pair) = pair
        | iter (k, pair) = iter (k - 1, subdivideOnce pair)

      val (vs, ts) = iter (subdiv, (baseVerts, baseTris))
    in
      {verts = Vector.fromList vs, tris = Vector.fromList ts}
    end

  val icoLo : unit_mesh = makeIcoTemplate 0
  val icoHi : unit_mesh = makeIcoTemplate 1

  (* ---- Mesh Accumulator (Combines Spheres & Cylinders with IntInf DoS Caps) ---- *)

  type mesh_acc = {
    verts : G3.point3 list ref,
    norms : G3.vec3 list ref,
    cols : Color.t list ref,
    tris : (int * int * int) list ref,
    vCount : int ref,
    tCount : int ref
  }

  fun newMeshAcc () : mesh_acc = {
    verts = ref [],
    norms = ref [],
    cols = ref [],
    tris = ref [],
    vCount = ref 0,
    tCount = ref 0
  }

  fun canAddMesh (acc : mesh_acc, addV : int, addT : int) : bool =
    let
      val nextV = IntInf.+ (IntInf.fromInt (!(#vCount acc)), IntInf.fromInt addV)
      val nextT = IntInf.+ (IntInf.fromInt (!(#tCount acc)), IntInf.fromInt addT)
    in
      IntInf.<= (nextV, IntInf.fromInt maxMeshVerts)
      andalso IntInf.<= (nextT, IntInf.fromInt maxMeshTris)
    end

  fun addSphere (acc : mesh_acc, tmpl : unit_mesh, center : G3.point3, radius : real, col : Color.t) : unit =
    if not (isFinitePt3 center) orelse not (Real.isFinite radius) orelse radius <= 1.0e~12 then ()
    else
      let
        val vs = #verts tmpl
        val ts = #tris tmpl
        val nv = Vector.length vs
        val nt = Vector.length ts
      in
        if not (canAddMesh (acc, nv, nt)) then ()
        else
          let
            val base = !(#vCount acc)
            fun pushV i =
              if i >= nv then ()
              else
                let
                  val n = Vector.sub (vs, i)
                  val p = G3.add3 (center, G3.scale3 (radius, n))
                in
                  #verts acc := p :: !(#verts acc);
                  #norms acc := n :: !(#norms acc);
                  #cols acc := col :: !(#cols acc);
                  pushV (i + 1)
                end
            fun pushT i =
              if i >= nt then ()
              else
                let val (a, b, c) = Vector.sub (ts, i)
                in
                  #tris acc := (base + a, base + b, base + c) :: !(#tris acc);
                  pushT (i + 1)
                end
          in
            pushV 0;
            pushT 0;
            #vCount acc := base + nv;
            #tCount acc := !(#tCount acc) + nt
          end
      end

  fun orthoBasis (wIn : G3.vec3) : G3.vec3 * G3.vec3 =
    let
      val w = safeNormalize3 (wIn, G3.unitZ)
      val refV = if Real.abs (#dx w) < 0.85 then G3.unitX else G3.unitY
      val u = safeNormalize3 (G3.cross3 (w, refV), G3.unitX)
      val v = safeNormalize3 (G3.cross3 (w, u), G3.unitY)
    in
      (u, v)
    end

  fun addCylinder (acc : mesh_acc, nSeg : int, p0 : G3.point3, p1 : G3.point3,
                   radius : real, col : Color.t) : unit =
    if nSeg < 3 orelse not (isFinitePt3 p0) orelse not (isFinitePt3 p1)
       orelse not (Real.isFinite radius) orelse radius <= 1.0e~9
    then ()
    else
      let
        val d = G3.diff3 (p1, p0)
        val len = G3.norm3 d
        val addV = 2 * nSeg
        val addT = 2 * nSeg
      in
        if not (Real.isFinite len) orelse len <= 1.0e~9
           orelse not (canAddMesh (acc, addV, addT))
        then ()
        else
          let
            val w = safeNormalize3 (d, G3.unitZ)
            val (u, v) = orthoBasis w
            val base = !(#vCount acc)
            val twoPi = 2.0 * Math.pi
            fun pushRing (k, pt) =
              if k >= nSeg then ()
              else
                let
                  val ang = twoPi * Real.fromInt k / Real.fromInt nSeg
                  val n = G3.addVec3 (G3.scale3 (Math.cos ang, u), G3.scale3 (Math.sin ang, v))
                  val pos = G3.add3 (pt, G3.scale3 (radius, n))
                in
                  #verts acc := pos :: !(#verts acc);
                  #norms acc := n :: !(#norms acc);
                  #cols acc := col :: !(#cols acc);
                  pushRing (k + 1, pt)
                end
            fun pushQuads k =
              if k >= nSeg then ()
              else
                let
                  val kNext = (k + 1) mod nSeg
                  val a0 = base + k
                  val a1 = base + kNext
                  val b0 = base + nSeg + k
                  val b1 = base + nSeg + kNext
                in
                  #tris acc := (a0, a1, b1) :: (a0, b1, b0) :: !(#tris acc);
                  pushQuads (k + 1)
                end
          in
            pushRing (0, p0);
            pushRing (0, p1);
            pushQuads 0;
            #vCount acc := base + addV;
            #tCount acc := !(#tCount acc) + addT
          end
      end

  fun addSplitCylinder (acc : mesh_acc, nSeg : int, p0 : G3.point3, p1 : G3.point3,
                        radius : real, col0 : Color.t, col1 : Color.t) : unit =
    if not (isFinitePt3 p0) orelse not (isFinitePt3 p1) then ()
    else if Color.approxEqual 1.0e~4 (col0, col1) then
      addCylinder (acc, nSeg, p0, p1, radius, col0)
    else
      let val mid = G3.lerp3 (p0, p1, 0.5)
      in
        addCylinder (acc, nSeg, p0, mid, radius, col0);
        addCylinder (acc, nSeg, mid, p1, radius, col1)
      end

  fun finishMesh (acc : mesh_acc, shading : Draw3d.shading, opacity : real) : Draw3d.node3d option =
    if !(#vCount acc) = 0 orelse !(#tCount acc) = 0 then NONE
    else
      SOME (Draw3d.Mesh3d {
        vertices = Vector.fromList (List.rev (!(#verts acc))),
        normals = SOME (Vector.fromList (List.rev (!(#norms acc)))),
        colors = Vector.fromList (List.rev (!(#cols acc))),
        triangles = Vector.fromList (List.rev (!(#tris acc))),
        shading = shading,
        opacity = opacity
      })

  (* ---- Bounded O(N) 3D Spatial Bond Perception ---- *)

  fun nextPow2Cap (n : int, cap : int) : int =
    let
      fun go p = if p >= n orelse p >= cap then p else go (p * 2)
    in
      go 16
    end

  fun hashVoxel3 (ix : int, iy : int, iz : int, mask : Word32.word) : int =
    let
      val wx = Word32.fromInt ix
      val wy = Word32.fromInt iy
      val wz = Word32.fromInt iz
      val h1 = Word32.xorb (Word32.* (wx, 0wx9e3779b1), Word32.* (wy, 0wx85ebca77))
      val h2 = Word32.xorb (h1, Word32.* (wz, 0wxc2b2ae3d))
      val h3 = Word32.xorb (h2, Word32.>> (h2, 0w16))
    in
      Word32.toInt (Word32.andb (h3, mask))
    end

  fun perceiveSpatialBonds (coords : G3.point3 vector, n : int,
                            minDist : real, maxCutoff : real,
                            maxPairDist : int * int -> real,
                            maxBonds : int) : (int * int) list =
    if n < 2 orelse not (Real.isFinite maxCutoff) orelse maxCutoff <= 1.0e~9 orelse maxBonds <= 0 then
      []
    else
      let
        fun collectFinite (i, acc) =
          if i >= n then List.rev acc
          else
            let val p = Vector.sub (coords, i)
            in
              if isFinitePt3 p then collectFinite (i + 1, (i, p) :: acc)
              else collectFinite (i + 1, acc)
            end
        val finList = collectFinite (0, [])
        val nFin = List.length finList
      in
        if nFin < 2 then []
        else
          let
            val cen =
              case measureFiniteBounds3 (List.map #2 finList) of
                SOME (c, _) => c
              | NONE => G3.origin3
            val invCell = 1.0 / maxCutoff
            val tableSize = nextPow2Cap (Int.min (32768, nFin) * 2, 65536)
            val mask = Word32.fromInt (tableSize - 1)
            val buckets : (int * int * int * int) list array = Array.array (tableSize, [])
            val maxPerVoxel = 32
            val placed = ref ([] : (int * int * int * int) list)

            fun countVoxel (ix, iy, iz, []) = 0
              | countVoxel (ix, iy, iz, (bx, by, bz, _) :: tl) =
                  (if bx = ix andalso by = iy andalso bz = iz then 1 else 0)
                  + countVoxel (ix, iy, iz, tl)

            val () = List.app (fn (idx, p) =>
              let
                val fx = (#x p - #x cen) * invCell
                val fy = (#y p - #y cen) * invCell
                val fz = (#z p - #z cen) * invCell
              in
                if Real.isFinite fx andalso Real.isFinite fy andalso Real.isFinite fz
                   andalso Real.abs fx <= 1.0e8 andalso Real.abs fy <= 1.0e8 andalso Real.abs fz <= 1.0e8
                then
                  let
                    val ix = Real.floor fx
                    val iy = Real.floor fy
                    val iz = Real.floor fz
                    val h = hashVoxel3 (ix, iy, iz, mask)
                    val cur = Array.sub (buckets, h)
                  in
                    if countVoxel (ix, iy, iz, cur) < maxPerVoxel then (
                      Array.update (buckets, h, (ix, iy, iz, idx) :: cur);
                      placed := (idx, ix, iy, iz) :: !placed
                    ) else ()
                  end
                else ()
              end) finList

            val out = ref ([] : (int * int) list)
            val outCnt = ref 0

            fun scanPlaced [] = ()
              | scanPlaced ((i, ix, iy, iz) :: rest) =
                  if !outCnt >= maxBonds then ()
                  else
                    let
                      val pi = Vector.sub (coords, i)
                      fun scanBucket (jx, jy, jz, []) = ()
                        | scanBucket (jx, jy, jz, (bx, by, bz, j) :: tl) =
                            if !outCnt >= maxBonds then ()
                            else (
                              if j > i andalso bx = jx andalso by = jy andalso bz = jz then
                                let
                                  val maxD = maxPairDist (i, j)
                                in
                                  if Real.isFinite maxD andalso maxD >= minDist then
                                    let val d = G3.dist3 (pi, Vector.sub (coords, j))
                                    in
                                      if Real.isFinite d andalso d >= minDist andalso d <= maxD then (
                                        out := (i, j) :: !out;
                                        outCnt := !outCnt + 1
                                      ) else ()
                                    end
                                  else ()
                                end
                              else ();
                              scanBucket (jx, jy, jz, tl)
                            )
                      fun loopZ (ox, oy, oz) =
                        if oz > 1 orelse !outCnt >= maxBonds then ()
                        else
                          let
                            val jx = ix + ox
                            val jy = iy + oy
                            val jz = iz + oz
                            val h = hashVoxel3 (jx, jy, jz, mask)
                          in
                            scanBucket (jx, jy, jz, Array.sub (buckets, h));
                            loopZ (ox, oy, oz + 1)
                          end
                      fun loopY (ox, oy) =
                        if oy > 1 orelse !outCnt >= maxBonds then ()
                        else (loopZ (ox, oy, ~1); loopY (ox, oy + 1))
                      fun loopX ox =
                        if ox > 1 orelse !outCnt >= maxBonds then ()
                        else (loopY (ox, ~1); loopX (ox + 1))
                    in
                      loopX ~1;
                      scanPlaced rest
                    end
          in
            scanPlaced (List.rev (!placed));
            List.rev (!out)
          end
      end

  (* ---- Shared Atoms + Bonds Renderer for style3d ---- *)

  fun styleCameraPadding (style : style3d, atomZs : int vector, coords : G3.point3 vector) : real * real =
    let
      val n = Int.min (Vector.length coords, Vector.length atomZs)
      fun maxAtomR (f : int -> real) =
        let
          fun loop (i, acc) =
            if i >= n then acc
            else if isFinitePt3 (Vector.sub (coords, i)) then
              loop (i + 1, Real.max (acc, f (Vector.sub (atomZs, i))))
            else loop (i + 1, acc)
        in
          loop (0, 0.0)
        end
    in
      case style of
        Wireframe => (1.0e~9, 0.0)
      | Licorice => (0.5, 0.25)
      | BallAndStick => (0.8, Real.max (0.25, maxAtomR (fn z => Real.max (0.22, 0.34 * safeCovRadius z))))
      | SpaceFillingCpk => (1.2, Real.max (0.6, maxAtomR (fn z => Real.max (0.6, safeVdwRadius z))))
    end

  fun renderAtomsAndBonds (style : style3d, theme : ChemDrawTheme.t,
                           atomZs : int vector, coords : G3.point3 vector,
                           bonds : (int * int * ChemMol.bond_order) list)
                          : Draw3d.node3d list =
    let
      val n = Int.min (Vector.length coords, Vector.length atomZs)
    in
      if n = 0 then []
      else
        let
          val m = List.length bonds
          val useLo = n > 80 orelse m > 100
          val tmpl = if useLo then icoLo else icoHi
          val nSeg = if useLo then 6 else 10
          val acc = newMeshAcc ()
          val lines = ref ([] : Draw3d.node3d list)
          val lineCount = ref 0
          val ptsFallback = ref ([] : (G3.point3 * Color.t * real) list)
          val ptsCount = ref 0

          fun atomCol i = ChemDrawTheme.elementColor theme (Vector.sub (atomZs, i))

          (* Pre-check tessellation size in IntInf to degrade extreme structures gracefully *)
          val nInf = IntInf.fromInt n
          val mInf = IntInf.fromInt m
          val maxVInf = IntInf.fromInt maxMeshVerts
          val maxTInf = IntInf.fromInt maxMeshTris
          val degradeMesh =
            case style of
              Wireframe => false
            | SpaceFillingCpk =>
                IntInf.> (IntInf.* (IntInf.fromInt 12, nInf), maxVInf)
                orelse IntInf.> (IntInf.* (IntInf.fromInt 20, nInf), maxTInf)
            | Licorice =>
                let
                  val estV = IntInf.+ (IntInf.* (IntInf.fromInt 12, nInf), IntInf.* (IntInf.fromInt 24, mInf))
                  val estT = IntInf.+ (IntInf.* (IntInf.fromInt 20, nInf), IntInf.* (IntInf.fromInt 24, mInf))
                in
                  IntInf.> (estV, maxVInf) orelse IntInf.> (estT, maxTInf)
                end
            | BallAndStick =>
                let
                  val estV = IntInf.+ (IntInf.* (IntInf.fromInt 12, nInf), IntInf.* (IntInf.fromInt 48, mInf))
                  val estT = IntInf.+ (IntInf.* (IntInf.fromInt 20, nInf), IntInf.* (IntInf.fromInt 48, mInf))
                in
                  IntInf.> (estV, maxVInf) orelse IntInf.> (estT, maxTInf)
                end

          fun renderWireframe () =
            let
              val hasBond = Array.array (n, false)
              val () = List.app (fn (u, v, _) =>
                if !lineCount >= maxWirePrims
                   orelse u < 0 orelse u >= n orelse v < 0 orelse v >= n orelse u = v
                then ()
                else
                  let
                    val p0 = Vector.sub (coords, u)
                    val p1 = Vector.sub (coords, v)
                  in
                    if not (isFinitePt3 p0) orelse not (isFinitePt3 p1) then ()
                    else
                      let
                        val mid = G3.lerp3 (p0, p1, 0.5)
                        val c0 = atomCol u
                        val c1 = atomCol v
                      in
                        Array.update (hasBond, u, true);
                        Array.update (hasBond, v, true);
                        if Color.approxEqual 1.0e~4 (c0, c1) then (
                          lines := Draw3d.Polyline3d {
                            points = Vector.fromList [p0, p1],
                            color = c0, widthPt = 1.6, dash = []
                          } :: !lines;
                          lineCount := !lineCount + 1
                        ) else (
                          lines := Draw3d.Polyline3d {
                            points = Vector.fromList [p0, mid],
                            color = c0, widthPt = 1.6, dash = []
                          } :: !lines;
                          lines := Draw3d.Polyline3d {
                            points = Vector.fromList [mid, p1],
                            color = c1, widthPt = 1.6, dash = []
                          } :: !lines;
                          lineCount := !lineCount + 2
                        )
                      end
                  end) bonds
              fun addLoners i =
                if i >= n orelse !ptsCount >= maxWirePrims then ()
                else (
                  if not (Array.sub (hasBond, i)) then
                    let val p = Vector.sub (coords, i)
                    in
                      if isFinitePt3 p then (
                        ptsFallback := (p, atomCol i, 2.5) :: !ptsFallback;
                        ptsCount := !ptsCount + 1
                      ) else ()
                    end
                  else ();
                  addLoners (i + 1)
                )
            in
              addLoners 0
            end

          fun renderPointsOnly () =
            let
              fun lp i =
                if i >= n orelse !ptsCount >= maxWirePrims then ()
                else
                  let val p = Vector.sub (coords, i)
                  in
                    if isFinitePt3 p then (
                      ptsFallback := (p, atomCol i, 3.5) :: !ptsFallback;
                      ptsCount := !ptsCount + 1
                    ) else ();
                    lp (i + 1)
                  end
            in
              lp 0
            end

          val () =
            if degradeMesh then
              (case style of
                 SpaceFillingCpk => renderPointsOnly ()
               | _ => renderWireframe ())
            else
              case style of
                Wireframe => renderWireframe ()
              | Licorice =>
                  let
                    val r = 0.16
                    fun addAtoms i =
                      if i >= n then ()
                      else (
                        addSphere (acc, tmpl, Vector.sub (coords, i), r, atomCol i);
                        addAtoms (i + 1)
                      )
                  in
                    addAtoms 0;
                    List.app (fn (u, v, _) =>
                      if u >= 0 andalso u < n andalso v >= 0 andalso v < n andalso u <> v then
                        addSplitCylinder (acc, nSeg,
                          Vector.sub (coords, u), Vector.sub (coords, v),
                          r, atomCol u, atomCol v)
                      else ()) bonds
                  end
              | BallAndStick =>
                  let
                    fun addAtoms i =
                      if i >= n then ()
                      else
                        let
                          val z = Vector.sub (atomZs, i)
                          val r = Real.max (0.22, 0.34 * safeCovRadius z)
                        in
                          addSphere (acc, tmpl, Vector.sub (coords, i), r, atomCol i);
                          addAtoms (i + 1)
                        end
                  in
                    addAtoms 0;
                    List.app (fn (u, v, ord) =>
                      if u < 0 orelse u >= n orelse v < 0 orelse v >= n orelse u = v then ()
                      else
                        let
                          val p0 = Vector.sub (coords, u)
                          val p1 = Vector.sub (coords, v)
                        in
                          if not (isFinitePt3 p0) orelse not (isFinitePt3 p1) then ()
                          else
                            let
                              val c0 = atomCol u
                              val c1 = atomCol v
                            in
                              case ord of
                                ChemMol.Double =>
                                  let
                                    val d = G3.diff3 (p1, p0)
                                    val w = safeNormalize3 (d, G3.unitX)
                                    val (perp, _) = orthoBasis w
                                    val off = G3.scale3 (0.085, perp)
                                  in
                                    addSplitCylinder (acc, nSeg, G3.add3 (p0, off), G3.add3 (p1, off), 0.065, c0, c1);
                                    addSplitCylinder (acc, nSeg, G3.sub3 (p0, off), G3.sub3 (p1, off), 0.065, c0, c1)
                                  end
                              | ChemMol.Triple =>
                                  let
                                    val d = G3.diff3 (p1, p0)
                                    val w = safeNormalize3 (d, G3.unitX)
                                    val (perp, _) = orthoBasis w
                                    val off = G3.scale3 (0.12, perp)
                                  in
                                    addSplitCylinder (acc, nSeg, p0, p1, 0.06, c0, c1);
                                    addSplitCylinder (acc, nSeg, G3.add3 (p0, off), G3.add3 (p1, off), 0.055, c0, c1);
                                    addSplitCylinder (acc, nSeg, G3.sub3 (p0, off), G3.sub3 (p1, off), 0.055, c0, c1)
                                  end
                              | _ =>
                                  addSplitCylinder (acc, nSeg, p0, p1, 0.10, c0, c1)
                            end
                        end) bonds
                  end
              | SpaceFillingCpk =>
                  let
                    fun addAtoms i =
                      if i >= n then ()
                      else
                        let
                          val z = Vector.sub (atomZs, i)
                          val r = Real.max (0.6, safeVdwRadius z)
                        in
                          addSphere (acc, tmpl, Vector.sub (coords, i), r, atomCol i);
                          addAtoms (i + 1)
                        end
                  in
                    addAtoms 0
                  end

          val meshOpt = finishMesh (acc, Draw3d.HemisphereSmooth, 1.0)
          val ptsNode =
            if List.null (!ptsFallback) then []
            else [Draw3d.Points3d {points = Vector.fromList (List.rev (!ptsFallback))}]
        in
          (case meshOpt of SOME m => [m] | NONE => []) @ List.rev (!lines) @ ptsNode
        end
    end

  (* ---- Public: molToScene3d ---- *)

  fun fallbackCircleCoords2 (n : int) : Geom2d.point vector =
    if n <= 0 then Vector.fromList []
    else if n = 1 then Vector.fromList [Geom2d.origin]
    else
      let
        val fnR = Real.fromInt n
        val r = Real.max (1.5, 1.5 / (2.0 * Math.sin (Math.pi / fnR)))
        val step = 2.0 * Math.pi / fnR
      in
        Vector.tabulate (n, fn i =>
          let val ang = Real.fromInt i * step
          in Geom2d.pt (r * Math.cos ang, r * Math.sin ang) end)
      end

  fun pickCoordsForMol (mol : ChemMol.t, confId : int) : G3.point3 vector =
    let
      val n = ChemMol.atomCount mol
    in
      if n = 0 then Vector.fromList []
      else
        let
          val confs = ChemMol.conformers mol
          val chosen =
            case List.find (fn c => #id c = confId) confs of
              SOME c => SOME c
            | NONE =>
                (case List.find (fn c => #is3d c) confs of
                   SOME c => SOME c
                 | NONE =>
                     (case confs of c :: _ => SOME c | [] => NONE))
        in
          case chosen of
            SOME c => #coords c
          | NONE =>
              let
                val pts2 =
                  (ChemCoord2d.compute2dCoords mol
                   handle ChemError.Error _ => fallbackCircleCoords2 n
                        | Overflow => fallbackCircleCoords2 n)
              in
                Vector.map (fn p => G3.pt3 (#x p, #y p, 0.0)) pts2
              end
        end
    end

  fun molToScene3d {style : style3d, theme : ChemDrawTheme.t, confId : int,
                    camera : G3.camera option, viewport : Geom2d.box}
                   (mol : ChemMol.t) : Draw3d.scene3d =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val coords = pickCoordsForMol (mol, confId)
      val atomZs = Vector.tabulate (n, fn i => #atomicNum (ChemMol.atom (mol, i)))
      val bonds = List.tabulate (m, fn b =>
        let val bd = ChemMol.bond (mol, b)
        in (#src bd, #dst bd, #order bd) end)
      val nodes = renderAtomsAndBonds (style, theme, atomZs, coords, bonds)
      val (minR, padR) = styleCameraPadding (style, atomZs, coords)
      val cam = autoCameraEx (viewport, List.tabulate (n, fn i => Vector.sub (coords, i)), minR, padR, camera)
    in
      makeScene3d (viewport, theme, cam, nodes)
    end

  (* ---- Public: bioToScene3d ---- *)

  fun secStructColor (ss : ChemBio.sec_struct) : Color.t =
    case ss of
      ChemBio.HelixAlpha => Color.fromRgb8 (220, 50, 95)
    | ChemBio.Helix310 => Color.fromRgb8 (235, 95, 130)
    | ChemBio.HelixPi => Color.fromRgb8 (170, 60, 180)
    | ChemBio.StrandBeta => Color.fromRgb8 (235, 185, 45)
    | ChemBio.Turn => Color.fromRgb8 (55, 175, 185)
    | ChemBio.Bend => Color.fromRgb8 (95, 155, 215)
    | ChemBio.Coil => Color.fromRgb8 (125, 145, 170)

  fun trimStr (s : string) : string =
    Substring.string (Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s)))

  fun findBackboneAtom (res : ChemBio.residue) : ChemBio.bio_atom option =
    let
      val atoms = #atoms res
      val n = Vector.length atoms
      fun findName target i =
        if i >= n then NONE
        else
          let val a = Vector.sub (atoms, i)
          in if trimStr (#name a) = target then SOME a else findName target (i + 1) end
    in
      case findName "CA" 0 of
        SOME a => SOME a
      | NONE =>
          (case findName "P" 0 of
             SOME a => SOME a
           | NONE => if n > 0 then SOME (Vector.sub (atoms, 0)) else NONE)
    end

  fun catmullRomPt (p0 : G3.point3, p1 : G3.point3, p2 : G3.point3, p3 : G3.point3, t : real) : G3.point3 =
    let
      val t2 = t * t
      val t3 = t2 * t
      fun eval c0 c1 c2 c3 =
        0.5 * ((2.0 * c1)
               + (~c0 + c2) * t
               + (2.0 * c0 - 5.0 * c1 + 4.0 * c2 - c3) * t2
               + (~c0 + 3.0 * c1 - 3.0 * c2 + c3) * t3)
    in
      G3.pt3 (eval (#x p0) (#x p1) (#x p2) (#x p3),
              eval (#y p0) (#y p1) (#y p2) (#y p3),
              eval (#z p0) (#z p1) (#z p2) (#z p3))
    end

  fun addRibbonChain (acc : mesh_acc, guides : (G3.point3 * ChemBio.sec_struct) list) : unit =
    let
      val k = List.length guides
    in
      if k < 2 then ()
      else
        let
          val subPerSeg = if k <= 2000 then 4 else if k <= 10000 then 2 else 1
          val nsInf = IntInf.+ (IntInf.* (IntInf.fromInt (k - 1), IntInf.fromInt subPerSeg), IntInf.fromInt 1)
          val addVInf = IntInf.* (IntInf.fromInt 4, nsInf)
          val addTInf = IntInf.* (IntInf.fromInt 8, IntInf.- (nsInf, IntInf.fromInt 1))
          val fitsBudget =
            IntInf.<= (IntInf.+ (IntInf.fromInt (!(#vCount acc)), addVInf), IntInf.fromInt maxMeshVerts)
            andalso IntInf.<= (IntInf.+ (IntInf.fromInt (!(#tCount acc)), addTInf), IntInf.fromInt maxMeshTris)
        in
          if not fitsBudget then ()
          else
            let
              val gVec = Vector.fromList guides
              fun ptAt idx =
                let val clamped = Int.max (0, Int.min (k - 1, idx))
                in #1 (Vector.sub (gVec, clamped)) end
              val samples = ref ([] : (G3.point3 * ChemBio.sec_struct) list)
              fun sampleSeg i =
                if i >= k - 1 then ()
                else
                  let
                    val p0 = ptAt (i - 1)
                    val p1 = ptAt i
                    val p2 = ptAt (i + 1)
                    val p3 = ptAt (i + 2)
                    val (_, ss1) = Vector.sub (gVec, i)
                    val (_, ss2) = Vector.sub (gVec, i + 1)
                    fun step s =
                      if s >= subPerSeg then ()
                      else
                        let
                          val t = Real.fromInt s / Real.fromInt subPerSeg
                          val ss = if t < 0.5 then ss1 else ss2
                          val cr = catmullRomPt (p0, p1, p2, p3, t)
                          val ptUse = if isFinitePt3 cr then cr else G3.lerp3 (p1, p2, t)
                        in
                          samples := (ptUse, ss) :: !samples;
                          step (s + 1)
                        end
                  in
                    step 0;
                    sampleSeg (i + 1)
                  end
              val () = sampleSeg 0
              val () = samples := Vector.sub (gVec, k - 1) :: !samples
              val sVec = Vector.fromList (List.rev (!samples))
              val ns = Vector.length sVec
              val addV = 4 * ns
              val addT = 8 * (ns - 1)
            in
              if ns < 2 orelse not (canAddMesh (acc, addV, addT)) then ()
              else
                let
                  fun dimsForSs ss =
                    case ss of
                      ChemBio.HelixAlpha => (0.65, 0.14)
                    | ChemBio.Helix310 => (0.55, 0.13)
                    | ChemBio.HelixPi => (0.65, 0.14)
                    | ChemBio.StrandBeta => (0.58, 0.12)
                    | ChemBio.Turn => (0.24, 0.14)
                    | ChemBio.Bend => (0.22, 0.14)
                    | ChemBio.Coil => (0.20, 0.14)

                  (* Parallel-transport frame along the spline *)
                  val base = !(#vCount acc)
                  val prevN = ref G3.unitX
                  fun emitFrames i =
                    if i >= ns then ()
                    else
                      let
                        val (pos, ss) = Vector.sub (sVec, i)
                        val pPrev = #1 (Vector.sub (sVec, Int.max (0, i - 1)))
                        val pNext = #1 (Vector.sub (sVec, Int.min (ns - 1, i + 1)))
                        val tang = safeNormalize3 (G3.diff3 (pNext, pPrev), G3.unitZ)
                        val nInit =
                          if i = 0 then #1 (orthoBasis tang)
                          else
                            let
                              val proj = G3.subVec3 (!prevN, G3.scale3 (G3.dot3 (!prevN, tang), tang))
                            in
                              if isFiniteVec3 proj andalso G3.norm3 proj > 1.0e~6 then
                                safeNormalize3 (proj, #1 (orthoBasis tang))
                              else #1 (orthoBasis tang)
                            end
                        val () = prevN := nInit
                        val binorm = safeNormalize3 (G3.cross3 (tang, nInit), #2 (orthoBasis tang))
                        val (hw, ht) = dimsForSs ss
                        val col = secStructColor ss
                        (* 4-corner cross section with outward normals *)
                        val offW = G3.scale3 (hw, nInit)
                        val offT = G3.scale3 (ht, binorm)
                        val c0 = G3.add3 (pos, G3.addVec3 (offW, offT))
                        val c1 = G3.add3 (pos, G3.subVec3 (offT, offW))
                        val c2 = G3.add3 (pos, G3.subVec3 (G3.negVec3 offW, offT))
                        val c3 = G3.add3 (pos, G3.subVec3 (offW, offT))
                        val n0 = safeNormalize3 (G3.addVec3 (nInit, binorm), nInit)
                        val n1 = safeNormalize3 (G3.subVec3 (binorm, nInit), binorm)
                        val n2 = G3.negVec3 n0
                        val n3 = G3.negVec3 n1
                      in
                        #verts acc := c3 :: c2 :: c1 :: c0 :: !(#verts acc);
                        #norms acc := n3 :: n2 :: n1 :: n0 :: !(#norms acc);
                        #cols acc := col :: col :: col :: col :: !(#cols acc);
                        emitFrames (i + 1)
                      end

                  fun connectFrames i =
                    if i >= ns - 1 then ()
                    else
                      let
                        val b0 = base + 4 * i
                        val b1 = base + 4 * (i + 1)
                        fun face side =
                          let
                            val nextS = (side + 1) mod 4
                            val v00 = b0 + side
                            val v01 = b0 + nextS
                            val v10 = b1 + side
                            val v11 = b1 + nextS
                          in
                            #tris acc := (v00, v01, v11) :: (v00, v11, v10) :: !(#tris acc)
                          end
                      in
                        face 0; face 1; face 2; face 3;
                        connectFrames (i + 1)
                      end
                in
                  emitFrames 0;
                  connectFrames 0;
                  #vCount acc := base + addV;
                  #tCount acc := !(#tCount acc) + addT
                end
            end
        end
    end

  fun perceiveBioBonds (atoms : ChemBio.bio_atom vector, conect : (int * int) list) : (int * int * ChemMol.bond_order) list =
    let
      val n = Vector.length atoms
    in
      if n < 2 then []
      else
        let
          val adj : IntSet.set array = Array.array (n, IntSet.empty)
          val res = ref ([] : (int * int * ChemMol.bond_order) list)
          val cnt = ref 0
          fun addPair (u, v) =
            if !cnt >= maxWirePrims orelse u = v orelse u < 0 orelse v < 0 orelse u >= n orelse v >= n then ()
            else
              let
                val (a, b) = if u < v then (u, v) else (v, u)
                val sA = Array.sub (adj, a)
              in
                if IntSet.member (sA, b) then ()
                else (
                  Array.update (adj, a, IntSet.add (sA, b));
                  res := (a, b, ChemMol.Single) :: !res;
                  cnt := !cnt + 1
                )
              end
          (* O(N) serial -> local index hash table *)
          val serialTbl : int IntTable.table = IntTable.new (Int.max (16, Int.min (32768, n) * 2))
          fun fillSerial i =
            if i >= n then ()
            else (
              IntTable.insert (serialTbl, #serial (Vector.sub (atoms, i)), i);
              fillSerial (i + 1)
            )
          val () = fillSerial 0
          val () = List.app (fn (s1, s2) =>
            case (IntTable.find (serialTbl, s1), IntTable.find (serialTbl, s2)) of
              (SOME i1, SOME i2) => addPair (i1, i2)
            | _ => ()) conect

          val coords = Vector.map #pos atoms
          val covR = Vector.tabulate (n, fn i => safeCovRadius (#atomicNum (Vector.sub (atoms, i))))
          val spatialPairs =
            perceiveSpatialBonds (coords, n, 0.4, 2.4,
              fn (i, j) =>
                let
                  val zi = #atomicNum (Vector.sub (atoms, i))
                  val zj = #atomicNum (Vector.sub (atoms, j))
                in
                  if zi = 1 andalso zj = 1 then ~1.0
                  else Real.min (2.4, Vector.sub (covR, i) + Vector.sub (covR, j) + 0.45)
                end,
              Int.max (0, maxWirePrims - !cnt))
          val () = List.app addPair spatialPairs
        in
          List.rev (!res)
        end
    end

  fun bioToScene3d {style : bio_style, theme : ChemDrawTheme.t, modelIndex : int,
                    camera : G3.camera option, viewport : Geom2d.box}
                   (st : ChemBio.structure_bio) : Draw3d.scene3d =
    let
      val nModels = Vector.length (#models st)
    in
      if nModels = 0 then
        makeScene3d (viewport, theme, autoCameraEx (viewport, [], 1.5, 0.5, camera), [])
      else
        let
          val mIdx = Int.max (0, Int.min (nModels - 1, modelIndex))
          val mdl = Vector.sub (#models st, mIdx)
          val nChains = Vector.length (#chains mdl)
          val allPts = ref ([] : G3.point3 list)
          val nodes = ref ([] : Draw3d.node3d list)
          val segCount = ref 0
          val singlePts = ref ([] : (G3.point3 * Color.t * real) list)
          val ribbonAcc = newMeshAcc ()
          val hetAtoms = ref ([] : ChemBio.bio_atom list)

          fun processChain ci =
            if ci >= nChains then ()
            else
              let
                val ch = Vector.sub (#chains mdl, ci)
                val nRes = Vector.length (#residues ch)
                (* Split backbone residues into contiguous finite coordinate runs *)
                val runsRev = ref ([] : (G3.point3 * ChemBio.sec_struct) list list)
                val curRunRev = ref ([] : (G3.point3 * ChemBio.sec_struct) list)
                fun flushRun () =
                  if List.null (!curRunRev) then ()
                  else (
                    runsRev := List.rev (!curRunRev) :: !runsRev;
                    curRunRev := []
                  )
                fun scanRes ri =
                  if ri >= nRes then ()
                  else
                    let val res = Vector.sub (#residues ch, ri)
                    in
                      if #isHet res then
                        if trimStr (#name res) <> "HOH" then
                          Vector.app (fn a =>
                            if isFinitePt3 (#pos a) then (
                              hetAtoms := a :: !hetAtoms;
                              if style <> BackboneTrace then
                                allPts := #pos a :: !allPts
                              else ()
                            ) else ()) (#atoms res)
                        else ()
                      else
                        (case findBackboneAtom res of
                           SOME ba =>
                             if isFinitePt3 (#pos ba) then (
                               curRunRev := (#pos ba, #secStruct res) :: !curRunRev;
                               allPts := #pos ba :: !allPts
                             ) else flushRun ()
                         | NONE => flushRun ());
                      scanRes (ri + 1)
                    end
                val () = scanRes 0
                val () = flushRun ()
                val runs = List.rev (!runsRev)
                fun emitTraceRun (wPt : real) gList =
                  case gList of
                    [] => ()
                  | [(p0, ss0)] =>
                      singlePts := (p0, secStructColor ss0, wPt * 1.4) :: !singlePts
                  | _ =>
                      let
                        fun emitSegs [] = ()
                          | emitSegs [_] = ()
                          | emitSegs ((p0, ss0) :: (rest as (p1, _) :: _)) =
                              if !segCount >= maxWirePrims then ()
                              else (
                                nodes := Draw3d.Polyline3d {
                                  points = Vector.fromList [p0, p1],
                                  color = secStructColor ss0,
                                  widthPt = wPt,
                                  dash = []
                                } :: !nodes;
                                segCount := !segCount + 1;
                                emitSegs rest
                              )
                      in
                        emitSegs gList
                      end
                val () =
                  case style of
                    BackboneTrace => List.app (emitTraceRun 2.0) runs
                  | CartoonRibbon =>
                      List.app (fn gList =>
                        case gList of
                          [] => ()
                        | [(p0, ss0)] => addSphere (ribbonAcc, icoLo, p0, 0.35, secStructColor ss0)
                        | _ => addRibbonChain (ribbonAcc, gList)) runs
                  | LicoriceAndLigand => List.app (emitTraceRun 1.6) runs
              in
                processChain (ci + 1)
              end

          val () = processChain 0
          val () =
            case finishMesh (ribbonAcc, Draw3d.HemisphereSmooth, 1.0) of
              SOME m => nodes := m :: !nodes
            | NONE => ()
          val () =
            if List.null (!singlePts) then ()
            else nodes := Draw3d.Points3d {points = Vector.fromList (List.rev (!singlePts))} :: !nodes

          val () =
            if not (List.null (!hetAtoms)) andalso style <> BackboneTrace then
              let
                val hVec = Vector.fromList (List.rev (!hetAtoms))
                val zs = Vector.map #atomicNum hVec
                val coords = Vector.map #pos hVec
                val bonds = perceiveBioBonds (hVec, #conect st)
                val ligStyle = case style of LicoriceAndLigand => Licorice | _ => BallAndStick
                val ligNodes = renderAtomsAndBonds (ligStyle, theme, zs, coords, bonds)
              in
                nodes := ligNodes @ !nodes
              end
            else ()

          val padR = case style of BackboneTrace => 0.3 | _ => 1.0
          val cam = autoCameraEx (viewport, !allPts, 0.5, padR, camera)
        in
          makeScene3d (viewport, theme, cam, List.rev (!nodes))
        end
    end

  (* ---- Public: crystalToScene3d ---- *)

  fun crystalToScene3d {style : style3d, theme : ChemDrawTheme.t, showUnitCell : bool,
                        camera : G3.camera option, viewport : Geom2d.box}
                       (cryst : ChemCrystal.crystal) : Draw3d.scene3d =
    let
      val cell = #cell cryst
      val sites = #sites cryst
      val n = Vector.length sites
      val coords = Vector.tabulate (n, fn i => ChemCrystal.fracToCart cell (#frac (Vector.sub (sites, i))))
      val atomZs = Vector.tabulate (n, fn i => #atomicNum (Vector.sub (sites, i)))
      val bonds =
        if n <= 1 orelse style = SpaceFillingCpk then []
        else
          let
            val covR = Vector.tabulate (n, fn i => safeCovRadius (Vector.sub (atomZs, i)))
            val pairs =
              perceiveSpatialBonds (coords, n, 0.4, 2.8,
                fn (i, j) => Real.min (2.8, Vector.sub (covR, i) + Vector.sub (covR, j) + 0.45),
                maxWirePrims)
          in
            List.map (fn (i, j) => (i, j, ChemMol.Single)) pairs
          end
      val atomNodes = renderAtomsAndBonds (style, theme, atomZs, coords, bonds)

      val a = #a cell
      val b = #b cell
      val c = #c cell
      val p000 = G3.origin3
      val p100 = G3.add3 (p000, a)
      val p010 = G3.add3 (p000, b)
      val p001 = G3.add3 (p000, c)
      val p110 = G3.add3 (p100, b)
      val p101 = G3.add3 (p100, c)
      val p011 = G3.add3 (p010, c)
      val p111 = G3.add3 (p110, c)
      val cellCorners = [p000, p100, p010, p001, p110, p101, p011, p111]
      val finiteCell =
        isFiniteVec3 a andalso isFiniteVec3 b andalso isFiniteVec3 c
        andalso List.all isFinitePt3 cellCorners

      val cellNodes =
        if not showUnitCell orelse not finiteCell then []
        else
          let
            val fg = #foreground theme
            fun edge (p, q, col, w) = Draw3d.Polyline3d {
              points = Vector.fromList [p, q],
              color = col, widthPt = w, dash = []
            }
          in
            [
              edge (p000, p100, Color.fromRgb8 (210, 55, 55), 1.4),
              edge (p000, p010, Color.fromRgb8 (45, 165, 65), 1.4),
              edge (p000, p001, Color.fromRgb8 (50, 105, 220), 1.4),
              edge (p100, p110, fg, 0.9),
              edge (p100, p101, fg, 0.9),
              edge (p010, p110, fg, 0.9),
              edge (p010, p011, fg, 0.9),
              edge (p001, p101, fg, 0.9),
              edge (p001, p011, fg, 0.9),
              edge (p110, p111, fg, 0.9),
              edge (p101, p111, fg, 0.9),
              edge (p011, p111, fg, 0.9)
            ]
          end

      val camPts =
        (if showUnitCell andalso finiteCell then cellCorners else [])
        @ List.tabulate (n, fn i => Vector.sub (coords, i))
      val (minR, padR) = styleCameraPadding (style, atomZs, coords)
      val cam = autoCameraEx (viewport, camPts, minR, padR, camera)
    in
      makeScene3d (viewport, theme, cam, cellNodes @ atomNodes)
    end

  (* ---- Public: orbitalToScene3d ---- *)

  val emptyIso : ChemQuantum.isosurface = {
    vertices = Vector.fromList [],
    normals = Vector.fromList [],
    triangles = Vector.fromList []
  }

  fun safeMarchingCubes (iso : real, grid : ChemQuantum.cube_grid) : ChemQuantum.isosurface =
    let
      val (nx, ny, nz) = #counts grid
    in
      if nx < 2 orelse ny < 2 orelse nz < 2 then emptyIso
      else
        let
          val totalPts = IntInf.* (IntInf.fromInt nx, IntInf.* (IntInf.fromInt ny, IntInf.fromInt nz))
          val maxPts = #maxCubeGridPoints ChemLimits.defaults
          val lenInf = IntInf.fromInt (Vector.length (#values grid))
        in
          if IntInf.> (totalPts, maxPts) orelse totalPts <> lenInf then emptyIso
          else
            (ChemQuantum.marchingCubes {isoLevel = iso} grid
             handle ChemError.Error _ => emptyIso)
        end
    end

  fun orbitalToScene3d {posColor : Color.t, negColor : Color.t, isoLevel : real,
                        theme : ChemDrawTheme.t, camera : G3.camera option, viewport : Geom2d.box}
                       (molOpt : ChemMol.t option)
                       (grid : ChemQuantum.cube_grid) : Draw3d.scene3d =
    let
      val iso = if Real.isFinite isoLevel andalso Real.abs isoLevel > 1.0e~7
                then Real.abs isoLevel else 0.02
      val posIso = safeMarchingCubes (iso, grid)
      val negIso = safeMarchingCubes (~iso, grid)

      fun isoToMesh (surf : ChemQuantum.isosurface, col : Color.t) : Draw3d.node3d option =
        let val nv = Vector.length (#vertices surf)
        in
          if nv = 0 orelse Vector.length (#triangles surf) = 0 then NONE
          else
            SOME (Draw3d.Mesh3d {
              vertices = #vertices surf,
              normals = SOME (#normals surf),
              colors = Vector.tabulate (nv, fn _ => col),
              triangles = #triangles surf,
              shading = Draw3d.HemisphereSmooth,
              opacity = 0.72
            })
        end

      val posMesh = isoToMesh (posIso, posColor)
      val negMesh = isoToMesh (negIso, negColor)

      val (frameNodes, molFramePts) =
        case molOpt of
          SOME mol =>
            let
              val n = ChemMol.atomCount mol
              val m = ChemMol.bondCount mol
            in
              if n = 0 then ([], [])
              else
                let
                  val rawCoords = pickCoordsForMol (mol, 0)
                  (* Compare total Angstrom vs Bohr distance across all finite atoms; tie defaults to angToBohr *)
                  val scaleFactor =
                    if Vector.length (#coords grid) = n andalso n > 0 then
                      let
                        fun accum (i, sumBohr, sumAng, cnt) =
                          if i >= n then (sumBohr, sumAng, cnt)
                          else
                            let
                              val gp = Vector.sub (#coords grid, i)
                              val mp = Vector.sub (rawCoords, i)
                            in
                              if isFinitePt3 gp andalso isFinitePt3 mp then
                                let
                                  val mpBohr = G3.pt3 (#x mp * angToBohr, #y mp * angToBohr, #z mp * angToBohr)
                                  val dB = G3.dist3 (gp, mpBohr)
                                  val dA = G3.dist3 (gp, mp)
                                in
                                  if Real.isFinite dB andalso Real.isFinite dA then
                                    accum (i + 1, sumBohr + dB, sumAng + dA, cnt + 1)
                                  else accum (i + 1, sumBohr, sumAng, cnt)
                                end
                              else accum (i + 1, sumBohr, sumAng, cnt)
                            end
                        val (sumBohr, sumAng, cnt) = accum (0, 0.0, 0.0, 0)
                      in
                        if cnt = 0 orelse sumBohr <= sumAng + 1.0e~9 then angToBohr else 1.0
                      end
                    else angToBohr
                  val coords = Vector.map (fn p =>
                    G3.pt3 (#x p * scaleFactor, #y p * scaleFactor, #z p * scaleFactor)) rawCoords
                  val atomZs = Vector.tabulate (n, fn i => #atomicNum (ChemMol.atom (mol, i)))
                  val bonds = List.tabulate (m, fn b =>
                    let val bd = ChemMol.bond (mol, b)
                    in (#src bd, #dst bd, #order bd) end)
                in
                  (renderAtomsAndBonds (Licorice, theme, atomZs, coords, bonds),
                   List.tabulate (n, fn i => Vector.sub (coords, i)))
                end
            end
        | NONE =>
            let
              val coords = #coords grid
              val atomZs = #atomicNums grid
              val n = Int.min (Vector.length coords, Vector.length atomZs)
              val bonds =
                if n < 2 then []
                else
                  let
                    val covBohr = Vector.tabulate (n, fn i => safeCovRadius (Vector.sub (atomZs, i)) * angToBohr)
                    val pairs =
                      perceiveSpatialBonds (coords, n, 0.4, 4.5,
                        fn (i, j) => Real.min (4.5, Vector.sub (covBohr, i) + Vector.sub (covBohr, j) + 0.8),
                        maxWirePrims)
                  in
                    List.map (fn (i, j) => (i, j, ChemMol.Single)) pairs
                  end
            in
              if n > 0 andalso Vector.length atomZs = Vector.length coords then
                (renderAtomsAndBonds (Licorice, theme, atomZs, coords, bonds),
                 List.tabulate (n, fn i => Vector.sub (coords, i)))
              else ([], [])
            end

      val allCamPts =
        let
          fun collectV (surf : ChemQuantum.isosurface) =
            List.tabulate (Vector.length (#vertices surf), fn i => Vector.sub (#vertices surf, i))
          val pts =
            collectV posIso @ collectV negIso
            @ molFramePts
            @ List.tabulate (Vector.length (#coords grid), fn i => Vector.sub (#coords grid, i))
        in
          if List.exists isFinitePt3 pts then pts
          else
            let
              val (nx, ny, nz) = #counts grid
              val (ax, ay, az) = #axes grid
              val org = #origin grid
              val far = G3.add3 (org,
                G3.addVec3 (G3.scale3 (Real.fromInt (Int.max (1, nx - 1)), ax),
                G3.addVec3 (G3.scale3 (Real.fromInt (Int.max (1, ny - 1)), ay),
                            G3.scale3 (Real.fromInt (Int.max (1, nz - 1)), az))))
            in
              [org, far]
            end
        end

      val cam = autoCameraEx (viewport, allCamPts, 0.5, 0.3, camera)
      val meshes =
        (case posMesh of SOME m => [m] | NONE => [])
        @ (case negMesh of SOME m => [m] | NONE => [])
    in
      makeScene3d (viewport, theme, cam, frameNodes @ meshes)
    end

  (* ---- Public: Export to 2D Draw, SVG, and Image ---- *)

  fun sanitizeSceneCamera (sc : Draw3d.scene3d) : Draw3d.scene3d =
    if isValidCamera (#camera sc) then sc
    else
      let
        val vp : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = #widthPt sc, maxY = #heightPt sc}
      in
        {
          widthPt = #widthPt sc,
          heightPt = #heightPt sc,
          background = #background sc,
          camera = autoCameraEx (vp, [], 1.5, 0.0, NONE),
          lightDir = #lightDir sc,
          ambient = #ambient sc,
          root = #root sc
        }
      end

  fun toDraw (hsr : Draw3d.hsr_mode) (sc : Draw3d.scene3d) : Draw.scene =
    Draw3d.projectTo2d hsr (sanitizeSceneCamera sc)

  fun toSvg (hsr : Draw3d.hsr_mode) (sc : Draw3d.scene3d) : Svg.document =
    SvgDraw.fromDraw (Draw3d.projectTo2d hsr (sanitizeSceneCamera sc))

  fun toImage (cfg : VizText.image_options) (sc : Draw3d.scene3d) : Image.t =
    Draw3d.rasterizeZBuffer cfg (sanitizeSceneCamera sc)

  fun resizeScene3d (wIn : real, hIn : real, sc : Draw3d.scene3d) : Draw3d.scene3d =
    let
      val w = if Real.isFinite wIn andalso wIn >= 8.0 then Real.min (maxViewportDimPt, wIn) else 160.0
      val h = if Real.isFinite hIn andalso hIn >= 8.0 then Real.min (maxViewportDimPt, hIn) else 120.0
      val scSafe = sanitizeSceneCamera sc
      val cam0 = #camera scSafe
      val asp = w / h
      val proj1 =
        case #projection cam0 of
          G3.Perspective {fovYRad, near, far, ...} =>
            G3.Perspective {fovYRad = fovYRad, aspect = asp, near = near, far = far}
        | G3.Isometric {scale, near, far, ...} =>
            G3.Isometric {scale = scale, aspect = asp, near = near, far = far}
        | G3.Orthographic {left, right, bottom, top, near, far} =>
            let
              val midX = 0.5 * left + 0.5 * right
              val rawHalfH = 0.5 * Real.abs (top - bottom)
              val halfH = if Real.isFinite rawHalfH andalso rawHalfH > 1.0e~12 then rawHalfH else 1.0
              val halfW = halfH * asp
              val sign = if right < left then ~1.0 else 1.0
              val l1 = midX - sign * halfW
              val r1 = midX + sign * halfW
            in
              if Real.isFinite l1 andalso Real.isFinite r1 andalso Real.!= (l1, r1) then
                G3.Orthographic {
                  left = l1, right = r1,
                  bottom = bottom, top = top, near = near, far = far
                }
              else
                G3.Orthographic {
                  left = left, right = right,
                  bottom = bottom, top = top, near = near, far = far
                }
            end
      val cam1 : G3.camera = {
        eye = #eye cam0,
        target = #target cam0,
        up = #up cam0,
        projection = proj1
      }
      val camFinal =
        if isValidCamera cam1 then cam1
        else autoCameraEx ({minX = 0.0, minY = 0.0, maxX = w, maxY = h}, [], 1.5, 0.0, NONE)
    in
      {
        widthPt = w,
        heightPt = h,
        background = #background scSafe,
        camera = camFinal,
        lightDir = #lightDir scSafe,
        ambient = #ambient scSafe,
        root = #root scSafe
      }
    end

  fun toPanel (hsr : Draw3d.hsr_mode) (sc : Draw3d.scene3d) : VizFigure.panel =
    let
      val nomW = if Real.isFinite (#widthPt sc) andalso #widthPt sc >= 8.0
                 then Real.min (maxViewportDimPt, #widthPt sc) else 160.0
      val nomH = if Real.isFinite (#heightPt sc) andalso #heightPt sc >= 8.0
                 then Real.min (maxViewportDimPt, #heightPt sc) else 120.0
    in
      VizFigure.makePanel {
        sizePt = (nomW, nomH),
        render = fn _ => fn {nextTag, overrideSizePt, ...} =>
          let
            val scUse =
              case overrideSizePt of
                SOME (ow, oh) =>
                  if Real.isFinite ow andalso ow >= 8.0 andalso Real.isFinite oh andalso oh >= 8.0
                  then resizeScene3d (ow, oh, sc)
                  else sanitizeSceneCamera sc
              | NONE => sanitizeSceneCamera sc
          in
            {
              scene = Draw3d.projectTo2d hsr scUse,
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end
end
