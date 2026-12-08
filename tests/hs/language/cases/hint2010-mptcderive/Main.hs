module M where
class C a where
  op :: a -> a
newtype N = N Int deriving (C Int)
