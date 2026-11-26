#include "K7Base.h"

// Windows reads these policies from HKLM\Software\Policies\M2Team\NanaZip
// and falls back to "everything allowed" when the key is absent. macOS has no
// policy source yet, so it always takes that fallback.

EXTERN_C MO_BOOL MOAPI K7BaseGetAllowedHandlerPolicy(MO_CONSTANT_STRING)
{
    return MO_TRUE;
}

EXTERN_C MO_BOOL MOAPI K7BaseGetAllowedCodecPolicy(MO_CONSTANT_STRING)
{
    return MO_TRUE;
}

EXTERN_C MO_UINT32 MOAPI K7BaseGetWriteZoneIdExtractPolicy()
{
    return MO_UINT32_MAX;
}

EXTERN_C MO_RESULT MOAPI K7BaseDisableDynamicCodeGeneration()
{
    return MO_RESULT_SUCCESS_OK;
}

EXTERN_C MO_RESULT MOAPI K7BaseDisableChildProcessCreation()
{
    return MO_RESULT_SUCCESS_OK;
}

EXTERN_C MO_RESULT MOAPI K7BaseInitialize()
{
    return MO_RESULT_SUCCESS_OK;
}
