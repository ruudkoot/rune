-- Without RecordWildCards a record pattern's fields are named (3.17): the
-- `..` is refused, with D11's hint. GHC 9.4.7 refuses it too.
module Main (main) where

data P = P { x :: Int, y :: Int }

f :: P -> Int
f P {..} = x + y

main :: IO ()
main = print (f (P 1 2))
