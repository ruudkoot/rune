-- Report 2010 10.6: prefix negation is legal only after an operator of precedence below 6, so after a user's
-- infixl 6 <+>, `1 <+> - 2` is refused, as after the Prelude's + (exp.neg.afterop).
module Main (main) where

infixl 6 <+>
(<+>) :: Int -> Int -> Int
a <+> b = a + b

main :: IO ()
main = print (1 <+> - 2)
