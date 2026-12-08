-- rows: ffi.callconv.unknown deviation
-- Report 2010 10.5 gives callconv -> jvm | dotnet, and 8.4.1 says "Any implementation of the Haskell FFI must at least
-- implement the C calling convention denoted by ccall. All other calling conventions are optional." rhc implements
-- ccall, and stdcall on x86 Windows alone (D27), and refuses the others: a deviation conceded by the Report.
module Main (main) where

foreign import dotnet "System.Math.Abs" d_abs :: Int -> Int

main :: IO ()
main = print (d_abs (-1))
