-- rows: lib.controlmonad.class.functor lib.controlmonad.class.monad lib.controlmonad.class.monadplus.h2010 lib.controlmonad.fail lib.controlmonad.gtgt lib.controlmonad.gtgteq lib.controlmonad.inst.functorio lib.controlmonad.inst.functorlist lib.controlmonad.inst.functormaybe lib.controlmonad.inst.ixieqgtfunctorarrayi lib.controlmonad.inst.monadio lib.controlmonad.inst.monadlist lib.controlmonad.inst.monadmaybe lib.controlmonad.return lib.controlmonad.sequence lib.controlmonad.sequenceu lib.controlmonad.eqltlt lib.controlmonad.export.forever lib.controlmonad.export.form lib.controlmonad.export.formu lib.controlmonad.export.gteqgt lib.controlmonad.export.lteqlt lib.controlmonad.export.void lib.controlmonad.forever lib.controlmonad.form lib.controlmonad.formu lib.controlmonad.gteqgt lib.controlmonad.lteqlt lib.controlmonad.mapm lib.controlmonad.mapmu lib.controlmonad.void lib.controlmonad.export.foldmu lib.controlmonad.export.replicatem lib.controlmonad.export.replicatemu lib.controlmonad.foldmu lib.controlmonad.replicatem lib.controlmonad.replicatemu
-- Report 2010 13: Control.Monad exports Functor, Monad and MonadPlus with their instances, the Prelude's monadic
-- functions, and its own new ones (forever, forM, forM_, (>=>), (<=<), void, foldM_, replicateM, replicateM_), each
-- with the meaning its prose gives, taken through `M.` so that they are Control.Monad's exports.
module Main (main) where

import qualified Control.Monad as M
import Data.Array (listArray, elems, Array)
import System.IO.Error (isUserError)

-- a class instance of the user's for each class Control.Monad exports
newtype Box a = Box a deriving Show
instance M.Functor Box where fmap f (Box a) = Box (f a)
instance M.Monad Box where
  return = Box
  Box a >>= k = k a
newtype Many a = Many [a] deriving Show
instance M.Monad Many where
  return a = Many [a]
  Many xs >>= k = Many (concat [ys | x <- xs, let Many ys = k x])
instance M.MonadPlus Many where
  mzero = Many []
  Many xs `mplus` Many ys = Many (xs ++ ys)

main :: IO ()
main = do
  print (M.fmap (+ 1) (Box 1 :: Box Int), M.fmap (+ 1) [1, 2 :: Int], M.fmap (+ 1) (Just (1 :: Int)))
  print (elems (M.fmap (* 2) (listArray (0, 2) [1, 2, 3] :: Array Int Int)))
  n <- M.fmap length (M.return "abc")
  print n
  print (Box 2 M.>>= \x -> M.return (x * 3 :: Int), [1, 2 :: Int] M.>> "ab", Just 'x' M.>> Nothing :: Maybe Char)
  print (M.mplus (Many "ab") (Many "c") M.>>= \c -> Many [c, c], M.mzero :: Many Int)
  print ((M.fail "no" :: Maybe Int), (M.fail "no" :: [Int]))
  r <- catch (M.fail "boom" >> return False) (return . isUserError)
  print r
  print (M.sequence [Just 1, Just (2 :: Int)], M.sequence [[1, 2], [3 :: Int]], (\x -> [x, x]) M.=<< "ab")
  M.sequence_ [putStr "a", putStr "b", putStrLn "c"]
  xs <- M.mapM (\x -> return (x * 2)) [1, 2, 3 :: Int]
  M.mapM_ print xs
  ys <- M.forM [1, 2 :: Int] (\x -> return (show x))
  print ys
  M.forM_ "xy" print
  print ((M.>=>) (\x -> Just (x + 1)) (\y -> Just (y * 2)) (3 :: Int), ((\y -> [y, y]) M.<=< (\x -> [x + 1])) (1 :: Int))
  M.void (return (3 :: Int)) >>= print
  print (M.void (Just 'a'))
  M.foldM_ (\acc x -> print (acc + x) >> return (acc + x)) 0 [1, 2, 3 :: Int]
  print (M.replicateM 2 "ab", M.replicateM 0 "ab")
  M.replicateM_ 2 (putStrLn "rep")
  let loop i = if i > (2 :: Int) then M.mzero else Many [i]
  print (M.forever (Many []) :: Many Int, loop 3)
  catch (M.forever (ioError (userError "forever stops at the first error")) >> return ()) (print . isUserError)
