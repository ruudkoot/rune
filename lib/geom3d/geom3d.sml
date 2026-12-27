(* 3D projective geometry, unit quaternions, cameras, 6-plane frustum clipping,
   and 3D plane splitting (docs/plans/lib/plot.md, M1). *)

(* Implements: GEOM3D *)
structure Geom3d :> GEOM3D =
struct
  type point3 = {x : real, y : real, z : real}
  type vec3 = {dx : real, dy : real, dz : real}
  type box3 = {minX : real, minY : real, minZ : real, maxX : real, maxY : real, maxZ : real}
  datatype bbox3 = EmptyBox3 | Box3 of box3
  type quat = {w : real, x : real, y : real, z : real}
  type plane3 = {normal : vec3, d : real}
  type ray3 = {origin : point3, dir : vec3}

  (* Column-major 4x4 matrix with fields named mRC (row R, column C). *)
  type mat4 = {
    m00 : real, m10 : real, m20 : real, m30 : real,
    m01 : real, m11 : real, m21 : real, m31 : real,
    m02 : real, m12 : real, m22 : real, m32 : real,
    m03 : real, m13 : real, m23 : real, m33 : real
  }

  type mat3 = (real * real * real) * (real * real * real) * (real * real * real)

  datatype projection =
      Perspective of {fovYRad : real, aspect : real, near : real, far : real}
    | Orthographic of {left : real, right : real, bottom : real, top : real, near : real, far : real}
    | Isometric of {scale : real, aspect : real, near : real, far : real}

  type camera = {
    eye : point3,
    target : point3,
    up : vec3,
    projection : projection
  }

  datatype split_result =
      AllFront
    | AllBack
    | AllCoplanar
    | Split of {front : point3 list, back : point3 list}

  (* ---- Internal numeric helpers ---- *)

  val radPerDeg = Math.pi / 180.0
  val detEps = 1.0e~12
  val wEps = 1.0e~12
  val planeDegenerateEps = 1.0e~12

  fun degToRad deg = deg * radPerDeg

  fun clamp (lo, hi) x = Real.max (lo, Real.min (hi, x))

  fun finite4 (a, b, c, d) =
    Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c andalso Real.isFinite d

  fun finiteMat4 (m : mat4) =
    finite4 (#m00 m, #m10 m, #m20 m, #m30 m)
    andalso finite4 (#m01 m, #m11 m, #m21 m, #m31 m)
    andalso finite4 (#m02 m, #m12 m, #m22 m, #m32 m)
    andalso finite4 (#m03 m, #m13 m, #m23 m, #m33 m)

  (* ---- Constants, points, and vectors ---- *)

  val origin3 : point3 = {x = 0.0, y = 0.0, z = 0.0}
  val zeroVec3 : vec3 = {dx = 0.0, dy = 0.0, dz = 0.0}
  val unitX : vec3 = {dx = 1.0, dy = 0.0, dz = 0.0}
  val unitY : vec3 = {dx = 0.0, dy = 1.0, dz = 0.0}
  val unitZ : vec3 = {dx = 0.0, dy = 0.0, dz = 1.0}

  fun pt3 (x, y, z) : point3 = {x = x, y = y, z = z}

  fun vec3 (dx, dy, dz) : vec3 = {dx = dx, dy = dy, dz = dz}

  fun add3 ({x, y, z} : point3, {dx, dy, dz} : vec3) : point3 =
    {x = x + dx, y = y + dy, z = z + dz}

  fun sub3 ({x, y, z} : point3, {dx, dy, dz} : vec3) : point3 =
    {x = x - dx, y = y - dy, z = z - dz}

  fun diff3 ({x = x1, y = y1, z = z1} : point3, {x = x2, y = y2, z = z2} : point3) : vec3 =
    {dx = x1 - x2, dy = y1 - y2, dz = z1 - z2}

  val subPt3 = diff3

  fun addVec3 ({dx = x1, dy = y1, dz = z1} : vec3, {dx = x2, dy = y2, dz = z2} : vec3) : vec3 =
    {dx = x1 + x2, dy = y1 + y2, dz = z1 + z2}

  fun subVec3 ({dx = x1, dy = y1, dz = z1} : vec3, {dx = x2, dy = y2, dz = z2} : vec3) : vec3 =
    {dx = x1 - x2, dy = y1 - y2, dz = z1 - z2}

  fun negVec3 ({dx, dy, dz} : vec3) : vec3 =
    {dx = ~dx, dy = ~dy, dz = ~dz}

  fun scale3 (s, {dx, dy, dz} : vec3) : vec3 =
    {dx = s * dx, dy = s * dy, dz = s * dz}

  fun dot3 ({dx = x1, dy = y1, dz = z1} : vec3, {dx = x2, dy = y2, dz = z2} : vec3) : real =
    x1 * x2 + y1 * y2 + z1 * z2

  fun cross3 ({dx = x1, dy = y1, dz = z1} : vec3, {dx = x2, dy = y2, dz = z2} : vec3) : vec3 =
    {
      dx = y1 * z2 - z1 * y2,
      dy = z1 * x2 - x1 * z2,
      dz = x1 * y2 - y1 * x2
    }

  fun normSq3 (v : vec3) : real = dot3 (v, v)

  fun norm3 ({dx, dy, dz} : vec3) : real =
    let
      val ax = Real.abs dx
      val ay = Real.abs dy
      val az = Real.abs dz
      val hi = Real.max (ax, Real.max (ay, az))
    in
      if Real.== (hi, 0.0) then 0.0
      else if not (Real.isFinite hi) then hi
      else
        let
          val rx = ax / hi
          val ry = ay / hi
          val rz = az / hi
        in
          hi * Math.sqrt (rx * rx + ry * ry + rz * rz)
        end
    end

  fun normalize3 ({dx, dy, dz} : vec3) : vec3 =
    let
      val ax = Real.abs dx
      val ay = Real.abs dy
      val az = Real.abs dz
      val hi = Real.max (ax, Real.max (ay, az))
    in
      if Real.== (hi, 0.0) orelse not (Real.isFinite hi) then zeroVec3
      else
        let
          val sx = dx / hi
          val sy = dy / hi
          val sz = dz / hi
          val len = Math.sqrt (sx * sx + sy * sy + sz * sz)
        in
          {dx = sx / len, dy = sy / len, dz = sz / len}
        end
    end

  fun dist3 (p1 : point3, p2 : point3) : real = norm3 (diff3 (p1, p2))

  fun lerp3 (p0 as {x = x0, y = y0, z = z0} : point3,
             p1 as {x = x1, y = y1, z = z1} : point3,
             t : real) : point3 =
    if Real.== (t, 0.0) then p0
    else if Real.== (t, 1.0) then p1
    else {x = x0 + t * (x1 - x0), y = y0 + t * (y1 - y0), z = z0 + t * (z1 - z0)}

  fun lerpPt3 t (p0, p1) = lerp3 (p0, p1, t)

  (* ---- 3D axis-aligned bounding boxes ---- *)

  val emptyBox3 : bbox3 = EmptyBox3

  fun pointBox3 ({x, y, z} : point3) : bbox3 =
    Box3 {minX = x, minY = y, minZ = z, maxX = x, maxY = y, maxZ = z}

  fun boxFromPoints3 [] = EmptyBox3
    | boxFromPoints3 ({x, y, z} :: rest) =
        let
          fun go ([], minX, minY, minZ, maxX, maxY, maxZ) =
                Box3 {minX = minX, minY = minY, minZ = minZ, maxX = maxX, maxY = maxY, maxZ = maxZ}
            | go ({x = px, y = py, z = pz} :: ps, minX, minY, minZ, maxX, maxY, maxZ) =
                go (ps,
                    Real.min (minX, px), Real.min (minY, py), Real.min (minZ, pz),
                    Real.max (maxX, px), Real.max (maxY, py), Real.max (maxZ, pz))
        in
          go (rest, x, y, z, x, y, z)
        end

  fun unionBox3 (EmptyBox3, b) = b
    | unionBox3 (a, EmptyBox3) = a
    | unionBox3 (Box3 a, Box3 b) =
        Box3 {
          minX = Real.min (#minX a, #minX b),
          minY = Real.min (#minY a, #minY b),
          minZ = Real.min (#minZ a, #minZ b),
          maxX = Real.max (#maxX a, #maxX b),
          maxY = Real.max (#maxY a, #maxY b),
          maxZ = Real.max (#maxZ a, #maxZ b)
        }

  val unionBBox3 = unionBox3

  fun intersectBox3 (a : box3, b : box3) : box3 option =
    let
      val minX = Real.max (#minX a, #minX b)
      val minY = Real.max (#minY a, #minY b)
      val minZ = Real.max (#minZ a, #minZ b)
      val maxX = Real.min (#maxX a, #maxX b)
      val maxY = Real.min (#maxY a, #maxY b)
      val maxZ = Real.min (#maxZ a, #maxZ b)
    in
      if minX <= maxX andalso minY <= maxY andalso minZ <= maxZ then
        SOME {minX = minX, minY = minY, minZ = minZ, maxX = maxX, maxY = maxY, maxZ = maxZ}
      else
        NONE
    end

  fun padAxis3 (lo, hi, d) =
    let
      val lo' = lo - d
      val hi' = hi + d
    in
      if lo' <= hi' then (lo', hi')
      else let val mid = 0.5 * (lo + hi) in (mid, mid) end
    end

  fun padBox3 d ({minX, minY, minZ, maxX, maxY, maxZ} : box3) : box3 =
    let
      val (minX', maxX') = padAxis3 (minX, maxX, d)
      val (minY', maxY') = padAxis3 (minY, maxY, d)
      val (minZ', maxZ') = padAxis3 (minZ, maxZ, d)
    in
      {minX = minX', minY = minY', minZ = minZ', maxX = maxX', maxY = maxY', maxZ = maxZ'}
    end

  fun padBBox3 _ EmptyBox3 = EmptyBox3
    | padBBox3 d (Box3 b) = Box3 (padBox3 d b)

  fun containsPoint3 ({minX, minY, minZ, maxX, maxY, maxZ} : box3, {x, y, z} : point3) : bool =
    x >= minX andalso x <= maxX
    andalso y >= minY andalso y <= maxY
    andalso z >= minZ andalso z <= maxZ

  fun expandBox3 (EmptyBox3, p) = pointBox3 p
    | expandBox3 (Box3 b, {x, y, z}) =
        Box3 {
          minX = Real.min (#minX b, x),
          minY = Real.min (#minY b, y),
          minZ = Real.min (#minZ b, z),
          maxX = Real.max (#maxX b, x),
          maxY = Real.max (#maxY b, y),
          maxZ = Real.max (#maxZ b, z)
        }

  fun boxCenter3 ({minX, minY, minZ, maxX, maxY, maxZ} : box3) : point3 =
    {x = 0.5 * (minX + maxX), y = 0.5 * (minY + maxY), z = 0.5 * (minZ + maxZ)}

  (* ---- Unit quaternions ---- *)

  val quatIdentity : quat = {w = 1.0, x = 0.0, y = 0.0, z = 0.0}

  fun quatNormalize ({w, x, y, z} : quat) : quat =
    let
      val hi = Real.max (Real.max (Real.abs w, Real.abs x), Real.max (Real.abs y, Real.abs z))
    in
      if Real.== (hi, 0.0) orelse not (Real.isFinite hi) then quatIdentity
      else
        let
          val sw = w / hi
          val sx = x / hi
          val sy = y / hi
          val sz = z / hi
          val len = Math.sqrt (sw * sw + sx * sx + sy * sy + sz * sz)
        in
          {w = sw / len, x = sx / len, y = sy / len, z = sz / len}
        end
    end

  fun quatFromAxisAngle (axis : vec3, angleRad : real) : quat =
    let
      val u = normalize3 axis
    in
      if Real.== (normSq3 u, 0.0) then quatIdentity
      else
        let
          val half = 0.5 * angleRad
          val c = Math.cos half
          val s = Math.sin half
        in
          {w = c, x = s * #dx u, y = s * #dy u, z = s * #dz u}
        end
    end

  fun quatMul ({w = w1, x = x1, y = y1, z = z1} : quat,
               {w = w2, x = x2, y = y2, z = z2} : quat) : quat =
    {
      w = w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2,
      x = w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2,
      y = w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
      z = w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2
    }

  fun quatConj ({w, x, y, z} : quat) : quat =
    {w = w, x = ~x, y = ~y, z = ~z}

  fun quatRotateVec (q : quat, v : vec3) : vec3 =
    let
      val qn = quatNormalize q
      val qv = {dx = #x qn, dy = #y qn, dz = #z qn}
      val t = scale3 (2.0, cross3 (qv, v))
    in
      addVec3 (v, addVec3 (scale3 (#w qn, t), cross3 (qv, t)))
    end

  fun quatSlerp (q0 : quat, q1 : quat, t : real) : quat =
    let
      val a = quatNormalize q0
      val b0 = quatNormalize q1
      val dot0 = #w a * #w b0 + #x a * #x b0 + #y a * #y b0 + #z a * #z b0
      val (b, cosOmegaRaw) =
        if dot0 < 0.0 then
          ({w = ~(#w b0), x = ~(#x b0), y = ~(#y b0), z = ~(#z b0)}, ~dot0)
        else
          (b0, dot0)
      val cosOmega = clamp (~1.0, 1.0) cosOmegaRaw
    in
      if cosOmega > 0.9995 then
        let
          val s0 = 1.0 - t
        in
          quatNormalize {
            w = s0 * #w a + t * #w b,
            x = s0 * #x a + t * #x b,
            y = s0 * #y a + t * #y b,
            z = s0 * #z a + t * #z b
          }
        end
      else
        let
          val omega = Math.acos cosOmega
          val sinOmega = Math.sin omega
          val s0 = Math.sin ((1.0 - t) * omega) / sinOmega
          val s1 = Math.sin (t * omega) / sinOmega
        in
          quatNormalize {
            w = s0 * #w a + s1 * #w b,
            x = s0 * #x a + s1 * #x b,
            y = s0 * #y a + s1 * #y b,
            z = s0 * #z a + s1 * #z b
          }
        end
    end

  fun quatToMat4 (q : quat) : mat4 =
    let
      val {w, x, y, z} = quatNormalize q
      val xx = x * x
      val yy = y * y
      val zz = z * z
      val xy = x * y
      val xz = x * z
      val yz = y * z
      val wx = w * x
      val wy = w * y
      val wz = w * z
    in
      {
        m00 = 1.0 - 2.0 * (yy + zz), m10 = 2.0 * (xy + wz),       m20 = 2.0 * (xz - wy),       m30 = 0.0,
        m01 = 2.0 * (xy - wz),       m11 = 1.0 - 2.0 * (xx + zz), m21 = 2.0 * (yz + wx),       m31 = 0.0,
        m02 = 2.0 * (xz + wy),       m12 = 2.0 * (yz - wx),       m22 = 1.0 - 2.0 * (xx + yy), m32 = 0.0,
        m03 = 0.0,                   m13 = 0.0,                   m23 = 0.0,                   m33 = 1.0
      }
    end

  (* ---- Column-major 4x4 homogeneous transforms ---- *)

  val identity4 : mat4 = {
    m00 = 1.0, m10 = 0.0, m20 = 0.0, m30 = 0.0,
    m01 = 0.0, m11 = 1.0, m21 = 0.0, m31 = 0.0,
    m02 = 0.0, m12 = 0.0, m22 = 1.0, m32 = 0.0,
    m03 = 0.0, m13 = 0.0, m23 = 0.0, m33 = 1.0
  }

  fun translate4 (tx, ty, tz) : mat4 = {
    m00 = 1.0, m10 = 0.0, m20 = 0.0, m30 = 0.0,
    m01 = 0.0, m11 = 1.0, m21 = 0.0, m31 = 0.0,
    m02 = 0.0, m12 = 0.0, m22 = 1.0, m32 = 0.0,
    m03 = tx,  m13 = ty,  m23 = tz,  m33 = 1.0
  }

  fun scale4 (sx, sy, sz) : mat4 = {
    m00 = sx,  m10 = 0.0, m20 = 0.0, m30 = 0.0,
    m01 = 0.0, m11 = sy,  m21 = 0.0, m31 = 0.0,
    m02 = 0.0, m12 = 0.0, m22 = sz,  m32 = 0.0,
    m03 = 0.0, m13 = 0.0, m23 = 0.0, m33 = 1.0
  }

  fun rotateX4 rad : mat4 =
    let
      val c = Math.cos rad
      val s = Math.sin rad
    in
      {
        m00 = 1.0, m10 = 0.0, m20 = 0.0, m30 = 0.0,
        m01 = 0.0, m11 = c,   m21 = s,   m31 = 0.0,
        m02 = 0.0, m12 = ~s,  m22 = c,   m32 = 0.0,
        m03 = 0.0, m13 = 0.0, m23 = 0.0, m33 = 1.0
      }
    end

  fun rotateY4 rad : mat4 =
    let
      val c = Math.cos rad
      val s = Math.sin rad
    in
      {
        m00 = c,   m10 = 0.0, m20 = ~s,  m30 = 0.0,
        m01 = 0.0, m11 = 1.0, m21 = 0.0, m31 = 0.0,
        m02 = s,   m12 = 0.0, m22 = c,   m32 = 0.0,
        m03 = 0.0, m13 = 0.0, m23 = 0.0, m33 = 1.0
      }
    end

  fun rotateZ4 rad : mat4 =
    let
      val c = Math.cos rad
      val s = Math.sin rad
    in
      {
        m00 = c,   m10 = s,   m20 = 0.0, m30 = 0.0,
        m01 = ~s,  m11 = c,   m21 = 0.0, m31 = 0.0,
        m02 = 0.0, m12 = 0.0, m22 = 1.0, m32 = 0.0,
        m03 = 0.0, m13 = 0.0, m23 = 0.0, m33 = 1.0
      }
    end

  fun mul4 (a : mat4, b : mat4) : mat4 = {
    m00 = #m00 a * #m00 b + #m01 a * #m10 b + #m02 a * #m20 b + #m03 a * #m30 b,
    m10 = #m10 a * #m00 b + #m11 a * #m10 b + #m12 a * #m20 b + #m13 a * #m30 b,
    m20 = #m20 a * #m00 b + #m21 a * #m10 b + #m22 a * #m20 b + #m23 a * #m30 b,
    m30 = #m30 a * #m00 b + #m31 a * #m10 b + #m32 a * #m20 b + #m33 a * #m30 b,

    m01 = #m00 a * #m01 b + #m01 a * #m11 b + #m02 a * #m21 b + #m03 a * #m31 b,
    m11 = #m10 a * #m01 b + #m11 a * #m11 b + #m12 a * #m21 b + #m13 a * #m31 b,
    m21 = #m20 a * #m01 b + #m21 a * #m11 b + #m22 a * #m21 b + #m23 a * #m31 b,
    m31 = #m30 a * #m01 b + #m31 a * #m11 b + #m32 a * #m21 b + #m33 a * #m31 b,

    m02 = #m00 a * #m02 b + #m01 a * #m12 b + #m02 a * #m22 b + #m03 a * #m32 b,
    m12 = #m10 a * #m02 b + #m11 a * #m12 b + #m12 a * #m22 b + #m13 a * #m32 b,
    m22 = #m20 a * #m02 b + #m21 a * #m12 b + #m22 a * #m22 b + #m23 a * #m32 b,
    m32 = #m30 a * #m02 b + #m31 a * #m12 b + #m32 a * #m22 b + #m33 a * #m32 b,

    m03 = #m00 a * #m03 b + #m01 a * #m13 b + #m02 a * #m23 b + #m03 a * #m33 b,
    m13 = #m10 a * #m03 b + #m11 a * #m13 b + #m12 a * #m23 b + #m13 a * #m33 b,
    m23 = #m20 a * #m03 b + #m21 a * #m13 b + #m22 a * #m23 b + #m23 a * #m33 b,
    m33 = #m30 a * #m03 b + #m31 a * #m13 b + #m32 a * #m23 b + #m33 a * #m33 b
  }

  fun invert4 (m : mat4) : mat4 option =
    if not (finiteMat4 m) then NONE
    else
      let
        val a = Array.array (32, 0.0)
        fun get (r, c) = Array.sub (a, r * 8 + c)
        fun set (r, c, v) = Array.update (a, r * 8 + c, v)
        val () = (
          set (0, 0, #m00 m); set (0, 1, #m01 m); set (0, 2, #m02 m); set (0, 3, #m03 m); set (0, 4, 1.0);
          set (1, 0, #m10 m); set (1, 1, #m11 m); set (1, 2, #m12 m); set (1, 3, #m13 m); set (1, 5, 1.0);
          set (2, 0, #m20 m); set (2, 1, #m21 m); set (2, 2, #m22 m); set (2, 3, #m23 m); set (2, 6, 1.0);
          set (3, 0, #m30 m); set (3, 1, #m31 m); set (3, 2, #m32 m); set (3, 3, #m33 m); set (3, 7, 1.0)
        )
        fun findPivot (col, r, bestR, bestAbs) =
          if r >= 4 then bestR
          else
            let
              val v = Real.abs (get (r, col))
            in
              if v > bestAbs then findPivot (col, r + 1, r, v)
              else findPivot (col, r + 1, bestR, bestAbs)
            end
        fun swapRows (r1, r2, j) =
          if j >= 8 then ()
          else
            let
              val tmp = get (r1, j)
            in
              set (r1, j, get (r2, j));
              set (r2, j, tmp);
              swapRows (r1, r2, j + 1)
            end
        fun scaleRow (r, pivVal, j) =
          if j >= 8 then ()
          else (set (r, j, get (r, j) / pivVal); scaleRow (r, pivVal, j + 1))
        fun elimRow (r, col, factor, j) =
          if j >= 8 then ()
          else (
            set (r, j, get (r, j) - factor * get (col, j));
            elimRow (r, col, factor, j + 1)
          )
        fun elimAll (col, r) =
          if r >= 4 then ()
          else (
            if r <> col then
              let val factor = get (r, col)
              in
                if not (Real.== (factor, 0.0)) then elimRow (r, col, factor, col)
                else ()
              end
            else ();
            elimAll (col, r + 1)
          )
        fun eliminate (col, det) =
          if col >= 4 then SOME det
          else
            let
              val piv = findPivot (col, col + 1, col, Real.abs (get (col, col)))
              val pivVal = get (piv, col)
            in
              if Real.abs pivVal <= 1.0e~300 orelse not (Real.isFinite pivVal) then NONE
              else
                let
                  val det1 =
                    if piv <> col then (swapRows (col, piv, 0); ~det)
                    else det
                  val det2 = det1 * pivVal
                in
                  scaleRow (col, pivVal, col);
                  set (col, col, 1.0);
                  elimAll (col, 0);
                  eliminate (col + 1, det2)
                end
            end
      in
        case eliminate (0, 1.0) of
          NONE => NONE
        | SOME det =>
            if not (Real.isFinite det) orelse Real.abs det < detEps then NONE
            else
              let
                val inv : mat4 = {
                  m00 = get (0, 4), m10 = get (1, 4), m20 = get (2, 4), m30 = get (3, 4),
                  m01 = get (0, 5), m11 = get (1, 5), m21 = get (2, 5), m31 = get (3, 5),
                  m02 = get (0, 6), m12 = get (1, 6), m22 = get (2, 6), m32 = get (3, 6),
                  m03 = get (0, 7), m13 = get (1, 7), m23 = get (2, 7), m33 = get (3, 7)
                }
              in
                if finiteMat4 inv then SOME inv else NONE
              end
      end

  val inverse4 = invert4

  fun transformHomogeneous4 (m : mat4, {x, y, z} : point3) : real * real * real * real =
    (
      #m00 m * x + #m01 m * y + #m02 m * z + #m03 m,
      #m10 m * x + #m11 m * y + #m12 m * z + #m13 m,
      #m20 m * x + #m21 m * y + #m22 m * z + #m23 m,
      #m30 m * x + #m31 m * y + #m32 m * z + #m33 m
    )

  fun transformPoint4 (m : mat4, p : point3) : point3 =
    let
      val (xc, yc, zc, wc) = transformHomogeneous4 (m, p)
    in
      if Real.== (wc, 1.0) then {x = xc, y = yc, z = zc}
      else if Real.abs wc > 1.0e~15 then {x = xc / wc, y = yc / wc, z = zc / wc}
      else {x = xc, y = yc, z = zc}
    end

  val applyPoint4 = transformPoint4

  fun transformVec4 (m : mat4, {dx, dy, dz} : vec3) : vec3 =
    {
      dx = #m00 m * dx + #m01 m * dy + #m02 m * dz,
      dy = #m10 m * dx + #m11 m * dy + #m12 m * dz,
      dz = #m20 m * dx + #m21 m * dy + #m22 m * dz
    }

  val applyVec4 = transformVec4

  (* ---- Cameras and projections ---- *)

  fun lookAt ({eye, target, up} : {eye : point3, target : point3, up : vec3}) : mat4 =
    let
      val f0 = normalize3 (diff3 (target, eye))
      val f = if Real.== (normSq3 f0, 0.0) then {dx = 0.0, dy = 0.0, dz = ~1.0} else f0
      val s0 = cross3 (f, up)
      val s =
        if norm3 s0 <= 1.0e~12 then
          let
            val fallbackUp = if Real.abs (#dz f) < 0.9 then unitZ else unitX
          in
            normalize3 (cross3 (f, fallbackUp))
          end
        else
          normalize3 s0
      val u = normalize3 (cross3 (s, f))
      val eyeVec = {dx = #x eye, dy = #y eye, dz = #z eye}
    in
      {
        m00 = #dx s,     m10 = #dx u,     m20 = ~(#dx f), m30 = 0.0,
        m01 = #dy s,     m11 = #dy u,     m21 = ~(#dy f), m31 = 0.0,
        m02 = #dz s,     m12 = #dz u,     m22 = ~(#dz f), m32 = 0.0,
        m03 = ~(dot3 (s, eyeVec)),
        m13 = ~(dot3 (u, eyeVec)),
        m23 = dot3 (f, eyeVec),
        m33 = 1.0
      }
    end

  fun orbitCamera ({target, distance, azimuthDeg, elevationDeg, projection} : {
        target : point3,
        distance : real,
        azimuthDeg : real,
        elevationDeg : real,
        projection : projection
      }) : camera =
    let
      val d = if distance > 1.0e~9 then distance else 1.0e~9
      val elDeg = clamp (~89.9, 89.9) elevationDeg
      val azRad = degToRad azimuthDeg
      val elRad = degToRad elDeg
      val cosEl = Math.cos elRad
      val sinEl = Math.sin elRad
      val eye = {
        x = #x target + d * cosEl * Math.cos azRad,
        y = #y target + d * cosEl * Math.sin azRad,
        z = #z target + d * sinEl
      }
    in
      {eye = eye, target = target, up = unitZ, projection = projection}
    end

  fun viewMatrix ({eye, target, up, ...} : camera) : mat4 =
    lookAt {eye = eye, target = target, up = up}

  fun orthoMat4 {left, right, bottom, top, near, far} : mat4 =
    let
      val rl = right - left
      val tb = top - bottom
      val fnDiff = far - near
      val invRl = if Real.abs rl <= 1.0e~15 then 0.0 else 1.0 / rl
      val invTb = if Real.abs tb <= 1.0e~15 then 0.0 else 1.0 / tb
      val invFn = if Real.abs fnDiff <= 1.0e~15 then 0.0 else 1.0 / fnDiff
    in
      {
        m00 = 2.0 * invRl, m10 = 0.0,         m20 = 0.0,           m30 = 0.0,
        m01 = 0.0,         m11 = 2.0 * invTb, m21 = 0.0,           m31 = 0.0,
        m02 = 0.0,         m12 = 0.0,         m22 = ~2.0 * invFn,  m32 = 0.0,
        m03 = ~(right + left) * invRl,
        m13 = ~(top + bottom) * invTb,
        m23 = ~(far + near) * invFn,
        m33 = 1.0
      }
    end

  fun projMatrix ({projection, ...} : camera) : mat4 =
    case projection of
      Perspective {fovYRad, aspect, near, far} =>
        let
          val half = 0.5 * fovYRad
          val s = Math.sin half
          val c = Math.cos half
          val t = if Real.abs s <= 1.0e~15 then 0.0 else c / s
          val fnDiff = far - near
          val m00 = if Real.abs aspect <= 1.0e~15 then 0.0 else t / aspect
          val m22 = if Real.abs fnDiff <= 1.0e~15 then 0.0 else ~(far + near) / fnDiff
          val m23 = if Real.abs fnDiff <= 1.0e~15 then 0.0 else ~(2.0 * far * near) / fnDiff
        in
          {
            m00 = m00, m10 = 0.0, m20 = 0.0, m30 = 0.0,
            m01 = 0.0, m11 = t,   m21 = 0.0, m31 = 0.0,
            m02 = 0.0, m12 = 0.0, m22 = m22, m32 = ~1.0,
            m03 = 0.0, m13 = 0.0, m23 = m23, m33 = 0.0
          }
        end
    | Orthographic cfg => orthoMat4 cfg
    | Isometric {scale, aspect, near, far} =>
        let
          val halfW = scale * aspect
        in
          orthoMat4 {
            left = ~halfW, right = halfW,
            bottom = ~scale, top = scale,
            near = near, far = far
          }
        end

  fun viewProjMatrix (cam : camera) : mat4 =
    mul4 (projMatrix cam, viewMatrix cam)

  (* ---- Viewport projection, unprojection, and 6-plane frustum clipping ---- *)

  fun projectPoint (vp : mat4, viewport : Geom2d.box) (p : point3) : (Geom2d.point * real) option =
    let
      val (xc, yc, zc, wc) = transformHomogeneous4 (vp, p)
    in
      if not (finite4 (xc, yc, zc, wc)) orelse wc <= wEps then NONE
      else
        let
          val ndcX = xc / wc
          val ndcY = yc / wc
          val ndcZ = zc / wc
          val sx = #minX viewport + (ndcX + 1.0) * 0.5 * (#maxX viewport - #minX viewport)
          val sy = #minY viewport + (1.0 - ndcY) * 0.5 * (#maxY viewport - #minY viewport)
        in
          if Real.isFinite sx andalso Real.isFinite sy andalso Real.isFinite ndcZ then
            SOME (Geom2d.pt (sx, sy), ndcZ)
          else
            NONE
        end
    end

  fun unprojectRay (vp : mat4, viewport : Geom2d.box) (pt : Geom2d.point) : ray3 option =
    let
      val vw = #maxX viewport - #minX viewport
      val vh = #maxY viewport - #minY viewport
    in
      if not (Real.isFinite vw andalso Real.isFinite vh)
         orelse Real.abs vw <= 1.0e~12 orelse Real.abs vh <= 1.0e~12
      then NONE
      else
        case invert4 vp of
          NONE => NONE
        | SOME invVp =>
            let
              val ndcX = 2.0 * (#x pt - #minX viewport) / vw - 1.0
              val ndcY = 1.0 - 2.0 * (#y pt - #minY viewport) / vh
              val (nx, ny, nz, nw) = transformHomogeneous4 (invVp, {x = ndcX, y = ndcY, z = ~1.0})
              val (fx, fy, fz, fw) = transformHomogeneous4 (invVp, {x = ndcX, y = ndcY, z = 1.0})
            in
              if not (finite4 (nx, ny, nz, nw) andalso finite4 (fx, fy, fz, fw))
                 orelse Real.abs nw <= wEps orelse Real.abs fw <= wEps
              then NONE
              else
                let
                  val pNear = {x = nx / nw, y = ny / nw, z = nz / nw}
                  val pFar = {x = fx / fw, y = fy / fw, z = fz / fw}
                  val rawDir = diff3 (pFar, pNear)
                  val dirLen = norm3 rawDir
                in
                  if dirLen <= 1.0e~12 orelse not (Real.isFinite dirLen) then NONE
                  else SOME {origin = pNear, dir = normalize3 rawDir}
                end
            end
    end

  type clip4 = real * real * real * real

  fun clipNear ((_, _, z, w) : clip4) : real = w + z
  fun clipFar ((_, _, z, w) : clip4) : real = w - z
  fun clipLeft ((x, _, _, w) : clip4) : real = w + x
  fun clipRight ((x, _, _, w) : clip4) : real = w - x
  fun clipBottom ((_, y, _, w) : clip4) : real = w + y
  fun clipTop ((_, y, _, w) : clip4) : real = w - y

  val frustumPlanes : (clip4 -> real) list =
    [clipNear, clipFar, clipLeft, clipRight, clipBottom, clipTop]

  fun clipTol (w : real) : real =
    1.0e~12 * Real.max (1.0e~6, Real.abs w)

  fun clipSegmentFrustum (vp : mat4) (p0 : point3, p1 : point3) : (point3 * point3) option =
    let
      val c0 as (_, _, _, w0) = transformHomogeneous4 (vp, p0)
      val c1 as (_, _, _, w1) = transformHomogeneous4 (vp, p1)
      val tol0 = clipTol w0
      val tol1 = clipTol w1
      fun clipAll ([], t0, t1) = SOME (t0, t1)
        | clipAll (evalD :: rest, t0, t1) =
            let
              val a = evalD c0
              val b = evalD c1
              val inA = a >= ~tol0
              val inB = b >= ~tol1
            in
              if not inA andalso not inB then NONE
              else if inA andalso inB then clipAll (rest, t0, t1)
              else if not inA then
                let
                  val t = if b <= 0.0 then 1.0 else a / (a - b)
                  val t0' = Real.max (t0, t)
                in
                  if t0' > t1 + 1.0e~12 then NONE
                  else clipAll (rest, Real.min (t0', t1), t1)
                end
              else
                let
                  val t = if a <= 0.0 then 0.0 else a / (a - b)
                  val t1' = Real.min (t1, t)
                in
                  if t0 > t1' + 1.0e~12 then NONE
                  else clipAll (rest, t0, Real.max (t0, t1'))
                end
            end
    in
      if not (finite4 c0 andalso finite4 c1) then NONE
      else
        case clipAll (frustumPlanes, 0.0, 1.0) of
          NONE => NONE
        | SOME (t0, t1) =>
            let
              val wt0 = (1.0 - t0) * w0 + t0 * w1
              val wt1 = (1.0 - t1) * w0 + t1 * w1
            in
              if wt0 <= wEps orelse wt1 <= wEps then NONE
              else SOME (lerp3 (p0, p1, t0), lerp3 (p0, p1, t1))
            end
    end

  fun samePointApprox (a : point3, b : point3) : bool =
    let
      val maxA = Real.max (Real.abs (#x a), Real.max (Real.abs (#y a), Real.abs (#z a)))
      val maxB = Real.max (Real.abs (#x b), Real.max (Real.abs (#y b), Real.abs (#z b)))
      val scale = Real.max (1.0, Real.max (maxA, maxB))
    in
      dist3 (a, b) <= 1.0e~12 * scale
    end

  fun dedupRing (getPt : 'a -> point3) (xs : 'a list) : 'a list =
    let
      fun dedupAdj ([], acc) = List.rev acc
        | dedupAdj (v :: rest, []) = dedupAdj (rest, [v])
        | dedupAdj (v :: rest, prev :: acc) =
            if samePointApprox (getPt prev, getPt v) then dedupAdj (rest, prev :: acc)
            else dedupAdj (rest, v :: prev :: acc)
      val adj = dedupAdj (xs, [])
    in
      case adj of
        [] => []
      | [_] => adj
      | first :: _ =>
          let
            val revAdj = List.rev adj
          in
            case revAdj of
              last :: initRev =>
                if samePointApprox (getPt first, getPt last) then List.rev initRev
                else adj
            | [] => adj
          end
    end

  fun interpClip ((pA, (xa, ya, za, wa)), (pB, (xb, yb, zb, wb)), t) =
    let
      val s = 1.0 - t
    in
      (lerp3 (pA, pB, t),
       (s * xa + t * xb, s * ya + t * yb, s * za + t * zb, s * wa + t * wb))
    end

  fun clipPolyPlane (evalD : clip4 -> real) (poly : (point3 * clip4) list) : (point3 * clip4) list =
    case poly of
      [] => []
    | _ =>
        let
          val lastV = List.last poly
          fun step (_, [], acc) = List.rev acc
            | step (prev as (_, cA as (_, _, _, wA)), (cur as (_, cB as (_, _, _, wB))) :: rest, acc) =
                let
                  val dA = evalD cA
                  val dB = evalD cB
                  val inA = dA >= ~(clipTol wA)
                  val inB = dB >= ~(clipTol wB)
                  val acc' =
                    if inA andalso inB then cur :: acc
                    else if inA andalso not inB then
                      if dA <= 0.0 then acc
                      else interpClip (prev, cur, dA / (dA - dB)) :: acc
                    else if not inA andalso inB then
                      let
                        val acc1 =
                          if dB <= 0.0 then acc
                          else interpClip (prev, cur, dA / (dA - dB)) :: acc
                      in
                        cur :: acc1
                      end
                    else acc
                in
                  step (cur, rest, acc')
                end
        in
          dedupRing #1 (step (lastV, poly, []))
        end

  fun clipPolygonFrustum (vp : mat4) (pts : point3 list) : point3 list =
    case pts of
      [] => []
    | [_] => []
    | [_, _] => []
    | _ =>
        let
          val tagged = List.map (fn p => (p, transformHomogeneous4 (vp, p))) pts
        in
          if not (List.all (fn (_, c) => finite4 c) tagged) then []
          else
            let
              val clipped = List.foldl (fn (evalD, poly) => clipPolyPlane evalD poly) tagged frustumPlanes
            in
              case clipped of
                _ :: _ :: _ :: _ =>
                  if List.all (fn (_, (_, _, _, w)) => w > wEps) clipped then
                    List.map #1 clipped
                  else
                    []
              | _ => []
            end
        end

  fun clipTriangleFrustum (vp : mat4) (a : point3, b : point3, c : point3) : (point3 * point3 * point3) list =
    case clipPolygonFrustum vp [a, b, c] of
      v0 :: v1 :: v2 :: rest =>
        let
          fun fan (prev, [], acc) = List.rev acc
            | fan (prev, cur :: tl, acc) = fan (cur, tl, (v0, prev, cur) :: acc)
        in
          fan (v2, rest, [(v0, v1, v2)])
        end
    | _ => []

  (* ---- 3D planes and BSP plane splitting ---- *)

  fun planeFromTriangle (a : point3, b : point3, c : point3) : plane3 option =
    let
      val e1 = diff3 (b, a)
      val e2 = diff3 (c, a)
      val rawN = cross3 (e1, e2)
      val len = norm3 rawN
    in
      if len <= planeDegenerateEps orelse not (Real.isFinite len) then NONE
      else
        let
          val n = normalize3 rawN
          val d = ~(dot3 (n, {dx = #x a, dy = #y a, dz = #z a}))
        in
          if Real.isFinite d then SOME {normal = n, d = d} else NONE
        end
    end

  fun signedPlaneDist ({normal, d} : plane3, {x, y, z} : point3) : real =
    dot3 (normal, {dx = x, dy = y, dz = z}) + d

  datatype side = SideFront | SideBack | SideOn

  fun classifyDist (tol : real) (s : real) : side =
    if s > tol then SideFront
    else if s < ~tol then SideBack
    else SideOn

  fun splitPolygonByPlane (plane : plane3, eps : real) (pts : point3 list) : split_result =
    case pts of
      [] => AllCoplanar
    | _ =>
        let
          val tol = Real.abs eps
          val tagged =
            List.map (fn p =>
              let val s = signedPlaneDist (plane, p)
              in (p, s, classifyDist tol s) end) pts
          fun count ([], nf, nb) = (nf, nb)
            | count ((_, _, SideFront) :: rest, nf, nb) = count (rest, nf + 1, nb)
            | count ((_, _, SideBack) :: rest, nf, nb) = count (rest, nf, nb + 1)
            | count ((_, _, SideOn) :: rest, nf, nb) = count (rest, nf, nb)
          val (nFront, nBack) = count (tagged, 0, 0)
        in
          if nFront = 0 andalso nBack = 0 then AllCoplanar
          else if nFront > 0 andalso nBack = 0 then AllFront
          else if nFront = 0 andalso nBack > 0 then AllBack
          else
            let
              val lastV = List.last tagged
              fun step (_, [], fAcc, bAcc) = (List.rev fAcc, List.rev bAcc)
                | step ((pA, sA, cA), (cur as (pB, sB, cB)) :: rest, fAcc, bAcc) =
                    let
                      val (fAcc', bAcc') =
                        case (cA, cB) of
                          (SideFront, SideFront) => (pB :: fAcc, bAcc)
                        | (SideFront, SideOn) => (pB :: fAcc, pB :: bAcc)
                        | (SideFront, SideBack) =>
                            let val mid = lerp3 (pA, pB, sA / (sA - sB))
                            in (mid :: fAcc, pB :: mid :: bAcc) end
                        | (SideOn, SideFront) => (pB :: fAcc, bAcc)
                        | (SideOn, SideOn) => (pB :: fAcc, pB :: bAcc)
                        | (SideOn, SideBack) => (fAcc, pB :: bAcc)
                        | (SideBack, SideFront) =>
                            let val mid = lerp3 (pA, pB, sA / (sA - sB))
                            in (pB :: mid :: fAcc, mid :: bAcc) end
                        | (SideBack, SideOn) => (pB :: fAcc, pB :: bAcc)
                        | (SideBack, SideBack) => (fAcc, pB :: bAcc)
                    in
                      step (cur, rest, fAcc', bAcc')
                    end
              val (fRaw, bRaw) = step (lastV, tagged, [], [])
              val front = dedupRing (fn p => p) fRaw
              val back = dedupRing (fn p => p) bRaw
              val fOk = case front of _ :: _ :: _ :: _ => true | _ => false
              val bOk = case back of _ :: _ :: _ :: _ => true | _ => false
            in
              if fOk andalso bOk then Split {front = front, back = back}
              else if fOk then AllFront
              else if bOk then AllBack
              else AllCoplanar
            end
        end

  fun splitSegmentByPlane (plane : plane3, eps : real) (p0 : point3, p1 : point3)
      : {front : (point3 * point3) option, back : (point3 * point3) option} =
    let
      val tol = Real.abs eps
      val s0 = signedPlaneDist (plane, p0)
      val s1 = signedPlaneDist (plane, p1)
      val c0 = classifyDist tol s0
      val c1 = classifyDist tol s1
    in
      case (c0, c1) of
        (SideFront, SideBack) =>
          let val mid = lerp3 (p0, p1, s0 / (s0 - s1))
          in {front = SOME (p0, mid), back = SOME (mid, p1)} end
      | (SideBack, SideFront) =>
          let val mid = lerp3 (p0, p1, s0 / (s0 - s1))
          in {front = SOME (mid, p1), back = SOME (p0, mid)} end
      | (SideBack, SideBack) => {front = NONE, back = SOME (p0, p1)}
      | (SideBack, SideOn) => {front = NONE, back = SOME (p0, p1)}
      | (SideOn, SideBack) => {front = NONE, back = SOME (p0, p1)}
      | _ => {front = SOME (p0, p1), back = NONE}
    end

  (* ---- Angles, rotations, and Kabsch alignment ---- *)

  fun isFinitePt3 ({x, y, z} : point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun angle3 (u : vec3, v : vec3) : real =
    let
      val un = normalize3 u
      val vn = normalize3 v
    in
      if Real.== (normSq3 un, 0.0) orelse Real.== (normSq3 vn, 0.0) then 0.0
      else
        let
          val c = norm3 (cross3 (un, vn))
          val d = dot3 (un, vn)
        in
          Math.atan2 (c, d)
        end
    end

  fun dihedral3 (p0 : point3, p1 : point3, p2 : point3, p3 : point3) : real =
    let
      val b1 = normalize3 (diff3 (p1, p0))
      val b2 = normalize3 (diff3 (p2, p1))
      val b3 = normalize3 (diff3 (p3, p2))
    in
      if Real.== (normSq3 b1, 0.0)
         orelse Real.== (normSq3 b2, 0.0)
         orelse Real.== (normSq3 b3, 0.0)
      then 0.0
      else
        let
          val n1 = normalize3 (cross3 (b1, b2))
          val n2 = normalize3 (cross3 (b2, b3))
        in
          if Real.== (normSq3 n1, 0.0) orelse Real.== (normSq3 n2, 0.0) then 0.0
          else
            let
              val y = dot3 (cross3 (n1, n2), b2)
              val x = dot3 (n1, n2)
              val yPos = if Real.== (y, 0.0) then 0.0 else y
              val ang = Math.atan2 (yPos, x)
            in
              if ang <= ~Math.pi then Math.pi else ang
            end
        end
    end

  val rodriguesRotate3 : {pivot : point3, axis : vec3, angleRad : real} -> point3 -> point3 =
    fn {pivot, axis, angleRad} =>
      let
        val k = normalize3 axis
      in
        if Real.== (normSq3 k, 0.0) orelse Real.== (angleRad, 0.0) then
          (fn q => q)
        else
          let
            val c = Math.cos angleRad
            val s = Math.sin angleRad
            val halfS = Math.sin (0.5 * angleRad)
            val oneMinusC = 2.0 * halfS * halfS
          in
            fn q =>
              let
                val v = diff3 (q, pivot)
                val kv = cross3 (k, v)
                val kdotv = dot3 (k, v)
                val rotV = {
                  dx = #dx v * c + #dx kv * s + #dx k * kdotv * oneMinusC,
                  dy = #dy v * c + #dy kv * s + #dy k * kdotv * oneMinusC,
                  dz = #dz v * c + #dz kv * s + #dz k * kdotv * oneMinusC
                }
              in
                add3 (pivot, rotV)
              end
          end
      end

  fun centroid3 (pts : point3 vector) : point3 =
    let
      val n = Vector.length pts
    in
      if n = 0 then origin3
      else
        let
          fun loop (i, sx, sy, sz) =
            if i >= n then
              let val fn_ = Real.fromInt n
              in {x = sx / fn_, y = sy / fn_, z = sz / fn_} end
            else
              let val {x, y, z} = Vector.sub (pts, i)
              in loop (i + 1, sx + x, sy + y, sz + z) end
        in
          loop (0, 0.0, 0.0, 0.0)
        end
    end

  fun kabschAlign (mobile : point3 vector, target : point3 vector)
      : {rotation : mat4, quat : quat, translation : vec3, rmsd : real} =
    let
      val n = Vector.length mobile
      fun allFinite (v : point3 vector, i) =
        if i >= n then true
        else if isFinitePt3 (Vector.sub (v, i)) then allFinite (v, i + 1)
        else false
    in
      if Vector.length target <> n then raise Domain
      else if not (allFinite (mobile, 0) andalso allFinite (target, 0)) then raise Domain
      else if n = 0 then
        {rotation = identity4, quat = quatIdentity, translation = zeroVec3, rmsd = 0.0}
      else
        let
          val cm = centroid3 mobile
          val ct = centroid3 target
          fun accumS (i, sxx, sxy, sxz, syx, syy, syz, szx, szy, szz) =
            if i >= n then (sxx, sxy, sxz, syx, syy, syz, szx, szy, szz)
            else
              let
                val mp = Vector.sub (mobile, i)
                val tp = Vector.sub (target, i)
                val mx = #x mp - #x cm
                val my = #y mp - #y cm
                val mz = #z mp - #z cm
                val tx = #x tp - #x ct
                val ty = #y tp - #y ct
                val tz = #z tp - #z ct
              in
                accumS (i + 1,
                  sxx + mx * tx, sxy + mx * ty, sxz + mx * tz,
                  syx + my * tx, syy + my * ty, syz + my * tz,
                  szx + mz * tx, szy + mz * ty, szz + mz * tz)
              end
          val (sxx, sxy, sxz, syx, syy, syz, szx, szy, szz) =
            accumS (0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
          val n00 = sxx + syy + szz
          val n01 = syz - szy
          val n02 = szx - sxz
          val n03 = sxy - syx
          val n11 = sxx - syy - szz
          val n12 = sxy + syx
          val n13 = szx + sxz
          val n22 = ~sxx + syy - szz
          val n23 = syz + szy
          val n33 = ~sxx - syy + szz
          val maxAbs =
            Real.max (
              Real.max (Real.abs n00, Real.abs n11),
              Real.max (
                Real.max (Real.abs n22, Real.abs n33),
                Real.max (
                  Real.max (Real.abs n01, Real.abs n02),
                  Real.max (
                    Real.max (Real.abs n03, Real.abs n12),
                    Real.max (Real.abs n13, Real.abs n23)))))
          val qOpt =
            if not (Real.isFinite maxAbs) then raise Domain
            else if maxAbs <= 0.0 then quatIdentity
            else
              let
                val invScale = 1.0 / maxAbs
                val a = Array.array (16, 0.0)
                val v = Array.array (16, 0.0)
                fun getA (r, c) = Array.sub (a, r * 4 + c)
                fun setA (r, c, x) = Array.update (a, r * 4 + c, x)
                fun getV (r, c) = Array.sub (v, r * 4 + c)
                fun setV (r, c, x) = Array.update (v, r * 4 + c, x)
                val () = (
                  setA (0, 0, n00 * invScale); setA (0, 1, n01 * invScale);
                  setA (0, 2, n02 * invScale); setA (0, 3, n03 * invScale);
                  setA (1, 0, n01 * invScale); setA (1, 1, n11 * invScale);
                  setA (1, 2, n12 * invScale); setA (1, 3, n13 * invScale);
                  setA (2, 0, n02 * invScale); setA (2, 1, n12 * invScale);
                  setA (2, 2, n22 * invScale); setA (2, 3, n23 * invScale);
                  setA (3, 0, n03 * invScale); setA (3, 1, n13 * invScale);
                  setA (3, 2, n23 * invScale); setA (3, 3, n33 * invScale);
                  setV (0, 0, 1.0); setV (1, 1, 1.0);
                  setV (2, 2, 1.0); setV (3, 3, 1.0)
                )
                fun maxOffDiag () =
                  let
                    val m01 = Real.abs (getA (0, 1))
                    val m02 = Real.abs (getA (0, 2))
                    val m03 = Real.abs (getA (0, 3))
                    val m12 = Real.abs (getA (1, 2))
                    val m13 = Real.abs (getA (1, 3))
                    val m23 = Real.abs (getA (2, 3))
                  in
                    Real.max (
                      Real.max (m01, m02),
                      Real.max (Real.max (m03, m12), Real.max (m13, m23)))
                  end
                fun rotatePair (p, q) =
                  let
                    val apq = getA (p, q)
                  in
                    if Real.abs apq <= 1.0e~15 then ()
                    else
                      let
                        val app = getA (p, p)
                        val aqq = getA (q, q)
                        val tau = (aqq - app) / (2.0 * apq)
                        val t =
                          if tau >= 0.0 then 1.0 / (tau + Math.sqrt (1.0 + tau * tau))
                          else ~1.0 / (~tau + Math.sqrt (1.0 + tau * tau))
                        val c = 1.0 / Math.sqrt (1.0 + t * t)
                        val s = t * c
                        val rho = s / (1.0 + c)
                        fun updA k =
                          if k >= 4 then ()
                          else (
                            if k <> p andalso k <> q then
                              let
                                val g = getA (k, p)
                                val h = getA (k, q)
                                val g' = g - s * (h + rho * g)
                                val h' = h + s * (g - rho * h)
                              in
                                setA (k, p, g'); setA (p, k, g');
                                setA (k, q, h'); setA (q, k, h')
                              end
                            else ();
                            updA (k + 1)
                          )
                        fun updV k =
                          if k >= 4 then ()
                          else
                            let
                              val g = getV (k, p)
                              val h = getV (k, q)
                            in
                              setV (k, p, g - s * (h + rho * g));
                              setV (k, q, h + s * (g - rho * h));
                              updV (k + 1)
                            end
                      in
                        setA (p, p, app - t * apq);
                        setA (q, q, aqq + t * apq);
                        setA (p, q, 0.0);
                        setA (q, p, 0.0);
                        updA 0;
                        updV 0
                      end
                  end
                fun sweep iter =
                  if iter >= 50 orelse maxOffDiag () <= 1.0e~15 then ()
                  else (
                    rotatePair (0, 1);
                    rotatePair (0, 2);
                    rotatePair (0, 3);
                    rotatePair (1, 2);
                    rotatePair (1, 3);
                    rotatePair (2, 3);
                    sweep (iter + 1)
                  )
                val () = sweep 0
                fun bestEigenCol (col, bestC, bestVal) =
                  if col >= 4 then bestC
                  else
                    let val ev = getA (col, col)
                    in
                      if ev > bestVal then bestEigenCol (col + 1, col, ev)
                      else bestEigenCol (col + 1, bestC, bestVal)
                    end
                val bc = bestEigenCol (1, 0, getA (0, 0))
                val qw = getV (0, bc)
                val qx = getV (1, bc)
                val qy = getV (2, bc)
                val qz = getV (3, bc)
                val qn = quatNormalize {w = qw, x = qx, y = qy, z = qz}
              in
                if #w qn < 0.0 then
                  {w = ~(#w qn), x = ~(#x qn), y = ~(#y qn), z = ~(#z qn)}
                else
                  qn
              end
          val rot = quatToMat4 qOpt
          val cmVec = {dx = #x cm, dy = #y cm, dz = #z cm}
          val rcm = transformVec4 (rot, cmVec)
          val trans = {
            dx = #x ct - #dx rcm,
            dy = #y ct - #dy rcm,
            dz = #z ct - #dz rcm
          }
          val xform = mul4 (translate4 (#dx trans, #dy trans, #dz trans), rot)
          fun sumSqErr (i, acc) =
            if i >= n then acc
            else
              let
                val aligned = transformPoint4 (xform, Vector.sub (mobile, i))
                val tgt = Vector.sub (target, i)
                val dx = #x aligned - #x tgt
                val dy = #y aligned - #y tgt
                val dz = #z aligned - #z tgt
              in
                sumSqErr (i + 1, acc + dx * dx + dy * dy + dz * dz)
              end
          val rmsd = Math.sqrt (sumSqErr (0, 0.0) / Real.fromInt n)
        in
          {rotation = rot, quat = qOpt, translation = trans, rmsd = rmsd}
        end
    end

  (* ---- Adaptive-exact 3D geometric predicates ---- *)

  type dyadic = IntInf.int * int

  val zeroI = IntInf.fromInt 0

  fun realToDyadic (x : real) : dyadic =
    if Real.== (x, 0.0) then (zeroI, 0)
    else
      let
        val {man, exp} = Real.toManExp x
        val scaled = Real.fromManExp {man = man, exp = 53}
        val m = IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST scaled)
      in
        (m, exp - 53)
      end

  fun dAdd ((m1, e1) : dyadic, (m2, e2) : dyadic) : dyadic =
    if m1 = zeroI then (m2, e2)
    else if m2 = zeroI then (m1, e1)
    else if e1 >= e2 then (IntInf.+ (IntInf.<< (m1, Word.fromInt (e1 - e2)), m2), e2)
    else (IntInf.+ (m1, IntInf.<< (m2, Word.fromInt (e2 - e1))), e1)

  fun dSub (a : dyadic, (m2, e2) : dyadic) : dyadic =
    dAdd (a, (IntInf.~ m2, e2))

  fun dMul ((m1, e1) : dyadic, (m2, e2) : dyadic) : dyadic =
    if m1 = zeroI orelse m2 = zeroI then (zeroI, 0)
    else (IntInf.* (m1, m2), e1 + e2)

  fun dyadicToReal ((m, e) : dyadic) : real =
    if m = zeroI then 0.0
    else
      let
        val pos = m > zeroI
        val absM = IntInf.abs m
        val bits = IntInf.log2 absM + 1
        val rAbs =
          if bits <= 60 then
            Real.fromManExp {man = Real.fromLargeInt (IntInf.toLarge absM), exp = e}
          else
            let
              val shift = bits - 60
              val top = IntInf.~>> (absM, Word.fromInt shift)
            in
              Real.fromManExp {man = Real.fromLargeInt (IntInf.toLarge top), exp = e + shift}
            end
        val mag =
          if not (Real.isFinite rAbs) then Real.maxFinite
          else if Real.== (rAbs, 0.0) then Real.minPos
          else rAbs
      in
        if pos then mag else ~mag
      end

  fun orient3dExact (a : point3, b : point3, c : point3, d : point3) : real =
    let
      val dx = realToDyadic (#x d)
      val dy = realToDyadic (#y d)
      val dz = realToDyadic (#z d)
      val adx = dSub (realToDyadic (#x a), dx)
      val ady = dSub (realToDyadic (#y a), dy)
      val adz = dSub (realToDyadic (#z a), dz)
      val bdx = dSub (realToDyadic (#x b), dx)
      val bdy = dSub (realToDyadic (#y b), dy)
      val bdz = dSub (realToDyadic (#z b), dz)
      val cdx = dSub (realToDyadic (#x c), dx)
      val cdy = dSub (realToDyadic (#y c), dy)
      val cdz = dSub (realToDyadic (#z c), dz)
      val bc = dSub (dMul (bdx, cdy), dMul (cdx, bdy))
      val ca = dSub (dMul (cdx, ady), dMul (adx, cdy))
      val ab = dSub (dMul (adx, bdy), dMul (bdx, ady))
      val det = dAdd (dAdd (dMul (adz, bc), dMul (bdz, ca)), dMul (cdz, ab))
    in
      dyadicToReal det
    end

  fun orient3d (a : point3, b : point3, c : point3, d : point3) : real =
    if not (isFinitePt3 a andalso isFinitePt3 b
            andalso isFinitePt3 c andalso isFinitePt3 d) then
      0.0
    else
      let
        val adx = #x a - #x d
        val ady = #y a - #y d
        val adz = #z a - #z d
        val bdx = #x b - #x d
        val bdy = #y b - #y d
        val bdz = #z b - #z d
        val cdx = #x c - #x d
        val cdy = #y c - #y d
        val cdz = #z c - #z d
        val bdxcdy = bdx * cdy
        val cdxbdy = cdx * bdy
        val cdxady = cdx * ady
        val adxcdy = adx * cdy
        val adxbdy = adx * bdy
        val bdxady = bdx * ady
        val det =
          adz * (bdxcdy - cdxbdy)
          + bdz * (cdxady - adxcdy)
          + cdz * (adxbdy - bdxady)
        val permanent =
          (Real.abs bdxcdy + Real.abs cdxbdy) * Real.abs adz
          + (Real.abs cdxady + Real.abs adxcdy) * Real.abs bdz
          + (Real.abs adxbdy + Real.abs bdxady) * Real.abs cdz
        val errBound = 1.0e~14 * permanent + 1.0e~290
      in
        if Real.isFinite permanent andalso Real.abs det > errBound then det
        else orient3dExact (a, b, c, d)
      end

  fun insphereExact (a : point3, b : point3, c : point3, d : point3, e : point3) : real =
    let
      val ex = realToDyadic (#x e)
      val ey = realToDyadic (#y e)
      val ez = realToDyadic (#z e)
      val ax = dSub (realToDyadic (#x a), ex)
      val ay = dSub (realToDyadic (#y a), ey)
      val az = dSub (realToDyadic (#z a), ez)
      val bx = dSub (realToDyadic (#x b), ex)
      val by = dSub (realToDyadic (#y b), ey)
      val bz = dSub (realToDyadic (#z b), ez)
      val cx = dSub (realToDyadic (#x c), ex)
      val cy = dSub (realToDyadic (#y c), ey)
      val cz = dSub (realToDyadic (#z c), ez)
      val dx = dSub (realToDyadic (#x d), ex)
      val dy = dSub (realToDyadic (#y d), ey)
      val dz = dSub (realToDyadic (#z d), ez)

      val ab = dSub (dMul (ax, by), dMul (ay, bx))
      val bc = dSub (dMul (bx, cy), dMul (by, cx))
      val cd = dSub (dMul (cx, dy), dMul (cy, dx))
      val ad = dSub (dMul (ax, dy), dMul (ay, dx))
      val ac = dSub (dMul (ax, cy), dMul (ay, cx))
      val bd = dSub (dMul (bx, dy), dMul (by, dx))

      val alift = dAdd (dAdd (dMul (ax, ax), dMul (ay, ay)), dMul (az, az))
      val blift = dAdd (dAdd (dMul (bx, bx), dMul (by, by)), dMul (bz, bz))
      val clift = dAdd (dAdd (dMul (cx, cx), dMul (cy, cy)), dMul (cz, cz))
      val dlift = dAdd (dAdd (dMul (dx, dx), dMul (dy, dy)), dMul (dz, dz))

      val detAbc = dAdd (dSub (dMul (az, bc), dMul (bz, ac)), dMul (cz, ab))
      val detAbd = dAdd (dSub (dMul (az, bd), dMul (bz, ad)), dMul (dz, ab))
      val detAcd = dAdd (dSub (dMul (az, cd), dMul (cz, ad)), dMul (dz, ac))
      val detBcd = dAdd (dSub (dMul (bz, cd), dMul (cz, bd)), dMul (dz, bc))

      val det = dSub (dAdd (dSub (dMul (dlift, detAbc), dMul (clift, detAbd)),
                            dMul (blift, detAcd)),
                      dMul (alift, detBcd))
    in
      dyadicToReal det
    end

  fun insphere (a : point3, b : point3, c : point3, d : point3, e : point3) : real =
    if not (isFinitePt3 a andalso isFinitePt3 b andalso isFinitePt3 c
            andalso isFinitePt3 d andalso isFinitePt3 e) then
      0.0
    else
      let
        val ax = #x a - #x e
        val ay = #y a - #y e
        val az = #z a - #z e
        val bx = #x b - #x e
        val by = #y b - #y e
        val bz = #z b - #z e
        val cx = #x c - #x e
        val cy = #y c - #y e
        val cz = #z c - #z e
        val dx = #x d - #x e
        val dy = #y d - #y e
        val dz = #z d - #z e

        val axby = ax * by val aybx = ay * bx val ab = axby - aybx
        val bxcy = bx * cy val bycx = by * cx val bc = bxcy - bycx
        val cxdy = cx * dy val cydx = cy * dx val cd = cxdy - cydx
        val axdy = ax * dy val aydx = ay * dx val ad = axdy - aydx
        val axcy = ax * cy val aycx = ay * cx val ac = axcy - aycx
        val bxdy = bx * dy val bydx = by * dx val bd = bxdy - bydx

        val alift = ax * ax + ay * ay + az * az
        val blift = bx * bx + by * by + bz * bz
        val clift = cx * cx + cy * cy + cz * cz
        val dlift = dx * dx + dy * dy + dz * dz

        val detAbc = az * bc - bz * ac + cz * ab
        val detAbd = az * bd - bz * ad + dz * ab
        val detAcd = az * cd - cz * ad + dz * ac
        val detBcd = bz * cd - cz * bd + dz * bc

        val det = dlift * detAbc - clift * detAbd + blift * detAcd - alift * detBcd

        val abAbs = Real.abs axby + Real.abs aybx
        val bcAbs = Real.abs bxcy + Real.abs bycx
        val cdAbs = Real.abs cxdy + Real.abs cydx
        val adAbs = Real.abs axdy + Real.abs aydx
        val acAbs = Real.abs axcy + Real.abs aycx
        val bdAbs = Real.abs bxdy + Real.abs bydx

        val abcPerm = Real.abs az * bcAbs + Real.abs bz * acAbs + Real.abs cz * abAbs
        val abdPerm = Real.abs az * bdAbs + Real.abs bz * adAbs + Real.abs dz * abAbs
        val acdPerm = Real.abs az * cdAbs + Real.abs cz * adAbs + Real.abs dz * acAbs
        val bcdPerm = Real.abs bz * cdAbs + Real.abs cz * bdAbs + Real.abs dz * bcAbs

        val permanent =
          dlift * abcPerm + clift * abdPerm + blift * acdPerm + alift * bcdPerm
        val errBound = 2.0e~14 * permanent + 1.0e~285
      in
        if Real.isFinite permanent andalso Real.abs det > errBound then det
        else insphereExact (a, b, c, d, e)
      end

  (* ---- 4x4 matrix construction, decomposition, and normal transforms ---- *)

  fun fromCols4 (cols : real vector) : mat4 =
    if Vector.length cols <> 16 then raise Domain
    else
      let
        fun at i = Vector.sub (cols, i)
      in
        {
          m00 = at 0,  m10 = at 1,  m20 = at 2,  m30 = at 3,
          m01 = at 4,  m11 = at 5,  m21 = at 6,  m31 = at 7,
          m02 = at 8,  m12 = at 9,  m22 = at 10, m32 = at 11,
          m03 = at 12, m13 = at 13, m23 = at 14, m33 = at 15
        }
      end

  fun toCols4 (m : mat4) : real vector =
    Vector.fromList [
      #m00 m, #m10 m, #m20 m, #m30 m,
      #m01 m, #m11 m, #m21 m, #m31 m,
      #m02 m, #m12 m, #m22 m, #m32 m,
      #m03 m, #m13 m, #m23 m, #m33 m
    ]

  fun transpose4 (m : mat4) : mat4 = {
    m00 = #m00 m, m10 = #m01 m, m20 = #m02 m, m30 = #m03 m,
    m01 = #m10 m, m11 = #m11 m, m21 = #m12 m, m31 = #m13 m,
    m02 = #m20 m, m12 = #m21 m, m22 = #m22 m, m32 = #m23 m,
    m03 = #m30 m, m13 = #m31 m, m23 = #m32 m, m33 = #m33 m
  }

  fun det4 (m : mat4) : real =
    let
      val s0 = #m00 m * #m11 m - #m10 m * #m01 m
      val s1 = #m00 m * #m12 m - #m10 m * #m02 m
      val s2 = #m00 m * #m13 m - #m10 m * #m03 m
      val s3 = #m01 m * #m12 m - #m11 m * #m02 m
      val s4 = #m01 m * #m13 m - #m11 m * #m03 m
      val s5 = #m02 m * #m13 m - #m12 m * #m03 m
      val c5 = #m22 m * #m33 m - #m32 m * #m23 m
      val c4 = #m21 m * #m33 m - #m31 m * #m23 m
      val c3 = #m21 m * #m32 m - #m31 m * #m22 m
      val c2 = #m20 m * #m33 m - #m30 m * #m23 m
      val c1 = #m20 m * #m32 m - #m30 m * #m22 m
      val c0 = #m20 m * #m31 m - #m30 m * #m21 m
    in
      s0 * c5 - s1 * c4 + s2 * c3 + s3 * c2 - s4 * c1 + s5 * c0
    end

  fun mat4Compose ({translation = {dx = tx, dy = ty, dz = tz},
                    rotation,
                    scale = {dx = sx, dy = sy, dz = sz}}
                   : {translation : vec3, rotation : quat, scale : vec3}) : mat4 =
    let
      val r = quatToMat4 rotation
    in
      {
        m00 = #m00 r * sx, m10 = #m10 r * sx, m20 = #m20 r * sx, m30 = 0.0,
        m01 = #m01 r * sy, m11 = #m11 r * sy, m21 = #m21 r * sy, m31 = 0.0,
        m02 = #m02 r * sz, m12 = #m12 r * sz, m22 = #m22 r * sz, m32 = 0.0,
        m03 = tx,          m13 = ty,          m23 = tz,          m33 = 1.0
      }
    end

  fun quatFromOrthoCols (c0 : vec3, c1 : vec3, c2 : vec3) : quat =
    let
      val r00 = #dx c0 val r10 = #dy c0 val r20 = #dz c0
      val r01 = #dx c1 val r11 = #dy c1 val r21 = #dz c1
      val r02 = #dx c2 val r12 = #dy c2 val r22 = #dz c2
      val trace = r00 + r11 + r22
      val q =
        if trace > 0.0 then
          let val s = 2.0 * Math.sqrt (1.0 + trace)
          in {w = 0.25 * s, x = (r21 - r12) / s, y = (r02 - r20) / s, z = (r10 - r01) / s} end
        else if r00 > r11 andalso r00 > r22 then
          let val s = 2.0 * Math.sqrt (1.0 + r00 - r11 - r22)
          in {w = (r21 - r12) / s, x = 0.25 * s, y = (r01 + r10) / s, z = (r02 + r20) / s} end
        else if r11 > r22 then
          let val s = 2.0 * Math.sqrt (1.0 + r11 - r00 - r22)
          in {w = (r02 - r20) / s, x = (r01 + r10) / s, y = 0.25 * s, z = (r12 + r21) / s} end
        else
          let val s = 2.0 * Math.sqrt (1.0 + r22 - r00 - r11)
          in {w = (r10 - r01) / s, x = (r02 + r20) / s, y = (r12 + r21) / s, z = 0.25 * s} end
    in
      quatNormalize q
    end

  fun orthonormalizeCols (c0in : vec3, c1in : vec3) : (vec3 * vec3 * vec3) option =
    let
      val c0 = normalize3 c0in
    in
      if Real.== (normSq3 c0, 0.0) then NONE
      else
        let
          val c1 = normalize3 (subVec3 (c1in, scale3 (dot3 (c0, c1in), c0)))
        in
          if Real.== (normSq3 c1, 0.0) then NONE
          else
            let
              val c2 = normalize3 (cross3 (c0, c1))
            in
              if Real.== (normSq3 c2, 0.0) then NONE
              else SOME (c0, c1, c2)
            end
        end
    end

  fun quatFromMat4 (m : mat4) : quat =
    if not (finiteMat4 m) then quatIdentity
    else
      let
        val c0in = {dx = #m00 m, dy = #m10 m, dz = #m20 m}
        val c1in = {dx = #m01 m, dy = #m11 m, dz = #m21 m}
      in
        case orthonormalizeCols (c0in, c1in) of
          NONE => quatIdentity
        | SOME (c0, c1, c2) => quatFromOrthoCols (c0, c1, c2)
      end

  fun mat4Decompose (m : mat4) : {translation : vec3, rotation : quat, scale : vec3} option =
    if not (finiteMat4 m) then NONE
    else if Real.abs (#m30 m) > 1.0e~9
            orelse Real.abs (#m31 m) > 1.0e~9
            orelse Real.abs (#m32 m) > 1.0e~9
            orelse Real.abs (#m33 m - 1.0) > 1.0e~9 then
      NONE
    else
      let
        val c0 = {dx = #m00 m, dy = #m10 m, dz = #m20 m}
        val c1 = {dx = #m01 m, dy = #m11 m, dz = #m21 m}
        val c2 = {dx = #m02 m, dy = #m12 m, dz = #m22 m}
        val sx0 = norm3 c0
        val sy0 = norm3 c1
        val sz0 = norm3 c2
      in
        if sx0 <= 1.0e~12 orelse sy0 <= 1.0e~12 orelse sz0 <= 1.0e~12 then NONE
        else
          let
            val r0 = scale3 (1.0 / sx0, c0)
            val r1 = scale3 (1.0 / sy0, c1)
            val r2 = scale3 (1.0 / sz0, c2)
            val det3 = dot3 (r0, cross3 (r1, r2))
          in
            if Real.abs det3 <= 1.0e~12 orelse not (Real.isFinite det3) then NONE
            else
              let
                val (sx, r0') = if det3 < 0.0 then (~sx0, negVec3 r0) else (sx0, r0)
              in
                case orthonormalizeCols (r0', r1) of
                  NONE => NONE
                | SOME (o0, o1, o2) =>
                    SOME {
                      translation = {dx = #m03 m, dy = #m13 m, dz = #m23 m},
                      rotation = quatFromOrthoCols (o0, o1, o2),
                      scale = {dx = sx, dy = sy0, dz = sz0}
                    }
              end
          end
      end

  fun normalMatrix4 (m : mat4) : mat4 option =
    if not (finiteMat4 m) then NONE
    else
      let
        val maxAbs =
          Real.max (
            Real.max (Real.abs (#m00 m), Real.max (Real.abs (#m01 m), Real.abs (#m02 m))),
            Real.max (
              Real.max (Real.abs (#m10 m), Real.max (Real.abs (#m11 m), Real.abs (#m12 m))),
              Real.max (Real.abs (#m20 m), Real.max (Real.abs (#m21 m), Real.abs (#m22 m)))))
      in
        if Real.== (maxAbs, 0.0) orelse not (Real.isFinite maxAbs) then NONE
        else
          let
            val invS = 1.0 / maxAbs
            val a = #m00 m * invS val b = #m01 m * invS val c = #m02 m * invS
            val d = #m10 m * invS val e = #m11 m * invS val f = #m12 m * invS
            val g = #m20 m * invS val h = #m21 m * invS val i = #m22 m * invS
            val c00 = e * i - f * h
            val c01 = f * g - d * i
            val c02 = d * h - e * g
            val c10 = c * h - b * i
            val c11 = a * i - c * g
            val c12 = b * g - a * h
            val c20 = b * f - c * e
            val c21 = c * d - a * f
            val c22 = a * e - b * d
            val det3 = a * c00 + b * c01 + c * c02
          in
            if Real.abs det3 < detEps orelse not (Real.isFinite det3) then NONE
            else
              let
                val k = invS / det3
                val res : mat4 = {
                  m00 = c00 * k, m10 = c10 * k, m20 = c20 * k, m30 = 0.0,
                  m01 = c01 * k, m11 = c11 * k, m21 = c21 * k, m31 = 0.0,
                  m02 = c02 * k, m12 = c12 * k, m22 = c22 * k, m32 = 0.0,
                  m03 = 0.0,     m13 = 0.0,     m23 = 0.0,     m33 = 1.0
                }
              in
                if finiteMat4 res then SOME res else NONE
              end
          end
      end

  (* ---- 3D primitive geometry and ray/closest-point queries ---- *)

  fun boxSurfaceArea3 ({minX, minY, minZ, maxX, maxY, maxZ} : box3) : real =
    let
      val dx = Real.max (0.0, maxX - minX)
      val dy = Real.max (0.0, maxY - minY)
      val dz = Real.max (0.0, maxZ - minZ)
    in
      2.0 * (dx * dy + dy * dz + dz * dx)
    end

  fun boxVolume3 ({minX, minY, minZ, maxX, maxY, maxZ} : box3) : real =
    let
      val dx = Real.max (0.0, maxX - minX)
      val dy = Real.max (0.0, maxY - minY)
      val dz = Real.max (0.0, maxZ - minZ)
    in
      dx * dy * dz
    end

  fun triangleNormal3 (a : point3, b : point3, c : point3) : vec3 =
    cross3 (diff3 (b, a), diff3 (c, a))

  fun triangleArea3 (a : point3, b : point3, c : point3) : real =
    0.5 * norm3 (triangleNormal3 (a, b, c))

  fun barycentric3 ((a : point3, b : point3, c : point3), p : point3) : real * real * real =
    let
      val v0 = diff3 (b, a)
      val v1 = diff3 (c, a)
      val v2 = diff3 (p, a)
      val maxLen = Real.max (norm3 v0, norm3 v1)
    in
      if Real.== (maxLen, 0.0) orelse not (Real.isFinite maxLen) then (1.0, 0.0, 0.0)
      else
        let
          val s = 1.0 / maxLen
          val u0 = scale3 (s, v0)
          val u1 = scale3 (s, v1)
          val u2 = scale3 (s, v2)
          val d00 = dot3 (u0, u0)
          val d01 = dot3 (u0, u1)
          val d11 = dot3 (u1, u1)
          val d20 = dot3 (u2, u0)
          val d21 = dot3 (u2, u1)
          val denom = d00 * d11 - d01 * d01
        in
          if Real.abs denom <= 1.0e~24 orelse not (Real.isFinite denom) then (1.0, 0.0, 0.0)
          else
            let
              val v = (d11 * d20 - d01 * d21) / denom
              val w = (d00 * d21 - d01 * d20) / denom
              val u = 1.0 - v - w
            in
              (u, v, w)
            end
        end
    end

  fun rayBox3 ({origin, dir} : ray3,
               {minX, minY, minZ, maxX, maxY, maxZ} : box3,
               (tMin : real, tMax : real)) : (real * real) option =
    let
      fun slab (orig, d, bmin, bmax, t0, t1) =
        if Real.== (d, 0.0) then
          if orig < bmin orelse orig > bmax then NONE else SOME (t0, t1)
        else
          let
            val invD = 1.0 / d
            val ta = (bmin - orig) * invD
            val tb = (bmax - orig) * invD
            val (tNear, tFar) = if ta <= tb then (ta, tb) else (tb, ta)
            val t0' = Real.max (t0, tNear)
            val t1' = Real.min (t1, tFar)
          in
            if t0' > t1' then NONE else SOME (t0', t1')
          end
    in
      if not (isFinitePt3 origin
              andalso Real.isFinite (#dx dir) andalso Real.isFinite (#dy dir) andalso Real.isFinite (#dz dir)
              andalso Real.isFinite minX andalso Real.isFinite minY andalso Real.isFinite minZ
              andalso Real.isFinite maxX andalso Real.isFinite maxY andalso Real.isFinite maxZ
              andalso minX <= maxX andalso minY <= maxY andalso minZ <= maxZ
              andalso not (Real.isNan tMin) andalso not (Real.isNan tMax)
              andalso tMin <= tMax) then
        NONE
      else
        case slab (#x origin, #dx dir, minX, maxX, tMin, tMax) of
          NONE => NONE
        | SOME (t0x, t1x) =>
            case slab (#y origin, #dy dir, minY, maxY, t0x, t1x) of
              NONE => NONE
            | SOME (t0y, t1y) =>
                slab (#z origin, #dz dir, minZ, maxZ, t0y, t1y)
    end

  fun rayTriangle3 ({ray = {origin, dir}, v0, v1, v2, tMin, tMax, cullBackface} : {
        ray : ray3,
        v0 : point3,
        v1 : point3,
        v2 : point3,
        tMin : real,
        tMax : real,
        cullBackface : bool
      }) : {t : real, u : real, v : real, frontFace : bool} option =
    if not (isFinitePt3 origin
            andalso isFinitePt3 v0 andalso isFinitePt3 v1 andalso isFinitePt3 v2
            andalso Real.isFinite (#dx dir) andalso Real.isFinite (#dy dir) andalso Real.isFinite (#dz dir)
            andalso not (Real.isNan tMin) andalso not (Real.isNan tMax)
            andalso tMin <= tMax) then
      NONE
    else
      let
        val adx = Real.abs (#dx dir)
        val ady = Real.abs (#dy dir)
        val adz = Real.abs (#dz dir)
      in
        if Real.== (adx, 0.0) andalso Real.== (ady, 0.0) andalso Real.== (adz, 0.0) then
          NONE
        else
          let
            val kz =
              if adz >= adx andalso adz >= ady then 2
              else if ady >= adx andalso ady >= adz then 1
              else 0
            fun compVec (v : vec3, k : int) : real =
              if k = 0 then #dx v else if k = 1 then #dy v else #dz v
            val dk = compVec (dir, kz)
            val (kx, ky) =
              let
                val kx0 = (kz + 1) mod 3
                val ky0 = (kz + 2) mod 3
              in
                if dk < 0.0 then (ky0, kx0) else (kx0, ky0)
              end
            val sx = compVec (dir, kx) / dk
            val sy = compVec (dir, ky) / dk
            val sz = 1.0 / dk

            val a = diff3 (v0, origin)
            val b = diff3 (v1, origin)
            val c = diff3 (v2, origin)

            val ax = compVec (a, kx) - sx * compVec (a, kz)
            val ay = compVec (a, ky) - sy * compVec (a, kz)
            val bx = compVec (b, kx) - sx * compVec (b, kz)
            val by = compVec (b, ky) - sy * compVec (b, kz)
            val cx = compVec (c, kx) - sx * compVec (c, kz)
            val cy = compVec (c, ky) - sy * compVec (c, kz)

            val uScaled = cx * by - cy * bx
            val vScaled = ax * cy - ay * cx
            val wScaled = bx * ay - by * ax
          in
            if cullBackface then
              if uScaled < 0.0 orelse vScaled < 0.0 orelse wScaled < 0.0 then NONE
              else
                let
                  val det = uScaled + vScaled + wScaled
                in
                  if Real.== (det, 0.0) then NONE
                  else
                    let
                      val az = sz * compVec (a, kz)
                      val bz = sz * compVec (b, kz)
                      val cz = sz * compVec (c, kz)
                      val tScaled = uScaled * az + vScaled * bz + wScaled * cz
                      val invDet = 1.0 / det
                      val t = tScaled * invDet
                    in
                      if Real.isFinite t andalso t >= tMin andalso t <= tMax then
                        let
                          val u = vScaled * invDet
                          val v = wScaled * invDet
                        in
                          SOME {
                            t = if Real.== (t, 0.0) then 0.0 else t,
                            u = if Real.== (u, 0.0) then 0.0 else u,
                            v = if Real.== (v, 0.0) then 0.0 else v,
                            frontFace = true
                          }
                        end
                      else NONE
                    end
                end
            else if (uScaled < 0.0 orelse vScaled < 0.0 orelse wScaled < 0.0)
                    andalso (uScaled > 0.0 orelse vScaled > 0.0 orelse wScaled > 0.0) then
              NONE
            else
              let
                val det = uScaled + vScaled + wScaled
              in
                if Real.== (det, 0.0) then NONE
                else
                  let
                    val az = sz * compVec (a, kz)
                    val bz = sz * compVec (b, kz)
                    val cz = sz * compVec (c, kz)
                    val tScaled = uScaled * az + vScaled * bz + wScaled * cz
                    val invDet = 1.0 / det
                    val t = tScaled * invDet
                  in
                    if Real.isFinite t andalso t >= tMin andalso t <= tMax then
                      let
                        val u = vScaled * invDet
                        val v = wScaled * invDet
                      in
                        SOME {
                          t = if Real.== (t, 0.0) then 0.0 else t,
                          u = if Real.== (u, 0.0) then 0.0 else u,
                          v = if Real.== (v, 0.0) then 0.0 else v,
                          frontFace = det > 0.0
                        }
                      end
                    else NONE
                  end
              end
          end
      end

  fun closestPointTriangle3 ((a : point3, b : point3, c : point3), p : point3)
      : {point : point3, bary : real * real * real, distSq : real} =
    let
      fun mkResult (pt, bary) =
        {point = pt, bary = bary, distSq = normSq3 (diff3 (pt, p))}
      fun closestSeg (p0, p1, mkBary) =
        let
          val e = diff3 (p1, p0)
          val lenSq = dot3 (e, e)
          val t =
            if lenSq <= 0.0 then 0.0
            else clamp (0.0, 1.0) (dot3 (diff3 (p, p0), e) / lenSq)
        in
          mkResult (add3 (p0, scale3 (t, e)), mkBary t)
        end
      val ab = diff3 (b, a)
      val ac = diff3 (c, a)
      val ap = diff3 (p, a)
      val d1 = dot3 (ab, ap)
      val d2 = dot3 (ac, ap)
    in
      if d1 <= 0.0 andalso d2 <= 0.0 then
        mkResult (a, (1.0, 0.0, 0.0))
      else
        let
          val bp = diff3 (p, b)
          val d3 = dot3 (ab, bp)
          val d4 = dot3 (ac, bp)
        in
          if d3 >= 0.0 andalso d4 <= d3 then
            mkResult (b, (0.0, 1.0, 0.0))
          else
            let
              val vc = d1 * d4 - d3 * d2
            in
              if vc <= 0.0 andalso d1 >= 0.0 andalso d3 <= 0.0 then
                let
                  val denom = d1 - d3
                  val v = if denom <= 0.0 then 0.0 else clamp (0.0, 1.0) (d1 / denom)
                in
                  mkResult (add3 (a, scale3 (v, ab)), (1.0 - v, v, 0.0))
                end
              else
                let
                  val cp = diff3 (p, c)
                  val d5 = dot3 (ab, cp)
                  val d6 = dot3 (ac, cp)
                in
                  if d6 >= 0.0 andalso d5 <= d6 then
                    mkResult (c, (0.0, 0.0, 1.0))
                  else
                    let
                      val vb = d5 * d2 - d1 * d6
                    in
                      if vb <= 0.0 andalso d2 >= 0.0 andalso d6 <= 0.0 then
                        let
                          val denom = d2 - d6
                          val w = if denom <= 0.0 then 0.0 else clamp (0.0, 1.0) (d2 / denom)
                        in
                          mkResult (add3 (a, scale3 (w, ac)), (1.0 - w, 0.0, w))
                        end
                      else
                        let
                          val va = d3 * d6 - d5 * d4
                        in
                          if va <= 0.0 andalso (d4 - d3) >= 0.0 andalso (d5 - d6) >= 0.0 then
                            let
                              val denom = (d4 - d3) + (d5 - d6)
                              val w = if denom <= 0.0 then 0.0 else clamp (0.0, 1.0) ((d4 - d3) / denom)
                            in
                              mkResult (add3 (b, scale3 (w, diff3 (c, b))), (0.0, 1.0 - w, w))
                            end
                          else
                            let
                              val denom = va + vb + vc
                            in
                              if denom <= 0.0 orelse not (Real.isFinite denom) then
                                let
                                  val rAB = closestSeg (a, b, fn t => (1.0 - t, t, 0.0))
                                  val rAC = closestSeg (a, c, fn t => (1.0 - t, 0.0, t))
                                  val rBC = closestSeg (b, c, fn t => (0.0, 1.0 - t, t))
                                  val best1 = if #distSq rAB <= #distSq rAC then rAB else rAC
                                in
                                  if #distSq best1 <= #distSq rBC then best1 else rBC
                                end
                              else
                                let
                                  val invDenom = 1.0 / denom
                                  val v = clamp (0.0, 1.0) (vb * invDenom)
                                  val w = clamp (0.0, 1.0) (vc * invDenom)
                                  val u = Real.max (0.0, 1.0 - v - w)
                                  val pt = add3 (a, addVec3 (scale3 (v, ab), scale3 (w, ac)))
                                in
                                  mkResult (pt, (u, v, w))
                                end
                            end
                        end
                    end
                end
            end
        end
    end

  (* ---- 2x2 and 3x3 small matrix linear algebra ---- *)

  val mat3Identity : mat3 =
    ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))

  fun mat3RotX (rad : real) : mat3 =
    let
      val c = Math.cos rad
      val s = Math.sin rad
    in
      ((1.0, 0.0, 0.0),
       (0.0, c,   ~s),
       (0.0, s,   c))
    end

  fun mat3RotY (rad : real) : mat3 =
    let
      val c = Math.cos rad
      val s = Math.sin rad
    in
      ((c,   0.0, s),
       (0.0, 1.0, 0.0),
       (~s,  0.0, c))
    end

  fun mat3RotZ (rad : real) : mat3 =
    let
      val c = Math.cos rad
      val s = Math.sin rad
    in
      ((c,   ~s,  0.0),
       (s,   c,   0.0),
       (0.0, 0.0, 1.0))
    end

  fun mat3Mul (((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) : mat3,
               ((b00, b01, b02), (b10, b11, b12), (b20, b21, b22)) : mat3) : mat3 =
    ((a00 * b00 + a01 * b10 + a02 * b20,
      a00 * b01 + a01 * b11 + a02 * b21,
      a00 * b02 + a01 * b12 + a02 * b22),
     (a10 * b00 + a11 * b10 + a12 * b20,
      a10 * b01 + a11 * b11 + a12 * b21,
      a10 * b02 + a11 * b12 + a12 * b22),
     (a20 * b00 + a21 * b10 + a22 * b20,
      a20 * b01 + a21 * b11 + a22 * b21,
      a20 * b02 + a21 * b12 + a22 * b22))

  fun mat3Transpose (((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) : mat3) : mat3 =
    ((a00, a10, a20),
     (a01, a11, a21),
     (a02, a12, a22))

  fun mat3ApplyVec3 (((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) : mat3,
                     {dx, dy, dz} : vec3) : vec3 =
    {
      dx = a00 * dx + a01 * dy + a02 * dz,
      dy = a10 * dx + a11 * dy + a12 * dz,
      dz = a20 * dx + a21 * dy + a22 * dz
    }

  fun hypot2 (x : real, y : real) : real =
    let
      val ax = Real.abs x
      val ay = Real.abs y
      val hi = Real.max (ax, ay)
      val lo = Real.min (ax, ay)
    in
      if Real.== (hi, 0.0) then 0.0
      else if not (Real.isFinite hi) then hi
      else
        let val r = lo / hi
        in hi * Math.sqrt (1.0 + r * r) end
    end

  fun det3x3 ((a00, a01, a02) : real * real * real,
              (a10, a11, a12) : real * real * real,
              (a20, a21, a22) : real * real * real) : real =
    a00 * (a11 * a22 - a12 * a21)
    - a01 * (a10 * a22 - a12 * a20)
    + a02 * (a10 * a21 - a11 * a20)

  fun svd2x2 (a : real, b : real, c : real, d : real) =
    if not (finite4 (a, b, c, d)) then
      raise Domain
    else
      let
        val m = Real.max (Real.max (Real.abs a, Real.abs b), Real.max (Real.abs c, Real.abs d))
      in
        if Real.== (m, 0.0) then
        {u = (1.0, 0.0, 0.0, 1.0), s1 = 0.0, s2 = 0.0, vt = (1.0, 0.0, 0.0, 1.0)}
      else
        let
          val sa = a / m
          val sb = b / m
          val sc = c / m
          val sd = d / m
          val e = 0.5 * (sa + sd)
          val f = 0.5 * (sa - sd)
          val g = 0.5 * (sc + sb)
          val h = 0.5 * (sc - sb)
          val q = hypot2 (e, h)
          val r = hypot2 (f, g)
          val s1 = (q + r) * m
          val s2 = Real.abs (q - r) * m
          val a1 = Math.atan2 (g, f)
          val a2 = Math.atan2 (h, e)
          val theta = 0.5 * (a1 - a2)
          val phi = 0.5 * (a1 + a2)
          val cp = Math.cos phi
          val sp = Math.sin phi
          val ct = Math.cos theta
          val st = Math.sin theta
          val sgn = if q >= r then 1.0 else ~1.0
        in
          {u = (cp, ~sp * sgn, sp, cp * sgn),
           s1 = s1,
           s2 = s2,
           vt = (ct, st, ~st, ct)}
        end
      end

  fun symEigen3x3 (((a00, a01, a02),
                    (a10, a11, a12),
                    (a20, a21, a22)) : mat3)
      : {values : real * real * real, vectors : mat3} =
    let
      val () =
        if Real.isFinite a00 andalso Real.isFinite a01 andalso Real.isFinite a02
           andalso Real.isFinite a10 andalso Real.isFinite a11 andalso Real.isFinite a12
           andalso Real.isFinite a20 andalso Real.isFinite a21 andalso Real.isFinite a22
        then ()
        else raise Domain
      fun symCheck (x, y) =
        let val scale = Real.max (1.0, Real.abs x + Real.abs y)
        in
          if Real.abs (x - y) > 1.0e~9 * scale then raise Domain else ()
        end
      val () = (symCheck (a01, a10); symCheck (a02, a20); symCheck (a12, a21))
      val s01 = 0.5 * (a01 + a10)
      val s02 = 0.5 * (a02 + a20)
      val s12 = 0.5 * (a12 + a21)
      val maxAbs =
        Real.max (
          Real.max (Real.abs a00, Real.max (Real.abs a11, Real.abs a22)),
          Real.max (Real.abs s01, Real.max (Real.abs s02, Real.abs s12)))
    in
      if Real.== (maxAbs, 0.0) then
        {values = (0.0, 0.0, 0.0),
         vectors = ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))}
      else
        let
          val a = Array.array (9, 0.0)
          val v = Array.array (9, 0.0)
          fun getA (r, c) = Array.sub (a, r * 3 + c)
          fun setA (r, c, x) = Array.update (a, r * 3 + c, x)
          fun getV (r, c) = Array.sub (v, r * 3 + c)
          fun setV (r, c, x) = Array.update (v, r * 3 + c, x)
          val () = (
            setA (0, 0, a00 / maxAbs); setA (0, 1, s01 / maxAbs); setA (0, 2, s02 / maxAbs);
            setA (1, 0, s01 / maxAbs); setA (1, 1, a11 / maxAbs); setA (1, 2, s12 / maxAbs);
            setA (2, 0, s02 / maxAbs); setA (2, 1, s12 / maxAbs); setA (2, 2, a22 / maxAbs);
            setV (0, 0, 1.0); setV (1, 1, 1.0); setV (2, 2, 1.0)
          )
          fun maxOffDiag () =
            Real.max (Real.abs (getA (0, 1)),
                      Real.max (Real.abs (getA (0, 2)), Real.abs (getA (1, 2))))
          fun rotatePair (p, q) =
            let val apq = getA (p, q)
            in
              if Real.abs apq <= 1.0e~16 then ()
              else
                let
                  val app = getA (p, p)
                  val aqq = getA (q, q)
                  val tau = (aqq - app) / (2.0 * apq)
                  val t =
                    if tau >= 0.0 then 1.0 / (tau + Math.sqrt (1.0 + tau * tau))
                    else ~1.0 / (~tau + Math.sqrt (1.0 + tau * tau))
                  val c = 1.0 / Math.sqrt (1.0 + t * t)
                  val s = t * c
                  val rho = s / (1.0 + c)
                  fun updA k =
                    if k >= 3 then ()
                    else (
                      if k <> p andalso k <> q then
                        let
                          val g = getA (k, p)
                          val h = getA (k, q)
                          val g' = g - s * (h + rho * g)
                          val h' = h + s * (g - rho * h)
                        in
                          setA (k, p, g'); setA (p, k, g');
                          setA (k, q, h'); setA (q, k, h')
                        end
                      else ();
                      updA (k + 1)
                    )
                  fun updV k =
                    if k >= 3 then ()
                    else
                      let
                        val g = getV (k, p)
                        val h = getV (k, q)
                      in
                        setV (k, p, g - s * (h + rho * g));
                        setV (k, q, h + s * (g - rho * h));
                        updV (k + 1)
                      end
                in
                  setA (p, p, app - t * apq);
                  setA (q, q, aqq + t * apq);
                  setA (p, q, 0.0);
                  setA (q, p, 0.0);
                  updA 0;
                  updV 0
                end
            end
          fun sweep iter =
            if iter >= 50 orelse maxOffDiag () <= 1.0e~16 then ()
            else (rotatePair (0, 1); rotatePair (0, 2); rotatePair (1, 2); sweep (iter + 1))
          val () = sweep 0
          fun pairFor col =
            (getA (col, col) * maxAbs, (getV (0, col), getV (1, col), getV (2, col)))
          fun sortAsc (p0 as (e0 : real, _), p1 as (e1 : real, _), p2 as (e2 : real, _)) =
            let
              val (a0, b0) = if e0 <= e1 then (p0, p1) else (p1, p0)
              val (b1, c1) = if #1 b0 <= e2 then (b0, p2) else (p2, b0)
              val (a1, b2) = if #1 a0 <= #1 b1 then (a0, b1) else (b1, a0)
            in
              (a1, b2, c1)
            end
          val ((l0, (v00, v10, v20)), (l1, (v01, v11, v21)), (l2, (v02, v12, v22))) =
            sortAsc (pairFor 0, pairFor 1, pairFor 2)
        in
          {values = (l0, l1, l2),
           vectors = ((v00, v01, v02), (v10, v11, v12), (v20, v21, v22))}
        end
    end

  fun svd3x3 (((a00, a01, a02),
               (a10, a11, a12),
               (a20, a21, a22)) : mat3)
      : {u : mat3, s : real * real * real, vt : mat3} =
    let
      val data = Vector.fromList [a00, a01, a02, a10, a11, a12, a20, a21, a22]
      fun checkAll (k, mx) =
        if k >= 9 then mx
        else
          let val v = Vector.sub (data, k)
          in
            if not (Real.isFinite v) then raise Domain
            else checkAll (k + 1, Real.max (mx, Real.abs v))
          end
      val scale = checkAll (0, 0.0)
      val id3 : mat3 = ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))
    in
      if Real.== (scale, 0.0) then
        {u = id3, s = (0.0, 0.0, 0.0), vt = id3}
      else
        let
          val b00 = a00 / scale val b01 = a01 / scale val b02 = a02 / scale
          val b10 = a10 / scale val b11 = a11 / scale val b12 = a12 / scale
          val b20 = a20 / scale val b21 = a21 / scale val b22 = a22 / scale
          val ata00 = b00 * b00 + b10 * b10 + b20 * b20
          val ata01 = b00 * b01 + b10 * b11 + b20 * b21
          val ata02 = b00 * b02 + b10 * b12 + b20 * b22
          val ata11 = b01 * b01 + b11 * b11 + b21 * b21
          val ata12 = b01 * b02 + b11 * b12 + b21 * b22
          val ata22 = b02 * b02 + b12 * b12 + b22 * b22
          val {vectors = ((vx0, vx1, vx2), (vy0, vy1, vy2), (vz0, vz1, vz2)), ...} =
            symEigen3x3 ((ata00, ata01, ata02), (ata01, ata11, ata12), (ata02, ata12, ata22))

          fun dotT ((x0, y0, z0) : real * real * real, (x1, y1, z1) : real * real * real) : real =
            x0 * x1 + y0 * y1 + z0 * z1
          fun addT ((x0, y0, z0), (x1, y1, z1)) = (x0 + x1, y0 + y1, z0 + z1)
          fun subT ((x0, y0, z0), (x1, y1, z1)) = (x0 - x1, y0 - y1, z0 - z1)
          fun scaleT (s : real, (x, y, z)) = (s * x, s * y, s * z)
          fun normT v = Math.sqrt (dotT (v, v))
          fun crossT ((x0, y0, z0), (x1, y1, z1)) =
            (y0 * z1 - z0 * y1, z0 * x1 - x0 * z1, x0 * y1 - y0 * x1)

          fun mulB (vx, vy, vz) =
            (b00 * vx + b01 * vy + b02 * vz,
             b10 * vx + b11 * vy + b12 * vz,
             b20 * vx + b21 * vy + b22 * vz)

          fun orthUnit1 (u0 : real * real * real) : real * real * real =
            let
              val (ux, uy, uz) = u0
              val ax = Real.abs ux
              val ay = Real.abs uy
              val az = Real.abs uz
              val e =
                if ax <= ay andalso ax <= az then (1.0, 0.0, 0.0)
                else if ay <= az then (0.0, 1.0, 0.0)
                else (0.0, 0.0, 1.0)
              val w = subT (e, scaleT (dotT (u0, e), u0))
              val nw = normT w
            in
              scaleT (1.0 / nw, w)
            end

          val v0 = (vx2, vy2, vz2)
          val v1 = (vx1, vy1, vz1)
          val v2 = (vx0, vy0, vz0)

          val bv0 = mulB v0
          val bv1 = mulB v1
          val bv2 = mulB v2

          val n0 = normT bv0
          val u0 =
            if n0 > 0.0 then scaleT (1.0 / n0, bv0)
            else (1.0, 0.0, 0.0)
          val sig0 = Real.max (0.0, dotT (u0, bv0))

          val w1a = subT (bv1, scaleT (dotT (u0, bv1), u0))
          val nw1a = normT w1a
          val u1Raw =
            if nw1a > 1.0e~14 then
              let
                val u1a = scaleT (1.0 / nw1a, w1a)
                val w1b = subT (u1a, scaleT (dotT (u0, u1a), u0))
                val nw1b = normT w1b
              in
                if nw1b > 1.0e~14 then scaleT (1.0 / nw1b, w1b)
                else orthUnit1 u0
              end
            else
              orthUnit1 u0
          val d1 = dotT (u1Raw, bv1)
          val (u1, sig1) =
            if d1 < 0.0 then (scaleT (~1.0, u1Raw), ~d1)
            else (u1Raw, d1)

          val c2a = crossT (u0, u1)
          val c2b = subT (c2a, addT (scaleT (dotT (u0, c2a), u0), scaleT (dotT (u1, c2a), u1)))
          val nc2 = normT c2b
          val c2 = if nc2 > 0.0 then scaleT (1.0 / nc2, c2b) else crossT (u0, u1)
          val d2 = dotT (c2, bv2)
          val (u2, sig2) =
            if d2 < 0.0 then (scaleT (~1.0, c2), ~d2)
            else (c2, d2)

          fun sort3 (p0 as (sa : real, _, _), p1 as (sb : real, _, _), p2 as (sc : real, _, _)) =
            let
              val (a1, b1) = if sa >= sb then (p0, p1) else (p1, p0)
              val (b2, c2') = if #1 b1 >= sc then (b1, p2) else (p2, b1)
              val (a2, b3) = if #1 a1 >= #1 b2 then (a1, b2) else (b2, a1)
            in
              (a2, b3, c2')
            end

          val ((s0', u0', v0'), (s1', u1', v1'), (s2', u2', v2')) =
            sort3 ((sig0, u0, v0), (sig1, u1, v1), (sig2, u2, v2))

          fun colsToMat3 ((x0, y0, z0), (x1, y1, z1), (x2, y2, z2)) : mat3 =
            ((x0, x1, x2), (y0, y1, y2), (z0, z1, z2))

          fun rowsToMat3 (r0, r1, r2) : mat3 = (r0, r1, r2)
        in
          {u = colsToMat3 (u0', u1', u2'),
           s = (scale * s0', scale * s1', scale * s2'),
           vt = rowsToMat3 (v0', v1', v2')}
        end
    end
end
