-- RecordWildCards: the `..` is a record's last field. GHC 9.4.7 refuses
-- one before another too.
module Main (main) where

data P = P { x :: Int, y :: Int } deriving Show

make :: Int -> P
make y = P {.., x = 1}

main :: IO ()
main = print (make 2)
