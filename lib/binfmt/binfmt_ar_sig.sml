(* Unix GNU/SysV, BSD/macOS, and Windows COFF static library archive (`.a` /
   `.lib`, `!<arch>\n`) reader and writer with automatic symbol-index
   generation (docs/plans/lib/binfmt.md, M6).

   Area: Compiler and languages

   See also: `BINFMT_ELF`, `BINFMT_PE`, `BINFMT_MACHO`, `BINFMT_OBJ` *)
signature BINFMT_AR =
sig
  (* Archive flavor detected or requested for encoding. *)
  datatype variant = GnuSysV | BsdMacOs | CoffLib

  (* One regular member inside an `ar` archive. *)
  type member = {
    name : string,
    mtime : IntInf.int,
    uid : int,
    gid : int,
    mode : int,
    data : Word8Vector.vector
  }

  (* Symbol-index entry mapping an exported symbol name to the member index that defines it. *)
  type symbol_entry = {
    symbolName : string,
    memberIndex : int
  }

  (* Decoded `ar` static archive. *)
  type archive = {
    variant : variant,
    symbols : symbol_entry list,
    members : member list
  }

  (* `isArchive bytes` returns `true` iff `bytes` begins with `"!<arch>\n"`.

     Example: `BinfmtAr.isArchive (Byte.stringToBytes "!<arch>\n")` *)
  val isArchive : Word8Vector.vector -> bool

  (* `parse limits bytes` parses a GNU/SysV, BSD/macOS, or Windows COFF `ar` archive. *)
  val parse : BinfmtLimits.limits -> Word8Vector.vector -> archive

  (* `findMember (name, ar)` returns the first member whose name matches `name`. *)
  val findMember : string * archive -> member option

  (* `findDefiningMember (symName, ar)` resolves `symName` through the archive symbol index to its defining `member`. *)
  val findDefiningMember : string * archive -> member option

  (* `encode {variant, members}` packs object members into a linkable `.a` / `.lib` archive.

     Automatically scans ELF, COFF, and Mach-O member object files to build the
     GNU `/` or BSD `__.SYMDEF` symbol index so `ld`/`gcc`/`llvm-ar` link it
     directly, or both of a COFF library's linker members, which it has where
     no member defines a symbol too: `parse` tells such a library by the second.

     Raises: `BinfmtError.Error` (`LimitExceeded`) of a COFF library of more than 65,535 members. *)
  val encode : {variant : variant, members : (string * Word8Vector.vector) list} -> Word8Vector.vector
end
