(* How a C function is called, from the words that its declaration may carry
   in several places: before the name, after the parameters, at the result, in
   a pointer, or in a typedef that the declaration names. Not exported. *)
(* Area: Foreign interfaces *)
structure ForeignConvention =
struct
  (* Stdcall is 32-bit Windows's; Special is one that only C can call *)
  datatype convention=Default | Stdcall | Special
  val stdcalls=["stdcall","WINAPI","CALLBACK"]
  val specials=["fastcall","vectorcall","thiscall","regcall","ms_abi","sysv_abi","regparm","pcs","aarch64_vector_pcs",
    "preserve_most","preserve_all"]
  (* GCC and Clang read __ms_abi__ as ms_abi, and MSVC has __stdcall *)
  fun plain word=Substring.string(Substring.dropr(fn c=>c= #"_")(Substring.dropl(fn c=>c= #"_")(Substring.full word)))
  fun among words (token:CLex.token)= #kind token=CLex.Identifier andalso List.exists(fn word=>word=plain(#text token))words
  val calling=among("cdecl"::stdcalls @ specials)
  fun isFunction(CParse.Attributed(ty,_))=isFunction ty | isFunction(CParse.Function _)=true | isFunction _=false
  (* the tokens of every attribute that belongs to the function that ty is, points to or names; one at its result is the
     function's too, unless the result points to a function whose own it is *)
  fun attributes analysis ty=
    let fun result(CParse.Attributed(ty,attributes))=List.concat attributes @ result ty
          | result(CParse.Pointer{target,...})=if isFunction target then [] else result target
          | result _=[]
        fun function(CParse.Attributed(ty,attributes))=List.concat attributes @ function ty
          | function(CParse.Pointer{target,...})=function target
          | function(CParse.Named name)=(case CAnalysis.lookup analysis{namespace="typedef",name=name} of SOME ty=>function ty | NONE=>[])
          | function(CParse.Function{result=ty,...})=result ty
          | function _=[]
    in function ty end
  fun convention{profile:ForeignTarget.profile,analysis,ty}=
    let val tokens=attributes analysis ty
        val pointerBytes= #size(#pointer(#objects(#analysis profile)))
        val stdcall=List.exists(among stdcalls)tokens
    in if List.exists(among specials)tokens then Special
       else if not stdcall orelse pointerBytes<>4 then Default
       else if #abi profile="win32" then Stdcall else Special end
  (* a function type without the calling attributes at its result and its parameters, for a C prototype of its own *)
  fun strip{result,parameters,variadic,prototype}=
    let fun clean(CParse.Attributed(ty,attributes))=
              let val retained=List.filter(not o List.exists calling)attributes val ty=clean ty
              in if null retained then ty else CParse.Attributed(ty,retained) end
          | clean(ty as CParse.Pointer{target,qualifiers})=
              if isFunction target then ty else CParse.Pointer{target=clean target,qualifiers=qualifiers}
          | clean ty=ty
    in {result=clean result,parameters=List.map(fn CParse.Parameter{name,ctype}=>CParse.Parameter{name=name,ctype=clean ctype})parameters,
      variadic=variadic,prototype=prototype} end
end
