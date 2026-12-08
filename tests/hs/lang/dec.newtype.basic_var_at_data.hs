-- rows: dec.newtype.instance
-- Report 4.2.3: a newtype's constructor in an expression and a pattern, where the newtype (W f a) is over a type
-- variable's application, at a data type (Maybe): W's values are the same made at Maybe and matched in code
-- polymorphic in f.
module Main (main) where

newtype W f a = W (f a)

unW :: W f a -> f a
unW (W x) = x

instance Monad m => Monad (W m) where
  return a = W (return a)
  W m >>= k = W (m >>= \a -> unW (k a))

main :: IO ()
main = print (unW (W (Just 3) >>= \a -> return (a + 1)))
