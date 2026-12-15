-- TypeOperators: `type` in an import list, ExplicitNamespaces', refused
-- where it is written, naming both (C4). GHC 9.4.7 accepts it,
-- ExplicitNamespaces on by the implication.
module Main (main) where

import Prelude
import Prelude (type Either)

main :: IO ()
main = print (Left 1 :: Either Int Bool)
