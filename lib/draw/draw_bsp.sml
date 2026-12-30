(* 3D scene extraction, 6-plane homogeneous frustum clipping, directional and
   hemisphere shading, exact 3D BSP vector hidden-surface removal, painter
   depth sort, and supersampled software Z-buffer rasterization
   (docs/plans/lib/plot.md, M10). *)

structure DrawBsp =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d
  structure S = DrawScanline

  datatype shading =
      Unlit
    | FlatDirectional
    | HemisphereSmooth
    | ShadedWireframe of {wireColor : Color.t, wireWidthPt : real}

  datatype hsr_mode =
      BspExactVector of {maxBspFragments : int}
    | DepthSortPainter

  datatype node3d =
      Empty3d
    | Polyline3d of {
        points : G3.point3 vector,
        color : Color.t,
        widthPt : real,
        dash : real list
      }
    | ColoredPolyline3d of {
        points : (G3.point3 * Color.t) vector,
        widthPt : real
      }
    | Polygon3d of {
        vertices : G3.point3 vector,
        fill : Color.t,
        stroke : (Color.t * real) option,
        shading : shading,
        opacity : real
      }
    | Mesh3d of {
        vertices : G3.point3 vector,
        normals : G3.vec3 vector option,
        colors : Color.t vector,
        triangles : (int * int * int) vector,
        shading : shading,
        opacity : real
      }
    | Points3d of {
        points : (G3.point3 * Color.t * real) vector
      }
    | Arrows3d of {
        arrows : {origin : G3.point3, dir : G3.vec3, color : Color.t} vector,
        widthPt : real,
        headSizePt : real
      }
    | Billboard3d of {
        anchor : G3.point3,
        offsetPt : G2.vec,
        node : Draw.node
      }
    | Tagged3d of {id : int, role : string, child : node3d}
    | Group3d of node3d list
    | Transform3d of G3.mat4 * node3d

  type scene3d = {
    widthPt : real,
    heightPt : real,
    background : Color.t option,
    camera : G3.camera,
    lightDir : G3.vec3,
    ambient : real,
    root : node3d
  }

  val defaultHsr : hsr_mode = BspExactVector {maxBspFragments = 200000}
  val maxScene3dDepth : int = 128
  val maxBspDepth : int = 64
  val bspEps : real = 1.0e~6

  (* ---- Numeric and Geometry Helpers ---- *)

  fun clamp01 (x : real) : real =
    if x > 0.0 then (if x < 1.0 then x else 1.0) else 0.0

  fun clampFloor (v : real, lo : int, hi : int) : int =
    if v > Real.fromInt lo then
      if v < Real.fromInt hi then Real.floor v else hi
    else lo

  fun clampCeil (v : real, lo : int, hi : int) : int =
    if v > Real.fromInt lo then
      if v < Real.fromInt hi then Real.ceil v else hi
    else lo

  fun isFinitePt3 ({x, y, z} : G3.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun isFiniteVec3 ({dx, dy, dz} : G3.vec3) : bool =
    Real.isFinite dx andalso Real.isFinite dy andalso Real.isFinite dz

  fun isFiniteMat4 (m : G3.mat4) : bool =
    isFinitePt3 (G3.transformPoint4 (m, G3.origin3))
    andalso isFiniteVec3 (G3.transformVec4 (m, G3.unitX))
    andalso isFiniteVec3 (G3.transformVec4 (m, G3.unitY))
    andalso isFiniteVec3 (G3.transformVec4 (m, G3.unitZ))

  fun makeNormalTransform (m : G3.mat4) : G3.vec3 -> G3.vec3 =
    let
      val c0 = G3.transformVec4 (m, G3.unitX)
      val c1 = G3.transformVec4 (m, G3.unitY)
      val c2 = G3.transformVec4 (m, G3.unitZ)
      val b0 = G3.cross3 (c1, c2)
      val b1 = G3.cross3 (c2, c0)
      val b2 = G3.cross3 (c0, c1)
      val det = G3.dot3 (c0, b0)
      val sign = if det < 0.0 then ~1.0 else 1.0
      val n0 = G3.scale3 (sign, b0)
      val n1 = G3.scale3 (sign, b1)
      val n2 = G3.scale3 (sign, b2)
      val validCof =
        Real.isFinite det andalso Real.abs det > 1.0e~24
        andalso isFiniteVec3 n0 andalso isFiniteVec3 n1 andalso isFiniteVec3 n2
    in
      fn v =>
        let
          val w =
            if validCof then
              G3.addVec3 (G3.scale3 (#dx v, n0),
                G3.addVec3 (G3.scale3 (#dy v, n1), G3.scale3 (#dz v, n2)))
            else
              G3.transformVec4 (m, v)
        in
          if isFiniteVec3 w andalso G3.norm3 w > 1.0e~12 then G3.normalize3 w
          else G3.unitZ
        end
    end

  fun normalizeLight (v : G3.vec3) : G3.vec3 =
    if isFiniteVec3 v andalso G3.norm3 v > 1.0e~9 then G3.normalize3 v
    else G3.normalize3 (G3.vec3 (0.4, 0.7, 0.6))

  fun faceNormal (pts : G3.point3 list) : G3.vec3 =
    case pts of
      v0 :: v1 :: rest =>
        let
          fun accum (prev, [], acc) = acc
            | accum (prev, cur :: tl, acc) =
                accum (cur, tl, G3.addVec3 (acc, G3.cross3 (G3.diff3 (prev, v0), G3.diff3 (cur, v0))))
          val n = accum (v1, rest, G3.zeroVec3)
        in
          if G3.norm3 n > 1.0e~12 then G3.normalize3 n else G3.unitZ
        end
    | _ => G3.unitZ

  fun polyPlane (pts : G3.point3 list) : G3.plane3 option =
    case pts of
      v0 :: v1 :: v2 :: _ =>
        (case G3.planeFromTriangle (v0, v1, v2) of
           SOME pl => SOME pl
         | NONE =>
             let
               val n = faceNormal pts
             in
               if G3.norm3 n > 0.5 then
                 SOME {normal = n, d = ~(G3.dot3 (n, G3.vec3 (#x v0, #y v0, #z v0)))}
               else NONE
             end)
    | _ => NONE

  fun centroid3 (pts : G3.point3 list) : G3.point3 =
    case pts of
      [] => G3.origin3
    | _ =>
        let
          val (sx, sy, sz, cnt) =
            List.foldl (fn ({x, y, z}, (ax, ay, az, n)) => (ax + x, ay + y, az + z, n + 1))
              (0.0, 0.0, 0.0, 0) pts
          val inv = 1.0 / Real.fromInt cnt
        in
          G3.pt3 (sx * inv, sy * inv, sz * inv)
        end

  fun shadeLinearColor (shading : shading, baseCol : Color.t, normal : G3.vec3,
                        pos : G3.point3, eye : G3.point3, upVec : G3.vec3,
                        lightDir : G3.vec3, ambient : real, opacity : real)
      : real * real * real * real =
    let
      val lin = Color.toLinearRgb baseCol
      val opVal = clamp01 opacity
      val a = clamp01 (#a lin * opVal)
      val amb = clamp01 ambient
      val intensity =
        case shading of
          Unlit => 1.0
        | FlatDirectional =>
            let val ndl = Real.abs (G3.dot3 (normal, lightDir))
            in amb + (1.0 - amb) * ndl end
        | ShadedWireframe _ =>
            let val ndl = Real.abs (G3.dot3 (normal, lightDir))
            in amb + (1.0 - amb) * ndl end
        | HemisphereSmooth =>
            let
              val toEye = G3.diff3 (eye, pos)
              val n = if G3.dot3 (normal, toEye) < 0.0 then G3.negVec3 normal else normal
              val hemi = 0.5 + 0.5 * G3.dot3 (n, upVec)
              val diff = Real.max (0.0, G3.dot3 (n, lightDir))
            in
              amb * (0.7 + 0.3 * hemi) + (1.0 - amb) * (0.3 * hemi + 0.7 * diff)
            end
      val r = clamp01 (#r lin * intensity)
      val g = clamp01 (#g lin * intensity)
      val b = clamp01 (#b lin * intensity)
    in
      (r, g, b, a)
    end

  fun linRgbaToColor (r : real, g : real, b : real, a : real) : Color.t =
    Color.fromLinearRgb {r = clamp01 r, g = clamp01 g, b = clamp01 b, a = clamp01 a}

  fun avgColors3 (c0 : Color.t, c1 : Color.t, c2 : Color.t) : Color.t =
    let
      val l0 = Color.toLinearRgb c0
      val l1 = Color.toLinearRgb c1
      val l2 = Color.toLinearRgb c2
    in
      Color.fromLinearRgb {
        r = (#r l0 + #r l1 + #r l2) / 3.0,
        g = (#g l0 + #g l1 + #g l2) / 3.0,
        b = (#b l0 + #b l1 + #b l2) / 3.0,
        a = (#a l0 + #a l1 + #a l2) / 3.0
      }
    end

  fun avgColors2 (c0 : Color.t, c1 : Color.t) : Color.t =
    let
      val l0 = Color.toLinearRgb c0
      val l1 = Color.toLinearRgb c1
    in
      Color.fromLinearRgb {
        r = 0.5 * (#r l0 + #r l1),
        g = 0.5 * (#g l0 + #g l1),
        b = 0.5 * (#b l0 + #b l1),
        a = 0.5 * (#a l0 + #a l1)
      }
    end

  fun pointInFrustum (vp : G3.mat4, p : G3.point3) : bool =
    if not (isFinitePt3 p) then false
    else
      let
        val (xc, yc, zc, wc) = G3.transformHomogeneous4 (vp, p)
      in
        Real.isFinite wc andalso wc > 1.0e~12
        andalso xc >= ~wc - 1.0e~7 andalso xc <= wc + 1.0e~7
        andalso yc >= ~wc - 1.0e~7 andalso yc <= wc + 1.0e~7
        andalso zc >= ~wc - 1.0e~7 andalso zc <= wc + 1.0e~7
      end

  fun ndcDepthOf (vp : G3.mat4, p : G3.point3) : real =
    let
      val (_, _, zc, wc) = G3.transformHomogeneous4 (vp, p)
    in
      if Real.isFinite wc andalso Real.abs wc > 1.0e~12 then zc / wc else 1.0
    end

  (* ---- World-Space Vector Primitives for BSP / Painter Projection ---- *)

  type tag_stack = (int * string) list

  datatype prim =
      PrimPoly of {
        verts : G3.point3 list,
        color : Color.t,
        tags : tag_stack
      }
    | PrimSeg of {
        a : G3.point3,
        b : G3.point3,
        color : Color.t,
        widthPt : real,
        dash : real list,
        tags : tag_stack
      }
    | PrimPoint of {
        pos : G3.point3,
        color : Color.t,
        radiusPt : real,
        tags : tag_stack
      }
    | PrimArrow of {
        origin : G3.point3,
        tip : G3.point3,
        color : Color.t,
        widthPt : real,
        headSizePt : real,
        tags : tag_stack
      }
    | PrimBillboard of {
        anchor : G3.point3,
        offsetPt : G2.vec,
        node : Draw.node,
        tags : tag_stack
      }

  fun primSortRank (p : prim) : int =
    case p of
      PrimPoly _ => 0
    | PrimSeg _ => 1
    | PrimArrow _ => 2
    | PrimPoint _ => 3
    | PrimBillboard _ => 4

  fun primDepth (vp : G3.mat4, p : prim) : real =
    case p of
      PrimPoly {verts, ...} => ndcDepthOf (vp, centroid3 verts)
    | PrimSeg {a, b, ...} => 0.5 * (ndcDepthOf (vp, a) + ndcDepthOf (vp, b))
    | PrimPoint {pos, ...} => ndcDepthOf (vp, pos)
    | PrimArrow {origin, tip, ...} => 0.5 * (ndcDepthOf (vp, origin) + ndcDepthOf (vp, tip))
    | PrimBillboard {anchor, ...} => ndcDepthOf (vp, anchor)

  (* Deterministic stable sort back-to-front (higher NDC z first; coplanar tie by rank) *)
  fun painterSort (vp : G3.mat4, prims : prim list) : prim list =
    let
      fun depthBucket (z : real) : int =
        let
          val zc =
            if not (Real.isFinite z) then 2.0
            else if z < ~2.0 then ~2.0
            else if z > 2.0 then 2.0
            else z
        in
          Real.round (zc * 1.0e7)
        end
      val keyed = List.map (fn p => (depthBucket (primDepth (vp, p)), primSortRank p, p)) prims
      fun cmp ((zb1, r1, _), (zb2, r2, _)) =
        case Int.compare (zb2, zb1) of
          EQUAL => Int.compare (r1, r2)
        | ord => ord
    in
      List.map #3 (ListSort.sort cmp keyed)
    end

  (* ---- Extract Clipped World-Space Primitives from scene3d ---- *)

  fun extractVectorPrims (sc : scene3d, vp : G3.mat4) : prim list =
    let
      val eye = #eye (#camera sc)
      val upVec =
        let val u = #up (#camera sc)
        in if isFiniteVec3 u andalso G3.norm3 u > 1.0e~9 then G3.normalize3 u else G3.unitY end
      val lDir = normalizeLight (#lightDir sc)
      val amb = clamp01 (#ambient sc)
      val out = ref ([] : prim list)
      fun emit p = out := p :: !out

      fun emitClippedSeg (a, b, color, widthPt, dash, tags) =
        if isFinitePt3 a andalso isFinitePt3 b andalso Real.isFinite widthPt andalso widthPt > 0.0 then
          case G3.clipSegmentFrustum vp (a, b) of
            NONE => ()
          | SOME (ca, cb) =>
              emit (PrimSeg {a = ca, b = cb, color = color, widthPt = widthPt, dash = dash, tags = tags})
        else ()

      fun walk (depth : int, m : G3.mat4, tags : tag_stack, n : node3d) : unit =
        if depth > maxScene3dDepth then ()
        else
          case n of
            Empty3d => ()
          | Polyline3d {points, color, widthPt, dash} =>
              let
                val k = Vector.length points
                fun lp i =
                  if i >= k - 1 then ()
                  else
                    let
                      val a = G3.transformPoint4 (m, Vector.sub (points, i))
                      val b = G3.transformPoint4 (m, Vector.sub (points, i + 1))
                    in
                      emitClippedSeg (a, b, color, widthPt, dash, tags);
                      lp (i + 1)
                    end
              in
                if k >= 2 then lp 0 else ()
              end
          | ColoredPolyline3d {points, widthPt} =>
              let
                val k = Vector.length points
                fun lp i =
                  if i >= k - 1 then ()
                  else
                    let
                      val (p0, c0) = Vector.sub (points, i)
                      val (p1, c1) = Vector.sub (points, i + 1)
                      val a = G3.transformPoint4 (m, p0)
                      val b = G3.transformPoint4 (m, p1)
                    in
                      emitClippedSeg (a, b, avgColors2 (c0, c1), widthPt, [], tags);
                      lp (i + 1)
                    end
              in
                if k >= 2 then lp 0 else ()
              end
          | Polygon3d {vertices, fill, stroke, shading, opacity} =>
              let
                val k = Vector.length vertices
              in
                if k < 3 then ()
                else
                  let
                    val wPts = List.tabulate (k, fn i => G3.transformPoint4 (m, Vector.sub (vertices, i)))
                  in
                    if not (List.all isFinitePt3 wPts) then ()
                    else
                      let
                        val norm = faceNormal wPts
                        val cen = centroid3 wPts
                        val col =
                          linRgbaToColor (shadeLinearColor (shading, fill, norm, cen, eye, upVec, lDir, amb, opacity))
                        val clipped = G3.clipPolygonFrustum vp wPts
                      in
                        if List.length clipped >= 3 then
                          (emit (PrimPoly {verts = clipped, color = col, tags = tags});
                           (* Emit polygon boundary strokes as 3D segments so BSP splits never draw interior seams *)
                           let
                             fun emitBoundary (scol, sw) =
                               let
                                 fun edgeLoop i =
                                   if i >= k then ()
                                   else
                                     let
                                       val a = G3.transformPoint4 (m, Vector.sub (vertices, i))
                                       val b = G3.transformPoint4 (m, Vector.sub (vertices, (i + 1) mod k))
                                     in
                                       emitClippedSeg (a, b, scol, sw, [], tags);
                                       edgeLoop (i + 1)
                                     end
                               in
                                 edgeLoop 0
                               end
                           in
                             case stroke of
                               SOME (scol, sw) => emitBoundary (scol, sw)
                             | NONE =>
                                 (case shading of
                                    ShadedWireframe {wireColor, wireWidthPt} => emitBoundary (wireColor, wireWidthPt)
                                  | _ => ())
                           end)
                        else ()
                      end
                  end
              end
          | Mesh3d {vertices, normals, colors, triangles, shading, opacity} =>
              let
                val nV = Vector.length vertices
                val nT = Vector.length triangles
                val nC = Vector.length colors
                val worldVerts = Vector.tabulate (nV, fn i => G3.transformPoint4 (m, Vector.sub (vertices, i)))
                val worldNormsOpt =
                  case normals of
                    NONE => NONE
                  | SOME ns =>
                      if Vector.length ns = nV then
                        let val xformNorm = makeNormalTransform m
                        in SOME (Vector.tabulate (nV, fn i => xformNorm (Vector.sub (ns, i)))) end
                      else NONE
                fun triBaseColor (ti, i0, i1, i2) =
                  if nC = nV then
                    avgColors3 (Vector.sub (colors, i0), Vector.sub (colors, i1), Vector.sub (colors, i2))
                  else if nC = nT then
                    Vector.sub (colors, ti)
                  else if nC >= 1 then
                    Vector.sub (colors, 0)
                  else
                    Color.fromRgb8 (160, 160, 160)
                fun doTri ti =
                  if ti >= nT then ()
                  else
                    let
                      val (i0, i1, i2) = Vector.sub (triangles, ti)
                    in
                      if i0 >= 0 andalso i0 < nV andalso i1 >= 0 andalso i1 < nV
                         andalso i2 >= 0 andalso i2 < nV then
                        let
                          val v0 = Vector.sub (worldVerts, i0)
                          val v1 = Vector.sub (worldVerts, i1)
                          val v2 = Vector.sub (worldVerts, i2)
                        in
                          if isFinitePt3 v0 andalso isFinitePt3 v1 andalso isFinitePt3 v2 then
                            let
                              val norm =
                                case (shading, worldNormsOpt) of
                                  (HemisphereSmooth, SOME wns) =>
                                    let
                                      val s = G3.addVec3 (Vector.sub (wns, i0),
                                                G3.addVec3 (Vector.sub (wns, i1), Vector.sub (wns, i2)))
                                    in if G3.norm3 s > 1.0e~12 then G3.normalize3 s else faceNormal [v0, v1, v2] end
                                | _ => faceNormal [v0, v1, v2]
                              val cen = centroid3 [v0, v1, v2]
                              val baseCol = triBaseColor (ti, i0, i1, i2)
                              val col =
                                linRgbaToColor (shadeLinearColor (shading, baseCol, norm, cen, eye, upVec, lDir, amb, opacity))
                              val clipped = G3.clipPolygonFrustum vp [v0, v1, v2]
                            in
                              if List.length clipped >= 3 then
                                (emit (PrimPoly {verts = clipped, color = col, tags = tags});
                                 case shading of
                                   ShadedWireframe {wireColor, wireWidthPt} =>
                                     (emitClippedSeg (v0, v1, wireColor, wireWidthPt, [], tags);
                                      emitClippedSeg (v1, v2, wireColor, wireWidthPt, [], tags);
                                      emitClippedSeg (v2, v0, wireColor, wireWidthPt, [], tags))
                                 | _ => ())
                              else ()
                            end
                          else ()
                        end
                      else ();
                      doTri (ti + 1)
                    end
              in
                doTri 0
              end
          | Points3d {points} =>
              let
                val k = Vector.length points
                fun lp i =
                  if i >= k then ()
                  else
                    let
                      val (p, col, rPt) = Vector.sub (points, i)
                      val wp = G3.transformPoint4 (m, p)
                    in
                      if Real.isFinite rPt andalso rPt > 0.0 andalso pointInFrustum (vp, wp) then
                        emit (PrimPoint {pos = wp, color = col, radiusPt = rPt, tags = tags})
                      else ();
                      lp (i + 1)
                    end
              in
                lp 0
              end
          | Arrows3d {arrows, widthPt, headSizePt} =>
              let
                val k = Vector.length arrows
                fun lp i =
                  if i >= k then ()
                  else
                    let
                      val {origin, dir, color} = Vector.sub (arrows, i)
                      val wOrig = G3.transformPoint4 (m, origin)
                      val wTip = G3.transformPoint4 (m, G3.add3 (origin, dir))
                    in
                      if isFinitePt3 wOrig andalso isFinitePt3 wTip
                         andalso Real.isFinite widthPt andalso widthPt > 0.0
                         andalso Real.isFinite headSizePt andalso headSizePt >= 0.0 then
                        (case G3.clipSegmentFrustum vp (wOrig, wTip) of
                           NONE => ()
                         | SOME (ca, cb) =>
                             emit (PrimArrow {
                               origin = ca, tip = cb, color = color,
                               widthPt = widthPt, headSizePt = headSizePt, tags = tags
                             }))
                      else ();
                      lp (i + 1)
                    end
              in
                lp 0
              end
          | Billboard3d {anchor, offsetPt, node} =>
              let
                val wA = G3.transformPoint4 (m, anchor)
              in
                if pointInFrustum (vp, wA) then
                  emit (PrimBillboard {anchor = wA, offsetPt = offsetPt, node = node, tags = tags})
                else ()
              end
          | Tagged3d {id, role, child} =>
              walk (depth + 1, m, (id, role) :: tags, child)
          | Group3d ns =>
              List.app (fn c => walk (depth + 1, m, tags, c)) ns
          | Transform3d (tm, child) =>
              if isFiniteMat4 tm then walk (depth + 1, G3.mul4 (m, tm), tags, child)
              else ()

      val () = walk (0, G3.identity4, [], #root sc)
    in
      List.rev (!out)
    end

  (* ---- Exact 3D BSP Tree Construction and Back-to-Front Traversal ---- *)

  datatype bsp_tree =
      BspLeaf of prim list
    | BspNode of {
        plane : G3.plane3,
        coplanar : prim list,
        front : bsp_tree,
        back : bsp_tree
      }

  exception BspFragmentCapHit

  fun chooseSplitPlane (prims : prim list) : G3.plane3 option =
    let
      val polys =
        List.mapPartial (fn PrimPoly {verts, ...} => polyPlane verts | _ => NONE) prims
    in
      case polys of
        [] => NONE
      | [pl] => SOME pl
      | _ =>
          let
            val polyVec = Vector.fromList polys
            val nPolys = Vector.length polyVec
            val primVec = Vector.fromList prims
            val nPrims = Vector.length primVec
            val candStride = Int.max (1, nPolys div 8)
            val testStride = Int.max (1, nPrims div 32)

            fun scorePlane (pl : G3.plane3) : int =
              let
                fun lp (i, splits, front, back) =
                  if i >= nPrims then splits * 4 + Int.abs (front - back)
                  else
                    case Vector.sub (primVec, i) of
                      PrimPoly {verts, ...} =>
                        (case G3.splitPolygonByPlane (pl, bspEps) verts of
                           G3.AllFront => lp (i + testStride, splits, front + 1, back)
                         | G3.AllBack => lp (i + testStride, splits, front, back + 1)
                         | G3.AllCoplanar => lp (i + testStride, splits, front, back)
                         | G3.Split _ => lp (i + testStride, splits + 1, front + 1, back + 1))
                    | _ => lp (i + testStride, splits, front, back)
              in
                lp (0, 0, 0, 0)
              end

            fun pick (i, bestPl, bestScore) =
              if i >= nPolys then SOME bestPl
              else
                let
                  val pl = Vector.sub (polyVec, i)
                  val sc = scorePlane pl
                in
                  if sc < bestScore then pick (i + candStride, pl, sc)
                  else pick (i + candStride, bestPl, bestScore)
                end
            val firstPl = Vector.sub (polyVec, 0)
          in
            pick (candStride, firstPl, scorePlane firstPl)
          end
    end

  fun buildBsp (maxFrags : int, prims : prim list) : bsp_tree option =
    let
      val cap = Int.max (List.length prims, Int.min (500000, Int.max (0, maxFrags)))
      val count = ref (List.length prims)

      fun bumpFrag () =
        let val n = !count + 1
        in
          if n > cap then raise BspFragmentCapHit
          else count := n
        end

      fun build (depth : int, ps : prim list) : bsp_tree =
        if List.length ps <= 1 orelse depth >= maxBspDepth then
          BspLeaf ps
        else
          case chooseSplitPlane ps of
            NONE => BspLeaf ps
          | SOME pl =>
              let
                fun part ([], coRev, frRev, bkRev) =
                      (List.rev coRev, List.rev frRev, List.rev bkRev)
                  | part (p :: rest, coRev, frRev, bkRev) =
                      case p of
                        PrimPoly {verts, color, tags} =>
                          (case G3.splitPolygonByPlane (pl, bspEps) verts of
                             G3.AllCoplanar => part (rest, p :: coRev, frRev, bkRev)
                           | G3.AllFront => part (rest, coRev, p :: frRev, bkRev)
                           | G3.AllBack => part (rest, coRev, frRev, p :: bkRev)
                           | G3.Split {front, back} =>
                               let
                                 val () = bumpFrag ()
                                 val fr' =
                                   if List.length front >= 3 then
                                     PrimPoly {verts = front, color = color, tags = tags} :: frRev
                                   else frRev
                                 val bk' =
                                   if List.length back >= 3 then
                                     PrimPoly {verts = back, color = color, tags = tags} :: bkRev
                                   else bkRev
                               in
                                 part (rest, coRev, fr', bk')
                               end)
                      | PrimSeg {a, b, color, widthPt, dash, tags} =>
                          let
                            val da = G3.signedPlaneDist (pl, a)
                            val db = G3.signedPlaneDist (pl, b)
                          in
                            if Real.abs da <= bspEps andalso Real.abs db <= bspEps then
                              part (rest, p :: coRev, frRev, bkRev)
                            else
                              let val r = G3.splitSegmentByPlane (pl, bspEps) (a, b)
                              in
                                case (#front r, #back r) of
                                  (SOME (fa, fb), SOME (ba, bb)) =>
                                    (bumpFrag ();
                                     part (rest, coRev,
                                       PrimSeg {a = fa, b = fb, color = color, widthPt = widthPt, dash = dash, tags = tags} :: frRev,
                                       PrimSeg {a = ba, b = bb, color = color, widthPt = widthPt, dash = dash, tags = tags} :: bkRev))
                                | (SOME (fa, fb), NONE) =>
                                    part (rest, coRev,
                                      PrimSeg {a = fa, b = fb, color = color, widthPt = widthPt, dash = dash, tags = tags} :: frRev,
                                      bkRev)
                                | (NONE, SOME (ba, bb)) =>
                                    part (rest, coRev, frRev,
                                      PrimSeg {a = ba, b = bb, color = color, widthPt = widthPt, dash = dash, tags = tags} :: bkRev)
                                | (NONE, NONE) => part (rest, coRev, frRev, bkRev)
                              end
                          end
                      | PrimPoint {pos, ...} =>
                          let val d = G3.signedPlaneDist (pl, pos)
                          in
                            if d > bspEps then part (rest, coRev, p :: frRev, bkRev)
                            else if d < ~bspEps then part (rest, coRev, frRev, p :: bkRev)
                            else part (rest, p :: coRev, frRev, bkRev)
                          end
                      | PrimArrow {origin, tip, ...} =>
                          let
                            val d = G3.signedPlaneDist (pl, G3.lerp3 (origin, tip, 0.5))
                          in
                            if d > bspEps then part (rest, coRev, p :: frRev, bkRev)
                            else if d < ~bspEps then part (rest, coRev, frRev, p :: bkRev)
                            else part (rest, p :: coRev, frRev, bkRev)
                          end
                      | PrimBillboard {anchor, ...} =>
                          let val d = G3.signedPlaneDist (pl, anchor)
                          in
                            if d > bspEps then part (rest, coRev, p :: frRev, bkRev)
                            else if d < ~bspEps then part (rest, coRev, frRev, p :: bkRev)
                            else part (rest, p :: coRev, frRev, bkRev)
                          end

                val (co, fr, bk) = part (ps, [], [], [])
              in
                (* Guard against non-shrinking degenerate partition *)
                if List.null co andalso (List.null fr orelse List.null bk) then
                  BspLeaf ps
                else
                  BspNode {
                    plane = pl,
                    coplanar = co,
                    front = build (depth + 1, fr),
                    back = build (depth + 1, bk)
                  }
              end
    in
      SOME (build (0, prims))
      handle BspFragmentCapHit => NONE
    end

  fun traverseBsp (cam : G3.camera, vp : G3.mat4, tree : bsp_tree) : prim list =
    let
      val isPersp = case #projection cam of G3.Perspective _ => true | _ => false
      val viewDiff = G3.diff3 (#eye cam, #target cam)
      val viewToEye =
        if isFiniteVec3 viewDiff andalso G3.norm3 viewDiff > 1.0e~12 then G3.normalize3 viewDiff
        else G3.unitZ
      val eye = #eye cam

      fun eyeSide (pl : G3.plane3) : real =
        if isPersp then G3.signedPlaneDist (pl, eye)
        else G3.dot3 (#normal pl, viewToEye)

      fun walk (BspLeaf ps, acc) =
            List.revAppend (painterSort (vp, ps), acc)
        | walk (BspNode {plane, coplanar, front, back}, acc) =
            let
              val coSorted = painterSort (vp, coplanar)
            in
              if eyeSide plane >= 0.0 then
                let
                  val acc1 = walk (back, acc)
                  val acc2 = List.revAppend (coSorted, acc1)
                in
                  walk (front, acc2)
                end
              else
                let
                  val acc1 = walk (front, acc)
                  val acc2 = List.revAppend (coSorted, acc1)
                in
                  walk (back, acc2)
                end
            end
    in
      List.rev (walk (tree, []))
    end

  (* ---- Emit 2D Draw.node from Ordered World-Space Primitives ---- *)

  fun wrapTags ([], n : Draw.node) : Draw.node = n
    | wrapTags ((id, role) :: rest, n) =
        wrapTags (rest, Draw.Tagged {id = id, role = role, child = n})

  fun primToDrawNode (vp : G3.mat4, viewport : G2.box) (p : prim) : Draw.node option =
    case p of
      PrimPoly {verts, color, tags} =>
        let
          val pts2 =
            List.mapPartial (fn v =>
              case G3.projectPoint (vp, viewport) v of
                SOME (q, _) => SOME q
              | NONE => NONE) verts
        in
          if List.length pts2 < 3 then NONE
          else
            let
              val contours = DrawPath.polygon (Vector.fromList pts2)
              val node = Draw.Fill {contours = contours, rule = Draw.NonZero, paint = Draw.Solid color}
            in
              SOME (wrapTags (tags, node))
            end
        end
    | PrimSeg {a, b, color, widthPt, dash, tags} =>
        (case (G3.projectPoint (vp, viewport) a, G3.projectPoint (vp, viewport) b) of
           (SOME (pa, _), SOME (pb, _)) =>
             let
               val style : DrawPath.stroke_style = {
                 widthPt = widthPt,
                 cap = DrawPath.CapRound,
                 join = DrawPath.JoinRound,
                 dash = dash,
                 dashOffset = 0.0
               }
               val node = Draw.Stroke {
                 contours = [[G2.SegLine (pa, pb)]],
                 style = style,
                 paint = Draw.Solid color
               }
             in
               SOME (wrapTags (tags, node))
             end
         | _ => NONE)
    | PrimPoint {pos, color, radiusPt, tags} =>
        (case G3.projectPoint (vp, viewport) pos of
           SOME (q, _) =>
             let
               val node = Draw.Fill {
                 contours = DrawPath.circle (q, radiusPt),
                 rule = Draw.NonZero,
                 paint = Draw.Solid color
               }
             in
               SOME (wrapTags (tags, node))
             end
         | NONE => NONE)
    | PrimArrow {origin, tip, color, widthPt, headSizePt, tags} =>
        (case (G3.projectPoint (vp, viewport) origin, G3.projectPoint (vp, viewport) tip) of
           (SOME (p0, _), SOME (p1, _)) =>
             let
               val style : DrawPath.stroke_style = {
                 widthPt = widthPt,
                 cap = DrawPath.CapButt,
                 join = DrawPath.JoinMiter 4.0,
                 dash = [],
                 dashOffset = 0.0
               }
               val shaft = Draw.Stroke {
                 contours = [[G2.SegLine (p0, p1)]],
                 style = style,
                 paint = Draw.Solid color
               }
               val dx = #x p1 - #x p0
               val dy = #y p1 - #y p0
               val len = Math.sqrt (dx * dx + dy * dy)
               val node =
                 if headSizePt <= 0.0 orelse len <= 1.0e~6 then shaft
                 else
                   let
                     val ux = dx / len
                     val uy = dy / len
                     val nx = ~uy
                     val ny = ux
                     val basePt = G2.pt (#x p1 - ux * headSizePt, #y p1 - uy * headSizePt)
                     val halfW = 0.45 * headSizePt
                     val h1 = G2.pt (#x basePt + nx * halfW, #y basePt + ny * halfW)
                     val h2 = G2.pt (#x basePt - nx * halfW, #y basePt - ny * halfW)
                     val head = Draw.Fill {
                       contours = DrawPath.polygon (Vector.fromList [p1, h1, h2]),
                       rule = Draw.NonZero,
                       paint = Draw.Solid color
                     }
                   in
                     Draw.Group [shaft, head]
                   end
             in
               SOME (wrapTags (tags, node))
             end
         | _ => NONE)
    | PrimBillboard {anchor, offsetPt, node, tags} =>
        (case G3.projectPoint (vp, viewport) anchor of
           SOME (q, _) =>
             let
               val tx = #x q + #dx offsetPt
               val ty = #y q + #dy offsetPt
             in
               SOME (wrapTags (tags, Draw.translate (tx, ty) node))
             end
         | NONE => NONE)

  fun projectTo2d (hsr : hsr_mode) (sc : scene3d) : Draw.scene =
    let
      val vp = G3.viewProjMatrix (#camera sc)
      val viewport : G2.box = {minX = 0.0, minY = 0.0, maxX = #widthPt sc, maxY = #heightPt sc}
      val prims = extractVectorPrims (sc, vp)
      val ordered =
        case hsr of
          DepthSortPainter => painterSort (vp, prims)
        | BspExactVector {maxBspFragments} =>
            (case buildBsp (maxBspFragments, prims) of
               SOME tree => traverseBsp (#camera sc, vp, tree)
             | NONE => painterSort (vp, prims))
      val nodes = List.mapPartial (primToDrawNode (vp, viewport)) ordered
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = Draw.Group nodes
      }
    end

  (* ---- Supersampled Software Z-Buffer Direct Rasterizer ---- *)

  (* 4D homogeneous clip-space vertex carrying unpremultiplied linear sRGB color + alpha *)
  type clip_vert = {
    xc : real, yc : real, zc : real, wc : real,
    r : real, g : real, b : real, a : real
  }

  fun lerpClipVert (a : clip_vert, b : clip_vert, t : real) : clip_vert = {
    xc = #xc a + t * (#xc b - #xc a),
    yc = #yc a + t * (#yc b - #yc a),
    zc = #zc a + t * (#zc b - #zc a),
    wc = #wc a + t * (#wc b - #wc a),
    r = #r a + t * (#r b - #r a),
    g = #g a + t * (#g b - #g a),
    b = #b a + t * (#b b - #b a),
    a = #a a + t * (#a b - #a a)
  }

  fun clipPlaneDist (planeIdx : int, v : clip_vert) : real =
    case planeIdx of
      0 => #wc v + #xc v  (* left *)
    | 1 => #wc v - #xc v  (* right *)
    | 2 => #wc v + #yc v  (* bottom *)
    | 3 => #wc v - #yc v  (* top *)
    | 4 => #wc v + #zc v  (* near *)
    | _ => #wc v - #zc v  (* far *)

  fun clipPolyAgainstPlane (planeIdx : int, poly : clip_vert list) : clip_vert list =
    case poly of
      [] => []
    | first :: _ =>
        let
          fun lastOf [x] = x
            | lastOf (_ :: xs) = lastOf xs
            | lastOf [] = first
          val initPrev = lastOf poly
          val initPrevD = clipPlaneDist (planeIdx, initPrev)

          fun step ([], _, _, acc) = List.rev acc
            | step (cur :: rest, prev, prevD, acc) =
                let
                  val curD = clipPlaneDist (planeIdx, cur)
                in
                  if not (Real.isFinite prevD andalso Real.isFinite curD) then []
                  else
                    let
                      val prevIn = prevD >= ~1.0e~9
                      val curIn = curD >= ~1.0e~9
                      val acc' =
                        if prevIn andalso curIn then
                          cur :: acc
                        else if prevIn andalso not curIn then
                          let val denom = prevD - curD
                              val t = if Real.abs denom <= 1.0e~15 then 0.0 else prevD / denom
                          in lerpClipVert (prev, cur, clamp01 t) :: acc end
                        else if not prevIn andalso curIn then
                          let val denom = prevD - curD
                              val t = if Real.abs denom <= 1.0e~15 then 0.0 else prevD / denom
                          in cur :: lerpClipVert (prev, cur, clamp01 t) :: acc end
                        else
                          acc
                    in
                      step (rest, cur, curD, acc')
                    end
                end
        in
          if not (Real.isFinite initPrevD) then []
          else step (poly, initPrev, initPrevD, [])
        end

  fun clipPolyFrustum4d (poly : clip_vert list) : clip_vert list =
    let
      fun loop (pIdx, cur) =
        if pIdx >= 6 orelse List.length cur < 3 then cur
        else loop (pIdx + 1, clipPolyAgainstPlane (pIdx, cur))
    in
      loop (0, poly)
    end

  fun clipSegFrustum4d (a : clip_vert, b : clip_vert) : (clip_vert * clip_vert) option =
    let
      fun loop (pIdx, t0, t1) =
        if pIdx >= 6 then SOME (lerpClipVert (a, b, t0), lerpClipVert (a, b, t1))
        else
          let
            val da = clipPlaneDist (pIdx, a)
            val db = clipPlaneDist (pIdx, b)
          in
            if not (Real.isFinite da andalso Real.isFinite db) then NONE
            else
              let
                val d0 = da + t0 * (db - da)
                val d1 = da + t1 * (db - da)
              in
                if d0 < ~1.0e~9 andalso d1 < ~1.0e~9 then NONE
                else if d0 >= ~1.0e~9 andalso d1 >= ~1.0e~9 then loop (pIdx + 1, t0, t1)
                else
                  let
                    val denom = da - db
                    val tHit = if Real.abs denom <= 1.0e~15 then t0 else clamp01 (da / denom)
                  in
                    if d0 < ~1.0e~9 then
                      let val nt0 = Real.max (t0, tHit)
                      in if nt0 > t1 + 1.0e~9 then NONE else loop (pIdx + 1, nt0, t1) end
                    else
                      let val nt1 = Real.min (t1, tHit)
                      in if t0 > nt1 + 1.0e~9 then NONE else loop (pIdx + 1, t0, nt1) end
                  end
              end
          end
    in
      loop (0, 0.0, 1.0)
    end

  fun makeClipVert (vp : G3.mat4, p : G3.point3, (r, g, b, a) : real * real * real * real) : clip_vert =
    let
      val (xc, yc, zc, wc) = G3.transformHomogeneous4 (vp, p)
    in
      {xc = xc, yc = yc, zc = zc, wc = wc, r = r, g = g, b = b, a = a}
    end

  type screen_tri = {
    x0 : real, y0 : real, z0 : real, iw0 : real, r0 : real, g0 : real, b0 : real, a0 : real,
    x1 : real, y1 : real, z1 : real, iw1 : real, r1 : real, g1 : real, b1 : real, a1 : real,
    x2 : real, y2 : real, z2 : real, iw2 : real, r2 : real, g2 : real, b2 : real, a2 : real,
    avgZ : real
  }

  fun projectClipVert (ssWf : real, ssHf : real, v : clip_vert)
      : (real * real * real * real) option =
    if not (Real.isFinite (#wc v)) orelse #wc v <= 1.0e~12 then NONE
    else
      let
        val iw = 1.0 / #wc v
        val sx = (#xc v * iw * 0.5 + 0.5) * ssWf
        val sy = (0.5 - #yc v * iw * 0.5) * ssHf
        val sz = #zc v * iw
      in
        if Real.isFinite sx andalso Real.isFinite sy andalso Real.isFinite sz then
          SOME (sx, sy, sz, iw)
        else NONE
      end

  fun rasterizeZBuffer (cfg : {dpi : real, supersample : int})
                       (sc : scene3d) : Image.t =
    let
      val opts : S.options = {
        dpi = #dpi cfg,
        tolerancePx = 0.05,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = S.defaultLimits
      }
      val {w = outW, h = outH, ptToPx, ...} =
        S.validateDimensions (opts, #widthPt sc, #heightPt sc)
      val rawSs = Int.max (1, Int.min (4, #supersample cfg))
      (* Ensure supersampled buffer stays within maxPixels *)
      fun fitSs s =
        if s <= 1 then 1
        else
          let
            val sw = outW * s
            val sh = outH * s
            val pix = IntInf.* (IntInf.fromInt sw, IntInf.fromInt sh)
          in
            if sw <= #maxWidthPx S.defaultLimits
               andalso sh <= #maxHeightPx S.defaultLimits
               andalso IntInf.<= (pix, IntInf.fromInt (#maxPixels S.defaultLimits))
               andalso IntInf.<= (IntInf.* (IntInf.fromInt 4, pix), IntInf.fromInt Array.maxLen)
            then s
            else fitSs (s - 1)
          end
      val ss = fitSs rawSs
      val ssW = outW * ss
      val ssH = outH * ss
      val ssWf = #widthPt sc * ptToPx * Real.fromInt ss
      val ssHf = #heightPt sc * ptToPx * Real.fromInt ss
      val scalePx = ptToPx * Real.fromInt ss

      val ssCv = S.createCanvas (0, 0, ssW, ssH)
      val () =
        case #background sc of
          NONE => ()
        | SOME bg => S.fillCanvas (ssCv, bg)
      val colorBuf = #data ssCv
      val zBuf = Array.array (ssW * ssH, 2.0)

      val vp = G3.viewProjMatrix (#camera sc)
      val eye = #eye (#camera sc)
      val upVec =
        let val u = #up (#camera sc)
        in if isFiniteVec3 u andalso G3.norm3 u > 1.0e~9 then G3.normalize3 u else G3.unitY end
      val lDir = normalizeLight (#lightDir sc)
      val amb = clamp01 (#ambient sc)
      val viewport : G2.box = {minX = 0.0, minY = 0.0, maxX = #widthPt sc, maxY = #heightPt sc}

      val transTris = ref ([] : screen_tri list)
      val billboards = ref ([] : Draw.node list)

      fun rasterTri (t : screen_tri, writeZ : bool) : unit =
        let
          val x0 = #x0 t; val y0 = #y0 t; val z0 = #z0 t; val iw0 = #iw0 t
          val x1 = #x1 t; val y1 = #y1 t; val z1 = #z1 t; val iw1 = #iw1 t
          val x2 = #x2 t; val y2 = #y2 t; val z2 = #z2 t; val iw2 = #iw2 t
          val area = (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0)
        in
          if Real.abs area <= 1.0e~9 then ()
          else
            let
              val invArea = 1.0 / area
              val minX = clampFloor (Real.min (x0, Real.min (x1, x2)), 0, ssW)
              val maxX = clampCeil (Real.max (x0, Real.max (x1, x2)), ~1, ssW - 1)
              val minY = clampFloor (Real.min (y0, Real.min (y1, y2)), 0, ssH)
              val maxY = clampCeil (Real.max (y0, Real.max (y1, y2)), ~1, ssH - 1)

              fun row py =
                if py > maxY then ()
                else
                  let
                    val pfy = Real.fromInt py + 0.5
                    val rowOff = py * ssW
                    fun col px =
                      if px > maxX then ()
                      else
                        let
                          val pfx = Real.fromInt px + 0.5
                          val w0 = ((x1 - pfx) * (y2 - pfy) - (y1 - pfy) * (x2 - pfx)) * invArea
                          val w1 = ((x2 - pfx) * (y0 - pfy) - (y2 - pfy) * (x0 - pfx)) * invArea
                          val w2 = 1.0 - w0 - w1
                        in
                          if w0 >= ~1.0e~7 andalso w1 >= ~1.0e~7 andalso w2 >= ~1.0e~7 then
                            let
                              val z = w0 * z0 + w1 * z1 + w2 * z2
                              val idx = rowOff + px
                            in
                              if z < Array.sub (zBuf, idx) then
                                let
                                  val c0 = Real.max (0.0, w0)
                                  val c1 = Real.max (0.0, w1)
                                  val c2 = Real.max (0.0, w2)
                                  val ww0 = c0 * iw0
                                  val ww1 = c1 * iw1
                                  val ww2 = c2 * iw2
                                  val wSum = ww0 + ww1 + ww2
                                  val (r, g, b, a) =
                                    if Real.isFinite wSum andalso wSum > 1.0e~30 then
                                      let val invW = 1.0 / wSum
                                      in
                                        (clamp01 ((ww0 * #r0 t + ww1 * #r1 t + ww2 * #r2 t) * invW),
                                         clamp01 ((ww0 * #g0 t + ww1 * #g1 t + ww2 * #g2 t) * invW),
                                         clamp01 ((ww0 * #b0 t + ww1 * #b1 t + ww2 * #b2 t) * invW),
                                         clamp01 ((ww0 * #a0 t + ww1 * #a1 t + ww2 * #a2 t) * invW))
                                      end
                                    else
                                      (clamp01 (c0 * #r0 t + c1 * #r1 t + c2 * #r2 t),
                                       clamp01 (c0 * #g0 t + c1 * #g1 t + c2 * #g2 t),
                                       clamp01 (c0 * #b0 t + c1 * #b1 t + c2 * #b2 t),
                                       clamp01 (c0 * #a0 t + c1 * #a1 t + c2 * #a2 t))
                                in
                                  if writeZ then
                                    (Array.update (zBuf, idx, z);
                                     let val k = idx * 4
                                     in
                                       Array.update (colorBuf, k, r * a);
                                       Array.update (colorBuf, k + 1, g * a);
                                       Array.update (colorBuf, k + 2, b * a);
                                       Array.update (colorBuf, k + 3, a)
                                     end)
                                  else
                                    S.compositePixelSrcOver (colorBuf, idx * 4, r * a, g * a, b * a, a)
                                end
                              else ()
                            end
                          else ();
                          col (px + 1)
                        end
                  in
                    col minX;
                    row (py + 1)
                  end
            in
              if minX <= maxX andalso minY <= maxY then row minY else ()
            end
        end

      fun submitClippedPoly (cVerts : clip_vert list) : unit =
        let
          val clipped = clipPolyFrustum4d cVerts
        in
          case clipped of
            v0 :: rest =>
              (case projectClipVert (ssWf, ssHf, v0) of
                 NONE => ()
               | SOME (x0, y0, z0, iw0) =>
                   let
                     fun fan [] = ()
                       | fan [_] = ()
                       | fan (v1 :: (tl as (v2 :: _))) =
                           (case (projectClipVert (ssWf, ssHf, v1), projectClipVert (ssWf, ssHf, v2)) of
                              (SOME (x1, y1, z1, iw1), SOME (x2, y2, z2, iw2)) =>
                                let
                                  val tri : screen_tri = {
                                    x0 = x0, y0 = y0, z0 = z0, iw0 = iw0,
                                    r0 = #r v0, g0 = #g v0, b0 = #b v0, a0 = #a v0,
                                    x1 = x1, y1 = y1, z1 = z1, iw1 = iw1,
                                    r1 = #r v1, g1 = #g v1, b1 = #b v1, a1 = #a v1,
                                    x2 = x2, y2 = y2, z2 = z2, iw2 = iw2,
                                    r2 = #r v2, g2 = #g v2, b2 = #b v2, a2 = #a v2,
                                    avgZ = (z0 + z1 + z2) / 3.0
                                  }
                                  val isOpaque =
                                    #a v0 >= 1.0 - 1.0e~6 andalso #a v1 >= 1.0 - 1.0e~6 andalso #a v2 >= 1.0 - 1.0e~6
                                in
                                  if isOpaque then rasterTri (tri, true)
                                  else transTris := tri :: !transTris
                                end
                            | _ => ();
                            fan tl)
                   in
                     fan rest
                   end)
          | [] => ()
        end

      fun rasterSeg4d (a : clip_vert, b : clip_vert, widthPt : real) : unit =
        if not (Real.isFinite widthPt) orelse widthPt <= 0.0 then ()
        else
          case clipSegFrustum4d (a, b) of
            NONE => ()
          | SOME (ca, cb) =>
              (case (projectClipVert (ssWf, ssHf, ca), projectClipVert (ssWf, ssHf, cb)) of
                 (SOME (x0, y0, z0, _), SOME (x1, y1, z1, _)) =>
                   let
                     val halfR = Real.max (0.5, 0.5 * widthPt * scalePx)
                     val halfR2 = halfR * halfR
                     val dx = x1 - x0
                     val dy = y1 - y0
                     val lenSq = dx * dx + dy * dy
                     val minX = clampFloor (Real.min (x0, x1) - halfR, 0, ssW)
                     val maxX = clampCeil (Real.max (x0, x1) + halfR, ~1, ssW - 1)
                     val minY = clampFloor (Real.min (y0, y1) - halfR, 0, ssH)
                     val maxY = clampCeil (Real.max (y0, y1) + halfR, ~1, ssH - 1)
                     val bias = 2.0e~4

                     fun row py =
                       if py > maxY then ()
                       else
                         let
                           val pfy = Real.fromInt py + 0.5
                           val rowOff = py * ssW
                           fun col px =
                             if px > maxX then ()
                             else
                               let
                                 val pfx = Real.fromInt px + 0.5
                                 val t =
                                   if lenSq <= 1.0e~12 then 0.0
                                   else clamp01 (((pfx - x0) * dx + (pfy - y0) * dy) / lenSq)
                                 val ex = pfx - (x0 + t * dx)
                                 val ey = pfy - (y0 + t * dy)
                               in
                                 if ex * ex + ey * ey <= halfR2 then
                                   let
                                     val z = z0 + t * (z1 - z0) - bias
                                     val idx = rowOff + px
                                   in
                                     if z < Array.sub (zBuf, idx) then
                                       let
                                         val r = clamp01 (#r ca + t * (#r cb - #r ca))
                                         val g = clamp01 (#g ca + t * (#g cb - #g ca))
                                         val bl = clamp01 (#b ca + t * (#b cb - #b ca))
                                         val al = clamp01 (#a ca + t * (#a cb - #a ca))
                                       in
                                         if al >= 1.0 - 1.0e~6 then
                                           (Array.update (zBuf, idx, z);
                                            let val k = idx * 4
                                            in
                                              Array.update (colorBuf, k, r);
                                              Array.update (colorBuf, k + 1, g);
                                              Array.update (colorBuf, k + 2, bl);
                                              Array.update (colorBuf, k + 3, 1.0)
                                            end)
                                         else
                                           S.compositePixelSrcOver (colorBuf, idx * 4, r * al, g * al, bl * al, al)
                                       end
                                     else ()
                                   end
                                 else ();
                                 col (px + 1)
                               end
                         in
                           col minX;
                           row (py + 1)
                         end
                   in
                     if minX <= maxX andalso minY <= maxY then row minY else ()
                   end
               | _ => ())

      fun rasterPoint3d (p : G3.point3, col : Color.t, radiusPt : real) : unit =
        if not (Real.isFinite radiusPt) orelse radiusPt <= 0.0 orelse not (pointInFrustum (vp, p)) then ()
        else
          let
            val l = Color.toLinearRgb col
            val cv = makeClipVert (vp, p, (clamp01 (#r l), clamp01 (#g l), clamp01 (#b l), clamp01 (#a l)))
          in
            case projectClipVert (ssWf, ssHf, cv) of
              NONE => ()
            | SOME (cx, cy, cz, _) =>
                let
                  val rad = Real.max (0.5, radiusPt * scalePx)
                  val rad2 = rad * rad
                  val z = cz - 2.0e~4
                  val minX = clampFloor (cx - rad, 0, ssW)
                  val maxX = clampCeil (cx + rad, ~1, ssW - 1)
                  val minY = clampFloor (cy - rad, 0, ssH)
                  val maxY = clampCeil (cy + rad, ~1, ssH - 1)
                  val r = #r cv; val g = #g cv; val b = #b cv; val a = #a cv
                  fun row py =
                    if py > maxY then ()
                    else
                      let
                        val dy = Real.fromInt py + 0.5 - cy
                        val rowOff = py * ssW
                        fun colLoop px =
                          if px > maxX then ()
                          else
                            let val dx = Real.fromInt px + 0.5 - cx
                            in
                              if dx * dx + dy * dy <= rad2 then
                                let val idx = rowOff + px
                                in
                                  if z < Array.sub (zBuf, idx) then
                                    if a >= 1.0 - 1.0e~6 then
                                      (Array.update (zBuf, idx, z);
                                       let val k = idx * 4
                                       in
                                         Array.update (colorBuf, k, r);
                                         Array.update (colorBuf, k + 1, g);
                                         Array.update (colorBuf, k + 2, b);
                                         Array.update (colorBuf, k + 3, 1.0)
                                       end)
                                    else
                                      S.compositePixelSrcOver (colorBuf, idx * 4, r * a, g * a, b * a, a)
                                  else ()
                                end
                              else ();
                              colLoop (px + 1)
                            end
                      in
                        colLoop minX;
                        row (py + 1)
                      end
                in
                  if minX <= maxX andalso minY <= maxY then row minY else ()
                end
          end

      fun colLin (c : Color.t) : real * real * real * real =
        let val l = Color.toLinearRgb c
        in (clamp01 (#r l), clamp01 (#g l), clamp01 (#b l), clamp01 (#a l)) end

      fun walk (depth : int, m : G3.mat4, n : node3d) : unit =
        if depth > maxScene3dDepth then ()
        else
          case n of
            Empty3d => ()
          | Polyline3d {points, color, widthPt, ...} =>
              let
                val k = Vector.length points
                val cl = colLin color
                fun lp i =
                  if i >= k - 1 then ()
                  else
                    let
                      val a = G3.transformPoint4 (m, Vector.sub (points, i))
                      val b = G3.transformPoint4 (m, Vector.sub (points, i + 1))
                    in
                      if isFinitePt3 a andalso isFinitePt3 b then
                        rasterSeg4d (makeClipVert (vp, a, cl), makeClipVert (vp, b, cl), widthPt)
                      else ();
                      lp (i + 1)
                    end
              in
                if k >= 2 then lp 0 else ()
              end
          | ColoredPolyline3d {points, widthPt} =>
              let
                val k = Vector.length points
                fun lp i =
                  if i >= k - 1 then ()
                  else
                    let
                      val (p0, c0) = Vector.sub (points, i)
                      val (p1, c1) = Vector.sub (points, i + 1)
                      val a = G3.transformPoint4 (m, p0)
                      val b = G3.transformPoint4 (m, p1)
                    in
                      if isFinitePt3 a andalso isFinitePt3 b then
                        rasterSeg4d (makeClipVert (vp, a, colLin c0), makeClipVert (vp, b, colLin c1), widthPt)
                      else ();
                      lp (i + 1)
                    end
              in
                if k >= 2 then lp 0 else ()
              end
          | Polygon3d {vertices, fill, stroke, shading, opacity} =>
              let
                val k = Vector.length vertices
              in
                if k < 3 then ()
                else
                  let
                    val wPts = List.tabulate (k, fn i => G3.transformPoint4 (m, Vector.sub (vertices, i)))
                  in
                    if not (List.all isFinitePt3 wPts) then ()
                    else
                      let
                        val norm = faceNormal wPts
                        val cen = centroid3 wPts
                        val shaded = shadeLinearColor (shading, fill, norm, cen, eye, upVec, lDir, amb, opacity)
                        val cVerts = List.map (fn p => makeClipVert (vp, p, shaded)) wPts
                        val () = submitClippedPoly cVerts
                        fun drawEdges (scol, sw) =
                          let
                            val scl = colLin scol
                            fun elp i =
                              if i >= k then ()
                              else
                                let
                                  val a = G3.transformPoint4 (m, Vector.sub (vertices, i))
                                  val b = G3.transformPoint4 (m, Vector.sub (vertices, (i + 1) mod k))
                                in
                                  rasterSeg4d (makeClipVert (vp, a, scl), makeClipVert (vp, b, scl), sw);
                                  elp (i + 1)
                                end
                          in elp 0 end
                      in
                        case stroke of
                          SOME (scol, sw) => drawEdges (scol, sw)
                        | NONE =>
                            (case shading of
                               ShadedWireframe {wireColor, wireWidthPt} => drawEdges (wireColor, wireWidthPt)
                             | _ => ())
                      end
                  end
              end
          | Mesh3d {vertices, normals, colors, triangles, shading, opacity} =>
              let
                val nV = Vector.length vertices
                val nT = Vector.length triangles
                val nC = Vector.length colors
                val worldVerts = Vector.tabulate (nV, fn i => G3.transformPoint4 (m, Vector.sub (vertices, i)))
                val worldNormsOpt =
                  case normals of
                    NONE => NONE
                  | SOME ns =>
                      if Vector.length ns = nV then
                        let val xformNorm = makeNormalTransform m
                        in SOME (Vector.tabulate (nV, fn i => xformNorm (Vector.sub (ns, i)))) end
                      else NONE
                fun vertBaseCol (ti, vi) =
                  if nC = nV then Vector.sub (colors, vi)
                  else if nC = nT then Vector.sub (colors, ti)
                  else if nC >= 1 then Vector.sub (colors, 0)
                  else Color.fromRgb8 (160, 160, 160)
                fun doTri ti =
                  if ti >= nT then ()
                  else
                    let val (i0, i1, i2) = Vector.sub (triangles, ti)
                    in
                      if i0 >= 0 andalso i0 < nV andalso i1 >= 0 andalso i1 < nV
                         andalso i2 >= 0 andalso i2 < nV then
                        let
                          val v0 = Vector.sub (worldVerts, i0)
                          val v1 = Vector.sub (worldVerts, i1)
                          val v2 = Vector.sub (worldVerts, i2)
                        in
                          if isFinitePt3 v0 andalso isFinitePt3 v1 andalso isFinitePt3 v2 then
                            let
                              val fNorm = faceNormal [v0, v1, v2]
                              fun vNorm vi =
                                case (shading, worldNormsOpt) of
                                  (HemisphereSmooth, SOME wns) => Vector.sub (wns, vi)
                                | _ => fNorm
                              val c0 = shadeLinearColor (shading, vertBaseCol (ti, i0), vNorm i0, v0, eye, upVec, lDir, amb, opacity)
                              val c1 = shadeLinearColor (shading, vertBaseCol (ti, i1), vNorm i1, v1, eye, upVec, lDir, amb, opacity)
                              val c2 = shadeLinearColor (shading, vertBaseCol (ti, i2), vNorm i2, v2, eye, upVec, lDir, amb, opacity)
                            in
                              submitClippedPoly [
                                makeClipVert (vp, v0, c0),
                                makeClipVert (vp, v1, c1),
                                makeClipVert (vp, v2, c2)
                              ];
                              case shading of
                                ShadedWireframe {wireColor, wireWidthPt} =>
                                  let val wcl = colLin wireColor
                                      val cv0 = makeClipVert (vp, v0, wcl)
                                      val cv1 = makeClipVert (vp, v1, wcl)
                                      val cv2 = makeClipVert (vp, v2, wcl)
                                  in
                                    rasterSeg4d (cv0, cv1, wireWidthPt);
                                    rasterSeg4d (cv1, cv2, wireWidthPt);
                                    rasterSeg4d (cv2, cv0, wireWidthPt)
                                  end
                              | _ => ()
                            end
                          else ()
                        end
                      else ();
                      doTri (ti + 1)
                    end
              in
                doTri 0
              end
          | Points3d {points} =>
              let
                val k = Vector.length points
                fun lp i =
                  if i >= k then ()
                  else
                    let val (p, col, rPt) = Vector.sub (points, i)
                    in rasterPoint3d (G3.transformPoint4 (m, p), col, rPt); lp (i + 1) end
              in lp 0 end
          | Arrows3d {arrows, widthPt, headSizePt} =>
              let
                val k = Vector.length arrows
                fun lp i =
                  if i >= k then ()
                  else
                    let
                      val {origin, dir, color} = Vector.sub (arrows, i)
                      val wOrig = G3.transformPoint4 (m, origin)
                      val wTip = G3.transformPoint4 (m, G3.add3 (origin, dir))
                      val cl = colLin color
                    in
                      if isFinitePt3 wOrig andalso isFinitePt3 wTip then
                        let
                          val cv0 = makeClipVert (vp, wOrig, cl)
                          val cv1 = makeClipVert (vp, wTip, cl)
                          val () = rasterSeg4d (cv0, cv1, widthPt)
                        in
                          if headSizePt > 0.0 andalso Real.isFinite headSizePt then
                            case clipSegFrustum4d (cv0, cv1) of
                              SOME (ca, cb) =>
                                (case (projectClipVert (ssWf, ssHf, ca), projectClipVert (ssWf, ssHf, cb)) of
                                   (SOME (x0, y0, _, _), SOME (x1, y1, z1, _)) =>
                                     let
                                       val dx = x1 - x0; val dy = y1 - y0
                                       val len = Math.sqrt (dx * dx + dy * dy)
                                     in
                                       if len > 1.0e~6 then
                                         let
                                           val ux = dx / len; val uy = dy / len
                                           val nx = ~uy; val ny = ux
                                           val hs = headSizePt * scalePx
                                           val bx = x1 - ux * hs; val by = y1 - uy * hs
                                           val hw = 0.45 * hs
                                           val zb = z1 - 2.0e~4
                                           val (r, g, b, a) = cl
                                           val tri : screen_tri = {
                                             x0 = x1, y0 = y1, z0 = zb, iw0 = 1.0, r0 = r, g0 = g, b0 = b, a0 = a,
                                             x1 = bx + nx * hw, y1 = by + ny * hw, z1 = zb, iw1 = 1.0, r1 = r, g1 = g, b1 = b, a1 = a,
                                             x2 = bx - nx * hw, y2 = by - ny * hw, z2 = zb, iw2 = 1.0, r2 = r, g2 = g, b2 = b, a2 = a,
                                             avgZ = zb
                                           }
                                         in
                                           rasterTri (tri, a >= 1.0 - 1.0e~6)
                                         end
                                       else ()
                                     end
                                 | _ => ())
                            | NONE => ()
                          else ()
                        end
                      else ();
                      lp (i + 1)
                    end
              in lp 0 end
          | Billboard3d {anchor, offsetPt, node} =>
              let val wA = G3.transformPoint4 (m, anchor)
              in
                if pointInFrustum (vp, wA) then
                  case G3.projectPoint (vp, viewport) wA of
                    SOME (q, _) =>
                      billboards := Draw.translate (#x q + #dx offsetPt, #y q + #dy offsetPt) node :: !billboards
                  | NONE => ()
                else ()
              end
          | Tagged3d {child, ...} => walk (depth + 1, m, child)
          | Group3d ns => List.app (fn c => walk (depth + 1, m, c)) ns
          | Transform3d (tm, child) =>
              if isFiniteMat4 tm then walk (depth + 1, G3.mul4 (m, tm), child) else ()

      val () = walk (0, G3.identity4, #root sc)

      (* Sort and blend translucent triangles back-to-front against opaque Z-buffer *)
      val () =
        let
          fun cmp (x : screen_tri, y : screen_tri) =
            if #avgZ x > #avgZ y then LESS
            else if #avgZ x < #avgZ y then GREATER
            else EQUAL
        in
          List.app (fn t => rasterTri (t, false)) (ListSort.sort cmp (!transTris))
        end

      (* Downsample ss x ss linear-sRGB canvas to outW x outH *)
      val finalCv =
        if ss = 1 then ssCv
        else
          let
            val dst = S.createCanvas (0, 0, outW, outH)
            val dstData = #data dst
            val invS2 = 1.0 / Real.fromInt (ss * ss)
            fun row y =
              if y >= outH then ()
              else
                let
                  fun col x =
                    if x >= outW then ()
                    else
                      let
                        fun sumSub (sy, rAcc, gAcc, bAcc, aAcc) =
                          if sy >= ss then (rAcc, gAcc, bAcc, aAcc)
                          else
                            let
                              val sRow = (y * ss + sy) * ssW
                              fun sumX (sx, ra, ga, ba, aa) =
                                if sx >= ss then (ra, ga, ba, aa)
                                else
                                  let val k = (sRow + x * ss + sx) * 4
                                  in
                                    sumX (sx + 1,
                                          ra + Array.sub (colorBuf, k),
                                          ga + Array.sub (colorBuf, k + 1),
                                          ba + Array.sub (colorBuf, k + 2),
                                          aa + Array.sub (colorBuf, k + 3))
                                  end
                              val (ra, ga, ba, aa) = sumX (0, rAcc, gAcc, bAcc, aAcc)
                            in
                              sumSub (sy + 1, ra, ga, ba, aa)
                            end
                        val (rS, gS, bS, aS) = sumSub (0, 0.0, 0.0, 0.0, 0.0)
                        val dk = (y * outW + x) * 4
                      in
                        Array.update (dstData, dk, rS * invS2);
                        Array.update (dstData, dk + 1, gS * invS2);
                        Array.update (dstData, dk + 2, bS * invS2);
                        Array.update (dstData, dk + 3, aS * invS2);
                        col (x + 1)
                      end
                in
                  col 0;
                  row (y + 1)
                end
            val () = row 0
          in
            dst
          end

      (* Overlay billboarded 2D text/math labels cleanly on top *)
      val () =
        case !billboards of
          [] => ()
        | bs => S.overlayNodeOntoCanvas (#dpi cfg, finalCv, Draw.Group (List.rev bs))
    in
      S.canvasToImage finalCv
    end
end
