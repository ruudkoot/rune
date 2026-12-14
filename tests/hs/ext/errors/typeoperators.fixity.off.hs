-- TypeOperators off: a fixity declaration for a name the module declares
-- only as a type is refused, as 4.4.2 has a fixity a value's, with D11's
-- hint, a type's fixity being TypeOperators'. GHC 9.4.7 accepts it.
module Main (main) where

infixl 5 `T`
data T = MkT

main :: IO ()
main = return ()
