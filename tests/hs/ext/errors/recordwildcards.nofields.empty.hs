-- RecordWildCards: a constructor declared with fields but none, `C {}`, has
-- no fields for `..` to stand for, and is refused as one declared without
-- braces is (recordwildcards.nofields). GHC 9.4.7 refuses it too ("The
-- constructor has no labelled fields").
module Main (main) where

data T = C {} | D Int

f :: T -> Int
f C {..} = 1
f (D n) = n

main :: IO ()
main = print (f C)
