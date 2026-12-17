-- Report 4.1.1: kind inference checks the validity of type expressions: a type is no instance's class (4.3.2): instance Int Bool.
module Main (main) where

instance Int Bool

main :: IO ()
main = return ()
