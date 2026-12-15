-- Report 4.1.1: kind inference checks the validity of type expressions: a type is no derived class (4.3.3): deriving (Int).
module Main (main) where

data T = T deriving (Int)

main :: IO ()
main = return ()
