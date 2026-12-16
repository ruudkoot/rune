-- RecordWildCards: a `..` in a pattern binding of the top level, whose
-- variables would be the module's own definitions, rhc does not support,
-- since a module's names are known before its records' fields are. GHC
-- 9.4.7 accepts it, the fields without their selectors (NoFieldSelectors)
-- so that the variables are the module's alone.
module Main (main) where

data Q = Q { u :: Int, v :: Int }

Q {..} = Q 1 2

main :: IO ()
main = print (u + v)
