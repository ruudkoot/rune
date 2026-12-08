-- NoStarIsType: `*` is then an operator, not the kind of types, and neither
-- library has Data.Kind's `Type` to name it. GHC 9.4.7 refuses it too.
module Main (main) where

data Box (a :: *) = Box a

main :: IO ()
main = return ()
