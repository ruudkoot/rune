-- Without RecordWildCards a record construction's fields are named
-- (3.15.2): the `..` is refused, with D11's hint. GHC 9.4.7 refuses it too.
module Main (main) where

data P = P { x :: Int, y :: Int } deriving Show

make :: Int -> Int -> P
make x y = P {..}

main :: IO ()
main = print (make 1 2)
