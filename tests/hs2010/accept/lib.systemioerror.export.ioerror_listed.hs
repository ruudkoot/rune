-- rows: lib.systemioerror.export.usererror lib.systemioerror.type.ioerror lib.systemioerror.export.isalreadyexistserror lib.systemioerror.export.isalreadyinuseerror lib.systemioerror.export.isdoesnotexisterror lib.systemioerror.export.iseoferror lib.systemioerror.export.isfullerror lib.systemioerror.export.isillegaloperation lib.systemioerror.export.ispermissionerror lib.systemioerror.export.isusererror lib.systemioerror.export.ioegeterrorstring lib.systemioerror.export.ioegetfilename lib.systemioerror.export.ioegethandle lib.systemioerror.export.catch lib.systemioerror.export.ioerror.2 lib.systemioerror.export.try
-- Report 2010 42: module System.IO.Error exports each of these (mkIOError, annotateIOError, IOErrorType and its
-- values are M14's): an import that lists every one compiles, each name is used, and IOError is the Prelude's.
module Main (main) where

import Prelude hiding (catch, ioError, userError)
import qualified Prelude as P
import System.IO.Error (IOError, userError, isAlreadyExistsError, isDoesNotExistError, isAlreadyInUseError, isFullError,
                        isEOFError, isIllegalOperation, isPermissionError, isUserError, ioeGetErrorString, ioeGetHandle,
                        ioeGetFileName, ioError, catch, try)
import System.IO (Handle)

same :: P.IOError -> IOError
same e = e

made :: String -> IOError
made = userError

kinds :: [IOError -> Bool]
kinds = [isAlreadyExistsError, isDoesNotExistError, isAlreadyInUseError, isFullError, isEOFError, isIllegalOperation,
         isPermissionError, isUserError]

parts :: (IOError -> String, IOError -> Maybe Handle, IOError -> Maybe FilePath)
parts = (ioeGetErrorString, ioeGetHandle, ioeGetFileName)

handling :: (IOError -> IO (), IO () -> (IOError -> IO ()) -> IO (), IO () -> IO (Either IOError ()))
handling = (ioError, catch, try)

main :: IO ()
main = catch (ioError (same (P.userError "x"))) (\_ -> return ())
