-- rows: syn10.topdecl.7 dec.topdecl.foreign syn10.callconv.1 syn10.impent.1 syn10.safety.1 syn10.ftype.1 syn10.ftype.2 syn10.frtype.1 syn10.frtype.2 syn10.fatype.1
-- Report 2010 10.5 (and chapter 4's topdecl, 8.4): topdecl -> foreign fdecl; fdecl -> import callconv [safety]
-- impent var :: ftype, the convention ccall (the one 8.4.1 requires: stdcall, cplusplus, jvm and dotnet are optional,
-- and rhc refuses them, stdcall but on x86 Windows, D27), the entity a string or omitted, safe, unsafe or no safety;
-- ftype -> frtype | fatype -> ftype, frtype -> fatype | (), fatype -> qtycon atype1 ... atypek at k = 0 and 1, an
-- atype in parentheses among them.
module Main (main) where

import Foreign.Ptr (Ptr, FunPtr)

foreign import ccall "stdlib.h abs" c_abs :: Int -> Int
foreign import ccall unsafe "getpid" c_getpid :: IO Int
foreign import ccall safe srand :: Int -> ()
foreign import ccall "stdlib.h &free" p_free :: FunPtr (Ptr Int -> IO ())
foreign import ccall "dynamic" callFree :: FunPtr (Ptr Int -> IO ()) -> Ptr Int -> IO ()
foreign import ccall "" labs :: Int -> Int

main :: IO ()
main = c_getpid >>= \_ -> print (c_abs (-1) + labs 1)
