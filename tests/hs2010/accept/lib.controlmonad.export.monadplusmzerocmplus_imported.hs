-- rows: lib.controlmonad.export.join lib.controlmonad.export.guard lib.controlmonad.export.when lib.controlmonad.export.unless lib.controlmonad.export.ap lib.controlmonad.export.msum lib.controlmonad.export.filterm lib.controlmonad.export.mapandunzipm lib.controlmonad.export.zipwithm lib.controlmonad.export.zipwithmu lib.controlmonad.export.foldm lib.controlmonad.export.liftm lib.controlmonad.export.liftm2 lib.controlmonad.export.liftm3 lib.controlmonad.export.liftm4 lib.controlmonad.export.liftm5 lib.controlmonad.export.monadgtgteqcgtgtcreturncfail lib.controlmonad.export.functorfmap lib.controlmonad.export.mapm lib.controlmonad.export.mapmu lib.controlmonad.export.sequence lib.controlmonad.export.sequenceu lib.controlmonad.export.eqltlt
-- Report 20.4: module Monad exports each of these: an explicit import of every one compiles, and each name is used.
module Main (main) where

import Control.Monad as Monad (MonadPlus(mzero, mplus), join, guard, when, unless, ap, msum, filterM, mapAndUnzipM, zipWithM, zipWithM_, foldM, liftM, liftM2, liftM3, liftM4, liftM5, Monad((>>=), (>>), return, fail), Functor(fmap), mapM, mapM_, sequence, sequence_, (=<<))

c0 :: (MonadPlus f) => f a -> ()
c0 _ = ()
s0_0 _ = mzero
s0_1 _ = mplus

v1 _ = join

v2 _ = guard

v3 _ = when

v4 _ = unless

v5 _ = ap

v6 _ = msum

v7 _ = filterM

v8 _ = mapAndUnzipM

v9 _ = zipWithM

v10 _ = zipWithM_

v11 _ = foldM

v12 _ = liftM

v13 _ = liftM2

v14 _ = liftM3

v15 _ = liftM4

v16 _ = liftM5

c17 :: (Monad f) => f a -> ()
c17 _ = ()
s17_0 _ = (>>=)
s17_1 _ = (>>)
s17_2 _ = return
s17_3 _ = fail

c18 :: (Functor f) => f a -> ()
c18 _ = ()
s18_0 _ = fmap

v19 _ = mapM

v20 _ = mapM_

v21 _ = sequence

v22 _ = sequence_

v23 _ = (=<<)

main :: IO ()
main = return ()
