(* ISO WKB, PostGIS EWKB, and OGC GeoPackage StandardBinary WKB codec for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GIS_LIMITS`, `WKT` *)
signature WKB =
sig
  (* Byte order of serialized multi-byte numbers (aliased to `Binary.order`). *)
  datatype byte_order = datatype Binary.order

  (* Configuration options for WKB decoding and ISO curve linearization. *)
  type decode_options = {
    limits : GisLimits.limits,
    arcSegments : int,
    arcTolerance : real option
  }

  (* Decoded OGC GeoPackage StandardBinary WKB container with header metadata. *)
  type gpkg_decoded = {
    srid : int,
    envelope : GeoGeom.bbox option,
    zRange : (real * real) option,
    mRange : (real * real) option,
    empty : bool,
    geom : GeoGeom.t
  }

  (* Default decoder options using `GisLimits.defaults` and `16` arc segments per quadrant.

     Example: `#arcSegments Wkb.defaultDecodeOptions = 16` *)
  val defaultDecodeOptions : decode_options

  (* `decode bytes` decodes ISO WKB, PostGIS EWKB, or GeoPackage binary WKB using `defaultDecodeOptions`.

     Raises: `GisError.GisError` on malformed headers, truncated payloads, or exceeded limits.

     Example: `GeoGeom.geomTypeName (Wkb.decode (Wkb.encode (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))) = "Point"` *)
  val decode : Word8Vector.vector -> GeoGeom.t

  (* `decodeWith opts bytes` decodes ISO WKB, PostGIS EWKB, or GeoPackage WKB under explicit `opts`.

     Raises: `GisError.GisError` on invalid WKB or pre-allocation limit/bounds violations. *)
  val decodeWith : decode_options -> Word8Vector.vector -> GeoGeom.t

  (* `encode g` encodes `g` as little-endian EWKB if `srid` is `SOME _`, or ISO WKB otherwise.

     Example: `Word8Vector.length (Wkb.encode (GeoGeom.point (GeoGeom.xy (0.0, 0.0)))) = 21` *)
  val encode : GeoGeom.t -> Word8Vector.vector

  (* `encodeIso order g` encodes `g` as strict OGC/ISO 13249-3 WKB in byte order `order`.

     Example: `Word8Vector.sub (Wkb.encodeIso Wkb.BigEndian (GeoGeom.point (GeoGeom.xy (0.0, 0.0))), 0) = 0wx00` *)
  val encodeIso : byte_order -> GeoGeom.t -> Word8Vector.vector

  (* `encodeEwkb order g` encodes `g` as PostGIS Extended WKB in byte order `order`.

     Example: `#srid (Wkb.decode (Wkb.encodeEwkb Wkb.LittleEndian (GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (1.0, 2.0)))))) = SOME 4326` *)
  val encodeEwkb : byte_order -> GeoGeom.t -> Word8Vector.vector

  (* `decodeGeoPackage bytes` decodes an OGC GeoPackage StandardBinary WKB blob (`"GP"` header + ISO WKB).

     Raises: `GisError.GisError` on missing `"GP"` magic, invalid flags, truncation, or exceeded limits.

     Example: `#srid (Wkb.decodeGeoPackage (Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = true} (GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (1.0, 2.0)))))) = 4326` *)
  val decodeGeoPackage : Word8Vector.vector -> gpkg_decoded

  (* `decodeGeoPackageWith opts bytes` decodes a GeoPackage binary geometry blob under explicit `opts`.

     Raises: `GisError.GisError` on invalid header/WKB or exceeded limits. *)
  val decodeGeoPackageWith : decode_options -> Word8Vector.vector -> gpkg_decoded

  (* `encodeGeoPackage {order, includeEnvelope} g` encodes `g` as an OGC GeoPackage StandardBinary blob.

     Example: `Word8Vector.sub (Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = false} (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), 0) = 0wx47` *)
  val encodeGeoPackage : {order : byte_order, includeEnvelope : bool} -> GeoGeom.t -> Word8Vector.vector
end
