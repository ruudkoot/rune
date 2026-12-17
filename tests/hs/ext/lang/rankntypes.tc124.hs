-- GHC's testsuite, typecheck/should_compile/tc124 (rankntypes.tc124 of
-- tests/hs/ext/accept, which is only checked; its OPTIONS_GHC line left
-- out), with a main that uses each of its values, so that they are
-- compiled and run (the mid-proposals roadmap's M1). GHC 9.4.7 prints the
-- same.
{-# LANGUAGE RankNTypes #-}

-- !!! Rank 2 polymorphism
-- Both f and g are rejected by Hugs [April 2001]

module Main (main) where

data T = T { t1 :: forall a. a -> a
           , t2 :: forall b c. b->c->c }

-- Test pattern bindings for polymorphic fields
f :: T -> (Int,Char, Char)
f t = let T { t1 = my_t1, t2 = my_t2 } = t
      in
      (my_t1 3, my_t1 'c', my_t2 2 'c')

f2 :: T -> (Int,Char, Char)
f2 t = let T { t1 = my_t1, t2 = my_t2 } = t
       in
       (my_t1 3, my_t1 'c', my_t2 2 'c')

-- Test record update with polymorphic fields
g :: T -> T
g t = t { t2 = \x y -> y }

main :: IO ()
main = do
  print (f (T { t1 = id, t2 = \_ y -> y }))
  print (f2 (g (T { t1 = id, t2 = \_ _ -> undefined })))
