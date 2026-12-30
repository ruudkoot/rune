(* Pure 3D points, vectors, monoidal bounding boxes, unit quaternions, 4x4
   homogeneous transforms, perspective/orthographic/isometric cameras,
   6-plane clip-space frustum clipping, and 3D plane splitting.

   Area: Graphics *)
signature GEOM3D =
sig
  (* ---- Types ---- *)

  (* A 3D Cartesian point with `(x, y, z)` coordinates. *)
  type point3 = {x : real, y : real, z : real}

  (* A 3D displacement, direction, or normal vector `(dx, dy, dz)`. *)
  type vec3 = {dx : real, dy : real, dz : real}

  (* A non-empty 3D axis-aligned bounding box `[minX, maxX] x [minY, maxY] x [minZ, maxZ]`. *)
  type box3 = {minX : real, minY : real, minZ : real, maxX : real, maxY : real, maxZ : real}

  (* A 3D axis-aligned bounding box that may be empty, forming a monoid under `unionBox3`. *)
  datatype bbox3 =
      EmptyBox3 (* the empty 3D bounding box, identity for `unionBox3` *)
    | Box3 of box3 (* a non-empty 3D bounding box *)

  (* A quaternion `w + x*i + y*j + z*k` representing 3D orientations when unit-length. *)
  type quat = {w : real, x : real, y : real, z : real}

  (* A 3D plane satisfying `dot3 (normal, p) + d = 0`. *)
  type plane3 = {normal : vec3, d : real}

  (* A 3D ray starting at `origin` and extending along unit direction `dir`. *)
  type ray3 = {origin : point3, dir : vec3}

  (* A column-major 4x4 homogeneous transformation matrix operating on column vectors. *)
  type mat4

  (* A row-major 3x3 real matrix represented as a triple of row triples `((r0c0, r0c1, r0c2), (r1c0, r1c1, r1c2), (r2c0, r2c1, r2c2))`. *)
  type mat3 = (real * real * real) * (real * real * real) * (real * real * real)

  (* Camera projection models mapping eye space to OpenGL symmetric NDC `[-1, 1]^3`. *)
  datatype projection =
      Perspective of {fovYRad : real, aspect : real, near : real, far : real} (* perspective frustum with vertical field of view `fovYRad`, `aspect`, and `0 < near < far` *)
    | Orthographic of {left : real, right : real, bottom : real, top : real, near : real, far : real} (* parallel orthographic box `[left, right] x [bottom, top] x [-far, -near]` *)
    | Isometric of {scale : real, aspect : real, near : real, far : real} (* symmetric parallel box with half-height `scale`, half-width `scale * aspect`, and `[near, far]` *)

  (* A right-handed 3D camera with eye position, look target, up hint, and projection. *)
  type camera = {
    eye : point3,
    target : point3,
    up : vec3,
    projection : projection
  }

  (* Classification and split output of a 3D polygon tested against a splitting plane. *)
  datatype split_result =
      AllFront (* all vertices lie on the front side or within tolerance of the plane *)
    | AllBack (* all vertices lie on the back side or within tolerance of the plane *)
    | AllCoplanar (* all vertices lie within tolerance of the plane *)
    | Split of {front : point3 list, back : point3 list} (* polygon straddles the plane and splits into `front` and `back` polygons *)

  (* ---- Constants, points, and vectors ---- *)

  (* The 3D origin point `(0.0, 0.0, 0.0)`.

     Example: `Real.== (#x origin3, 0.0) andalso Real.== (#y origin3, 0.0) andalso Real.== (#z origin3, 0.0)` *)
  val origin3 : point3

  (* The zero 3D vector `(0.0, 0.0, 0.0)`.

     Example: `Real.== (norm3 zeroVec3, 0.0)` *)
  val zeroVec3 : vec3

  (* The unit vector along the positive X axis `(1.0, 0.0, 0.0)`.

     Example: `Real.== (#dx unitX, 1.0) andalso Real.== (norm3 unitX, 1.0)` *)
  val unitX : vec3

  (* The unit vector along the positive Y axis `(0.0, 1.0, 0.0)`.

     Example: `Real.== (#dy unitY, 1.0) andalso Real.== (norm3 unitY, 1.0)` *)
  val unitY : vec3

  (* The unit vector along the positive Z axis `(0.0, 0.0, 1.0)`.

     Example: `Real.== (#dz unitZ, 1.0) andalso Real.== (norm3 unitZ, 1.0)` *)
  val unitZ : vec3

  (* `pt3 (x, y, z)` constructs the 3D point `{x = x, y = y, z = z}`.

     Example: `Real.== (#z (pt3 (1.0, 2.0, 3.0)), 3.0)` *)
  val pt3 : real * real * real -> point3

  (* `vec3 (dx, dy, dz)` constructs the 3D vector `{dx = dx, dy = dy, dz = dz}`.

     Example: `Real.== (#dy (vec3 (1.0, ~2.0, 3.0)), ~2.0)` *)
  val vec3 : real * real * real -> vec3

  (* `add3 (p, v)` translates point `p` by displacement vector `v`.

     Example: `Real.== (#z (add3 (pt3 (1.0, 2.0, 3.0), vec3 (4.0, 5.0, 6.0))), 9.0)` *)
  val add3 : point3 * vec3 -> point3

  (* `sub3 (p, v)` translates point `p` by the negation of vector `v`.

     Example: `Real.== (#x (sub3 (pt3 (5.0, 4.0, 3.0), vec3 (2.0, 1.0, 1.0))), 3.0)` *)
  val sub3 : point3 * vec3 -> point3

  (* `diff3 (p1, p2)` is the displacement vector `p1 - p2` from `p2` to `p1`.

     Example: `Real.== (#dx (diff3 (pt3 (5.0, 2.0, 1.0), pt3 (2.0, 2.0, 1.0))), 3.0)` *)
  val diff3 : point3 * point3 -> vec3

  (* `subPt3 (p1, p2)` is an alias for `diff3`, matching `Geom2d.subPt`.

     Example: `Real.== (#dx (subPt3 (pt3 (5.0, 2.0, 1.0), pt3 (2.0, 2.0, 1.0))), 3.0)` *)
  val subPt3 : point3 * point3 -> vec3

  (* `addVec3 (u, v)` is the componentwise sum `u + v`.

     Example: `Real.== (#dz (addVec3 (vec3 (1.0, 2.0, 3.0), vec3 (4.0, 5.0, 6.0))), 9.0)` *)
  val addVec3 : vec3 * vec3 -> vec3

  (* `subVec3 (u, v)` is the componentwise difference `u - v`.

     Example: `Real.== (#dy (subVec3 (vec3 (5.0, 7.0, 9.0), vec3 (1.0, 2.0, 3.0))), 5.0)` *)
  val subVec3 : vec3 * vec3 -> vec3

  (* `negVec3 v` negates all three components of `v`.

     Example: `Real.== (#dx (negVec3 (vec3 (3.0, ~4.0, 5.0))), ~3.0)` *)
  val negVec3 : vec3 -> vec3

  (* `scale3 (s, v)` multiplies all three components of `v` by scalar `s`.

     Example: `Real.== (#dz (scale3 (2.5, vec3 (1.0, 2.0, 4.0))), 10.0)` *)
  val scale3 : real * vec3 -> vec3

  (* `dot3 (u, v)` is the Euclidean inner product `u.dx * v.dx + u.dy * v.dy + u.dz * v.dz`.

     Example: `Real.== (dot3 (vec3 (1.0, 2.0, 3.0), vec3 (4.0, 5.0, 6.0)), 32.0)` *)
  val dot3 : vec3 * vec3 -> real

  (* `cross3 (u, v)` is the right-handed 3D cross product `u x v`.

     Example: `Real.== (#dz (cross3 (unitX, unitY)), 1.0)` *)
  val cross3 : vec3 * vec3 -> vec3

  (* `normSq3 v` is the squared Euclidean length `dot3 (v, v)`.

     Example: `Real.== (normSq3 (vec3 (2.0, 3.0, 6.0)), 49.0)` *)
  val normSq3 : vec3 -> real

  (* `norm3 v` is the Euclidean length of `v`, scaled to avoid overflow and underflow.

     Example: `Real.== (norm3 (vec3 (2.0, 3.0, 6.0)), 7.0)` *)
  val norm3 : vec3 -> real

  (* `normalize3 v` returns the unit vector in the direction of `v`, or `zeroVec3` when zero or non-finite.

     Example: `Real.abs (norm3 (normalize3 (vec3 (3.0, 4.0, 12.0))) - 1.0) < 1.0e~12` *)
  val normalize3 : vec3 -> vec3

  (* `dist3 (p1, p2)` is the Euclidean distance between `p1` and `p2`.

     Example: `Real.== (dist3 (pt3 (1.0, 2.0, 3.0), pt3 (3.0, 5.0, 9.0)), 7.0)` *)
  val dist3 : point3 * point3 -> real

  (* `lerp3 (p0, p1, t)` linearly interpolates between `p0` at `t = 0.0` and `p1` at `t = 1.0`.

     Example: `Real.== (#z (lerp3 (pt3 (0.0, 0.0, 0.0), pt3 (4.0, 8.0, 12.0), 0.25)), 3.0)` *)
  val lerp3 : point3 * point3 * real -> point3

  (* `lerpPt3 t (p0, p1)` is the curried alias for `lerp3`, matching `Geom2d.lerpPt`.

     Example: `Real.== (#z (lerpPt3 0.25 (pt3 (0.0, 0.0, 0.0), pt3 (4.0, 8.0, 12.0))), 3.0)` *)
  val lerpPt3 : real -> point3 * point3 -> point3

  (* ---- 3D axis-aligned bounding boxes ---- *)

  (* The empty 3D bounding box `EmptyBox3`, left and right identity of `unionBox3`.

     Example: `case emptyBox3 of EmptyBox3 => true | Box3 _ => false` *)
  val emptyBox3 : bbox3

  (* `pointBox3 p` returns the degenerate `Box3` whose minimum and maximum corners both equal `p`.

     Example: `case pointBox3 (pt3 (1.0, 2.0, 3.0)) of Box3 b => Real.== (#minZ b, 3.0) andalso Real.== (#maxZ b, 3.0) | EmptyBox3 => false` *)
  val pointBox3 : point3 -> bbox3

  (* `boxFromPoints3 pts` returns the tightest `bbox3` enclosing `pts`, or `EmptyBox3` if empty.

     Example: `case boxFromPoints3 [pt3 (1.0, 2.0, 3.0), pt3 (~1.0, 5.0, 0.0)] of Box3 b => Real.== (#minX b, ~1.0) | EmptyBox3 => false` *)
  val boxFromPoints3 : point3 list -> bbox3

  (* `unionBox3 (a, b)` is the monoidal union of two possibly empty 3D bounding boxes.

     Example: `case unionBox3 (pointBox3 (pt3 (1.0, 2.0, 3.0)), pointBox3 (pt3 (~1.0, 5.0, 0.0))) of Box3 b => Real.== (#minX b, ~1.0) andalso Real.== (#maxY b, 5.0) | EmptyBox3 => false` *)
  val unionBox3 : bbox3 * bbox3 -> bbox3

  (* `unionBBox3 (a, b)` is an alias for `unionBox3`, matching `Geom2d.unionBBox`.

     Example: `case unionBBox3 (emptyBox3, pointBox3 (pt3 (1.0, 2.0, 3.0))) of Box3 b => Real.== (#minZ b, 3.0) | EmptyBox3 => false` *)
  val unionBBox3 : bbox3 * bbox3 -> bbox3

  (* `intersectBox3 (a, b)` returns the intersection of two boxes, or `NONE` if disjoint.

     Example: `case intersectBox3 ({minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 4.0, maxY = 4.0, maxZ = 4.0}, {minX = 2.0, minY = 1.0, minZ = 3.0, maxX = 6.0, maxY = 3.0, maxZ = 5.0}) of SOME b => Real.== (#minX b, 2.0) andalso Real.== (#maxZ b, 4.0) | NONE => false` *)
  val intersectBox3 : box3 * box3 -> box3 option

  (* `padBox3 d b` expands (or shrinks when negative) `b` by `d` on every face.

     Example: `Real.== (#maxX (padBox3 1.0 {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0}), 3.0)` *)
  val padBox3 : real -> box3 -> box3

  (* `padBBox3 d bb` pads `Box3` by `d` and preserves `EmptyBox3`, matching `Geom2d.padBBox`.

     Example: `case padBBox3 1.0 emptyBox3 of EmptyBox3 => true | Box3 _ => false` *)
  val padBBox3 : real -> bbox3 -> bbox3

  (* `containsPoint3 (b, p)` tests whether `p` lies inside or on the boundary of `b`.

     Example: `containsPoint3 ({minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0}, pt3 (1.0, 2.0, 0.0))` *)
  val containsPoint3 : box3 * point3 -> bool

  (* `expandBox3 (bb, p)` returns the smallest `bbox3` containing both `bb` and point `p`.

     Example: `case expandBox3 (emptyBox3, pt3 (4.0, 5.0, 6.0)) of Box3 b => Real.== (#maxX b, 4.0) | EmptyBox3 => false` *)
  val expandBox3 : bbox3 * point3 -> bbox3

  (* `boxCenter3 b` returns the midpoint of bounding box `b`.

     Example: `Real.== (#y (boxCenter3 {minX = 0.0, minY = 2.0, minZ = 4.0, maxX = 2.0, maxY = 6.0, maxZ = 8.0}), 4.0)` *)
  val boxCenter3 : box3 -> point3

  (* ---- Unit quaternions ---- *)

  (* The identity unit quaternion `{w = 1.0, x = 0.0, y = 0.0, z = 0.0}`.

     Example: `Real.== (#w quatIdentity, 1.0) andalso Real.== (#x quatIdentity, 0.0)` *)
  val quatIdentity : quat

  (* `quatNormalize q` normalizes `q` to unit length, returning `quatIdentity` if zero or non-finite.

     Example: `let val q = quatNormalize {w = 0.0, x = 3.0, y = 4.0, z = 0.0} in Real.abs (#x q - 0.6) < 1.0e~12 andalso Real.abs (#y q - 0.8) < 1.0e~12 end` *)
  val quatNormalize : quat -> quat

  (* `quatFromAxisAngle (axis, angleRad)` builds the unit quaternion rotating by `angleRad` about `axis`.

     Returns `quatIdentity` when `axis` has zero length.

     Example: `let val q = quatFromAxisAngle (unitZ, Math.pi / 2.0) val v = quatRotateVec (q, unitX) in Real.abs (#dx v) < 1.0e~12 andalso Real.abs (#dy v - 1.0) < 1.0e~12 end` *)
  val quatFromAxisAngle : vec3 * real -> quat

  (* `quatMul (q1, q2)` computes the Hamilton product `q1 * q2`.

     Rotating a vector by `quatMul (q1, q2)` applies `q2` first and then `q1`.

     Example: `let val q = quatFromAxisAngle (unitZ, Math.pi / 2.0) val v = quatRotateVec (quatMul (q, q), unitX) in Real.abs (#dx v + 1.0) < 1.0e~12 end` *)
  val quatMul : quat * quat -> quat

  (* `quatConj q` returns the conjugate `{w = #w q, x = ~(#x q), y = ~(#y q), z = ~(#z q)}`.

     Example: `Real.== (#z (quatConj {w = 1.0, x = 2.0, y = 3.0, z = 4.0}), ~4.0)` *)
  val quatConj : quat -> quat

  (* `quatRotateVec (q, v)` rotates vector `v` by unit quaternion `q` (normalizing `q` first).

     Example: `let val v = quatRotateVec (quatFromAxisAngle (unitX, Math.pi / 2.0), unitY) in Real.abs (#dz v - 1.0) < 1.0e~12 end` *)
  val quatRotateVec : quat * vec3 -> vec3

  (* `quatSlerp (q0, q1, t)` performs shortest-arc spherical linear interpolation between `q0` and `q1`.

     Negates `q1` when `q0 . q1 < 0` to follow the shorter great-circle arc and falls back to normalized linear interpolation when `cos Omega > 0.9995`.

     Example: `let val q = quatSlerp (quatIdentity, quatFromAxisAngle (unitZ, Math.pi / 2.0), 0.5) val v = quatRotateVec (q, unitX) in Real.abs (#dx v - Math.sqrt 0.5) < 1.0e~12 end` *)
  val quatSlerp : quat * quat * real -> quat

  (* `quatToMat4 q` converts unit quaternion `q` to its equivalent 4x4 rotation matrix.

     Example: `let val m = quatToMat4 (quatFromAxisAngle (unitY, Math.pi / 2.0)) val v = transformVec4 (m, unitZ) in Real.abs (#dx v - 1.0) < 1.0e~12 end` *)
  val quatToMat4 : quat -> mat4

  (* ---- Column-major 4x4 homogeneous transforms ---- *)

  (* The 4x4 identity matrix.

     Example: `Real.== (#x (transformPoint4 (identity4, pt3 (3.0, 4.0, 5.0))), 3.0)` *)
  val identity4 : mat4

  (* `translate4 (tx, ty, tz)` builds the 4x4 translation matrix shifting points by `(tx, ty, tz)`.

     Example: `Real.== (#z (transformPoint4 (translate4 (1.0, 2.0, 3.0), pt3 (4.0, 5.0, 6.0))), 9.0)` *)
  val translate4 : real * real * real -> mat4

  (* `scale4 (sx, sy, sz)` builds the 4x4 scaling matrix multiplying axes by `(sx, sy, sz)`.

     Example: `Real.== (#y (transformPoint4 (scale4 (2.0, 3.0, 4.0), pt3 (1.0, 2.0, 3.0))), 6.0)` *)
  val scale4 : real * real * real -> mat4

  (* `rotateX4 rad` builds the right-handed 4x4 rotation matrix by `rad` radians around `+X`.

     Example: `Real.abs (#dz (transformVec4 (rotateX4 (Math.pi / 2.0), unitY)) - 1.0) < 1.0e~12` *)
  val rotateX4 : real -> mat4

  (* `rotateY4 rad` builds the right-handed 4x4 rotation matrix by `rad` radians around `+Y`.

     Example: `Real.abs (#dx (transformVec4 (rotateY4 (Math.pi / 2.0), unitZ)) - 1.0) < 1.0e~12` *)
  val rotateY4 : real -> mat4

  (* `rotateZ4 rad` builds the right-handed 4x4 rotation matrix by `rad` radians around `+Z`.

     Example: `Real.abs (#dy (transformVec4 (rotateZ4 (Math.pi / 2.0), unitX)) - 1.0) < 1.0e~12` *)
  val rotateZ4 : real -> mat4

  (* `mul4 (a, b)` multiplies 4x4 matrices `a` and `b` so `b` applies first and `a` applies second.

     Example: `Real.== (#x (transformPoint4 (mul4 (translate4 (10.0, 0.0, 0.0), scale4 (2.0, 2.0, 2.0)), pt3 (3.0, 0.0, 0.0))), 16.0)` *)
  val mul4 : mat4 * mat4 -> mat4

  (* `invert4 m` returns `SOME mInv` such that `mul4 (m, mInv) = identity4`, or `NONE` if singular.

     Uses Gauss-Jordan elimination with partial pivoting and returns `NONE` when `|det m| < 1e~12` or any entry is non-finite.

     Example: `not (isSome (invert4 (scale4 (1.0, 0.0, 1.0))))` *)
  val invert4 : mat4 -> mat4 option

  (* `inverse4 m` is an alias for `invert4`, matching `Geom2d.inverse`.

     Example: `not (isSome (inverse4 (scale4 (1.0, 0.0, 1.0))))` *)
  val inverse4 : mat4 -> mat4 option

  (* `transformPoint4 (m, p)` applies `m` to homogeneous point `(x, y, z, 1)` and divides by `w`.

     For affine transforms `w = 1.0`; if `|w| <= 1e~15`, division is skipped.

     Example: `Real.== (#y (transformPoint4 (translate4 (1.0, 2.0, 3.0), pt3 (10.0, 20.0, 30.0))), 22.0)` *)
  val transformPoint4 : mat4 * point3 -> point3

  (* `applyPoint4 (m, p)` is an alias for `transformPoint4`, matching `Geom2d.applyPoint`.

     Example: `Real.== (#y (applyPoint4 (translate4 (1.0, 2.0, 3.0), pt3 (10.0, 20.0, 30.0))), 22.0)` *)
  val applyPoint4 : mat4 * point3 -> point3

  (* `transformVec4 (m, v)` applies the upper-left 3x3 linear part of `m` to `v`, ignoring translation.

     Example: `Real.== (#dx (transformVec4 (translate4 (99.0, 99.0, 99.0), vec3 (2.0, 3.0, 4.0))), 2.0)` *)
  val transformVec4 : mat4 * vec3 -> vec3

  (* `applyVec4 (m, v)` is an alias for `transformVec4`, matching `Geom2d.applyVec`.

     Example: `Real.== (#dx (applyVec4 (translate4 (99.0, 99.0, 99.0), vec3 (2.0, 3.0, 4.0))), 2.0)` *)
  val applyVec4 : mat4 * vec3 -> vec3

  (* `transformHomogeneous4 (m, p)` multiplies `m` by `(x, y, z, 1.0)` and returns `(xc, yc, zc, wc)`.

     Example: `let val (x, y, z, w) = transformHomogeneous4 (translate4 (1.0, 2.0, 3.0), pt3 (4.0, 5.0, 6.0)) in Real.== (x, 5.0) andalso Real.== (w, 1.0) end` *)
  val transformHomogeneous4 : mat4 * point3 -> real * real * real * real

  (* ---- Cameras and projections ---- *)

  (* `lookAt cfg` builds a right-handed view matrix looking from `eye` toward `target` along `-Z`.

     Handles degenerate parallel `up` vectors by selecting an orthogonal fallback axis.

     Example: `let val v = lookAt {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY} val p = transformPoint4 (v, origin3) in Real.abs (#z p + 5.0) < 1.0e~12 end` *)
  val lookAt : {eye : point3, target : point3, up : vec3} -> mat4

  (* `orbitCamera cfg` places a Z-up spherical orbit camera around `target` at `distance`.

     Clamps `elevationDeg` to `[~89.9, 89.9]` so the right vector never degenerates at the poles.

     Example: `let val c = orbitCamera {target = origin3, distance = 10.0, azimuthDeg = 0.0, elevationDeg = 95.0, projection = Isometric {scale = 5.0, aspect = 1.0, near = 0.1, far = 100.0}} in Real.abs (dist3 (#eye c, origin3) - 10.0) < 1.0e~9 end` *)
  val orbitCamera : {
    target : point3,
    distance : real,
    azimuthDeg : real,
    elevationDeg : real,
    projection : projection
  } -> camera

  (* `viewMatrix cam` returns the right-handed `lookAt` view matrix of `cam`.

     Example: `let val c = {eye = pt3 (0.0, 0.0, 4.0), target = origin3, up = unitY, projection = Isometric {scale = 2.0, aspect = 1.0, near = 1.0, far = 10.0}} in Real.abs (#z (transformPoint4 (viewMatrix c, #eye c))) < 1.0e~12 end` *)
  val viewMatrix : camera -> mat4

  (* `projMatrix cam` returns the OpenGL symmetric NDC `[-1, 1]^3` projection matrix of `cam`.

     Raises: `Domain` if any projection parameter is non-finite, if `Perspective` violates `0 < fovYRad < pi`, `aspect > 0`, or `0 < near < far`, if `Orthographic` has `left = right`, `bottom = top`, or `near = far`, if `Isometric` has `scale <= 0`, `aspect <= 0`, or `near = far`, or if any entry of the resulting matrix overflows.

     Example: `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} val p = transformPoint4 (projMatrix c, pt3 (0.0, 0.0, ~1.0)) in Real.abs (#z p + 1.0) < 1.0e~12 end` *)
  val projMatrix : camera -> mat4

  (* `viewProjMatrix cam` returns `mul4 (projMatrix cam, viewMatrix cam)`.

     Raises: `Domain` if `projMatrix cam` raises `Domain`.

     Example: `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} val p = transformPoint4 (viewProjMatrix c, pt3 (0.0, 0.0, 4.0)) in Real.abs (#z p + 1.0) < 1.0e~12 end` *)
  val viewProjMatrix : camera -> mat4

  (* ---- Viewport projection, unprojection, and 6-plane frustum clipping ---- *)

  (* `projectPoint (vp, viewport) p` projects `p` into top-down `viewport` coordinates and NDC depth.

     Returns `NONE` if the clip-space `w` coordinate is `<= 1e~12` or non-finite. NDC `y = 1.0` maps to `minY` and `y = ~1.0` maps to `maxY`.

     Example: `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} val vp = viewProjMatrix c val box = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 100.0} in case projectPoint (vp, box) origin3 of SOME (q, _) => Real.abs (#x q - 50.0) < 1.0e~12 andalso Real.abs (#y q - 50.0) < 1.0e~12 | NONE => false end` *)
  val projectPoint : mat4 * Geom2d.box -> point3 -> (Geom2d.point * real) option

  (* `unprojectRay (vp, viewport) pt` casts a world-space ray from the near plane through `pt`.

     Exact inverse of `projectPoint` for invertible `vp` and non-degenerate `viewport`; returns `NONE` if `vp` is singular or `viewport` has zero width or height.

     Example: `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} val vp = viewProjMatrix c val box = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 100.0} in case unprojectRay (vp, box) (Geom2d.pt (50.0, 50.0)) of SOME r => Real.abs (#dz (#dir r) + 1.0) < 1.0e~12 | NONE => false end` *)
  val unprojectRay : mat4 * Geom2d.box -> Geom2d.point -> ray3 option

  (* `clipSegmentFrustum vp (a, b)` clips segment `(a, b)` against all 6 homogeneous frustum planes.

     Uses homogeneous Liang-Barsky strictly before perspective division and returns the clipped world-space endpoints, or `NONE` if completely outside.

     Example: `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} in case clipSegmentFrustum (viewProjMatrix c) (pt3 (0.0, 0.0, 10.0), pt3 (0.0, 0.0, 0.0)) of SOME (a, b) => Real.abs (#z a - 4.0) < 1.0e~12 andalso Real.abs (#z b) < 1.0e~12 | NONE => false end` *)
  val clipSegmentFrustum : mat4 -> point3 * point3 -> (point3 * point3) option

  (* `clipPolygonFrustum vp pts` clips polygon `pts` against all 6 homogeneous frustum planes.

     Applies 4D Sutherland-Hodgman before perspective division and returns the surviving world-space polygon vertices, or `[]` if fewer than 3 vertices remain.

     Example: `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} in List.length (clipPolygonFrustum (viewProjMatrix c) [pt3 (~0.5, ~0.5, 0.0), pt3 (0.5, ~0.5, 0.0), pt3 (0.0, 0.5, 0.0)]) = 3 end` *)
  val clipPolygonFrustum : mat4 -> point3 list -> point3 list

  (* `clipTriangleFrustum vp (a, b, c)` clips triangle `(a, b, c)` to the frustum and fan-triangulates it.

     Handles near-plane crossing triangles (`wc <= 0`) without perspective blowups and preserves counter-clockwise winding.

     Example: `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} in List.length (clipTriangleFrustum (viewProjMatrix c) (pt3 (~0.5, ~0.5, 0.0), pt3 (0.5, ~0.5, 0.0), pt3 (0.0, 0.5, 0.0))) = 1 end` *)
  val clipTriangleFrustum : mat4 -> point3 * point3 * point3 -> (point3 * point3 * point3) list

  (* ---- 3D planes and BSP plane splitting ---- *)

  (* `planeFromTriangle (a, b, c)` computes the unit-normal plane of triangle `(a, b, c)`.

     Uses right-handed normal `normalize3 (cross3 (diff3 (b, a), diff3 (c, a)))` and returns `NONE` for degenerate or collinear triangles.

     Example: `case planeFromTriangle (origin3, pt3 (1.0, 0.0, 0.0), pt3 (0.0, 1.0, 0.0)) of SOME pl => Real.abs (#dz (#normal pl) - 1.0) < 1.0e~12 andalso Real.abs (#d pl) < 1.0e~12 | NONE => false` *)
  val planeFromTriangle : point3 * point3 * point3 -> plane3 option

  (* `signedPlaneDist (plane, p)` returns `dot3 (#normal plane, p) + #d plane`.

     Positive values lie on the front side toward `#normal plane` and negative values lie behind it.

     Example: `Real.== (signedPlaneDist ({normal = unitZ, d = ~2.0}, pt3 (0.0, 0.0, 5.0)), 3.0)` *)
  val signedPlaneDist : plane3 * point3 -> real

  (* `splitPolygonByPlane (plane, eps) pts` classifies and splits polygon `pts` against `plane`.

     Vertices within `|s| <= |eps|` are coplanar; straddling polygons split cleanly while preserving winding order and total area.

     Example: `case splitPolygonByPlane ({normal = unitX, d = 0.0}, 1.0e~7) [pt3 (~1.0, 0.0, 0.0), pt3 (1.0, 0.0, 0.0), pt3 (1.0, 1.0, 0.0), pt3 (~1.0, 1.0, 0.0)] of Split {front, back} => List.length front = 4 andalso List.length back = 4 | _ => false` *)
  val splitPolygonByPlane : plane3 * real -> point3 list -> split_result

  (* `splitSegmentByPlane (plane, eps) (a, b)` splits segment `(a, b)` into front and back pieces.

     Coplanar segments are placed in `front` with `back = NONE` so total segment length is conserved without duplication.

     Example: `let val r = splitSegmentByPlane ({normal = unitX, d = 0.0}, 1.0e~7) (pt3 (~2.0, 0.0, 0.0), pt3 (2.0, 0.0, 0.0)) in isSome (#front r) andalso isSome (#back r) end` *)
  val splitSegmentByPlane : plane3 * real -> point3 * point3 -> {front : (point3 * point3) option, back : (point3 * point3) option}

  (* ---- Angles, rotations, and Kabsch alignment ---- *)

  (* `angle3 (u, v)` is the unsigned angle in `[0, pi]` between `u` and `v`.

     Computed stably via `atan2(|u x v|, u . v)` after normalization; returns `0.0` if either vector is zero.

     Example: `Real.abs (angle3 (unitX, unitY) - Math.pi / 2.0) < 1.0e~12` *)
  val angle3 : vec3 * vec3 -> real

  (* `dihedral3 (p0, p1, p2, p3)` is the IUPAC signed torsion angle in `(~pi, pi]` around `p1 -> p2`.

     Returns `0.0` if any consecutive bond vector is zero or collinear.

     Example: `Real.abs (dihedral3 (pt3 (0.0, 1.0, 0.0), origin3, pt3 (0.0, 0.0, 1.0), pt3 (0.0, ~1.0, 1.0)) - Math.pi) < 1.0e~12` *)
  val dihedral3 : point3 * point3 * point3 * point3 -> real

  (* `rodriguesRotate3 {pivot, axis, angleRad} p` rotates `p` about the line through `pivot` along `axis` by `angleRad`.

     Returns `p` unchanged when `axis` has zero length.

     Example: `let val p = rodriguesRotate3 {pivot = origin3, axis = unitZ, angleRad = Math.pi / 2.0} (pt3 (1.0, 0.0, 0.0)) in Real.abs (#x p) < 1.0e~12 andalso Real.abs (#y p - 1.0) < 1.0e~12 end` *)
  val rodriguesRotate3 : {pivot : point3, axis : vec3, angleRad : real} -> point3 -> point3

  (* `centroid3 pts` is the arithmetic mean of `pts`, or `origin3` when `pts` is empty.

     Example: `Real.== (#x (centroid3 (Vector.fromList [pt3 (0.0, 0.0, 0.0), pt3 (4.0, 0.0, 0.0)])), 2.0)` *)
  val centroid3 : point3 vector -> point3

  (* `kabschAlign (mobile, target)` finds the optimal proper rotation and translation aligning `mobile` onto `target`.

     Solves Horn's 4x4 symmetric quaternion eigensystem by cyclic Jacobi iteration so `det rotation = +1` and
     `transformPoint4 (mul4 (translate4 (#dx translation, #dy translation, #dz translation), rotation), mobile[i])` aligns onto `target`.
     Returns `{rotation = identity4, quat = quatIdentity, translation = zeroVec3, rmsd = 0.0}` when both vectors are empty.

     Raises: `Domain` when `mobile` and `target` differ in length or contain non-finite coordinates.

     Example: `let val pts = Vector.fromList [pt3 (1.0, 0.0, 0.0), pt3 (0.0, 1.0, 0.0), pt3 (0.0, 0.0, 1.0)] val r = kabschAlign (pts, pts) in Real.abs (#rmsd r) < 1.0e~12 end` *)
  val kabschAlign : point3 vector * point3 vector -> {
    rotation : mat4,
    quat : quat,
    translation : vec3,
    rmsd : real
  }

  (* ---- Adaptive-exact 3D geometric predicates ---- *)

  (* `orient3d (a, b, c, d)` returns the signed 6x volume `det(a - d, b - d, c - d)`.

     Positive when `d` lies below the oriented plane `(a, b, c)` (looking from `d`, `(a, b, c)` appears counter-clockwise),
     negative when above, and `0.0` when coplanar, using an adaptive floating-point filter with exact dyadic `IntInf` fallback. *)
  val orient3d : point3 * point3 * point3 * point3 -> real

  (* `insphere (a, b, c, d, e)` tests whether `e` lies inside the circumsphere of tetrahedron `(a, b, c, d)`.

     For positively oriented `(a, b, c, d)` (`orient3d (a, b, c, d) > 0`), positive means strictly inside,
     negative outside, and `0.0` cospherical, with exact dyadic `IntInf` fallback on near-zero cases. *)
  val insphere : point3 * point3 * point3 * point3 * point3 -> real

  (* ---- 4x4 matrix construction, decomposition, and normal transforms ---- *)

  (* `fromCols4 cols` builds a column-major `mat4` from 16 column-major entries (OpenGL / glTF layout).

     Raises: `Domain` if `Vector.length cols <> 16`. *)
  val fromCols4 : real vector -> mat4

  (* `toCols4 m` extracts the 16 column-major entries of `m` (OpenGL / glTF layout). *)
  val toCols4 : mat4 -> real vector

  (* `transpose4 m` returns the transpose of 4x4 matrix `m`. *)
  val transpose4 : mat4 -> mat4

  (* `det4 m` returns the determinant of 4x4 matrix `m`. *)
  val det4 : mat4 -> real

  (* `mat4Compose {translation, rotation, scale}` builds `T * R * S` with `rotation` normalized. *)
  val mat4Compose : {translation : vec3, rotation : quat, scale : vec3} -> mat4

  (* `mat4Decompose m` decomposes affine TRS matrix `m` into `{translation, rotation, scale}`, or `NONE` if singular or projective. *)
  val mat4Decompose : mat4 -> {translation : vec3, rotation : quat, scale : vec3} option

  (* `normalMatrix4 m` computes the inverse-transpose of the upper-left 3x3 linear part of `m`, or `NONE` if singular. *)
  val normalMatrix4 : mat4 -> mat4 option

  (* `quatFromMat4 m` extracts a unit quaternion from the orthonormalized upper-left 3x3 rotation part of `m`. *)
  val quatFromMat4 : mat4 -> quat

  (* ---- 3D primitive geometry and ray/closest-point queries ---- *)

  (* `boxSurfaceArea3 b` returns the surface area `2 * (dx*dy + dy*dz + dz*dx)` of `b`. *)
  val boxSurfaceArea3 : box3 -> real

  (* `boxVolume3 b` returns the volume `(maxX - minX) * (maxY - minY) * (maxZ - minZ)` of `b`. *)
  val boxVolume3 : box3 -> real

  (* `triangleNormal3 (a, b, c)` returns the unnormalized right-handed normal `(b - a) x (c - a)`. *)
  val triangleNormal3 : point3 * point3 * point3 -> vec3

  (* `triangleArea3 (a, b, c)` returns the non-negative area `0.5 * ||(b - a) x (c - a)||`. *)
  val triangleArea3 : point3 * point3 * point3 -> real

  (* `barycentric3 ((a, b, c), p)` computes barycentric coordinates `(u, v, w)` of `p` with respect to `(a, b, c)` (`u + v + w = 1`). *)
  val barycentric3 : (point3 * point3 * point3) * point3 -> real * real * real

  (* `rayBox3 (ray, box, (tMin, tMax))` intersects `ray` against `box` within `[tMin, tMax]`, returning `SOME (tEnter, tExit)` or `NONE`. *)
  val rayBox3 : ray3 * box3 * (real * real) -> (real * real) option

  (* `rayTriangle3 cfg` performs watertight Woop (2013) ray-triangle intersection within `[tMin, tMax]`.

     Returns `SOME {t, u, v, frontFace}` where hit point is `(1 - u - v) * v0 + u * v1 + v * v2`, or `NONE` on miss. *)
  val rayTriangle3 : {
    ray : ray3,
    v0 : point3,
    v1 : point3,
    v2 : point3,
    tMin : real,
    tMax : real,
    cullBackface : bool
  } -> {t : real, u : real, v : real, frontFace : bool} option

  (* `closestPointTriangle3 ((a, b, c), p)` returns the exact closest point on triangle `(a, b, c)` to `p`, its barycentrics, and squared distance. *)
  val closestPointTriangle3 : (point3 * point3 * point3) * point3 -> {
    point : point3,
    bary : real * real * real,
    distSq : real
  }

  (* ---- 2x2 and 3x3 small matrix linear algebra ---- *)

  (* The 3x3 row-major identity matrix.

     Example: `let val v = mat3ApplyVec3 (mat3Identity, vec3 (1.0, 2.0, 3.0)) in Real.== (#dx v, 1.0) andalso Real.== (#dz v, 3.0) end` *)
  val mat3Identity : mat3

  (* `mat3RotX rad` builds the right-handed 3x3 rotation matrix by `rad` radians around `+X`.

     Example: `Real.abs (#dz (mat3ApplyVec3 (mat3RotX (Math.pi / 2.0), unitY)) - 1.0) < 1.0e~12` *)
  val mat3RotX : real -> mat3

  (* `mat3RotY rad` builds the right-handed 3x3 rotation matrix by `rad` radians around `+Y`.

     Example: `Real.abs (#dx (mat3ApplyVec3 (mat3RotY (Math.pi / 2.0), unitZ)) - 1.0) < 1.0e~12` *)
  val mat3RotY : real -> mat3

  (* `mat3RotZ rad` builds the right-handed 3x3 rotation matrix by `rad` radians around `+Z`.

     Example: `Real.abs (#dy (mat3ApplyVec3 (mat3RotZ (Math.pi / 2.0), unitX)) - 1.0) < 1.0e~12` *)
  val mat3RotZ : real -> mat3

  (* `mat3Mul (a, b)` multiplies 3x3 row-major matrices `a` and `b` so `b` applies first and `a` applies second.

     Example: `let val m = mat3Mul (mat3RotZ (Math.pi / 2.0), mat3RotX (Math.pi / 2.0)) val v = mat3ApplyVec3 (m, unitY) in Real.abs (#dz v - 1.0) < 1.0e~12 end` *)
  val mat3Mul : mat3 * mat3 -> mat3

  (* `mat3Transpose m` returns the transpose of 3x3 row-major matrix `m`.

     Example: `Real.== (#dz (mat3ApplyVec3 (mat3Transpose ((1.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, 0.0, 0.0)), unitY)), 1.0)` *)
  val mat3Transpose : mat3 -> mat3

  (* `mat3ApplyVec3 (m, v)` multiplies 3x3 row-major matrix `m` by column vector `v`.

     Example: `Real.== (#dx (mat3ApplyVec3 (((2.0, 0.0, 0.0), (0.0, 3.0, 0.0), (0.0, 0.0, 4.0)), vec3 (1.0, 2.0, 3.0))), 2.0)` *)
  val mat3ApplyVec3 : mat3 * vec3 -> vec3

  (* `det3x3 (r0, r1, r2)` returns the determinant of the 3x3 row-major matrix with rows `r0`, `r1`, and `r2`.

     Example: `Real.abs (det3x3 ((1.0, 0.0, 0.0), (0.0, 2.0, 0.0), (0.0, 0.0, ~3.0)) + 6.0) < 1.0e~14` *)
  val det3x3 : mat3 -> real

  (* `svd2x2 (a, b, c, d)` computes the exact singular value decomposition `U * diag(s1, s2) * V^T` of the 2x2 row-major matrix `((a, b), (c, d))` with `s1 >= s2 >= 0`.

     Raises: `Domain` if any entry is non-finite.

     Example: `let val {s1, s2, ...} = svd2x2 (3.0, 0.0, 0.0, ~2.0) in Real.abs (s1 - 3.0) < 1.0e~14 andalso Real.abs (s2 - 2.0) < 1.0e~14 end` *)
  val svd2x2 : real * real * real * real -> {
    u : real * real * real * real,
    s1 : real,
    s2 : real,
    vt : real * real * real * real
  }

  (* `symEigen3x3 m` computes ascending eigenvalues `(l0, l1, l2)` and orthonormal column eigenvectors `vectors` of a real symmetric 3x3 row-major matrix `m`.

     Raises: `Domain` if `m` is not symmetric or contains non-finite entries.

     Example: `let val {values = (l0, l1, l2), ...} = symEigen3x3 ((6.0, ~2.0, 2.0), (~2.0, 3.0, ~1.0), (2.0, ~1.0, 3.0)) in Real.abs (l0 - 2.0) < 1.0e~12 andalso Real.abs (l1 - 2.0) < 1.0e~12 andalso Real.abs (l2 - 8.0) < 1.0e~12 end` *)
  val symEigen3x3 : mat3 -> {
    values : real * real * real,
    vectors : mat3
  }

  (* `svd3x3 m` computes the singular value decomposition `U * diag(s1, s2, s3) * V^T` of a 3x3 row-major matrix `m` with `s1 >= s2 >= s3 >= 0`.

     Returns row-major orthogonal 3x3 matrices `u` and `vt` and descending singular values `s = (s1, s2, s3)`.

     Raises: `Domain` if `m` contains non-finite entries.

     Example: `let val {s = (s1, s2, s3), ...} = svd3x3 ((3.0, 0.0, 0.0), (0.0, ~2.0, 0.0), (0.0, 0.0, 1.0)) in Real.abs (s1 - 3.0) < 1.0e~14 andalso Real.abs (s2 - 2.0) < 1.0e~14 andalso Real.abs (s3 - 1.0) < 1.0e~14 end` *)
  val svd3x3 : mat3 -> {
    u : mat3,
    s : real * real * real,
    vt : mat3
  }
end
