(* Box-table Pretty.doc formatter with Unicode/ASCII fallback, schema/type/FD
   banners, right-aligned numbers, faint NULL cells, and truncation budgets. *)
signature TABLE_FMT =
sig
  datatype align = AlignLeft | AlignRight

  datatype role =
      RoleBorder
    | RoleHeader
    | RoleType
    | RoleBanner
    | RoleNull
    | RoleNumber
    | RoleText
    | RoleDefault

  type col_meta = {
    name : string,
    ty : string,
    align : align
  }

  type config = {
    ascii : bool,
    maxRows : int,
    maxCols : int,
    maxCellWidth : int,
    showBanner : bool,
    showTypes : bool,
    nullLabel : string
  }

  type input = {
    title : string option,
    columns : col_meta list,
    fds : string list,
    keySummary : string option,
    nrows : int option,
    rows : string option list list
  }

  val defaultConfig : config
  val asciiConfig : config

  val alignForType : string -> align
  val formatDoc : config -> input -> role Pretty.doc
  val formatString : config -> input -> string
  val formatAnsi : config -> input -> string
end
