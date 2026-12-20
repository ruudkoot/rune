(* Demand-loaded stacked multi-level Unicode/ASCII pivot cross-tab formatting
   (`role Pretty.doc`), cube summary banners, and CSV export (`lib/csv`) for
   `CellSet.t` and `Cube.t`.

   Area: Databases *)
signature CUBE_FMT =
sig
  (* Semantic style role attached to `Pretty.doc` annotations for pivot rendering. *)
  datatype role =
      RoleBorder       (* Box-drawing borders and cross-tab grid separators. *)
    | RoleAxisHeader   (* Hierarchy / level header labels on columns and rows. *)
    | RoleMember       (* Ordinary dimension member captions. *)
    | RoleSubtotal     (* Bold `[All]` / parent subtotal rows and columns. *)
    | RoleMeasure      (* Measure captions. *)
    | RoleNumber       (* Right-aligned numeric cell values. *)
    | RoleEmpty        (* Faint empty-cell placeholders. *)
    | RoleError        (* Highlighted `#DIV/0!`, `#CYCLE!`, `#N/A` cell errors. *)
    | RoleBanner       (* Cube metadata, slicer tuple, and HOLAP/ROLAP telemetry banner. *)

  (* Pivot-grid rendering budget and style options. *)
  type options = {
    maxRows : int,         (* Maximum row positions displayed before eliding middle rows (default `24`). *)
    maxCols : int,         (* Maximum column positions displayed before eliding trailing columns (default `12`). *)
    maxCellWidth : int,    (* Maximum display columns per cell before truncation (default `28`). *)
    ascii : bool,          (* `true` for 7-bit ASCII borders (`+---+`), `false` for UTF-8 box drawing. *)
    showSlicer : bool,     (* Show active `WHERE` slicer tuple banner above the grid. *)
    showStats : bool,      (* Show MOLAP/ROLAP/SQLite telemetry footer below the grid. *)
    indentHierarchy : bool, (* Indent nested hierarchy levels on axis 1 (`ROWS`). *)
    emptyText : string     (* Placeholder rendered for `CubeVal.Empty` cells (default `""`). *)
  }

  (* Default formatting options (`maxRows = 24`, `maxCols = 12`, `maxCellWidth = 28`, Unicode borders). *)
  val defaultOptions : options

  (* `cellSetToDoc opts cs` renders `cs` as a stacked multi-level pivot cross-tab `role Pretty.doc` (supporting 0D, 1D, 2D, and N-D page slices). *)
  val cellSetToDoc : options -> CellSet.t -> role Pretty.doc

  (* `cellSetToString cs` renders `cs` to a plain string using `defaultOptions`. *)
  val cellSetToString : CellSet.t -> string

  (* `cellSetToStringWith opts cs` renders `cs` to a plain string under `opts`. *)
  val cellSetToStringWith : options -> CellSet.t -> string

  (* `cubeSummaryToDoc opts c` renders a concise schema, dimension, measure, cuboid, and mode overview of `c`. *)
  val cubeSummaryToDoc : options -> Cube.t -> role Pretty.doc

  (* `cubeSummaryToString c` renders the summary of `c` as a plain string. *)
  val cubeSummaryToString : Cube.t -> string

  (* `toCsvString cs` exports a flattened 2D/N-D `CellSet.t` as strict RFC 4180 CSV via `lib/csv`. *)
  val toCsvString : CellSet.t -> string

  (* `toCsvStringWith cfg cs` exports a flattened 2D/N-D `CellSet.t` as CSV using `cfg : CsvConfig.config` (for instance `CubeFmt.toCsvStringWith CsvConfig.tsvConfig cs`). *)
  val toCsvStringWith : CsvConfig.config -> CellSet.t -> string
end
