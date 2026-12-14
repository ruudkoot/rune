-- RecordWildCards: `..` stands for a constructor's fields, and one
-- declared without them has none. GHC 9.4.7 refuses it too ("The
-- constructor has no labelled fields").
module Main (main) where

data P = P Int Int

f :: P -> Int
f P {..} = 0

main :: IO ()
main = print (f (P 1 2))
