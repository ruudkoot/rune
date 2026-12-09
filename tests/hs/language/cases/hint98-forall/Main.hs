-- `forall` heading a signature's type in a module of 98: a type variable,
-- and the `.` after the type it begins left unread, with D11's hint
module Main (main) where

f :: forall a. a -> a
f x = x

main :: IO ()
main = print (f 'x')
