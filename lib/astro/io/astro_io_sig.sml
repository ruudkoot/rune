(* I/O, FITS, XML, and JSON boundary adapters for `lib/astro`:
   IERS EOP `ByteSource` readers, CCSDS OMM XML/JSON parsers, FITS WCS header
   conversion, IVOA MOC 2.0 JSON/FITS codecs, photometry `FitsArray`/`FitsTable`
   conversions, and astrometric quad-index FITS persistence.

   Area: Science and engineering *)
signature ASTRO_IO =
sig
  (* ---- IERS EOP Stream Parsers ---- *)

  (* `parseIersFinals2000A lim src` parses USNO/IERS finals2000A.all records from `src`. *)
  val parseIersFinals2000A : AstroError.limits -> ByteSource.source -> AstroTime.eop_table

  (* `parseIersEopc04 lim src` parses IERS `EOP 14/20 C04` tables from `src`. *)
  val parseIersEopc04 : AstroError.limits -> ByteSource.source -> AstroTime.eop_table

  (* ---- CCSDS OMM XML & JSON Parsers ---- *)

  (* `parseOmmXml doc` parses CCSDS OMM XML (`<omm>`) orbital elements from `doc`. *)
  val parseOmmXml : Xml.document -> AstroOrbit.gp_elements list

  (* `parseOmmJson v` parses CCSDS/CelesTrak OMM JSON object or array from `v`. *)
  val parseOmmJson : Json.value -> AstroOrbit.gp_elements list

  (* ---- FITS WCS Adapters ---- *)

  (* `wcsFromFitsHeader {header, alt, docOpt}` parses a primary or alternating WCS from a `Fits.header`.

     Uses `alt = NONE` for primary or `SOME #"A"..#"Z"` for alternating WCS, resolving `-TAB` and `CPDIS`/`D2IM` extensions from `docOpt`. *)
  val wcsFromFitsHeader : {
    header : Fits.header,
    alt : char option,
    docOpt : Fits.document option
  } -> Wcs.t

  (* `wcsToFitsHeader {wcs, alt}` emits canonical FITS WCS header cards as a `Fits.header`. *)
  val wcsToFitsHeader : {wcs : Wcs.t, alt : char option} -> Fits.header

  (* ---- IVOA MOC 2.0 JSON & FITS Codecs ---- *)

  (* `smocFromJson lim v` parses an IVOA MOC 2.0 JSON object via `lib/json`. *)
  val smocFromJson : AstroError.limits -> Json.value -> AstroMoc.smoc

  (* `smocToJson m` serializes `m` as an IVOA MOC 2.0 `Json.value`. *)
  val smocToJson : AstroMoc.smoc -> Json.value

  (* `smocFromFits hdu` decodes an IVOA MOC 2.0 FITS `BINTABLE` (`NUNIQ` column). *)
  val smocFromFits : Fits.hdu -> AstroMoc.smoc

  (* `smocToFits m` encodes `m` as an IVOA MOC 2.0 FITS `BINTABLE` HDU. *)
  val smocToFits : AstroMoc.smoc -> Fits.hdu

  (* ---- Photometry FITS Conversions ---- *)

  (* `fitsArrayToImage2d arr` extracts a 2D physical `AstroPhot.image2d` from a 2D `FitsArray.t`. *)
  val fitsArrayToImage2d : FitsArray.t -> AstroPhot.image2d

  (* `image2dToFitsArray img` wraps a 2D `AstroPhot.image2d` as an `F64` `FitsArray.t`. *)
  val image2dToFitsArray : AstroPhot.image2d -> FitsArray.t

  (* `segMapToFitsArray seg` wraps a 2D `AstroPhot.seg_map` as an `I32` `FitsArray.t`. *)
  val segMapToFitsArray : AstroPhot.seg_map -> FitsArray.t

  (* `sourcesToFitsTable srcs` converts detected `AstroPhot.source vector` into a standard `FitsTable.t`. *)
  val sourcesToFitsTable : AstroPhot.source vector -> FitsTable.t

  (* ---- Plate-Solving Quad-Index FITS Codecs ---- *)

  (* `writeQuadIndex (idx, sink)` serializes a Rune quad index as a portable FITS `BINTABLE` file to `sink`. *)
  val writeQuadIndex : AstroSolve.quad_index * ByteSink.sink -> unit

  (* `readQuadIndex lim src` reads a Rune quad index from `src`. *)
  val readQuadIndex : AstroError.limits -> ByteSource.source -> AstroSolve.quad_index

  (* `readAstrometryNetIndex lim src` loads an upstream astrometry.net FITS index (`STARS`/`QUADS`/`CODES` and `KDTREE_*`) from `src`. *)
  val readAstrometryNetIndex : AstroError.limits -> ByteSource.source -> AstroSolve.quad_index

  (* `catalogFromFitsTable {table, raCol, decCol, magCol, idColOpt}` extracts an `AstroSolve.catalog_star vector` from a `FitsTable.t`. *)
  val catalogFromFitsTable : {
    table : FitsTable.t,
    raCol : string,
    decCol : string,
    magCol : string,
    idColOpt : string option
  } -> AstroSolve.catalog_star vector
end
