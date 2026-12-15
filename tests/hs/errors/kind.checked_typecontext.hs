-- Report 4.1.1: kind inference checks the validity of type expressions: a type is no assertion's class (4.1.3): Int a =>.
module Main (main) where

f :: Int a => a -> a
f x = x

main :: IO ()
main = return ()
