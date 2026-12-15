-- TypeOperators: in an export list `(+)` is the value `+`, even with a list
-- of items, and a type operator of a variable's symbol is named only after
-- ExplicitNamespaces' `type`, so `(+)(..)` is refused. GHC 9.4.7 refuses
-- it too, naming ExplicitNamespaces.
module Main (main, (+)(..)) where

infixr 6 +
data a + b = Plus a b

main :: IO ()
main = return ()
