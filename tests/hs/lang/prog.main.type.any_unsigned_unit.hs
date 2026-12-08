-- Report 5 and 4.5.5 (R160): main's type IO t is taken before Rule 2's defaulting, as GHC takes it, so a main with
-- no signature whose monad only that type fixes runs: `return ()`, which Rule 1 leaves at `m ()` under `Monad m`, is
-- at IO (). Hugs and nhc98 refuse it, and rhc did, its monad ambiguous at the end of the module.
main = return ()
