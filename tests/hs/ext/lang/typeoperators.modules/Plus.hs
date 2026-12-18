-- A type operator of a variable's symbol, which a list names only after
-- ExplicitNamespaces' `type`: exported with the module's every name.
module Plus where

infixr 6 +
data a + b = Plus a b
  deriving Show
