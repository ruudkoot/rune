-- ForeignProfile of the C ABI windows-x86_64, --ffi-profile=windows64
-- (ffi/targets/windows-x86_64.json; clang's x86_64-windows-msvc): rhc's own,
-- no module of the Report, and hidden from a program (src/rhc/library.sml;
-- the haskell2010 roadmap's M16b). It gives the representation of each
-- C type of Foreign.C.Types whose width or signedness differs between
-- Rune's targets, and Foreign.Storable's sizes and alignments that do:
-- clang's predefined types for the target (__SIZE_TYPE__, __WCHAR_TYPE__,
-- char's signedness, a pointer's size), ffi/targets's alignments, and the
-- C library's clock_t and time_t (glibc's long; MSVC's long and its 64-bit
-- __time64_t). Every profile's file has these names and no others, so that
-- a module reads the same names under each, and its text, which keys the
-- units that read it, is what tells one profile's units from another's.

module ForeignProfile (
    profileLayout, pointerBytes, int64Alignment, doubleAlignment,
    CCharRep, CLongRep, CULongRep, CSizeRep, CPtrdiffRep, CIntPtrRep,
    CUIntPtrRep, CWcharRep, CClockRep, CTimeRep
  ) where

import Data.Int (Int8, Int16, Int32, Int64)
import Data.Word (Word8, Word16, Word32, Word64)

-- the layout's name, ffi/targets's
profileLayout :: String
profileLayout = "windows-x86_64"

-- a pointer's size and alignment, of Ptr, FunPtr, IntPtr and WordPtr
pointerBytes :: Int
pointerBytes = 8

-- the alignment of a 64-bit integer (Int, Word, Int64, Word64) and of a
-- double, in a struct
int64Alignment :: Int
int64Alignment = 8

doubleAlignment :: Int
doubleAlignment = 8

type CCharRep    = Int8   -- char, signed
type CLongRep    = Int32  -- long
type CULongRep   = Word32 -- unsigned long
type CSizeRep    = Word64 -- size_t, unsigned long long
type CPtrdiffRep = Int64  -- ptrdiff_t, long long
type CIntPtrRep  = Int64  -- intptr_t, long long
type CUIntPtrRep = Word64 -- uintptr_t, unsigned long long
type CWcharRep   = Word16 -- wchar_t, unsigned short
type CClockRep   = Int32  -- clock_t, long
type CTimeRep    = Int64  -- time_t, __time64_t
