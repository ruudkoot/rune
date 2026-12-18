-- RecordWildCards: a record update names its fields, and its `..` is
-- refused (GHC's "Illegal `..' in record update"). GHC 9.4.7 refuses it
-- too.
module Main (main) where

data P = P { x :: Int, y :: Int } deriving Show

reset :: P -> P
reset p = let x = 0; y = 0 in p {..}

main :: IO ()
main = print (reset (P 1 2))
