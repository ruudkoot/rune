-- Report 8.4.1: a calling convention the implementation does not support is refused; rhc has ccall, and stdcall on x86
-- Windows alone (D27), and Table 8.1's cplusplus, jvm and dotnet are optional.
module Main (main) where

foreign import jvm "java.lang.Math.abs" j_abs :: Int -> Int

main :: IO ()
main = print (j_abs (-1))
