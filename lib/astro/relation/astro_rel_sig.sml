(* Bidirectional relational DataFrame bridge between `lib/astro` catalogs
   (`FitsTable.t`, `AstroVo.votable_table`, `AstroPhot.source`) and
   `lib/relation` (`Rel.t`), plus spherical spatial catalog cross-match joins.

   Area: Science and engineering *)
signature ASTRO_REL =
sig
  (* ---- FITS & VOTable <-> `Rel.t` Conversions ---- *)

  (* `fitsTableToRel tbl` converts scalar and 1D-string columns of `tbl` into an unboxed columnar `Rel.t` preserving `TNULLn`/`NaN` nulls. *)
  val fitsTableToRel : FitsTable.t -> Rel.t

  (* `relToFitsTable r` encodes a materialized `Rel.t` into a FITS `BINTABLE`-ready `FitsTable.t`. *)
  val relToFitsTable : Rel.t -> FitsTable.t

  (* `votableToRel vt` converts an IVOA `AstroVo.votable_table` into a `Rel.t`. *)
  val votableToRel : AstroVo.votable_table -> Rel.t

  (* `relToVotable {name, coosys, rel}` converts a `Rel.t` into an IVOA `AstroVo.votable_table`. *)
  val relToVotable : {
    name : string option,
    coosys : AstroVo.votable_coosys list,
    rel : Rel.t
  } -> AstroVo.votable_table

  (* ---- Photometry Catalogs & Spherical Cross-Match Joins ---- *)

  (* `sourcesToRel srcs` exports `AstroPhot.source vector` detections into a typed `Rel.t`.

     Columns emitted are `id`, `x`, `y`, `flux`, `peak`, `fwhm`, `a`, `b`, `theta`, `kron_r`, `sharpness`, `roundness`, `npix`, and `flags`. *)
  val sourcesToRel : AstroPhot.source vector -> Rel.t

  (* `skyJoin {left, right, leftRa, leftDec, rightRa, rightDec, maxSep, sepCol}` performs an angular cross-match inner join between two `Rel.t` sky catalogs.

     Coordinates in `leftRa`/`leftDec` and `rightRa`/`rightDec` are in degrees and indexed via `AstroVo` spherical KD-trees within `maxSep`, appending match separation in arcseconds as `sepCol`. *)
  val skyJoin : {
    left : Rel.t,
    right : Rel.t,
    leftRa : real RelCol.col,
    leftDec : real RelCol.col,
    rightRa : real RelCol.col,
    rightDec : real RelCol.col,
    maxSep : AstroConst.angle,
    sepCol : real RelCol.col
  } -> Rel.t
end
