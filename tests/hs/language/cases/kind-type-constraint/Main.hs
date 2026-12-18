-- Data.Kind exports `Type` alone: rhc has no kind of constraints, so an
-- import of `Constraint` is refused as of any name a module does not
-- export.
module Main (main) where

import Data.Kind (Constraint, Type)

main :: IO ()
main = return ()
