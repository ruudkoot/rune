# structure Geom2d

[2D geometry](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Geom2d**

|  |  |
| --- | --- |
| Signature | [`GEOM2D`](../sig/GEOM2D.md) |
| Status | required |
| Members | 83 |
| Tests | not listed |
| Source | [lib/geom2d/geom2d.sml](../../../../lib/geom2d/geom2d.sml) |

## Synopsis

```sml
structure Geom2d :> GEOM2D
```

## Members

What each means is on [`GEOM2D`](../sig/GEOM2D.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`align`](../sig/GEOM2D.md#type-align) | `AlignNone` &#124; `XMinYMin` &#124; `XMidYMin` &#124; `XMaxYMin` &#124; `XMinYMid` &#124; `XMidYMid` &#124; `XMaxYMid` &#124; `XMinYMax` &#124; `XMidYMax` &#124; `XMaxYMax` |
| type | [`arc_center`](../sig/GEOM2D.md#type-arc_center) | `{cx : real, cy : real, deltaThetaRad : real, phiRad : real, rx : real, ry : real, theta1Rad : real}` |
| type | [`arc_endpoint`](../sig/GEOM2D.md#type-arc_endpoint) | `{from : point, largeArc : bool, rx : real, ry : real, sweep : bool, to : point, xAxisRotationDeg : real}` |
| datatype | [`bbox`](../sig/GEOM2D.md#type-bbox) | `EmptyBox` &#124; `Box` |
| type | [`box`](../sig/GEOM2D.md#type-box) | `{maxX : real, maxY : real, minX : real, minY : real}` |
| type | [`decomposed`](../sig/GEOM2D.md#type-decomposed) | `{angleRad : real, scaleX : real, scaleY : real, skewXRad : real, tx : real, ty : real}` |
| type | [`matrix`](../sig/GEOM2D.md#type-matrix) | `{a : real, b : real, c : real, d : real, e : real, f : real}` |
| datatype | [`meet_or_slice`](../sig/GEOM2D.md#type-meet_or_slice) | `Meet` &#124; `Slice` |
| type | [`point`](../sig/GEOM2D.md#type-point) | `{x : real, y : real}` |
| datatype | [`segment`](../sig/GEOM2D.md#type-segment) | `SegLine` &#124; `SegQuad` &#124; `SegCubic` &#124; `SegArc` |
| type | [`size`](../sig/GEOM2D.md#type-size) | `{height : real, width : real}` |
| type | [`vec`](../sig/GEOM2D.md#type-vec) | `{dx : real, dy : real}` |
| val | [`addVec`](../sig/GEOM2D.md#val-addvec) | `point * vec -> point` |
| val | [`addVecs`](../sig/GEOM2D.md#val-addvecs) | `vec * vec -> vec` |
| val | [`applyBBox`](../sig/GEOM2D.md#val-applybbox) | `matrix * bbox -> bbox` |
| val | [`applyBox`](../sig/GEOM2D.md#val-applybox) | `matrix * box -> box` |
| val | [`applyPoint`](../sig/GEOM2D.md#val-applypoint) | `matrix * point -> point` |
| val | [`applyVec`](../sig/GEOM2D.md#val-applyvec) | `matrix * vec -> vec` |
| val | [`arcToCenter`](../sig/GEOM2D.md#val-arctocenter) | `arc_endpoint -> arc_center option` |
| val | [`arcToCubics`](../sig/GEOM2D.md#val-arctocubics) | `arc_endpoint -> (point * point * point * point) list` |
| val | [`boxCenter`](../sig/GEOM2D.md#val-boxcenter) | `box -> point` |
| val | [`boxFromPoints`](../sig/GEOM2D.md#val-boxfrompoints) | `point list -> bbox` |
| val | [`boxFromRect`](../sig/GEOM2D.md#val-boxfromrect) | `{height : real, width : real, x : real, y : real} -> box` |
| val | [`boxSize`](../sig/GEOM2D.md#val-boxsize) | `box -> size` |
| val | [`containsPoint`](../sig/GEOM2D.md#val-containspoint) | `box * point -> bool` |
| val | [`contoursBounds`](../sig/GEOM2D.md#val-contoursbounds) | `segment list list -> bbox` |
| val | [`cross`](../sig/GEOM2D.md#val-cross) | `vec * vec -> real` |
| val | [`decompose`](../sig/GEOM2D.md#val-decompose) | `matrix -> decomposed option` |
| val | [`det`](../sig/GEOM2D.md#val-det) | `matrix -> real` |
| val | [`dist`](../sig/GEOM2D.md#val-dist) | `point * point -> real` |
| val | [`dot`](../sig/GEOM2D.md#val-dot) | `vec * vec -> real` |
| val | [`emptyBBox`](../sig/GEOM2D.md#val-emptybbox) | `bbox` |
| val | [`endAngleRad`](../sig/GEOM2D.md#val-endanglerad) | `segment -> real option` |
| val | [`evalSegment`](../sig/GEOM2D.md#val-evalsegment) | `segment * real -> point` |
| val | [`expandBBox`](../sig/GEOM2D.md#val-expandbbox) | `bbox * point -> bbox` |
| val | [`flattenContours`](../sig/GEOM2D.md#val-flattencontours) | `real * segment list list -> (point * point) list` |
| val | [`flattenSegment`](../sig/GEOM2D.md#val-flattensegment) | `real * segment -> point list` |
| val | [`identity`](../sig/GEOM2D.md#val-identity) | `matrix` |
| val | [`intersectBox`](../sig/GEOM2D.md#val-intersectbox) | `box * box -> box option` |
| val | [`inverse`](../sig/GEOM2D.md#val-inverse) | `matrix -> matrix option` |
| val | [`isFiniteMatrix`](../sig/GEOM2D.md#val-isfinitematrix) | `matrix -> bool` |
| val | [`isFinitePoint`](../sig/GEOM2D.md#val-isfinitepoint) | `point -> bool` |
| val | [`isFiniteSegment`](../sig/GEOM2D.md#val-isfinitesegment) | `segment -> bool` |
| val | [`isIdentityMatrix`](../sig/GEOM2D.md#val-isidentitymatrix) | `matrix -> bool` |
| val | [`lerpPt`](../sig/GEOM2D.md#val-lerppt) | `real -> point * point -> point` |
| val | [`mul`](../sig/GEOM2D.md#val-mul) | `matrix * matrix -> matrix` |
| val | [`negVec`](../sig/GEOM2D.md#val-negvec) | `vec -> vec` |
| val | [`norm`](../sig/GEOM2D.md#val-norm) | `vec -> real` |
| val | [`normSq`](../sig/GEOM2D.md#val-normsq) | `vec -> real` |
| val | [`normalize`](../sig/GEOM2D.md#val-normalize) | `vec -> vec` |
| val | [`origin`](../sig/GEOM2D.md#val-origin) | `point` |
| val | [`padBBox`](../sig/GEOM2D.md#val-padbbox) | `real -> bbox -> bbox` |
| val | [`padBox`](../sig/GEOM2D.md#val-padbox) | `real -> box -> box` |
| val | [`pointBBox`](../sig/GEOM2D.md#val-pointbbox) | `point -> bbox` |
| val | [`pointToSegDistSq`](../sig/GEOM2D.md#val-pointtosegdistsq) | `point * point * point -> real` |
| val | [`pt`](../sig/GEOM2D.md#val-pt) | `real * real -> point` |
| val | [`quadToCubic`](../sig/GEOM2D.md#val-quadtocubic) | `point * point * point -> point * point * point * point` |
| val | [`rotateAroundDeg`](../sig/GEOM2D.md#val-rotatearounddeg) | `real * real * real -> matrix` |
| val | [`rotateDeg`](../sig/GEOM2D.md#val-rotatedeg) | `real -> matrix` |
| val | [`rotateRad`](../sig/GEOM2D.md#val-rotaterad) | `real -> matrix` |
| val | [`scale`](../sig/GEOM2D.md#val-scale) | `real * real -> matrix` |
| val | [`scaleVec`](../sig/GEOM2D.md#val-scalevec) | `real * vec -> vec` |
| val | [`segmentBounds`](../sig/GEOM2D.md#val-segmentbounds) | `segment -> box` |
| val | [`segmentEnd`](../sig/GEOM2D.md#val-segmentend) | `segment -> point` |
| val | [`segmentLength`](../sig/GEOM2D.md#val-segmentlength) | `segment -> real` |
| val | [`segmentStart`](../sig/GEOM2D.md#val-segmentstart) | `segment -> point` |
| val | [`skewXDeg`](../sig/GEOM2D.md#val-skewxdeg) | `real -> matrix` |
| val | [`skewYDeg`](../sig/GEOM2D.md#val-skewydeg) | `real -> matrix` |
| val | [`splitSegment`](../sig/GEOM2D.md#val-splitsegment) | `segment * real -> segment * segment` |
| val | [`startAngleRad`](../sig/GEOM2D.md#val-startanglerad) | `segment -> real option` |
| val | [`subPt`](../sig/GEOM2D.md#val-subpt) | `point * point -> vec` |
| val | [`subVec`](../sig/GEOM2D.md#val-subvec) | `point * vec -> point` |
| val | [`subVecs`](../sig/GEOM2D.md#val-subvecs) | `vec * vec -> vec` |
| val | [`tangentAt`](../sig/GEOM2D.md#val-tangentat) | `segment * real -> vec` |
| val | [`transformContours`](../sig/GEOM2D.md#val-transformcontours) | `matrix * segment list list -> segment list list` |
| val | [`transformSegment`](../sig/GEOM2D.md#val-transformsegment) | `matrix * segment -> segment` |
| val | [`translate`](../sig/GEOM2D.md#val-translate) | `real * real -> matrix` |
| val | [`unionBBox`](../sig/GEOM2D.md#val-unionbbox) | `bbox * bbox -> bbox` |
| val | [`unionBox`](../sig/GEOM2D.md#val-unionbox) | `box * box -> box` |
| val | [`vec`](../sig/GEOM2D.md#val-vec) | `real * real -> vec` |
| val | [`viewBoxMatrix`](../sig/GEOM2D.md#val-viewboxmatrix) | `{align : align, meetOrSlice : meet_or_slice, viewBox : box, viewport : box} -> matrix` |
| val | [`windingNumber`](../sig/GEOM2D.md#val-windingnumber) | `point * (point * point) list -> int` |
| val | [`zeroVec`](../sig/GEOM2D.md#val-zerovec) | `vec` |

---

<sub>Generated by runedoc from lib/geom2d/geom2d.sml; do not edit.</sub>
