(* WebAssembly binary module and LLVM relocatable object codec
   (docs/plans/lib/binfmt.md, M8).

   Area: Compiler and languages

   See also: `BINFMT_ARCH`, `BINFMT_OBJ`, `BINARY` *)
signature BINFMT_WASM =
sig
  (* One WebAssembly binary section (ID `0` custom or `1..12` standard). *)
  type section = {
    id : int,
    customName : string option,
    data : Word8Vector.vector
  }

  (* Parsed WebAssembly import entry (`section 2`). *)
  type import_entry = {
    moduleName : string,
    fieldName : string,
    kind : int (* `0`=func, `1`=table, `2`=mem, `3`=global, `4`=tag *)
  }

  (* Parsed WebAssembly export entry (`section 7`). *)
  type export_entry = {
    name : string,
    kind : int,
    index : int
  }

  (* Parsed symbol from an LLVM/lld relocatable `linking` custom section. *)
  type linking_symbol = {
    name : string,
    kind : int, (* `0`=func, `1`=data, `2`=global, `3`=section *)
    flags : int
  }

  (* Complete decoded WebAssembly module or relocatable object. *)
  type wasm = {
    version : int,
    sections : section list,
    imports : import_entry list,
    exports : export_entry list,
    linkingSymbols : linking_symbol list
  }

  (* `isWasm bytes` returns `true` iff `bytes` begins with `\0asm`.

     Example: `BinfmtWasm.isWasm (Word8Vector.fromList [0w0, 0wx61, 0wx73, 0wx6D, 0w1, 0w0, 0w0, 0w0])` *)
  val isWasm : Word8Vector.vector -> bool

  (* `parse limits bytes` parses a WebAssembly binary module or `.o` relocatable object.

     Raises: `BinfmtError.Error` on invalid magic, truncated sections, malformed ULEB128, or exceeded limits. *)
  val parse : BinfmtLimits.limits -> Word8Vector.vector -> wasm

  (* `encode sections` encodes a WebAssembly v1 binary module from section definitions.

     Raises: `BinfmtError.Error` if any section id is outside `0..255`. *)
  val encode : section list -> Word8Vector.vector
end
