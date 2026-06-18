//===-- Sanitizer.cpp - Host-side GPU sanitizer reporting -----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "Sanitizer.h"

#include "PluginInterface.h"
#include "Utils/ELF.h"

#include "llvm/ADT/StringExtras.h"
#include "llvm/ADT/StringSet.h"
#include "llvm/ADT/Twine.h"
#include "llvm/DebugInfo/DWARF/DWARFContext.h"
#include "llvm/Object/ObjectFile.h"

#include <cinttypes>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <optional>
#include <string>

using namespace llvm;
using namespace omp;
using namespace target;

namespace {

/// Symbol the device reports its pc relative to; see '__ubsan_gpu_report'.
/// Adding its per-image link-time value recovers an image VA and selects the
/// image.
constexpr StringRef RPCClientSymbol = "__llvm_rpc_client";

/// Link-time ELF value of \p Name in \p Obj, if the image defines it.
std::optional<uint64_t> getSymbolValue(const object::ObjectFile &Obj,
                                       StringRef Name) {
  Expected<std::optional<object::ELFSymbolRef>> SymOrErr =
      utils::elf::getSymbol(Obj, Name);
  if (!SymOrErr) {
    consumeError(SymOrErr.takeError());
    return std::nullopt;
  }
  if (!*SymOrErr)
    return std::nullopt;
  Expected<uint64_t> ValueOrErr = (*SymOrErr)->getValue();
  if (!ValueOrErr) {
    consumeError(ValueOrErr.takeError());
    return std::nullopt;
  }
  return *ValueOrErr;
}

// Deduplicates reports on the same program counter and kind, so a whole grid
// tripping one check yields a single diagnostic.
bool isNewReport(uint64_t PC, StringRef Kind) {
  static std::mutex Mtx;
  static StringSet<> Seen;
  SmallString<64> Key(Kind);
  Key += ':' + utohexstr(PC);
  std::lock_guard<std::mutex> Guard(Mtx);
  return Seen.insert(Key).second;
}

} // namespace

void llvm::omp::target::reportGPUUBSan(plugin::GenericDeviceTy &Device,
                                       const __ubsan_gpu_report &R) {
  // The device sends a fixed-width, null-terminated kind.
  size_t KindLen = strnlen(R.kind, UBSAN_GPU_KIND_MAX);
  StringRef Kind(R.kind, KindLen);
  if (Kind.empty())
    return;

  // Drop duplicates before the expensive ELF/DWARF parsing below.
  if (!isNewReport(R.pc, Kind))
    return;

  // Use the RPC client as a reference symbol to map the program counter to its
  // location in the original image. Then find its DWARF debug information.
  std::unique_ptr<object::ObjectFile> Obj;
  std::unique_ptr<DWARFContext> DICtx;
  uint64_t ClientValue = 0;
  uint64_t ClientDeviceAddr = 0;
  for (plugin::DeviceImageTy *Image : Device.LoadedImages) {
    if (!Image)
      continue;
    Expected<std::unique_ptr<object::ObjectFile>> ObjOrErr =
        object::ObjectFile::createELFObjectFile(Image->getMemoryBuffer());
    if (!ObjOrErr) {
      consumeError(ObjOrErr.takeError());
      continue;
    }
    std::optional<uint64_t> CV = getSymbolValue(**ObjOrErr, RPCClientSymbol);
    if (!CV)
      continue;
    uint64_t Base = Device.RPCClientBaseAddr;
    uint64_t PC = R.pc - Base + *CV;
    // '__builtin_return_address' yields the return PC; step back into the call.
    bool PCResolved =
        !utils::elf::findFunctionSymbol(**ObjOrErr, PC ? PC - 1 : PC).empty();
    if (!Obj || PCResolved) {
      ClientValue = *CV;
      ClientDeviceAddr = Base;
      DICtx = DWARFContext::create(**ObjOrErr);
      Obj = std::move(*ObjOrErr);
    }
    if (PCResolved)
      break;
  }

  uint64_t ImagePC = Obj ? R.pc - ClientDeviceAddr + ClientValue : R.pc;
  uint64_t LookupPC = ImagePC ? ImagePC - 1 : ImagePC;

  SmallVector<utils::elf::SourceLocation> Frames;
  if (Obj)
    Frames = utils::elf::symbolize(*DICtx, LookupPC);

  // Without debug info there is nothing to symbolize, so fall back to the same
  // minimal line the device runtime prints on the host.
  if (Frames.empty()) {
    fprintf(stderr, "ubsan: %s by 0x%" PRIx64 "\n", Kind.str().c_str(),
            ImagePC);
    return;
  }

  const utils::elf::SourceLocation &Top = Frames.front();
  StringRef TopFunc = Top.FunctionName;
  std::string Loc;
  if (!Top.FileName.empty())
    Loc =
        (Top.FileName + ":" + Twine(Top.Line) + ":" + Twine(Top.Column)).str();

  if (!Loc.empty())
    fprintf(stderr, "%s: runtime error: %s\n", Loc.c_str(), Kind.str().c_str());
  else
    fprintf(stderr, "runtime error: %s\n", Kind.str().c_str());
  fprintf(stderr,
          "    on GPU thread: block (%u,%u,%u) thread (%u,%u,%u) lane %u\n",
          R.block[0], R.block[1], R.block[2], R.thread[0], R.thread[1],
          R.thread[2], R.lane);

  for (uint32_t I = 0, N = static_cast<uint32_t>(Frames.size()); I < N; ++I) {
    const utils::elf::SourceLocation &F = Frames[I];
    fprintf(stderr, "    #%u 0x%" PRIx64 " in %s %s:%u:%u\n", I, ImagePC,
            F.FunctionName.empty() ? "??" : F.FunctionName.c_str(),
            F.FileName.empty() ? "??" : F.FileName.c_str(), F.Line, F.Column);
  }

  fprintf(stderr, "SUMMARY: UndefinedBehaviorSanitizer: %s%s%s%s%s\n",
          Kind.str().c_str(), Loc.empty() ? "" : " ", Loc.c_str(),
          TopFunc.empty() ? "" : " in ",
          TopFunc.empty() ? "" : TopFunc.str().c_str());
}
