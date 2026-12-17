-- TypeOperators with MultiParamTypeClasses: a class operator declared
-- infix, its instances' heads infix and prefix, `(:=:) Bool Int`, and
-- assertions of it in contexts, unparenthesised in a signature's and in
-- parentheses in an instance's. GHC 9.4.7 accepts it too.
module Main (main) where

class a :=: b where
  conv :: a -> b

instance Int :=: Integer where
  conv = toInteger

instance (:=:) Bool Int where
  conv b = if b then 1 else 0

data Box a = Box a

instance (a :=: b) => Box a :=: Box b where
  conv (Box x) = Box (conv x)

twice :: a :=: b => a -> (b, b)
twice x = (conv x, conv x)

both :: (a :=: b, a :=: c) => a -> (b, c)
both x = (conv x, conv x)

main :: IO ()
main = return ()
