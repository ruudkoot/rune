(* a datatype that shares its name with a type of the signature stands for no
   type but another name, whichever of the two where type names *)
signature S = sig type a datatype d = C sharing type a = d end where type a = int * int
