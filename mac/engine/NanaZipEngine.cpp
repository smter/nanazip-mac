#include "Common/Common.h"

#include "Common/MyInitGuid.h"

#include "Common/MyCom.h"
#include "Common/StringConvert.h"
#include "Common/UTFConvert.h"

#include "Windows/ErrorMsg.h"
#include "Windows/FileDir.h"
#include "Windows/FileFind.h"
#include "Windows/FileName.h"
#include "Windows/PropVariant.h"

#include "7zip/IPassword.h"
#include "7zip/PropID.h"
#include "7zip/Archive/IArchive.h"
#include "7zip/UI/Common/ArchiveExtractCallback.h"
#include "7zip/UI/Common/ArchiveOpenCallback.h"
#include "7zip/UI/Common/ExtractMode.h"
#include "7zip/UI/Common/IFileExtractCallback.h"
#include "7zip/UI/Common/LoadCodecs.h"
#include "7zip/UI/Common/OpenArchive.h"
#include "7zip/UI/Common/Update.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <vector>

#include "NanaZipEngine.h"

using namespace NWindows;

// Marks text the app shows to the user, so check-localization.py can find it.
#define NZ_TEXT(s) s

void Set_ModuleDirPrefix_From_ProgArg0(const char *s);

extern const CExternalCodecs *g_ExternalCodecs_Ptr;
const CExternalCodecs *g_ExternalCodecs_Ptr;

namespace {

CCodecs *g_Codecs;
CExternalCodecs g_External;

AString ToUTF8(const UString &s)
{
    AString a;
    ConvertUnicodeToUTF8(s, a);
    return a;
}

UString FromUTF8(const char *s)
{
    UString u;
    if (s)
        ConvertUTF8ToUnicode(AString(s), u);
    return u;
}

char *CopyMessage(const UString &s)
{
    return strdup(ToUTF8(s).Ptr());
}

double ToUnixTime(const FILETIME &ft)
{
    const UInt64 ticks = ((UInt64)ft.dwHighDateTime << 32) | ft.dwLowDateTime;
    return (double)ticks / 1e7 - 11644473600.0;
}

NZStatus StatusFromHRESULT(HRESULT res)
{
    switch (res) {
    case S_OK: return NZStatusOK;
    case E_ABORT: return NZStatusCancelled;
    case S_FALSE: return NZStatusNotAnArchive;
    case E_NOTIMPL: return NZStatusUnsupported;
    case E_OUTOFMEMORY: return NZStatusOutOfMemory;
    default: return NZStatusFailed;
    }
}

// Asks the app for a password once and remembers it for the archive, the way
// the console front end remembers -p.
struct PasswordSource
{
    const NZCallbacks *callbacks = nullptr;
    UString password;
    bool isDefined = false;
    bool wasAsked = false;

    HRESULT Get(BSTR *out)
    {
        wasAsked = true;
        if (!isDefined) {
            if (!callbacks || !callbacks->password)
                return E_ABORT;
            char *given = callbacks->password(callbacks->context);
            if (!given)
                return E_ABORT;
            password = FromUTF8(given);
            free(given);
            isDefined = true;
        }
        return StringToBstr(password, out);
    }

    void Forget()
    {
        password.Wipe_and_Empty();
        isDefined = false;
    }
};

class ProgressReporter
{
    using Clock = std::chrono::steady_clock;
    const NZCallbacks *_callbacks;
    Clock::time_point _last;
    bool _reported = false;
    bool _cancelled = false;
    UInt64 _total = 0;

public:
    AString CurrentPath;

    explicit ProgressReporter(const NZCallbacks *callbacks): _callbacks(callbacks) {}

    void SetTotal(UInt64 total) { _total = total; }

    // The engine reports progress far more often than a UI can draw, so calls
    // closer than 30 ms apart are dropped unless forced.
    HRESULT Report(UInt64 completed, bool force = false)
    {
        if (_cancelled)
            return E_ABORT;
        if (!_callbacks || !_callbacks->progress)
            return S_OK;
        const auto now = Clock::now();
        if (!force && _reported && now - _last < std::chrono::milliseconds(30))
            return S_OK;
        _last = now;
        _reported = true;
        const char *path = CurrentPath.IsEmpty() ? nullptr : CurrentPath.Ptr();
        _cancelled = !_callbacks->progress(_callbacks->context, completed, _total, path);
        return _cancelled ? E_ABORT : S_OK;
    }
};

struct OpenUI final: IOpenCallbackUI
{
    PasswordSource &Password;
    ProgressReporter Progress;

    OpenUI(PasswordSource &password, const NZCallbacks *callbacks):
        Password(password), Progress(callbacks) {}

    Z7_IFACE_IMP(IOpenCallbackUI)
};

HRESULT OpenUI::Open_CheckBreak() { return S_OK; }

HRESULT OpenUI::Open_SetTotal(const UInt64 *, const UInt64 *bytes)
{
    if (bytes)
        Progress.SetTotal(*bytes);
    return S_OK;
}

HRESULT OpenUI::Open_SetCompleted(const UInt64 *, const UInt64 *bytes)
{
    return bytes ? Progress.Report(*bytes) : S_OK;
}

HRESULT OpenUI::Open_Finished() { return S_OK; }

HRESULT OpenUI::Open_CryptoGetTextPassword(BSTR *password) { return Password.Get(password); }

const char *OperationResultMessage(Int32 opRes, bool encrypted)
{
    using namespace NArchive::NExtract::NOperationResult;
    switch (opRes) {
    case kUnsupportedMethod: return NZ_TEXT("Unsupported compression method");
    case kDataError: return encrypted ? NZ_TEXT("Data error. Wrong password?") : NZ_TEXT("Data error");
    case kCRCError: return encrypted ? NZ_TEXT("CRC failed. Wrong password?") : NZ_TEXT("CRC failed");
    case kUnavailable: return NZ_TEXT("Data is unavailable");
    case kUnexpectedEnd: return NZ_TEXT("Unexpected end of data");
    case kDataAfterEnd: return NZ_TEXT("There is data after the end of the payload");
    case kIsNotArc: return NZ_TEXT("Is not an archive");
    case kHeadersError: return NZ_TEXT("Headers error");
    case kWrongPassword: return NZ_TEXT("Wrong password");
    default: return NZ_TEXT("Unknown error");
    }
}

class ExtractUI final:
    public IFolderArchiveExtractCallback,
    public IFolderArchiveExtractCallback2,
    public ICryptoGetTextPassword,
    public CMyUnknownImp
{
    Z7_COM_QI_BEGIN2(IFolderArchiveExtractCallback)
    Z7_COM_QI_ENTRY(IFolderArchiveExtractCallback2)
    Z7_COM_QI_ENTRY(ICryptoGetTextPassword)
    Z7_COM_QI_END
    Z7_COM_ADDREF_RELEASE

    Z7_IFACE_COM7_IMP(IProgress)
    Z7_IFACE_COM7_IMP(IFolderArchiveExtractCallback)
    Z7_IFACE_COM7_IMP(IFolderArchiveExtractCallback2)
    Z7_IFACE_COM7_IMP(ICryptoGetTextPassword)

    const NZCallbacks *_callbacks;
    PasswordSource &_password;
    ProgressReporter _progress;
    UInt64 _completed = 0;
    bool _currentIsFolder = false;
    // A solid block is decoded from its start, so the engine also reports
    // items it only reads past. Those are not part of the result.
    bool _currentIsWanted = false;

    void Fail(const char *path, const char *message)
    {
        FailureCount++;
        if (_callbacks && _callbacks->failure)
            _callbacks->failure(_callbacks->context, path, message);
    }

public:
    UInt64 FileCount = 0;
    UInt64 FolderCount = 0;
    UInt64 FailureCount = 0;
    bool SawWrongPassword = false;

    ExtractUI(const NZCallbacks *callbacks, PasswordSource &password):
        _callbacks(callbacks), _password(password), _progress(callbacks) {}

    void Finish() { _progress.Report(_completed, true); }
};

Z7_COM7F_IMF(ExtractUI::SetTotal(UInt64 total))
{
    _progress.SetTotal(total);
    return S_OK;
}

Z7_COM7F_IMF(ExtractUI::SetCompleted(const UInt64 *completed))
{
    if (completed)
        _completed = *completed;
    return _progress.Report(_completed);
}

Z7_COM7F_IMF(ExtractUI::AskOverwrite(
    const wchar_t *existName, const FILETIME *existTime, const UInt64 *existSize,
    const wchar_t *newName, const FILETIME *newTime, const UInt64 *newSize,
    Int32 *answer))
{
    if (!_callbacks || !_callbacks->overwrite) {
        *answer = NOverwriteAnswer::kYesToAll;
        return S_OK;
    }
    const NZFileStamp existing = { existSize ? *existSize : 0, existTime ? ToUnixTime(*existTime) : NAN };
    const NZFileStamp incoming = { newSize ? *newSize : 0, newTime ? ToUnixTime(*newTime) : NAN };
    const NZOverwriteAnswer given = _callbacks->overwrite(
        _callbacks->context,
        ToUTF8(UString(existName)).Ptr(), existing,
        ToUTF8(UString(newName)).Ptr(), incoming);
    switch (given) {
    case NZOverwriteYes: *answer = NOverwriteAnswer::kYes; break;
    case NZOverwriteYesToAll: *answer = NOverwriteAnswer::kYesToAll; break;
    case NZOverwriteNo: *answer = NOverwriteAnswer::kNo; break;
    case NZOverwriteNoToAll: *answer = NOverwriteAnswer::kNoToAll; break;
    case NZOverwriteAutoRename: *answer = NOverwriteAnswer::kAutoRename; break;
    case NZOverwriteCancel: return E_ABORT;
    }
    return S_OK;
}

Z7_COM7F_IMF(ExtractUI::PrepareOperation(const wchar_t *name, Int32 isFolder, Int32 askExtractMode, const UInt64 *))
{
    _currentIsFolder = isFolder != 0;
    _currentIsWanted = askExtractMode != NArchive::NExtract::NAskMode::kSkip;
    _progress.CurrentPath = ToUTF8(UString(name ? name : L""));
    return _progress.Report(_completed);
}

Z7_COM7F_IMF(ExtractUI::MessageError(const wchar_t *message))
{
    Fail(nullptr, ToUTF8(UString(message)).Ptr());
    return S_OK;
}

Z7_COM7F_IMF(ExtractUI::SetOperationResult(Int32 opRes, Int32 encrypted))
{
    const bool wanted = _currentIsWanted;
    _currentIsWanted = false;
    if (opRes == NArchive::NExtract::NOperationResult::kOK) {
        if (wanted)
            (_currentIsFolder ? FolderCount : FileCount)++;
        return S_OK;
    }
    if (encrypted)
        SawWrongPassword = true;
    Fail(_progress.CurrentPath.IsEmpty() ? nullptr : _progress.CurrentPath.Ptr(),
         OperationResultMessage(opRes, encrypted != 0));
    return S_OK;
}

Z7_COM7F_IMF(ExtractUI::ReportExtractResult(Int32 opRes, Int32 encrypted, const wchar_t *name))
{
    if (name)
        _progress.CurrentPath = ToUTF8(UString(name));
    return SetOperationResult(opRes, encrypted);
}

Z7_COM7F_IMF(ExtractUI::CryptoGetTextPassword(BSTR *password))
{
    return _password.Get(password);
}

UInt64 UInt64Prop(const NCOM::CPropVariant &prop, bool &defined)
{
    defined = true;
    switch (prop.vt) {
    case VT_UI8: return prop.uhVal.QuadPart;
    case VT_UI4: return prop.ulVal;
    case VT_UI2: return prop.uiVal;
    case VT_UI1: return prop.bVal;
    default: defined = false; return 0;
    }
}

}

struct NZArchive
{
    CArchiveLink Link;
    PasswordSource Password;
    UInt64 PackSize = 0;
    AString Format;
    AString Method;
    AString ItemPath;
    AString ItemMethod;
    AString ItemSymlink;

    const CArc &Arc() const { return Link.Arcs.Back(); }
};

NZStatus nz_initialize(const char *moduleDirectory, char **message)
{
    if (g_Codecs)
        return NZStatusOK;
    AString arg0(moduleDirectory);
    arg0 += "/NanaZip";
    Set_ModuleDirPrefix_From_ProgArg0(arg0.Ptr());

    CCodecs *codecs = new CCodecs;
    CMyComPtr<ICompressCodecsInfo> owner(codecs);
    const HRESULT res = codecs->Load();
    if (res != S_OK || codecs->Formats.Size() == 0) {
        if (message) {
            UString s(NZ_TEXT("Can't load the NanaZip codec module"));
            if (!codecs->MainDll_ErrorPath.IsEmpty()) {
                s += ": ";
                s += fs2us(codecs->MainDll_ErrorPath);
            }
            *message = CopyMessage(s);
        }
        return NZStatusFailed;
    }
    g_External.GetCodecs = codecs;
    g_External.GetHashers = codecs;
    g_ExternalCodecs_Ptr = &g_External;
    g_Codecs = codecs;
    return NZStatusOK;
}

NZArchive *nz_open(const char *path, const NZCallbacks *callbacks, NZStatus *status, char **message)
{
    NZStatus ignoredStatus;
    if (!status)
        status = &ignoredStatus;
    auto fail = [&](NZStatus s, const UString &text) -> NZArchive * {
        *status = s;
        if (message)
            *message = CopyMessage(text);
        return nullptr;
    };

    const UString upath = FromUTF8(path);
    NFile::NFind::CFileInfo fi;
    if (!fi.Find_FollowLink(us2fs(upath)))
        return fail(NZStatusIO, NError::MyFormatMessage(GetLastError_noZero_HRESULT()));
    if (fi.IsDir())
        return fail(NZStatusNotAnArchive, UString(NZ_TEXT("This is a folder, not an archive")));

    NZArchive *archive = new NZArchive;
    archive->PackSize = fi.Size;
    archive->Password.callbacks = callbacks;
    OpenUI ui(archive->Password, callbacks);

    CObjectVector<COpenType> types;
    CIntVector excludedFormats;
    COpenOptions options;
    options.props = nullptr;
    options.codecs = g_Codecs;
    options.types = &types;
    options.excludedFormats = &excludedFormats;
    options.filePath = upath;

    const HRESULT res = archive->Link.Open_Strict(options, &ui);
    archive->Password.callbacks = nullptr;
    if (res != S_OK) {
        const bool asked = archive->Password.wasAsked;
        delete archive;
        if (res == E_ABORT)
            return fail(NZStatusCancelled, UString(NZ_TEXT("Cancelled")));
        if (res == S_FALSE)
            return asked
                ? fail(NZStatusWrongPassword, UString(NZ_TEXT("Can't open the encrypted archive. Wrong password?")))
                : fail(NZStatusNotAnArchive, UString(NZ_TEXT("NanaZip can't open this file as an archive")));
        return fail(StatusFromHRESULT(res), NError::MyFormatMessage(res));
    }

    const CArc &arc = archive->Arc();
    if (arc.FormatIndex >= 0)
        archive->Format = ToUTF8(g_Codecs->Formats[(unsigned)arc.FormatIndex].Name);
    NCOM::CPropVariant prop;
    if (arc.Archive->GetArchiveProperty(kpidMethod, &prop) == S_OK && prop.vt == VT_BSTR)
        archive->Method = ToUTF8(UString(prop.bstrVal));
    *status = NZStatusOK;
    return archive;
}

void nz_close(NZArchive *archive)
{
    if (!archive)
        return;
    archive->Link.Close();
    delete archive;
}

void nz_archive_info(NZArchive *archive, NZArchiveInfo *info)
{
    *info = NZArchiveInfo();
    IInArchive *in = archive->Arc().Archive;
    info->format = archive->Format.Ptr();
    info->method = archive->Method.Ptr();
    in->GetNumberOfItems(&info->itemCount);
    info->physicalSize = archive->PackSize;

    bool defined;
    NCOM::CPropVariant prop;
    if (in->GetArchiveProperty(kpidPhySize, &prop) == S_OK) {
        const UInt64 v = UInt64Prop(prop, defined);
        if (defined)
            info->physicalSize = v;
    }
    prop.Clear();
    if (in->GetArchiveProperty(kpidHeadersSize, &prop) == S_OK)
        info->headersSize = UInt64Prop(prop, defined);
    prop.Clear();
    if (in->GetArchiveProperty(kpidNumBlocks, &prop) == S_OK)
        info->blockCount = UInt64Prop(prop, defined);
    prop.Clear();
    if (in->GetArchiveProperty(kpidSolid, &prop) == S_OK && prop.vt == VT_BOOL)
        info->isSolid = prop.boolVal != VARIANT_FALSE;
}

bool nz_get_item(NZArchive *archive, uint32_t index, NZItem *item)
{
    *item = NZItem();
    const CArc &arc = archive->Arc();
    IInArchive *in = arc.Archive;

    UString path;
    if (arc.GetItem_Path(index, path) != S_OK)
        return false;
    archive->ItemPath = ToUTF8(path);
    item->path = archive->ItemPath.Ptr();

    Archive_IsItem_Dir(in, index, item->isDirectory);
    Archive_GetItemBoolProp(in, index, kpidEncrypted, item->isEncrypted);

    NCOM::CPropVariant prop;
    if (in->GetProperty(index, kpidSize, &prop) == S_OK)
        item->size = UInt64Prop(prop, item->hasSize);
    prop.Clear();
    if (in->GetProperty(index, kpidPackSize, &prop) == S_OK)
        item->packedSize = UInt64Prop(prop, item->hasPackedSize);
    prop.Clear();
    if (in->GetProperty(index, kpidMTime, &prop) == S_OK && prop.vt == VT_FILETIME) {
        item->modified = ToUnixTime(prop.filetime);
        item->hasModified = true;
    }
    prop.Clear();
    if (in->GetProperty(index, kpidCRC, &prop) == S_OK && prop.vt == VT_UI4) {
        item->crc = prop.ulVal;
        item->hasCRC = true;
    }
    prop.Clear();
    if (in->GetProperty(index, kpidPosixAttrib, &prop) == S_OK && prop.vt == VT_UI4)
        item->posixMode = prop.ulVal;
    prop.Clear();
    archive->ItemMethod.Empty();
    if (in->GetProperty(index, kpidMethod, &prop) == S_OK && prop.vt == VT_BSTR)
        archive->ItemMethod = ToUTF8(UString(prop.bstrVal));
    item->method = archive->ItemMethod.Ptr();
    prop.Clear();
    archive->ItemSymlink.Empty();
    if (in->GetProperty(index, kpidSymLink, &prop) == S_OK && prop.vt == VT_BSTR)
        archive->ItemSymlink = ToUTF8(UString(prop.bstrVal));
    item->symlinkTarget = archive->ItemSymlink.IsEmpty() ? nullptr : archive->ItemSymlink.Ptr();
    return true;
}

NZResult nz_extract(NZArchive *archive, const uint32_t *indices, uint32_t count,
                    const char *destination, const char *stripPrefix, uint32_t flags,
                    const NZCallbacks *callbacks)
{
    NZResult result = NZResult();
    const CArc &arc = archive->Arc();
    IInArchive *in = arc.Archive;
    const bool testMode = (flags & NZExtractTest) != 0;

    CRecordVector<UInt32> realIndices;
    if (indices) {
        std::vector<UInt32> sorted(indices, indices + count);
        std::sort(sorted.begin(), sorted.end());
        sorted.erase(std::unique(sorted.begin(), sorted.end()), sorted.end());
        for (UInt32 i: sorted)
            realIndices.Add(i);
    } else {
        UInt32 numItems = 0;
        in->GetNumberOfItems(&numItems);
        for (UInt32 i = 0; i < numItems; i++)
            realIndices.Add(i);
    }

    FString outDir;
    if (!testMode) {
        outDir = us2fs(FromUTF8(destination));
        NFile::NName::NormalizeDirPathPrefix(outDir);
        if (!NFile::NDir::CreateComplexDir(outDir)) {
            result.status = NZStatusIO;
            if (callbacks && callbacks->failure)
                callbacks->failure(callbacks->context, destination, NZ_TEXT("Can't create the destination folder"));
            result.failureCount = 1;
            return result;
        }
    }

    UStringVector removePathParts;
    if (stripPrefix && *stripPrefix)
        SplitPathToParts(FromUTF8(stripPrefix), removePathParts);

    NExtract::NOverwriteMode::EEnum overwriteMode = NExtract::NOverwriteMode::kAsk;
    if (flags & NZExtractOverwriteAll)
        overwriteMode = NExtract::NOverwriteMode::kOverwrite;
    else if (flags & NZExtractSkipExisting)
        overwriteMode = NExtract::NOverwriteMode::kSkip;
    else if (flags & NZExtractRenameIncoming)
        overwriteMode = NExtract::NOverwriteMode::kRename;

    archive->Password.callbacks = callbacks;
    ExtractUI *ui = new ExtractUI(callbacks, archive->Password);
    CMyComPtr<IFolderArchiveExtractCallback> uiRef(ui);

    CArchiveExtractCallback *ecs = new CArchiveExtractCallback;
    CMyComPtr<IArchiveExtractCallback> ecsRef(ecs);
    ecs->InitForMulti(false,
        (flags & NZExtractFlatten) ? NExtract::NPathMode::kNoPaths : NExtract::NPathMode::kFullPaths,
        overwriteMode, NExtract::NZoneIdMode::kNone, false);
    ecs->OutDir = outDir;

    const CExtractNtOptions ntOptions;
    ecs->Init(ntOptions, nullptr, &arc, ui, false, testMode, outDir, removePathParts, false, archive->PackSize);

    HRESULT res = S_OK;
    if (!testMode && ntOptions.HardLinks.Val)
        res = ecs->PrepareHardLinks(&realIndices);
    if (res == S_OK) {
        CArchiveExtractCallback_Closer closer(ecs);
        const UInt64 zero = 0;
        res = ecsRef->SetCompleted(&zero);
        if (res == S_OK)
            res = in->Extract(realIndices.ConstData(), realIndices.Size(), testMode ? 1 : 0, ecsRef);
        const HRESULT closeRes = closer.Close();
        if (res == S_OK)
            res = closeRes;
    }
    ui->Finish();
    archive->Password.callbacks = nullptr;
    if (ui->SawWrongPassword)
        archive->Password.Forget();

    result.fileCount = ui->FileCount;
    result.folderCount = ui->FolderCount;
    result.failureCount = ui->FailureCount;
    if (res != S_OK)
        result.status = StatusFromHRESULT(res) == NZStatusNotAnArchive ? NZStatusFailed : StatusFromHRESULT(res);
    else if (ui->SawWrongPassword)
        result.status = NZStatusWrongPassword;
    else if (ui->FailureCount)
        result.status = NZStatusFailed;
    return result;
}

namespace {

class UpdateUI final: public IUpdateCallbackUI2
{
    const NZCallbacks *_callbacks;
    ProgressReporter _progress;
    UString _password;
    bool _hasPassword;
    UInt64 _completed = 0;

    void Fail(const FString &path, const char *what, DWORD systemError)
    {
        FailureCount++;
        if (!_callbacks || !_callbacks->failure)
            return;
        UString message(what);
        message += ": ";
        message += NError::MyFormatMessage(systemError);
        _callbacks->failure(_callbacks->context, ToUTF8(fs2us(path)).Ptr(), ToUTF8(message).Ptr());
    }

public:
    UInt64 FileCount = 0;
    UInt64 FolderCount = 0;
    UInt64 FailureCount = 0;

    UpdateUI(const NZCallbacks *callbacks, const char *password):
        _callbacks(callbacks), _progress(callbacks), _password(FromUTF8(password)), _hasPassword(password != nullptr) {}

    void Finish() { _progress.Report(_completed, true); }

    Z7_IFACE_IMP(IUpdateCallbackUI)
    Z7_IFACE_IMP(IDirItemsCallback)
    Z7_IFACE_IMP(IUpdateCallbackUI2)
};

HRESULT UpdateUI::WriteSfx(const wchar_t *, UInt64) { return S_OK; }

HRESULT UpdateUI::SetTotal(UInt64 size)
{
    _progress.SetTotal(size);
    return S_OK;
}

HRESULT UpdateUI::SetCompleted(const UInt64 *completeValue)
{
    if (completeValue)
        _completed = *completeValue;
    return _progress.Report(_completed);
}

HRESULT UpdateUI::SetRatioInfo(const UInt64 *, const UInt64 *) { return _progress.Report(_completed); }
HRESULT UpdateUI::CheckBreak() { return _progress.Report(_completed); }
HRESULT UpdateUI::SetNumItems(const CArcToDoStat &) { return S_OK; }

HRESULT UpdateUI::GetStream(const wchar_t *name, bool, bool, UInt32)
{
    _progress.CurrentPath = ToUTF8(UString(name ? name : L""));
    return _progress.Report(_completed);
}

// S_FALSE tells the engine to leave the file out and carry on.
HRESULT UpdateUI::OpenFileError(const FString &path, DWORD systemError)
{
    Fail(path, NZ_TEXT("Can't open the file"), systemError);
    return S_FALSE;
}

HRESULT UpdateUI::ReadingFileError(const FString &path, DWORD systemError)
{
    Fail(path, NZ_TEXT("Can't read the file"), systemError);
    return HRESULT_FROM_WIN32(systemError);
}

HRESULT UpdateUI::SetOperationResult(Int32) { return S_OK; }
HRESULT UpdateUI::ReportExtractResult(Int32, Int32, const wchar_t *) { return S_OK; }
HRESULT UpdateUI::ReportUpdateOperation(UInt32, const wchar_t *, bool) { return S_OK; }

HRESULT UpdateUI::CryptoGetTextPassword2(Int32 *passwordIsDefined, BSTR *password)
{
    *passwordIsDefined = BoolToInt(_hasPassword);
    return StringToBstr(_password, password);
}

HRESULT UpdateUI::CryptoGetTextPassword(BSTR *password)
{
    if (!_hasPassword)
        return E_ABORT;
    return StringToBstr(_password, password);
}

HRESULT UpdateUI::ShowDeleteFile(const wchar_t *, bool) { return S_OK; }

HRESULT UpdateUI::ScanError(const FString &path, DWORD systemError)
{
    Fail(path, NZ_TEXT("Can't read the folder"), systemError);
    return S_OK;
}

HRESULT UpdateUI::ScanProgress(const CDirItemsStat &, const FString &path, bool)
{
    _progress.CurrentPath = ToUTF8(fs2us(path));
    return _progress.Report(0);
}

HRESULT UpdateUI::OpenResult(const CCodecs *, const CArchiveLink &, const wchar_t *, HRESULT) { return S_OK; }
HRESULT UpdateUI::StartScanning() { return S_OK; }

HRESULT UpdateUI::FinishScanning(const CDirItemsStat &st)
{
    FileCount = st.NumFiles;
    FolderCount = st.NumDirs;
    return S_OK;
}

HRESULT UpdateUI::StartOpenArchive(const wchar_t *) { return S_OK; }
HRESULT UpdateUI::StartArchive(const wchar_t *, bool) { return S_OK; }
HRESULT UpdateUI::FinishArchive(const CFinishArchiveStat &) { return S_OK; }
HRESULT UpdateUI::DeletingAfterArchiving(const FString &, bool) { return S_OK; }
HRESULT UpdateUI::FinishDeletingAfterArchiving() { return S_OK; }
HRESULT UpdateUI::MoveArc_Start(const wchar_t *, const wchar_t *, UInt64, Int32) { return S_OK; }
HRESULT UpdateUI::MoveArc_Progress(UInt64, UInt64) { return S_OK; }
HRESULT UpdateUI::MoveArc_Finish() { return S_OK; }

}

NZResult nz_create(const char *archivePath, const char *const *inputs, uint32_t inputCount,
                   const NZCreateOptions *options, const NZCallbacks *callbacks)
{
    NZResult result = NZResult();
    auto fail = [&](NZStatus status, const char *message) {
        result.status = status;
        result.failureCount = 1;
        if (callbacks && callbacks->failure)
            callbacks->failure(callbacks->context, archivePath, message);
        return result;
    };

    const UString arcPath = FromUTF8(archivePath);
    NFile::NFind::CFileInfo existing;
    if (existing.Find(us2fs(arcPath)))
        return fail(NZStatusIO, NZ_TEXT("A file with this name already exists"));

    CObjectVector<COpenType> types;
    const int formatIndex = g_Codecs->FindFormatForArchiveType(FromUTF8(options->format));
    if (formatIndex < 0 || !g_Codecs->Formats[(unsigned)formatIndex].UpdateEnabled)
        return fail(NZStatusUnsupported, NZ_TEXT("NanaZip can't create archives of this format"));
    types.AddNew().FormatIndex = formatIndex;

    NWildcard::CCensor censor;
    NWildcard::CCensorPathProps props;
    props.WildcardMatching = false;
    for (uint32_t i = 0; i < inputCount; i++)
        censor.AddPreItem(true, FromUTF8(inputs[i]), props);
    censor.AddPathsToCensor(NWildcard::k_RelatPath);
    censor.ExtendExclude();

    CUpdateOptions uo;
    uo.SetActionCommand_Add();
    uo.ArcNameMode = k_ArcNameMode_Exact;
    uo.PathMode = NWildcard::k_RelatPath;
    for (uint32_t i = 0; i < options->propertyCount; i++) {
        CProperty &property = uo.MethodMode.Properties.AddNew();
        property.Name = FromUTF8(options->properties[i].name);
        property.Value = FromUTF8(options->properties[i].value);
    }

    PasswordSource noPassword;
    OpenUI openUI(noPassword, nullptr);
    UpdateUI ui(callbacks, options->password);
    CUpdateErrorInfo errorInfo;
    const HRESULT res = UpdateArchive(g_Codecs, types, arcPath, censor, uo, errorInfo, &openUI, &ui, true);
    ui.Finish();

    result.fileCount = ui.FileCount;
    result.folderCount = ui.FolderCount;
    result.failureCount = ui.FailureCount;
    if (res == E_ABORT)
        result.status = NZStatusCancelled;
    else if (res != S_OK || errorInfo.ThereIsError()) {
        AString message(errorInfo.Message);
        if (message.IsEmpty())
            message = ToUTF8(NError::MyFormatMessage(res != S_OK ? res : errorInfo.Get_HRESULT_Error()));
        if (callbacks && callbacks->failure)
            callbacks->failure(callbacks->context,
                errorInfo.FileNames.IsEmpty() ? archivePath : ToUTF8(fs2us(errorInfo.FileNames[0])).Ptr(),
                message.Ptr());
        result.failureCount++;
        result.status = StatusFromHRESULT(res) == NZStatusOK || res == S_FALSE ? NZStatusFailed : StatusFromHRESULT(res);
    } else if (ui.FailureCount)
        result.status = NZStatusFailed;
    return result;
}
