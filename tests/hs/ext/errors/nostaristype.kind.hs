-- NoStarIsType: `*` is then an operator, not the kind of types, which is
-- Data.Kind's `Type`, of 2010's library and not of 98's. GHC 9.4.7 refuses
-- it too.
module Main (main) where

data Box (a :: *) = Box a

main :: IO ()
main = return ()
