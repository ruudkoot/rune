(* Native vector and analytical 3D mesh visualization bridging `lib/mesh` to
   `Draw3d`, `Draw`, `VizLegend`, and `VizFigure`. *)

(* Implements: MESH_DRAW *)
structure MeshDraw :> MESH_DRAW =
struct
  datatype scalar_field =
      VertexScalar of RealVector.vector
    | FaceScalar of RealVector.vector

  datatype color_mode =
      SolidColor of Color.t
    | VertexColors
    | MaterialPalette
    | ScalarColormap of {
        field : scalar_field,
        stops : (real * Color.t) list,
        range : (real * real) option,
        label : string option
      }

  type overlay_options = {
    showWireframe : bool,
    showBoundaryEdges : bool,
    showNonManifoldEdges : bool,
    showVertexNormals : real option,
    showBvhDepth : int option,
    showObb : bool
  }

  type view_spec = {
    widthPt : real,
    heightPt : real,
    theme : MeshDrawTheme.t,
    camera : Geom3d.camera option,
    shading : Draw3d.shading,
    colorMode : color_mode,
    overlays : overlay_options,
    hsr : Draw3d.hsr_mode,
    title : string option,
    showColorbar : bool
  }

  val noOverlays : overlay_options = {
    showWireframe = false,
    showBoundaryEdges = false,
    showNonManifoldEdges = false,
    showVertexNormals = NONE,
    showBvhDepth = NONE,
    showObb = false
  }

  val defaultViewSpec : view_spec = {
    widthPt = 320.0,
    heightPt = 240.0,
    theme = MeshDrawTheme.studio,
    camera = NONE,
    shading = Draw3d.HemisphereSmooth,
    colorMode = SolidColor (#surfaceColor MeshDrawTheme.studio),
    overlays = noOverlays,
    hsr = Draw3d.defaultHsr,
    title = NONE,
    showColorbar = false
  }

  (* ---- Internal numeric & color helpers ---- *)

  fun clamp (lo : real, hi : real) (x : real) : real =
    if not (Real.isFinite x) then lo
    else if x <= lo then lo
    else if x >= hi then hi
    else x

  fun clamp01 (x : real) : real = clamp (0.0, 1.0) x

  fun safePos (fallback : real) (x : real) : real =
    if Real.isFinite x andalso x > 1.0e~6 then x else fallback

  fun linearRgbaToColor (r : real, g : real, b : real, a : real) : Color.t =
    Color.fromLinearRgb {
      r = clamp01 r,
      g = clamp01 g,
      b = clamp01 b,
      a = clamp01 a
    }

  fun bboxCenterAndRadius (bbox : Geom3d.bbox3) : Geom3d.point3 * real =
    case bbox of
      Geom3d.EmptyBox3 => (Geom3d.origin3, 1.0)
    | Geom3d.Box3 b =>
        if not (Real.isFinite (#minX b) andalso Real.isFinite (#minY b) andalso Real.isFinite (#minZ b)
                andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b) andalso Real.isFinite (#maxZ b)) then
          (Geom3d.origin3, 1.0)
        else
          let
            val cx = 0.5 * #minX b + 0.5 * #maxX b
            val cy = 0.5 * #minY b + 0.5 * #maxY b
            val cz = 0.5 * #minZ b + 0.5 * #maxZ b
            val center =
              if Real.isFinite cx andalso Real.isFinite cy andalso Real.isFinite cz then
                Geom3d.pt3 (cx, cy, cz)
              else Geom3d.origin3
            val hx = Real.abs (0.5 * #maxX b - 0.5 * #minX b)
            val hy = Real.abs (0.5 * #maxY b - 0.5 * #minY b)
            val hz = Real.abs (0.5 * #maxZ b - 0.5 * #minZ b)
            val hi = Real.max (hx, Real.max (hy, hz))
            val r =
              if not (Real.isFinite hi) orelse hi <= 0.0 then 0.0
              else
                let val sx = hx / hi; val sy = hy / hi; val sz = hz / hi
                in hi * Math.sqrt (sx * sx + sy * sy + sz * sz) end
            val radius = if Real.isFinite r andalso r > 1.0e~6 then r else 1.0
          in
            (center, radius)
          end

  (* ---- Camera framing ---- *)

  fun autoOrbitCamera ({azimuthDeg, elevationDeg, aspect, fovYRad, margin} : {
        azimuthDeg : real,
        elevationDeg : real,
        aspect : real,
        fovYRad : real option,
        margin : real
      }) (bbox : Geom3d.bbox3) : Geom3d.camera =
    let
      val (center, baseRadius) = bboxCenterAndRadius bbox
      val asp = safePos 1.0 aspect
      val marg = if Real.isFinite margin andalso margin > 0.0 then margin else 1.15
      val rRaw = baseRadius * marg
      val r = if Real.isFinite rRaw andalso rRaw > 1.0e~6 then rRaw else baseRadius
      val elDeg = clamp (~89.9, 89.9) elevationDeg
      val azDeg = if Real.isFinite azimuthDeg then azimuthDeg else 35.0
      val azRad = azDeg * Math.pi / 180.0
      val elRad = elDeg * Math.pi / 180.0
      val cosEl = Math.cos elRad
      val sinEl = Math.sin elRad
      (* Y-up spherical orbit: azimuth = 0 looks from +Z, 90 from +X *)
      val dir = Geom3d.vec3 (cosEl * Math.sin azRad, sinEl, cosEl * Math.cos azRad)
    in
      case fovYRad of
        SOME fov0 =>
          let
            val fov = clamp (0.05, Math.pi - 0.05) fov0
            val tanHalfY = Math.tan (0.5 * fov)
            val tanHalfMin = Real.min (tanHalfY, tanHalfY * asp)
            val sinHalfMin = tanHalfMin / Math.sqrt (1.0 + tanHalfMin * tanHalfMin)
            val distRaw = r / Real.max (1.0e~4, sinHalfMin)
            val dist = if Real.isFinite distRaw andalso distRaw > 0.0 then distRaw else 3.0 * r
            val nearFloor = 1.0e~4 * Real.min (1.0, r)
            val near = Real.max (nearFloor, dist - 2.0 * r)
            val farRaw = dist + 2.5 * r
            val far =
              if Real.isFinite farRaw andalso farRaw > near then farRaw
              else near + 4.5 * r
            val eye = Geom3d.add3 (center, Geom3d.scale3 (dist, dir))
          in
            {
              eye = eye,
              target = center,
              up = Geom3d.unitY,
              projection = Geom3d.Perspective {
                fovYRad = fov,
                aspect = asp,
                near = near,
                far = far
              }
            }
          end
      | NONE =>
          let
            val scale = if asp >= 1.0 then r else r / asp
            val dist = 3.0 * r
            val near = 0.2 * r
            val far = 6.0 * r
            val eye = Geom3d.add3 (center, Geom3d.scale3 (dist, dir))
          in
            {
              eye = eye,
              target = center,
              up = Geom3d.unitY,
              projection = Geom3d.Isometric {
                scale = scale,
                aspect = asp,
                near = near,
                far = far
              }
            }
          end
    end

  fun fourViewCameras ({aspect, margin} : {aspect : real, margin : real})
                      (bbox : Geom3d.bbox3) : {
        front : Geom3d.camera,
        top : Geom3d.camera,
        right : Geom3d.camera,
        iso : Geom3d.camera
      } =
    let
      val (center, baseRadius) = bboxCenterAndRadius bbox
      val asp = safePos 1.0 aspect
      val marg = if Real.isFinite margin andalso margin > 0.0 then margin else 1.15
      val rRaw = baseRadius * marg
      val r = if Real.isFinite rRaw andalso rRaw > 1.0e~6 then rRaw else baseRadius
      val scale = if asp >= 1.0 then r else r / asp
      val dist = 3.0 * r
      val proj = Geom3d.Isometric {
        scale = scale,
        aspect = asp,
        near = 0.2 * r,
        far = 6.0 * r
      }
      val front : Geom3d.camera = {
        eye = Geom3d.add3 (center, Geom3d.vec3 (0.0, 0.0, dist)),
        target = center,
        up = Geom3d.unitY,
        projection = proj
      }
      val top : Geom3d.camera = {
        eye = Geom3d.add3 (center, Geom3d.vec3 (0.0, dist, 0.0)),
        target = center,
        up = Geom3d.vec3 (0.0, 0.0, ~1.0),
        projection = proj
      }
      val right : Geom3d.camera = {
        eye = Geom3d.add3 (center, Geom3d.vec3 (dist, 0.0, 0.0)),
        target = center,
        up = Geom3d.unitY,
        projection = proj
      }
      val iso = autoOrbitCamera {
        azimuthDeg = 45.0,
        elevationDeg = 35.264389682754654,
        aspect = asp,
        fovYRad = NONE,
        margin = marg
      } bbox
    in
      {front = front, top = top, right = right, iso = iso}
    end

  (* ---- Scalar range & field helpers ---- *)

  fun resolveScalarRange (rangeOpt : (real * real) option, vec : RealVector.vector) : real * real =
    case rangeOpt of
      SOME (lo, hi) =>
        if Real.isFinite lo andalso Real.isFinite hi then
          if hi > lo then (lo, hi) else (lo - 0.5, lo + 0.5)
        else (0.0, 1.0)
    | NONE =>
        let
          val n = RealVector.length vec
          fun scan (i, found, lo, hi) =
            if i >= n then (found, lo, hi)
            else
              let val v = RealVector.sub (vec, i)
              in
                if not (Real.isFinite v) then scan (i + 1, found, lo, hi)
                else if not found then scan (i + 1, true, v, v)
                else scan (i + 1, true, Real.min (lo, v), Real.max (hi, v))
              end
          val (found, lo, hi) = scan (0, false, 0.0, 1.0)
        in
          if not found then (0.0, 1.0)
          else if hi > lo then (lo, hi)
          else (lo - 0.5, lo + 0.5)
        end

  (* ---- Draw3d node constructors ---- *)

  fun extractMeshVertices (m : Mesh.t) : Geom3d.point3 vector =
    let
      val pos = Mesh.positions m
      val nV = Mesh.vertexCount m
    in
      Vector.tabulate (nV, fn i =>
        Geom3d.pt3 (
          RealVector.sub (pos, 3 * i),
          RealVector.sub (pos, 3 * i + 1),
          RealVector.sub (pos, 3 * i + 2)
        ))
    end

  fun extractMeshNormals (m : Mesh.t) : Geom3d.vec3 vector option =
    case Mesh.normals m of
      NONE => NONE
    | SOME ns =>
        let val nV = Mesh.vertexCount m
        in
          if RealVector.length ns <> 3 * nV then NONE
          else
            SOME (Vector.tabulate (nV, fn i =>
              Geom3d.vec3 (
                RealVector.sub (ns, 3 * i),
                RealVector.sub (ns, 3 * i + 1),
                RealVector.sub (ns, 3 * i + 2)
              )))
        end

  fun extractMeshTriangles (m : Mesh.t) : (int * int * int) vector =
    let
      val idxs = Mesh.indices m
      val nT = Mesh.triangleCount m
    in
      Vector.tabulate (nT, fn t =>
        (Vector.sub (idxs, 3 * t),
         Vector.sub (idxs, 3 * t + 1),
         Vector.sub (idxs, 3 * t + 2)))
    end

  fun meshToNode3d ({theme, shading, colorMode} : {
        theme : MeshDrawTheme.t,
        shading : Draw3d.shading,
        colorMode : color_mode
      }) (m : Mesh.t) : Draw3d.node3d =
    let
      val nV = Mesh.vertexCount m
      val nT = Mesh.triangleCount m
    in
      if nT = 0 orelse nV = 0 then Draw3d.Empty3d
      else
        let
          val vertices = extractMeshVertices m
          val normals = extractMeshNormals m
          val triangles = extractMeshTriangles m
          val colors : Color.t vector =
            case colorMode of
              SolidColor c => Vector.fromList [c]
            | VertexColors =>
                (case Mesh.colors m of
                   NONE => Vector.fromList [#surfaceColor theme]
                 | SOME cols =>
                     if RealVector.length cols <> 4 * nV then
                       Vector.fromList [#surfaceColor theme]
                     else
                       Vector.tabulate (nV, fn i =>
                         linearRgbaToColor (
                           RealVector.sub (cols, 4 * i),
                           RealVector.sub (cols, 4 * i + 1),
                           RealVector.sub (cols, 4 * i + 2),
                           RealVector.sub (cols, 4 * i + 3)
                         )))
            | MaterialPalette =>
                (case Mesh.materialIds m of
                   NONE => Vector.fromList [#surfaceColor theme]
                 | SOME mids =>
                     let
                       val pal = #palette (#base theme)
                       val nPal = Vector.length pal
                     in
                       if nPal = 0 orelse Vector.length mids <> nT then
                         Vector.fromList [#surfaceColor theme]
                       else
                         Vector.tabulate (nT, fn t =>
                           let val mid = Vector.sub (mids, t)
                           in Vector.sub (pal, Int.mod (mid, nPal)) end)
                     end)
            | ScalarColormap {field, stops, range, ...} =>
                let
                  val stops' =
                    if not (List.null stops) then stops
                    else if not (List.null (#colormap (#base theme))) then #colormap (#base theme)
                    else ColorPalette.viridis
                  fun mapVec (expectedLen, label, vec) =
                    if RealVector.length vec <> expectedLen then
                      MeshError.fail (MeshError.InvalidAttribute, "DRAW_SCALAR_LEN",
                        label ^ " scalar field length (" ^ Int.toString (RealVector.length vec)
                        ^ ") does not match expected " ^ Int.toString expectedLen)
                    else
                      let
                        val (lo, hi) = resolveScalarRange (range, vec)
                        val span = hi - lo
                        val useHalf = not (Real.isFinite span)
                        val invSpan =
                          if useHalf then 1.0 / Real.max (1.0e~15, 0.5 * hi - 0.5 * lo)
                          else 1.0 / Real.max (1.0e~15, span)
                      in
                        Vector.tabulate (expectedLen, fn i =>
                          let
                            val v = RealVector.sub (vec, i)
                            val t =
                              if not (Real.isFinite v) then 0.0
                              else if useHalf then clamp01 ((0.5 * v - 0.5 * lo) * invSpan)
                              else clamp01 ((v - lo) * invSpan)
                          in
                            ColorPalette.ramp ColorPalette.InterpOklab stops' t
                          end)
                      end
                in
                  case field of
                    VertexScalar vs => mapVec (nV, "vertex", vs)
                  | FaceScalar fs => mapVec (nT, "face", fs)
                end
        in
          Draw3d.Mesh3d {
            vertices = vertices,
            normals = normals,
            colors = colors,
            triangles = triangles,
            shading = shading,
            opacity = 1.0
          }
        end
    end

  fun polyMeshToNode3d ({theme, shading} : {
        theme : MeshDrawTheme.t,
        shading : Draw3d.shading
      }) (pm : PolyMesh.t) : Draw3d.node3d =
    let
      val nF = PolyMesh.faceCount pm
    in
      if nF = 0 then Draw3d.Empty3d
      else
        let
          val raw = PolyMesh.toRaw pm
          val pos = #positions raw
          val fillCol = #surfaceColor theme
          val polys =
            List.tabulate (nF, fn f =>
              let
                val vis = PolyMesh.faceVertexIndices (pm, f)
                val pts = Vector.map (fn vi =>
                  Geom3d.pt3 (
                    RealVector.sub (pos, 3 * vi),
                    RealVector.sub (pos, 3 * vi + 1),
                    RealVector.sub (pos, 3 * vi + 2)
                  )) vis
              in
                Draw3d.Polygon3d {
                  vertices = pts,
                  fill = fillCol,
                  stroke = NONE,
                  shading = shading,
                  opacity = 1.0
                }
              end)
        in
          case polys of
            [] => Draw3d.Empty3d
          | [p] => p
          | _ => Draw3d.Group3d polys
        end
    end

  fun sceneMaterialColors (materials : MeshScene.pbr_material vector,
                           defaultCol : Color.t,
                           m : Mesh.t) : Color.t vector =
    let val nM = Vector.length materials
    in
      if nM = 0 then Vector.fromList [defaultCol]
      else
        case Mesh.materialIds m of
          NONE =>
            Vector.fromList [linearRgbaToColor (#baseColorFactor (Vector.sub (materials, 0)))]
        | SOME mids =>
            let val nT = Mesh.triangleCount m
            in
              if Vector.length mids <> nT then
                Vector.fromList [linearRgbaToColor (#baseColorFactor (Vector.sub (materials, 0)))]
              else
                Vector.tabulate (nT, fn t =>
                  let val mid = Vector.sub (mids, t)
                  in
                    if mid >= 0 andalso mid < nM then
                      linearRgbaToColor (#baseColorFactor (Vector.sub (materials, mid)))
                    else defaultCol
                  end)
            end
    end

  fun sceneToNode3d ({theme, shading, pose} : {
        theme : MeshDrawTheme.t,
        shading : Draw3d.shading,
        pose : MeshScene.pose
      }) (sc : MeshScene.scene) : Draw3d.node3d =
    let
      val nodes = #nodes sc
      val nNodes = Vector.length nodes
      val meshes = #meshes sc
      val nMeshes = Vector.length meshes
      val skins = #skins sc
      val nSkins = Vector.length skins
      val mats = #materials sc
      val worlds = #worldTransforms pose
      val nWorlds = Vector.length worlds
      val poseMorphs = #morphWeights pose
      val nMorphs = Vector.length poseMorphs

      fun meshNodeFor (m : Mesh.t) : Draw3d.node3d =
        if Mesh.triangleCount m = 0 orelse Mesh.vertexCount m = 0 then Draw3d.Empty3d
        else
          Draw3d.Mesh3d {
            vertices = extractMeshVertices m,
            normals = extractMeshNormals m,
            colors = sceneMaterialColors (mats, #surfaceColor theme, m),
            triangles = extractMeshTriangles m,
            shading = shading,
            opacity = 1.0
          }

      val visited = Array.array (nNodes, false)

      fun visitNode (u : int, acc : Draw3d.node3d list) : Draw3d.node3d list =
        if u < 0 orelse u >= nNodes orelse Array.sub (visited, u) then acc
        else
          let
            val () = Array.update (visited, u, true)
            val node = Vector.sub (nodes, u)
            val mw =
              if u < nMorphs then Vector.sub (poseMorphs, u)
              else #morphWeights node
            val acc1 =
              case #meshIndex node of
                NONE => acc
              | SOME mi =>
                  if mi < 0 orelse mi >= nMeshes then acc
                  else
                    let
                      val baseM = Vector.sub (meshes, mi)
                    in
                      case #skinIndex node of
                        SOME si =>
                          if si >= 0 andalso si < nSkins then
                            let
                              val sk = Vector.sub (skins, si)
                              val posed = MeshScene.evaluateSkin {
                                mesh = baseM,
                                skin = SOME sk,
                                pose = pose,
                                morphWeights = mw
                              }
                              val dn = meshNodeFor posed
                            in
                              case dn of
                                Draw3d.Empty3d => acc
                              | _ =>
                                  (case #instanceTransforms node of
                                     NONE => dn :: acc
                                   | SOME insts =>
                                       Vector.foldl (fn (im, a) =>
                                         Draw3d.Transform3d (im, dn) :: a) acc insts)
                            end
                          else acc
                      | NONE =>
                          let
                            val morphed =
                              case mw of
                                NONE => baseM
                              | SOME _ =>
                                  MeshScene.evaluateSkin {
                                    mesh = baseM,
                                    skin = NONE,
                                    pose = pose,
                                    morphWeights = mw
                                  }
                            val dn = meshNodeFor morphed
                            val worldM =
                              if u < nWorlds then Vector.sub (worlds, u)
                              else Geom3d.identity4
                          in
                            case dn of
                              Draw3d.Empty3d => acc
                            | _ =>
                                (case #instanceTransforms node of
                                   NONE => Draw3d.Transform3d (worldM, dn) :: acc
                                 | SOME insts =>
                                     Vector.foldl (fn (im, a) =>
                                       Draw3d.Transform3d (Geom3d.mul4 (worldM, im), dn) :: a)
                                       acc insts)
                          end
                    end
            val children = #children node
            val nC = Vector.length children
            fun loopChildren (k, a) =
              if k >= nC then a
              else loopChildren (k + 1, visitNode (Vector.sub (children, k), a))
          in
            loopChildren (0, acc1)
          end

      val revNodes = Vector.foldl (fn (r, acc) => visitNode (r, acc)) [] (#roots sc)
    in
      case List.rev revNodes of
        [] => Draw3d.Empty3d
      | [x] => x
      | xs => Draw3d.Group3d xs
    end

  (* ---- Edge counting & diagnostic overlays ---- *)

  fun cmpEdge ((u1 : int, v1 : int), (u2 : int, v2 : int)) : order =
    case Int.compare (u1, u2) of
      EQUAL => Int.compare (v1, v2)
    | ord => ord

  fun collectEdgesByCount (pred : int -> bool)
                          (color : Color.t, widthPt : real)
                          (m : Mesh.t) : Draw3d.node3d =
    let
      val nT = Mesh.triangleCount m
    in
      if nT = 0 then Draw3d.Empty3d
      else
        let
          val idxs = Mesh.indices m
          val edges = Array.array (3 * nT, (0, 0))
          val countRef = ref 0
          fun addEdge (a, b) =
            if a = b then ()
            else
              let
                val k = !countRef
                val pair = if a < b then (a, b) else (b, a)
              in
                Array.update (edges, k, pair);
                countRef := k + 1
              end
          fun fill t =
            if t >= nT then ()
            else
              let
                val a = Vector.sub (idxs, 3 * t)
                val b = Vector.sub (idxs, 3 * t + 1)
                val c = Vector.sub (idxs, 3 * t + 2)
              in
                addEdge (a, b);
                addEdge (b, c);
                addEdge (c, a);
                fill (t + 1)
              end
          val () = fill 0
          val nE = !countRef
        in
          if nE = 0 then Draw3d.Empty3d
          else
            let
              val safeW = safePos 0.8 widthPt
              val () = ArraySort.sortSliceInPlace cmpEdge (edges, 0, nE)
              fun segNode (u, v) =
                Draw3d.Polyline3d {
                  points = Vector.fromList [Mesh.vertexPos (m, u), Mesh.vertexPos (m, v)],
                  color = color,
                  widthPt = safeW,
                  dash = []
                }
              fun scan (i, acc) =
                if i >= nE then List.rev acc
                else
                  let
                    val e = Array.sub (edges, i)
                    fun runEnd j =
                      if j >= nE then j
                      else if Array.sub (edges, j) = e then runEnd (j + 1)
                      else j
                    val j = runEnd (i + 1)
                    val mult = j - i
                    val acc' = if pred mult then segNode e :: acc else acc
                  in
                    scan (j, acc')
                  end
            in
              case scan (0, []) of
                [] => Draw3d.Empty3d
              | xs => Draw3d.Group3d xs
            end
        end
    end

  fun wireframeOverlay {color : Color.t, widthPt : real} (m : Mesh.t) : Draw3d.node3d =
    collectEdgesByCount (fn c => c >= 1) (color, widthPt) m

  fun boundaryOverlay {color : Color.t, widthPt : real} (m : Mesh.t) : Draw3d.node3d =
    collectEdgesByCount (fn c => c = 1) (color, widthPt) m

  fun nonManifoldOverlay {color : Color.t, widthPt : real} (m : Mesh.t) : Draw3d.node3d =
    collectEdgesByCount (fn c => c > 2) (color, widthPt) m

  fun normalQuivers {color : Color.t, scale : real, stride : int} (m : Mesh.t) : Draw3d.node3d =
    let
      val nV = Mesh.vertexCount m
    in
      if nV = 0 orelse not (Real.isFinite scale) orelse scale <= 0.0 then Draw3d.Empty3d
      else
        let
          val mNorm =
            case Mesh.normals m of
              SOME _ => m
            | NONE => Mesh.computeVertexNormals Mesh.AngleWeighted m
          val ns =
            case Mesh.normals mNorm of
              SOME v => v
            | NONE => RealVector.fromList []
        in
          if RealVector.length ns <> 3 * nV then Draw3d.Empty3d
          else
            let
              val step = Int.max (1, stride)
              val count = 1 + (nV - 1) div step
              val arrows = Vector.tabulate (count, fn k =>
                let
                  val vi = k * step
                  val n = Geom3d.vec3 (
                    RealVector.sub (ns, 3 * vi),
                    RealVector.sub (ns, 3 * vi + 1),
                    RealVector.sub (ns, 3 * vi + 2)
                  )
                in
                  {
                    origin = Mesh.vertexPos (mNorm, vi),
                    dir = Geom3d.scale3 (scale, n),
                    color = color
                  }
                end)
            in
              Draw3d.Arrows3d {
                arrows = arrows,
                widthPt = 0.75,
                headSizePt = 3.5
              }
            end
        end
    end

  fun boxWireframeSegments (b : Geom3d.box3, color : Color.t, widthPt : real) : Draw3d.node3d list =
    let
      val c000 = Geom3d.pt3 (#minX b, #minY b, #minZ b)
      val c100 = Geom3d.pt3 (#maxX b, #minY b, #minZ b)
      val c110 = Geom3d.pt3 (#maxX b, #maxY b, #minZ b)
      val c010 = Geom3d.pt3 (#minX b, #maxY b, #minZ b)
      val c001 = Geom3d.pt3 (#minX b, #minY b, #maxZ b)
      val c101 = Geom3d.pt3 (#maxX b, #minY b, #maxZ b)
      val c111 = Geom3d.pt3 (#maxX b, #maxY b, #maxZ b)
      val c011 = Geom3d.pt3 (#minX b, #maxY b, #maxZ b)
      fun seg (p, q) =
        Draw3d.Polyline3d {
          points = Vector.fromList [p, q],
          color = color,
          widthPt = widthPt,
          dash = []
        }
    in
      [
        seg (c000, c100), seg (c100, c110), seg (c110, c010), seg (c010, c000),
        seg (c001, c101), seg (c101, c111), seg (c111, c011), seg (c011, c001),
        seg (c000, c001), seg (c100, c101), seg (c110, c111), seg (c010, c011)
      ]
    end

  fun bvhOverlay {color : Color.t, maxDepth : int, widthPt : real} (bvh : MeshBvh.t) : Draw3d.node3d =
    let
      val safeW = safePos 0.8 widthPt
      val boxes = MeshBvh.nodeBoxes {maxDepth = Int.max (0, maxDepth)} bvh
      val segs = List.concat (List.map (fn (_, box) => boxWireframeSegments (box, color, safeW)) boxes)
    in
      case segs of
        [] => Draw3d.Empty3d
      | _ => Draw3d.Group3d segs
    end

  fun obbOverlay {color : Color.t, widthPt : real} (obb : MeshHull.obb) : Draw3d.node3d =
    let
      val safeW = safePos 0.8 widthPt
      val cs = MeshHull.obbCorners obb
      fun p i = Vector.sub (cs, i)
      fun seg (i, j) =
        Draw3d.Polyline3d {
          points = Vector.fromList [p i, p j],
          color = color,
          widthPt = safeW,
          dash = []
        }
    in
      Draw3d.Group3d [
        seg (0, 1), seg (1, 2), seg (2, 3), seg (3, 0),
        seg (4, 5), seg (5, 6), seg (6, 7), seg (7, 4),
        seg (0, 4), seg (1, 5), seg (2, 6), seg (3, 7)
      ]
    end

  fun pointCloudOverlay {color : Color.t, radiusPt : real} (pc : MeshPointCloud.t) : Draw3d.node3d =
    let
      val nP = MeshPointCloud.pointCount pc
    in
      if nP = 0 then Draw3d.Empty3d
      else
        let
          val raw = MeshPointCloud.toRaw pc
          val rPt = safePos 1.5 radiusPt
          val pts =
            case #colors raw of
              SOME cols =>
                if RealVector.length cols = 4 * nP then
                  Vector.tabulate (nP, fn i =>
                    let
                      val col = linearRgbaToColor (
                        RealVector.sub (cols, 4 * i),
                        RealVector.sub (cols, 4 * i + 1),
                        RealVector.sub (cols, 4 * i + 2),
                        RealVector.sub (cols, 4 * i + 3)
                      )
                    in
                      (MeshPointCloud.pointAt (pc, i), col, rPt)
                    end)
                else Vector.tabulate (nP, fn i => (MeshPointCloud.pointAt (pc, i), color, rPt))
            | NONE => Vector.tabulate (nP, fn i => (MeshPointCloud.pointAt (pc, i), color, rPt))
        in
          Draw3d.Points3d {points = pts}
        end
    end

  (* ---- Scene3d, Draw.scene, and VizFigure compositions ---- *)

  fun buildOverlays (th : MeshDrawTheme.t, ov : overlay_options, m : Mesh.t) : Draw3d.node3d list =
    let
      val acc0 = []
      val acc1 =
        if #showWireframe ov then
          wireframeOverlay {color = #wireColor th, widthPt = #wireWidthPt th} m :: acc0
        else acc0
      val acc2 =
        if #showBoundaryEdges ov then
          boundaryOverlay {
            color = #boundaryColor th,
            widthPt = Real.max (1.2, #wireWidthPt th * 1.6)
          } m :: acc1
        else acc1
      val acc3 =
        if #showNonManifoldEdges ov then
          nonManifoldOverlay {
            color = #nonManifoldColor th,
            widthPt = Real.max (1.5, #wireWidthPt th * 2.0)
          } m :: acc2
        else acc2
      val acc4 =
        case #showVertexNormals ov of
          NONE => acc3
        | SOME sc =>
            normalQuivers {color = #normalArrowColor th, scale = sc, stride = 1} m :: acc3
      val acc5 =
        case #showBvhDepth ov of
          NONE => acc4
        | SOME maxD =>
            if Mesh.triangleCount m = 0 then acc4
            else
              let val bvh = MeshBvh.build MeshBvh.defaultMode m
              in bvhOverlay {color = #bvhBoxColor th, maxDepth = maxD, widthPt = 0.6} bvh :: acc4 end
      val acc6 =
        if #showObb ov andalso Mesh.vertexCount m > 0 then
          let
            val pts = extractMeshVertices m
          in
            case MeshHull.orientedBoundingBox pts of
              NONE => acc5
            | SOME obb =>
                obbOverlay {
                  color = #sectionColor th,
                  widthPt = Real.max (0.9, #wireWidthPt th * 1.3)
                } obb :: acc5
          end
        else acc5
    in
      List.rev acc6
    end

  fun toScene3d (spec : view_spec) (m : Mesh.t) : Draw3d.scene3d =
    let
      val th = #theme spec
      val w = safePos 320.0 (#widthPt spec)
      val h = safePos 240.0 (#heightPt spec)
      val cam =
        case #camera spec of
          SOME c => c
        | NONE =>
            autoOrbitCamera {
              azimuthDeg = 35.0,
              elevationDeg = 24.0,
              aspect = w / h,
              fovYRad = SOME (Math.pi / 4.5),
              margin = 1.18
            } (Mesh.bounds m)
      val ov = #overlays spec
      val baseShading =
        if #showWireframe ov then
          case #shading spec of
            Draw3d.ShadedWireframe _ => #shading spec
          | other => other
        else #shading spec
      val meshNode = meshToNode3d {theme = th, shading = baseShading, colorMode = #colorMode spec} m
      val ovNodes =
        case #shading spec of
          Draw3d.ShadedWireframe _ =>
            buildOverlays (th, {
              showWireframe = false,
              showBoundaryEdges = #showBoundaryEdges ov,
              showNonManifoldEdges = #showNonManifoldEdges ov,
              showVertexNormals = #showVertexNormals ov,
              showBvhDepth = #showBvhDepth ov,
              showObb = #showObb ov
            }, m)
        | _ => buildOverlays (th, ov, m)
      val root =
        case (meshNode, ovNodes) of
          (Draw3d.Empty3d, []) => Draw3d.Empty3d
        | (Draw3d.Empty3d, [x]) => x
        | (Draw3d.Empty3d, xs) => Draw3d.Group3d xs
        | (n, []) => n
        | (n, xs) => Draw3d.Group3d (n :: xs)
    in
      {
        widthPt = w,
        heightPt = h,
        background = SOME (#background (#base th)),
        camera = cam,
        lightDir = #keyLightDir th,
        ambient = #ambient th,
        root = root
      }
    end

  fun layoutTitlePara (book : FontBook.t, viz : VizTheme.t, maxW : real, title : string)
                      : FontLayout.paragraph =
    let
      val sz = Real.max (7.0, Real.min (28.0, #subtitleSizePt viz))
    in
      VizText.layoutText {
        book = book,
        theme = viz,
        sizePt = sz,
        maxWidthPt = if maxW > 24.0 then SOME maxW else NONE,
        align = FontLayout.AlignCenter,
        tabularNums = true
      } title
    end

  fun toDraw (book : FontBook.t) (spec : view_spec) (m : Mesh.t) : Draw.scene =
    let
      val th = #theme spec
      val viz = #base th
      val totalW = safePos 320.0 (#widthPt spec)
      val totalH = safePos 240.0 (#heightPt spec)
      val titleOpt =
        case #title spec of
          SOME t => if String.size t > 0 then SOME t else NONE
        | NONE => NONE
      val (topPad, titleNodeOpt) =
        case titleOpt of
          NONE => (0.0, NONE)
        | SOME t =>
            let
              val para = layoutTitlePara (book, viz, totalW - 12.0, t)
              val node = Draw.Paragraph {
                origin = Geom2d.pt (0.5 * (totalW - #widthPt para), 4.0),
                paragraph = para,
                paint = Draw.Solid (#foreground viz)
              }
            in
              (#heightPt para + 8.0, SOME node)
            end
      val colorbarOpt =
        if not (#showColorbar spec) orelse totalW < 150.0 then NONE
        else
          case #colorMode spec of
            ScalarColormap {field, stops, range, label} =>
              let
                val vec = case field of VertexScalar v => v | FaceScalar v => v
                val (lo, hi) = resolveScalarRange (range, vec)
                val stops' =
                  if not (List.null stops) then stops
                  else if not (List.null (#colormap viz)) then #colormap viz
                  else ColorPalette.viridis
              in
                SOME (lo, hi, stops', label)
              end
          | _ => NONE
      val cbReservedW = case colorbarOpt of SOME _ => 68.0 | NONE => 0.0
      val viewW = Real.max (40.0, totalW - cbReservedW)
      val viewH = Real.max (40.0, totalH - topPad)
      val adjSpec : view_spec = {
        widthPt = viewW,
        heightPt = viewH,
        theme = th,
        camera = #camera spec,
        shading = #shading spec,
        colorMode = #colorMode spec,
        overlays = #overlays spec,
        hsr = #hsr spec,
        title = NONE,
        showColorbar = false
      }
      val sc3 = toScene3d adjSpec m
      val d2 = Draw3d.projectTo2d (#hsr spec) sc3
      val meshRoot =
        if topPad > 0.0 then Draw.translate (0.0, topPad) (#root d2)
        else #root d2
      val cbNodeOpt =
        case colorbarOpt of
          NONE => NONE
        | SOME (lo, hi, stops, label) =>
            let
              val barTop = topPad + (case label of SOME _ => 22.0 | NONE => 12.0)
              val barBot = Real.max (barTop + 24.0, totalH - 14.0)
            in
              SOME (VizLegend.buildColorbar {
                book = book,
                theme = viz,
                rect = {
                  minX = viewW + 6.0,
                  minY = barTop,
                  maxX = viewW + 18.0,
                  maxY = barBot
                },
                fontSizePt = #smallSizePt viz,
                spec = {
                  colorScale = VizScale.Sequential stops,
                  minVal = lo,
                  maxVal = hi,
                  label = label,
                  orientation = VizLegend.Vertical
                }
              })
            end
      val children =
        List.mapPartial (fn x => x) [SOME meshRoot, cbNodeOpt, titleNodeOpt]
    in
      {
        widthPt = totalW,
        heightPt = totalH,
        background = SOME (#background viz),
        root = case children of [c] => c | cs => Draw.Group cs
      }
    end

  fun meshPanel (spec : view_spec) (m : Mesh.t) : VizFigure.panel =
    let
      val nomW = safePos 320.0 (#widthPt spec)
      val nomH = safePos 240.0 (#heightPt spec)
    in
      VizFigure.makePanel {
        sizePt = (nomW, nomH),
        render = fn book => fn {nextTag, overrideSizePt, ...} =>
          let
            val (w, h) =
              case overrideSizePt of
                SOME (ow, oh) => (safePos nomW ow, safePos nomH oh)
              | NONE => (nomW, nomH)
            val adjSpec : view_spec = {
              widthPt = w,
              heightPt = h,
              theme = #theme spec,
              camera = #camera spec,
              shading = #shading spec,
              colorMode = #colorMode spec,
              overlays = #overlays spec,
              hsr = #hsr spec,
              title = #title spec,
              showColorbar = #showColorbar spec
            }
          in
            {
              scene = toDraw book adjSpec m,
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end

  fun fourViewSheet ({theme, panelSizePt = (pw0, ph0), shading, colorMode, title} : {
        theme : MeshDrawTheme.t,
        panelSizePt : real * real,
        shading : Draw3d.shading,
        colorMode : color_mode,
        title : string option
      }) (m : Mesh.t) : VizFigure.t =
    let
      val pw = safePos 160.0 pw0
      val ph = safePos 120.0 ph0
      val cams = fourViewCameras {aspect = pw / ph, margin = 1.18} (Mesh.bounds m)
      fun mkView (lbl, cam) =
        VizFigure.single (meshPanel {
          widthPt = pw,
          heightPt = ph,
          theme = theme,
          camera = SOME cam,
          shading = shading,
          colorMode = colorMode,
          overlays = noOverlays,
          hsr = Draw3d.defaultHsr,
          title = SOME lbl,
          showColorbar = false
        } m)
      val g = VizFigure.grid {rows = 2, cols = 2, gapPt = 10.0} [
        mkView ("Front", #front cams),
        mkView ("Top", #top cams),
        mkView ("Right", #right cams),
        mkView ("Isometric", #iso cams)
      ]
      val themed = VizFigure.withTheme (#base theme) g
    in
      case title of
        NONE => themed
      | SOME t => if String.size t = 0 then themed else VizFigure.withTitle t themed
    end

  fun comparisonSheet ({theme, panelSizePt = (pw0, ph0), shading, title} : {
        theme : MeshDrawTheme.t,
        panelSizePt : real * real,
        shading : Draw3d.shading,
        title : string option
      }) (items : (string * Mesh.t) list) : VizFigure.t =
    let
      val pw = safePos 140.0 pw0
      val ph = safePos 120.0 ph0
      val base =
        case items of
          [] =>
            VizFigure.single (VizFigure.fromScene {
              widthPt = pw,
              heightPt = ph,
              background = SOME (#background (#base theme)),
              root = Draw.Empty
            })
        | _ =>
            let
              val panels = List.map (fn (lbl, m) =>
                VizFigure.single (meshPanel {
                  widthPt = pw,
                  heightPt = ph,
                  theme = theme,
                  camera = NONE,
                  shading = shading,
                  colorMode = SolidColor (#surfaceColor theme),
                  overlays = noOverlays,
                  hsr = Draw3d.defaultHsr,
                  title = SOME lbl,
                  showColorbar = false
                } m)) items
              val n = List.length panels
            in
              if n <= 4 then VizFigure.row 8.0 panels
              else
                let
                  val cols = 4
                  val rows = (n + cols - 1) div cols
                in
                  VizFigure.grid {rows = rows, cols = cols, gapPt = 8.0} panels
                end
            end
      val themed = VizFigure.withTheme (#base theme) base
    in
      case title of
        NONE => themed
      | SOME t => if String.size t = 0 then themed else VizFigure.withTitle t themed
    end
end
