-- Haskell 2010's FFI declarations (8.4): read, printed, and the stdcall import (D27) and the export (D28) refused
module Main where

foreign import ccall unsafe "math.h sin" c_sin :: Double -> Double
foreign import ccall "exp" c_exp :: Double -> Double
foreign import ccall safe "string.h strlen" strlen' :: Int -> IO Int
foreign import stdcall "&errno" errno :: Int
foreign export ccall "hs_double" double :: Int -> Int
foreign import ccall safe :: Int -> Int

double :: Int -> Int
double x = 2 * x

main :: IO ()
main = print (c_sin 0 + c_exp 0)
