-- RecordWildCards: a construction's `..` gives a field only where a local
-- binds its name, and a strict field left out of it is an error, as
-- 3.15.2 has one left out of a construction. GHC 9.4.7 refuses it too.
module Main (main) where

data P = P { x :: Int, y :: !Int } deriving Show

make :: Int -> P
make x = P {..}

main :: IO ()
main = print (make 1)
