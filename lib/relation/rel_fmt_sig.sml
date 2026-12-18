(* Demand-loaded `Pretty.doc` Unicode and ASCII tabular rendering for `Rel.t`,
   `Rel.ordered`, and `RelOltp.t`.

   Area: Databases *)
signature REL_FMT =
sig
  (* Semantic style role attached to `Pretty.doc` annotations. *)
  datatype role =
      RoleBorder   (* Box-drawing borders and separators. *)
    | RoleHeader   (* Column names. *)
    | RoleType     (* Column type tags and key/FD banner. *)
    | RoleNumber   (* Right-aligned numeric values. *)
    | RoleNull     (* Faint missing/null markers. *)
    | RoleText     (* Ordinary cell text. *)

  (* Table rendering budget and style options. *)
  type options = {
    maxRows : int,      (* Maximum rows displayed before eliding the middle with `...`. *)
    maxCols : int,      (* Maximum columns displayed before eliding trailing columns. *)
    maxCellWidth : int, (* Maximum display columns per cell before truncation. *)
    ascii : bool,       (* `true` for 7-bit ASCII borders (`+---+`), `false` for UTF-8 box drawing. *)
    showTypes : bool,   (* Show column kind row under headers. *)
    showFds : bool      (* Show candidate key / FD summary banner. *)
  }

  (* Default formatting options (`maxRows = 20`, `maxCols = 12`, `maxCellWidth = 32`, Unicode borders). *)
  val defaultOptions : options

  (* `toDoc opts r` lays out `r` as an annotated `role Pretty.doc`. *)
  val toDoc : options -> Rel.t -> role Pretty.doc

  (* `toString r` renders `r` to a plain string using `defaultOptions`. *)
  val toString : Rel.t -> string

  (* `toStringWith opts r` renders `r` to a plain string under `opts`. *)
  val toStringWith : options -> Rel.t -> string

  (* `orderedToDoc opts ord` lays out Tier-2 ordered sequence `ord` as a `role Pretty.doc`. *)
  val orderedToDoc : options -> Rel.ordered -> role Pretty.doc

  (* `orderedToString ord` renders `ord` using `defaultOptions`. *)
  val orderedToString : Rel.ordered -> string

  (* `oltpToDoc opts tbl` lays out persistent OLTP table `tbl` as a `role Pretty.doc`. *)
  val oltpToDoc : options -> RelOltp.t -> role Pretty.doc
end
