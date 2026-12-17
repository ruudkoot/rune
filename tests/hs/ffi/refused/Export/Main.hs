-- 8.4.4 and D28: a foreign export is read and refused: a program of Rune's bytecode has no symbol C can call.
module Main (main) where

triple :: Int -> Int
triple n = 3 * n

foreign export ccall "triple" triple :: Int -> Int

main :: IO ()
main = print (triple 2)
