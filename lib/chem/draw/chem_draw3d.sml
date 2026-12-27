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

  val angToBohr : real = 1.0 / 0.529177210903

  fun viewportSize (vp : Geom2d.box) : real * real =
    let
      val w = #maxX vp - #minX vp
      val h = #maxY vp - #minY vp
    in
      (if Real.isFinite w andalso w >= 8.0 then w else 320.0,
       if Real.isFinite h andalso h >= 8.0 then h else 240.0)
    end

  fun autoCamera (vp : Geom2d.box, pts : G3.point3 list, camOpt : G3.camera option) : G3.camera =
    case camOpt of
      SOME c => c
    | NONE =>
        let
          val (w, h) = viewportSize vp
          val aspect = w / h
          val bb = G3.boxFromPoints3 pts
          val (target, radius) =
            case bb of
              G3.EmptyBox3 => (G3.origin3, 2.0)
            | G3.Box3 b =>
                let
                  val c = G3.boxCenter3 b
                  val diag = G3.dist3 (G3.pt3 (#minX b, #minY b, #minZ b),
                                       G3.pt3 (#maxX b, #maxY b, #maxZ b))
                in
                  (c, Real.max (1.2, 0.5 * diag))
                end
          val fovY = Math.pi / 4.5
          val dist = Real.max (2.5, (radius / Math.tan (0.5 * fovY)) * 1.25)
          val near = Real.max (0.05, dist - 4.0 * radius)
          val far = dist + 4.0 * radius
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

  fun vecFromPt (p : G3.point3) : G3.vec3 = G3.vec3 (#x p, #y p, #z p)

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

  (* ---- Mesh Accumulator (Combines Spheres & Cylinders into Efficient Mesh3d) ---- *)

  type mesh_acc = {
    verts : G3.point3 list ref,
    norms : G3.vec3 list ref,
    cols : Color.t list ref,
    tris : (int * int * int) list ref,
    vCount : int ref
  }

  fun newMeshAcc () : mesh_acc = {
    verts = ref [],
    norms = ref [],
    cols = ref [],
    tris = ref [],
    vCount = ref 0
  }

  fun addSphere (acc : mesh_acc, tmpl : unit_mesh, center : G3.point3, radius : real, col : Color.t) : unit =
    if radius <= 1.0e~6 orelse not (Real.isFinite radius) then ()
    else
      let
        val base = !(#vCount acc)
        val vs = #verts tmpl
        val ts = #tris tmpl
        val nv = Vector.length vs
        val nt = Vector.length ts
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
        #vCount acc := base + nv
      end

  fun orthoBasis (w : G3.vec3) : G3.vec3 * G3.vec3 =
    let
      val refV = if Real.abs (#dx w) < 0.85 then G3.unitX else G3.unitY
      val u = G3.normalize3 (G3.cross3 (w, refV))
      val v = G3.normalize3 (G3.cross3 (w, u))
    in
      (u, v)
    end

  fun addCylinder (acc : mesh_acc, nSeg : int, p0 : G3.point3, p1 : G3.point3,
                   radius : real, col : Color.t) : unit =
    let
      val d = G3.diff3 (p1, p0)
      val len = G3.norm3 d
    in
      if len <= 1.0e~6 orelse radius <= 1.0e~6 then ()
      else
        let
          val w = G3.scale3 (1.0 / len, d)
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
          #vCount acc := base + 2 * nSeg
        end
    end

  fun addSplitCylinder (acc : mesh_acc, nSeg : int, p0 : G3.point3, p1 : G3.point3,
                        radius : real, col0 : Color.t, col1 : Color.t) : unit =
    if Color.approxEqual 1.0e~4 (col0, col1) then
      addCylinder (acc, nSeg, p0, p1, radius, col0)
    else
      let val mid = G3.lerp3 (p0, p1, 0.5)
      in
        addCylinder (acc, nSeg, p0, mid, radius, col0);
        addCylinder (acc, nSeg, mid, p1, radius, col1)
      end

  fun finishMesh (acc : mesh_acc, shading : Draw3d.shading, opacity : real) : Draw3d.node3d option =
    if !(#vCount acc) = 0 then NONE
    else
      SOME (Draw3d.Mesh3d {
        vertices = Vector.fromList (List.rev (!(#verts acc))),
        normals = SOME (Vector.fromList (List.rev (!(#norms acc)))),
        colors = Vector.fromList (List.rev (!(#cols acc))),
        triangles = Vector.fromList (List.rev (!(#tris acc))),
        shading = shading,
        opacity = opacity
      })

  (* ---- Shared Atoms + Bonds Renderer for style3d ---- *)

  fun renderAtomsAndBonds (style : style3d, theme : ChemDrawTheme.t,
                           atomZs : int vector, coords : G3.point3 vector,
                           bonds : (int * int * ChemMol.bond_order) list)
                          : Draw3d.node3d list =
    let
      val n = Vector.length coords
    in
      if n = 0 then []
      else
        let
          val useLo = n > 80 orelse List.length bonds > 100
          val tmpl = if useLo then icoLo else icoHi
          val nSeg = if useLo then 6 else 10
          val acc = newMeshAcc ()
          val lines = ref ([] : Draw3d.node3d list)
          val ptsFallback = ref ([] : (G3.point3 * Color.t * real) list)

          fun atomCol i = ChemDrawTheme.elementColor theme (Vector.sub (atomZs, i))

          val () =
            case style of
              Wireframe =>
                let
                  val hasBond = Array.array (n, false)
                  val () = List.app (fn (u, v, _) =>
                    let
                      val p0 = Vector.sub (coords, u)
                      val p1 = Vector.sub (coords, v)
                      val mid = G3.lerp3 (p0, p1, 0.5)
                      val c0 = atomCol u
                      val c1 = atomCol v
                    in
                      Array.update (hasBond, u, true);
                      Array.update (hasBond, v, true);
                      if Color.approxEqual 1.0e~4 (c0, c1) then
                        lines := Draw3d.Polyline3d {
                          points = Vector.fromList [p0, p1],
                          color = c0, widthPt = 1.6, dash = []
                        } :: !lines
                      else (
                        lines := Draw3d.Polyline3d {
                          points = Vector.fromList [p0, mid],
                          color = c0, widthPt = 1.6, dash = []
                        } :: !lines;
                        lines := Draw3d.Polyline3d {
                          points = Vector.fromList [mid, p1],
                          color = c1, widthPt = 1.6, dash = []
                        } :: !lines
                      )
                    end) bonds
                  fun addLoners i =
                    if i >= n then ()
                    else (
                      if not (Array.sub (hasBond, i)) then
                        ptsFallback := (Vector.sub (coords, i), atomCol i, 2.5) :: !ptsFallback
                      else ();
                      addLoners (i + 1)
                    )
                in
                  addLoners 0
                end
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
                    addSplitCylinder (acc, nSeg,
                      Vector.sub (coords, u), Vector.sub (coords, v),
                      r, atomCol u, atomCol v)) bonds
                end
            | BallAndStick =>
                let
                  fun addAtoms i =
                    if i >= n then ()
                    else
                      let
                        val z = Vector.sub (atomZs, i)
                        val r = Real.max (0.22, 0.34 * ChemElement.covalentRadius z)
                      in
                        addSphere (acc, tmpl, Vector.sub (coords, i), r, atomCol i);
                        addAtoms (i + 1)
                      end
                in
                  addAtoms 0;
                  List.app (fn (u, v, ord) =>
                    let
                      val p0 = Vector.sub (coords, u)
                      val p1 = Vector.sub (coords, v)
                      val c0 = atomCol u
                      val c1 = atomCol v
                    in
                      case ord of
                        ChemMol.Double =>
                          let
                            val d = G3.diff3 (p1, p0)
                            val w = if G3.norm3 d > 1.0e~6 then G3.normalize3 d else G3.unitX
                            val (perp, _) = orthoBasis w
                            val off = G3.scale3 (0.085, perp)
                          in
                            addSplitCylinder (acc, nSeg, G3.add3 (p0, off), G3.add3 (p1, off), 0.065, c0, c1);
                            addSplitCylinder (acc, nSeg, G3.sub3 (p0, off), G3.sub3 (p1, off), 0.065, c0, c1)
                          end
                      | ChemMol.Triple =>
                          let
                            val d = G3.diff3 (p1, p0)
                            val w = if G3.norm3 d > 1.0e~6 then G3.normalize3 d else G3.unitX
                            val (perp, _) = orthoBasis w
                            val off = G3.scale3 (0.12, perp)
                          in
                            addSplitCylinder (acc, nSeg, p0, p1, 0.06, c0, c1);
                            addSplitCylinder (acc, nSeg, G3.add3 (p0, off), G3.add3 (p1, off), 0.055, c0, c1);
                            addSplitCylinder (acc, nSeg, G3.sub3 (p0, off), G3.sub3 (p1, off), 0.055, c0, c1)
                          end
                      | _ =>
                          addSplitCylinder (acc, nSeg, p0, p1, 0.10, c0, c1)
                    end) bonds
                end
            | SpaceFillingCpk =>
                let
                  fun addAtoms i =
                    if i >= n then ()
                    else
                      let
                        val z = Vector.sub (atomZs, i)
                        val r = Real.max (0.6, ChemElement.vdwRadius z)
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
            else [Draw3d.Points3d {points = Vector.fromList (!ptsFallback)}]
        in
          (case meshOpt of SOME m => [m] | NONE => []) @ List.rev (!lines) @ ptsNode
        end
    end

  (* ---- Public: molToScene3d ---- *)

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
              let val pts2 = ChemCoord2d.compute2dCoords mol
              in Vector.map (fn p => G3.pt3 (#x p, #y p, 0.0)) pts2 end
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
      val cam = autoCamera (viewport, List.tabulate (n, fn i => Vector.sub (coords, i)), camera)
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
          val gVec = Vector.fromList guides
          fun ptAt idx =
            let val clamped = Int.max (0, Int.min (k - 1, idx))
            in #1 (Vector.sub (gVec, clamped)) end
          val subPerSeg = 4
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
                    in
                      samples := (catmullRomPt (p0, p1, p2, p3, t), ss) :: !samples;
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
                val tangRaw = G3.diff3 (pNext, pPrev)
                val tang = if G3.norm3 tangRaw > 1.0e~6 then G3.normalize3 tangRaw else G3.unitZ
                val nInit =
                  if i = 0 then #1 (orthoBasis tang)
                  else
                    let
                      val proj = G3.subVec3 (!prevN, G3.scale3 (G3.dot3 (!prevN, tang), tang))
                    in
                      if G3.norm3 proj > 1.0e~6 then G3.normalize3 proj
                      else #1 (orthoBasis tang)
                    end
                val () = prevN := nInit
                val binorm = G3.normalize3 (G3.cross3 (tang, nInit))
                val (hw, ht) = dimsForSs ss
                val col = secStructColor ss
                (* 4-corner cross section with outward normals *)
                val offW = G3.scale3 (hw, nInit)
                val offT = G3.scale3 (ht, binorm)
                val c0 = G3.add3 (pos, G3.addVec3 (offW, offT))
                val c1 = G3.add3 (pos, G3.subVec3 (offT, offW))
                val c2 = G3.add3 (pos, G3.subVec3 (G3.negVec3 offW, offT))
                val c3 = G3.add3 (pos, G3.subVec3 (offW, offT))
                val n0 = G3.normalize3 (G3.addVec3 (nInit, binorm))
                val n1 = G3.normalize3 (G3.subVec3 (binorm, nInit))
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
          #vCount acc := base + 4 * ns
        end
    end

  fun perceiveBioBonds (atoms : ChemBio.bio_atom vector, conect : (int * int) list) : (int * int * ChemMol.bond_order) list =
    let
      val n = Vector.length atoms
      val res = ref ([] : (int * int * ChemMol.bond_order) list)
      fun hasPair (u, v) =
        let val (a, b) = if u < v then (u, v) else (v, u)
        in List.exists (fn (x, y, _) => x = a andalso y = b) (!res) end
      fun addPair (u, v) =
        if u = v orelse u < 0 orelse v < 0 orelse u >= n orelse v >= n then ()
        else
          let val (a, b) = if u < v then (u, v) else (v, u)
          in if hasPair (a, b) then () else res := (a, b, ChemMol.Single) :: !res end
      (* Map serials -> local index *)
      val serialMap = List.tabulate (n, fn i => (#serial (Vector.sub (atoms, i)), i))
      fun findIdx ser = Option.map #2 (List.find (fn (s, _) => s = ser) serialMap)
      val () = List.app (fn (s1, s2) =>
        case (findIdx s1, findIdx s2) of
          (SOME i1, SOME i2) => addPair (i1, i2)
        | _ => ()) conect
      fun scanI i =
        if i >= n then ()
        else
          let
            val ai = Vector.sub (atoms, i)
            val ri = ChemElement.covalentRadius (#atomicNum ai)
            fun scanJ j =
              if j >= n then ()
              else
                let
                  val aj = Vector.sub (atoms, j)
                in
                  if #atomicNum ai = 1 andalso #atomicNum aj = 1 then ()
                  else
                    let
                      val rj = ChemElement.covalentRadius (#atomicNum aj)
                      val maxD = Real.min (2.4, ri + rj + 0.45)
                      val d = G3.dist3 (#pos ai, #pos aj)
                    in
                      if d >= 0.4 andalso d <= maxD then addPair (i, j) else ()
                    end;
                  scanJ (j + 1)
                end
          in
            scanJ (i + 1);
            scanI (i + 1)
          end
    in
      scanI 0;
      List.rev (!res)
    end

  fun bioToScene3d {style : bio_style, theme : ChemDrawTheme.t, modelIndex : int,
                    camera : G3.camera option, viewport : Geom2d.box}
                   (st : ChemBio.structure_bio) : Draw3d.scene3d =
    let
      val nModels = Vector.length (#models st)
    in
      if nModels = 0 then
        makeScene3d (viewport, theme, autoCamera (viewport, [], camera), [])
      else
        let
          val mIdx = Int.max (0, Int.min (nModels - 1, modelIndex))
          val mdl = Vector.sub (#models st, mIdx)
          val nChains = Vector.length (#chains mdl)
          val allPts = ref ([] : G3.point3 list)
          val nodes = ref ([] : Draw3d.node3d list)
          val ribbonAcc = newMeshAcc ()
          val hetAtoms = ref ([] : ChemBio.bio_atom list)

          fun processChain ci =
            if ci >= nChains then ()
            else
              let
                val ch = Vector.sub (#chains mdl, ci)
                val nRes = Vector.length (#residues ch)
                val guides = ref ([] : (G3.point3 * ChemBio.sec_struct) list)
                fun scanRes ri =
                  if ri >= nRes then ()
                  else
                    let val res = Vector.sub (#residues ch, ri)
                    in
                      if #isHet res then
                        if trimStr (#name res) <> "HOH" then
                          Vector.app (fn a => (
                            hetAtoms := a :: !hetAtoms;
                            allPts := #pos a :: !allPts
                          )) (#atoms res)
                        else ()
                      else
                        (case findBackboneAtom res of
                           SOME ba => (
                             guides := (#pos ba, #secStruct res) :: !guides;
                             allPts := #pos ba :: !allPts
                           )
                         | NONE => ());
                      scanRes (ri + 1)
                    end
                val () = scanRes 0
                val gList = List.rev (!guides)
                val () =
                  case style of
                    BackboneTrace =>
                      let
                        fun emitTrace [] = ()
                          | emitTrace [_] = ()
                          | emitTrace ((p0, ss0) :: (rest as (p1, _) :: _)) = (
                              nodes := Draw3d.Polyline3d {
                                points = Vector.fromList [p0, p1],
                                color = secStructColor ss0,
                                widthPt = 2.0,
                                dash = []
                              } :: !nodes;
                              emitTrace rest
                            )
                      in
                        emitTrace gList
                      end
                  | CartoonRibbon => addRibbonChain (ribbonAcc, gList)
                  | LicoriceAndLigand =>
                      let
                        fun emitTrace [] = ()
                          | emitTrace [_] = ()
                          | emitTrace ((p0, ss0) :: (rest as (p1, _) :: _)) = (
                              nodes := Draw3d.Polyline3d {
                                points = Vector.fromList [p0, p1],
                                color = secStructColor ss0,
                                widthPt = 1.6,
                                dash = []
                              } :: !nodes;
                              emitTrace rest
                            )
                      in
                        emitTrace gList
                      end
              in
                processChain (ci + 1)
              end

          val () = processChain 0
          val () =
            case finishMesh (ribbonAcc, Draw3d.HemisphereSmooth, 1.0) of
              SOME m => nodes := m :: !nodes
            | NONE => ()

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

          val cam = autoCamera (viewport, !allPts, camera)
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
            val nl = ChemCrystal.neighborList 3.2 cryst
            fun keep {i, j, shift, dist} =
              if shift <> (0, 0, 0) orelse i = j then NONE
              else
                let
                  val ri = ChemElement.covalentRadius (Vector.sub (atomZs, i))
                  val rj = ChemElement.covalentRadius (Vector.sub (atomZs, j))
                in
                  if dist <= Real.min (2.8, ri + rj + 0.45) then
                    SOME (i, j, ChemMol.Single)
                  else NONE
                end
          in
            List.mapPartial keep nl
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

      val cellNodes =
        if not showUnitCell then []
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
        (if showUnitCell then cellCorners else [])
        @ List.tabulate (n, fn i => Vector.sub (coords, i))
      val cam = autoCamera (viewport, camPts, camera)
    in
      makeScene3d (viewport, theme, cam, cellNodes @ atomNodes)
    end

  (* ---- Public: orbitalToScene3d ---- *)

  fun orbitalToScene3d {posColor : Color.t, negColor : Color.t, isoLevel : real,
                        theme : ChemDrawTheme.t, camera : G3.camera option, viewport : Geom2d.box}
                       (molOpt : ChemMol.t option)
                       (grid : ChemQuantum.cube_grid) : Draw3d.scene3d =
    let
      val iso = if Real.isFinite isoLevel andalso Real.abs isoLevel > 1.0e~7
                then Real.abs isoLevel else 0.02
      val posIso = ChemQuantum.marchingCubes {isoLevel = iso} grid
      val negIso = ChemQuantum.marchingCubes {isoLevel = ~iso} grid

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

      val frameNodes =
        case molOpt of
          SOME mol =>
            let
              val n = ChemMol.atomCount mol
              val m = ChemMol.bondCount mol
            in
              if n = 0 then []
              else
                let
                  val rawCoords = pickCoordsForMol (mol, 0)
                  val scaleFactor =
                    if Vector.length (#coords grid) = n andalso n > 0 then
                      let
                        val gp = Vector.sub (#coords grid, 0)
                        val mp = Vector.sub (rawCoords, 0)
                        val mpBohr = G3.pt3 (#x mp * angToBohr, #y mp * angToBohr, #z mp * angToBohr)
                      in
                        if G3.dist3 (gp, mpBohr) < G3.dist3 (gp, mp) then angToBohr else 1.0
                      end
                    else angToBohr
                  val coords = Vector.map (fn p =>
                    G3.pt3 (#x p * scaleFactor, #y p * scaleFactor, #z p * scaleFactor)) rawCoords
                  val atomZs = Vector.tabulate (n, fn i => #atomicNum (ChemMol.atom (mol, i)))
                  val bonds = List.tabulate (m, fn b =>
                    let val bd = ChemMol.bond (mol, b)
                    in (#src bd, #dst bd, #order bd) end)
                in
                  renderAtomsAndBonds (Licorice, theme, atomZs, coords, bonds)
                end
            end
        | NONE =>
            let
              val n = Vector.length (#coords grid)
              val atomZs = #atomicNums grid
              val coords = #coords grid
              fun pairBonds i =
                if i >= n then []
                else
                  let
                    val ri = ChemElement.covalentRadius (Vector.sub (atomZs, i)) * angToBohr
                    fun scanJ j =
                      if j >= n then pairBonds (i + 1)
                      else
                        let
                          val rj = ChemElement.covalentRadius (Vector.sub (atomZs, j)) * angToBohr
                          val d = G3.dist3 (Vector.sub (coords, i), Vector.sub (coords, j))
                        in
                          if d > 0.4 andalso d <= Real.min (4.5, ri + rj + 0.8) then
                            (i, j, ChemMol.Single) :: scanJ (j + 1)
                          else scanJ (j + 1)
                        end
                  in
                    scanJ (i + 1)
                  end
              val bonds = if Vector.length atomZs = n then pairBonds 0 else []
            in
              if Vector.length atomZs = n then
                renderAtomsAndBonds (Licorice, theme, atomZs, coords, bonds)
              else []
            end

      val allCamPts =
        let
          fun collectV (surf : ChemQuantum.isosurface) =
            List.tabulate (Vector.length (#vertices surf), fn i => Vector.sub (#vertices surf, i))
          val pts =
            collectV posIso @ collectV negIso
            @ List.tabulate (Vector.length (#coords grid), fn i => Vector.sub (#coords grid, i))
        in
          if not (List.null pts) then pts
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

      val cam = autoCamera (viewport, allCamPts, camera)
      val meshes =
        (case posMesh of SOME m => [m] | NONE => [])
        @ (case negMesh of SOME m => [m] | NONE => [])
    in
      makeScene3d (viewport, theme, cam, frameNodes @ meshes)
    end

  (* ---- Public: Export to 2D Draw, SVG, and Image ---- *)

  fun toDraw (hsr : Draw3d.hsr_mode) (sc : Draw3d.scene3d) : Draw.scene =
    Draw3d.projectTo2d hsr sc

  fun toSvg (hsr : Draw3d.hsr_mode) (sc : Draw3d.scene3d) : Svg.document =
    SvgDraw.fromDraw (Draw3d.projectTo2d hsr sc)

  fun toImage (cfg : VizText.image_options) (sc : Draw3d.scene3d) : Image.t =
    Draw3d.rasterizeZBuffer cfg sc

  fun resizeScene3d (w : real, h : real, sc : Draw3d.scene3d) : Draw3d.scene3d =
    let
      val cam0 = #camera sc
      val asp = w / Real.max (1.0e~6, h)
      val proj1 =
        case #projection cam0 of
          G3.Perspective {fovYRad, near, far, ...} =>
            G3.Perspective {fovYRad = fovYRad, aspect = asp, near = near, far = far}
        | G3.Isometric {scale, near, far, ...} =>
            G3.Isometric {scale = scale, aspect = asp, near = near, far = far}
        | G3.Orthographic {left, right, bottom, top, near, far} =>
            let
              val midX = 0.5 * (left + right)
              val halfH = 0.5 * Real.abs (top - bottom)
              val halfW = halfH * asp
            in
              G3.Orthographic {
                left = midX - halfW, right = midX + halfW,
                bottom = bottom, top = top, near = near, far = far
              }
            end
      val cam1 : G3.camera = {
        eye = #eye cam0,
        target = #target cam0,
        up = #up cam0,
        projection = proj1
      }
    in
      {
        widthPt = w,
        heightPt = h,
        background = #background sc,
        camera = cam1,
        lightDir = #lightDir sc,
        ambient = #ambient sc,
        root = #root sc
      }
    end

  fun toPanel (hsr : Draw3d.hsr_mode) (sc : Draw3d.scene3d) : VizFigure.panel =
    let
      val nomW = if Real.isFinite (#widthPt sc) andalso #widthPt sc > 1.0 then #widthPt sc else 160.0
      val nomH = if Real.isFinite (#heightPt sc) andalso #heightPt sc > 1.0 then #heightPt sc else 120.0
    in
      VizFigure.makePanel {
        sizePt = (nomW, nomH),
        render = fn _ => fn {nextTag, overrideSizePt, ...} =>
          let
            val scUse =
              case overrideSizePt of
                SOME (ow, oh) =>
                  if Real.isFinite ow andalso ow > 1.0 andalso Real.isFinite oh andalso oh > 1.0
                  then resizeScene3d (ow, oh, sc)
                  else sc
              | NONE => sc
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
