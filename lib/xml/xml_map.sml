(* Internal deterministic AVL string map for lib/xml (private to the
   library via library.build exports), backed by lib/collections StringMap. *)
structure XmlMap =
struct
  type 'a map = 'a StringMap.map

  val empty = StringMap.empty
  val find = StringMap.find
  val insert = StringMap.insert
  val insertIfAbsent = StringMap.insertIfAbsent
  val remove = StringMap.remove
  val foldli = StringMap.foldli
  val toList = StringMap.listItemsi
  val size = StringMap.numItems
end
