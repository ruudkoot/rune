(* ODF Part 3 section 16.29 `number:*` Data Style Compiler and Formatter
   (numbers, currency, percentages, dates, times, booleans, and text).

   Area: Data formats *)
signature ODF_DATA_STYLE =
sig
  (* One compiled ODF `number:*` data style. *)
  type data_style

  (* Registry of named data styles parsed from styles.xml and content.xml. *)
  type registry

  (* Empty data style registry.

     Example: `not (isSome (find (emptyRegistry, "N0")))` *)
  val emptyRegistry : registry

  (* `parseRegistry {stylesXml, contentXml}` parses all `number:*-style` elements from styles.xml and content.xml. *)
  val parseRegistry : {stylesXml : Xml.document option, contentXml : Xml.document option} -> registry

  (* `find (reg, name)` looks up data style `name` in `reg`. *)
  val find : registry * string -> data_style option

  (* `formatNumber ds x` formats floating-point number `x` according to `ds` (number, currency, or percentage). *)
  val formatNumber : data_style -> real -> string

  (* `formatDate ds p` formats plain date-time `p` according to `ds`. *)
  val formatDate : data_style -> DateTime.plain -> string

  (* `formatDuration ds d` formats duration `d` according to `ds`. *)
  val formatDuration : data_style -> DateTime.duration -> string

  (* `formatBool ds b` formats boolean `b` according to `ds`. *)
  val formatBool : data_style -> bool -> string
end
