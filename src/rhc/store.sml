(* The store of rhc's units and compiled bytecode, backed by
   SectionedStoreFn (the haskell98 roadmap's M21, D43). *)
structure RhcStore = SectionedStoreFn (
  struct
    val magic = "RHE"
    val version = 5
    val tool = "rhc"
    val storeDirName = ".rhc"
    val envVar = "RHC_STORE"
  end)
