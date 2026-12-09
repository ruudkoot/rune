-- 8.4.1: a calling convention rhc does not have is refused; Table 8.1's cplusplus, jvm and dotnet are optional.
module Main (main) where

foreign import jvm "java.lang.Math.abs" j_abs :: Int -> Int
foreign import cplusplus "abs" cpp_abs :: Int -> Int

main :: IO ()
main = print (j_abs (-5) + cpp_abs (-5))
