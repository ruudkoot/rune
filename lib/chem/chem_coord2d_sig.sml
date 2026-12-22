(* Pure-geometry 2D molecular coordinate layout, ring-template and spring
   placement, `E`/`Z` double-bond enforcement, overlap resolution, and
   tetrahedral wedge/hash assignment.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_PERCEIVE`, `Geom2d`, `Geom2dSpatial`, `Optimize` *)
signature CHEM_COORD2D =
sig
  (* `compute2dCoords mol` computes clean, non-overlapping 2D coordinates (1.5 A bond length) for every atom in `mol`.

     Handles single and fused/spiro/bridged ring assemblies, zigzag chains, linear `sp` groups, `E`/`Z` alkenes, and disconnected fragments.

     Raises: `ChemError.Error` if ring perception limits are exceeded.

     Example: `Vector.length (compute2dCoords ChemMol.empty) = 0` *)
  val compute2dCoords : ChemMol.t -> Geom2d.point vector

  (* `assignWedgeBonds (mol, coords)` sets `DirWedge` or `DirHash` on one bond per tetrahedral stereocenter in `mol`.

     Selects an acyclic or lowest-ring-order neighbor bond and orients `src` at the stereocenter so `ChemPerceive.assignStereochemistry` recovers the chiral configuration.

     Raises: `ChemError.Error` with `Format` if `Vector.length coords <> ChemMol.atomCount mol` or any coordinate is non-finite.

     Example: `ChemMol.atomCount (assignWedgeBonds (ChemMol.empty, Vector.fromList [])) = 0` *)
  val assignWedgeBonds : ChemMol.t * Geom2d.point vector -> ChemMol.t

  (* `add2dConformer mol` computes 2D coordinates, attaches conformer `{id = 0, is3d = false, coords}` at `z = 0.0`, and assigns wedge/hash bonds.

     Raises: `ChemError.Error` if coordinate generation or wedge assignment fails.

     Example: `List.length (ChemMol.conformers (add2dConformer ChemMol.empty)) = 1` *)
  val add2dConformer : ChemMol.t -> ChemMol.t
end
